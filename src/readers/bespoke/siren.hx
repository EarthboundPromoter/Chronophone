// readers/bespoke/siren.hx - the Siren's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B122, Submerge (drafts-3, 2026-12-01): "After taking 10% of HP as damage from hits, reduce all damage by 90% until
// next turn." A passive action that the game uses inside an enemy's hit, so its record comes in another fighter's
// turn, where S23's "automatic" does not reach and S22 said "out of turn". The census asks "Raidne: Submerge,
// automatic." While its effect is held, a hit the game marks reduced names it by S09's rule ("Raidne takes 20,
// Submerge"). The tally toward 10 percent is drawn nowhere (S33), so it stays silent.
tba_mechAdd("Submerge", {outOfTurn: "automatic", shields: true});

"tba ok"
