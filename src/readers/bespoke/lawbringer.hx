// readers/bespoke/lawbringer.hx - the Lawbringer's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B79, Duel (bespoke-drafts-2, not yet run): "Samuel and enemy can only target each other for 3 turns. Cannot be
// dispelled or resisted." Read (Duel.proc, Duel.hx line 39): one effect added to the target and one to Samuel, each
// with targetCharacter set to the other, so S08's link names the partner on both gain lines: "Brute gains Duel, with
// Samuel." and "Samuel gains Duel, with Brute." The narrowed target lists are drawn and said as drawn (S35).
tba_mechAdd("Duel", {link: "with"});
// (polish item 36) a bond, its name a plain verb, the same both ways: "Samuel dueling Brute.", in Brute's effect list
// "dueling Samuel" (links.hx, BONDS)
tba_mechAdd("Duel", {bondVerb: "dueling", bondBy: "dueling"});

"tba ok"
