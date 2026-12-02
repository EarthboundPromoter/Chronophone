// readers/bespoke/rocker.hx - the Rocker's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B108, Jam (drafts-3, 2026-12-01): "Bonus Action. Use damaging SkillType.Sonic skills for three turns." L3 of the
// census's reading: "Automatically uses damaging SkillType.Sonic skills with no MP cost." (Jam.canControlEffect). If
// the game then plays Slade itself (its own canControl false), S21's rule gives his turn a line and this entry names
// the cause: "Slade's turn, uncontrolled, Jam." If the player still picks the Sonic skill (the census's live
// question), canControl stays true, no such line is made and the entry is never consulted. The turns left
// ("2 turns left") are S24's, not built.
tba_mechAdd("Jam", {takesControl: true});

"tba ok"
