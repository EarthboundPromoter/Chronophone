// readers/bespoke/ultra_drone.hx - the UltraDrone's own entries in the mechanics table (mechanics.hx), for B163.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B163 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): Ultra Armor opening and closing. Read in UltraArmor
// (DroneArmor.hx lines 84 to 140; display name "Ultra Armor", short name "Ult Armor"): the armor is an effect record of
// the trait itself ("Damage reduced by 95% while active. Removed when using Ultra Laser.", picture block_up);
// onSkillStartPassive removes it (BattleEffects.removeSkill) when the UltraDrone starts Ultra Laser; handleCounterPassive
// adds it again once the damage it has taken since (its own tally) reaches a quarter of its max HP (0x143c500b0 is
// 0.25) and Core Surge is not held, with "skill/genius_armor_off.ogg", a block arrow and the figure's "open" animation.
// So today the opening is "UltraDrone loses Ultra Armor." and the closing "UltraDrone gains Ultra Armor." The census's
// words say what the figure shows: "UltraDrone's armor opens." "UltraDrone's armor closes." The watcher says those at
// the look where the record is seen to go or come back, and the gain and loss lines leave the name out, so it is said
// once. The status screen still lists it while held.
// Reasoned, not read: that the armor's effect record is not icon-only (BattleEffects.add, not addIcon, is called);
// if it were, S03's picture lines (floating.hx) would still say "gains" and "loses", since they consult no table entry.
tba_bx_ultraArmorOn = function(c) {
  var on = false;
  if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && tba_shortCn(e.skill) == "UltraArmor") on = true;
  on;
};
tba_bossWatch("UltraArmor", function(c, s, b, memo) {
  var on = tba_bx_ultraArmorOn(c); var r = "";
  if (memo.first != true && on != memo.on) r = tba_name(c) + "'s armor " + (on ? "closes" : "opens");
  memo.on = on;
  r;
});
tba_bx_ultraArmorName = function(point, ctx, line) { point == "gain" || point == "lose" ? "" : line; };
tba_mechAdd("Ultra Armor", {fn: tba_bx_ultraArmorName});
tba_mechAdd("Ult Armor", {fn: tba_bx_ultraArmorName});

// Not here: Protective casting Protect while the armor is closed (ProtectiveArmor.activate) is S55's (drafts 5). Ultra
// Laser's record and numbers are said as built; its charge is drawn nowhere.

"tba ok"
