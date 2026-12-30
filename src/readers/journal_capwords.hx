// readers/journal_capwords.hx - THE CAPTURE-WORDS FAMILY: the dev build and the ride build (manifest.txt "ride:"; never a
// release). (2026-12-12 build round; dev\REBUILD_capture-words_2026-12-12.md; the record kinds and inputs are published in
// reviews\2026-12-12\build\RECORD_SCHEMA.md.) Nothing here speaks and nothing here composes a line: it brings records and
// their inputs in, at the hand-off (journal.hx tba_jnNotes calls tba_jrwFrame after the pictures family and before the
// cards and the jn_rec rows), so a composer reads the records and never the game.
//
// POPUP WORDS WITH THEIR CAUSE (CAPTURE_SINKS P10; read, the CharacterActor and hitfx decompiles). CharacterActor.addBuff
// (CharacterActor.hx L1538) queues a stat word: its guard (L1540) drops it for an actor with no unit, a unit not up or a
// hidden one; with no delay (the entry's delay null or 0) it pushes the entry onto the actor's buffAnims at once (L1549);
// with a delay it starts a timer whose closure (L1545) pushes it later, with no guard. CharacterActor.update takes one entry
// a quarter second (L1616 to L1620) and hands it to AttributeBuff.proc, OtherBuff.proc (a rising word), AttributeDebuff.proc
// or OtherDebuff.proc (a falling word): the attribute routines when the entry has an attribute, the other two when it has
// an attributeString. The game draws the word in that routine or under a timer it starts. So:
// - a push is a "buff" record with no delay, or a "buff.late" record (the closure's note: its timer link leads to the timer
//   started under the "buff" record that made the entry);
// - a take is a "pop.buff", "pop.obuff", "pop.debuff" or "pop.odebuff" record, made under CharacterActor.update, which no
//   hook notes: the take has no parent of its own;
// - each actor's queue is kept here, first in first out, and each take is paired with the entry at its head. The take's
//   parent is set to the push (the "buff" record, or the "buff.late" one), its root to the push's root, and the root of
//   every record of the frame under the take follows: the word under the take then has the addBuff's cause as its root,
//   exactly as the timer link gives deferred work its cause (journal.hx THE TREE). A word drawn later under the routine's
//   timer is linked to that timer, whose root is already the push's.
// - The queue is checked against the game's at each hand-off that touched it: the actor's buffAnims, entry by entry
//   (identity). An entry the game has and the model lacks is taken in, with no push known; an entry the model has and the
//   game lacks was dropped by the guard (a push of this frame: its record gets dr=1) or taken unseen; either way it leaves
//   the model, counted. A take whose head is of the other direction or the other routine (a model out of step) is left
//   unpaired (nq=1), never paired with the wrong entry; the check puts the model right.
//
// PICTURES WITH THEIR CAUSE (CAPTURE_SINKS P11; read, BuffArrows.hx RisingIcon). RisingIcon.proc (an image file) and
// procFromAtlas (a picture's name) each call procSprite (L89, L98), which starts the timer that shows the sprite (L103,
// L104); a skill drawing its own picture calls procSprite alone. Poisoned, Stunned (inside Damage.createBattleDamage,
// L664: the stun's start, so under the "drawn" record) and Interrupted (inside BattleAI.addInterrupt) are among them.
// The picture's name is read from the sprite procSprite was given (floating.hx tba_picOfSprite through journal.hx's
// tba_jrSpriteStem, as the old readers read it):
// a "pic" or "pic.atlas" record takes it from its "pic.sprite" child (the same picture, so the child carries no input of
// its own); a "pic.sprite" record with no such parent carries its own.
//
// EFFECT DURATIONS AND CAPS (rulings 3 and 4: every apply is said; one onto an effect already at its cap says "maxed" with
// the cap's number). BattleEffects.add (BattleEffects.hx L104; read): an effect that does not stack replaces the one of its
// id (L144, removeId: that removal is an fx.remove under the add) and its durationTurns is the cap of a duration; an effect
// that stacks with maxStacks ends the oldest of its name when the count is at the cap (L149 to L159, an fx.remove under the
// add) and the cap is maxStacks. A resisted add returns before either (L120 to L140) and carries none of these inputs.
// The duration is read at the hand-off: an add made during a turn is not counted down at that turn's end
// (decrementTurnDuration, L743, only for effects whose turn start was processed), and the classes that set durationTurns
// themselves after their add (MeltArmor L57 and others) have set it by then. The count before an add is the count at the
// frame's end, less what the frame's later records of that name on that list changed; after a clear of the list, unknown.
// BattleEffects.addIcon (L66) does the same for pictures (its replacements folded into the add: i0, hooks.cpp TRAIT STACKS
// FOLDED; i1 more adds in a row).
//
// NUMBERS (COMPOSITION_PLAN Part 7 item 5): each number's value, crit, redirect flag and delay are written into its
// record's inputs at the hand-off (the battle record of a hit, type 1, and the "drawn" record), so no line reads a Damage
// live.
//
// FORM CHANGES AND BONUS ACTIONS (CAPTURE_SINKS P15, gap 4; the shadow only). Character.changeBattleForm (Character.hx L521;
// read) makes a new unit object and adds it to the party in the old one's place (L533, Party.addMember: a "member.add"
// record whose first frame is changeBattleForm); Genius Transform's closure then ends the turn on the new object
// (GeniusTransform.hx L52). The member.add's old unit is the unit of the skill above it (its parent chain, through the
// transform's timers, reaches the skill record: the 12-11 session, record 28628 under skill 28568). The two are paired:
// the new unit's card says "was", and the shadow's turn end of the one is matched with the turn end record of the other.
// A unit's skill with isBonusAction true (Disarm) does not end its turn: the shadow's turn end after it is no disagreement.

// ---- the game's objects, read at the hand-off (stand-ins in the offline test)
tba_jrwF = function(o, k) { o == null ? null : Reflect.field(o, k); };
tba_jrwUnitOf = function(actor) { actor == null ? null : Reflect.field(actor, "character"); };      // a CharacterActor's unit
tba_jrwQueueOf = function(actor) { actor == null ? null : Reflect.field(actor, "buffAnims"); };      // its queue of popup entries (+0x3c0), or null
tba_jrwText = function(w) { var t = w == null ? null : Reflect.getProperty(w, "text"); t == null ? "" : StringTools.trim(Std.string(t)); };
// (a picture's stem and an effect's name, as the old readers give them, are read through journal.hx's tba_jrSpriteStem and
// tba_jrCallName: until part 0 of the shared game reads, 2026-12-21, they were tba_jrwPicOf and tba_jrwNameOf here)
// a delay in seconds, at most three places, or null when none is left (0, or below: the game draws it at once). Seen live,
// 2026-12-12: a number's delay read at the frame's end can be below 0 ("-0.0170000000000004") or long ("0.7")
tba_jrwSecs = function(d) { var r = null; if (d != null) { var ms = Std.int(d * 1000 + 0.5); if (d > 0 && ms > 0) r = ms / 1000; } r; };

// ---- the battle's state and counts
// (tba_jrwPopKinds, the takes' kinds, is journal.hx's from perf stage 6's step 2: capture's tables there name it)
tba_jrwStatCauses = ["timegame.hitfx.AttributeBuff.proc", "timegame.hitfx.OtherBuff.proc", "timegame.hitfx.AttributeDebuff.proc", "timegame.hitfx.OtherDebuff.proc"];
tba_jrwFreshS = function() { var s = {bn: tba_jnBN, qa: [], qq: [], pairs: []}; s; };
tba_jrwS = tba_jrwFreshS();
tba_jrwTab = function() { if (tba_jrwS.bn != tba_jnBN) tba_jrwS = tba_jrwFreshS(); tba_jrwS; };
tba_jrwFreshN = function() { var n = {buff: 0, late: 0, lateLost: 0, dropped: 0, pop: 0, paired: 0, none: 0, other: 0, unknown: 0, gone: 0, words: 0, wordsPop: 0, wordsBuff: 0, pic: 0, capT: 0, capS: 0, capNone: 0, nums: 0, forms: 0, formsLost: 0}; n; };
tba_jrwN = tba_jrwFreshN();
// an actor's queue in the model: [entry, push record] pairs, oldest first
tba_jrwQ = function(s, actor) { var i = s.qa.indexOf(actor); if (i < 0) { s.qa.push(actor); s.qq.push([]); i = s.qa.length - 1; } s.qq[i]; };
tba_jrwSetQ = function(s, actor, q) { var i = s.qa.indexOf(actor); if (i >= 0) s.qq[i] = q; 0; };

// ---- the hand-off. (perf stage 6, step 2; dev\PLAN_stage6.md section 13) Its records and their walks through the store
// are an answer (journal.hx CAPTURE IN THE DLL: the dll's, tba_cpWordsAsk, or else this file's own passes', tba_jrwAns0 below), read by
// tba_jrwEach: loop 1's pushes and takes, the model checked against the game's queues, then, when the frame holds no take,
// loop 2's words, pictures, adds, numbers and form changes. With a take, the pairing is made here (tba_jrwTake), and the
// answer is asked again with the takes whose root it moved: those records' root moves, then loop 2's, whose walks go
// through the takes' new parents. The queue model, the pairing and every read of the game stay here
tba_jrwFrame = function(kept) {
  var x = tba_cpNat ? tba_cpWordsAsk(kept, null) : null;
  if (x == null) x = tba_jrwAns0(kept, null);
  if (x.length > 0) {
    var c = {s: tba_jrwTab(), touched: [], pushed: [], tk: []};
    if (!tba_jrwEach(kept, x, null, c, tba_jrwBuff, tba_jrwLate, tba_jrwTake, tba_jrwChecks, tba_jrwMove, tba_jrwWord, tba_jrwPic, tba_jrwCap, tba_jrwNum, tba_jrwForm)) {
      var y = tba_cpNat ? tba_cpWordsAsk(kept, c.tk) : null;
      if (y == null) y = tba_jrwAns0(kept, c.tk);
      if (tba_jtOut == true) tba_jtMoveOut(tba_jnRecs, c.tk);      // == perf stage 6 == (step 5b's step 5: the same moves for the hand-off's records kept out of the list, which the answer covers not: the dll's, pump.cpp jt_move_out_m)
      tba_jrwEach(kept, y, c.tk, c, tba_jrwBuff, tba_jrwLate, tba_jrwTake, tba_jrwChecks, tba_jrwMove, tba_jrwWord, tba_jrwPic, tba_jrwCap, tba_jrwNum, tba_jrwForm);
    }
  }
  0;
};
// the words answer x read in order (src\jcapture.h gives its shape), each part decoded and handed on with c. The first
// answer (tk null): loop 1's records, each to pu(c, r) a push, la(c, r, b) a delayed push (b: the stamp of its timer's
// parent, 0 none) or ta(c, r) a take; then md(c); then loop 2's items, unless the frame holds a take: then it answers false,
// and loop 2's items come in the answer after the pairing. That one (tk: the takes whose root moved): mv(c, r, root) for
// each root move, then loop 2's items. Loop 2's items, in kept order: wd(c, r, take, bf) a word (its take's stamp, 0 none;
// bf true when a push was found), pc(c, r) a picture, ad(c, r, kids, xs) an add (its fx.remove kids' stamps; the frame's
// records from it on that can change its count), nm(c, r) a number, fm(c, r, sk) a unit added (sk null: not a form change;
// else the skill records' stamps from its parent up, nearest first). Each item's length is worked out here alone. An
// empty answer calls none of them and answers true
tba_jrwEach = function(kept, x, tk, c, pu, la, ta, md, mv, wd, pc, ad, nm, fm) {
  var more = true;
  if (x.length > 0) {
    var i = 1;
    if (tk == null) {
      var n = x[0]; more = x[1] == 1; i = 2;
      while (n > 0) {
        var a = x[i]; var r = kept[x[i + 1]];
        if (a == 0) { pu(c, r); i = i + 2; } else if (a == 1) { la(c, r, x[i + 2]); i = i + 3; } else { ta(c, r); i = i + 2; }
        n--;
      }
      md(c);
    } else {
      var e = 1 + x[0] * 2;
      while (i < e) { mv(c, kept[x[i]], x[i + 1]); i = i + 2; }
    }
    if (more) while (i < x.length) {
      var a2 = x[i]; var r2 = kept[x[i + 1]];
      if (a2 == 0) { wd(c, r2, x[i + 2], x[i + 3] == 1); i = i + 4; }
      else if (a2 == 1) { pc(c, r2); i = i + 2; }
      else if (a2 == 2) {
        var m = x[i + 2]; var q0 = i + 4 + m; var q = x[q0 - 1]; var xs = []; var j = 0;
        while (j < q) { xs.push(kept[x[q0 + j]]); j++; }
        ad(c, r2, m > 0 ? x.slice(i + 3, i + 3 + m) : tba_cpNone, xs); i = q0 + q;
      }
      else if (a2 == 3) { nm(c, r2); i = i + 2; }
      else { var m2 = x[i + 2]; fm(c, r2, m2 < 0 ? null : x.slice(i + 3, i + 3 + m2)); i = i + 3 + (m2 < 0 ? 0 : m2); }
    }
  }
  more;
};
// capture-words' passes, the readers' own (the way back): the answer as the dll makes it, from the records and the store's
// finds, with journal.hx's tables (tba_cpTables). First (tk null): loop 1's records (a push; a delayed push, with the record
// its timer link's timer has as parent; a take), and loop 2's when the frame holds no take. After the pairing (tk: the takes
// whose root moved, stamp and new root): each record of the frame after such a take, not itself of loop 1, whose root is
// that take's stamp, with the new root; then loop 2's
tba_jrwAns0 = function(kept, tk) {
  var o = []; var q = 0;
  if (tk == null) {
    var n1 = 0; var take = false; o.push(0); o.push(1);
    for (r in kept) {
      var k = r.kind;
      if (tba_cpPush.indexOf(k) >= 0) { o.push(0); o.push(q); n1++; }
      else if (tba_cpLate.indexOf(k) >= 0) { var tm = r.tlink != 0 ? tba_jnFind(r.tlink) : null; var br = tm != null && tm.parent != 0 ? tba_jnFind(tm.parent) : null; o.push(1); o.push(q); o.push(br == null ? 0 : br.stamp); n1++; }
      else if (tba_jrwPopKinds.indexOf(k) >= 0) { o.push(2); o.push(q); n1++; take = true; }
      q++;
    }
    o[0] = n1; if (take) o[1] = 0; else tba_jrwRest0(kept, o);
    if (o.length == 2) o = tba_cpNone;
  } else {
    var mo = []; var mn = []; var nm = 0; o.push(0);
    for (r2 in kept) {
      var k2 = r2.kind;
      if (tba_cpPush.indexOf(k2) < 0 && tba_cpLate.indexOf(k2) < 0) {
        if (tba_jrwPopKinds.indexOf(k2) >= 0) { var t = 0; while (t < tk.length) { if (tk[t] == r2.stamp) { mo.push(tk[t]); mn.push(tk[t + 1]); } t = t + 2; } }
        else if (mo.length > 0) { var j = mo.indexOf(r2.root); if (j >= 0) { o.push(q); o.push(mn[j]); nm++; } }      // (the first, as the pairing's own loop found it)
      }
      q++;
    }
    o[0] = nm; tba_jrwRest0(kept, o);
    if (o.length == 1) o = tba_cpNone;
  }
  o;
};
// loop 2's records and their walks, added to o: a word (up to 8 records from its parent, until a push: the first take on
// the way), a picture, an add (its kids that may be the effect it replaced or ended, in the order they were added; the
// frame's records from it on that can change its count), a number, a unit added (a form change by its first frame's
// function: the skill records within 64 from its parent, in order)
tba_jrwRest0 = function(kept, o) {
  var q = 0;
  for (r in kept) {
    var k = r.kind;
    if (tba_cpWord.indexOf(k) >= 0) {
      var y = r.parent != 0 ? tba_jnFind(r.parent) : null; var n = 0; var pop = null; var bf = null;
      while (y != null && n < 8 && bf == null) { if (pop == null && tba_jrwPopKinds.indexOf(y.kind) >= 0) pop = y; if (tba_cpPush.indexOf(y.kind) >= 0) bf = y; y = y.parent != 0 ? tba_jnFind(y.parent) : null; n++; }
      o.push(0); o.push(q); o.push(pop == null ? 0 : pop.stamp); o.push(bf == null ? 0 : 1);
    }
    else if (tba_cpPic.indexOf(k) >= 0) { o.push(1); o.push(q); }
    else if (tba_cpAdd.indexOf(k) >= 0) {
      o.push(2); o.push(q);
      var ks = []; for (s in r.kids) { var y2 = tba_jnFind(s); if (y2 != null && tba_cpRemove.indexOf(y2.kind) >= 0) ks.push(y2.stamp); }
      o.push(ks.length); for (v in ks) o.push(v);
      var cs = []; var j = 0;
      for (w in kept) { if (w.stamp >= r.stamp && tba_cpCount.indexOf(w.kind) >= 0) cs.push(j); j++; }
      o.push(cs.length); for (v2 in cs) o.push(v2);
    }
    else if (tba_cpNum.indexOf(k) >= 0) { o.push(3); o.push(q); }
    else if (tba_cpMember.indexOf(k) >= 0) {
      o.push(4); o.push(q);
      if (r.frames.length > 0 && tba_cpFormFn.indexOf(tba_jnFn(r.frames[0])) >= 0) {
        var sk = []; var y3 = r.parent != 0 ? tba_jnFind(r.parent) : null; var n3 = 0;
        while (y3 != null && n3 < 64) { if (tba_cpSkill.indexOf(y3.kind) >= 0) sk.push(y3.stamp); y3 = y3.parent != 0 ? tba_jnFind(y3.parent) : null; n3++; }
        o.push(sk.length); for (v3 in sk) o.push(v3);
      } else o.push(-1);
    }
    q++;
  }
  0;
};

// a popup queued: its unit, its entry's fields as inputs, and (no delay) its push
tba_jrwBuff = function(c, r) {
  var e = r.b; tba_jrwN.buff++;
  r.unit = tba_jrwUnitOf(r.a); r.who = r.unit == null ? "" : tba_name(r.unit);
  var ib = tba_jrwF(e, "isBuff") == true; var at = tba_jrwF(e, "attribute"); var as = tba_jrwF(e, "attributeString"); var sf = tba_jrwF(e, "suffix"); var dl = tba_jrwF(e, "delay");
  r.name = (ib ? "up " : "down ") + (at != null ? Std.string(at) : (as != null ? Std.string(as) : "") + (sf != null ? Std.string(sf) : ""));
  if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit));
  tba_jrIn(r, "ib", ib ? 1 : 0);
  if (at != null) tba_jrIn(r, "at", at);
  else { if (as != null) tba_jrIn(r, "as", as); if (sf != null && Std.string(sf) != "") tba_jrIn(r, "sf", sf); }
  var late = dl != null && dl != 0;
  if (late) tba_jrIn(r, "dl", tba_jrwSecs(dl));
  else if (r.a == null || r.unit == null) { tba_jrIn(r, "dr", 1); tba_jrwN.dropped++; }      // (the guard's first test, L1540: no unit, no push)
  else { tba_jrwQ(c.s, r.a).push([e, r]); c.pushed.push(r); if (c.touched.indexOf(r.a) < 0) c.touched.push(r.a); }
  0;
};
// a delayed popup pushed by its timer's closure: the "buff" record that started the timer. b: the stamp of the record its
// timer link's timer has as parent (0 none), as the answer gives it
tba_jrwLate = function(c, r, b) {
  var br = b != 0 ? tba_jnFind(b) : null;
  tba_jrwN.late++;
  if (br != null && br.kind == "buff" && br.a != null) {
    r.unit = br.unit; r.who = br.who; r.name = br.name; r.qb = br;
    tba_jrwQ(c.s, br.a).push([br.b, r]); if (c.touched.indexOf(br.a) < 0) c.touched.push(br.a);
  } else tba_jrwN.lateLost++;      // (its timer not found: started in another battle, or before the journal ran; the check takes its entry in as unknown)
  0;
};
// whether queued entry e is the kind the take's routine draws (AttributeBuff: a rising word with an attribute; OtherBuff:
// rising, an attributeString; AttributeDebuff and OtherDebuff: falling)
tba_jrwFits = function(k, e) {
  var ib = tba_jrwF(e, "isBuff") == true; var hasAt = tba_jrwF(e, "attribute") != null;
  (k == "pop.buff" && ib && hasAt) || (k == "pop.obuff" && ib && !hasAt) || (k == "pop.debuff" && !ib && hasAt) || (k == "pop.odebuff" && !ib && !hasAt);
};
// a popup taken: paired with the head of its actor's queue. A take paired whose root moved (its own stamp, the push's root
// now) is kept in c.tk (stamp, new root): the frame's records under it move with it, from the answer after the pairing
tba_jrwTake = function(c, r) {
  var was = r.root; tba_jrwN.pop++;
  r.unit = tba_jrwUnitOf(r.a); r.who = r.unit == null ? "" : tba_name(r.unit);
  if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit));
  var q = r.a == null ? [] : tba_jrwQ(c.s, r.a); var hd = q.length > 0 ? q[0] : null;
  if (r.a != null && c.touched.indexOf(r.a) < 0) c.touched.push(r.a);
  if (hd == null || hd[1] == null) {
    if (hd != null) q.shift();      // (an entry the check took in with no push known: taken, its cause unknown)
    tba_jrIn(r, "nq", 1); tba_jrwN.none++;
  } else if (!tba_jrwFits(r.kind, hd[0])) { tba_jrIn(r, "nq", 1); tba_jrwN.other++; }      // (left for the check)
  else {
    q.shift(); var p = hd[1];
    r.parent = p.stamp; r.root = p.root; if (p.kids.length == 0) p.kids = []; p.kids.push(r.stamp); if (tba_jtOn) tba_jtTie(r, true); r.name = p.name; tba_jrwN.paired++;      // (== perf ==: a list of its own first, journal.hx ONE EMPTY LIST)
  }
  if (r.root != was && was == r.stamp) { c.tk.push(was); c.tk.push(r.root); }
  0;
};
// loop 1 done: the model against the game's queue for each actor it touched
tba_jrwChecks = function(c) { for (a in c.touched) tba_jrwCheck(c.s, a, c.pushed); 0; };
// the model against the game's queue for one actor, entry by entry
tba_jrwCheck = function(s, actor, pushed) {
  var real = tba_jrwQueueOf(actor);
  if (real != null) {
    var q = tba_jrwQ(s, actor); var nq = [];
    for (e in real) { var got = null; for (x in q) if (got == null && x[0] == e) got = x; if (got == null) { got = [e, null]; tba_jrwN.unknown++; } nq.push(got); }
    for (x2 in q) if (nq.indexOf(x2) < 0) {
      var pr = x2[1];
      if (pr != null && pr.kind == "buff" && pushed.indexOf(pr) >= 0) { tba_jrIn(pr, "dr", 1); tba_jrwN.dropped++; }      // (the guard dropped it: never queued)
      else tba_jrwN.gone++;
    }
    tba_jrwSetQ(s, actor, nq);
  }
  0;
};
// a record under a take paired in this frame: the push's root, as the answer after the pairing gives it
tba_jrwMove = function(c, r, rt) { r.root = rt; if (tba_jtOn) tba_jtTie(r, false); 0; };
// a word drawn: a falling word's text; whose it is and whether it reaches a take and an addBuff (counted: P10's measure).
// take: the stamp of the take on its way up (0 none), bf: whether a push was found, as the answer gives them
tba_jrwWord = function(c, r, take, bf) {
  if (r.kind == "word.fall") r.name = tba_jrwText(r.a);
  var stat = r.kind == "word.fall"; if (!stat) for (sc in tba_jrwStatCauses) if (StringTools.startsWith(r.cause, sc)) stat = true;
  var pop = take != 0 ? tba_jnFind(take) : null;
  if (pop != null) stat = true;
  if (pop != null && r.who == "") r.who = pop.who;      // (the row's text only: a word record's unit stays unset, as journal.hx gives it)
  if (stat) { tba_jrwN.words++; if (pop != null) tba_jrwN.wordsPop++; if (bf) tba_jrwN.wordsBuff++; }
  0;
};
// a picture floated over a unit
tba_jrwPic = function(c, r) {
  if (r.kind == "pic.sprite") {
    var p = r.parent != 0 ? tba_jnFind(r.parent) : null; var nm = tba_jrSpriteStem(r.a);
    if (p != null && (p.kind == "pic" || p.kind == "pic.atlas") && p.a == r.b) { p.name = nm; tba_jrIn(p, "p", nm); r.unit = p.unit; r.who = p.who; r.name = nm; }      // (the same picture: its parent carries it)
    else { tba_jrwN.pic++; r.unit = tba_jrwUnitOf(r.b); r.who = r.unit == null ? "" : tba_name(r.unit); r.name = nm; if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit)); tba_jrIn(r, "p", nm); }
  } else { tba_jrwN.pic++; r.unit = tba_jrwUnitOf(r.a); r.who = r.unit == null ? "" : tba_name(r.unit); if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit)); }
  0;
};
// an add's duration or count before it, its cap and the cap's kind. kids: its fx.remove kids' stamps; xs: the frame's
// records from it on that can change its count, as the answer gives them
tba_jrwCap = function(c, r, kids, xs) {
  var e = r.b; var l = r.a; var isFx = r.kind == "fx.add";
  if (e != null && l != null && r.resisted != true) {
    var st = tba_jrwF(e, "stackable") == true; var mx = tba_jrwF(e, "maxStacks");
    if (isFx && !st) {
      var cap = tba_jrwF(e, "durationTurns"); var rp = null; var id = tba_jrwF(e, "id");
      for (ks in kids) if (rp == null) { var y = tba_jnFind(ks); if (y != null && y.kind == "fx.remove" && y.a == l && y.b != null && (id != null ? tba_jrwF(y.b, "id") == id : y.name == r.name)) rp = y; }
      tba_jrIn(r, "ck", "t"); if (cap != null) tba_jrIn(r, "cap", cap);
      if (rp == null) tba_jrIn(r, "was", 0); else { var wd = tba_jrwF(rp.b, "durationTurns"); if (wd != null) tba_jrIn(r, "was", wd); tba_jrIn(r, "rw", 1); }
      tba_jrwN.capT++;
    } else {
      var nm = tba_jrCallName(e); var ls = tba_jrwF(l, isFx ? "effects" : "iconEffects"); var cn = 0; var unk = ls == null;
      if (ls != null) for (y2 in ls) if (y2 != null && tba_jrCallName(y2) == nm) cn++;
      for (w in xs) if (w.stamp >= r.stamp && w.a == l) {
        if (w.kind == "fx.clear") unk = true;
        else if (w.b != null && tba_jrCallName(w.b) == nm) {
          if (isFx && w.kind == "fx.add" && w.resisted != true) cn--;
          else if (!isFx && w.kind == "stack.add") cn = cn - 1 - w.i1 + w.i0;
          else if ((w.kind == "fx.remove" && isFx) || (w.kind == "stack.remove" && !isFx)) { if (ls != null && ls.indexOf(w.b) < 0) cn++; }
        }
      }
      if (!unk && cn >= 0) tba_jrIn(r, "was", cn);
      if (st && mx != null) {
        tba_jrIn(r, "ck", "s"); tba_jrIn(r, "cap", mx); tba_jrwN.capS++;
        if (isFx) { var ev = false; for (ks2 in kids) { var z = tba_jnFind(ks2); if (z != null && z.kind == "fx.remove" && z.a == l && z.b != null && tba_jrCallName(z.b) == nm) ev = true; } if (ev) tba_jrIn(r, "ev", 1); }
      } else tba_jrwN.capNone++;
    }
  }
  0;
};
// a number's value, crit, redirect flag and delay (a hit's record, type 1, and the number drawn)
tba_jrwNum = function(c, r) {
  var d = r.kind == "drawn" ? r.a : (r.b != null && Std.string(r.b.type) == "1" ? r.dm : null);
  if (d != null) {
    tba_jrwN.nums++;
    var v = tba_jrwF(d, "value"); if (v != null) tba_jrIn(r, "v", v);
    if (tba_jrwF(d, "didCrit") == true) tba_jrIn(r, "cr", 1);
    if (tba_jrwF(d, "isRedirect") == true) tba_jrIn(r, "rd", 1);
    tba_jrIn(r, "dl", tba_jrwSecs(tba_jrwF(d, "delay")));      // (none when 0 or below)
  }
  0;
};
// a unit added by a form change: paired with the unit of the skill above it. sk: null when it is not a form change (by
// its first frame), else the skill records within 64 from its parent, nearest first, as the answer gives them
tba_jrwForm = function(c, r, sk) {
  if (sk != null && r.unit != null) {
    var old = null; var j = 0; while (j < sk.length && old == null) { var y = tba_jnFind(sk[j]); if (y != null) old = y.unit; j++; }
    if (old != null && old != r.unit && tba_name(old) == tba_name(r.unit)) {
      c.s.pairs.push([old, r.unit]); tba_jrwN.forms++;
      var oid = tba_jrUid(old); tba_jrIn(r, "was", oid); tba_jrCard(tba_jrUid(r.unit), "was", oid);
    } else tba_jrwN.formsLost++;
  }
  0;
};

// ---- (journal.hx, the health row) the battle's counts
tba_jrwHealth = function() {
  var n = tba_jrwN;
  var t = "; capture-words: popups queued " + n.buff + " (delayed " + n.late + ", their timer not found " + n.lateLost + ", dropped by the guard " + n.dropped + "), taken " + n.pop + " (paired " + n.paired + ", none queued " + n.none + ", out of step " + n.other + "; entries the model lacked " + n.unknown + ", gone unseen " + n.gone + ")"
    + "; stat words " + n.words + " (under a take " + n.wordsPop + ", reaching an addBuff " + n.wordsBuff + "); pictures " + n.pic + "; caps: duration " + n.capT + ", stack " + n.capS + ", none " + n.capNone + "; numbers " + n.nums
    + "; form changes paired " + n.forms + " (not paired " + n.formsLost + ")";
  tba_jrwN = tba_jrwFreshN(); t;
};

"tba ok"
