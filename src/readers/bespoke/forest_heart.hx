// readers/bespoke/forest_heart.hx - the Forest Heart's own entries in the mechanics table (mechanics.hx), for B156.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B156 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): the shell and its phases. Read in Nestled (Nestled.hx):
// the field damage_threshold is the damage the shell still takes before it breaks (while above 0, adjustIncDamagePassive
// cuts every hit by damage_reduction, 0.9); onBeingHitPassive (lines 42 to 88) takes each hit from it, and when it falls
// to 0 the shell breaks: ice-shard particles, the camera shakes, "ice_shatter.ogg", and the figure's frame changes
// (lines 58 to 85). A sighted player sees it, so it is said once, at the look where the threshold is seen to reach 0:
// "Forest Heart's shell breaks." onTurnStart (lines 98 to 138) re-arms the shell at the Forest Heart's next turn (the
// threshold set from its max HP, times_used up by one, three Resists, at most three times), with Dryads at the first
// re-shell and a ManTrap at the second, through BattleState.addParties; the banner and the arrivals are said as built,
// and the arrivals get the cause (bosses.hx, joinCause): "Dryad joins the battle, Nestled."
tba_bossWatch("Nestled", function(c, s, b, memo) {
  var r = ""; var th = Reflect.field(s, "damage_threshold");
  if (th != null) { if (memo.first != true && memo.th != null && memo.th > 0 && th <= 0) r = tba_name(c) + "'s shell breaks"; memo.th = th; }
  r;
});
tba_mechAdd("class:Nestled", {joinCause: true});

"tba ok"
