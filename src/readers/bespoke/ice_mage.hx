// readers/bespoke/ice_mage.hx - the Ice Mage's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B63, Break Ice (bespoke-drafts-2, not yet run): "Deals 0.75x Focus Ice damage per Frostbite stack. Consumes
// Frostbite." Level 3: "Consumed Frostbite stacks are spread to other enemies with Frostbite." Read (BreakIce.proc,
// BreakIce.hx line 50): the hit, then the target's Frostbite ended with BattleEffects.endEffect, and at level 3 the
// other targets found with Skill.getAvailableTargets. Consuming is taking effects, at every level, so the loss names
// it (S27): "Brute A loses Frostbite x3, Break Ice." The spread is a rise in the others' stacks, said by S06 as the
// count now ("Brute B: Frostbite x4."), with the skill as its cause (stackCause, below).
tba_mechAdd("Break Ice", {dispels: true, dispelsOnly: ["Frostbite"]});      // (Q7-5: heard "Elgeon loses Crush Soul, Break Ice." without the list)
// Q7-5: the spread's cause, by Q7-4's stackCause: "Brute B: Frostbite x4, Break Ice." (not on the target itself)
tba_mechAdd("Frostbite", {stackCause: true});

"tba ok"
