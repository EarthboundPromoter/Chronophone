// readers/bespoke/husk_mind.hx - the Husk Mind's Mind Barrier (class HuskMindShield, display name "Mind Barrier"), for
// B162 and S55.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// Q7-7 (live agent; drafts 6 asked it of drafts 5's S55, which held it back). Read by the drafts 6 drafter
// (DRAFTS.md, batch 6, "For the coordinator"): the barrier's drawn number is round(min(absorbPct, 1) x 100) of the
// trait's field absorbPct, which starts at 1.05 and falls as husks are summoned; the "nullify" icon goes at 0 and
// SummonHusks disables the barrier's figure. Seen live (b162_husk_mind, Q7-7's first run): absorbPct 0.95 at the
// first turn, 0.85 after Summon Husks. Said when the drawn number changes, not at first sight: "Husk Mind: Mind
// Barrier 85%." Default wording: the barrier's name and the percent as drawn.
tba_bossWatch("HuskMindShield", function(c, s, b, memo) {
  var r = ""; var a = Reflect.field(s, "absorbPct");
  if (a != null) {
    var p = Math.round(Math.min(a, 1) * 100);
    if (memo.first != true && memo.p != null && p != memo.p && tba_verbosity >= 2) r = tba_name(c) + ": " + tba_mechSay(tba_mechOfSkill(s), Std.string(s.get_name())) + " " + p + "%";
    memo.p = p;
  }
  r;
});

"tba ok"
