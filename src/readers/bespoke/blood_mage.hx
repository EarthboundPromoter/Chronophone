// readers/bespoke/blood_mage.hx - the Blood Mage's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B13, Phylactery level 3 (bespoke-drafts-2, not yet run): "Cast Blood Essence automatically if fully charged when
// Downed." Read (Phylactery.handleCounterPassive, Phylactery.hx line 47): the passive finds her Blood Essence and
// uses it through BattleAI.handleSkill, so the record is an ordinary Blood Essence record made in the enemy's turn,
// said "Varyn: Blood Essence, out of turn." The record does not carry its trigger; the passive she has does. Now:
// "Varyn: Blood Essence, Phylactery." (The census's word was "automatic"; the trigger word names the passive, as
// Fire Team does. One word to change if the owner prefers "automatic".) No level gate is needed: Blood Essence
// is used in another fighter's turn only this way.
tba_mechAdd("Phylactery", {trigger: "Phylactery", triggerFor: ["Blood Essence"]});

"tba ok"
