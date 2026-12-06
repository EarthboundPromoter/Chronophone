// readers/battle.hx - THE BATTLE STREAM: the battle events queue, the record lines (skills, downed, death, revive, free
// turns, joins), departures, effect gains and losses, the number lines and their causes, the banner, the hero turn
// line and the per-frame battle look.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// ---- battle events: the objects the battle hooks noted this frame, in order, as [hook number, object] pairs
// Every look empties the queue (tba_battleEvents in battle, tba_syncBattle when no battle is up), so it holds one
// frame's notes, at most 640. A look that keeps failing before it gets there would let the queue grow for as long as
// the failure lasts, holding every object in it alive; so only the newest 1000 are kept (2026-12-06, the crash batch,
// which also removed tba_evlast: a copy of the last 60 that nothing read).
tba_evq = [];
tba_events = function(a) {
  var i = 0;
  while (i + 1 < a.length) { var pair = [a[i], a[i + 1]]; tba_evq.push(pair); i += 2; }
  if (tba_evq.length > 1000) tba_evq = tba_evq.slice(tba_evq.length - 1000);
  0;
};

// =====================================================================================================
// BATTLE: the live combat stream. Composed for live play, never copied from the battle log screen.
// Sources: the battle's own record list (a skill used, downed, death, revive, free turn, a fighter joining), read
// when a battle hook has fired; the number object at the moment its number appears (each hit, heal, miss); the
// floating word objects; and each fighter's effect list, compared when the game's effect functions ran.
// Verbosity: 1 skills and downed, death, revive, joins; 2 adds hits, heals, misses, effects and outcome words;
// 3 adds the attribute popups.
// =====================================================================================================
tba_b = null; tba_nrec = 0; tba_fxObjs = []; tba_fxNames = []; tba_turnChar = null; tba_turnCount = -1; tba_bannerLast = "";
tba_postSaid = false; tba_recentSkills = [];      // names of skills just spoken from the record list, so the banner does not say them again
tba_attr = new haxe.ds.StringMap();
tba_attr.set("POW", "Power"); tba_attr.set("TGH", "Toughness"); tba_attr.set("END", "Endurance"); tba_attr.set("FCS", "Focus");
tba_attr.set("DSC", "Discipline"); tba_attr.set("WIS", "Wisdom"); tba_attr.set("SPD", "Speed"); tba_attr.set("AGI", "Agility"); tba_attr.set("TEC", "Technique");

tba_fighters = function(b) {
  var r = [];
  for (c in b.team1) if (c != null && !c.isDummy) r.push(c);
  for (c in b.team2) if (c != null && !c.isDummy) r.push(c);
  r;
};
tba_fxList = function(fx) {
  var r = [];
  if (fx != null && fx.effects != null) for (e in fx.effects) if (e != null && e.skill != null && e.iconOnly != true) r.push(Std.string(e.skill.get_name()));
  r;
};
// the turns left of each effect in tba_fxList's order (0 for an effect without a count)
tba_fxDurs = [];
tba_fxDurList = function(fx) {
  var r = [];
  if (fx != null && fx.effects != null) for (e in fx.effects) if (e != null && e.skill != null && e.iconOnly != true) { var d = Reflect.field(e, "durationTurns"); r.push(d == null ? 0 : d); }
  r;
};
tba_cline = function(out, text) { if (text != null && text != "") { tba_gainFlush(out); out.push(["Q", "combat", "word", text, ""]); tba_lineNote(text); } };
// a fighter's name in battle speech. The game gives copies and husks the very name of the hero they copy, so
// (default chosen 2026-12-01, for the owner's ear): a copy made by its own hero (Mirror Image) is "Viper's image";
// an enemy copy of a hero made by a hologram skill is "hologram of Iana"; any other enemy-side fighter whose name
// is also a hero's or a hero summon's on the party's side (a husk, a clone, the Ranger husk's Cana) is "enemy Cana".
tba_name = function(c) {
  var r = c == null ? "someone" : Std.string(c.name);
  var b = c == null ? null : Reg.getBattleState();
  if (b != null && c.isDummy != true) {
    var sm = Reflect.field(c, "summoner"); var side = tba_teamOf(b, c);
    if (c.isSummoned == true && sm != null && Std.string(sm.name) == r && side != 0 && tba_teamOf(b, sm) == side) r = r + "'s image";
    else if (side == 2) {
      var clash = false; for (a in b.team1) if (a != null && a.isDummy != true && Std.string(a.name) == r) clash = true;
      var smc = sm == null ? "" : tba_cn(sm).toLowerCase();
      if (clash) r = (c.isSummoned == true && (smc.indexOf("holo") >= 0 || smc.indexOf("ultradrone") >= 0)) ? "hologram of " + r : "enemy " + r;
    }
  }
  r;
};

// the fighter a floating word belongs to: the one whose figure is nearest to where the word appears
tba_wordOwner = function(b, t) {
  var best = null; var bd = 1e12;
  for (c in tba_fighters(b)) { var sp = Reflect.field(c, "_sprite"); if (sp != null) { var dx = sp.x - t.x; var dy = sp.y - t.y; var d = dx * dx + dy * dy; if (d < bd) { bd = d; best = c; } } }
  best;
};
// the line for a floating word w over fighter ow (null: unknown), or "" at this speech detail. A word with an entry
// in the mechanics table ("word:" keys, mechanics.hx) is said in its words, at its own detail, after the name
// ("verb": without the colon), with the skill just announced as its cause ("withCause"). S18: PROGRESS+ and
// PROGRESS- are a change of turn progress ("Blue Blob loses turn progress, Hack"). Any other word as drawn, the
// attribute pop-ups at detail 3.
tba_wordLine = function(ow, w, popup) {
  var r = ""; var wk = popup ? StringTools.trim(w.substr(0, w.length - 1)) + w.charAt(w.length - 1) : w; var we = tba_mech("word:" + wk);
  if (we != null) { if (ow != null && tba_mf(we, "silent") != true && tba_verbosity >= tba_mechGet("word:" + wk, "detail", 2)) r = tba_name(ow) + (tba_mf(we, "verb") == true ? " " : ": ") + tba_mechSay(we, wk) + (tba_mf(we, "withCause") != null ? tba_recentCause(ow, tba_mf(we, "withCause")) : ""); }
  else if (tba_verbosity >= (popup ? 3 : 2)) r = (ow == null ? "" : tba_name(ow) + ": ") + tba_wordSpoken(w);
  r;
};
tba_wordSpoken = function(w) {
  var r = w; var last = w.charAt(w.length - 1);
  if (last == "+" || last == "-") {
    var stem = StringTools.trim(w.substr(0, w.length - 1)); var full = tba_attr.get(stem);
    r = (full != null ? full : stem.charAt(0) + stem.substr(1).toLowerCase()) + (last == "+" ? " up" : " down");
  } else r = w.toLowerCase();
  r;
};

tba_battleRecords = function(out, b) {
  var all = [];
  for (t in b.battleTurns) if (t != null && t.actions != null) for (a in t.actions) all.push(a);
  if (tba_nrec > all.length) tba_nrec = all.length;
  if (tba_nrec < all.length) tba_orderFlush(out);
  if (tba_nrec < all.length && tba_ctrHeld.length > 0) { for (ch3 in tba_ctrHeld) tba_cline(out, ch3[1]); tba_ctrHeld = []; }      // a turn-order report held for a hero's menu that did not come
  while (tba_nrec < all.length) {
    var a = all[tba_nrec]; tba_nrec++;
    var who = tba_name(a.character);
    if (a.type != 6) tba_joinFlush(out);      // (summons joining together are one line, said before what follows them)
    if (a.type == 0) {
      var sk = a.skill == null ? "" : Std.string(a.skill.get_name());
      var mx = tba_mechOfSkill(a.skill);      // the mechanics table's entry for the skill (mechanics.hx)
      var line = who + ": " + tba_mechSay(mx, sk);
      if (a.target != null && !a.target.isDummy && a.target != a.character) line += " on " + tba_name(a.target);
      // S22: a skill used by a fighter while it is another fighter's turn (a counter, a follow-up, an ally made
      // to act): the record alone reads like a turn of its own, so a brief word says it is not
      var tsc = b.selectedCharacter;
      // (2026-12-06, owner: "out of turn" dropped after Counter, whose name says it already: its entry's noOutOfTurn,
      // mechanics.hx)
      if (tsc != null && a.character != null && tsc != a.character && tsc.isDummy != true && b.postBattle != true) { if (tba_mf(mx, "noOutOfTurn") != true) line += ", " + tba_mechTrigger(mx, a, sk); }
      // S23: a skill the game uses by itself in the fighter's own turn (a passive action: Primal Roar, seen live)
      // (or one whose table entry says `automatic`: the game fires it by itself without the passive-action flag,
      // Midnight Curse; Q7-5)
      else if (a.skill != null && tba_cn(a.skill) != "String" && (Reflect.field(a.skill, "isPassiveAction") == true || tba_mf(mx, "automatic") == true) && b.postBattle != true) line += ", " + tba_mechGet("automatic", "say", "automatic");
      line = tba_mechSkillLine(mx, a, line);
      tba_recentSkills.push(sk); if (tba_recentSkills.length > 8) tba_recentSkills.shift();
      // S46: the banner may show the skill's short name ("Hi Note" for High Note); it is the same skill, not said again
      var ssn = null; if (a.skill != null && tba_cn(a.skill) != "String") ssn = a.skill.get_shortName();
      if (ssn != null && Std.string(ssn) != sk && Std.string(ssn) != "null") { tba_recentSkills.push(Std.string(ssn)); if (tba_recentSkills.length > 8) tba_recentSkills.shift(); }
      tba_lastActor = a.character; tba_lastSkill = a.skill; tba_lastTarget = a.target; tba_lastTurns = b.battleTurns.length; tba_lastSkillAt = FlxG.game.ticks;
      if (tba_skipWho != null) tba_skipActed = true;      // (S21: any skill record in the turn, the ally an Instruct or Command makes act included: "Illia skips the turn, Bargain" was heard after her Instruct)
      tba_volleyRelease(out, "the next skill", false);      // (2026-12-03) a volley still held is said before the next skill (VOLLEYS below)
      tba_burstRecs = [];      // (2026-12-03) a new action: its hits are said with its own strikes (STRIKES below)
      tba_actHit = []; tba_actNull = []; tba_actDead = [];      // (2026-12-06) a new action's records (THIS ACTION'S RECORDS below)
      tba_volleyBegin(out, mx);
      tba_lineOff = true; tba_cline(out, line); tba_lineOff = false;      // (a skill's own announcement is not a line about a fighter's state: see the floating pictures)
    }
    // each hit as the game records it: kept so that hits the game draws as one summed number are said one by one
    else if (a.type == 1) {
      // a number on an empty place: no figure there to draw it on, so nothing is said. A heal there (a party-wide
      // heal reaching an empty place: "Empty place heals 16, Comic Relief", heard in Q7-4) was dropped in Q7-5; any
      // other number there (Financial Crisis's "Empty place takes 57 Sonic, Debt", a shot Dome Shield turned onto an
      // empty place) is dropped the same way (Q7-7, coordinator).
      if (a.character != null && a.damage != null && a.character.isDummy == true) { 0; }
      else if (a.character != null && a.damage != null) {
        tba_dmgRecs.push([a.character, a.damage]); if (tba_dmgRecs.length > 60) tba_dmgRecs.shift();
        tba_burstRecs.push(a.damage); if (tba_burstRecs.length > 60) tba_burstRecs.shift();      // (2026-12-03: a hit of this action, said with its strike, STRIKES below)
        tba_turnRecs.push(a.damage); if (tba_turnRecs.length > 60) tba_turnRecs.shift();
        var dty = Std.string(a.damage.type); if (dty != "Healing" && dty != "MPHealing" && a.damage.didMiss != true) { tba_hitRing.push(a.character); if (tba_hitRing.length > 12) tba_hitRing.shift(); }
        if (a.damage.didMiss != true && dty != "Miss") tba_actHit.push(a.character);      // (2026-12-06: a fighter this action's records landed on)
      }
    }
    // (2026-12-06) a nullify record (an absorb, a block, a heal nullified): nothing is said for it here; it is kept as one
    // of this action's records, to tie a floating word to its fighter (THIS ACTION'S RECORDS below)
    else if (a.type == 7) { if (a.character != null && a.character.isDummy != true) { var nsk = Reflect.field(a, "skill"); var nsn = nsk == null ? "" : (tba_cn(nsk) == "String" ? Std.string(nsk) : Std.string(nsk.get_name())); tba_actNull.push([a.character, false, nsn]); } }
    // downed and death lines wait for the end of the frame's events, so a fighter's last hit and lost effects come first
    else if (a.type == 2) tba_endLines.push(tba_mechRecord("downed", a.character, a, who + " downed"));
    else if (a.type == 3) {
      tba_goneSaid.push(a.character);
      tba_actDead.push(a.character);      // (2026-12-06, C4: its lost effects are not listed in this action)
      // a summon or copy that ends without having been hit just before (Mirror Image running out) leaves; it does not die
      var dk = a.character != null && a.character.isSummoned == true && tba_hitRing.indexOf(a.character) < 0 ? "leaves" : "dies";
      // S30's remainder (Q7-4): a downed fighter finished off with no hit (Crucifix or Last Rites at level 3, Reap)
      // names what did it: the death record's own skill, else the skill another fighter announced just before in
      // this same turn: "Sapper dies, Crucifix". A bleed-out at the fighter's own turn has neither, so no cause.
      var dc = "";
      if (dk == "dies" && a.character != null && tba_hitRing.indexOf(a.character) < 0 && (a.character.isDowned == true || tba_bleedObjs.indexOf(a.character) >= 0)) {
        var dsk = Reflect.field(a, "skill"); var dsn = dsk == null || tba_cn(dsk) == "String" ? null : dsk.get_name();
        if (dsn != null && Std.string(dsn) != "" && Std.string(dsn) != "null") dc = ", " + tba_mechCause(tba_mechOfSkill(dsk), Std.string(dsn));
        else {
          // (2026-12-02) not at the victory sweep: when the last fighter of a side falls, BattleState.update bleeds out
          // and kills every one of that side still downed, with no skill on the record, and the skill that felled the
          // last one had been named on each ("Dominator dies, Frozen Kick", heard). With nobody of the dying fighter's
          // side left standing, no cause is looked for.
          var dside = tba_teamOf(b, a.character); var dup = 0;
          var dteam = dside == 1 ? b.team1 : (dside == 2 ? b.team2 : []);
          for (dm2 in dteam) if (dm2 != null && dm2.isDummy != true && dm2 != a.character && dm2.isDead != true && dm2.isDowned != true) dup++;
          if (dside == 0 || dup > 0) dc = tba_recentCause(a.character, "other");
        }
      }
      // a skill, trait or relic the fighter has whose entry says `deathCause`: every death of its holder is its
      // doing, whatever was found above (Honor Code: none of them can bleed out; Q7-5)
      if (dk == "dies" && a.character != null && Reflect.field(a.character, "allSkills") != null) for (dhs in a.character.allSkills()) if (dhs != null && tba_mf(tba_mechOfSkill(dhs), "deathCause") == true) dc = ", " + tba_mechCause(tba_mechOfSkill(dhs), Std.string(dhs.get_name()));
      // (Q7-8, S29) a death mark: an effect whose entry has `deathMark` makes its holder die at the downing instead of
      // bleeding out (Sever Soul, Soulflay and Grave's Call at level 3, Blessed Water at level 3, Dark Bargain). Heard
      // with the mark on Brute A: "Brute A loses Dark Bond, Ancient Rage, Sever Soul.", "Brute A downed.", "Brute A
      // dies." The death record is read before the frame's own loss lines, so the mark is looked for in the effect
      // names as last read, then among the losses of the last three seconds. `deathMark` is the giver's lowest level
      // (true: any), held by some fighter on the field, as the lower levels leave an effect of the same name.
      if (dk == "dies" && dc == "" && a.character != null) {
        var dm = ""; var fi = 0;
        while (fi < tba_fxObjs.length) { var fo = tba_fxObjs[fi]; if (fo != null && (fo == a.character.battleEffects || fo.character == a.character)) for (fnm in tba_fxNames[fi]) if (dm == "" && tba_deathMark(fnm, b)) dm = fnm; fi++; }
        for (lr in tba_lostRing) if (dm == "" && lr[1] == a.character && FlxG.game.ticks - lr[0] < 3000 && tba_deathMark(lr[2], b)) dm = lr[2];
        if (dm != "") dc = ", " + tba_mechCause(tba_mech(dm), dm);
      }
      tba_endLines.push(tba_mechRecord(dk, a.character, a, who + " " + dk + dc));
    }
    else if (a.type == 4) { tba_riseSaid.push([FlxG.game.ticks, a.character]); tba_cline(out, tba_mechRecord("revived", a.character, a, who + " revived" + tba_recordCause(a, b))); }
    // a free turn: the record names the skill that gave it. The game makes this record even when the fighter's own
    // passive then takes the turn away or turns it into something else (Dark Mandate's heal, Tactical Advantage's
    // effect, Cantrip, Mage's Crystal, Pack Leader): the fighter's own free-turn count is then still 0 and the game
    // draws no free-turn picture (seen live). Nothing is drawn, so nothing is said; what the turn became is said by
    // its own line ("Illia heals 220, Dark Mandate.").
    else if (a.type == 5) {
      var fai = a.character == null ? null : Reflect.field(a.character, "battleAI"); var fcnt = fai == null ? null : Reflect.field(fai, "freeTurnCount");
      var fsn = a.skill == null ? null : a.skill.get_name();
      if (tba_ftTrace != null) tba_ftTrace.push(who + " count=" + Std.string(fcnt) + " skill=" + Std.string(fsn));
      if (fcnt == null || fcnt > 0) { tba_cline(out, tba_mechRecord("freeturn", a.character, a, who + " gains a free turn" + (fsn != null && Std.string(fsn) != "" && Std.string(fsn) != "null" ? ", " + tba_mechCause(tba_mechOfSkill(a.skill), Std.string(fsn)) : ""))); if (a.character != null) tba_toFree.push(a.character); }
    }
    else if (a.type == 6) {
      var asd = a.character == null ? -1 : tba_arrSaid.indexOf(a.character);      // (Q7-7: already said by tba_arriveCheck)
      if (asd >= 0) tba_arrSaid.splice(asd, 1);
      else {
        // (2026-12-06, owner) a summon of the party's own says whose it is ("Iana's Cana joins the battle"), and summons
        // joining one after another in the record list are one line ("Iana's Cana and Leon's Spiderling join the
        // battle"). Only a line the table's handlers left as it was: theirs (a cause, "with Ranger") is said alone.
        var jl = tba_mechRecord("joins", a.character, a, who + " joins the battle");
        if (jl == who + " joins the battle" && a.character != null && a.character.isSummoned == true) tba_joinPend.push(tba_joinWho(b, a.character));
        else { tba_joinFlush(out); tba_cline(out, jl == who + " joins the battle" ? tba_joinWho(b, a.character) + " joins the battle" : jl); }
      }
      if (a.character != null) tba_toJoined.push(a.character);
    }
  }
  tba_joinFlush(out);
  0;
};
// ---- (2026-12-06) JOINS. A summon of the party's own names its summoner first, "Iana's Cana": heard cold, "Cana joins
// the battle" read as an enemy reinforcement (heard in play, 2026-12-05). The summoner is the record's own
// (Character.summoner), a fighter of the same side with another name; a copy of its own hero is already "Viper's image".
// The enemy side's summons keep their own words after the line ("enemy Cana joins the battle, with Ranger", enemies.hx
// S63). Summons whose join records come one after another are said in one line (owner): "Iana's Cana and Leon's
// Spiderling join the battle." Other arrivals (reinforcements, a Giant Blob's parts) are said one by one, as before.
tba_joinPend = [];
tba_joinWho = function(b, c) {
  var r = tba_name(c);
  if (b != null && c != null && c.isDummy != true && c.isSummoned == true && tba_teamOf(b, c) == 1) {
    var sm = Reflect.field(c, "summoner");
    if (sm != null && sm != c && Reflect.field(sm, "isDummy") != true && Reflect.field(sm, "battleEffects") != null && Std.string(sm.name) != Std.string(c.name)) r = tba_name(sm) + "'s " + r;
  }
  r;
};
tba_joinFlush = function(out) {
  var n = tba_joinPend.length; var jt = "";
  if (n == 1) jt = tba_joinPend[0] + " joins the battle";
  else if (n == 2) jt = tba_joinPend[0] + " and " + tba_joinPend[1] + " join the battle";
  else if (n > 2) jt = tba_joinPend.slice(0, n - 1).join(", ") + ", and " + tba_joinPend[n - 1] + " join the battle";
  tba_joinPend = [];
  if (jt != "") tba_cline(out, jt);
  0;
};
// ---- (2026-12-06) THIS ACTION'S RECORDS: the fighters the records of the action under way landed on (a hit, not a
// miss: tba_actHit), its nullify records ([fighter, given a word, skill name]: tba_actNull) and its death records
// (tba_actDead). An action runs from a skill record to the next one or to the turn's passing. Read by the floating
// words (tba_wordFighter), the resist word's cause (enemies.hx, B4) and the lost effects at a death (C4).
tba_actHit = []; tba_actNull = []; tba_actDead = [];
tba_actTouched = function(c) {
  var r = c != null && (c == tba_lastTarget || tba_actHit.indexOf(c) >= 0);
  if (c != null && !r) for (nr in tba_actNull) if (nr[0] == c) r = true;
  r;
};
tba_lastSkillAt = 0;
// (Q7-8, S29) whether an effect name is a death mark now: its entry's `deathMark`, and, when that is a level, some
// fighter on the field holding the skill of that name at that level or more
tba_deathMark = function(n, b) {
  var dmv = tba_mechGet(n, "deathMark", null); var r = false;
  if (dmv == true) r = true;
  else if (dmv != null && b != null) for (f in tba_fighters(b)) if (!r && Reflect.field(f, "allSkills") != null) for (s in f.allSkills()) if (!r && s != null && Std.string(s.get_name()) == Std.string(n) && Reflect.field(s, "level") != null && s.level >= dmv) r = true;
  r;
};
// the cause on a record line (a revive): the skill the record carries, when it is not the skill just announced in
// this turn (its table's alwaysCause: always): "Rock revived, Enchanted Core"; "Leon revived" after "Medic: Revive on Leon"
tba_recordCause = function(a, b) {
  var r = ""; var rs = a == null ? null : Reflect.field(a, "skill"); var rn = rs == null ? null : rs.get_name();
  if (rn != null && Std.string(rn) != "" && Std.string(rn) != "null") {
    var me = tba_mechOfSkill(rs);
    var fresh = b != null && tba_lastSkill != null && b.battleTurns.length == tba_lastTurns && Std.string(tba_lastSkill.get_name()) == Std.string(rn);
    if (!fresh || tba_mf(me, "alwaysCause") == true) r = ", " + tba_mechCause(me, Std.string(rn));
  }
  r;
};
// the cause of a floating word or picture about fighter c that carries none of its own (S18, S19), as words after a
// comma, or nothing. With how true: the skill announced in the last four seconds of this same battle turn. With how
// "other" (an interrupt): that skill only when another fighter used it (Honk), since the fighter's own record just
// before is the skill being cut short; failing that, an effect the fighter carries whose table entry has
// "interrupts" (Prank's mark: "Brute B: Interrupted, Prank", seen live).
tba_recentCause = function(c, how) {
  var r = ""; var n = tba_lastSkill == null ? null : tba_lastSkill.get_name(); var rb = Reg.getBattleState();
  if (n != null && Std.string(n) != "" && Std.string(n) != "null" && rb != null && rb.battleTurns.length == tba_lastTurns && FlxG.game.ticks - tba_lastSkillAt < 4000 && (how != "other" || c == null || tba_lastActor != c)) r = ", " + tba_mechCause(tba_mechOfSkill(tba_lastSkill), Std.string(n));
  if (r == "" && how == "other" && c != null && c.battleEffects != null) for (fn in tba_fxList(c.battleEffects)) if (r == "" && tba_mechGet(fn, "interrupts", false) == true) r = ", " + tba_mechCause(tba_mech(fn), fn);
  // B06 (bespoke-drafts-2, not yet run): an effect that interrupts and ends itself in the same call (Screech and High
  // Note at level 3: Screech.onSkillStartEffect calls BattleAI.addInterrupt, then BattleEffects.endEffect; Prank
  // does not end its effect there) is gone from the live list when the picture is worded; the fighter's effect
  // names as last read still hold it, because the list's own change is queued after the picture
  if (r == "" && how == "other" && c != null) { var li = 0; while (li < tba_fxObjs.length) { var lo = tba_fxObjs[li]; if (r == "" && lo != null && (lo == c.battleEffects || lo.character == c)) for (fn2 in tba_fxNames[li]) if (r == "" && tba_mechGet(fn2, "interrupts", false) == true) r = ", " + tba_mechCause(tba_mech(fn2), fn2); li++; } }
  r;
};
tba_ftTrace = null;     // dev: set to [] through the bridge to note each free-turn record with the fighter's own free-turn count
tba_dmgRecs = []; tba_hitRing = []; tba_endLines = []; tba_goneSaid = []; tba_toJoined = []; tba_lastActor = null; tba_lastSkill = null; tba_lastTarget = null; tba_fieldSeen = []; tba_fieldNames = []; tba_fieldHosts = []; tba_fieldSides = [];
tba_endFlush = function(out) { for (l in tba_endLines) tba_cline(out, l); tba_endLines = []; 0; };
// ---- departures: a fighter gone from the field with no death record (a summon recalled, a summon leaving with
// its dead host, a fighter the game takes away, such as those standing where a Giant Blob's split lands)
tba_departCheck = function(out, b) {
  var now = tba_fighters(b);
  if (b.postBattle == true) { tba_fieldSeen = []; tba_fieldNames = []; tba_fieldHosts = []; tba_fieldSides = []; }
  else {
    var i = 0;
    while (i < tba_fieldSeen.length) {
      var c = tba_fieldSeen[i];
      if (now.indexOf(c) < 0 && tba_goneSaid.indexOf(c) < 0) {
        var h = tba_fieldHosts[i]; var line = tba_fieldNames[i];
        if (h != null && (h.isDead == true || h.isDowned == true || now.indexOf(h) < 0)) line += " leaves with " + tba_name(h);
        else if (h != null && tba_lastActor == h) line += " recalled";
        else {
          line += " leaves";
          // S30, the cause: a fighter of its own (not a summon) taken off the field with no death, just after a
          // skill was announced, is said with that skill ("Brute A leaves, Last Rites")
          var dsn = tba_lastSkill == null ? null : tba_lastSkill.get_name();
          var dpc = "";      // (Q7-5: a skill, trait or relic it holds whose entry says `departCause`, Fickle: its doing)
          if (Reflect.field(c, "allSkills") != null) for (dps in c.allSkills()) if (dpc == "" && dps != null && tba_mf(tba_mechOfSkill(dps), "departCause") == true) dpc = tba_mechCause(tba_mechOfSkill(dps), Std.string(dps.get_name()));
          if (dpc != "") line += ", " + dpc;
          // (Q7-7: only a skill of the leaver's own side, or one aimed at the leaver. A boss phase that takes its fighter
          // off the field had been given a skill of the other side announced just before: "Hell Pit leaves, Medkit.",
          // "Xendros leaves, Protect.")
          else if (h == null && c.isSummoned != true && dsn != null && Std.string(dsn) != "" && Std.string(dsn) != "null" && FlxG.game.ticks - tba_lastSkillAt < 4000 && (tba_lastTarget == c || tba_lastActor == null || tba_teamOf(b, tba_lastActor) == 0 || tba_teamOf(b, tba_lastActor) == tba_fieldSides[i])) line += ", " + tba_mechCause(tba_mechOfSkill(tba_lastSkill), Std.string(dsn));
        }
        tba_goneSaid.push(c);
        tba_endLines.push(tba_mechRecord("leaves", c, null, line));
      }
      i++;
    }
    tba_fieldSeen = []; tba_fieldNames = []; tba_fieldHosts = []; tba_fieldSides = [];
    for (c in now) { tba_fieldSeen.push(c); tba_fieldNames.push(tba_name(c)); tba_fieldHosts.push(c.isSummoned == true ? Reflect.field(c, "summoner") : null); tba_fieldSides.push(tba_teamOf(b, c)); }
  }
  if (tba_goneSaid.length > 40) tba_goneSaid = tba_goneSaid.slice(tba_goneSaid.length - 40);
  0;
};

// ---- (Q7-6) arrivals with no join record: a hero the game adds to the field itself (Conscription and Fickle at
// level 2 add a reserve hero with Party.addMember and rebuild the teams; heard: "Harry gains a free turn,
// Conscription." and no word of his coming). A newcomer that is no summon is said at once, before this frame's
// records; a summon is held 0.6 s, as its own record ("joins the battle") usually says it.
tba_arrB = null; tba_arrSeen = []; tba_arrPend = [];
// S39 (Q7-6): a newcomer with the name of a fighter who has just died or gone (the Immortal's Replacement and the
// Secret Service's Faceless bring another of the same name) is that fighter "replaced", with the skill or trait
// either holds whose entry says `replaces`: "Javed replaced, Replacement"; any other newcomer "joins the battle"
// A same-name swap with no death is the same fighter in a new body: the Genius's Transform puts a new fighter object
// of the same name in her place (heard in Q7-6 as "Claire replaced." and "Claire leaves, Armor." for a form change).
// Then nothing is said for the newcomer or the one it replaces (the old one is marked said, so the departure line
// stays silent), unless it holds a `replaces` entry. (The Immortal's Replacement keeps the same object: review.hx's
// rise rule says it.)
tba_arriveLine = function(c, now) {
  var nm = tba_name(c); var same = false; var died = false;
  for (x in tba_arrSeen) if (x != c && tba_name(x) == nm && (now.indexOf(x) < 0 || x.isDead == true)) { same = true; if (x.isDead == true) died = true; if (tba_goneSaid.indexOf(x) < 0 && !died) tba_goneSaid.push(x); }
  var r = tba_joinWho(Reg.getBattleState(), c) + " joins the battle";      // (2026-12-06: a party summon names its summoner, JOINS above)
  if (same) { var rw = tba_entryOn(c, "replaces", false); r = rw != "" ? nm + " replaced, " + rw : (died ? nm + " replaced" : ""); }
  r;
};
// (Q7-7: arrivals through BattleState.addParties, the Hell Pit's waves and Summon Husks, write join records too, and
// both this check and the record said them: "Toxic Imp joins the battle, Pit Summoner." twice. A newcomer whose join
// record waits in this look's unread records is left to it, and a join record for a fighter this check already
// said is not said again: tba_arrSaid.)
tba_arrSaid = [];
tba_arrJoinWaits = function(b, c) {
  var all = []; for (t in b.battleTurns) if (t != null && t.actions != null) for (a in t.actions) all.push(a);
  var r = false; var i = tba_nrec; while (i < all.length) { if (all[i] != null && all[i].type == 6 && all[i].character == c) r = true; i++; }
  r;
};
tba_arriveCheck = function(out, b) {
  var now = tba_fighters(b);
  if (tba_arrB != b) { tba_arrB = b; tba_arrSeen = now; tba_arrPend = []; tba_arrSaid = []; }
  else if (b.postBattle != true) {
    var t = FlxG.game.ticks;
    for (c in now) if (tba_arrSeen.indexOf(c) < 0 && tba_toJoined.indexOf(c) < 0) {
      if (c.isSummoned == true) tba_arrPend.push([c, t]);
      else if (tba_arrJoinWaits(b, c)) { }
      else { tba_toJoined.push(c); tba_arrSaid.push(c); var al = tba_arriveLine(c, now); if (al != "") tba_cline(out, tba_mechRecord("joins", c, null, al)); }
    }
    var keep = [];
    for (ap in tba_arrPend) {
      if (tba_toJoined.indexOf(ap[0]) >= 0 || now.indexOf(ap[0]) < 0) { }
      else if (t - ap[1] < 600) keep.push(ap);
      else { tba_toJoined.push(ap[0]); var al2 = tba_arriveLine(ap[0], now); if (al2 != "") tba_cline(out, tba_mechRecord("joins", ap[0], null, al2)); }
    }
    tba_arrPend = keep; tba_arrSeen = now;
  }
  0;
};

// (2026-12-06, owner: a field effect at the opening in one line) whether effect name n on effect list fx is a place's
// effect (its skill one of timegame.skills.map.*: Draining Cloud, Freezing Wind...) whose own line has not yet been said
// in this battle. Its gains are then left out: that line says who holds it ("Draining Cloud on everyone: ...",
// tba_placeCheck). Gains after the line (a summon joining later) are said as before.
tba_placeOpening = function(b, fx, n) {
  var r = false;
  if ((tba_placeB != b || tba_placeSaid.indexOf(n) < 0) && fx != null && fx.effects != null) for (e in fx.effects) if (!r && e != null && e.skill != null && Std.string(e.skill.get_name()) == n && StringTools.startsWith(tba_cn(e.skill), "timegame.skills.map.")) r = true;
  r;
};
// whose effect list: its fighter, or, for a list with no fighter (a party effect: the General's Bunker, Command and
// Strategize, seen live), "the party" or "the enemy party"
tba_fxWho = function(o) {
  var c = o == null ? null : o.character; var p = o == null ? null : Reflect.field(o, "party");
  c != null ? tba_name(c) : (p != null && p == Reg.party ? "the party" : (p != null ? "the enemy party" : "someone"));
};
// S27: the cause of an effect loss: the skill announced in the last three seconds of this battle turn, when its
// table entry has "dispels" (a level-gated entry only from that level), or ""
// (names: the effects lost; an entry's `dispelsOnly` list limits the cause to those, Q7-5: Break Ice consumes only
// Frostbite, and its caster's own effects ending at his turn's end are not its doing)
tba_dispelCause = function(b, names) {
  var r = ""; var me = tba_lastSkill == null ? null : tba_mechOfSkill(tba_lastSkill);
  var only = tba_mf(me, "dispelsOnly"); if (only != null && names != null) { var anyOnly = false; for (dn in names) if (only.indexOf(dn) >= 0) anyOnly = true; if (!anyOnly) me = null; }
  var dl = tba_mf(me, "dispels"); var lv = tba_lastSkill == null ? null : Reflect.field(tba_lastSkill, "level");
  if (dl != null && (Std.string(dl) == "true" || (Std.string(dl) != "false" && lv != null && lv >= dl)) && b != null && b.battleTurns.length == tba_lastTurns && FlxG.game.ticks - tba_lastSkillAt < 3000) r = ", " + tba_mechCause(me, Std.string(tba_lastSkill.get_name()));
  r;
};
tba_countOf = function(a, n) { var k = 0; for (x in a) if (x == n) k++; k; };
// a list of names with repeats folded, the count written as the status screen writes stacks: "Howl, Poison Sting x3"
tba_fold = function(a) {
  var names = []; var counts = [];
  for (n in a) { var at = names.indexOf(n); if (at < 0) { names.push(n); counts.push(1); } else counts[at]++; }
  var r = []; var i = 0;
  // (Q7-6: a name that carries words after a comma, a cause or a link, takes the count before them: "Plague x3, Bubo
  // Burst", not "Plague, Bubo Burst x3", heard)
  while (i < names.length) { var fc = names[i].indexOf(", "); r.push(counts[i] <= 1 ? names[i] : (fc < 0 ? names[i] + " x" + counts[i] : names[i].substr(0, fc) + " x" + counts[i] + names[i].substr(fc))); i++; }
  r.join(", ");
};
// effects gained by several fighters at once are one line: "Harry, Ghalib, Cana gain Howl"
tba_gainWho = []; tba_gainWhat = "";
tba_gainFlush = function(out) {
  if (tba_gainWho.length > 0) { var gl = tba_gainWho.join(", ") + (tba_gainWho.length > 1 ? " gain " : " gains ") + tba_gainWhat; out.push(["Q", "combat", "word", gl, ""]); tba_lineNote(gl); }
  tba_gainWho = []; tba_gainWhat = "";
  0;
};
// ---- FLOATING WORDS: whose word. (2026-12-06, the owner's "floating words given to the wrong fighter".) The rule had
// been: the fighter of the hit or effect that came just before the word in the same frame, whenever the word appeared
// within 200 pixels of that fighter's figure; else the nearest figure. Fighters stand closer than 200 pixels, so a word
// over one blob went to its neighbour (b6: three IMMUNE words over Red Blob A, B and C said "Red Blob C: immune." twice
// and "Red Blob B" once; b17: RESISTED over Leon said "Wensho", who had just been missed). Now:
//   IMMUNE: the game's own nullify record stands behind it (type 7, "Absorb Fire", "Absorb Poison"), so the word is
//     tied to that record's fighter: the first of this action's absorb records not yet given one, in record order;
//   RESISTED: a fighter this action's records landed on (a hit, not a miss, or a nullify record) or the target
//     announced, the one nearest the word, when within 200 pixels;
//   any word else, and those two when no record fits: the fighter of the hit or effect just before, only when no other
//     fighter's figure is within 200 pixels of the word; otherwise the nearest figure.
tba_nearestOf = function(cs, t) {
  var best = null; var bd = 1e12;
  for (c in cs) { var sp = c == null ? null : Reflect.field(c, "_sprite"); if (sp != null) { var dx = sp.x - t.x; var dy = sp.y - t.y; var d = dx * dx + dy * dy; if (d < bd) { bd = d; best = c; } } }
  best;
};
tba_nearWord = function(c, t) { var sp = c == null ? null : Reflect.field(c, "_sprite"); sp != null && Math.abs(sp.x - t.x) < 200 && Math.abs(sp.y - t.y) < 200; };
tba_wordFighter = function(b, o, w, lastOwner) {
  var ow = null; var up = w.toUpperCase(); var now = tba_fighters(b);
  if (up == "IMMUNE") for (nr in tba_actNull) if (ow == null && nr[1] != true && StringTools.startsWith(nr[2], "Absorb") && now.indexOf(nr[0]) >= 0) { ow = nr[0]; nr[1] = true; }
  if (ow == null && up == "RESISTED") {
    var cands = []; for (hc in tba_actHit) if (cands.indexOf(hc) < 0 && now.indexOf(hc) >= 0) cands.push(hc);
    for (nr2 in tba_actNull) if (cands.indexOf(nr2[0]) < 0 && now.indexOf(nr2[0]) >= 0) cands.push(nr2[0]);
    if (tba_lastTarget != null && cands.indexOf(tba_lastTarget) < 0 && now.indexOf(tba_lastTarget) >= 0) cands.push(tba_lastTarget);
    var nc = tba_nearestOf(cands, o);
    if (nc != null && tba_nearWord(nc, o)) ow = nc;
  }
  if (ow == null && lastOwner != null && tba_nearWord(lastOwner, o)) { var crowd = false; for (f in now) if (f != lastOwner && tba_nearWord(f, o)) crowd = true; if (!crowd) ow = lastOwner; }
  if (ow == null) ow = tba_wordOwner(b, o);
  ow;
};
tba_battleEvents = function(out, b) {
  var q = tba_evq; tba_evq = []; var lastOwner = null; tba_gainWho = []; tba_gainWhat = ""; tba_anPending = false;
  for (p in q) {
    var o = p[1]; var cn = p[0] == 13 ? "" : tba_cn(o);
    if (p[0] == 13) {
      var anw = tba_argNote(out, b, o);
      if (anw != null) lastOwner = anw;
    } else if (cn == "timegame.ui.RisingText" || cn == "timegame.ui.FallingText") {
      var w = Reflect.getProperty(o, "text"); w = w == null ? "" : StringTools.trim(Std.string(w));
      if (w != "") {
        var popup = w.charAt(w.length - 1) == "+" || w.charAt(w.length - 1) == "-";
        // whose word: FLOATING WORDS above (2026-12-06)
        var ow = tba_wordFighter(b, o, w, lastOwner);
        tba_cline(out, tba_wordLine(ow, w, popup));
      }
    } else if (cn == "timegame.ui.BattleCurrencyIcon" || cn == "timegame.actors.character.DruidAffinityList" || cn == "timegame.actors.character.WitchReagentList") {
      tba_counterEvent(b, o);
    } else if (cn == "timegame.BattleEffects") {
      var at = tba_fxObjs.indexOf(o); var now = tba_fxList(o);
      lastOwner = o.character;
      // an effect list first seen after the battle began belongs to a newcomer (a summon, an arrival): what it
      // holds is gained now, so it is compared with nothing (this was S02: the first gain of every summon effect
      // was swallowed). A fighter already known with a new list is compared with its old one.
      if (at < 0) {
        var prevAt = -1; var pi = 0; while (pi < tba_fxObjs.length) { if (prevAt < 0 && tba_fxObjs[pi] != null && tba_fxObjs[pi].character == o.character) prevAt = pi; pi++; }
        if (prevAt >= 0) { tba_fxObjs[prevAt] = o; at = prevAt; }
        else { tba_fxObjs.push(o); tba_fxNames.push([]); tba_fxDurs.push([]); at = tba_fxObjs.length - 1; }
      }
      if (at >= 0) {
        var before = tba_fxNames[at].copy(); var gained = []; var oldNames = tba_fxNames[at].copy();
        for (n in now) { var bi = before.indexOf(n); if (bi >= 0) before.splice(bi, 1); else gained.push(n); }
        tba_fxNames[at] = now;
        // (an empty place's effects are drawn nowhere; a list with neither fighter nor party, met as a defeat tore the
        // battle down, "someone loses Hypnotic Presence", names no one and is not said: Q7-5)
        if (tba_verbosity >= 2 && (o.character == null || o.character.isDummy != true) && tba_fxWho(o) != "someone") {
          // S06, running stack counts. Stacks are separate effect records of the same name (seen live: "Ancient
          // Rage x6"). A name the fighter already held that rises, or one that falls with stacks left, is said as
          // its count now, as the status screen writes it ("Brute B: Ancient Rage x3"); a name new to the fighter
          // is a gain, a name all of whose stacks went a loss, as before.
          var newG = []; var newL = []; var cnt = [];
          // (2026-12-06: a place's effect gained before its own line, tba_placeOpening, is not a gain line)
          for (gn in gained) { if (oldNames.indexOf(gn) < 0) { if (!tba_placeOpening(b, o, gn)) newG.push(gn); } else if (cnt.indexOf(gn) < 0) cnt.push(gn); }
          for (ln in before) { if (now.indexOf(ln) < 0) newL.push(ln); else if (cnt.indexOf(ln) < 0) cnt.push(ln); }
          gained = newG; before = newL;
          var sc = []; var fell = false;
          for (cn2 in cnt) {
            var k2 = 0; for (x2 in now) if (x2 == cn2) k2++;
            if (k2 < tba_countOf(oldNames, cn2)) fell = true;
            var cw = tba_mechNames([cn2], k2 > tba_countOf(oldNames, cn2) ? "gain" : "lose", o.character);
            var fcw = k2 < tba_countOf(oldNames, cn2) ? tba_mf(tba_mech(cn2), "fallCause") : null;      // (Q7-5: a fall's own cause, Heroism's "an ally downed")
            // (2026-12-06, C3: a rise's folded picture word, ", attack up", comes after the count, "Leon: Honor x2, attack up")
            var ffw = tba_floatFold(cn2); var cw0 = cw.length > 0 ? cw[0] : ""; var cwf = "";
            if (ffw != "" && StringTools.endsWith(cw0, ffw)) { cw0 = cw0.substr(0, cw0.length - ffw.length); cwf = ffw; }
            if (cw.length > 0) sc.push(cw0 + " x" + k2 + (fcw != null ? tba_causeWords(fcw, o.character, cn2) : tba_stackCause(cn2, o.character)) + cwf);
          }
          var sg = tba_mechNames(gained, "gain", o.character); var sl = tba_mechNames(before, "lose", o.character);      // the names as said (mechanics.hx)
          if (sc.length > 0) tba_cline(out, tba_fxWho(o) + ": " + sc.join(", ") + (fell ? tba_dispelCause(b, cnt) : ""));
          if (sg.length > 0) {
            var gw = tba_fold(sg);
            if (tba_gainWhat != gw || tba_gainWho.indexOf(tba_fxWho(o)) >= 0) tba_gainFlush(out);
            tba_gainWhat = gw; tba_gainWho.push(tba_fxWho(o));
          }
          if (sl.length > 0) {
            var ldc = tba_dispelCause(b, before);
            // (Q7-5: a lost effect's own fallCause when nothing dispelled it: "Charlie loses Heroism x5, an ally downed")
            if (ldc == "") for (lfn in before) if (ldc == "" && tba_mf(tba_mech(lfn), "fallCause") != null) ldc = tba_causeWords(tba_mf(tba_mech(lfn), "fallCause"), o.character, lfn);
            // (2026-12-06, owner, C4: no list of lost effects for a fighter whose death is recorded in this same action;
            // the figure goes with its icons, and the death line follows. The names are still kept for the rise and
            // death-mark rules below.)
            if (o.character == null || tba_actDead.indexOf(o.character) < 0) tba_cline(out, tba_fxWho(o) + " loses " + tba_fold(sl) + ldc);
            if (o.character != null) { for (lb in before) tba_lostRing.push([FlxG.game.ticks, o.character, lb]); while (tba_lostRing.length > 30) tba_lostRing.shift(); }      // (Q7-8: every name lost, in order, so the last is still the one the rise rule names)
          }
          // an effect held before with more turns left than at the last look: applied again, or lengthened by another
          // skill. Looked for whenever no stack count changed (B104, drafts-3: Mischievous lengthens one debuff in the
          // same moment another is gained, so a gain no longer hides it); the gain is said first. The line goes
          // through the table's "record" point (kind "renew", record: the renewed names), where a handler may add a
          // cause ("Brute: Poison renewed, Mischievous").
          if (cnt.length == 0) {
            var nd = tba_fxDurList(o); var od = tba_fxDurs[at].copy(); var fresh = []; var di = 0;
            while (di < nd.length && di < now.length) { var oj = oldNames.indexOf(now[di]); if (oj >= 0 && oj < od.length) { if (nd[di] > od[oj] && fresh.indexOf(now[di]) < 0) fresh.push(now[di]); oldNames[oj] = null; } di++; }
            var sf = tba_mechNames(fresh, "renew", o.character);
            // (Q7-6: a renewed name whose entry has gainCause takes the same cause after "renewed": Bubo Burst on Brutes
            // already at full Plague, "Brute A: Plague renewed, Bubo Burst")
            var rcw = ""; for (rn in fresh) if (rcw == "" && tba_mf(tba_mech(rn), "gainCause") != null) rcw = tba_causeWords(tba_mf(tba_mech(rn), "gainCause"), o.character, rn);
            if (sf.length > 0) { if (gained.length > 0) tba_gainFlush(out); tba_cline(out, tba_mechRecord("renew", o.character, fresh, tba_fxWho(o) + ": " + sf.join(", ") + " renewed" + rcw)); }
          }
        }
        tba_fxDurs[at] = tba_fxDurList(o);
      }
    } else if (Reflect.field(o, "target") != null) {
      // the number object: one hit, heal or miss, at the moment its number appears on screen
      lastOwner = o.target;
      // (2026-12-03) the first number of a strike says every hit of it already recorded; the rest say nothing more (STRIKES)
      if (tba_verbosity >= 2 && (o.target == null || o.target.isDummy != true)) tba_strikeNumber(out, o);
    }
  }
  tba_gainFlush(out);
  0;
};
// a fighter carrying an effect that turns hits back: Dome Shield, Ward, or the plain reflect picture on its row
tba_reflects = function(c) {
  var r = false;
  if (c != null && c.isDummy != true) {
    for (n in tba_fxList(c.battleEffects)) if (tba_mechGet(n, "reflects", false) == true) r = true;      // Dome Shield, Ward (mechanics.hx)
    for (st in tba_iconSets(c)) if (st[3] != null && Std.string(Reflect.field(st[3], "frameName")) == "ei_reflect.png") r = true;
  }
  r;
};
// one number's line. The attacker is named on a miss, so it is plain who missed whom.
tba_dmgTrace = null;      // dev: set to [] through the bridge to note each number's source and cause fields
tba_dmgLine = function(d, t) {
  var who = t == null || t.isDummy == true ? "Empty place" : tba_name(t);
  var ty = Std.string(d.type); var v = Std.string(Math.round(d.value)); var line = "";
  var src = Reflect.field(d, "source");
  if (tba_dmgTrace != null) tba_dmgTrace.push(who + " " + ty + " " + v + " src=" + (src == null ? "null" : tba_name(src)) + " redirect=" + Std.string(Reflect.field(d, "isRedirect")) + " skill=" + (Reflect.field(d, "skill") == null ? "null" : Std.string(d.skill.get_name())) + " effect=" + (Reflect.field(d, "effect") == null ? "null" : tba_cn(Reflect.field(d, "effect"))) + " parent=" + (Reflect.field(d, "parent") == null ? "null" : "set") + " otype=" + Std.string(Reflect.field(d, "originalType")) + " direct=" + Std.string(Reflect.field(d, "isDirect")) + " flag=" + Std.string(Reflect.field(d, "flag")) + " turns=" + Std.string(Reg.getBattleState() == null ? -1 : Reg.getBattleState().battleTurns.length) + "/" + Std.string(tba_lastTurns) + " lastActor=" + tba_name(tba_lastActor) + " lastSkill=" + (tba_lastSkill == null ? "null" : Std.string(tba_lastSkill.get_name())) + " lastTarget=" + tba_name(tba_lastTarget));
  if (d.didMiss == true || ty == "Miss") line = (src != null && src != t && src.isDummy != true) ? tba_name(src) + " misses " + who : who + ": miss";
  else if (ty == "Blocked" || d.wasBlocked == true) line = who + ": blocked";
  else if (ty == "Healing") line = who + " heals " + v;
  else if (ty == "MPHealing") line = who + " regains " + v + " MP";
  else if (ty == "MP") line = who + " loses " + (StringTools.startsWith(v, "-") ? v.substr(1) : v) + " MP";      // (a number made from an MP change carries it negative: Extinguished Soul's "-50"; Q7-5)
  // (2026-12-06, owner: a critical hit is "crit" in the mod's own words; "critical" alone is the kneel, "Wolf C critical.")
  else line = who + " takes " + v + (ty == "Physical" ? "" : " " + ty) + (d.didCrit == true ? ", crit" : "");
  // a hit turned back by the one it was aimed at (Dome Shield, Ward): it carries the skill just used, lands on the
  // user's side (the user too, or an empty place there), not on the fighter the skill was aimed at, which stands
  // on the other side and carries a reflecting effect. A brief word says so. (The number's source is empty for
  // these; its skill is not.)
  var b = Reg.getBattleState(); var dsk = Reflect.field(d, "skill");
  if (b != null && dsk != null && tba_lastSkill != null && tba_lastActor != null && tba_lastTarget != null && t != null && t != tba_lastTarget && ty != "Healing" && ty != "MPHealing" && Std.string(dsk.get_name()) == Std.string(tba_lastSkill.get_name()) && tba_reflects(tba_lastTarget)) {
    var ts = t.isDummy == true ? (b.team1.indexOf(t) >= 0 ? 1 : (b.team2.indexOf(t) >= 0 ? 2 : 0)) : tba_teamOf(b, t);
    if (ts != 0 && ts == tba_teamOf(b, tba_lastActor) && tba_teamOf(b, tba_lastTarget) != ts) line += ", reflected";
  }
  var refl = StringTools.endsWith(line, ", reflected");
  // S60 (Q7-6): the effect that turned it, after the word: "Leon takes 60, reflected, Ward" (a table entry with
  // `reflects` on the fighter it was aimed at; the plain reflect picture names nothing)
  if (refl) { var rfw = tba_entryOn(tba_lastTarget, "reflects", true); if (rfw != "") line += ", " + rfw; }
  var cz = tba_causeOf(d, b);
  if (cz != "" && d.didMiss != true && ty != "Miss") line += ", " + cz;
  // S09 (Q7-6): a hit the game nullified names the shield the fighter holds: "William: blocked, Shadow Driver, Block"
  if ((ty == "Blocked" || d.wasBlocked == true) && d.didMiss != true && t != null && t.isDummy != true) { var bsn = tba_entryOn(t, "shields", true); if (bsn != "" && bsn != cz) line += ", " + bsn; }
  line += tba_numberExtra(d, t, ty, b, cz, refl);
  tba_mechRun("number", tba_mechOfSkill(dsk), {who: t, number: d, skill: dsk}, line);
};
// what a number's own cause does not say (S12, S14, S17), as words after commas, or "".
// S12, a cost: damage or MP lost by a fighter to a skill of its own side, its own or an ally's, is named even when
// it is the skill just announced ("Caleb takes 40 Dark, Darkblade"; "Leon takes 120, Bloodlet by Ambroise"); a
// hit turned back (", reflected") is not a cost.
// S14, a conversion: a number whose type is not the type it was dealt as (Damage.originalType) says the type it
// came from ("from Fire"; not for MP) and the converting skill or effect the fighter holds (a table entry with
// "converts": "Emmy loses 40 MP, Runed Vestments").
// S17, a heal cut or nullified (a heal of 0, or one the game marks reduced): the effect or skill the fighter holds
// whose entry has "cutsHealing" ("Edgard heals 0, Bloodline").
tba_numTrace = null;      // dev: set to [] through the bridge to note each number's type and original type
tba_numberExtra = function(d, t, ty, b, cz, refl) {
  var r = ""; var dsk = Reflect.field(d, "skill"); var nm = dsk == null ? null : dsk.get_name();
  var named = nm != null && Std.string(nm) != "" && Std.string(nm) != "null";
  var heal = ty == "Healing" || ty == "MPHealing"; var hit = d.didMiss != true && ty != "Miss" && ty != "Blocked";
  var ot = Reflect.field(d, "originalType"); var ots = ot == null ? "" : Std.string(ot);
  if (tba_numTrace != null) tba_numTrace.push((t == null ? "?" : tba_name(t)) + " " + ty + " " + Std.string(Math.round(d.value)) + " otype=" + ots + " skill=" + (named ? Std.string(nm) : "-") + " user=" + (dsk == null || Reflect.field(dsk, "character") == null ? "-" : tba_name(dsk.character)) + " reduction=" + Std.string(Reflect.field(d, "reduction")) + " blocked=" + Std.string(Reflect.field(d, "wasBlocked")) + " absorbed=" + Std.string(Reflect.field(d, "absorbed")));
  // (2026-12-06: not for a number whose cause was left out as the announced skill's echo, C5 in tba_causeOf: a Counter's
  // hit or a share of the announced strike moved onto another fighter is no cost, and was never called one while the
  // echo was said)
  if (named && cz == "" && !tba_causeEcho && !heal && hit && !refl && t != null && b != null && t.isDummy != true) {
    var u = Reflect.field(dsk, "character");
    if (u != null && Reflect.field(u, "battleEffects") != null && tba_teamOf(b, u) != 0 && tba_teamOf(b, u) == tba_teamOf(b, t)) r += ", " + tba_mechCause(tba_mechOfSkill(dsk), Std.string(nm)) + (u != t ? " by " + tba_name(u) : "");
  }
  if (!heal && hit && t != null && ots != "" && ots != "null" && ots != ty) {
    var cv = tba_entryOn(t, "converts", false);
    if (ty != "MP") r += ", from " + ots;
    if (cv != "") r += ", " + cv;
  }
  // S11 (Q7-5): a share moved onto t (the game flags it Damage.isRedirect) from a fighter whose linking effect (an
  // entry with `link`: Protect, Support...) ties it to t names that fighter: "Leon takes 30, Protect for Harry".
  // (Dark Bond's share was not flagged when heard, Q7-1, and stays "Lucien takes 31 Dark, Dark Bond".)
  if (!heal && hit && t != null && b != null && t.isDummy != true && Reflect.field(d, "isRedirect") == true) {
    // the linking effect the number itself names first (cz: "Dark Bond"), then any (Q7-5: heard "Minerva takes 57 Dark,
    // Dark Bond, Protect for Leon" for a Dark Bond share while Leon also protected her)
    var fw = ""; var pass = 0; var czLink = cz != "" && tba_mf(tba_mech(cz), "link") != null;
    while (pass < (czLink ? 1 : 2) && fw == "") {
      for (x in tba_fighters(b)) if (fw == "" && x != t && x.battleEffects != null) for (xn in tba_fxList(x.battleEffects)) if (fw == "" && tba_mf(tba_mech(xn), "link") != null && tba_linkPartner(x, xn) == t) {
        var xw = tba_mechCause(tba_mech(xn), xn);
        if (pass == 1 || (cz != "" && cz == xw)) fw = cz == xw ? " for " + tba_name(x) : ", " + xw + " for " + tba_name(x);
      }
      pass++;
    }
    r += fw;
  }
  // S09: a hit the game marks reduced (Damage.reduction above 0) on a fighter holding a shield ("shields" entries):
  // the shield is named as what took the rest ("Leon takes 20, Holy Shield"). Its loss when it breaks is said as before.
  var red = Reflect.field(d, "reduction");
  // (Q7-6: the amount left is not added: the battle screen draws none at the hit, and the icon description lags the
  // hit, heard "William: blocked, Shadow Driver, Block, 4 left." while it was 2; the status screen reads the live
  // description, S01)
  if (!heal && hit && t != null && red != null && red > 0) { var shn = tba_entryOn(t, "shields", true); if (shn != "" && r.indexOf(shn) < 0 && cz != shn) r += ", " + shn; }
  // (Q7-4: also a heal the game scales down, Damage.multiplier below 1, Damage.addMultiplier: Cerean DNA)
  var hmul = Reflect.field(d, "multiplier");
  if (ty == "Healing" && t != null && (Math.round(d.value) == 0 || (Reflect.field(d, "reduction") != null && d.reduction > 0) || (hmul != null && hmul > 0 && hmul < 0.999))) { var hc = tba_entryOn(t, "cutsHealing", false); if (hc != "") r += ", " + hc; }
  r;
};
// the cause words of the first effect, then skill or trait (not with fxOnly), fighter c holds whose table entry
// has the field set, or ""
// (every call passes all three arguments: the interpreter refuses a call with fewer, and S21's turn line, S14's
// converter and S17's heal cut had silently stopped, "Caleb heals 65null." heard in Q7-5)
tba_entryOn = function(c, field, fxOnly) {
  var r = "";
  if (c != null && c.battleEffects != null) for (n in tba_fxList(c.battleEffects)) if (r == "" && tba_mechGet(n, field, false) == true) r = tba_mechCause(tba_mech(n), n);
  if (r == "" && fxOnly != true && c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (r == "" && s != null) { var se = tba_mechOfSkill(s); if (tba_mf(se, field) == true) r = tba_mechCause(se, Std.string(s.get_name())); }
  r;
};
// the cause of a number (S05): the name of the skill the number carries, said when the number does not come
// straight from the action just announced: no action has been announced in this turn yet (regeneration and
// ticks at a turn's start), the number's skill is not the announced one (an aura's heal, a rider, a place
// effect's tick), or the game marks the number as redirected (Dark Bond, a summon's share). A skill with no
// display name gives no cause.
tba_lastTurns = -1;
// (Q7-6) the moment of the last tick at a turn's start or end (a number the game flags): a gain or count that comes
// after the turn-end ticks is not the doing of the skill announced before them (Plaguebearer's spread at Ambroise's
// turn end had been named "Bubo Burst", heard)
tba_tickAt = 0;
// (2026-12-06, owner, C5) whether the last number worded had its cause left out because it only repeated the skill
// announced for this same strike (read by tba_numberExtra)
tba_causeEcho = false;
tba_causeOf = function(d, b) {
  var r = ""; var dsk = Reflect.field(d, "skill"); tba_causeEcho = false;
  // the game's DamageFlag: TurnEnd (a tick at a turn's start or end), Protect, Split, Added, Counter. (2026-12-02) Added
  // marks a skill's added hit (Frozen Kick's Ice part, AddedDamageSkill) or an effect's proc on being hit (Frostbite),
  // which is no tick: the Ice hit of the kick, said alone once the summed number was split, had been named "Frozen Kick"
  var fl = Reflect.field(d, "flag"); if (fl != null && Std.string(fl) == "Added") fl = null;
  if (fl != null) tba_tickAt = FlxG.game.ticks;
  var nm = dsk == null ? null : dsk.get_name();
  if (nm != null && Std.string(nm) != "" && Std.string(nm) != "null") {
    var fresh = b != null && tba_lastSkill != null && b.battleTurns.length == tba_lastTurns;
    var me = tba_mechOfSkill(dsk);
    // C5 (owner, 2026-12-05 night): no cause word that repeats the skill announced for this same strike. A number the
    // game flags (Counter, Protect, Split) or moves (isRedirect) had been named even when it carried the announced skill:
    // "Wolf B takes 38, critical hit, Counter." after "Wensho: Counter on Wolf B"; "Leon takes 21, Big Slam, Protect for
    // Wensho." after "Giant Blob: Big Slam on Lydia". Now "Wolf B takes 38, crit." and "Leon takes 21, Protect for
    // Wensho." A tick at a turn's start or end (TurnEnd) is no part of the strike and keeps its cause, as does an entry
    // with alwaysCause.
    var echo = fresh && Std.string(tba_lastSkill.get_name()) == Std.string(nm) && (fl == null || Std.string(fl) != "TurnEnd") && tba_mf(me, "alwaysCause") != true;
    if (echo && (fl != null || Reflect.field(d, "isRedirect") == true)) tba_causeEcho = true;
    if (!echo && (!fresh || fl != null || Std.string(tba_lastSkill.get_name()) != Std.string(nm) || Reflect.field(d, "isRedirect") == true || tba_mf(me, "alwaysCause") == true)) r = tba_mechCause(me, Std.string(nm));
  }
  r;
};
// the hits behind one number on screen. The game draws hits that land on a fighter together as one summed
// number; the battle's records keep each hit. When the number is the sum of two or more of the fighter's
// records not yet said, those records are said one by one (owner ruling: live speech gives individual hits).
// (2026-12-02) The game sums only hits of one damage type into a number (CharacterActor.addDamage keeps one pending
// number per type), so only the fighter's records of the same type as the number are looked at, and only those are done
// with once it is matched. Frozen Kick's Physical hit had been matched first and had taken Frostbite's earlier Ice
// proc away with it, so the Ice number that summed the proc and the Ice hit of the kick was said whole and credited to
// the proc: "Acolyte A takes 164." then "Acolyte A takes 174 Ice, Frostbite."
tba_hitsOf = function(o) {
  var r = [o]; var t = o.target; var want = Math.round(o.value); var oty = Std.string(o.type);
  var idx = []; var k = 0;
  while (k < tba_dmgRecs.length) { if (tba_dmgRecs[k][0] == t && Std.string(tba_dmgRecs[k][1].type) == oty) idx.push(k); k++; }
  var single = -1; for (j in idx) if (single < 0 && Math.round(tba_dmgRecs[j][1].value) == want) single = j;
  var used = [];
  if (single >= 0) used.push(single);
  else if (o.didMiss != true && want > 0) {
    var s = 0;
    while (s < idx.length && used.length == 0) {
      var sum = 0; var e = s; var run = [];
      while (e < idx.length && sum < want) { sum += Math.round(tba_dmgRecs[idx[e]][1].value); run.push(idx[e]); e++; }
      if (sum == want && run.length > 1) { used = run; r = []; for (u in run) r.push(tba_dmgRecs[u][1]); }
      s++;
    }
  }
  // the matched records, and any of this fighter's records of the same type older than them, are done with
  if (used.length > 0) { var last = used[used.length - 1]; var keep = []; var m = 0; while (m < tba_dmgRecs.length) { var mr = tba_dmgRecs[m]; if (!(mr[0] == t && m <= last && Std.string(mr[1].type) == oty)) keep.push(mr); m++; } tba_dmgRecs = keep; }
  r;
};

// the drone whose battery ran out: the game shows "Power Down" with no name (the drone acting, or the only drone)
tba_powerDownWho = function(b) {
  var r = ""; var sc = b.selectedCharacter; var ds = Reflect.field(b, "drones");
  if (sc != null && tba_cn(sc).indexOf("Drone") >= 0) r = tba_name(sc);
  else if (ds != null) { var live = []; for (d in ds) if (d != null && d.isDead != true) live.push(d); if (live.length == 1) r = tba_name(live[0]); }
  r;
};
// the boss whose banner names a new face (Sin's seven faces: the "banner:" entries with face, mechanics.hx), or null
tba_faceOwner = function(b) {
  var r = null; var bn = b.skillNameChrome != null ? tba_trim(tba_lt(b.skillNameText)) : "";
  var isFace = tba_mechGet("banner:" + bn, "face", false) == true;
  if (isFace) for (c in b.team2) if (r == null && c != null && c.isDummy != true && c.battleEffects != null && c.battleEffects.effects != null)
    for (e in c.battleEffects.effects) if (e != null && e.skill != null && (tba_cn(e.skill).toLowerCase().indexOf("ofsin") >= 0 || tba_cn(e).toLowerCase().indexOf("ofsin") >= 0 || Std.string(e.skill.get_name()) == "Faces of Sin")) r = c;
  // (failing the trait, the boss of that class)
  if (r == null && isFace) for (c in b.team2) if (r == null && c != null && c.isDummy != true && c.isDead != true && tba_cn(c).toLowerCase().indexOf(".sinboss") >= 0) r = c;
  r;
};
// a hero panel's "HP" or "MP" value as it will settle: the panel counts up or down to the hero's stored value
// after regeneration or a cost, so the stored value is spoken in the panel's own "now/most" form
tba_settled = function(c, nm, shown) {
  var r = shown; var sl = shown.indexOf("/");
  if (c != null && sl > 0) {
    var cur = nm == "HP" ? c.hp : c.mp; var most = nm == "HP" ? c.maxHP() : c.maxMP();
    if (cur != null && most != null) r = Std.string(Math.round(cur)) + "/" + Std.string(Math.round(most));
  }
  r;
};
// S24 (Q7-4): channelled skills. The game marks a channelling fighter (BattleAI.isChanneling(), seen live for the
// Angel's Safeguard: true from the record on, the Angel's turns skipped meanwhile); the channelled record is its own
// effect with turns, tied to the target (Safeguard, 3 turns, targetCharacter Leon). Said when it starts: "Asariel
// channels Safeguard on Leon, 3 turns"; when the mark goes while the record still had more than one turn: "Asariel's
// channel broken, Safeguard". A channel that runs out says nothing more: its landing is its own record or number.
tba_chanWho = []; tba_chanWhat = [];
tba_chanCheck = function(out, b) {
  if (b.postBattle == true) { tba_chanWho = []; tba_chanWhat = []; }
  else for (c in tba_fighters(b)) {
    var ai = Reflect.field(c, "battleAI"); var on = false;
    if (ai != null) { try { on = ai.isChanneling() == true; } catch (e:Dynamic) { on = false; } }
    var at = tba_chanWho.indexOf(c);
    if (on) {
      // which record is the channel (Q7-5, heard wrong: "Brute channels Ancient Rage" after Gather Shadows, "Brute
      // channels Doom Prophecy" for the Guru's doom on it): only the fighter's own skill's timed records count; one
      // flagged "channeling" first, then one tied to another fighter, then the latest
      var nm = ""; var tn = -1; var tg = null; var rank = 0;
      if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && Reflect.field(e.skill, "character") == c) {
        var dt = Reflect.field(e, "durationTurns"); var tc = Reflect.field(e, "targetCharacter");
        var rk = Reflect.field(e, "channeling") == true ? 3 : (tc != null && tc != c ? 2 : 1);
        if (dt != null && dt > 0 && rk >= rank) { rank = rk; nm = Std.string(e.skill.get_name()); tn = dt; tg = tc != null && tc != c ? tc : null; }
      }
      if (at < 0) {
        tba_chanWho.push(c); tba_chanWhat.push([nm, tn]);
        if (nm != "" && tba_verbosity >= 2) tba_cline(out, tba_name(c) + " channels " + tba_mechSay(tba_mech(nm), nm) + (tg != null ? " on " + tba_name(tg) : "") + ", " + tn + (tn == 1 ? " turn" : " turns"));
      } else if (nm != "" && nm == tba_chanWhat[at][0]) tba_chanWhat[at] = [nm, tn];      // (the channel's own record only: Q7-5 heard "Brute's channel broken, Ancient Rage" as Gather Shadows ended)
    } else if (at >= 0) {
      var w = tba_chanWhat[at];
      if (w[1] > 1 && c.isDead != true && tba_verbosity >= 2) tba_cline(out, tba_name(c) + "'s channel broken" + (w[0] != "" ? ", " + tba_mechSay(tba_mech(w[0]), w[0]) : ""));
      tba_chanWho.splice(at, 1); tba_chanWhat.splice(at, 1);
    }
  }
  0;
};
// S21: a hero the game plays itself (canControl false: Keekuko's Own Tempo, seen live) gets no action menu, so its
// turn has no line; it is said when the turn comes to it: "Keekuko's turn, uncontrolled, Own Tempo" (the cause is a
// skill, trait or effect it holds whose table entry has "takesControl"). Summons and enemies are left as before, and
// so is auto battle: it marks every hero isCPU (seen live), which the game's own passives do not.
tba_ownTurnChar = null; tba_ownTurnCount = -1;
// S21 (Q7-6): a skipped turn. The game gives the turn to a fighter and, when canAct or canTakeTurn says no (BattleState's
// turn routine, read), passes it on with no record. The readers call neither (they only watch): the fighter the turn
// came to, in whose turn no skill record was made before the turn moved on, and who holds an effect or skill whose entry says
// `skipsTurn`, "skips the turn", with that as the cause: "Leon skips the turn, Bargain".
tba_skipWho = null; tba_skipAt = 0; tba_skipTurns = -1; tba_skipActed = false;
tba_skipCheck = function(out, b, sc) {
  if (tba_skipWho != null && sc != tba_skipWho) {
    var w = tba_skipWho; var acted = tba_skipActed;
    if (!acted && w.isDead != true && w.isDowned != true && b.postBattle != true && tba_fighters(b).indexOf(w) >= 0) { var sw = tba_entryOn(w, "skipsTurn", false); if (sw != "" && tba_verbosity >= 2) tba_cline(out, tba_name(w) + " skips the turn, " + sw); }
    tba_skipWho = null;
  }
  if (sc != null && sc != tba_skipWho && (tba_skipWho == null)) { tba_skipWho = sc; tba_skipAt = FlxG.game.ticks; tba_skipTurns = b.battleTurns.length; tba_skipActed = false; }
  0;
};
tba_ownTurn = function(out, b) {
  var sc = b.selectedCharacter;
  tba_skipCheck(out, b, sc);
  if (sc != null && (sc != tba_ownTurnChar || b.battleTurns.length != tba_ownTurnCount)) {
    tba_ownTurnChar = sc; tba_ownTurnCount = b.battleTurns.length;
    var ai = Reflect.field(sc, "battleAI"); var ctl = true;
    if (ai != null && sc.isDummy != true && sc.isSummoned != true && tba_teamOf(b, sc) == 1 && b.postBattle != true && Reflect.field(sc, "isCPU") != true) { try { ctl = ai.canControl(); } catch (e:Dynamic) { ctl = true; } }
    if (ctl == false) { var cw = tba_entryOn(sc, "takesControl", false); tba_cline(out, tba_name(sc) + "'s turn, uncontrolled" + (cw == "" ? "" : ", " + cw)); }
    // S38 (Q7-4): a timed summon's or a drone's own turn says the turns it has left, the same count its host's
    // status line gives (the summoning effect's turns, the drone's battery): "Nurse, 3 turns left"
    else if (sc.isDummy != true && b.postBattle != true && (sc.isSummoned == true || tba_cn(sc).indexOf("Drone") >= 0) && tba_verbosity >= 2) {
      var left = tba_summonTurns(sc, tba_cn(sc).indexOf("Drone") >= 0);
      if (left != "") tba_cline(out, tba_name(sc) + ", " + left);
    }
  }
  0;
};
// a hero's turn: said when the action menu takes the selection for a new turn; HP and MP as the hero's name panel shows them
tba_battleTurn = function(out, b) {
  var ac = b.actionChrome; var ch = b.selectedCharacter;
  if (ac != null && ac.hasInputFocus && ac.exists && ch != null && Reg.getBottomLevelState() == b && (ch != tba_turnChar || b.battleTurns.length != tba_turnCount)) {
    // the same hero's menu again straight after a bonus action of its own: the turn goes on (census S34 wording)
    var cont = ch == tba_turnChar && tba_lastActor == ch && tba_lastSkill != null && Reflect.field(tba_lastSkill, "isBonusAction") == true;
    tba_turnChar = ch; tba_turnCount = b.battleTurns.length;
    // (2026-12-06: a "lead" part, compose.cpp: its state words follow after a comma, "Leon's turn continues, no honor")
    var rec = ["I", "turn", "lead", tba_name(ch) + (cont ? "'s turn continues" : "'s turn"), ""];
    if (tba_hpOnHighlight && !cont) for (nc in b.nameChromes) {
      var ls = tba_gather(nc, [], 0); var mine = false;
      for (l in ls) if (tba_lt(l) == ch.name) mine = true;
      // the panel's labels come as value then name ("675/675", "HP"); spoken name first, and the value as it
      // will settle (the panel may still be counting after regeneration or a cost)
      if (mine) { var i = 0; while (i + 1 < ls.length) { if (tba_lt(ls[i + 1]) == "HP" || tba_lt(ls[i + 1]) == "MP") { rec.push("label"); rec.push(tba_lt(ls[i + 1]) + " " + tba_settled(ch, tba_lt(ls[i + 1]), tba_lt(ls[i]))); rec.push(""); } i += 2; } }
    }
    if (!cont && tba_critShown(ch)) { rec.push("state"); rec.push("critical"); rec.push(""); }
    for (cw in tba_counterWords(b, ch)) { rec.push("state"); rec.push(cw); rec.push(""); }      // the class counter the game shows beside the hero now
    for (mw in tba_mechStates("turn", ch)) { rec.push("state"); rec.push(mw); rec.push(""); }      // the mechanics table's words for the turn line
    tba_counterNote(ch);
    if (tba_toPending != "") { rec.push("word"); rec.push(tba_toPending); rec.push(""); tba_toPending = ""; }
    out.push(rec);
    tba_focus = null;      // the action menu's option follows, said afresh
  }
  0;
};

// S53 (Q7-5): the Instability meter moved by an enemy. The meter is drawn all battle and rises by itself as turns
// pass, inside the enemies' turns too, which is not news (the I key says it; "Instability 11%, Fight" was heard on
// the first try). A change in the same battle turn as an enemy's skill announced in the last three seconds whose
// table entry has `instability` (Carnage, Madness, the enemy Break techs) is that skill's doing, said once the
// drawn number has settled, as drawn: "Instability 45%, Carnage."
tba_instabB = null; tba_instabLast = null; tba_instabCause = ""; tba_instabAt = 0;
tba_instabCheck = function(out, b) {
  var ic = b.instabilityCounter; var v = ic == null || ic.valueLabel == null ? null : tba_lt(ic.valueLabel); var now = FlxG.game.ticks;
  if (tba_instabB != b) { tba_instabB = b; tba_instabLast = v; tba_instabCause = ""; }
  else if (v != null && v != tba_instabLast) {
    tba_instabLast = v; tba_instabAt = now;
    if (tba_lastSkill != null && tba_lastActor != null && tba_mf(tba_mechOfSkill(tba_lastSkill), "instability") == true && tba_teamOf(b, tba_lastActor) == 2 && b.battleTurns.length == tba_lastTurns && now - tba_lastSkillAt < 3000) tba_instabCause = tba_mechCause(tba_mechOfSkill(tba_lastSkill), Std.string(tba_lastSkill.get_name()));
  }
  if (tba_instabCause != "" && v != null && now - tba_instabAt >= 600) { tba_cline(out, tba_lt(ic.nameLabel) + " " + v + ", " + tba_instabCause); tba_instabCause = ""; }
  0;
};

// S56 (Q7-5): a battle effect of the place (the encounter's battle_effects: Draining Cloud, Freezing Wind,
// Radioactive Sludge, Searing Heat, Strange Moonlight; their skills are timegame.skills.map.*) is said once per
// battle, early, with the game's own description: "Draining Cloud: Causes MP damage after every turn." Its gains at
// the opening are not news, as for every opening effect; its ticks name it (S05).
tba_placeB = null; tba_placeSaid = [];
// who holds a place's effect named pn as its line is said: "everyone" (every fighter on the field), "the party" or "the
// enemy party" (all of one side and none of the other), else their names
tba_placeWho = function(b, pn) {
  var all = tba_fighters(b); var has = []; var s1 = 0; var s2 = 0; var n1 = 0; var n2 = 0;
  for (c in all) {
    var side = tba_teamOf(b, c); if (side == 1) n1++; else if (side == 2) n2++;
    var got = false; if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (!got && e != null && e.skill != null && Std.string(e.skill.get_name()) == pn && StringTools.startsWith(tba_cn(e.skill), "timegame.skills.map.")) got = true;
    if (got) { has.push(c); if (side == 1) s1++; else if (side == 2) s2++; }
  }
  var r = "";
  if (has.length > 0 && has.length == all.length) r = "everyone";
  else if (s1 > 0 && s1 == n1 && s2 == 0 && has.length == s1) r = "the party";
  else if (s2 > 0 && s2 == n2 && s1 == 0 && has.length == s2) r = "the enemy party";
  else { var nms = []; for (h in has) nms.push(tba_name(h)); r = nms.join(", "); }
  r;
};
tba_placeCheck = function(out, b) {
  if (tba_placeB != b) { tba_placeB = b; tba_placeSaid = []; }
  // (Q7-6: no "first turns only" test: at the first hero turn battleTurns already holds 9 entries, seen live, so the old
  // test "fewer than 3" never passed and the line never came; the list said once per battle keeps it to one)
  for (c in tba_fighters(b)) if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && StringTools.startsWith(tba_cn(e.skill), "timegame.skills.map.")) {
    var pn = Std.string(e.skill.get_name());
    if (tba_placeSaid.indexOf(pn) < 0) {
      tba_placeSaid.push(pn); var pd = "";
      try { pd = Std.string(e.skill.get_description()); } catch (ex:Dynamic) { pd = ""; }
      pd = pd == null || pd == "null" ? "" : StringTools.trim(pd);
      // (Q7-6: get_description() gave nothing for Draining Cloud, heard "Draining Cloud."; the icon row's own description
      // of the effect is read instead when there is one)
      if (pd == "") for (st in tba_iconSets(c)) if (pd == "" && st[0] != null && Std.string(st[0]) == pn && st[2] != null) pd = StringTools.trim(Std.string(st[2]));
      pd = StringTools.replace(pd, "SkillType.", "");      // (the raw description keeps the type marker the screen draws as a picture: heard "Take SkillType.MP damage")
      // (2026-12-06, owner: a field effect at the opening in one line, who holds it, its gains left out of the gain
      // lines, tba_placeOpening: "Draining Cloud on everyone: Take MP damage after every turn.")
      if (tba_verbosity >= 2) { var pw = tba_placeWho(b, pn); tba_cline(out, pn + (pw == "" ? "" : " on " + pw) + (pd == "" ? "" : ": " + pd)); }
    }
  }
  // (Q7-8, S56's remainder: "Heat Wave present.") A fighter of the place's own party (the encounter's map_party: the
  // Heat Wave of the Magma Beast's and the Fire Spirit's battles, the Obelisk, the Tesla Coil) stands drawn at its
  // spawn point off the battle line, in b.mapTeam, in no team; it is said once per battle as present. The finale's
  // Xendros, in the map party during phases 1 to 5, is left to bespoke/villain.hx (VillainPhases).
  var mt = Reflect.field(b, "mapTeam");
  if (mt != null) for (mc in mt) if (mc != null && mc.isDummy != true && tba_placeSaid.indexOf(mc) < 0) {
    var vph = false; if (Reflect.field(mc, "allSkills") != null) for (vs in mc.allSkills()) if (vs != null && tba_shortCn(vs) == "VillainPhases") vph = true;
    tba_placeSaid.push(mc);
    if (!vph) tba_cline(out, tba_name(mc) + " present");
  }
  0;
};

// ---- STRIKES (owner, 2026-12-03: "coalesce identical strings in combat output ... say the damage, x times, and give
// differing damage outputs their own string"; "start at the first number, per strike"; output tied to events, never to
// delays; the same event always says the same lines). Read: the game writes the record of every hit when the skill
// strikes (Character.addDamage, Character.hx lines 2075 to 2116: the record at once through BattleState.addAction; the
// number after the hit's delay, through CharacterActor.addDamage and Damage.createBattleDamage, whose hook brings each
// number here). Flurry, Gatling Laser (Unload.shootTarget) and nearly every multi-hit skill write all their hits in one
// call; Missile Barrage and Missile Pod write each missile's hit as it is fired (a timer per missile), and Leadstorm
// each War shot as a use of its own. So the first number drawn for hits not yet said is the first number of a strike:
// every hit recorded in this action and not yet said is said then, in the order the hits land (tba_landOrder: a rider
// after the hit that caused it), and a line said
// more than once among them is said once, where the first of its kind fell, with the count after it (Flurry's 120, 120,
// 95, 120 on Brute A: "Brute A takes 120, 3 times." then "Brute A takes 95."). The strike's later numbers are paired with
// its hits and say nothing more. The group is what the game recorded together, never what happens to share a frame:
// nothing else is merged, and two strikes never merge. The speech history keeps each line as said. Each strike,
// pairing, mismatch and undrawn hit is handed to the library as a "burstnote" control record, which only a dev build
// logs.
tba_burstWho = null; tba_burstB = null; tba_burstRecs = []; tba_saidRecs = []; tba_turnRecs = [];
tba_burstNote = function(out, kind, text) { out.push(["C", "burstnote", kind, text]); 0; };
// a hit for the dev notes: fighter, value, type
tba_recWords = function(r) { tba_name(r[0]) + " " + Std.string(Math.round(r[1].value)) + " " + Std.string(r[1].type) + (r[1].didMiss == true ? " miss" : ""); };
// ---- THE STRIKE'S WORDS (owner's rulings of 2026-12-05 night on the battle speech review, C1 and C2, and "every hit
// or as drawn", 2026-12-06). The hits of one strike ([damage, fighter] pairs, in landing order) are said as:
//   damage: one sentence per damage type, the fighters in the order their first hit lands, "takes" said once; each
//     fighter's numbers in landing order, its normal hits first and then its crits with their count: "Broodmother takes
//     42, 40, and 2 crits, 88, 91." A lone crit is "Wolf C takes 192, crit." The type is said after a fighter's first
//     number ("Broodmother takes 82 Fire, 93, 120, Melt Armor."), the cause and other words after its numbers. Two
//     fighters' numbers are never pooled: "Med Blob takes 108; Blue Blob 263; Dark Blob 122." A sentence holds six
//     numbers at most; the rest go on in the next. A number a fighter takes more than once (same type, crit and words)
//     is said once where it first fell, with its count (the 2026-12-03 ruling): "Brute A takes 120, 3 times, 95.". A
//     fighter's numbers of the same type with other words after them (a share it takes for another, a rider's cause)
//     are a sentence of their own: "Acolyte takes 50 Ice." then "Acolyte takes 44 Ice, Frostbite."; "Iana takes 89,
//     92; Leon 30." then "Leon takes 16, 3 times, 15, Protect for Claire.";
//   heals (C1, the Battle Log's form; heals only): one line per fighter, the total and each source's share, "Zane heals
//     124, Pray 25, Humility 99."; with one source, "Lydia heals 24, Humility." or, the announced skill's own, "Zane
//     heals 50.";
//   anything else (a miss, a block, an MP change, a line a table handler reworded) as its own line, a repeat once with
//     its count, as before.
// The pieces are said in the order their first hit lands. Every number is still said; only the sentences changed.
// As drawn (the setting combat_as_drawn at combat_verbosity 2 and 3, tba_asDrawn): the hits the game draws as one number over a fighter (tba_drawnGroups)
// are said as that number, then composed the same way: Wensho's Flurry on a Broodmother under Melt Armor, six punches
// and eighteen Melt Armor hits, is the six punches and "Broodmother takes 1770 Fire, Melt Armor."
//
// one hit's line taken apart: [kind, fighter, who, type, value, crit, words after the number, source, line, damage].
// kind "dmg": a hit, "X takes N[ Type][, crit]" and words after a comma; "heal": "X heals N", alone or with its
// source's name; "line": anything else, said as it is
tba_hitParts = function(d, t) {
  var ln = tba_dmgLine(d, t); var r = null;
  if (ln != null && ln != "") {
    var who = t == null || t.isDummy == true ? "Empty place" : tba_name(t);
    var ty = Std.string(d.type); var vn = Math.round(d.value); var v = Std.string(vn); var crit = d.didCrit == true;
    var dsk = Reflect.field(d, "skill"); var snm = dsk == null || tba_cn(dsk) == "String" ? null : dsk.get_name();
    var src = snm == null || Std.string(snm) == "" || Std.string(snm) == "null" ? "" : tba_mechCause(tba_mechOfSkill(dsk), Std.string(snm));
    var kind = "line"; var tail = "";
    var off = d.didMiss == true || ty == "Miss" || ty == "Blocked" || d.wasBlocked == true;
    if (!off && ty != "Healing" && ty != "MPHealing" && ty != "MP") {
      var head = who + " takes " + v + (ty == "Physical" ? "" : " " + ty) + (crit ? ", crit" : "");
      if (StringTools.startsWith(ln, head)) { var tl = ln.substr(head.length); if (tl == "" || StringTools.startsWith(tl, ", ")) { kind = "dmg"; tail = tl; } }
    }
    else if (!off && ty == "Healing") {
      var hh = who + " heals " + v;
      if (src != "" && (ln == hh || ln == hh + ", " + src)) { kind = "heal"; tail = ln.substr(hh.length); }
    }
    r = [kind, t, who, ty, vn, crit, tail, src, ln, d];
  }
  r;
};
// (as drawn) the parts' places grouped by the number the game draws for them. The game keeps one pending number per
// fighter and damage type and adds each later hit of that type into it, the value summed and a crit kept, unless the
// later hit carries skipGrouping, which is drawn alone (CharacterActor.addDamage, CharacterActor.hx 1167 to 1194;
// MODEL_BATTLE_LIVE.md, "Where the summing happens"). The hits are taken in the order the game wrote them (tba_turnRecs).
// A miss, block, MP change or reworded line is a group of its own.
tba_drawnGroups = function(parts) {
  var ord = []; var i = 0;
  while (i < parts.length) { var ri = tba_turnRecs.indexOf(parts[i][9]); var key = ri < 0 ? 100000 + i : ri; var at = ord.length; while (at > 0 && ord[at - 1][0] > key) at--; ord.insert(at, [key, i]); i++; }
  var groups = []; var open = [];
  for (od in ord) {
    var p = parts[od[1]]; var g = -1;
    if (p[0] == "dmg" || p[0] == "heal") {
      for (op in open) if (g < 0 && op[0] == p[1] && op[1] == p[3]) g = op[2];
      if (g >= 0 && Reflect.field(p[9], "skipGrouping") == true) g = -2;
    }
    if (g >= 0) groups[g].push(od[1]);
    else { groups.push([od[1]]); if (g == -1 && (p[0] == "dmg" || p[0] == "heal")) open.push([p[1], p[3], groups.length - 1]); }
  }
  groups;
};
// (as drawn) one drawn damage number's parts as one: the sum, a crit when any of them was, the words after the number
// when all share them, else each source's share in the Battle Log's form ("Broodmother takes 300 Fire, Flame Jet 120,
// Melt Armor 180")
tba_mergeParts = function(parts, g) {
  var f = parts[g[0]]; var r = f;
  if (g.length > 1) {
    var sum = 0; var crit = false; var same = true; var srcs = []; var subs = []; var named = true;
    for (k in g) {
      var p = parts[k]; sum += p[4]; if (p[5] == true) crit = true; if (p[6] != f[6]) same = false;
      var sn = p[6] == "" ? p[7] : p[6].substr(2); if (sn == "") named = false;
      var si = srcs.indexOf(sn); if (si < 0) { srcs.push(sn); subs.push(p[4]); } else subs[si] += p[4];
    }
    var tail = f[6];
    if (!same && named) { var ws = []; var j = 0; while (j < srcs.length) { ws.push(srcs[j] + " " + subs[j]); j++; } tail = ", " + ws.join(", "); }
    r = [f[0], f[1], f[2], f[3], sum, crit, tail, f[7], f[8], f[9]];
  }
  r;
};
// a piece said at the place of its first hit; the same words again add to its count
tba_segAdd = function(segs, at, text) {
  var found = -1; var j = 0; while (j < segs.length) { if (found < 0 && segs[j][1] == text) found = j; j++; }
  if (found >= 0) segs[found][2]++;
  else { var k = segs.length; while (k > 0 && segs[k - 1][0] > at) k--; segs.insert(k, [at, text, 1]); }
  0;
};
// C1: a fighter's heals of one strike (or, as drawn, one drawn number): the total, then each source's share when there
// are several; one source is named unless it is the announced skill's own heal
tba_healWords = function(ps) {
  var total = 0; var srcs = []; var subs = []; var own = [];
  for (p in ps) { total += p[4]; var si = srcs.indexOf(p[7]); if (si < 0) { srcs.push(p[7]); subs.push(p[4]); own.push(p[6] == ""); } else { subs[si] += p[4]; if (p[6] != "") own[si] = false; } }
  var r = ps[0][2] + " heals " + Std.string(total);
  if (srcs.length == 1) { if (own[0] != true) r += ", " + srcs[0]; }
  else { var j = 0; while (j < srcs.length) { r += ", " + srcs[j] + " " + Std.string(subs[j]); j++; } }
  r;
};
// C2: the words of one fighter's numbers in a sentence (items: [first place, part, count]), after "takes"
tba_entryWords = function(items, ty, tail) {
  var tw = ty == "Physical" ? "" : " " + ty; var r = "";
  if (items.length == 1) { var it = items[0]; r = Std.string(it[1][4]) + tw + (it[1][5] == true ? ", crit" : "") + tail + (it[2] > 1 ? ", " + it[2] + " times" : ""); }
  else {
    var ns = []; var cs = []; var nc = 0; var typed = false;
    for (ia in items) if (ia[1][5] != true) { ns.push(Std.string(ia[1][4]) + (typed ? "" : tw) + (ia[2] > 1 ? ", " + ia[2] + " times" : "")); typed = true; }
    for (ib in items) if (ib[1][5] == true) { cs.push(Std.string(ib[1][4]) + (typed ? "" : tw) + (ib[2] > 1 ? ", " + ib[2] + " times" : "")); typed = true; nc += ib[2]; }
    var cw = cs.length == 0 ? "" : (nc == 1 ? cs[0] + ", crit" : Std.string(nc) + " crits, " + cs.join(", "));
    r = ns.join(", ") + (ns.length > 0 && cw != "" ? ", and " : "") + cw + tail;
  }
  r;
};
// C2: one sentence of a strike's numbers of one damage type (chunk: [first place, part, count], six at most, in the order
// they first land), each fighter (with its words after the number) once, in the order its first number lands
tba_dmgSentence = function(chunk) {
  var ents = [];      // [fighter, words after the number, name, type, items]
  for (it in chunk) {
    var p = it[1]; var e = null;
    for (x in ents) if (e == null && x[0] == p[1] && x[1] == p[6]) e = x;
    if (e == null) { e = [p[1], p[6], p[2], p[3], []]; ents.push(e); }
    e[4].push(it);
  }
  var r = ""; var n = 0;
  for (e2 in ents) { r += (n == 0 ? e2[2] + " takes " : "; " + e2[2] + " ") + tba_entryWords(e2[4], e2[3], e2[1]); n++; }
  r;
};
// a list of [first place, ...] in the order of first places (a repeat may have moved one earlier, as drawn)
tba_byFirst = function(l) { var r = []; for (x in l) { var at = r.length; while (at > 0 && r[at - 1][0] > x[0]) at--; r.insert(at, x); } r; };
// the lines of hits recorded together ([damage, fighter] pairs, in landing order): THE STRIKE'S WORDS above. Gives the
// lines said.
tba_sayHits = function(out, hits) {
  var parts = []; for (h in hits) { var hp = tba_hitParts(h[0], h[1]); if (hp != null) parts.push(hp); }
  var groups = [];
  if (tba_asDrawn == true) groups = tba_drawnGroups(parts);
  else { var gi = 0; while (gi < parts.length) { groups.push([gi]); gi++; } }
  var segs = []; var types = []; var buckets = []; var healKeys = []; var healParts = []; var healAt = []; var tails = [];
  for (g in groups) {
    var first = g[0]; for (gk in g) if (gk < first) first = gk;
    var p0 = parts[g[0]];
    if (p0[0] == "dmg") {
      // the damage numbers by type, a repeated number (same fighter, words, value and crit) counted where it first fell
      var dp = tba_asDrawn == true ? tba_mergeParts(parts, g) : p0;
      // (the sentence: its type, and which of this fighter's sets of words after the number in this type it is)
      var tn = 0; var tk = -1; var ti = 0; while (ti < tails.length) { var tv = tails[ti]; if (tv[0] == dp[1] && tv[1] == dp[3]) { if (tv[2] == dp[6]) tk = tn; tn++; } ti++; }
      if (tk < 0) { tails.push([dp[1], dp[3], dp[6]]); tk = tn; }
      var bkey = dp[3] + "#" + tk;
      var bi = types.indexOf(bkey); if (bi < 0) { types.push(bkey); buckets.push([]); bi = types.length - 1; }
      var bk = buckets[bi]; var found = -1; var j = 0;
      while (j < bk.length) { var bx = bk[j][1]; if (found < 0 && bx[1] == dp[1] && bx[6] == dp[6] && bx[4] == dp[4] && bx[5] == dp[5]) found = j; j++; }
      if (found >= 0) { bk[found][2]++; if (first < bk[found][0]) bk[found][0] = first; }
      else { var at = bk.length; while (at > 0 && bk[at - 1][0] > first) at--; bk.insert(at, [first, dp, 1]); }
    }
    else if (p0[0] == "heal") {
      // every hit: a fighter's heals together; as drawn: each drawn number's own
      var hk = tba_asDrawn == true ? g : p0[1]; var hi = healKeys.indexOf(hk);
      if (hi < 0) { healKeys.push(hk); healParts.push([]); healAt.push(first); hi = healKeys.length - 1; }
      for (hx in g) healParts[hi].push(parts[hx]);
      if (first < healAt[hi]) healAt[hi] = first;
    }
    else for (lx in g) tba_segAdd(segs, lx, parts[lx][8]);
  }
  for (bk1 in buckets) { var bk2 = tba_byFirst(bk1); var c = 0; while (c < bk2.length) { var ce = c + 6 > bk2.length ? bk2.length : c + 6; var chunk = bk2.slice(c, ce); tba_segAdd(segs, chunk[0][0], tba_dmgSentence(chunk)); c = ce; } }
  var hj = 0; while (hj < healKeys.length) { tba_segAdd(segs, healAt[hj], tba_healWords(healParts[hj])); hj++; }
  var said = [];
  for (s in segs) { var tx = s[2] > 1 ? s[1] + ", " + s[2] + " times" : s[1]; tba_cline(out, tx); said.push(tx); }
  said;
};
// the hits of list ([fighter, damage] pairs) that number o was drawn from: the same record, else one of the same
// fighter, type and value, else two or more in a row that sum to it (the game sums hits of one type into one number,
// CharacterActor.addDamage); their places in list, or []
tba_pairNumber = function(list, o) {
  var t = o.target; var want = Math.round(o.value); var oty = Std.string(o.type);
  var idx = []; var k = 0;
  while (k < list.length) { if (list[k][0] == t && Std.string(list[k][1].type) == oty) idx.push(k); k++; }
  var used = []; var single = -1;
  for (j in idx) if (single < 0 && list[j][1] == o) single = j;
  for (j in idx) if (single < 0 && Math.round(list[j][1].value) == want) single = j;
  if (single >= 0) used.push(single);
  else if (o.didMiss != true && want > 0) {
    var s = 0;
    while (s < idx.length && used.length == 0) {
      var sum = 0; var e = s; var run = [];
      while (e < idx.length && sum < want) { sum += Math.round(list[idx[e]][1].value); run.push(idx[e]); e++; }
      if (sum == want && run.length > 1) used = run;
      s++;
    }
  }
  used;
};
tba_recsWithout = function(list, used) { var r = []; var k = 0; while (k < list.length) { if (used.indexOf(k) < 0) r.push(list[k]); k++; } r; };
// a strike's hits in the order they land: each hit's own delay (Damage.delay, fixed when the hit is written), the
// game's record order between equal delays. A rider written inside the hit that caused it (a proc such as Frostbite's
// Ice, with a parent) is recorded before its cause but lands 0.05 s after it, so it is said after it; missiles written
// in reverse of their flight (Air Strike, Pie Gun) are said as they land (RECORD_CENSUS.md, classes 1 and 7)
tba_landOrder = function(recs) {
  var lo = [];
  for (r in recs) {
    var dl = Reflect.field(r[1], "delay"); var d = dl == null ? 0.0 : dl;
    // (at an equal delay a hit the game moved or added to another, Damage.parent or isRedirect, comes after the others:
    // Sleight of Hand's moved hit, written inside the dodged one with the same delay, had been said before the miss)
    var rk = Reflect.field(r[1], "parent") != null || Reflect.field(r[1], "isRedirect") == true ? 1 : 0;
    var at = lo.length; while (at > 0 && (lo[at - 1][0] > d || (lo[at - 1][0] == d && lo[at - 1][2] > rk))) at--;
    lo.insert(at, [d, r, rk]);
  }
  var res = []; for (x in lo) res.push(x[1]); res;
};
// number o paired with hits of its fighter and type said already and hits not yet said, together, in the order they
// were recorded this turn (tba_turnRecs); when the run holds hits not yet said, those are said and all are done with.
// The hits newly said, or []
tba_mixNumber = function(out, o) {
  var t = o.target; var oty = Std.string(o.type); var ord = [];
  for (r in tba_saidRecs) if (r[0] == t && Std.string(r[1].type) == oty) { var p = tba_turnRecs.indexOf(r[1]); if (p >= 0) { var at = ord.length; while (at > 0 && ord[at - 1][0] > p) at--; ord.insert(at, [p, r, true]); } }
  for (r in tba_dmgRecs) if (r[0] == t && Std.string(r[1].type) == oty) { var p2 = tba_turnRecs.indexOf(r[1]); if (p2 >= 0) { var at2 = ord.length; while (at2 > 0 && ord[at2 - 1][0] > p2) at2--; ord.insert(at2, [p2, r, false]); } }
  var lst = []; for (c in ord) lst.push(c[1]);
  var used = tba_pairNumber(lst, o); var fresh = []; var gone = [];
  for (u in used) { gone.push(ord[u][1]); if (ord[u][2] != true) fresh.push(ord[u][1]); }
  if (fresh.length > 0) {
    var ks = []; for (r in tba_saidRecs) if (gone.indexOf(r) < 0) ks.push(r); tba_saidRecs = ks;
    var kd = []; for (r in tba_dmgRecs) if (gone.indexOf(r) < 0) kd.push(r); tba_dmgRecs = kd;
    var hs = []; for (r in tba_landOrder(fresh)) hs.push([r[1], r[0]]);
    tba_sayHits(out, hs);
  }
  fresh;
};
// a volley's hits in the order its missiles were fired, each hit the game moved or added to another (Damage.parent,
// isRedirect: a Dark Bond share) after the hit recorded just after it, which is its cause (a rider is written inside
// the hit that causes it, before that hit's own record)
tba_fireOrder = function(recs) {
  var res = []; var wait = [];
  for (r in recs) {
    if (Reflect.field(r[1], "parent") != null || Reflect.field(r[1], "isRedirect") == true) wait.push(r);
    else { res.push(r); for (w in wait) res.push(w); wait = []; }
  }
  for (w in wait) res.push(w);
  res;
};
// the hits' delays for the dev notes, in hundredths of a second
tba_delayWords = function(recs) { var ws = []; for (r in recs) { var dl = Reflect.field(r[1], "delay"); ws.push(dl == null ? "?" : Std.string(Math.round(dl * 100) / 100)); } ws.join(" "); };
// ---- VOLLEYS (owner, 2026-12-03: Missile Barrage and Missile Pod wait for their last missile before their strike is
// spoken). Read (MissileBarrage.hx 46 to 120, MissilePod.hx 47 to 122; RECORD_CENSUS.md class 5): proc draws the number
// of missiles at random (FlxRandom.int, 8 to 12) into a local and starts one FlxTimer per missile, each 0.15 s after
// the one before, then an end timer; each missile's timer writes that missile's hit when it fires. The count is kept
// nowhere but in those timers, so it is read there: at the skill's record the global timer list is noted, and the
// missile timers are the timers started after it, all in one frame (one _timeCounter), whose times step on evenly
// (three or more). While any of them is still to fire, a number drawn for the volley says nothing (its missile is
// marked drawn), and the volley is looked at every frame. In the look where its last timer has run (owner,
// 2026-12-03: the volley speaks the moment its last missile fires), every missile written is said at once, in the
// order fired (a Dark Bond share after the hit that caused it), merged as any strike; the last missile's own hit, if
// it wrote one, is read in that same look, before. Whatever the last missile did (a hit, a miss, an empty place, 0
// damage, a fallen target) changes nothing: the timers, not the hits, are waited for. The next skill, the turn change
// and the battle's end still say a volley still held, and a key sends it to the speech history only (a key stops
// everything). If the timers are not found before the first missile is written, the volley is said strike by strike.
// Every step is a
// dev note ("burst volley: ...").
tba_volley = null;
tba_FlxTimer = Type.resolveClass("flixel.util.FlxTimer");
tba_timerList = function() {
  var mgr = tba_FlxTimer == null ? null : Reflect.field(tba_FlxTimer, "globalManager");
  var ts = mgr == null ? null : Reflect.field(mgr, "_timers");
  ts == null ? [] : ts;
};
// the missile timers among the timers started since the skill's record, or []
tba_volleyFind = function(snap) {
  var groups = []; var keys = [];
  for (t in tba_timerList()) if (t != null && snap.indexOf(t) < 0 && t.finished != true) {
    var tc = Reflect.field(t, "_timeCounter"); var k = tc == null ? -1 : Math.round(tc * 1000); var gi = keys.indexOf(k);
    if (gi < 0) { keys.push(k); groups.push([t]); } else groups[gi].push(t);
  }
  var best = [];
  for (g in groups) {
    var s = []; for (t in g) { var at = s.length; while (at > 0 && s[at - 1].time > t.time) at--; s.insert(at, t); }
    var i = 0;
    while (i + 1 < s.length) {
      var step = s[i + 1].time - s[i].time; var run = [s[i], s[i + 1]]; var j = i + 2;
      if (step > 0.001) { while (j < s.length && Math.abs(s[j].time - s[j - 1].time - step) < 0.001) { run.push(s[j]); j++; } if (run.length > best.length) best = run; }
      i++;
    }
  }
  best.length >= 3 ? best : [];
};
// the volley's missiles still to fire
tba_volleyLeft = function(v) { var n = 0; var lst = tba_timerList(); for (t in v.timers) if (t.finished != true && lst.indexOf(t) >= 0) n++; n; };
// a skill record: a volley skill's timer list noted, looked at again on the next frames until its timers are found
tba_volleyBegin = function(out, mx) {
  if (tba_mf(mx, "volley") == true) { var sn = []; for (t in tba_timerList()) sn.push(t); tba_volley = {snap: sn, timers: null, n: 0, drawn: [], looks: 0}; out.push(["C", "resync", "2"]); }
  0;
};
// once per look, after the records: the volley's timers looked for, until found or until a missile is written first
tba_volleyWatch = function(out) {
  var v = tba_volley;
  if (v != null && v.timers == null) {
    var f = tba_volleyFind(v.snap); v.looks++;
    if (f.length > 0) { v.timers = f; v.n = f.length; tba_burstNote(out, "volley", f.length + " missile timers found after " + v.looks + (v.looks == 1 ? " look" : " looks") + ", in steps of " + Std.string(Math.round((f[1].time - f[0].time) * 1000)) + " ms"); }
    else {
      var written = false; for (r in tba_dmgRecs) if (tba_burstRecs.indexOf(r[1]) >= 0) written = true;
      if (written) { tba_burstNote(out, "volley", "no missile timers found before the first missile was written; said strike by strike"); tba_volley = null; }
      else out.push(["C", "resync", "2"]);
    }
  }
  // the volley held: said whole in the look where its last missile's timer has run, else looked at again next frame
  else if (v != null && v.timers != null) {
    if (tba_volleyLeft(v) == 0) tba_volleyRelease(out, "its last missile firing", false);
    else out.push(["C", "resync", "2"]);
  }
  0;
};
// a number while missiles are still to fire: 1 held (its missile marked drawn), 2 a number of something else (said the
// usual way, the volley still held), 0 no volley held
tba_volleyHolds = function(out, o) {
  var v = tba_volley; var r = 0;
  if (v != null && v.timers != null && tba_volleyLeft(v) > 0) {
    var cand = []; for (x in tba_dmgRecs) if (tba_burstRecs.indexOf(x[1]) >= 0 && v.drawn.indexOf(x[1]) < 0) cand.push(x);
    var mm = tba_pairNumber(cand, o); for (u in mm) v.drawn.push(cand[u][1]);
    r = mm.length > 0 ? 1 : 2;
    if (r == 1) tba_burstNote(out, "volley", "held: " + tba_volleyLeft(v) + " of " + v.n + " missiles still to fire (" + Std.string(Math.round(o.value)) + " " + Std.string(o.type) + " drawn)");
  }
  r;
};
// the volley said whole at an event other than a number (why), or at a key into the history only (quiet)
tba_volleyRelease = function(out, why, quiet) {
  var v = tba_volley;
  if (v != null && v.timers != null) {
    var strike = []; var rest = [];
    for (r in tba_dmgRecs) { if (tba_burstRecs.indexOf(r[1]) >= 0) strike.push(r); else rest.push(r); }
    if (strike.length > 0) {
      tba_dmgRecs = rest;
      var hs = []; for (r in tba_fireOrder(strike)) { hs.push([r[1], r[0]]); if (v.drawn.indexOf(r[1]) < 0) tba_saidRecs.push(r); }
      if (quiet) { var tmp = []; tba_sayHits(tmp, hs); for (x in tmp) { if (x[1] == "combat") x[1] = "combat-unspoken"; out.push(x); } }
      else tba_sayHits(out, hs);
      tba_burstNote(out, "volley", "said whole at " + why + (quiet ? " (the history only)" : "") + ": " + strike.length + " missiles written of " + v.n + ", " + tba_volleyLeft(v) + " still to fire");
    }
  }
  tba_volley = null;
  0;
};

// a number drawn (o: one hit, a sum of hits, or a miss): its strike's lines, or nothing when they were said already
tba_strikeNumber = function(out, o) {
  var m = tba_pairNumber(tba_saidRecs, o);
  var act = (tba_lastActor == null ? "?" : tba_name(tba_lastActor)) + ", " + (tba_lastSkill == null || tba_cn(tba_lastSkill) == "String" ? "no skill" : Std.string(tba_lastSkill.get_name()));
  if (m.length > 0) { tba_saidRecs = tba_recsWithout(tba_saidRecs, m); tba_burstNote(out, "paired", act + ": " + m.length + (m.length == 1 ? " hit" : " hits") + " said with the strike drawn: " + Std.string(Math.round(o.value)) + " " + Std.string(o.type)); }
  else {
    var vh = tba_volleyHolds(out, o);      // (a volley still firing: VOLLEYS)
    var strike = []; var rest = []; var paired = vh == 1;
    if (vh == 0) for (r in tba_dmgRecs) { if (tba_burstRecs.indexOf(r[1]) >= 0) strike.push(r); else rest.push(r); }
    var vol = vh == 0 && tba_volley != null && tba_volley.timers != null;
    if (strike.length > 0) {
      tba_dmgRecs = rest;
      // (a volley in the order its missiles were fired; any other strike in the order its hits land)
      var landed = vol ? tba_fireOrder(strike) : tba_landOrder(strike); var moved = false; var si = 0; while (si < strike.length) { if (landed[si] != strike[si]) moved = true; si++; }
      var hs = []; for (r in landed) { hs.push([r[1], r[0]]); if (!vol || tba_volley.drawn.indexOf(r[1]) < 0) tba_saidRecs.push(r); }
      var said = tba_sayHits(out, hs);
      if (tba_saidRecs.length > 60) tba_saidRecs = tba_saidRecs.slice(tba_saidRecs.length - 60);
      var m2 = tba_pairNumber(tba_saidRecs, o);
      if (m2.length > 0) { tba_saidRecs = tba_recsWithout(tba_saidRecs, m2); paired = true; }
      tba_burstNote(out, "strike", act + ": " + strike.length + (strike.length == 1 ? " hit" : " hits") + " as " + said.length + (said.length == 1 ? " line" : " lines") + " at the first number (" + Std.string(Math.round(o.value)) + " " + Std.string(o.type) + (paired ? "" : ", which none of them makes") + ")" + (moved ? ", in landing order, not record order" : "") + (strike.length > 1 ? "; delays " + tba_delayWords(landed) : ""));
      if (vol) { tba_burstNote(out, "volley", "said whole at the first number after its last missile: " + strike.length + " missiles written of " + tba_volley.n); tba_volley = null; }
    }
    // a number the game summed from hits already said with a strike and hits written outside it (earlier in the turn:
    // Hellish Vigor's hits and their Dark Bond shares before Shadow Driver, heard as "Brute A takes 160" after "Brute A
    // takes 32"): only the hits not yet said are said, and all are done with
    var late = paired || vh != 0 ? [] : tba_mixNumber(out, o);      // (not while a volley is held: its missiles wait for it)
    if (late.length > 0) { paired = true; tba_burstNote(out, "late", act + ": " + late.length + (late.length == 1 ? " hit" : " hits") + " written outside the strike, said at the number they were summed into (" + Std.string(Math.round(o.value)) + " " + Std.string(o.type) + ")"); }
    // a number no hit of this action stands behind: the hits recorded before it (tba_hitsOf), or the number itself
    if (!paired) {
      var oh = []; var bare = false; for (d in tba_hitsOf(o)) { oh.push([d, o.target]); if (d == o) bare = true; }
      var ol = tba_sayHits(out, oh);
      if (bare) tba_burstNote(out, "mismatch", act + ": a number drawn with no recorded hit: " + ol.join("; "));
      else tba_burstNote(out, "older", act + ": a number of hits recorded before this action: " + ol.join("; "));
    }
  }
  0;
};
// the turn passing (or the battle changing): hits said with their strike whose numbers never came, and hits recorded
// this turn that were never drawn nor said, are noted; the said ones are let go, so no later number is taken for one
tba_burstTurnEnd = function(out) {
  tba_volleyRelease(out, "the turn change", false);
  if (tba_verbosity >= 2) {
    if (tba_saidRecs.length > 0) { var ws = []; for (r in tba_saidRecs) ws.push(tba_recWords(r)); tba_burstNote(out, "undrawn", tba_saidRecs.length + " said with their strike, no number drawn: " + ws.join("; ")); }
    var us = []; for (r in tba_dmgRecs) if (tba_turnRecs.indexOf(r[1]) >= 0) us.push(tba_recWords(r));
    if (us.length > 0) tba_burstNote(out, "unsaid", us.length + " recorded this turn, no number drawn, not said: " + us.join("; "));
  }
  tba_saidRecs = []; tba_turnRecs = []; tba_burstRecs = [];
  tba_actHit = []; tba_actNull = []; tba_actDead = [];      // (2026-12-06: THIS ACTION'S RECORDS end with the turn)
  0;
};

tba_syncBattle = function(out, flags) {
  var b = Reg.getBattleState();
  if (b == null) { tba_b = null; tba_evq = []; tba_burstTurnEnd(out); tba_burstB = null; tba_burstWho = null; }
  else {
    if (b != tba_b) {
      // a new battle: what is already there is not news
      tba_b = b; tba_nrec = 0; for (t in b.battleTurns) if (t != null && t.actions != null) tba_nrec += t.actions.length;
      tba_fxObjs = []; tba_fxNames = []; tba_fxDurs = []; tba_turnChar = null; tba_turnCount = -1; tba_icWho = []; tba_icHave = []; tba_icPend = []; tba_icGone = []; tba_icTurn = []; tba_icSettled = []; tba_icParty = []; tba_critWho = []; tba_stunWho = []; tba_stunN = []; tba_stunDue = []; tba_picHold = []; tba_lineRing = [];
      for (c in tba_fighters(b)) if (c.battleEffects != null) { tba_fxObjs.push(c.battleEffects); tba_fxNames.push(tba_fxList(c.battleEffects)); tba_fxDurs.push(tba_fxDurList(c.battleEffects)); }
      tba_rvChar = null; tba_rvSide = 0; tba_toChar = null; tba_toSnap = null; tba_toMark = -1; tba_toPending = ""; tba_toFree = []; tba_toCauseChars = []; tba_toCauseWords = [];
      tba_slotObjs = []; tba_slotPos = []; tba_ctrSprites = []; tba_ctrFields = []; tba_ctrSeenObjs = []; tba_ctrSeenWords = []; tba_ctrPending = []; tba_ctrLastObjs = []; tba_ctrLastWords = [];
      // (2026-12-06, review B7: the counter lines held for a hero's menu that never came went with the battle, not into
      // the next one's first record; and this action's records and pending joins start afresh)
      tba_ctrHeld = []; tba_actHit = []; tba_actNull = []; tba_actDead = []; tba_joinPend = [];
      tba_dmgRecs = []; tba_hitRing = []; tba_endLines = []; tba_goneSaid = []; tba_toJoined = []; tba_lastActor = null; tba_lastSkill = null; tba_lastTarget = null; tba_fieldSeen = []; tba_fieldNames = []; tba_fieldHosts = []; tba_fieldSides = [];
      for (c in tba_fighters(b)) { tba_fieldSeen.push(c); tba_fieldNames.push(tba_name(c)); tba_fieldHosts.push(c.isSummoned == true ? Reflect.field(c, "summoner") : null); tba_fieldSides.push(tba_teamOf(b, c)); }
    }
    // (2026-12-06, owner: the backlog cap is removed; nothing spoken in battle is held back at any speed, so the battle's
    // speed is no longer handed to the library)
    // (2026-12-03) the turn passing to another fighter, or a new battle: the hits of the turn before are done with (STRIKES)
    if (b != tba_burstB || b.selectedCharacter != tba_burstWho) { tba_burstTurnEnd(out); tba_burstB = b; tba_burstWho = b.selectedCharacter; }
    tba_arriveCheck(out, b);
    tba_battleRecords(out, b);
    tba_volleyWatch(out);      // (2026-12-03) a volley's missile timers looked for (VOLLEYS)
    if (b.postBattle == true) tba_volleyRelease(out, "the battle's end", false);
    // (Q7-6: checked before this frame's effect changes, so a banner comes before what its skill did in the same
    // frame: Financial Crisis's Debt had been said before "Financial Crisis.")
    // the banner, for names the record list did not give (a potion, a form change). A boss that changes face
    // (Sin) shows the new face's name alone; that is said as the change it is.
    var bn = b.skillNameChrome != null && b.skillNameChrome.visible ? tba_trim(tba_lt(b.skillNameText)) : "";
    if (bn != tba_bannerLast) { tba_bannerLast = bn; if (bn != "" && tba_recentSkills.indexOf(bn) < 0) { var fc = tba_faceOwner(b); var pd = bn == "Power Down" ? tba_powerDownWho(b) : ""; tba_cline(out, tba_mechRun("banner", tba_mech("banner:" + bn), {text: bn}, pd != "" ? pd + ": power down" : (fc == null ? bn : tba_name(fc) + " changes face: " + bn))); } }
    tba_battleEvents(out, b);
    tba_picFlush(out);
    tba_iconCheck(out, b);
    tba_critCheck(out, b);
    tba_stunCheck(out, b);
    tba_pickCheck(out, b);
    tba_chanCheck(out, b);
    // (Q7-5: these two read the battle's own objects only once its first turn has begun, after silent game exits as
    // battles opened; their cause was not found)
    if (b.battleTurns != null && b.battleTurns.length > 0) { tba_instabCheck(out, b); tba_placeCheck(out, b); }
    tba_departCheck(out, b);
    tba_bleedCheck(out, b);
    tba_riseCheck(out, b);
    tba_mechFrame(out, b);      // the table's "frame" point (mechanics.hx): the per-look rules of enemies.hx and bosses.hx (Q7-7)
    tba_endFlush(out);
    // the turns left as they stand after this frame's events (turn starts count them down without an effect event)
    var fi = 0; while (fi < tba_fxObjs.length) { tba_fxDurs[fi] = tba_fxDurList(tba_fxObjs[fi]); fi++; }
    tba_slotCheck(out, b);
    tba_orderCheck(out, b);
    var nturn = out.length;
    tba_battleTurn(out, b);
    tba_ownTurn(out, b);
    // counters the game updated this frame: said, unless the hero's own turn line has just said them
    // (one updated just before the hero's menu opens waits for that line; if no menu comes, as on auto battle, it is said before the next battle record)
    if (out.length > nturn) { var hk = []; for (ch2 in tba_ctrHeld) if (ch2[0] != tba_turnChar) hk.push(ch2); tba_ctrHeld = hk; }
    for (cp in tba_ctrPending) {
      if (out.length > nturn && cp[0] == tba_turnChar) { }
      else if (cp[0] != null && cp[0] == b.selectedCharacter && (tba_turnChar != cp[0] || b.battleTurns.length != tba_turnCount)) tba_ctrHeld.push(cp);
      else tba_cline(out, cp[1]);
    }
    tba_ctrPending = [];
    // the battle's end: the outcome in a word (the game shows it as a picture and music), then what was recovered
    if (b.postBattle == true && !tba_postSaid) {
      tba_postSaid = true;
      var foes = 0; for (c in b.team2) if (c != null && !c.isDummy && !c.isDead) foes++;
      var up = 0; for (c in b.team1) if (c != null && !c.isDummy && !c.isDead && c.isDowned != true && c.isSummoned != true) up++;
      tba_cline(out, foes == 0 ? "Victory" : (up == 0 ? "Defeat" : "Battle over"));
      var gotItems = false;
      var known = [b.allyChrome, b.enemyChrome, b.actionChrome, b.skillChrome, b.itemChrome, b.confirmChrome, b.breakChrome, b.speedChrome, b.autoChrome];
      for (c in Chrome.currentChromes) if (c.exists && c.alive && c.visible && !c.hasInputFocus && known.indexOf(c) < 0 && b.nameChromes.indexOf(c) < 0 && c.optionList.length > 0 && tba_inState(b, c)) {
        var items = []; for (o in c.optionList) if (tba_trim(tba_lt(o)) != "") items.push(tba_trim(tba_lt(o)));
        if (items.length > 0 && c.optionList.length < 30 && !gotItems) { gotItems = true; out.push(["Q", "rewards", "word", items.join(", "), ""]); }   // the first such list is the recovered items
      }
    }
    if (b.postBattle != true) tba_postSaid = false;
  }
  0;
};

"tba ok"
