// readers/journal_strikes.hx - THE STRIKES FROM THE JOURNAL (2026-12-11, rebuild stage 6; dev\REBUILD_stage6.md). The dev
// build and the ride build (manifest.txt "ride:"; kept whole in both, never in a release). With the setting journal_strikes
// 0, or the journal not live, battle.hx takes today's path at every line holding "tba_js" (a release has none of them).
//
// The owner, 2026-12-11: "if they show their full outcomes along with everything when the record is written then we don't
// need two lines. We compose against the record." So a strike is composed from its skill use's records once that use's
// record is complete; neither the drawn number nor the look decides when.
// - A USE is a skill record (BattleAI.handleSkill). Its records are every record whose nearest step above it, through
//   parent and timer links, is that skill record. A step is a skill, a skill's finish, a turn's start or a turn's end; a
//   record with no step above it belongs to a use made from its root (a proc run without handleSkill, a death split). A
//   finish's records are a use of their own, owned by the use it finished (finish passives are said as their own strike,
//   as today).
// - COMPLETE: every timer the use waits for has fired and run. It waits only for the timers whose firing writes a record
//   its strike says (THE WAITS, below; item 6, 2026-12-11, and its follow-up): a closure writing a later hit (Big Slam's
//   Stun riders, Wallop's hit on the unit behind), a missile. Not waited for: a hit's landing (its record is written when
//   it is started), a closure writing only effects, members or words of the use (their families say them, after the
//   strike in recorded order), a skill's motion (Flurry's jump back and idle), the timers of the figures and pictures
//   (timegame.actors, timegame.ui, timegame.hitfx, a content class ending in Sprite), the battle core's bookkeeping (no
//   content frame on the stack: BattleAI.handleSkill's proc timer and its finish poller), and a timer restarted in its
//   own firing (a poll re-armed: its first start is waited for, the restarts are not). A timer has fired when a record
//   is made under its firing (the journal's timer link), or when the look finds it finished or gone from the game's
//   timer list (a timer whose closure wrote nothing: a landing, mostly). skill.finish is never waited for.
// - THE FALLBACK END: the same unit's next skill record, the turn passing (as the old readers see it), the battle's end.
//   What the use has recorded by then is said, and anything it records later is a later strike of the same use.
// - The strike says every record of the use not yet said: its hits (type 1) and its stopped hits (type 7, stage 2's
//   blocks), through today's line makers, in landing order (a volley's in the order fired), with the use as the strike's
//   owner (tba_lastActor, tba_lastSkill, tba_lastTarget for the time of the lines: the attacker's damage last, the cause
//   echo, "reflected", the summoner route in mechanics.hx). A hit's kind is its record's type: a hit the game marked
//   didMiss but whose record is not a Miss (Screech on a share that cannot miss) is said as the hit it is.
// - A NUMBER DRAWN (the journal kind "drawn", hooks.cpp: Damage.createBattleDamage) makes no line. It is tied to the
//   records it draws (a miss or a skipGrouping hit by its own Damage; any other by its unit and type, the records since
//   that unit's last number of that type, as CharacterActor.addDamage sums them). A number no record stands behind (an MP
//   change the game writes no record for) is said today's way, as the bare number, and counted "as before".
// - ITS DISPLAY EVENTS (the owner, 2026-12-11 about 5:30 PM: "Compose at the record, drop in animation by animation";
//   dev\REBUILD_BUILDERS_2026-12-11.md, the section of that name): each strike composed is recorded with the numbers drawn
//   that show it (THE DISPLAY EVENTS, below), for the shared queue (rebuild/delivery) to drop its line at the first of
//   them (the owner, about 6:57 PM: a line drops as its render starts). Nothing here holds a line or orders one: until the queue takes them, strikes are said when composed.
// - THE FALLBACK (the owner, 2026-12-11 about 4:15 PM: "Old path should speak in the event of an actual failure of the
//   hooks or our utilization of them"; stage 2's rule, dev\REBUILD_BUILDERS_2026-12-11.md "The old path as fallback").
//   An item the journal holds no record of takes today's path, that item only, and never an item a use holds:
//   - a hit or a block the old readers read (tba_dmgRecs, tba_blockRecs) that no use holds (no journal record among the
//     battle's newest, the native ring full, its unit not captured): said at once through today's line makers with
//     today's owner (tba_lastActor, tba_lastSkill, tba_lastTarget as the old readers keep them), in landing order, its
//     blocks placed as stage 2 places them; kept in tba_saidRecs so its number pairs with it there (tba_pairNumber) and is
//     not said again;
//   - a number no record stands behind (a drawn record tied to none; a number object with no drawn record and no record
//     of its unit and type): said bare, as today's tba_hitsOf gives it when no record waits.
//   Each is counted (jn_health, "taken as before") and writes one row (jn_old, jn_num) that reaches the ride play log
//   always: a row of this file, kept whole in the ride build, behind neither tba_jnDev nor journal_replay_log.
//   A use whose record never completes is not one: the fallback ends (above) say its records, through today's line makers.
//   With timers kept out of the readers' list (step 5b's boundary) a hand-off's answer has no way back in the readers' own
//   code: one the dll does not give is a missed answer, one jn_store row, nothing of the hand-off applied (tba_jsMissed). Its
//   hits and blocks then take the first way above, and a number drawn in it the second: its record handed to tba_jsDrawn
//   at the number (tba_jsNumber; the 5b5 review's finding 2), and one left untied said by the one rule (tba_jsLeft).
// Inputs (dev\REPLAY_INPUTS.md, "Stage 6's keys") are captured at the hand-off (tba_jsCapture). The decisions (the use
// table, the ties, which uses are said at a look) read only the records, their inputs, the cards and the look's inputs, so
// the replay runs them as they are (dev\replay\strikes_replay.py). The look's inputs ("js", one for each decision): the
// timers counted since the last (an answer: tba_jsCand reads the frames), the timers the look found fired, the turn
// passing, the battle's end, and beside them for the check, the strikes said; at a key, "jk", the volleys taken.

// ---- the table, per battle
tba_jsFresh = function() {
  var t = {bn: tba_jnBN, open: [], recs: [], untied: [], ready: [], lookN: -1, pumpNewest: 0, newest: 0, lastTs: 0, pumpFrame: -1, readTo: 0, cnew: [], said: [], ds: [], wait: [],
    n: {strikes: 0, recs: 0, done: 0, skill: 0, turn: 0, end: 0, later: 0, stand: 0, before: 0, missing: 0, vol: 0, key: 0, tied: 0, drawn: 0, again: 0, oldH: 0, oldB: 0, paired: 0, free: 0, outs: 0, shown: 0, later2: 0, unhanded: 0}};
  t;
};
tba_jsT = null;
// (THE FALLBACK) the Damages the uses hold, and the old readers' entries looked at already (tba_jsOld); kept across
// battles, the Damages being objects of their own
tba_jsHeld = []; 
tba_jsTab =function() { if (tba_jsT == null || tba_jsT.bn != tba_jnBN) tba_jsT = tba_jsFresh(); tba_jsT; };
// == perf stage 6 == (step 5b's step 1, dev\PLAN_stage6.md section 16.3) the newest record handed off, a hand-off the dll
// skipped included (journal.hx THE SKIP): the store's latest record (journal.hx tba_jtLatest; src\jstore.h THE STORE'S LATEST
// RECORD) once the table has been handed a record (t.newest, set by tba_jsHandRec, not 0), else 0; t.newest with no store
// or no record kept in it (a replay's list, made from its rows). Read wherever the newest is read between hand-offs
// (tba_jsOut, tba_jsPumpEnd, tba_jsLook, tba_jsAfter). It replaced step 5a's carry of the newest stamp skipped (tba_jtSkipNew,
// with t.sq and tba_jsSkipped). t.newest gates it so a table made after records were handed (this file loaded again
// alone) answers 0 until its first hand-off, as it did: the first hand-off with records after a load, a battle's change
// or a settings push always calls the readers (jskip.h, the marks), so a table's first record is always handed to it. One
// case reads otherwise (section 16.3, a named difference; dev\journal_test\skip_test.py scenario 13): the strikes set off
// and on again within a battle, between that settings push and the next hand-off with records, where t.newest is the last
// record handed before the off and this answers the store's latest
tba_jsNewest = function(t) { var s = t.newest != 0 && tba_jtOn && tba_jtLatest != null ? tba_jtLatest() : 0; s > 0 ? s : t.newest; };
tba_jsStepKinds = ["skill", "skill.finish", "turn.start", "turn.end"];
tba_jsVisual = ["timegame.actors.", "timegame.ui.", "timegame.hitfx."];
// a battle record's type, from its record's text ("type 1 Flurry"), or -1
tba_jsType = function(r) { var t = r.name == null ? "" : r.name; StringTools.startsWith(t, "type ") ? Std.parseInt(t.substr(5)) : -1; };
// whether a record's unit is an empty place (its card) or unknown
tba_jsNoUnit = function(r) { var u = tba_jrGet(r, "u"); u == null || tba_jrCardOf(u, "dummy") == "1"; };

// ---- the use of a record: its nearest step above it (a skill, a finish, a turn's start or end), else its root. Kept on the
// record (jsU). (perf stage 6, step 3, 2026-12-21; dev\PLAN_stage6.md section 15) Which record the use is made from is the
// dll's answer (tba_jsUseAsk: src\jstrikes.cpp, the walk through the store), else the readers' own walk (tba_jsStep0, the
// way back); the use itself is made here from that record (tba_jsUseAt), as before
tba_jsMake = function(x) {
  var t = tba_jsTab();
  var u = {st: x.stamp, kind: x.kind, fr: x.frame, u: null, of: 0, t0: 0, recs: [], said: [], tm: [], tt: [], tc: [], tf: [], ta: [], force: "", d1: -1, r1: -1, strikes: 0, isOpen: false, vol: false, outs: []};
  x.jsU = u;
  if (x.kind == "skill") u.u = tba_jrGet(x, "u");
  else if (x.kind == "skill.finish") {
    var p = x.parent != 0 ? tba_jnFind(x.parent) : null; var pu = p == null ? null : tba_jsUseOf(p);
    if (pu != null) { u.u = pu.u; u.of = pu.kind == "skill" ? pu.st : pu.of; }
  }
  u;
};
tba_jsUseOf = function(r) {
  if (r.jsU == null) tba_jsUseAt(r, tba_jsUseAsk(r));
  r.jsU;
};
// r's use, made from the record of stamp s (r itself, or one on its chain; null or 0: the readers' own walk finds it), kept
// on r alone (the walk before step 3 kept it on each record it passed; the dll's walk keeps nothing, the readers' own keeps
// the record it found, tba_jsStep0)
tba_jsUseAt = function(r, s) {
  if (s == null || s == 0) s = tba_jsStep0(r);
  var x = s == r.stamp ? r : tba_jnFind(s);
  if (x == null) x = r;
  r.jsU = x.jsU != null ? x.jsU : tba_jsMake(x);
  r.jsU;
};
// the readers' own walk (the way back; src\jstrikes.cpp Strikes::use_at): the stamp of the record r's use is made from, the
// nearest step on its chain, itself first, else the last record looked at (its chain's end): no bound but the chain's own
// end (the correctness review of 2026-12-21, SHOULD-FIX 1). A record on the way whose use is kept (jsU) gives that use's
// record, and one this walk passed before (jsS, kept on each record it passes, as the walk before step 3 kept jsU: a
// record's chain is settled before its hand-off, so the next walk stops there) the record it found.
// (fix/strikes-bound-join, 2026-12-22) The guard against a cycle is the stamps: a record's parent is always one added before
// it (the store's add, jstore.cpp; capture's ties, a word under the push before it), so a step to a parent whose stamp is
// not lower ends the walk. Its guard had been a count, the list's length: with timers kept out of the list (step 5b's
// boundary) a chain of them is longer than the list, and the walk stopped partway (scene 21: a charge.add under 40 timers
// of Wensho's turn found a timer in the chain, not the turn's start, where the dll's walk, Strikes::use_at, bounded by
// the generation, found the start, as this walk had with every record in the list)
tba_jsStep0 = function(r) {
  var x = r; var got = 0; var top = r; var path = null;
  while (x != null && got == 0) {
    if (x.jsU != null) got = x.jsU.st;
    else if (x.jsS != null) got = x.jsS;
    else if (tba_jsStepKinds.indexOf(x.kind) >= 0) got = x.stamp;
    else { if (path == null) path = []; path.push(x); top = x; x = x.parent != 0 && x.parent < x.stamp ? tba_jnFind(x.parent) : null; }
  }
  if (got == 0) got = top.stamp;
  if (path != null) for (y in path) y.jsS = got;
  got;
};
tba_jsOpen = function(u) { if (!u.isOpen) { u.isOpen = true; tba_jsTab().open.push(u); } 0; };
// ---- THE WAITS (item 6, 2026-12-11; dev\REBUILD_stage6.md "The waits"): a use waits only for the timers whose firing
// writes a record of it. A timer is known by the frame that started it (its cause, Class.function:line), read from the
// decompile and from the journal of nine recorded runs (every timer's firing and the records written under it, for its
// own use):
// - tba_jsHitW: closures whose firing writes the use's hits (type 1, 7): a rider written at the landing (Big Slam's,
//   Crush's and Chop's Stun riders, Thrash's Venom Bite), a volley's missiles, a forced move's hit on the unit behind
//   (Wallop, Swat, Whip Shot), a split's own hits (the Giant Blob's Burst), a self-hit (Explode), a finish effect's hit
//   (Arcane Conduit, Feedback);
// - tba_jsOtherW: closures whose firing writes other records of the use only (effects, members, words, a forced move, a
//   heal): a summon's arrival (Cana, Call Nurse), an engulf's effects (Big Slam), the Wizzar Drone's recording word;
//   waited while tba_jsWaitOther is true. False (the coordinator, 2026-12-11: the strike waits only for records its line
//   uses): no strike's line reads one. The replay of runs 1 and 2 groups every strike's records alike either way, and
//   the seven strikes said earlier read no effect, member or word those closures write (REBUILD_stage6.md "The waits");
// - a hit's landing (Character.addDamage starts it; its closure calls Character.hurt): waited while tba_jsWaitLand is
//   true. Its record was written when it was started, with its value; hurt writes one of the use only through the
//   target, never by the cause: 34 of 3,974 landings in the recorded runs, effects that end as the target is hit or
//   downed (25: Protect, Dark Bond, Squad Support, Snake Bite Coating) and a fatal-damage passive's hit on the target
//   (9, Undying Soul). Those are said as the effects family says them, or as a later strike of the use.
// Not waited for: any other timer (a skill's motion, a jump back, an idle, a picture, a sound, a battle AI's choosing),
// nor anything today's rule left out (below). A hit written by a timer not waited for, after its use was said, is a later
// strike of the use (counted, n.later), never lost.
// The lists hold the cause without its package (matched as the end of the cause; no other content class has a timer at
// an entry's function and line in the decompile's name map). The lines are those of the game build the decompile was
// read from.
tba_jsWaitLand = false;
tba_jsWaitOther = false;
tba_jsHitW = ["ArcaneConduit.onSkillFinishEffect:121", "Bankrupt.proc:48", "BearSwat._handleTarget:48",
  "BuboBurst.proc:42", "Feedback.onSkillFinishEffect:122", "Thrash._handleTarget:64", "BigSlam._handleTarget:133",
  "Crush._handleTarget:40", "MissileBarrage.proc:77", "Wallop._handleTarget:56", "MissilePod.proc:78",
  "Ascension.proc:46", "BigSlimeSplit.proc:98", "Chop._handleTarget:41", "DragUnder._handleTarget:144",
  "Swipe._handleTarget:46", "Telekinesis._handleTarget:98", "WhipShot._handleTarget:54", "Explode.proc:41",
  "Snap._handlePostProc:48"];
tba_jsOtherW = ["BoarSpirit.handleDowned:71", "OwlSpirit.handleDowned:71", "IanasBow.onHitPassive:42",
  "LeonsSword.onHitPassive:53", "Amputate._handleTarget:47", "Bankrupt.proc:56", "BearTrap._handleTarget:43",
  "BearTrap.onSkillStartEffect:109", "BindingRitual.onTurnStartEffect:63", "BindingRitual.onTurnStartEffect:67",
  "BoarSpirit.proc:52", "CallForBackup.proc:63", "CallNurse.proc:53", "Caltrops.proc:47", "Crucifix._handlePostProc:57",
  "ICU.onEffectEnd:130", "Loan._handleTarget:38", "MirrorImage.proc:60", "OwlSpirit.proc:52",
  "PrepareFood.onTurnStartEffect:78", "Shift._handleTarget:63", "SummonImp.trigger:180", "WizzarDrone.activate:139",
  "WizzarDrone.onEnemySkillStartPassive:108", "Balloon._handleTarget:35", "RecallMenagerie.proc:223",
  "SummonMenagerie.proc:167", "BigSlam.proc:69", "BigSlam.releaseTarget:199", "BigSlam.releaseTarget:231",
  "Boast._handleTarget:72", "CryoShot._handleTarget:94", "FrozenSolid._handleTarget:69", "HoloProjector.proc:50",
  "DejaVu._handleTarget:341", "LoafOff._handleTarget:523", "GeniusTransform.proc:41", "Bunker.activate:54",
  "Cana.activate:52", "Frostbite.trigger:96", "KillBot.activate:54", "PaleServants.activate:47",
  "AwakenHead._handleTarget:123", "BigSlimeSplit.doSplit:157", "FacesOfSin.changeFace:293",
  "LivingSnowForms.doPhase2:86", "ShatterShell.proc:110", "VillainPhases.handleCounterPassive:246", "DragUnder.proc:54",
  "DragUnder.releaseTarget:205", "DragUnder.releaseTarget:243"];
// whether a list holds a cause (its end: the class's name, its function and the line)
tba_jsListed = function(l, c) { var got = false; for (x in l) if (!got && StringTools.endsWith(c, x)) got = true; got; };
// whether a use waits for a timer: land, a hit's landing; c, its cause (pure: the replay's too)
tba_jsWaits = function(land, c) {
  land ? tba_jsWaitLand : (tba_jsListed(tba_jsHitW, c) || (tba_jsWaitOther && tba_jsListed(tba_jsOtherW, c)));
};
// a timer waited for (above), by the function that started it (the note's first frame below FlxTimer.start, live only):
// a hit's landing (Character.addDamage), or the game's content (a skill's, a trait's, an item's code) on the lists, but
// never a skill's animation (its animate), a figure's or a picture's (timegame.actors, ui, hitfx, and a picture class of
// the content's own, its name ending in Sprite: BandageSprite, DrainLifeSprite; the live run's Medkit waited 78 frames
// for one), a sound's, a battle AI's choosing, the battle core's (BattleAI.handleSkill's proc timer and its finish poller
// among them), nor a restart in its own firing. A timer today's rule counted that the lists do not wait for is counted
// apart (n.free). The replay has no frames: the timers waited for are written with the look's decision (tba_jsLook,
// "js"), and the replay reads them in place of tba_jsCand and tba_jsCounted (dev\replay\strikes_replay.py).
// (perf stage 6, step 3) Two parts: whether its function makes it a timer a use may wait for (tba_jsCand, which reads only
// the record's frames and the store: the dll answers it within the hand-off's answer, THE STRIKES' PASSES AND WALKS IN THE
// DLL below), then whether the use waits for it (tba_jsCounted: THE WAITS, the readers' alone). The texts the first names are
// tables, which the dll is handed
tba_jsSound = ["timegame.SoundManager."];
tba_jsLand = ["timegame.Character.addDamage"];      // (a hit's landing: the whole function)
tba_jsContent = ["timegame."];      // (the game's content: a prefix; then, beside tba_jnCore, tba_jsVisual and tba_jsSound, what is not its own)
tba_jsNotFrom = ["timegame.battleai."];      // (prefixes)
tba_jsNotIn = ["Sprite.", "BattleAI"];      // (texts inside it: a picture class of the content's own, a battle AI's)
tba_jsNotEnd = [".animate"];      // (its end: a skill's animation)
// -1 not a timer a use may wait for, 0 one, 1 one that is a hit's landing (the readers' own test: the way back;
// src\jstrikes.cpp Strikes::cand)
tba_jsCand = function(r) {
  var f = tba_jsFn(r); var land = tba_jsLand.indexOf(f) >= 0;
  var ok = land || (tba_jnHas(f, tba_jsContent) && !tba_jnHas(f, tba_jnCore) && !tba_jnHas(f, tba_jsVisual) && !tba_jnHas(f, tba_jsSound) && !tba_jnHas(f, tba_jsNotFrom) && !tba_jsIn(f, tba_jsNotIn) && !tba_jsListed(tba_jsNotEnd, f));
  if (ok && r.tlink != 0) { var p = tba_jnFind(r.tlink); if (p != null && tba_jsKTimer.indexOf(p.kind) >= 0 && tba_jsFn(p) == f) ok = false; }
  ok ? (land ? 1 : 0) : -1;
};
// tba_jsCand once a record, kept on it (jsC): it reads only the record's frames and its timer link's, which do not change
tba_jsCandOf = function(r) { if (r.jsC == null) r.jsC = tba_jsCand(r); r.jsC; };
// a record's first function off the skip list, "" none: the store's, given at the hand-off as fs (== perf stage 1 ==,
// 2026-12-14: the same answer, found by pump.cpp, journal.hx THE STACK'S FACTS FROM THE HAND-OFF); else the walk of its frames
tba_jsFn = function(r) {
  var f = ""; var i = 0;
  if (tba_pfOn && r.fs != null) f = r.fs;
  else while (r.frames != null && i < r.frames.length && f == "") { if (!tba_jnHas(r.frames[i], tba_jnSkip)) f = tba_jnFn(r.frames[i]); i++; }
  f;
};
// whether a text holds one of the list's
tba_jsIn = function(f, l) { var got = false; for (x in l) if (!got && f.indexOf(x) >= 0) got = true; got; };
// a timer tba_jsCand takes (land: a hit's landing): whether its use waits for it (THE WAITS); counted for the look's input
// when it does (cnew), counted apart when not (n.free)
tba_jsCounted = function(r, land) {
  var ok = tba_jsWaits(land, r.cause);
  if (ok) tba_jsTab().cnew.push(r.stamp); else tba_jsTab().n.free++;
  ok;
};
// timer ts has fired: out of its use's waiting list
tba_jsFired = function(ts, act) {
  var tr = tba_jnFind(ts); var u = tr == null ? null : tr.jsU;
  if (u != null) {
    var i = u.tm.indexOf(ts); if (i >= 0) { u.tm.splice(i, 1); u.tf.push(ts); }
    if (act && u.ta.indexOf(ts) < 0) u.ta.push(ts);
  }
  0;
};

// ---- the hand-off: each new record into the table (live and in the replay). (perf stage 6, step 3) Its part of the
// hand-off's answer (THE STRIKES' PASSES AND WALKS IN THE DLL, below), asked at the first record of a hand-off the strikes
// take, for it and the records after it in the list (a hand-off's records are the list's last), and read here record by
// record in their order (tba_jsW). A record that is not the next one the answer covers (another battle or list, a record
// passed over, one past the list's end when it was asked) asks again from itself. Another list is told by its place alone
// (the list's record at the next place not r), never by comparing the lists with ==, which the game's interpreter does not
// answer as the same list or not (journal.hx THE LIST TOLD BY ITS STAMPS; the correctness review of 2026-12-21's note).
// The answer read: its battle, its items, the next item, the first place it covers, the next place, the list's length when
// asked
// == perf stage 6 == (step 5b, journal.hx THE BOUNDARY) EACH ITEM BY ITS RECORD'S STAMP. A record kept out of the readers'
// list (a timer) is not handed here: the hand-off gives the strikes its range (tba_jsStart: its first and last records'
// stamps, every one counted, journal.hx tba_jnHanded's k[10] and k[11]), the answer is asked once for the range, and each
// record handed applies the items before it (a kept-out record's, on its view: journal.hx tba_jnFind) and then its own; the
// range's end applies the rest (tba_jsHandEnd). A record handed outside a range asked (a replay's, a record passed over)
// asks from itself to the list's end, as before. The answer read: its battle, its items, the next item, the stamps it covers
tba_jsW = {bn: -1, x: null, i: 0, lo: 0, hi: -1, run: false, due: false, r1: null};
tba_jsHandRec = function(r) {
  var t = tba_jsTab(); var w = tba_jsW;
  t.newest = r.stamp;
  if (w.due) tba_jsAskDue();
  if (w.bn != tba_jnBN || r.stamp < w.lo || r.stamp > w.hi) tba_jsEach(r);
  tba_jsUpTo(r.stamp, r);
  0;
};
// the items before stamp s applied, each on its record (found by its stamp: a kept-out record's view), then r's own (the one
// place an item's layout is read)
tba_jsUpTo = function(s, r) {
  var w = tba_jsW; var x = w.x;
  while (w.i < x.length && x[w.i] < s) { var i = w.i; w.i = i + 5; var y = tba_jnFind(x[i]); if (y != null) tba_jsRec(y, x[i + 1], x[i + 2], x[i + 3], x[i + 4]); }
  if (r != null && w.i < x.length && x[w.i] == s) { var j = w.i; w.i = j + 5; tba_jsRec(r, x[j + 1], x[j + 2], x[j + 3], x[j + 4]); }
  0;
};
// the answer from r on: the dll's, else the readers' own (r not in the list: its own alone), the reading set to its start
tba_jsEach = function(r) {
  var w = tba_jsW; var at = tba_jsAt(r);
  var x = at >= 0 ? tba_jsAsk(r, at) : null;
  var nat = x != null || (at >= 0 && tba_jtOut == true);      // (a missed answer covers what the dll's would have)
  if (x == null) x = nat ? tba_jsMissed(r.stamp, tba_jnNewest()) : tba_jsAns0(r, at);
  w.bn = tba_jnBN; w.x = x; w.i = 0; w.run = false; w.lo = r.stamp;
  w.hi = at < 0 ? r.stamp : (nat ? tba_jnNewest() : tba_jnRecs[tba_jnRecs.length - 1].stamp);      // (the dll's answer covers the store's records from r on, the readers' own the list's)
  0;
};
// (step 5b) the hand-off's range: its first and last records' stamps, set down at the call (r1: the hand-off's first record
// the list holds, null none, for the check), and the range's end, the items left applied (a kept-out record after the last
// one handed). (Step 5; the merge review of steps 2 to 4, finding 1) The answer is asked when it is first needed, at the
// range's first record handed (tba_jsHandRec, inside journal.hx tba_jrHand) or at its end when no record of it was handed
// (every one kept out): after capture's ties (tba_cvFrame, tba_jrwFrame), as src\jstrikes.cpp takes a record's place in the
// tree to be settled, and as master asked it. (The 5b5 review's finding 2, (a) and (d)) A range the dll does not answer is
// asked once: with timers kept out of the list (journal.hx tba_jtOut) it is one missed answer for the whole range
// (tba_jsMissed, its jn_store row, a range of kept-out records only included), covered by the empty answer, so nothing of it
// is applied and no record of it asks again; with the boundary off, the readers' own answer from its first record, which the
// list holds, as tba_jsEach would make it at that record. Only a range neither can read (the list not the store's, -2, with
// the boundary off) is left to each record handed, as before
tba_jsStart = function(lo, hi, r1) {
  var w = tba_jsW; w.due = false; w.run = false;      // (the three-small review's finding 1: a hand-off a reader fault cut short leaves run set; its items are not this hand-off's)
  if (lo != 0 && tba_jtOn) { w.bn = tba_jnBN; w.lo = lo; w.hi = hi; w.r1 = r1; w.run = false; w.due = true; }
  0;
};
tba_jsAskDue = function() {
  var w = tba_jsW; var x = null; var r = null; w.due = false;
  if (w.bn == tba_jnBN) {
    var lo = w.lo; var at = tba_jtAt(tba_jnRecs, lo);      // (a record the list holds is asked through tba_jsAsk, as at a record handed, so the dev build's check sees it; a kept-out one, -3, by its stamp, with no view made)
    if (at >= 0 && at < tba_jnRecs.length && tba_jnRecs[at].stamp == lo) { r = tba_jnRecs[at]; x = tba_jsAsk(r, at); }
    else if (at == -3) x = tba_jsAskOut(lo, w.r1);
    if (x == null && tba_jtOut == true) x = tba_jsMissed(lo, w.hi);
    else if (x == null && r != null) { x = tba_jsAns0(r, at); w.hi = tba_jnRecs[tba_jnRecs.length - 1].stamp; }      // (the span tba_jsEach gives the readers' own answer)
  }
  if (x != null) { w.x = x; w.i = 0; w.run = true; } else { w.bn = -1; w.run = false; }
  w.r1 = null;
  0;
};
tba_jsHandEnd = function() {
  var w = tba_jsW;
  if (w.due) tba_jsAskDue();
  if (w.run && w.bn == tba_jnBN) { tba_jsUpTo(w.hi + 1, null); tba_jsTab().newest = w.hi; }
  w.run = false;
  0;
};
// r's place in the records list, -1 none: the store's find alone, told by being the same object there. A list the store does
// not hold (-2) takes none, with a row (journal.hx THE STORE'S ANSWER MISSING, as tba_jnFind), and a place that does not
// hold r is none too: never a walk of the list (the architecture review of 2026-12-21, MUST-FIX 1). With none, tba_jsEach
// answers r alone, the same item r has in the list's answer (an item reads only the record and its chain). (The tests in the
// order before the review: a place found costs what it did, the -2 tested only when none is)
tba_jsAt = function(r) {
  var i = tba_jtOn ? tba_jtAt(tba_jnRecs, r.stamp) : -1;
  if (i < 0 || i >= tba_jnRecs.length || tba_jnRecs[i] != r) { if (i == -2) tba_jtMiss("record " + r.stamp + "'s place for the strikes' hand-off"); i = -1; }
  i;
};
// one record's item, read by tba_jsHandRec (c its class, us the stamp of the record its use is made from, ft the timer its
// timer link fires, 0 none, and xv: for 2, 1 a hit's landing; for 5, the record its parent's use is made from), applied to
// the table and the uses as tba_jsHandRec applied it before step 3, in the same order: a number drawn (0) its ties; any other
// its use (but 3), the timer fired, then an action's (1) hit, a waited timer's (2) wait, a turn's start (4), a skill's (5)
// fallback end; 3 a timer not waited for whose link fires one, 6 any other record (its use alone)
tba_jsRec = function(r, c, us, ft, xv) {
  var t = tba_jsTab();
  if (c == 0) tba_jsDrawn(r);
  else {
    var u = null;
    if (c != 3) u = r.jsU != null ? r.jsU : tba_jsUseAt(r, us);
    if (ft != 0) tba_jsFired(ft, c == 1);
    if (c == 1) {
      var ty = tba_jsType(r);
      if (ty == 0) { if (u.t0 == 0) u.t0 = r.stamp; }
      else if ((ty == 1 || (ty == 7 && r.dmg != "immune")) && !tba_jsNoUnit(r)) {
        u.recs.push(r.stamp); tba_jsOpen(u); if (u.r1 < 0) u.r1 = r.frame;
        t.recs.push([r.stamp, tba_jrGet(r, "u"), ty == 7 ? "#7" : tba_jrGet(r, "ty"), tba_jrGet(r, "sg") == "1", tba_jrGet(r, "d"), u]);
      }
    } else if (c == 2) { if (tba_jsCounted(r, xv == 1)) { u.tm.push(r.stamp); u.tt.push(r.stamp); u.tc.push(r.cause + " " + r.frame); tba_jsOpen(u); } }
    else if (c == 4) t.lastTs = r.stamp;
    // the fallback end: the same unit's next skill ends its earlier uses (not a skill made inside one of them: Roll Dice's
    // chained skill, made under its timer, is its own use and leaves Roll Dice's to finish)
    else if (c == 5 && u.u != null) {
      var pr = r.parent != 0 ? tba_jnFind(r.parent) : null;
      var pu = pr == null ? null : (pr.jsU != null ? pr.jsU : tba_jsUseAt(pr, xv));
      for (o in t.open) if (o != u && o != pu && o.kind == "skill" && o.u == u.u && o.st < r.stamp && o.force == "") o.force = "the next skill";
    }
  }
  0;
};
// == perf stage 6, step 3 == (2026-12-21; dev\PLAN_stage6.md section 15) THE STRIKES' PASSES AND WALKS IN THE DLL. What a
// hand-off's records do to the table (each one's class by its kind, the record its use is made from, the timer its timer
// link fires, a timer's test, a skill's parent's use) and a record's use asked later (tba_jsUseOf) read only the records and
// the store, so they are an answer: the dll's (src\jstrikes.cpp), or, when it gives none, the readers' own (tba_jsAns0,
// tba_jsStep0: the way back). One function reads the hand-off's answer (tba_jsHandRec, above) and one applies each record's
// part (tba_jsRec), so either way is applied by the same code, which keeps the table, the uses and every read of a record's
// inputs and the cards, as before. The kinds and the function's tests are tables (tba_jsTables, in src\jstrikes.h's T_*
// order: the dll names none), which the readers' own code reads too and the dll is handed each time these readers load; all
// are this file's. The battle's core (journal.hx tba_jnCore) is not among them: the dll's store is handed it at every lookup
// and tells a core function itself (Store::on_core), as tba_jsCand's tba_jnHas(f, tba_jnCore) does here.
// tba_jsNat (pump.cpp sets it with the entries, on by default; TBA_NATIVE set and not naming strikes turns it off) asks the
// dll first (tba_jsAsk, tba_jsUseAsk); a null answer (the store does not hold the records list or the record, a fault, which
// counts toward the journal's pause) runs the readers' own code, except a hand-off's with timers kept out of the list
// (journal.hx tba_jtOut), which is a missed answer with nothing applied (tba_jsMissed, below; step 5b's step 5); an empty
// one, nothing to do. It reads no setting: the waits (tba_jsCounted, which follow tba_jsWaitLand and tba_jsWaitOther) stay
// the readers'. The dev build's check of one against the other is a dev file's (journal_jscheck.hx), which keeps the dll's
// answer, and with none leaves the fallback to this file, as without the check
tba_jsNat = false; tba_jsHandN = null; tba_jsUseN = null; tba_jsCapN = null; tba_jsNumN = null;
tba_jsKDrawn = ["drawn"]; tba_jsKAction = ["action"]; tba_jsKTimer = ["timer"]; tba_jsKTurn = ["turn.start"]; tba_jsKSkill = ["skill"];
// (perf/strikes-capture) the capture's words (src\jstrikes.h CK_*): the inputs' keys (a unit's id, a Damage's id, the type,
// skipGrouping, wasBlocked), then the text of an action's type that makes it a hit, and a flag's value
tba_jsCapK = ["u", "d", "ty", "sg", "wb", "1", "1"];
tba_jsTables = [tba_jsStepKinds, tba_jsKDrawn, tba_jsKAction, tba_jsKTimer, tba_jsKTurn, tba_jsKSkill, tba_jsLand, tba_jsContent, tba_jsVisual, tba_jsSound, tba_jsNotFrom, tba_jsNotIn, tba_jsNotEnd, tba_jsCapK];
tba_jsNone = [];      // (the readers' one empty answer: nothing to do; never added to)
// the dll's answer, or null: for a hand-off's records from r (at its place) to the list's end (tba_jsAsk), or the stamp of
// the record r's use is made from (tba_jsUseAsk). Both are here, beside the switch and the tables, so the dev build's check
// wraps them under this file's one mark (tba_jskW)
tba_jsAsk = function(r, at) { tba_jsHandN != null && tba_jtOn ? tba_jsHandN(tba_jnRecs, r) : null; };
// (step 5b's step 5) the range's ask from a first record kept out of the list, by its stamp (r1: the hand-off's first record
// the list holds, null none, which only the dev build's check reads). THE BOUNDARY WITH NO WAY BACK: with timers kept out of
// the store's list (journal.hx tba_jtOut), the readers' own answer, which walks the list, would leave out their items, so a
// range the dll does not answer is a missed answer, one jn_store row for the range (journal.hx tba_jtMissAs, its words naming
// the family's answer, not the store), nothing applied (tba_jsMissed, from tba_jsAskDue once for the hand-off's range, or
// tba_jsEach from a record handed outside one: the stamps lo to hi). The readers' own stays for the boundary off, the
// replays' lists and the dev build's check. A family that comes up off at a lookup with the boundary on turns the journal
// off for the session instead (pump.cpp nat_lookup, THE BOUNDARY NEEDS ITS FAMILIES; the 5b5 review's finding 1)
tba_jsMissed = function(lo, hi) { tba_jtMissAs("the strikes' answer for the records of stamps " + lo + " to " + hi + " not given by the dll (the family faulting or declining it, or a list or record the store does not hold); nothing applied, timers being kept out of the readers' list (their own code has no way back)"); tba_jsNone; };
tba_jsAskOut = function(lo, r1) { tba_jsHandN != null && tba_jtOn ? tba_jsHandN(tba_jnRecs, lo) : null; };
tba_jsUseAsk = function(r) { tba_jsUseN != null && tba_jtOn ? tba_jsUseN(tba_jnRecs, r) : null; };
// (perf/strikes-capture, 2026-12-23; dev\PLAN_stage6.md 14.4, "After A2") THE STRIKES' CAPTURE IN THE DLL. What a record's
// capture reads of the game, asks of the ids and writes to its inputs (tba_jsCapture), and what a number with no journal note
// reads and asks (tba_jsNumber), are the dll's (src\jstrikes.cpp Strikes::cap and num, through the shared game reads), asked
// here at each record handed and at each such number, the ids in this file's order. The dll's capture writes the inputs
// itself and answers the one empty list; its number's reads are an answer (tba_jsNumAns0's shape). Null: declined (the shared
// game reads or the inputs off at this lookup, or their check in place without the strikes': pump.cpp js_cap_ok) or a fault,
// and the readers' own answer (tba_jsCapAns0, applied by tba_jsCapApply0; tba_jsNumAns0) is the way back. The dev build's
// check wraps both asks (journal_jscheck.hx): with it in place the dll writes nothing and its ids' asks only look, and its
// answer, the writes it would make, is compared with the readers' own, which are applied
tba_jsCapAsk = function(r) { tba_jsCapN != null ? tba_jsCapN(r, tba_fullPairs) : null; };
// the readers' own answer for a hand-off's records (the way back; src\jstrikes.cpp Strikes::hand): from place at to the
// list's end, or r alone when it is not in the list (at -1). Five numbers for each record the table takes: its stamp (step 5b; its place less at before),
// its class (tba_jsRec), the stamp of the record its use is made from (0 none), the stamp of the timer its timer link fires
// (0 none; only a timer a use may wait for), and x (for 2, 1 a hit's landing; for 5, the record its parent's use is made
// from, 0 no parent in the list). A timer not waited for whose link fires none has none
tba_jsAns0 = function(r, at) {
  var o = tba_jsNone; var l = tba_jnRecs; var p = at; var b = at;
  if (at < 0) { l = [r]; p = 0; b = 0; }
  var z = l.length;
  while (p < z) {
    var y = l[p]; var k = y.kind; var c = -1; var u = 0; var f = 0; var x = 0;
    if (tba_jsKDrawn.indexOf(k) >= 0) c = 0;
    else {
      if (y.tlink != 0) { var q = tba_jnFind(y.tlink); if (q != null && tba_jsKTimer.indexOf(q.kind) >= 0 && tba_jsCandOf(q) >= 0) f = y.tlink; }
      if (tba_jsKAction.indexOf(k) >= 0) c = 1;
      else if (tba_jsKTimer.indexOf(k) >= 0) { var cd = tba_jsCandOf(y); if (cd >= 0) { c = 2; x = cd; } else if (f != 0) c = 3; }
      else if (tba_jsKTurn.indexOf(k) >= 0) c = 4;
      else if (tba_jsKSkill.indexOf(k) >= 0) { c = 5; var pq = y.parent != 0 ? tba_jnFind(y.parent) : null; if (pq != null) x = tba_jsStep0(pq); }
      else c = 6;
      if (c > 0 && c != 3) u = tba_jsStep0(y);
    }
    if (c >= 0) { if (o.length == 0) o = []; o.push(y.stamp); o.push(c); o.push(u); o.push(f); o.push(x); }      // (perf stage 6, step 5b: each item by its record's stamp, EACH ITEM BY ITS RECORD'S STAMP above)
    p++;
  }
  o;
};
// a number drawn: the records it draws, or none (said as before at the look)
tba_jsDrawn = function(r) {
  var t = tba_jsTab(); t.n.drawn++;
  var du = tba_jrGet(r, "u"); var dty = tba_jrGet(r, "ty"); var did = tba_jrGet(r, "d");
  var blk = tba_jrGet(r, "wb") == "1" || dty == "Blocked";
  var tied = [];
  if (du != null) {
    // by its own Damage: a miss, a skipGrouping hit (the record's own Damage drawn alone)
    if (did != null) { var i = t.recs.length - 1; while (i >= 0 && tied.length == 0) { var x = t.recs[i]; if (x[4] == did) tied.push(x); i--; } }
    // (by unit and type: every record of the unit and type not tied yet, the game summing into one pending number the hits
    // that land while it waits; a hit lands at its delay, after records written later may have, so no record is cut off
    // by an earlier number. A record left untied (never drawn) takes a later number of its kind, which then is not said
    // bare: a number lost is the safer error, a line said twice the worse)
    if (tied.length == 0) {
      var j = t.recs.length - 1;
      while (j >= 0) {
        var y = t.recs[j];
        if (y[0] < r.stamp && y[1] == du && (blk ? y[2] == "#7" : (y[2] == dty && y[2] != "Miss" && !y[3]))) { var yr = tba_jnFind(y[0]); if (yr != null && yr.jsD == null) tied.push(y); }
        j--;
      }
    }
    // (none: a skipGrouping hit not drawn by its own Damage, drawn in the sum instead. The live run's Flurry: four
    // skipGrouping records, three drawn at once by their own Damage, the first one's (written by the battle core) drawn
    // 14 frames later in CharacterActor.update with no Damage of its own nor the flag; it had been said bare, "Knight takes
    // 23." before "Knight takes 23, 3 times, 22.")
    if (tied.length == 0 && !blk) {
      var j2 = t.recs.length - 1;
      while (j2 >= 0) {
        var y2 = t.recs[j2];
        if (y2[0] < r.stamp && y2[1] == du && y2[2] == dty && y2[2] != "Miss" && y2[3]) { var yr2 = tba_jnFind(y2[0]); if (yr2 != null && yr2.jsD == null) tied.push(y2); }
        j2--;
      }
    }
  }
  for (z in tied) {
    var zr = tba_jnFind(z[0]);
    if (zr != null) { var was = zr.jsD != null; zr.jsD = r.stamp; if (zr.jsO != null) tba_jsDisp(zr.jsO, r.stamp, !was); }
    if (z[5].d1 < 0) z[5].d1 = r.frame;
  }
  r.jsTied = tied.length;
  // (none still: a later number of records an earlier number tied, the game drawing one hit at once and summing the
  // next ones into a number it draws later, in CharacterActor.update. A number with a record of its unit and kind
  // written in the 120 frames before it is not said bare: a number lost is the safer error)
  var again = false;
  if (tied.length == 0 && du != null) {
    var k2 = t.recs.length - 1;
    while (k2 >= 0 && !again) {
      var w = t.recs[k2]; var wr = tba_jnFind(w[0]);
      if (wr != null && wr.frame < r.frame - 120) k2 = 0;      // (the records in the order written: none older is near)
      else if (w[0] < r.stamp && w[1] == du && (blk ? w[2] == "#7" : (w[2] == dty && w[2] != "Miss"))) {
        again = true;      // (a display event of that record's strike: THE DISPLAY EVENTS)
        if (wr != null) { if (wr.jsO != null) tba_jsDisp(wr.jsO, r.stamp, false); else { if (wr.jsA == null) wr.jsA = []; wr.jsA.push(r.stamp); } }
      }
      k2--;
    }
  }
  if (tied.length > 0) t.n.tied++;
  else if (again) t.n.again++;
  else if (du != null && tba_jrCardOf(du, "dummy") != "1") t.untied.push(r);
  0;
};
// ---- THE DISPLAY EVENTS (the owner, 2026-12-11 about 5:30 PM: "Compose at the record, drop in animation by animation";
// dev\REBUILD_stage6.md "Display events"). Each strike composed (tba_jsDecide, tba_jsKeyTake) is an output: its use, its
// records, the newest record handed off when it was composed. Its display events are the numbers drawn that show its
// records: the number each record is tied to (tba_jsDrawn), and a later number of the same unit and kind within 120 frames
// that ties none (tba_jsDrawn's "again": a hit landing after the number that tied it, drawn as a separate number). Once
// every record is tied the output is shown (n.shown; dev row jn_disp: its numbers, each with its frame), and a later
// number after that writes a further row. The shared queue (rebuild/delivery) drops the line at the first of them, its
// render's start (the owner, about 6:57 PM), or at once when none is to come; this file holds no line and orders none. A record not found (dropped from the ring) is not waited for. In the replay too.
tba_jsOut = function(u, recs) {
  var t = tba_jsTab(); var o = {u: u, recs: recs, at: tba_jsNewest(t), drawn: [], left: 0, done: false};      // (perf stage 6, step 5a: tba_jsNewest)
  t.n.outs++; t.wait.push(o); u.outs.push(o); if (tba_jcOn) tba_jcDec.push(recs);      // (the composer takes the decision at its look)
  for (s in recs) {
    var r = tba_jnFind(s);
    if (r != null) {
      r.jsO = o;
      if (r.jsD == null) o.left++; else tba_jsDisp(o, r.jsD, false);
      if (r.jsA != null) for (a in r.jsA) tba_jsDisp(o, a, false);
    }
  }
  if (o.left == 0) tba_jsShown(o);
  0;
};
// a number drawn (its stamp ds) showing output o; tie, the first number tied to one of its records
tba_jsDisp = function(o, ds, tie) {
  if (o.drawn.indexOf(ds) < 0) {
    o.drawn.push(ds);
    if (tba_dvOn && o.drawn.length == 1) tba_dvShown(o);      // (rebuild delivery, the owner about 6:57 PM: the line drops as its render starts, its first number drawn, journal.hx DELIVERY)
    if (o.done) { tba_jsTab().n.later2++; if (tba_jnDev) tba_jnRows.push(["jn_disp", o.u.st + " " + o.u.kind + " | a later number " + tba_jsStampAt(ds) + " | records " + o.recs.join(",")]); }
  }
  if (tie) { o.left--; if (o.left == 0) tba_jsShown(o); }
  0;
};
tba_jsStampAt = function(ds) { var dr = tba_jnFind(ds); ds + (dr == null ? "" : " f" + dr.frame); };
tba_jsShown = function(o) {
  var t = tba_jsTab(); o.done = true; t.n.shown++; t.wait.remove(o);
  if (tba_dvOn) tba_dvShown(o);      // (rebuild delivery: the strike's display event, "js" and its first record, fired at its first number, tba_jsDisp, or here when none is to come; journal.hx DELIVERY)
  if (tba_jnDev) { var fs = []; for (ds in o.drawn) fs.push(tba_jsStampAt(ds)); tba_jnRows.push(["jn_disp", o.u.st + " " + o.u.kind + " | shown | records " + o.recs.join(",") + " | composed at " + tba_jsStampAt(o.at) + " | numbers " + (fs.length == 0 ? "none" : fs.join(", "))]); }
  0;
};
// a use's records not yet said
tba_jsUnsaid = function(u) { var r = []; for (s in u.recs) if (u.said.indexOf(s) < 0) r.push(s); r; };

// ---- the look's decision (live and in the replay): fired, the timers the look found fired; te, the turn passing (the
// newest record handed off before this frame: the uses up to it are ended), 0 none; end, the battle's end. Gives the
// strikes, each [use, the record stamps, why]
tba_jsDecide = function(fired, te, end) {
  var t = tba_jsTab(); var out = []; var keep = [];
  for (s in fired) tba_jsFired(s, false);
  for (u in t.open) {
    var un = tba_jsUnsaid(u); var why = "";
    if (end) { why = "the battle's end"; u.tm = []; }
    else if (te > 0 && u.st <= te) { why = "the turn passing"; u.tm = []; }
    else if (u.force != "") { why = u.force; u.tm = []; }
    else if (u.tm.length == 0) why = "complete";
    if (why != "" && un.length > 0) { for (s2 in un) u.said.push(s2); var at = out.length; while (at > 0 && out[at - 1][0].st > u.st) at--; out.insert(at, [u, un, why]); u.strikes++; tba_jsOut(u, un); }      // (in the order of their uses)
    if (u.tm.length > 0 || tba_jsUnsaid(u).length > 0) keep.push(u); else u.isOpen = false;
  }
  t.open = keep;
  out;
};

// ---- LIVE: the capture at the hand-off (tba_jrHook), the poll at the look, the speech
// The inputs (dev\REPLAY_INPUTS.md, "Stage 6's keys"), only those the decisions read: on a hit's record (type 1) its type
// (ty) and skipGrouping (sg); on a skill record its unit (u; stage 2 gives every battle record its unit and Damage, u and
// d); on a number drawn its unit (u, the Damage's target), type (ty), its Damage's id when a record carries that Damage
// (d: a miss, a skipGrouping hit), skipGrouping (sg) and wasBlocked (wb). The rest of what a strike says (the values, the
// delays, the target of the skill) is read from the game's objects when it is said, as today.
// (perf/strikes-capture) The dll's capture first (tba_jsCapAsk, THE STRIKES' CAPTURE IN THE DLL); with none, the readers' own
tba_jsCapture = function(r) {
  if (tba_jsOn) {
    if (tba_jsCapAsk(r) == null) tba_jsCapApply0(r, tba_jsCapAns0(r));
    tba_jsHandRec(r);
    // (THE FALLBACK) the Damages a use holds, so the old readers' records no use holds are known (tba_jsOld)
    if (r.kind == "action" && r.dm != null && r.jsU != null && r.jsU.recs.indexOf(r.stamp) >= 0) { tba_jsHeld.push(r.dm); if (tba_jsHeld.length > 400) tba_jsHeld.shift(); }
  }
  0;
};
// the readers' own capture of a record (the way back; src\jstrikes.cpp Strikes::cap): the inputs it writes, each key then its
// value, in the order written (tba_jsCapApply0, through tba_jrIn, which cleans the value's text), the ids asked in this order
tba_jsCapAns0 = function(r) {
  var x = []; var k = r.kind; var K = tba_jsCapK;
  if (tba_jsKAction.indexOf(k) >= 0) {
    if (tba_jrGet(r, K[0]) == null) { var u = tba_jrUid(r.unit); if (u != null) { x.push(K[0]); x.push(u); } }
    if (r.dm != null && tba_jrGet(r, K[1]) == null) { var d = tba_jrDid(r.dm, r); if (d != null) { x.push(K[1]); x.push(d); } }
    if (r.b != null && Std.string(r.b.type) == K[5] && r.dm != null) {
      x.push(K[2]); x.push(Std.string(r.dm.type));
      if (Reflect.field(r.dm, "skipGrouping") == true) { x.push(K[3]); x.push(K[6]); }
    }
  } else if (tba_jsKSkill.indexOf(k) >= 0) { var su = tba_jrUid(r.unit); if (su != null) { x.push(K[0]); x.push(su); } }
  else if (tba_jsKDrawn.indexOf(k) >= 0 && r.a != null) {
    var o = r.a; var tg = Reflect.field(o, "target");
    if (tg != null) { var tu = tba_jrUid(tg); if (tu != null) { x.push(K[0]); x.push(tu); } }
    x.push(K[2]); x.push(Std.string(o.type));
    var od = tba_jrDid(o, null); if (od != null) { x.push(K[1]); x.push(od); }
    if (Reflect.field(o, "skipGrouping") == true) { x.push(K[3]); x.push(K[6]); }
    if (Reflect.field(o, "wasBlocked") == true) { x.push(K[4]); x.push(K[6]); }
  }
  x;
};
tba_jsCapApply0 = function(r, x) { var i = 0; while (i + 1 < x.length) { tba_jrIn(r, x[i], x[i + 1]); i = i + 2; } 0; };
tba_jrHook(tba_jsCapture);
tba_jrSets.push(["journal_strikes", function() { tba_jsOn ? 1 : 0; }]);
// (journal.hx tba_jnTake, each frame) the newest record handed off by this pump's end: a turn start newer than it was
// handed off in the next pump
tba_jsPumpEnd = function(frame) { var t = tba_jsTab(); t.pumpNewest = tba_jsNewest(t); t.pumpFrame = frame; 0; };      // (perf stage 6, step 5a: tba_jsNewest)
// the look's poll: the waiting timers the game has fired (finished, or gone from its list) that wrote no record. (perf/sync-
// native step 2 (a)) Each asked of its end note first (journal.hx THE WAITS ON A TIMER'S END); the game's list walked only
// at its end, or every look for one whose end no note will tell (his ruling e7520f5, test 3: data not otherwise easily
// had), and beside every answer in the dev build's check
tba_jsPoll = function() {
  var t = tba_jsTab(); var got = []; var lst = null;
  for (u in t.open) for (ts in u.tm) {
    var tr = tba_jnFind(ts); var tm = tr == null ? null : tr.a; var w = tm == null ? -1 : tba_jtwGone(ts);
    if (lst == null && w != 0) lst = tba_timerList();
    if (tba_jtwGo(tm, w, lst, "the strikes' waited timer " + ts)) got.push(ts);
  }
  got;
};
// the look (once; again at the battle's end): the decision, its inputs written, the strikes kept to be said in order
tba_jsLook = function(te, end) {
  // (the turn passing: the uses before the newest turn start, when this pump handed it off; else every use so far)
  var t = tba_jsTab(); var fired = tba_jsPoll(); var tes = te ? (t.lastTs > t.pumpNewest ? t.lastTs - 1 : tba_jsNewest(t)) : 0;      // (perf stage 6, step 5a: tba_jsNewest)
  var got = tba_jsDecide(fired, tes, end);
  // (one input "js" for each decision that had an input or said something: the timers counted since the last (an answer,
  // tba_jsCand and tba_jsCounted), the timers found fired, the turn passing's stamp, the battle's end, and beside them for the check, what
  // it said)
  if (t.cnew.length > 0 || fired.length > 0 || tes > 0 || end || got.length > 0) { var ss = []; for (x in got) ss.push(tba_jsSaidKey(x)); tba_jrLookIn("js", t.cnew.join(",") + "/" + fired.join(",") + "/" + tes + "/" + (end ? 1 : 0) + "/" + ss.join(",")); t.cnew = []; }
  0;
};
// a strike as the look's input "said" names it: the use's stamp, its records' count, why (c complete, s the next skill,
// t the turn passing, e the battle's end)
tba_jsSaidKey = function(x) { var w = x[2] == "complete" ? "c" : (x[2] == "the next skill" ? "s" : (x[2] == "the turn passing" ? "t" : "e")); x[0].st + ":" + x[1].length + ":" + w; };
tba_jsLookOnce = function() { var t = tba_jsTab(); if (t.lookN != tba_lookN) { t.lookN = tba_lookN; tba_jsLook(false, false); } 0; };

// ---- the old readers' hooks (battle.hx, each line holding "tba_js")
// the turn passing (tba_burstTurnEnd), before the turn's blocks are let go
// (before this look's records are read: a strike's records read already are said now, the rest wait for their reading)
tba_jsTurnEnd = function() { var t = tba_jsTab(); t.lookN = tba_lookN; tba_jsLook(true, false); 0; };
// after the look's records (tba_syncBattle): every strike ready, then the hits and blocks no use holds and the numbers no
// record stands behind (THE FALLBACK); a resync while a use waits
tba_jsAfter = function(out, end) {
  var t = tba_jsTab(); tba_jsLookOnce();
  if (end && t.open.length > 0) tba_jsLook(false, true);
  0;
};
// the battle's end (postBattle): every use ends
// a key (sync.hx): a volley still firing goes to the speech history only, as today (a key stops everything)
// (the decision is the replay's too: the volleys still firing, their records taken, named in the look's input "jk")
tba_jsKeyTake = function() {
  var t = tba_jsTab(); var got = [];
  for (u in t.open) if (u.tm.length > 0 && tba_jsVolley(u, true)) { var un = tba_jsUnsaid(u); if (un.length > 0) { for (s in un) u.said.push(s); u.strikes++; got.push([u, un, "a key"]); tba_jsOut(u, un); } }
  got;
};
tba_jsKey = function(out) {
  var t = tba_jsTab(); var got = tba_jsKeyTake();
  if (got.length > 0) { var ks = []; for (x in got) { ks.push(x[0].st + ":" + x[1].length); t.n.key++; } tba_jrLookIn("jk", ks.join(",")); }
  0;
};
// a use's counted timers in groups started in one frame from one cause, three or more of whose firings wrote a battle
// record: a volley (Missile Barrage, Missile Pod), said in the order fired. all (a key while it fires): three or more
// timers in the group, one firing having written a record (a hit's landing timers, which write none, are no volley)
tba_jsVolley = function(u, all) {
  var keys = []; var cnt = []; var cna = []; var i = 0;
  while (i < u.tt.length) {
    var at = keys.indexOf(u.tc[i]); if (at < 0) { keys.push(u.tc[i]); cnt.push(0); cna.push(0); at = keys.length - 1; }
    cnt[at] = cnt[at] + 1; if (u.ta.indexOf(u.tt[i]) >= 0) cna[at] = cna[at] + 1;
    i++;
  }
  var r = false; var j = 0; while (j < keys.length) { if (all ? cnt[j] >= 3 && cna[j] >= 1 : cna[j] >= 3) r = true; j++; }
  r;
};
// (journal.hx tba_jnHealth) the battle's counts
tba_jsHealth = function() {
  var n = tba_jsTab().n;
  "; the strikes (journal_strikes on): " + n.strikes + " strikes (" + n.done + " complete, ended by the next skill " + n.skill + ", the turn passing " + n.turn + ", the battle's end " + n.end + "; " + n.later + " later strikes of a use; " + n.vol + " volleys; " + n.key + " to the history at a key), "
    + n.recs + " records; " + n.free + " timers not waited for (no record its strike says written by their firing); display events: " + n.outs + " strikes composed, " + n.shown + " shown (every record's number drawn), " + tba_jsTab().wait.length + " not shown yet, " + n.later2 + " later numbers of a strike shown; " + n.stand + " hits flagged missed said as hits; numbers drawn " + n.drawn + ", " + n.tied + " tied to records, " + n.again + " later numbers of records tied already, " + n.missing + " with no journal note" + (n.unhanded > 0 ? ", " + n.unhanded + " whose record's hand-off the strikes had no answer for" : "") + "; taken as before: " + n.oldH + " hits and " + n.oldB + " blocks no use holds, " + n.before + " numbers no record stands behind said bare, " + n.paired + " numbers of hits taken as before";
};

"tba ok"
