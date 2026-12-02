// readers/bespoke/pixie.hx - the Pixie's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B104, Mischievous (drafts-3, 2026-12-01): "After Blueberry applies SkillType.Debuff to an enemy, add 1 turn to
// another random SkillType.Debuff duration on the same target." The lengthened debuff shows more turns, which the
// renew comparison notices; since drafts-3 it is looked for even when a debuff was gained in the same moment
// (battle.hx), and the line passes the table's "record" point as kind "renew". This handler adds the cause when
// the fighter whose effects were renewed is on the other side from the one who just acted, that fighter holds
// Mischievous, and a renewed name is not the debuff just applied: "Brute: Venom Bite renewed, Mischievous."
// (An effect the same skill applied again is renewed by its own record and gets no cause.) Level 2's heal and level
// 3's free turn carry their own skill, so S05 and S20 already name them.
tba_bx_pixieMischievous = function(point, ctx, line) {
  var r = line; var a = tba_lastActor; var s = tba_lastSkill; var b = Reg.getBattleState();
  if (ctx.kind == "renew" && line != "" && a != null && s != null && b != null && ctx.who != null && ctx.who != a && ctx.record != null && b.battleTurns.length == tba_lastTurns && tba_teamOf(b, ctx.who) != tba_teamOf(b, a)) {
    var other = false; for (n in ctx.record) if (Std.string(n) != Std.string(s.get_name())) other = true;
    var has = false; if (other && Reflect.field(a, "allSkills") != null) for (k in a.allSkills()) if (k != null && Std.string(k.get_name()) == "Mischievous") has = true;
    if (has) r = line + ", " + tba_mechCause(tba_mech("Mischievous"), "Mischievous");
  }
  r;
};
tba_mechOn("record", tba_bx_pixieMischievous);

"tba ok"
