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
// Added here: the count the fighter now holds on the picture line ("Armor Drn: Resist now 3." for Hardened's three at
// the opening) and on the RESISTED line with what was resisted, the skill just announced ("Armor Drn: resisted, Chill,
// Resist now 2."; polish item 5, they had said "Resist x3"); "Resist x2" on the hero's turn line, not on review lines (Q7-7: their
// effect list has it), not on a target row (the hit-chance words say it there) nor on the status screen (its list has the row).
tba_enResistOf = function(c) { var n = c == null || c.battleEffects == null ? null : Reflect.field(c.battleEffects, "resists"); n == null ? 0 : n; };
tba_jrEnResistOf0 = tba_enResistOf; tba_enResistOf = function(c) { var n = tba_jrEnResistOf0(c); tba_jrOn ? tba_jrResOf(c, n) : n; };      // (rebuild stage 2, tba_jr: a unit with a RESISTED word from the journal in this look has the count its add left, read at the hand-off, journal.hx THE FIRST FAMILY; the dev build and the ride build, not a release)
tba_enResistWords = function(n) { tba_mechGet("resist count", "say", "Resist") + " x" + n; };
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
tba_enConfusedNow = function(c) { var e = tba_enFlagged(c, "confused"); e == null ? "" : tba_enFxSay(e); };
tba_mechOn("turn", function(point, ctx, line) {
  var c = ctx.who; var ws = [];
  var cw = tba_enConfusedNow(c); if (cw != "") ws.push(tba_mechGet("confused", "say", "confused") + ", " + cw);
  var te = tba_enFlagged(c, "taunt"); var tb = te == null ? null : Reflect.field(te.skill, "character");
  if (tb != null && tb != c && Reflect.field(tb, "battleEffects") != null) ws.push(tba_mechGet("taunted by", "say", "taunted by") + " " + tba_name(tb));
  // S26: the hero's own resist count
  var rw = tba_enResistState(c); if (rw != "") ws.push(rw);
  // (polish item 37) a downed hero's extra turn from Last Gasp (DOWNED TRIGGERS below)
  var lhp = c == null ? null : Reflect.field(c, "hp");
  if (c != null && ((lhp != null && lhp <= 0) || c.isDowned == true) && tba_enHoldsClass(c, "timegame.traits.LastGasp")) ws.push(tba_mechGet("Last Gasp", "say", "Last Gasp"));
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
// the fighter holding a swallowing effect made by another fighter's skill on c, or null (its test of an effect, the
// `swallows` of the entry for the effect's name, is tba_enSwHeld's too: keep the two alike)
tba_enSwallower = function(c) {
  var r = null;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (r == null && e != null && e.skill != null && tba_mf(tba_mech(Std.string(e.skill.get_name())), "swallows") == true) {
    var u = Reflect.field(e.skill, "character"); if (u != null && u != c && Reflect.field(u, "battleEffects") != null) r = u;
  }
  r;
};
tba_mechOn("state", function(point, ctx, line) { var u = tba_enSwallower(ctx.who); u == null ? "" : tba_mechGet("swallowed by", "say", "swallowed by") + " " + tba_name(u); });
// (2026-12-07) the words of the swallowing effect on c (its cause words, "Big Slam"), or ""
tba_enSwWords = function(c) {
  var r = ""; var u = tba_enSwallower(c);
  if (u != null) for (e in c.battleEffects.effects) if (r == "" && e != null && e.skill != null && Reflect.field(e.skill, "character") == u && tba_mf(tba_mech(Std.string(e.skill.get_name())), "swallows") == true) r = tba_enFxSay(e);
  r;
};

// =====================================================================================================
// S55, ENEMIES PROTECTED BY OTHER ENEMIES. Read: Protective.protectAlly and MechShield.onBattleStart use Protect
// through BattleAI.handleSkill (a record of the guard's, often in another fighter's turn: "out of turn" today);
// Coward.activate (traits.enemy.Coward, "Force ally in front to Protect you when taking damage") makes the ally in
// front (place minus 3) use a fresh Protect on the coward, in the attacker's turn; traits.Coward (the Sandman's and
// Soul Master's, "Hide after being hit") makes its holder use Hide; AnointedBlessing.handleCounterEffect ends the
// blessing once the party's active members are gone. Added: "Armor Drn: Protect on Sapper, Protective.", "Brute:
// Protect on Engineer, Coward.", "Sandman: Hide,
// Coward.", "Anointed loses Anointed Blessing, its allies are down." Shares already name their guard (S11, Q7-5:
// "Armor Drn takes 2, Protect for Sapper"). The enemy barriers join S09's shields (named on a hit the game marks
// reduced); their amounts left are S09's remainder (Q7-6).
tba_mechAdd("Protective", {trigger: "Protective", triggerFor: ["Protect"]});
tba_mechAdd("Coward", {trigger: "Coward", triggerFor: ["Hide"]});
tba_mechAdd("Anointed Blessing", {fallCause: "its allies are down"});
// (polish item 37, owner 2026-12-10: "Yes") the Broodmother's Mother's Rage (SpiderMother.handleCounterPassive, "counter
// attack with Sweep Attack whenever a Spiderling or Egg is killed") names itself in place of "out of turn":
// "Broodmother: Sweep Attack on Claire, Mother's Rage." (Shriek, whose trigger shares its name, keeps "out of turn".)
tba_mechAdd("Mother's Rage", {trigger: "Mother's Rage", triggerFor: ["Sweep Attack"]});
for (bq in ["Psi Barrier", "Mind Barrier", "Tentacle Shield", "Mech Shield", "Dome Shield", "Ward"]) tba_mechAdd(bq, {shields: true});

// =====================================================================================================
// ---- DOWNED TRIGGERS (polish item 37, owner 2026-12-10). A skill the downing itself sets off (the survey of
// 2026-12-10: two paths, the downed hook after the downed record, or a counter hook at 0 HP before it; some units write
// no downed record) is named "when downed" with what it reaches, in place of "out of turn" or "automatic": "Red Blob:
// Burnout on all allies, when downed." (the record names only the first unit it reaches: "on Wensho"). Keyed by the
// skill's class (names are shared: Shatter, Rupture, Carnage), and only while the unit stands at 0 HP, downed or dead
// (Toxic Burst, Growth Spores and Floral Burst also fire above 0 HP, and Shard Shatter on splitting). Every other skill
// keeps its tag, the reactions to the downing hit included ("Wolf F: Counter on Wensho."; "Crawler B: Zombie Bite on
// Seth, out of turn."; "Broodmother: Sweep Attack on Claire, Mother's Rage."). Reach is said from the side it lands on:
// "opposing" (the other side), "own" (the unit's side), "three" (three of the other side, Zombie Burst: "Poisons and
// confuses 3 enemies when Downed."), "self" (none). `cause`: the trait that casts it, said before the timing when the
// unit holds it ("Blood Essence, Phylactery, when downed"; "Holy Blast, Ascension, when downed").
tba_downTrig = new haxe.ds.StringMap();
for (dq in [["Unstable", "opposing"], ["UnstableIce", "opposing"], ["ShardShatter", "opposing"], ["UnstableEnergy", "opposing"], ["UnstableDark", "opposing"], ["Discharge", "opposing"],
    ["UnleashSouls", "opposing"], ["ToxicBurst", "opposing"], ["UnstablePoison", "opposing"], ["Combust", "opposing"], ["Meltdown", "opposing"], ["Rupture", "opposing"],
    ["FloralBurst", "own"], ["GrowthSpores", "own"], ["Carnage", "own"], ["Ascension", "own"], ["ZombieBurst", "three"]]) tba_downTrig.set(dq[0], {reach: dq[1], cause: ""});
tba_downTrig.set("BloodEssence", {reach: "self", cause: "Phylactery"});
tba_downTrig.set("HolyBlast", {reach: "", cause: "Ascension"});      // (Ascension at level 2 casts it before dying; its target as recorded)
// the unit holds a skill or trait of class cn (full name)
tba_enHoldsClass = function(c, cn) { var r = false; if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (!r && s != null && tba_cn(s) == cn) r = true; r; };
// Last Gasp (a mission's modifier: "Cultist enemies gain Last Gasp at start of battle: Automatically take an extra turn
// when downed."; never in the logs): the extra turn is named by a turn line at its first skill record, "Cultist A's
// turn, Last Gasp.", and the skills in it carry no tag, being the unit's own turn's (reasoned from LastGasp.hx, not
// heard). A hero's turn line takes it as a state word (the turn handler above).
// (review fix, 2026-12-10) the units said are kept for one battle (a new battle object clears them) and while the unit
// stays down: a revive (a "revived" record line, below) takes it out, so a second downing names Last Gasp again
tba_lastGaspSaid = []; tba_lastGaspB = null;
tba_lastGaspLine = function(b, c) {
  var r = "";
  if (b != tba_lastGaspB) { tba_lastGaspB = b; tba_lastGaspSaid = []; }
  if (b != null && c != null && c.isDummy != true && b.selectedCharacter == c && tba_teamOf(b, c) == 2 && tba_enHoldsClass(c, "timegame.traits.LastGasp")) {
    var hp = Reflect.field(c, "hp");
    if (((hp != null && hp <= 0) || c.isDowned == true) && tba_lastGaspSaid.indexOf(c) < 0) { tba_lastGaspSaid.push(c); r = tba_name(c) + "'s turn, " + tba_mechGet("Last Gasp", "say", "Last Gasp"); }
  }
  r;
};
// (review fix, 2026-12-10) the class the Zombie's Crawl makes, from the trait's field (_zombie_type, "Crawler" in the
// enemy census: timegame.characters.enemy.Crawler), so only that unit's join is the revive; another join on the side in
// that turn keeps its line
tba_enCrawlType = function(zc) {
  var r = "Crawler";
  if (zc != null && Reflect.field(zc, "allSkills") != null) for (s in zc.allSkills()) if (s != null && tba_cn(s) == "timegame.traits.enemy.Crawl") { var zt = Reflect.field(s, "_zombie_type"); if (zt != null && Std.string(zt) != "" && Std.string(zt) != "null") r = Std.string(zt); }
  r;
};
tba_mechAdd("Well of Souls", {allyDeathCause: true});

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

// =====================================================================================================
// the per-look rules of this file
tba_mechOn("frame", function(point, ctx, line) { tba_enOpenCheck(ctx.out, ctx.battle); ""; });

"tba ok"
