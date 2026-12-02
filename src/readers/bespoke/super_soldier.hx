// readers/bespoke/super_soldier.hx - the Super Soldier's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B132, Altered Genes (drafts-3, 2026-12-01): "75% reduced SkillType.Healing received from sources other than
// R3GnX." The census hands it to S17, whose rule names the holder's "cutsHealing" skill, trait or effect on a heal
// of 0 or a heal the game marks reduced: "Carlos heals 112, Altered Genes." R3Gn-X's own heal is not cut, so it is
// not marked reduced.
tba_mechAdd("Altered Genes", {cutsHealing: true});

// B132's remainder (drafts-7, 2026-12-01, not yet run): Q7-5 heard "Carlos heals 117." for Harry's Medkit, nothing
// marked on the number. Read (AlteredGenes.adjustIncDamagePassive, AlteredGenes.hx line 25): the cut is
// Damage.addMultiplier, the same as Cerean DNA's (B19), and the drawn number keeps no trace of it that the readers
// find. The handler names the trait on a heal Carlos receives from another fighter's skill (R3Gn-X's own heal is
// his, so it is not named): "Carlos heals 117, Altered Genes."
tba_bx_genesHeal = function(point, ctx, line) {
  var r = line; var d = ctx.number; var t = ctx.who; var sk = ctx.skill;
  if (r != "" && d != null && t != null && t.isDummy != true && Std.string(d.type) == "Healing" && r.indexOf("Altered Genes") < 0 && Reflect.field(t, "allSkills") != null) {
    var has = false; for (s in t.allSkills()) if (s != null && Std.string(s.get_name()) == "Altered Genes") has = true;
    var u = sk == null || tba_cn(sk) == "String" ? null : Reflect.field(sk, "character");
    // (Q7-8: as Cerean DNA's handler, a skill Carlos holds by name is his own even when its object names no character;
    // heard for Echinos's Photosynthesis and Healthy Aura)
    var own = false; if (u != null) for (s2 in t.allSkills()) if (s2 != null && (s2 == sk || Std.string(s2.get_name()) == Std.string(sk.get_name()))) own = true;
    if (has && u != null && u != t && !own) r = r + ", " + tba_mechCause(tba_mech("Altered Genes"), "Altered Genes");
  }
  r;
};
tba_mechOn("number", tba_bx_genesHeal);

// B133, R3Gn-X: "Restores up to 13% Max HP every turn based on missing HP, even if downed. Prevents Bleedout." Its
// heal at the turn's start carries R3Gn-X, which S05 names ("Carlos heals 74, R3Gn-X.", heard Q7-5). Its revive
// (drafts-7, not yet run): read (R3GnX.onTurnStart, R3GnX.hx line 36), the heal is made on a downed Carlos too; no
// revive record is read in the trait, so the rise rule (review.hx tba_riseCheck) is expected to say "Carlos revived."
// with no cause. The handler adds the trait when Carlos holds it and was not the target of a skill just announced
// (Harry's Amputate revived him in Q7-5 and must stay "Carlos revived."): "Carlos revived, R3Gn-X."
tba_bx_regenRise = function(point, ctx, line) {
  var r = line; var c = ctx.who;
  if (ctx.kind == "revived" && c != null && StringTools.endsWith(r, " revived") && tba_lastTarget != c && Reflect.field(c, "allSkills") != null) {
    var has = false; for (s in c.allSkills()) if (s != null && Std.string(s.get_name()) == "R3Gn-X") has = true;
    if (has) r = r + ", " + tba_mechCause(tba_mech("R3Gn-X"), "R3Gn-X");
  }
  r;
};
tba_mechOn("record", tba_bx_regenRise);

"tba ok"
