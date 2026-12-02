// readers/bespoke/space_marine.hx - the Space Marine's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here, named for the class in lower
// case with underscores, so that two agents working on different heroes never touch the same file. Every .hx file
// in this folder is loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at the top of
// core.hx bind it, and it ends with "tba ok".

// B124, Fire Team (Q7-R, the worked example in RULES_CARD.md): "Automatically fire Pulse Rifle at the same target when
// an ally in the same row as Carmen uses a Ranged attack." The follow-up is an ordinary Pulse Rifle record made in the
// ally's turn, so it was said "Carmen: Pulse Rifle on Brute A, out of turn." The record does not carry its trigger;
// the passive she has does. Now: "Carmen: Pulse Rifle on Brute A, Fire Team."
tba_mechAdd("Fire Team", {trigger: "Fire Team", triggerFor: ["Pulse Rifle"]});

"tba ok"
