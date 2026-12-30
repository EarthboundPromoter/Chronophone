// readers/bespoke/spellblade.hx - the Spellblade's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B126, Spell Refraction (drafts batch 1, 2026-12-01): "Whenever an ally uses a SkillType.Spell skill, Gabrielle has
// a 50% chance to use the same skill if possible." The game makes a new skill of the ally's skill's own class
// (SpellRefraction.onAllySkillStartPassive: Type.createInstance of Type.getClass), so Gabrielle's record carries the
// ally's spell's name and comes in the ally's turn. It was said "Gabrielle: Ember Bolt on Brute A, out of turn."
// Now: "Gabrielle: Ember Bolt on Brute A, Spell Refraction." No triggerFor: the copy can be any Spell skill. Q7-4:
// triggerSame (Q7-3) makes it exact: only when the record's skill is the one an ally announced just before, so
// another hero's skill that makes her act (Deja Vu, Command, Instruct) is not misnamed.
tba_mechAdd("Spell Refraction", {trigger: "Spell Refraction", triggerSame: true});

// B127, Arcane Conduit (drafts-3, 2026-12-01): "While active, force enemy SkillType.Spell skills to target you." The
// census asks for the enemy's gain line with its partner: "Acolyte gains Arcane Conduit, to Gabrielle." (S08's
// link: the record's targetCharacter, else the user of the skill that made it.) Level 3's hit on an enemy that
// casts a Spell carries Arcane Conduit, which S05 names ("Acolyte takes 60 Energy, Arcane Conduit."); no entry.
tba_mechAdd("Arcane Conduit", {link: "to"});
// (polish fix 5, 2026-12-10, read: ArcaneConduit lines 55 and 64) a record on the other side's list, and the caster's
// with that record in its data: the caster's record finds its partner, the list, there (links.hx tba_bondDataOf), so
// it is the bond's, "[caster]'s Arcane Conduit on all enemies.", with no gain line of its own beside it
tba_mechAdd("Arcane Conduit", {bondData: true});

// B128, Feedback: "Target takes 1x Focus SkillType.Energy damage after using SkillType.Attack skills. Stacks." Its hit
// carries Feedback (S05: "Brute takes 50 Energy, Feedback.") and its stacks are counted by S06 ("Brute: Feedback
// x2."); no entry.

"tba ok"
