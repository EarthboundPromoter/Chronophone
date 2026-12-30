// readers/journal_pictures.hx - THE PICTURES FAMILY FROM THE JOURNAL (2026-12-11, rebuild stage 3b; dev\REBUILD_stage3b.md).
// A file of the dev build and the ride build (manifest.txt "ride:", kept whole), never a release's. It runs only while
// tba_jrPics is true: pump.cpp sets it when the setting journal_pictures is 1, the journal is live, both trait stack hooks
// are placed and these readers are loaded. Off, floating.hx's picture reader (S03, tba_iconCheck) runs as before.
//
// What the family is. Some effects exist only as pictures on a unit, with no effect record (Red Balloon, Junk Armor,
// Acrobatics, Angel's Feather, Counter, a side's Caltrops and the like). The game puts each one on through
// BattleEffects.addIcon and takes it off through BattleEffects.removeIcon (read, the BattleEffects decompile: addIcon pushes
// into iconEffects, removeIcon takes it out; removeId, from addIcon for a picture that does not stack, takes the old one out
// through removeIcon), or with a clear: BattleEffects.clearEffects (from endAllEffects at a downing, a bleed-out, a split, a
// departure, the battle's end) rebuilds the list keeping only the pictures whose skill has noRemoveOnDowned, with no
// removeIcon. The journal notes the first two as stack.add and stack.remove (hooks.cpp, folded: TRAIT STACKS FOLDED) and the
// clear as fx.clear.
//
// THE COMPOSER (tba_pkDecide) decides from the frame's records and their inputs alone (dev\REPLAY_INPUTS.md), live and in
// the replay, and says what today's reader says (floating.hx S03: the calls, then the row). For each list and picture name:
// the count at the frame's end ("n", read at the hand-off) and the count before (the count it decided last time; for a name
// it has not decided since the battle began, the end count less what the records did: an add one more, a run of adds "x"
// more, a replacement inside an add "rp" fewer, a remove one fewer). Today's calls are played from the records in order
// against whether the unit's row held the name (tba_pkEmu): an add of a name not held, a gain; a remove (or a replacement)
// leaving none of the name in the list at the look, a loss. Then today's row: a name held and gone at the frame's end, a loss;
// one not held and there, a gain. A unit's count is not said. A side's list is a count, as today: gain, now, lose.
// A clear (fx.clear: BattleEffects.clearEffects keeps only the pictures whose skill has noRemoveOnDowned, with no removeIcon)
// is today's row: each name the list held and does not hold at the frame's end ("left", read at the hand-off) is a loss.
// Three cases are the owner's to rule on, said as today, each with a row of its own (the speech step) and a switch below:
// - a picture a clear took off, after a downing (tba_pkSayClear; row jn_picclear): "[hero] downed." then "[hero] loses
//   Counter." (stage 2 run stD f61928); "[hero] loses Angel's Feather." (12-11 bespoke_angel_ascension f864);
// - an add that does not stay (tba_pkSayGone; row jn_picgone): Counter's addIcon at each turn of a downed unit, the picture
//   not in the list at the frame's end, no remove recorded: "[hero] gains Counter." then "[hero] loses Counter." (stD f62321);
// - a flip, owner question 16 (tba_pkSayFlip; row jn_pic16): a picture taken off and put on again in one frame, or put on
//   and taken off. Today's reader says the second (a gain, then a loss) and not the first: a remove whose name is in the list
//   again at the look is no loss, and the add finds the name still held (floating.hx, the calls' "still" test).
// Ruled since (2026-12-16; built 2026-12-21): a picture put on and gone within one frame is not said, so the second and
// third cases' pairs are off (the switches below); the first stands, said as today. Today's reader keeps the same rule
// (floating.hx, A PAIR IN ONE LOOK).
// Not said, as today: the player's own side's list (its effect lines say it), a dummy, a name that is also one of the unit's
// effect records ("fx"), a picture hidden from its unit ("h"); a call's change before the unit's first turn is over (from the
// turn.start records: a unit's first turn is over once another unit's turn begins), and a gain the row finds then.
//
// THE WAIT, FROM THE TREE. A unit's gain or loss waits for its unit's line of the event that caused it, as today (battle.hx
// EVENT FIRST, tba_evSay), but the event is read from the journal, not from the mechanics table's reacts and reactsFall: the
// battle record on the same unit under the same root, the first after the change's last note (Acrobatics' add is made in
// its onBeingHitPassive before the hit's own record; its resetHitCounter before the dodge's), else the last before it. A miss
// ("m"): the change waits for the unit's miss line; a hit or a block (type 1, type 7): its hit line; a heal ("hl") or none:
// said at once. This retires the table's waits for the picture shields (mechanics.hx: Red Balloon and Junk Armor reactsFall
// "hit", rebuild battle-a) and Acrobatics (reacts) on this path; Demon Shield, on the same table line, is an effect record,
// the effects family's. A side's count waits as today (tba_evKinds: Caltrops "own").
//
// THE SPEECH STEP (tba_jrPicCheck, at the look) says the decisions with today's words and rules: the names through the
// mechanics table, a bond's picture to links.hx, the grouping of one gain over several units, a loss not while its unit is
// downed or dead (tba_lossQuiet), after its downed line when downed in this look; nothing for a dead unit. It reads the
// live units (tba_jrObj) only after the decision.
//
// INPUTS (jn_in, captured at the hand-off, tba_jrPicFrame): on stack.add and stack.remove: "u" the list's unit (or "s" a
// side's list: 1 the party, 2 the enemies), "k" the picture's skill (its card: name and the rest) or "p" its name when the
// skill is a name, "n" the count of that name in the list at the frame's end, "x" and "rp" (an add's run and replacements,
// when not 0), "h" 1 when hidden from its unit, "fx" 1 when the name is one of the unit's effect records then; on fx.clear
// "u" (or "s") and "left": the skill ids of the pictures in the list at the frame's end ("-" none; a picture whose skill has
// no id yet, or is a name, by name in "lp1", "lp2" ...); on turn.start "u"; on a battle record (action) of a unit whose picture changed under the same root in that
// frame: "u", and "m" 1 for a miss or "hl" 1 for a heal. No answers are written.

tba_pkBN = -1;                     // the battle (tba_jnBN) the state below belongs to
tba_pkMk = []; tba_pkMv = [];      // the composer's counts: "<list id>|<picture name>", and its count when last decided
tba_pkTs = []; tba_pkSt = [];      // the units whose turn has begun, and those whose first turn is over (ids)
tba_pkPend = [];                   // the decisions not yet taken by a look
// (the owner's to rule on; each true says it as today, false leaves it unsaid, its row kept)
tba_pkSayClear = true;             // a picture a clear took off (a downing's): "[hero] loses Counter." after "[hero] downed."
// (2026-12-21) his ruling of 2026-12-16 (dev\RULINGS.md, Effects): an effect put on and gone within the same frame is not
// said, since the game never draws it. The two cases below are each such a pair (a count of 0 before and at the frame's
// end, with an add between), so both are off: nothing said, their rows kept (jn_pic, jn_picgone, jn_pic16). A flip taken
// off and put on again is no such pair and says nothing either way (tba_pkEmu makes it no event). The old path's own rule
// is floating.hx's A PAIR IN ONE LOOK.
tba_pkSayGone = false;             // an add that does not stay: "[hero] gains Counter." then "[hero] loses Counter."
tba_pkSayFlip = false;             // owner question 16, a flip: put on and taken off in one frame, a gain then a loss
// (jn_set's keys, tba_jrSets: the two settings as the run had them, so a replay says a pair as its run did; a run from
// before the keys said both, dev\journal_test\pictures_replay.py. pk.clear beside them, the first case's setting (perf
// stage 6, before step 3, 2026-12-21: every setting a native family may read is recorded); a run from before it said a clear's
// loss, tba_pkSayClear having been true since the family began)
tba_jrSets.push(["pk.gone", function() { tba_pkSayGone ? 1 : 0; }]); tba_jrSets.push(["pk.flip", function() { tba_pkSayFlip ? 1 : 0; }]);
tba_jrSets.push(["pk.clear", function() { tba_pkSayClear ? 1 : 0; }]);
// (2026-12-21) THE FRAME'S RESULT. His ruling of 2026-12-21, asked whether an effect that changes more than once inside one
// frame (Acrobatics: a dodge clears it, a hit puts it back, a dodge clears it again) is said as every change or as the
// frame's result: "Result. You're right." So a unit's picture is said as the frame's result only (one decision, tba_pkMake):
// held before and not after, one loss; not held before and held after, one gain; held or not held both before and after,
// nothing. The changes between are left unsaid, each with its reason in the decision's row ("said as the frame's result"),
// every record and row kept. The flips and the adds that did not stay (the switches above) are this rule's same-state
// cases. Before it a battle said "Wensho gains Acrobatics." then "Wensho loses Acrobatics." for a
// picture held before and gone after; the one loss now. The old path's own rule is floating.hx's A PAIR IN ONE LOOK, which says the same. Across
// frames nothing changes. (jn_set pk.result: a run from before it said every change, dev\journal_test\pictures_replay.py)
tba_pkResult = true;
tba_jrSets.push(["pk.result", function() { tba_pkResult ? 1 : 0; }]);
tba_pkFresh = function() { var n = {gain: 0, loss: 0, quiet: 0, count: 0, nothing: 0, flip: 0, gone: 0, clear: 0, old: 0}; n; };
tba_pkN = tba_pkFresh();
tba_pkReset = function() { tba_pkBN = tba_jnBN; tba_pkMk = []; tba_pkMv = []; tba_pkTs = []; tba_pkSt = []; tba_pkPend = []; 0; };
// (journal.hx, the health row) the decisions of the battle, by kind
tba_jrPicHealth = function() {
  var n = tba_pkN; var t = "; the pictures family (journal_pictures on): gains " + n.gain + ", losses " + n.loss + " (" + n.quiet + " of them not said by today's rules), side counts " + n.count + ", nothing to say " + n.nothing + "; flips " + n.flip + ", adds that did not stay " + n.gone + ", pictures a clear took off " + n.clear + "; taken as before (no journal record) " + n.old;
  tba_pkN = tba_pkFresh(); t;
};

// ---- the hand-off (journal.hx tba_jnNotes, before the cards and the records' rows): the inputs, then the decisions
tba_jrPicFrame = function(kept) {
  var any = false; var sr = []; for (r in kept) if (r.kind == "stack.add" || r.kind == "stack.remove" || r.kind == "fx.clear") { any = true; if (r.kind != "fx.clear") sr.push(r); }
  for (r in kept) { if (r.kind == "turn.start") { if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit)); } else if (any) tba_pkCapture(r, sr); }
  var ds = tba_pkDecide(kept);
  for (d in ds) { tba_pkPend.push(d); tba_jnRows.push(["jn_pic", d.row]); }
  0;
};
tba_pkCapture = function(r, sr) {
  var k = r.kind;
  if (k == "stack.add" || k == "stack.remove" || k == "fx.clear") {
    var l = r.a;
    if (r.unit != null) tba_jrIn(r, "u", tba_jrUid(r.unit)); else { var sd = tba_sideOfList(l); if (sd > 0) tba_jrIn(r, "s", sd); }
    if (k != "fx.clear") {
      var sk = r.b == null ? null : Reflect.field(r.b, "skill");
      var kid = sk != null && tba_cn(sk) != "String" ? tba_jrSid(sk, r) : null;
      if (kid != null) tba_jrIn(r, "k", kid); else if (r.pic != null && r.pic != "") tba_jrIn(r, "p", r.pic);
      tba_jrIn(r, "n", r.count);
      if (k == "stack.add" && r.i1 > 0) tba_jrIn(r, "x", r.i1);
      if (k == "stack.add" && r.i0 > 0) tba_jrIn(r, "rp", r.i0);
      if (r.unit != null) {
        var hc = r.b == null ? null : Reflect.field(r.b, "hiddenCharacters"); if (hc != null && hc.indexOf(r.unit) >= 0) tba_jrIn(r, "h", 1);
        if (r.pic != null && r.pic != "" && tba_fxList(l).indexOf(r.pic) >= 0) tba_jrIn(r, "fx", 1);
      }
    } else {
      // the pictures the clear left (and any put on after it in the frame): their skills' ids; a skill with no id yet, or a
      // name, by name (an id is made from a record's stamp, one skill to a record)
      var ie = l == null ? null : Reflect.field(l, "iconEffects"); var ids = []; var np = 0;
      if (ie != null) for (e in ie) if (e != null) {
        var sk2 = Reflect.field(e, "skill"); var kid2 = sk2 != null && tba_cn(sk2) != "String" ? tba_jrSid(sk2, null) : null;
        if (kid2 != null) ids.push(kid2); else { var pn = tba_jrCallName(e); if (pn != "") { np++; tba_jrIn(r, "lp" + np, pn); } }
      }
      tba_jrIn(r, "left", ids.length > 0 ? ids.join(",") : "-");
    }
  } else if (k == "action" && r.unit != null && r.dm != null) {
    var near = false; for (x in sr) if (!near && x.root == r.root && x.unit == r.unit) near = true;
    if (near) {
      tba_jrIn(r, "u", tba_jrUid(r.unit));
      var dty = Std.string(r.dm.type);
      if (r.dm.didMiss == true || dty == "Miss") tba_jrIn(r, "m", 1); else if (dty == "Healing" || dty == "MPHealing") tba_jrIn(r, "hl", 1);
    }
  }
  0;
};

// ---- THE COMPOSER: from the records and their inputs alone (the replay runs these as they are, in the subset of
// dev\journal_test\hscript_mini.py)
tba_pkI = function(r, k) { var v = tba_jrGet(r, k); var n = v == null ? null : Std.parseInt(v); n == null ? 0 : n; };
tba_pkLid = function(r) { var u = tba_jrGet(r, "u"); var s = tba_jrGet(r, "s"); u != null ? u : (s != null ? "s" + s : null); };
tba_pkName = function(r) { var k = tba_jrGet(r, "k"); var n = k == null ? tba_jrGet(r, "p") : tba_jrCardOf(k, "name"); n == null || n == "null" ? "" : n; };
tba_pkMem = function(key) { var i = tba_pkMk.indexOf(key); i < 0 ? -1 : tba_pkMv[i]; };
tba_pkSetMem = function(key, v) { var i = tba_pkMk.indexOf(key); if (i < 0) { tba_pkMk.push(key); tba_pkMv.push(v); } else tba_pkMv[i] = v; 0; };
tba_pkTy = function(x) { var p = x.name == null ? [] : Std.string(x.name).split(" "); p.length > 1 && p[0] == "type" ? p[1] : ""; };
// the count of picture name nm a clear's record cr found at the frame's end ("left", "lp1" ...)
tba_pkLeft = function(cr, nm) {
  var n = 0; var lf = tba_jrGet(cr, "left");
  if (lf != null && lf != "-") for (id in lf.split(",")) if (tba_jrCardOf(id, "name") == nm) n++;
  var i = 1; var p = tba_jrGet(cr, "lp1"); while (p != null) { if (p == nm) n++; i++; p = tba_jrGet(cr, "lp" + i); }
  n;
};
// today's reader on one name of one unit's list in one look (floating.hx S03): its calls, from the records in order,
// against whether the unit's row held the name (b > 0), then its row against the count at the frame's end (a). Each event:
// [gain or loss, "call" or "row"]
tba_pkEmu = function(b, a, rs) {
  var have = b > 0; var ev = [];
  for (x in rs) {
    if (x.kind == "stack.add") {
      if (!have) { ev.push(["gain", "call"]); have = true; }
      if (tba_pkI(x, "rp") > 0 && a == 0) { ev.push(["loss", "call"]); have = false; }
    } else if (have && a == 0) { ev.push(["loss", "call"]); have = false; }
  }
  if (have && a == 0) ev.push(["loss", "row"]); else if (!have && a > 0) ev.push(["gain", "row"]);
  ev;
};
// the decisions of one hand-off's records (recs: in stamp order)
tba_pkDecide = function(recs) {
  if (tba_pkBN != tba_jnBN) tba_pkReset();
  var ds = []; var gk = []; var gr = []; var ck = []; var cr = [];
  for (r in recs) {
    var k = r.kind;
    if (k == "turn.start") { var tu = tba_jrGet(r, "u"); if (tu != null) { for (x in tba_pkTs) if (x != tu && tba_pkSt.indexOf(x) < 0) tba_pkSt.push(x); if (tba_pkTs.indexOf(tu) < 0) tba_pkTs.push(tu); } }
    else if (k == "fx.clear") { var cid = tba_pkLid(r); if (cid != null) { var ci = ck.indexOf(cid); if (ci < 0) { ck.push(cid); cr.push(r); } else cr[ci] = r; } }
    else if (k == "stack.add" || k == "stack.remove") {
      var id = tba_pkLid(r); var nm = tba_pkName(r);
      if (id != null && nm != "") { var key = id + "|" + nm; var gi = gk.indexOf(key); if (gi < 0) { gk.push(key); gr.push([]); gi = gk.length - 1; } gr[gi].push(r); }
    }
  }
  // a clear: today's row, for each name the list held that no stack record of this frame touched
  var c0 = 0;
  while (c0 < ck.length) {
    var pre = ck[c0] + "|"; var j = 0;
    while (j < tba_pkMk.length) {
      if (StringTools.startsWith(tba_pkMk[j], pre) && gk.indexOf(tba_pkMk[j]) < 0) {
        var cn = tba_pkMk[j].substr(pre.length); var ca = tba_pkLeft(cr[c0], cn); var cb = tba_pkMv[j];
        if (cb != ca) ds.push(tba_pkMake(ck[c0], cn, cb, ca, [cr[c0]], tba_pkEmu(cb, ca, []), StringTools.startsWith(ck[c0], "u") ? "clear" : "", recs));
        tba_pkMv[j] = ca;
      }
      j++;
    }
    c0++;
  }
  // each list and name the stack records touched
  var g = 0;
  while (g < gk.length) {
    var gkey = gk[g]; var bar = gkey.indexOf("|"); var gid = gkey.substr(0, bar); var gnm = gkey.substr(bar + 1); var rs = gr[g];
    var a = tba_pkI(rs[rs.length - 1], "n"); var net = 0; var rm = false; var ad = false;
    for (x in rs) { if (x.kind == "stack.add") { ad = true; net += 1 + tba_pkI(x, "x") - tba_pkI(x, "rp"); if (tba_pkI(x, "rp") > 0) rm = true; } else { net--; rm = true; } }
    var mem = tba_pkMem(gkey); var der = a - net; var b = mem >= 0 ? mem : (der < 0 ? 0 : der);
    var cs = ""; if (StringTools.startsWith(gid, "u")) { if (b == a && ad && rm) cs = "flip"; else if (b == 0 && a == 0 && ad) cs = "gone"; }
    ds.push(tba_pkMake(gid, gnm, b, a, rs, tba_pkEmu(b, a, rs), cs, recs));
    tba_pkSetMem(gkey, a);
    g++;
  }
  ds;
};
// one decision: its events, each with the reason it is not said ("" said), the wait, the case and the row
tba_pkMake = function(id, nm, b, a, rs, ev, cs, recs) {
  var last = rs[rs.length - 1]; var st = []; for (x in rs) st.push(x.stamp);
  var u = StringTools.startsWith(id, "u") ? id : null; var sd = u == null ? id.substr(1) : null;
  var evs = []; var parts = [];
  if (u == null) {
    // a side's list: a count, as today
    if (b != a) { var sk = b == 0 ? "gain" : (a == 0 ? "loss" : "count"); evs.push([sk, "row", sd == "1" ? "the player's side, its effect lines say it" : ""]); }
  } else {
    // (THE FRAME'S RESULT, above) the one change said: the last of the result's kind (a loss when held before and not
    // after, a gain when the other way); none when the state is the same before and after
    var keep = -1; var ki = 0; var bh = b > 0; var ah = a > 0;
    if (bh != ah) while (ki < ev.length) { if (ev[ki][0] == (ah ? "gain" : "loss")) keep = ki; ki++; }
    ki = 0;
    for (e in ev) {
      var q = "";
      if (tba_jrCardOf(u, "dummy") == "1") q = "a dummy";
      else if (tba_pkI(last, "fx") == 1) q = "also one of its unit's effect records";
      else if (tba_pkI(last, "h") == 1) q = "hidden from its unit";
      else if (tba_pkSt.indexOf(u) < 0 && !(e[0] == "loss" && e[1] == "row")) q = "before its unit's first turn is over";
      else if (cs == "clear" && !tba_pkSayClear) q = "switched off, tba_pkSayClear";
      else if (cs == "gone" && !tba_pkSayGone) q = "switched off, tba_pkSayGone";
      else if (cs == "flip" && !tba_pkSayFlip) q = "switched off, tba_pkSayFlip";
      else if (tba_pkResult && ki != keep) q = "said as the frame's result";
      evs.push([e[0], e[1], q]); ki++;
    }
  }
  for (e in evs) {
    if (e[0] == "gain") tba_pkN.gain++; else if (e[0] == "loss") tba_pkN.loss++; else tba_pkN.count++;
    if (e[2] != "") tba_pkN.quiet++;
    parts.push(e[0] + (e[1] == "row" && u != null ? " at the look" : "") + (e[2] != "" ? " (not said, " + e[2] + ")" : ""));
  }
  if (evs.length == 0) tba_pkN.nothing++;
  if (cs == "flip") tba_pkN.flip++; else if (cs == "gone") tba_pkN.gone++; else if (cs == "clear") tba_pkN.clear++;
  var sayN = 0; for (e in evs) if (e[2] == "") sayN++;
  var w = u != null && cs != "clear" && sayN > 0 ? tba_pkWait(u, last, recs) : [];
  var d = {id: id, u: u, s: sd, n: nm, b: b, a: a, ev: evs, cs: cs, w: w, st: st.join(","), row: ""};
  d.row = d.st + " " + id + " " + nm + " " + b + " to " + a + ": " + (parts.length > 0 ? parts.join(", then ") : "nothing to say") + (w.length > 0 ? "; waits for its " + w.join(" or ") : "") + (cs == "" ? "" : "; " + (cs == "flip" ? "a flip" : (cs == "gone" ? "an add that did not stay" : "a clear")));
  d;
};
// the event a unit's change waits for: the battle record (type 1 or 7) on its unit under the same root, the first after the
// change's last note, else the last before it. ["miss"], ["hit"], or [] (a heal, or none: said at once)
tba_pkWait = function(u, last, recs) {
  var aft = null; var bef = null;
  for (x in recs) if (x.kind == "action" && x.root == last.root && tba_jrGet(x, "u") == u && (tba_pkTy(x) == "1" || tba_pkTy(x) == "7")) { if (x.stamp > last.stamp) { if (aft == null) aft = x; } else bef = x; }
  var x2 = aft != null ? aft : bef; var w = [];
  if (x2 != null && tba_jrGet(x2, "hl") == null) w.push(tba_jrGet(x2, "m") == "1" ? "miss" : "hit");
  w;
};

// the look's decisions, after it, to the one composer, which names the records of a decision that says nothing as a silence
// (src\jcompose.cpp Composer::quiet): its rows
tba_pkQuiet = function(ds) {
  if (ds.length > 0 && tba_jcOn && tba_jnOn && tba_dvOn) { var rs = tba_jcQuietN(tba_jnRecs, tba_jnBN, ds); if (rs != null) for (x in rs) tba_jnRows.push(x); }
  0;
};


"tba ok"
