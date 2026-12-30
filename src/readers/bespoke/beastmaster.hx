// readers/bespoke/beastmaster.hx - the Beastmaster's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B09, Pack Leader level 2, the counter part (bespoke-drafts-2, not yet run): "When targeted by a Melee skill,
// Ghalib's summon counter attacks." The beast's counter is an ordinary record made in the enemy's turn, said
// "Khaled: Smack on Brute, out of turn."; the passive is Ghalib's, not the beast's, and Q7-3 made trigger entries look
// at the summoner's skills too. Direct also makes the beast act outside its turn, but in Ghalib's own turn, after
// his own announcement; so the entry applies only when the fighter who announced last is on the other side.
// Now: "Khaled: Smack on Brute, Pack Leader." The free turn Pack Leader passes to the beast (level 1) is not drafted:
// whether the beast's free turn has a record of its own is not read (S20 already leaves Ghalib's refused one unsaid).
// (2026-12-11) Direct records no skill of its own, so in the Beastmaster's turn the unit who announced last can still be the
// enemy whose turn came before ("Khaled: Smack on Blue Blob, Pack Leader." for a directed Smack, acceptance 18, 12-03
// and 12-11). The counter comes in the enemy's turn, so the turn's owner must be on the other side too.
tba_bx_packLeaderWhen = function(ctx) {
  var b = Reg.getBattleState(); var tw = b == null ? null : b.selectedCharacter;
  b != null && ctx.lastActor != null && ctx.who != null && tba_teamOf(b, ctx.lastActor) != tba_teamOf(b, ctx.who) && (tw == null || tba_teamOf(b, tw) != tba_teamOf(b, ctx.who));
};
tba_mechAdd("Pack Leader", {trigger: "Pack Leader", triggerWhen: tba_bx_packLeaderWhen});

"tba ok"
