// readers/map.hx - THE MISSION MAP, THE MAP WALK, THE PAD'S BRANCH MODE, AND THE MAP'S OVERVIEW KEYS (the route
// summary, the points of interest, the marks).
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

///@MAP_START
// =====================================================================================================
// MISSION MAP (slice 4). The game's cursor moves over the nodes and shows no words until a node's menu opens.
// What is spoken for a node is what the map draws for it: the node's own picture as a word (the picture the
// game chose, so every reveal rule of the game is already in it), the noun the node menu's title stands for when
// that is another, then what only that title carries (a prisoner's class, a boss's name), whether it can be
// entered, and where it is. ONE SET OF NOUNS (owner rulings, 2026-12-04): a node is named the same way everywhere
// the mod names it (the cursor line, the panel, the map walk, the pad's branch mode), by tba_mapNameWords, never by
// the game's general menu titles ("Danger Detected", "Extreme Danger" and the rest). The game's own node menu,
// when it opens, is read as it is, its title included. Nothing is kept but the player's marks: every line is read
// when the cursor moves or a key is pressed.
// The map walk (Ctrl and the arrows; the pad's branch mode) follows the lines between nodes (each node's own list
// of the nodes it leads to and comes from) without moving the game's cursor. The plain arrows move the game's own
// cursor; the settings map_cursor and map_no_wrap can keep it to the nodes that still matter, make it follow the lines,
// or stop it wrapping (THE GAME'S CURSOR ON THE PLAIN ARROWS, 2026-12-06).
// =====================================================================================================
tba_mapKinds = new haxe.ds.StringMap();
tba_mapKinds.set("map_battle", "Battle"); tba_mapKinds.set("map_elite", "Elite"); tba_mapKinds.set("map_boss", "Boss");
tba_mapKinds.set("map_crystal", "Reinforcement"); tba_mapKinds.set("map_rescue", "Rescue"); tba_mapKinds.set("map_camp", "Camp");
tba_mapKinds.set("map_shop", "Vendor"); tba_mapKinds.set("map_other", "Unknown");

// the game's general menu titles (MapState.update, MapState.hx lines 837 to 845), each with the noun it stands for
// (owner ruling, 2026-12-04). The titles themselves are never said: they name a category, not a node.
tba_mapGeneric = new haxe.ds.StringMap();
tba_mapGeneric.set("Danger Detected", "Battle"); tba_mapGeneric.set("Scan: Unknown", "Unknown"); tba_mapGeneric.set("Extreme Danger", "Elite");
tba_mapGeneric.set("Boss Level Danger", "Boss"); tba_mapGeneric.set("Potential Recruit", "Rescue"); tba_mapGeneric.set("Reinforcement", "Reinforcement");
tba_mapGeneric.set("Vending Machine", "Vendor"); tba_mapGeneric.set("Camp Site", "Camp");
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
// the general title the node's menu shows, by the game's own rule (MapState.update, lines 822 to 845, where the menu
// is opened): the Research Lab's portal upgrade decides "Scan: Unknown" against "Danger Detected" and "Potential
// Recruit" against "Rescue: " and the class; a Singularity run counts as upgrade level 3
tba_mapGenTitle = function(em, e) {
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
  }
  r;
};
// the encounter's own title, which the menu shows in place of the general one (lines 849 to 855): for a boss or
// mid-boss with "achievements" only once that boss has been seen; "" when there is none or it is not shown yet
tba_mapOwnTitle = function(e) {
  var d = e.encounterData; var r = "";
  if (d != null) {
    var t = Reflect.field(d, "title");
    if (t != null) {
      var ty = Std.string(Reflect.field(d, "type"));
      if (ty == "boss" || ty == "midboss") { var ach = Reflect.field(d, "achievements"); if (ach == null || Unlocks.hasBossBeenSeen(ach[0]) == true) r = Std.string(t); }
      else r = Std.string(t);
    }
  }
  r;
};
// the title the node's menu shows, whole (the dev tools' snapshots read it). Never said whole: its noun and what
// only it carries are (tba_mapMenuNoun, tba_mapSpecific).
tba_mapTitle = function(em, e) { var o = tba_mapOwnTitle(e); o != "" ? o : tba_mapGenTitle(em, e); };
// the picture's word for a node (tba_mapKinds); a node drawn with its own picture is "Boss" (MapNode.new gives one
// only from an encounter's "iconFrame", and in this build only bosses and mid-bosses have one); no picture "Unknown"
tba_mapNoun = function(st, e) {
  var fr = tba_mapFrame(st, e); var kind = tba_mapKinds.get(fr);
  if (kind == null) kind = fr != "" ? "Boss" : "Unknown";
  kind;
};
// the noun the node menu's title stands for (owner ruling, 2026-12-04), from the general title the game works out
// under its own reveal rules (an own title stands in for it on screen; in this build only a boss's or mid-boss's,
// whose general title is "Boss Level Danger" in any case); "" for a node already done, which opens no menu
// (MapState.update line 801: "noselect.ogg"), or for one with no data
tba_mapMenuNoun = function(em, e) {
  var r = "";
  if (e.complete != true) {
    var g = tba_mapGenTitle(em, e);
    if (g.substr(0, 8) == "Rescue: ") r = "Rescue";
    else { var k = tba_mapGeneric.get(g); if (k != null) r = k; }
  }
  r;
};
// what only the node menu's title carries, said after the nouns, or "": the encounter's own title, less a leading
// "Danger: " (the only own titles in this build are a boss's or mid-boss's "Danger: <name>", shown by the game
// under the same rule as the boss's own picture), or else the prisoner's class from "Rescue: <class>" (the game's
// "???" for a prisoner with no class is not a name). A node already done opens no menu, so it has none.
tba_mapSpecific = function(em, e) {
  var r = "";
  if (e.complete != true) {
    var o = tba_mapOwnTitle(e);
    if (o != "") { if (!tba_mapGeneric.exists(o)) r = o.substr(0, 8) == "Danger: " ? o.substr(8) : o; }
    else { var g = tba_mapGenTitle(em, e); if (g.substr(0, 8) == "Rescue: ") { r = g.substr(8); if (r == "???") r = ""; } }
  }
  r;
};
// the words that name a node, the same wherever the mod names one (owner rulings of 2026-12-04): the picture's word;
// then the menu's noun when it is another ("Unknown, Battle": a battle beyond the portal's scan is drawn as unknown,
// and its menu says "Danger Detected"); then what only the title carries ("Rescue, Fire Mage", "Boss, Sin")
tba_mapNameWords = function(st, e) {
  var n = tba_mapNoun(st, e); var m = tba_mapMenuNoun(st.encounterMap, e); var s = tba_mapSpecific(st.encounterMap, e);
  var w = [n]; if (m != "" && m != n) w.push(m); if (s != "") w.push(s);
  w;
};
tba_mapName = function(st, e) { tba_mapNameWords(st, e).join(", "); };
// the one kind a node counts as where it can be only one (the route summary, the points of interest, the marks'
// names): the menu's noun when there is one, since it carries more (owner ruling, 2026-12-04: the camps drawn as
// unknown count as Camp, the events drawn as a boss as Unknown, battles beyond the scan as Battle), else the
// picture's word. The menu is the game's own for any node not done, so no reveal rule is crossed.
tba_mapKind = function(st, e) { var m = tba_mapMenuNoun(st.encounterMap, e); m != "" ? m : tba_mapNoun(st, e); };
// a node's place as two bare numbers (owner design, 2026-12-02): the column, which is the game's own x (the start
// node is 0), and the row numbered 1 to 7 from the top (the game's y plus 4; the centre row is 4)
tba_mapPlace = function(e) { e.x + " " + (e.y + 4); };
tba_mapSections = function(em) { var n = 0; for (e in em.getAllEncounters()) if (e.depth != null && e.depth + 1 > n) n = e.depth + 1; n; };

// a node's words. Style "c" (the cursor) and "r" (the panel's first line): the node's name words, "can enter" for
// one of the party's next steps, "mission exit", the place, extra (a word put after the place: a point of
// interest's place in its list, "2 of 4"), on the cursor line only "fork, 3 ways" for a node with more than one way on
// (tba_mapForkWord, 2026-12-06; the panel says "3 ways on" on a line of its own), then while there are marks "marked"
// and the course (MARKS, below).
// Style "s" (inside a list): the name or state only, no marks; tba_mapShort adds the place. (Owner rulings of
// 2026-12-02: the place is two bare numbers; a node the party cannot enter now gets no word for that, so "can
// enter" alone marks the party's next steps. Of 2026-12-04: one set of nouns everywhere.)
tba_mapSecSaid = -1;
tba_mapNodeParts = function(rec, st, e, style, extra) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter();
  var here = cur == e; var can = tba_mapCanEnter(em, e);
  var words = [];
  if (here) words.push("Party is here");
  else if (e.complete == true) words.push("Visited");
  else {
    for (nw in tba_mapNameWords(st, e)) words.push(nw);
    if (style != "s" && can) words.push("can enter");
  }
  if (e.isExit == true && style != "s" && !here) words.push("mission exit");
  var first = true;
  for (w in words) { rec.push(first ? "label" : "state"); rec.push(w); rec.push(""); first = false; }
  if (style != "s") {
    rec.push("state"); rec.push(tba_mapPlace(e)); rec.push("");
    if (extra != null && extra != "") { rec.push("state"); rec.push(extra); rec.push(""); }
    var fk = style == "c" ? tba_mapForkWord(st, e) : ""; if (fk != "") { rec.push("state"); rec.push(fk); rec.push(""); }      // (the panel has its own "3 ways on" line)
    for (g in tba_mkNodeWords(st, e, true)) { rec.push("state"); rec.push(g); rec.push(""); }
  }
  0;
};
// the section of the map (one run of paths ending in a camp and a boss), said when it is another than the last one said
tba_mapSectionPart = function(rec, em, e) {
  var secs = tba_mapSections(em);
  if (secs > 1 && e.depth != null && e.depth != tba_mapSecSaid) { tba_mapSecSaid = e.depth; rec.push("state"); rec.push("section " + (e.depth + 1) + " of " + secs); rec.push(""); }
  0;
};
tba_mapShort = function(st, e) { var p = []; tba_mapNodeParts(p, st, e, "s", null); var w = []; var i = 1; while (i < p.length) { w.push(p[i]); i += 3; } w.join(", ") + " " + tba_mapPlace(e); };
// after a key that changed what the cursor line says (a mark set or cleared), the cursor line as it now reads is
// taken as said, so the look that follows does not say it again: the key's own line has said what changed
tba_mapQuiet = function(st) {
  var em = st.encounterMap; var e = em == null ? null : em.getEncounter(st.pointerX, st.pointerY);
  if (e != null && tba_focus == st && tba_item == st._pointer) { var p = []; tba_mapNodeParts(p, st, e, "c", null); tba_itemKey = p.join("|"); }
  0;
};

// a counter box as the screen shows it: the number and the box's small title ("126 Particles")
tba_mapCounter = function(c) {
  var r = "";
  if (c != null && tba_shown(c)) {
    var ls = tba_gather(c, [], 0); var t = tba_titleLabel(Reflect.field(c, "smallTitle")); var w = [];
    for (l in ls) if (l != t) w.push(tba_trim(tba_lt(l)));
    // (2026-12-07, batch 3, the log review's finding 15) the box's title after a count of 1 is said in the singular, "1
    // Encyclopedia" (it said "1 Encyclopedias")
    if (tba_has(t)) w.push(tba_countNoun(w.length == 1 ? w[0] : "", tba_trim(tba_lt(t))));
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
// a map screen seen for the first time (the game makes the screen anew whenever it comes back to the map, so this
// is the event "the map screen returns", after a move of the party among others): it is counted, the section word
// is said again, and the marks are brought up to date (tba_mkArrive)
tba_mapSeq = 0; tba_mapSeqState = null;
tba_mapScreen = function(st) {
  if (st != tba_mapSeqState) { tba_mapSeqState = st; tba_mapSeq++; tba_mapSecSaid = -1; tba_mkArrive(st); }
  0;
};
// a map with no fork anywhere: no node has two or more lines on (the count the cursor's fork word uses). The prologue's
// map is one line of seven nodes; with no word for that, Ctrl+Up's "No fork" read as something broken (R1, item 35).
tba_mapLinear = function(em) { var r = true; for (e in em.getAllEncounters()) if (e.children != null && e.children.length >= 2) r = false; r; };
// said once on arriving at the map (and again when a counter changes): the screen's name, its size, "one path, no
// forks" on a map with no fork (2026-12-06, item 35: from the map's own graph, so the same map always says it), the
// counters; on the first saying for this map screen only, the marks the party's move has left out of reach ("Off
// course: Camp 7 2"), which are then dropped
tba_mapArrival = function(st) {
  tba_mapScreen(st);
  var em = st.encounterMap; var b = em.getBounds(); var secs = tba_mapSections(em);
  var line = "Mission map, " + (b[2] - b[0] + 1) + " columns" + (secs > 1 ? ", " + secs + " sections" : "") + (tba_mapLinear(em) ? ", one path, no forks" : "");
  var cs = tba_mapCounters(st, false);
  var parts = ["title", line, ""];
  if (cs.length > 0) { parts.push("title"); parts.push(cs.join(", ")); parts.push(""); }
  if (tba_mkOff != "" && tba_mkOffSeq == tba_mapSeq && Std.string(tba_preKey).indexOf(tba_mapSeq + "|") != 0) { parts.push("word"); parts.push(tba_mkOff); parts.push(""); }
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
// fb: the row word said right after the name, "front" or "back", or "" for none. The map's 1 to 6 pass their place's
// row (2026-12-07, tba_mapFaceLine); the panel's list of heroes passes none. The skill point mark is a picture with no
// count drawn in it (FaceIcon.new L83 to L91, "skill_point_tiny.png"), so no number is said for it.
tba_faceWords = function(f) { tba_faceWordsP(f, ""); };
tba_faceWordsP = function(f, fb) {
  var t = tba_name(f.character);
  if (fb != null && fb != "") t += ", " + fb;
  if (f.bg != null && f.bg.animation != null && f.bg.animation.name != null) t += ", health " + Std.string(f.bg.animation.name);
  if (f.stbar != null && tba_shown(f.stbar)) { var pc = Math.round(f.stbar.percent); t += ", stamina " + (pc >= 100 ? "full" : (pc <= 0 ? "empty" : pc + " percent")); }
  if (tba_spBadgeOn(f.skillPointIcon)) t += ", skill point";      // (batch 3 item 46: core.hx tba_spBadgeOn)
  t;
};
tba_mapHeroes = function(st) { var w = []; for (f in tba_mapFaces(st)) w.push(tba_faceWords(f)); w; };
// Q7-KEYS: 1 to 6 on the map, one face as a short composed glance (owner ruling, about 12:05): "Zeke, health green,
// stamina full, skill point"; a place with no face is "empty".
// BY PLACE (owner, 2026-12-06, batch item 16): the number is the hero's place in the formation, as in battle, not the
// face's drawn order: 1 to 3 the front row and 4 to 6 the back row, each top to bottom (partyPosition 0 to 5), so a
// number means the same hero on the map and in battle. THE ROW (owner, 2026-12-07, as in battle's quick checks): right
// after the name, a bare "front" or "back", always, and no number: "Zeke, front, health green, stamina full, skill
// point"; a place with no hero "empty, back". (Until then the row came last, "..., front row", by batch item 16.)
// ONLY THE PARTY (2026-12-07, owner, in play: 1 said "Ishikawa, front, ..." where Formation had Wensho in place 1):
// the map also draws the reserve's faces, and a reserve hero keeps a partyPosition from an earlier place, so a face
// counts only when its hero is one of Party.members (as L's tba_spParty reads them); if the members cannot be read,
// every face counts, as before.
tba_mapFaceLine = function(st, n) {
  var f = null; var pm = Reg.party; var ms = pm == null ? null : Reflect.field(pm, "members");
  for (x in tba_mapFaces(st)) {
    var inP = ms == null; if (ms != null) for (m in ms) if (m == x.character) inP = true;
    var pp = Reflect.field(x.character, "partyPosition"); if (inP && pp != null && pp == n - 1) f = x;
  }
  var fb = tba_fbWord(n - 1);
  var out = [f == null ? ["I", "review", "label", "empty", "", "state", fb, ""] : ["I", "review", "label", tba_faceWordsP(f, fb), ""]]; out;
};
// the text the map screen shows after "Seed:" (MapState.create makes that label on every map screen: "Seed: " and
// the seed, or "null"), or "" when none is shown
tba_mapSeed = function(st) {
  var seed = "";
  if (st != null && st.members != null) for (m in st.members) if (seed == "" && m != null && tba_shown(m) && (Std.is(m, tba_Label) || Std.is(m, tba_FlxText))) {
    var t = tba_lt(m); if (t != null) { var at = Std.string(t).indexOf("Seed:"); if (at >= 0) seed = tba_trim(Std.string(t).substr(at + 5)); }
  }
  seed;
};
// Q7-KEYS: Ctrl+C on the map reads the seed and copies exactly the text the game shows after "Seed:" (owner ruling,
// about 12:00); the library puts it on the clipboard through SDL's own call
tba_seedKey = function(st) {
  var seed = tba_mapSeed(st); var out = [];
  if (seed == "") out.push(["I", "key", "word", "No seed shown", ""]);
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
// nodes in the map's own reading order: by column, then by row from the top
tba_mapSorted = function(list) {
  var a = list.copy();
  a.sort(function(p, q) { p.x < q.x ? -1 : (p.x > q.x ? 1 : (p.y < q.y ? -1 : (p.y > q.y ? 1 : 0))); });
  a;
};

// ---- THE MAP WALK (owner design, 2026-12-02; it replaces the route tree and the keyboard's branch mode). A virtual
// cursor over the node graph, driven by Ctrl and the arrows on the mission map (and on the pad by the branch mode
// below). It goes only to nodes the party can still reach (the party's node and every node its lines lead to),
// never behind the party, and it never moves the game's cursor except on Ctrl+Enter.
//   - Where it starts: the node under the game's cursor when the party can still reach it, else the party's node.
//     It keeps its place between keys and when Ctrl is let go. It starts again, its history cleared, when the
//     game's cursor is moved by the game itself (its arrows, the mouse) or by the points of interest, when the party
//     moves, or when the map screen is made again. A move of the game's cursor by Ctrl+Enter does not start it again.
//   - Its words for a node: the node's name words (tba_mapNameWords, the same as the cursor line's) and the place,
//     "Vendor 6 3", "Rescue, Fire Mage 4 3", "Unknown, Battle 5 5"; the party's node "Party is here 3 4"; the exit
//     adds "exit". While there are marks, a marked node adds "marked", and the node the walk comes to rest on adds
//     its course (MARKS, below). No general titles, no other states, no word for paths merging (owner rulings of
//     2026-12-02 and 2026-12-04).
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
//   - ONE NODE AT A TIME (the setting map_walk_one_node, owner, 2026-12-06, for a player's request; off by default, the
//     run above): Ctrl+Right one node on, naming it ("Battle 2 4"; "Boss 22 4, exit, End of map" on the last one); at
//     a fork onto the default branch, as the run does ("Fork, 3 ways: Battle 5 2, 1 of 3"); "End of map" where nothing
//     leads on. Ctrl+Left one node back the way the walk came: a fork branch is said as one ("Fork, 3 ways: ..."), the
//     walk's start as "Start, ...", any other node by its words; with nothing behind it, back to the nearest parent
//     the party can reach, as the run does. Ctrl+Up, Ctrl+Down and Ctrl+Enter are the same either way. The pad's branch
//     mode follows the same setting.
// tba_mwPath holds the walk's nodes in order, the last being where it stands. tba_mwRooted says whether the first
// is the walk's start (false: it is the fork before a branch found by stepping back past the start). tba_mwWalked
// says whether the walk has moved since it last started (the route summary then counts from the walk's node).
tba_mwPath = []; tba_mwRooted = true; tba_mwState = null; tba_mwParty = null; tba_mwPX = -999; tba_mwPY = -999; tba_mwStale = true; tba_mwMoved = false; tba_mwWalked = false;
tba_mwOne = false;      // the setting map_walk_one_node; the library sets it after loading (Chronophone.ini)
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
// a node's words in the walk, added to the list w; guide: the walk comes to rest on this node, so its course is said
tba_mwWords = function(w, st, e, guide) {
  var t = e == st.encounterMap.getCurrentEncounter() ? "Party is here" : tba_mapName(st, e);
  w.push(t + " " + tba_mapPlace(e));
  if (e.isExit == true) w.push("exit");
  for (g in tba_mkNodeWords(st, e, guide)) w.push(g);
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
// the walk still stands where its keys left it: nothing has made it start again since (the checks of tba_mwSync)
tba_mwLive = function(st) {
  var em = st.encounterMap;
  st == tba_mwState && em.getCurrentEncounter() == tba_mwParty && !tba_mwStale && st.pointerX == tba_mwPX && st.pointerY == tba_mwPY && tba_mwPath.length > 0;
};
// before each key: start the walk again when the game's cursor, the party or the map screen has changed
tba_mwSync = function(st) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter();
  if (st != tba_mwState || cur != tba_mwParty || tba_mwStale || st.pointerX != tba_mwPX || st.pointerY != tba_mwPY || tba_mwPath.length == 0) {
    tba_mwState = st; tba_mwParty = cur; tba_mwPX = st.pointerX; tba_mwPY = st.pointerY; tba_mwStale = false; tba_mwWalked = false;
    var g = em.getEncounter(st.pointerX, st.pointerY); var start = cur;
    if (g != null && tba_mwReach(em).get(g.x + "," + g.y) == g) start = g;
    tba_mwPath = [start]; tba_mwRooted = true;
  }
  0;
};
// a fork branch the walk stands on, tba_mwPath[i], with the fork tba_mwPath[i - 1]: "Fork, 3 ways: Battle 5 2, 1 of 3"
tba_mwForkWords = function(w, st, i) {
  var kids = tba_mwKids(tba_mwPath[i - 1]); var b = tba_mwPath[i];
  w.push("Fork, " + kids.length + " ways:"); tba_mwWords(w, st, b, true); w.push((kids.indexOf(b) + 1) + " of " + kids.length);
  0;
};
// Ctrl+Left with map_walk_one_node: one node back the way the walk came; with nothing behind it, the nearest parent
// the party can reach (tba_mwBack), as the run's step back does. The node it lands on is said as the run says it: the
// walk's start "Start, Party is here 3 4", a fork branch "Fork, 3 ways: Battle 5 2, 1 of 3" (so Ctrl+Up and Ctrl+Down
// work there), any other node by its words, "Battle 2 4". At the party's node it stays and says "Start" again.
tba_mwOneBack = function(st, w) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter(); var last = tba_mwPath.length - 1; var n = tba_mwPath[last];
  if (last > 0) tba_mwPath = tba_mwPath.slice(0, last);
  else if (n != cur) { var y = tba_mwBack(n, tba_mwReach(em)); tba_mwPath = [y == null ? cur : y]; tba_mwRooted = false; }
  var m = tba_mwPath.length - 1; var e = tba_mwPath[m];
  // a node reached with nothing behind it that is one branch of a fork: the fork is put behind it
  if (m == 0 && e != cur && !tba_mwRooted) { var z = tba_mwBack(e, tba_mwReach(em)); if (z != null && tba_mwKids(z).length >= 2) { tba_mwPath = [z, e]; m = 1; } }
  if (m == 0 && (tba_mwRooted || e == cur)) { tba_mwRooted = true; w.push("Start"); tba_mwWords(w, st, e, true); }
  else if (m >= 1 && tba_mwKids(tba_mwPath[m - 1]).length >= 2) tba_mwForkWords(w, st, m);
  else tba_mwWords(w, st, e, true);
  0;
};
// one walk key: "6" forward, "4" back, "8" the branch above, "2" the branch below, "5" the game's cursor onto the
// walk's node. Moves the walk and gives the words to say (fragments: the composer joins them with commas).
// tba_mwMoved says whether "5" moved the game's cursor.
tba_mwStep = function(st, k) {
  tba_mapScreen(st); tba_mwSync(st); tba_mwMoved = false;
  var em = st.encounterMap; var w = []; var last = tba_mwPath.length - 1; var n = tba_mwPath[last]; var before = n;
  if (k == "6") {
    var kids = tba_mwKids(n);
    if (kids.length == 0) w.push("End of map");
    else if (tba_mwOne) {
      // one node on (map_walk_one_node): the one node the line leads to, or at a fork its default branch
      if (kids.length == 1) { n = kids[0]; tba_mwPath.push(n); tba_mwWords(w, st, n, true); if (tba_mwKids(n).length == 0) w.push("End of map"); }
      else { var b1 = tba_mwDefault(kids, n, tba_mwDy(st, last)); tba_mwPath.push(b1); tba_mwForkWords(w, st, tba_mwPath.length - 1); }
    }
    else {
      while (kids.length == 1) { n = kids[0]; tba_mwPath.push(n); kids = tba_mwKids(n); tba_mwWords(w, st, n, kids.length == 0); }
      if (kids.length == 0) w.push("End of map");
      else {
        var b = tba_mwDefault(kids, n, tba_mwDy(st, tba_mwPath.length - 1));
        tba_mwPath.push(b); tba_mwForkWords(w, st, tba_mwPath.length - 1);
      }
    }
  }
  else if (k == "4" && tba_mwOne) tba_mwOneBack(st, w);
  else if (k == "8" || k == "2") {
    var sb = last > 0 ? tba_mwKids(tba_mwPath[last - 1]) : [];
    if (sb.length < 2 || sb.indexOf(n) < 0) w.push("No fork");
    else {
      var bj = sb.indexOf(n) + (k == "8" ? -1 : 1);
      if (bj >= 0 && bj < sb.length) { n = sb[bj]; tba_mwPath[last] = n; }
      tba_mwWords(w, st, n, true); w.push((sb.indexOf(n) + 1) + " of " + sb.length);
    }
  }
  else if (k == "4") {
    var hit = -1; var j = last - 1;
    while (j >= 1 && hit < 0) { if (tba_mwKids(tba_mwPath[j - 1]).length >= 2) hit = j; j--; }
    if (hit >= 1) { tba_mwPath = tba_mwPath.slice(0, hit + 1); tba_mwForkWords(w, st, hit); }
    else if (last > 0 && tba_mwRooted) { tba_mwPath = tba_mwPath.slice(0, 1); w.push("Start"); tba_mwWords(w, st, tba_mwPath[0], true); }
    else {
      // nothing behind the walk: back along the nearest parents the party can reach, to the first fork branch or
      // the party's node (which then becomes the walk's start)
      var reach = tba_mwReach(em); var cur = em.getCurrentEncounter(); var y = n == cur ? cur : tba_mwBack(n, reach); var done = false;
      while (!done) {
        if (y == null || y == cur) { tba_mwPath = [cur]; tba_mwRooted = true; w.push("Start"); tba_mwWords(w, st, cur, true); done = true; }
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
    if (st.pointerX != n.x || st.pointerY != n.y) { tba_mapMoveCursor(st, n); tba_mwMoved = true; }
    tba_mwPX = st.pointerX; tba_mwPY = st.pointerY;
  }
  if (k != "5" && tba_mwPath[tba_mwPath.length - 1] != before) tba_mwWalked = true;
  w;
};
// the game's cursor onto a node, by the game's own routines for a cursor move (MapState.deactivateMapNode, the
// pointer's place, activateMapNode, _updatePointerPosition), as its arrows do
tba_mapMoveCursor = function(st, n) {
  st.deactivateMapNode(st.pointerX, st.pointerY); st.pointerX = n.x; st.pointerY = n.y; st.activateMapNode(n.x, n.y); st._updatePointerPosition();
  0;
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

// ---- THE GAME'S CURSOR ON THE PLAIN ARROWS: THE HEM, FOLLOWING THE LINES, NO WRAPPING (owner rulings of 2026-12-06,
// items 14 and 28; the settings map_cursor and map_no_wrap, both 0 by default, the game's own movement as before).
//   - THE HEM: the nodes the focus may reach under map_cursor 1 and 2. The party's node, every node the party can still
//     reach (tba_mwReach), and the party's previous stops (tba_mcStops). A node on a branch the party left, which it
//     neither visited nor can reach, is out; a branch that rejoins is in from where the party can reach it. Worked out
//     at each press from the party's node and the game's own done marks, so it changes only when the party moves.
//     (Owner: "once a node ceases to be relevant to the player, their focus should likewise fail to reach it.")
//   - map_cursor 0, the game's own movement: the plain arrows are the game's, as before. With map_no_wrap, Up at a
//     column's top and Down at its bottom are kept from the game and the node is said again.
//   - map_cursor 1, the game's movement inside the hem. The library keeps the plain arrow from the game (keys.cpp,
//     THE MAP CURSOR; hooks.cpp, the hold, which answers the map's own question "not pressed"), and the readers work out
//     where the game would have gone by its own rule (MapState.update L732 to L792: Left the parent nearest in row,
//     Right the child nearest in row, at the same distance the upper; Up and Down the next node in the column, round
//     past its ends). When that node is outside the hem the cursor goes on in the same direction to the next node
//     inside it: in the column, the next node of the hem; to the left or right, the first of the game's own choices
//     there that is in the hem, else on from the game's own choice. The game's cursor is then moved by the game's own
//     routines (tba_mapMoveCursor) and the game's own cursor sound is played: before the game could move it, never as
//     a correction after.
//   - map_cursor 2, following the lines. Up and Down move among the branches (in the hem) of the node the cursor came
//     from, top to bottom; Right goes on along a line, onto the default branch at a fork (tba_mwDefault, the walk's
//     trajectory rule); Left goes back the way the cursor came, and past the party's node back through its previous
//     stops. The cursor's own way (tba_mcPath) starts again whenever the game's cursor was moved by anything else (the
//     mouse, the points of interest, Ctrl+Enter), the party moved or the map screen was made again; with nothing
//     behind it, the node it came from is the first of the game's own choices for Left that is in the hem. From a node
//     outside the hem (only the mouse can put the cursor there) a press goes as under map_cursor 1.
//   - map_no_wrap: at an end (a column's top or bottom; under map_cursor 2 the top or bottom branch) the press is kept
//     from the game and the node is said again. Left and Right never wrap, in the game or here.
//   - Wherever no node of the hem lies that way, the cursor stays and the node is said again, through the edge repeat
//     (tba_navJp, core.hx): the press is never dead.
//   - Ctrl and the arrows are still the map walk's, unchanged. W A S D and the pad's d-pad are the game's at every level.
// The library hands the readers each plain arrow it kept as a letter (sync.hx): "k" up, "j" down, "h" left, "l" right.
tba_mapCursor = 0; tba_mapNoWrap = false;      // the settings map_cursor and map_no_wrap; the library sets them after loading (Chronophone.ini)
tba_mcLetters = "kjhl";
tba_SoundMgr = Type.resolveClass("timegame.SoundManager");
tba_mcPath = []; tba_mcState = null; tba_mcParty = null; tba_mcPX = -999; tba_mcPY = -999;
// the settings as they are in force: only when the library's hold is placed (tba_brAvail) can it keep an arrow from the game
tba_mcLevel = function() { tba_brAvail == true ? tba_mapCursor : 0; };
tba_mcNoWrap = function() { tba_brAvail == true && tba_mapNoWrap == true; };
// the party's previous stops, the nearest first: back from the party's node through its done parents. The game marks a
// node done when the party's stop there ends (Unlocks.setVisitedMapNode, from EncounterState.saveMapState through
// returnToMapState, and from BattleState.endBattle; a reinforcement or rescue node the same way, through
// RescueEncounterState.returnToMapState; the teleport event moves no one on the map), and the party only ever moves from
// its node to one its node leads to (MapState.onNodeMenuSelect, Encounter.isChildOf), so the done parents are its way.
// The map's start node counts as a stop whether or not the game marks it done.
tba_mcStops = function(em) {
  var r = []; var n = em.getCurrentEncounter(); var go = n != null;
  while (go) {
    var ps = []; var roots = [];
    if (n.parents != null) for (p in n.parents) { if (p.complete == true) ps.push(p); if (p.parents == null || p.parents.length == 0) roots.push(p); }
    if (ps.length == 0 && roots.length == 1) ps.push(roots[0]);
    if (ps.length == 0 || r.length > 64) go = false;
    else { n = tba_byRow(ps, n.y)[0]; if (r.indexOf(n) >= 0) go = false; else r.push(n); }
  }
  r;
};
// the hem, by place ("x,y"): every node the party can still reach (its own node among them), and its previous stops
tba_mcHem = function(em) { var h = tba_mwReach(em); for (s in tba_mcStops(em)) h.set(s.x + "," + s.y, s); h; };
// is a node allowed: in the hem, or any node when hem is null (the game's own movement)
tba_mcIn = function(hem, n) { n != null && (hem == null || hem.get(n.x + "," + n.y) == n); };
// the next node in column x from row y, a row at a time (step -1 up, 1 down), that is allowed; round past the column's
// ends when wrap is true, as the game's own Up and Down go (MapState.update L770 to L792, from getBounds' top and bottom
// rows); null when there is none but the node itself
tba_mcCol = function(em, x, y, step, wrap, hem) {
  var b = em.getBounds(); var lo = b[1]; var hi = b[3]; var r = null; var yy = y; var n = 0; var go = true;
  while (go && n <= hi - lo + 2) {
    yy += step; n++;
    if (yy < lo || yy > hi) { if (wrap) yy = step < 0 ? hi : lo; else go = false; }
    if (go && yy == y) go = false;
    if (go) { var c = em.getEncounter(x, yy); if (c != null && tba_mcIn(hem, c)) { r = c; go = false; } }
  }
  r;
};
// map_cursor 0 and 1: where a press goes from node e (d: 0 up, 1 down, 2 left, 3 right), by the game's own rule, kept to
// the hem when there is one; null when nothing allowed lies that way
tba_mcStep = function(em, e, d, hem, wrap) {
  var t = null;
  if (d < 2) t = tba_mcCol(em, e.x, e.y, d == 0 ? -1 : 1, wrap, hem);
  else {
    var n = e; var guard = 0;
    while (t == null && n != null && guard < 64) {
      var opts = tba_byRow(d == 2 ? (n.parents == null ? [] : n.parents) : (n.children == null ? [] : n.children), n.y);
      for (o in opts) if (t == null && tba_mcIn(hem, o)) t = o;
      n = opts.length > 0 ? opts[0] : null; guard++;
    }
  }
  t;
};
// the nodes a node leads to that are in the hem, top to bottom; and the first of the game's own choices for Left in it
tba_mcKids = function(n, hem) { var a = []; for (k in tba_mwKids(n)) if (tba_mcIn(hem, k)) a.push(k); a; };
tba_mcBack = function(n, hem) { var r = null; if (n.parents != null) for (p in tba_byRow(n.parents, n.y)) if (r == null && tba_mcIn(hem, p)) r = p; r; };
// map_cursor 2: where a press goes from node e along the lines, and the cursor's own way kept up to date
tba_mcFollow = function(st, em, e, d, hem, wrap) {
  var cur = em.getCurrentEncounter();
  if (st != tba_mcState || cur != tba_mcParty || st.pointerX != tba_mcPX || st.pointerY != tba_mcPY || tba_mcPath.length == 0 || tba_mcPath[tba_mcPath.length - 1] != e) { tba_mcState = st; tba_mcParty = cur; tba_mcPath = [e]; }
  var t = null; var last = tba_mcPath.length - 1;
  if (!tba_mcIn(hem, e)) { t = tba_mcStep(em, e, d, hem, wrap); if (t != null) tba_mcPath = [t]; }
  else if (d < 2) {
    // the branches of the node the cursor came from
    var pred = last > 0 ? tba_mcPath[last - 1] : tba_mcBack(e, hem);
    var sb = pred == null ? [] : tba_mcKids(pred, hem); var i = sb.indexOf(e);
    if (i >= 0 && sb.length >= 2) {
      var j = i + (d == 0 ? -1 : 1);
      if (j < 0 || j >= sb.length) j = wrap ? (j + sb.length) % sb.length : -1;
      if (j >= 0 && sb[j] != e) { t = sb[j]; if (last > 0) tba_mcPath[last] = t; else tba_mcPath = [pred, t]; }
    }
  }
  else if (d == 2) {
    // back the way the cursor came; with nothing behind it, the first of the game's own choices for Left in the hem
    // (from the party's node, its last stop)
    if (last > 0) { t = tba_mcPath[last - 1]; tba_mcPath = tba_mcPath.slice(0, last); }
    else { t = tba_mcBack(e, hem); if (t != null) tba_mcPath = [t]; }
  }
  else {
    // on along the line; at a fork the branch that keeps the trajectory of the step into it (the cursor's own step, or
    // at the party's node the party's own last move), else the top branch
    var kids = tba_mcKids(e, hem);
    if (kids.length == 1) t = kids[0];
    else if (kids.length >= 2) {
      var dy = null;
      if (last > 0) dy = e.y - tba_mcPath[last - 1].y;
      else if (e == cur) { var ss = tba_mcStops(em); if (ss.length > 0) dy = e.y - ss[0].y; }
      t = tba_mwDefault(kids, e, dy);
    }
    if (t != null) tba_mcPath.push(t);
  }
  t;
};
// the game's own cursor sound, as its arrows play it (MapState.update L792: SoundManager.playSound("cursor.ogg"))
tba_mcSound = function() { if (tba_SoundMgr != null) tba_SoundMgr.playSound("cursor.ogg"); 0; };
// a plain arrow the library kept from the game ("k", "j", "h", "l"): the game's cursor moved by the game's own routines,
// or at an end said again. The library hands it over only when its hold kept that press from the map's own question, so
// a press handed over here is never also the game's.
tba_mcKey = function(k) {
  var out = []; var d = tba_mcLetters.indexOf(k); var st = Reg.getBottomLevelState(); var why = tba_brWhy();
  if (why != "") out.push(["C", "log", "map cursor: an arrow kept from the game came when the map no longer had the input (" + why + "); the cursor was not moved"]);
  else {
    tba_mapScreen(st);
    var em = st.encounterMap; var e = em.getEncounter(st.pointerX, st.pointerY); var t = null; var lv = tba_mcLevel(); var wrap = !tba_mcNoWrap();
    if (e != null) {
      var hem = lv >= 1 ? tba_mcHem(em) : null;
      t = lv == 2 ? tba_mcFollow(st, em, e, d, hem, wrap) : tba_mcStep(em, e, d, hem, wrap);
    }
    if (t != null && t != e) { tba_mapMoveCursor(st, t); tba_mcSound(); }
    else { var bits = [1, 2, 4, 8]; tba_navJp = bits[d]; }      // EDGE REPEAT (core.hx): the look that follows says the node again
    tba_mcPX = st.pointerX; tba_mcPY = st.pointerY;
  }
  out;
};
// the directions of plain arrow the library is to keep from the game this frame (1 up, 2 down, 4 left, 8 right), asked
// by the library on every frame in which the mission map has the input (pump.cpp, walk_frame): none at the defaults; all
// four under map_cursor 1 and 2; with map_no_wrap alone, Up at the top of the cursor's column and Down at its bottom.
// Given as text ("0" to "15"), as the library reads tba_brWhy's answer.
tba_mcDirs = function() {
  var m = 0; var lv = tba_mcLevel();
  if (lv >= 1) m = 15;
  else if (tba_mcNoWrap()) {
    var st = Reg.getBottomLevelState(); var em = st == null ? null : st.encounterMap; var e = em == null ? null : em.getEncounter(st.pointerX, st.pointerY);
    if (e != null) { if (tba_mcCol(em, e.x, e.y, -1, false, null) == null) m += 1; if (tba_mcCol(em, e.x, e.y, 1, false, null) == null) m += 2; }
  }
  "" + m;
};
// "FORK" ON THE CURSOR LINE (item 28, a player's request, 2026-12-06: "consider announcing forks"): a node with
// more than one way on says "fork, 3 ways" after its place, as the walk names its forks; with map_no_wrap just "fork"
// (the ends tell the count). The ways on are its lines to the next column; under map_cursor 1 and 2 only the lines into
// the hem (a previous stop of the party's has one).
tba_mapForkWord = function(st, e) {
  var n = 0;
  if (e.children != null) {
    if (tba_mcLevel() >= 1) { var hem = tba_mcHem(st.encounterMap); for (c in e.children) if (tba_mcIn(hem, c)) n++; }
    else n = e.children.length;
  }
  n < 2 ? "" : (tba_mcNoWrap() ? "fork" : "fork, " + n + " ways");
};
// ---- THE NEXT STEPS (T on the mission map; owner, 2026-12-06: "T doesn't do anything on the map does it? For
// trajectory?"). The party's next steps, top to bottom, each in the walk's words with its course while there are marks:
// "Next: Battle 1 3, on course; Elite 1 5, away from Camp"; with no marks the nodes alone, "Next: Battle 1 3; Elite 1
// 5"; "End of map" where nothing leads on. A read only, so it also works with a menu over the map, as the route summary
// does. (Shift+T and Ctrl+Shift+T keep "No turn order here" on the map.)
tba_nextKey = function(st) {
  tba_mapScreen(st);
  var em = st.encounterMap; var cur = em == null ? null : em.getCurrentEncounter(); var rec = ["I", "key"];
  if (cur == null) { rec.push("word"); rec.push("No map here"); rec.push(""); }
  else {
    var kids = tba_mwKids(cur);
    if (kids.length == 0) { rec.push("state"); rec.push("End of map"); rec.push(""); }
    else {
      rec.push("state"); rec.push("Next:"); rec.push("");
      for (i in 0...kids.length) {
        var w = []; tba_mwWords(w, st, kids[i], true);
        if (i < kids.length - 1) w[w.length - 1] = w[w.length - 1] + ";";
        for (x in w) { rec.push("state"); rec.push(x); rec.push(""); }
      }
    }
  }
  var out = [rec]; out;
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
  if (e != null) tba_mapNodeParts(rec, st, e, "c", null);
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
        tba_mapScreen(st); tba_mwSync(st);
        var w0 = []; tba_mwWords(w0, st, tba_mwPath[tba_mwPath.length - 1], true);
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

// =====================================================================================================
// THE MAP'S OVERVIEW KEYS (owner design, 2026-12-04; the ideas adapted from Say the Spire 2's map navigation, none
// of its code). The game's own cursor can rest on any node, so each works from wherever the player's focus is.
// The keys reach the readers as letters (keys.cpp): "r" the route summary (Ctrl+R), "," and "." the points of
// interest (comma and period; the pad's right stick left and right), "/" a mark (slash), "?" every mark cleared
// (Ctrl+Shift+slash). Off the mission map each says "No map here".
// =====================================================================================================
tba_mapKey = function(st, k, onMap) {
  var em = onMap ? st.encounterMap : null; var r = null;
  if (em == null || em.getCurrentEncounter() == null || em.getEncounter(st.pointerX, st.pointerY) == null) r = [["I", "key", "word", "No map here", ""]];
  else if (k == "r") r = [tba_rsKey(st)];
  else if (k == "," || k == ".") r = tba_poiKey(st, k);
  else r = tba_mkKey(st, k);
  r;
};

// ---- THE ROUTE SUMMARY (Ctrl+R). From the walk's node once the player has walked (the walk has moved since it last
// started, and nothing has started it again since), otherwise from the node under the game's cursor, whether or not
// the party can reach it: for each kind (tba_mapKind), the fewest and the most nodes of that kind on any route from
// that node to the end of the map, the node itself counted. "Elite 1 to 2, Vendor 0 to 1, Camp 1, Battle 3 to 5":
// in this order, a kind no route meets left out; "End of map" when nothing is ahead. The Boss that ends every route
// (a boss with nothing after it) is left out; a boss or mid-boss further back is counted. A node already done has no
// kind (the map draws it as a plain dot) and counts as nothing. No kept names, nothing of the marks.
tba_rsOrder = ["Elite", "Vendor", "Camp", "Rescue", "Reinforcement", "Unknown", "Battle", "Boss"];
tba_rsOwn = function(st, n) {
  var r = -1;
  if (n.complete != true) {
    var k = tba_mapKind(st, n);
    if (!(k == "Boss" && (n.children == null || n.children.length == 0))) r = tba_rsOrder.indexOf(k);
  }
  r;
};
tba_rsKey = function(st) {
  tba_mapScreen(st);
  var em = st.encounterMap; var e = null;
  if (tba_mwWalked && tba_mwLive(st)) e = tba_mwPath[tba_mwPath.length - 1];
  if (e == null) e = em.getEncounter(st.pointerX, st.pointerY);
  // every node from the right-hand end (a node's lines lead only to the next column): its own kind, then for each
  // kind the fewest and the most along any route from it, [fewest, most] per kind in tba_rsOrder's order
  var all = em.getAllEncounters().copy(); var nk = tba_rsOrder.length; var rg = new haxe.ds.StringMap();
  all.sort(function(p, q) { p.x > q.x ? -1 : (p.x < q.x ? 1 : 0); });
  for (n in all) {
    var own = tba_rsOwn(st, n); var kids = n.children == null ? [] : n.children; var cnt = [];
    for (i in 0...nk) {
      var lo = -1; var hi = 0;
      for (c in kids) { var cr = rg.get(c.x + "," + c.y); if (cr != null) { if (lo < 0 || cr[i * 2] < lo) lo = cr[i * 2]; if (cr[i * 2 + 1] > hi) hi = cr[i * 2 + 1]; } }
      if (lo < 0) lo = 0;
      var o = own == i ? 1 : 0;
      cnt.push(lo + o); cnt.push(hi + o);
    }
    rg.set(n.x + "," + n.y, cnt);
  }
  var w = []; var me = e == null ? null : rg.get(e.x + "," + e.y);
  if (me != null) for (i2 in 0...nk) if (me[i2 * 2 + 1] > 0) w.push(tba_rsOrder[i2] + " " + (me[i2 * 2] == me[i2 * 2 + 1] ? "" + me[i2 * 2] : me[i2 * 2] + " to " + me[i2 * 2 + 1]));
  if (w.length == 0) w.push("End of map");
  tba_mwRec(["I", "key"], w);
};

// ---- THE POINTS OF INTEREST (comma the previous, period the next; the pad's right stick left and right). The list:
// the nodes the party can still reach (tba_mwReach) but its own, of the kinds the settings file names
// (map_points_of_interest, by tba_mapKind; default Elite, Vendor, Camp, Rescue, Reinforcement, Boss), in the map's
// reading order (by column, then by row from the top). A key MOVES THE GAME'S CURSOR there by the game's own
// routines (as Ctrl+Enter does for the walk), and says the cursor line with the place in the list after the
// place: "Vendor, can enter, 6 3, 2 of 4"; the look that follows does not say it again. From a node not in the list
// the next is the first after it in that order, the previous the last before it. At either end the press says the
// same node again (owner rule: no dead presses); from past the last node the next is the last, from before the first
// the previous is the first. Only while the mission map has the input (tba_brWhy), else "Not available right now".
tba_poiKinds = "elite, vendor, camp, rescue, reinforcement, boss";   // the settings file's words (the library sets this at start)
tba_poiSet = function() {
  var s = new haxe.ds.StringMap();
  for (wd in Std.string(tba_poiKinds).split(",")) { var t = StringTools.trim(wd).toLowerCase(); for (k in tba_rsOrder) if (k.toLowerCase() == t) s.set(k, true); }
  s;
};
tba_poiList = function(st) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter(); var on = tba_poiSet(); var reach = tba_mwReach(em); var a = [];
  for (key in reach.keys()) { var n = reach.get(key); if (n != cur && on.exists(tba_mapKind(st, n))) a.push(n); }
  tba_mapSorted(a);
};
tba_poiKey = function(st, k) {
  tba_mapScreen(st);
  var out = [];
  if (tba_brWhy() != "") out.push(["I", "key", "word", "Not available right now", ""]);
  else {
    var list = tba_poiList(st);
    if (list.length == 0) out.push(["I", "key", "word", "No points of interest ahead", ""]);
    else {
      var px = st.pointerX; var py = st.pointerY; var at = -1; var t = -1;
      for (i in 0...list.length) if (list[i].x == px && list[i].y == py) at = i;
      if (at >= 0) t = k == "." ? (at + 1 < list.length ? at + 1 : at) : (at > 0 ? at - 1 : 0);
      else if (k == ".") { t = list.length - 1; var j = list.length - 1; while (j >= 0) { var a = list[j]; if (a.x > px || (a.x == px && a.y > py)) t = j; j--; } }
      else { t = 0; for (j2 in 0...list.length) { var b = list[j2]; if (b.x < px || (b.x == px && b.y < py)) t = j2; } }
      var n = list[t];
      if (st.pointerX != n.x || st.pointerY != n.y) tba_mapMoveCursor(st, n);
      var rec = ["I", "key"]; tba_mapNodeParts(rec, st, n, "c", (t + 1) + " of " + list.length); tba_mapSectionPart(rec, st.encounterMap, n);
      out.push(rec);
      // this line said the cursor line, with the list's place: the look that follows takes the plain cursor line as said
      tba_focus = st; tba_item = st._pointer; var p = []; tba_mapNodeParts(p, st, n, "c", null); tba_itemKey = p.join("|");
      tba_pvNote(st);
    }
  }
  out;
};

// ---- MARKS (slash marks or unmarks the node under the game's cursor; Ctrl+Shift+slash clears them all). "Marked,
// Vendor 6 3" or "Unmarked, Vendor 6 3"; on marking, when no single route from the party takes in every mark, "No
// route takes in every mark." follows. "All marks cleared"; with none, "No marks". The party's node and a node
// already done cannot be marked ("Cannot mark, Visited 2 4").
//   - Guidance: while there are marks, the cursor line (and the panel's first line) and the walk's node add "marked"
//     for a marked node, and its course. THE COURSE HAS A DIRECTION (owner, 2026-12-06, item 14; a player
//     heard "on course" on every node past his last mark): a mark counts for a node only when it lies ahead of it on a
//     route (tba_mkDesc). "on course" when every other mark lies ahead of this node on one route (or there is none);
//     "after Rescue" when every other mark lies behind it on one route ("after the marks" when there are several);
//     otherwise each part that applies, in this order: "on course for <the marks ahead of it>", "after <the marks behind
//     it>", "away from <the marks no route through it takes in>": "on course for Vendor, after Rescue, away from Camp".
//     The node's own mark is "marked" and is not named in its course. A node the party can no longer reach (behind it,
//     on a path it left) gets no course words, as it gets no word for being out of reach (owner ruling, 2026-12-02).
//     The walk says the course of the node it comes to rest on only. Not in the panel's Comes from and Leads to lists.
//   - A mark's name is its kind (tba_mapKind), with its place only when two marks share a kind.
//   - As the party moves: when the map screen returns (tba_mapScreen, the event), a mark the party has entered is
//     dropped without a word; a mark it can no longer reach is said once, in that screen's arrival line ("Off course:
//     Camp 7 2"), and dropped.
//   - Kept in a small file in the mod's own folder (the library writes it: pump.cpp, Chronophone_marks.txt), by the
//     mission's seed (the text the map shows after "Seed:", which Ctrl+C reads): the marks of the last 20 seeds, so
//     they outlast quitting, and a new mission or map starts with none. The game's saves are never touched. With no
//     seed shown they are kept for the session only, for the map they were made on.
// Places are kept as the game's own x and y ("6,-1"); tba_mkList holds this mission's marks in the order they were
// made; tba_mkParty the party's node when they were last brought up to date.
tba_mkFile = "";
tba_mkStore = new haxe.ds.StringMap(); tba_mkOrder = [];
tba_mkSeed = null; tba_mkEm = null; tba_mkList = []; tba_mkParty = ""; tba_mkDirty = false; tba_mkOff = ""; tba_mkOffSeq = -1;
// a place "x,y" as two whole numbers, or null
tba_mkPos = function(s) {
  var r = null; var a = Std.string(s).split(",");
  if (a.length == 2) { var x = Std.parseInt(a[0]); var y = Std.parseInt(a[1]); if (x != null && y != null && Std.string(x) == a[0] && Std.string(y) == a[1]) r = [x, y]; }
  r;
};
tba_mkNode = function(em, k) { var p = tba_mkPos(k); p == null ? null : em.getEncounter(p[0], p[1]); };
// the marks file as the library read it (tba_mkFile: its lines joined by "|"), one line per seed, latest first:
// "seed <seed> party <x>,<y> marks <x>,<y> <x>,<y>" ("party -" when not known)
tba_mkLoad = function() {
  tba_mkStore = new haxe.ds.StringMap(); tba_mkOrder = [];
  for (line in Std.string(tba_mkFile).split("|")) {
    var t = []; for (x in StringTools.trim(line).split(" ")) if (x != "") t.push(x);
    if (t.length >= 5 && t[0] == "seed" && t[2] == "party" && t[4] == "marks" && !tba_mkStore.exists(t[1])) {
      var ms = []; var i = 5; while (i < t.length) { if (tba_mkPos(t[i]) != null && ms.indexOf(t[i]) < 0) ms.push(t[i]); i++; }
      tba_mkStore.set(t[1], [t[3] == "-" || tba_mkPos(t[3]) == null ? "" : t[3], ms]); tba_mkOrder.push(t[1]);
    }
  }
  0;
};
tba_mkFileText = function() {
  var lines = [];
  for (s in tba_mkOrder) if (lines.length < 20) { var v = tba_mkStore.get(s); if (v != null && v[1].length > 0) lines.push("seed " + s + " party " + (v[0] == "" ? "-" : v[0]) + " marks " + v[1].join(" ")); }
  lines.join("|");
};
// this mission's marks into the store, its seed first, and the record that has the library write the file (null
// when there is no seed: the marks are then kept for the session only)
tba_mkSave = function() {
  var r = null;
  if (tba_mkSeed != null && tba_mkSeed != "") {
    if (tba_mkList.length > 0) tba_mkStore.set(tba_mkSeed, [tba_mkParty, tba_mkList.copy()]); else tba_mkStore.remove(tba_mkSeed);
    var o = [tba_mkSeed]; for (s in tba_mkOrder) if (s != tba_mkSeed) o.push(s); tba_mkOrder = o;
    r = ["C", "marks", tba_mkFileText()];
  }
  tba_mkDirty = false;
  r;
};
// the seed as a file word: letters, digits, minus and underscore only; "" for none ("null" is what the game shows
// when it has none)
tba_mkSeedOf = function(st) {
  var s = tba_mapSeed(st); var r = "";
  if (s != "null") for (i in 0...s.length) { var ch = s.charAt(i); if ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_".indexOf(ch) >= 0) r += ch; }
  r;
};
// a map screen seen for the first time (from tba_mapScreen): the marks of its mission, then, when the party has moved
// since they were last brought up to date, the entered mark dropped silently and those out of reach dropped with
// their words kept for the arrival line (tba_mkOff)
tba_mkArrive = function(st) {
  var em = st.encounterMap; var seed = tba_mkSeedOf(st);
  if (seed != tba_mkSeed || (seed == "" && em != tba_mkEm)) {
    tba_mkSeed = seed; tba_mkEm = em; var s = seed == "" ? null : tba_mkStore.get(seed);
    tba_mkList = s == null ? [] : s[1].copy(); tba_mkParty = s == null ? "" : s[0];
  }
  tba_mkOff = "";
  var cur = em == null ? null : em.getCurrentEncounter();
  if (cur != null) {
    var here = cur.x + "," + cur.y;
    if (tba_mkList.length > 0 && tba_mkParty != here) {
      var reach = tba_mwReach(em); var keep = []; var off = [];
      for (k in tba_mkList) {
        var n = tba_mkNode(em, k);
        if (n == null || n == cur || n.complete == true) tba_mkDirty = true;      // entered (or gone): dropped without a word
        else if (reach.get(k) != n) { off.push(n); tba_mkDirty = true; }         // out of reach now: said once, then dropped
        else keep.push(k);
      }
      if (off.length > 0) { var ws = []; for (o in tba_mapSorted(off)) ws.push(tba_mapKind(st, o) + " " + tba_mapPlace(o)); tba_mkOff = "Off course: " + ws.join(", "); tba_mkOffSeq = tba_mapSeq; }
      tba_mkList = keep;
    }
    if (tba_mkParty != here) { tba_mkParty = here; if (tba_mkList.length > 0) tba_mkDirty = true; }
  }
  0;
};
// every node a node leads to, at any distance, by place
tba_mkDesc = function(n) {
  var seen = new haxe.ds.StringMap(); var todo = []; if (n.children != null) for (c in n.children) todo.push(c);
  while (todo.length > 0) { var q = todo.pop(); var key = q.x + "," + q.y; if (!seen.exists(key)) { seen.set(key, q); if (q.children != null) for (c2 in q.children) todo.push(c2); } }
  seen;
};
// every node the party can reach that leads to a node, at any distance, by place
tba_mkAnc = function(n, reach) {
  var seen = new haxe.ds.StringMap(); var todo = []; if (n.parents != null) for (p in n.parents) todo.push(p);
  while (todo.length > 0) { var q = todo.pop(); var key = q.x + "," + q.y; if (!seen.exists(key) && reach.get(key) == q) { seen.set(key, q); if (q.parents != null) for (p2 in q.parents) todo.push(p2); } }
  seen;
};
// can one route take in all these nodes: in reading order each leads on to the next (a route meets one node per
// column, as every line goes from one column to the next)
tba_mkChain = function(nodes) {
  var s = tba_mapSorted(nodes); var ok = true; var i = 1;
  while (ok && i < s.length) { var a = s[i - 1]; var b = s[i]; if (a != b) { if (a.x == b.x || !tba_mkDesc(a).exists(b.x + "," + b.y)) ok = false; } i++; }
  ok;
};
// does a single route from the party take in every mark
tba_mkOneRoute = function(st) {
  var em = st.encounterMap; var cur = em.getCurrentEncounter(); var ok = cur != null;
  if (ok) { var reach = tba_mwReach(em); var ns = [cur]; for (k in tba_mkList) { var m = tba_mkNode(em, k); if (m == null || reach.get(k) != m) ok = false; else ns.push(m); } if (ok) ok = tba_mkChain(ns); }
  ok;
};
// marks' names joined: "Vendor", "Vendor and Camp", "Vendor, Elite and Camp"; a kind two marks share gets the place
tba_mkNames = function(st, nodes) {
  var em = st.encounterMap; var count = new haxe.ds.StringMap();
  for (k in tba_mkList) { var m = tba_mkNode(em, k); if (m != null) { var kd = tba_mapKind(st, m); count.set(kd, (count.exists(kd) ? count.get(kd) : 0) + 1); } }
  var w = [];
  for (n in tba_mapSorted(nodes)) { var kn = tba_mapKind(st, n); w.push(count.exists(kn) && count.get(kn) > 1 ? kn + " " + tba_mapPlace(n) : kn); }
  w.length <= 1 ? w.join("") : w.slice(0, w.length - 1).join(", ") + " and " + w[w.length - 1];
};
// a node's course: [] with no marks or for a node the party can no longer reach; ["on course"]; ["after Rescue"] or
// ["after the marks"]; or ["on course for ...", "after ...", "away from ..."] (each left out when empty). Each mark but
// the node's own: ahead when the node leads to it (tba_mkDesc), behind when it leads to the node from where the party can
// reach (tba_mkAnc), else away. Before 2026-12-06 a mark behind counted as one ahead does, so every node past the last
// mark said "on course".
tba_mkCourse = function(st, e) {
  var w = [];
  if (tba_mkList.length > 0) {
    var em = st.encounterMap; var reach = tba_mwReach(em);
    if (reach.get(e.x + "," + e.y) == e) {
      var down = tba_mkDesc(e); var up = tba_mkAnc(e, reach); var ahead = []; var behind = []; var lost = []; var others = 0;
      for (k in tba_mkList) {
        var m = tba_mkNode(em, k);
        if (m != null && m != e) {
          others++;
          if (reach.get(k) == m && down.exists(k)) ahead.push(m);
          else if (reach.get(k) == m && up.exists(k)) behind.push(m);
          else lost.push(m);
        }
      }
      if (others == 0 || (lost.length == 0 && behind.length == 0 && tba_mkChain(ahead.concat([e])))) w.push("on course");
      else if (lost.length == 0 && ahead.length == 0 && tba_mkChain(behind.concat([e]))) w.push(behind.length == 1 ? "after " + tba_mkNames(st, behind) : "after the marks");
      else {
        if (ahead.length > 0) w.push("on course for " + tba_mkNames(st, ahead));
        if (behind.length > 0) w.push("after " + tba_mkNames(st, behind));
        if (lost.length > 0) w.push("away from " + tba_mkNames(st, lost));
      }
    }
  }
  w;
};
// the marks' words for a node line: "marked" for a marked node, then (guide) its course; nothing while there are no marks
tba_mkNodeWords = function(st, e, guide) {
  tba_mapScreen(st);
  var w = [];
  if (tba_mkList.length > 0) {
    if (tba_mkList.indexOf(e.x + "," + e.y) >= 0) w.push("marked");
    if (guide) for (c in tba_mkCourse(st, e)) w.push(c);
  }
  w;
};
// slash ("/") and Ctrl+Shift+slash ("?")
tba_mkKey = function(st, k) {
  tba_mapScreen(st);
  var em = st.encounterMap; var cur = em.getCurrentEncounter(); var out = [];
  var e = em.getEncounter(st.pointerX, st.pointerY);
  if (k == "?") {
    if (tba_mkList.length == 0) out.push(["I", "key", "word", "No marks", ""]);
    else { tba_mkList = []; out.push(["I", "key", "word", "All marks cleared", ""]); var sr = tba_mkSave(); if (sr != null) out.push(sr); tba_mapQuiet(st); }
  }
  else if (e == cur || e.complete == true) out.push(["I", "key", "state", "Cannot mark", "", "state", (e == cur ? "Party is here " : "Visited ") + tba_mapPlace(e), ""]);
  else {
    var key = e.x + "," + e.y; var marking = tba_mkList.indexOf(key) < 0;
    if (marking) tba_mkList.push(key); else tba_mkList.remove(key);
    var rec = ["I", "key", "state", marking ? "Marked" : "Unmarked", "", "state", tba_mapKind(st, e) + " " + tba_mapPlace(e), ""];
    if (marking && !tba_mkOneRoute(st)) { rec.push("word"); rec.push("No route takes in every mark."); rec.push(""); }
    if (cur != null) tba_mkParty = cur.x + "," + cur.y;
    out.push(rec); var sr2 = tba_mkSave(); if (sr2 != null) out.push(sr2); tba_mapQuiet(st);
  }
  out;
};

//@MAP_END
"tba ok"
