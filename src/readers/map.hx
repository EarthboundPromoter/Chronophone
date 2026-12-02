// readers/map.hx - THE MISSION MAP AND BRANCH MODE.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

///@MAP_START
// =====================================================================================================
// MISSION MAP (slice 4). The game's cursor moves over the nodes and shows no words until a node's menu opens.
// What is spoken for a node is what the map draws for it: the node's own picture as a word (the picture the
// game chose, so every reveal rule of the game is already in it), the title the node's menu would show (only
// for a node the party can enter, which is the only place the game shows that title), whether it can be
// entered, and where it is. Nothing is kept: every line is read when the cursor moves or a key is pressed.
// The route keys walk the lines between nodes (each node's own list of the nodes it leads to and comes from)
// without moving the game's cursor.
// =====================================================================================================
tba_mapKinds = new haxe.ds.StringMap();
tba_mapKinds.set("map_battle", "Battle"); tba_mapKinds.set("map_elite", "Elite"); tba_mapKinds.set("map_boss", "Boss");
tba_mapKinds.set("map_crystal", "Reinforcement"); tba_mapKinds.set("map_rescue", "Rescue"); tba_mapKinds.set("map_camp", "Camp");
tba_mapKinds.set("map_shop", "Vendor"); tba_mapKinds.set("map_other", "Unknown");

// what each of the game's general menu titles says about a node, in the picture's word
tba_mapMeans = new haxe.ds.StringMap();
tba_mapMeans.set("Danger Detected", "Battle"); tba_mapMeans.set("Scan: Unknown", "Unknown"); tba_mapMeans.set("Extreme Danger", "Elite");
tba_mapMeans.set("Boss Level Danger", "Boss"); tba_mapMeans.set("Potential Recruit", "Rescue"); tba_mapMeans.set("Reinforcement", "Reinforcement");
tba_mapMeans.set("Vending Machine", "Vendor"); tba_mapMeans.set("Camp Site", "Camp");
// the picture the map draws for a node, by its image name without the ending
tba_mapFrame = function(st, e) {
  var col = st.mapNodes == null ? null : st.mapNodes.get(e.x); var mn = col == null ? null : col.get(e.y);
  var sp = mn == null ? null : mn.nodeSprite; var fn = sp == null || sp.animation == null ? null : sp.animation.frameName;
  fn == null ? "" : StringTools.replace(Std.string(fn), ".png", "");
};
// can the party enter this node now: the game's own test (it is one of the nodes the party's node leads to, and not done)
tba_mapCanEnter = function(em, e) {
  var cur = em.getCurrentEncounter();
  cur != null && e.complete != true && cur.children != null && cur.children.indexOf(e) >= 0;
};
// a prisoner's class as the game names it in "Rescue: ": the class's own definition, read from an empty object of
// the class (nothing is created in the game and no dice are rolled)
tba_mapClassNames = new haxe.ds.StringMap();
tba_mapRescueName = function(d) {
  var r = "???"; var rc = Reflect.field(d, "related_character");
  if (rc != null && rc.length > 0) {
    var key = Std.string(rc[0]); var known = tba_mapClassNames.get(key);
    if (known != null) r = known;
    else {
      var k = Type.resolveClass("timegame.characters." + key);
      if (k != null) {
        var def = Type.createEmptyInstance(k).characterDefinition();
        if (def != null && def.className != null) { r = Std.string(def.className); var bn = Reflect.field(def, "battleName"); if (r.length > 11 && bn != null) r = Std.string(bn); }
      }
      tba_mapClassNames.set(key, r);
    }
  }
  r;
};
// the title the node's menu shows, by the game's own rule (MapState.update, where the menu is opened): the
// Research Lab's portal upgrade decides "Scan: Unknown" against "Danger Detected" and "Potential Recruit" against
// "Rescue: " and the class; a Singularity run counts as upgrade level 3; a boss's own title shows only once
// that boss has been seen.
tba_mapTitle = function(em, e) {
  var d = e.encounterData; var r = "";
  if (d != null) {
    var up = Unlocks.getBuildingUpgrade("lab.portal");
    if (em.difficulty != null && Reflect.field(em.difficulty, "ascension") == true) up = 3;
    var ty = Std.string(Reflect.field(d, "type"));
    if (ty == "battle") r = (up == null || up <= 0) ? "Scan: Unknown" : "Danger Detected";
    else if (ty == "boss" || ty == "midboss") r = "Boss Level Danger";
    else if (ty == "elite") r = "Extreme Danger";
    else if (ty == "rescue") r = (up == null || up >= 3) ? "Rescue: " + tba_mapRescueName(d) : "Potential Recruit";
    else if (ty == "reinforcement") r = "Reinforcement";
    else if (ty == "vendor") r = "Vending Machine";
    else if (ty == "camp") r = "Camp Site";
    else r = "Scan: Unknown";
    var t = Reflect.field(d, "title");
    if (t != null) {
      if (ty == "boss" || ty == "midboss") { var ach = Reflect.field(d, "achievements"); if (ach == null || Unlocks.hasBossBeenSeen(ach[0]) == true) r = Std.string(t); }
      else r = Std.string(t);
    }
  }
  r;
};
tba_mapRow = function(y) { y == 0 ? "centre row" : (y < 0 ? (-y) + " above" : y + " below"); };
tba_mapSections = function(em) { var n = 0; for (e in em.getAllEncounters()) if (e.depth != null && e.depth + 1 > n) n = e.depth + 1; n; };

// a node's words. Style "c" (the cursor) and "r" (the route keys): the picture, the title, the state, the place.
// Style "s" (inside a list): the picture or state and the row only.
tba_mapSecSaid = -1;
tba_mapNodeParts = function(rec, st, e, style) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter();
  var here = cur == e; var can = tba_mapCanEnter(em, e);
  var fr = tba_mapFrame(st, e); var kind = tba_mapKinds.get(fr); var own = kind == null && fr != "";
  var words = [];
  if (here) words.push("Party is here");
  else if (e.complete == true) words.push("Visited");
  else {
    if (own) kind = "Boss";      // a boss the player has met is drawn with its own picture
    if (kind == null) kind = "Unknown";
    // The title is the one the node's menu shows when the node is chosen (the game opens that menu for every
    // node not yet done, with Enter dimmed for one out of reach). The picture's word is said before it only
    // when the title does not already say the same thing.
    var title = tba_mapTitle(em, e); var means = tba_mapMeans.get(title);
    if (means == null && (title.substr(0, 8) == "Rescue: ")) means = "Rescue";
    if (title == "" || means != kind) words.push(kind);
    if (title != "") words.push(title);
    if (style != "s") words.push(can ? "can enter" : "out of reach");
  }
  if (e.isExit == true && style != "s" && !here) words.push("mission exit");
  if (style == "s") words.push(tba_mapRow(e.y));
  var first = true;
  for (w in words) { rec.push(first ? "label" : "state"); rec.push(w); rec.push(""); first = false; }
  if (style != "s") {
    rec.push("state"); rec.push("column " + (e.x + 1)); rec.push("");
    rec.push("state"); rec.push(tba_mapRow(e.y)); rec.push("");
  }
  0;
};
// the section of the map (one run of paths ending in a camp and a boss), said when it is another than the last one said
tba_mapSectionPart = function(rec, em, e) {
  var secs = tba_mapSections(em);
  if (secs > 1 && e.depth != null && e.depth != tba_mapSecSaid) { tba_mapSecSaid = e.depth; rec.push("state"); rec.push("section " + (e.depth + 1) + " of " + secs); rec.push(""); }
  0;
};
tba_mapShort = function(st, e) { var p = []; tba_mapNodeParts(p, st, e, "s"); var w = []; var i = 1; while (i < p.length) { w.push(p[i]); i += 3; } w.join(", "); };

// a counter box as the screen shows it: the number and the box's small title ("126 Particles")
tba_mapCounter = function(c) {
  var r = "";
  if (c != null && tba_shown(c)) {
    var ls = tba_gather(c, [], 0); var t = tba_titleLabel(Reflect.field(c, "smallTitle")); var w = [];
    for (l in ls) if (l != t) w.push(tba_trim(tba_lt(l)));
    if (tba_has(t)) w.push(tba_trim(tba_lt(t)));
    r = w.join(" ");
  }
  r;
};
// the counters and loose lines the map screen shows: particles, encyclopedias, then its other labels (the seed)
tba_mapCounters = function(st, all) {
  var w = [];
  for (c in [st.supplyChrome, st.bookChrome]) { var t = tba_mapCounter(c); if (t != "") w.push(t); }
  if (all) for (m in st.members) if (m != null && tba_shown(m) && (Std.is(m, tba_Label) || Std.is(m, tba_FlxText)) && tba_trim(tba_lt(m)) != "") w.push(tba_trim(tba_lt(m)));
  w;
};
// said once on arriving at the map (and again when a counter changes): the screen's name, its size, the counters
tba_mapSeq = 0; tba_mapSeqState = null;
tba_mapArrival = function(st) {
  if (st != tba_mapSeqState) { tba_mapSeqState = st; tba_mapSeq++; tba_mapSecSaid = -1; }
  var em = st.encounterMap; var b = em.getBounds(); var secs = tba_mapSections(em);
  var line = "Mission map, " + (b[2] - b[0] + 1) + " columns" + (secs > 1 ? ", " + secs + " sections" : "");
  var cs = tba_mapCounters(st, false);
  var parts = ["title", line, ""];
  if (cs.length > 0) { parts.push("title"); parts.push(cs.join(", ")); parts.push(""); }
  var r = [tba_mapSeq + "|" + line + "|" + cs.join("|"), parts];
  r;
};

// the heroes' faces at the map's edge: the colour of each face's border (the game's health band), the stamina
// bar's fill, and the skill point mark when it is drawn
tba_mapFaces = function(st) {
  var r = [];
  if (st.faces != null && st.faces.members != null) for (f in st.faces.members) if (f != null && tba_shown(f) && f.character != null) r.push(f);
  r.sort(function(p, q) { p.y < q.y - 4 ? -1 : (p.y > q.y + 4 ? 1 : (p.x < q.x ? -1 : (p.x > q.x ? 1 : 0))); });      // as drawn: top to bottom, then left to right
  r;
};
tba_faceWords = function(f) {
  var t = tba_name(f.character);
  if (f.bg != null && f.bg.animation != null && f.bg.animation.name != null) t += ", health " + Std.string(f.bg.animation.name);
  if (f.stbar != null && tba_shown(f.stbar)) { var pc = Math.round(f.stbar.percent); t += ", stamina " + (pc >= 100 ? "full" : (pc <= 0 ? "empty" : pc + " percent")); }
  if (f.skillPointIcon != null && tba_shown(f.skillPointIcon)) t += ", skill point";
  t;
};
tba_mapHeroes = function(st) { var w = []; for (f in tba_mapFaces(st)) w.push(tba_faceWords(f)); w; };
// Q7-KEYS: 1 to 6 on the map, one face as a short composed glance (owner ruling, about 12:05): "Zeke, health green,
// stamina full, skill point"; a place with no face is "empty"
tba_mapFaceLine = function(st, n) {
  var fs = tba_mapFaces(st);
  var out = [["I", "review", "label", n <= fs.length ? tba_faceWords(fs[n - 1]) : "empty", ""]]; out;
};
// Q7-KEYS: Ctrl+C on the map reads the seed and copies exactly the text the game shows after "Seed:" (owner ruling,
// about 12:00); the library puts it on the clipboard through SDL's own call
tba_seedKey = function(st) {
  var seed = null;
  if (st != null && st.members != null) for (m in st.members) if (seed == null && m != null && tba_shown(m) && (Std.is(m, tba_Label) || Std.is(m, tba_FlxText))) {
    var t = tba_lt(m); if (t != null) { var at = Std.string(t).indexOf("Seed:"); if (at >= 0) seed = tba_trim(Std.string(t).substr(at + 5)); }
  }
  var out = [];
  if (seed == null || seed == "") out.push(["I", "key", "word", "No seed shown", ""]);
  else { out.push(["I", "key", "text", "Seed " + seed + ", copied", ""]); out.push(["C", "clip", seed]); }
  out;
};

// ---- the route tree. Since Q7-KEYS it has no letter keys of its own (L, J, R, T, K, X, Y were cut: branch mode
// and panel review cover them); branch mode walks it: "l" forward along a line, "j" back, "r" and "t" the other
// branches from the same node, "." the node where the walk stands. The walk starts at the party's node; it never
// moves the game's cursor.
tba_rtPath = []; tba_rtMap = null; tba_rtRoot = null;
tba_byRow = function(list, y) {
  var a = list.copy();
  a.sort(function(p, q) { var dp = Math.abs(p.y - y); var dq = Math.abs(q.y - y); dp < dq ? -1 : (dp > dq ? 1 : (p.y < q.y ? -1 : (p.y > q.y ? 1 : 0))); });
  a;
};
tba_mapBranches = function(n) {
  var par = tba_rtPath.length > 1 ? tba_rtPath[tba_rtPath.length - 2] : null;
  var a = par == null || par.children == null ? [n] : par.children.copy();
  a.sort(function(p, q) { p.y < q.y ? -1 : (p.y > q.y ? 1 : 0); });
  if (a.indexOf(n) < 0) a = [n];
  a;
};
tba_mapKey = function(st, k) {
  var r = []; var em = st.encounterMap; var cur = em == null ? null : em.getCurrentEncounter();
  if (cur == null) r.push(["I", "key", "word", "No map", ""]);
  else {
    // the tree's root is the party's node: only what can still be reached from there is in the tree
    if (tba_rtMap != em || tba_rtRoot != cur || tba_rtPath.length == 0) { tba_rtMap = em; tba_rtRoot = cur; tba_rtPath = [cur]; }
    var n = tba_rtPath[tba_rtPath.length - 1]; var note = ""; var moved = false;
    if (k == "y") { tba_rtPath = [cur]; n = cur; }
    else if (k == "l") {
      if (n.children == null || n.children.length == 0) note = "End of the route";
      else { n = tba_byRow(n.children, n.y)[0]; tba_rtPath.push(n); }
    }
    else if (k == "j") {
      if (tba_rtPath.length > 1) { tba_rtPath.pop(); n = tba_rtPath[tba_rtPath.length - 1]; }
      else note = "The party's node, the start of the tree";
    }
    else if (k == "r" || k == "t") {
      var sb = tba_mapBranches(n); var bi = sb.indexOf(n); var bj = k == "t" ? bi + 1 : bi - 1;
      if (sb.length < 2) note = "No other branch";
      else if (bj < 0) note = "First branch";
      else if (bj >= sb.length) note = "Last branch";
      else { n = sb[bj]; tba_rtPath[tba_rtPath.length - 1] = n; }
    }
    var rec = ["I", "review"];
    if (note != "") { rec.push("title"); rec.push(note); rec.push(""); }
    if (moved) { rec.push("title"); rec.push("Cursor moved"); rec.push(""); }
    tba_mapNodeParts(rec, st, n, "r");
    tba_mapSectionPart(rec, em, n);
    var nc = n.children == null ? 0 : n.children.length;
    if (k != "k" && nc > 0) { rec.push("state"); rec.push(nc == 1 ? "1 way on" : nc + " ways on"); rec.push(""); }
    var br = tba_mapBranches(n);
    if (br.length > 1) { rec.push("state"); rec.push("branch " + (br.indexOf(n) + 1) + " of " + br.length); rec.push(""); }
    if (tba_rtPath.length > 1) { rec.push("state"); rec.push((tba_rtPath.length - 1) + (tba_rtPath.length == 2 ? " step" : " steps") + " from the party"); rec.push(""); }
    if (k == "k") {
      var from = []; if (n.parents != null) for (p in tba_byRow(n.parents, -99)) from.push(tba_mapShort(st, p));
      var to = []; if (n.children != null) for (c in tba_byRow(n.children, -99)) to.push(tba_mapShort(st, c));
      rec.push("text"); rec.push(from.length == 0 ? "Comes from nothing: the start of the map" : "Comes from: " + from.join("; ")); rec.push("");
      rec.push("text"); rec.push(to.length == 0 ? "Leads nowhere: the end of the route" : "Leads to: " + to.join("; ")); rec.push("");
    }
    if (k == "y") {
      var hw2 = tba_mapHeroes(st); if (hw2.length > 0) { rec.push("text"); rec.push(hw2.join("; ")); rec.push(""); }
      var cw2 = tba_mapCounters(st, true); if (cw2.length > 0) { rec.push("text"); rec.push(cw2.join(", ")); rec.push(""); }
    }
    if (!moved) r.push(rec);      // after a cursor move the game's own cursor line says the node
  }
  r;
};

// ---- BRANCH MODE (owner ruling 4). A mode on the mission map, toggled by its own mod key: while it is on, the
// arrows browse the same route tree as the keys above (up and down between branches, right deeper, left back
// toward the party), select puts the game's cursor on the tree's node and leaves the mode, and cancel or the
// toggle leaves without moving. The library holds the game's own direction, select and cancel questions while
// the mode is on, and lets go by itself unless tba_brOk answers "ok" on every frame. So this section must never
// answer "ok" by accident: tba_brWhy names the first reason the mission map does not have the input, and only
// an empty reason, with the mode on, is "ok".
tba_brOn = false; tba_brAvail = false;
tba_brWhy = function() {
  var st = Reg.getBottomLevelState(); var why = "";
  if (st == null || tba_cn(st) != "MapState") why = "another screen is in front";
  else if (Reg.getBattleState() != null) why = "a battle";
  else if (FlxG.game._requestedState != FlxG.game._state || st._requestSubStateReset == true || st.subState != null) why = "the screen is changing";
  else if (st.encounterMap == null || st.encounterMap.getCurrentEncounter() == null) why = "no map";
  else if (tba_teOn == true) why = "a text field";
  else {
    var cls = Type.getClass(st);
    if (Reflect.field(cls, "MOVEMENT_LOCKED") == true || Reflect.field(cls, "SELECT_LOCKED") == true) why = "the map tutorial has the keys locked";
    for (c in Chrome.currentChromes) if (why == "" && c != null && c.exists && c.alive) {
      if (Std.is(c, tba_Dialog)) why = "a dialogue box";
      else if (c.hasInputFocus == true && c.visible) why = "a menu";
    }
  }
  why;
};
tba_brOk = function() { var w = tba_brOn ? tba_brWhy() : "the mode is off"; w == "" ? "ok" : w; };
// the node under the game's cursor, as the cursor line says it
tba_brCursorParts = function(rec, st) {
  var em = st.encounterMap; var e = em == null ? null : em.getEncounter(st.pointerX, st.pointerY);
  if (e != null) tba_mapNodeParts(rec, st, e, "c");
  0;
};
tba_brKey = function(k) {
  var r = []; var st = Reg.getBottomLevelState(); var why = tba_brWhy();
  if (!tba_brOn) {
    if (k == "w") {
      if (st == null || tba_cn(st) != "MapState") r.push(["I", "key", "word", "Branch mode is for the mission map", ""]);
      else if (!tba_brAvail) r.push(["I", "key", "word", "Branch mode is not available on this version of the game", ""]);
      else if (why != "") r.push(["I", "key", "word", "Branch mode is not available right now", ""]);
      else {
        // the tree starts at the party's node each time the mode is entered
        var em = st.encounterMap; var cur = em.getCurrentEncounter();
        tba_rtMap = em; tba_rtRoot = cur; tba_rtPath = [cur];
        r = tba_mapKey(st, ".");
        if (r.length > 0) { var r0 = r[0]; r0.insert(2, ""); r0.insert(2, "Branch mode"); r0.insert(2, "title"); }
        tba_brOn = true;
        r.push(["C", "branch", "1"]);
      }
    }
  }
  else if (why != "") { tba_brOn = false; r.push(["I", "key", "title", "Free movement", ""]); r.push(["C", "branch", "0"]); }
  else if (k == "w" || k == "0") {
    // the toggle or cancel: leave, the game's cursor where it was. ("tail": the library keeps the game from
    // seeing this same press of cancel or select for a moment longer.)
    tba_brOn = false;
    var rec = ["I", "key", "title", "Free movement", ""]; tba_brCursorParts(rec, st);
    r.push(rec); r.push(k == "0" ? ["C", "branch", "0", "tail"] : ["C", "branch", "0"]);
  }
  else if (k == "5") {
    // select: the game's cursor goes to the tree's node, by the game's own routines for a cursor move (as the
    // map-cursor key does), and the mode ends. It does not enter the node: select in free movement opens its menu.
    var n = tba_rtPath.length > 0 ? tba_rtPath[tba_rtPath.length - 1] : null;
    tba_brOn = false;
    var rec2 = ["I", "key", "title", "Free movement", ""];
    if (n != null && (st.pointerX != n.x || st.pointerY != n.y)) { st.deactivateMapNode(st.pointerX, st.pointerY); st.pointerX = n.x; st.pointerY = n.y; st.activateMapNode(n.x, n.y); st._updatePointerPosition(); }
    else tba_brCursorParts(rec2, st);      // the cursor was already there: say where it is (after a move the game's own cursor line says it)
    r.push(rec2); r.push(["C", "branch", "0", "tail"]);
  }
  else {
    var mk = k == "8" ? "r" : (k == "2" ? "t" : (k == "4" ? "j" : (k == "6" ? "l" : "")));
    if (mk != "") { r = tba_mapKey(st, mk); r.push(["C", "branch", "ok"]); }
  }
  r;
};

//@MAP_END
"tba ok"
