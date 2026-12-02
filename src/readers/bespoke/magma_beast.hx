// readers/bespoke/magma_beast.hx - the Magma Beast's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B157, Rock Shell, Shatter Shell and Magma Spray (drafts-3, 2026-12-01). When the shell is spent, the game runs
// Shatter Shell through BattleAI.handleSkill ("Removes magma beast's rock shell, dealing SkillType.Physical damage."),
// outside the beast's own turn (census, read from the code), so its record would say "out of turn"; Magma Spray fires
// Fire at a random hero as the beast (or a pup) takes damage, also in another fighter's turn. Neither is chosen; both
// are the game acting by itself: "Magma Beast: Shatter Shell, automatic." Their hits carry their own skills (S05).
// Not drafted: the census's "second form" (the sprite) and "Magma Spray 3" (whether the picture draws a count is its
// live question). The Frozen Blob has a skill of the same display name (heard in Q7-4: "Frz Blob A gains a free turn,
// Shatter Shell."), so the Magma Beast's is keyed by its class, ShatterRockShell (census, read from the code).
tba_mechAdd("class:ShatterRockShell", {outOfTurn: "automatic"});
tba_mechAdd("Magma Spray", {outOfTurn: "automatic"});

"tba ok"
