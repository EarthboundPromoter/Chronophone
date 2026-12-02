// readers/bespoke/samurai.hx - the Samurai's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B112, Sword Spirit's aspects and their end casts (drafts-7, 2026-12-01, not yet run). Tengu, Kappa and Kitsune are
// aspects (the game's Aspect template; Kappa._handlePostProc, Kappa.hx line 39, adds its record with durationTurns and
// the kappa, power_up, toughness_up and block_up pictures), so their start, end and the turn line are S31's by rule:
// "Kenjiro gains Kappa, 4 turns." (when the record carries its turns), "Kenjiro's turn. ..., Kappa", "Kenjiro loses
// Kappa." At the end, Kappa.onEffectEnd (line 71) makes the end cast fresh (Type.createInstance) and uses it through
// BattleAI.handleSkill, a record the player did not choose: the census's live question "automatic or offered" is
// answered by the read, automatic. The entries say so in its own turn and in another's: "Kenjiro: Great Shell,
// automatic." (Tengu's and Kitsune's onEffectEnd were not read one by one; the same template is assumed.)
for (eq in ["Great Shell", "Falling Leaf", "Foxfire"]) tba_mechAdd(eq, {automatic: true, outOfTurn: "automatic"});

// Kappa at level 3 cuts hits with Damage.reduce (Kappa.reduceDamageEffect, line 83): S09 names a held effect with a
// `shields` entry on a hit the game marks reduced, "Kenjiro takes 40, Kappa".
tba_mechAdd("Kappa", {shields: true});

"tba ok"
