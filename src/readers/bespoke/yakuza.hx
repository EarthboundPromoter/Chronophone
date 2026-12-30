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
// (polish item 36, riders, owner 2026-12-10) a rider of Protect: folded into Kazuo's Protect line with "with" when it
// lands on exactly the protected units at the same moment, else a separate bond line, "Kazuo's Racketeer on Leon.",
// and its end while the Protect stays, "Kazuo's Racketeer on Leon ends." (links.hx, RIDERS)
tba_mechAdd("Racketeer", {riderOf: "Protect"});
// (polish fix 3, 2026-12-10) its picture may come a look after the Protect line (the game puts it up after Protect's
// record lands, Racketeer.onNewAllyBattleEffectPassive lines 64 to 71, and again when the skill finishes): the Protect
// line waits for it, at the latest to the action's end, so the two are one line, "[caster] protecting [unit], with
// Racketeer." (links.hx, A RIDER THAT COMES LATE)
tba_mechAdd("Racketeer", {riderLate: true});

"tba ok"
