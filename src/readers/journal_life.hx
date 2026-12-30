// readers/journal_life.hx - THE LIFE AND DEATH FAMILY FROM THE JOURNAL (2026-12-11, rebuild stage 4; dev\STAGE4_SPEC.md,
// dev\REBUILD_stage4.md). The dev build and the ride build (manifest.txt "ride:"), never a release. With the setting
// journal_life 0, or the journal not live (no hooks, paused), nothing here runs and every line of the family takes
// today's path (the lines in battle.hx, review.hx, enemies.hx and sync.hx that hold "tba_jrLife").
//
// The family: who is downed, dies, leaves, revives or joins, and why. Today these come from the game's record list
// (right) and from what is inferred around it: rises with no record held 600 ms, deaths of replaced units found by a
// scan, causes found in the skills of the last 3 to 6 seconds, arrivals and departures found by comparing the unit lists
// at each look. Here each comes from the call that made it, and each cause from the note's place in the journal's tree.
// The words are today's; the order of the lines in the look is today's (the holds and order are stage 5's).
//
// Three parts, on the shared replay scheme (dev\REPLAY_INPUTS.md, "Stage 4's keys" in dev\REBUILD_stage4.md):
// - THE CAPTURE (tba_jlCapture, a tba_jrHook; the only part that reads the game). Each record the composer reads gets its
//   inputs (tba_jrIn), each unit a card (tba_jrCard), each function whose class is a skill or trait on the field a card
//   with that skill's words and holder, and the units' standing and place on the side lists are polled (tba_jrPoll).
// - THE COMPOSER (tba_jlHand, at the hand-off's end; reads only the records, their inputs, the cards, the polls and the
//   settings row, inside hscript_mini's subset). Gives each line its words, cause and fact, and queues it with the stamp
//   of the record it says (jl_line rows). dev\replay\life_replay.py runs it again offline from a recorded run.
// - THE LOOK (tba_jlRec, tba_jlPre, tba_jlDepart, tba_jlRises): today's places in the look take the queued lines, and
//   do today's bookkeeping around them (the units said gone, quiet after their downing, and so on).

tba_jlBN = -1; tba_jlFrame = -1; tba_jlFirst = false; tba_jlTrU = []; tba_jlTrS = []; tba_jlInL = []; tba_jlMk = []; tba_jlSkDone = []; tba_jlResYes = []; tba_jlResNoF = []; tba_jlResNoL = [];
tba_jlQ = []; tba_jlN = null; tba_jlC = null;
tba_jlFresh = function() { var n = {pre: 0, dep: 0, rise: 0, fold: 0, repl: 0, lines: 0}; n; };
tba_jlNewC = function() { var c = {bn: tba_jnBN, ro: null, gone: [], dlast: [], repl: [], sd: [], sdv: [], st: [], stv: [], sts: [], us: [], un: 0}; c; };

// THE WORDS (from the mechanics table, which the owner may rename with a `say` entry): the settings row carries them
// (jn_set, tba_jrSets), so a replay says what the battle said
tba_jlWordKeys = [["jl.with", "joins with", "with", true], ["jl.revas", "revives as", "revives as", true], ["jl.fickle", "Fickle", "Fickle", false], ["jl.drawsoul", "Draw Soul", "Draw Soul", false], ["jl.r3gnx", "R3Gn-X", "R3Gn-X", false]];
tba_jlWordLive = function(w) { w[3] ? tba_mechGet(w[1], "say", w[2]) : tba_mechCause(tba_mech(w[1]), w[1]); };
tba_jlWv = [];      // [key, words] for the battle (the capture sets them; the replay from jn_set)
tba_jlW = function(key) { var r = ""; for (w in tba_jlWv) if (w[0] == key) r = w[1]; if (r == "") for (d in tba_jlWordKeys) if (d[0] == key) r = d[2]; r; };
tba_jrSets.push(["jl.with", function() { tba_jlWordLive(tba_jlWordKeys[0]); }]); tba_jrSets.push(["jl.revas", function() { tba_jlWordLive(tba_jlWordKeys[1]); }]);
tba_jrSets.push(["jl.fickle", function() { tba_jlWordLive(tba_jlWordKeys[2]); }]); tba_jrSets.push(["jl.drawsoul", function() { tba_jlWordLive(tba_jlWordKeys[3]); }]);
tba_jrSets.push(["jl.r3gnx", function() { tba_jlWordLive(tba_jlWordKeys[4]); }]);

// ---- THE CAPTURE (reads the game: the hand-off only) ----
// THE HAND-OFF'S MEMORY (2026-12-11, after the first merge's launch check: the hand-off of the late boss's first phase
// change took 64 ms against 33). The game does not run during one hand-off, so what the capture read of a unit in it
// holds for the rest of it: its id, its card, its standing. A phase change read each newcomer's card up to four times
// (the lists, its member.add, its join record, a record of its first strike), a dying unit's three times (the lists,
// its death call, its death record), their ids more often still, and walked each record's chain to the root through
// notes the other records had walked; each read again wrote nothing.
// Now each is read once a hand-off (dev\REBUILD_stage4.md, "The phase-change hand-off"). Emptied at the hand-off's
// end (tba_jlHand), at each new frame's first record and at each new battle.
tba_jlMo = []; tba_jlMi = []; tba_jlMc = [];      // the units read in this hand-off, their ids, their cards (0 not read, 1 read, 2 read with a join's fields)
tba_jlPs = [];      // the units whose standing this frame's first record has polled
tba_jlRv = []; tba_jlRvU = []; tba_jlRvN = [];      // the notes whose cause frame this frame's first record has looked for: stamp, units in the battle then, steps left
tba_jlFs = []; tba_jlFo = [];      // the records this hand-off looked up by stamp (tba_jlFind)
tba_jlDs = []; tba_jlDv = [];      // the notes whose top frames this hand-off read for a downing (tba_jlDnAt): stamp, whether
tba_jlForget = function() { tba_jlMo = []; tba_jlMi = []; tba_jlMc = []; tba_jlPs = []; tba_jlRv = []; tba_jlRvU = []; tba_jlRvN = []; tba_jlFs = []; tba_jlFo = []; tba_jlDs = []; tba_jlDv = []; 0; };
// a record of this battle by its stamp (journal.hx tba_jnFind), each looked up once a hand-off: the chains of one frame's
// records share their upper notes
tba_jlFind = function(s) { var i = tba_jlFs.indexOf(s); var r = i >= 0 ? tba_jlFo[i] : tba_jnFind(s); if (i < 0 && r != null) { tba_jlFs.push(s); tba_jlFo.push(r); } r; };
// a unit's id: from tba_jrUid while it stands on the side lists (its card's name and side read again); off them, the id it
// had (its card's side stays the one it was last seen on). Once a hand-off
tba_jlUid = function(b, c) {
  var id = null;
  if (c != null) {
    var m = tba_jlMo.indexOf(c);
    if (m >= 0) id = tba_jlMi[m];
    else {
      var u = tba_jrUidOf(c); if (u == null || tba_teamOf(b, c) != 0) id = tba_jrUid(c); else id = u;
      tba_jlMo.push(c); tba_jlMi.push(id); tba_jlMc.push(0);
    }
  }
  id;
};
// a card field that may go back to none: written when it has a value, or had one
tba_jlSet = function(id, k, v) { if (v != "" || tba_jrCardOf(id, k) != null) tba_jrCard(id, k, v); 0; };
tba_jlFlag = function(id, k, on) { if (on) tba_jrCard(id, k, 1); else if (tba_jrCardOf(id, k) != null) tba_jrCard(id, k, 0); 0; };
// a unit's card, read now: summoned, its summoner (and whether their names are the same), its place, and what the
// mechanics table gives from its skills and effects (the answers, dev\REBUILD_stage4.md); at a join, its class and turns left.
// Once a hand-off (the join's fields once more when a join asks after a read without them)
tba_jlCardUp = function(b, c, join) {
  var id = tba_jlUid(b, c); var m = id == null ? -1 : tba_jlMo.indexOf(c);
  if (m >= 0 && tba_jlMc[m] == 0) {
    tba_jlMc[m] = 1;
    tba_jlFlag(id, "smd", c.isSummoned == true);
    var sm = Reflect.field(c, "summoner");
    if (sm != null && sm != c && Reflect.field(sm, "isDummy") != true && Reflect.field(sm, "battleEffects") != null) { tba_jrCard(id, "sum", tba_jlUid(b, sm)); tba_jlFlag(id, "same", Std.string(sm.name) == Std.string(c.name)); }
    var ps = Reflect.field(c, "partyPosition"); if (ps != null) tba_jrCard(id, "pos", ps);
    var dc = ""; var dpc = ""; var gw = ""; var jc = ""; var cr = ""; var fk = false; var r3 = false;
    if (Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (s != null) {
      var se = tba_mechOfSkill(s); var sn = Std.string(s.get_name());
      if (dc == "" && tba_mf(se, "deathCause") == true) dc = tba_mechCause(se, sn);
      if (dpc == "" && tba_mf(se, "departCause") == true) dpc = tba_mechCause(se, sn);
      var gv = tba_mf(se, "goneWord"); if (gw == "" && gv != null) gw = Std.string(gv);
      if (sn == "Fickle") fk = true;
      if (sn == "R3Gn-X") r3 = true;
      var jv = tba_mf(se, "joinCause"); if (jc == "" && jv != null && Std.string(jv) != "false") jc = Std.string(jv) == "true" ? tba_mechCause(se, sn) : Std.string(jv);
      if (cr == "" && tba_cn(s) == "timegame.traits.enemy.Crawl") cr = tba_enCrawlType(c);
    }
    tba_jlSet(id, "dc", dc); tba_jlSet(id, "dpc", dpc); tba_jlSet(id, "gw", gw); tba_jlSet(id, "jc", jc); tba_jlSet(id, "cr", cr);
    tba_jlFlag(id, "fk", fk); tba_jlFlag(id, "r3", r3);
    tba_jlSet(id, "rw", tba_entryOn(c, "replaces", false));
  }
  if (m >= 0 && join && tba_jlMc[m] == 1) {
    tba_jlMc[m] = 2;
    tba_jrCard(id, "cls", tba_cn(c));
    var tl = c.isSummoned == true && tba_teamOf(b, c) == 2 ? tba_summonTurns(c, tba_cn(c).indexOf("Drone") >= 0) : "";
    var tn = tl == "" ? null : Std.parseInt(tl); if (tn != null) tba_jrCard(id, "tl", tn);
  }
  id;
};
// a skill id's card, what the family reads of the mechanics table: alwaysCause (ac), replaceVerb (rv), fells
tba_jlSkCard = function(k, s) {
  if (k != null && tba_jlSkDone.indexOf(k) < 0) {
    tba_jlSkDone.push(k); var me = tba_mechOfSkill(s);
    if (tba_mf(me, "alwaysCause") == true) tba_jrCard(k, "ac", 1);
    var rv = tba_mf(me, "replaceVerb"); if (rv != null) tba_jrCard(k, "rv", rv);
    if (tba_mf(me, "fells") == true) tba_jrCard(k, "fells", 1);
  }
  0;
};
// whether a note's top frames hold one of the functions
tba_jlHas = function(fr, fns) { var r = false; for (f in fr) if (!r && fns.indexOf(tba_jnFn(f)) >= 0) r = true; r; };
tba_jlDownFns = ["timegame.Character.handleDowned", "timegame.Character.handleBleedOut", "timegame.Character.handleDeath"];
// whether note y's top frames hold a downing, a bleed-out or a death; read once a hand-off (the skill notes of one frame
// share the timers above them)
tba_jlDnAt = function(y) { var i = tba_jlDs.indexOf(y.stamp); var v = i >= 0 ? tba_jlDv[i] : tba_jlHas(y.frames, tba_jlDownFns); if (i < 0) { tba_jlDs.push(y.stamp); tba_jlDv.push(v); } v; };
// the class part of a function's name ("timegame.skills.ICU.onEffectEnd" gives timegame.skills.ICU), and whether a class
// can be a cause (not the battle's or a unit's own machinery)
tba_jlFnCls = function(fn) { var p = fn.split("."); p.slice(0, p.length - 1).join("."); };
tba_jlOkCls = function(cl) { cl != "" && cl != "BattleState" && !StringTools.startsWith(cl, "timegame.Character") && !StringTools.startsWith(cl, "timegame.BattleAI") && !StringTools.startsWith(cl, "flixel."); };
// THE CAUSE FRAME'S SKILL (an answer, on the function's card): the skill or trait whose class the frame's function is
// of, among the skills and effects of every unit seen in the battle: its words as a cause (cz), its holder (czu), said
// "with" the holder (czw, a `fells` entry). Found once a battle, the first time a family record's chain reaches it; one
// not found is looked for again only when the battle has shown a unit not seen before (tba_jlResNoF, tba_jlResNoL: the
// function, the units in the battle when it was looked for)
tba_jlResolveCap = function(b, y) {
  if (y.cause != "" && y.kind != "word" && y.kind != "invalidate") {
    var fn = tba_jnFn(y.cause); var ni = tba_jlResNoF.indexOf(fn);
    var tried = tba_jlResYes.indexOf(fn) >= 0 || (ni >= 0 && tba_jlResNoL[ni] == tba_jrUnitN());
    var cl = tried ? "" : tba_jlFnCls(fn);
    if (!tried && tba_jlOkCls(cl) && !StringTools.endsWith(cl, ".VillainPhases")) {
      var hit = null; var pool = tba_jrUnits(); for (f0 in tba_fighters(b)) if (pool.indexOf(f0) < 0) pool.push(f0);
      for (c in pool) if (hit == null && c != null) {
        if (Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (hit == null && s != null && tba_cn(s) == cl) hit = [s, c];
        if (hit == null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (hit == null && e != null && e.skill != null && tba_cn(e.skill) == cl) { var eh = Reflect.field(e.skill, "character"); hit = [e.skill, eh != null ? eh : c]; }
      }
      if (hit != null) {
        var me = tba_mechOfSkill(hit[0]); var w = tba_mechCause(me, Std.string(hit[0].get_name()));
        if (w != "" && w != "null") { var fid = tba_jrFid(y.cause); tba_jrCard(fid, "cz", w); tba_jrCard(fid, "czu", tba_jlUid(b, hit[1])); if (tba_mf(me, "fells") == true) tba_jrCard(fid, "czw", 1); tba_jlResYes.push(fn); hit = null; }
      }
      if (hit != null || tba_jlResYes.indexOf(fn) < 0) { if (ni >= 0) tba_jlResNoL[ni] = tba_jrUnitN(); else { tba_jlResNoF.push(fn); tba_jlResNoL.push(tba_jrUnitN()); } }
    }
  }
  0;
};
// the cause frames of a family record's chain, up to its root. The records of one frame share their chain's upper notes:
// a walk stops at a note an earlier walk of this frame looked at, with as many steps left or more and the battle's units
// the same since (every note above it was looked at then, and looking again finds nothing new)
tba_jlResolveUp = function(b, x) {
  var y = tba_jlLooked(x.stamp, 64) ? null : x; var n = 0;
  while (y != null && n < 64) {
    tba_jlResolveCap(b, y);
    var v = tba_jlRv.indexOf(y.stamp);
    if (v >= 0) { tba_jlRvU[v] = tba_jrUnitN(); tba_jlRvN[v] = 64 - n; } else { tba_jlRv.push(y.stamp); tba_jlRvU.push(tba_jrUnitN()); tba_jlRvN.push(64 - n); }
    n++;
    y = y.parent != 0 && n < 64 && !tba_jlLooked(y.parent, 64 - n) ? tba_jlFind(y.parent) : null;
  }
  0;
};
// whether this frame's walks looked at note s with k steps left or more, the battle's units the same since
tba_jlLooked = function(s, k) { var v = tba_jlRv.indexOf(s); v >= 0 && tba_jlRvU[v] == tba_jrUnitN() && tba_jlRvN[v] >= k; };
// a unit's standing, polled (st: u up, d downed, x dead); a unit seen downed or dead is watched at each hand-off after,
// and when it stands again the cause frames of the records that named it since are found (its rise's cause). Once a frame
// (polled again with the same record it wrote nothing and found nothing)
tba_jlPollSt = function(b, c, r) {
  var id = c == null || tba_jlPs.indexOf(c) >= 0 ? null : tba_jlUid(b, c);
  if (id != null) {
    tba_jlPs.push(c);
    var s = c.isDead == true ? "x" : (c.isDowned == true ? "d" : "u");
    tba_jrCardFlush(); tba_jrPoll(id, "st", s);
    var ti = tba_jlTrU.indexOf(c);      // (the units watched, tba_jlTrU, and the record each was last seen down at, tba_jlTrS)
    if (s != "u") { if (ti < 0) { tba_jlTrU.push(c); tba_jlTrS.push(r.stamp); } else tba_jlTrS[ti] = r.stamp; }
    else if (ti >= 0) {
      var i = tba_jlFrom(tba_jlTrS[ti]); var n = 0;
      while (i < tba_jnRecs.length && n < 40) { var x = tba_jnRecs[i]; if (x.unit == c || (x.kind == "death.call" && x.a == c)) { tba_jlResolveCap(b, x); n++; } i++; }
      tba_jlTrU.splice(ti, 1); tba_jlTrS.splice(ti, 1);
    }
  }
  0;
};
// the side lists: each unit on them polled in=1 and its standing; each that left them polled in=0, its standing, and map
// (gone into the battle's map team: Q7-8). The cards read again: a newcomer's (with its class and turns left, after the
// battle's first lists), a leaver's, and at the battle's first lists every unit's
tba_jlLists = function(b, r, first) {
  var now = tba_fighters(b); var mt = Reflect.field(b, "mapTeam");
  for (c in now) if (first || tba_jlInL.indexOf(c) < 0) tba_jlCardUp(b, c, !first);
  for (p in tba_jlInL) if (now.indexOf(p) < 0) tba_jlCardUp(b, p, false);
  tba_jrCardFlush();
  for (c2 in now) { tba_jrPoll(tba_jlUid(b, c2), "in", 1); tba_jlPollSt(b, c2, r); }
  for (p2 in tba_jlInL) if (now.indexOf(p2) < 0) { var pid = tba_jlUid(b, p2); tba_jrPoll(pid, "in", 0); tba_jrPoll(pid, "map", mt != null && mt.indexOf(p2) >= 0 ? 1 : 0); tba_jlPollSt(b, p2, r); }
  tba_jlInL = now;
  0;
};
// a frame's first record: the whole frame's notes are in the tree. The side lists when they changed (and at the battle's
// first hand-off), the standing of each unit a family record names and of each watched unit, the cause frames of each
// family record's chain
tba_jlFrameCap = function(b, r) {
  var i = tba_jlFromEnd(r.stamp); var first = tba_jlFirst; var lists = first; var named = []; var life = [];
  while (i < tba_jnRecs.length) {
    var x = tba_jnRecs[i]; var k = x.kind;
    if (k == "teams" || k == "member.add" || k == "member.remove") { lists = true; life.push(x); }
    else if (k == "death.call") { if (x.a != null && named.indexOf(x.a) < 0) named.push(x.a); life.push(x); }
    else if (k == "action" && x.b != null) { var t = Std.int(x.b.type); if (t >= 2 && t <= 6) { if (x.unit != null && named.indexOf(x.unit) < 0) named.push(x.unit); life.push(x); } }
    i++;
  }
  tba_jlFirst = false;
  if (lists) tba_jlLists(b, r, first);
  for (c in named) tba_jlPollSt(b, c, r);
  var tr = tba_jlTrU.copy(); for (w in tr) tba_jlPollSt(b, w, r);
  for (x2 in life) tba_jlResolveUp(b, x2);
  0;
};
// == perf stage 6 == (step 5a, journal.hx THE SKIP) THE FRAMES THE DLL SKIPS. A hand-off of timers only polls nothing new:
// at a new frame each watched unit's standing is polled (tba_jlFrameCap), and the dll skips such a hand-off only when every
// watched unit's standing is still the one polled last (it reads isDead and isDowned through its game reads, src\jreads.h
// jr::standing, as tba_jlPollSt does). What the skipped polls would have set, each watched unit's tba_jlTrS (still down: the
// newest new frame's first stamp) and tba_jlFrame, is set at the next call (tba_jlSkipped, from k[5] and k[6]), for this
// battle's table alone. A frame not the last captured lets the frame's caches go (tba_jlForget), as the skipped hand-offs
// would have left them (the architecture review of 2026-12-22, note 4; the dll's own test, jskip.cpp Skip::new_frame): a
// skipped hand-off would have begun the frame (tba_jlCapture: tba_jlForget, its polls filling tba_jlPs) and ended with
// tba_jlHand's tba_jlForget, so a call whose first record shares that frame finds every cache empty, tba_jlPs included.
// tba_jlWatch: the watched units and the standing each was last polled at, [unit, "d" or "x", ...], the answer of every
// call (journal.hx tba_jnHanded) while life runs
tba_jlSkipped = function(s, f) {
  if (tba_jlBN == tba_jnBN) {
    var i = 0; while (i < tba_jlTrS.length) { tba_jlTrS[i] = s; i++; }
    if (f != tba_jlFrame) { tba_jlFrame = f; tba_jlForget(); }
  }
  0;
};
tba_jlWatch = function() { var w = []; for (c in tba_jlTrU) { var id = tba_jrUidOf(c); w.push(c); w.push(id == null ? null : tba_jrPolled(id, "st")); } w; };
tba_jlMk = [];      // the death marks put on units: [unit, name, the frame it went, -1 while on]
// THE HOOK: each new record at the hand-off (journal.hx tba_jrHand)
tba_jlCapture = function(r) {
  var b = tba_jrLife && tba_jnB != null ? Reg.getBattleState() : null;
  if (b != null) {
    if (tba_jlBN != tba_jnBN) {
      tba_jlBN = tba_jnBN; tba_jlFrame = -1; tba_jlFirst = true; tba_jlTrU = []; tba_jlTrS = []; tba_jlInL = []; tba_jlMk = []; tba_jlSkDone = []; tba_jlResYes = []; tba_jlResNoF = []; tba_jlResNoL = []; tba_jlForget();
      tba_jlWv = []; for (w in tba_jlWordKeys) tba_jlWv.push([w[0], tba_jlWordLive(w)]);
    }
    if (r.frame != tba_jlFrame) { tba_jlFrame = r.frame; tba_jlForget(); tba_jlFrameCap(b, r); }
    var k = r.kind;
    if ((k == "fx.add" || k == "stack.add") && r.unit != null && r.name != "" && tba_deathMark(r.name, b)) tba_jlMk.push([r.unit, Std.string(r.name), -1]);
    else if ((k == "fx.remove" || k == "stack.remove" || k == "fx.clear") && tba_jlMk.length > 0) for (mk in tba_jlMk) if (mk[0] == r.unit && mk[2] < 0 && (k == "fx.clear" || mk[1] == r.name)) mk[2] = r.frame;
    if (k == "action" && r.b != null) {
      var t = Std.int(r.b.type);
      if (t >= 1 && t <= 6) tba_jrIn(r, "u", tba_jlUid(b, r.unit));
      if (t == 1 && r.dm != null) { var dty = Std.string(Reflect.field(r.dm, "type")); tba_jrIn(r, "h", dty != "Healing" && dty != "MPHealing" && dty != "Miss" && r.dm.didMiss != true ? 1 : 0); }
      if (t >= 2 && t <= 6) {
        var c = r.unit; tba_jlCardUp(b, c, t == 6);
        var sk = Reflect.field(r.b, "skill");
        if (sk != null && tba_cn(sk) != "String") { var kid = tba_jrSid(sk, r); tba_jrIn(r, "k", kid); tba_jlSkCard(kid, sk); }
        if (t == 3) {
          if (tba_jlHas(r.frames, ["timegame.Character.handleDowned"])) tba_jrIn(r, "vd", 1);
          var up = 0; var side = tba_teamOf(b, c); var tm = side == 1 ? b.team1 : (side == 2 ? b.team2 : []);
          for (m in tm) if (m != null && m.isDummy != true && m != c && m.isDead != true && m.isDowned != true && m.isSummoned != true) up++;
          tba_jrIn(r, "up", side == 0 ? 1 : up);
          // a death mark the unit holds, or lost as it died (tba_jlMk, then live)
          var dm = "";
          if (c != null) {
            for (mk in tba_jlMk) if (dm == "" && mk[0] == c && (mk[2] < 0 || mk[2] >= r.frame - 2)) dm = mk[1];
            if (dm == "" && c.battleEffects != null) for (fnm2 in tba_fxList(c.battleEffects)) if (dm == "" && tba_deathMark(fnm2, b)) dm = fnm2;
            if (dm == "") for (inm2 in tba_icNames(c)) if (dm == "" && tba_deathMark(inm2, b)) dm = inm2;
          }
          if (dm != "") tba_jrIn(r, "dm", tba_mechCause(tba_mech(dm), dm));
        }
        if (t == 4) { var dsf = c == null || c.battleEffects == null ? [] : tba_fxList(c.battleEffects); if (dsf.indexOf("Draw Soul") >= 0) tba_jrIn(r, "ds", 1); }
      }
    } else if (k == "skill") {
      var su = tba_jlUid(b, r.unit); var sid = null;
      if (r.b != null && tba_cn(r.b) != "String") { sid = tba_jrSid(r.b, r); tba_jrIn(r, "k", sid); tba_jlSkCard(sid, r.b); }
      if (su != null && (sid == null || tba_jrCardOf(sid, "of") != su)) tba_jrIn(r, "u", su);
      // (enemies.hx, WHEN DOWNED) the downing, bleed-out or death on its stack, or on the stack that started a timer above it
      var dn = tba_jlHas(r.frames, tba_jlDownFns); var y = r.parent != 0 ? tba_jlFind(r.parent) : null; var n = 0;
      while (!dn && y != null && n < 8) { if (y.kind == "timer" && tba_jlDnAt(y)) dn = true; y = y.parent != 0 ? tba_jlFind(y.parent) : null; n++; }
      if (dn) tba_jrIn(r, "dn", 1);
    } else if (k == "turn.start" || k == "turn.end") tba_jrIn(r, "u", tba_jlUid(b, r.unit));
    else if (k == "fx.remove") { if (tba_bossDoomNames.indexOf(r.name) >= 0) { tba_jrIn(r, "u", tba_jlUid(b, r.unit)); tba_jrIn(r, "dk", 1); } }
    else if (k == "member.add" || k == "member.remove") { tba_jlCardUp(b, r.unit, k == "member.add"); tba_jrIn(r, "u", tba_jlUid(b, r.unit)); }
    else if (k == "death.call") { r.unit = r.a; r.who = r.a == null ? "" : tba_name(r.a); tba_jlCardUp(b, r.a, false); tba_jrIn(r, "u", tba_jlUid(b, r.a)); }
  }
  0;
};
tba_jrHook(tba_jlCapture);

// ---- THE COMPOSER (reads only the records, their inputs, the cards, the polls and the words; hscript_mini's subset) ----
// the records of this battle from stamp s on (an index into tba_jnRecs by binary search)
tba_jlFrom = function(s) { var lo = 0; var hi = tba_jnRecs.length; while (lo < hi) { var mid = Std.int((lo + hi) / 2); if (tba_jnRecs[mid].stamp < s) lo = mid + 1; else hi = mid; } lo; };
// the same, for a stamp among the last records (a frame's first record at its hand-off): steps back from the end, doubling,
// to a record older than s, then searches between
tba_jlFromEnd = function(s) {
  var hi = tba_jnRecs.length; var lo = hi - 1; var step = 1;
  while (lo >= 0 && tba_jnRecs[lo].stamp >= s) { hi = lo; lo = lo - step; step = step * 2; }
  lo = lo < 0 ? 0 : lo + 1;
  while (lo < hi) { var mid = Std.int((lo + hi) / 2); if (tba_jnRecs[mid].stamp < s) lo = mid + 1; else hi = mid; }
  lo;
};
// a battle record's type, from the record ("type 3 Implosion"), or -1
tba_jlType = function(x) {
  var t = -1;
  if (x.kind == "action" && StringTools.startsWith(x.name, "type ")) { var s = x.name.substr(5); var p = s.indexOf(" "); var v = Std.parseInt(p < 0 ? s : s.substr(0, p)); if (v != null) t = v; }
  t;
};
// a card's text field ("" for none); a card's flag
tba_jlTx = function(id, k) { var v = tba_jrCardOf(id, k); v == null ? "" : v; };
tba_jlOn = function(id, k) { tba_jrCardOf(id, k) == "1"; };
tba_jlNm = function(id) { var v = tba_jrCardOf(id, "name"); v == null ? "someone" : v; };
// a unit's side ("1" the party, "2" the enemies): its card's, else the one it was last seen on the lists with
tba_jlSide = function(id) {
  var s = tba_jrCardOf(id, "side"); var i = tba_jlC.sd.indexOf(id);
  if (s == "1" || s == "2") { if (i < 0) { tba_jlC.sd.push(id); tba_jlC.sdv.push(s); } else tba_jlC.sdv[i] = s; }
  else s = i < 0 ? "0" : tba_jlC.sdv[i];
  s;
};
// a skill id's words as a cause ("" for none)
tba_jlSays = function(k) {
  var w = "";
  if (k != null) { var nm = tba_jrCardOf(k, "name"); var s = tba_jrCardOf(k, "says"); w = s != null ? s : (nm != null ? nm : ""); }
  w == "null" ? "" : w;
};
// a record's unit: its input; a skill note's, its skill's holder when not given
tba_jlU = function(x) { var u = tba_jrGet(x, "u"); if (u == null && x.kind == "skill") u = tba_jrCardOf(tba_jrGet(x, "k"), "of"); u; };
// the cause frame's skill, as its function's card gives it: [words, holder, "with" / "bare" / ""] or null
tba_jlCz = function(x) {
  var r = null;
  if (x.cause != "" && x.kind != "word" && x.kind != "invalidate") {
    var fn = tba_jnFn(x.cause); var cl = tba_jlFnCls(fn);
    if (StringTools.endsWith(cl, ".VillainPhases")) r = ["", null, "bare"];
    else if (tba_jlOkCls(cl)) {
      var f = tba_jrFidOf(fn); var w = tba_jrCardOf(f, "cz");
      if (w != null && w != "") r = [w, tba_jrCardOf(f, "czu"), tba_jrCardOf(f, "czw") == "1" ? "with" : ""];
    }
  }
  r;
};
// whether unit id took a hit (a number, not a miss, not a heal) under root rs
tba_jlHitUnder = function(id, rs) {
  var r = false; var i = tba_jlFrom(rs);
  while (i < tba_jnRecs.length && !r) { var x = tba_jnRecs[i]; if (x.root == rs && tba_jrGet(x, "h") == "1" && tba_jlType(x) == 1 && tba_jrGet(x, "u") == id) r = true; i++; }
  r;
};
// the unit whose turn it is at stamp s: the newest turn start's among the 4000 records before s ("" when none, or its unit
// is unknown). The deaths of one hand-off ask in stamp order: a later question looks only at the records after the
// earlier one's first, then takes its answer (tba_jlTo: [the first record it looked at, the turn start's, or -1: their
// places in the list]). The 4000 are store places (perf stage 6, step 5b's step 1: STORE PLACES AS THE READERS' MEASURE,
// journal.hx): lo, the oldest stamp among them, bounds the walk and the earlier answer taken
tba_jlTo = null;
tba_jlTurnOf = function(s) {
  var e = tba_jlFrom(s) - 1; var q = tba_jlTo; var stop = q != null && q[0] <= e ? q[0] : -1;
  var i = e; var f = -1; var lo = e >= 0 ? tba_jnLo(s, 4001) : 0;      // (perf stage 6, step 5b: the 4,000 before s counted from s itself, the list record after e, so a timer kept out of the list between them, THE BOUNDARY, does not move the window's far edge: the same window with them in it; dev\PLAN_stage6.md 16.3.2)
  while (i >= 0 && i > stop && f < 0 && tba_jnRecs[i].stamp >= lo) { if (tba_jnRecs[i].kind == "turn.start") f = i; i--; }
  if (f < 0 && stop >= 0 && i == stop && q[1] >= 0 && tba_jnRecs[q[1]].stamp >= lo) f = q[1];
  tba_jlTo = [e, f];
  var u = f < 0 ? null : tba_jrGet(tba_jnRecs[f], "u");
  u == null ? "" : u;
};
// THE CHAIN'S OWNER (dev\STAGE4_SPEC.md, the cause rule, step 4): the note started by the same call in the same frame as
// the chain's root timer (a root with the same cause frame, in the same frame, just before it), or null
tba_jlOwner = function(x) {
  var rt = x == null ? null : tba_jlFind(x.root); var r = null;
  if (rt != null && rt.kind == "timer") { var s = rt.stamp - 1; while (s >= rt.stamp - 11 && r == null) { var y = tba_jlFind(s); if (y != null && y.parent == 0 && y.frame == rt.frame && y.cause == rt.cause) r = y; s--; } }
  r;
};
// THE CAUSE RULE (STAGE4_SPEC, steps 2 and 4) for a death or departure note x of unit id: [words, holder] or null.
// Step 2: walking up from x, the first skill note or note whose cause frame is a skill or trait on the field; the unit's
// own skill, trait or turn ends the walk with none. Step 4: the chain's owner, when it is another unit's skill and the unit
// took no hit in that chain, and some unit of its side still stands (at the victory sweep nothing is named)
tba_jlChainCause = function(x, id, up) {
  var got = null; var stop = false; var y = x; var n = 0;
  while (y != null && got == null && !stop && n < 4096) {
    if (y.kind == "turn.start" && tba_jlU(y) == id) stop = true;
    else if (y.kind == "skill") { var su = tba_jlU(y); var sw = tba_jlSays(tba_jrGet(y, "k")); if (su == id) stop = true; else if (sw != "") got = [sw, su, ""]; }
    else { var cz = tba_jlCz(y); if (cz != null) { if (cz[1] == id && cz[2] != "bare") stop = true; else got = cz; } }
    y = y.parent != 0 ? tba_jlFind(y.parent) : null; n++;
  }
  if (got == null && !stop && up) {
    var ow = tba_jlOwner(x);
    if (ow != null && ow.kind == "skill") { var ou = tba_jlU(ow); var ws = tba_jlSays(tba_jrGet(ow, "k")); if (ou != id && ws != "" && !tba_jlHitUnder(id, x.root)) got = [ws, ou, ""]; }
  }
  got;
};
// a cause found, as words after the line: ", Implosion"; "with" a boss: ", with Magma Beast"; "bare": none
tba_jlCw = function(cz) { cz == null || cz[2] == "bare" || cz[0] == "" ? "" : (cz[2] == "with" ? "with " + tba_jlNm(cz[1]) : cz[0]); };
// the queue: one entry a line (or a bookkeeping entry with no line)
tba_jlPush = function(st, at, k, u, line, facts) {
  var e = {st: st, at: at, k: k, u: u, line: line, facts: facts, plain: false};
  tba_jlQ.push(e);
  if (line != "") { tba_jnRows.push(["jl_line", st + " | " + at + " | " + k + " | " + u + " | " + line]); if (tba_jlN != null) tba_jlN.lines++; }
  e;
};
tba_jlFact = function(u, kind, what, cause, recs) { var f = [u, kind, what, cause, recs]; f; };
tba_jlGone = function(id) { if (id != null && tba_jlC.gone.indexOf(id) < 0) tba_jlC.gone.push(id); 0; };
tba_jlUngone = function(id) { var gi = tba_jlC.gone.indexOf(id); if (gi >= 0) tba_jlC.gone.splice(gi, 1); 0; };
// a unit's standing as last polled ("u", "d", "x"; "" never polled)
tba_jlSt = function(id) { var s = tba_jrPolled(id, "st"); s == null ? "" : s; };
// a downing (type 2): "X downed", with the countdown whose end downed it (S50: an fx.remove of a countdown on the unit
// above the record)
tba_jlDowned = function(r) {
  var id = tba_jlU(r); var cz = ""; var y = r.parent != 0 ? tba_jlFind(r.parent) : null; var n = 0;
  while (y != null && cz == "" && n < 64) { if (y.kind == "fx.remove" && tba_jrGet(y, "dk") == "1" && tba_jrGet(y, "u") == id) cz = y.name; y = y.parent != 0 ? tba_jlFind(y.parent) : null; n++; }
  var di = -1; var k = 0; while (k < tba_jlC.dlast.length) { if (tba_jlC.dlast[k][0] == id) di = k; k++; }
  if (di >= 0) tba_jlC.dlast[di][1] = r.root; else tba_jlC.dlast.push([id, r.root]);
  tba_jlUngone(id);      // (downed again: a later death is a new one)
  tba_jlPush(r.stamp, "rec", "downed", id, tba_jlNm(id) + " downed" + (cz == "" ? "" : ", " + cz), [tba_jlFact(id, "downed", "", cz, "" + r.stamp)]);
};
// whether a summoned unit was hit "just before" its end: a hit under its end's chain, or under the chain of its last downing
tba_jlWasHit = function(id, rs) {
  var r = tba_jlHitUnder(id, rs);
  if (!r) for (d in tba_jlC.dlast) if (!r && d[0] == id && d[1] != rs) r = tba_jlHitUnder(id, d[1]);
  r;
};
// a death record (type 3): "X dies" or, for a summon or copy not hit, "X leaves"; the cause by the rule (the record's own
// skill; a skill or trait the chain runs through; a death mark; the chain's owner); a `deathCause` entry the unit holds
// names every death of it; a `goneWord` holder says its word ("Shard shatters"); a Fickle holder leaves the party
tba_jlDeath = function(r) {
  var id = tba_jlU(r); var nm = tba_jlNm(id);
  if (tba_jlC.gone.indexOf(id) >= 0) tba_jlPush(r.stamp, "rec", "dies", id, "", []);
  else {
    tba_jlGone(id);
    var smd = tba_jlOn(id, "smd"); var vd = tba_jrGet(r, "vd") == "1";
    var hit = (smd || vd) ? tba_jlWasHit(id, r.root) : false;
    var dk = smd && !hit ? "leaves" : "dies";
    var cz = null;
    // a death in a downing is a hit death, with no cause, only when the unit was hit in its chain: the ready check
    // (BattleState.handleCharacterDeselect's timer) downs every unit at 0 HP too, Implosion's imp among them (stage 5)
    if (!vd || !hit) {
      var own = tba_jlSays(tba_jrGet(r, "k"));
      if (own != "") cz = [own, null, ""];
      else { var ups = tba_jrGet(r, "up"); var upn = ups == null ? null : Std.parseInt(ups); cz = tba_jlChainCause(r, id, upn != null && upn > 0 && tba_jlTurnOf(r.stamp) != id); }
    }
    var cw = tba_jlCw(cz);
    var dm = tba_jrGet(r, "dm"); if (cw == "" && dm != null) cw = dm;
    if (dk == "dies" && tba_jlTx(id, "dc") != "") cw = tba_jlTx(id, "dc");
    var line = nm + " " + dk + (cw == "" ? "" : ", " + cw);
    if (tba_jlTx(id, "gw") != "") { line = nm + " " + tba_jlTx(id, "gw"); cw = ""; }
    else if (dk == "leaves" && tba_jlOn(id, "fk")) { cw = tba_jlW("jl.fickle"); line = nm + " leaves the party, " + cw; }
    tba_jlPush(r.stamp, "rec", dk, id, line, [tba_jlFact(id, dk == "dies" ? "death" : "leave", "", cw, "" + r.stamp)]);
  }
  0;
};
// the nearest skill note above x (x itself included)
tba_jlSkillAbove = function(x) { var y = x; var g = null; var n = 0; while (y != null && g == null && n < 4096) { if (y.kind == "skill") g = y; y = y.parent != 0 ? tba_jlFind(y.parent) : null; n++; } g; };
// a revive record (type 4): "X revived", with the record's skill unless it is the skill whose use the record sits under
// (said just before, "Leon revived" after "Medic: Revive on Leon") and has no `alwaysCause`; with no skill on the record,
// the skill or trait its cause frame is a function of (Combust), unless that is the skill used just before; Draw Soul
// when the unit holds its effect; R3Gn-X when the unit holds it and no other unit's skill is above
tba_jlRevive = function(r) {
  var id = tba_jlU(r); var cw = "";
  var sk = r.parent != 0 ? tba_jlSkillAbove(tba_jlFind(r.parent)) : null; var skw = sk == null ? null : tba_jlSays(tba_jrGet(sk, "k"));
  var k = tba_jrGet(r, "k"); var own = tba_jlSays(k);
  if (own != "") { if (skw == null || skw != own || tba_jlOn(k, "ac")) cw = own; }
  else { var cz = tba_jlCz(r); if (cz != null && cz[0] != "" && cz[2] != "bare" && (skw == null || skw != cz[0])) cw = cz[0]; }
  if (cw == "" && tba_jrGet(r, "ds") == "1") cw = tba_jlW("jl.drawsoul");
  if (cw == "" && tba_jlOn(id, "r3") && (sk == null || tba_jlU(sk) == id)) cw = tba_jlW("jl.r3gnx");
  tba_jlUngone(id);
  tba_jlPush(r.stamp, "rec", "revived", id, tba_jlNm(id) + " revived" + (cw == "" ? "" : ", " + cw), [tba_jlFact(id, "revive", "", cw, "" + r.stamp)]);
};
// the turns left, as said ("3 turns left")
tba_jlTl = function(id) { var n = Std.parseInt(tba_jlTx(id, "tl")); n == null ? "" : n + (n == 1 ? " turn left" : " turns left"); };
// the join line's name: a summon of the party's own names its summoner ("Iana's Cana", JOINS); an enemy summon (S63)
// "Caveman's Ka", or "Ka ..., with Caveman" when they share the name, and its turns left
tba_jlJoinLine = function(id, cause) {
  var nm = tba_jlNm(id); var r = nm + " joins the battle"; var plain = true; var sm = tba_jrCardOf(id, "sum"); var smd = tba_jlOn(id, "smd");
  var smn = sm == null ? "" : tba_jlNm(sm); var same = tba_jlOn(id, "same"); var side = tba_jlSide(id);
  if (smd && side == "1" && smn != "" && !same) r = smn + "'s " + r;
  else if (smd && side == "2") {
    if (smn != "") { plain = false; if (!same) r = smn + "'s " + r; else r += ", " + tba_jlW("jl.with") + " " + smn; }
    var tl = tba_jlTl(id); if (tl != "") { plain = false; r += ", " + tl; }
  }
  if (plain && cause != "") { r += ", " + cause; plain = false; }
  var res = [r, plain]; res;
};
// whether x sits under note s (a stamp). A note's parent is older than it (journal.hx tba_jnAdd: an open note, or the
// timer that started it), so the walk ends at the first note older than s
tba_jlUnder = function(x, s) { var y = x; var g = false; var n = 0; while (y != null && !g && n < 4096) { if (y.stamp == s) g = true; else if (y.stamp < s) y = null; else { y = y.parent != 0 ? tba_jlFind(y.parent) : null; n++; } } g; };
// a join record's records: the record and the member.add of the same unit in the frame
tba_jlJoinRecs = function(j, ns) { var r = "" + j.stamp; for (x in ns) if (x.kind == "member.add" && tba_jlU(x) == tba_jlU(j)) r += "," + x.stamp; r; };
tba_jlTeamsOf = function(ns) { var r = ""; for (x in ns) if (r == "" && x.kind == "teams") r = "" + x.stamp; r; };
// the short class ("timegame.characters.enemy.Crawler" gives Crawler)
tba_jlShort = function(c) { var p = c.split("."); p[p.length - 1]; };
// an arrival that is one event with a departure of the same frame (null if none):
// - the same name: the Faceless or a death passive bringing another of the same name ("Agent replaced, Faceless"); a
//   same-name swap with no death (the Genius's Transform) says nothing for either;
// - S49, replaced in place: an enemy at the arrival's place, gone in the same rebuild, not dead and not a summon, whose own
//   skill the arrival sits under ("Egg A hatches into Spiderling A"; with no verb, "becomes" with the skill), or downed
//   with a joinCause holder on its side (the Obelisk's Zombify: "becomes", with that cause)
tba_jlFold = function(a, j, gone, ns, replNew) {
  var anm = tba_jlNm(a); var r = null;
  for (g in gone) if (r == null && g != a) {
    var died = false; for (rn in replNew) if (rn[0] == g) died = true;      // (a replaced death said this frame: its unit is gone already)
    if (tba_jlNm(g) == anm && (died || tba_jlC.gone.indexOf(g) < 0)) {
      if (tba_jlTx(a, "rw") != "") r = [anm + " replaced, " + tba_jlTx(a, "rw"), []];
      else if (died) r = [anm + " replaced", []];
      else r = ["", []];
      tba_jlGone(g); tba_jlPush(0, "end", "folded", g, "", []); if (tba_jlN != null) tba_jlN.fold++;      // (the fold's departure: no line; the look marks it said, so today's check stays silent)
    }
  }
  if (r == null && tba_jlSide(a) == "2" && j != null) for (g2 in gone) if (r == null && tba_jlC.gone.indexOf(g2) < 0 && g2 != a) {
    if (tba_jlSide(g2) == "2" && tba_jlTx(g2, "pos") == tba_jlTx(a, "pos") && !tba_jlOn(g2, "smd") && tba_jlSt(g2) != "x") {
      var sa = tba_jlSkillAbove(j); var verb = ""; var vc = ""; var ok = false;
      if (sa != null && tba_jlU(sa) == g2) { ok = true; var sk = tba_jrGet(sa, "k"); if (tba_jlTx(sk, "rv") != "") verb = tba_jlTx(sk, "rv"); else vc = tba_jlSays(sk); }
      else if (tba_jlSt(g2) == "d") { var jc = ""; for (h in tba_jlC.ro) if (jc == "" && h != a && tba_jlSide(h) == "2" && tba_jlTx(h, "jc") != "") jc = tba_jlTx(h, "jc"); if (jc != "") { ok = true; vc = jc; } }
      if (ok) {
        r = [tba_jlNm(g2) + " " + (verb == "" ? "becomes" : verb) + " " + anm + (verb == "" && vc != "" ? ", " + vc : ""), [tba_jlFact(g2, "leave", "", "", j.kind == "teams" ? "" + j.stamp : tba_jlTeamsOf(ns))]];
        tba_jlGone(g2); tba_jlPush(0, "end", "folded", g2, "", []); if (tba_jlN != null) tba_jlN.fold++;
      }
    }
  }
  r;
};
// the units' ids among the cards, in the cards' order (a battle's cards only grow: each hand-off reads the new ones)
tba_jlUnits = function() {
  var ck = tba_jrIds(); var c = tba_jlC;      // (builder B: the card ids through tba_jrIds, the dll's or the readers')
  while (c.un < ck.length) { var id = ck[c.un]; if (StringTools.startsWith(id, "u")) c.us.push(id); c.un++; }
  c.us;
};
// the side lists now, from the polls: the units polled in=1, in the order first seen
tba_jlRoster = function() { var r = []; for (id in tba_jlUnits()) if (tba_jrPolled(id, "in") == "1") { r.push(id); tba_jlSide(id); } r; };
// the standings: each unit polled downed or dead is watched; one polled up again with no revive record since, still on
// the lists, has risen with no record: [id, the stamps of the records that named it since]
tba_jlRisen = function(last) {
  var rs = [];
  for (id in tba_jlUnits()) {
    var s = tba_jrPolled(id, "st");      // (builder B: through tba_jrPolled again, the dll's or the readers'; perf round 3 had written it out here)
    if (s != null) {
      var i = tba_jlC.st.indexOf(id); var was = i < 0 ? "u" : tba_jlC.stv[i];
      if (s == "d" || s == "x") { if (i < 0) { tba_jlC.st.push(id); tba_jlC.stv.push(s); tba_jlC.sts.push(last); } else { tba_jlC.stv[i] = s; tba_jlC.sts[i] = last; } }
      else if (i >= 0) {
        if ((was == "d" || was == "x") && tba_jrPolled(id, "in") != "0") {
          var sts = [id]; var rec = false; var j = tba_jlFrom(tba_jlC.sts[i] + 1);
          while (j < tba_jnRecs.length) { var x = tba_jnRecs[j]; var k = x.kind; var ty = tba_jlType(x);
            if ((ty >= 1 && ty <= 6) || k == "skill" || k == "turn.start" || k == "member.add" || k == "member.remove" || k == "death.call") if (tba_jlU(x) == id) { if (ty == 4) rec = true; if (sts.length < 13) sts.push(x.stamp); }
            j++; }
          if (!rec) rs.push(sts);
        }
        tba_jlC.stv[i] = s;
      }
    }
  }
  rs;
};
// == perf == (round 3, 2026-12-12; dev\REBUILD_perf_2026-12-12.md "Round 3") THE STANDINGS, ONLY WHERE ONE CAN CHANGE. The
// pass above runs at every hand-off over every unit the battle has carded, with a text joined and two lists searched for
// each: in the owner's elite fight (dev\perf\handoff_probe.py on his play log) a third of the nodes of a hand-off of
// timers only, 1,326 of 4,010, and 16% of the whole battle's. A unit's pass does anything only when its standing is
// polled downed or dead (d, x), or when it is among the units once seen so (tba_jlC.st) and its standing is no longer what
// was kept. So, once the battle's first pass has run in full, the same pass runs only for the units that can do either:
// those kept as downed or dead, and those whose standing was polled since the last pass (tba_jrPoll, wrapped here, notes
// each; a standing is polled nowhere else). Their order is the units' list's, as the full pass meets them, and each
// unit's step is the one above, written out the same. A unit polled but not yet on the list waits for the next pass; 256
// waiting, tba_pfOn off, or a new battle's first pass: the full pass, as above.
tba_pfStCh = []; tba_pfStAll = true;
tba_pfPoll0 = tba_jrPoll;
tba_jrPoll = function(id, k, v) {
  if (tba_pfOn && k == "st" && id != null) { if (tba_pfStCh.length < 256) tba_pfStCh.push(id); else tba_pfStAll = true; }
  tba_pfPoll0(id, k, v);
};
tba_pfRisen0 = tba_jlRisen;
tba_jlRisen = function(last) {
  var c = tba_jlC;
  if (!tba_pfOn || tba_pfStAll || c.pfOk != true) { tba_pfStAll = false; tba_pfStCh = []; c.pfOk = tba_pfOn; tba_pfRisen0(last); }
  else {
    var us = tba_jlUnits(); var rs = []; var ids = []; var i0 = 0;
    while (i0 < c.st.length) { var w = c.stv[i0]; if (w == "d" || w == "x") ids.push(c.st[i0]); i0++; }
    var ch = tba_pfStCh; tba_pfStCh = [];
    for (x0 in ch) if (ids.indexOf(x0) < 0) ids.push(x0);
    var at = [];
    for (x1 in ids) { var ui = us.indexOf(x1); if (ui < 0) tba_pfStCh.push(x1); else { var p = at.length; at.push(ui); while (p > 0 && at[p - 1] > ui) { at[p] = at[p - 1]; p--; } at[p] = ui; } }
    for (u in at) {
      var id = us[u];
      var s = tba_jrPolled(id, "st");      // (the pass above's step for one unit, as it is there)
      if (s != null) {
        var i = c.st.indexOf(id); var was = i < 0 ? "u" : c.stv[i];
        if (s == "d" || s == "x") { if (i < 0) { c.st.push(id); c.stv.push(s); c.sts.push(last); } else { c.stv[i] = s; c.sts[i] = last; } }
        else if (i >= 0) {
          if ((was == "d" || was == "x") && tba_jrPolled(id, "in") != "0") {
            var sts = [id]; var rec = false; var j = tba_jlFrom(c.sts[i] + 1);
            while (j < tba_jnRecs.length) { var x = tba_jnRecs[j]; var k = x.kind; var ty = tba_jlType(x);
              if ((ty >= 1 && ty <= 6) || k == "skill" || k == "turn.start" || k == "member.add" || k == "member.remove" || k == "death.call") if (tba_jlU(x) == id) { if (ty == 4) rec = true; if (sts.length < 13) sts.push(x.stamp); }
              j++; }
            if (!rec) rs.push(sts);
          }
          c.stv[i] = s;
        }
      }
    }
    rs;
  }
};
// THE HAND-OFF'S END (journal.hx tba_jnNotes, after the records' rows): the frame's family lines
tba_jlHand = function(kept) {
  tba_jlForget(); tba_jlTo = null;      // (the capture's memory of this hand-off, THE HAND-OFF'S MEMORY; the turn asked last, tba_jlTurnOf)
  if (tba_jnB != null && kept.length > 0) {
    if (tba_jlC == null || tba_jlC.bn != tba_jnBN) { tba_jlC = tba_jlNewC(); tba_jlQ = []; tba_jlN = tba_jlFresh(); }
    var ns = []; var lists = false;
    for (r in kept) {
      var k = r.kind; var t = tba_jlType(r);
      if ((t >= 2 && t <= 6) || k == "death.call") ns.push(r);
      else if (k == "teams" || k == "member.add" || k == "member.remove") { ns.push(r); lists = true; }
    }
    var ro = null; var first = tba_jlC.ro == null;
    if (first || lists) ro = tba_jlRoster();
    if (first) { tba_jlC.ro = ro; ro = null; }
    var rises = tba_jlRisen(kept[kept.length - 1].stamp);
    if (ns.length > 0 || ro != null || rises.length > 0) tba_jlCompose(ns, ro, rises);
  }
  0;
};
// ONE FRAME: its family records (ns, in stamp order), the side lists after it when they changed (ro), its rises
tba_jlCompose = function(ns, ro, rises) {
  var joins = []; var calls = [];
  for (r in ns) {
    var t = tba_jlType(r);
    if (t == 2) tba_jlDowned(r);
    else if (t == 3) tba_jlDeath(r);
    else if (t == 4) tba_jlRevive(r);
    else if (t == 6) joins.push(r);
    else if (r.kind == "death.call") calls.push(r);
  }
  // REPLACED DEATHS: a death handled with no death record under it, of a unit holding a `replaces` entry or with an arrival
  // under the call: "X dies." (owner question A: today's words kept) and, the same unit standing again, "X replaced, Y."
  var replNew = [];
  for (dc in calls) {
    var id = tba_jlU(dc); var rw = tba_jlTx(id, "rw"); var rec = false; var arr = false;
    for (x in ns) { var xt = tba_jlType(x); if (xt == 3 && tba_jlU(x) == id && tba_jlUnder(x, dc.stamp)) rec = true; if ((x.kind == "member.add" || x.kind == "teams" || xt == 6) && x.stamp > dc.stamp && tba_jlUnder(x, dc.stamp)) arr = true; }
    if (!rec && (rw != "" || arr)) {
      if (tba_jlC.gone.indexOf(id) < 0) { tba_jlPush(dc.stamp, "pre", "dies", id, tba_jlNm(id) + " dies", [tba_jlFact(id, "death", "", "", "" + dc.stamp)]); tba_jlGone(id); }
      tba_jlC.repl.push(id); replNew.push([id, dc]);
      if (tba_jlSt(id) == "u" && rw != "" && (ro == null || ro.indexOf(id) >= 0)) {
        var t5 = ""; for (x2 in ns) if (tba_jlType(x2) == 5 && tba_jlU(x2) == id && tba_jlUnder(x2, dc.stamp)) t5 = "," + x2.stamp;
        tba_jlPush(dc.stamp, "pre", "replaced", id, tba_jlNm(id) + " replaced, " + rw, [tba_jlFact(id, "revive", "", rw, "" + dc.stamp + t5)]);
        tba_jlUngone(id);
        if (tba_jlN != null) tba_jlN.repl++;
      }
    }
  }
  // THE SIDE LISTS: who left them and who came
  var gone = []; var came = []; var tm = null; var rem = [];
  for (x3 in ns) { if (x3.kind == "teams" && tm == null) tm = x3; if (x3.kind == "member.remove") rem.push(x3); }
  if (ro != null) { for (p in tba_jlC.ro) if (ro.indexOf(p) < 0) gone.push(p); for (q in ro) if (tba_jlC.ro.indexOf(q) < 0) came.push(q); }
  var prevRo = tba_jlC.ro;
  if (ro != null) tba_jlC.ro = ro;
  var joined = [];
  for (j in joins) {
    var a = tba_jlU(j); var line = ""; var facts = [tba_jlFact(a, "join", "", "", tba_jlJoinRecs(j, ns))]; var plain = false; var done = false;
    joined.push(a);
    // Crawl: the Zombie whose trait made this unit, said as one event (owner, 2026-12-10): "Zombie B revives as Crawler"
    var jz = tba_jlCz(j);
    if (jz != null && jz[1] != null && jz[1] != a) { var z = jz[1]; var zc = tba_jlTx(z, "cr"); var ac = tba_jlTx(a, "cls"); if (zc != "" && ac != "" && tba_jlShort(ac) == zc && tba_jlSide(z) == tba_jlSide(a)) { line = tba_jlNm(z) + " " + tba_jlW("jl.revas") + " " + tba_jlNm(a); tba_jlGone(z); tba_jlPush(0, "end", "folded", z, "", []); facts.push(tba_jlFact(z, "leave", "", "", tm == null ? "" : "" + tm.stamp)); done = true; } }
    if (!done) { var fold = tba_jlFold(a, j, gone, ns, replNew); if (fold != null) { line = fold[0]; for (f in fold[1]) facts.push(f); done = true; } }
    if (!done) {
      // S49: the cause of an arrival a unit of its side brings (a joinCause entry: Pit Summoner), unless another unit of
      // that side used a skill this arrival sits under ("Broodmother: Spawn Eggs." then "Egg A joins the battle.")
      var jc = ""; var hold = null;
      for (h in (prevRo == null ? [] : prevRo).concat(ro == null ? [] : ro)) if (jc == "" && h != a) { if (tba_jlSide(h) == tba_jlSide(a) && tba_jlTx(h, "jc") != "") { jc = tba_jlTx(h, "jc"); hold = h; } }
      var sa = tba_jlSkillAbove(j);
      if (jc != "" && sa != null) { var su = tba_jlU(sa); if (su != hold && su != a && tba_jlSide(su) == tba_jlSide(a)) jc = ""; }
      var jl = tba_jlJoinLine(a, jc); line = jl[0]; plain = jl[1]; if (jc != "") facts[0][3] = jc;
    }
    var e = tba_jlPush(j.stamp, "rec", "joins", a, line, line == "" ? [] : facts); e.plain = plain;
  }
  // arrivals with no join record (Conscription and Fickle at level 2 add a reserve hero; units put in place by a rebuild):
  // said where today's arrival check says them, before the look's records. The battle's first lists are no arrival
  // (the fallback, owner 2026-12-11: an arrival with no record of its own here, no rebuild and no member.add, is left to
  // today's arrival check, counted there)
  if (prevRo != null && prevRo.length > 0) for (a2 in came) if (joined.indexOf(a2) < 0) {
    var st2 = tm != null ? tm.stamp : 0; var ma = ""; for (x4 in ns) if (x4.kind == "member.add" && tba_jlU(x4) == a2) { ma = "" + x4.stamp; st2 = x4.stamp; }
    if (st2 != 0) {
    var fold2 = tba_jlFold(a2, tm, gone, ns, replNew); var line2 = ""; var facts2 = [tba_jlFact(a2, "join", "", "", ma != "" ? ma : (tm == null ? "" : "" + tm.stamp))]; var plain2 = false;
    if (fold2 != null) { line2 = fold2[0]; for (f2 in fold2[1]) facts2.push(f2); }
    else { var jl2 = tba_jlJoinLine(a2, ""); line2 = jl2[0]; plain2 = jl2[1]; }
    var e2 = tba_jlPush(st2, "pre", "joins", a2, line2, line2 == "" ? [] : facts2); e2.plain = plain2; if (tba_jlN != null) tba_jlN.pre++;
    }
  }
  // departures with no death record: a summon recalled or leaving with its host, a unit the game took away or replaced in
  // place; the cause by the rule, from the call that took it (its member.remove, or the rebuild)
  // (the fallback: a departure with no record of its own here, no rebuild and no member.remove, is left to today's
  // departure check, counted there)
  for (g in gone) if (tba_jlC.gone.indexOf(g) < 0) {
    var src = tm; var mr = "";
    for (x5 in rem) if (tba_jlU(x5) == g) { src = x5; mr = "" + x5.stamp; }
    if (src == null) tba_jlGone(g);
    else {
    var gn = tba_jlNm(g); var line3 = gn; var cw3 = "";
    var host = tba_jrCardOf(g, "sum");
    var hostGone = host != null && (ro == null || ro.indexOf(host) < 0 || tba_jlSt(host) == "d" || tba_jlSt(host) == "x");
    var cz3 = src == null ? null : tba_jlChainCause(src, g, true);
    if (host != null && hostGone) line3 += " leaves with " + tba_jlNm(host);
    else if (host != null && cz3 != null && cz3[1] == host && cz3[2] == "") line3 += " recalled";
    else {
      line3 += " leaves";
      if (tba_jlTx(g, "dpc") != "") cw3 = tba_jlTx(g, "dpc");
      else if (host == null && !tba_jlOn(g, "smd") && tba_jrPolled(g, "map") != "1") cw3 = tba_jlCw(cz3);
      if (cw3 != "") line3 += ", " + cw3;
    }
    if (tba_jlTx(g, "gw") != "") { line3 = gn + " " + tba_jlTx(g, "gw"); cw3 = ""; }
    else if (tba_jlOn(g, "fk")) { cw3 = tba_jlW("jl.fickle"); line3 = gn + " leaves the party, " + cw3; }
    tba_jlGone(g);
    tba_jlPush(src.stamp, "end", "leaves", g, line3, [tba_jlFact(g, "leave", "", cw3, mr != "" ? mr : "" + src.stamp)]);
    if (tba_jlN != null) tba_jlN.dep++;
    }
  }
  // RISES WITH NO RECORD: "X revived", with the skill or trait whose function the records that named it ran in (ICU).
  // (The fallback: a rise no record named, the journal holding no note of it at all, is left to today's rise check, counted there)
  for (rs in rises) {
    var rid = rs[0];
    if (rs.length < 2) tba_jlUngone(rid);
    else if (tba_jlC.repl.indexOf(rid) < 0) {
      var rcw = ""; var recs = [];
      var k = 1; while (k < rs.length) { var nx = tba_jlFind(rs[k]); recs.push("" + rs[k]); var ncz = nx == null ? null : tba_jlCz(nx); if (rcw == "" && ncz != null && ncz[0] != "" && ncz[2] != "bare") rcw = ncz[0]; k++; }
      if (rcw == "" && tba_jlOn(rid, "r3")) rcw = tba_jlW("jl.r3gnx");
      tba_jlUngone(rid);
      tba_jlPush(rs[rs.length - 1], "rise", "revived", rid, tba_jlNm(rid) + " revived" + (rcw == "" ? "" : ", " + rcw), [tba_jlFact(rid, "revive", "", rcw, recs.join(","))]);
      if (tba_jlN != null) tba_jlN.rise++;
    }
  }
  tba_jlC.repl = [];
  0;
};

// a record of the family read by the look (battle.hx tba_battleRecords, types 2, 3, 4 and 6): said from the journal when
// its note and line are there. True when taken; false sends it down today's path
// what the hand-offs composed since the last look, said: every line with its record's key (tba_dvLifeMeta), the queue's order; the
// plain joins together ("Wolf A and B join the battle."), a downing with its bleed-out's count
tba_jlSay = function(out) {
  var q = tba_jlQ; tba_jlQ = []; var js = []; var jm = [];
  for (e in q) if (e.line != "") {
    var c = tba_jrObj(e.u);
    if (e.k == "revived" || e.k == "replaced") tba_lastGaspSaid.remove(c);
    if (e.k == "joins" && e.plain) { js.push(StringTools.replace(e.line, " joins the battle", "")); jm.push(tba_dvLifeMeta(e)); }
    else {
      var bw = e.k == "downed" ? tba_bleedText(c) : "";
      var n0 = out.length; tba_cline(out, e.line + (bw == "" ? "" : ", bleed out " + bw)); tba_dvTag(out, n0, tba_dvLifeMeta(e));
    }
  }
  if (js.length > 0) { var n1 = out.length; tba_cline(out, js.length == 1 ? js[0] + " joins the battle" : tba_joinText(js)); tba_dvTag(out, n1, tba_dvJoin(jm)); }
  0;
};
// (rebuild delivery, dev\DELIVERY.md, the census) a line's meta for the shared queue: its record's stamp; it drops when its
// render starts (the owner, about 6:57 PM): a downing as its knocked-out pose begins, a death record's line ("dies", or a
// summon's "leaves") as its fade begins (its bleed-out's timer), a revive as its rise begins; an
// arrival, any other leaving and a death the game did not record are shown in the call.
// (fast fix, 2026-12-11) A downing's and a revive's event is named by the line's record and its unit ("dn" or "rv", then
// the stamp, then the unit id: "dn423u3"), so a unit's second downing or revive in a battle waits for its pose or
// rise. An event fires once a battle (journal.hx tba_dvFire), and a name by unit alone was already fired by the first.
tba_dvLifeMeta = function(e) {
  var ev = []; var st = e.st > 0 ? e.st : tba_dvNewest();
  if (e.u != null && e.k == "downed") ev.push("dn" + st + e.u);
  else if ((e.k == "dies" || e.k == "leaves") && e.at == "rec" && e.st > 0) ev.push("df" + e.st);
  else if (e.u != null && e.k == "revived") ev.push("rv" + st + e.u);
  var m = tba_dvMeta(st, st, ev, e.k, "4"); var ss = []; if (e.st > 0) ss.push(e.st);      // (its records, for the composer's hand-in)
  if (e.facts != null) for (f in e.facts) if (f != null && f.length > 4 && f[4] != null) for (s in f[4]) { var v = Std.parseInt(Std.string(s)); if (v != null && ss.indexOf(v) < 0) ss.push(v); }
  m.rs = ss; m;
};


// ---- the battle's counts (journal.hx tba_jnBattle, at its end)
tba_jlHealth = function() {
  var n = tba_jlC != null && tba_jlC.bn == tba_jnBN ? tba_jlN : null; var v = function(k) { n == null ? 0 : Reflect.field(n, k); };
  "; the life family (journal_life on): lines composed " + v("lines") + "; arrivals with no join record " + v("pre") + "; departures with no death record " + v("dep") + "; folded into an arrival " + v("fold") + "; replaced " + v("repl") + "; rises with no revive record " + v("rise");
};

"tba ok"
