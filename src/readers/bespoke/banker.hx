// readers/bespoke/banker.hx - the Banker's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B03, Bankrupt (bespoke-drafts-2, not yet run): "Remove all Debt stacks from enemy. Deals damage equal to 3 turns of
// Debt." Read (Bankrupt.proc, Bankrupt.hx lines 32 to 57): the hit first, then, in a timer, BattleEffects.endSkill on
// the target's Debt. S06 already says the loss of every stack ("Brute loses Debt x3."); as a dispelling skill (S27),
// the loss names it: "Brute loses Debt x3, Bankrupt." The target list's rule (only fighters with Debt) is S35's, as drawn.
tba_mechAdd("Bankrupt", {dispels: true, dispelsOnly: ["Debt"]});      // (Q7-5: it takes Debt only)

// B04, Loan (bespoke-drafts-2, not yet run): "Grants ally a Free Turn, but ally gains Debt every turn for 3 turns."
// Read (Loan._handleTarget, Loan.hx line 38): BattleAI.addFreeTurn with the skill (S20: "Wensho gains a free turn,
// Loan."), then an effect of Loan's own on the ally; its ticks of Debt are named by S05 ("Wensho takes 40 Sonic,
// Debt."). The census's S08 part: the effect's gain names who lent it: "Wensho gains Loan, from Graham."
tba_mechAdd("Loan", {link: "from"});

"tba ok"
