// readers/journal.hx - THE BATTLE JOURNAL'S READERS: the dev build and (2026-12-11, rebuild stage 2) the ride build
// (manifest.txt "ride:"; tools/embed_readers.py keeps this file whole in both and leaves it out of a release, and leaves
// every line of the other files holding "tba_jn" out of the ride build and a release, and every line holding "tba_jr" out
// of a release). The shadow below runs in the dev build only: tba_jnDev, set by the dev build's journal_dev.hx.
//
// Hooks stage 1 (2026-12-10; dev\HOOKS_STAGE1.md). The owner: "We just need to track causality accurately and
// sequentially."; "Build all of the hooks. Keep the ride build free."; "the output is fine right now." That was stage 1:
// the journal built its tree beside the old readers and compared. It speaks now: the families read its records, and the
// one composer and delivery (DELIVERY, below) say their lines from them. (Corrected 2026-12-21, perf stage 6's step 1:
// this said nothing here speaks.)
//
// What comes in (pump.cpp, THE JOURNAL'S HAND-OFF): in the game, the records the dll's record store kept, each frame, as
// objects (THE RECORD STORE IN THE DLL, below; tba_jnHanded). Offline, the tools hand tba_jnNotes the hooks' notes, in the
// order the game made them, each [stamp, frame, kind, flags, object, object, int, int, depth, frames, bracket, timer stamp, timer depth], then
// up to five later fields, read by place, each left off or empty when what makes it is off: the copied values as text (14th,
// CAPTURE-VALUES), the cause frame's place (15th) and the stack's three facts (16th to 18th, THE STACK'S FACTS FROM THE
// HAND-OFF), and the offline library's store adds them as the dll's does (dev\journal_test\jstore.py):
// the objects the call was given, held by reference for their identity (no value of the game's is copied: the game's
// record is read where it is kept); the game's call stack at the call, its top frames as "Class.method:line"
// (the caller first); the bracket, every frame of a journal-hooked function on the whole stack as index, function
// pairs; and, for a note made while a timer started under battle code was firing, that start's stamp.
//
// THE TREE (made by the dll's store, src\jstore.cpp, by these rules; journal.hx's own copy, the old tree, was retired at perf
// stage 6's step 1, 2026-12-21). A note made at depth d (its function's frame at index d) is open while a frame of that function stands at
// index d. A later note's parent is the most recent note still open for it: the game's stack says so, nothing is
// guessed from timing. Under a linked timer's firing, the parent is the most recent note opened inside that firing, or
// else the timer's start note: work the game deferred keeps its cause. A call cannot outlive the frame it began in (the
// game's update is one call), so a new frame closes every note. A root is a note with no parent. The cause frame is the
// first frame of the game's content among the top frames (a skill, trait, item and the like: not the engine, not the
// battle's core classes), or else the first frame of the game's code.
//
// DAMAGE RECORDS (2026-12-10, ruling 4; dev\HOOKS_STAGE1.md). Damage.block, Damage.invalidate and Damage.reduce
// (Skill.hx L397, L337, L470) each write their record by calling BattleState.addAction (L291), which is hooked. An
// addAction note whose caller (its first frame) is one of them is a damage record (verified in the decompiles, Damage,
// Carapace, Bunker, AlienDNA):
// - written by Damage.block: "block" (the shield took part of the hit and lowered it; the rest lands);
// - written by Damage.invalidate (the whole hit stopped): its immune flag decides, "immune" when true, "block" when
//   false or left unset (its default). The record does not carry the flag; the journal's hook on invalidate notes it at
//   the call (hooks.cpp, jn_optbool), and the record's note is joined to that call's note by the stack: its parent,
//   the invalidate note one frame below it (the record's Damage is a new one invalidate makes, so the two notes share no
//   Damage; they share the skill). Carapace while its shield holds (Carapace.hx L73) and Damage.block's whole-hit path
//   (L425) leave the flag unset; AlienDNA (AlienDNA.hx L49) gives it true. "nullified" only when the flag could not be
//   read (no invalidate note, or its flag unread);
// - written by Damage.reduce: "reduction".
// The cause is the effect frame: the first frame below the Damage frames that is not the engine's (Carapace's
// absorbDamageEffect, Bunker's, AlienDNA's onBeingHitPassive). A note made deeper under a Damage frame (an effect's
// onDamageBlockedEffect writing another record) is not a damage record.
//
// What is left out: a note made by the mod's calls (flag 1, the pump running; or an interpreter frame among its top
// frames), and a note made with no battle up. They still close notes (their brackets are the stack as it was), and they
// are counted.
//
// THE SHADOW. The old readers, in the dev build only, note what they inferred (the lines holding "tba_jn" in battle.hx
// and review.hx): an effect list's names before and after, the cause words of a loss, each battle record read, a shield's
// block, a break, a departure, an arrival, the turn passing, units moving. After each frame's look (tba_jnTake) each is
// matched with the journal's records: a row "jn_shadow" when they agree, "jn_disagree" when not, each naming the
// journal's cause (the root, its unit, the cause frame). The health counts of each battle are one row, "jn_health", at
// its end. Each record kept is one row, "jn_rec". The rows go to the dev events list; the disagreements and the health
// counts go to the dev log too.
//
// STAGE 2'S LOOKUPS, IN THE SHADOW ONLY (2026-12-11; dev\REBUILD_shadow.md). Nothing is said from them. For each effect
// gain, loss, break and block the old readers say, a row "jn_cause" gives the readers' cause and the journal's, agreeing
// or not; the change itself is taken from the effect list, and its record looked up from the change (FROM THE CHANGE
// TO THE CALL, below). At a battle's end, a row "jn_root" for each root whose records the readers took in more than one
// look, or took as more than one line of their own (THE ROOT QUERY, below), and one row "jn_lookups" of counts.

tba_jnKinds = ["fx.add", "fx.remove", "turn.start", "swap", "fx.clear", "turn.end", "skill", "skill.finish", "shift", "member.add", "member.remove", "action", "timer", "fire", "invalidate", "stack.add", "stack.remove", "word"];
tba_jnKinds.push("resist.add"); tba_jnKinds.push("resist.remove");      // (rebuild stage 3a: the Resist count's two hooks, hooks.cpp jn_targets[], in its order; journal_effects.hx)
tba_jnKinds.push("drawn");      // (2026-12-11, rebuild stage 6: a number drawn, hooks.cpp jn_targets after "word"; journal_strikes.hx)
// ==== (2026-12-11, rebuild stage 4, life and death; journal_life.hx) its two kinds, in the order of hooks.cpp's stage 4 block
tba_jnKinds.push("teams"); tba_jnKinds.push("death.call");
tba_jrLife = false;      // the family runs (pump.cpp sets it: the journal live, the setting journal_life on)
// ==== end of stage 4's block ====
// ==== capture-values (2026-12-12; dev\REBUILD_capture-values_2026-12-12.md) its kinds, in the order of hooks.cpp's capture-values
// block (after stage 4's): the bracket's function numbers are places in this list. CAPTURE-VALUES, below, reads them
tba_cvKinds = ["mp.adjust", "num.queue", "hp.adjust", "hp.sacrifice", "tp.add", "tp.forward", "interrupt", "sleep.start", "wake", "sleep.adjust", "bleed", "charge.add", "charge.remove", "instab", "supplies", "attr.set", "skill.learn", "use.add", "free.remove", "unit.snap"];
for (cvk in tba_cvKinds) tba_jnKinds.push(cvk);
// ==== end of capture-values' block ====
// == capture-words == (2026-12-12; journal_capwords.hx) its ten kinds, in the order of hooks.cpp's capture-words block. The
// takes' four (tba_jrwPopKinds) are journal_capwords.hx's, here from perf stage 6's step 2 so that capture's tables
// (tba_cpTables, CAPTURE IN THE DLL below) are whole where that file is not loaded
tba_jrwPopKinds = ["pop.buff", "pop.obuff", "pop.debuff", "pop.odebuff"];
tba_jnKinds.push("buff"); tba_jnKinds.push("buff.late"); for (pk in tba_jrwPopKinds) tba_jnKinds.push(pk);
tba_jnKinds.push("word.fall"); tba_jnKinds.push("pic"); tba_jnKinds.push("pic.atlas"); tba_jnKinds.push("pic.sprite");
tba_jrwFrame = function(kept) { 0; };      // (journal_capwords.hx gives the real one; this stand-in keeps the hand-off whole where that file is not loaded: the offline tests, the replays)
tba_jrwHealth = function() { ""; };      // (likewise: the family's part of the health row)
// == end of capture-words ==
// == perf stage 6 == THE TIMERS' ENDS (dev\PLAN_stage6.md section 16.6) its kind, after capture-words' as in hooks.cpp's
// table. A timer a reader waits on, asked by its start record's stamp (tba_jtWatch: 1 its end will be noted, 0 poll it), gets
// a "timer.end" note when it ends, which the store notes and never makes a record: tba_jtEnded(list, stamp) [how, frame]
// (1 its last loop ran, 2 cancelled unfinished, 3 its link lost: poll it, 4 started again), null while it has not, -2 as
// tba_jtAt; tba_jtEnds(list, after) four each (the timer's stamp, how, frame, the end note's stamp). The dll's questions,
// loaded by name (pump.cpp jt_lookup)
tba_jnKinds.push("timer.end");
// (2026-12-24, "old path off") the skill banner put up, and the attack-plus and gadget-plus pictures, as hooks.cpp's table ends
tba_jnKinds.push("banner"); tba_jnKinds.push("pic.attack"); tba_jnKinds.push("pic.gadget");
// (perf/sync-native step 2 (a), 2026-12-22) THE WAITS ON A TIMER'S END. A reader that walked the game's timer list for a
// timer it waits on (journal_compose.hx tba_jcPollTimers, the composer's waited timers; tba_dvPoll's "t" and "df", the
// delivery's; journal_strikes.hx tba_jsPoll, the strikes') asks here first, by the timer's start record's stamp: 0 its end
// has not come, so the list is not walked; 1 its end has come (how 1, its last loop ran; 2, cancelled); -1 no end note will
// tell. At 1 and -1 the list is walked and decides, as it always did: a timer started again after its end (a poll re-armed
// in its own firing) is in the list once more and still waited for, so nothing said changes. A stamp is watched
// (tba_jtWatch) at its first ask; the ends come from tba_jtEnds, from the last end note taken. The walks left pass his
// ruling e7520f5 ("A poll must earn its place") on test 3, timely access to data not otherwise easily had: once at a
// timer's end, and every look for a timer whose watch answered 0 (no link: never linked, pushed out, the journal paused,
// or ended already) or whose end says 3 (its link lost) or 4 (started again). (Step 3, the settle) A wait still walked asks for the next look (tba_jtwWalk); one whose end has not come waits for its end note, which asks for the look itself (pump.cpp gt_take)
tba_lkActs = []; tba_lkNew = 0; tba_lkFx = false; tba_lkPic = false; tba_lkRost = false;      // (for the battle look, tba_jrHand: the skill records not looked at yet; whether any record came since the last look, timers aside; whether an effect or a picture was added among them; and, for the battle look, whether the roster changed)
tba_jtwS = []; tba_jtwW = []; tba_jtwL = null; tba_jtwAfter = 0; tba_jtwWalk = false;
tba_jtwPass = function() {
  var e = tba_jtEnds(tba_jnRecs, tba_jtwAfter); var k = 0;
  if (e != null) while (k + 3 < e.length) {
    var j = tba_jtwS.indexOf(e[k]); if (j >= 0 && tba_jtwW[j] == 0) tba_jtwW[j] = e[k + 1] == 1 || e[k + 1] == 2 ? 1 : -1;
    if (e[k + 3] > tba_jtwAfter) tba_jtwAfter = e[k + 3];
    k = k + 4;
  }
  0;
};
tba_jtwGone = function(st) {
  var r = -1;
  if (tba_jtOn && st != null && st > 0) {
    if (tba_jtwL != tba_jnRecs) { tba_jtwL = tba_jnRecs; tba_jtwS = []; tba_jtwW = []; }      // (a new battle's list: its own waits)
    var i = tba_jtwS.indexOf(st);
    if (i < 0) { tba_jtwS.push(st); tba_jtwW.push(tba_jtWatch(st) == 1 ? 0 : -1); i = tba_jtwS.length - 1; }
    if (tba_jtwW[i] == 0) tba_jtwPass();
    r = tba_jtwW[i];
    if (r == 1) { tba_jtwS.splice(i, 1); tba_jtwW.splice(i, 1); }      // (its waiter fires now; another waiter of the same timer asks afresh, the dll refuses a watch of an ended link, and walks the list once)
  }
  r;
};
// a waited timer gone: no object, finished (a field), or, unless its end has not come (w 0, tba_jtwGone's answer), not in
// the game's list (lst, the caller's, walked once a pass)
tba_jtwGo = function(tm, w, lst, what) {
  var go = tm == null || tm.finished == true || (w != 0 && lst.indexOf(tm) < 0);
  if (!go && w != 0) tba_jtwWalk = true;
  go;
};
tba_jnSkip = ["flixel.", "haxe.", "hscript.", "openfl.", "lime.", "Std.", "Reflect.", "Type.", "Lambda.", "StringTools.", "Array."];
tba_jnCore = ["timegame.Damage.", "timegame.BattleEffects.", "timegame.Character.", "timegame.BattleAI.", "timegame.Party.", "timegame.Skill.", "BattleState."];
tba_jnRecs = []; tba_jnB = null; tba_jnBN = 0; tba_jnRows = []; tba_jnMeta = ""; tba_jnMeta0 = "";
// == perf stage 2 == (2026-12-14, dev\PLAN_perf.md "Stage 2: what was done") THE RECORD STORE IN THE DLL. The tree (each
// record's parent, root, kids, cause and damage kind), the index by stamp and the jn_rec rows' text are made in the dll
// (src\jstore.cpp). Its hand-off (pump.cpp jn_hand) asks tba_jnPre about the battle, adds the notes to its store, makes
// each kept record's object with the fields the old tree gave it, and hands them to tba_jnHanded. (perf stage 6, step 1,
// 2026-12-21) The store is the journal's only way: the old tree that stood beside it here (tba_jnAdd's tree, tba_jnCause,
// tba_jnDamage, tba_jnResisted, the old hand-off tba_jnNotes0) is retired, and where the store cannot run the journal is
// off for the session (pump.cpp THE JOURNAL OFF FOR THE SESSION). tba_jtOn, and the functions below, are set by the dll when
// its store runs (pump.cpp jn_lookup), and offline by dev\journal_test\jstore.py, which loads the same source built as a
// test library: tba_jtAt(list, stamp), a record's place in the list by its stamp (-1 none; -2 a list the store does not
// hold: none taken, THE STORE'S ANSWER MISSING, below);
// tba_jtTie(r, pushed), a record's parent and root as a reader set them; tba_jtRows(kept, records), the jn_rec rows as a
// list, which the readers add to their rows; tba_jtFade(list, stamp), the bleed-out timer's place after a record;
// tba_jtSpan(list), the list's first stamp and the index's length; tba_jtBattle(), a battle's start or end, which answers
// the fresh records list, made by the dll: the dll's pushes reach a list it made, and not one made here with [] (seen
// live). tba_jtNotes and tba_jtAdd are the offline library's alone (the dll adds in its own hand-off). tba_jtOn false: no
// store (the journal off, or this file loaded and the lookup not yet made), and nothing is asked of it
tba_jtOn = false; tba_jtAt = null; tba_jtTie = null; tba_jtRows = null; tba_jtFade = null; tba_jtSpan = null; tba_jtBattle = null; tba_jtNotes = null; tba_jtAdd = null;
// == perf stage 6 == (2026-12-16, dev\PLAN_stage6.md "Builder C") THE STORE ANSWERS THE WALKS (src\jstore.h OUTER USE, THE WALKS
// UP A RECORD'S PARENTS), loaded with the functions above: tba_jtUse(list, r), delivery's outer use of record r;
// tba_jtNear(list, r, set, d0, n), the nearest record of a kind set's kinds on r's chain, from d0 steps up, at most n records
// looked at, as its place in the list (-1 none) (tba_jnNear, tba_jrWordUp); tba_jtKinds(kinds), a kind set's number. Each
// answers -2 for a list or a record not the store's: none taken (THE STORE'S ANSWER MISSING, below; perf stage 6's step 1
// retired the old walks that answered it).
tba_jtUse = null; tba_jtNear = null; tba_jtKinds = null;
// == perf stage 6 == (step 5a, dev\PLAN_stage6.md section 16.2) THE SKIP's questions, loaded with the functions above
// (src\jskip.h; offline jstore.py's): tba_jtCarry(), the health counts carried over hand-offs the dll skipped since the last
// call, [mod, interp, outside, nostack], then let go (tba_jnHealth); tba_jtList(), an empty list made by the dll, which the
// take makes the rows list (tba_jnTake), so the dll can push a skipped hand-off's rows into it. Null: no skip (every
// hand-off calls tba_jnHanded, as before)
tba_jtCarry = null; tba_jtList = null;
// == perf stage 6 == (step 5b's step 1, dev\PLAN_stage6.md section 16.3) the store's measure and its newest, loaded with
// the functions above (src\jstore.h Gen::bound, Gen::newest, THE STORE'S LATEST RECORD; offline jstore.py's):
// tba_jtBound(list, stamp, d), the stamp of the record d store places on from the record of that stamp (d < 0 back; stamp
// 0 the list's newest), clamped to the list's ends, 0 an empty list, -1 a stamp not in it, -2 not answered (STORE PLACES AS
// THE READERS' MEASURE, below); tba_jtNewest(list), the list's newest record's stamp, 0 none, -2 not answered (and
// tba_jtNewestFrame(list), its frame, -1 none, -2 not answered: the architecture review of 5b's step 1); tba_jtLatest()
// and tba_jtLatestFrame(), the stamp and frame of the last record the store kept, in any battle, a hand-off the dll skipped
// included (0 and -1 none: journal_strikes.hx tba_jsNewest; they replaced step 5a's
// tba_jtSkipNew, the newest carried over skipped hand-offs with its skip's number)
tba_jtBound = null; tba_jtNewest = null; tba_jtLatest = null; tba_jtLatestFrame = null; tba_jtNewestFrame = null;
// == perf stage 6 == (step 1, 2026-12-21) THE STORE'S ANSWER MISSING. The store answers every question asked about the
// battle's records (tba_jnFind, tba_jnNear, tba_jrWordUp): in the game the readers' list is always
// the store's (tba_jtBattle made it). Its -2, a list or a record it does not hold (or, fix/float-stamps, a stamp, set or count
// that is not a whole number), was answered by the old tree's index and walks, retired with it. Now none is taken, and a
// "jn_store" row says what was asked, at most 20 a battle, so a missing answer is never a quiet walk
// (dev\PLAN_stage6.md step 5: when timers leave the list, every ask about one answers -2).
// Offline, a list the store does not hold (a replay's, a test's own) is answered by jstore.py's mirror of it
// (the 5b5 review's finding 2 (c)) The same count and rows for a native family's missed answer with timers kept out of the
// list (journal_strikes.hx tba_jsMissed, journal_attach.hx tba_jaMissed), in words naming the family's answer
// (tba_jtMissAs), and from the 20th row on the battle's total, one more row after its jn_health row (tba_jtMissTotal)
tba_jtMissB = -1; tba_jtMissN = 0;
tba_jtMissAs = function(said) {
  if (tba_jtMissB != tba_jnBN) { tba_jtMissB = tba_jnBN; tba_jtMissN = 0; }
  tba_jtMissN++;
  if (tba_jtMissN <= 20) tba_jnRows.push(["jn_store", "battle " + tba_jnBN + ": " + said + (tba_jtMissN == 20 ? "; no more of these rows this battle (its total follows its jn_health row, when one is made)" : "")]);
  null;
};
tba_jtMiss = function(what) { tba_jtMissAs(what + " not answered by the record store (a list or record it does not hold, or a number that is not whole); none taken"); };
tba_jtMissTotal = function() { if (tba_jtMissB == tba_jnBN && tba_jtMissN >= 20) tba_jnRows.push(["jn_store", "battle " + tba_jnBN + ": " + tba_jtMissN + " answers missing in all (the record store's or a native family's), the first 20 written as rows"]); 0; };
tba_jnDev = false;      // (2026-12-11) the shadow's rows: the dev build only (journal_dev.hx, a "dev:" file, sets it true)
tba_jcOn = false; tba_jcPart = function() { ""; }; tba_jcDec = [];      // == composer == (tba_jr: the one composer: its family's flag, set at each lookup, src\jcompose_game.cpp; its part of jn_health, journal_compose.hx; the strikes' decisions it has not taken yet, each its records' stamps)
tba_jrWords = true; tba_jrOn = false;      // (2026-12-11, rebuild stage 2) THE FIRST FAMILY (below): its setting, and whether it runs (pump.cpp sets both)
tba_jrFx = false;      // (merge: the effects family's switch, set by pump.cpp; journal_effects.hx sets it too. Here so tba_jnHealth reads it where journal_effects.hx is not loaded: the offline tests, the replays)
tba_jrPics = false;      // (2026-12-11, rebuild stage 3b) the pictures family (journal_pictures.hx): whether it runs (pump.cpp sets it)
tba_jsOn = false;      // (2026-12-11, rebuild stage 6) the strikes from the journal (journal_strikes.hx): whether they run (pump.cpp sets it)

// ---- the records by stamp, and the frame tests (no game object is read here: the offline test, dev\journal_test, runs these
// as they are). The tree itself is the dll's store's (THE RECORD STORE IN THE DLL, above)
// == perf == (2026-12-12; dev\REBUILD_perf_2026-12-12.md) THE STAMP INDEX. The lookup by stamp runs some six times a record (the
// tree, the rows, the strikes, attachment): the largest single cost of a phase change's hand-off in the interpreter
// (dev\perf\handoff_probe.py). The same answer from an index: tba_pfBy[stamp - tba_pfLo] is the record of that stamp, null
// for a stamp the list does not hold, filled from tba_jnRecs as it grows (tba_pfSync). The index starts again when
// tba_jnRecs is a new list (a battle's start, a test's own list) or shorter than it was. A list out of stamp order, a
// stamp repeated or a stamp missing turns the index off for that list. (perf stage 2: the records are found by the dll's
// store, tba_jnFind below; perf stage 6, step 1, 2026-12-21: the index's own find, the binary search under it and
// tba_jnFind1, which answered a list the store did not hold, are retired with the old tree. The index is kept for the
// battle's end, tba_pfLinked, where the store's span does not answer.) The setting tba_pfOn false gives every perf change
// back its old path (not the store: from step 1 the store is the journal's only way).
tba_pfOn = true;      // (merge, 2026-12-12, evening) on. Both list comparisons are fixed: the stamp index tells its list by
// its stamps (7c3b8be) and tba_jnHas tells the skip list by its entries (4eb2363), not by == between lists. Perf round 2 found
// that == behind the phase 2 A/B's battle end take, 225.4 ms true against 155.3 ms false (dev\REBUILD_perf_2026-12-12.md). The owner's
// session is the live test, measured by his play log's frame_time rows. False gives every perf change back its old path.
// == perf == (round 3, part 4, 2026-12-12) ONE EMPTY LIST. A record's kids and its copied values are mostly empty, and each was
// a list of its own kept to the battle's end (his battle 3: 30,843 of each, every one walked at each collection). With
// tba_pfOn they start as this one list. Nothing reads its length as other than 0: no reader changes a record's values
// list, and each place that adds a kid gives the record a list of its own first when its list is empty (the dll's hand-off,
// pump.cpp jt_hand, where the old tree's tba_jnAdd did it; the snapshot's parent; journal_capwords.hx's pairing), so this
// list is never added to.
tba_pfNone = [];
// its part of jn_health (after capture-words' part): the notes the hooks left out as no line needs them (hooks.cpp, perf's
// block: THE NOTES NOT MADE), from the native counters' " pf:" word. Nothing when the word is not there (a build without it,
// the replays)
tba_pfPart = function() {
  var m = tba_jnMeta.split(" pf:"); var m0 = tba_jnMeta0.split(" pf:");
  var nat = function(i) { var a = m.length > 1 ? m[1].split(" ")[0].split(",") : []; var a0 = m0.length > 1 ? m0[1].split(" ")[0].split(",") : []; var v = a.length > i ? Std.parseInt(a[i]) : 0; var v0 = a0.length > i ? Std.parseInt(a0[i]) : 0; (v == null ? 0 : v) - (v0 == null ? 0 : v0); };
  m.length < 2 ? "" : "; perf: notes not made, skills learned while their unit was made " + nat(0) + ", HP reads that changed nothing " + nat(1);
};
// == perf stage 2 == a record of this battle by its stamp, or null: from the dll's store (THE RECORD STORE IN THE DLL, above), its
// place in the list. (perf stage 6, step 1) A list the store does not hold (-2) takes none, with a row (THE STORE'S ANSWER
// MISSING, above); the readers' own index answered it until the old tree retired. No stamp, or no store: none
// (perf stage 6, step 5b) THE BOUNDARY: a record the list does not hold (a timer, kept out of it: -3) is its view, the dll's
// object with the fields its hand-off and tba_jnLook gave a record, made at the first ask and held for the battle (pump.cpp
// jt_view), so a reader's field on it stays
tba_jnFind = function(stamp) {
  var i = tba_jtOn && stamp != null ? tba_jtAt(tba_jnRecs, stamp) : -1;
  i >= 0 ? tba_jnRecs[i] : (i == -1 ? null : (i == -3 ? tba_jtView(tba_jnRecs, stamp) : tba_jtMiss("the record of stamp " + stamp)));
};
// (step 5) whether the store's hand-off keeps timers out of the readers' list: set by the dll at every lookup (pump.cpp
// jt_lookup: the game's lists are all the hand-off's, and before the dev checks wrap), offline the same at install and at
// each hand-off of the store's (jstore.py install, Host.notes; for a replay's list, made from its rows, off), false until
// then. With it on: the dev checks whose comparison is with the list (journal_jacheck.hx, journal_jwcheck.hx's BOTH
// BOUNDS) do not run, and a native family's missing answer has no way back
// (journal_strikes.hx tba_jsMissed, journal_attach.hx tba_jaMissed)
tba_jtOut = false;
// == perf stage 6 == (step 5b's step 1, dev\PLAN_stage6.md section 16.3) STORE PLACES AS THE READERS' MEASURE. A scan of the
// battle's records bounded by a count of records counts the store's places (src\jstore.h Gen::bound), not the list's: it
// asks the store for the stamp at the far end of its count and keeps its loop over the list, taking the records whose
// stamps are within it. While every record is in the list a store place is a list index (pump.cpp jt_place), so each scan
// takes the records it took; once timers leave the list (step 5) the store's places still count them, as the bounds were
// set. tba_jnLo(s, n): the oldest stamp among the n records ending at the record of stamp s (0: the newest), for a scan back
// (x.stamp >= it); tba_jnHi(s, n): the newest stamp among the n records from the record of stamp s on, for a scan forward
// (x.stamp <= it). None (no store, an empty list, a stamp the list does not hold) is a stamp no record passes; the store's
// -2 (a list it does not hold, a bad generation: stamps out of order, where a bound by stamp is not one by place; a number
// not whole) takes none too, with its row (THE STORE'S ANSWER MISSING, above). tba_jnNewest(): THE STORE'S NEWEST, the
// list's newest record's stamp, 0 none (tba_dvNewest, the readers' jn_look row; pump.cpp ji_look_m asks the store itself);
// tba_jnNewestFrame(): its frame, -1 none (journal_dev.hx tba_lkRecs's window of frames). Their check, the bound by list
// index beside the bound by store place, and each newest beside the list's last record, is journal_jwcheck.hx's
// (TBA_JTCHECK=1)
tba_jnLo = function(s, n) {
  var b = tba_jtOn ? tba_jtBound(tba_jnRecs, s, 1 - n) : 0;
  if (b == -2) tba_jtMiss("the stamp " + n + " records back from " + (s == 0 ? "the newest" : "record " + s));
  b > 0 ? b : 2147483647;
};
tba_jnHi = function(s, n) {
  var b = tba_jtOn ? tba_jtBound(tba_jnRecs, s, n - 1) : 0;
  if (b == -2) tba_jtMiss("the stamp " + n + " records on from record " + s);
  b > 0 ? b : -1;
};
tba_jnNewest = function() {
  var b = tba_jtOn ? tba_jtNewest(tba_jnRecs) : 0;
  if (b == -2) tba_jtMiss("the newest record's stamp");
  b > 0 ? b : 0;
};
tba_jnNewestFrame = function() {
  var b = tba_jtOn ? tba_jtNewestFrame(tba_jnRecs) : -1;
  if (b == -2) tba_jtMiss("the newest record's frame");
  b >= 0 ? b : -1;
};
// == end of perf's stamp index ==
// == perf stage 6 == (step 1, 2026-12-21; dev\PLAN_stage6.md section 12) THE OLD TREE, RETIRED. The tree made here
// (tba_jnCauseFrom and tba_jnCause, tba_jnDamage, tba_jnAdd's tree with its open list tba_jnOpen, tba_jnResisted, the
// interpreter's test tba_jnInterp, the bracket's test tba_jnIn, and the old hand-off tba_jnNotes0), frozen since the stage 2
// reviews, is gone, with its checker (journal_jtcheck.hx) and TBA_JSTORE=0. The tree's rules are kept in one place,
// src\jstore.cpp (the frame classes also in pump.cpp's pf_class, for the raw notes). The frame tests the families use stay:
// tba_jnHas and tba_jnFn
// whether frame f starts with one of the prefixes
tba_jnHas = function(f, list) { var r = false; for (p in list) if (StringTools.startsWith(f, p)) r = true; r; };
// a frame's function, its line left off. (== perf stage 1 ==, 2026-12-14) With tba_pfOn, the text up to its first ":": the
// same answer as the split, one string made in place of a list and its pieces, at every caller
tba_jnFn = function(f) { if (tba_pfOn) { var c = f.indexOf(":"); c < 0 ? f : f.substr(0, c); } else f.split(":")[0]; };
// == perf == the skip list's test (the engine's frames), run for every frame the cause walk and rule A read: each of its
// prefixes is one name and its dot ("haxe."), so a frame starts with one of them exactly when its text up to its first dot
// is one of them. Kept while the list stays so (tba_pfHeads, made again when the list changes length); any other list, the
// loop above (tba_pfHas0)
tba_pfHas0 = tba_jnHas;
tba_pfHeads = null; tba_pfHeadsN = -1;
// (round 2, 2026-12-12) THE SKIP LIST TOLD BY ITS ENTRIES. The list given was told as the skip list by list == tba_jnSkip, a
// comparison of two lists, which the game's interpreter does not answer as "the same list" (THE LIST TOLD BY ITS STAMPS,
// above). Now by text: as many entries as the skip list, and its first and last entries (tba_pfSk0, tba_pfSkZ, kept when
// the heads are made). The lists the readers pass (tba_jnSkip, tba_jnCore, tba_jsVisual, tba_jsSound) differ in all three
tba_pfSk0 = null; tba_pfSkZ = null;
tba_pfHeadsOk = function() {
  if (tba_pfHeadsN != tba_jnSkip.length) {
    tba_pfHeadsN = tba_jnSkip.length; tba_pfHeads = []; tba_pfSk0 = tba_pfHeadsN > 0 ? tba_jnSkip[0] : null; tba_pfSkZ = tba_pfHeadsN > 0 ? tba_jnSkip[tba_pfHeadsN - 1] : null;
    for (p in tba_jnSkip) if (tba_pfHeads != null) { var s = Std.string(p); if (s.indexOf(".") == s.length - 1 && s.length > 1) tba_pfHeads.push(s); else tba_pfHeads = null; }
  }
  tba_pfHeads != null;
};
tba_jnHas = function(f, list) {
  tba_pfOn && f != null && list != null && tba_pfHeadsOk() && list.length == tba_pfHeadsN && list[0] == tba_pfSk0 && list[tba_pfHeadsN - 1] == tba_pfSkZ ? tba_pfHeads.indexOf(f.substr(0, f.indexOf(".") + 1)) >= 0 : tba_pfHas0(f, list);      // (round 2: THE SKIP LIST TOLD BY ITS ENTRIES, above)
};
// == perf stage 1 == (2026-12-14, dev\PLAN_perf.md stage 1) THE STACK'S FACTS FROM THE HAND-OFF. Three answers worked out from
// a note's frames are found natively (pump.cpp THE STACK'S FACTS; from perf stage 2 by the dll's store, jstore.cpp): whether
// a frame is the interpreter's, the first function off the skip list, and the first frame's function. Of them the readers
// are given one: the first function off the skip list, kept on a timer's record as its fs when strikes run (strikes'
// tba_jsCounts walk, the one reader of it, so a timer strikes does not count carries nothing extra; strikes alone writes
// jsF). A record without it (a replay's, a test's): the walk, as before. (perf stage 6, step 1: the other two served only
// the old tree, retired)
// == perf stage 2 == a note added through the offline library's store (dev\journal_test\jstore.py, the offline tests that
// add their own records): its parent, root, kids, cause and damage kind set by the store, its parent's kid pushed, as the
// dll's hand-off sets them; keep false: a note left out, which only closes the notes its stack no longer holds. null from it:
// a list the store does not hold, and nothing is added (perf stage 6, step 1: the old tree's add answered it, retired). The
// dll adds in its own hand-off, so in the game tba_jtAdd is null and this is never called
tba_jnAdd = function(r, keep) {
  tba_jtOn && tba_jtAdd != null ? tba_jtAdd(r, keep) : null;
};

// ---- the game's objects, read at the hand-off (the frame the note was made in)
// a skill's name, as the old readers read it (pinned, src\jreads_pins.h: its comment above it, so the line ends with "};")
tba_jnNm = function(o) { o == null ? "" : Std.string(o.get_name()); };
tba_jnUnitOf = function(r) {
  var u = null; var k = r.kind;
  if (k == "fx.add" || k == "fx.remove" || k == "fx.clear" || k == "skill" || k == "shift") u = r.a == null ? null : Reflect.field(r.a, "character");
  else if (k == "turn.start" || k == "turn.end" || k == "skill.finish") u = r.a;
  else if (k == "member.add" || k == "member.remove") u = r.b;
  else if (k == "action") u = r.b == null ? null : Reflect.field(r.b, "character");
  else if (k == "invalidate") u = r.a == null ? null : Reflect.field(r.a, "target");     // the Damage's target (Damage.new keeps the definition's target there)
  u;
};
tba_jnLook = function(r) {
  r.unit = tba_jnUnitOf(r); r.name = ""; r.icon = false; r.landed = true;
  if (r.kind == "fx.add" || r.kind == "fx.remove") {
    if (r.b != null && r.b.skill != null) r.name = Std.string(r.b.skill.get_name());
    r.icon = r.b != null && r.b.iconOnly == true;
    if (r.kind == "fx.add") r.landed = r.a != null && r.a.effects != null && r.a.effects.indexOf(r.b) >= 0;
  } else if (r.kind == "skill" || r.kind == "skill.finish") r.name = tba_jnNm(r.b);
  else if (r.kind == "action" && r.b != null) { r.name = "type " + Std.string(r.b.type); if (r.b.skill != null) r.name += " " + tba_jnNm(r.b.skill); r.dm = Reflect.field(r.b, "damage"); }
  else if (r.kind == "word" && r.a != null) { var wt = Reflect.getProperty(r.a, "text"); r.name = wt == null ? "" : StringTools.trim(Std.string(wt)); }
  else if (r.kind == "swap") r.name = "places " + r.i0 + " and " + r.i1;
  else if (r.kind == "invalidate") r.name = tba_jnNm(r.b) + ", immune " + (r.i0 == 1 ? "true" : (r.i0 == 0 ? "false" : (r.i0 == 2 ? "unset" : "not read")));
  r.who = r.kind == "fx.add" || r.kind == "fx.remove" || r.kind == "fx.clear" ? tba_fxWho(r.a) : (r.unit != null ? tba_name(r.unit) : "");
  if (r.kind == "stack.add" || r.kind == "stack.remove") tba_jnStackLook(r);      // TRAIT STACKS (below)
  0;
};
tba_jnText = function(r) {
  var rt = tba_jnFind(r.root); var t = r.stamp + " f" + r.frame + " " + r.kind + (r.dmg != "" ? " (" + r.dmg + ")" : "");
  if (r.who != "") t += " " + r.who; if (r.name != "") t += ": " + r.name;
  t += " | parent " + (r.parent == 0 ? "none" : "" + r.parent) + ", root " + (rt == null || rt == r ? "itself" : rt.stamp + " " + rt.kind + (rt.who != "" ? " " + rt.who : "") + (rt.name != "" ? ": " + rt.name : ""));
  if (r.tlink != 0) t += ", under timer " + r.tlink;
  if (r.kind == "fx.add") t += (r.resisted == true ? "; resisted" : (r.landed == true ? "; landed" : "; not landed"));      // (resisted: set by the store, jstore.cpp, as the old tree's tba_jnResisted set it)
  t += " | cause " + (r.cause == "" ? "none" : r.cause) + " | depth " + r.depth;
  t;
};

// ---- the battle's health counts
tba_jnCnt = function(keys, vals, k) { var i = keys.indexOf(k); if (i < 0) { keys.push(k); vals.push(1); } else vals[i] = vals[i] + 1; 0; };
tba_jnPairs = function(keys, vals) { var s = []; var i = 0; while (i < keys.length) { s.push(keys[i] + " " + vals[i]); i++; } s.length == 0 ? "none" : s.join(", "); };
tba_jnFresh = function() { var h = {mod: 0, interp: 0, outside: 0, nostack: 0, kk: [], kv: [], rk: [], rv: []}; h; };
tba_jnH = tba_jnFresh();
tba_jnHealth = function() {
  var h = tba_jnH; var timers = 0; var quiet = 0;
  var cr = tba_jtCarry != null ? tba_jtCarry() : null;      // == perf stage 6 == (step 5a: the counts of the hand-offs the dll skipped since its last call, THE SKIP below)
  if (cr != null) { h.mod = h.mod + cr[0]; h.interp = h.interp + cr[1]; h.outside = h.outside + cr[2]; h.nostack = h.nostack + cr[3]; }
  // == perf stage 6 == (step 5b, THE BOUNDARY above) the records by kind, the roots by kind, the timers and those with no record
  // under them, and the records' count: the store's, every record counted (tba_jtCounts), so the timers kept out of the list
  // are counted where they were; the same counts as the list's with them in it. The list's own counts above (and the end's
  // check of them, THE BATTLE'S END, SPREAD) stay its own; a list the store does not hold keeps them
  var sc = tba_jtOn ? tba_jtCounts(tba_jnRecs) : null; var nrec = tba_jnRecs.length;
  if (sc != null) {
    nrec = sc[0]; timers = sc[1]; quiet = sc[1] - sc[2];
    var ci = 3; var kk = []; var kv = []; var nk = sc[ci]; ci++; var j = 0; while (j < nk) { kk.push(sc[ci]); kv.push(sc[ci + 1]); ci = ci + 2; j++; }
    var rk = []; var rv = []; var nr = sc[ci]; ci++; j = 0; while (j < nr) { rk.push(sc[ci]); rv.push(sc[ci + 1]); ci = ci + 2; j++; }
    h.kk = kk; h.kv = kv; h.rk = rk; h.rv = rv;
  }
  var m = tba_jnMeta.split(" "); var m0 = tba_jnMeta0 == "" ? [] : tba_jnMeta0.split(" ");
  var d = function(i) { var v = m.length > i ? Std.parseInt(m[i]) : 0; var v0 = m0.length > i ? Std.parseInt(m0[i]) : 0; (v == null ? 0 : v) - (v0 == null ? 0 : v0); };
  var t = "battle " + tba_jnBN + ": " + nrec + " records (" + tba_jnPairs(h.kk, h.kv) + "); roots by kind: " + tba_jnPairs(h.rk, h.rv)
    + "; left out: the mod's " + h.mod + ", interpreter " + h.interp + ", no battle " + h.outside + "; no stack " + h.nostack
    + "; timers linked " + timers + ", with no record under them " + quiet
    + "; native: taken " + d(0) + ", dropped " + d(1) + ", faults " + d(2) + ", object ring overflow " + d(7) + ", argument notes dropped " + d(8) + ", stack copy " + (m.length > 9 ? m[9] : "?")
    + "; trait stack notes folded: replacements " + d(11) + ", adds in a run " + d(12) + (tba_jrPics ? tba_jrPicHealth() : "")      // (rebuild stage 3b: TRAIT STACKS FOLDED; the pictures family, journal_pictures.hx)
    + (tba_jsOn ? tba_jsHealth() : "")      // (rebuild stage 6, journal_strikes.hx. Placed by the merge with the other families' parts)
    + (tba_jcOn ? tba_jcPart() : "")      // == composer == (tba_jr: the one composer's part, its fallbacks counted; journal_compose.hx)
    + (tba_dqOn ? tba_dqHealthN() : "")      // (rebuild delivery, DELIVERY below: the queue's counts, before the families' parts that stage 2's replay reads as the row's tail)
    + (tba_jrLife ? tba_jlHealth() : "")      // (rebuild stage 4: the life and death family's part, its fallbacks counted; journal_life.hx. Placed by the merge with the other families' parts, before the first family's, which stage 2's replay reads as the row's tail)
    + tba_cvPart()      // (capture-values, 2026-12-12: its counts, CAPTURE-VALUES below; before the first family's part, the row's tail)
    + tba_jrwHealth()      // == capture-words == (2026-12-12, journal_capwords.hx: the family's counts, the popups paired among them; before the first family's part, which stage 2's replay reads as the row's tail)
    + tba_pfPart()      // == perf == (the notes the hooks left out: tba_pfPart, above; before the first family's part, the row's tail)
    + "; the first family (journal_words " + (tba_jrOn ? "on" : "off") + "): words " + tba_jrN.w + " from the journal, " + tba_jrN.wOld + " as before; stopped hits " + tba_jrN.s + " from the journal, " + tba_jrN.sOld + " as before; rests " + tba_jrN.rest + "; blocks placed " + tba_jrN.placed + " by the journal, " + tba_jrN.placedOld + " as before";
  tba_jnRows.push(["jn_health", t]); tba_jtMissTotal();      // (the 5b5 review's finding 2 (c): the missed answers past the 20 rows, THE STORE'S ANSWER MISSING)
  0;
};
// a battle begins or ends: the health of the one before, and a fresh index
tba_jnBattle = function(b) {
  if (tba_jnB != null) { tba_jnHealth(); tba_jaHealth(); }      // (the health row, then attachment's counts, journal_attach.hx)
  tba_jnB = b; tba_jnRecs = []; tba_jnH = tba_jnFresh(); tba_jnMeta0 = tba_jnMeta; tba_jrN = tba_jrFresh();
  if (tba_jtOn) { var nl = tba_jtBattle(); if (nl != null) tba_jnRecs = nl; }      // == perf stage 2 == (the dll's store: this battle's records kept as the last battle's, for the rows after its end, and a fresh list, made by the dll)
  if (b != null) tba_jnBN++;
  if (tba_jiNat) tba_jiBattle(tba_jnBN, false);      // == perf stage 6 == (builder B: the dll's replay inputs begin a new battle afresh with the readers' table, THE REPLAY INPUTS IN THE DLL below; told at an end too, where the number is the same and nothing changes, so the dev build's check closes the battle's counts, journal_jicheck.hx)
  0;
};

// ---- the hand-off (pump.cpp): this frame's notes, and the native counters as text
// == perf stage 2 == THE HAND-OFF IN PARTS. tba_jnPre, the battle asked first; tba_jnTail, what follows the adds and looks.
// The dll's hand-off (THE RECORD STORE IN THE DLL, above) calls tba_jnPre, adds the notes in its store and makes the kept
// records' objects, then calls tba_jnHanded. tba_jnPre's answer: -1 the store not to be used (tba_jtOn false: the dll then
// turns the journal off for the session, pump.cpp; perf stage 6, step 1: it called the old path, tba_jnNotes, retired);
// otherwise 1 a battle is up, plus 2 with the strikes on (r.fs is theirs), as a list with the battle's records and the one
// empty list (ONE EMPTY LIST), which the dll adds to and gives the records. (perf stage 6, step 1) First an end spread's
// slice that raised has the battle's lists put back (tba_esMend), so the list given is this battle's
tba_jnPre = function(meta) {
  tba_jnMeta = meta;
  var b = Reg.getBattleState();
  if (b != tba_jnB) tba_jnBattle(b);
  var x = [tba_jtOn ? (b != null ? 1 : 0) + (tba_jsOn ? 2 : 0) + (tba_jrLife ? 4 : 0) + (tba_jiNat ? 8 : 0) + (tba_jrSetAgain ? 16 : 0) : -1, tba_jnRecs, tba_pfNone, tba_jnRows];      // (perf stage 6, step 5a: THE SKIP's bits, 4 to 16, and the rows list, below)
  x;
};
// == perf stage 6 == (step 5a, dev\PLAN_stage6.md section 16.2) THE SKIP (src\jskip.h; pump.cpp jt_hand, jstore.py
// Host.hand_off). tba_jnPre's answer tells the dll, besides the battle and the strikes, whether life runs (4), whether the
// replay inputs are the dll's (8) and whether the settings are to be handed again (16), and gives it tba_jnRows, the rows
// list. A hand-off of timers only that owes the readers nothing (no mark since its last call: a battle's change, a load,
// a lookup, a settings push, an eval; the inputs the dll's, and the strikes and life's watched units while they run; no
// settings row due, no card waiting, no strikes item for its records, no watched unit's standing changed) does not call
// tba_jnHanded. The dll gives its records the fields tba_jnLook gives a timer, pushes their jn_rec rows into tba_jnRows
// (the list the take made with tba_jtList, the dll's: a list the push does not reach, the readers' own made at a load,
// calls the readers instead), and carries the rest to the next call, in k from k[4] on.
// k: the kept records' objects, made and added by the store, and the notes left out (the mod's, the interpreter's, with no
// battle), counted as the old hand-off counted them, the counts of the hand-offs skipped since the last call added in; then
// what the skipped hand-offs would have set: the no-stack count (k[4]); life's newest frame skipped while it ran, its first
// record's stamp and the frame (k[5], k[6]; 0 none), as the skipped polls of its watched units would have set tba_jlTrS
// and tba_jlFrame; and, in the dev check (TBA_NATIVE_CHECK=1), the rows the dll would have written for a hand-off it would
// have skipped, called anyway (k[7]; null none: THE SKIP'S CHECK, below); with it, k[4] to k[6] are THE SHADOW CARRY (the
// architecture review of 2026-12-22, SHOULD-FIX 3: what the skip would have carried for this hand-off), compared there and
// applied nowhere. (Step 5b's step 1: attachment's newest frame and the strikes' newest stamp, with their skips' numbers,
// were k[7] to k[10] and the check's rows k[11]; the store's latest record answers both now, tba_jtLatest.) Then each kept
// record looked at, and the same tail. A k of four
// (a tool's own) is the hand-off before the skip. The answer: life's watched units and the standing each was last polled at
// (journal_life.hx tba_jlWatch), which the dll reads at the frames it skips; null with life off
tba_jnHanded = function(k) {
  var kept = k[0]; var h = tba_jnH;
  h.mod = h.mod + k[1]; h.interp = h.interp + k[2]; h.outside = h.outside + k[3];
  if (k.length > 6) {
    h.nostack = h.nostack + k[4];
    if (k[5] != 0) tba_jlSkipped(k[5], k[6]);      // (life ran at the skip, so journal_life.hx is loaded; it takes them only for its battle's table)
  }
  var ns = 0;
  for (r in kept) if ((r.flags & 2) != 0) { h.nostack++; ns++; }
  tba_jrLook(kept);      // (perf stage 6, the shared game reads, part C: each record looked at, tba_jnLook, by the dll with the reads family on; journal.hx THE IDS IN THE DLL)
  // == perf stage 6 == (step 5b, THE BOUNDARY above) the hand-off's range: k[8] and k[9], its first record's stamp and frame
  // when that one is kept out of the list (life's frame begins at it, as its hook took the first record of a frame: a
  // stand-in of the stamp and frame, the only fields a timer gives its frame capture); k[10] and k[11], its first and last
  // records' stamps, every one counted (the strikes' answer for the range: journal_strikes.hx tba_jsStart). The no-stack
  // count of the hand-off's records kept out comes in k[12] (step 5): counted as the readers count the list's, applied, and
  // part of what the skip's check compares (a skipped hand-off's are in the carry, k[4])
  tba_jnOut0 = null;
  if (k.length > 11) {
    if (k[8] != 0 && tba_jrLife) tba_jnOut0 = {stamp: k[8], frame: k[9], kind: "timer"};
    if (tba_jsOn) tba_jsStart(k[10], k[11], kept.length > 0 ? kept[0] : null);
  }
  if (k.length > 12 && k[12] != 0) { h.nostack = h.nostack + k[12]; ns = ns + k[12]; }
  tba_jnTail(kept);
  tba_jrLife ? tba_jlWatch() : null;
};
// the offline tools' hand-off (dev\journal_test\jstore.py, its tba_jtNotes: the hand-off as the dll makes it, with its own
// store, which calls tba_jnHanded itself, or skips it, as pump.cpp does): the notes as arrays (THE HAND-OFF's fields, at
// this file's top). A list the store does not hold: nothing is handed (perf stage 6, step 1: the old hand-off answered it,
// tba_jnNotes0, retired). The game never calls this (pump.cpp calls tba_jnPre and tba_jnHanded), and in it tba_jtNotes is
// null
tba_jnNotes = function(a, meta) {
  if (tba_jtOn && tba_jtNotes != null) tba_jtNotes(a, meta);
  0;
};
// (perf stage 6, step 5a's architecture review, 2026-12-22, SHOULD-FIX 2) A hand-off of timers only that owes the readers
// nothing never reaches tba_jnTail (THE SKIP, tba_jnHanded; pump.cpp jt_hand): a family or fix that does anything here for a timer
// record names it in src\jskip.cpp owed() and jskip.h's list of reasons, or does it in the dll (dev\PLAN_stage6.md section
// 7). Its proof adds handoff_probe with TBA_SKIP=0 and with the default, the rows byte for byte, and the check (TBA_NATIVE_CHECK=1)
tba_jnTail = function(kept) {
  tba_jrSetRow();      // (perf stage 6, before step 3, 2026-12-21: the battle's settings row first, at its first hand-off, so its settings are in the dll before any family's work, pictures' included; REPLAY INPUTS below)
  if (tba_jrPics) tba_jrPicFrame(kept);      // (rebuild stage 3b, tba_jr: the pictures family's inputs and decisions for this frame's records, before the cards are written; journal_pictures.hx)
  tba_cvFrame(kept);      // (capture-values, 2026-12-12, CAPTURE-VALUES below: its records' units, values and inputs, before the families' captures and the rows)
  tba_jrwFrame(kept);      // == capture-words == (2026-12-12, journal_capwords.hx: the popups paired with their cause, the pictures, the caps, the numbers' values, the form changes; before the cards and the jn_rec rows)
  tba_jrHand(kept);      // (2026-12-11, rebuild stage 2, REPLAY INPUTS below: each family's capture, the cards)
  if (tba_jsOn) tba_jsHandEnd();      // == perf stage 6 == (step 5b: the strikes' items of the range's kept-out records after the last one handed, journal_strikes.hx EACH ITEM BY ITS RECORD'S STAMP)
  tba_jaHand(kept);      // (2026-12-11, rebuild stage 5, journal_attach.hx: each state record's anchor, its answer inputs)
  var jr = tba_jtRows(kept, tba_jnRecs); for (x in jr) tba_jnRows.push(x);      // == perf stage 2 == (the jn_rec rows, their text made in the dll from the records' fields as they are now, tba_jnText's; after the whole frame, so an add's row can say it was resisted) (perf stage 6, step 1: the store's alone; the readers' own text was the old path's)
  tba_jrInRows(kept);      // (2026-12-11, rebuild stage 2, REPLAY INPUTS below: the records' inputs, after their rows)
  tba_jaRows();      // (2026-12-11, rebuild stage 5, journal_attach.hx: the dev build's anchor rows, after the records' rows)
  if (tba_jrLife) tba_jlHand(kept);      // (rebuild stage 4, journal_life.hx: the life and death family's lines, composed from the records and their inputs)
  0;
};
// a record in a few words, for the rows
tba_jnShort = function(r) { r == null ? "none" : r.stamp + " " + r.kind + (r.dmg != "" ? " (" + r.dmg + ")" : "") + (r.who != "" ? " " + r.who : "") + (r.name != "" ? ": " + r.name : ""); };
// after each frame with a record or a look (pump.cpp): the battle's start or end, the rows handed back
tba_jnTake = function(frame) {
  var b = Reg.getBattleState();
  if (b != tba_jnB) tba_jnBattle(b);
  if (tba_jsOn) tba_jsPumpEnd(frame);      // (rebuild stage 6, journal_strikes.hx: the newest record at the pump's end)
  tba_jrLookFlush();      // (2026-12-11, rebuild stage 2, REPLAY INPUTS below: this look's inputs, when a composer took any)
  tba_dvTook = frame;      // (rebuild delivery, DELIVERY below: the frame of this pump; the next look's is the next)
  var rows = tba_jnRows; if (rows.length > 0) tba_jnRows = tba_jtList != null ? tba_jtList() : [];      // (perf stage 6, step 5a: the dll's list, so THE SKIP's push reaches it)
  rows.length > 0 ? rows : null;
};

// ---- TRAIT STACKS (2026-12-11; hooks.cpp, the journal's hooks on BattleEffects.addIcon and removeIcon, the dev build
// only). Every picture-only effect is added through addIcon and taken away through removeIcon (read, the BattleEffects
// decompile), so each record is one more ("stack.add") or one fewer ("stack.remove") of a picture's stack: a trait's
// stack, such as Acrobatics' (one more in its onBeingHitPassive, before the hit's own record is written; all taken away in
// its resetHitCounter, through removeId, when its unit dodges), or any other picture-only effect. Its parent and cause are
// the tree's, as for every note: under the strike that hit or was dodged; a stack at its most losing its oldest picture
// is a "stack.remove" under its "stack.add". Read at the hand-off: the unit (the list's), the picture's name as the old
// readers name it (floating.hx, tba_icCallName, read through tba_jrCallName), the count of pictures of that name in the
// list at the frame's end (a later change in the same frame is in it), and whether this picture is in the list then.
// Nothing reads these records but the rows; whether speech takes a count from them is the owner's to decide.
// (2026-12-11, rebuild stage 3b) TRAIT STACKS FOLDED (hooks.cpp): an add's note may stand for a run of adds (i1 more, from the
// same caller in a row) and count the pictures its call replaced (i0: a remove made inside the add, which made no note).
// The row says both after the count: "Ancient Spirit, 1 at the frame's end, 8 more added in a row, 9 replaced in the call".
tba_jnStackLook = function(r) {
  var l = r.a; var ie = l == null ? null : Reflect.field(l, "iconEffects");
  r.unit = l == null ? null : Reflect.field(l, "character"); r.who = tba_fxWho(l);
  r.pic = tba_jrCallName(r.b); r.count = 0; r.inList = false;
  if (ie != null) for (e in ie) if (e != null) { if (e == r.b) r.inList = true; if (tba_jrCallName(e) == r.pic) r.count = r.count + 1; }
  r.name = r.pic + ", " + r.count + " at the frame's end" + (r.kind == "stack.add" ? (r.inList ? "" : ", this one not in the list then") : (r.inList ? ", this one still in the list then" : ""));
  if (r.kind == "stack.add" && r.i1 > 0) r.name += ", " + r.i1 + " more added in a row";
  if (r.kind == "stack.add" && r.i0 > 0) r.name += ", " + r.i0 + " replaced in the call";
  0;
};

// ---- REPLAY INPUTS (2026-12-11, rebuild stage 2; dev\REPLAY_INPUTS.md). The owner: "Yes it should": the composer must be
// replayable, with every input in the record; and of the ride logs, "Yes but toggle as needed". The shared calls every
// family writes its inputs with. A family captures at the hand-off (tba_jrHook), where the game's objects are in reach,
// sets each input on its record (tba_jrIn, kept in r.inp), and its composer reads only the records, their inputs, the
// cards, the polls and the look's inputs. Ids are per battle. Five rows: jn_in, jn_id, jn_poll, jn_look, jn_set; written
// only while tba_jrLog (journal_replay_log, pump.cpp), the inputs set either way, so speech is the same on or off. Every
// value is kept as text, as the rows carry it, so a composer reads the same live and in the replay. The table's sv counts
// the card and poll values changed in the battle, so a reader of them works its answer out again only when one changed
// (src\jcompose.cpp Composer::standing, the units standing; fix/old-path-doubles, 2026-12-15).
tba_jrLog = true;
tba_jrHooks = [];
// (perf stage 6, step 5a's architecture review, 2026-12-22, SHOULD-FIX 2) A hand-off of timers only that owes the readers
// nothing never reaches a hook (THE SKIP, tba_jnHanded; pump.cpp jt_hand): a family or fix that does anything here for a timer
// record names it in src\jskip.cpp owed() and jskip.h's list of reasons, or does it in the dll (dev\PLAN_stage6.md section
// 7). Its proof adds handoff_probe with TBA_SKIP=0 and with the default, the rows byte for byte, and the check (TBA_NATIVE_CHECK=1)
tba_jrHook = function(f) { tba_jrHooks.push(f); 0; };
// (jn_set's keys, the battle's settings: a family adds its own.) grouped_names (part 0 of the shared game reads, 2026-12-21:
// dev\PLAN_stage6.md section 14.4) is battle.hx's tba_groupedNames, which pump.cpp pump_push_settings sets at every reader load
// and at each change the settings menu makes (its Grouped names item, a battle included): the composer's joined names
// follow it (battle.hx tba_namesJoin, journal_compose.hx tba_jcNamesW), and the shared game reads' part B will, the composer
// loaded or not. A log from before the key replays at 1, the setting's default (composer_replay)
tba_jrSets = [["journal_words", function() { tba_jrWords ? 1 : 0; }], ["verbosity", function() { tba_verbosity; }], ["grouped_names", function() { tba_groupedNames; }]];
// (perf stage 6, before step 3, 2026-12-21) the settings may have changed since they were handed: pump.cpp sets it after
// every settings push (pump_push_settings: each reader load, full or one file, and each change the settings menu makes,
// which it allows in a battle), and the next hand-off in a battle, a frame with notes, hands them again (tba_jrSetRow).
tba_jrSetAgain = false;
tba_jrFreshT = function() { var t = {bn: tba_jnBN, uo: [], ui: [], un: 0, d: [], s: [], fn: [], ck: [], cv: [], pend: [], pk: [], pv: [], sv: 0, lk: [], lv: [], looked: false, set: false, setRow: null}; t; };
tba_jrT = tba_jrFreshT();
tba_jrTab = function() { if (tba_jrT.bn != tba_jnBN) tba_jrT = tba_jrFreshT(); tba_jrT; };
tba_jrClean = function(v) { var s = Std.string(v); s = StringTools.replace(s, "|", "/"); s = StringTools.replace(s, "\t", " "); StringTools.replace(s, "\n", " "); };
// a record's input (null: none)
tba_jrIn = function(r, k, v) {
  if (r != null && v != null) { if (r.inp == null) r.inp = {k: [], v: []}; var s = tba_jrClean(v); var i = r.inp.k.indexOf(k); if (i < 0) { r.inp.k.push(k); r.inp.v.push(s); } else r.inp.v[i] = s; }
  0;
};
tba_jrGet = function(r, k) { var i = r == null || r.inp == null ? -1 : r.inp.k.indexOf(k); i < 0 ? null : r.inp.v[i]; };
// an id's card: a field set, written (jn_id) when it is new or changed
tba_jrCard = function(id, k, v) {
  if (id != null && v != null) {
    var t = tba_jrTab(); var s = tba_jrClean(v); var i = t.ck.indexOf(id);
    if (i < 0) { t.ck.push(id); t.cv.push({k: [], v: []}); i = t.ck.length - 1; }
    var c = t.cv[i]; var j = c.k.indexOf(k);
    if (j < 0 || c.v[j] != s) { if (j < 0) { c.k.push(k); c.v.push(s); } else c.v[j] = s; t.pend.push([id, k, s]); t.sv = t.sv + 1; }
  }
  0;
};
tba_jrCardOf = function(id, k) { var t = tba_jrTab(); var i = id == null ? -1 : t.ck.indexOf(id); var j = i < 0 ? -1 : t.cv[i].k.indexOf(k); j < 0 ? null : t.cv[i].v[j]; };
// the cards changed since the last flush, one row per id (before the rows that use them)
tba_jrCardFlush = function() {
  var t = tba_jrTab();
  if (t.pend.length > 0) {
    var ids = []; var parts = [];
    for (p in t.pend) { var i = ids.indexOf(p[0]); if (i < 0) { ids.push(p[0]); parts.push([]); i = ids.length - 1; } parts[i].push(p[1] + "=" + p[2]); }
    if (tba_jrLog) { var n = 0; while (n < ids.length) { tba_jnRows.push(["jn_id", ids[n] + " | " + parts[n].join(" | ")]); n++; } }
    t.pend = [];
  }
  0;
};
// a polled fact (written when it changes, at the look that saw it)
tba_jrPoll = function(id, k, v) {
  if (id != null && v != null) {
    var t = tba_jrTab(); var key = id + " " + k; var s = tba_jrClean(v); var i = t.pk.indexOf(key);
    if (i < 0 || t.pv[i] != s) { if (i < 0) { t.pk.push(key); t.pv.push(s); } else t.pv[i] = s; t.sv = t.sv + 1; if (tba_jrLog) tba_jnRows.push(["jn_poll", id + " | " + k + "=" + s]); }
  }
  0;
};
tba_jrPolled = function(id, k) { var t = tba_jrTab(); var i = t.pk.indexOf(id + " " + k); i < 0 ? null : t.pv[i]; };
// this look's inputs (jn_look, written after the look, tba_jnTake)
tba_jrLookIn = function(k, v) { var t = tba_jrTab(); t.lk.push(k); t.lv.push(tba_jrClean(v)); t.looked = true; 0; };
tba_jrLooked = function() { tba_jrTab().looked = true; 0; };
tba_jrLookFlush = function() {
  tba_jrCardFlush(); tba_jrLookRow();
  tba_jrResNow = [];      // (the first family's resist counts are this look's: THE FIRST FAMILY below)
  0;
};
tba_jrLookRow = function() {      // (builder B: its own function, so the dll can make the row: THE REPLAY INPUTS IN THE DLL below)
  var t = tba_jrTab();
  if (t.looked) {
    if (tba_jrLog) { var s = Std.string(tba_dvNewest()); var i = 0; while (i < t.lk.length) { s += " | " + t.lk[i] + "=" + t.lv[i]; i++; } tba_jnRows.push(["jn_look", s]); }
    t.lk = []; t.lv = []; t.looked = false;
  }
  0;
};
// the hand-off (tba_jnHanded's tail): each family's capture for each new record, the cards
// (perf stage 6, step 5a's architecture review, 2026-12-22, SHOULD-FIX 2) A hand-off of timers only that owes the readers
// nothing never reaches tba_jrHand (THE SKIP, tba_jnHanded; pump.cpp jt_hand): a family or fix that does anything here for a timer
// record names it in src\jskip.cpp owed() and jskip.h's list of reasons, or does it in the dll (dev\PLAN_stage6.md section
// 7). Its proof adds handoff_probe with TBA_SKIP=0 and with the default, the rows byte for byte, and the check (TBA_NATIVE_CHECK=1)
tba_jnOut0 = null;      // == perf stage 6 == (step 5b, THE BOUNDARY: the hand-off's first record when kept out of the list, for life's hook alone, before the kept records': tba_jnHanded)
tba_jrHand = function(kept) {
  if (tba_jnOut0 != null) { var o0 = tba_jnOut0; tba_jnOut0 = null; tba_jlCapture(o0); }
  if (kept.length > 0) { tba_lkNew = 2; for (r0 in kept) { var k0 = r0.kind; if (k0 == "action") { if (r0.b != null && r0.b.type == 0) tba_lkActs.push(r0.b); } else if (k0 == "fx.add") tba_lkFx = true; else if (k0 == "stack.add") tba_lkPic = true; } }      // (battle.hx tba_syncBattle)
  if (tba_jrHooks.length > 0) for (r in kept) for (f in tba_jrHooks) f(r);
  if (tba_jcOn) tba_jcCapN(kept, tba_jnB, tba_fullPairs);      // (what the composer's lines read that no record carries: src\jwords.h, after the families' own)
  tba_jrCardFlush();
  0;
};
// the battle's settings row, once a battle (tba_jnTail's first step, before the pictures' frame and every family's
// capture: perf stage 6, before step 3, 2026-12-21; until then it was tba_jrHand's first, after the pictures' frame,
// capture-values and capture-words, none of which writes a replay input's row or reads a setting from the dll). Again at
// the first hand-off after tba_jrSetAgain is set (a setting may have changed within the battle): with the log on, a later
// row of the battle is written only when its settings differ from the battle's last row, and begins "again=1 | ", so a
// replay applies it where it stands in the battle rather than starting a new battle (dev\REPLAY_INPUTS.md)
tba_jrSetRow = function() {      // (builder B: its own function, as tba_jrLookRow)
  var t = tba_jrTab();
  if (tba_jnB != null && (!t.set || tba_jrSetAgain)) {
    t.set = true; tba_jrSetAgain = false;
    if (tba_jrLog) {
      var s = []; for (sk in tba_jrSets) s.push(sk[0] + "=" + tba_jrClean(sk[1]())); var r = s.join(" | ");
      if (r != t.setRow) { tba_jnRows.push(["jn_set", t.setRow == null ? r : "again=1 | " + r]); t.setRow = r; }
    }
  }
  0;
};
// after the hand-off's jn_rec rows: one jn_in row for each record with inputs
tba_jrInRows = function(kept) {
  if (tba_jrLog) for (r in kept) if (r.inp != null && r.inp.k.length > 0) {
    var s = Std.string(r.stamp); var i = 0; while (i < r.inp.k.length) { s += " | " + r.inp.k[i] + "=" + r.inp.v[i]; i++; }
    tba_jnRows.push(["jn_in", s]);
  }
  0;
};
// the battle's card ids, in the order first carded (journal_compose.hx THE SIDE IN WORDS, journal_life.hx tba_jlUnits), and
// the card and poll values changed in it: read through these, so they read the dll's as well (below)
tba_jrIds = function() { tba_jrTab().ck; };
tba_jrSv = function() { tba_jrTab().sv; };

// == perf stage 6 == (builder B, 2026-12-16; dev\PLAN_stage6.md section 7) THE REPLAY INPUTS IN THE DLL. Each record's inputs
// (by its stamp, so r.inp is gone from the records), the cards, the polls, the look's inputs and the battle's settings mark
// kept in the dll (src\jinputs.cpp, pump.cpp), and the five rows made there with the same text, a value's text the game's
// own Std.string. The functions above stay the readers' own, the way back. The switch (tba_jrNat: pump.cpp's nat_lookup
// calls it after every reader load, with the family on or off; dev\journal_test\jstore.py offline) puts the dll's functions
// in the names tba_jrIn, tba_jrGet, tba_jrCard, tba_jrCardOf, tba_jrPolled, tba_jrLookIn, tba_jrLooked, tba_jrIds and
// tba_jrSv, so a call is the dll's directly, or the readers' own back. Those nine names are the switch's: it puts its
// function in each at every lookup, and keeps what it put there (tba_jrNatHold); finding something else in one (a reader
// file that wrapped or replaced it at its own load, which the next lookup undoes) it writes a jn_nat row naming it before
// putting its own back. No reader file may wrap one of the nine (none does: journal_life.hx wraps tba_jrPoll, which is not
// among them); the dev check (journal_jicheck.hx) wraps them after the switch and tells it so (tba_jrNatHold). The five
// that write rows (tba_jrCardFlush, tba_jrPoll, tba_jrLookRow, tba_jrSetRow, tba_jrInRows) stay the readers' and ask the
// dll while tba_jiNat is set, adding the rows it answers (tba_jrRowsIn, the one reader of the rows' layout: each row's
// kind, then its text). The dll is told the battle when it changes (tba_jnBattle) and, fresh, when the switch first puts
// its functions in place after this file loads. This file loaded again alone mid-battle makes the readers' table afresh
// and sets tba_jnBN back to 0: fresh, the dll begins its cards, polls, look and settings mark afresh too but keeps the
// inputs set so far, which the families not loaded again still read on their records (as the readers' r.inp keeps them),
// and the battle the readers then find again moves them to the last battle's, still read (the merge review's finding 2).
// A full reload that fails partway runs no lookup (pump.cpp load_readers returns before jn_lookup): if this file was
// loaded, tba_jiNat stays false as it leaves it and the readers' own functions answer (records from before hold no r.inp,
// so their inputs read null until the next battle) until a reload succeeds and the switch tells the dll afresh. A switch
// the other way mid-battle leaves that battle's inputs so far on the side it left (only a reload whose lookup turns the
// family the other way could make one), so a family's way back takes effect from the next battle (reasoned)
tba_jiNat = false;      // (pump.cpp sets it with the family's switch; the dll's functions below, loaded by pump.cpp's nat_lookup)
tba_jrNatOn = false;    // (what tba_jrNat last put in place: false after this file loads, so the next switch on tells the dll afresh)
tba_jiIn = null; tba_jiGet = null; tba_jiCard = null; tba_jiCardOf = null; tba_jiPolled = null; tba_jiLookIn = null; tba_jiLooked = null; tba_jiIds = null; tba_jiSv = null;
tba_jiCards = null; tba_jiPoll = null; tba_jiLook = null; tba_jiSetDue = null; tba_jiSet = null; tba_jiInRows = null; tba_jiBattle = null;
tba_jrIn0 = tba_jrIn; tba_jrGet0 = tba_jrGet; tba_jrCard0 = tba_jrCard; tba_jrCardOf0 = tba_jrCardOf; tba_jrPolled0 = tba_jrPolled; tba_jrLookIn0 = tba_jrLookIn; tba_jrLooked0 = tba_jrLooked; tba_jrIds0 = tba_jrIds; tba_jrSv0 = tba_jrSv;
tba_jrCardFlush0 = tba_jrCardFlush; tba_jrPoll0 = tba_jrPoll; tba_jrLookRow0 = tba_jrLookRow; tba_jrSetRow0 = tba_jrSetRow; tba_jrInRows0 = tba_jrInRows;
// the dll's rows (each row's kind, then its text) added to a list of rows (the readers' tba_jnRows; the check's own): the one
// reader of that layout. Most calls have none: the dll answers the one empty list, and the caller asks no further
// (x.length > 0); null (a fault) adds none
tba_jrRowsIn = function(x, into) { var i = 0; while (i + 1 < x.length) { into.push([x[i], x[i + 1]]); i = i + 2; } 0; };
tba_jrCardFlush = function() { if (!tba_jiNat) tba_jrCardFlush0(); else { var x = tba_jiCards(tba_jrLog); if (x != null && x.length > 0) tba_jrRowsIn(x, tba_jnRows); } 0; };
tba_jrPoll = function(id, k, v) { if (!tba_jiNat) tba_jrPoll0(id, k, v); else { var x = tba_jiPoll(id, k, v, tba_jrLog); if (x != null && x.length > 0) tba_jrRowsIn(x, tba_jnRows); } 0; };
tba_jrLookRow = function() {      // (the dll reads the newest record's stamp off the list, only when it writes the row)
  if (!tba_jiNat) tba_jrLookRow0(); else { var x = tba_jiLook(tba_jrLog, tba_jnRecs); if (x != null && x.length > 0) tba_jrRowsIn(x, tba_jnRows); }
  0;
};
// The keys' values asked once a battle, when the row is due, and handed to the dll with the log on or off: the dll keeps
// them as the battle's settings, the one way a native family reads a setting (dev\PLAN_stage6.md section 7, "Its
// settings"); the row is still made only with tba_jrLog. (perf stage 6, before step 3, 2026-12-21: until then the keys were
// handed only with the log on, so a session without it gave a native family none.) The readers' own (tba_jrSetRow0) asks
// them only with the log on, as before: with the inputs family off the dll is handed nothing, so a family with settings
// needs inputs, and a null for a key its row names is its fault (nat_fault), never a hold-back. With tba_jrSetAgain (above)
// they are handed again at the next hand-off, the log on or off, and the dll keeps them in place of the old (so a family
// reads them at each call); its later row (with log, "again=1 | ") only when they differ from the battle's last row
tba_jrSetRow = function() {
  if (!tba_jiNat) tba_jrSetRow0();
  else if (tba_jnB != null && (tba_jiSetDue() || tba_jrSetAgain)) { var kv = []; for (sk in tba_jrSets) { kv.push(sk[0]); kv.push(sk[1]()); } var x = tba_jiSet(kv, tba_jrLog); tba_jrSetAgain = false; if (x != null) tba_jrRowsIn(x, tba_jnRows); }
  0;
};
tba_jrInRows = function(kept) { if (!tba_jiNat) tba_jrInRows0(kept); else if (tba_jrLog) { var x = tba_jiInRows(kept); if (x != null && x.length > 0) tba_jrRowsIn(x, tba_jnRows); } 0; };
// the nine names' functions as the switch (or the check, after it) last put them, in tba_jrNatNames' order (null: none yet)
tba_jrNatNames = ["tba_jrIn", "tba_jrGet", "tba_jrCard", "tba_jrCardOf", "tba_jrPolled", "tba_jrLookIn", "tba_jrLooked", "tba_jrIds", "tba_jrSv"];
tba_jrNatNow = function() { [tba_jrIn, tba_jrGet, tba_jrCard, tba_jrCardOf, tba_jrPolled, tba_jrLookIn, tba_jrLooked, tba_jrIds, tba_jrSv]; };
tba_jrNatHeld = null;
tba_jrNatHold = function() { tba_jrNatHeld = tba_jrNatNow(); 0; };
tba_jrNat = function(on) {
  var h = tba_jrNatHeld; var c = tba_jrNatNow(); var s = []; var i = 0;
  if (h != null) while (i < c.length) { if (c[i] != h[i]) s.push(tba_jrNatNames[i]); i++; }
  if (s.length > 0) tba_jnRows.push(["jn_nat", "the replay inputs' switch found " + s.join(", ") + " not the function it put there (another reader's), and put its own back: the nine names are the switch's (journal.hx THE REPLAY INPUTS IN THE DLL)"]);
  if (on && !tba_jrNatOn) tba_jiBattle(tba_jnBN, true);
  tba_jrNatOn = on;
  tba_jrIn = on ? tba_jiIn : tba_jrIn0; tba_jrGet = on ? tba_jiGet : tba_jrGet0; tba_jrCard = on ? tba_jiCard : tba_jrCard0; tba_jrCardOf = on ? tba_jiCardOf : tba_jrCardOf0;
  tba_jrPolled = on ? tba_jiPolled : tba_jrPolled0; tba_jrLookIn = on ? tba_jiLookIn : tba_jrLookIn0; tba_jrLooked = on ? tba_jiLooked : tba_jrLooked0;
  tba_jrIds = on ? tba_jiIds : tba_jrIds0; tba_jrSv = on ? tba_jiSv : tba_jrSv0;
  tba_jrNatHold();
  0;
};
tba_jrNatHold();      // (the readers' own, as this file leaves them: a file loaded after it that replaces one is named at the lookup)

// ---- THE IDS AND THE PICTURE NAMES (perf stage 6, part 0 of the shared game reads, 2026-12-21; dev\PLAN_stage6.md section
// 14). The ids' tables are the battle's table's uo, ui and un (the units), d and pfDk (the Damages), s (the skills) and fn
// (the function names), made afresh with the inputs' (tba_jrFreshT, above). Only the functions in this block read them:
// every other file asks tba_jrUid, tba_jrSid, tba_jrDid, tba_jrFid, tba_jrFids, tba_jrObj, tba_jrObjK and the four lookups below
// (tba_jrUidOf, tba_jrFidOf, tba_jrUnits, tba_jrUnitN), and reads floating.hx's two picture names only through
// tba_jrSpriteStem and tba_jrCallName, so the reads family (part A) can put the dll's functions in these names without a
// shipping reader's name changing. run_test.py's scenario 23 fails on a read past them: outside REPLAY INPUTS and this
// block, the table (tba_jrTab, tba_jrT, tba_jrFreshT) is named only where its list allows: journal_compose.hx's standing
// units, which keeps the table only to know a new battle's, and journal_jicheck.hx's settings-row check, which reads the
// inputs' set. Tools seed ids and make the tables afresh only through dev\journal_test\jstore.py (seed_id, fresh_tables;
// scenario 25). A1's apply, wrappers and hand-over go in this block, under a "// == " heading, so the scenario covers them.
// Each id's way back is split in two (section 14.2): its answer (tba_jrUidAns0, tba_jrSidAns0, tba_jrDidAns0, tba_jrFidAns0)
// is a list, the id first, then every card write the id makes, in the order made, each as three items (the id carded, the
// key, the value as given); the one applier, tba_jrApply0, writes them through tba_jrCard (the inputs' own, the dll's or the
// readers') and answers the id. The order is part of the bytes: a new skill whose owner is new writes the skill's name,
// cls and lv, then the unit's cards, then the skill's of, says and lk, as tba_jrSid wrote them one by one before
// tba_jrApply0: an answer's card writes, then the id (the readers' way back for every id). (Part A1, 2026-12-21) The
// function names' ids and the Damages' are the dll's while the reads family is on (THE IDS IN THE DLL, below): their way
// back keeps the readers' own under tba_jrFid0, tba_jrFids0, tba_jrFidOf0 and tba_jrDid0, and its texts (tba_jrApply0,
// tba_jrFidAns0, tba_jrFidsAns0, tba_jrFidOf0, tba_jrDidAns0, with journal.hx's tba_jnFn) are pinned to the dll's copy (src\jreads_pins.h): one changes
// with the other, in one commit. The id letters and the card key they write are the vocabulary below, which the dll is
// handed. (Part A2, 2026-12-22) The units' and the skills' ids are the dll's too, whole, with their cards and their lookups:
// the readers' own are kept under tba_jrUid0, tba_jrSid0, tba_jrUidOf0, tba_jrUnits0, tba_jrUnitN0, tba_jrObj0 and tba_jrObjK0,
// the picture names' under tba_jrSpriteStem0 and tba_jrCallName0, and the way back (tba_jrUidAns0, tba_jrUidTo, tba_jrSidAns0,
// tba_jrSkSays, tba_jrSkLeft, tba_jnNm, the lookups' own and the picture names' own) is pinned, with the shipping functions
// the cards are made by (battle.hx tba_name, review.hx tba_teamOf, core.hx tba_cn, sync.hx tba_fullSwap and tba_fullWordCh,
// mechanics.hx's lookups, floating.hx's picture names): each carries a comment line saying so
tba_jrdIdD = "d"; tba_jrdIdN = "n"; tba_jrdFnKey = "fn";      // (the vocabulary: a Damage's id letter, a function name's, and its card's key; tba_jrdTables)
tba_jrdIdU = "u"; tba_jrdIdK = "k";      // (part A2: a unit's id letter, a skill's; the cards' keys, the mechanics table's class prefix, and the mechanics field the skills' lk reads)
tba_jrdKName = "name"; tba_jrdKFull = "full"; tba_jrdKSide = "side"; tba_jrdKDummy = "dummy"; tba_jrdKCls = "cls"; tba_jrdKLv = "lv"; tba_jrdKOf = "of"; tba_jrdKSays = "says"; tba_jrdKLk = "lk";
tba_jrdClassK = "class:"; tba_jrdLeftF = "blockLeft";
tba_jrdKGrouped = "grouped_names";      // (part B: the key tba_jrSets gives tba_groupedNames, which the dll's copy of battle.hx tba_namesJoin reads at the inputs' setting; reads_test.py section 1 holds it to tba_jrSets)
tba_jrdLookK = ["fx.add", "fx.remove", "fx.clear", "skill", "skill.finish", "shift", "turn.start", "turn.end", "member.add", "member.remove", "action", "word", "swap", "invalidate", "stack.add", "stack.remove"];      // (part C: the record kinds tba_jnLook, tba_jnUnitOf and tba_jnStackLook test, in src\jreads.h Reads's order; reads_test.py section 1 holds them to those texts)
tba_jrdSayF = "say"; tba_jrdCauseF = "cause"; tba_jrdMinF = "minLevel";      // (the A2 step 1 review, note 3: the mechanics fields tba_jrdTables hands over, the words mechanics.hx's pinned tba_mechSay, tba_mechCause and tba_mechOfSkill read; reads_test.py section 1 holds them to those texts, so a rename there, its pin changed, fails until these follow)
tba_jrApply0 = function(x) { var i = 1; while (i < x.length) { tba_jrCard(x[i], x[i + 1], x[i + 2]); i = i + 3; } x[0]; };
// a unit's id (u1, u2, ... in order of first sight in the battle), its card kept: the name as the readers say it, the
// name as the look's end says it when the full names change it ("full", sync.hx tba_fullSwap: "Armor Drn" is "Armored
// Drone"), the side (tba_teamOf: 1 the party, 2 the enemies), a dummy
tba_jrUid0 = function(o) { tba_jrApply0(tba_jrUidAns0(o)); };
tba_jrUid = tba_jrUid0;
tba_jrUidAns0 = function(o) { var x = [null]; x[0] = tba_jrUidTo(o, x); x; };
// (the unit's card writes added to x, its id answered: a skill's answer takes its owner's cards where tba_jrSid made them)
tba_jrUidTo = function(o, x) {
  var r = null;
  if (o != null) {
    var t = tba_jrTab(); var i = t.uo.indexOf(o);
    if (i < 0) { t.un++; t.uo.push(o); t.ui.push(tba_jrdIdU + t.un); i = t.uo.length - 1; }
    r = t.ui[i];
    var nm = tba_name(o); x.push(r); x.push(tba_jrdKName); x.push(nm);
    var fl = tba_fullPairs.length > 0 ? tba_fullSwap(nm) : nm; if (fl != nm) { x.push(r); x.push(tba_jrdKFull); x.push(fl); }
    var b = Reg.getBattleState(); if (b != null && o.isDummy != true) { x.push(r); x.push(tba_jrdKSide); x.push(tba_teamOf(b, o)); }
    if (o.isDummy == true) { x.push(r); x.push(tba_jrdKDummy); x.push(1); }
  }
  r;
};
// a unit's id with no card written, or null when the battle has not seen it (journal_life.hx tba_jlUid, journal_pictures.hx
// tba_pkTook)
tba_jrUidOf0 = function(o) { var t = tba_jrTab(); var i = o == null ? -1 : t.uo.indexOf(o); i < 0 ? null : t.ui[i]; };
tba_jrUidOf = tba_jrUidOf0;
// the battle's units in order of first sight, as a new list; and how many (journal_life.hx: the cause frame's skill is
// looked for again only when the battle has shown a unit not seen before)
tba_jrUnits0 = function() { tba_jrTab().uo.copy(); };
tba_jrUnits = tba_jrUnits0;
tba_jrUnitN0 = function() { tba_jrTab().uo.length; };
tba_jrUnitN = tba_jrUnitN0;
// the live object of an id (live only: to hand a speech path its object after the decision; never compared)
tba_jrObj0 = function(id) { var t = tba_jrTab(); var i = id == null ? -1 : t.ui.indexOf(id); i < 0 ? null : t.uo[i]; };
tba_jrObj = tba_jrObj0;
// a Damage's id: d and the stamp of the first record carrying it (r: the record now carrying it; null only looks). It
// writes no card: its answer is the id alone. tba_pfOn false: the loop (tba_pfDid0), here and not in the answer, so the
// answer is the tba_pfOn-true path alone (PLAN_stage6 section 7, "Its scripted reference is the tba_pfOn-true path")
tba_jrDid0 = function(d, r) { tba_pfOn ? tba_jrApply0(tba_jrDidAns0(d, r)) : tba_pfDid0(d, r); };
tba_jrDid = tba_jrDid0;
tba_pfDid0 = function(d, r) {
  var id = null;
  if (d != null) {
    var t = tba_jrTab(); var i = t.d.length - 1; while (i >= 0 && id == null) { if (t.d[i][0] == d) id = t.d[i][1]; i--; }
    if (id == null && r != null) { id = tba_jrdIdD + r.stamp; t.d.push([d, id]); if (t.d.length > 256) t.d.shift(); }
  }
  id;
};
// == perf == (round 3, 2026-12-12; dev\REBUILD_perf_2026-12-12.md "Round 3") A DAMAGE'S ID BY ONE SEARCH. The loop above walks
// the battle's last 256 Damages one at a time in the interpreter, all 256 for a Damage not yet seen: the largest single
// part of the owner's worst strike frames in the probe (172,015 of 782,244 steps at f78012, 35 calls). The same answer from
// one search: the Damages kept beside the list (t.pfDk, each t.d entry's Damage in the same place), searched from the end
// with lastIndexOf, which compares as the loop does (==). The two lists are pushed and shifted together; t.pfDk is made
// again from t.d when their lengths differ (a new battle's table, or the first call). tba_pfOn false: tba_jrDid's loop
tba_jrDidAns0 = function(d, r) {
  var id = null;
  if (d != null) {
    var t = tba_jrTab();
    if (t.pfDk == null || t.pfDk.length != t.d.length) { t.pfDk = []; for (e in t.d) t.pfDk.push(e[0]); }
    var i = t.pfDk.lastIndexOf(d); if (i >= 0) id = t.d[i][1];
    if (id == null && r != null) { id = tba_jrdIdD + r.stamp; t.d.push([d, id]); t.pfDk.push(d); if (t.d.length > 256) { t.d.shift(); t.pfDk.shift(); } }
  }
  var x = [id]; x;      // (a statement may not begin with "[": the script engine reads it as an index of the if before it)
};
// a skill object's id: k and the stamp of the first record carrying it; its card: the name, the class, the level, whose
// it is, and two things the readers' mechanics table gives from those three (mechanics.hx is not run offline): the
// words for it as a cause ("says") and the kind of what a shield of that name has left ("lk", mechanics.hx blockLeft)
tba_jrSid0 = function(sk, r) { tba_jrApply0(tba_jrSidAns0(sk, r)); };
tba_jrSid = tba_jrSid0;
tba_jrSidAns0 = function(sk, r) {
  var x = [null];
  if (sk != null && tba_cn(sk) != "String") {
    var id = null; var t = tba_jrTab(); var i = t.s.length - 1; while (i >= 0 && id == null) { if (t.s[i][0] == sk) id = t.s[i][1]; i--; }
    if (id == null && r != null) {
      id = tba_jrdIdK + r.stamp; t.s.push([sk, id]); if (t.s.length > 128) t.s.shift();
      var nm = tba_jnNm(sk); x.push(id); x.push(tba_jrdKName); x.push(nm); x.push(id); x.push(tba_jrdKCls); x.push(tba_cn(sk));
      var lv = Reflect.field(sk, "level"); if (lv != null) { x.push(id); x.push(tba_jrdKLv); x.push(lv); }
      var ow = Reflect.field(sk, "character"); if (ow != null) { var u = tba_jrUidTo(ow, x); x.push(id); x.push(tba_jrdKOf); x.push(u); }
      x.push(id); x.push(tba_jrdKSays); x.push(tba_jrSkSays(sk, nm));
      var lk = tba_jrSkLeft(nm); if (lk != "") { x.push(id); x.push(tba_jrdKLk); x.push(lk); }
    }
    x[0] = id;
  }
  x;
};
// (part A2) a skill's says and lk as the mechanics table gives them, each one function the dll's copy stands for
tba_jrSkSays = function(sk, nm) { tba_mechCause(tba_mechOfSkill(sk), nm); };
tba_jrSkLeft = function(nm) { tba_mechGet(nm, tba_jrdLeftF, ""); };
// a skill id's live object, or null (journal_effects.hx tba_jeDispel: the skill records' cards hold the words; the level
// and the table entry are read from it)
tba_jrObjK0 = function(id) { var t = tba_jrTab(); var o = null; for (x in t.s) if (o == null && x[1] == id) o = x[0]; o; };
tba_jrObjK = tba_jrObjK0;
// a native frame's function ("timegame.Damage.block:448" gives timegame.Damage.block): n1, n2, ... in the battle
tba_jrFid0 = function(f) { tba_jrApply0(tba_jrFidAns0(f)); };
tba_jrFid = tba_jrFid0;
tba_jrFidAns0 = function(f) {
  var t = tba_jrTab(); var nm = tba_jnFn(f); var i = t.fn.indexOf(nm); var x = [null];
  if (i < 0) { t.fn.push(nm); i = t.fn.length - 1; x.push(tba_jrdIdN + (i + 1)); x.push(tba_jrdFnKey); x.push(nm); }
  x[0] = tba_jrdIdN + (i + 1);
  x;
};
// a function name's id (the name as tba_jnFn gives it), or null when the battle's list does not hold it: nothing added, no
// card (journal_attach.hx's frames, journal_life.hx tba_jlCz, journal_jacheck.hx)
tba_jrFidOf0 = function(nm) { var i = tba_jrTab().fn.indexOf(nm); i < 0 ? null : tba_jrdIdN + (i + 1); };
tba_jrFidOf = tba_jrFidOf0;
// (part A1, 2026-12-21) a list of function names' ids, joined by ",", in one call (journal_attach.hx tba_jaApFrames and
// tba_jaFrames, a record's frames: one call a record where it made two a name; part 0's correctness review). Each name's id as the list
// holds it (tba_jrFidOf0), else as tba_jrFid gives it (added, its card written), the cards in the names' order, as the
// names were asked one by one before
tba_jrFids0 = function(fs) { tba_jrApply0(tba_jrFidsAns0(fs)); };
tba_jrFids = tba_jrFids0;
tba_jrFidsAns0 = function(fs) {
  var x = [null]; var ids = [];
  for (nm in fs) { var f = tba_jrFidOf0(nm); if (f == null) { var a = tba_jrFidAns0(nm); f = a[0]; var i = 1; while (i < a.length) { x.push(a[i]); i++; } } ids.push(f); }
  x[0] = ids.join(",");
  x;
};
// the two picture names, under journal names (floating.hx, shipping: tba_picOfSprite, a picture's stem from its sprite, and
// tba_icCallName, an effect entry's skill name). They were journal_capwords.hx's tba_jrwPicOf and tba_jrwNameOf
tba_jrSpriteStem0 = function(sp) { tba_picOfSprite(sp); };
tba_jrSpriteStem = tba_jrSpriteStem0;
tba_jrCallName0 = function(e) { tba_icCallName(e); };
tba_jrCallName = tba_jrCallName0;
// (perf stage 6, the shared game reads, part C) the hand-off's look at its kept records (tba_jnHanded), under a journal name the
// reads family's switch holds: the readers' own looks at each in order (tba_jnLook)
tba_jrLook0 = function(kept) { for (r in kept) tba_jnLook(r); 0; };
tba_jrLook = tba_jrLook0;

// == perf stage 6 == (the shared game reads, part A1, 2026-12-21; dev\PLAN_stage6.md section 14) THE IDS IN THE DLL. The
// function names' ids and the Damages' kept in the dll (src\jreads.cpp, the reads family; pump.cpp THE READS FAMILY): the
// switch (tba_jrdSwitch: pump.cpp's nat_lookup calls it after every reader load, with the family on or off, after the
// inputs', which it needs, since the fn cards go into the inputs' store; dev\journal_test\jstore.py offline) puts the dll's
// functions in the names tba_jrFid, tba_jrFids, tba_jrFidOf and tba_jrDid, so a call is the dll's directly (its fn cards
// written by the dll's one applier, through the inputs' card body), or the readers' own back (tba_jrFid0 and the rest). Those
// four names are the switch's, held as the inputs' switch holds its nine (tba_jrdHold; a jn_nat row names one another reader put
// there); the dev check (journal_rdcheck.hx) wraps them after the switch and tells it so. The tables are handed over when
// the switch flips: on, the readers' table to the dll (tba_jrdTake), so a flip inside a battle keeps the numbering; off,
// the dll's to the readers' (tba_jrdBack), through the dll's give kept from the last lookup with the family on
// (tba_jrdGiveHeld: the lookup that turns the family off has already nulled its entries). After this file loads, both
// tables are fresh (the inputs' switch tells the dll so first), so the first take is empty. The dll is handed the
// vocabulary above by a call (tba_jrdTables), which the lookup makes twice: it has no side effects. Dry (tba_jrdDry(1)) is
// the check's; the switch sets it back (0) at every lookup, before the check runs.
// (Part A2, 2026-12-22) The switch's names are thirteen: the units' and the skills' ids, their five lookups and the two
// picture names join them. tba_jrUid and tba_jrSid take two wrappers (tba_jrdUidW, tba_jrdSidW) that pass tba_fullPairs at
// each call, which the dll reads again only when it is a different list (tba_fullLearn assigns a new one at every change);
// the picture names take two (tba_jrdStemW, tba_jrdCallW) that call the readers' own where the dll answers null, not asked
// (where the game's getter would throw: the readers' own then throws as it does). The hand-over is one list, [fn, d, uo, ui,
// un, s], both ways (section 14.4, "take taking give's single list"). The tables handed over hold the mechanics table too:
// every key of tba_mechT, then each field the copies read (say, cause, minLevel and blockLeft) as key and Std.string text.
// (Part B, 2026-12-22) And the data of battle.hx's eleven text functions, copied in the dll for its native callers to come:
// tba_attr as (stem, name) pairs, tba_popOwn as (name, up or down, words) triples, tba_pluralNames, and grouped_names' key
// (tba_jrdKGrouped). None is ever changed after battle.hx loads; the tables are gathered again at every lookup
// (Part C, 2026-12-22) The hand-off's look is the dll's too: the switch's fourteenth name, tba_jrLook, takes tba_jrdLookW,
// which hands the kept records to the dll's look (tba_jrdLook: tba_jnLook with tba_jnUnitOf and tba_jnStackLook, battle.hx
// tba_fxWho, each pinned). It writes each record's fields as tba_jnLook would and answers the places it left to the readers
// (a record whose shape it does not copy, or one it faulted at, a fault counted: tba_jnLook then looks at it, and throws
// where it throws); null, the readers' own at every record. The look's kinds come in the tables, the thirteenth (tba_jrdLookK)
tba_jrdNat = false;      // (pump.cpp sets it with the family's switch; the dll's functions below, loaded by pump.cpp's nat_lookup)
tba_jrdOn = false;       // (what tba_jrdSwitch last put in place: false after this file loads, so the next switch on takes the readers' table)
tba_jrdFid = null; tba_jrdFids = null; tba_jrdFidOf = null; tba_jrdDid = null; tba_jrdGive = null; tba_jrdTake = null; tba_jrdDry = null;
tba_jrdUid = null; tba_jrdSid = null; tba_jrdUidOf = null; tba_jrdUnits = null; tba_jrdUnitN = null; tba_jrdObj = null; tba_jrdObjK = null; tba_jrdStem = null; tba_jrdCall = null; tba_jrdFaults = null; tba_jrdLook = null;      // (tba_jrdFaults: the family's faults so far, the dev check's; the A2 step 1 review, note 1)
tba_jrdGiveHeld = null;
// (the id letters d, n, u, k; the card keys; the class prefix; then the mechanics table; then the eleven's data; then the look's kinds: src\jreads.h Reads's order)
tba_jrdTables = function() {
  var mk = []; var ms = []; var mc = []; var mm = []; var ml = [];
  if (tba_mechT != null) for (k in tba_mechT.keys()) {
    var e = tba_mechT.get(k); mk.push(k);
    var v = Reflect.field(e, tba_jrdSayF); if (v != null) { ms.push(k); ms.push(Std.string(v)); }
    v = Reflect.field(e, tba_jrdCauseF); if (v != null) { mc.push(k); mc.push(Std.string(v)); }
    v = Reflect.field(e, tba_jrdMinF); if (v != null) { mm.push(k); mm.push(Std.string(v)); }
    v = Reflect.field(e, tba_jrdLeftF); if (v != null) { ml.push(k); ml.push(Std.string(v)); }
  }
  var at = []; if (tba_attr != null) for (k in tba_attr.keys()) { at.push(k); at.push(Std.string(tba_attr.get(k))); }
  var po = []; if (tba_popOwn != null) for (o in tba_popOwn) { po.push(Std.string(o[0])); po.push(Std.string(o[1])); po.push(Std.string(o[2])); }
  var pl = []; if (tba_pluralNames != null) for (p in tba_pluralNames) pl.push(Std.string(p));
  var t = [[tba_jrdIdD, tba_jrdIdN, tba_jrdIdU, tba_jrdIdK], [tba_jrdFnKey, tba_jrdKName, tba_jrdKFull, tba_jrdKSide, tba_jrdKDummy, tba_jrdKCls, tba_jrdKLv, tba_jrdKOf, tba_jrdKSays, tba_jrdKLk], [tba_jrdClassK], mk, ms, mc, mm, ml, at, po, pl, [tba_jrdKGrouped], tba_jrdLookK];
  t;
};
tba_jrdNames = ["tba_jrFid", "tba_jrFids", "tba_jrFidOf", "tba_jrDid", "tba_jrUid", "tba_jrSid", "tba_jrUidOf", "tba_jrUnits", "tba_jrUnitN", "tba_jrObj", "tba_jrObjK", "tba_jrSpriteStem", "tba_jrCallName", "tba_jrLook"];
tba_jrdNow = function() { var n = [tba_jrFid, tba_jrFids, tba_jrFidOf, tba_jrDid, tba_jrUid, tba_jrSid, tba_jrUidOf, tba_jrUnits, tba_jrUnitN, tba_jrObj, tba_jrObjK, tba_jrSpriteStem, tba_jrCallName, tba_jrLook]; n; };
tba_jrdHeld = null;
tba_jrdHold = function() { tba_jrdHeld = tba_jrdNow(); 0; };
tba_jrdUidW = function(o) { tba_jrdUid(o, tba_fullPairs); };
tba_jrdSidW = function(sk, r) { tba_jrdSid(sk, r, tba_fullPairs); };
tba_jrdStemW = function(sp) { var r = tba_jrdStem(sp); r == null ? tba_jrSpriteStem0(sp) : r; };
tba_jrdCallW = function(e) { var r = tba_jrdCall(e); r == null ? tba_jrCallName0(e) : r; };
tba_jrdLookW = function(kept) { var x = tba_jrdLook(kept); if (x == null) tba_jrLook0(kept); else for (i in x) tba_jnLook(kept[i]); 0; };      // (part C: the places the dll left to the readers, in order)
tba_jrdSwitch = function(on) {
  var h = tba_jrdHeld; var c = tba_jrdNow(); var s = []; var i = 0;
  if (h != null) while (i < c.length) { if (c[i] != h[i]) s.push(tba_jrdNames[i]); i++; }
  if (s.length > 0) tba_jnRows.push(["jn_nat", "the shared game reads' switch found " + s.join(", ") + " not the function it put there (another reader's), and put its own back: the fourteen names are the switch's (journal.hx THE IDS IN THE DLL)"]);
  if (on) { tba_jrdGiveHeld = tba_jrdGive; tba_jrdDry(0); if (!tba_jrdOn) { var t = tba_jrTab(); tba_jrdTake([t.fn, t.d, t.uo, t.ui, t.un, t.s]); } }
  else if (tba_jrdOn && tba_jrdGiveHeld != null) tba_jrdBack(tba_jrdGiveHeld());
  tba_jrdOn = on;
  tba_jrFid = on ? tba_jrdFid : tba_jrFid0; tba_jrFids = on ? tba_jrdFids : tba_jrFids0; tba_jrFidOf = on ? tba_jrdFidOf : tba_jrFidOf0; tba_jrDid = on ? tba_jrdDid : tba_jrDid0;
  tba_jrUid = on ? tba_jrdUidW : tba_jrUid0; tba_jrSid = on ? tba_jrdSidW : tba_jrSid0; tba_jrUidOf = on ? tba_jrdUidOf : tba_jrUidOf0; tba_jrUnits = on ? tba_jrdUnits : tba_jrUnits0;
  tba_jrUnitN = on ? tba_jrdUnitN : tba_jrUnitN0; tba_jrObj = on ? tba_jrdObj : tba_jrObj0; tba_jrObjK = on ? tba_jrdObjK : tba_jrObjK0;
  tba_jrSpriteStem = on ? tba_jrdStemW : tba_jrSpriteStem0; tba_jrCallName = on ? tba_jrdCallW : tba_jrCallName0;
  tba_jrLook = on ? tba_jrdLookW : tba_jrLook0;
  tba_jrdHold();
  0;
};
// the dll's tables as tba_jrdGive answers them ([fn, d, uo, ui, un, s]: the names in order, the [Damage, id] pairs oldest
// first, the units and their ids in order, their count, the [skill, id] pairs oldest first) copied into lists of the
// readers' own (null, a fault: the readers' table kept as it is)
tba_jrdBack = function(x) {
  if (x != null) {
    var t = tba_jrTab(); var fn = []; var d = []; var dk = []; var uo = []; var ui = []; var sk = [];
    for (nm in x[0]) fn.push(nm);
    for (p in x[1]) { d.push([p[0], p[1]]); dk.push(p[0]); }
    for (u in x[2]) uo.push(u);
    for (ud in x[3]) ui.push(ud);
    for (q in x[5]) sk.push([q[0], q[1]]);
    t.fn = fn; t.d = d; t.pfDk = dk; t.uo = uo; t.ui = ui; t.un = x[4]; t.s = sk;
  }
  0;
};
tba_jrdHold();      // (the readers' own, as this file leaves them)

// ---- THE FIRST FAMILY SPOKEN FROM THE JOURNAL (2026-12-11, rebuild stage 2: word owners and blocks; dev\REBUILD_stage2.md).
// This family's facts come from the game's calls, never from guesses at what is drawn.
// - WHOSE WORD (battle.hx, FLOATING WORDS). The game draws IMMUNE inside Damage.invalidate and RESISTED inside
//   BattleEffects.add (hooks.cpp, A FLOATING WORD'S CAUSE): the word's note is a child of its routine's timer, the timer's
//   a child of the invalidate or add it was called under. The unit is that call's: the Damage's target for IMMUNE, the
//   list's unit for RESISTED. An IMMUNE word names the immunity its record names, as today ("immune, Absorb Fire"). This
//   replaces the nearest nullify record within 200 px, the Resisted routine's actor, and the crowd test.
// - A STOPPED HIT (battle.hx, SHIELDS). A nullify record (type 7) is an immunity when the Damage.invalidate call that wrote
//   it was given the immune flag true; a block when Damage.block wrote it, or invalidate with the flag false or unset; a
//   block too when Damage.reduce wrote it (the game treats a reduction as a block: the same record, the same
//   onDamageBlockedEffect). This replaces the list of classes, tba_immuneCls.
// - THE REST OF A HIT. Damage.block, when the shield takes only part of a hit, writes its record (Skill.hx near L448) and
//   then hands the rest to Character.addDamage (L458), which writes the rest's record: that record's stack holds
//   Damage.block's frame one place below the block record's. This replaces the rest test (same unit, same type, same delay).
// - A BLOCK'S PLACE IN ITS STRIKE: before the hit recorded next after it, by the journal's order, in place of the count
//   of this action's records (blocksInto, whose count went stale after sixty records).
// When the journal has no record for one of these (none found among the newest 1000, a flag it could not read, a word
// with no invalidate or add above it), that one item takes today's path, and is counted (jn_health, "as before").
tba_jrFresh = function() { var n = {w: 0, wOld: 0, s: 0, sOld: 0, rest: 0, placed: 0, placedOld: 0}; n; };
tba_jrN = tba_jrFresh();
// the journal's record of battle record a (an addAction note whose record is a), among the battle's newest 1000, or null
tba_jrRecOf = function(a) {
  var r = null; var i = tba_jnRecs.length - 1; var lo = tba_jnLo(0, 1000);      // (perf stage 6, step 5b's step 1: STORE PLACES AS THE READERS' MEASURE)
  while (i >= 0 && tba_jnRecs[i].stamp >= lo && r == null) { var x = tba_jnRecs[i]; if (x.kind == "action" && x.b == a) r = x; i--; }
  r;
};
// (enemies.hx, tba_enResistOf: the RESISTED line's count) the resist count of unit c while a RESISTED word from the
// journal over it is in this look: the one its add left, read at the add's hand-off (the newest for c in this look), or
// the given count (today's, read live)
tba_jrResNow = [];
tba_jrResOf = function(c, live) {
  var n = null; for (x in tba_jrResNow) if (x[0] == c && x[1] != null) n = x[1];
  n == null ? live : Std.parseInt(n);
};
// THE FAMILY'S INPUTS (dev\REPLAY_INPUTS.md, "Stage 2's keys"), captured at the hand-off while the game's objects are in
// reach: on a battle record (action) its unit, its Damage, the functions of its frames 0 and 1, and on a stopped hit
// (type 7) its skill (the card: name, class, level, whose, the words for it, the kind of what it has left) and what that
// shield has left; on an invalidate its unit (the Damage's target), its skill and the immune flag; on an add its unit, and
// when resisted, the unit's resist count after it
tba_jrCapture = function(r) {
  if (tba_jrOn) {
    var k = r.kind;
    if (k == "action") {
      tba_jrIn(r, "u", tba_jrUid(r.unit));
      if (r.dm != null) tba_jrIn(r, "d", tba_jrDid(r.dm, r));
      if (r.frames.length > 0) tba_jrIn(r, "f0", tba_jrFid(r.frames[0]));
      if (r.frames.length > 1) tba_jrIn(r, "f1", tba_jrFid(r.frames[1]));
      if (r.b != null && Std.string(r.b.type) == "7") {
        var sk = Reflect.field(r.b, "skill");
        if (sk != null && tba_cn(sk) != "String") { tba_jrIn(r, "k", tba_jrSid(sk, r)); tba_jrIn(r, "left", tba_jrLeftNow(r.unit, sk)); }
      }
    } else if (k == "invalidate") {
      tba_jrIn(r, "u", tba_jrUid(r.unit)); tba_jrIn(r, "k", tba_jrSid(r.b, r));
      if (r.i0 == 0 || r.i0 == 1 || r.i0 == 2) tba_jrIn(r, "imm", r.i0);
    } else if (k == "fx.add") {
      tba_jrIn(r, "u", tba_jrUid(r.unit));
      if (r.resisted == true) tba_jrIn(r, "res", tba_enResistOf(r.unit));
    }
  }
  0;
};
// what the shield skill sk of unit c has left now, as a number (battle.hx tba_shieldLeft's reading), or null
tba_jrLeftNow = function(c, sk) {
  var n = null; var kind = tba_mechGet(tba_jnNm(sk), "blockLeft", "");
  if (kind == "pool") { var fe = tba_shieldEffect(c, sk); var dv = fe == null ? null : Reflect.field(fe, "data"); if (dv != null && !tba_isNum(dv)) dv = Reflect.field(dv, "nullify"); if (tba_isNum(dv)) n = Std.int(dv); }
  else if (kind == "uses") { var bc = Reflect.field(sk, "_blockCount"); if (!tba_isNum(bc)) bc = Reflect.field(sk, "blockCount"); if (tba_isNum(bc)) n = Std.int(bc); }
  else if (kind == "maxUses") { var u = Reflect.field(sk, "uses"); var mu = Reflect.getProperty(sk, "maxUses"); if (tba_isNum(u) && tba_isNum(mu)) n = Std.int(mu - u); }
  n;
};
tba_jrHook(tba_jrCapture);


// ---- DELIVERY (dev\DELIVERY.md). The owner, 2026-12-11: "Compose at the record, drop in animation by animation." THE QUEUE IS
// THE DLL'S (2026-12-24, "old path off"; src\jdeliver.h has its rules, src\jdeliver_game.cpp its entries, the family "deliver",
// tba_dqOn while it runs). Here: the metas the families give their lines (tba_dvTag(out, from, meta) after the call that pushed
// them; tba_dvMeta, tba_dvOfRecs make one; tba_dvCur is the meta of the part being added to today's gain and loss runs), the
// look's end, which hands lines in and puts what drops in its output, and the two waits only the readers can tell (a timer
// the game's list must be asked for, an anchor's line). With it off every line is said as it is made
tba_dvOn = false;          // (pump.cpp: the journal live, its readers loaded, journal_delivery 1)
tba_dqOn = false;
tba_dvB = null;                        // the battle the queue is in
tba_dvTagE = []; tba_dvTagM = [];      // the look's output records tagged by a family, and their metas
tba_dvCur = null;                      // the meta of the line a family composes through today's grouped line makers
tba_dvGainM = []; tba_dvLossM = [];    // the metas of the parts of today's gain run and loss run (tba_gainRun, tba_lossRun)
tba_dvLife = [];                       // the life family's lines said through today's grouping (the end lines): [line, meta]
// (fix/strikes-bound-join, 2026-12-22) A join held for the one line (his ruling of 2026-12-05, summons joining in one line)
// keeps its record's meta here (journal_life.hx tba_jlHold; today's join in battle.hx tba_battleRecords, its record's), and
// the line takes the oldest (tba_joinFlush, tba_dvJoin), as the gain and loss runs do. It had gone in place, at the newest
// record: scene 10's "Iana's Cana joins the battle" (its record 255) after "Cana gains Draining Cloud" (266), recorded after.
// A join with no record (the arrival check) keeps none, in place as before
tba_dvTurnE = [];                      // the look's turn line, own-turn line and counters (tba_syncBattle), kept apart
tba_dvTook = 0;                        // the frame of the last pump's end (tba_jnTake): a look's frame is the next
tba_dvCombat = false;                  // (sync.hx) battle lines said since the last key
tba_dvF = function() { tba_dvTook + 1; };
tba_dvMeta = function(ma, mi, ev, kind, fam) { var m = {ma: ma, mi: mi, ev: ev, kind: kind, fam: fam}; m; };
// the newest record handed off: a line with no records of its own is "in place", after every output whose records are older
tba_dvNewest = function() { tba_jnNewest(); };      // (perf stage 6, step 5b's step 1: the store's, THE STORE'S NEWEST above; it was the list's last record's stamp)
// every speech record of out from index from not tagged yet takes meta m
tba_dvSpeech = function(e) { e != null && e.length > 3 && e[0] != "C" && !StringTools.endsWith(Std.string(e[1]), "-unspoken"); };
tba_dvTag = function(out, from, m) {
  if (m != null) { var i = from < 0 ? 0 : from; while (i < out.length) { var e = out[i]; if (tba_dvSpeech(e) && tba_dvTagE.indexOf(e) < 0) { tba_dvTagE.push(e); tba_dvTagM.push(m); } i++; } }
  0;
};
// several metas as one (a grouped line): the oldest key, every event; null when none is given
tba_dvJoin = function(ms) {
  var r = null;
  for (m in ms) if (m != null) {
    if (r == null) r = tba_dvMeta(m.ma, m.mi, m.ev.copy(), m.kind, m.fam);
    else { if (m.ma < r.ma || (m.ma == r.ma && m.mi < r.mi)) { r.ma = m.ma; r.mi = m.mi; } for (x in m.ev) if (r.ev.indexOf(x) < 0) r.ev.push(x); if (r.kind != m.kind) r.kind = r.kind + "+" + m.kind; }
  }
  r;
};
// today's gain and loss runs (battle.hx tba_gainAdd, tba_gainFlush, tba_lossRunAdd, tba_lossFlush, each with a "tba_jr"
// line): each part keeps the meta it was added with (ms, the metas, kept as long as the run: n, its parts); the grouped
// lines take them all (tba_dvJoin)
tba_dvRunAdd = function(ms, n) { var r = ms; while (r.length > 0 && r.length >= n) r.shift(); r.push(tba_dvCur); r; };
// the records the look reads in order (battle.hx tba_battleRecords): the lines a record's reading pushes, not tagged by a
// family, take its record's stamp (a skill's line before its strike when both were written in one frame)
tba_dvRecMark = null;
tba_dvAt = function(out, a) {
  if (tba_dvRecMark != null) tba_dvTag(out, tba_dvRecMark[0], tba_dvRecMark[1]);
  var r = a == null ? null : tba_jrRecOf(a);
  tba_dvRecMark = r == null ? null : [out.length, tba_dvMeta(r.stamp, r.stamp, [], "record", "today")];
  0;
};
tba_dvAtEnd = function(out) { tba_dvAt(out, null); 0; };
// (fix/dice-order, 2026-12-23) THE DICE LINE AT ITS USE. floating.hx's dice line ("Chance rolls 6 and 3.", from the "dice"
// argument note: RollDice._throwDice, called in RollDice.proc before the outcome's call) has no record of its own. In
// place, it was keyed at the newest record, its use's cost; when the composer still held the use for its result (a use
// on its own unit, journal_compose.hx tba_jcUses), and Break a Leg's Break Bones or Cursed Luck's Curse came by a timer
// after the dice landed, the dice line was said first and "Chance: Roll Dice." up to 76 frames later (the dice scene,
// 2026-12-23_032232 turn D; 050351). Now kind "dice": keyed at its use's type 0 record (major), in place among the rest
// (minor, the newest record), as tba_dvStunTag keys a stun line. So it follows its use's line, the composer's (keyed at the
// skill record) or today's (at the type 0 record, tba_dvAt), and comes before the outcome's lines, as the faces are drawn
// before the outcome; the composer's hand-in says a use it still holds before it (journal_compose.hx tba_jcHeldAt). The use:
// the newest skill record of the note's skill among the battle's newest 1000, as tba_jrRecOf finds an action; none, in
// place as before. The dice line is out's last line (battle.hx tba_cline pushes it last), its text tx. Its type 0 record:
// the first on the skill record's kids the list holds (r.kids), as the composer finds the use's (journal_compose.hx
// tba_jcUses), so tba_jcHeldAt's match is with the composer's own; a type 0 action is never a timer, so it is on that list
// (pump.cpp jt_hand: a record kept out of the list is on no kids list), and the search stops there. (The dice review's N2:
// it read the store's every kid, tba_jnKidsOf, and found each, a timer's view made and held for the battle, tba_jnFind)
tba_dvDice = function(out, tx, sk) {
  var r = null; var j = tba_jnRecs.length - 1; var lo = tba_jnLo(0, 1000);      // (perf stage 6, step 5b's step 1: STORE PLACES AS THE READERS' MEASURE)
  if (sk != null) while (j >= 0 && tba_jnRecs[j].stamp >= lo && r == null) { var x = tba_jnRecs[j]; if (x.kind == "skill" && x.b == sk) r = x; j--; }      // (a skill record's b is its skill: BattleAI.handleSkill, "Oo", hooks.cpp)
  var a0 = null; var ks = r == null ? null : r.kids; var q = 0;
  if (ks != null) while (a0 == null && q < ks.length) { var y = tba_jnFind(ks[q]); if (y != null && y.kind == "action" && tba_jsType(y) == 0) a0 = y; q++; }
  var e = out.length > 0 ? out[out.length - 1] : null;
  if (a0 != null && e != null && tx != "" && tba_dvSpeech(e) && Std.string(e[3]) == tx && tba_dvTagE.indexOf(e) < 0) { var nw = tba_dvNewest(); tba_dvTagE.push(e); tba_dvTagM.push(tba_dvMeta(a0.stamp, nw > a0.stamp ? nw : a0.stamp, [], "dice", "today")); }
  0;
};
// a display event happened
tba_dvFire = function(name) { if (tba_dqOn) tba_dqFireN(tba_jnBN, tba_dvF(), tba_jrLog, name); 0; };
tba_dvSay = function(res, l) { if (l != null) for (e in l) res.push(e); 0; };
// one step of the queue, what drops into res: 0 the head while it is ready, 1 all at the hand-off, 2 the turn line, 3 the menu, 4 the battle's end, 5 a new battle
tba_dvStep = function(res, s) { tba_dvSay(res, tba_dqStepN(tba_jnBN, tba_dvF(), tba_jrLog, s)); };
// the display events waited for. tba_dvSelf: a wait that nothing will wake the next look for (tba_dvAsk): a downing's pose
// or a revive's rise (no hook marks its start), a timer only the game's list tells of. Every other wait's end asks for the look itself: a
// timer's end note, a number drawn, an anchor's line composed
tba_dvSelf = false;
tba_dvPoll = function() {
  var vs = tba_dqPollN(tba_jnBN, tba_dvF(), tba_jrLog); tba_dvSelf = false;
  if (vs != null) {
    tba_dvSelf = vs[0] == 1; var lst = null; var i = 1;
    while (i < vs.length) {
      var v = vs[i]; var p = v.charAt(0); var go = false; i++;
      if (p == "t" || p == "d") {      // (a death's is its fade's timer, the bleed-out's: the first after its record)
        var ts = Std.parseInt(v.substr(p == "t" ? 1 : 2)); if (p == "d") ts = tba_jtFade(tba_jnRecs, ts);
        var tr = tba_jnFind(ts); var w = tr == null ? -1 : tba_jtwGone(ts); if (lst == null && w != 0) lst = tba_timerList();
        go = tba_jtwGo(tr == null ? null : tr.a, w, lst, "the delivery's timer " + ts); if (!go && w != 0) tba_dvSelf = true;
      }
      else tba_dvSelf = true;      // (a kind with no rule here: asked plain, so it is looked at every look)
      if (go) tba_dvFire(v);
    }
  }
  0;
};
// (journal_strikes.hx tba_jsDisp, tba_jsShown) a strike output's render begun: its first number drawn, or none to wait for
tba_dvShown = function(o) { if (o != null && o.recs.length > 0) tba_dvFire("js" + o.recs[0]); 0; };
// ---- the look (battle.hx tba_syncBattle, at its end, after tba_holdPass): this look's records from hs0 are taken out of
// out; controls stay first, then what drops, the turn segment and what drops after it
tba_dvTurnMark = function(out, from) { tba_dvTurnE = []; var i = from; while (i < out.length) { var e = out[i]; if (tba_dvTagE.indexOf(e) < 0) tba_dvTurnE.push(e); i++; } 0; };
tba_dvHandIn = function(res, es) {
  var ms = []; for (e in es) { var i = tba_dvTagE.indexOf(e); ms.push(i >= 0 ? tba_dvTagM[i] : null); if (i >= 0) { tba_dvTagE.splice(i, 1); tba_dvTagM.splice(i, 1); } }
  // (THE HAND-IN, src\jcompose.h: the composer takes the life and pictures families' lines as its own, leaves out a line whose
  // facts it said, and flags any other, jc_old)
  if (es.length > 0 && tba_jcOn && tba_jnOn && tba_dvOn) {
    var h = tba_jcHandN(tba_jnRecs, tba_jnBN, es, ms, tba_dvNewest(), tba_asDrawn, tba_jsOn, tba_jnDev);
    if (h != null) { if (h[0] != null) for (rw in h[0]) tba_jnRows.push(rw); for (j in h[3]) { var je = j[0]; je[3] = j[1]; } es = h[1]; ms = h[2]; }
  }
  if (es.length > 0) tba_dvSay(res, tba_dqInN(tba_jnBN, tba_dvF(), tba_jrLog, es, ms, tba_dvNewest()));
  0;
};
// (journal_life.hx) the end lines of the life family, matched to the look's output by their text (as tba_jlTagEnd)
tba_dvLifeTag = function(es) {
  for (l in tba_dvLife) {
    var hit = null;
    for (e in es) if (hit == null && tba_dvSpeech(e) && tba_dvTagE.indexOf(e) < 0) { var tx = Std.string(e[3]); if (tx == l[0] || StringTools.startsWith(tx, l[0] + ", ")) hit = e; }
    if (hit != null) { tba_dvTagE.push(hit); tba_dvTagM.push(l[1]); }
  }
  tba_dvLife = [];
  0;
};
tba_dvMenu = function(b) { var ac = b == null ? null : Reflect.field(b, "actionChrome"); ac != null && ac.exists == true && ac.visible == true && ac.hasInputFocus == true; };      // (fix/banner-hide: a kill leaves visible set, review.hx tba_shown. hideActionChrome takes the focus first, L1353, so exists changes the answer only at the three kills with no takeFocus: initBattleScript L2257, handleChainedBattle L3904, handlePostBattle L3924)
tba_dvLook = function(out, hs0, b) {
  tba_dvLk = null;      // (fast fix: this look's queue step runs; a throw after this point is not handed to it again, tba_dvFail)
  if (out.length > hs0 || tba_dvTagE.length > 0 || b != tba_dvB || !tba_dvOn || !tba_dqOn || tba_dqSizeN() > 0) tba_dvLook1(out, hs0, b);      // (nothing said and nothing queued: no step)
  0;
};
tba_dvLook1 = function(out, hs0, b) {
  var es = out.splice(hs0, out.length - hs0);
  var ctl = []; var a = []; var bb = []; var tt = []; var cc = []; var act = false; var seg = 0; var tsp = false;
  for (e in es) {
    if (e != null && e[0] == "C" && e[1] == "dvact") act = true;
    else if (tba_dvTurnE.indexOf(e) >= 0) { tt.push(e); seg = 2; if (tba_dvSpeech(e)) tsp = true; }
    else if (!tba_dvSpeech(e)) ctl.push(e);
    else if (seg == 2) cc.push(e); else if (act) bb.push(e); else a.push(e);
  }
  tba_dvTurnE = [];
  var r1 = []; var r2 = [];
  if (!tba_dvOn || !tba_dqOn) { if (tba_dqOn) tba_dvStep(r1, 4); for (e2 in a) r1.push(e2); for (e3 in bb) r1.push(e3); for (e4 in cc) r2.push(e4); }
  else {
    tba_dvLifeTag(es);
    if (b != tba_dvB) { if (tba_dqSizeN() > 0) tba_dvStep(r1, 4); tba_dvB = b; tba_dvStep(r1, 5); }
    tba_dvHandIn(r1, a); tba_dvPoll(); tba_dvStep(r1, 0);
    if (act) tba_dvStep(r1, 1);
    if (bb.length > 0) { tba_dvHandIn(r1, bb); tba_dvPoll(); tba_dvStep(r1, 0); }
    if (tsp && tba_dqSizeN() > 0) tba_dvStep(r1, 2);
    if (cc.length > 0) { tba_dvHandIn(r2, cc); tba_dvPoll(); tba_dvStep(r2, 0); }
    if (tba_dqSizeN() > 0 && (b == null || b.postBattle == true)) tba_dvStep(r2, 4);
    if (tba_dqSizeN() > 0 && tba_dvMenu(b)) tba_dvStep(r2, 3);
    // (the look input "dv": the frame, then the steps, when anything was handed in, fired or dropped; then the queue's rows)
    var en = tba_dqEndN(tba_jnBN, tba_dvF(), tba_jrLog);
    if (en != null) { if (en[0] != null) tba_jrLookIn("dv", en[0]); var ri = 1; while (ri < en.length) { tba_jnRows.push(en[ri]); ri++; } }
  }
  for (x in ctl) out.push(x); for (x1 in r1) out.push(x1); for (x2 in tt) out.push(x2); for (x3 in r2) out.push(x3);
  tba_dvTagE = []; tba_dvTagM = [];
  0;
};
// ---- (fast fix, 2026-12-11) A THROW IN THE BATTLE LOOK. tba_sync runs the whole look in one try; a throw inside
// tba_syncBattle (the lone renewal's "Null Object Reference" was one) skipped this look's queue step. The lines pushed
// before the throw were then said at once, ahead of older lines still queued, and what was queued stayed held until a
// look got through. tba_dvLk marks a battle look whose queue step has not run: [the look's output list, where its battle
// records start, its battle], set at tba_syncBattle's start and cleared as tba_dvLook begins. After the try, sync.hx hands
// a mark still set to tba_dvFail, which runs the step the throw skipped on what the look had pushed: those lines are
// handed in, the polls run and what is due drops, in recorded order, as at any look's end. Nothing is lost or said twice:
// every line was handed in once, and a throw inside tba_dvLook itself (the mark cleared) is not run again. A record's
// lines still open (tba_dvAt's mark) take their record's key first, and the meta of a line being composed is let go.
// Then the rest of the look the throw skipped, for what is said now: sync.hx's text steps (full names, tokens and the
// rest, as at every look's end), and the mark of battle lines said, so the next turn line, menu line or game dialog
// queues behind them (sync.hx, the 12-03 rule) rather than cutting them off.
tba_dvLk = null;
tba_dvFail = function(out) {
  var lk = tba_dvLk; tba_dvLk = null; tba_dvCur = null;
  if (lk != null && lk[0] == out && lk[1] <= out.length && tba_dvOn) {
    if (tba_dvRecMark != null) tba_dvAtEnd(out);
    tba_dvLook(out, lk[1], lk[2]);
    if (tba_dqOn && tba_dqSizeN() > 0) out.push(["C", "resync", "2", ""]);
    tba_hpDedup(out); tba_detokenAll(out); tba_rowPicDedup(out); tba_fullNamesAll(out); tba_itemNamesAll(out);
    for (rd in out) if (rd != null && rd.length > 3 && rd[0] != "C" && rd[1] == "combat") { tba_readPending = true; if (tba_dvOn) tba_dvCombat = true; }
  }
  0;
};
// ==== end of DELIVERY ====

// ==== CAPTURE-VALUES (2026-12-12, capture-values; dev\REBUILD_capture-values_2026-12-12.md; the build round's record schema,
// reviews\2026-12-12\build\RECORD_SCHEMA.md). The owner, 11:11 AM: "We have to have complete hook coverage." The values and the
// timing that changed with no note: MP and HP outside a hit, the numbers put up with no record, turn progress, interrupts,
// sleep, the bleed-out count, charges, instability, and each unit's turn progress, stun and sleep meters around a skill use
// (hooks.cpp, capture-values' block: the rows, the copied values, the snapshots). Nothing here speaks: it fixes each record's
// unit, its values and their inputs (dev\REPLAY_INPUTS.md, "Capture-values' keys"), and the jn_rec row's words, for the composer.
// A value the frame changes again is lost at the frame's end, where the readers read the game, so each hook copies the value
// before the call (cv, as text: pump.cpp jn_hand). What it became is the next such note's "before" on the same object in the
// same hand-off (aw=n), or else the field read here, at the frame's end (aw=e). The same functions run in the offline test,
// dev\journal_test\values_test.py
tba_cvH = {bn: -1};
tba_cvFresh = function() { var h = {bn: tba_jnBN, unread: 0, mpOut: 0, hpOut: 0, nqDirect: 0, snap0: 0, snap1: 0, aN: 0, aE: 0, noUnit: 0}; h; };
tba_cvTab = function() { if (tba_cvH.bn != tba_jnBN) tba_cvH = tba_cvFresh(); tba_cvH; };
tba_cvAt = function(r, i) { r.cv != null && i < r.cv.length ? r.cv[i] : null; };
// a value as the rows write it: a whole number, or at most three places
tba_cvNum = function(v) {
  var s = null;
  if (v != null) { if (v > 1000000000 || v < -1000000000) s = Std.string(v); else { var w = Math.round(v * 1000) / 1000; s = w == Math.round(w) ? Std.string(Math.round(w)) : Std.string(w); } }
  s;
};
tba_cvIn = function(r, k, v) { if (v != null) tba_jrIn(r, k, tba_cvNum(v)); 0; };
// the unit a record is about
tba_cvUnit = function(r) {
  var k = r.kind; var u = null;
  if (k == "mp.adjust" || k == "hp.adjust" || k == "hp.sacrifice" || k == "sleep.start" || k == "bleed" || k == "attr.set" || k == "skill.learn" || k == "unit.snap") u = r.a;
  else if (k == "num.queue") u = r.b == null ? null : Reflect.field(r.b, "target");
  else if (k == "wake") u = tba_cvActorUnit(r.a);
  else if (k == "tp.add" || k == "tp.forward" || k == "interrupt" || k == "sleep.adjust" || k == "free.remove" || k == "charge.add" || k == "charge.remove" || k == "use.add") u = r.a == null ? null : Reflect.field(r.a, "character");
  u;
};
// a sprite's unit: its own field, else the battle's unit whose sprite it is
tba_cvActorUnit = function(a) {
  var u = a == null ? null : Reflect.field(a, "character");
  if (u == null && a != null) { var b = Reg.getBattleState(); var all = b == null ? null : b.allFighters(); if (all != null) for (c in all) if (u == null && c != null && Reflect.field(c, "_sprite") == a) u = c; }
  u;
};
// an object a call was given (a source, an interrupter): a skill by its id, a unit by its id, else its class
tba_cvWho = function(r, o) {
  if (o != null) {
    var cn = tba_cn(o);
    if (Reflect.field(o, "battleAI") != null) tba_jrIn(r, "by", tba_jrUid(o));
    else if (Reflect.field(o, "character") != null && StringTools.startsWith(cn, "timegame.")) tba_jrIn(r, "k", tba_jrSid(o, r));
    else tba_jrIn(r, "sc", cn);
  }
  0;
};
// the field a channel's "after" is read from at the frame's end (null: none)
tba_cvLive = function(g, o) {
  var v = null;
  if (o != null) {
    if (g == "mp") v = o.mp; else if (g == "hp") v = o.hp;
    else if (g == "tp") v = Reflect.field(o, "turnProgress"); else if (g == "sl") v = Reflect.field(o, "sleepCounter");
    else if (g == "ch") v = Reflect.field(o, "charge");      // (the Skill's +0x110: read, decomp\out_s9\s9_field_offsets.txt, charge and maxCharge +0x118)
    else if (g == "in") v = Reflect.field(o, "turnCounter");      // (the field at +0x110, the instability the counter shows: read, BattleState's by-name read, rva 1d8fbb0, "turnCounter" there; incrementTurnCounter hands it to InstabilityCounter.setValue)
  }
  v == null || tba_cn(v) == "String" ? null : v;
};
tba_cvGroup = function(k) {
  k == "mp.adjust" ? "mp" : (k == "hp.adjust" ? "hp" : (k == "tp.add" || k == "tp.forward" ? "tp" : (k == "sleep.adjust" ? "sl" : (k == "charge.add" || k == "charge.remove" ? "ch" : (k == "instab" ? "in" : "")))));
};
tba_cvBefore = function(r) { var k = r.kind; k == "instab" ? tba_cvAt(r, 0) : (k == "hp.adjust" ? tba_cvAt(r, 2) : (k == "charge.add" || k == "charge.remove" || k == "mp.adjust" || k == "tp.add" || k == "tp.forward" || k == "sleep.adjust" ? tba_cvAt(r, 1) : null)); };
// a value the caller may leave out, so that null there is the function's default and not a value unread (decomp pool pass 1339):
// adjustSleep's and the charges' amount, adjustHP's allowDeath (cv 1; null: true), addInterrupt's delay (cv 0; null: 0)
tba_cvOpt = function(k, i) { i == 0 ? (k == "sleep.adjust" || k == "charge.add" || k == "charge.remove" || k == "interrupt") : (i == 1 && k == "hp.adjust"); };
// the jn_rec row's words (r.name), from the values
tba_cvWords = function(r) {
  var k = r.kind; var n = function(i) { var v = tba_cvAt(r, i); v == null ? "?" : tba_cvNum(v); };
  var aft = r.cvA == null ? "?" : tba_cvNum(r.cvA); var t = k;
  if (k == "mp.adjust") t = "MP " + n(0) + " asked, " + n(1) + " to " + aft;
  else if (k == "hp.adjust") t = "HP " + n(0) + " asked, " + n(2) + " to " + aft + (tba_cvAt(r, 1) == 0 ? ", may not die" : "");
  else if (k == "hp.sacrifice") t = "HP " + n(0) + " given up, from " + n(1);
  else if (k == "num.queue") t = "number put up" + (r.b == null ? "" : ", " + Std.string(Reflect.field(r.b, "type")));
  else if (k == "tp.add") t = "turn progress " + n(0) + " added, " + n(1) + " to " + aft;
  else if (k == "tp.forward") t = "turn progress forward by " + n(0) + " of the rest, " + n(1) + " to " + aft;
  else if (k == "interrupt") t = (tba_cvAt(r, 1) == 1 ? "interrupt, already interrupted" : "interrupt") + (tba_cvAt(r, 0) == null ? "" : ", delay " + n(0));
  else if (k == "sleep.start") t = "falls asleep, meter " + n(0);
  else if (k == "sleep.adjust") t = "sleep meter " + (tba_cvAt(r, 0) == null ? "0 (unset)" : n(0)) + ", " + n(1) + " to " + aft;
  else if (k == "bleed") t = "bleed-out count " + n(0) + (tba_cvAt(r, 1) == 0 ? ", cannot bleed out" : "") + (tba_cvAt(r, 2) == 0 ? ", not downed" : "");
  else if (k == "charge.add" || k == "charge.remove") t = tba_jnNm(r.a) + ": charges " + n(1) + (k == "charge.add" ? " plus " : " minus ") + (tba_cvAt(r, 0) == null ? "the default" : n(0)) + ", most " + n(2) + (r.cvA == null ? "" : ", to " + aft);
  else if (k == "instab") t = "instability " + n(0) + " to " + aft;
  else if (k == "supplies") t = "supplies " + r.i0;
  else if (k == "use.add") t = tba_jnNm(r.a) + ": a use counted";
  else if (k == "unit.snap") {
    t = r.i0 == 0 ? "at the use's start:" : "at the use's finish:"; var nm = ["turn progress", "stun", "sleep"]; var i = 0; var ps = [];
    while (i < 3) { var b0 = tba_cvAt(r, i * 2); var b1 = tba_cvAt(r, i * 2 + 1); if (b0 != b1) ps.push(" " + nm[i] + " " + (b0 == null ? "?" : tba_cvNum(b0)) + " to " + (b1 == null ? "?" : tba_cvNum(b1))); i++; }
    t += ps.join(",");
  }
  t;
};
// the hand-off (tba_jnHanded's tail, before the families' captures): each record's unit and words, its "after", its inputs.
// (perf stage 6, step 2) Its records and the snapshot ties are an answer (CAPTURE IN THE DLL, below), read by tba_cvEach:
// each tie applied (tba_cvTie), the values left waiting for their "after" (tba_cvPend, tba_cvAfters), each record taken
// (tba_cvRec)
tba_cvFrame = function(kept) {
  var x = tba_cpNat ? tba_cpValAsk(kept) : null;
  if (x == null) x = tba_cvAns0(kept);
  if (x.length > 0) { var c = {h: tba_cvTab(), pend: []}; tba_cvEach(kept, x, c, tba_cvTie, tba_cvPend, tba_cvAfters, tba_cvRec); }
  0;
};
// the values answer x read in order (src\jcapture.h gives its shape), each part handed on with c: ti(c, r, sp, rt) for each
// snapshot tie (snapshot r under note sp, found by its stamp, its root rt; a note not found is passed over), then pd(c, r)
// for each capture-values record, then md(c), then rc(c, r) for each again. An empty answer calls none of them
tba_cvEach = function(kept, x, c, ti, pd, md, rc) {
  if (x.length > 0) {
    var e = 1 + x[0] * 3; var i = 1;
    while (i < e) { var sp = tba_jnFind(x[i + 1]); if (sp != null) ti(c, kept[x[i]], sp, x[i + 2]); i = i + 3; }
    i = e; while (i < x.length) { pd(c, kept[x[i]]); i++; }
    md(c);
    i = e; while (i < x.length) { rc(c, kept[x[i]]); i++; }
  }
  0;
};
// a value change: the one before it on the same channel and object gets its "after" from it (aw=n); it waits for the next
tba_cvPend = function(c, r) {
  var pend = c.pend; var g = tba_cvGroup(r.kind); var o = r.a;      // (the unit, its BattleAI, the skill or the battle the call was made on)
  if (g != "") {
    var i = 0; while (i < pend.length) { var p = pend[i]; if (p[0] == g && p[1] == o) { p[2].cvA = tba_cvBefore(r); p[2].cvW = "n"; pend.splice(i, 1); } else i++; }
    pend.push([g, o, r]);
  }
  0;
};
// the last on each channel: its "after" read at the frame's end (aw=e)
tba_cvAfters = function(c) { for (p in c.pend) tba_cvAfter(p); 0; };
tba_cvAfter = function(p) { var lv = tba_cvLive(p[0], p[1]); if (lv != null) { p[2].cvA = lv; p[2].cvW = "e"; } 0; };
// a snapshot r tied under note sp, its root rt (c unused) (== perf ==: a list of its own first, ONE EMPTY LIST)
tba_cvTie = function(c, r, sp, rt) { r.parent = sp.stamp; r.root = rt; if (sp.kids.length == 0) sp.kids = []; sp.kids.push(r.stamp); if (tba_jtOn) tba_jtTie(r, true); 0; };
// one record's unit, words, counts and inputs
tba_cvRec = function(c, r) {
  var h = c.h; var k = r.kind; var u = tba_cvUnit(r); r.unit = u; r.who = u == null ? (k == "instab" ? "the battle" : "") : tba_name(u); r.name = tba_cvWords(r);
  var un = false; var ci = 0; for (v in r.cv) { if (v == null && !tba_cvOpt(k, ci)) un = true; ci++; } if (un) h.unread++;
  if (u != null) tba_jrIn(r, "u", tba_jrUid(u)); else if (k != "instab" && k != "supplies") h.noUnit++;
  var f0 = r.frames.length > 0 ? tba_jnFn(r.frames[0]) : "";
  if (k != "unit.snap" && k != "sleep.start") { if (r.frames.length > 0) tba_jrIn(r, "f0", tba_jrFid(r.frames[0])); if (r.frames.length > 1) tba_jrIn(r, "f1", tba_jrFid(r.frames[1])); }
  if (k == "mp.adjust") {
    tba_cvIn(r, "ask", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1));
    if (r.b != null) tba_jrIn(r, "k", tba_jrSid(r.b, r)); if (f0 != "timegame.Character.hurt") h.mpOut++;
  } else if (k == "hp.adjust") {      // (pass 1339: no source object; cv 1 is allowDeath, 1 or 0, null when the caller left it out: true)
    tba_cvIn(r, "ask", tba_cvAt(r, 0)); tba_cvIn(r, "ad", tba_cvAt(r, 1)); tba_cvIn(r, "b", tba_cvAt(r, 2));
    if (f0 != "timegame.Character.hurt" && f0 != "timegame.Character.sacrificeHP") h.hpOut++;
  } else if (k == "hp.sacrifice") { tba_cvIn(r, "ask", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1)); }
  else if (k == "num.queue") {
    var d = r.b;
    if (d != null) {
      tba_jrIn(r, "d", tba_jrDid(d, r)); tba_jrIn(r, "ty", Std.string(Reflect.field(d, "type")));
      var dv = Reflect.field(d, "damage"); if (dv != null && tba_cn(dv) != "String") tba_cvIn(r, "dmg", dv);
      if (Reflect.field(d, "didCrit") == true) tba_jrIn(r, "cr", 1);
      if (Reflect.field(d, "skipGrouping") == true) tba_jrIn(r, "sg", 1);
    }
    if (f0 != "timegame.Character.addDamage") h.nqDirect++;
  } else if (k == "tp.add") { tba_cvIn(r, "amt", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1)); tba_jrIn(r, "cap", r.i0); }
  else if (k == "tp.forward") { tba_cvIn(r, "fac", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1)); }
  else if (k == "interrupt") { tba_cvIn(r, "dl", tba_cvAt(r, 0)); tba_cvIn(r, "was", tba_cvAt(r, 1)); tba_cvWho(r, r.b); }      // (pass 1339: cv 0 the picture's delay, null when left out: 0)
  else if (k == "sleep.start") tba_cvIn(r, "sl", tba_cvAt(r, 0));
  else if (k == "sleep.adjust") { tba_cvIn(r, "amt", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1)); }
  else if (k == "bleed") { tba_cvIn(r, "n", tba_cvAt(r, 0)); tba_cvIn(r, "can", tba_cvAt(r, 1)); tba_cvIn(r, "dn", tba_cvAt(r, 2)); }      // (dn: isDowned, 1 or 0; handleBleedOut runs for units not downed too, seen live)
  else if (k == "charge.add" || k == "charge.remove") { if (r.a != null) tba_jrIn(r, "k", tba_jrSid(r.a, r)); tba_cvIn(r, "amt", tba_cvAt(r, 0)); tba_cvIn(r, "b", tba_cvAt(r, 1)); tba_cvIn(r, "mx", tba_cvAt(r, 2)); }
  else if (k == "instab") tba_cvIn(r, "b", tba_cvAt(r, 0));
  else if (k == "supplies") tba_jrIn(r, "amt", r.i0);
  else if (k == "use.add") { if (r.a != null) tba_jrIn(r, "k", tba_jrSid(r.a, r)); }
  else if (k == "unit.snap") {
    tba_jrIn(r, "at", r.i0); if (r.i0 == 0) h.snap0++; else h.snap1++;
    var ks = ["tp0", "tp1", "st0", "st1", "sl0", "sl1"]; var i = 0; while (i < 6) { tba_cvIn(r, ks[i], tba_cvAt(r, i)); i++; }
  }
  if (r.cvA != null) { tba_cvIn(r, "a", r.cvA); tba_jrIn(r, "aw", r.cvW); if (r.cvW == "n") h.aN++; else h.aE++; }
  0;
};
// == perf stage 6, step 2 == (2026-12-21; dev\PLAN_stage6.md section 13) CAPTURE IN THE DLL. Which of the frame's records
// each of capture's two hand-offs works on (tba_cvFrame above; journal_capwords.hx tba_jrwFrame), the tree writes they
// decide (capture-values' snapshot ties; capture-words' root moves after a pairing) and their walks through the store are
// an answer, a list: the dll's, made from the record store (src\jcapture.cpp), or, when it gives none, the readers' own
// passes' (tba_cvAns0 below; journal_capwords.hx tba_jrwAns0), made from the records and the store's finds. Both use the
// tables below, which the dll is handed each time these readers load. One function reads each answer and hands its parts
// on (tba_cvEach above; journal_capwords.hx tba_jrwEach), so either way is applied by the same code, which reads the game as
// before. tba_cpNat (pump.cpp sets it with the entries, on by default; TBA_NATIVE set and not naming capture turns it off)
// asks the dll first (tba_cpValAsk, tba_cpWordsAsk); a null answer (the store does not hold the records list, a record or takes it cannot
// read, a fault, which counts toward the journal's pause) runs the readers' own passes; an empty one, nothing to do. The
// dev build's check of one against the other is a dev file's (journal_cpcheck.hx), which keeps the readers' answer
tba_cpNat = false; tba_cpValN = null; tba_cpWordsN = null;
// The kinds and the one function capture's passes name, here and in journal_capwords.hx tba_jrwAns0, and so in the dll,
// which is handed them in tba_cpTables' order (src\jcapture.h T_*) and names none. Capture-values: its records (tba_cvKinds,
// above) and the snapshot tied by its note's stamp. Capture-words' loop 1: the takes (tba_jrwPopKinds, above), a push, a
// delayed push. Its loop 2: a word, a picture, an effect's add, a number, a unit added; then an add's kids that may be the
// effect it replaced or ended, the frame's records that can change an add's count, the skill a form change walks up to,
// and a form change, by its first frame's function
tba_cpSnap = ["unit.snap"];
tba_cpPush = ["buff"]; tba_cpLate = ["buff.late"];
tba_cpWord = ["word", "word.fall"]; tba_cpPic = ["pic", "pic.atlas", "pic.sprite", "pic.attack", "pic.gadget"]; tba_cpAdd = ["fx.add", "stack.add"]; tba_cpNum = ["action", "drawn"]; tba_cpMember = ["member.add"];
tba_cpRemove = ["fx.remove"]; tba_cpCount = ["fx.clear", "fx.add", "stack.add", "fx.remove", "stack.remove"]; tba_cpSkill = ["skill"];
tba_cpFormFn = ["timegame.Character.changeBattleForm"];
tba_cpTables = [tba_cvKinds, tba_jrwPopKinds, tba_cpSnap, tba_cpPush, tba_cpLate, tba_cpWord, tba_cpPic, tba_cpAdd, tba_cpNum, tba_cpMember, tba_cpRemove, tba_cpCount, tba_cpSkill, tba_cpFormFn];
tba_cpNone = [];      // (the readers' passes' one empty answer: nothing to do; never added to)
// the dll's answer for a hand-off's records, or null: capture-values' (tba_cpValAsk), capture-words' (tba_cpWordsAsk; tk null
// the first, else the takes whose root the pairing moved, stamp and new root). Each hand-off asks while tba_cpNat is on, and
// runs the readers' own pass when the answer is null. Both asks are here, beside the switch and the tables, so the dev
// build's check wraps them under this file's one mark (tba_cvW). (tba_pfOn does not hold them back: a port copies the
// tba_pfOn-true path only, dev\PLAN_stage6.md section 7)
tba_cpValAsk = function(kept) { tba_cpValN != null && tba_jtOn ? tba_cpValN(kept, tba_jnRecs) : null; };
tba_cpWordsAsk = function(kept, tk) { tba_cpWordsN != null && tba_jtOn ? tba_cpWordsN(kept, tba_jnRecs, tk) : null; };
// capture-values' pass, the readers' own (the way back): its records, and the snapshot ties: a snapshot with no parent and
// a note's stamp in i1, under that note, its root the note's root as it stands once the ties before it are made (a note
// tied earlier in this answer gives the root it was tied with)
tba_cvAns0 = function(kept) {
  var cvs = null; var ties = null; var nt = 0; var q = 0;
  for (r in kept) {
    if (tba_cvKinds.indexOf(r.kind) >= 0) {
      if (cvs == null) { cvs = []; ties = []; }
      cvs.push(q);
      if (tba_cpSnap.indexOf(r.kind) >= 0 && r.parent == 0 && r.i1 != 0) {
        var sp = tba_jnFind(r.i1);
        if (sp != null) {
          var rt = sp.root; var j = 0; while (j < ties.length) { if (kept[ties[j]].stamp == sp.stamp) rt = ties[j + 2]; j = j + 3; }
          ties.push(q); ties.push(sp.stamp); ties.push(rt); nt++;
        }
      }
    }
    q++;
  }
  var o = tba_cpNone;
  if (cvs != null) { o = [nt]; for (v in ties) o.push(v); for (v2 in cvs) o.push(v2); }
  o;
};
// its part of jn_health: the records not seen before this round are counted by kind with the rest; here, what they tell
tba_cvPart = function() {
  var h = tba_cvTab(); var m = tba_jnMeta.split(" cv:"); var m0 = tba_jnMeta0.split(" cv:");
  var nat = function(i) { var a = m.length > 1 ? m[1].split(",") : []; var a0 = m0.length > 1 ? m0[1].split(",") : []; var v = a.length > i ? Std.parseInt(a[i]) : 0; var v0 = a0.length > i ? Std.parseInt(a0[i]) : 0; (v == null ? 0 : v) - (v0 == null ? 0 : v0); };
  var any = m.length > 1 || h.mpOut + h.hpOut + h.nqDirect + h.snap0 + h.snap1 + h.aN + h.aE + h.unread + h.noUnit > 0;      // (nothing when its hooks are not in this build: no " cv:" word, nothing counted)
  !any ? "" : "; capture-values: MP changes outside a hit " + h.mpOut + ", HP changes outside a hit " + h.hpOut + ", numbers put up with no hit record " + h.nqDirect
    + "; unit snapshots at a use's start " + h.snap0 + ", at its finish " + h.snap1 + "; afters from the next note " + h.aN + ", from the frame's end " + h.aE
    + "; records with a value unread " + h.unread + ", with no unit " + h.noUnit
    + "; native: snapshot notes " + nat(0) + ", no battle " + nat(1) + ", faults " + nat(2) + ", values unread " + nat(3) + ", finishes with no start " + nat(4);
};
// ==== end of CAPTURE-VALUES ====

"tba ok"
