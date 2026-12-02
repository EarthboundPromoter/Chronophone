// readers/bespoke/jackal_priest.hx - the Jackal Priest's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B67, Draw Soul (drafts-7, 2026-12-01, not yet run): "Revive ally as an uncontrollable Spirit. Spirit is immune to
// damage and can't be targeted. Take SkillType.MP damage on Ally's turn." Read (DrawSoul._handleTarget, DrawSoul.hx
// lines 55 to 109): the ally gets an effect made by Draw Soul (the all_up picture, idleOverride), heal sparkles and a
// heal to full; DrawSoul.onTurnEndEffect (line 115) deals MP damage to Amenemhet at the ally's turn end with the
// effect and a flag set, so S05 names it: "Amenemhet loses 40 MP, Draw Soul." The Spirit plays itself (canControlEffect,
// census): a `takesControl` entry gives "Leon's turn, uncontrolled, Draw Soul." (S21). "Can't be targeted" is S28's
// state word by rule ("untargetable"). Whether the revive writes a revive record is not read: if it does, its skill
// is the one just announced and the line says no cause; if not, the rise rule says "Leon revived." The handler adds
// the cause in both forms when the fighter holds Draw Soul's effect or was Draw Soul's target just now:
// "Leon revived, Draw Soul." (the census's "revived as a Spirit" is for the owner's ear).
tba_mechAdd("Draw Soul", {takesControl: true});
tba_bx_drawSoulRise = function(point, ctx, line) {
  var r = line; var c = ctx.who;
  if (ctx.kind == "revived" && c != null && StringTools.endsWith(r, " revived")) {
    var fx = c.battleEffects == null ? [] : tba_fxList(c.battleEffects);
    var ls = tba_lastSkill; var lsn = ls == null || tba_cn(ls) == "String" ? "" : Std.string(ls.get_name());
    if (fx.indexOf("Draw Soul") >= 0 || (lsn == "Draw Soul" && tba_lastTarget == c)) r = r + ", " + tba_mechCause(tba_mech("Draw Soul"), "Draw Soul");
  }
  r;
};
tba_mechOn("record", tba_bx_drawSoulRise);

// B68, Spirit Nexus (drafts-7): "While at maximum MP, Spirit Shield gives received MP to allies." Read
// (SpiritNexus.onMPOverhealPassive, SpiritNexus.hx lines 43 to 68): while Amenemhet holds the Spirit Shield effect,
// MP healing beyond his maximum makes a new number on each ally with damage, damageType, isRedirect, animDelay and
// target, and NO skill, so S05 has no cause to name. The handler names the passive on an MP gain flagged redirected
// whose fighter has an ally holding Spirit Nexus: "Leon regains 30 MP, Spirit Nexus."
tba_bx_nexus = function(point, ctx, line) {
  var r = line; var d = ctx.number; var t = ctx.who; var b = Reg.getBattleState();
  if (r != "" && d != null && t != null && b != null && t.isDummy != true && Std.string(d.type) == "MPHealing" && Reflect.field(d, "isRedirect") == true && r.indexOf("Spirit Nexus") < 0) {
    var src = null;
    for (x in tba_fighters(b)) if (src == null && x != t && x.isDummy != true && tba_teamOf(b, x) == tba_teamOf(b, t) && Reflect.field(x, "allSkills") != null) for (s in x.allSkills()) if (src == null && s != null && Std.string(s.get_name()) == "Spirit Nexus") src = x;
    if (src != null) r = r + ", " + tba_mechCause(tba_mech("Spirit Nexus"), "Spirit Nexus");
  }
  r;
};
tba_mechOn("number", tba_bx_nexus);

"tba ok"
