// readers/panels.hx - PANEL REVIEW: the panels beside a selection, Home and End, result screens.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

//@PANEL_START
// =====================================================================================================
// PANEL REVIEW (slice 6): what the screen shows beside the selection (a stat block, a hero card, an item's
// details, prices, the chosen party, counters), read line by line with the mod's own keys without moving the
// game's selection. Nothing is kept as speech: the lines are read from the screen's own boxes at the moment a
// key is pressed, so a line can never be out of date. A box is one panel; its title comes first; its labels
// are put into rows by where they are drawn (top to bottom, then left to right), so a name and its value on
// the same row are one line whichever was created first. The menu the game's cursor is in is left out: its
// options are spoken as the cursor moves.
// The only thing remembered is, per box, the words it held when the selection last changed: the box whose
// words changed with the selection is the detail panel, and the first press of a line key starts there.
// =====================================================================================================
tba_pvFront = null; tba_pvBox = null; tba_pvLine = 0; tba_pvFresh = true;
tba_pvOldObjs = []; tba_pvOldSigs = []; tba_pvCurObjs = []; tba_pvCurSigs = [];

tba_pvChainShown = function(o) {
  var p = o; var ok = true; var d = 0;
  while (p != null && d < 10) { if (Reflect.field(p, "exists") == false || Reflect.field(p, "visible") == false) ok = false; p = Reflect.field(p, "parent"); d++; }
  ok;
};
// the labels and meaningful pictures of one box, not going into a box nested inside it (that one is a panel itself)
tba_pvGather = function(o, acc, depth, root, skip) {
  if (o != null && depth <= 7 && Reflect.field(o, "exists") != false && Reflect.field(o, "visible") != false && skip.indexOf(o) < 0) {
    if (Std.is(o, tba_Label)) { if (tba_has(o) && Reflect.field(o, "alpha") != 0) acc.push(o); }
    else {
      var fn = tba_frameOf(o);      // (the live frame: core.hx, 2026-12-02)
      if (fn != null && (fn.substr(0, 3) == "si_" || fn.substr(0, 3) == "ei_" || fn.substr(0, 6) == "level_" || fn.substr(0, 5) == "dist_" || fn == "lock.png")) acc.push(o);
    }
    for (k in tba_kids(o)) if ((!Std.is(o, tba_Label) || Std.is(k, tba_Label)) && (k == root || !Std.is(k, tba_Chrome))) tba_pvGather(k, acc, depth + 1, root, skip);
  }
  acc;
};
// the boxes of the front screen in reading order: [box, title labels, content items]
tba_pvBoxes = function(st) {
  var fc = tba_focusedChrome(st); var skip = [];
  if (fc != null && fc.optionList != null) for (o in fc.optionList) skip.push(o);
  var titleObjs = [];
  for (c in Chrome.currentChromes) { if (Reflect.field(c, "title") != null) titleObjs.push(c.title); if (Reflect.field(c, "smallTitle") != null) titleObjs.push(c.smallTitle); }
  var r = []; var roots = [];
  for (c in Chrome.currentChromes) if (c.exists && c.alive && titleObjs.indexOf(c) < 0 && tba_pvChainShown(c) && tba_inState(st, c)) {
    var titles = [];
    var t = tba_titleLabel(Reflect.field(c, "title")); if (tba_has(t) && tba_pvChainShown(t)) titles.push(t);
    var t2 = tba_titleLabel(Reflect.field(c, "smallTitle")); if (tba_has(t2) && tba_pvChainShown(t2)) titles.push(t2);
    var items = [];
    for (it in tba_pvGather(c, [], 0, c, skip)) if (titles.indexOf(it) < 0) items.push(it);
    if (items.length > 0 || (titles.length > 0 && c != fc)) { var e = [c, titles, items]; r.push(e); }
    // a box that is the background of a larger group (a hero's card): the group's own labels are one panel
    var top = c; var td = 0; while (Reflect.field(top, "parent") != null && td < 8) { top = top.parent; td++; }
    if (top != c && !Std.is(top, tba_Chrome) && roots.indexOf(top) < 0) {
      roots.push(top);
      var ri = tba_pvGather(top, [], 0, top, skip);
      if (ri.length > 0) { var re = [top, [], ri]; r.push(re); }
    }
  }
  // labels the screen draws outside any box (a seed, a version line)
  var loose = [];
  for (m in st.members) if (m != null && tba_shown(m)) {
    if ((Std.is(m, tba_Label) || Std.is(m, tba_FlxText)) && tba_trim(tba_lt(m)) != "") loose.push(m);
    else if (!Std.is(m, tba_UIElement) && Reflect.field(m, "members") != null && !Std.is(m, tba_FlxText))
      for (m2 in m.members) if (m2 != null && tba_shown(m2) && (Std.is(m2, tba_Label) || Std.is(m2, tba_FlxText)) && Reflect.field(m2, "parent") == null && tba_trim(tba_lt(m2)) != "" && Reflect.field(m2, "alpha") != 0) loose.push(m2);
  }
  for (hb in tba_uiHoverBoxes(st)) r.push(hb);      // Q7-UI (ui.hx): a tooltip the game shows only under the mouse, as a box of its own
  r.sort(function(a, b) { var ay = Math.floor(a[0].y / 48); var by = Math.floor(b[0].y / 48); ay < by ? -1 : (ay > by ? 1 : (a[0].x < b[0].x ? -1 : (a[0].x > b[0].x ? 1 : 0))); });
  if (loose.length > 0) { var le = [st, [], loose]; r.push(le); }
  r;
};
// one box's items as rows: each row is the items drawn level with each other, left to right
tba_pvRows = function(items) {
  var a = items.copy();
  a.sort(function(p, q) { p.y < q.y ? -1 : (p.y > q.y ? 1 : (p.x < q.x ? -1 : (p.x > q.x ? 1 : 0))); });
  var rows = []; var cur = null; var cy = 0.0;
  for (it in a) {
    if (cur == null || Math.abs(it.y - cy) > 8) { cur = []; rows.push(cur); cy = it.y; }
    cur.push(it);
  }
  for (rw in rows) rw.sort(function(p, q) { p.x < q.x ? -1 : (p.x > q.x ? 1 : 0); });
  rows;
};
tba_pvIsText = function(o) { Std.is(o, tba_Label) || Std.is(o, tba_FlxText); };
// a row as typed parts: a name and its value side by side are said together ("POW 12"); a dimmed option is "unavailable"
tba_pvRowParts = function(rec, row) {
  var plain = row.length % 2 == 0;
  for (it in row) if (!tba_pvIsText(it) || tba_li(it) != "" || tba_lt(it).indexOf("\n") >= 0 || tba_lt(it).length > 40) plain = false;
  var i = 0;
  while (i < row.length) {
    var it = row[i];
    var pv = plain ? tba_trim(tba_ltx(row[i + 1])) : ""; var pn = plain ? tba_trim(tba_ltx(it)) : "";
    if (plain && (pn.charAt(pn.length - 1) == ":" || (pv.indexOf(":") < 0 && pn.indexOf(":") < 0 && pv.length <= 16))) { rec.push("label"); rec.push(pn + " " + pv); rec.push(""); i += 2; }
    else {
      if (tba_pvIsText(it)) { rec.push(row.length == 1 ? "text" : "label"); rec.push(tba_ltx(it)); rec.push(tba_li(it)); if (Reflect.field(it, "enabled") == false && Reflect.field(it, "parent") != null && Reflect.field(it.parent, "optionList") != null && it.parent.optionList.indexOf(it) >= 0) { rec.push("state"); rec.push("unavailable"); rec.push(""); } }
      else { var ifn = tba_frameOf(it); if (ifn == "lock.png" && tba_boundLock(it)) { rec.push("state"); rec.push("bound"); } else { rec.push("icon"); rec.push(ifn); } rec.push(""); }      // (the live frame, and a skill row's padlock "bound": core.hx, 2026-12-02)
      i++;
    }
  }
  0;
};
// every line of the screen: [box, the line's parts]. A box's title is its first line. For the review keys (merge
// true) a titled box holding a single row is one line, its title and its row together ("Speed, x1", "Level 2,
// Shorter turn delay"): the battle panel split of Q5b. A battle skill's Level box drawn grey is "not reached".
tba_pvLines = function(bx) { tba_pvLinesM(bx, false); };
tba_pvLinesM = function(bx, merge) {
  var lines = []; var bs = Reg.getBattleState();
  for (b in bx) {
    var rows = tba_pvRows(b[2]);
    var tp = []; for (t in b[1]) { tp.push("label"); tp.push(tba_lt(t)); tp.push(tba_li(t)); }
    var lvl = bs != null && (b[0] == bs.infoChromeLv2 || b[0] == bs.infoChromeLv3);
    if (merge && tp.length > 0 && rows.length == 1) { var p1 = tp.copy(); tba_pvRowParts(p1, rows[0]); if (lvl && tba_lvDim(b[0])) { p1.push("state"); p1.push("not reached"); p1.push(""); } var l1 = [b[0], p1]; lines.push(l1); }
    else {
      if (tp.length > 0) { var tl = [b[0], tp]; lines.push(tl); }
      var prev = null;
      for (rw in rows) {
        var p = []; tba_pvRowParts(p, rw);
        // for the review keys, a bare number drawn above its one-word name ("50/150" over "XP") is one line, name first
        if (merge && prev != null && p.length == 3 && tba_pvBareWord(p[1]) && prev[1].length == 3 && tba_pvBareNum(prev[1][1])) { prev[1] = ["label", tba_trim(p[1]) + " " + tba_trim(prev[1][1]), ""]; prev = null; }
        else { var ln = [b[0], p]; lines.push(ln); prev = p.length == 3 ? ln : null; }
      }
    }
  }
  lines;
};
tba_pvBareNum = function(t) { var r = tba_trim(t) != ""; for (i in 0...tba_trim(t).length) if ("0123456789/%.,x+-".indexOf(tba_trim(t).charAt(i)) < 0) r = false; r; };
tba_pvBareWord = function(t) { var w = tba_trim(t); var r = w != "" && w.length <= 12; for (i in 0...w.length) if ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz ".indexOf(w.charAt(i)) < 0) r = false; r; };
// a battle skill's Level 2 or Level 3 box is drawn grey while the skill has not reached that level
tba_lvDim = function(box) { var r = false; for (l in tba_gather(box, [], 0)) if (l.text != null && (l.text.color & 0xFFFFFF) == 0x808080) r = true; r; };
// The battle skill menu's Level 2 and Level 3 boxes, read after the skill's description (setting panel_auto; the
// inventory's default: all of it): "Level 2, Shorter turn delay", "Level 3, 50% increased damage, not reached".
tba_battleLevels = function(rec, st, c) {
  var b = Reg.getBattleState();
  if (b != null && st == b && c != null && (c == b.skillChrome || tba_isSubMenu(b, c))) for (ib in [b.infoChromeLv2, b.infoChromeLv3]) if (ib != null && ib.exists && ib.alive && ib.visible) {
    var t = tba_titleLabel(Reflect.field(ib, "smallTitle")); var g = []; for (l in tba_gather(ib, [], 0)) if (t == null || l != t) g.push(tba_trim(tba_lt(l)));
    if (t != null && g.length > 0) { rec.push("panel"); rec.push(tba_trim(tba_lt(t)) + ", " + g.join(", ") + (tba_lvDim(ib) ? ", not reached" : "") + "."); rec.push(""); }
  }
  0;
};
tba_pvSig = function(b) { var w = []; for (t in b[1]) w.push(tba_lt(t)); for (it in b[2]) w.push(tba_pvIsText(it) ? tba_lt(it) : Std.string(tba_frameOf(it))); w.join("|"); };
// called when the selection has just been spoken anew: remember what each box held at the selection before
tba_pvNote = function(st) {
  if (st != tba_pvFront) { tba_pvFront = st; tba_pvOldObjs = []; tba_pvOldSigs = []; tba_pvCurObjs = []; tba_pvCurSigs = []; tba_pvBox = null; tba_pvLine = 0; }
  else { tba_pvOldObjs = tba_pvCurObjs; tba_pvOldSigs = tba_pvCurSigs; }
  var objs = []; var sigs = [];
  for (b in tba_pvBoxes(st)) { objs.push(b[0]); sigs.push(tba_pvSig(b)); }
  tba_pvCurObjs = objs; tba_pvCurSigs = sigs; tba_pvFresh = true; tba_prFresh = true;
  0;
};
// G the line before, H the next line, F the first line with the count, V the next panel, C the panel before. (No
// key reaches it since Q7-KEYS: V and C were cut by the owner, as Home and End already run through every box tied
// to the selection; tba_prKey is the panel review.)
tba_panelKey = function(st, k) {
  var r = []; var bx = st == null ? [] : tba_pvBoxes(st); var lines = tba_pvLinesM(bx, true);
  if (lines.length == 0) r.push(["I", "key", "word", "Nothing to review here", ""]);
  else {
    var starts = []; var boxes = []; var i = 0;
    while (i < lines.length) { if (i == 0 || lines[i][0] != lines[i - 1][0]) { starts.push(i); boxes.push(lines[i][0]); } i++; }
    var at = -1; var note = ""; var bi = boxes.indexOf(tba_pvBox);
    if (st != tba_pvFront) { tba_pvFront = st; tba_pvOldObjs = []; tba_pvOldSigs = []; tba_pvCurObjs = []; tba_pvCurSigs = []; bi = -1; tba_pvFresh = true; }
    if (k == "f") { at = 0; note = lines.length + (lines.length == 1 ? " line, " : " lines, ") + boxes.length + (boxes.length == 1 ? " panel" : " panels"); }
    else if (tba_pvFresh && (k == "g" || k == "h")) {
      // the first line key after the selection changed: the first box whose words changed with the selection
      var bj = 0; var hit = -1;
      if (tba_pvOldObjs.length > 0) while (bj < boxes.length && hit < 0) {
        var oi = tba_pvOldObjs.indexOf(boxes[bj]); var sig = "";
        for (b2 in bx) if (b2[0] == boxes[bj]) sig = tba_pvSig(b2);
        if (oi < 0 || tba_pvOldSigs[oi] != sig) hit = bj;
        bj++;
      }
      if (hit >= 0) at = starts[hit];
      else if (bi >= 0) at = starts[bi] + (tba_pvLine < (bi + 1 < starts.length ? starts[bi + 1] : lines.length) - starts[bi] ? tba_pvLine : 0);
      else at = 0;
    }
    else {
      var cur = bi < 0 ? 0 : starts[bi] + tba_pvLine;
      if (bi >= 0 && cur >= (bi + 1 < starts.length ? starts[bi + 1] : lines.length)) cur = starts[bi];
      if (k == "h") { if (cur + 1 < lines.length) at = cur + 1; else { at = cur; note = "Last line"; } }
      else if (k == "g") { if (cur > 0) at = cur - 1; else { at = 0; note = "First line"; } }
      else if (k == "v") { var nb = bi < 0 ? 0 : bi + 1; if (nb < starts.length) at = starts[nb]; else { at = starts[starts.length - 1]; note = "Last panel"; } }
      else if (k == "c") { var pb = bi < 0 ? 0 : bi - 1; if (pb >= 0) at = starts[pb]; else { at = 0; note = "First panel"; } }
    }
    if (at < 0) at = 0;
    tba_pvFresh = false;
    var nbi = 0; var z = 0; while (z < starts.length) { if (starts[z] <= at) nbi = z; z++; }
    tba_pvBox = boxes[nbi]; tba_pvLine = at - starts[nbi];
    var rec = ["I", "review"];
    if (note != "") { rec.push("title"); rec.push(note); rec.push(""); }
    for (x in lines[at][1]) rec.push(x);
    if (k == "v" || k == "c") { rec.push("pos"); rec.push((nbi + 1) + "," + starts.length); rec.push(""); }
    r.push(rec);
    // after V or C, Home and End step through the panel they landed on, from its first line (just read)
    if (k == "v" || k == "c") { tba_prBoxes = [tba_pvBox]; tba_prAt = 0; tba_prFresh = false; }
  }
  r;
};
// ---- PANEL REVIEW AS THE GENERAL RULE (owner rulings 3b-1 and 3b-2, Q5b): Home and End step one line at a time
// through the panel beside the selection; Ctrl+Home and Ctrl+End jump to its top and bottom line. After every move
// of the selection the reading starts again from the top: the first Home or End reads the top line (on a screen in
// tba_panelAt, whose selection is itself one of the lines, it goes on from that line). V and C still
// move between all the panels of the screen; after them, Home and End step through the panel they landed on.
// What "the panel" is: on a screen with a reader of its own below (the battle status screen's fighter), that
// reader's lines; elsewhere the boxes whose words changed with the selection (a description, a skill's levels, an
// upgrade's detail), or on arriving at a screen every box it shows.
tba_panels = new haxe.ds.StringMap();
// a screen whose own selection is one of its panel's lines (the battle log): that line's index, so the first Home or
// End after the selection moved goes on from the line just said instead of starting again at the top
tba_panelAt = new haxe.ds.StringMap();
tba_prFresh = true; tba_prAt = -1; tba_prBoxes = null;
tba_attrWord = function(t) { var w = tba_trim(t); w.length > 1 ? w.charAt(0).toUpperCase() + w.substr(1).toLowerCase() : w; };
// The battle status screen: the hovered fighter's box read as that fighter's lines, in the order of ruling 3b-1:
// name and class, HP, MP, the nine attributes as "Power 208" (names and values are two separate groups of labels,
// paired by their order, never by where they are drawn: REVIEW_BUFFER_SIZING entry 1), the defences, then the
// Active Effects rows with their turns. A value the game draws green is "raised", pink "lowered" (against the
// fighter's base, BattleStatusState.updateAttribute); the asterisk is "at soft cap".
// S42, the creature type: the small picture the status screen draws in the fighter's box (a frame of
// battle_icons.png: human, undead, anomaly, beast, demon, mechanical, plant, each also as a boss version, and a
// plain boss mark). Drawn for heroes too (the Lich's is "undead"). Said as its word, only while it is drawn.
tba_stTypeFind = null;
tba_stTypeFind = function(o, d) {
  var r = "";
  if (o != null && d < 5) {
    if (!Std.is(o, tba_Label)) {
      var g = Reflect.field(o, "graphic"); var key = g == null ? null : Reflect.field(g, "key");
      if (key != null && Std.string(key).indexOf("battle_icons.png") >= 0 && Reflect.field(o, "visible") == true && Reflect.field(o, "exists") == true) {
        var an = Reflect.field(o, "animation"); var fn = an == null ? null : Reflect.getProperty(an, "frameName");
        if (fn != null && Std.string(fn) != "null") r = Std.string(fn);
      }
    }
    var ms = Reflect.field(o, "members");
    if (r == "" && ms != null) for (m in ms) if (r == "") r = tba_stTypeFind(m, d + 1);
  }
  r;
};
tba_stTypeWord = function(st) {
  var sc = st == null ? null : Reflect.field(st, "_statusChrome"); var fr = sc != null && sc.exists && sc.alive ? tba_stTypeFind(sc, 0) : ""; var r = "";
  if (fr != "") {
    var w = StringTools.replace(fr, ".png", ""); var boss = false;
    if (w == "boss") { w = ""; boss = true; }
    else if (w.length > 5 && w.substr(w.length - 5) == "_boss") { w = w.substr(0, w.length - 5); boss = true; }
    w = StringTools.replace(w, "_", " ");
    r = (w == "" ? "" : w.charAt(0).toUpperCase() + w.substr(1)) + (boss ? (w == "" ? "boss" : ", boss") : "");
  }
  r;
};
tba_panels.set("BattleStatusState", function(st) {
  var ls = tba_stLabels(st); var ch = st._selectedCharacter; var lines = [];
  if (ch != null && ch.isDummy == true) { var el = ["label", "empty slot", ""]; lines.push(el); }
  else if (ls.length >= 27) {
    var l0 = ["label", tba_lt(ls[0]), tba_li(ls[0])]; var tyw = tba_stTypeWord(st); if (tyw != "") { l0.push("state"); l0.push(tyw); l0.push(""); } lines.push(l0);
    var l1 = ["label", tba_lt(ls[1]) + " " + tba_lt(ls[2]), ""]; lines.push(l1);
    var l2 = ["label", tba_lt(ls[3]) + " " + tba_lt(ls[4]), ""]; lines.push(l2);
    var k = 0;
    while (k < 9) {
      var vl = ls[14 + k]; var v = tba_trim(tba_lt(vl)); var cap = v.indexOf("*") >= 0; v = StringTools.replace(v, "*", "");
      var ln = ["label", tba_attrWord(tba_lt(ls[5 + k])) + " " + v, ""];
      var col = vl.text == null ? 0 : (vl.text.color & 0xFFFFFF);
      if (col == 0x99FF9B) { ln.push("state"); ln.push("raised"); ln.push(""); }
      else if (col == 0xFF9E9E) { ln.push("state"); ln.push("lowered"); ln.push(""); }
      if (cap) { ln.push("state"); ln.push("at soft cap"); ln.push(""); }
      lines.push(ln); k++;
    }
    var dw = [["TGH DEF", "Toughness defence"], ["DSC DEF", "Discipline defence"]]; var j = 23;
    while (j + 1 < ls.length) { var dn = tba_trim(tba_lt(ls[j])); for (d in dw) if (dn == d[0]) dn = d[1]; var dl = ["label", dn + " " + tba_lt(ls[j + 1]), ""]; lines.push(dl); j += 2; }
    for (er in tba_stEffectRows(st, true)) { var fl = ["label", er, ""]; lines.push(fl); }
    if (tba_stEffectRows(st, false).length == 0) { var nl = ["label", "no effects", ""]; lines.push(nl); }
  }
  else for (l in ls) { var ol = ["label", tba_lt(l), tba_li(l)]; lines.push(ol); }
  lines.length == 0 ? null : lines;
});
// The mission map: the node under the game's cursor, in full (its words, the ways on, where it comes from and
// leads to), then the heroes and the counters the screen shows. Moving the cursor shows no box of words, so the
// node itself is the panel.
tba_panels.set("MapState", function(st) {
  var em = st.encounterMap; var n = em == null ? null : em.getEncounter(st.pointerX, st.pointerY); var lines = null;
  if (n != null) {
    lines = [];
    var l0 = []; tba_mapNodeParts(l0, st, n, "r"); tba_mapSectionPart(l0, em, n); lines.push(l0);
    var nc = n.children == null ? 0 : n.children.length;
    if (nc > 0) { var l1 = ["state", nc == 1 ? "1 way on" : nc + " ways on", ""]; lines.push(l1); }
    var from = []; if (n.parents != null) for (p in tba_byRow(n.parents, -99)) from.push(tba_mapShort(st, p));
    var to = []; if (n.children != null) for (c in tba_byRow(n.children, -99)) to.push(tba_mapShort(st, c));
    var l2 = ["text", from.length == 0 ? "Comes from nothing: the start of the map" : "Comes from: " + from.join("; "), ""]; lines.push(l2);
    var l3 = ["text", to.length == 0 ? "Leads nowhere: the end of the route" : "Leads to: " + to.join("; "), ""]; lines.push(l3);
    var hw = tba_mapHeroes(st); if (hw.length > 0) { var l4 = ["text", hw.join("; "), ""]; lines.push(l4); }
    var cw = tba_mapCounters(st, true); if (cw.length > 0) { var l5 = ["text", cw.join(", "), ""]; lines.push(l5); }
  }
  lines;
});
// A hero's status sheet: the whole screen is the panel (the inventory's "status menu"): the explanation of the
// attribute under the pointer, the sheet (name, class and era, description, HP, MP, XP, stamina, the nine
// attributes by rows), and the hero's story.
tba_panels.set("StatusMenuState", function(st) { var r = []; for (l in tba_pvLinesM(tba_pvBoxes(st), true)) r.push(l[1]); r.length == 0 ? null : r; });
// two boxes of the same kind (the game's own peers: the same class under the same kind of parent, and for a plain box the same size)
tba_prPeer = function(a, b) {
  var r = tba_cn(a) == tba_cn(b) && tba_cn(Reflect.field(a, "parent")) == tba_cn(Reflect.field(b, "parent"));
  if (r && tba_cn(a) == "timegame.ui.Chrome") r = Reflect.field(a, "setWidth") == Reflect.field(b, "setWidth") && Reflect.field(a, "setHeight") == Reflect.field(b, "setHeight");
  r;
};
// the box that holds a screen's own selection (not a menu's), or null
tba_under = function(o, box) { var p = o; var d = 0; var r = false; while (p != null && d < 10) { if (p == box) r = true; p = Reflect.field(p, "parent"); d++; } r; };
tba_prSelBox = function(st, bx) {
  var r = null;
  if (tba_focus == st && tba_item != null) for (b in bx) if (r == null && b[0] != st && (b[0] == tba_item || tba_under(tba_item, b[0]) || tba_under(b[0], tba_item))) r = b[0];
  r;
};
// the panel's lines now: a screen's own reader, else the boxes chosen for the general rule
tba_prPanelLines = function(st) {
  var f = tba_panels.get(tba_cn(st)); var lines = f == null ? null : f(st);
  if (lines == null) {
    var bx = tba_pvBoxes(st);
    if (tba_prBoxes == null) {
      var pick = [];
      // On a screen whose selection is itself a box (a hero's card, a status sheet's row): that box is the panel,
      // with the boxes that changed along with it (the sheet's explanation line), but not its peers (the card
      // the cursor left).
      // (a selection's own box of one or two lines, an upgrade's row, only repeats the selection's line)
      var sb = tba_prSelBox(st, bx); var sbBig = false;
      for (bs in bx) if (bs[0] == sb && tba_pvRows(bs[2]).length + bs[1].length >= 3) sbBig = true;
      if (sb != null && sbBig) pick.push(sb);
      // (a menu is a selection, not a panel: a menu left behind by the one the cursor went into is not "changed";
      // nor is a screen's instruction, "Select a target hero.", nor a box of the same kind as the selection's own
      // box, the card or row the cursor left. Just after arriving at a screen nothing has changed yet: every other
      // box counts.)
      var fresh = tba_pvOldObjs.length == 0;
      for (b0 in bx) {
        var oi = tba_pvOldObjs.indexOf(b0[0]); var om = Reflect.field(b0[0], "optionList");
        var instr = b0[1].length == 0 && b0[2].length == 1 && tba_pvIsText(b0[2][0]) && tba_isInstruction(tba_trim(tba_lt(b0[2][0])));
        var peer = sb != null && (b0[0] == sb || tba_prPeer(b0[0], sb));
        if ((om == null || om.length == 0) && !instr && !peer && b0[0] != st && pick.indexOf(b0[0]) < 0 && (fresh || oi < 0 || tba_pvOldSigs[oi] != tba_pvSig(b0))) pick.push(b0[0]);
      }
      if (pick.length == 0 && sb != null) pick.push(sb);
      if (pick.length == 0) for (b1 in bx) pick.push(b1[0]);
      tba_prBoxes = pick;
    }
    var use = []; for (b2 in bx) if (tba_prBoxes.indexOf(b2[0]) >= 0) use.push(b2);
    if (use.length == 0) use = bx;
    lines = []; for (pl in tba_pvLinesM(use, true)) lines.push(pl[1]);
  }
  lines;
};
// "<" the line before (Home), ">" the next line (End), "{" the top line (Ctrl+Home), "}" the bottom line (Ctrl+End)
tba_prKey = function(st, k) {
  var r = [];
  if (st != tba_pvFront) { tba_pvFront = st; tba_pvOldObjs = []; tba_pvOldSigs = []; tba_pvCurObjs = []; tba_pvCurSigs = []; tba_prFresh = true; }
  if (tba_prFresh) { tba_prFresh = false; tba_prAt = -1; tba_prBoxes = null; var pat = st == null ? null : tba_panelAt.get(tba_cn(st)); if (pat != null) tba_prAt = pat(st); }
  var lines = st == null ? [] : tba_prPanelLines(st); var n = lines.length;
  if (n == 0) r.push(["I", "key", "word", "Nothing to review here", ""]);
  else {
    var at = 0; var note = "";
    if (k == "{") at = 0;
    else if (k == "}") at = n - 1;
    else if (tba_prAt < 0) at = 0;
    else if (k == ">") { at = tba_prAt + 1; if (at >= n) { at = n - 1; note = "Bottom"; } }
    else { at = tba_prAt - 1; if (at < 0) { at = 0; note = "Top"; } }
    if (at >= n) at = n - 1;
    tba_prAt = at;
    var rec = ["I", "review"];
    if (note != "") { rec.push("state"); rec.push(note); rec.push(""); }
    for (x in lines[at]) rec.push(x);
    if ((k == "{" || k == "}") && lines[at].indexOf("pos") < 0) { rec.push("pos"); rec.push((at + 1) + "," + n); rec.push(""); }      // (a panel whose lines carry their own place: once)
    r.push(rec);
  }
  r;
};
// ---- result screens (game over, mission complete): what the screen shows is said once on arriving, line by
// line in the panel review's order, after the mod's own word for the screen (the game shows a picture)
tba_pvPage = function(title) {
  function(st) {
    var lines = tba_pvLines(tba_pvBoxes(st)); var res = null;
    if (lines.length > 0) {
      var recs = []; var head = ["Q", "page", "word", title, ""]; if (title != "") recs.push(head);
      // (a dialogue box on the screen is spoken by the dialogue reader already)
      // (and an item gain box says its own list with its message, and its buttons as the focus moves)
      for (ln in lines) if (!Std.is(ln[0], tba_Dialog) && tba_gainOf(ln[0]) == null && tba_cn(ln[0]) != "timegame.ui.ItemDialog") { var rec = ["Q", "page"]; for (x in ln[1]) rec.push(x); recs.push(rec); }
      res = [tba_cn(st) + "|" + title, recs];
    }
    res;
  };
};
tba_pages.set("DistortionDialogState", tba_pvPage(""));      // the distortion a map dialog adds: its name, whom it affects, what it does
tba_pages.set("GameOverState", tba_pvPage("Game over"));
tba_pages.set("timegame.city.GeodeRewardState", tba_pvPage(""));   // what the geode held (the boxes come after a timer, before Continue takes focus)
tba_pages.set("MissionCompleteState", tba_pvPage("Mission complete"));

// ---- THE BATTLE LOG (BattleLogState: "Battle Log" in the battle's action menu, in the box after a won battle, and
// after a defeat). The game builds it once on opening (BattleLogState.fillLog): one label per line in labelGroup, top
// to bottom: a skill used ("Wensho used Flurry on Acolyte A"), "took a turn.", each number with its causes, downed,
// died, revived, a free turn, a fighter joining, blocked, nullified. It opens scrolled to its end; Up and Down move
// its window 100 pixels (BattleLogState.update), and only when the log is taller than the window (624 pixels).
// So the screen's selection is the line at the game's scroll position, the top line in the window: said on opening,
// after "Battle Log, 12 lines", and again whenever Up or Down moves the window, with its place ("3 of 12"). Home and
// End step through every line from there, one at a time; Ctrl+Home and Ctrl+End go to the first and the last.
// (Until R-0.9 the log was a page, its turns read whole on opening.)
tba_logLabels = function(st) {
  var r = []; var lg = Reflect.field(st, "labelGroup");
  for (l in tba_kids(lg)) if (l != null && Std.is(l, tba_Label) && tba_has(l)) r.push(l);
  r;
};
tba_logNum = function(w) { var r = w != ""; for (i in 0...w.length) if ("0123456789".indexOf(w.charAt(i)) < 0) r = false; r; };
// the stretches of a line the game draws in its critical-hit colour: generateDamageLabel marks a critical amount
// with "|C|" (the format BattleLogState._critFormat) and FlxText.applyMarkup keeps each as a format range over the
// shown text. As [start, end, start, end, ...].
tba_logSpans = function(l) {
  var r = []; var ft = Reflect.field(l, "text"); var fr = ft == null ? null : Reflect.field(ft, "_formatRanges");
  if (fr != null) for (x in fr) if (x != null && Reflect.field(x, "range") != null) { r.push(x.range.start); r.push(x.range.end); }
  r;
};
tba_logInSpan = function(spans, at) {
  var r = false; var i = 0;
  while (i + 1 < spans.length) { if (at >= spans[i] && (at < spans[i + 1] || spans[i + 1] < 0)) r = true; i += 2; }
  r;
};
// one line as said: the game's own words. The causes it draws in brackets after a line's number ("Acolyte A took 165
// Physical damage! (Flurry 165)", "Zeke blocked 40 damage. (Block)") are said the way the battle stream says a
// cause, after a comma, in the mechanics table's cause words: "Acolyte A took 165 Physical damage, Flurry." A
// cause's amount is said only where it is not the line's own number (a number with several causes). An amount drawn
// in the critical-hit colour is "critical hit".
tba_logLine = function(l) {
  var raw = tba_lt(l); var t = tba_trim(raw); var lead = raw.length - StringTools.ltrim(raw).length; var r = t;
  var op = t.lastIndexOf(" ("); var head = op > 0 ? t.substr(0, op) : ""; var hl = head.charAt(head.length - 1);
  if (op > 0 && t.charAt(t.length - 1) == ")" && (hl == "!" || hl == ".")) {
    var body = head.substr(0, head.length - 1); var total = "";
    for (w in body.split(" ")) if (total == "" && tba_logNum(w)) total = w;
    var spans = tba_logSpans(l); var at = lead + op + 2; var ws = [];
    for (s in t.substr(op + 2, t.length - op - 3).split(", ")) {
      var sp = s.lastIndexOf(" "); var amt = sp > 0 ? s.substr(sp + 1) : ""; var nm = s;
      if (tba_logNum(amt)) nm = s.substr(0, sp); else amt = "";
      var cw = [tba_mechCause(tba_mech(nm), nm), amt, amt != "" && tba_logInSpan(spans, at + sp + 1)];
      ws.push(cw); at += s.length + 2;
    }
    var one = ws.length == 1 && (ws[0][1] == "" || ws[0][1] == total); var said = [];
    for (w2 in ws) said.push(w2[0] + (one || w2[1] == "" ? "" : " " + w2[1]) + (w2[2] == true ? (one ? ", critical hit" : " critical hit") : ""));
    r = body + ", " + said.join(", ") + ".";
  }
  r;
};
// the line at the game's scroll position: the first whose top is in the window (a label's y is where it is drawn in
// the world; the scroll area's camera shows from its scroll.y down)
tba_logAt = function(st, ls) {
  var bs = Reflect.field(st, "boxScroller"); var sc = bs == null ? null : Reflect.field(bs, "scroll");
  var sy = sc == null ? 0.0 : sc.y; var r = -1; var k = 0;
  for (l in ls) { if (r < 0 && l.y >= sy - 4) r = k; k++; }
  if (r < 0) r = ls.length - 1;
  r;
};
tba_screens.set("BattleLogState", function(st) {
  var ls = tba_logLabels(st); var n = ls.length; var r = null;
  if (n == 0 && Reflect.field(st, "labelGroup") != null) r = [st.labelGroup, [], -1, 0, null, null, ["word", "Empty", ""], null, "log|empty"];
  else if (n > 0) {
    var i = tba_logAt(st, ls); var t = tba_logLine(ls[i]);
    r = [ls[i], [], i, n, null, null, ["text", t, tba_li(ls[i])], null, "log|" + i + "|" + n + "|" + t];
  }
  r;
});
tba_stateContext.set("BattleLogState", function(st) { var n = tba_logLabels(st).length; n == 0 ? "Battle Log" : "Battle Log, " + n + (n == 1 ? " line" : " lines"); });
tba_panels.set("BattleLogState", function(st) {
  var ls = tba_logLabels(st); var lines = []; var k = 0;
  for (l in ls) {
    var ln = ["text", tba_logLine(l), tba_li(l)];
    if (ls.length > 1) { ln.push("pos"); ln.push((k + 1) + "," + ls.length); ln.push(""); }
    lines.push(ln); k++;
  }
  lines;
});
tba_panelAt.set("BattleLogState", function(st) { var ls = tba_logLabels(st); ls.length == 0 ? -1 : tba_logAt(st, ls); });
tba_pages.remove("BattleLogState");      // (the log was a page in core.hx until R-0.9: its entry goes, also when this file is reloaded alone)
//@PANEL_END
//@PANEL_END
//@PANEL_END
//@PANEL_END
//@PANEL_END
//@PANEL_END
"tba ok"
