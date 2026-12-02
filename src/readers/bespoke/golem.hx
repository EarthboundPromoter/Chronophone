// readers/bespoke/golem.hx - the Golem's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B55's turn line (bespoke-drafts-2, not yet run; the rest of B55 is not drafted). Inorganic: "Cannot be controlled."
// It answers the same hook as Own Tempo, Lone Wolf and Rogue AI (Inorganic.canControlPassive, in the name map), so
// Rock plays himself, and S21's rule gives his turn a line; this names what does it: "Rock's turn, uncontrolled,
// Inorganic." (B54, Runic Stones, needs no entry: its MP loss is a number carrying the skill, named by S05.)
tba_mechAdd("Inorganic", {takesControl: true});

"tba ok"
