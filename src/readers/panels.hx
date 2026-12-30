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
tba_pvFront = null; 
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
// ---- (2026-12-15, dev\PLAN_perf.md stage 4) A GROUP'S LOOSE LABELS, WALKED BY THE GROUP ITSELF. The battle screen keeps
// every effect picture it has played in two of its groups, each left there with exists false once it is over
// (BattleState.fxOverlayGroup: Living Snow's BlizzardShardSprite and GenericFXBurst; uiOverlayGroup: HealSparkle), so
// those groups grow all battle: 182 and 60 members after 4,500 records, 3 of them still existing (seen live, a muted
// test battle, 2026-12-15). The loose-label walk below looked at every one of them on each selection said, and that
// was the panel note his key_look rows saw grow through each battle while the menus stayed the same size. A member with
// exists false is never kept (tba_shown). The group's own walk over its existing members (FlxTypedGroup.forEachExists,
// the game's compiled Flixel code: the members in order, passing over null and exists false) hands the same test the
// same members in the same order, and the members that are over cost nothing. It is used only on a FlxTypedGroup
// whose length is its list's length, as forEachExists stops at the length; any other group is walked as before. (The
// same groups were walked again for each menu box not drawn in the screen: core.hx tba_groupHas, THE GROUPS INSIDE A GROUP.)
tba_pvLooseOne = function(m2, loose) {
  if (m2 != null && tba_shown(m2) && (Std.is(m2, tba_Label) || Std.is(m2, tba_FlxText)) && Reflect.field(m2, "parent") == null && tba_trim(tba_lt(m2)) != "" && Reflect.field(m2, "alpha") != 0) loose.push(m2);
  0;
};
tba_pvLooseIn = function(m, loose) {
  if (tba_FlxTypedGroup != null && Std.is(m, tba_FlxTypedGroup) && m.length == m.members.length) m.forEachExists(function(m2) { tba_pvLooseOne(m2, loose); }, false);
  else for (m2 in m.members) tba_pvLooseOne(m2, loose);
  0;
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
    else if (!Std.is(m, tba_UIElement) && Reflect.field(m, "members") != null && !Std.is(m, tba_FlxText)) tba_pvLooseIn(m, loose);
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
// a row as typed parts: a name and its value side by side are said together ("POW 12"); a dimmed option is "unavailable".
// (2026-12-04, audit C6) Only a name with a value is a pair: the left label ends with ":" or the right one is a bare value
// ("HP" and "623/623"), and the left one is not a value itself. Two headings ("Skill Types", "TARGET"), two options
// ("1x", "2x") or two fields ("XP 20/50", "Stamina 100%") were paired before. A greyed level line of the skill details box
// says "not reached" (audit C7, core.hx tba_lvNotReached), as its focus line does.
tba_pvPlain = function(it) { it != null && tba_pvIsText(it) && tba_li(it) == "" && tba_lt(it).indexOf("\n") < 0 && tba_lt(it).length <= 40; };
tba_pvRowParts = function(rec, row) {
  var i = 0;
  while (i < row.length) {
    var it = row[i]; var nx = i + 1 < row.length ? row[i + 1] : null; var paired = false;
    if (tba_pvPlain(it) && tba_pvPlain(nx)) {
      var pn = tba_trim(tba_ltx(it)); var pv = tba_trim(tba_ltx(nx));
      if (pn != "" && pv != "" && !tba_pvBareNum(pn) && (pn.charAt(pn.length - 1) == ":" || tba_pvBareNum(pv))) { rec.push("label"); rec.push(pn + " " + pv); rec.push(""); i += 2; paired = true; }
    }
    if (!paired) {
      if (tba_pvIsText(it)) { rec.push(row.length == 1 ? "text" : "label"); rec.push(tba_ltx(it) + tba_lvNotReached(it)); rec.push(tba_li(it)); if (Reflect.field(it, "enabled") == false && Reflect.field(it, "parent") != null && Reflect.field(it.parent, "optionList") != null && it.parent.optionList.indexOf(it) >= 0) { rec.push("state"); rec.push("unavailable"); rec.push(""); } }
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
    // (2026-12-04, audit C5) a hero's stat block (CompactStatusChrome: the Skills and Relics screens) is read by its
    // labels' order, as the battle status screen reads the same box (tba_csLines), never by where its labels are drawn
    var csl = []; if (tba_cn(b[0]) == "timegame.ui.CompactStatusChrome") for (x in b[2]) if (tba_pvIsText(x)) csl.push(x);
    var cs = csl.length >= 27 ? tba_csLines(csl) : null;
    // (2026-12-06, a player's report) the hero's skill point badge, drawn beside the hero's figure with its count
    // (CompactStatusChrome.new L215 to L219, a SkillPointIcon added outside the box's labels; SkillsMenuState
    // ._handleConfirmSelect L849 updates it when a point is spent): said after the name, "3 skill points to spend"
    if (cs != null) { var csp = tba_findClass(b[0], "timegame.ui.SkillPointIcon", 0); if (tba_spBadgeOn(csp)) { var spl = ["label", tba_spWords(csp, true), ""]; cs.insert(1, spl); } }
    if (cs != null) { for (cp in cs) { var cl = [b[0], cp]; lines.push(cl); } }
    // a relic loadout draws its relics as pictures only: its line names them as the loadout reader does (ui.hx)
    else if (tba_cn(b[0]) == "LoadoutChrome") { var lp = [b[0], tba_pvLoadout(b[0])]; lines.push(lp); }
    else {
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
    // (2026-12-06, item 27) a vendor's or gain box's description of an item that grants a skill: the skill in
    // brackets after the item's text, as the focus line says it (ui.hx tba_gsBoxWords)
    var gsb = tba_gsBoxWords(b[0]);
    if (gsb != "" && lines.length > 0 && lines[lines.length - 1][0] == b[0] && !tba_gsSaid(lines[lines.length - 1][1], gsb)) { var gp = lines[lines.length - 1][1]; gp.push("text"); gp.push(gsb); gp.push(""); }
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
// (2026-12-07, item 41) The level line keeps the pictures its text draws: a damage type is a picture inside
// the text ("Target takes same [Fire] damage when hit by [Physical] damage."), which the composer says as its word from
// the label's icons and their places (tba_li). The line was handed over without them, so the list said "Level 2, Target
// takes same damage when hit by damage." and "Level 2, Also deals damage." where End on the same box said "Fire" and
// "Physical". Each label's icons now go with the line, their places moved to where that label's words sit in it.
// (Batch 3 review, finding 1) A label's blanks are kept at both ends: a picture at its start or its end is drawn in
// those blanks ("SkillType.Sonic skills always critical hit", "Removes all SkillType.Debuff": 31 level texts in the hero
// kits start with a picture, more end with one), so trimming them moved the picture's place into the words before it
// ("Level Sonic 3, skills always critical hit.") or past the line's end (its word after the full stop). Only the full
// stop is taken off (tba_bldNoStop); the composer makes each run of blanks one space and drops a picture's padding before
// a comma or a stop (compose.cpp clean_game_text, steps 2 and 5).
tba_icShift = function(ics, by) {
  var r = [];
  if (ics != null && ics != "") for (e in ics.split(",")) { var at = e.indexOf("@"); var p = at < 0 ? null : Std.parseInt(e.substr(at + 1)); r.push(p == null || p < 0 ? e : e.substr(0, at) + "@" + Std.string(p + by)); }
  r.join(",");
};
tba_battleLevels = function(rec, st, c) {
  var b = Reg.getBattleState();
  if (b != null && st == b && c != null && (c == b.skillChrome || tba_isSubMenu(b, c))) for (ib in [b.infoChromeLv2, b.infoChromeLv3]) if (ib != null && ib.exists && ib.alive && ib.visible) {
    // (a level's own text may end in a full stop, Powerfist's "Deals 25% more damage in front row.": it is taken off
    // before the join adds one, which said "row.." and "row., not reached"; review 2026-12-05, B6)
    var t = tba_titleLabel(Reflect.field(ib, "smallTitle"));
    if (t != null) {
      var line = tba_trim(tba_lt(t)); var ics = []; var n = 0;
      for (l in tba_gather(ib, [], 0)) if (l != t) {
        var raw = tba_lt(l);
        line += ", "; var li = tba_icShift(tba_li(l), line.length); if (li != "") ics.push(li);
        line += tba_bldNoStop(raw); n++;
      }
      if (n > 0) { rec.push("panel"); rec.push(line + (tba_lvDim(ib) ? ", not reached" : "") + "."); rec.push(ics.join(",")); }
    }
  }
  0;
};
tba_pvSig = function(b) { var w = []; for (t in b[1]) w.push(tba_lt(t)); for (it in b[2]) w.push(tba_pvIsText(it) ? tba_lt(it) : Std.string(tba_frameOf(it))); w.join("|"); };
// (2026-12-04, audit C2) What each box held is kept per screen, not only for the front one: a tutorial page or any
// screen opened over this one and closed again gives its memory back, so the review after it is not a first arrival
// (the Skills screen's details box after its tutorial was 34 lines). Six screens are kept.
tba_pvMem = [];
tba_pvSwitch = function(st) {
  var keep = [];
  for (m in tba_pvMem) if (m[0] != tba_pvFront && m[0] != st) keep.push(m);
  if (tba_pvFront != null) { var e = [tba_pvFront, tba_pvOldObjs, tba_pvOldSigs, tba_pvCurObjs, tba_pvCurSigs]; keep.push(e); }
  while (keep.length > 6) keep.shift();
  tba_pvOldObjs = []; tba_pvOldSigs = []; tba_pvCurObjs = []; tba_pvCurSigs = [];
  for (m2 in tba_pvMem) if (m2[0] == st) { tba_pvOldObjs = m2[1]; tba_pvOldSigs = m2[2]; tba_pvCurObjs = m2[3]; tba_pvCurSigs = m2[4]; }
  tba_pvMem = keep; tba_pvFront = st;
  0;
};
// the words of the line said for the selection, for the review's order (audit C3): sync.hx sets tba_pvSaidRec to the
// focus record before calling tba_pvNote
tba_pvSaidRec = null; tba_pvSaid = "";
// called when the selection has just been spoken anew: remember what each box held at the selection before
tba_pvNote = function(st) {
  if (st != tba_pvFront) { tba_pvSwitch(st); }
  tba_pvOldObjs = tba_pvCurObjs; tba_pvOldSigs = tba_pvCurSigs;
  var objs = []; var sigs = [];
  for (b in tba_pvBoxes(st)) { objs.push(b[0]); sigs.push(tba_pvSig(b)); }
  tba_pvCurObjs = objs; tba_pvCurSigs = sigs; tba_prFresh = true;
  var sw = []; if (tba_pvSaidRec != null) { var si = 3; while (si < tba_pvSaidRec.length) { if (tba_pvSaidRec[si] != null) sw.push(Std.string(tba_pvSaidRec[si])); si += 3; } }
  tba_pvSaid = sw.join("|"); tba_pvSaidRec = null;
  0;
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
// The lines of a CompactStatusChrome (the battle status screen's fighter box, the Skills and Relics screens' hero box):
// its 27 labels in the game's order, name and class, HP and value, MP and value, the nine attribute names, the nine
// values, then the two defences. Names and values are paired by that order (REVIEW_BUFFER_SIZING entry 1). A value
// drawn green is "raised", pink "lowered" (BattleStatusState.updateAttribute; the Relics preview recolours the same
// way); the asterisk is "at soft cap". (2026-12-04: moved out of the battle status panel for every screen, audit C5;
// the defences said "defense" as the composer expands DEF elsewhere.)
tba_csLines = function(ls) {
  var lines = null;
  if (ls.length >= 27) {
    lines = [];
    var l0 = ["label", tba_lt(ls[0]), tba_li(ls[0])]; lines.push(l0);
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
    var dw = [["TGH DEF", "Toughness defense"], ["DSC DEF", "Discipline defense"]]; var j = 23;
    while (j + 1 < ls.length) { var dn = tba_trim(tba_lt(ls[j])); for (d in dw) if (dn == d[0]) dn = d[1]; var dl = ["label", dn + " " + tba_lt(ls[j + 1]), ""]; lines.push(dl); j += 2; }
  }
  lines;
};
// (2026-12-04, audit C10) In the Active Effects list the effect's own box comes first ("Scout Flag (from Iana)",
// "Speed increased."), one line per label, then the fighter's lines.
tba_panels.set("BattleStatusState", function(st) {
  var ls = tba_stLabels(st); var ch = st._selectedCharacter; var lines = [];
  var fc = tba_focusedChrome(st); var ttl = fc == null ? null : tba_titleLabel(Reflect.field(fc, "smallTitle")); if (fc != null && !tba_has(ttl)) ttl = tba_titleLabel(Reflect.field(fc, "title"));
  var eb = Reflect.field(st, "_effectInfoChrome");
  if (fc != null && tba_has(ttl) && tba_trim(tba_lt(ttl)) == "Active Effects" && eb != null && tba_pvChainShown(eb)) for (el0 in tba_gather(eb, [], 0)) { var et = tba_lt(el0); var ff = tba_fxFull(ch, tba_trim(et)); var ef = ["text", ff == tba_trim(et) ? et : ff, tba_li(el0)]; lines.push(ef); }
  var csl = ch != null && ch.isDummy == true ? null : tba_csLines(ls);
  if (ch != null && ch.isDummy == true) { var el = ["label", "empty slot", ""]; lines.push(el); }
  else if (csl != null) {
    var tyw = tba_stTypeWord(st); if (tyw != "") { csl[0].push("state"); csl[0].push(tyw); csl[0].push(""); }
    // (polish review 2026-12-10, item 29; owner: "Effects could indeed move up after HP/MP/class counters.") The name, HP
    // and MP, then the class counter as the unit's highlight line says it (review.hx: a hero's always, an enemy's only
    // while the game draws it), then the effects ("no effects" in their place when there are none), then the nine
    // attributes and the two defenses. The effects had come last, after thirteen lines.
    var ci = 0; while (ci < 3 && ci < csl.length) { lines.push(csl[ci]); ci++; }
    var bst = Reg.getBattleState(); var cws = [];
    if (bst != null && ch != null) {
      if (tba_teamOf(bst, ch) == 1) cws = tba_counterWords(bst, ch);
      else if (tba_teamOf(bst, ch) == 2) for (w2 in tba_counterWidgets(ch)) if (tba_groupHas(bst, w2, 3)) for (x in tba_widgetWords(w2)) cws.push(x);
    }
    if (cws.length > 0) { var cwl = ["label", cws.join(", "), ""]; lines.push(cwl); }
    for (er in tba_stEffectRows(st, true)) { var fl = ["label", er, ""]; lines.push(fl); }
    if (tba_stEffectRows(st, false).length == 0) { var nl = ["label", "no effects", ""]; lines.push(nl); }
    while (ci < csl.length) { lines.push(csl[ci]); ci++; }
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
    var l0 = []; tba_mapNodeParts(l0, st, n, "r", null); tba_mapSectionPart(l0, em, n); lines.push(l0);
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
// (2026-12-04, audit: Status sheet) The sheet is one box of 27 labels in the game's order (live: name, "Genius - Modern
// Era", the description, "HP", value, "MP", value, "XP 20/50", "Stamina 100%", the nine attribute names, the nine values).
// Said: name and class, HP, MP, XP, stamina, the nine attributes in that order (the battle status screen's order), the
// description, then the hero's story (its own box, over 200 characters). The explanation line is left out: each move
// of the pointer says it.
tba_panels.set("StatusMenuState", function(st) {
  var r = []; var sheet = null; var story = [];
  for (b in tba_pvBoxes(st)) {
    var ls = []; for (x in b[2]) if (tba_pvIsText(x)) ls.push(x);
    var hp = -1; var k = 0; for (l in ls) { if (hp < 0 && tba_trim(tba_lt(l)) == "HP") hp = k; k++; }
    if (sheet == null && ls.length >= 27 && hp >= 2 && hp + 24 <= ls.length) sheet = [ls, hp];
    else if (ls.length == 1 && tba_lt(ls[0]).length > 200) story.push(ls[0]);
  }
  if (sheet != null) {
    var ls2 = sheet[0]; var h = sheet[1];
    var l0 = ["label", tba_trim(tba_lt(ls2[0])) + ", " + tba_trim(tba_lt(ls2[1])), ""]; r.push(l0);
    var l1 = ["label", "HP " + tba_trim(tba_lt(ls2[h + 1])), ""]; r.push(l1);
    var l2 = ["label", "MP " + tba_trim(tba_lt(ls2[h + 3])), ""]; r.push(l2);
    var l3 = ["label", tba_lt(ls2[h + 4]), tba_li(ls2[h + 4])]; r.push(l3);
    var l4 = ["label", tba_lt(ls2[h + 5]), tba_li(ls2[h + 5])]; r.push(l4);
    var a = 0; while (a < 9) { var al = ["label", tba_attrWord(tba_lt(ls2[h + 6 + a])) + " " + tba_trim(tba_lt(ls2[h + 15 + a])), ""]; r.push(al); a++; }
    if (h >= 3) { var dl = ["text", tba_lt(ls2[2]), tba_li(ls2[2])]; r.push(dl); }
  }
  for (s in story) { var sl = ["text", tba_lt(s), tba_li(s)]; r.push(sl); }
  r.length == 0 ? null : r;
});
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
      // On a screen whose selection is itself a box (a hero's card, a status sheet's row): that box is the panel,
      // with the boxes that changed along with it (the sheet's explanation line), but not its peers (the card
      // the cursor left).
      // (a selection's own box of one or two lines, an upgrade's row, only repeats the selection's line)
      var sb = tba_prSelBox(st, bx); var sbBig = false;
      for (bs in bx) if (bs[0] == sb && tba_pvRows(bs[2]).length + bs[1].length >= 3) sbBig = true;
      // (a menu is a selection, not a panel: a menu left behind by the one the cursor went into is not "changed";
      // nor is a screen's instruction, "Select a target hero.", nor a box of the same kind as the selection's own
      // box, the card or row the cursor left. Just after arriving at a screen nothing has changed yet: every other
      // box counts.)
      // (2026-12-04, the audit) Ordered in three groups: boxes with words the line just said did not hold, then boxes
      // it said whole (C3: the help line, the selection's own row), then on arriving the standing boxes (C2: the hero's
      // stat block, the counters). The list of items a gain box shows is content though it is a list (C8: the
      // victory's recovered items). When nothing changed, the panel is the selection's own box, or the box the
      // screen's pointer is on, or nothing: never every box of the screen (C1).
      var fresh = tba_pvOldObjs.length == 0; var news = []; var said = []; var stand = [];
      var cands = []; if (sb != null && sbBig) cands.push(sb);
      for (b0 in bx) {
        var oi = tba_pvOldObjs.indexOf(b0[0]); var om = Reflect.field(b0[0], "optionList");
        var gainList = om != null && om.length > 0 && tba_gainOf(b0[0]) != null;
        var instr = b0[1].length == 0 && b0[2].length == 1 && tba_pvIsText(b0[2][0]) && tba_isInstruction(tba_trim(tba_lt(b0[2][0])));
        var peer = sb != null && (b0[0] == sb || tba_prPeer(b0[0], sb));
        if ((om == null || om.length == 0 || gainList) && !instr && !peer && b0[0] != st && cands.indexOf(b0[0]) < 0 && (fresh || oi < 0 || tba_pvOldSigs[oi] != tba_pvSig(b0))) cands.push(b0[0]);
      }
      for (cb in cands) for (b3 in bx) if (b3[0] == cb) {
        if (tba_pvStanding(cb)) stand.push(cb);
        else if (tba_pvCovered(b3)) said.push(cb);
        else news.push(cb);
      }
      // (built by pushes: live 2026-12-04, an object pushed onto a concat of empty arrays came back empty)
      var pick = []; for (g1 in news) pick.push(g1); for (g2 in said) pick.push(g2); for (g3 in stand) pick.push(g3);
      if (pick.length == 0) {
        if (sb != null) pick.push(sb);
        else { var pb = tba_pvPointedBox(st, bx); if (pb != null) pick.push(pb); }
        // (live 2026-12-04: between two empty relic slots nothing changes) then the screen's standing boxes, never its menus
        for (b4 in bx) if (b4[0] != st && tba_pvStanding(b4[0]) && pick.indexOf(b4[0]) < 0) pick.push(b4[0]);
      }
      tba_prBoxes = pick;
    }
    var use = []; for (pk in tba_prBoxes) for (b2 in bx) if (b2[0] == pk) use.push(b2);
    lines = []; for (pl in tba_pvLinesM(use, true)) lines.push(pl[1]);
  }
  tba_gsPanel(st, lines);      // (2026-12-06, item 27, ui.hx) a skill the focused list's item grants, last, unless a line says it
  lines;
};
// "<" the line before (Home), ">" the next line (End), "{" the top line (Ctrl+Home), "}" the bottom line (Ctrl+End)
tba_prKey = function(st, k) {
  var r = [];
  if (st != tba_pvFront) { tba_pvSwitch(st); tba_prFresh = true; }      // (2026-12-04, audit C2: the screen's memory is kept, not cleared)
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
    tba_dsPanelStep(st, at);      // (2026-12-08) in battle, X then describes the unit of the line read (describe.hx)
    var rec = ["I", "review"];
    if (note != "") { rec.push("word"); rec.push(note); rec.push(""); }      // (2026-12-04, audit C11: always its own sentence, "Bottom. Ok")
    for (x in lines[at]) rec.push(x);
    if ((k == "{" || k == "}") && lines[at].indexOf("pos") < 0) { rec.push("pos"); rec.push((at + 1) + "," + n); rec.push(""); }      // (a panel whose lines carry their own place: once)
    r.push(rec);
  }
  r;
};

// =====================================================================================================
// PANEL FIXES (2026-12-04): the panel audit (dev\PANEL_AUDIT_2026-12-04.md) and the owner's rulings on it. The general
// rule's helpers (C1 to C3), then a panel of its own for each screen the general rule read badly.
// =====================================================================================================
// a box that stands on the screen whatever the selection: the hero's stat block, a counter (said last, audit C2)
tba_pvStanding = function(o) { var n = tba_cn(o); n == "timegame.ui.CompactStatusChrome" || n == "timegame.ui.SupplyChrome" || n == "timegame.ui.BookChrome" || n == "LoadoutChrome"; };
// every word of the box was in the line just said for the selection (audit C3)
tba_pvCovered = function(b) {
  var n = 0; var all = tba_pvSaid != "";
  for (t in b[1]) { var tt = tba_trim(tba_lt(t)); if (tt != "") { n++; if (tba_pvSaid.indexOf(tt) < 0) all = false; } }
  for (it in b[2]) if (tba_pvIsText(it)) { var t2 = tba_trim(tba_lt(it)); if (t2 != "") { n++; if (tba_pvSaid.indexOf(t2) < 0) all = false; } }
  n > 0 && all;
};
// the smallest box the screen's own pointer is on, or null (audit C1: what the review falls back to)
tba_pvPointedBox = function(st, bx) {
  var ptr = st == null ? null : tba_statePointer(st); var r = null; var ra = 0.0;
  if (ptr != null) {
    var px = ptr.pointingAt.x; var py = ptr.pointingAt.y;
    for (b in bx) {
      var o = b[0]; var w = Reflect.field(o, "setWidth"); var h = Reflect.field(o, "setHeight");
      if (o != st && w != null && h != null && w > 0 && h > 0 && px >= o.x - 4 && px <= o.x + w + 4 && py >= o.y - 4 && py <= o.y + h + 4) { var a = w * h; if (r == null || a < ra) { r = o; ra = a; } }
    }
  }
  r;
};
// a relic loadout's line: "Loadout 2, equipped: Sol, Ward Stone" (the names as ui.hx's loadout reader makes them)
tba_pvLoadout = function(lc) {
  var tl = tba_titleLabel(Reflect.field(lc, "smallTitle")); var names = []; var gl = Reflect.field(lc, "gemList");
  if (gl != null) for (g in gl) if (g != null && Std.string(g) != "" && Std.string(g) != "null") names.push(tba_uiGemName(Std.string(g)));
  var eq = (tl != null && Reflect.field(tl, "highlighted") == true) || Reflect.field(lc, "highlighted") == true;
  var r = ["label", (tba_has(tl) ? tba_trim(tba_lt(tl)) : "Loadout") + (eq ? ", equipped" : "") + ": " + (names.length == 0 ? "no relics" : names.join(", ")), ""]; r;
};
// a line of one text part
tba_pvT = function(t, icons) { var r = ["text", t, icons == null ? "" : icons]; r; };
tba_pvL = function(t) { var r = ["label", t, ""]; r; };
tba_pvLabelLines = function(o) { var r = []; for (l in tba_gather(o, [], 0)) r.push(tba_pvT(tba_lt(l), tba_li(l))); r; };

// ---- THE SKILLS SCREEN (owner rulings 1 and 2, 2026-12-04). SkillsMenuState.create builds a details box
// (SkillMenuMoreInfo) for every skill when the screen opens (SkillsMenuState.hx lines 121 to 136), kept hidden until the
// skill is selected; each holds the level texts in level2BonusDescription and level3BonusDescription, greyed with
// Label.disable while that level is not reached (SkillMenuMoreInfo.new lines 85 to 108), or the label "This skill cannot
// be trained." (line 29) for a skill that has no levels. The skill's description is the first of its three description
// texts (Skill.getDescription, Skill.hx line 1012: description[0]; the level 2 and 3 texts are description[1] and [2]), so
// level 1 has no words of its own: its line is "Level 1, reached".
tba_skBoxes = function(st) { var r = []; var a = Reflect.field(st, "_skillMoreInfoChromes"); if (a != null) for (m in a) if (m != null) r.push(m); r; };
// (2026-12-05, a player's report after 0.9.5) A skill that opens a sub-menu (the Pirate's Swordplay and Gunplay, the
// Monk's Four Pillars) offers its sub-skills under Train on the skill's option menu, and each opens a details box of the
// same class kept apart, in _subskillMoreInfoChromes (an ObjectMap keyed by the sub-skill), live 2026-12-05: Disarm's
// box under Swordplay, "LV 2", "Also deals Stun damage", "LV 3", "Lasts 3 turns", its Level Up unavailable with the
// help line "This skill is leveled up by training its parent skill." These boxes are read as the skill's own boxes are.
tba_skSubBoxes = function(st) { var r = []; var a = Reflect.field(st, "_subskillMoreInfoChromes"); if (a != null) for (k in a.keys()) { var m = a.get(k); if (m != null) r.push(m); } r; };
tba_skShown = function(st) { var r = null; for (m in tba_skBoxes(st)) if (r == null && m.exists == true && tba_pvChainShown(m)) r = m; if (r == null) for (m2 in tba_skSubBoxes(st)) if (r == null && m2.exists == true && tba_pvChainShown(m2)) r = m2; r; };
// the hidden box of the row under the pointer (matched by the row's skill; failing that, by its place)
tba_skRowBox = function(st) {
  var rows = Reflect.field(st, "_skillChromes"); var i = Reflect.field(st, "_pointerIndex"); var r = null;
  if (rows != null && i != null && i >= 0 && i < rows.length && rows[i] != null) {
    var sk = Reflect.field(rows[i], "skill"); var bs = tba_skBoxes(st);
    if (sk != null) for (m in bs) if (r == null && Reflect.field(m, "skill") == sk) r = m;
    if (r == null && sk == null && i < bs.length) r = bs[i];
  }
  r;
};
tba_skLevel = function(m) { var sk = Reflect.field(m, "skill"); var lv = sk == null ? null : Reflect.getProperty(sk, "level"); lv == null ? 0 : lv; };
tba_skName = function(m) { var sk = Reflect.field(m, "skill"); sk == null ? "" : Std.string(sk.get_name()); };
// (live 2026-12-04: a skill with no levels, Transform, keeps "This skill cannot be trained." in level2BonusDescription;
// only a trainable skill has the "LV 2" label)
tba_skTrainable = function(m) { var l = m == null ? null : Reflect.field(m, "level2BonusLabel"); tba_has(l) && StringTools.startsWith(tba_trim(tba_lt(l)), "LV"); };
// "Level 2: Also deals Stun damage, not reached": the level's line as the box draws it, and whether it is reached (the
// box's own grey, Label.disable, set by the game from the skill's level)
tba_skLvLine = function(n, lab) {
  var j = tba_joinIcons("Level " + n + ": ", [[tba_bldNoStop(tba_lt(lab)), tba_li(lab)], [Reflect.field(lab, "enabled") == false ? "not reached" : "reached", ""]], ", ");
  tba_pvT(j[0], j[1]);
};
tba_skLevelLines = function(m) {
  var r = []; var l2 = Reflect.field(m, "level2BonusDescription"); var l3 = Reflect.field(m, "level3BonusDescription");
  if (tba_skTrainable(m)) {
    r.push(tba_pvT("Level 1, " + (tba_skLevel(m) >= 1 ? "reached." : "not reached."), ""));
    if (tba_has(l2)) r.push(tba_skLvLine(2, l2));
    if (tba_has(l3)) r.push(tba_skLvLine(3, l3));
  }
  // a skill with no levels: the box's own words for it ("This skill cannot be trained.")
  else for (k in tba_kids(m)) if (Std.is(k, tba_Label) && StringTools.startsWith(tba_trim(tba_lt(k)), "This skill")) r.push(tba_pvT(tba_lt(k), tba_li(k)));
  r;
};
// "Fire Blast, level 1 to 2: Also deals Stun damage" (what the next level gives), or "Fire Blast, level 3 of 3"
tba_skSummary = function(m) {
  var lv = tba_skLevel(m); var nm = tba_skName(m); var r = null;
  if (tba_skTrainable(m) && lv >= 1 && lv < 3) {
    var lab = Reflect.field(m, lv == 1 ? "level2BonusDescription" : "level3BonusDescription");
    if (tba_has(lab)) { var j = tba_joinIcons(nm + ", level " + lv + " to " + (lv + 1) + ": ", [[tba_bldNoStop(tba_lt(lab)), tba_li(lab)]], ""); r = tba_pvT(j[0], j[1]); }
  }
  if (r == null) r = tba_pvT(nm + ", level " + lv + (tba_skTrainable(m) ? " of 3" : ""), "");
  r;
};
// the box's target word ("PARTY", "MELEE": the label after "TARGET") and its type names (the labels after "Skill Types")
tba_skTarget = function(m) {
  var r = ""; var seen = false;
  for (k in tba_kids(m)) if (Std.is(k, tba_Label)) { var t = tba_trim(tba_lt(k)); if (seen && r == "") { if (t != "Skill Types") r = t.toLowerCase(); seen = false; } if (t == "TARGET") seen = true; }
  r;
};
tba_skTypes = function(m) {
  var r = []; var on = false;
  for (k in tba_kids(m)) if (Std.is(k, tba_Label)) { var t = tba_trim(tba_lt(k)); if (t == "Skill Types") on = true; else if (t == "Level Up Bonus" || StringTools.startsWith(t, "This skill") || StringTools.startsWith(t, "LV ")) on = false; else if (on && t != "") r.push(t); }
  r;
};

// ---- THE TARGET LINE (owner rulings of 2026-12-04; dev\TARGET_WORDING_SPEC.md and TARGET_SHAPES.md). The details box
// draws the skill's target shape as a grid of 15 cells (TargetShapeGrid, built from the skill's getTargetShape() at its
// current level, TargetShapeGrid.new line 28) beside the target word. The line is "Target: <game word>, <who>, <shape>":
// the game's word lowercased as before, who that word picks on the skill's side, and the owner's word for the pattern.
// SELF on a single cell is "Target: self" (the single cell is the user). A passive has no target word in its box
// (SkillMenuMoreInfo.new line 58), so it gets no line (owner ruling). Cell i is column i div 5 (the row in front of the
// target, the target's row, the row behind) and line i mod 5; an enemy-side skill's grid is drawn mirrored (columns
// 0 to 4 and 10 to 14 swapped, TargetShapeGrid.setPosition), so the patterns are matched both ways round.
tba_shpPatterns = [
  ["single", "000000010000000"],
  ["all", "111111111111111"],
  ["area", "001000111000100"],
  ["row", "000001111100000"],
  ["line", "001000010000100"],
  ["all others", "111111101111111"],
  ["adjacent", "001000101000100"],
  ["spread", "011101111100000"]
];
// "000000010000000" from the array (a lit cell holds 1, TargetShapeGrid.new lines 15 and 16)
tba_shpCells = function(a) { var s = ""; if (a != null) for (v in a) s += (v == 1 ? "1" : "0"); s; };
// the pattern's name, or "" for one that matches none of the eight
tba_shpName = function(s) {
  var r = "";
  if (s.length == 15) {
    var mir = s.substr(10, 5) + s.substr(5, 5) + s.substr(0, 5);
    for (p in tba_shpPatterns) if (r == "" && (p[1] == s || p[1] == mir)) r = p[0];
  }
  r;
};
// the shape word: a row centred by PARTY is always the front row; Shotgun Blast's spread hits the front row
tba_shpWord = function(nm, w) { var r = nm; if (nm == "row" && w == "party") r = "front row"; if (nm == "spread") r = "front row"; r; };
// who the word picks on that side: MELEE on the party side is an adjacent ally (Skill.getAvailableTargets lines 2064 to
// 2074); PARTY and SELF pick no one, so plural
tba_shpWho = function(w, en) {
  var r = "";
  if (w == "melee") r = en ? "enemy" : "adjacent ally";
  else if (w == "any") r = en ? "enemy" : "ally";
  else if (w == "party" || w == "self") r = en ? "enemies" : "allies";
  r;
};
// The owner's added words (ruling 4): fixed per skill class, the same at every level. A level text reaches places outside
// the drawn shape, or the description says the hits fall at random.
tba_shpAdds = new haxe.ds.StringMap();
for (sa in ["timegame.skills.HealingWord", "timegame.skills.DarkFlame", "timegame.skills.defend.KineticBarrier", "timegame.skills.ThrowSkull", "timegame.skills.fight.IonBlast"]) tba_shpAdds.set(sa, "level 2 adds targets");
for (sa in ["timegame.skills.fight.Powerfist", "timegame.skills.fight.Lunge", "timegame.skills.FireBlast", "timegame.skills.Terrify", "timegame.skills.fight.Dazzle", "timegame.skills.Crucifix", "timegame.skills.BreakIce", "timegame.skills.Flame", "timegame.skills.Shock", "timegame.skills.WhipShot"]) tba_shpAdds.set(sa, "level 3 adds targets");
// (Whip Shot, live 2026-12-04: its level 3 "66% of damage to back row target" lands on the enemy that stood behind the
// target and is swapped forward: "Blue Blob C takes 123, critical hit, Whip Shot", owner ruling 5)
for (sa in ["timegame.skills.AirStrike", "timegame.skills.Blizzard", "timegame.skills.FanOfBlades", "timegame.skills.GuitarSolo", "timegame.skills.fight.MissilePod", "timegame.skills.Piegun"]) tba_shpAdds.set(sa, "at random");
// a shape that matches none of the eight: the line says so ("shape unknown", no guessed word) and the log gets one note
// per skill class and pattern (sync.hx flushes tba_shpNotes into the log)
tba_shpNotes = []; tba_shpNoted = [];
tba_skTargetLine = function(m) {
  var w = tba_skTarget(m); var r = "";
  if (w != "") {
    var sk = Reflect.field(m, "skill");
    var cells = sk == null ? "" : tba_shpCells(sk.getTargetShape());
    var nm = tba_shpName(cells);
    var who = tba_shpWho(w, sk != null && Reflect.field(sk, "targetsEnemy") == true);
    var head = "Target: " + w + (who == "" ? "" : ", " + who);
    if (nm == "single" && w == "self") r = "Target: self";
    else if (nm == "") {
      r = head + ", shape unknown";
      var key = tba_cn(sk) + " " + cells;
      if (tba_shpNoted.indexOf(key) < 0) { tba_shpNoted.push(key); tba_shpNotes.push("target shape matches no pattern: " + key + " (" + tba_skName(m) + ", level " + tba_skLevel(m) + ", word " + w + ")"); }
    }
    else {
      r = head + ", " + tba_shpWord(nm, w);
      var add = sk == null ? null : tba_shpAdds.get(tba_cn(sk));
      if (add != null) r += ", " + add;
    }
  }
  r;
};
// the skill row's panel (ruling 1): the description, then levels 1, 2 and 3 with "reached" or "not reached"; nothing else
tba_skRowLines = function(st, m) {
  var r = []; var d = Reflect.field(st, "_descriptionText");
  if (tba_has(d)) r.push(tba_pvT(tba_lt(d), tba_li(d)));
  if (m != null) for (x in tba_skLevelLines(m)) r.push(x);
  r;
};
// the open details box's panel: the skill and its level (on the book list and Confirm: what the next level gives), the
// target line (ruling 3, 2026-12-04: directly under it, as the game builds TARGET before the level texts,
// SkillMenuMoreInfo.new lines 57 and 58 against 85 to 108), the game's reason when Level Up cannot be chosen, the levels,
// the types, the description
tba_skGeneric = ["Level up this skill.", "Select a skill book to use for level up.", "Confirm level up?"];
tba_skBoxLines = function(st, m, toNext) {
  var r = [];
  r.push(toNext ? tba_skSummary(m) : tba_pvT(tba_skName(m) + ", level " + tba_skLevel(m) + (tba_skTrainable(m) ? " of 3" : ""), ""));
  var tl = tba_skTargetLine(m); if (tl != "") r.push(tba_pvT(tl, ""));
  var ht = Reflect.field(st, "helpText");
  if (tba_has(ht) && tba_skGeneric.indexOf(tba_trim(tba_lt(ht))) < 0) r.push(tba_pvT(tba_lt(ht), tba_li(ht)));
  for (x in tba_skLevelLines(m)) r.push(x);
  var ty = tba_skTypes(m); if (ty.length > 0) r.push(tba_pvT("Types: " + ty.join(", "), ""));
  var d = Reflect.field(st, "_descriptionText"); if (tba_has(d)) r.push(tba_pvT(tba_lt(d), tba_li(d)));
  r;
};
tba_panels.set("SkillsMenuState", function(st) {
  var m = tba_skShown(st); var c = tba_focusedChrome(st); var lines = null;
  if (m != null) lines = tba_skBoxLines(st, m, c != null && (c == Reflect.field(m, "skillBookChrome") || c == Reflect.field(st, "confirmChrome")));
  else if (c == null || c == Reflect.field(st, "_skillOptionChrome")) lines = tba_skRowLines(st, tba_skRowBox(st));
  lines;
});
// (polish review 2026-12-10, item 25) a skill row's level lines, in the battle list's form (tba_battleLevels): levels 2 and
// 3 of a skill that can be trained, each "Level 2, <the level's text>." with ", not reached" while the box draws it grey;
// as parts, "panel" (setting panel_auto). Level 1 is left out, as the battle list leaves it out.
tba_skRowLevels = function(m) {
  var r = [];
  if (m != null && tba_skTrainable(m)) for (n in [2, 3]) {
    var lab = Reflect.field(m, "level" + n + "BonusDescription");
    if (tba_has(lab)) {
      var line = "Level " + n + ", "; var li = tba_icShift(tba_li(lab), line.length);
      line += tba_bldNoStop(tba_lt(lab));
      r.push("panel"); r.push(line + (Reflect.field(lab, "enabled") == false ? ", not reached" : "") + "."); r.push(li);
    }
  }
  r;
};
// The skill row's focus line: the level badge as "level 1 of 3" for a skill that can be trained (as building upgrades
// say their pips), and the MP cost as "48 MP". The row's words and its key are otherwise the general pointer reader's.
// (2026-12-06, item 31) Arriving at the screen, the hero's skill points first, once (ui.hx tba_spArrival).
tba_screens.set("SkillsMenuState", function(st) {
  var d = tba_pointed(st); var r = d;
  if (d != null && d[0] != null && d.length < 7) r = [d[0], d[1], d[2], d[3], d[4], null, null, tba_spArrival(st)];
  if (d != null && d[0] != null && d.length < 7 && tba_cn(d[0]) == "timegame.ui.SkillMenuGroup") {
    var parts = []; var key = tba_boxParts(parts, d[0]); var m = tba_skRowBox(st); var tr = tba_skTrainable(m);
    var out = []; var k = 0;
    while (k + 2 < parts.length) {
      var tx = parts[k + 1] == null ? "" : Std.string(parts[k + 1]);
      if (parts[k] == "icon" && tx.indexOf("level_") == 0 && tx.indexOf("_building") < 0) { out.push("state"); out.push("level " + StringTools.replace(tx.substr(6), ".png", "") + (tr ? " of 3" : "")); out.push(""); }
      else if (tba_trim(tx) == "MP COST" && k + 4 < parts.length && tba_pvBareNum(Std.string(parts[k + 4]))) { out.push("text"); out.push(tba_trim(Std.string(parts[k + 4])) + " MP"); out.push(""); k += 3; }
      else { out.push(parts[k]); out.push(parts[k + 1]); out.push(parts[k + 2]); }
      k += 3;
    }
    // (polish review 2026-12-10, item 19) the skill's description, the box beside the list (_descriptionText, set by
    // SkillsMenuState._positionPointer for a row with a skill), is part of the row's line as a panel (setting panel_auto),
    // no longer a help line taken as heard after its first saying (tba_helpBoxes leaves its box out here): an edge
    // repeat, a return from the option menu or the details box, and a row after an empty slot say it again. An empty
    // slot ("NO SKILL") has none: the game leaves the last skill's words in the box there, so nothing is read from it.
    // (item 25) Then the levels 2 and 3, as the battle list says them on a skill's row (tba_battleLevels): "Level 2,
    // Damage increased by 15%, not reached."
    var dsc = Reflect.field(st, "_descriptionText"); var key2 = "";
    if (Reflect.field(d[0], "skill") != null) {
      if (tba_has(dsc)) { out.push("panel"); out.push(tba_lt(dsc)); out.push(tba_li(dsc)); key2 += "|" + tba_lt(dsc); }
      for (lp in tba_skRowLevels(m)) { out.push(lp); key2 += "|" + Std.string(lp); }
    }
    r = [d[0], d[1], d[2], d[3], d[4], null, out, tba_spArrival(st), key + d[2] + "|" + d[3] + key2];
  }
  r;
});
// The focus line inside the details box, as a list of parts (empty for none). Entering its Level Up option: the level
// lines, levels 2 and 3 each with "reached" or "not reached", in place of the box's labels said as headings ("Level Up.
// Level 2: Also deals Stun damage, not reached. Level 3: Lasts 3 turns, not reached. Level up this skill."). (2026-12-05,
// a player's report after 0.9.5: with only the next level said, a level already reached, or level 3 while at level 1,
// could not be heard on entering, as it could before; and a sub-skill's box said none at all.) A skill that cannot be
// trained keeps its name and level. Confirm: the skill, the level and the book, the one the game highlighted when it was
// chosen (_handleBookSelection, line 271).
tba_skFocusPart = function(st, c, entering) {
  var r = [];
  if (st != null && tba_cn(st) == "SkillsMenuState") {
    var m = tba_skShown(st);
    if (m != null && c == Reflect.field(st, "confirmChrome")) {
      var bk = Reflect.field(m, "skillBookChrome"); var bn = "";
      if (bk != null) for (o in bk.optionList) if (bn == "" && Reflect.field(o, "highlighted") == true) bn = tba_trim(tba_lt(o));
      for (x in tba_pvT(tba_skName(m) + " to level " + (tba_skLevel(m) + 1) + (bn == "" ? "" : ", using " + bn), "")) r.push(x);
    }
    else if (m != null && entering && Reflect.field(c, "parent") == m && c != Reflect.field(m, "skillBookChrome")) {
      if (tba_skTrainable(m)) {
        var l2 = Reflect.field(m, "level2BonusDescription"); var l3 = Reflect.field(m, "level3BonusDescription");
        if (tba_has(l2)) for (x in tba_skLvLine(2, l2)) r.push(x);
        if (tba_has(l3)) for (x in tba_skLvLine(3, l3)) r.push(x);
      }
      else for (x in tba_skSummary(m)) r.push(x);
    }
  }
  r;
};
// A level bought (ruling 2): in the frame Confirm is chosen the game raises the skill's level (SkillsMenuState
// ._handleConfirmSelect, from line 794) and gives the Level Up option the selection again. Every look at the Skills
// screen compares each skill's level with the last look's (the method of building upgrades, core.hx tba_bldBought; no
// timer): a level that went up was bought in that frame. Said once, "Reached level 2."; the Level Up option the
// selection returns to is then taken as said (tba_skAdopt, core.hx), so the box is not read again.
tba_skSt = null; tba_skLv = []; tba_skAdopt = false;
tba_skBought = function(out, st) {
  var got = false;
  if (st != null && tba_cn(st) == "SkillsMenuState") {
    var now = []; for (m in tba_skBoxes(st)) { var e = [m, tba_skLevel(m)]; now.push(e); }
    if (st == tba_skSt) for (e2 in now) for (o in tba_skLv) if (!got && o[0] == e2[0] && e2[1] > o[1]) {
      // (polish review 2026-12-10, item 31) the skill named: "Support reached level 2."
      var skn = tba_trim(tba_skName(e2[0])); var rec = ["I", "focus", "word", (skn == "" || skn == "null" ? "Reached" : skn + " reached") + " level " + e2[1], ""]; out.push(rec); got = true; tba_skAdopt = true;
    }
    tba_skSt = st; tba_skLv = now;
  }
  got;
};
tba_skLvMenu = function(st, c) { var m = st == null || tba_cn(st) != "SkillsMenuState" ? null : tba_skShown(st); m != null && c != null && Reflect.field(c, "parent") == m && c != Reflect.field(m, "skillBookChrome"); };

// ---- BATTLE (audit C9, C10 and the reward boxes): the action menu reads the allies as the quick check says them
// (keys A to F: names, health, states, summons, counters, effect names) and the speed; a target menu reads each fighter
// the skill reaches (the game draws its hit chance beside each, _sprite.battleHitChance), the chosen one first, then the
// skill's description; the recovered items after a win read the message and each item; the reward choice reads the
// selected card. Other battle menus keep the general rule (the description and the Level boxes).
tba_bpFighter = function(b, f) {
  var rec = ["label", tba_name(f), ""]; var hasHp = false;
  var en = tba_fxRowNames(f);      // (item 49 (1): the records, review.hx tba_fxRows)
  for (h in tba_hitWordsBeside(f, en)) { rec.push("state"); rec.push(h); rec.push(""); if (h.substr(0, 3) == "HP:") hasHp = true; }      // (live rerun of batch 3: a drawn resist count left to the effects below, core.hx)
  if (!hasHp) tba_qcHealth(rec, b, f);
  tba_stateParts(rec, f);
  rec.push("state"); rec.push(en.length > 0 ? "effects: " + en.join(", ") : "no effects"); rec.push("");
  rec;
};
// (2026-12-06, item 29; R15, a player's request: "can we pull effects into the enemy and hero panel/buffer?") Each effect of
// the fighter, one line each after the fighter's line, with the game's own sentence for it: the words its icon carries
// (descriptionSets; the icon's description is what the game shows for the effect under the mouse), with its stacks as
// the short line says them and its turns where it has them: "Honor x6: Power increased.", "Scout Flag, 2 turns: Speed
// increased.". Until now this was only behind Tab, the fighter, Enter.
// (2026-12-07, item 49 (1)) The effects are the fighter's records as the battle status screen lists them
// (review.hx tba_fxRows), no longer the pictures the icon row happens to hold, so these lines, the quick check and Tab
// name the same effects with the same counts. The sentence still comes from the icon row; an effect whose pictures the
// row does not hold at that moment is its name and turns alone.
tba_bpFxLines = function(f) {
  var r = [];
  for (s in tba_fxRows(f)) {
    var t = s[0];
    if (s[1] != null && s[1] > 0) t += ", " + s[1] + (s[1] == 1 ? " turn" : " turns");
    var dsc = tba_trim(tba_detoken(Std.string(s[2])));
    r.push(tba_pvT(dsc == "" || dsc == "null" ? t : t + ": " + dsc, ""));
  }
  r;
};
// (2026-12-08, item 61) the unit each battle panel line belongs to, in step with the lines (null for a line of no unit):
// after a panel step X describes that unit (describe.hx tba_dsPanelStep)
tba_bpUnits = [];
tba_bpTargets = function(b, c) {
  var r = []; var team = c == b.enemyChrome ? b.team2 : b.team1; var tf = tba_atSlot(team, c.selectedOption); var reached = [];
  if (tf != null) reached.push(tf);
  for (t in [b.team2, b.team1]) for (f in t) if (f != null && f != tf && f.isDummy != true && tba_hitWords(f).length > 0) reached.push(f);
  for (f2 in reached) { r.push(tba_bpFighter(b, f2)); tba_bpUnits.push(f2); for (fl in tba_bpFxLines(f2)) { r.push(fl); tba_bpUnits.push(f2); } }      // (item 29: its effects)
  var info = Reflect.field(b, "infoText"); if (tba_has(info)) { r.push(tba_pvT(tba_lt(info), tba_li(info))); tba_bpUnits.push(null); }
  r;
};
tba_bpAllies = function(b) {
  var r = []; var n = 1;
  while (n <= 6) {
    var q = tba_quickLine(b, 1, n)[0];
    // (item 29: its effects; the allies' 1 to 6 are places 0 to 5, review.hx tba_qcSlots[0])
    if (q.length > 4 && q[3] != "empty") {
      var qu = tba_dsQuick(b, 1, n);
      r.push(q.slice(2)); tba_bpUnits.push(qu);
      var af = tba_atSlot(b.team1, n - 1); if (af != null && tba_onField(af)) for (fl in tba_bpFxLines(af)) { r.push(fl); tba_bpUnits.push(qu); }
    }
    n++;
  }
  var sx = Reflect.field(b, "speedText"); if (tba_has(sx)) r.push(tba_pvL("Speed " + tba_trim(tba_lt(sx))));
  r;
};
tba_bpGain = function(g) {
  var r = [];
  var td = Reflect.field(g, "itemTextDialog"); var tl = td == null ? null : Reflect.field(td, "dialogText"); if (tba_has(tl)) r.push(tba_pvT(tba_lt(tl), tba_li(tl)));
  var il = Reflect.field(g, "itemDialog"); if (il != null) for (io in il.optionList) if (tba_has(io)) { var a = ["label", tba_lt(io), tba_li(io)]; r.push(a); }
  var dd = Reflect.field(g, "itemDescDialog"); var dl = dd == null ? null : Reflect.field(dd, "dialogText"); if (tba_has(dl) && tba_pvChainShown(dd)) r.push(tba_pvT(tba_lt(dl), tba_li(dl)));
  r;
};
// the selected card of a reward choice (AscensionRewardDialog), whether the cards or its Confirm menu has the focus
tba_bpReward = function() {
  var r = null;
  for (c in Chrome.currentChromes) if (r == null && c != null && c.exists && Reflect.field(c, "parent") != null && tba_cn(c.parent) == "timegame.ui.AscensionRewardDialog") {
    var w = c.parent; var cs = Reflect.field(w, "rewardChromes"); var i = Reflect.field(w, "selectedIndex");
    if (cs != null && i != null && i >= 0 && i < cs.length && cs[i] != null && tba_pvChainShown(cs[i])) r = tba_pvLabelLines(cs[i]);
  }
  r;
};
tba_panels.set("BattleState", function(st) {
  var c = tba_focusedChrome(st); var lines = null; var gain = null; tba_bpUnits = [];
  for (gc in Chrome.currentChromes) if (gain == null && gc != null && gc.exists && tba_gainOf(gc) != null && tba_pvChainShown(gc)) gain = tba_gainOf(gc);
  if (gain != null) lines = tba_bpGain(gain);
  if (lines == null) lines = tba_bpReward();
  if (lines == null && c != null && (c == st.enemyChrome || c == st.allyChrome)) lines = tba_bpTargets(st, c);
  if (lines == null && c != null && c == Reflect.field(st, "actionChrome")) lines = tba_bpAllies(st);
  lines;
});

// ---- the Bestiary and the Glossary (audit C10): the entry beside the list, one line per label of its labelGroup (the
// same words as its page said on arriving)
tba_pvLabelGroup = function(st) { var r = []; for (l in tba_kids(Reflect.field(st, "labelGroup"))) if (l != null && Std.is(l, tba_Label) && tba_has(l)) r.push(tba_pvT(tba_lt(l), tba_li(l))); r.length == 0 ? null : r; };
tba_panels.set("BestiaryState", tba_pvLabelGroup);
tba_panels.set("GlossaryState", tba_pvLabelGroup);

// ---- building upgrades: one line per level ("Level 1, Weight Bench: All heroes gain +5 base Power. 200 Particles,
// owned."; the level after the current one "next"; an infinite upgrade's one row "Next level, ..."), then what the
// upgrade is for, then the building ("The Lost Time Inn: A place to relax, ..."). The same fields as tba_bldNext.
tba_panels.set("timegame.city.BuildingMenuState", function(st) {
  var i = st._selectedUpgrade; var rows = st._upgradeList; var dl = st._upgradeDetailList; var r = null;
  var nc = (rows != null && i != null && i >= 0 && i < rows.length) ? rows[i] : null;
  var dc = (dl != null && i != null && i >= 0 && i < dl.length) ? dl[i] : null;
  if (nc != null && dc != null) {
    r = [];
    var up = Reflect.field(nc, "upgrade"); var ls = Reflect.field(dc, "upgradeLevels"); var inf = up != null && Reflect.field(up, "infinite") == true;
    var lv = nc.level == null ? 0 : nc.level; var k = 0;
    if (ls != null) for (row in ls) {
      var segs = [];
      if (tba_has(row.name)) { var sn = [tba_lt(row.name), tba_li(row.name)]; segs.push(sn); }
      if (tba_has(row.desc)) { var s1 = [": ", ""]; segs.push(s1); var sd = [tba_bldNoStop(tba_lt(row.desc)) + ".", tba_li(row.desc)]; segs.push(sd); }
      var ct = tba_has(row.cost) ? tba_trim(tba_lt(row.cost)) : "";
      if (ct != "") { var cw = tba_bldCurWord(row.costIcon); var sc = [" " + ct + (cw == "" ? "" : " " + cw), ""]; segs.push(sc); }
      if (!inf && k < lv) { var so = [", owned", ""]; segs.push(so); } else if (!inf && k == lv) { var sx = [", next", ""]; segs.push(sx); }
      var j = tba_joinIcons(inf ? "Next level, " : "Level " + (k + 1) + ", ", segs, "");
      r.push(tba_pvT(j[0], j[1])); k++;
    }
    var g = tba_gather(dc, [], 0); if (g.length > 1) r.push(tba_pvT(tba_lt(g[1]), tba_li(g[1])));
    var bd = Reflect.field(st, "_descriptionChrome");
    if (bd != null && tba_shown(bd)) {
      var bt = tba_titleLabel(Reflect.field(bd, "smallTitle")); if (!tba_has(bt)) bt = tba_titleLabel(Reflect.field(bd, "title"));
      var bw = []; for (bl in tba_gather(bd, [], 0)) if (bl != bt) bw.push(tba_trim(tba_lt(bl)));
      // (live: the box's name is its first label, not a title) "The Lost Time Inn: A place to relax, ..."
      if (!tba_has(bt) && bw.length > 1) { var bn = bw.shift(); bw[0] = bn + ": " + bw[0]; }
      if (bw.length > 0) r.push(tba_pvT((tba_has(bt) ? tba_trim(tba_lt(bt)) + ": " : "") + bw.join(" "), ""));
    }
  }
  r;
});

// ---- the town: the town's level line as the game draws it ("Town Progress (Lv 0), 1/20. Next Reward: ..."), the
// progress tooltip's sentence (drawn only under the mouse), then the counters as the map says them ("131 Particles")
tba_panels.set("CityState", function(st) {
  var r = []; var a = []; var ty = ["label", "value", "text"]; var k = 0;
  for (f in ["townLevelLabel", "townLevelProgress", "townLevelReward"]) { var l = Reflect.field(st, f); if (tba_has(l)) { a.push(ty[k]); a.push(tba_lt(l)); a.push(tba_li(l)); } k++; }
  if (a.length > 0) r.push(a);
  var tip = Reflect.field(st, "_townLevelTooltip");
  // (the tooltip's own heading, "Town Progress", is left out: the level line has just said it)
  if (tip != null) { var tw = ["Town Progress"]; for (tn in ["smallTitle", "title"]) { var tt = tba_titleLabel(Reflect.field(tip, tn)); if (tba_has(tt)) tw.push(tba_trim(tba_lt(tt))); } for (tl in tba_uiAllLabels(tip, 0, [])) if (tw.indexOf(tba_trim(tba_lt(tl))) < 0) r.push(tba_pvT(tba_lt(tl), tba_li(tl))); }
  for (f2 in ["supplyChrome", "soulChrome", "bookChrome"]) { var w = tba_mapCounter(Reflect.field(st, f2)); if (w != "") r.push(tba_pvL(w)); }
  r.length == 0 ? null : r;
});

// ---- All Heroes: the selected hero ("Claire, Genius", "3 skill points to spend", the quests, "all skills maxed") and
// its place in its row ("Wanderers, 1 of 25"), on the list and in the hero and form menus over it. A hero not yet
// rescued has nothing to review. (The general rule read the skill point marks' bare counts and the row titles.)
tba_panels.set("timegame.city.CharacterListState", function(st) {
  var t = st.selectedChrome; var r = null;
  if (t != null && t.characters != null && t.selectedOption != null && t.selectedOption >= 0 && t.selectedOption < t.characters.length) {
    r = []; var i = t.selectedOption; var c = t.characters[i]; var s = t.characterSprites[i];
    if (s == null || (s.color & 0xFFFFFF) != 0) {
      var cdef = c.characterDefinition(); var cls = cdef != null && Reflect.field(cdef, "className") != null ? Std.string(cdef.className) : c.getClassName();
      r.push(tba_pvL(Std.string(c.name) + ", " + cls));
      // (2026-12-07, batch 3 item 46) the row's own badge, as the row's line finds it (core.hx tba_spRowBadge)
      var sp = tba_spRowBadge(t, i);
      if (sp != null) r.push(tba_pvL(tba_spWords(sp, true)));
      var qw = tba_uiHeroQuests(t, s); if (qw != "") r.push(tba_pvL(qw));
      if (c.areSkillsMaxed() == true) r.push(tba_pvL("all skills maxed"));
      var ttl = tba_titleLabel(t.smallTitle); if (!tba_has(ttl)) ttl = tba_titleLabel(t.title);
      r.push(tba_pvL((tba_has(ttl) ? tba_trim(tba_lt(ttl)) + ", " : "") + (i + 1) + " of " + t.characters.length));
    }
  }
  r;
});

// ---- a hero's quests: on a quest, its box's words one per line in the game's order (name, what to do, reward,
// progress); on a boss badge, the badge's line only (QuestState._updatePointer L282 to L288)
tba_panels.set("QuestState", function(st) {
  var r = [];
  if (st._selectedSection == 0) { var bh = tba_uiBadgeLine(st); if (bh != "") r.push(tba_pvT(bh, "")); }
  else { var d = tba_pointed(st); if (d != null && d[0] != null) r = tba_pvLabelLines(d[0]); }
  r;
});

// ---- Game Options and Graphic Options: each setting with its value ("Master Volume 100 percent", "Text Speed Medium"),
// top to bottom. A slider's value is its bar (as its focus line says it); a row's value is its one option not darkened
// (each row's handler disables all and enables the chosen one); its name is the label drawn level with it on its left.
tba_optLines = function(st) {
  var items = []; var used = [];
  for (c in Chrome.currentChromes) if (c != null && tba_live(c) && tba_inState(st, c)) for (k in tba_kids(c)) if (k != null && Std.is(k, tba_Slider)) {
    var nm = tba_trim(tba_lt(k.title)); used.push(nm);
    var e = [k.y, tba_pvL(nm + " " + Std.string(Math.round(k.bar.bar.percent)) + " percent")]; items.push(e);
  }
  for (c2 in Chrome.currentChromes) if (c2 != null && tba_live(c2) && tba_inState(st, c2) && c2.optionList != null && c2.optionList.length >= 2) {
    var val = ""; for (o in c2.optionList) if (val == "" && o.enabled == true) val = tba_trim(tba_lt(o));
    var nm2 = ""; var bd = 1000.0;
    for (c3 in Chrome.currentChromes) if (c3 != null && tba_live(c3) && tba_inState(st, c3)) for (l in tba_gather(c3, [], 0)) if (c2.optionList.indexOf(l) < 0 && tba_under(l, c2) == false) {
      var dy = Math.abs(l.y - c2.y); var lt = tba_trim(tba_lt(l));
      if (l.x < c2.x && dy < 40 && dy < bd && used.indexOf(lt) < 0) { bd = dy; nm2 = lt; }
    }
    var e2 = [c2.y, tba_pvL((nm2 == "" ? "" : nm2 + " ") + val)]; items.push(e2);
  }
  items.sort(function(a, b) { a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0); });
  var r = []; for (it in items) r.push(it[1]);
  r.length == 0 ? null : r;
};
tba_panels.set("OptionMenuState", tba_optLines);
tba_panels.set("GraphicOptionMenuState", tba_optLines);

// ---- save slots: the slot's fields one per line, then its act stars
tba_panels.set("LoadGameState", function(st) {
  var r = null; var sl = st.saveSlots == null ? null : st.saveSlots[st.selectedIndex];
  if (sl != null && Reflect.field(st, "delete") != true) { r = tba_pvLabelLines(sl.chrome); var aw = tba_actStars(sl); if (aw != "") r.push(tba_pvL(aw)); }
  r;
});

// ---- the Portal's act cards: "Act 2, locked" for a locked act, then the card's words; the card's missions are the
// selection and are left out, unless none can be chosen ("Act 1 Incomplete": the act's requirement)
tba_panels.set("timegame.city.PortalMenuState", function(st) {
  var r = null; var i = st.selectedDifficulty;
  if (st.difficultyChromes != null && i != null && i >= 0 && i < st.difficultyChromes.length) {
    var card = st.difficultyChromes[i]; r = [];
    var cf = tba_stateContext.get("timegame.city.PortalMenuState"); var cx = cf == null ? "" : cf(st); if (cx != "") r.push(tba_pvL(cx));
    var opts = []; var anyOn = false;
    for (cc in Chrome.currentChromes) if (cc != null && cc.optionList != null && tba_under(cc, card)) for (o in cc.optionList) { opts.push(o); if (o.enabled == true) anyOn = true; }
    for (l in tba_gather(card, [], 0)) if (!anyOn || opts.indexOf(l) < 0) r.push(tba_pvT(tba_lt(l), tba_li(l)));
  }
  r;
});

// ---- hero cards (the party menu, party and reserve select): one line per place on a list or command menu ("1, Wensho,
// Monk, HP 839/839, MP 349/349, XP 20/50, Stamina 100%", "3, empty", "Places 2 to 6 locked"); on a card itself only what
// its line does not say: its skill points, the leader mark, its quest circles.
tba_underClass = function(o, cn) { var p = o; var d = 0; var r = false; while (p != null && d < 8) { if (tba_cn(p) == cn) r = true; p = Reflect.field(p, "parent"); d++; } r; };
tba_findClass = null;
tba_findClass = function(o, cn, d) {
  var r = null;
  if (o != null && d < 6) {
    if (tba_cn(o) == cn) r = o;
    if (r == null) for (k in tba_kids(o)) if (r == null) r = tba_findClass(k, cn, d + 1);
    var ms = Reflect.field(o, "members"); if (r == null && ms != null && !Std.is(o, tba_Label)) for (m in ms) if (r == null) r = tba_findClass(m, cn, d + 1);
  }
  r;
};
tba_cardWords = function(card) {
  var ls = []; for (l in tba_gather(card, [], 0)) if (!tba_underClass(l, "timegame.ui.SkillPointIcon")) ls.push(l);
  var w = []; var k = 0;
  while (k < ls.length) {
    var t = tba_trim(tba_lt(ls[k])); var nx = k + 1 < ls.length ? tba_trim(tba_lt(ls[k + 1])) : "";
    if ((t == "HP" || t == "MP") && nx != "") { w.push(t + " " + nx); k += 2; }
    else if (nx == "XP" && tba_pvBareNum(t)) { w.push("XP " + t); k += 2; }
    else { if (t != "") w.push(t); k++; }
  }
  w;
};
tba_cardMarks = function(card) {
  var w = [];
  var sp = tba_findClass(card, "timegame.ui.SkillPointIcon", 0);
  if (tba_spBadgeOn(sp)) w.push(tba_spWords(sp, true));      // (batch 3 item 46: a badge drawing 0 is a hero with none, core.hx tba_spBadgeOn)
  // (polish review 2026-12-10, item 24) the tag by the picture drawn: "leader" or "can't lead" (ui.hx tba_leaderWord)
  for (f in Type.getInstanceFields(Type.getClass(card))) if (f.toLowerCase().indexOf("leader") >= 0) { var v = Reflect.field(card, f); if (v != null && !Reflect.isFunction(v)) { var lw = tba_leaderWord(card, v); if (lw != "") w.push(lw); } }
  var q = tba_uiQuestWords(tba_uiPics(card, 0, [], [])); if (q != "") w.push(q);
  w;
};
tba_cardsLines = function(cards) {
  var r = []; var locked = []; var k = 0;
  while (k < 6) {
    var card = cards == null ? null : cards.get(k);
    if (card != null) {
      var ws = tba_cardWords(card);
      if (Reflect.field(card, "character") == null && ws.indexOf("Locked") >= 0) locked.push(k + 1);
      else if (Reflect.field(card, "character") == null) r.push(tba_pvL((k + 1) + ", empty"));
      else r.push(tba_pvL((k + 1) + ", " + tba_cardLineText(card)));      // (2026-12-08, item 51: the card's own line, ui.hx THE PARTY CARD'S LINE)
    }
    k++;
  }
  if (locked.length == 1) r.push(tba_pvL("Place " + locked[0] + " locked"));
  else if (locked.length > 1) { var run = true; var q = 1; while (q < locked.length) { if (locked[q] != locked[q - 1] + 1) run = false; q++; } r.push(tba_pvL(run ? "Places " + locked[0] + " to " + locked[locked.length - 1] + " locked" : "Places " + locked.join(", ") + " locked")); }
  r;
};
tba_panels.set("PartyMenuState", function(st) {
  var r = null; var cards = Reflect.field(st, "characterChromes"); var c = tba_focusedChrome(st);
  if (cards != null && tba_uiReserveFace(st) == null) {
    if (c != null) r = tba_cardsLines(cards);
    else { var idx = Reflect.field(st, "_selectedCharacterIndex"); var card = idx == null ? null : cards.get(idx); r = []; if (card != null && Reflect.field(card, "character") != null) for (mw in tba_cardMarks(card)) r.push(tba_pvL(mw)); }
  }
  r;
});
tba_setupPanel = function(st) {
  var r = null; var cards = Reflect.field(st, "_characterChromes"); var c = tba_focusedChrome(st);
  if (cards != null) {
    if (c != null && Std.is(c, tba_CharGroup)) r = tba_cardsLines(cards);
    else if (c == null) { var idx = Reflect.field(st, "_pointerIndex"); var card = idx == null ? null : cards.get(idx); r = []; if (card != null && Reflect.field(card, "character") != null) for (mw in tba_cardMarks(card)) r.push(tba_pvL(mw)); }
  }
  r;
};
tba_panels.set("PartySelectState", tba_setupPanel);
tba_panels.set("ReserveSelectState", tba_setupPanel);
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
// in the critical-hit colour is "crit" (the mod's own word for a critical hit, owner 2026-12-06; "critical" alone is
// the kneel).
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
    for (w2 in ws) said.push(w2[0] + (one || w2[1] == "" ? "" : " " + w2[1]) + (w2[2] == true ? (one ? ", crit" : " crit") : ""));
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
