// readers/bespoke/boxer.hx - the Boxer's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B17's remainder, Adrenaline Rush (drafts-7, 2026-12-01, not yet run). Found live in Q7-4 (bespoke/boxer): hits in
// the stagger window are said as their numbers, then at Curtis's next turn "Curtis loses Adrenaline Rush." and at once
// "Curtis critical.": the held damage lands with no damage record and no number, so the only thing drawn is the HP
// bar falling. Q7-4 left whether to say the fall as the owner's call; under the 18:10 ruling (speech doubts take the
// default) the default is to say the settled HP with the loss, which is what the game draws at that moment: "Curtis
// loses Adrenaline Rush, HP 220/900." The census's "Curtis takes 60, Adrenaline Rush" would need the amount, which no
// number carries.
tba_bx_rushLoss = function(point, ctx, line) {
  var r = line; var c = ctx.who;
  if (point == "lose" && r != "" && c != null && c.isDummy != true && c.hp != null) r = r + ", HP " + Std.string(Math.round(c.hp)) + "/" + Std.string(Math.round(c.maxHP()));
  r;
};
tba_mechAdd("Adrenaline Rush", {fn: tba_bx_rushLoss});

"tba ok"
