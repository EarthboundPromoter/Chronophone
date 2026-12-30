// readers/sync.hx - THE READERS' OWN KEYS AND THE LOOK EACH FRAME: tba_key, the text cleanups, tba_sync, the
// self-check and the start-up facts.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// ---- the readers' own keys (Q7-KEYS, owner rulings of 2026-12-01: a key must earn its place). The library hands
// each key's internal letter, whatever key the player bound: "i" instability; "t" and "T" the turn order's next entry
// and the one before (T and Shift+T, 2026-12-06), "O" the whole turn order in one line (Ctrl+Shift+T); "A" to "F" the
// quick check of places 1 to 6 (allies in battle, the hero faces on the map), "G" to "L" the enemies' places;
// "e" Encyclopedias, "$" Particles; "s" the seed (Ctrl+C on the map); "p", "n", "m" the dialogue history; "8", "2",
// "4", "6", "5" the map walk (Ctrl and up, down, left, right, Enter; in the pad's branch mode its d-pad and A, with
// "0" its B); "k", "j", "h", "l" a plain Up, Down, Left or Right arrow the library kept from the game on the mission
// map, for the readers to move the game's cursor (the settings map_cursor and map_no_wrap, 2026-12-06; map.hx); "<",
// ">", "{", "}" the panel review. On the mission map "t" (T) is the party's next steps with their course (2026-12-06). The pad (owner's scheme, 2026-12-02) sends "<" and ">" for its
// right stick and triggers, and "^" for its left stick click: the whole turn order in battle, the branch mode on and off
// on the mission map, nothing elsewhere. (The keyboard's M toggle was taken out, 2026-12-02: Ctrl is the walk.)
// The map's overview keys (owner design, 2026-12-04; map.hx): "r" the route summary (Ctrl+R), "," and "." the points
// of interest (comma and period, and the pad's right stick left and right), "/" a mark (slash), "?" every mark
// cleared (Ctrl+Shift+slash); off the mission map each says "No map here".
// (2026-12-06) "x" skill points (L): the party's on a mission, the classes on All Heroes in town (L SKILL POINTS below).
// (2026-12-08, item 61) "d" the describe key (X): what the selected unit looks like (describe.hx). A battle quick check
// leaves its unit as the one X describes, until the selection moves or the panel review steps.
tba_SupplyChrome = Type.resolveClass("timegame.ui.SupplyChrome"); tba_BookChrome = Type.resolveClass("timegame.ui.BookChrome");
// E and P: the counter wherever the game draws it (the mission map's two boxes, the Particles beside the Break menu,
// a vendor's), as drawn ("126 Particles"); elsewhere "not shown here"
// (2026-12-10, item 31) the counter's words alone, "" where none is shown: the key's line, and the particles left after a
// purchase (core.hx tba_bldBought, ui.hx tba_vdBought)
tba_counterKey = function(books) {
  var w = tba_counterText(books);
  var out = [w == "" ? ["I", "key", "word", (books ? "Encyclopedias" : "Particles") + " not shown here", ""] : ["I", "key", "text", w, ""]]; out;
};
tba_counterText = function(books) {
  var cls = books ? tba_BookChrome : tba_SupplyChrome; var cands = [];
  for (c in Chrome.currentChromes) if (c != null) cands.push(c);
  for (o in [Reg.getBottomLevelState(), Reg.getBattleState(), FlxG.state]) if (o != null) for (f in ["supplyChrome", "bookChrome"]) { var v = Reflect.field(o, f); if (v != null) cands.push(v); }
  var w = "";
  for (c in cands) if (w == "" && cls != null && Std.is(c, cls) && tba_shown(c) && Reflect.field(c, "alive") != false) {
    var t = tba_mapCounter(c);
    if (t == "") { var ws = []; for (l in tba_gather(c, [], 0)) { var lt = tba_trim(tba_lt(l)); if (lt != "") ws.push(lt); } t = ws.join(" "); }
    w = t;
  }
  w;
};
// ---- L: SKILL POINTS (owner, 2026-12-06, batch item 15; R24, players asking how many points are left). The number is
// always the game's own Character.skillPoints() (Character.hx L395 to L401: the points earned from the hero's quests less
// the points spent, never below 0), called on request; the mod never works it out. The game keeps no stored total.
// (2026-12-07) Counted by the game's own rule for its badges: core.hx tba_spCount.
// (A hero's battleCachedSkillPoints is only skillPoints() taken at the battle's setup, Character.handleBattleSetup L2439,
// so that the victory can show a point gained, BattleState.handlePostBattle L3936 to L3941; the live call is the number
// at every moment, in battle too.)
// On a mission (the root screen is the mission map, a battle, a node's scene or the mission's results): the party's heroes
// (Party.members, not the reserve; never a placeholder or a summon), in the party's order, each with points by name and
// count: "Skill points: Claire 3, Iana 1." In town the owner wanted the classes only, of every hero with points, in the
// All Heroes list's order: "Skill points: Ranger, Monk, Genius." (2026-12-10, item 32: the names, classes and counts.) The game holds those heroes only while All Heroes is
// open (CharacterListState.create builds them, one row per act, from the difficulty files), so L reads that list while it
// is open; elsewhere in town it says where the list is. None anywhere: "No skill points."
tba_spMissionRoots = ["MapState", "BattleState", "EncounterState", "MissionCompleteState"];
tba_spLine = function(ws) { var t = ws.length == 0 ? "No skill points." : "Skill points: " + ws.join(", ") + "."; var r = [["I", "key", "word", t, ""]]; r; };
tba_spParty = function() {
  var p = Reg.party; var ms = p == null ? null : Reflect.field(p, "members"); var ws = [];
  if (ms != null) for (c in ms) if (c != null && c.isDummy != true && c.isSummoned != true) {
    var n = tba_spCount(c);
    if (n > 0) ws.push(Std.string(c.name) + " " + n);
  }
  tba_spLine(ws);
};
// (2026-12-07, batch 3 item 46; owner: "This isn't true as to how many points people have": "Skill points: Wensho 2,
// Claire 2, Zane 3." while the map's faces drew Claire's mark only) A hero counts only as the game's own badges count
// him (core.hx tba_spCount, SKILL POINTS, ONE RULE): points above 0, and not every skill maxed unless he has forms. So
// Wensho, whose eight skills are all at level 3, is left out though he has points he cannot spend; in town the same
// rule leaves out the heroes whose All Heroes row has no badge.
// the class a hero is shown with on All Heroes (as that screen's reader says it, core.hx)
tba_spClass = function(c) { var cdef = c.characterDefinition(); var r = cdef != null && Reflect.field(cdef, "className") != null ? Std.string(cdef.className) : Std.string(c.getClassName()); r; };
tba_spTown = function() {
  var lst = null; var s = FlxG.state; var d = 0;
  while (s != null && d < 12) { if (tba_cn(s) == "timegame.city.CharacterListState") lst = s; s = Reflect.field(s, "subState"); d++; }
  var r = null;
  if (lst == null) r = [["I", "key", "word", "Open All Heroes for skill points.", ""]];
  else {
    var ws = []; var tiers = Reflect.field(lst, "tierChromes");
    var tl = tiers == null ? [] : (Reflect.field(tiers, "members") != null ? tiers.members : tiers);
    for (t in tl) if (t != null && Reflect.field(t, "characters") != null) {
      var i = 0; var sps = Reflect.field(t, "characterSprites");
      for (c in t.characters) {
        var sp = sps == null || i >= sps.length ? null : sps[i];
        var locked = sp != null && (sp.color & 0xFFFFFF) == 0;      // a hero not yet rescued: the black figure ("locked hero")
        // (polish review 2026-12-10, item 32) each hero by name, class and count, as the row draws them ("Javed, Immortal, 1
        // skill point"), the heroes apart by semicolons: "Skill points: Claire, Genius, 3; Javed, Immortal, 1." (it gave
        // the classes alone, and each press was followed by a scan of the list for the names)
        if (c != null && !locked && tba_spCount(c) > 0) ws.push(Std.string(c.name) + ", " + tba_spClass(c) + ", " + tba_spCount(c));
        i++;
      }
    }
    r = ws.length == 0 ? tba_spLine(ws) : [["I", "key", "word", "Skill points: " + ws.join("; ") + ".", ""]];
  }
  r;
};
// (review of 2026-12-06) Camps, vendors, rescues, reinforcements and the other node scenes are subclasses of
// EncounterState (timegame.encounters.states.CampEncounterState and the rest), so the root's exact class name misses
// them: they count as a mission by kind.
tba_spEncCls = Type.resolveClass("EncounterState");
tba_spKey = function() {
  var rn = tba_cn(FlxG.state); var r = null;
  if (rn == "CityState") r = tba_spTown();
  else if (tba_spMissionRoots.indexOf(rn) >= 0 || (tba_spEncCls != null && Std.is(FlxG.state, tba_spEncCls)) || Reg.getBattleState() != null) r = tba_spParty();
  else r = [["I", "key", "word", "No party here", ""]];
  r;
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
  else if (k == "8" || k == "2" || k == "4" || k == "6" || k == "5" || k == "0") r = tba_brOn ? tba_brKey(k) : tba_mwKey(k);      // the map walk: the pad's branch mode, or Ctrl and the arrows
  else if (k == "k" || k == "j" || k == "h" || k == "l") r = tba_mcKey(k);      // a plain arrow kept from the game on the mission map: the readers move its cursor (map.hx)
  else if (k == "<" || k == ">" || k == "{" || k == "}") r = tba_prKey(fst, k);
  else if (k == "t" || k == "T") r = inBattle ? tba_turnStep(b, k == "t") : (onMap && k == "t" ? tba_nextKey(fst) : [["I", "key", "word", "No turn order here", ""]]);      // the turn order, a step at a time (review.hx); on the mission map T is the party's next steps (map.hx)
  else if (k == "O" || (k == "^" && inBattle)) r = inBattle ? tba_orderLine(b) : [["I", "key", "word", "No turn order here", ""]];   // the whole order in one line
  else if (k == "^" && onMap) r = tba_brKey("w");      // the pad's left stick click on the map: the branch mode on and off (elsewhere outside battle it says nothing)
  else if (k == "e" || k == "$") r = tba_counterKey(k == "e");
  else if (k == "x") r = tba_spKey();      // L: skill points (item 15; "x", since "k" is the map cursor's Up)
  else if (k == "s") r = onMap ? tba_seedKey(fst) : [["I", "key", "word", "No seed here", ""]];
  else if (k == "r" || k == "," || k == "." || k == "/" || k == "?") r = tba_mapKey(fst, k, onMap);
  else if (k == "d") r = tba_dsKey();      // X: what the selected unit looks like (describe.hx)
  else if (qa >= 0 && k.length == 1) { r = inBattle ? tba_quickLine(b, 1, qa + 1) : (onMap ? tba_mapFaceLine(fst, qa + 1) : [["I", "key", "word", "No party shown here", ""]]); tba_dsLast = inBattle ? tba_dsQuick(b, 1, qa + 1) : null; }
  else if (qe >= 0 && k.length == 1) { r = inBattle ? tba_quickLine(b, 2, qe + 1) : [["I", "key", "word", "No enemies here", ""]]; tba_dsLast = inBattle ? tba_dsQuick(b, 2, qe + 1) : null; }
  tba_fullNamesAll(r); tba_itemNamesAll(r);      // (item 53) FULL NAMES: the lines a key gives too; and items' names (FULL NAMES OF ITEMS)
  r;
};
tba_verbosity = 2; tba_asDrawn = false; tba_hpOnHighlight = true; tba_readPending = false; tba_panelAuto = true;      // (tba_asDrawn: the setting combat_as_drawn at combat_verbosity 2 and 3, each number as the game draws it; 2026-12-06)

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
// ---- (2026-12-10, item 53; owner: "Full names is not meant to be open.") FULL NAMES. The game names an enemy in battle
// by its definition's battleName and a letter ("Hvy Drone A", "Husk Mstr B"), and some definitions' className is that
// short form too ("Hvy Drone", "Demon Gnrl"); the definition's name is always the full form ("Heavy Drone", "Demon
// General"). Every spoken line says them in full, taken from the units' definitions, never from a table of ours. Two
// kinds share one battle name ("Med Blob": Med Green Blob and Med Red Blob), so each unit's drawn name maps to its full
// name ("Med Blob A" to "Med Green Blob A"), and a bare short label maps only where a single kind in the battle carries
// it. Units met earlier in the battle stay in the map, so a line about a unit already gone is said in full too. Only
// the spoken text changes, at the frame's end (tba_sync) and on a key (tba_key): the readers' matching of drawn names
// against units is untouched.
// s abbreviates f: as many words, each word's letters found in order in f's word, the first letters equal ("Demon Gnrl")
tba_abbrOf = function(s, f) {
  var a = StringTools.trim(s).split(" "); var w = StringTools.trim(f).split(" "); var ok = a.length == w.length && s != f;
  var i = 0;
  while (ok && i < a.length) {
    var x = StringTools.replace(a[i], ".", "").toLowerCase(); var y = w[i].toLowerCase();
    if (x.length == 0 || y.length == 0 || x.charAt(0) != y.charAt(0)) ok = false;
    else { var j = 0; var k = 0; while (j < x.length && k < y.length) { if (x.charAt(j) == y.charAt(k)) j++; k++; } if (j < x.length) ok = false; }
    i++;
  }
  ok;
};
tba_fullB = null; tba_fullUnits = new haxe.ds.StringMap(); tba_fullLabels = new haxe.ds.StringMap(); tba_fullPairs = [];
// (perf stage 6, tba_jr: tba_fullWordCh is copied in the dll, src\jreads.cpp word_ch, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_fullWordCh = function(ch) { var c = ch.charCodeAt(0); (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || ch == "'"; };
tba_fullLabel = function(s, f) { var was = tba_fullLabels.get(s); tba_fullLabels.set(s, was == null || was == f ? f : ""); };
// the map brought up to date with the battle's units; true when it changed
tba_fullLearn = function(b) {
  var grew = false;
  if (b != tba_fullB) { tba_fullB = b; tba_fullUnits = new haxe.ds.StringMap(); tba_fullLabels = new haxe.ds.StringMap(); tba_fullPairs = []; grew = true; }
  for (team in [b.team1, b.team2]) if (team != null) for (c in team) if (c != null && c.isDummy != true) {
    var raw = Std.string(c.name);
    if (!tba_fullUnits.exists(raw)) {
      var d = null; try { d = c.characterDefinition(); } catch (e:Dynamic) { d = null; }
      var bn = d == null ? null : Reflect.field(d, "battleName"); var nm = d == null ? null : Reflect.field(d, "name"); var cl = d == null ? null : Reflect.field(d, "className");
      var full = raw;
      if (bn != null && nm != null) {
        var bs = Std.string(bn); var ns = Std.string(nm);
        if (bs != ns) {
          var named = StringTools.startsWith(raw, bs) && (raw.length == bs.length || raw.charAt(bs.length) == " ");
          if (named) full = ns + raw.substr(bs.length);
          // (2026-12-11) a hero's definition names the hero ("name") and gives the class's short label as its battleName
          // ("Jackal Prst"): that label is the class, said as the className ("Jackal Priest"), never as the hero's name
          if (named || tba_abbrOf(bs, ns)) tba_fullLabel(bs, ns);
          else if (cl != null && tba_abbrOf(bs, Std.string(cl))) tba_fullLabel(bs, Std.string(cl));
        }
      }
      if (cl != null && nm != null) { var cs = Std.string(cl); var ns2 = Std.string(nm); if (cs != ns2 && ((bn != null && cs == Std.string(bn)) || tba_abbrOf(cs, ns2))) tba_fullLabel(cs, ns2); }
      tba_fullUnits.set(raw, full); grew = true;
    }
  }
  if (grew) {
    var ps = [];
    for (k in tba_fullUnits.keys()) if (tba_fullUnits.get(k) != k) ps.push([k, tba_fullUnits.get(k)]);
    for (k2 in tba_fullLabels.keys()) if (tba_fullLabels.get(k2) != "" && !tba_fullUnits.exists(k2)) ps.push([k2, tba_fullLabels.get(k2)]);
    ps.sort(function(x, y) { y[0].length - x[0].length; });      // the longest first: "Hvy Drone A" before "Hvy Drone"
    tba_fullPairs = ps;
  }
  grew;
};
// (perf stage 6, tba_jr: tba_fullSwap is copied in the dll, src\jreads.cpp Reads::full_of, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_fullSwap = function(t) {
  var r = t;
  for (p in tba_fullPairs) {
    var s = p[0]; var f = p[1]; var at = r.indexOf(s);
    while (at >= 0) {
      var pre = at == 0 ? " " : r.charAt(at - 1); var post = at + s.length >= r.length ? " " : r.charAt(at + s.length);
      // (2026-12-11) a possessive ends the name: "from Cryo Trt's death" is "from Cryo Turret's death"
      if (post == "'" && r.substr(at + s.length, 2) == "'s" && (at + s.length + 2 >= r.length || !tba_fullWordCh(r.charAt(at + s.length + 2)))) post = " ";
      if (!tba_fullWordCh(pre) && !tba_fullWordCh(post)) { r = r.substr(0, at) + f + r.substr(at + s.length); at = r.indexOf(s, at + f.length); }
      else at = r.indexOf(s, at + 1);
    }
  }
  r;
};
tba_fullNamesAll = function(out) {
  try {
    var any = false; for (rec in out) if (rec.length > 3 && rec[0] != "C") any = true;
    var b = any ? Reg.getBattleState() : null;
    // (2026-12-11) once the battle screen is gone the last battle's names still hold: a line said after its end
    // ("Hvy Drone A gains Wound.") is said in full too
    if (b != null || (any && tba_fullB != null)) {
      if (b != null) tba_fullLearn(b);
      if (tba_fullPairs.length > 0) for (rec in out) if (rec.length > 3 && rec[0] != "C") { var i = 3; while (i < rec.length) { var tx = rec[i]; if (tx != null) rec[i] = tba_fullSwap(Std.string(tx)); i += 3; } }
    }
  } catch (e:Dynamic) { out.push(["C", "log", "full names error: " + Std.string(e)]); }
  0;
};
// ---- FULL NAMES OF ITEMS (2026-12-10, item 53, outside battle and in). An item carries its full name and the short
// form the game draws for it (Skill.get_name, get_shortName: Camp is "Stimulant Pod", "Stim Pod"; PowerCore "Power
// Core", "P.Core"). The item packs' contents lines are written by hand in the game's pack files (assets/data: the bundles,
// limited_bundles and special_mission_bundles files, read by ItemSelectState.getAvailablePacks L196 to L220) in a
// form of their own: "2x Antidote, 1x C.Water", "D.Bomb, P.Core, Stealth" ("Cleanse" and "D. Bomb" are the items' own
// short forms). Two kinds of swap, both with words from the game's data, none from a table of ours:
//  - everywhere: a short form that can be nothing else, one with a dot or one that abbreviates the full name word by
//    word ("Stim Pod", "P.Core", "D.Bomb", "C.Water", and a plural: "D.Bombs" is "Disintegration Bombs"). A one-word
//    cut ("Stealth", "Cleanse") is an ordinary word elsewhere (the Stealth effect), so it is never swapped on its own;
//  - a pack's contents line, matched whole against the packs' own lines: every item of that pack in full, so "D.Bomb,
//    P.Core, Stealth" is "Disintegration Bomb, Power Core, Stealth Field Generator".
// The forms come from each pack's items, made once by class as the game's own pack does (Type.createInstance with no
// arguments, checked live 2026-12-10), and from the items and packs that lists on screen hold as their options' data
// (the town's packs, UpgradesHandler.getItemPacks, come only from there).
tba_itFull = new haxe.ds.StringMap();      // a short form that can be nothing else -> the full name
tba_itPairs = [];                          // the same as [short, full], longest first
tba_itDescs = new haxe.ds.StringMap();     // a pack's contents line as drawn -> the line with every item in full
tba_itDescList = [];                       // its keys, longest first
tba_itSeen = new haxe.ds.StringMap();      // the item classes and pack lines already learnt
tba_itLoaded = false; tba_itUpgSt = null;
tba_itForms = function(full, sh) {         // the forms of one item: [form, safe]
  var r = []; var f = tba_trim(full); var s = sh == null ? "" : tba_trim(sh);
  var add = function(x) {
    if (x != "" && x != "null" && x != f) {
      var safe = x.indexOf(".") >= 0 || tba_abbrOf(x, f);
      var known = false; for (q in r) if (q[0] == x) known = true;
      if (!known) r.push([x, safe]);
    }
  };
  add(s); add(StringTools.replace(s, ". ", "."));
  var ws = f.split(" "); if (ws.length >= 2) add(ws[0].charAt(0) + "." + ws.slice(1).join(" "));   // the packs' "C.Water", "D.Bomb"
  r;
};
tba_itNamesOf = function(it) {             // [full, short] of an item object, or null
  var r = null;
  try { var fn = Std.string(it.get_name()); var sn = it.get_shortName(); if (fn != "" && fn != "null") r = [fn, sn == null ? "" : Std.string(sn)]; } catch (e:Dynamic) { r = null; }
  r;
};
tba_itNamesOfClass = function(nm) {        // by the name a pack gives ("Camp", "modifiers.Meteor")
  var r = null; var cl = Type.resolveClass("timegame.items." + nm);
  if (cl != null) { try { var it = Type.createInstance(cl, []); if (it != null) r = tba_itNamesOf(it); } catch (e:Dynamic) { r = null; } }
  r;
};
tba_itLearnItem = function(names) {        // true when something new was learnt
  var grew = false;
  if (names != null) for (fm in tba_itForms(names[0], names[1])) if (fm[1] == true && !tba_itFull.exists(fm[0])) { tba_itFull.set(fm[0], tba_trim(names[0])); grew = true; }
  grew;
};
tba_itLearnPack = function(p) {
  var grew = false; var its = Reflect.field(p, "items"); var ds = Reflect.field(p, "desc");
  if (its != null && Std.string(Type.typeof(its)) == "TClass(Array)") {
    var names = [];
    for (x in its) if (x != null) {
      var key = "class " + Std.string(x); var nn = tba_itSeen.get(key);
      if (nn == null) { nn = tba_itNamesOfClass(Std.string(x)); tba_itSeen.set(key, nn == null ? [] : nn); if (tba_itLearnItem(nn)) grew = true; }
      if (nn != null && nn.length == 2) names.push(nn);
    }
    var d = ds == null ? "" : tba_trim(Std.string(ds));
    if (d != "" && d != "null" && !tba_itDescs.exists(d)) {
      // each element of the line ("2x Antidote", "1x C.Water", "Stealth"): its item's full name where the element is one
      // of that item's forms (a one-word cut too: here it can only be the item)
      var els = d.split(", "); var out = [];
      for (el in els) {
        var cnt = ""; var nm = el; var sp = el.indexOf(" ");
        if (sp > 0) { var head = el.substr(0, sp); var hx = head.toLowerCase(); if (hx.length >= 2 && hx.charAt(hx.length - 1) == "x" && Std.parseInt(hx.substr(0, hx.length - 1)) != null) { cnt = head + " "; nm = el.substr(sp + 1); } }
        var full = null;
        for (pr in names) if (full == null) for (fm in tba_itForms(pr[0], pr[1])) if (full == null && (fm[0] == nm || fm[0] + "s" == nm)) full = tba_trim(pr[0]) + (fm[0] + "s" == nm ? "s" : "");
        out.push(cnt + (full != null ? full : nm));
      }
      var fl = out.join(", "); tba_itDescs.set(d, fl == d ? d : fl); if (fl != d) grew = true;
    }
  }
  grew;
};
tba_itSort = function() {
  var ps = []; for (k in tba_itFull.keys()) ps.push([k, tba_itFull.get(k)]);
  ps.sort(function(x, y) { y[0].length - x[0].length; }); tba_itPairs = ps;
  var ds = []; for (k2 in tba_itDescs.keys()) if (tba_itDescs.get(k2) != k2) ds.push(k2);
  ds.sort(function(x, y) { y.length - x.length; }); tba_itDescList = ds;
  0;
};
tba_itLoad = function() {                  // the game's pack files, once
  tba_itLoaded = true;
  var A = Type.resolveClass("openfl.utils.Assets"); var JP = Type.resolveClass("haxe.format.JsonParser");
  if (A != null && JP != null) for (f in ["assets/data/bundles.json", "assets/data/limited_bundles.json", "assets/data/special_mission_bundles.json"]) {
    var j = null; try { j = Type.createInstance(JP, [A.getText(f)]).doParse(); } catch (e:Dynamic) { j = null; }
    if (j != null && Std.string(Type.typeof(j)) == "TClass(Array)") for (p in j) if (p != null) tba_itLearnPack(p);
  }
  if (A != null && JP != null) for (bf in ["forge", "inn", "lab", "library", "nano", "portal", "temple"]) {
    var bj = null; try { bj = Type.createInstance(JP, [A.getText("assets/data/buildings/" + bf + ".json")]).doParse(); } catch (e:Dynamic) { bj = null; }
    if (bj != null) tba_itLearnBuilding(bj);
  }
  tba_itSort();
};
// (2026-12-11, item 53) a town building's upgrade drawn with a cut word: the Library's "Toxicology Lib." and "Apothecary
// Lib." (assets/data/buildings: the library file), where its other upgrades say "Library" in full. A word ending in a dot whose
// letters begin a word of the building's own short title ("Library") is that word: "Toxicology Library". From the
// building files, never a list of ours.
tba_itLearnBuilding = function(bj) {
  var stt = Reflect.field(bj, "shortTitle"); var ups = Reflect.field(bj, "upgrades");
  var tws = stt == null ? [] : tba_trim(Std.string(stt)).split(" ");
  if (ups != null && Std.string(Type.typeof(ups)) == "TClass(Array)") for (u in ups) {
    var ns = u == null ? null : Reflect.field(u, "name");
    if (ns != null && Std.string(Type.typeof(ns)) == "TClass(Array)") for (nm in ns) if (nm != null) {
      var n0 = tba_trim(Std.string(nm)); var ws = n0.split(" "); var ch = false;
      for (i in 0...ws.length) {
        var w = ws[i];
        if (w.length >= 3 && w.charAt(w.length - 1) == ".") { var stem = w.substr(0, w.length - 1); for (tw in tws) if (!ch && tw.length > stem.length && StringTools.startsWith(tw, stem)) { ws[i] = tw; ch = true; } }
      }
      if (ch && !tba_itFull.exists(n0)) tba_itFull.set(n0, ws.join(" "));
    }
  }
  0;
};
// (2026-12-11, item 53) a hero's class drawn by its battleName where the className is too long for the place
// (CharacterSelectGroup.setCharacters L168 to L169; All Heroes' hero menu title, CharacterListState.onSelect, "Name -
// Jackal Prst"): said as the className ("Jackal Priest") where the battleName abbreviates it word by word. Learnt from
// the heroes the party, the screen's lists and the screen's own hero hold.
tba_itLearnHero = function(ch) {
  var grew = false;
  if (ch != null && tba_CharacterCls != null && Std.is(ch, tba_CharacterCls)) {
    var key = "hero " + tba_cn(ch);
    if (!tba_itSeen.exists(key)) {
      tba_itSeen.set(key, []);
      var cd = null; try { cd = ch.characterDefinition(); } catch (e:Dynamic) { cd = null; }
      var cl = cd == null ? null : Reflect.field(cd, "className"); var bn = cd == null ? null : Reflect.field(cd, "battleName");
      if (cl != null && bn != null) { var cs = tba_trim(Std.string(cl)); var bs = tba_trim(Std.string(bn)); if (bs != cs && bs.indexOf(" ") > 0 && tba_abbrOf(bs, cs) && !tba_itFull.exists(bs)) { tba_itFull.set(bs, cs); grew = true; } }
    }
  }
  grew;
};
tba_itLearnScreen = function() {           // the items and packs the lists on screen hold as their options' data
  var grew = false;
  // on the pack screen, the town's packs too, as the screen itself gets them (ItemSelectState.getAvailablePacks L216:
  // UpgradesHandler.getItemPacks), once each time the screen opens
  var bs = Reg.getBottomLevelState();
  if (bs != null && bs != tba_itUpgSt && tba_cn(bs) == "ItemSelectState") {
    tba_itUpgSt = bs; var U = Type.resolveClass("timegame.city.UpgradesHandler"); var ps = null;
    if (U != null) { try { ps = U.getItemPacks(); } catch (e:Dynamic) { ps = null; } }
    if (ps != null) for (p in ps) if (p != null && tba_itLearnPack(p)) grew = true;
  }
  for (c in Chrome.currentChromes) if (c != null && c.exists && Reflect.field(c, "optionList") != null) for (o in c.optionList) {
    var d = o == null ? null : Reflect.field(o, "data");
    var tk = d == null ? "" : Std.string(Type.typeof(d));
    if (tk == "TObject" || (StringTools.startsWith(tk, "TClass") && tk != "TClass(String)" && tk != "TClass(Array)")) {
      if (tba_ItemCls != null && Std.is(d, tba_ItemCls)) { var key = "item " + tba_cn(d); if (!tba_itSeen.exists(key)) { tba_itSeen.set(key, []); if (tba_itLearnItem(tba_itNamesOf(d))) grew = true; } }
      else if (tba_CharacterCls != null && Std.is(d, tba_CharacterCls)) { if (tba_itLearnHero(d)) grew = true; }
      else if (!Std.is(d, tba_UIElement) && Reflect.field(d, "items") != null && Reflect.field(d, "desc") != null) { if (tba_itLearnPack(d)) grew = true; }
    }
  }
  // (item 53) heroes' classes: the party's, and the hero the screen is about (All Heroes' selected hero, a hero's Skills,
  // Relics or Quests)
  var mem = Reg.party == null ? null : Reflect.field(Reg.party, "members");
  if (mem != null) for (m in mem) if (tba_itLearnHero(m)) grew = true;
  if (bs != null) {
    for (hf in ["character", "selectedCharacter"]) if (tba_itLearnHero(Reflect.field(bs, hf))) grew = true;
    if (tba_cn(bs) == "timegame.city.CharacterListState") { var sc = null; try { sc = bs.getSelectedCharacter(); } catch (e:Dynamic) { sc = null; } if (tba_itLearnHero(sc)) grew = true; }
  }
  if (grew) tba_itSort();
  0;
};
tba_itSwap = function(t) {
  var r = t;
  for (d in tba_itDescList) { var f = tba_itDescs.get(d); var at = r.indexOf(d); while (at >= 0) { if (r.substr(at, f.length) == f) at = r.indexOf(d, at + f.length); else { r = r.substr(0, at) + f + r.substr(at + d.length); at = r.indexOf(d, at + f.length); } } }      // (a line already in full is left as it is)
  for (p in tba_itPairs) {
    var s = p[0]; var f = p[1]; var at = r.indexOf(s);
    while (at >= 0) {
      var pre = at == 0 ? " " : r.charAt(at - 1); var e = at + s.length; var post = e >= r.length ? " " : r.charAt(e);
      if (post == "s" && (e + 1 >= r.length || !tba_fullWordCh(r.charAt(e + 1)))) post = " ";      // a plural: "D.Bombs"
      if (!tba_fullWordCh(pre) && !tba_fullWordCh(post) && r.substr(at, f.length) != f) { r = r.substr(0, at) + f + r.substr(e); at = r.indexOf(s, at + f.length); }
      else at = r.indexOf(s, at + 1);
    }
  }
  r = tba_lvFull(r);
  r;
};
// (2026-12-11, item 53) "Lv" before a level's number is "Level", the word the game draws in full elsewhere ("Level Up",
// "Research Level 1"): the town's "Town Progress (Lv 7)" (CityState L181), "Casts Lv 3 Curse", "Gain Lv. 3 Reap"
tba_lvFull = function(t) {
  var r = t; var at = r.indexOf("Lv");
  while (at >= 0) {
    var pre = at == 0 ? " " : r.charAt(at - 1); var e = at + 2;
    if (e < r.length && r.charAt(e) == ".") e++;
    var ok = !tba_fullWordCh(pre) && e + 1 < r.length && r.charAt(e) == " " && r.charCodeAt(e + 1) >= 48 && r.charCodeAt(e + 1) <= 57;
    if (ok) { r = r.substr(0, at) + "Level" + r.substr(e); at = r.indexOf("Lv", at + 5); }
    else at = r.indexOf("Lv", at + 2);
  }
  r;
};
tba_itemNamesAll = function(out) {
  try {
    var any = false; for (rec in out) if (rec.length > 3 && rec[0] != "C") any = true;
    if (any) {
      if (!tba_itLoaded) tba_itLoad();
      tba_itLearnScreen();
      for (rec in out) if (rec.length > 3 && rec[0] != "C") { var i = 3; while (i < rec.length) { var tx = rec[i]; if (tx != null) rec[i] = tba_itSwap(Std.string(tx)); i += 3; } }
    }
  } catch (e:Dynamic) { out.push(["C", "log", "item names error: " + Std.string(e)]); }
  0;
};
tba_detokenAll = function(out) {
  for (rec in out) if (rec.length > 3 && rec[0] != "C") { var i = 3; while (i < rec.length) { var tx = rec[i]; if (tx != null) rec[i] = tba_detoken(tx); i += 3; } }
  0;
};
// whether a battle is under way with nothing in front of it and none of its menus rolling open. A menu shown without the
// selection takes it as its roll ends, by the frame after the roll's last flag (hooks.cpp HOOK_ROLLDOWN, bit 64); the enemy
// list is shown without it all battle, so a menu counts only then
tba_rollN = 9;
tba_fightOn = function(st) {
  var b = Reg.getBattleState(); var r = b != null && st == b && b.postBattle != true;
  if (r && tba_rollN <= 1) for (c in [b.actionChrome, b.skillChrome, b.itemChrome, b.confirmChrome, b.breakChrome, b.enemyChrome, b.allyChrome]) if (c != null && c.exists == true && c.visible == true && c.hasInputFocus != true) r = false;
  r;
};
// A LOOK FOR THE BATTLE ALONE. A record of the battle (a hit, an effect, a turn passing) changes no menu, shop, page or tip,
// so a look only records asked for, in a battle with nothing in front of it, reads the battle and any dialogue box and
// nothing else. Those others come with a key, or a flag of the hooks (22783: every hook but the hero's counters, whose note
// is the battle's), and are read for three looks after one, since a menu may take the selection a frame or two later
tba_uiLeft = 3;
// the look family's switch (pump.cpp THE LOOK FAMILY, called after every reader load): the walks that ask names answered by
// the dll, the readers' own handed over for a call it cannot read
tba_lkNat = false; tba_lkFighters = null; tba_lkFxList = null; tba_lkIcNamesOf = null; tba_lkIcNames = null; tba_lkSameN = null; tba_lkOwn = null;
tba_lkSame0 = function(b) { false; }; tba_lkSame = tba_lkSame0;      // (whether the battle's units, sides, places and names are as at the last call; without the dll, taken as changed)
tba_lkSwitch = function(on) {
  if (on) tba_lkOwn([tba_fighters0, tba_fxList0, tba_icNamesOf0, tba_icNames0, tba_lkSame0]);      // (in pump.cpp SY_FIGHTERS's order)
  tba_fighters = on ? tba_lkFighters : tba_fighters0; tba_fxList = on ? tba_lkFxList : tba_fxList0;
  tba_icNamesOf = on ? tba_lkIcNamesOf : tba_icNamesOf0; tba_icNames = on ? tba_lkIcNames : tba_icNames0; tba_lkSame = on ? tba_lkSameN : tba_lkSame0;
  0;
};
tba_devSay = null;      // dev only, set through the bridge: [text, icons] said once as a dialogue page, to check the composer
tba_sync = function(flags, input) {
  var out = [];
  try {
    var st = Reg.getBottomLevelState();
    if (st != null) {
      // a different front screen: where the selection is gets said again, even if it is where it was before
      if (input || (flags & 22783) != 0 || st != tba_front || tba_navJp != 0 || tba_navUp != 0 || tba_slHook != 0 || tba_cancelSeen > 0 || InputHandler.inputSimulation.length > 0) tba_uiLeft = 3; else if (tba_uiLeft > 0) tba_uiLeft--;
      var ui = tba_uiLeft > 0 || !tba_fightOn(st);      // (false: A LOOK FOR THE BATTLE ALONE, above)
      if (st != tba_front) { tba_front = st; tba_focus = null; tba_item = null; tba_spokenChain = []; tba_helpSeen = []; }
      // A menu can take the selection a moment after the event that announced it (it rolls open first, and
      // nothing marks the end of that). So while an event has found nothing selected, the look is repeated on
      // the next frames, for at most two seconds, until something is.
      if (input && tba_jsOn) tba_jsKey(out);      // (rebuild stage 6, tba_js: a volley still firing, the history only, as today, journal_strikes.hx; the dev build and the ride build, not a release)
      tba_syncScene(out, st);
      tba_lookInput = input;      // (2026-12-07) battle.hx, THE BATTLE DECIDED: a key still says the menu it lands on
      tba_syncBattle(out, flags);
      ui = tba_uiLeft > 0 || !tba_fightOn(st);      // (a turn line pushed there brings its menu's option)
      if (ui) tba_uiBattle(out);      // Q7-UI (ui.hx): battle speed and the turn order's Condense and Expand, said when the player changes them
      if (ui) tba_syncTextEntry(out, st);
      tba_syncDialogs(out);
      tba_tutSettle(out);      // (2026-12-06) a tutorial whose screen closed or never opened: the pages it never showed (core.hx, TUTORIALS)
      if (tba_uiLeft == 3) tba_settle = 120;
      // while the game has a screen change requested but not yet made, the old screen's selection is not news
      // (a sub-screen closing asks its parent screen for the change: the closing screen's selection is not news either,
      // which was the battle status screen's stale "empty slot, Active Effects" line on every close, ruling 3d)
      var pst = ui ? Reflect.field(st, "_parentState") : null;
      var pending = !ui ? false : FlxG.game._requestedState != FlxG.game._state || st._requestSubStateReset == true || (pst != null && pst._requestSubStateReset == true && pst.subState == st);
      var nrec0 = out.length; tba_navAgain = false;
      if (ui) {
        // a building upgrade bought in this frame: its level and what it granted, said once in place of the row the list
        // returns to (core.hx, BUILDING UPGRADES); looked for even while a screen change is pending (an upgrade that opens
        // a dialogue as it is bought, the Temple's temple.relic)
        tba_bldBought(out, st);
        tba_skBought(out, st);      // (2026-12-04, owner ruling 2) a skill level bought in this frame: "Reached level 2." (panels.hx)
        tba_fmEvent(out, st);      // (2026-12-07, batch 3 item 40) Formation on the party menu: "Iana selected.", "Swapped with Lydia." (ui.hx)
        tba_imLook(st);      // (2026-12-10, item 22) the items menu's list and selected item, for a used-up item's words left beside the next (ui.hx)
        tba_vdBought(out, st);      // (2026-12-10, item 31) a vendor's purchase in this frame, on a mission or in town: "Bought Syrette. 135 Particles left." (ui.hx)
      }
      var found = pending || !ui ? true : tba_syncFocus(out, st);
      // (2026-12-10, item 20, THE DOUBLED BUTTON in core.hx) a selection's line said in this look: the presses so far are
      // answered, so the edge repeat waits for the next one
      for (rp in nrec0...out.length) if (out[rp][1] == "focus") tba_navPressAt = tba_navPress;
      // the selection changed: remember what each panel held, for the panel review's starting place (not for the same
      // selection said again after a press that did not move it, EDGE REPEAT in core.hx: the review keeps its place)
      if (out.length > nrec0 && out[out.length - 1][1] == "focus" && !tba_navAgain) { tba_pvSaidRec = out[out.length - 1]; tba_pvNote(st); tba_dsLast = null; }      // (2026-12-08: X follows the selection again, describe.hx)
      // the map's marks brought up to date when its screen returned (map.hx, MARKS): the library writes the file
      if (tba_mkDirty) { var msr = tba_mkSave(); if (msr != null) out.push(msr); }
      // A selection the game itself moves on a timer (the mission's results box taking focus after its countdown)
      // is not the player's focus change: while dialogue or a page queued since the last key is still being read,
      // it queues behind it instead of cutting it off. Any key still stops everything, as always.
      // (2026-12-03, owner: "combat text can get cut off by the start of the next character's turn") Battle lines are
      // read the same way. A hero's turn line was always an interrupting record, and so is the action menu's line that
      // comes with it, so the first line of that look cut off whatever battle lines the screen reader had not yet
      // finished. Now the turn line and that menu line queue behind battle lines said since the last key, in earlier
      // looks or earlier in this one.
      if (input) tba_readPending = false;
      var pend = tba_readPending;
      for (ri in 0...out.length) {
        var rr = out[ri];
        if (pend && rr[0] == "I" && (rr[1] == "turn" || (rr[1] == "focus" && ri >= nrec0))) rr[0] = "Q";
        if (ri < nrec0 && rr[1] == "combat") pend = true;
      }
      for (ri2 in 0...nrec0) if (out[ri2][1] == "dialog" || out[ri2][1] == "combat") tba_readPending = true;
      if (tba_dvOn) { if (input) tba_dvCombat = false; for (rd in out) { if (rd[0] == "I" && rd[1] == "dialog" && tba_dvCombat) rd[0] = "Q"; if (rd[0] != "C" && rd[1] == "combat") tba_dvCombat = true; } }      // (rebuild delivery, tba_jr: a dialog the game brings up with no key, while battle lines said since the last key may still be read, queues behind them, as the turn and menu lines above; dev\DELIVERY.md)
      if (pending) out.push(["C", "resync", "2", ""]);
      // while the game's own action queue still holds actions it has not taken (a test's actions, a scripted battle),
      // keep looking: the change they make comes on a later frame than the note that started the looks
      if (InputHandler.inputSimulation.length > 0) out.push(["C", "resync", "3", ""]);
      // in battle only a menu rolling open is waited for: everything else there is a record (pump.cpp pump_tick)
      tba_rollN = (flags & 64) != 0 ? 0 : tba_rollN + 1;
      if (!found && tba_settle > 0) { tba_settle--; if (!tba_fightOn(st)) out.push(["C", "resync", "1", ""]); }
      if (found && ui) tba_settle = 0;
      if (ui) { tba_syncTips(out); tba_syncPage(out, st); }
      for (r3 in out) if (r3[1] == "page") tba_readPending = true;
      if (out.length > 0) { tba_panelGate(out); tba_hpDedup(out); tba_detokenAll(out); tba_rowPicDedup(out); tba_fullNamesAll(out); tba_itemNamesAll(out); }      // (item 53) FULL NAMES, and FULL NAMES OF ITEMS
      // (2026-12-04) a skill's target shape that matched none of the eight patterns (panels.hx, THE TARGET LINE): a log note
      if (tba_shpNotes.length > 0) { for (sn in tba_shpNotes) out.push(["C", "log", sn]); tba_shpNotes = []; }
      if (tba_devSay != null) { out.push(["Q", "dialog", "text", tba_devSay[0], tba_devSay[1]]); tba_devSay = null; }      // dev: a made-up page for checking the composer
      if (tba_debug) {
        var dbg = "sync flags=" + flags + " input=" + input + " front=" + tba_cn(st) + " records=" + out.length;
        for (dc in Chrome.currentChromes) if (dc.hasInputFocus) dbg += " [focused " + tba_cn(dc) + " exists=" + dc.exists + " alive=" + dc.alive + " visible=" + dc.visible + " in=" + tba_inState(st, dc) + " n=" + dc.optionList.length + "]";
        out.push(["C", "log", dbg]);
      }
    }
  } catch (e:Dynamic) { out.push(["C", "log", "sync error: " + Std.string(e)]); }
  try { if (tba_dvLk != null) tba_dvFail(out); } catch (e2:Dynamic) { out.push(["C", "log", "sync error, the queue's step after it: " + Std.string(e2)]); }      // (fast fix, 2026-12-11, tba_jr: a throw inside the battle look skipped its queue step; this look's lines go into the shared queue and what is due drops, in order, journal.hx tba_dvFail)
  if (tba_cancelSeen > 0) tba_cancelSeen--;
  tba_navJp = 0;      // EDGE REPEAT (core.hx): the game's just-pressed reads belong to this frame's look only
  tba_navUp = 0;      // (2026-12-07) and the directions let go (core.hx, A HELD SLIDER LET GO)
  tba_slHook = 0;      // (the batch 3 review's finding 7) and the slider's steps counted by its callback this frame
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
