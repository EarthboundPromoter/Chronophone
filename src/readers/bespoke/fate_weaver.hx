// readers/bespoke/fate_weaver.hx - the Fate Weaver's and the Cultist Lancer's doom in the mechanics table
// (mechanics.hx), for B164 and S50 (classes FateWeaver and CultistLancer; one file, as one item).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B164, S50 and S54 (bespoke-drafts-6, 2026-12-01, not yet run). Read in SealFate (SealFate.hx) and DoomLance
// (DoomLance.hx): _handleTarget adds to the hero an effect of the skill itself ("Seal Fate" or "Doom Lance": not
// dispellable, noResist, picture "fate") whose `data` is the turns left, and puts a SealFateCounter on the figure as
// the effect's relatedSprite: a skull picture and a text, `counter` (SealFate.hx lines 206 to 219), showing the number.
// getEffectDescription writes "Will be downed after N turns." ("after next turn." at 1). onTurnEndEffect (lines 81 to
// 90) lowers `data` at the hero's turn end and writes the number into the counter; at 0 it ends the effect, and
// onEffectEnd (lines 92 to 113) downs the hero (lightning, a blood spatter, the camera shakes). Doom Lance also takes
// every Resist (BattleEffects.removeResist: S26's, drafts 5) and adds the same effect with 2 turns.
// What is said (the census's words, adjusted to the drawn number):
//   the gain line carries the count: "Zeke gains Seal Fate, downed after 3 turns.";
//   each change of the skull's number: "Zeke: Seal Fate, 2 turns.";
//   the hero's states (target row, review line, status screen): "doom 2";
//   the downing: "Zeke downed, Seal Fate." (bosses.hx, tba_bossDowned).
tba_bossDoomNames = ["Seal Fate", "Doom Lance"];

// the number the skull shows: the counter's own text, else the effect's data
tba_bx_doomCount = function(e) {
  var n = null; var rs = e == null ? null : Reflect.field(e, "relatedSprite");
  var ct = rs == null ? null : Reflect.field(rs, "counter");
  if (ct != null) { var t = StringTools.trim(tba_lt(ct)); if (t != "") n = Std.parseInt(t); }
  if (n == null && e != null) { var d = Reflect.field(e, "data"); if (d != null) n = Std.int(d); }
  n;
};
// the fighter's doom record (the first effect of either name), or null
tba_bx_doomOf = function(c) {
  var r = null;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (r == null && e != null && e.skill != null && tba_bossDoomNames.indexOf(Std.string(e.skill.get_name())) >= 0) r = e;
  r;
};
// the gain line's words: "Seal Fate, downed after 3 turns"
tba_bx_doomGain = function(point, ctx, line) {
  var r = line;
  if (point == "gain" && r != "") {
    var e = tba_bx_doomOf(ctx.who); var n = tba_bx_doomCount(e);
    if (n != null) r += (n == 1 ? ", downed after next turn" : ", downed after " + n + " turns");
  }
  r;
};
tba_mechAdd("Seal Fate", {fn: tba_bx_doomGain});
tba_mechAdd("Doom Lance", {fn: tba_bx_doomGain});

// each change of the number, and the effect's end (noted for the downed line)
tba_fxWatch(tba_bossDoomNames, function(c, e, b, memo) {
  var r = "";
  if (e == null) { var dd = [c, memo.name, FlxG.game.ticks]; tba_bossDoomed.push(dd); }
  else {
    memo.name = Std.string(e.skill.get_name()); var n = tba_bx_doomCount(e);
    if (memo.first != true && n != null && memo.n != null && n != memo.n && n > 0 && tba_verbosity >= 2) r = tba_name(c) + ": " + memo.name + ", " + n + (n == 1 ? " turn" : " turns");
    if (n != null) memo.n = n;
  }
  r;
});

// the states: "doom 2"
tba_mechOn("state", function(point, ctx, line) {
  var e = tba_bx_doomOf(ctx.who); var n = tba_bx_doomCount(e);
  e == null || n == null ? "" : "doom " + n;
});

// Not here: the Fate Weaver's AI rule (Seal Fate whenever charged, FateWeaverBattleAI) is drawn nowhere (S57); its
// taunting line at Eldritch is a speech line (S58, drafts 5).

"tba ok"
