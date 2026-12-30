// =====================================================================================================================
// THE EFFECTS FROM THE JOURNAL (2026-12-11, rebuild stage 3a; dev\REBUILD_stage3a.md, the spec rb_spec34 dev\STAGE3_SPEC.md).
// At the hand-off (tba_jrHook) each effect record gets the inputs the composer reads (dev\REPLAY_INPUTS.md, "Stage 3a's
// keys"). What changed, what caused it and how it is said are the composer's (src\jcompose.cpp).
// Setting: journal_effects, tba_jrFx here (pump.cpp sets it: the journal live, the setting on).
// =====================================================================================================================
tba_jrFx = false;      // journal_effects (pump.cpp)
tba_jeEo = []; tba_jeEi = [];      // the effect objects the journal saw put on, and their ids (e and the add's stamp)
tba_jeBn = -1;         // the battle the tables are for (journal.hx tba_jnBN)
tba_jeFresh = function() {
  if (tba_jeBn != tba_jnBN) {
    tba_jeBn = tba_jnBN; tba_jeEo = []; tba_jeEi = []; 
  }
  0;
};

// ---- THE CAPTURE (the hand-off, journal.hx tba_jrHand). Stage 3a's keys (dev\REPLAY_INPUTS.md):
// - on fx.add: `us` the unit whose skill the effect is, when not the list's unit; `ch` 1 for a channel's record (the
//   caster's own record flagged "channeling", BattleEffects.endChanneledEffects L772 and getFlagged L622, and the records
//   of the same name under the same call); stage 2's `u` (the list's unit) and `res` stand;
// - on fx.remove: `e` the effect's id (e and the stamp of the add that put it on; s and a number for one standing before
//   the journal saw it, its card: name, on); `u`;
// - on fx.clear: `u`;
// - on resist.add and resist.remove: `u`, and `n` the unit's Resist count at the frame's end;
// - on skill and skill.finish: `u` the acting unit and `k` the skill (its card: name, class, level, whose, its words);
// - a side's list ("All allies", "All enemies") has no unit: `l` its side, 1 the party, 2 the enemies.
// (the side by team membership, review.hx tba_sideOfList; its words only when no unit's party holds it)
tba_jeSide = function(o) { var sd = tba_sideOfList(o); if (sd == 0) sd = tba_fxWho(o) == "All allies" ? 1 : 2; sd; };
tba_jeCapture = function(r) {
  if (tba_jrFx) {
    var k = r.kind;
    if (k == "fx.add" || k == "fx.remove" || k == "fx.clear" || k == "resist.add" || k == "resist.remove") {
      tba_jeFresh();
      if (k == "resist.add" || k == "resist.remove") { r.unit = r.a == null ? null : Reflect.field(r.a, "character"); r.who = tba_fxWho(r.a); r.name = "Resist"; }
      if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit)); else tba_jrIn(r, "l", tba_jeSide(r.a));
      if (k == "fx.add") {
        tba_jeEo.push(r.b); tba_jeEi.push("e" + r.stamp); if (tba_jeEo.length > 4096) { tba_jeEo.shift(); tba_jeEi.shift(); }
        var us = r.b == null || r.b.skill == null ? null : Reflect.field(r.b.skill, "character");
        if (us != null && us != r.unit) tba_jrIn(r, "us", tba_jrUid(us));
        var chn = r.b != null && Std.string(Reflect.field(r.b, "flag")) == "channeling";
        // (the channel's other records: the same name under the same call, before or after the caster's)
        var i = tba_jnRecs.length - 1; var lo = tba_jnLo(0, 65); var nw = tba_jnNewest();      // (perf stage 6, step 5b's step 1: STORE PLACES AS THE READERS' MEASURE, journal.hx: the 64 records before the newest, the newest left out by its stamp)
        while (i >= 0 && tba_jnRecs[i].stamp >= lo) { var y = tba_jnRecs[i]; if (y.stamp < nw && y.kind == "fx.add" && y.parent == r.parent && y.name == r.name) { if (chn) tba_jrIn(y, "ch", 1); else if (tba_jrGet(y, "ch") == "1") chn = true; } i--; }
        if (chn) tba_jrIn(r, "ch", 1);
      } else if (k == "fx.remove") {
        var id = null; var j = tba_jeEo.length - 1; while (j >= 0 && id == null) { if (tba_jeEo[j] == r.b) id = tba_jeEi[j]; j--; }
        if (id == null) id = "x" + r.stamp;      // (an effect the journal never saw put on and the look never saw standing: not in a list's model)
        tba_jrIn(r, "e", id);
      } else if (k != "fx.clear") { var rn = r.a == null ? null : Reflect.field(r.a, "resists"); tba_jrIn(r, "n", rn == null ? 0 : rn); }
    } else if (k == "skill" || k == "skill.finish") {
      var su = r.unit; var sk = r.b;
      if (su != null) tba_jrIn(r, "u", tba_jrUid(su));
      if (sk != null && tba_cn(sk) != "String") tba_jrIn(r, "k", tba_jrSid(sk, r));
    }
  }
  0;
};
tba_jrHook(tba_jeCapture);
tba_jrSets.push(["journal_effects", function() { tba_jrFx ? 1 : 0; }]);      // (jn_set's keys: this family's own)


"tba ok"
