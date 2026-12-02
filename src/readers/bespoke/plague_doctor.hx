// readers/bespoke/plague_doctor.hx - the Plague Doctor's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B105, Bubo Burst (drafts-4, 2026-12-01, not yet run): "Remove all Plague stacks from ally. Spreads Plague stacks to
// enemies." Read: BuboBurst.activate (BuboBurst.hx line 61) calls Plague.addPlague on each enemy, then
// BattleEffects.endEffect on the ally's Plague. The enemies' gains come in Ambroise's turn, just after his record, but
// carry no word of where they came from: "Brute A, Brute B gain Plague." The handler adds the cause to a Plague gain
// when the skill just announced, in the same turn and within four seconds, was Bubo Burst: "Brute A, Brute B gain
// Plague, Bubo Burst." It is limited to Bubo Burst because Plague also spreads by itself at turn ends (Plague
// .onTurnEndEffect, Plaguebearer.onTurnEnd), when the skill last announced is unrelated (gainCause: true would name
// it). The ally's loss line is said as built ("Leon loses Plague."). A target that already holds Plague is said as
// S06's count, which takes no handler (see DRAFTS_B4.md).
// Q7-5: the draft's handler is now the list form of gainCause (batch 4's own gap), and the same for a count line.
tba_mechAdd("Plague", {gainCause: ["Bubo Burst"], stackCause: ["Bubo Burst"]});

"tba ok"
