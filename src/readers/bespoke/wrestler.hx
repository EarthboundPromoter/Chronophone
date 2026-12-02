// readers/bespoke/wrestler.hx - the Wrestler's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B146, No-Sell (drafts-3, 2026-12-01): "The first time Zeke is critical, blocks up to 50% Max HP damage from hits."
// It turns on inside an enemy's hit, so a record of it would come in another fighter's turn and was said "Zeke:
// No-Sell, out of turn." The census asks "Zeke: No-Sell, automatic." (If the game makes no record, this entry is
// never consulted, and the effect's gain line says it.) The hits it absorbs are named by S09's shared shield entry
// ("Zeke takes 20, No-Sell"); the amount left is in the effect's own description, read on the status screen.
tba_mechAdd("No-Sell", {outOfTurn: "automatic"});

"tba ok"
