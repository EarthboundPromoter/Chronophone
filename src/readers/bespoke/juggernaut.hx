// readers/bespoke/juggernaut.hx - the Juggernaut's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B71, Meltdown (bespoke-drafts-2, not yet run): "Die immediately if downed, but deal 2x-3x Power Energy damage to
// all enemies based on Nuclear Battery charge." Read (Meltdown.onDownedPassive, Meltdown.hx line 63): his effects
// are ended and Meltdown is used through BattleAI.handleSkill, so it is a record of its own, a passive action. In his
// own turn S23 already says "Jackson: Meltdown, automatic."; downed in an enemy's turn it would say "..., out of
// turn", which reads like a counter. It is the same automatic use, so it says so: "Jackson: Meltdown, automatic."
// The hits that follow are that announced action, and "Jackson dies." follows; the census's "Jackson dies,
// Meltdown." is the line just before it.
tba_mechAdd("Meltdown", {outOfTurn: "automatic"});

"tba ok"
