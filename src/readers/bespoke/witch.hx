// readers/bespoke/witch.hx - the Witch's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B141, Love Potion (drafts-3, 2026-12-01): "Redirect 50% of damage taken by self to target ally." Two effects tie
// Minerva and the ally (census: _myEffect and _targetEffect), so each gain line names the other with S08's link:
// "Leon gains Love Potion, with Minerva." ("with" reads right from either side.) The ally's share of a hit carries
// Love Potion, which S05 names: "Leon takes 50, Love Potion." The census's "for Minerva" is S11's unbuilt remainder
// (who the damage came from).
tba_mechAdd("Love Potion", {link: "with"});
// (polish item 36, owner 2026-12-10: "Parasitic Bond and Love Potion the same" as Dark Bond) its bond is caster first,
// "Minerva's Love Potion on Leon." (links.hx); its share keeps "for" in S11's second pass, as Dark Bond's does (`moves`)
tba_mechAdd("Love Potion", {moves: true});

// B140, Reagents: the reagent gained each turn is said by the class counter's own update (counter point), as drawn.

"tba ok"
