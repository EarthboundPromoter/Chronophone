// readers/bespoke/devil.hx - the Devil's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B33, Instruct (drafts-4, 2026-12-01, not yet run): "Command ally with Bargain to use one of their skills, if
// possible." Read: Instruct.onTurnStart (Instruct.hx line 32) looks for allies holding Bargain's effect
// (BattleEffects.hasSkill) and fills its list from their allSkills and secondarySkills (each made fresh with
// Type.createInstance); Instruct.onAllySkillStartPassive (line 75) then calls BattleAI.addTurnProgress. If the
// instructed skill is the ally's own record made in Illia's turn, it was said "Leon: Guard Strike on Brute A, out
// of turn." The handler names it, as the General's does Command: when the fighter whose turn it is holds Instruct
// and is on the record's side, and the line still ends "out of turn": "Leon: Guard Strike on Brute A, Instruct."
// Bargain's skipped turns ("Leon skips his turn, Bargain") are S21's remainder and are not drafted.
// Q7-5: the draft's handler is now the table's `commands` field (batch 4's own table gap).
tba_mechAdd("Instruct", {commands: true});

"tba ok"
