// readers/bespoke/priestess.hx - the Priestess's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B106, Pray L3 (drafts-3, 2026-12-01): "Use random SkillType.Holy skill for free" (Pray.freeSkill). The free skill is
// an ordinary record of Lydia's, in her own turn, straight after Pray's, so nothing said where it came from: "Lydia:
// Renewal on Leon." The handler names it: "Lydia: Renewal on Leon, Pray." It applies to a record of another skill
// made by the fighter who announced Pray just before, in the same battle turn, while that Pray is level 3. (At this
// point tba_lastSkill and tba_lastActor are still the previous record's.)
// Q7-5: the draft's handler is now the table's `causesNext` field, from level 3.
tba_mechAdd("Pray", {causesNext: true, minLevel: 3});

"tba ok"
