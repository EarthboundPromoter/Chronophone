// readers/bespoke/morph.hx - the Morph's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B94, Imitation (drafts-4, 2026-12-01, not yet run): "Whenever an ally uses a skill copied by Martial Database, Alpha
// has a 50% chance to use the same skill if possible." Read: Imitation.onAllySkillStartPassive (Imitation.hx line
// 40) rolls, makes the same skill fresh (Type.createInstance of the ally's skill's class) and keeps it;
// handleCounterPassive (line 92) uses it through BattleAI.handleSkill, aimed at the Assign Target enemy at level 2.
// So Alpha's record carries the ally's skill's name and comes in the ally's turn: it was said "Alpha: Guard Strike
// on Brute A, out of turn." Now: "Alpha: Guard Strike on Brute A, Imitation." triggerSame keeps it to the skill an
// ally of the same side announced just before, so another hero's skill that makes Alpha act is not misnamed. The
// floating word Imitation raises ("IMITATE", line 84) is said as drawn.
tba_mechAdd("Imitation", {trigger: "Imitation", triggerSame: true});

// Martial Database's rows (B94's S40 part): MartialDB.setupSkills (MartialDB.hx line 61) makes each ally's Melee
// Attack skill fresh (Type.createInstance) for Alpha's own list and keeps the source in skillSource. If the copy's
// character is Alpha, S40's rule names no owner, and nothing on the row draws the source: so nothing is added (the
// census's "Joust, from Leon" is drawn nowhere). On use, MartialDB.onSkillStartPassive changes Alpha's figure to the
// source ally's (Character.set_sprite); a line for that figure change is not drafted (see DRAFTS_B4.md).

"tba ok"
