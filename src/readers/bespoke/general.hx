// readers/bespoke/general.hx - the General's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B45, Command (drafts-4, 2026-12-01, not yet run): "Command an ally to use one of their skills. Ally loses current
// turn progress." Read: Command.onTurnStart (Command.hx line 38) fills its list each turn from every ally that can
// be targeted (Character.allSkills), so the rows are the ally's skills and S40's rule names their owner ("Guard
// Strike, Leon's"). The commanded skill is the ally's own record made in George's turn, so it was said "Leon: Guard
// Strike on Brute A, out of turn." No trigger entry can reach it: the trigger is looked for in the acting fighter's
// skills, and Leon does not have Command. The handler names it when the fighter whose turn it is holds Command and
// is on the record's side: "Leon: Guard Strike on Brute A, Command." It changes only a line that still ends "out of
// turn", so a trigger entry (Fire Team after a Ranged skill of George's) keeps its own word.
// Q7-5: the draft's handler is now the table's `commands` field (batch 4's own table gap).
tba_mechAdd("Command", {commands: true});

"tba ok"
