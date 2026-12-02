// readers/bespoke/gunslinger.hx - the Gunslinger's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B59, Combat Roll (bespoke-drafts-2): "Swap position with an ally and gain a Free Turn. Three turn charge, but
// charge time increases with each use." Level 2: "Dispel 2 Debuff effects". Read (CombatRoll.proc, CombatRoll.hx
// line 43): BattleAI.addFreeTurn with the skill (S20 names it: "Kate gains a free turn, Combat Roll."), then at
// level 2 BattleEffects.removeDebuff twice. As a dispelling skill from level 2 (S27), the loss names it: "Kate loses
// Dark Bond, Combat Roll." The growing charge is on the row, already said as drawn.
tba_mechAdd("Combat Roll", {dispels: 2});

// B58, Leadstorm (bespoke-drafts-2): "Use War until out of ammo. Tech is halved." Read (Leadstorm.proc, Leadstorm.hx
// line 42): Leadstorm puts an effect of its own on Kate, and while she holds it War is fired again and again, each
// shot an ordinary "Kate: War on Brute A." record in her own turn, nothing marking it as Leadstorm's. A War record
// while she holds that effect (picture-only or not) names it: "Kate: War on Brute A, Leadstorm." Q7-5: the draft's
// handler is now Q7-4's recordAdd field.
tba_mechAdd("Leadstorm", {recordAdd: "Leadstorm", recordFor: ["War"]});

"tba ok"
