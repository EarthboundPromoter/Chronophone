// readers/bespoke/pursuer.hx - the Pursuer's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B107, Marked Target (drafts-3, 2026-12-01): "Random enemy becomes Marked. Can only target that enemy but deal 50%
// more damage." L2: "Counterattack Marked enemy after every turn." The counterattack is an ordinary Wrist Laser
// record made in another fighter's turn, said "out of turn" by S22; the passive Xorkzi holds names it instead, as
// B124's Fire Team does: "Xorkzi: Wrist Laser on Brute B, Marked Target." The marking itself is the enemy's gain
// line at the battle's opening; the target list holding only the marked enemy is drawn so.
tba_mechAdd("Marked Target", {trigger: "Marked Target", triggerFor: ["Wrist Laser"]});

"tba ok"
