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
// (2026-12-06) A tutorial's notes (its name, and every dialogue screen made) go to the tutorials' own list, on any screen,
// never into the queue (core.hx, TUTORIALS); a name and its screen always come in the same frame's notes.
tba_events = function(a) {
  var i = 0;
  while (i + 1 < a.length) { var pair = [a[i], a[i + 1]]; if (tba_tutOwn(a[i], a[i + 1])) tba_tutNote(a[i], a[i + 1]); else tba_evq.push(pair); i += 2; }
  tba_tutName = null;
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
// (2026-12-07, items 50 and 52) every popup word the game can draw, by its full name. The game draws a popup
// from two tables, each word with "+" or "-" after it: the nine attributes (hitfx.AttributeBuff, BuffArrows.hx L229,
// which AttributeDebuff reads too) and the other stats (hitfx.OtherBuff, BuffArrows.hx L270, which OtherDebuff reads
// too; CharacterActor.update L1620 to L1652 picks the table and the sign). A short form is said in full (POW Power, CRIT
// Critical hit, HEAL Healing, ALL All attributes, as the effect pictures describe it); a whole word as it is, cased as
// words ("HP REGEN" HP regen, not "Hp regen"; "MAX HP" Max HP, as the game's effect descriptions write it). A word the
// tables lack (a later version's) is cased the same way (tba_popName).
tba_attr = new haxe.ds.StringMap();
for (pa in [["POW", "Power"], ["TGH", "Toughness"], ["END", "Endurance"], ["FCS", "Focus"], ["DSC", "Discipline"], ["WIS", "Wisdom"], ["SPD", "Speed"], ["AGI", "Agility"], ["TEC", "Technique"],
    ["ALL", "All attributes"], ["ATTACK", "Attack"], ["BLOCK", "Block"], ["BLADE", "Blade"], ["CRIT", "Critical hit"], ["DODGE", "Dodge"], ["DEATH", "Death"], ["FREE TURN", "Free turn"],
    ["HEAL", "Healing"], ["MAX HP", "Max HP"], ["MAX MP", "Max MP"], ["NO DEATH", "No death"], ["ACCURACY", "Accuracy"], ["HONOR", "Honor"], ["HP STEAL", "HP steal"], ["PAIN", "Pain"],
    ["PIETY", "Piety"], ["PIERCE", "Pierce"], ["PROTECT", "Protect"], ["RESOLVE", "Resolve"], ["ERRATIC", "Erratic"], ["HP REGEN", "HP regen"], ["RESIST", "Resist"], ["SPELL", "Spell"],
    ["STAMINA", "Stamina"], ["ROOTED", "Rooted"], ["PROGRESS", "Turn progress"], ["LIGHTNING", "Lightning"], ["RAM", "RAM"], ["NIRVANA", "Nirvana"], ["DOOM", "Doom"]]) tba_attr.set(pa[0], pa[1]);
tba_popName = function(stem) {
  var r = tba_attr.get(stem);
  if (r == null) {
    var ws = [];
    for (p in stem.split(" ")) if (p != "") ws.push(p == "HP" || p == "MP" ? p : (ws.length == 0 ? p.charAt(0).toUpperCase() + p.substr(1).toLowerCase() : p.toLowerCase()));
    r = ws.join(" ");
  }
  r;
};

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

// (Live run of batch 3, bug 3) where a figure and a floating word stand: their centres (a word or figure with no size
// read: its point). Measured from the figures' top-left corners, two IMMUNE words over the Troll (a figure 240 by 200 at
// 340,190; the words at 416,253) were nearer the corner of the Brute beside it (48 by 72 at 460,314) and said "Brute:
// immune." From the centres the Troll is the nearer (57 against 118).
tba_cx = function(o) { var w = Reflect.field(o, "width"); o.x + (w == null ? 0 : w / 2); };
tba_cy = function(o) { var h = Reflect.field(o, "height"); o.y + (h == null ? 0 : h / 2); };
tba_figD2 = function(sp, t) { var dx = tba_cx(sp) - tba_cx(t); var dy = tba_cy(sp) - tba_cy(t); dx * dx + dy * dy; };
// the fighter a floating word belongs to: the one whose figure is nearest to where the word appears
tba_wordOwner = function(b, t) {
  var best = null; var bd = 1e12;
  for (c in tba_fighters(b)) { var sp = Reflect.field(c, "_sprite"); if (sp != null) { var d = tba_figD2(sp, t); if (d < bd) { bd = d; best = c; } } }
  best;
};
// the line for a floating word w over fighter ow (null: unknown), or "" at this speech detail. A word with an entry
// in the mechanics table ("word:" keys, mechanics.hx) is said in its words, at its own detail, after the name
// ("verb": without the colon), with the skill just announced as its cause ("withCause"). S18: PROGRESS+ and
// PROGRESS- are a change of turn progress ("Blue Blob loses turn progress, Hack"). Any other word as drawn, the
// attribute pop-ups at detail 3.
tba_wordLine = function(ow, w, popup) {
  var r = ""; var wk = popup ? StringTools.trim(w.substr(0, w.length - 1)) + w.charAt(w.length - 1) : w; var we = tba_mech("word:" + wk);
  // (2026-12-07, item 49 (2)) a turn-progress word over a fighter is a known cause of a turn-order change: the report's
  // choice of who moved tries that fighter first (review.hx tba_pickMover); it adds no word to the report
  if (ow != null && (wk == "PROGRESS+" || wk == "PROGRESS-") && tba_toCauseChars.indexOf(ow) < 0) { tba_toCauseChars.push(ow); tba_toCauseWords.push(""); }
  if (we != null) { if (ow != null && tba_mf(we, "silent") != true && tba_verbosity >= tba_mechGet("word:" + wk, "detail", 2)) r = tba_name(ow) + (tba_mf(we, "verb") == true ? " " : ": ") + tba_mechSay(we, wk) + (tba_mf(we, "withCause") != null ? tba_recentCause(ow, tba_mf(we, "withCause")) : ""); }
  else if (tba_verbosity >= (popup ? 3 : 2)) r = (ow == null ? "" : tba_name(ow) + ": ") + tba_wordSpoken(w);
  r;
};
// (2026-12-07, item 49 (15)) the same word drawn again over the same fighter in the same turn says its running count,
// as a stack does, before any cause: "Caveman: immune." then "Caveman: immune x2." (Fire Blast's two IMMUNE words over the
// Caveman, three frames apart, had been "Caveman: immune." twice); "Red Blob C: resisted, Combust." then "Red Blob C:
// resisted x2, Combust.". Each word is still said as it is drawn (no waiting for a second one); a repeat in the same
// look or a later one is said the same way. tba_actWords: [fighter, word as drawn, count]. (Batch 3 review, finding 5)
// The count runs for the turn, emptied when the turn passes (tba_burstTurnEnd) and with a new battle, no longer at each
// skill record: a Counter or other skill recorded between two IMMUNE words had restarted it ("immune" twice in one
// battle, "immune x2" in another), and two actions' records read in one look had shared it. Within a turn the same word
// over the same fighter always counts on, whatever was recorded between and however the looks fall.
tba_actWords = [];
// the word w drawn over ow once more in this turn: how many times now (1 the first)
tba_wordCount = function(ow, w) {
  var k = -1; var i = 0; var n = 1;
  while (i < tba_actWords.length) { if (k < 0 && tba_actWords[i][0] == ow && tba_actWords[i][1] == w) k = i; i++; }
  if (k < 0) tba_actWords.push([ow, w, 1]); else { n = tba_actWords[k][2] + 1; tba_actWords[k][2] = n; }
  n;
};
tba_wordRepeat = function(ow, w, wl) {
  var r = wl;
  if (ow != null && wl != null && wl != "") {
    var n = tba_wordCount(ow, w);
    if (n > 1) {
      var pre = tba_name(ow); var rest = StringTools.startsWith(wl, pre) ? wl.substr(pre.length) : "";
      if (rest != "") {
        var lead = StringTools.startsWith(rest, ": ") ? 2 : 1; var body = rest.substr(lead); var cc = body.indexOf(", ");
        r = pre + rest.substr(0, lead) + (cc < 0 ? body + " x" + n : body.substr(0, cc) + " x" + n + body.substr(cc));
      }
    }
  }
  r;
};
tba_wordSpoken = function(w) {
  var r = w; var last = w.charAt(w.length - 1);
  if (last == "+" || last == "-") r = tba_popName(StringTools.trim(w.substr(0, w.length - 1))) + (last == "+" ? " up" : " down");
  else r = w.toLowerCase();
  r;
};

tba_battleRecords = function(out, b) {
  var all = [];
  for (t in b.battleTurns) if (t != null && t.actions != null) for (a in t.actions) all.push(a);
  if (tba_nrec > all.length) tba_nrec = all.length;
  // (2026-12-07, item 49 (7)) a turn-order report held for a hero's turn line is no longer said alone before the next
  // record: it waits for the line through the turn's opening records (a heal, an automatic skill), and is said alone
  // only if the turn passes with no menu (tba_syncBattle; review.hx tba_menuDue)
  if (tba_nrec < all.length && tba_ctrHeld.length > 0) { for (ch3 in tba_ctrHeld) tba_cline(out, ch3[1]); tba_ctrHeld = []; }      // a turn-order report held for a hero's menu that did not come
  while (tba_nrec < all.length) {
    var a = all[tba_nrec]; tba_nrec++;
    var who = tba_name(a.character);
    if (a.type != 6) tba_joinFlush(out);      // (summons joining together are one line, said before what follows them)
    if (a.type == 0) {
      var sk = a.skill == null ? "" : Std.string(a.skill.get_name());
      var tsc = b.selectedCharacter;
      // (2026-12-07, item 49 (3)) A FORCED MOVE. Tremor, Whirlwind from level 2, Dropkick and the other skills the record
      // census lists ("a chained Shift in a timer once their hit lands", RECORD_CENSUS.md) move a fighter by making it use
      // the game's own Shift (timegame.skills.Shift), so the record names the moved fighter as its user, in another
      // fighter's turn. Said as a skill it sounded like the fighter's own choice ("Leon: Shift on Lydia, out of turn.",
      // after the Rock Beast's Tremor), and taken as a new action it cut the strike in two: Whirlwind's five hits, recorded
      // before the move and drawn after it, came one sentence each as late hits ("Hvy Drone D takes 122 Lightning,
      // Whirlwind." and four more). Now the record says nothing, the move is said by the place-change line at every
      // speech detail ("Hvy Drone A and Hvy Drone B swap places", review.hx tba_slotCheck), and the action under way goes
      // on: "Hvy Drone A takes 112 Lightning; Hvy Drone B 119 Lightning; ...". A Shift in its user's own turn is said as
      // before. (The game's Shift by its class, or by its name should a chained one be a class of its own.)
      var forced = a.skill != null && (tba_cn(a.skill) == "timegame.skills.Shift" || sk == "Shift") && tsc != null && a.character != null && tsc != a.character && tsc.isDummy != true && b.postBattle != true;
      if (forced) {
        tba_recentSkills.push(sk); if (tba_recentSkills.length > 8) tba_recentSkills.shift();
        tba_burstNote(out, "forced", who + "'s Shift" + (a.target != null && a.target.isDummy != true ? " to " + tba_name(a.target) + "'s place" : "") + " in " + tba_name(tsc) + "'s turn: a forced move, not said (the place-change line says it); the action goes on");
        // (Live run of batch 3, bug 4) the game files the chained Shift in a battle turn of its own (heard: the turn after
        // Whirlwind's holds only "Shift"), so the announced skill no longer counted as this turn's and each of its hits,
        // worded after, kept its cause: "Brute A takes 64 Lightning, Whirlwind; Brute B 62 Lightning, Whirlwind; ...". The
        // action goes on, so the announcement's turn count goes on with it: its hits drop the cause as any strike's do.
        tba_lastTurns = b.battleTurns.length;
      } else {
        var mx = tba_mechOfSkill(a.skill);      // the mechanics table's entry for the skill (mechanics.hx)
        var line = who + ": " + tba_mechSay(mx, sk);
        if (a.target != null && !a.target.isDummy && a.target != a.character) line += " on " + tba_name(a.target);
        // S22: a skill used by a fighter while it is another fighter's turn (a counter, a follow-up, an ally made
        // to act): the record alone reads like a turn of its own, so a brief word says it is not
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
        tba_lossRelease(out, true);      // (2026-12-07) and a loss still waiting for its tick (LOSSES AFTER THEIR LAST TICK)
        tba_burstRecs = [];      // (2026-12-03) a new action: its hits are said with its own strikes (STRIKES below)
        tba_actHit = []; tba_actNull = []; tba_actDead = [];      // (2026-12-06) a new action's records (THIS ACTION'S RECORDS below; the repeated words' count runs for the turn, tba_wordRepeat)
        tba_volleyBegin(out, mx);
        tba_lineOff = true; tba_cline(out, line); tba_lineOff = false;      // (a skill's own announcement is not a line about a fighter's state: see the floating pictures)
      }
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
        tba_swNote(a.character, a.damage);      // (2026-12-07) a swallowed fighter's tick: its swallowing noted now (TICKS)
        var dty = Std.string(a.damage.type); if (dty != "Healing" && dty != "MPHealing" && a.damage.didMiss != true) { tba_hitRing.push(a.character); if (tba_hitRing.length > 12) tba_hitRing.shift(); }
        if (a.damage.didMiss != true && dty != "Miss") tba_actHit.push(a.character);      // (2026-12-06: a fighter this action's records landed on)
      }
    }
    // (2026-12-06) a nullify record (an absorb, a block, a heal nullified): nothing is said for it here; it is kept as one
    // of this action's records, to tie a floating word to its fighter (THIS ACTION'S RECORDS below)
    // (Live run of batch 3, bug 3: a block is kept apart, its Damage marked wasBlocked by Damage.block, so an IMMUNE word
    // never takes a block's record; Damage.invalidate and Damage.block write the same record otherwise)
    else if (a.type == 7) { if (a.character != null && a.character.isDummy != true) { var nsk = Reflect.field(a, "skill"); var nsn = nsk == null ? "" : (tba_cn(nsk) == "String" ? Std.string(nsk) : Std.string(nsk.get_name())); var ndm = Reflect.field(a, "damage"); tba_actNull.push([a.character, false, nsn, ndm != null && Reflect.field(ndm, "wasBlocked") == true]); } }
    // downed and death lines wait for the end of the frame's events, so a fighter's last hit and lost effects come first
    // (2026-12-06, R9, batch item 20: C4 extended to a downing) a fighter downed in this action has no list of lost
    // effects either ("Acolyte A downed." with no "Acolyte A loses Ancient Power x4, Snake Bite Coating." after it)
    // (2026-12-07, item 49 (5)) and none while it stays downed or dead (tba_downQuiet, below)
    else if (a.type == 2) {
      tba_actDead.push(a.character); tba_downNote(a.character);
      var rdi = tba_replDone.indexOf(who); if (rdi >= 0) tba_replDone.splice(rdi, 1);      // (a new downing: a replacement's death may be said again, REPLACED DEATHS below)
      var dnl = tba_mechRecord("downed", a.character, a, who + " downed"); tba_endLines.push(dnl);
      if (a.character != null && tba_replHas.indexOf(a.character) >= 0) tba_replDownLines.push([a.character, dnl]);      // (review finding 4: said first should its replacement come in this look)
    }
    // (2026-12-07, item 47) a death already said because its fighter was found dead before this record was read (REPLACED
    // DEATHS below) is not said again
    else if (a.type == 3 && a.character != null && tba_replObjs.indexOf(a.character) >= 0) { tba_actDead.push(a.character); tba_downNote(a.character); }
    else if (a.type == 3) {
      tba_goneSaid.push(a.character);
      tba_actDead.push(a.character); tba_downNote(a.character);      // (2026-12-06, C4: its lost effects are not listed in this action)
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
      // (2026-12-07, item 47) the free turn a replacement gives (Replacement at level 3): the death it replaced is said
      // first, "Javed dies." then "Javed gains a free turn, Replacement." (REPLACED DEATHS below)
      // (review finding 4) and the replacement its own count noted, before the free turn it gives (THE REPLACEMENT BY ITS OWN COUNT)
      if (a.skill != null && tba_cn(a.skill) != "String" && tba_mf(tba_mechOfSkill(a.skill), "replaces") == true) { tba_replEvent(out, b, a.character); tba_replDeath(out, a.character, false); }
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
  // (review finding 4) a replacement its own count noted that gave no free turn (levels 1 and 2): said once the look's
  // records are read (THE REPLACEMENT BY ITS OWN COUNT)
  for (rc in tba_replDue.copy()) tba_replEvent(out, b, rc);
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
  // (2026-12-07, item 54) summons sharing a base name give it once at grouped_names 1: "Spiderling A, B and C join the
  // battle" (GROUPED NAMES)
  var jf = jt; var jg = n > 1 ? tba_namesJoin(tba_joinPend) : "";
  if (jg != "" && jg != tba_joinPend.join(", ")) jt = jg + " join the battle";
  tba_joinPend = [];
  if (jt != "") { tba_cline(out, jt); tba_noteFull(jt, jf); }
  0;
};
// ---- (2026-12-07, item 47, owner: "Clear bug.") REPLACED DEATHS: a death the game does not record. The Immortal's
// Replacement (and the Secret Service's Faceless: the `replaces` entries, mechanics.hx) takes the death before the game
// writes its record. Heard in play (2026-12-06, the Wrestler fight): "Javed: bleed out 0.", then at his turn "Javed gains
// a free turn, Replacement." with no "Javed dies." between, though the game's hero death had come (Javed found dead in
// team 1 in that frame) and Lydia's death in the same fight was said. Now the death is said as for anyone,
// "Javed dies.", before the replacement's own line. Three ways lead to it, and each says the death first and once:
// a fighter holding a `replaces` entry, seen alive in this battle, found dead with no death record read or waiting for it
// (tba_replScan, at the start of each look, before the arrivals and the records); the free turn the replacement gives
// (Replacement at level 3: its record's skill is a `replaces` entry); and the rise rule's "Javed replaced, Replacement"
// (review.hx, the same fighter standing again). Said once per name until a fighter of that name is downed again.
tba_replHas = []; tba_replNot = []; tba_replSeen = []; tba_replDone = []; tba_replObjs = [];
// mark: c is the dead fighter itself, whose own death record (if one ever comes) is then not said again
tba_replDeath = function(out, c, mark) {
  var nm = tba_name(c);
  if (mark && c != null) { if (tba_goneSaid.indexOf(c) < 0) tba_goneSaid.push(c); if (tba_replObjs.indexOf(c) < 0) tba_replObjs.push(c); tba_downNote(c); }
  if (c != null && tba_replDone.indexOf(nm) < 0) { tba_replDone.push(nm); tba_cline(out, tba_mechRecord("dies", c, null, nm + " dies")); }
  0;
};
// whether a death record for c waits in this look's unread records
tba_deathWaits = function(b, c) {
  var all = []; for (t in b.battleTurns) if (t != null && t.actions != null) for (a in t.actions) all.push(a);
  var r = false; var i = tba_nrec; while (i < all.length) { if (all[i] != null && all[i].type == 3 && all[i].character == c) r = true; i++; }
  r;
};
// (Batch 3 review, finding 4) THE REPLACEMENT BY ITS OWN COUNT. The paths above need a look to have seen the fighter
// downed or dead; an Immortal killed outright (a death mark kills at the downing) and replaced in the same frame is seen
// neither, so at levels 1 and 2 nothing of his death or return was said. The one thing every replacement does is count
// itself: Replacement ("up to 3 times") is Faceless, whose death passive reads the skill's get_maxUses, against its use
// count, Skill.uses (read by name; 0 at a battle's start, census of the kits). So a `replaces` skill whose uses went up
// since the last look has replaced its holder, whatever the looks saw. The scan notes it (tba_replDue); the lines come
// where this look's records put them, after the skill that felled him: at the free turn the replacement gives (level 3)
// "Javed dies." (once), "Javed replaced, Replacement.", then "Javed gains a free turn, Replacement."; with no free turn
// (levels 1 and 2), the first two once the look's records are read. A downing recorded in the same look (a death mark)
// is said first, taken from the end lines where its record put it. The rise rule then says nothing for this stand
// (review.hx). Where the count cannot be read, or never moves, the paths above stand as they were.
tba_replUses = []; tba_replDue = []; tba_replRisen = []; tba_replDownLines = []; tba_replAwait = [];
// the use count of c's `replaces` skill, or null when c holds none or it cannot be read
tba_replUsesOf = function(c) {
  var r = null;
  if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (r == null && s != null && tba_cn(s) != "String" && tba_mf(tba_mechOfSkill(s), "replaces") == true) { var u = Reflect.field(s, "uses"); if (u != null) r = u; }
  r;
};
// the lines of a replacement the scan noted for c (nothing when none is due)
tba_replEvent = function(out, b, c) {
  var due = tba_replDue.indexOf(c);
  if (c != null && due >= 0) {
    tba_replDue.splice(due, 1);
    var nm = tba_name(c); var rw = tba_entryOn(c, "replaces", false);
    // a downing recorded in this look: its line now, first, out of the end lines
    var keep = []; for (dl in tba_replDownLines) { if (dl[0] == c) { var ei = tba_endLines.indexOf(dl[1]); if (ei >= 0) { tba_endLines.splice(ei, 1); tba_cline(out, dl[1]); } } else keep.push(dl); }
    tba_replDownLines = keep;
    tba_replDeath(out, c, false);
    tba_cline(out, tba_mechRecord("revived", c, null, nm + " replaced" + (rw == "" ? "" : ", " + rw)));
    // the rise rule says nothing for this stand: off its list and its waiting rises now, and noted if the stand is still to come
    var di = tba_downSeen.indexOf(c); if (di >= 0) tba_downSeen.splice(di, 1);
    var pk = []; for (rp in tba_risePend) if (rp[0] != c) pk.push(rp); tba_risePend = pk;
    tba_riseSaid.push([FlxG.game.ticks, c]);
    if ((c.isDead == true || c.isDowned == true) && tba_replRisen.indexOf(c) < 0) tba_replRisen.push(c);
    // its next death is a new one, once this look's records (the free turn among them) have been read and it stands
    var nall = 0; for (t in b.battleTurns) if (t != null && t.actions != null) nall += t.actions.length;
    tba_replAwait.push([c, nall]);
  }
  0;
};
tba_replScan = function(out, b) {
  var aw = [];
  for (w in tba_replAwait) { var wc = w[0]; if (tba_nrec >= w[1] && wc.isDead != true && wc.isDowned != true) { var wd = tba_replDone.indexOf(tba_name(wc)); if (wd >= 0) tba_replDone.splice(wd, 1); } else aw.push(w); }
  tba_replAwait = aw;
  for (c in tba_fighters(b)) {
    var has = tba_replHas.indexOf(c) >= 0;
    if (!has && tba_replNot.indexOf(c) < 0) { if (tba_entryOn(c, "replaces", false) != "") { tba_replHas.push(c); has = true; } else tba_replNot.push(c); }
    if (has) {
      // (finding 4) the replacement by its own count (above): noted now, said with this look's records
      var rose = false; var u = tba_replUsesOf(c);
      if (u != null) {
        var ui = -1; var k = 0; while (k < tba_replUses.length) { if (ui < 0 && tba_replUses[k][0] == c) ui = k; k++; }
        if (ui < 0) tba_replUses.push([c, u]);
        else if (u > tba_replUses[ui][1]) { tba_replUses[ui][1] = u; rose = true; if (tba_replDue.indexOf(c) < 0) tba_replDue.push(c); }
        else if (u < tba_replUses[ui][1]) tba_replUses[ui][1] = u;
      }
      if (c.isDead != true) {
        if (tba_replSeen.indexOf(c) < 0) tba_replSeen.push(c);
        // (batch 3 merge) standing again after a death this scan said (the same object, review.hx tba_riseCheck): its next
        // death is a new one, said by its own record or by this scan, no longer taken as the one already said
        var ro = tba_replObjs.indexOf(c); if (ro >= 0 && c.isDowned != true) { tba_replObjs.splice(ro, 1); var rg = tba_goneSaid.indexOf(c); if (rg >= 0) tba_goneSaid.splice(rg, 1); }
      }
      else if (!rose && tba_replSeen.indexOf(c) >= 0 && tba_replObjs.indexOf(c) < 0 && tba_goneSaid.indexOf(c) < 0 && !tba_deathWaits(b, c)) tba_replDeath(out, c, true);
    }
  }
  0;
};
// ---- (2026-12-07, item 49 (5)) NO LOSSES WHILE DOWNED. Item 20 (C4 extended) left out a fighter's lost effects only
// within the action that downed it, and the action ended with the turn (tba_burstTurnEnd). The game takes a downed
// fighter's effects in Character.handleDowned (BattleEffects.endAllEffects, keeping only those marked noRemoveOnDowned),
// which waits, on a timer, until the figure has finished its animation (Character.hx 3111 to 3119, read): so the clearing
// came after the turn had passed in 2 of 34 downings (heard in play, 2026-12-06: "Claire downed." then, the turn over, "Claire
// loses Quantum Mechanics, Life Support System, Reflector Shield, Hydraulic Suit x2, Flame Jet." and "Claire loses
// Adaptive Armor."). Now a fighter whose downed or death record was read has no loss lines while it stays downed or
// dead, whenever the game takes the effects; standing again, it is said as anyone. Picture losses the same (floating.hx).
tba_downQuiet = [];
tba_downNote = function(c) { if (c != null && tba_downQuiet.indexOf(c) < 0) { tba_downQuiet.push(c); if (tba_downQuiet.length > 40) tba_downQuiet.shift(); } 0; };
tba_lossQuiet = function(c) {
  var r = false;
  if (c != null) {
    if (tba_actDead.indexOf(c) >= 0) r = true;
    var qi = tba_downQuiet.indexOf(c);
    if (qi >= 0) { if (c.isDowned == true || c.isDead == true) r = true; else tba_downQuiet.splice(qi, 1); }
  }
  r;
};
// ---- (2026-12-06) THIS ACTION'S RECORDS: the fighters the records of the action under way landed on (a hit, not a
// miss: tba_actHit), its nullify records ([fighter, given a word, skill name]: tba_actNull) and its death records
// (tba_actDead; since 2026-12-06, item 20, its downed records too). An action runs from a skill record to the next one
// or to the turn's passing. Read by the floating words (tba_wordFighter), the resist word's cause (enemies.hx, B4) and
// the lost effects at a death or a downing (C4).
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
tba_endFlush = function(out) { for (l in tba_endLines) tba_cline(out, l); tba_endLines = []; tba_replDownLines = []; 0; };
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
// (2026-12-07, item 47) a party's own list beside named fighters (the party's record of Bulwark and the Immortal's own,
// Smoke Grenade's and the Marine's) had been listed as one more name, first: "the party, Javed gain Bulwark." Now the
// fighters come first as before and the party last, after "and": "Javed and the party gain Bulwark.", "Harry, Ghalib and
// the party gain Howl."; the party alone is as before, "the party gains Bulwark."
tba_gainWho = []; tba_gainWhat = "";
// (full: every name whole, whatever grouped_names says: the form noted in the recent lines, GROUPED NAMES below)
tba_gainWhoWords = function(ws, full) {
  var ns = []; var ps = [];
  for (gw in ws) { if (gw == "the party" || gw == "the enemy party") ps.push(gw); else ns.push(gw); }
  var r = full ? ns.join(", ") : tba_namesJoin(ns);
  if (ps.length > 0) r = (r == "" ? "" : r + " and ") + ps.join(" and ");
  r;
};
tba_gainFlush = function(out) {
  if (tba_gainWho.length > 0) {
    var gv = (tba_gainWho.length > 1 ? " gain " : " gains ") + tba_gainWhat; var gl = tba_gainWhoWords(tba_gainWho, false) + gv;
    out.push(["Q", "combat", "word", gl, ""]); tba_lineNote(gl); tba_noteFull(gl, tba_gainWhoWords(tba_gainWho, true) + gv);
  }
  tba_gainWho = []; tba_gainWhat = "";
  0;
};
// ---- (2026-12-07, item 54, owner: "I agree with that, as a config.") GROUPED NAMES. A line that joins several
// units' names (stuns and their ends, popups, effects gained by several, summons joining, an enemy opening's "have" line,
// a place's effect) gives a base name the units share once at grouped_names 1, the default: "Raider A, B and C", the
// last joined with "and"; at 0 every unit by its whole name, "Raider A, Raider B, Raider C", as before. A shared base is
// a name that ends in a space and one capital letter, the letter the game gives units of the same kind; other names stay
// whole and keep their place: "Wensho, Darius". The game's names are kept as the game gives them. The recent lines
// (floating.hx tba_lineRing) also note the whole names, so a picture that repeats a line about "Raider B" is still left
// out after "Raider A and B gain Rend".
tba_groupedNames = 1;      // the setting grouped_names, handed over by the library (pump.cpp)
tba_andJoin = function(a) { a.length == 0 ? "" : (a.length == 1 ? Std.string(a[0]) : a.slice(0, a.length - 1).join(", ") + " and " + a[a.length - 1]); };
tba_namesJoin = function(ns) {
  var r = ns.join(", ");
  if (tba_groupedNames == 1 && ns.length > 1) {
    var bases = []; var tags = []; var whole = [];
    for (n in ns) {
      var s = Std.string(n); var base = ""; var tag = "";
      if (s.length > 2 && s.charAt(s.length - 2) == " " && "ABCDEFGHIJKLMNOPQRSTUVWXYZ".indexOf(s.charAt(s.length - 1)) >= 0) { base = s.substr(0, s.length - 2); tag = s.charAt(s.length - 1); }
      var at = base == "" ? -1 : bases.indexOf(base);
      if (at >= 0) tags[at].push(tag); else { bases.push(base); tags.push(tag == "" ? [] : [tag]); whole.push(s); }
    }
    var ws = []; var i = 0;
    while (i < bases.length) { ws.push(tags[i].length > 1 ? bases[i] + " " + tba_andJoin(tags[i]) : whole[i]); i++; }
    r = ws.join(", ");
  }
  r;
};
tba_noteFull = function(said, full) { if (full != said) tba_lineNote(full); 0; };
// a battle line that joins the names ns, then rest: said with grouped_names, noted whole as well
tba_clineNames = function(out, ns, rest) { var sl = tba_namesJoin(ns) + rest; tba_cline(out, sl); tba_noteFull(sl, ns.join(", ") + rest); 0; };
tba_capFirst = function(s) { s == null || s == "" ? "" : s.charAt(0).toUpperCase() + s.substr(1); };

// ---- (2026-12-07, items 52 and 54, owner: "Stats up should be compressed.", "Stun application should batch
// by severity to compress.") HELD AND GROUPED. At Full battle speech every attribute popup was a line, one per unit per
// popup, in waves a quarter second apart: 37 lines at one battle's start ("Darius: Speed up." for each of six heroes,
// then Technique, Power, Toughness, "Hp regen", and three more). A stun's stars were a line per unit: five after one Fire
// Blast ("Hvy Drone A stunned, 1 star." to E). Now each is held from the first until the next battle line that is not
// one of them (a hero's turn line, an enemy's action, a hit, a heal, a gain, "Victory": whatever comes next, an event,
// never a timer), and said grouped just before that line:
//   popups: a line per set of units, the popups joined, the units in place order: "The party: Speed, Technique, Power,
//     Toughness and HP regen up." "Wensho, Darius: Attack up." "Wensho: Accuracy up." A popup going down joins the same
//     way, "down". A popup drawn again over the same unit in the turn keeps its running count (tba_actWords), the last
//     one held: "Lydia: Discipline up x12." At Full the plus pictures (Attack up, Spell up, Gadget up; floating.hx) are
//     held with the popups, as they read the same.
//   stuns: one line, a part per star count, highest first, apart by semicolons: "Raider A, Raider B stunned, 2 stars;
//     Raider C stunned, 1 star."; the ends next: "Raider A, Raider B no longer stunned." A unit's latest count is kept;
//     a unit's stun turned around before the next battle line (it ends while its stun is held, or comes back while its
//     end is held) says what is held first (tba_stunTurns), so neither change is lost.
// Every hero standing (when two or more stand), the party's summons with them, is "the party", as the gain lines say it;
// every enemy standing (summons aside, as the Confirm line counts a side) is "all enemies": "All enemies stunned, 1
// star." Both: "everyone". Otherwise the names, by GROUPED NAMES above. Popups and stuns held together do not release
// each other; the kind held first is said first. The same popups or stuns give the same lines, however the frames fall.
// Each held line is noted in the recent lines as the single line would have been, so a floating picture or an arrow
// that repeats it is still left out (floating.hx). A new battle, or none, drops what is held, with a dev log note.
// How: a held item goes into tba_holdNew and leaves a control record ("C", "hold") where its line would have been; at
// the end of the look (tba_holdPass) the look's records are read in order, each item taken into the held lists, and the
// held lists said and emptied before each battle line. Everything else keeps its order.
tba_holdNew = []; tba_popHeld = []; tba_stunHeld = []; tba_holdSeq = 0;      // popHeld: [unit, name, up or down, count, order]; stunHeld: [unit, stars (0: no longer stunned), order]
tba_sleepHeld = [];      // (2026-12-08, S25) [unit, the sleep timer's Z's lit, order]: a rise of the timer, held and grouped as the stuns are (describe.hx, THE SLEEP TIMER)
tba_holdMark = function(out, kind, item) { tba_gainFlush(out); tba_holdNew.push(item); out.push(["C", "hold", kind, Std.string(tba_holdNew.length - 1)]); 0; };
tba_popHold = function(out, ow, w) {
  var n = tba_wordCount(ow, w); var dir = w.charAt(w.length - 1) == "+" ? "up" : "down"; var nm = tba_popName(StringTools.trim(w.substr(0, w.length - 1)));
  tba_lineNote(tba_name(ow) + ": " + nm + " " + dir + (n > 1 ? " x" + n : ""));
  tba_holdMark(out, "pop", [ow, nm, dir, n]);
  0;
};
tba_stunHold = function(out, c, n) {
  tba_lineNote(tba_name(c) + (n > 0 ? " stunned, " + n + (n == 1 ? " star" : " stars") : " no longer stunned"));
  tba_holdMark(out, "stun", [c, n]);
  0;
};
tba_holdAdd = function(kind, it) {
  var pop = kind == "pop"; var lst = pop ? tba_popHeld : (kind == "sleep" ? tba_sleepHeld : tba_stunHeld); var k = -1; var i = 0;
  while (i < lst.length) { var h = lst[i]; if (k < 0 && h[0] == it[0] && (!pop || (h[1] == it[1] && h[2] == it[2]))) k = i; i++; }
  tba_holdSeq++;
  if (pop) { if (k >= 0) lst[k][3] = it[3]; else lst.push([it[0], it[1], it[2], it[3], tba_holdSeq]); }
  else { if (k >= 0) lst[k][1] = it[1]; else lst.push([it[0], it[1], tba_holdSeq]); }
  0;
};
// a stun item that turns a held one of the same unit around (a held stun and now its end, or a held end and now a new
// stun): the held lines are said first, so both are said, in their order. Seen live (q7_s25_stun_stars): Slime Bomb's
// Stun drew one star on both heroes and they went again before the next battle line; keeping only the latest state
// gave "The party no longer stunned." twice with no stun said between.
tba_stunTurns = function(it) { var r = false; for (h in tba_stunHeld) if (h[0] == it[0] && (h[1] > 0) != (it[1] > 0)) r = true; r; };
// the units of a grouped line in place order: the party's side first, by place (a summon's after), then the enemies
tba_unitSort = function(b, us) {
  var ks = [];
  for (u in us) {
    var sd = tba_teamOf(b, u); var tm = sd == 1 ? b.team1 : (sd == 2 ? b.team2 : null); var pp = Reflect.field(u, "partyPosition");
    var kp = [(sd == 0 ? 3 : sd) * 100000 + (pp == null || pp < 0 ? 50 : pp) * 1000 + (tm == null ? 0 : tm.indexOf(u)), u]; ks.push(kp);
  }
  var r = []; for (x in tba_byFirst(ks)) r.push(x[1]);
  r;
};
tba_unitSig = function(b, us) {
  var s = [];
  for (u in us) { var sd = tba_teamOf(b, u); var tm = sd == 1 ? b.team1 : (sd == 2 ? b.team2 : null); s.push(Std.string(sd) + "." + (tm == null ? tba_name(u) : Std.string(tm.indexOf(u)))); }
  s.join("|");
};
// the words for a set of units (in place order): "the party", "all enemies", "everyone", or the names
tba_unitWho = function(b, us) {
  var ws = [];
  for (side in [1, 2, 0]) {
    var mine = []; for (u in us) if (tba_teamOf(b, u) == side) mine.push(u);
    if (mine.length > 0) {
      var team = side == 1 ? b.team1 : (side == 2 ? b.team2 : null); var stand = 0; var got = 0;
      if (team != null) for (f in team) if (f != null && f.isDummy != true && f.isDead != true && f.isDowned != true && !tba_isSummonF(f)) { stand++; if (mine.indexOf(f) >= 0) got++; }
      if (side != 0 && stand > 1 && got == stand) ws.push(side == 1 ? "the party" : "all enemies");
      else { var nm = []; for (u2 in mine) nm.push(tba_name(u2)); ws.push(tba_namesJoin(nm)); }
    }
  }
  ws.length == 2 && ws[0] == "the party" && ws[1] == "all enemies" ? "everyone" : ws.join(", ");
};
// a grouped line's popups: [name, up or down, count] in order, "Speed, Technique and Power up", a counted one apart with
// its count, "Discipline up x3", the ups first
tba_popItems = function(keys) {
  var parts = [];
  for (d in ["up", "down"]) {
    var plain = []; var counted = [];
    for (k in keys) if (k[1] == d) { if (k[2] > 1) counted.push(k[0] + " " + d + " x" + k[2]); else plain.push(k[0]); }
    if (plain.length > 0) parts.push(tba_andJoin(plain) + " " + d);
    for (cw in counted) parts.push(cw);
  }
  parts.join(", ");
};
tba_popLines = function(b) {
  var keys = []; var kus = [];
  for (h in tba_popHeld) {
    var at = -1; var i = 0; while (i < keys.length) { if (at < 0 && keys[i][0] == h[1] && keys[i][1] == h[2] && keys[i][2] == h[3]) at = i; i++; }
    if (at < 0) { keys.push([h[1], h[2], h[3]]); kus.push([h[0]]); } else if (kus[at].indexOf(h[0]) < 0) kus[at].push(h[0]);
  }
  var sigs = []; var lk = []; var lu = []; var j = 0;
  while (j < keys.length) {
    var us = tba_unitSort(b, kus[j]); var sg = tba_unitSig(b, us); var at2 = sigs.indexOf(sg);
    if (at2 < 0) { sigs.push(sg); lk.push([keys[j]]); lu.push(us); } else lk[at2].push(keys[j]);
    j++;
  }
  var r = []; var m = 0;
  while (m < sigs.length) { r.push(tba_capFirst(tba_unitWho(b, lu[m])) + ": " + tba_popItems(lk[m])); m++; }
  r;
};
tba_stunLines = function(b) {
  var r = []; var segs = []; var mx = 0;
  for (h in tba_stunHeld) if (h[1] > mx) mx = h[1];
  var n = mx;
  while (n >= 1) {
    var us = []; for (h2 in tba_stunHeld) if (h2[1] == n) us.push(h2[0]);
    if (us.length > 0) segs.push(tba_unitWho(b, tba_unitSort(b, us)) + " stunned, " + n + (n == 1 ? " star" : " stars"));
    n--;
  }
  if (segs.length > 0) r.push(tba_capFirst(segs.join("; ")));
  var ends = []; for (h3 in tba_stunHeld) if (h3[1] == 0) ends.push(h3[0]);
  if (ends.length > 0) r.push(tba_capFirst(tba_unitWho(b, tba_unitSort(b, ends)) + " no longer stunned"));
  r;
};
// the held lines said into res, the kind held first before the other, and the lists emptied
tba_holdRelease = function(res, b) {
  if (tba_popHeld.length > 0 || tba_stunHeld.length > 0 || tba_sleepHeld.length > 0) {
    // (2026-12-08) three kinds, the sleep timer's rises among them: each kind's lines in the order its first item was held
    var kinds = [];
    if (tba_popHeld.length > 0) { var kp = [tba_popHeld[0][4], tba_popLines(b)]; kinds.push(kp); }
    if (tba_stunHeld.length > 0) { var ks = [tba_stunHeld[0][2], tba_stunLines(b)]; kinds.push(ks); }
    if (tba_sleepHeld.length > 0) { var kz = [tba_sleepHeld[0][2], tba_sleepLines(b)]; kinds.push(kz); }
    kinds.sort(function(ka, kb) { ka[0] < kb[0] ? -1 : (ka[0] > kb[0] ? 1 : 0); });
    for (kd in kinds) for (l in kd[1]) { var hr = ["Q", "combat", "word", l, ""]; res.push(hr); }
    tba_popHeld = []; tba_stunHeld = []; tba_sleepHeld = [];
  }
  0;
};
// the end of a battle look: this look's records from index from read in order (above)
tba_holdPass = function(out, from, b) {
  if (out.length > from) {
    var res = []; var i = from;
    while (i < out.length) {
      var r = out[i];
      if (r.length > 3 && r[0] == "C" && r[1] == "hold") {
        var it = tba_holdNew[Std.parseInt(Std.string(r[3]))];
        if (it != null) { if (r[2] == "stun" && tba_stunTurns(it)) tba_holdRelease(res, b); tba_holdAdd(Std.string(r[2]), it); }
      }
      else {
        if (r[0] != "C" && !StringTools.endsWith(Std.string(r[1]), "-unspoken")) tba_holdRelease(res, b);
        res.push(r);
      }
      i++;
    }
    out.splice(from, out.length - from);
    for (x in res) out.push(x);
  }
  tba_holdNew = [];
  0;
};
tba_holdDrop = function(out, why) {
  var n = tba_popHeld.length + tba_stunHeld.length + tba_sleepHeld.length;
  if (n > 0) out.push(["C", "log", "held popups, stuns and sleep timers (" + n + ") dropped: " + why]);
  tba_popHeld = []; tba_stunHeld = []; tba_sleepHeld = []; tba_holdNew = [];
  0;
};
// ---- FLOATING WORDS: whose word. (2026-12-06, the owner's "floating words given to the wrong fighter".) The rule had
// been: the fighter of the hit or effect that came just before the word in the same frame, whenever the word appeared
// within 200 pixels of that fighter's figure; else the nearest figure. Fighters stand closer than 200 pixels, so a word
// over one blob went to its neighbour (b6: three IMMUNE words over Red Blob A, B and C said "Red Blob C: immune." twice
// and "Red Blob B" once; b17: RESISTED over Leon said "Wensho", who had just been missed). Now:
//   IMMUNE: the game's own nullify record stands behind it (type 7, "Absorb Fire", "Absorb Poison", the Troll's and the
//     Caveman's "Thick Skull"), so the word is tied to that record's fighter: of this action's nullify records not yet
//     given one (a block's excepted), the one whose fighter stands nearest the word, when near it. (Live run of batch 3, bug 3: only records
//     named "Absorb..." were taken, in record order, so Thick Skull's were skipped and the word went by position, from
//     the figures' corners: "Brute: immune." over the Troll. Every nullify record now, and distances from the centres.)
//   RESISTED: a fighter this action's records landed on (a hit, not a miss, or a nullify record) or the target
//     announced, the one nearest the word, when within 200 pixels;
//   any word else, and those two when no record fits: the fighter of the hit or effect just before, only when no other
//     fighter's figure is within 200 pixels of the word; otherwise the nearest figure.
tba_nearestOf = function(cs, t) {
  var best = null; var bd = 1e12;
  for (c in cs) { var sp = c == null ? null : Reflect.field(c, "_sprite"); if (sp != null) { var d = tba_figD2(sp, t); if (d < bd) { bd = d; best = c; } } }
  best;
};
tba_nearWord = function(c, t) { var sp = c == null ? null : Reflect.field(c, "_sprite"); sp != null && Math.abs(tba_cx(sp) - tba_cx(t)) < 200 && Math.abs(tba_cy(sp) - tba_cy(t)) < 200; };
tba_wordFighter = function(b, o, w, lastOwner) {
  var ow = null; var up = w.toUpperCase(); var now = tba_fighters(b);
  if (up == "IMMUNE") {
    var bi = -1; var bd2 = 1e12; var k = 0;
    while (k < tba_actNull.length) { var nr = tba_actNull[k]; var nsp = nr[0] == null ? null : Reflect.field(nr[0], "_sprite"); if (nr[1] != true && nr[3] != true && nsp != null && now.indexOf(nr[0]) >= 0) { var dd = tba_figD2(nsp, o); if (dd < bd2) { bd2 = dd; bi = k; } } k++; }
    if (bi >= 0 && tba_nearWord(tba_actNull[bi][0], o)) { ow = tba_actNull[bi][0]; tba_actNull[bi][1] = true; }
  }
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
        // (2026-12-07, item 52) an attribute popup at Full battle speech is held and said grouped (HELD AND GROUPED); a
        // popup the mechanics table words (PROGRESS+, a change of turn progress) is a line as before
        var pk = popup ? StringTools.trim(w.substr(0, w.length - 1)) + w.charAt(w.length - 1) : w;
        if (popup && ow != null && tba_verbosity >= 3 && tba_mech("word:" + pk) == null) tba_popHold(out, ow, w);
        else tba_cline(out, tba_wordRepeat(ow, w, tba_wordLine(ow, w, popup)));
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
            // (2026-12-07, item 49 (4)) the count right after the name, before any words after a comma, as tba_fold has it:
            // "Leon: Protect x3, to Lydia, Wensho, Claire" (it had been "Leon: Protect, to Lydia x3", the link naming only
            // the first ally; the link now names each, mechanics.hx tba_linkWords)
            var cwc = cw0.indexOf(", "); var cwn = cwc < 0 ? cw0 + " x" + k2 : cw0.substr(0, cwc) + " x" + k2 + cw0.substr(cwc);
            if (cw.length > 0) sc.push(cwn + (fcw != null ? tba_causeWords(fcw, o.character, cn2) : tba_stackCause(cn2, o.character)) + cwf);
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
            // the figure goes with its icons, and the death line follows. Item 20, R9: a downing in the same action
            // too, its downed line following. The names are still kept for the rise and death-mark rules below.)
            // (2026-12-07, item 49 (5): and none while it stays downed or dead, tba_lossQuiet. Item 49 (13): a loss whose
            // effect still has a number recorded on this fighter and not yet said waits for that number, LOSSES AFTER
            // THEIR LAST TICK below)
            if (o.character == null || !tba_lossQuiet(o.character)) tba_lossSay(out, o.character, before, tba_fxWho(o) + " loses " + tba_fold(sl) + ldc);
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
  if (sc != null && (sc != tba_ownTurnChar || b.battleTurns.length != tba_ownTurnCount) && !tba_battleDecided(b)) {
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
// ---- (2026-12-07, item 49 (12)) THE BATTLE DECIDED. Once one side has nobody standing (no fighter that is not a summon,
// not dead and not downed: the game ends a battle then, killing a side's downed when its last one falls), the battle is
// over in all but the game's own word for it, which can come a frame later. Heard in play (2026-12-06, the blobs): the last
// Red Blob died, "Zane back to 7." (a turn-order report), then "Javed's turn. HP 366/956, MP 331/341, Resist x2" and
// "Skill. Show your available skills. 1 of 8" in the frame before "Victory.": the game opened Javed's menu for one frame.
// While the battle is decided, the next turn is not said: no hero's turn line and no line for its action menu
// (core.hx), no uncontrolled turn or summon's turns-left line, and no turn-order report. A key pressed meanwhile still
// says the menu it lands on, and if the battle goes on after all (a new wave arriving), the turn and its menu are said
// as soon as someone stands on both sides again. Once the game has ended the battle (postBattle), never.
tba_lookInput = false;      // a key or button came with this look (sync.hx)
tba_standing = function(team) { var n = 0; if (team != null) for (c in team) if (c != null && c.isDummy != true && c.isSummoned != true && c.isDead != true && c.isDowned != true) n++; n; };
// (Batch 3 review, finding 2) the game's own end test, BattleState.checkForEnd (L1714 to L1724, read in the decompile),
// ends a side's battle a second way: any fighter of it that is a boss (isBoss), downed and marked forcedDeath (the Hell
// Pit's Demon General: "its death fells the rest"), whoever else still stands. So the battle is decided then too.
tba_bossFelled = function(team) { var r = false; if (team != null) for (c in team) if (c != null && Reflect.field(c, "isBoss") == true && c.isDowned == true && Reflect.field(c, "forcedDeath") == true) r = true; r; };
tba_battleDecided = function(b) { b != null && (b.postBattle == true || tba_standing(b.team1) == 0 || tba_standing(b.team2) == 0 || tba_bossFelled(b.team1) || tba_bossFelled(b.team2)); };
// whether a hero's turn line and its action menu's line are held: the battle decided, and no key this look (or over)
tba_turnHeld = function(b) { b != null && tba_battleDecided(b) && (b.postBattle == true || !tba_lookInput); };
tba_menuHeld = function(c) { var hb = Reg.getBattleState(); hb != null && c != null && c == hb.actionChrome && tba_turnHeld(hb); };
// a hero's turn: said when the action menu takes the selection for a new turn; HP and MP as the hero's name panel shows them
tba_battleTurn = function(out, b) {
  var ac = b.actionChrome; var ch = b.selectedCharacter;
  if (ac != null && ac.hasInputFocus && ac.exists && ch != null && Reg.getBottomLevelState() == b && (ch != tba_turnChar || b.battleTurns.length != tba_turnCount) && !tba_turnHeld(b)) {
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
    tba_lossRelease(out, true);      // (2026-12-07) a loss still waiting for its tick comes before the turn (LOSSES AFTER THEIR LAST TICK)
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
  else { var nms = []; for (h in has) nms.push(tba_name(h)); r = tba_namesJoin(nms); tba_placeWhole = nms.join(", "); }      // (GROUPED NAMES)
  r;
};
tba_placeWhole = "";      // the names tba_placeWho joined, each whole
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
      if (tba_verbosity >= 2) {
        tba_placeWhole = ""; var pw = tba_placeWho(b, pn); var pl = pn + (pw == "" ? "" : " on " + pw) + (pd == "" ? "" : ": " + pd);
        tba_cline(out, pl); if (tba_placeWhole != "") tba_noteFull(pl, pn + " on " + tba_placeWhole + (pd == "" ? "" : ": " + pd));
      }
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
// TICKS (owner, 2026-12-06 evening, item 37: "a general speech policy that distinguishes between a hit and a tick").
// A tick is damage the game records at a turn's start or end with no action of its own (Damage.flag TurnEnd, the
// test C5 keeps causes by, tba_causeOf). It leads with its effect, as an actor leads its skill, and its fighters'
// numbers then carry no cause: "Snake Bite Coating: Zombie takes 40 Poison." Fighters ticking from one effect in one
// strike are one sentence, the damage type said once (the sentence is one type): "Combust: Brute A takes 43 Fire;
// Brute C 42; Disciple 24." A share or transfer of a tick's damage (Dark Bond, Protect: the game moves it, isRedirect
// or a parent, and it carries the tick's effect) goes with its tick: "Combust: Brute A takes 15 Fire, Dark Bond for
// Lydia." A hit keeps its shape, procs inside a strike (Melt Armor's) with it. Uniform: a tick always has this shape.
// Before: "Zombie takes 40 Poison, Snake Bite Coating."; "Brute A takes 43 Fire, Combust; Brute C 42 Fire, Combust".
//
// (2026-12-07, the batch 2 review's finding 5) A swallowed fighter's tick carries no skill; the number's handler names
// the swallowing effect the fighter holds ("Big Slam", enemies.hx), and the tick leads with it. On the frame the fighter
// is spat out the effect is gone before the last tick is drawn, so that tick had come in the other shape. The
// swallowing is now noted when the tick's record is read, from the live effect or, failing it, from the effects as they
// stood at the end of the look before (tba_swPrev, kept by tba_swLook), and the number and its lead use that note.
tba_swTicks = []; tba_swPrev = [];
tba_swNote = function(c, d) {
  var dsk = Reflect.field(d, "skill"); var nm = dsk == null || tba_cn(dsk) == "String" ? null : dsk.get_name();
  if (c != null && c.isDummy != true && (nm == null || Std.string(nm) == "" || Std.string(nm) == "null")) {
    var w = tba_enSwWords(c);
    if (w == "") { var i = 0; while (i < tba_swPrev.length) { if (tba_swPrev[i][0] == c) w = tba_swPrev[i][1]; i++; } }
    if (w != "") { tba_swTicks.push([d, w]); if (tba_swTicks.length > 40) tba_swTicks.shift(); }
  }
  0;
};
tba_swTickWords = function(d) { var r = ""; for (x in tba_swTicks) if (x[0] == d) r = x[1]; r; };
tba_swLook = function(b) { var p = []; for (c in tba_fighters(b)) { var w = tba_enSwWords(c); if (w != "") p.push([c, w]); } tba_swPrev = p; 0; };
// one hit's line taken apart: [kind, fighter, who, type, value, crit, words after the number, source, line, damage,
// tick]. kind "dmg": a hit, "X takes N[ Type][, crit]" and words after a comma; "heal": "X heals N", alone or with its
// source's name; "line": anything else, said as it is. tick: for a tick, its effect (the cause its line led with), and
// the words after the number are then the rest after that cause; "" for anything else (TICKS above)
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
    // a tick: its cause is the first of the words after its number (TICKS above). A tick that carries no skill of its
    // own (a hero swallowed by a blob: its poison, which enemies.hx's number handler names after the swallowing effect,
    // "Iana takes 88 Poison, Big Slam") leads with that word when it is the name of an effect the fighter holds
    var tick = ""; var fl = Reflect.field(d, "flag");
    if (kind == "dmg" && fl != null && Std.string(fl) == "TurnEnd") {
      var lw = src;
      if (lw == "" && t != null && t.isDummy != true && t.battleEffects != null && StringTools.startsWith(tail, ", ")) {
        var g1 = tail.substr(2); var gc = g1.indexOf(", "); if (gc >= 0) g1 = g1.substr(0, gc);
        for (fn in tba_fxList(t.battleEffects)) if (lw == "" && tba_mechCause(tba_mech(fn), fn) == g1) lw = g1;
        // (2026-12-07, the batch 2 review's finding 5) or the swallowing noted when the number's record was read: on the
        // frame the hero is spat out the effect is gone before its last tick is drawn, and the tick had come in the hit
        // shape ("Iana takes 88 Poison, Big Slam." beside "Big Slam: Iana takes 88 Poison." on the frames before)
        if (lw == "" && tba_swTickWords(d) == g1) lw = g1;
      }
      if (lw != "" && (tail == ", " + lw || StringTools.startsWith(tail, ", " + lw + ", "))) { tick = lw; tail = tail.substr(lw.length + 2); }
    }
    r = [kind, t, who, ty, vn, crit, tail, src, ln, d, tick];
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
// Melt Armor 180").
// (2026-12-06, item 36: a cause said once) A source whose words begin with another source's name and a comma (a share
// of that cause moved onto this fighter: "Combust, Dark Bond for Lydia" beside "Combust") says only the rest of its
// words, right after that source: "Brute A takes 58 Fire, Combust 43, Dark Bond for Lydia 15" (it had been "Combust
// 43, Combust, Dark Bond for Lydia 15").
// (item 37) A number whose parts are all ticks of one effect leads with that effect (TICKS): the parts that are the
// tick's own are not named again, and only the others are: "Combust: Brute A takes 58 Fire, Dark Bond for Lydia 15".
// A number mixing a tick with anything else is a hit, and the tick's part says its effect as before.
// (2026-12-07, item 49 (6)) A number whose parts are all ticks, of two effects or more (two poisons ticking together,
// drawn as one number because they share a type), leads with each effect and its own part, in the order they were
// recorded: "Snake Bite Coating 59, Spiderling Bite 21: Sabertooth A takes 80 Poison." It had fallen back to the hit
// shape, "Sabertooth A takes 80 Poison, Snake Bite Coating 59, Spiderling Bite 21.", while the Rend tick beside it led
// with its effect: a tick now always leads. (One effect leads alone, its part being the whole number, as before.)
// (2026-12-07, the review's nit) A share of a share (its words begin with another share's) is said after its own parent,
// the longest source its words begin with, and only the rest of its words: before, the shortest was taken, so the middle
// share's words were said again ("Dark Bond for Lydia 15, Dark Bond for Lydia, Protect for Wensho 5" named Lydia twice;
// now "Dark Bond for Lydia 15, Protect for Wensho 5").
tba_mergeParts = function(parts, g) {
  var f = parts[g[0]]; var r = f;
  if (g.length > 1) {
    // the effects the parts tick from, in record order, each with the sum of its own parts (its shares not counted)
    var effs = []; var esub = []; var allTick = true;
    for (k0 in g) { var q0 = parts[k0]; if (q0[10] == "") allTick = false; else { var ei = effs.indexOf(q0[10]); if (ei < 0) { effs.push(q0[10]); esub.push(0); ei = effs.length - 1; } if (q0[6] == "") esub[ei] += q0[4]; } }
    var te = "";      // the effect (or effects, each with its part) the number leads with, or ""
    if (allTick && effs.length == 1) te = effs[0];
    else if (allTick && effs.length > 1) { var lws = []; var li = 0; while (li < effs.length) { lws.push(esub[li] > 0 ? effs[li] + " " + Std.string(esub[li]) : effs[li]); li++; } te = lws.join(", "); }
    var sum = 0; var crit = false; var tails = []; var srcs = []; var subs = []; var named = true;
    for (k in g) {
      var p = parts[k]; sum += p[4]; if (p[5] == true) crit = true;
      var tl = p[10] != "" && te == "" ? ", " + p[10] + p[6] : p[6];      // a tick's cause put back in a number that does not lead with it
      tails.push(tl);
      if (!(te != "" && tl == "")) {      // (a part that is the leading tick's own is in the total only)
        var sn = tl == "" ? p[7] : tl.substr(2); if (sn == "") named = false;
        var si = srcs.indexOf(sn); if (si < 0) { srcs.push(sn); subs.push(p[4]); } else subs[si] += p[4];
      }
    }
    var same = true; for (x in tails) if (x != tails[0]) same = false;
    var tail = tails[0];
    if (!same && named && srcs.length > 0) {
      // each source's parent: the longest other source its words begin with, followed by a comma; each source said
      // once, after its parent, with only the rest of its words (2026-12-07: the longest, so a share of a share does not
      // say its parent's words again); the sources in their order, each followed by its own shares, depth first
      var par = []; var j = 0;
      while (j < srcs.length) { var pj = -1; var m = 0; while (m < srcs.length) { if (m != j && StringTools.startsWith(srcs[j], srcs[m] + ", ") && (pj < 0 || srcs[m].length > srcs[pj].length)) pj = m; m++; } par.push(pj); j++; }
      var ws = []; var stk = []; j = srcs.length - 1;
      while (j >= 0) { if (par[j] < 0) stk.push(j); j--; }
      while (stk.length > 0) {
        var sx = stk.pop();
        ws.push((par[sx] < 0 ? srcs[sx] : srcs[sx].substr(srcs[par[sx]].length + 2)) + " " + subs[sx]);
        var m2 = srcs.length - 1; while (m2 >= 0) { if (par[m2] == sx) stk.push(m2); m2--; }
      }
      tail = ", " + ws.join(", ");
    }
    r = [f[0], f[1], f[2], f[3], sum, crit, tail, f[7], f[8], f[9], te];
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
// C2: the words of one fighter's numbers in a sentence (items: [first place, part, count]), after "takes"; ty "" says
// no type (a tick's sentence says it once, at its first fighter: TICKS)
tba_entryWords = function(items, ty, tail) {
  var tw = ty == "Physical" || ty == "" ? "" : " " + ty; var r = "";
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
// they first land), each fighter (with its words after the number) once, in the order its first number lands. typeOnce
// (a tick's sentence, TICKS): the type is said at the first fighter only
tba_dmgSentence = function(chunk, typeOnce) {
  var ents = [];      // [fighter, words after the number, name, type, items]
  for (it in chunk) {
    var p = it[1]; var e = null;
    for (x in ents) if (e == null && x[0] == p[1] && x[1] == p[6]) e = x;
    if (e == null) { e = [p[1], p[6], p[2], p[3], []]; ents.push(e); }
    e[4].push(it);
  }
  var r = ""; var n = 0;
  for (e2 in ents) { r += (n == 0 ? e2[2] + " takes " : "; " + e2[2] + " ") + tba_entryWords(e2[4], typeOnce == true && n > 0 ? "" : e2[3], e2[1]); n++; }
  r;
};
// a list of [first place, ...] in the order of first places (a repeat may have moved one earlier, as drawn)
tba_byFirst = function(l) { var r = []; for (x in l) { var at = r.length; while (at > 0 && r[at - 1][0] > x[0]) at--; r.insert(at, x); } r; };
// (2026-12-07, item 38, owner: "Fix thorns.") DAMAGE SENT BACK CLOSES THE STRIKE. Damage a strike sends back onto its own
// attacker (Thorns, Reflector Shield and the other reflections, a recoil such as Dropkick's, a block of that recoil) is
// said after everything else the strike did, so the struck come first. The game records a reflection inside the hit
// that causes it, before that hit, with the same delay, so landing order had put it first: "Sabertooth A takes 19,
// Thorns; Wensho 371." (heard in play, 2026-12-06) is now "Wensho takes 371; Sabertooth A 19, Thorns."; "Ka takes 6,
// Thorns; Leon 45, crit, Protect for Wensho." is now "Leon takes 45, crit, Protect for Wensho; Ka 6, Thorns." The
// attacker is the fighter whose skill record began this action, in this battle turn (tba_lastActor); misses, heals and
// ticks keep their places; a strike that lands only on its attacker is unchanged. Uniform: wherever its hits are said
// (a strike, a volley, late or older hits), the attacker's damage closes the sentence of its type, and a sentence that
// holds only the attacker's damage comes after the others.
tba_backLast = function(hits) {
  var r = hits; var bb = Reg.getBattleState(); var at = tba_lastActor;
  if (at != null && bb != null && bb.battleTurns.length == tba_lastTurns && hits.length > 1) {
    var front = []; var back = [];
    for (h in hits) {
      var d = h[0]; var ty = Std.string(d.type); var fl = Reflect.field(d, "flag");
      if (h[1] == at && d.didMiss != true && ty != "Miss" && ty != "Healing" && ty != "MPHealing" && (fl == null || Std.string(fl) != "TurnEnd")) back.push(h); else front.push(h);
    }
    if (front.length > 0 && back.length > 0) r = front.concat(back);
  }
  r;
};
// the lines of hits recorded together ([damage, fighter] pairs, in landing order): THE STRIKE'S WORDS above. Gives the
// lines said.
tba_sayHits = function(out, hits) {
  var parts = []; for (h in tba_backLast(hits)) { var hp = tba_hitParts(h[0], h[1]); if (hp != null) parts.push(hp); }
  // (TICKS) a share or transfer the game moved (isRedirect, or a parent) that carries the effect of a tick of this
  // strike, with that effect first after its number, goes with its tick
  var tfx = []; for (pt in parts) if (pt[10] != "" && tfx.indexOf(pt[10]) < 0) tfx.push(pt[10]);
  if (tfx.length > 0) for (ps in parts) if (ps[0] == "dmg" && ps[10] == "" && ps[7] != "" && tfx.indexOf(ps[7]) >= 0 && (Reflect.field(ps[9], "isRedirect") == true || Reflect.field(ps[9], "parent") != null) && (ps[6] == ", " + ps[7] || StringTools.startsWith(ps[6], ", " + ps[7] + ", "))) { ps[10] = ps[7]; ps[6] = ps[6].substr(ps[7].length + 2); }
  var groups = [];
  if (tba_asDrawn == true) groups = tba_drawnGroups(parts);
  else { var gi = 0; while (gi < parts.length) { groups.push([gi]); gi++; } }
  var segs = []; var types = []; var buckets = []; var bticks = []; var healKeys = []; var healParts = []; var healAt = []; var tails = [];
  for (g in groups) {
    var first = g[0]; for (gk in g) if (gk < first) first = gk;
    var p0 = parts[g[0]];
    if (p0[0] == "dmg") {
      // the damage numbers by type, a repeated number (same fighter, words, value and crit) counted where it first fell
      var dp = tba_asDrawn == true ? tba_mergeParts(parts, g) : p0;
      // (the sentence: its type, the effect it ticks from if it is a tick, and which of this fighter's sets of words after
      // the number in this type, and of this tick, it is)
      var tn = 0; var tk = -1; var ti = 0; while (ti < tails.length) { var tv = tails[ti]; if (tv[0] == dp[1] && tv[1] == dp[3] && tv[3] == dp[10]) { if (tv[2] == dp[6]) tk = tn; tn++; } ti++; }
      if (tk < 0) { tails.push([dp[1], dp[3], dp[6], dp[10]]); tk = tn; }
      var bkey = (dp[10] == "" ? "" : "tick:" + dp[10] + "#") + dp[3] + "#" + tk;
      var bi = types.indexOf(bkey); if (bi < 0) { types.push(bkey); buckets.push([]); bticks.push(dp[10]); bi = types.length - 1; }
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
  // (a tick's sentence leads with its effect, "Combust: Brute A takes 43 Fire; Brute C 42", TICKS)
  var bn = 0;
  for (bk1 in buckets) { var lead = bticks[bn]; bn++; var bk2 = tba_byFirst(bk1); var c = 0; while (c < bk2.length) { var ce = c + 6 > bk2.length ? bk2.length : c + 6; var chunk = bk2.slice(c, ce); tba_segAdd(segs, chunk[0][0], (lead == "" ? "" : lead + ": ") + tba_dmgSentence(chunk, lead != "")); c = ce; } }
  var hj = 0; while (hj < healKeys.length) { tba_segAdd(segs, healAt[hj], tba_healWords(healParts[hj])); hj++; }
  var said = [];
  for (s in segs) { var tx = s[2] > 1 ? s[1] + ", " + s[2] + " times" : s[1]; tba_cline(out, tx); said.push(tx); }
  tba_lossRelease(out, false);      // (2026-12-07, item 49 (13)) a loss that waited for these numbers (LOSSES AFTER THEIR LAST TICK)
  said;
};
// ---- (2026-12-07, item 49 (13)) LOSSES AFTER THEIR LAST TICK. The game ends an effect and writes its last tick in the
// same moment, and draws the tick's number a few frames later, so the loss was said first: "Sabertooth A loses Rend."
// then "Rend: Sabertooth A takes 52." (heard in play five times, 2026-12-06). Now a loss line whose
// fighter has a number of a lost effect recorded and not yet said (in tba_dmgRecs, the damage's skill being the effect)
// waits for it and is said right after the lines that say it: "Rend: Sabertooth A takes 52." then "Sabertooth A loses
// Rend." Only numbers recorded in this turn are waited for (tba_turnRecs; one never drawn from an earlier turn is not).
// Tied to the number, never to a time; should the number not come, the next skill record, a hero's turn line or the
// battle's end says whatever still waits (not the turn passing: a turn-end tick can be drawn just after it).
tba_lossHeld = [];      // [the loss line, the damage records it waits for, its fighter]
tba_lossSay = function(out, c, names, line) {
  var w = [];
  if (c != null) for (dr in tba_dmgRecs) if (dr[0] == c && dr[1].didMiss != true && tba_turnRecs.indexOf(dr[1]) >= 0) { var dsk = Reflect.field(dr[1], "skill"); var dn = dsk == null || tba_cn(dsk) == "String" ? null : dsk.get_name(); if (dn != null && names.indexOf(Std.string(dn)) >= 0) w.push(dr[1]); }
  if (w.length > 0) tba_lossHeld.push([line, w, c]); else tba_cline(out, line);
  0;
};
// the losses no longer waiting for a number (all: every one still held). (Batch 3 review, finding 3) A held loss whose
// fighter has since been downed or killed (its record read: tba_lossQuiet, item 49 (5)) is not said: a loss line after
// "Sabertooth A dies." is what item 20, C4 and 49 (5) rule out. Its dev log note says so.
tba_lossRelease = function(out, all) {
  if (tba_lossHeld.length > 0) {
    var keep = []; var go = [];
    for (h in tba_lossHeld) { var left = false; if (!all) for (d in h[1]) for (dr in tba_dmgRecs) if (dr[1] == d) left = true; if (left) keep.push(h); else go.push(h); }
    tba_lossHeld = keep;
    for (h2 in go) { if (h2[2] != null && tba_lossQuiet(h2[2])) out.push(["C", "log", "held loss [" + h2[0] + "] not said: its fighter is downed or dead"]); else tba_cline(out, h2[0]); }
  }
  0;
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
  tba_actHit = []; tba_actNull = []; tba_actDead = []; tba_actWords = [];      // (2026-12-06: THIS ACTION'S RECORDS end with the turn)
  0;
};

tba_syncBattle = function(out, flags) {
  var b = Reg.getBattleState(); var hs0 = out.length;      // (HELD AND GROUPED: this look's records start at hs0)
  if (b == null) { tba_holdDrop(out, "no battle"); tba_b = null; tba_evq = []; tba_burstTurnEnd(out); tba_lossRelease(out, true); tba_burstB = null; tba_burstWho = null; }
  else {
    if (b != tba_b) {
      // a new battle: what is already there is not news
      tba_holdDrop(out, "a new battle");
      tba_b = b; tba_nrec = 0; for (t in b.battleTurns) if (t != null && t.actions != null) tba_nrec += t.actions.length;
      tba_fxObjs = []; tba_fxNames = []; tba_fxDurs = []; tba_turnChar = null; tba_turnCount = -1; tba_icWho = []; tba_icHave = []; tba_icPend = []; tba_icGone = []; tba_icTurn = []; tba_icSettled = []; tba_icParty = []; tba_critWho = []; tba_stunWho = []; tba_stunN = []; tba_stunDue = []; tba_picHold = []; tba_lineRing = [];
      for (c in tba_fighters(b)) if (c.battleEffects != null) { tba_fxObjs.push(c.battleEffects); tba_fxNames.push(tba_fxList(c.battleEffects)); tba_fxDurs.push(tba_fxDurList(c.battleEffects)); }
      tba_rvChar = null; tba_rvSide = 0; tba_toChar = null; tba_toSnap = null; tba_toMark = -1; tba_toPending = ""; tba_toFree = []; tba_toCauseChars = []; tba_toCauseWords = [];
      tba_slotObjs = []; tba_slotPos = []; tba_ctrSprites = []; tba_ctrFields = []; tba_ctrSeenObjs = []; tba_ctrSeenWords = []; tba_ctrPending = []; tba_ctrLastObjs = []; tba_ctrLastWords = [];
      // (2026-12-06, review B7: the counter lines held for a hero's menu that never came went with the battle, not into
      // the next one's first record; and this action's records and pending joins start afresh)
      tba_ctrHeld = []; tba_actHit = []; tba_actNull = []; tba_actDead = []; tba_joinPend = [];
      // (2026-12-07: the battle's words repeated, held losses, the downed, the replaced deaths and the swallowings noted)
      tba_actWords = []; tba_lossHeld = []; tba_downQuiet = []; tba_replHas = []; tba_replNot = []; tba_replSeen = []; tba_replDone = []; tba_replObjs = []; tba_swTicks = []; tba_swPrev = [];
      tba_replUses = []; tba_replDue = []; tba_replRisen = []; tba_replDownLines = []; tba_replAwait = [];      // (review finding 4: THE REPLACEMENT BY ITS OWN COUNT)
      tba_dmgRecs = []; tba_hitRing = []; tba_endLines = []; tba_goneSaid = []; tba_toJoined = []; tba_lastActor = null; tba_lastSkill = null; tba_lastTarget = null; tba_fieldSeen = []; tba_fieldNames = []; tba_fieldHosts = []; tba_fieldSides = [];
      for (c in tba_fighters(b)) { tba_fieldSeen.push(c); tba_fieldNames.push(tba_name(c)); tba_fieldHosts.push(c.isSummoned == true ? Reflect.field(c, "summoner") : null); tba_fieldSides.push(tba_teamOf(b, c)); }
    }
    // (2026-12-06, owner: the backlog cap is removed; nothing spoken in battle is held back at any speed, so the battle's
    // speed is no longer handed to the library)
    // (2026-12-03) the turn passing to another fighter, or a new battle: the hits of the turn before are done with (STRIKES)
    // (2026-12-07, item 49 (7)) a turn-order report still held for a hero's turn line when the turn passes: the menu
    // never came, so it is said alone now, before anything of the next turn; at the battle's end it is dropped. (Batch 3
    // merge, with item 49 (12): the end is the battle decided, THE BATTLE DECIDED below, a side with nobody standing or
    // the game's own end, as for a report made then (review.hx tba_orderCheck). So a held report is never said after the
    // last blow, neither alone as the turn passes nor in the turn line a key brings while the battle is decided.)
    if (tba_toPending != "" && tba_battleDecided(b)) { out.push(["C", "log", "turn order report [" + tba_toPending + "] held for a turn line, dropped: the battle is decided"]); tba_toPending = ""; }
    if (b == tba_burstB && b.selectedCharacter != tba_burstWho) tba_orderFlush(out);
    if (b != tba_burstB || b.selectedCharacter != tba_burstWho) { tba_burstTurnEnd(out); tba_burstB = b; tba_burstWho = b.selectedCharacter; }
    tba_replScan(out, b);      // (2026-12-07, item 47) a death the game did not record, before what replaces it (REPLACED DEATHS)
    tba_arriveCheck(out, b);
    tba_battleRecords(out, b);
    tba_volleyWatch(out);      // (2026-12-03) a volley's missile timers looked for (VOLLEYS)
    if (b.postBattle == true) { tba_volleyRelease(out, "the battle's end", false); tba_lossRelease(out, true); }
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
    tba_sleepCheck(out, b);      // (2026-12-08, S25) the sleep timer's Z's rising (describe.hx, THE SLEEP TIMER)
    tba_formCheck(out, b);       // (2026-12-08, item 61) an enemy's drawn form changing: "Magma Beast changes form." (describe.hx, THE FORM LINE)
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
    tba_swLook(b);      // (2026-12-07) who is swallowed as this look ends, for a tick read on the next (TICKS)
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
    tba_holdPass(out, hs0, b);      // (2026-12-07, items 52 and 54) held popups and stuns said grouped before the next battle line (HELD AND GROUPED)
  }
  0;
};

"tba ok"
