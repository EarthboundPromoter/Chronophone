// readers/bespoke/necromancer.hx - the Necromancer's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".


// B97, Death Shroud and Death's Embrace (drafts-7, 2026-12-01, not yet run). Death Shroud is an aspect (the game's
// Aspect template; DeathShroud._handlePostProc, DeathShroud.hx line 69, adds its record with durationTurns, the
// death_shroud and focus_up pictures, and "no_death" records on the party): its gain and loss and the turn line are
// S31's by rule ("Sovras gains Death Shroud.", "Sovras's turn. ..., Death Shroud", "Sovras loses Death Shroud." when it
// ends at 0 MP). Death's Embrace at level 3 (DeathsEmbrace.handleCounterPassive, DeathsEmbrace.hx line 73) uses Dark
// Bargain on an ally about to bleed out through BattleAI.handleSkill, a record in another fighter's turn: a trigger
// entry names it in place of "out of turn": "Sovras: Dark Bargain on Leon, Death's Embrace."
tba_mechAdd("Death's Embrace", {trigger: "Death's Embrace", triggerFor: ["Dark Bargain"]});

// B98, Pale Servants (drafts-7): "Automatically summon Zombies that block 50% of damage Sovras takes." Read
// (PaleServants.redirectDamagePassive, PaleServants.hx line 65): the share is a new Damage on the Zombie with skill,
// flag, damage, isRedirect, parent, damageType and target; the skill is reasoned to be the attacker's, so S05 would say
// "Zombie takes 60, Shadow Driver". The Zombie is Sovras's summon (PaleServants.activate, line 47: generateSummon
// and Skill.handleSummon), so the handler names the share by its host: a redirected hit on a fighter whose summoner
// holds Pale Servants is "Zombie takes 60, Pale Servants for Sovras" (the census's "for Sovras"; S11's remainder).
// (Q7-8: the handler drafted here became the shared `redirects` field, mechanics.hx REDIRECTED HITS.)
tba_mechAdd("Pale Servants", {redirects: true});


"tba ok"
