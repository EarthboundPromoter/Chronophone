// readers/sync.hx - THE READERS' OWN KEYS AND THE LOOK EACH FRAME: tba_key, the text cleanups, tba_sync, the
// self-check and the start-up facts.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// ---- the readers' own keys (Q7-KEYS, owner rulings of 2026-12-01: a key must earn its place). The library hands
// each key's internal letter, whatever key the player bound: "i" instability; "t" the turn order; "A" to "F" the
// quick check of places 1 to 6 (allies in battle, the hero faces on the map), "G" to "L" the enemies' places;
// "e" Encyclopedias, "$" Particles; "s" the seed (Ctrl+C on the map); "p", "n", "m" the dialogue history; "w" and
// the branch mode's own keys; "<", ">", "{", "}" the panel review. The pad's chords: "(" and ")" step the allies'
// and the enemies' places (on the map the hero faces and the counters), "^" the turn order in battle and the
// panel's top line elsewhere.
tba_SupplyChrome = Type.resolveClass("timegame.ui.SupplyChrome"); tba_BookChrome = Type.resolveClass("timegame.ui.BookChrome");
// E and P: the counter wherever the game draws it (the mission map's two boxes, the Particles beside the Break menu,
// a vendor's), as drawn ("126 Particles"); elsewhere "not shown here"
tba_counterKey = function(books) {
  var cls = books ? tba_BookChrome : tba_SupplyChrome; var cands = [];
  for (c in Chrome.currentChromes) if (c != null) cands.push(c);
  for (o in [Reg.getBottomLevelState(), Reg.getBattleState(), FlxG.state]) if (o != null) for (f in ["supplyChrome", "bookChrome"]) { var v = Reflect.field(o, f); if (v != null) cands.push(v); }
  var w = "";
  for (c in cands) if (w == "" && cls != null && Std.is(c, cls) && tba_shown(c) && Reflect.field(c, "alive") != false) {
    var t = tba_mapCounter(c);
    if (t == "") { var ws = []; for (l in tba_gather(c, [], 0)) { var lt = tba_trim(tba_lt(l)); if (lt != "") ws.push(lt); } t = ws.join(" "); }
    w = t;
  }
  var out = [w == "" ? ["I", "key", "word", (books ? "Encyclopedias" : "Particles") + " not shown here", ""] : ["I", "key", "text", w, ""]]; out;
};
// the pad's quick-check steps: each press the next place (1 to 6, round again), starting at 1 after a pause
tba_qcPadSide = 0; tba_qcPadN = 0; tba_qcPadAt = -99999;
tba_qcPadStep = function(side) {
  var now = FlxG.game.ticks;
  if (side != tba_qcPadSide || now - tba_qcPadAt > 5000) tba_qcPadN = 0;
  tba_qcPadSide = side; tba_qcPadAt = now; tba_qcPadN = tba_qcPadN % 6 + 1;
  tba_qcPadN;
};
tba_key = function(k) {
  var r = [];
  var b = Reg.getBattleState(); var fst = Reg.getBottomLevelState();
  var inBattle = b != null && b.postBattle != true;
  var onMap = b == null && fst != null && tba_cn(fst) == "MapState";
  var qa = "ABCDEF".indexOf(k); var qe = "GHIJKL".indexOf(k);
  if (k == "i") {
    var ic = b == null ? null : b.instabilityCounter;
    if (ic == null) r.push(["I", "key", "word", "No instability here", ""]);
    else {
      var rec = ["I", "key", "label", tba_lt(ic.nameLabel) + " " + tba_lt(ic.valueLabel), ""];
      var tl = ic.tooltip == null ? null : Reflect.field(ic.tooltip, "dialogText");     // drawn only under the mouse; read from the panel itself
      if (tba_has(tl)) { rec.push("text"); rec.push(tba_lt(tl)); rec.push(tba_li(tl)); }
      r.push(rec);
    }
  }
  else if (k == "p" || k == "n" || k == "m") r = tba_dhKey(k);
  else if (k == "w" || k == "8" || k == "2" || k == "4" || k == "6" || k == "5" || k == "0") r = tba_brKey(k);      // the mission map's branch mode: its toggle, and in the mode the arrows, select and cancel
  else if (k == "<" || k == ">" || k == "{" || k == "}") r = tba_prKey(fst, k);
  else if (k == "t" || (k == "^" && inBattle)) r = inBattle ? tba_orderLine(b) : [["I", "key", "word", "No turn order here", ""]];
  else if (k == "^") r = tba_prKey(fst, "{");
  else if (k == "e" || k == "$") r = tba_counterKey(k == "e");
  else if (k == "s") r = onMap ? tba_seedKey(fst) : [["I", "key", "word", "No seed here", ""]];
  else if (k == "(" && onMap) r = tba_mapFaceLine(fst, tba_qcPadStep(3));
  else if (k == ")" && onMap) { var cw = tba_mapCounters(fst, false); r.push(["I", "key", "text", cw.length == 0 ? "Nothing shown" : cw.join(", "), ""]); }
  else if (k == "(" || k == ")") r = inBattle ? tba_quickLine(b, k == "(" ? 1 : 2, tba_qcPadStep(k == "(" ? 1 : 2)) : [["I", "key", "word", "No battle", ""]];
  else if (qa >= 0 && k.length == 1) r = inBattle ? tba_quickLine(b, 1, qa + 1) : (onMap ? tba_mapFaceLine(fst, qa + 1) : [["I", "key", "word", "No party shown here", ""]]);
  else if (qe >= 0 && k.length == 1) r = inBattle ? tba_quickLine(b, 2, qe + 1) : [["I", "key", "word", "No enemies here", ""]];
  r;
};
tba_verbosity = 2; tba_hpOnHighlight = true; tba_speedSent = -1; tba_readPending = false; tba_panelAuto = true;

// Raw text tokens the game sometimes leaves in a skill's short text or effect text (TOKEN_INVENTORY.md): never
// spoken as "OWNER dot NAME". The acting hero's name for OWNER.NAME; neutral words for the rest (default chosen
// 2026-12-01, for the owner's ear).
tba_tokenWords = [["OWNER.FIGHTNAME", "primary skill"], ["Effect.Owner", "its caster"], ["Effect.Target", "its target"], ["Effect.Blocks", "remaining"], ["Effect.HP", "some"], ["Skill.Name", "this skill"]];
tba_detoken = function(t) {
  var r = t;
  if (r != null && (r.indexOf("OWNER.") >= 0 || r.indexOf("Effect.") >= 0 || r.indexOf("Skill.Name") >= 0)) {
    var b = Reg.getBattleState(); var who = b != null && b.selectedCharacter != null ? Std.string(b.selectedCharacter.name) : "this hero";
    for (tw in tba_tokenWords) r = StringTools.replace(r, tw[0], tw[1]);
    r = StringTools.replace(r, "OWNER.NAME", who);
  }
  r;
};
// setting panel_auto off: the panels beside a selection are not read after it (Home and End still read them)
tba_panelGate = function(out) {
  if (!tba_panelAuto) for (rec in out) if (rec.length > 3 && rec[0] != "C") { var i = 2; while (i + 2 < rec.length) { if (rec[i] == "panel") rec.splice(i, 3); else i += 3; } }
  0;
};
// a target row under Scan or Targeting Systems: the game draws the HP twice, "HP: 2278/2278" beside the figure and
// "HP 2278" on the row. The fuller one is said; the bare repeat is left out.
tba_hpDedup = function(out) {
  for (rec in out) if (rec.length > 3 && rec[0] != "C" && rec[1] == "focus") {
    var full = false; var i = 3; while (i < rec.length) { var tx = rec[i]; if (tx != null && Std.string(tx).substr(0, 4) == "HP: ") full = true; i += 3; }
    if (full) { i = 2; while (i + 2 < rec.length) { var t2 = rec[i + 1] == null ? "" : tba_trim(Std.string(rec[i + 1])); if (t2.substr(0, 3) == "HP " && Std.parseInt(t2.substr(3)) != null && Std.string(Std.parseInt(t2.substr(3))) == t2.substr(3)) rec.splice(i, 3); else i += 3; } }
  }
  0;
};
tba_detokenAll = function(out) {
  for (rec in out) if (rec.length > 3 && rec[0] != "C") { var i = 3; while (i < rec.length) { var tx = rec[i]; if (tx != null) rec[i] = tba_detoken(tx); i += 3; } }
  0;
};
tba_devSay = null;      // dev only, set through the bridge: [text, icons] said once as a dialogue page, to check the composer
tba_sync = function(flags, input) {
  var out = [];
  try {
    var st = Reg.getBottomLevelState();
    if (st != null) {
      // a different front screen: where the selection is gets said again, even if it is where it was before
      if (st != tba_front) { tba_front = st; tba_focus = null; tba_item = null; tba_spokenChain = []; tba_helpSeen = []; }
      // A menu can take the selection a moment after the event that announced it (it rolls open first, and
      // nothing marks the end of that). So while an event has found nothing selected, the look is repeated on
      // the next frames, for at most two seconds, until something is.
      tba_syncScene(out, st);
      tba_syncBattle(out, flags);
      tba_uiBattle(out);      // Q7-UI (ui.hx): battle speed and the turn order's Condense and Expand, said when the player changes them
      tba_syncTextEntry(out, st);
      tba_syncDialogs(out);
      if (flags != 0 || input) tba_settle = 120;
      // while the game has a screen change requested but not yet made, the old screen's selection is not news
      // (a sub-screen closing asks its parent screen for the change: the closing screen's selection is not news either,
      // which was the battle status screen's stale "empty slot, Active Effects" line on every close, ruling 3d)
      var pst = Reflect.field(st, "_parentState");
      var pending = FlxG.game._requestedState != FlxG.game._state || st._requestSubStateReset == true || (pst != null && pst._requestSubStateReset == true && pst.subState == st);
      var nrec0 = out.length;
      var found = pending ? true : tba_syncFocus(out, st);
      if (out.length > nrec0 && out[out.length - 1][1] == "focus") tba_pvNote(st);      // the selection changed: remember what each panel held, for the panel review's starting place
      // A selection the game itself moves on a timer (the mission's results box taking focus after its countdown)
      // is not the player's focus change: while dialogue or a page queued since the last key is still being read,
      // it queues behind it instead of cutting it off. Any key still stops everything, as always.
      if (input) tba_readPending = false;
      else if (tba_readPending) for (ri in nrec0...out.length) if (out[ri][1] == "focus" && out[ri][0] == "I") out[ri][0] = "Q";
      for (ri2 in 0...nrec0) if (out[ri2][1] == "dialog") tba_readPending = true;
      if (pending) out.push(["C", "resync", "2"]);
      // while the game's own action queue still holds actions it has not taken (the test harness, a scripted battle),
      // keep looking: the change they make comes on a later frame than the note that started the looks
      if (InputHandler.inputSimulation.length > 0) out.push(["C", "resync", "3"]);
      if (!found && tba_settle > 0) { tba_settle--; out.push(["C", "resync", "1"]); }
      if (found) tba_settle = 0;
      tba_syncTips(out);
      tba_syncPage(out, st);
      for (r3 in out) if (r3[1] == "page") tba_readPending = true;
      tba_panelGate(out);
      tba_hpDedup(out); tba_detokenAll(out); tba_rowPicDedup(out);
      if (tba_devSay != null) { out.push(["Q", "dialog", "text", tba_devSay[0], tba_devSay[1]]); tba_devSay = null; }      // dev: a made-up page for checking the composer
      if (tba_debug) {
        var dbg = "sync flags=" + flags + " input=" + input + " front=" + tba_cn(st) + " records=" + out.length;
        for (dc in Chrome.currentChromes) if (dc.hasInputFocus) dbg += " [focused " + tba_cn(dc) + " exists=" + dc.exists + " alive=" + dc.alive + " visible=" + dc.visible + " in=" + tba_inState(st, dc) + " n=" + dc.optionList.length + "]";
        out.push(["C", "log", dbg]);
      }
    }
  } catch (e:Dynamic) { out.push(["C", "log", "sync error: " + Std.string(e)]); }
  if (tba_cancelSeen > 0) tba_cancelSeen--;
  out;
};

tba_selfcheck = function() {
  var miss = [];
  var need = ["timegame.ui.Chrome", "timegame.ui.Label", "timegame.ui.Dialog", "timegame.ui.Slider", "timegame.ui.Tooltip", "flixel.text.FlxText", "timegame.ui.UIElement", "timegame.ui.Pointer", "timegame.ui.CharacterSelectGroup", "timegame.Skill", "Reg", "timegame.InputHandler", "flixel.FlxG"];
  for (n in need) if (Type.resolveClass(n) == null) miss.push("the class " + n);
  miss.join("; ");
};

// start-up facts for the composer: the game's own word for each skill type ("Booze" for the Alcohol icon)
tba_init = function() {
  var out = [];
  try {
    var S = Type.resolveClass("timegame.Skill");
    var m = S == null ? null : Reflect.field(S, "skillTypeStrings");
    if (m != null) for (k in m.keys()) out.push(["C", "skillword", Std.string(k), Std.string(m.get(k))]);
  } catch (e:Dynamic) { out.push(["C", "log", "init error: " + Std.string(e)]); }
  out;
};

"tba ok"
