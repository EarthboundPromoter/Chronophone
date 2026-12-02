// readers/bespoke/firefighter.hx - the Firefighter's own entries and handlers in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok". 

// B39, Heroism's loss (bespoke-drafts-2, not yet run): "When ally is downed, 50% chance to lose each stack." Read
// (Heroism.onAllyDownedEffect, Heroism.hx line 40; Character.handleDowned calls handleAllyDowned on the allies): each
// stack is an effect record ended by its own roll, with the game's arrows over Charlie. The class counter beside him
// (the picture heroism_icon.png, said "heroism 3") is said when the game updates it, which it does only while he is
// highlighted, so its fall can come at his next turn. The counter line names the cause when the count fell and an
// ally of his was downed since the counter was last said: "Charlie: heroism 2, an ally downed."

// Q7-5: the draft's counter and record handlers are gone; the fall is said with its cause at the moment it happens
// (below), and the counter's later line would only repeat it ("Charlie: heroism 2, an ally downed." was heard twice).
// Q7-5, found live: at the downing the stacks' fall is said at once by S06's count line ("Charlie: Heroism x2."), not
// by the counter, so the cause goes on that line too (fallCause: a count that falls; Heroism's stacks fall only
// when an ally is downed): "Charlie: Heroism x2, an ally downed."
tba_mechAdd("Heroism", {fallCause: "an ally downed"});

"tba ok"
