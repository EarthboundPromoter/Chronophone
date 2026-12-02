// readers/bespoke/sin_boss.hx - Sin's own entries in the mechanics table (mechanics.hx), for B154 (class SinBoss).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B154, S47 and S54 (bespoke-drafts-6, 2026-12-01, not yet run): the face Sin wears. The face change itself is said as
// built ("Sin changes face: Envy.", the shared "banner:" entries with `face`, mechanics.hx). Acceptance 01 found that
// the new face is no effect on the status screen, so nothing said it after the banner; the figure shows it all the time.
// Read in FacesOfSin (FacesOfSin.hx): the field currentFace holds the face's id ("pride" at the start; the constructor
// writes it at 0x270 as a string of length 5), and getEffectDescription writes "Face will change after taking N more
// damage or M more turns." from _damageThreshold less _damageCounter and _turnThreshold less _turnCounter (lines 52 and
// 53: 0x250 less 0x24c, 0x264 less 0x260; the field names by the dump's order, reasoned). So Sin's states (target row,
// review line, status screen) say the face and the countdown the status screen's sentence draws: "Envy face, changes in
// 320 damage or 3 turns". (The countdown is also drawn as the flame on the figure, ActorSinBoss.updateFlamePct.)
tba_bx_sinFace = function(point, ctx, line) {
  var r = ""; var c = ctx.who;
  if (c != null && Reflect.field(c, "allSkills") != null && tba_cn(c).toLowerCase().indexOf("sinboss") >= 0) for (s in c.allSkills()) if (r == "" && s != null && tba_shortCn(s) == "FacesOfSin") {
    var f = Std.string(Reflect.field(s, "currentFace"));
    if (f != "" && f != "null") {
      r = f.charAt(0).toUpperCase() + f.substr(1) + " face";
      var dt = Reflect.field(s, "_damageThreshold"); var dc = Reflect.field(s, "_damageCounter"); var tt = Reflect.field(s, "_turnThreshold"); var tc = Reflect.field(s, "_turnCounter");
      if (dt != null && dc != null && tt != null && tc != null) { var dl = dt - dc; var tl = tt - tc; r += ", changes in " + dl + " damage or " + tl + (tl == 1 ? " turn" : " turns"); }
    }
  }
  r;
};
tba_mechOn("state", tba_bx_sinFace);

// S49: the arrivals a face brings (the closure at FacesOfSin.hx line 174 calls BattleState.addParties for three
// fighters; which face, reasoned: Greed) come with no record of their own: "Imp joins the battle, Faces of Sin."
tba_mechAdd("class:FacesOfSin", {joinCause: true});

// Not here: Devour's swallowing and release (S52, drafts 5), Lover's Trance and Boast (S51), the Instability change at
// Wrath (S53, built), Ward (S60). Covet's stolen buffs were heard as the plain loss and gain lines ("Zeke loses Syrette,
// Howl." "Sin gains Syrette, Howl."), which already say what the orbiting pictures show.

"tba ok"
