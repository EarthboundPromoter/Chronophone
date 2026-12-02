// readers/bespoke/mutant.hx - The Twins' own entries in the mechanics table (mechanics.hx), for B158 (class Mutant).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B158 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): the heads. Read in MutatedHeads (MutatedHeads.hx): the field
// currentPhase starts at 0. onTurnStart (lines 38 to 45) counts the Twins' turns and, in phase 0, after more than three,
// moves to phase 1; handleCounterPassive (lines 62 to 97) moves phase 0 to 1 at 75% HP or less (the constant at
// 0x143c54780 is 0.75), and phase 1 to 2 at 35% HP or less (0x143c656a8 is 0.35), after more than five turns, or with
// fewer than two of its side standing. Each change runs the head-change skill through BattleAI.handleSkill: the class
// AwakenHead, display name "Awaken Twin" ("Awakens one of the twins' heads."), built with the phase number as its
// field _headID. AwakenHead._handleTarget (lines 117 to 165) calls ActorMutant.setHead (the figure's head changes), adds
// an effect (block_up for head 1, power_up for head 2), cleanses debuffs and gives a free turn; those are said by
// their own rules (gain, loss and free-turn lines).
// What this adds: the record names the change, and the new head is drawn only on the figure, so the record says what
// a sighted player sees: "The Twins: Awaken Twin, second head wakes." (head 1) and "..., third head wakes." (head 2).
// Reasoned, not read: which head the figure shows for each _headID (the words are the owner's to rule on). The change
// can come inside a hero's turn (after a hit), so it is "automatic" there and in its own turn, not "out of turn".
tba_bx_twinHead = function(point, ctx, line) {
  var r = line;
  if (point == "skill" && r != "" && ctx.skill != null && tba_cn(ctx.skill) != "String") {
    var hid = Reflect.field(ctx.skill, "_headID");
    if (hid == 1) r += ", second head wakes";
    else if (hid == 2) r += ", third head wakes";
  }
  r;
};
tba_mechAdd("Awaken Twin", {outOfTurn: "automatic", automatic: true, fn: tba_bx_twinHead});

"tba ok"
