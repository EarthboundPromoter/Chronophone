// readers/bespoke/yakuza.hx - the Yakuza's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B149, Honor Code (drafts-3, 2026-12-01; Kazuo's relic): "Decreases damage taken by 35%, but die when downed instead
// of bleeding out." The game draws him dying where any other hero kneels; the census asks for the cause: "Kazuo dies,
// Honor Code." (S30's remainder, a death in place of bleeding out.) A fighter holding Honor Code cannot bleed out, so
// every death of his is the relic's: the handler makes it the cause of the "dies" line of any fighter who holds it,
// in place of any cause S30's death rule (Q7-4) found (the record's skill or one just announced), so the line never
// names two causes.
// Q7-5: the draft's handler is now the table's `deathCause` field.
tba_mechAdd("Honor Code", {deathCause: true});

// B147, Racketeer (Q7-5): a picture on the ally Kazuo protects, with no effect record behind it (S03). Picture lines
// now go through the table and S08's partner is also read from picture records (the picture's skill is Kazuo's), so
// one link entry says it: "Leon gains Racketeer, to Kazuo."
tba_mechAdd("Racketeer", {link: "to"});

"tba ok"
