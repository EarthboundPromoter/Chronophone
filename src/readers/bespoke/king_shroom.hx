// readers/bespoke/king_shroom.hx - King Shroom's own entries in the mechanics table (mechanics.hx), for S54.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// S54 (bespoke-drafts-6, 2026-12-01, not yet run): the Sleep Spores counter. Read in SleepSpores (SleepSpores.hx): an
// icon of the trait ("counter" picture, BattleEffects.addIcon, _updateIcons line 49) whose description is "Activates
// after taking N more damage from hits.", N = round(max HP x 0.1 less _damageCounter) (getEffectDescription line 86;
// the constant at 0x143c500a8 is 0.1); handleCounterPassive fires the spores when _damageCounter reaches a tenth of max
// HP and keeps the overflow. The status screen reads the icon's description as drawn; the census asks the review line to
// say it too, as the counter it is: "Sleep Spores, 340 more damage". Said in the King Shroom's states (target row,
// review line, status screen).
tba_mechOn("state", function(point, ctx, line) {
  var r = ""; var c = ctx.who;
  if (c != null && Reflect.field(c, "allSkills") != null && tba_cn(c).toLowerCase().indexOf("kingshroom") >= 0) for (s in c.allSkills()) if (r == "" && s != null && tba_shortCn(s) == "SleepSpores") {
    var dc = Reflect.field(s, "_damageCounter"); var mh = c.maxHP();
    if (dc != null && mh != null) { var left = Math.round(mh * 0.1 - dc); if (left < 0) left = 0; r = Std.string(s.get_name()) + ", " + left + " more damage"; }
  }
  r;
});

"tba ok"
