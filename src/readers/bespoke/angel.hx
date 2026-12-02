// readers/bespoke/angel.hx - the Angel's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B01, Ascension (Q7-6): "Die immediately if Downed, instead of bleeding out, but fully heals party, reviving other
// Downed allies." Every death of Asariel's while she holds it is its doing, so it is the cause of her "dies" line (the
// table's deathCause field, as for Honor Code): "Asariel dies, Ascension." The heals and revives that follow are
// said by their own lines.
// Found live (Q7-6): the passive makes its own record at her downing, in the enemy's turn ("Asariel: Ascension, out of
// turn." heard); it fires by itself, so its word is "automatic", as S23's passive actions.
tba_mechAdd("Ascension", {deathCause: true, outOfTurn: "automatic"});

"tba ok"
