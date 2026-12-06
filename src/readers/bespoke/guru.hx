// readers/bespoke/guru.hx - the Guru's own entries and handlers in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B60, Pacifist (bespoke-drafts-2, not yet run). Level 1, "Cannot directly target enemies": the dimmed rows are drawn
// and said as drawn (S35); nothing new. Level 2, "Applies a stack of Doom Prophecy to enemies that hit Sandeep", and
// level 3, "Applies a stack of Nirvana to allies that directly heal Sandeep". Read (Pacifist.onBeingHitPassive,
// Pacifist.hx line 25): on a direct hit (or a direct heal) it gets his Doom Prophecy (or Nirvana) skill and applies
// a stack straight onto the other fighter, with no record, in that fighter's own turn. So the gain line is said
// with no cause: "Brute gains Doom Prophecy." The handler adds the passive's name to the first stack's gain:
// "Brute gains Doom Prophecy, Pacifist.", "Leon gains Nirvana, Pacifist."
// Conditions, narrow on purpose: the gainer is the fighter whose turn it is; it now holds exactly as many records of
// that name as this gain line brings (a rise of stacks is a count line, "Brute: Doom Prophecy x3", which a name's
// words cannot carry a cause on; two stacks gained at once, "Brute gains Doom Prophecy x2", had lost the cause because
// the test was "exactly one": review B5, 2026-12-06; now "Brute gains Doom Prophecy x2, Pacifist.");
// for Doom Prophecy, the last fighter hit was a Pacifist holder of the other side at level 2 or more (Third Eye at
// level 3 also lays Doom, but after a dodge, which is not a hit); for Nirvana, a Pacifist holder of the same side at
// level 3, not the gainer itself (Sandeep's own Nirvana skill is used in his own turn).
tba_bx_pacLevel = function(c) {
  var lv = 0;
  if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (s != null && Std.string(s.get_name()) == "Pacifist") { var l = Reflect.field(s, "level"); if (l != null) lv = l; }
  lv;
};
tba_bx_fxCount = function(c, n) { var k = 0; if (c != null && c.battleEffects != null) for (x in tba_fxList(c.battleEffects)) if (x == n) k++; k; };
tba_bx_pacifist = function(point, ctx, line) {
  var r = line; var b = Reg.getBattleState(); var c = ctx.who; var n = Std.string(ctx.name);
  var cp = Reflect.field(ctx, "copies"); var want = cp == null || cp < 1 ? 1 : cp;      // (B5: the copies of the name in this gain line, tba_mechNames)
  if (point == "gain" && r != "" && b != null && c != null && b.selectedCharacter == c && tba_bx_fxCount(c, n) == want) {
    var why = false;
    if (n == "Doom Prophecy" && tba_hitRing.length > 0) { var h = tba_hitRing[tba_hitRing.length - 1]; if (h != c && tba_teamOf(b, h) != tba_teamOf(b, c) && tba_bx_pacLevel(h) >= 2) why = true; }
    if (n == "Nirvana") for (f in tba_fighters(b)) if (f != c && tba_teamOf(b, f) == tba_teamOf(b, c) && tba_bx_pacLevel(f) >= 3) why = true;
    if (why) r += ", Pacifist";
  }
  r;
};
tba_mechAdd("Doom Prophecy", {fn: tba_bx_pacifist});
tba_mechAdd("Nirvana", {fn: tba_bx_pacifist});

"tba ok"
