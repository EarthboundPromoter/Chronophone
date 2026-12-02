// readers/bespoke/lich.hx - the Lich's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B84, Devour Soul (drafts-3, 2026-12-01): "Target downed enemy immediately bleeds out and is removed from battle."
// The enemy goes with no death record, so S30's departure rule names it: "Sapper leaves, Devour Soul." Level 3:
// "Automatically triggers when HP is critical or MP is below 25%, if possible." That use comes inside another
// fighter's turn (Krethik's HP falls to an enemy's hit), where its record would say "out of turn"; the census asks
// for it as automatic: "Krethik: Devour Soul on Brute A, automatic." Devour Soul has no other out-of-turn use.
tba_mechAdd("Devour Soul", {outOfTurn: "automatic"});
// (Q7-8, live: with canBleedOut written true the Blob is downed, and Devour Soul then gives a death record, not a
// departure, about three seconds after its own record; S30's death cause did not name it ("Blue Blob dies." heard),
// so it takes S52's `removes`: the death or leave line of the fighter it was just aimed at names it.)
tba_mechAdd("Devour Soul", {removes: true});

// B81, Soulless: "When Downed, sacrifice 10% Stamina and skip next turn to revive at full HP." The revive record
// carries Soulless, which is not the skill just announced, so the revive line names it by rule ("Krethik revived,
// Soulless"); no entry.

"tba ok"
