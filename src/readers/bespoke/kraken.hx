// readers/bespoke/kraken.hx - the Kraken's own entries in the mechanics table (mechanics.hx), for B159.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B159 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): Endless Arms at critical HP. Read in SpawnTentacle (display
// name "Endless Arms", a passive action with a charge of 5): onTurnStart adds charge and, when it can be used, shows its
// banner (BattleState.displaySkillName) and uses it through BattleAI.handleSkill, so its record ("Kraken: Endless Arms,
// automatic.") comes before the tentacles' join lines, and S49 adds no cause to them. handleCounterPassive (lines 63 to
// 77) runs once (its field free_turn): when Character.isCritical, it fills its own charge and Kraken Roar's (both set to
// 5), writes a field of the Kraken to round(max HP x 0.35) less one (offset 0xb0; reasoned to be its HP, since the
// census reads the health bar jumping, and the value sits just under the critical line), and gives a free turn
// (BattleAI.addFreeTurn; S20 says "Kraken gains a free turn, Endless Arms." if the record carries the skill).
// No number is drawn for the HP (no damage object is made there), so the census's line is said when the bar jumps:
// at the look where free_turn is first seen set and the Kraken's HP is higher than at the look before:
// "Kraken recovers, Endless Arms."
tba_bossWatch("SpawnTentacle", function(c, s, b, memo) {
  var r = ""; var ft = Reflect.field(s, "free_turn") == true; var hp = c.hp;
  if (memo.first != true && ft && memo.ft != true && memo.hp != null && hp != null && hp > memo.hp) r = tba_name(c) + " recovers, " + tba_mechCause(tba_mechOfSkill(s), Std.string(s.get_name()));
  memo.ft = ft; memo.hp = hp;
  r;
});

// Not here: the Tentacle Shield's cut per living tentacle (TentacleShield.adjustIncDamagePassive) is S55's (drafts 5);
// Roar's and Endless Arms' charges are drawn nowhere (S33, silent); the tentacles' arrivals are join lines after the
// skill's record.

"tba ok"
