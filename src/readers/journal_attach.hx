// readers/journal_attach.hx - REBUILD STAGE 5: ATTACHMENT. Each state line placed after the event that caused it, found in
// the battle journal (dev\STAGE5_SPEC.md of rebuild/spec56; dev\REBUILD_stage5.md). The dev build and the ride build
// (manifest.txt "ride:", kept whole); never a release. Setting journal_attach (tba_jaSet), running when tba_jaOn.
//
// The owner, 2026-12-10: EVENT FIRST, keyed to the cause. Today a state line (a gain, loss, count) is held by kind-and-unit
// waits (battle.hx tba_evWait and its family, mechanics.hx `reacts`), each guessing which event caused it. Here each state
// record gets an ANCHOR, the journal record of the event that caused it, and its line waits for the anchor's line: never
// for a kind, a unit or a time. (2026-12-11, owner: "We compose against the record.")
//
// STATE RECORDS: fx.add, fx.remove, fx.clear, stack.add, stack.remove, word. EVENT RECORDS: action (the game's battle
// records), skill, skill.finish, turn.start, turn.end, shift, swap, member.add, member.remove. (Stage 6's drawn is not one:
// a number drawn makes no line of its own; the hit it draws is the event.)
//
// THE STEP. One step of one root: the records under one timer's firing (their timer link), or a root's records made with
// no timer between (its root), in one frame: a call cannot outlive the frame it began in.
//
// THE SHARED INVOCATION (rule A). The hooks are entry-only, and each record carries the game's stack at its call, its top
// 24 frames ("Class.method:line", the caller first, frames[i] at the absolute index depth-1-i; the record's own hooked
// function at index depth). Whether two records ran under the same call of a function is inferred, as stage 2's
// tba_jrRestOf infers it: the records of a step are taken in stamp order against the stack as last seen. A record's own
// frame is always a new call (the hook is the call's entry). Below it, a frame is the same call as before while its
// function at that index is the same and its line has not gone back; a frame whose line moved on has a new call above
// it; a frame whose line went back, a new call of its own (a loop's next turn reads the same: for an anchor that is the
// wanted answer). Each frame so gets a call number. A state record's rule A anchor is the event record of its step sharing
// its deepest call of the game's code (not the engine's: tba_jnSkip), an event made inside the state record's own call
// left out (the state caused it). Ties: an event on the state's unit first, then the nearest before it, then the nearest
// after. Two calls of one function at one index with no record between, at the same line, read as one (the risk the dev
// row jn_attach is sampled for); a frame below the 24 cannot be shared, and that record falls to rule B or C.
//
// THE RULES, the first that finds one: A (above); B, the parent chain's nearest turn.start, turn.end, shift, swap,
// skill.finish, member.add, member.remove or skill; C, under a timer, the timer's start record's rule A anchor, else the
// root's first skill record; D, none (a battle's start, a bare root): said at once.
// THE UNIT RULE: the line also comes after the line of every event record on its own unit before it in its step (a block
// before the loss it leaves, the tick before the expiry, the dodge before Acrobatics' clear).
//
// THE UNIT of a record is its unit as the journal's row names it (tba_jnLook's `who`): the same text live and in the
// replay, so the unit rule costs no input.
//
// REPLAY (dev\REPLAY_INPUTS.md). Rule A's input is the 24 frames, about 200 bytes a record: so its answer is written in
// place of its inputs (the scheme's exception), and only when it differs from what rules B, C and D give: the key `aa` on
// the state record (the state record's stamp less the anchor's), and `ac` for rule C taken from the timer's rule A (the
// same difference). B, C's root skill, D and the unit rule are recomputed from jn_rec. The dev build also writes the
// frames (`fn`, function ids, and `ln`, lines, on every record of a step it tracked), so the search itself replays.

tba_jaOn = false;      // the setting journal_attach, and whether the family runs (pump.cpp sets both)
tba_jrSets.push(["journal_attach", function() { tba_jaOn ? 1 : 0; }]);      // (jn_set's keys: this family's own)
tba_jaStateKinds = ["fx.add", "fx.remove", "fx.clear", "stack.add", "stack.remove", "word"];
// (a number drawn, stage 6's "drawn", is not an event here: it never makes a line of its own; the hit it draws is the event)
tba_jaEventKinds = ["action", "skill", "skill.finish", "turn.start", "turn.end", "shift", "swap", "member.add", "member.remove"];
tba_jaParentKinds = ["turn.start", "turn.end", "shift", "swap", "skill.finish", "member.add", "member.remove", "skill"];
// each journal kind's hooked function (hooks.cpp jn_targets): the record's own frame, at index r.depth
tba_jaHookKinds = ["fx.add", "fx.remove", "turn.start", "swap", "fx.clear", "turn.end", "skill", "skill.finish", "shift", "member.add", "member.remove", "action", "timer", "fire", "invalidate", "stack.add", "stack.remove", "word", "resist.add", "resist.remove", "drawn", "teams", "death.call"];
tba_jaHookFns = ["timegame.BattleEffects.add", "timegame.BattleEffects.remove", "timegame.Character.handleTurnStart", "timegame.Party.swapMembers", "timegame.BattleEffects.clearEffects", "timegame.Character.handleTurnEnd", "timegame.BattleAI.handleSkill", "timegame.Character.handleSkillFinish", "timegame.BattleAI.handleShift", "timegame.Party.addMember", "timegame.Party.removeMember", "BattleState.addAction", "flixel.util.FlxTimer.start", "flixel.util.FlxTimer.onLoopFinished", "timegame.Damage.invalidate", "timegame.BattleEffects.addIcon", "timegame.BattleEffects.removeIcon", "timegame.ui.RisingText.new", "timegame.BattleEffects.addResist", "timegame.BattleEffects.removeResist", "timegame.Damage.createBattleDamage", "BattleState.createTeams", "timegame.Character.handleDeath"];
// the two kinds the search names in its own code: a timer (its rule A, the step's timer) and a skill (the root's first skill)
tba_jaTimerK = "timer"; tba_jaSkillK = "skill";
// (perf stage 6) the tables above as the dll and the offline library are handed them, in this order (src\jattach.h tables())
tba_jaTables = [tba_jaStateKinds, tba_jaEventKinds, tba_jaParentKinds, tba_jaHookKinds, tba_jaHookFns, [tba_jaTimerK], [tba_jaSkillK]];
tba_jaSeq = 0;      // call numbers, per battle
// the battle's counts: anchors by kind and rule (kk, kv), rule A none in a step with an event, steps tracked and their
// records; the lines: waited on an anchor's line, said at once, taken as before (no record found), let go at the use end (the
// next skill record, a hero's turn line, the battle's end) with an anchor's line still unsaid; said after a downing's line
// (down); cycles; the frames waited by kind (dk, dn: lines, df: frames)
tba_jaFresh = function() { var n = {kk: [], kv: [], below: 0, steps: 0, tracked: 0, big: 0}; n; };
tba_jaN = tba_jaFresh();
tba_jaRowBuf = [];   // this frame's jn_attach rows, written after its jn_rec and jn_in rows (tba_jaRows)
// == perf stage 6 == (2026-12-16; dev\PLAN_stage6.md, sections 4 to 6) ATTACHMENT'S SOLVER IN THE DLL. The search below
// (parse and track, rule A, rules B, C and D, the timers' rule A, the root's first skill) is also made in the dll from the
// record store (src\jattach.cpp, the source the offline library builds too), with the tables above (tba_jaTables), which
// the dll is handed each time these readers load. Asked with a hand-off's records (tba_jaAsk), it answers one list in the search's
// own order, which tba_jaApply applies (tba_jaEach reads it): the counts; each tracked step's records' frames as inputs
// (the dev build); each state record's rule, anchor, rule A's frame, unit rule and answer key, through the same tail as
// here (tba_jaTail). The row text, the inputs' ids and the counts' keys stay here. tba_jaNat (pump.cpp sets it with
// tba_jaSolveN, on by default; TBA_NATIVE set and not naming attach turns it off) asks the dll first; a null answer (the
// store does not hold the records list, or a fault, which counts toward the journal's pause) runs the search below, the
// way back, except with timers kept out of the list (step 5b's boundary), where it is a missed answer (tba_jaMissed). The
// dev build's check of one against the other is a dev file's (journal_jacheck.hx)
tba_jaNat = false; tba_jaSolveN = null;

tba_jaIsState = function(r) { tba_jaStateKinds.indexOf(r.kind) >= 0; };
tba_jaIsEvent = function(r) { tba_jaEventKinds.indexOf(r.kind) >= 0; };
tba_jaHookFn = function(k) { var i = tba_jaHookKinds.indexOf(k); i < 0 ? "" : tba_jaHookFns[i]; };
// the step a record lies in: its timer firing, else its root; and its frame
tba_jaStep = function(r) { (r.tlink != 0 ? "t" + r.tlink : "r" + r.root) + "f" + r.frame; };
tba_jaUnit = function(r) { r.who == null || r.who == "" ? null : r.who; };
tba_jaDev = function() { tba_jnDev; };

// the record's frames by absolute index: jaLo (the lowest index it covers), jaFn and jaLn (function and line from jaLo up to
// its own frame at depth, whose line is not known: -1). No stack (flags 2): it covers its own frame only.
tba_jaParse = function(r) {
  var n = r.frames == null || (r.flags & 2) != 0 ? 0 : r.frames.length; var fs = []; var ls = [];
  if (n > r.depth) n = r.depth;
  var k = n - 1;
  while (k >= 0) { var p = Std.string(r.frames[k]).split(":"); fs.push(p[0]); var l = p.length > 1 ? Std.parseInt(p[1]) : null; ls.push(l == null ? -1 : l); k--; }
  fs.push(tba_jaHookFn(r.kind)); ls.push(-1);
  r.jaLo = r.depth - n; r.jaFn = fs; r.jaLn = ls; r.jaId = null;
  0;
};
// the stack as last seen in a step: function, line and call number at each index, and how many indices stand
tba_jaStack = function() { var s = {f: [], l: [], id: [], top: 0}; s; };
// record r against the step's stack: its call numbers (jaId, from jaLo up), and the stack moved on to r's
tba_jaTrack = function(st, r) {
  var lo = r.jaLo; var top = r.depth; var dv = top; var i = lo;
  while (st.f.length <= top) { st.f.push(null); st.l.push(-1); st.id.push(0); }
  while (i < top && dv == top) {
    var fn = r.jaFn[i - lo]; var ln = r.jaLn[i - lo];
    if (i >= st.top) dv = i;
    else if (st.f[i] != null) {      // (an index never seen in this step is taken as it is, below)
      if (st.f[i] != fn) dv = i;
      else if (ln >= 0 && st.l[i] >= 0 && ln < st.l[i]) dv = i;      // the line went back: a new call (or a loop's next turn)
      else if (ln >= 0 && st.l[i] >= 0 && ln != st.l[i]) dv = i + 1;      // the line moved on: what it calls is new
    }
    i++;
  }
  var ids = []; i = lo;
  while (i <= top) {
    var fn2 = r.jaFn[i - lo]; var ln2 = r.jaLn[i - lo];
    if (i >= dv || st.f[i] == null) { tba_jaSeq++; st.id[i] = tba_jaSeq; st.f[i] = fn2; st.l[i] = ln2; }
    else if (ln2 >= 0) st.l[i] = ln2;
    ids.push(st.id[i]); i++;
  }
  st.top = top + 1; r.jaId = ids;
  0;
};
// == perf == (2026-12-12; dev\REBUILD_perf_2026-12-12.md) PARSE AND TRACK, IN ONE PASS. The two functions above were most of a
// phase change's hand-off in the interpreter, some 2,000 nodes a record over up to 25 frames: a split of each frame, then two
// passes over the stack (dev\perf\handoff_probe.py). tba_pfStep gives a tracked record the same jaLo, jaFn, jaLn and jaId
// in one pass from its lowest index up, with the same numbers in the same order:
// - at each index, while the record still stands in the calls the stack holds: an index never seen takes a new number; the
//   same function keeps its call (its line taken when known), unless the line went back (a new call from there) or moved
//   on (this call kept, new ones above it); another function, a new call from there. From where it leaves, and at an index
//   at or above the stack's top as last seen (st.top), every frame takes a new number. As tba_jaTrack decides;
// - the stack also keeps each index's frame text (st.raw) and its line as parsed (st.rl), set wherever the record sets the
//   index, so the text and its parts always belong to what st.f and st.l hold there. A frame whose text is the one kept at
//   its index, below the top, is the call the stack holds, with no line to compare (the kept line is its own): its
//   function, line and number are read, nothing split, nothing compared. Any other frame is split and decided as above.
// The record's own frame, at its depth, is its hooked function with no line, always a new call (no text kept).
tba_pfStep = function(st, r) {
  var n = r.frames == null || (r.flags & 2) != 0 ? 0 : r.frames.length;
  if (n > r.depth) n = r.depth;
  var top = r.depth; var lo = top - n; var Fr = r.frames;
  while (st.f.length <= top) { st.f.push(null); st.l.push(-1); st.id.push(0); }
  if (st.raw == null) { st.raw = []; st.rl = []; }
  while (st.raw.length <= top) { st.raw.push(null); st.rl.push(-1); }
  var F = st.f; var L = st.l; var I = st.id; var SR = st.raw; var SN = st.rl; var seq = tba_jaSeq;
  var lim = top < st.top ? top : st.top; var go = true; var fs = []; var ls = []; var ids = []; var i = lo; var k = n - 1;
  while (i < top) {
    var raw = Fr[k];
    if (go && i < lim && raw != null && raw == SR[i]) { fs.push(F[i]); ls.push(SN[i]); ids.push(I[i]); }      // (the call the stack holds)
    else {
      var rs = Std.string(raw); var rc = rs.indexOf(":"); var fn = rc < 0 ? rs : rs.substr(0, rc); var l = rc < 0 ? null : Std.parseInt(rs.substr(rc + 1)); var ln = l == null ? -1 : l;      // (== perf stage 1 ==, 2026-12-14: the split's answer, its function before the first ":" and the line read from after it, with two strings made in place of a list and its pieces)
      var keep = false;
      if (go && i < lim) {
        var sf = F[i];
        if (sf == null) keep = false;
        else if (sf != fn) go = false;
        else { var sl = L[i]; if (ln >= 0 && sl >= 0 && ln != sl) { go = false; keep = ln > sl; } else keep = true; }
      }
      if (keep) { if (ln >= 0) L[i] = ln; }
      else { seq++; I[i] = seq; F[i] = fn; L[i] = ln; }
      SR[i] = raw; SN[i] = ln;
      fs.push(fn); ls.push(ln); ids.push(I[i]);
    }
    i++; k--;
  }
  var hf = tba_jaHookFn(r.kind); seq++; I[top] = seq; F[top] = hf; L[top] = -1; SR[top] = null; SN[top] = -1;
  fs.push(hf); ls.push(-1); ids.push(seq);
  tba_jaSeq = seq; st.top = top + 1; r.jaLo = lo; r.jaFn = fs; r.jaLn = ls; r.jaId = ids;
  0;
};
// whether record e was made inside record t's own call (t's hooked function's frame stands under it)
tba_jaInside = function(e, t) { e.depth > t.depth && e.jaLo <= t.depth && t.jaId != null && e.jaId != null && e.jaId[t.depth - e.jaLo] == t.jaId[t.depth - t.jaLo]; };
// the state record in whose call record e was made (its nearest state ancestor in the tree, a few levels up), or null
tba_jaStateAbove = function(e) {
  var p = e.parent == 0 ? null : tba_jnFind(e.parent); var hit = null; var n = 0;
  while (p != null && hit == null && n < 8) { if (tba_jaIsState(p)) hit = p; else p = p.parent == 0 ? null : tba_jnFind(p.parent); n++; }
  hit;
};
// whether record t was made inside record x's call (x among t's ancestors, a few levels up)
tba_jaUnderRec = function(t, x) {
  var p = t.parent == 0 ? null : tba_jnFind(t.parent); var r = false; var n = 0;
  while (p != null && !r && n < 8) { if (p == x) r = true; else p = p.parent == 0 ? null : tba_jnFind(p.parent); n++; }
  r;
};
// whether event e may anchor t: not made inside t's own call, nor inside another state record's call that t is not inside
// (a heal Undeterred makes inside one unit's Taunt add is that add's, not a cause of the other target's Taunt)
tba_jaMay = function(e, t) { e != t && !tba_jaInside(e, t) && (e.jaSa == null || e.jaSa == t || tba_jaUnderRec(t, e.jaSa)); };
// of the events es, the one rule A takes for t: on t's unit first, then the nearest before t, then the nearest after
tba_jaPick = function(t, es) {
  var u = tba_jaUnit(t); var best = null; var pass = 0;
  while (pass < 2 && best == null) {
    var bef = null; var aft = null;
    for (e in es) if (pass == 1 || (u != null && tba_jaUnit(e) == u)) {
      if (e.stamp < t.stamp) { if (bef == null || e.stamp > bef.stamp) bef = e; }
      else if (aft == null || e.stamp < aft.stamp) aft = e;
    }
    best = bef != null ? bef : aft; pass++;
  }
  best;
};
// rule A for t among a step's events (byId: the events under each call number, from base): sets t.jaA (the anchor's
// stamp, 0 none), t.jaAf (the shared frame's function) and t.jaAi (its index)
tba_jaRuleA = function(t, byId, base) {
  t.jaA = 0; t.jaAf = ""; t.jaAi = -1;
  if (t.jaId != null) {
    var i = t.depth - 1; var got = null;
    while (i >= t.jaLo && got == null) {
      var fn = t.jaFn[i - t.jaLo];
      if (!tba_jnHas(fn, tba_jnSkip)) {
        var k = t.jaId[i - t.jaLo] - base; var es = k >= 0 && k < byId.length ? byId[k] : null;
        if (es != null) {
          var cs = []; for (e in es) if (tba_jaMay(e, t)) cs.push(e);
          if (cs.length > 0) { got = tba_jaPick(t, cs); t.jaAf = fn; t.jaAi = i; }
        }
      }
      i--;
    }
    if (got != null) t.jaA = got.stamp;
  }
  0;
};
// a step's records (s, in stamp order): tracked when it holds an event, and rule A found for its state records (tm null)
// or for its timer record tm alone (rule C, tba_jaTimerA). The dev build writes the frames of a step it tracked.
tba_jaSolve = function(s, tm) {
  var ev = 0; for (r in s) if (tba_jaIsEvent(r)) ev++;
  if (ev > 0) {
    var st = tba_jaStack(); var base = tba_jaSeq + 1;
    var pfL = tba_pfOn ? tba_pfLast(s, tm) : s.length - 1; var pfI = 0;      // == perf == (tba_pfLast, below)
    var pfW = tm == null && tba_jaDev() && s.length <= 300;      // == perf == (round 3: the step's tail parsed only when its frames are written, below: the dev build's alone)
    for (r in s) { if (pfI <= pfL && tba_pfOn) tba_pfStep(st, r); else { if (pfI <= pfL || pfW) tba_jaParse(r); if (pfI <= pfL) tba_jaTrack(st, r); } pfI++; }      // (== perf ==: pfI, pfL, tba_pfStep, pfW)
    var byId = []; var n = tba_jaSeq - base + 1; while (byId.length < n) byId.push(null);
    for (e in s) if (tba_jaIsEvent(e)) { e.jaSa = tba_jaStateAbove(e); var j = 0; while (j < e.jaId.length) { var k = e.jaId[j] - base; if (byId[k] == null) byId[k] = [e]; else byId[k].push(e); j++; } }
    for (t in s) if (tm == null ? tba_jaIsState(t) : t == tm || (tba_pfStepT && t.kind == tba_jaTimerK && t.jaA == null)) { tba_jaRuleA(t, byId, base); if (tm == null && t.jaA == 0) tba_jaN.below++; }      // (== perf ==: tba_pfStepT, at tba_jaTimerA)
    if (tm == null) { tba_jaN.steps++; tba_jaN.tracked += s.length; if (tba_jaDev()) { if (s.length <= 300) tba_jaFrames(s); else tba_jaN.big++; } }
    for (r2 in s) { r2.jaId = null; r2.jaFn = null; r2.jaLn = null; r2.jaSa = null; }
  }
  0;
};
// (the dev build) the frames of a tracked step's records as inputs: fn, the function ids from the lowest index the record
// covers up to its caller, ln their lines (its own frame is its kind's hooked function). A step of more than 300 records (a
// boss's phase change: some 2,000 picture records) is left out, and counted (big)
tba_jaFrames = function(s) {
  for (r in s) {
    var fs = []; var ls = []; var i = 0; while (i < r.jaFn.length - 1) { fs.push(tba_jrFid(r.jaFn[i])); ls.push(r.jaLn[i]); i++; }
    if (fs.length > 0) { tba_jrIn(r, "fn", fs.join(",")); tba_jrIn(r, "ln", ls.join(",")); }
  }
  0;
};
// == perf == (2026-12-12) the same inputs, each function's id read here from the battle's list (tba_jrFid's own lookup, as
// journal.hx's tba_jrFidOf gives it: these names carry no line, so tba_jrFid's tba_jnFn would leave them as they are); a
// function not in the list yet goes through tba_jrFid, which adds it and writes its card. The lines are the record's own,
// less its own frame's, joined as they stand. (Until part 0 of the shared game reads, 2026-12-21, the lookup was written
// out here on the battle's table: two calls a frame fewer than now, some 2,400 frames a phase change; the table's lists
// are read only in journal.hx's THE IDS AND THE PICTURE NAMES from then). (Part A1's architecture review, 2026-12-22) the
// ids in one call a record, journal.hx tba_jrFids, as tba_jaApFrames asks them: its readers' copy is the loop this was
// (each name's id as the list holds it, else tba_jrFid's), so attachment's two frame writers share one ids call, and a
// checked run, which applies the readers' search and never the dll's answer, compares the dll's fids here
// (journal_rdcheck.hx tba_jrdkWFids)
tba_pfFrames0 = tba_jaFrames;
tba_jaFrames = function(s) {
  if (!tba_pfOn) tba_pfFrames0(s);
  else for (r in s) {
    var n = r.jaFn.length - 1; var F = r.jaFn;
    if (n > 0) { tba_jrIn(r, "fn", tba_jrFids(F.slice(0, n))); tba_jrIn(r, "ln", r.jaLn.slice(0, n).join(",")); }      // (the same lines, joined from a copy)
  }
  0;
};
// a timer start record's rule A anchor (rule C), found once from its frame's records, or 0
tba_jaTimerA = function(tm) {
  if (tm.jaA == null) {
    var R = tba_jnRecs; var lo = 0; var hi = R.length - 1;
    while (lo < hi) { var mid = Std.int((lo + hi) / 2); if (R[mid].stamp < tm.stamp) lo = mid + 1; else hi = mid; }
    var j = lo; var m = 0; while (j > 0 && R[j - 1].frame == tm.frame && m < 4000) { j--; m++; }
    var mb = m;      // == perf == (the walk back's count: below)
    var s = []; var sk = tba_jaStep(tm); m = 0;
    while (j < R.length && R[j].frame == tm.frame && m < 4000) { if (tba_jaStep(R[j]) == sk) s.push(R[j]); j++; m++; }
    tba_pfStepT = tba_pfOn && mb < 4000 && m < 4000 && j < R.length;      // == perf ==
    tm.jaA = 0; tba_jaSolve(s, tm);
    tba_pfStepT = false;      // == perf ==
  }
  tm.jaA;
};
// == perf == (2026-12-12; dev\REBUILD_perf_2026-12-12.md) ONE STEP, ITS TIMERS AT ONCE. A phase change starts some 40 timers in
// one step, and each state record under one of them later asked rule C for its timer, so the step was tracked again for
// each timer: a hand-off of 8 records tracked a step of 100 (dev\perf\handoff_probe.py, frame 3126 of the launch check).
// When the step's frame is whole and closed (fewer than 4,000 records, and a record of a later frame already in the list:
// every walk above, from any of its records, then finds the same step), the one tracking answers rule A for every timer of
// the step not yet answered (tba_pfStepT, read in tba_jaSolve). Each timer's answer is its own, as when asked alone: rule A
// reads only the step's records, their call numbers and their parents.
tba_pfStepT = false;
// == perf == THE STEP'S TAIL, NOT TRACKED. A record's call numbers come from the records before it in its step, never after;
// only the events' numbers and those of the records rule A answers are read. So the records after the last of those are
// parsed (the dev build writes their frames) but not tracked: the same numbers for every record read. The place in s of
// the last event, or the last record tba_jaSolve answers (a state record; tm; tba_pfStepT's timers), or -1
// == perf == (round 3) AND NOT PARSED, OUTSIDE THE DEV BUILD. The tail's parse is read only by tba_jaFrames, the dev build's
// inputs (jn_in fn, ln), written for a step tba_jaSolve tracked for its state records (tm null) of at most 300 records. The
// ride build (no journal_dev.hx: tba_jnDev false), a timer's step (rule C) and a larger step never write them, so their
// tails are not parsed (pfW false); the dev build's written steps are, as before.
tba_pfLast = function(s, tm) {
  var i = 0; var at = -1;
  for (r in s) { if (tba_jaIsEvent(r) || (tm == null ? tba_jaIsState(r) : r == tm || (tba_pfStepT && r.kind == tba_jaTimerK && r.jaA == null))) at = i; i++; }
  at;
};
// a frame's records (the hand-off, tba_jaHand): the steps holding a state record, each solved, then each state record's
// anchor and unit rule
tba_jaBatch = function(recs) {
  var keys = []; var steps = [];
  for (r in recs) if (tba_jaIsState(r)) { var sk = tba_jaStep(r); if (keys.indexOf(sk) < 0) { keys.push(sk); steps.push([]); } }
  if (keys.length > 0) {
    for (r2 in recs) { var at = keys.indexOf(tba_jaStep(r2)); if (at >= 0) steps[at].push(r2); }
    for (s in steps) { tba_jaSolve(s, null); var evs = []; for (e in s) if (tba_jaIsEvent(e)) evs.push(e); for (t in s) if (tba_jaIsState(t)) tba_jaAnchor(t, evs); }
  }
  keys.length > 0;      // (== perf stage 6 ==: whether any record was given an anchor, for tba_jaHand)
};
// == perf stage 6 == (ATTACHMENT'S SOLVER IN THE DLL, above) the dll asked first; the search above when it gives no answer.
// Answers whether any record was given an anchor
tba_jaBatch0 = tba_jaBatch;
tba_jaBatch = function(recs) { var x = tba_jaNat ? tba_jaAsk(recs) : null; x != null ? tba_jaApply(recs, x) : (tba_jtOut == true ? tba_jaMissed(recs) : tba_jaBatch0(recs)); };
// == perf stage 6 == (step 5b's step 5) THE BOUNDARY WITH NO WAY BACK (journal_strikes.hx tba_jsMissed): with timers kept out of
// the store's list (journal.hx tba_jtOut), the search above, which walks the list, would leave out their steps, so a hand-off
// the dll does not answer is a missed answer, a jn_store row (journal.hx tba_jtMissAs, its words naming the family's answer),
// nothing anchored: its lines are taken as before (tba_jaOld). The family off counts as no answer (the 5b5 review's finding
// 1: it was the search over a list with no timers, which moved anchors unflagged); in the game a family that comes up off at a
// lookup with the boundary on turns the journal off for the session first (pump.cpp nat_lookup, THE BOUNDARY NEEDS ITS
// FAMILIES), so this is the miss of a family on
tba_jaMissed = function(recs) { tba_jtMissAs("attachment's answer for a hand-off of " + recs.length + " records not given by the dll (the family faulting or declining it, or a list or record the store does not hold); nothing anchored, timers being kept out of the readers' list (their own search has no way back)"); false; };
// the dll's answer for a hand-off's records, or null (no answer: the search above runs). (perf stage 6, step 1, the merge
// reviews of 2026-12-21: tba_pfOn no longer holds the dll back, as journal.hx's asks of the store no longer do)
tba_jaAsk = function(recs) {
  tba_jaSolveN != null && tba_jtOn ? tba_jaSolveN(recs, tba_jnRecs, tba_jaDev(), tba_jaReplay ? tba_jaIns(recs, "aa") : null, tba_jaReplay ? tba_jaIns(recs, "ac") : null) : null;
};
// the replay's answers by record (tba_jaReplay): each record's input k as a number, or null
tba_jaIns = function(recs, k) { var a = []; for (r in recs) { var v = tba_jaIn(r, k); a.push(v == null ? null : Std.parseInt(v)); } a; };
// the dll's answer read in order: [below, steps, tracked, big], then items: 0, k (the record's stamp: perf stage 6, step 5b; its place in recs before), n, n function
// names, their lines joined (tba_jaFrames' inputs); or 1, k, the rule, the anchor's stamp, rule A's function, its index,
// u, u stamps (the unit rule), the answer's key (tba_jaTail). ct(c, below, steps, tracked, big) is called for the counts,
// then fr(c, r, k, names, lines) and an(c, r, k, rule, at, fn, ix, un, key) for each item, c handed on; an empty answer
// (nothing to do) calls none of them. Answers how many anchors
tba_jaEach = function(recs, x, c, ct, fr, an) {
  var i = 4; var na = 0;
  if (x.length > 0) ct(c, x[0], x[1], x[2], x[3]);
  while (i < x.length) {
    var k = tba_jaPlace(recs, x[i + 1]); var r = k >= 0 ? recs[k] : {stamp: x[i + 1]};      // (perf stage 6, step 5b: each item by its record's stamp; a record kept out of the list, THE BOUNDARY in journal.hx, has frames items only, written by its stamp)
    if (x[i] == 0) { var m = x[i + 2]; fr(c, r, k, x.slice(i + 3, i + 3 + m), x[i + 3 + m]); i = i + 4 + m; }
    else { var u = x[i + 6]; an(c, r, k, x[i + 2], x[i + 3], x[i + 4], x[i + 5], x.slice(i + 7, i + 7 + u), x[i + 7 + u]); na++; i = i + 8 + u; }
  }
  na;
};
// (perf stage 6, step 5b) a hand-off's record's place among recs by its stamp (they are in stamp order), -1 none
tba_jaPlace = function(recs, st) { var lo = 0; var hi = recs.length; while (lo < hi) { var mid = Std.int((lo + hi) / 2); if (recs[mid].stamp < st) lo = mid + 1; else hi = mid; } lo < recs.length && recs[lo].stamp == st ? lo : -1; };
// the answer applied: the counts, then each item as the search above makes it (tba_jaFrames' inputs, tba_jaTail). Answers
// whether any record was given an anchor
tba_jaApply = function(recs, x) { x.length > 0 && tba_jaEach(recs, x, null, tba_jaApCounts, tba_jaApFrames, tba_jaApAnchor) > 0; };
tba_jaApCounts = function(t, below, steps, tracked, big) {
  var n = tba_jaN; n.below = n.below + below; n.steps = n.steps + steps; n.tracked = n.tracked + tracked; n.big = n.big + big;
  0;
};
// (the shared game reads, part A1, 2026-12-21) the frames' ids in one call a record (journal.hx tba_jrFids: the dll's with
// the reads family on), where it asked each name's twice
tba_jaApFrames = function(t, r, k, fs, ln) {
  tba_jrIn(r, "fn", tba_jrFids(fs)); tba_jrIn(r, "ln", ln);
  0;
};
tba_jaApAnchor = function(t, r, k, rule, at, fn, ix, un, key) { tba_jaTail(r, rule, at, fn, ix, un, key); };
// the nearest record of a parent kind on r's parent chain (rule B), or null
tba_jaRuleB = function(r) {
  var x = r.parent != 0 ? tba_jnFind(r.parent) : null; var got = null; var n = 0;
  while (x != null && got == null && n < 4096) { if (tba_jaParentKinds.indexOf(x.kind) >= 0) got = x; else x = x.parent != 0 ? tba_jnFind(x.parent) : null; n++; }
  got;
};
// the first skill record under root rt, or null (rule C's last resort: an enemy's bare timer root)
tba_jaRootSkill = function(rt) {
  var got = null; var R = tba_jnRecs;
  var lo = 0; var hi = R.length - 1; while (lo < hi) { var mid = Std.int((lo + hi) / 2); if (R[mid].stamp < rt) lo = mid + 1; else hi = mid; }
  var i = lo; var top = lo < R.length ? tba_jnHi(R[lo].stamp, 2000) : -1;      // (perf stage 6, step 5b's step 1: the 2,000 from the root by the store's places, STORE PLACES AS THE READERS' MEASURE, journal.hx)
  while (i < R.length && R[i].stamp <= top && got == null) { var x = R[i]; if (x.kind == tba_jaSkillK && x.root == rt) got = x; i++; }
  got;
};
// == perf == THE ROOT'S FIRST SKILL, ASKED ONCE. Rule C's last resort read up to 2,000 records from the root for every
// state record under a timer (frame 3068: 23 asks, 110,000 nodes). The root's record keeps what the walk found (the
// record) or how far it read with none, and the next ask reads on from there, never past the 2,000: the same answer, as
// the list only grows at its end and a record's kind and root are set in its own hand-off
tba_pfRootSkill0 = tba_jaRootSkill;
tba_jaRootSkill = function(rt) {
  var rr = tba_pfOn ? tba_jnFind(rt) : null; var R = tba_jnRecs;
  if (rr != null && (rr.pfSkLo == null || R[rr.pfSkLo] != rr)) { rr.pfSkLo = R.indexOf(rr); rr.pfSkAt = rr.pfSkLo; rr.pfSk = null; }
  if (rr != null && rr.pfSkLo >= 0) {
    var i = rr.pfSkAt; var top = rr.pfSk == null && i < R.length ? tba_jnHi(rt, 2000) : -1;      // (perf stage 6, step 5b's step 1: as above)
    while (rr.pfSk == null && i < R.length && R[i].stamp <= top) { var x = R[i]; if (x.kind == tba_jaSkillK && x.root == rt) rr.pfSk = x; i++; }
    rr.pfSkAt = i;
  }
  rr == null || rr.pfSkLo < 0 ? tba_pfRootSkill0(rt) : rr.pfSk;
};
// what rules B, C (its root skill) and D give t, as [rule, the anchor's stamp]: what the replay recomputes
tba_jaRest = function(t) {
  var b = tba_jaRuleB(t); var g = ["D", 0];
  if (b != null) g = ["B", b.stamp];
  else if (t.tlink != 0) { var rs = tba_jaRootSkill(t.root); if (rs != null && rs.stamp < t.stamp) g = ["C", rs.stamp]; }
  g;
};
// state record t's anchor (t.ja: {rule, at: the anchor's stamp or 0, fn, ix, un: the unit rule's stamps}), over its step's
// event records evs
tba_jaAnchor = function(t, evs) {
  var g = tba_jaRest(t); var rule = g[0]; var at = g[1]; var key = "";
  // (the replay, tba_jaReplay: a record whose frames are not in the rows takes rule A's and rule C's answers from its inputs)
  var ra = tba_jaReplay && (t.jaA == null || t.jaA == 0) ? tba_jaIn(t, "aa") : null; var rc = tba_jaReplay ? tba_jaIn(t, "ac") : null;
  if (ra != null) t.jaA = t.stamp - Std.parseInt(ra);
  if (t.jaA != null && t.jaA != 0) { if (t.jaA != at) key = "aa"; rule = "A"; at = t.jaA; }
  else if (rule != "B" && t.tlink != 0) {
    var tm = tba_jnFind(t.tlink); var ta = rc != null ? t.stamp - Std.parseInt(rc) : (tm == null ? 0 : tba_jaTimerA(tm));
    if (ta != 0) { if (ta != at) key = "ac"; rule = "C"; at = ta; }
  }
  var un = []; var u = tba_jaUnit(t);
  if (u != null) for (e in evs) if (e.stamp < t.stamp && e.stamp != at && tba_jaUnit(e) == u) un.push(e.stamp);
  tba_jaTail(t, rule, at, t.jaAf == null ? "" : t.jaAf, t.jaAi == null ? -1 : t.jaAi, un, key);      // (== perf stage 6 ==: the tail the dll's answer takes too)
};
// the anchor set: t.ja, the answer's input, the count, the dev build's row
tba_jaTail = function(t, rule, at, fn, ix, un, key) {
  t.ja = {rule: rule, at: at, fn: fn, ix: ix, un: un};
  if (key != "") tba_jaAnswer(t, key, t.stamp - at);
  tba_jnCnt(tba_jaN.kk, tba_jaN.kv, t.kind + " " + rule);
  if (tba_jnDev) tba_jaRowBuf.push(["jn_attach", tba_jaText(t)]);
  0;
};
tba_jaAnswer = function(t, k, v) { tba_jrIn(t, k, v); 0; };
tba_jaIn = function(t, k) { tba_jrGet(t, k); };
tba_jaReplay = false;      // (dev\replay\attach_replay.py sets it)
tba_jaText = function(t) {
  var a = t.ja; var ar = a.at == 0 ? null : tba_jnFind(a.at);
  tba_jnShort(t) + " | anchor " + (ar == null ? "none" : tba_jnShort(ar)) + " | rule " + a.rule + (a.rule == "A" ? ", " + a.fn + " at " + a.ix : "")
    + (a.un.length > 0 ? " | unit rule " + a.un.join(",") : "");
};

// ---- THE HAND-OFF (journal.hx tba_jnNotes: after the families' captures, before the jn_rec rows; tba_jaRows after the
// jn_in rows). Run while the family is on, and in the dev build for its rows.
tba_jaHand = function(kept) {
  if (tba_jaOn || tba_jaDev()) {
    tba_jaBatch(kept);
    tba_jrCardFlush();
  }
  0;
};
tba_jaRows = function() { for (x in tba_jaRowBuf) tba_jnRows.push(x); tba_jaRowBuf = []; 0; };
// the battle's counts (journal.hx tba_jnBattle, after the health row)
tba_jaHealth = function() {
  var n = tba_jaN;
  if (tba_jnDev) tba_jnRows.push(["jn_attach", "battle " + tba_jnBN + ": anchors " + tba_jnPairs(n.kk, n.kv) + "; rule A none in a step with an event " + n.below + "; steps tracked " + n.steps + " (" + n.tracked + " records; frames not written for " + n.big + " of over 300)"]);
  tba_jaN = tba_jaFresh(); tba_jaSeq = 0;
  0;
};

"tba ok"
