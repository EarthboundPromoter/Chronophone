// readers/bespoke/xendros.hx - Xendros's (the cult leader's, class Xendros) own entries in the mechanics table
// (mechanics.hx), for B153. The finale's Xendros is class Villain (bespoke/villain.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B153 and S48 (bespoke-drafts-6, 2026-12-01, not yet run): the Soul Pod's overload. Read in XendrosPod (display name
// "Soul Pod", "Blocks all damage."; XendrosPod.hx): its charge is the skill's own charge (0x110) against maxCharge 127
// (0x118, set in the constructor); onAllyDeathPassive adds charge and turn progress as his cultists die;
// handleCounterPassive (lines 63 to 96) says "The pod is overloading! Quickly my brothers!" past a threshold, and at
// full charge says "The pod's charge is critical! Fate comes for me.", hides a battle chrome, calls
// Character.handleBleedOut on every other active member of his party, then, after a timer, on Xendros himself
// (lines 88 to 93). The speech lines are said as built (the figure's speech method, the same one the Tombstone's
// count and the fuse use). What this adds:
//   at the look where the charge is first seen full: "Xendros's Soul Pod overloads." (the census's "Soul Pod overloads.");
//   the deaths that follow with no hit: "Cultist dies, Soul Pod." and "Xendros dies, Soul Pod." (bosses.hx, fells).
tba_bx_podFull = function(h, s) {
  var ch = Reflect.field(s, "charge"); var mx = Reflect.field(s, "maxCharge");
  ch != null && mx != null && mx > 0 && ch >= mx;
};
tba_mechAdd("class:XendrosPod", {fells: tba_bx_podFull});
// S54 (Q7-8, default under the owner's 18:10 ruling, by fidelity): the charge as drawn. ActorXendros.setCharge
// (ActorXendros.hx line 160, read) draws no number: it plays an animation on the figure's meter (ActorXendros's own
// field "meter"), named for the step the charge has reached against a list of steps, so it is a gauge. Its step is
// said when it changes (not at first sight), with the number of steps the meter has: "Xendros's Soul Pod 3 of 5".
tba_bx_podStep = function(c) {
  var r = null; var sp = c == null ? null : Reflect.field(c, "_sprite"); var m = sp == null ? null : Reflect.field(sp, "meter");
  var an = m == null ? null : Reflect.field(m, "animation"); var nm = an == null ? null : Reflect.getProperty(an, "name");
  var n = nm == null ? null : Std.parseInt(Std.string(nm));
  if (n != null && m.visible != false) {
    var all = null; try { all = an.getNameList(); } catch (e:Dynamic) { all = null; }
    var tot = 0; if (all != null) for (x in all) if (Std.parseInt(Std.string(x)) != null) tot++;
    r = [n, tot];
  }
  r;
};
tba_bossWatch("XendrosPod", function(c, s, b, memo) {
  var full = tba_bx_podFull(c, s) == true; var r = "";
  if (memo.first != true && full && memo.full != true) r = tba_name(c) + "'s Soul Pod overloads";
  memo.full = full;
  var st = tba_bx_podStep(c); var sk = st == null ? "" : st[0] + "/" + st[1];
  if (r == "" && memo.first != true && st != null && memo.step != null && sk != memo.step) r = tba_name(c) + "'s Soul Pod " + st[0] + (st[1] > 0 ? " of " + st[1] : "");
  memo.step = sk;
  r;
});

"tba ok"
