// readers/map.hx - THE MISSION MAP, THE MAP WALK AND THE PAD'S BRANCH MODE.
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
// The map walk (Ctrl and the arrows; the pad's branch mode) follows the lines between nodes (each node's own list
// of the nodes it leads to and comes from) without moving the game's cursor.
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
// a node's place as two bare numbers (owner design, 2026-12-02): the column, which is the game's own x (the start
// node is 0), and the row numbered 1 to 7 from the top (the game's y plus 4; the centre row is 4)
tba_mapPlace = function(e) { e.x + " " + (e.y + 4); };
tba_mapSections = function(em) { var n = 0; for (e in em.getAllEncounters()) if (e.depth != null && e.depth + 1 > n) n = e.depth + 1; n; };

// a node's words. Style "c" (the cursor) and "r" (the panel's first line): the picture, the title, "can enter" for
// one of the party's next steps, the place. Style "s" (inside a list): the picture or state and the title only;
// tba_mapShort adds the place. (Owner rulings of 2026-12-02: the place is two bare numbers; a node the party
// cannot enter now gets no word for that, so "can enter" alone marks the party's next steps.)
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
    if (style != "s" && can) words.push("can enter");
  }
  if (e.isExit == true && style != "s" && !here) words.push("mission exit");
  var first = true;
  for (w in words) { rec.push(first ? "label" : "state"); rec.push(w); rec.push(""); first = false; }
  if (style != "s") { rec.push("state"); rec.push(tba_mapPlace(e)); rec.push(""); }
  0;
};
// the section of the map (one run of paths ending in a camp and a boss), said when it is another than the last one said
tba_mapSectionPart = function(rec, em, e) {
  var secs = tba_mapSections(em);
  if (secs > 1 && e.depth != null && e.depth != tba_mapSecSaid) { tba_mapSecSaid = e.depth; rec.push("state"); rec.push("section " + (e.depth + 1) + " of " + secs); rec.push(""); }
  0;
};
tba_mapShort = function(st, e) { var p = []; tba_mapNodeParts(p, st, e, "s"); var w = []; var i = 1; while (i < p.length) { w.push(p[i]); i += 3; } w.join(", ") + " " + tba_mapPlace(e); };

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

// tba_byRow: a list of nodes ordered by how near each is to row y (the game's own order for Left and Right: the
// nearer first; at the same distance the upper first)
tba_byRow = function(list, y) {
  var a = list.copy();
  a.sort(function(p, q) { var dp = Math.abs(p.y - y); var dq = Math.abs(q.y - y); dp < dq ? -1 : (dp > dq ? 1 : (p.y < q.y ? -1 : (p.y > q.y ? 1 : 0))); });
  a;
};

// ---- THE MAP WALK (owner design, 2026-12-02; it replaces the route tree and the keyboard's branch mode). A virtual
// cursor over the node graph, driven by Ctrl and the arrows on the mission map (and on the pad by the branch mode
// below). It goes only to nodes the party can still reach (the party's node and every node its lines lead to),
// never behind the party, and it never moves the game's cursor except on Ctrl+Enter.
//   - Where it starts: the node under the game's cursor when the party can still reach it, else the party's node.
//     It keeps its place between keys and when Ctrl is let go. It starts again, its history cleared, when the
//     game's cursor is moved by the game itself (its arrows, the mouse), when the party moves, or when the map
//     screen is made again. A move of the game's cursor by Ctrl+Enter does not start it again.
//   - Its words for a node: the picture's word (tba_mapKinds; a boss drawn with its own picture is "Boss") and the
//     place, "Vendor 6 3"; the party's node "Party is here 3 4"; the exit adds "exit". No titles, no other states,
//     no word for paths merging (owner ruling).
//   - Ctrl+Right: along the line while each node leads on to one only, naming each; at a fork it steps onto the
//     default branch (tba_mwDefault) and stops: "Battle 2 4, Vendor 4 3, Fork, 3 ways: Battle 5 2, 1 of 3". Where
//     nothing leads on: "End of map".
//   - Ctrl+Up and Ctrl+Down: the branch above or below among the branches of the fork the walk came through, top to
//     bottom, no wrapping (at an edge the same branch again): "Elite 5 4, 2 of 3"; elsewhere "No fork".
//   - Ctrl+Left: back the way the walk came, to the last fork branch it stood on ("Fork, 3 ways: ..."), or to its
//     start ("Start, Party is here 3 4"). With nothing behind it (a walk that started past the party), back along
//     the nearest parents the party can reach, to the first fork branch or the party's node.
//   - Ctrl+Enter: the game's cursor onto the walk's node, by the game's own routines; the game's cursor line then
//     says it. The walk keeps its history.
// tba_mwPath holds the walk's nodes in order, the last being where it stands. tba_mwRooted says whether the first
// is the walk's start (false: it is the fork before a branch found by stepping back past the start).
tba_mwPath = []; tba_mwRooted = true; tba_mwState = null; tba_mwParty = null; tba_mwPX = -999; tba_mwPY = -999; tba_mwStale = true; tba_mwMoved = false;
// every node the party can still reach, by its place ("x,y"): the party's node and every node its lines lead to
tba_mwReach = function(em) {
  var seen = new haxe.ds.StringMap(); var cur = em.getCurrentEncounter(); var todo = [];
  if (cur != null) todo.push(cur);
  while (todo.length > 0) {
    var n = todo.pop(); var key = n.x + "," + n.y;
    if (!seen.exists(key)) { seen.set(key, n); if (n.children != null) for (c in n.children) todo.push(c); }
  }
  seen;
};
// the nodes a node leads to, top to bottom (the order of a fork's branches)
tba_mwKids = function(n) {
  var a = n.children == null ? [] : n.children.copy();
  a.sort(function(p, q) { p.y < q.y ? -1 : (p.y > q.y ? 1 : 0); });
  a;
};
// the parent nearest in row that the party can still reach (the game's own choice for Left), or null
tba_mwBack = function(n, reach) {
  var r = null; var ps = [];
  if (n.parents != null) for (p in n.parents) if (reach.get(p.x + "," + p.y) == p) ps.push(p);
  if (ps.length > 0) r = tba_byRow(ps, n.y)[0];
  r;
};
// a node's words in the walk, added to the list w
tba_mwWords = function(w, st, e) {
  var t = "";
  if (e == st.encounterMap.getCurrentEncounter()) t = "Party is here";
  else { var fr = tba_mapFrame(st, e); var kind = tba_mapKinds.get(fr); if (kind == null) kind = fr != "" ? "Boss" : "Unknown"; t = kind; }
  w.push(t + " " + tba_mapPlace(e));
  if (e.isExit == true) w.push("exit");
  0;
};
// THE DEFAULT BRANCH AT A FORK (owner design): the branch that keeps the walk's trajectory. dy is the change in row
// of the step that brought the walk into the fork (null when there was none): the branch at the fork's row plus
// dy, else the top branch. For "same row" instead, change the one line marked below to: var want = f.y;
tba_mwDefault = function(kids, f, dy) {
  var want = dy == null ? null : f.y + dy;      // the trajectory rule (for "same row": var want = f.y;)
  var r = kids[0];
  if (want != null) for (k in kids) if (k.y == want) r = k;
  r;
};
// the change in row of the step that brought the walk to tba_mwPath[i]. At the walk's start, when that is the
// party's node, the party's own last move (from the done parent it came from); otherwise null.
tba_mwDy = function(st, i) {
  var r = null; var n = tba_mwPath[i];
  if (i > 0) r = n.y - tba_mwPath[i - 1].y;
  else if (tba_mwRooted && n == st.encounterMap.getCurrentEncounter() && n.parents != null) { for (p in n.parents) if (r == null && p.complete == true) r = n.y - p.y; }
  r;
};
// the cursor line's look (core.hx): a move of the game's cursor by the game itself starts the walk again at its next key
tba_mwSeen = function(st) {
  if (st == tba_mwState && (st.pointerX != tba_mwPX || st.pointerY != tba_mwPY)) tba_mwStale = true;
  0;
};
// before each key: start the walk again when the game's cursor, the party or the map screen has changed
tba_mwSync = function(st) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter();
  if (st != tba_mwState || cur != tba_mwParty || tba_mwStale || st.pointerX != tba_mwPX || st.pointerY != tba_mwPY || tba_mwPath.length == 0) {
    tba_mwState = st; tba_mwParty = cur; tba_mwPX = st.pointerX; tba_mwPY = st.pointerY; tba_mwStale = false;
    var g = em.getEncounter(st.pointerX, st.pointerY); var start = cur;
    if (g != null && tba_mwReach(em).get(g.x + "," + g.y) == g) start = g;
    tba_mwPath = [start]; tba_mwRooted = true;
  }
  0;
};
// a fork branch the walk stands on, tba_mwPath[i], with the fork tba_mwPath[i - 1]: "Fork, 3 ways: Battle 5 2, 1 of 3"
tba_mwForkWords = function(w, st, i) {
  var kids = tba_mwKids(tba_mwPath[i - 1]); var b = tba_mwPath[i];
  w.push("Fork, " + kids.length + " ways:"); tba_mwWords(w, st, b); w.push((kids.indexOf(b) + 1) + " of " + kids.length);
  0;
};
// one walk key: "6" forward, "4" back, "8" the branch above, "2" the branch below, "5" the game's cursor onto the
// walk's node. Moves the walk and gives the words to say (fragments: the composer joins them with commas).
// tba_mwMoved says whether "5" moved the game's cursor.
tba_mwStep = function(st, k) {
  tba_mwSync(st); tba_mwMoved = false;
  var em = st.encounterMap; var w = []; var last = tba_mwPath.length - 1; var n = tba_mwPath[last];
  if (k == "6") {
    var kids = tba_mwKids(n);
    if (kids.length == 0) w.push("End of map");
    else {
      while (kids.length == 1) { n = kids[0]; tba_mwPath.push(n); tba_mwWords(w, st, n); kids = tba_mwKids(n); }
      if (kids.length == 0) w.push("End of map");
      else {
        var b = tba_mwDefault(kids, n, tba_mwDy(st, tba_mwPath.length - 1));
        tba_mwPath.push(b); tba_mwForkWords(w, st, tba_mwPath.length - 1);
      }
    }
  }
  else if (k == "8" || k == "2") {
    var sb = last > 0 ? tba_mwKids(tba_mwPath[last - 1]) : [];
    if (sb.length < 2 || sb.indexOf(n) < 0) w.push("No fork");
    else {
      var bj = sb.indexOf(n) + (k == "8" ? -1 : 1);
      if (bj >= 0 && bj < sb.length) { n = sb[bj]; tba_mwPath[last] = n; }
      tba_mwWords(w, st, n); w.push((sb.indexOf(n) + 1) + " of " + sb.length);
    }
  }
  else if (k == "4") {
    var hit = -1; var j = last - 1;
    while (j >= 1 && hit < 0) { if (tba_mwKids(tba_mwPath[j - 1]).length >= 2) hit = j; j--; }
    if (hit >= 1) { tba_mwPath = tba_mwPath.slice(0, hit + 1); tba_mwForkWords(w, st, hit); }
    else if (last > 0 && tba_mwRooted) { tba_mwPath = tba_mwPath.slice(0, 1); w.push("Start"); tba_mwWords(w, st, tba_mwPath[0]); }
    else {
      // nothing behind the walk: back along the nearest parents the party can reach, to the first fork branch or
      // the party's node (which then becomes the walk's start)
      var reach = tba_mwReach(em); var cur = em.getCurrentEncounter(); var y = n == cur ? cur : tba_mwBack(n, reach); var done = false;
      while (!done) {
        if (y == null || y == cur) { tba_mwPath = [cur]; tba_mwRooted = true; w.push("Start"); tba_mwWords(w, st, cur); done = true; }
        else {
          var z = tba_mwBack(y, reach);
          if (z != null && tba_mwKids(z).length >= 2) { tba_mwPath = [z, y]; tba_mwRooted = false; tba_mwForkWords(w, st, 1); done = true; }
          else y = z;
        }
      }
    }
  }
  else if (k == "5") {
    // the game's cursor onto the walk's node, by the game's own routines for a cursor move; the walk keeps its place
    // and history (it notes where the cursor now is, so this move does not start it again)
    if (st.pointerX != n.x || st.pointerY != n.y) { st.deactivateMapNode(st.pointerX, st.pointerY); st.pointerX = n.x; st.pointerY = n.y; st.activateMapNode(n.x, n.y); st._updatePointerPosition(); tba_mwMoved = true; }
    tba_mwPX = st.pointerX; tba_mwPY = st.pointerY;
  }
  w;
};
tba_mwRec = function(rec, w) { for (x in w) { rec.push("state"); rec.push(x); rec.push(""); } rec; };
// the keyboard's walk keys (Ctrl and an arrow, Ctrl+Enter). The library hands them over only while its hold kept
// that press from the game (the mission map had the input, Ctrl held); off the map or with anything in front of
// the map they say nothing. Ctrl+Enter asks the library for the hold's short tail, so the game never sees that Enter.
tba_mwKey = function(k) {
  var r = []; var st = Reg.getBottomLevelState();
  if (k != "0" && st != null && tba_cn(st) == "MapState" && tba_brWhy() == "") {
    var w = tba_mwStep(st, k);
    if (k == "5") {
      if (!tba_mwMoved) { var rc = ["I", "key"]; tba_brCursorParts(rc, st); r.push(rc); }     // the cursor was already there: say where it is
      r.push(["C", "walk", "tail"]);
    }
    else r.push(tba_mwRec(["I", "key"], w));
  }
  r;
};

// ---- BRANCH MODE, the pad's form of the walk (owner ruling 4; since 2026-12-02 the pad's only, the keyboard has Ctrl).
// The left stick click turns it on and off on the mission map. While it is on, the d-pad is the walk's Ctrl and
// arrows, A is Ctrl+Enter and leaves the mode, B or the click leaves without moving. The library holds the game's
// own direction, select and cancel questions while the mode is on, and lets go by itself unless tba_brOk answers
// "ok" on every frame. So this section must never answer "ok" by accident: tba_brWhy names the first reason the
// mission map does not have the input, and only an empty reason, with the mode on, is "ok". (The walk on Ctrl uses
// the same tba_brWhy for its own hold.)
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
        // the walk's node, where the walk stands (it starts again first if the game's cursor or the party moved)
        tba_mwSync(st);
        var w0 = []; tba_mwWords(w0, st, tba_mwPath[tba_mwPath.length - 1]);
        r.push(tba_mwRec(["I", "key", "title", "Branch mode", ""], w0));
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
    // A: as Ctrl+Enter (the game's cursor onto the walk's node), and the mode ends. It does not enter the node:
    // select in free movement opens its menu.
    tba_mwStep(st, "5"); tba_brOn = false;
    var rec2 = ["I", "key", "title", "Free movement", ""];
    if (!tba_mwMoved) tba_brCursorParts(rec2, st);      // the cursor was already there: say where it is (after a move the game's own cursor line says it)
    r.push(rec2); r.push(["C", "branch", "0", "tail"]);
  }
  else if (k == "8" || k == "2" || k == "4" || k == "6") { r.push(tba_mwRec(["I", "key"], tba_mwStep(st, k))); r.push(["C", "branch", "ok"]); }
  r;
};

//@MAP_END
"tba ok"
