// readers/bespoke/necromancer.hx - the Necromancer's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// The number's base words, composed as battle.hx tba_dmgLine composes them, for the handlers below that replace a
// misleading cause.
tba_bx_necroBase = function(d, t) {
  var ty = Std.string(d.type); var v = Std.string(Math.round(d.value)); var who = tba_name(t); var r = "";
  if (ty == "MP") r = who + " loses " + (StringTools.startsWith(v, "-") ? v.substr(1) : v) + " MP";
  else r = who + " takes " + v + (ty == "Physical" ? "" : " " + ty) + (d.didCrit == true ? ", crit" : "");      // ("crit": owner, 2026-12-06)
  r;
};

// B97, Death Shroud and Death's Embrace (drafts-7, 2026-12-01, not yet run). Death Shroud is an aspect (the game's
// Aspect template; DeathShroud._handlePostProc, DeathShroud.hx line 69, adds its record with durationTurns, the
// death_shroud and focus_up pictures, and "no_death" records on the party): its gain and loss and the turn line are
// S31's by rule ("Sovras gains Death Shroud.", "Sovras's turn. ..., Death Shroud", "Sovras loses Death Shroud." when it
// ends at 0 MP). Death's Embrace at level 3 (DeathsEmbrace.handleCounterPassive, DeathsEmbrace.hx line 73) uses Dark
// Bargain on an ally about to bleed out through BattleAI.handleSkill, a record in another fighter's turn: a trigger
// entry names it in place of "out of turn": "Sovras: Dark Bargain on Leon, Death's Embrace."
tba_mechAdd("Death's Embrace", {trigger: "Death's Embrace", triggerFor: ["Dark Bargain"]});

// B98, Pale Servants (drafts-7): "Automatically summon Zombies that block 50% of damage Sovras takes." Read
// (PaleServants.redirectDamagePassive, PaleServants.hx line 65): the share is a new Damage on the Zombie with skill,
// flag, damage, isRedirect, parent, damageType and target; the skill is reasoned to be the attacker's, so S05 would say
// "Zombie takes 60, Shadow Driver". The Zombie is Sovras's summon (PaleServants.activate, line 47: generateSummon
// and Skill.handleSummon), so the handler names the share by its host: a redirected hit on a fighter whose summoner
// holds Pale Servants is "Zombie takes 60, Pale Servants for Sovras" (the census's "for Sovras"; S11's remainder).
// (Q7-8: the handler drafted here became the shared `redirects` field, mechanics.hx REDIRECTED HITS.)
tba_mechAdd("Pale Servants", {redirects: true});

// B99, Reap at level 3 (drafts-7): "Critical non-boss enemies are killed and removed." Death Shroud grants Reap at
// level 3. Reap.proc (Reap.hx line 39) tests Character.isCritical on each target; the kill comes with Reap's own hit,
// so S30's death-cause rule (which names a cause only on a death with no hit just before) says a bare "Brute A dies."
// The handler names Reap on a death of the other side right after the hero's Reap (the class timegame.skills.Reap,
// not the enemy skill of the same name), in the same battle turn: "Brute A dies, Reap."
tba_bx_reapDeath = function(point, ctx, line) {
  var r = line; var b = Reg.getBattleState(); var ls = tba_lastSkill;
  if (ctx.kind == "dies" && StringTools.endsWith(r, " dies") && b != null && ls != null && tba_cn(ls) == "timegame.skills.Reap" && tba_lastActor != null && ctx.who != null && tba_teamOf(b, tba_lastActor) != tba_teamOf(b, ctx.who) && b.battleTurns.length == tba_lastTurns)
    r = r + ", " + tba_mechCause(tba_mech("Reap"), "Reap");
  r;
};
tba_mechOn("record", tba_bx_reapDeath);

// B96, Undying Soul (drafts-7; Q7-5 heard "Sovras loses 128 MP, Shadow Driver."): "Fatal damage converted to
// SkillType.MP damage, unless MP is too low." Read (UndyingSoul.onFatalDamagePassive, UndyingSoul.hx line 25): the
// game makes a new MP Damage with canMiss, flag, damage, damageType and target (no skill key of its own; the skill
// heard was the attacker's). The handler names the trait on an MP loss of a fighter who holds Undying Soul when the
// number carries a flag or the fighter stands at 1 HP or less (the fatal hit's HP part left him there, heard
// "Sovras takes 1 Dark."), and its skill, if any, is the other side's: "Sovras loses 128 MP, Undying Soul."
tba_bx_undying = function(point, ctx, line) {
  var r = line; var d = ctx.number; var t = ctx.who; var b = Reg.getBattleState(); var sk = ctx.skill;
  if (r != "" && d != null && t != null && b != null && t.isDummy != true && Std.string(d.type) == "MP" && r.indexOf("Undying Soul") < 0 && Reflect.field(t, "allSkills") != null) {
    var has = false; for (s in t.allSkills()) if (s != null && Std.string(s.get_name()) == "Undying Soul") has = true;
    var u = sk == null || tba_cn(sk) == "String" ? null : Reflect.field(sk, "character");
    var marked = Reflect.field(d, "flag") != null || (t.hp != null && t.hp <= 1);
    if (has && marked && (u == null || tba_teamOf(b, u) != tba_teamOf(b, t))) r = tba_bx_necroBase(d, t) + ", " + tba_mechCause(tba_mech("Undying Soul"), "Undying Soul");
  }
  r;
};
tba_mechOn("number", tba_bx_undying);

"tba ok"
