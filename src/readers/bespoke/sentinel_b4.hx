// readers/bespoke/sentinel_b4.hx - more of the Sentinel's own entries in the mechanics table (mechanics.hx), drafts-4.
// (Batch 3's Sentinel items, B116 and B117, needed no entries; its scenario is sentinel.json.)
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B118, Forcefield and Unleash Force (drafts-4, 2026-12-01, not yet run). Read: Forcefield.proc (Forcefield.hx line
// 52) adds a party effect and an effect on Rafael flagged "channeling" with durationTurns, so S24 says "Rafael channels
// Forcefield, 3 turns." Forcefield.onTargetedEffect (line 109) turns a Ranged hit on the party into MP damage (a
// damage object marked isRedirect, with the hit as its parent). Forcefield was not in S14's list of converters; with
// this entry a converted number whose type differs from the hit's is named by it ("Leon loses 40 MP, Forcefield"),
// as S05 already names it when the number carries Forcefield itself.
tba_mechAdd("Forcefield", {converts: true});
// Unleash Force: "When Forcefield ends, deals 2.5x Focus Energy damage to all enemies." Read:
// UnleashForce.handleCounterPassive (UnleashForce.hx line 86) uses it through BattleAI.handleSkill. It is a passive
// action, so in Rafael's own turn S23 says "automatic"; when the channel ends in another fighter's turn the record
// said "out of turn". Now "Rafael: Unleash Force, automatic." either way.
tba_mechAdd("Unleash Force", {outOfTurn: "automatic"});

"tba ok"
