// readers/bespoke/diva.hx - the Diva's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B06, High Note (bespoke-drafts-2, not yet run). The Diva's fight skill is the Banshee's Screech class under another
// name (skillNameOverrides), so its effect on the target is named "High Note". Level 3: "35% chance for target's
// next skill with an MP cost to fail." Read (Screech.onSkillStartEffect, Screech.hx lines 81 to 89): when the marked
// fighter starts a skill with an MP cost, the level 3 roll calls BattleAI.addInterrupt, which draws the game's
// Interrupted picture over it (hitfx.Interrupted.proc, BattleAI.hx line 806), then ends the effect. So the failure is
// drawn, and S19 already says it: "Brute: Interrupted." As an effect that interrupts its carrier, its name is the
// cause: "Brute: Interrupted, High Note." (battle.hx tba_recentCause also looks at the effect names as last read,
// since this effect is gone by the time the picture is worded.) Level 2's miss is drawn as a miss, already said.
tba_mechAdd("High Note", {interrupts: true});

"tba ok"
