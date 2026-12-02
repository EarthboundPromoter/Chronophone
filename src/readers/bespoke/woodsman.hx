// readers/bespoke/woodsman.hx - the Woodsman's own entries in the mechanics table (mechanics.hx). (The class key is
// Wolfman; the class name shown is Woodsman.)
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B142, Midnight Curse (drafts-3, 2026-12-01): "Lose control, but gain Rip and Tear skills and 50% increased
// attributes, after 3 turns." The game uses it by itself at Michael's turn start once it is charged
// (MidnightCurse.onTurnStart hands it to BattleAI.handleSkill), but the kit does not flag it a passive action, so
// S23's "automatic" may not reach it. The handler adds the word to its skill line unless S23 or S22 already gave
// one: "Michael: Midnight Curse, automatic." While it holds, the game plays him, so S21's turn line names it:
// "Michael's turn, uncontrolled, Midnight Curse." Its end is the effect's loss line.
// Q7-5: the draft's handler is now the table's `automatic` field (out of turn, S22's word stands, as before).
tba_mechAdd("Midnight Curse", {automatic: true, takesControl: true});

"tba ok"
