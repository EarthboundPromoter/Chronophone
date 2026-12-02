// readers/bespoke/vampire_hunter.hx - the Vampire Hunter's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B136, Stakebolt's half (drafts-7, 2026-12-01, not yet run): "Instantly removes Undead that are downed by
// Stakebolt." Read (Stakebolt.hx): after its hit, an Undead target that is downed has canBleedOut set to false (the
// Character field at 0xdc) and is finished through Character.handleBleedOut, which calls handleDeath when canBleedOut
// is false (Character.hx lines 3143 to 3156): a death record that comes straight after Stakebolt's own hit, so S30's
// death-cause rule (a death with no hit just before) names nothing. The handler names it: a death right after the
// hero's Stakebolt, of the fighter it was aimed at, who carries the hidden Undead trait: "Zombie dies, Stakebolt."
// (Crucifix's half is done: "Sapper dies, Crucifix.", Q7-4.)
tba_bx_isUndead = function(c) {
  var r = false;
  if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (s != null && tba_cn(s) == "timegame.traits.hidden.Undead") r = true;
  r;
};
tba_bx_stakebolt = function(point, ctx, line) {
  var r = line; var b = Reg.getBattleState(); var ls = tba_lastSkill;
  if (ctx.kind == "dies" && StringTools.endsWith(r, " dies") && b != null && ls != null && tba_cn(ls) != "String" && Std.string(ls.get_name()) == "Stakebolt" && ctx.who != null && tba_lastTarget == ctx.who && b.battleTurns.length == tba_lastTurns && tba_bx_isUndead(ctx.who))
    r = r + ", " + tba_mechCause(tba_mech("Stakebolt"), "Stakebolt");
  r;
};
tba_mechOn("record", tba_bx_stakebolt);

"tba ok"
