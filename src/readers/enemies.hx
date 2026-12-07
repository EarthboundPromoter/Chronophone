// readers/enemies.hx - THE ENEMY-SIDE SHARED RULES (drafts batch 5, branch bespoke-drafts-5): resist stacks (S26),
// heroes under an enemy's control (S51), heroes taken out of play (S52), enemies protected by other enemies (S55),
// enemy death and downed triggers (S58), what an enemy holds when the battle opens (S59), attacks turned onto the
// attacker's own side (S60) and hero summons on the enemy side (S63).
//
// One of the mod's reader files (see manifest.txt: after mechanics.hx, before bespoke/*.hx). The HOUSE RULES at the
// top of core.hx bind it, and it ends with "tba ok". Everything here is table entries (mechanics.hx) and handlers
// registered with tba_mechOn, so the battle readers are not changed, with one exception: the table's new "frame"
// point, tba_mechFrame (mechanics.hx since Q7-7's merge), is called once per look from tba_syncBattle (battle.hx, one line). A single-file reload
// of this file adds its handlers a second time: reload everything after editing it.
//
// DRAFTED WITHOUT THE GAME (2026-12-01). Facts marked "read" come from the decompile (Ghidra, read only); facts marked
// "reasoned" are not seen. Nothing here has been run.

// ---- the "frame" point (tba_mechFrame, mechanics.hx since Q7-7's merge): this file's frame handler says what it says
// with tba_cline(ctx.out, ...) and may reword a line already in out (S26: the resist picture and the RESISTED word
// carry no consult point of their own).
tba_enTrace = null;      // dev: set to [] through the bridge to note each decision of this file's rules

// the first effect record on fighter c whose own flag field is the text (the game's own marks: "confused", "taunt"), or null
tba_enFlagged = function(c, flag) {
  var r = null;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (r == null && e != null && e.skill != null && Std.string(Reflect.field(e, "flag")) == flag) r = e;
  r;
};
// an effect record's name as said (its table words)
tba_enFxSay = function(e) { var n = Std.string(e.skill.get_name()); tba_mechCause(tba_mech(n), n); };

// =====================================================================================================
// S26, RESIST STACKS. Read (BattleEffects.addResist, BattleEffects.hx lines 229 to 249): a fighter holds at most
// three (a fourth does nothing); each one added raises the picture assets/images/character_fx/skills/resist.png
// over the figure (RisingIcon.proc), which the floating-picture reader already says ("Chrono Drn A: Resist.", heard
// in the Q7-5 runs). Read (BattleEffects.add, lines 119 to 136): a debuff met by a held resist is refused, one resist
// is spent (removeResist), and the floating word RESISTED rises (hitfx.Resisted.proc, after a delay), already said
// ("Cryo Trt A: resisted.", acceptance 06). The count itself is drawn beside an aimed-at figure ("Resist x2",
// HitChanceText, already said on target rows) and as a row of the status screen's Active Effects list.
// Added here: the count the fighter now holds, in the game's own form, on the picture line ("Armor Drn: Resist x3."
// for Hardened's three at the opening) and on the RESISTED line with what was resisted, the skill just announced
// ("Armor Drn: resisted, Chill, Resist x2."); "Resist x2" on the hero's turn line, not on review lines (Q7-7: their
// effect list has it), not on a target row (the hit-chance words say it there) nor on the status screen (its list has the row).
tba_enResistOf = function(c) { var n = c == null || c.battleEffects == null ? null : Reflect.field(c.battleEffects, "resists"); n == null ? 0 : n; };
tba_enResistWords = function(n) { tba_mechGet("resist count", "say", "Resist") + " x" + n; };
tba_enRewordResist = function(out, b) {
  for (rec in out) if (rec != null && rec.length >= 4 && rec[0] == "Q" && rec[1] == "combat" && rec[2] == "word") {
    var t = Std.string(rec[3]); var done = false;
    for (c in tba_fighters(b)) if (!done) {
      var nm = tba_name(c);
      if (t == nm + ": Resist") { done = true; var n = tba_enResistOf(c); if (n > 0) rec[3] = nm + ": " + tba_enResistWords(n); }
      // (2026-12-06, review B4: the skill just announced is named only when this fighter was that action's target or one
      // its records landed on, tba_actTouched; a resist elsewhere in that moment has no cause the mod is sure of, so
      // none: "Leon: resisted, Split Arrow, Resist x3." in the middle of Iana's Split Arrow on the blobs is now "Leon:
      // resisted, Resist x3.")
      else if (t == nm + ": resisted") { done = true; var n2 = tba_enResistOf(c); rec[3] = t + (tba_actTouched(c) ? tba_recentCause(c, true) : "") + (n2 > 0 ? ", " + tba_enResistWords(n2) : ""); }
      if (done && tba_enTrace != null) tba_enTrace.push("S26 " + t + " -> " + Std.string(rec[3]));
    }
  }
  0;
};
tba_enResistState = function(c) {
  var r = ""; var n = tba_enResistOf(c);
  if (n > 0 && tba_cn(Reg.getBottomLevelState()) != "BattleStatusState") {
    var shown = false; for (hw in tba_hitWords(c)) if (StringTools.startsWith(hw, "Resist x")) shown = true;
    if (!shown) r = tba_enResistWords(n);
  }
  r;
};
// (Q7-7 live: not on review lines either. Their effect list already carries the icon row's resist picture with its
// count, "effects: Resist x3, Core Surge", so the state words said it twice: "Armor Drn, ..., Resist x3, effects:
// Resist x3, ...". The count stays on the hero's turn line, which lists no effects.)

// =====================================================================================================
// S51, HEROES UNDER AN ENEMY'S CONTROL. Read: Gaze.proc, StrangeSpores.proc, InvadeMind.proc, Carnage._handleTarget
// and Madness._handleTarget each add an effect record whose own flag is "confused" (the same flag ZombieBurst uses);
// its canTakeTurnEffect takes the turn from the player, and its onTurnStartEffect plays the turn through
// BattleAI.handleSkill (a record by the hero, in its own turn, on an ally: "Zeke: Fight on Vikki.", heard under Gaze
// in the census, with no word that he was made to). Added: that record names it, by the game's own flag, whatever
// the skill: "Zeke: Fight on Vikki, confused, Gaze." If the game opens a menu for a confused hero after all (the
// census's live question), the turn line says it instead ("Zeke's turn. HP ..., confused, Gaze") and the record
// does not repeat it. The confused effect is remembered from the last look, in case the forced action ends it in
// the same moment. Only the party's side: enemies made to act are S21's (Q7-6).
// Taunts: read (Taunt._handleTarget, Entice, Boast, Barricade): the taunted fighter holds an effect of the
// taunter's own Taunt skill flagged "taunt"; its gain is already "Zeke gains Taunt, to Deathcap." (S08's entry).
// Added: the hero's turn line says "taunted by Deathcap".
tba_enConfWho = []; tba_enConfWhat = []; tba_enConfB = null;
tba_enConfusedNow = function(c) { var e = tba_enFlagged(c, "confused"); e == null ? "" : tba_enFxSay(e); };
tba_enConfusedBy = function(c) {
  var r = tba_enConfusedNow(c);
  if (r == "") { var at = tba_enConfWho.indexOf(c); if (at >= 0) r = tba_enConfWhat[at]; }
  r;
};
tba_enConfNote = function(b) {
  if (tba_enConfB != b) { tba_enConfB = b; tba_enConfWho = []; tba_enConfWhat = []; }
  for (c in b.team1) if (c != null && c.isDummy != true) {
    var w = tba_enConfusedNow(c); var at = tba_enConfWho.indexOf(c);
    if (at < 0) { tba_enConfWho.push(c); tba_enConfWhat.push(w); } else tba_enConfWhat[at] = w;
  }
  0;
};
tba_mechOn("skill", function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState();
  if (r != "" && b != null && c != null && c.isDummy != true && tba_teamOf(b, c) == 1) {
    var cw = tba_enConfusedBy(c);
    if (cw != "") {
      var tg = ctx.target; var own = b.selectedCharacter == c;
      var onAlly = tg != null && tg != c && tg.isDummy != true && tba_teamOf(b, tg) == 1;
      var menuSaid = tba_turnChar == c && tba_turnCount == b.battleTurns.length;
      if ((own || onAlly) && !menuSaid) {
        var w = tba_mechGet("confused", "say", "confused") + ", " + cw;
        r = r.indexOf(", out of turn") >= 0 ? StringTools.replace(r, ", out of turn", ", " + w) : r + ", " + w;
        if (tba_enTrace != null) tba_enTrace.push("S51 " + r);
      }
    }
  }
  r;
});
tba_mechOn("turn", function(point, ctx, line) {
  var c = ctx.who; var ws = [];
  var cw = tba_enConfusedNow(c); if (cw != "") ws.push(tba_mechGet("confused", "say", "confused") + ", " + cw);
  var te = tba_enFlagged(c, "taunt"); var tb = te == null ? null : Reflect.field(te.skill, "character");
  if (tb != null && tb != c && Reflect.field(tb, "battleEffects") != null) ws.push(tba_mechGet("taunted by", "say", "taunted by") + " " + tba_name(tb));
  // S26: the hero's own resist count
  var rw = tba_enResistState(c); if (rw != "") ws.push(rw);
  ws.join(", ");
});
// what makes a hero play itself, named on S21's turn line ("Zeke's turn, uncontrolled, Zombie Burst"): read,
// ZombieBurst.canControlEffect; the husks' charms by the census (Charmer, Dryad, Vampire, Witch: Charm; Judge:
// Subpoena; Magician: Suggestion; they set the "charm" flag BattleAI.canControl tests, read). These names are also
// S21's (Q7-6); a second tba_mechAdd of the same field merges harmlessly.
for (tq5 in ["Zombie Burst", "Charm", "Subpoena", "Suggestion"]) tba_mechAdd(tq5, {takesControl: true});
// Alt Reality ("Experiencing an alternate reality. Can only Wobble.", read): the menu that opens lists Wobble alone
// usable (the rows say "unavailable" as drawn); the turn line names the state.
tba_mechAdd("Alt Reality", {turn: true});
// Lover's Trance's counter (census: named "Reprisal", LoversTrance.handleCounterPassive; reasoned from the census,
// the counter's skill name was not read): "Zeke: Reprisal on Harry, Lover's Trance." in place of "out of turn".
tba_mechAdd("Reprisal", {outOfTurn: "Lover's Trance"});

// =====================================================================================================
// S52, HEROES TAKEN OUT OF PLAY. Read (BigSlam.proc, BigSlam.hx lines 64 to 110): the swallowed hero gets an effect
// of the blob's own skill (icons "ingested" and "death"; its effects and forced targets ended first), the blob an
// effect of the same name ("ingesting", the hero in its data); heard in the census: "Iana gains Big Slam." "Giant
// Blob gains Big Slam." then ticks "Iana takes 88 Poison." with no cause, and at the release "Iana loses Big Slam."
// Toxic Slam and Blazing Slam extend Big Slam (the enemy dump); Drag Under and Sin's Devour are the same family by
// the census. Added, for the swallowed side only (the record's skill belongs to another fighter): "Iana gains Big
// Slam, swallowed by Giant Blob."; the tick "Iana takes 88 Poison, Big Slam." (a number with no skill on a swallowed
// fighter, reasoned to be the tick); "Iana loses Big Slam, released." (a hero who is not downed or dead); review
// lines "swallowed by Giant Blob". Atomize ("Instantly destroys a summoned hero", read; its removal path is in a
// timer the decompile does not show): the summon's leaving or death line names it ("Cana leaves, Atomize").
for (sq in ["Big Slam", "Toxic Slam", "Blazing Slam", "Drag Under", "Devour"]) tba_mechAdd(sq, {swallows: true});
tba_mechAdd("Atomize", {removes: true});
// the fighter holding a swallowing effect made by another fighter's skill on c, or null
tba_enSwallower = function(c) {
  var r = null;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (r == null && e != null && e.skill != null && tba_mf(tba_mech(Std.string(e.skill.get_name())), "swallows") == true) {
    var u = Reflect.field(e.skill, "character"); if (u != null && u != c && Reflect.field(u, "battleEffects") != null) r = u;
  }
  r;
};
tba_mechOn("gain", function(point, ctx, line) {
  var r = line; var c = ctx.who;
  if (r != "" && c != null && tba_mf(tba_mech(Std.string(ctx.name)), "swallows") == true) {
    var u = null;
    if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (u == null && e != null && e.skill != null && Std.string(e.skill.get_name()) == Std.string(ctx.name)) { var su = Reflect.field(e.skill, "character"); if (su != null && su != c && Reflect.field(su, "battleEffects") != null) u = su; }
    if (u != null) r += ", " + tba_mechGet("swallowed by", "say", "swallowed by") + " " + tba_name(u);
  }
  r;
});
tba_mechOn("lose", function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState();
  if (r != "" && c != null && b != null && tba_mf(tba_mech(Std.string(ctx.name)), "swallows") == true && tba_teamOf(b, c) == 1 && c.isDead != true && c.isDowned != true) r += ", " + tba_mechGet("released", "say", "released");
  r;
});
tba_mechOn("state", function(point, ctx, line) { var u = tba_enSwallower(ctx.who); u == null ? "" : tba_mechGet("swallowed by", "say", "swallowed by") + " " + tba_name(u); });
// (2026-12-07) the words of the swallowing effect on c (its cause words, "Big Slam"), or ""
tba_enSwWords = function(c) {
  var r = ""; var u = tba_enSwallower(c);
  if (u != null) for (e in c.battleEffects.effects) if (r == "" && e != null && e.skill != null && Reflect.field(e.skill, "character") == u && tba_mf(tba_mech(Std.string(e.skill.get_name())), "swallows") == true) r = tba_enFxSay(e);
  r;
};
tba_mechOn("number", function(point, ctx, line) {
  var r = line; var d = ctx.number; var t = ctx.who;
  if (r != "" && d != null && t != null && t.isDummy != true) {
    var dsk = Reflect.field(d, "skill"); var nm = dsk == null ? null : dsk.get_name(); var ty = Std.string(d.type);
    if ((nm == null || Std.string(nm) == "" || Std.string(nm) == "null") && ty != "Healing" && ty != "MPHealing" && ty != "Miss" && d.didMiss != true) {
      var u = tba_enSwallower(t);
      if (u != null) for (e in t.battleEffects.effects) if (e != null && e.skill != null && Reflect.field(e.skill, "character") == u && tba_mf(tba_mech(Std.string(e.skill.get_name())), "swallows") == true && r.indexOf(", " + tba_enFxSay(e)) < 0) r += ", " + tba_enFxSay(e);
      // (2026-12-07, the batch 2 review's finding 5) spat out before this number was drawn: the swallowing noted when its
      // record was read (battle.hx tba_swNote), so the last tick is worded as the ones before it
      if (u == null) { var sw = tba_swTickWords(d); if (sw != "" && r.indexOf(", " + sw) < 0) r += ", " + sw; }
    }
  }
  r;
});

// =====================================================================================================
// S55, ENEMIES PROTECTED BY OTHER ENEMIES. Read: Protective.protectAlly and MechShield.onBattleStart use Protect
// through BattleAI.handleSkill (a record of the guard's, often in another fighter's turn: "out of turn" today);
// Coward.activate (traits.enemy.Coward, "Force ally in front to Protect you when taking damage") makes the ally in
// front (place minus 3) use a fresh Protect on the coward, in the attacker's turn; traits.Coward (the Sandman's and
// Soul Master's, "Hide after being hit") makes its holder use Hide; AnointedBlessing.handleCounterEffect ends the
// blessing once the party's active members are gone. Added: "Armor Drn: Protect on Sapper, Protective.", "Brute:
// Protect on Engineer, Coward." (a new field, targetTrigger: the record's TARGET holds the passive), "Sandman: Hide,
// Coward.", "Anointed loses Anointed Blessing, its allies are down." Shares already name their guard (S11, Q7-5:
// "Armor Drn takes 2, Protect for Sapper"). The enemy barriers join S09's shields (named on a hit the game marks
// reduced); their amounts left are S09's remainder (Q7-6).
tba_mechAdd("Protective", {trigger: "Protective", triggerFor: ["Protect"]});
tba_mechAdd("Coward", {trigger: "Coward", triggerFor: ["Hide"], targetTrigger: "Coward", targetTriggerFor: ["Protect"]});
tba_mechAdd("Anointed Blessing", {fallCause: "its allies are down"});
for (bq in ["Psi Barrier", "Mind Barrier", "Tentacle Shield", "Mech Shield", "Dome Shield", "Ward"]) tba_mechAdd(bq, {shields: true});
// targetTrigger: a record made in another fighter's turn whose target holds a skill, trait or effect with this
// field (and, with targetTriggerFor, only for those record skills) names it in place of "out of turn"
tba_mechOn("skill", function(point, ctx, line) {
  var r = line; var tg = ctx.target; var sk = ctx.skill;
  if (r != "" && r.indexOf(", out of turn") >= 0 && tg != null && tg.isDummy != true && sk != null && tba_cn(sk) != "String") {
    var sn = Std.string(sk.get_name()); var w = "";
    var held = []; if (Reflect.field(tg, "allSkills") != null) for (s in tg.allSkills()) if (s != null) held.push(tba_mechOfSkill(s));
    if (tg.battleEffects != null) for (n in tba_fxList(tg.battleEffects)) held.push(tba_mech(n));
    for (he in held) if (w == "" && tba_mf(he, "targetTrigger") != null) { var tf = tba_mf(he, "targetTriggerFor"); if (tf == null || tf.indexOf(sn) >= 0) w = Std.string(he.targetTrigger); }
    if (w != "") r = StringTools.replace(r, ", out of turn", ", " + w);
  }
  r;
});

// =====================================================================================================
// S58, ENEMY DEATH AND DOWNED TRIGGERS. Read: the downed triggers are traits whose onDownedPassive runs the trait
// itself through BattleAI.handleSkill on the opposing team (UnstableIce "Shatter", UnstableEnergy and Rupture
// "Rupture", Unstable "Burnout", Discharge, UnleashSouls, ToxicBurst "Toxic Burst", UnstablePoison and FloralBurst
// "Burst", GrowthSpores, ZombieBurst, and the Chrono Drone's Carnage), so the record is the fighter's own, made as it
// falls; seen live (acceptance 06): "Cryo Trt A: Shatter on Zeke." came before "Cryo Trt A dies.", with no downed
// record and nothing tying the two. Added, as a rule rather than entries: an enemy's skill record made while the
// enemy stands at 0 HP, downed or dead (reasoned: the trigger runs because its HP reached 0; the turret was neither
// downed nor dead at the banner) ends "as it falls", in place of "out of turn" or "automatic": "Cryo Trt A: Shatter
// on Zeke, as it falls." A skill whose entry says fallTrigger: false is left alone. (ToxicBurst, GrowthSpores and
// FloralBurst also fire from handleCounterPassive at an HP share, read; those records stand above 0 HP and are not
// worded.)
// Ally-death passives: read (SoulNexus.onAllyDeathPassive, ChampionNexus the same, SoulNexus.hx lines 69 and 138):
// the banner (BattleState.displaySkillName), a stack of the buff, a free turn. The banner is said alone today; it
// now names its owner and the death: "Champion: Champion Nexus, from Chill Fist's death." The buff and the free turn
// are said by their own rules ("Champion gains a free turn, Champion Nexus.", S20).
// Well of Souls: read (WellOfSouls.onTurnStart, lines 35 to 55: Character.handleBleedOut on downed allies, up to
// three): a downed ally dies at the Spirit Well's turn start with no hit; that death names it: "Zombie dies, Well of
// Souls." (Reactionary's free turn on an ally downed is already "X gains a free turn, Reactionary.", S20.)
tba_enDeaths = []; tba_enDowned = [];
tba_mechOn("skill", function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState(); var sk = ctx.skill;
  if (r != "" && b != null && c != null && c.isDummy != true && tba_teamOf(b, c) == 2 && sk != null && tba_cn(sk) != "String" && Std.string(tba_mf(tba_mechOfSkill(sk), "fallTrigger")) != "false") {
    var hp = Reflect.field(c, "hp"); var falling = (hp != null && hp <= 0) || c.isDowned == true || c.isDead == true;
    if (tba_enTrace != null) tba_enTrace.push("S58 " + r + " hp=" + Std.string(hp) + " downed=" + Std.string(c.isDowned) + " dead=" + Std.string(c.isDead));
    if (falling) {
      var w = tba_mechGet("as it falls", "say", "as it falls");
      if (r.indexOf(", out of turn") >= 0) r = StringTools.replace(r, ", out of turn", ", " + w);
      else if (r.indexOf(", " + tba_mechGet("automatic", "say", "automatic")) >= 0) r = StringTools.replace(r, ", " + tba_mechGet("automatic", "say", "automatic"), ", " + w);
      else if (r.indexOf(", " + w) < 0) r += ", " + w;
    }
  }
  r;
});
tba_mechAdd("Detonate", {fallTrigger: false});      // the Sapper Drone's own blast: it kills itself after the record (read, Detonate's text), not as it falls
for (nq in ["Champion Nexus", "Soul Nexus"]) tba_mechAdd(nq, {allyDeathBanner: true});
tba_mechAdd("Well of Souls", {allyDeathCause: true});
tba_mechOn("record", function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState(); var now = FlxG.game.ticks;
  if (c != null && b != null && c.isDummy != true) {
    if (ctx.kind == "downed") { tba_enDowned.push(c); if (tba_enDowned.length > 30) tba_enDowned.shift(); }
    if (ctx.kind == "dies") {
      tba_enDeaths.push([c, tba_teamOf(b, c), now]); if (tba_enDeaths.length > 12) tba_enDeaths.shift();
      // Well of Souls: a downed fighter (said downed earlier, no hit just before) whose living ally holds it
      var pre = tba_name(c) + " dies";
      if (StringTools.startsWith(r, pre) && (tba_enDowned.indexOf(c) >= 0 || c.isDowned == true) && tba_hitRing.indexOf(c) < 0) {
        var cw = "";
        for (f in tba_fighters(b)) if (cw == "" && f != c && f.isDead != true && tba_teamOf(b, f) == tba_teamOf(b, c) && Reflect.field(f, "allSkills") != null) for (s in f.allSkills()) if (cw == "" && s != null && tba_mf(tba_mechOfSkill(s), "allyDeathCause") == true) cw = tba_mechCause(tba_mechOfSkill(s), Std.string(s.get_name()));
        if (cw != "" && r.indexOf(", " + cw) < 0) r = pre + ", " + cw;
      }
    }
    // S52: Atomize, the skill just announced aimed at this fighter, names its removal
    if ((ctx.kind == "leaves" || ctx.kind == "dies") && tba_lastSkill != null && tba_cn(tba_lastSkill) != "String" && tba_lastTarget == c && now - tba_lastSkillAt < 4000) {
      var me = tba_mechOfSkill(tba_lastSkill);
      if (tba_mf(me, "removes") == true) { var rc = tba_mechCause(me, Std.string(tba_lastSkill.get_name())); if (r.indexOf(", " + rc) < 0) r += ", " + rc; }
    }
  }
  r;
});
tba_mechOn("banner", function(point, ctx, line) {
  var r = line; var bt = Std.string(ctx.text); var b = Reg.getBattleState();
  if (b != null && r == bt) {
    var owner = null; var on = "";
    for (f in tba_fighters(b)) if (owner == null && f.isDead != true && Reflect.field(f, "allSkills") != null) for (s in f.allSkills()) if (owner == null && s != null && tba_mf(tba_mechOfSkill(s), "allyDeathBanner") == true && (Std.string(s.get_name()) == bt || Std.string(s.get_shortName()) == bt)) { owner = f; on = Std.string(s.get_name()); }
    if (owner != null) {
      r = tba_name(owner) + ": " + tba_mechSay(tba_mech(on), on);
      var dead = null; for (dd in tba_enDeaths) if (dd[1] == tba_teamOf(b, owner) && dd[0] != owner && FlxG.game.ticks - dd[2] < 4000) dead = dd[0];
      if (dead != null) r += ", " + tba_mechGet("from the death of", "say", "from") + " " + tba_name(dead) + "'s death";
    }
  }
  r;
});

// =====================================================================================================
// S59, WHAT AN ENEMY HOLDS WHEN THE BATTLE OPENS. Seen live (census): with no pre-battle speech the opening effects
// arrive after the mod's first look (onBattleStart runs later) and are said as gains ("Annltr Mk2 gains Dome
// Shield."). With a pre-battle speech nothing was said for them (acceptance 14: the Dominator's resist, the heroes'
// relic effects): they are already there at the first look, which takes what it finds as not news. Added: once,
// when the first turn begins, each fighter that held effects or resists at that first look and still holds them is
// said with them, fighters with the same words on one line, the party first: "Iana has Scout's Flag, Squad
// Support." "Dominator has Resist x1." "Armor Drn A, Armor Drn B have Drone Armor, Resist x3." (The census asks this
// for enemies; the party's side is the same swallowing, so it is included: in a battle with no speech those were
// said as gains, and here they would otherwise be said nowhere.) Place effects (S56, said with their description)
// are left out. With no speech the first look finds nothing on anyone, and nothing is said twice.
tba_enOpenB = null; tba_enOpen = []; tba_enOpenDone = false;
tba_enHeld = function(c) {
  var r = [];
  // (effect records only: a kit's picture-only effects are not news on a first row, S03's rule, battle or no speech)
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && e.iconOnly != true && !StringTools.startsWith(tba_cn(e.skill), "timegame.skills.map.")) r.push(Std.string(e.skill.get_name()));
  r;
};
tba_enOpenCheck = function(out, b) {
  if (tba_enOpenB != b) {
    tba_enOpenB = b; tba_enOpenDone = false; tba_enOpen = [];
    // (the enemy side only: coordinator's call at Q7-7's merge, a low speech profile; the party's own effects are on 1 to 6)
    for (c in b.team2) if (c != null && c.isDummy != true) tba_enOpen.push([c, tba_enHeld(c), tba_enResistOf(c)]);
  }
  if (!tba_enOpenDone && b.battleTurns != null && b.battleTurns.length > 0 && b.postBattle != true) {
    tba_enOpenDone = true;
    var keys = []; var whos = [];
    for (o in tba_enOpen) {
      var c = o[0];
      if (c.isDead != true) {
        var now = tba_enHeld(c); var kept = [];
        for (n in o[1]) if (now.indexOf(n) >= 0) { var me = tba_mech(n); if (tba_mf(me, "silent") != true) kept.push(tba_mechSay(me, n)); }
        var ws = kept.length > 0 ? tba_fold(kept) : "";
        var rn = tba_enResistOf(c);
        if (o[2] > 0 && rn > 0) ws = ws == "" ? tba_enResistWords(rn) : ws + ", " + tba_enResistWords(rn);
        if (ws != "") { var at = keys.indexOf(ws); if (at < 0) { keys.push(ws); whos.push([tba_name(c)]); } else whos[at].push(tba_name(c)); }
      }
    }
    var i = 0;
    while (i < keys.length) { if (tba_verbosity >= 2) tba_clineNames(out, whos[i], (whos[i].length > 1 ? " have " : " has ") + keys[i]); i++; }      // (grouped_names: battle.hx, GROUPED NAMES)
  }
  0;
};

// =====================================================================================================
// S60, ATTACKS TURNED ONTO THE ATTACKER'S OWN SIDE. Built in Q5a: ", reflected" on a hit turned onto the attacker's
// side (battle.hx tba_dmgLine, the table's `reflects` entries). Read: Ward.onTargetedEffect and
// MechShield.onTargetedEffect (Ward.hx line 57, MechShield.hx line 94) test the skill's type (Skill.isType), pick a
// random place in the attacker's party (BattleAI.random, Party.getPosition) and turn the attack there with the
// reflector sound and the Shockwave; Dome Shield the same (census, read). Mech Shield's effect record carries the
// trait itself, named "Mech Shield" (its short name "Mech Shld", read: MechShield.new). Added: Mech Shield reflects,
// and the line names what turned the hit: "Wensho: blocked, reflected by Ward.", "Empty place takes 70, reflected by
// Dome Shield." (the effect the aimed-at fighter holds with `reflects`; the plain reflect picture alone keeps
// ", reflected").
// Q7-7's merge: Q7-6 built S60 in battle.hx first ("Zeke takes 56, reflected, Ward.", heard), so this file's own
// "reflected by" number handler was dropped; the Mech Shield entry stays (its fields merge with Q7-6's).
tba_mechAdd("Mech Shield", {reflects: true, trigger: "Mech Shield", triggerFor: ["Protect"]});      // (and its opening Protect, S55: MechShield.onBattleStart, read)

// =====================================================================================================
// S63, HERO SUMMONS ON THE ENEMY SIDE. Built in Q5a: "enemy Cana" for an enemy-side fighter whose name is also one
// of the party's. Seen live (acceptance 13): the Ranger husk's Cana arrives at enemy place 11, summoned, its summoner
// the Ranger; heroes cannot target it; the review line of a host already says "with Cana" (tba_summonWords reads
// Character.summon, or the place six on, on either side). Added: the arrival names the owner and, for a timed
// summon, its turns (S38's count): "enemy Cana joins the battle, with Ranger." "Nurse joins the battle, with Doctor,
// 5 turns left." Only for the enemy side; the party's own summons are the player's doing and are said as before.
tba_mechOn("record", function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState();
  if (ctx.kind == "joins" && r != "" && c != null && b != null && c.isSummoned == true && tba_teamOf(b, c) == 2) {
    var sm = Reflect.field(c, "summoner");
    if (sm != null && sm != c && sm.isDummy != true && Reflect.field(sm, "battleEffects") != null) r += ", " + tba_mechGet("joins with", "say", "with") + " " + tba_name(sm);
    var left = tba_summonTurns(c, tba_cn(c).indexOf("Drone") >= 0); if (left != "") r += ", " + left;
  }
  r;
});

// =====================================================================================================
// the per-look rules of this file
tba_mechOn("frame", function(point, ctx, line) {
  var out = ctx.out; var b = ctx.battle;
  if (b.postBattle != true) { tba_enRewordResist(out, b); tba_enConfNote(b); }
  tba_enOpenCheck(out, b);
  "";
});

"tba ok"
