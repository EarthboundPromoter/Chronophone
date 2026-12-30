// readers/bespoke/cerean.hx - the Cerean's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B19, Cerean DNA (drafts-7, 2026-12-01, not yet run): "Healing from sources other than Echinos is reduced by 90%."
// Read (AlienDNA.adjustIncDamagePassive, AlienDNA.hx lines 93 to 104): a heal whose source is not Echinos gets
// Damage.addMultiplier(0.1). S17's rule (battle.hx tba_numberExtra) names a `cutsHealing` entry on a heal the game
// scales down, reading the number's `multiplier` field; Q7-5 found the same kind of cut (Altered Genes, B132) left
// nothing on the drawn number ("Carlos heals 117."), so the entry alone may say nothing. The handler below names the
// cut on any heal Echinos receives from a skill of another fighter, whatever the number carries:
// "Echinos heals 8, Cerean DNA". (A heal of his own, or one with no skill, such as Photosynthesis's regeneration, is
// not cut and is not named.)
tba_mechAdd("Cerean DNA", {cutsHealing: true});

// Level 3's turn-start dispel (AlienDNA.onTurnStart, lines 53 to 83: BattleEffects.removeDebuff up to three times,
// then the game's Cleanse picture, hitfx.Cleanse) needs no entry: the losses are said as losses and the picture is
// S04's. Nothing draws the trait's name there, so no cause is added (fidelity).

"tba ok"
