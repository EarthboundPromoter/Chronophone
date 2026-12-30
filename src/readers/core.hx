// readers/core.hx - THE CORE AND MENUS: labels, menus and titles, the screens that keep their own selection, pages,
// dialogue and its history, help lines, the general pointer reader, tooltips, context and detail lines, the focus
// reader, text entry.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// readers.hx - the mod's readers: what the game shows, read from its live objects by name.
//
// This file is run once at start by the game's own compiled-in script interpreter. It defines the functions the
// pump calls. The readers only read; they never set a field or call a method that changes the game.
// tba_sync is called at the end of a frame in which something happened (a hook's note or player input).
// It looks at what now has the selection, compares it with what was last spoken, and returns records for the
// composer: each record is [mode, why, type, text, icons, type, text, icons, ...]. Mode "I" is focus speech
// (it interrupts), "Q" is queued, "C" is a control record for the pump. Parts are typed and uncleaned: the
// composer does the cleanup and the joining.
//
// HOUSE RULES FOR THIS FILE, learned from the interpreter version the game ships:
// 1. Never start a statement with "[": it is read as an index into the statement before it. Name the array first.
// 2. Do not rely on try and catch for the interpreter's own errors (an unknown name, a parse error); the
//    library catches those and logs them in words.
// 3. No "return" statements anywhere. In the interpreter version the game ships, a
// function that leaves through "return" does not unwind its local variables, and they later overwrite
// same-named variables of its caller. Every function here ends with its result as its last expression.

tba_Chrome = Type.resolveClass("timegame.ui.Chrome");
tba_Label = Type.resolveClass("timegame.ui.Label");
tba_Dialog = Type.resolveClass("timegame.ui.Dialog");
tba_Slider = Type.resolveClass("timegame.ui.Slider");
tba_Tooltip = Type.resolveClass("timegame.ui.Tooltip");
tba_FlxText = Type.resolveClass("flixel.text.FlxText");
tba_UIElement = Type.resolveClass("timegame.ui.UIElement");
tba_FlxTypedGroup = Type.resolveClass("flixel.group.FlxTypedGroup"); tba_FlxTypedSpriteGroup = Type.resolveClass("flixel.group.FlxTypedSpriteGroup");      // (perf stage 4: the groups' own walks, tba_groupHas and panels.hx tba_pvLooseIn)
tba_debug = false;      // dev: set true through the bridge to log every look

// (perf stage 6, tba_jr: tba_cn is copied in the dll, src\jreads.cpp Reads::cn_of, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_cn = function(o) {
  var r = "";
  if (o != null) { var c = Type.getClass(o); if (c != null) r = Type.getClassName(c); }
  r;
};
tba_trim = function(s) { s == null ? "" : StringTools.trim(s); };

// ---- text of a label, and the images of the icons drawn inside it ----
tba_lt = function(l) {
  var r = "";
  if (l != null) {
    if (Std.is(l, tba_Label)) {
      var t = null;
      if (l._typeWriterLength != null) t = l.typewriterText;      // a page being typed out: the whole page
      if (t == null && l.text != null) t = l.text.text;
      if (t != null) r = t;
    } else if (Std.is(l, tba_FlxText)) { if (l.text != null) r = l.text; }
  }
  r;
};
tba_li = function(l) {
  var r = "";
  if (l != null && Std.is(l, tba_Label) && l._icons != null) {
    var a = [];
    for (s in l._icons) if (s != null && s.frameName != null) a.push(s.frameName + "@" + (s.data == null ? -1 : Std.int(s.data) - 1));
    r = a.join(",");
  }
  r;
};
// a label's text, with the word for an infinity sign the game draws inside it as a picture ("turns" after the sign)
tba_ltx = function(l) {
  var t = tba_lt(l); var inf = false; var ms = l == null ? null : Reflect.field(l, "members");
  if (ms != null) for (g in ms) if (g != null && Reflect.field(g, "members") != null) for (m in g.members) if (m != null && m.visible != false && Reflect.field(m, "animation") != null && m.animation.frameName != null && Std.string(m.animation.frameName).indexOf("infinity") == 0) inf = true;
  inf ? "infinite " + t : t;
};
tba_has = function(l) { l != null && tba_trim(tba_lt(l)) != ""; };

// the children of a UI element (a Flixel group), as an array
tba_kids = function(o) {
  var r = [];
  if (o != null) { var ch = Reflect.field(o, "children"); if (ch != null && ch.members != null) r = ch.members; }
  r;
};

// every label inside a UI element, in the game's own order (children first to last, nested elements in place)
tba_gather = function(o, acc, depth) {
  if (o != null && depth <= 6 && Reflect.field(o, "exists") != false && Reflect.field(o, "visible") != false) {
    if (Std.is(o, tba_Label) && tba_has(o)) acc.push(o);
    for (k in tba_kids(o)) tba_gather(k, acc, depth + 1);
  }
  acc;
};
// a battle skill sub-menu (Four Pillars, Direct) draws no title of its own: on opening it the row that opened it
// is named as its title (coordinator default 2026-12-01; menu titles are on by default)
tba_isSubMenu = function(b, c) {
  var subs = b == null ? null : Reflect.field(b, "skillSubChromes"); var r = false;
  if (subs != null) { var k = Std.string(Type.typeof(subs)); if (k == "TClass(Array)") { for (x in subs) if (x == c) r = true; } else if (Reflect.field(subs, "members") != null) { for (x in subs.members) if (x == c) r = true; } }
  r;
};
// S40 (Q7-4): a row of a sub-menu filled during battle with another fighter's skills (Direct, Command, Instruct,
// Order Imp, Deja Vu): the owner, from the child skill's own character, when it is not the acting hero: "Maul,
// Khaled's". The children are the parent skill's cached sub-menu list (Skill._subMenuSkills), matched by name.
tba_subOwner = function(c, text) {
  var b = Reg.getBattleState(); var r = "";
  if (b != null && tba_isSubMenu(b, c) && b.selectedCharacter != null) {
    var ps = Reflect.field(b, "selectedSkill"); var kids = ps == null ? null : Reflect.field(ps, "_subMenuSkills"); var tn = tba_trim(text);
    if (kids != null) for (k in kids) if (r == "" && k != null && Reflect.field(k, "get_name") != null && tba_trim(Std.string(k.get_name())) == tn) {
      var ow = Reflect.field(k, "character");
      if (ow != null && ow != b.selectedCharacter && Reflect.field(ow, "battleEffects") != null) r = tba_name(ow) + "'s";
    }
  }
  r;
};
tba_subTitle = function(rec, c) {
  var b = Reg.getBattleState();
  if (b != null && b.skillChrome != null && tba_isSubMenu(b, c) && b.skillChrome.optionList.length > 0) {
    var si = b.skillChrome.selectedOption; if (si < 0) si = 0;
    var t = si < b.skillChrome.optionList.length ? tba_trim(tba_lt(b.skillChrome.optionList[si])) : "";
    if (t != "") { rec.push("title"); rec.push(t); rec.push(""); }
  }
  0;
};
// a dimmed battle skill row whose effect the acting hero carries: a stance being held (the game only dims the row)
// S34: the two marks a skill row draws beside its name with no word: the bonus-action picture and the picture
// of a skill that opens a menu of further skills. (The skill-type badge beside them is not said here.)
tba_rowPics = function(o) {
  var r = [];
  if (Reg.getBattleState() != null) for (k in tba_kids(o)) if (tba_shown(k) && !Std.is(k, tba_Label)) for (k2 in [k].concat(tba_kids(k))) if (tba_shown(k2)) {
    var fn = Reflect.field(k2, "frameName"); fn = fn == null ? "" : Std.string(fn);
    var rw = fn == "" ? null : tba_mechGet("row:" + fn, "say", null);      // the "row:" entries of the mechanics table (mechanics.hx)
    if (rw != null && r.indexOf(rw) < 0) r.push(rw);
  }
  r;
};
// a row's "bonus action" mark is dropped again when the description read after it opens with the same words
tba_rowPicDedup = function(out) {
  for (rec in out) if (rec != null && rec.length > 2 && rec[0] != "C") {
    var at = -1; var dup = false; var i = 2;
    while (i + 2 < rec.length + 1) { if (rec[i] == "state" && rec[i + 1] == "bonus action") at = i; else if (at >= 0 && rec[i + 1] != null && Std.string(rec[i + 1]).toLowerCase().indexOf("bonus action") == 0) dup = true; i += 3; }
    if (at >= 0 && dup) rec.splice(at, 3);
  }
  0;
};
tba_heldStance = function(c, text) {
  var b = Reg.getBattleState(); var r = false;
  var info = b == null || Reflect.field(b, "infoText") == null ? "" : tba_trim(tba_lt(b.infoText));
  if (b != null && StringTools.startsWith(info, "Stance") && (c == b.skillChrome || tba_isSubMenu(b, c)) && b.selectedCharacter != null) for (n in tba_fxList(b.selectedCharacter.battleEffects)) if (n == tba_trim(text)) r = true;
  r;
};
// the same, leaving out what sits inside an effect picture row (its stack numbers)
tba_gatherNoFx = function(o, acc, depth) {
  if (o != null && depth <= 6 && Reflect.field(o, "exists") != false && Reflect.field(o, "visible") != false && tba_cn(o).indexOf("EffectIcon") < 0) {
    if (Std.is(o, tba_Label) && tba_has(o)) acc.push(o);
    for (k in tba_kids(o)) tba_gatherNoFx(k, acc, depth + 1);
  }
  acc;
};
// ---- a menu's title labels: its title and small title ----
tba_titleLabel = function(t) {
  var r = null;
  if (t != null) { if (Std.is(t, tba_Label)) r = t; else { r = Reflect.field(t, "titleText"); if (r == null) { var tg = tba_gather(t, [], 0); if (tg.length > 0) r = tg[0]; } } }
  r;
};

// ---- what frames a control: the titles of the control and of every container around it, outermost first.
// Each entry is a label; an entry is spoken once, when the selection first comes inside it.
tba_chain = function(o) {
  var chain = [];
  var p = o; var depth = 0;
  while (p != null && depth < 8) {
    if (Std.is(p, tba_Chrome) && !Std.is(p, tba_Dialog)) {     // (a dialogue box's speaker line is said by the dialogue reader)
      var st = tba_titleLabel(p.smallTitle);
      if (tba_has(st)) chain.unshift(st);
      var t = tba_titleLabel(p.title);
      if (tba_has(t)) chain.unshift(t);
    }
    // a heading label placed just before this control among its parent's children ("Text Speed" above its row)
    var par = Reflect.field(p, "parent");
    var sib = tba_kids(par);
    // (a dialogue box's own page is not a heading for the choice under it: the dialogue reader has said it)
    // (2026-12-04: nor are the skill details box's labels before its Level Up and book menus; what the next level
    // gives is said in their place, panels.hx tba_skFocusPart)
    if (sib.length > 0 && !Std.is(par, tba_Dialog) && tba_cn(par) != "timegame.ui.SkillMenuMoreInfo") {
      var i = sib.indexOf(p);
      // (up to five: the Train box puts "Level Up Bonus", "LV 2", its line, "LV 3" and its line before its Level Up
      // menu, and with three the first two had been lost; 2026-12-02)
      var heads = []; var hi = i - 1;
      while (hi >= 0 && heads.length < 5 && Std.is(sib[hi], tba_Label)) { if (tba_has(sib[hi])) heads.unshift(sib[hi]); hi--; }
      chain = heads.concat(chain);
    }
    p = par; depth++;
  }
  chain;
};

// ---- state kept between syncs ----
tba_spokenChain = [];     // title labels already spoken for the current place
tba_focus = null;         // the control that last had the selection
tba_item = null;          // the option object last spoken
tba_itemKey = "";         // its text and state as spoken
tba_front = null;         // the front screen at the last sync
tba_preKey = "";         // the key of the arrival lines last said by a screen reader
tba_preKeys = new haxe.ds.StringMap();   // (2026-12-07) the same for arrival lines that name a slot of their own (ARRIVAL LINES, tba_syncFocus)
tba_settle = 0;           // frames left to keep looking after an event that found nothing selected
tba_cancelDefer = false;  // a cancel's first look found the selection it leaves still in place: the next look compares with nothing (2026-12-04)

tba_live = function(c) { c != null && c.exists && c.alive && c.visible; };

// is this UI element part of the given screen (and not of a screen underneath it)?
// (2026-12-15, dev\PLAN_perf.md stage 4) THE GROUPS INSIDE A GROUP, FOUND BY THE GROUP. The battle screen keeps every
// effect picture it has played in two of its groups, left there once it is over (panels.hx, A GROUP'S LOOSE LABELS), so
// those groups grow all battle, and a search one level down looked at each member for a group inside it: for every menu
// box not drawn directly in the screen (a sub-menu the game has closed is still listed), on each selection said. Seen
// live in a muted test battle (2026-12-15): five such boxes, each walking 2,430 members, 15.6 of the panel note's 27 ms
// at 39,000 records. Only a member with a members field can hold the element, and in the game's code only Flixel's
// FlxTypedGroup has one (its subclasses inherit it; FlxTypedSpriteGroup has a getter, which Reflect.field does not run;
// timegame.Party has one but is no Flixel object, so no group holds it; read, the decompile's field tables). So the
// group's own walk by class (FlxTypedGroup.forEachOfType, the game's compiled Flixel code) hands the same test every
// FlxTypedGroup and FlxTypedSpriteGroup among the members, and the pictures are passed over natively. The answer is the
// same whatever the order. Used only where the group is a FlxTypedGroup whose length is its list's length (the walk
// stops at the length); any other group is walked as before.
tba_groupHas = function(g, target, depth) {
  var found = [false];
  var m = Reflect.field(g, "members");
  if (m != null) {
    if (m.indexOf(target) >= 0) found[0] = true;
    else if (depth > 0) {
      if (tba_FlxTypedGroup != null && tba_FlxTypedSpriteGroup != null && Std.is(g, tba_FlxTypedGroup) && Reflect.field(g, "length") == m.length) {
        var look = function(k) { if (!found[0] && k != null && Reflect.field(k, "members") != null && !Std.is(k, tba_UIElement) && tba_groupHas(k, target, depth - 1)) found[0] = true; };
        g.forEachOfType(tba_FlxTypedGroup, look, false);
        if (!found[0]) g.forEachOfType(tba_FlxTypedSpriteGroup, look, false);
      }
      else for (k in m) if (!found[0] && k != null && Reflect.field(k, "members") != null && !Std.is(k, tba_UIElement) && tba_groupHas(k, target, depth - 1)) found[0] = true;
    }
  }
  found[0];
};
tba_inState = function(st, c) {
  var top = c; var d = 0;
  while (top.parent != null && d < 8) { top = top.parent; d++; }
  tba_groupHas(st, top, 2);
};

// the focused menu of the front screen (the newest, if the screen has several), or null.
// First the menus found directly in the front screen. Failing that, a focused menu that is not part of any
// screen underneath it either (a menu a widget keeps in its own group, such as a reward's confirm menu).
tba_focusedChrome = function(st) {
  var r = null;
  for (c in Chrome.currentChromes) if (c.hasInputFocus && tba_live(c) && !Std.is(c, tba_Dialog) && !Std.is(c, tba_Tooltip) && tba_inState(st, c)) r = c;
  if (r == null) {
    for (c in Chrome.currentChromes) if (c.hasInputFocus && tba_live(c) && !Std.is(c, tba_Dialog) && !Std.is(c, tba_Tooltip)) {
      var under = false; var ps = Reflect.field(st, "_parentState"); var depth = 0;
      while (ps != null && depth < 6) { if (tba_inState(ps, c)) under = true; ps = Reflect.field(ps, "_parentState"); depth++; }
      if (!under) r = c;
    }
  }
  r;
};
// a slider with the selection, among the children of the front screen's menus, or null
tba_focusedSlider = function(st) {
  var r = null;
  for (c in Chrome.currentChromes) if (r == null && tba_live(c))
    for (k in tba_kids(c)) if (r == null && k != null && Std.is(k, tba_Slider) && k.hasInputFocus && tba_inState(st, c)) r = k;
  r;
};

// a picture's image name as drawn now, or null for an object with none. A UISprite copies the name it is made with
// into its frameName once; the game may later change only its inner sprite's frame (2026-12-02: Level Up on the
// Skills screen sets the row's level badge to level_2.png and leaves frameName at level_1.png, so the row said
// "level 1" until the screen was built again). The live frame (ui.hx tba_uiFrame) is taken first.
tba_frameOf = function(o) {
  var fn = Reflect.field(o, "frameName"); var lf = fn == null ? "" : tba_uiFrame(o);
  lf != "" ? lf : fn;
};
// the padlock a skill row draws for a skill that cannot be swapped out of the hero's set (Skill.isLocked;
// SkillMenuGroup.new, SkillMenuGroup.hx lines 50 to 52) is said "bound" (owner, 2026-12-02), as the skill is bound to
// its hero, not locked away. The same picture on a quest box (QuestState) is a quest not yet open, still "locked".
tba_boundLock = function(o) {
  var p = Reflect.field(o, "parent");
  p != null && tba_cn(p) == "timegame.ui.SkillMenuGroup";
};
// parts for a box of labels: the first is the name, the rest are its lines; the result is the box's text as a key
// a box's labels and its meaningful pictures, in the game's own order. The pictures are the ones whose image
// name carries the meaning: skill-type icons (si_), effect icons (ei_), the level badge and the lock.
tba_gatherBox = function(o, acc, depth) {
  if (o != null && depth <= 6 && Reflect.field(o, "exists") != false && Reflect.field(o, "visible") != false) {
    if (Std.is(o, tba_Label) && tba_has(o)) acc.push(o);
    else {
      var fn = tba_frameOf(o);
      if (fn != null && (fn.substr(0, 3) == "si_" || fn.substr(0, 3) == "ei_" || fn.substr(0, 6) == "level_" || fn.substr(0, 5) == "dist_" || fn == "lock.png")) acc.push(o);
    }
    // (inside a label only further labels count: a label's own child pictures are its inline icons, already in its text)
    for (k in tba_kids(o)) if (!Std.is(o, tba_Label) || Std.is(k, tba_Label)) tba_gatherBox(k, acc, depth + 1);
  }
  acc;
};
tba_boxParts = function(rec, o) {
  var ls = tba_gatherBox(o, [], 0); var first = true; var key = "";
  for (l in ls) {
    if (Std.is(l, tba_Label) && tba_lt(l) + "|" == key.substr(key.length - tba_lt(l).length - 1)) { }   // the same words twice in a row (a name and its copy): once
    else if (Std.is(l, tba_Label)) { rec.push(first ? "label" : "text"); rec.push(tba_lt(l)); rec.push(tba_li(l)); key += tba_lt(l) + "|"; first = false; }
    else { var lfn = tba_frameOf(l); if (lfn == "lock.png" && tba_boundLock(l)) { rec.push("state"); rec.push("bound"); } else { rec.push("icon"); rec.push(lfn); } rec.push(""); key += lfn + "|"; }
  }
  key;
};

// a label, or the first label inside a box
tba_asLabel = function(o) {
  var r = null;
  if (o != null) { if (Std.is(o, tba_Label)) r = o; else { var g = tba_gather(o, [], 0); if (g.length > 0) r = g[0]; } }
  r;
};
// titles not yet spoken for this place go into the record; the place's titles are remembered
tba_titleParts = function(rec, chain) {
  var labels = [];
  for (e in chain) { var tl = tba_asLabel(e); if (tl != null) { labels.push(tl); if (tba_spokenChain.indexOf(tl) < 0 && rec.indexOf(tba_lt(tl)) < 0) { rec.push("title"); rec.push(tba_lt(tl) + tba_lvNotReached(tl)); rec.push(tba_li(tl)); } } }
  tba_spokenChain = labels;
};
// the Train box's level lines (SkillMenuMoreInfo.new, SkillMenuMoreInfo.hx lines 85 to 108): "LV 2" and its line,
// "LV 3" and its line, each pair greyed with Label.disable while the skill has not reached that level, and enabled
// by Level Up. A greyed line after its "LV" label is said with ", not reached", the battle reader's word for the
// same (panels.hx tba_battleLevels), so the line after Confirm says the level-up (owner, 2026-12-02).
tba_lvNotReached = function(l) {
  var r = ""; var p = Reflect.field(l, "parent");
  if (Reflect.field(l, "enabled") == false && p != null && tba_cn(p) == "timegame.ui.SkillMenuMoreInfo") {
    var sib = tba_kids(p); var i = sib.indexOf(l);
    if (i > 0 && Std.is(sib[i - 1], tba_Label) && tba_lt(sib[i - 1]).indexOf("LV ") == 0 && tba_lt(l).indexOf("LV ") != 0) r = ", not reached";
  }
  r;
};

// ---- screens that keep their own selection outside any menu: one small reader each.
// A reader gives null (nothing selected) or
// [the selected object, [title labels], index, count, a label to say after the name or null, the mod's word for a
// picture-only control or absent].
tba_screens = new haxe.ds.StringMap();
tba_screens.set("ModeSelectState", function(st) {
  var r = null;
  var m = st._modeChromes[st._selectedIndex];
  if (m != null) {
    var t = null;
    for (c in Chrome.currentChromes) if (t == null && tba_live(c) && c.optionList.length == 0 && !Std.is(c, Type.getClass(m)) && tba_inState(st, c)) { var g = tba_gather(c, [], 0); if (g.length == 1) t = g[0]; }
    if (st._trashSelected) r = [m.deleteChrome, [t], -1, 0, tba_gather(m, [], 0)[0], "Abandon Run"];   // a picture-only button; the words are the game's own from its confirm box
    else r = [m, [t], st._selectedIndex, st._modeChromes.length, null];
  }
  r;
});
// The mission map: the node under the game's cursor, in words (the MISSION MAP section in map.hx), and once on
// arriving the map's size and the counters the screen shows. The arrival is looked at first: a map screen seen for
// the first time brings the player's marks up to date before any node line speaks of them (map.hx, MARKS).
tba_screens.set("MapState", function(st) {
  var em = st.encounterMap; var r = null;
  var e = em == null ? null : em.getEncounter(st.pointerX, st.pointerY);
  if (e != null) {
    var arr = tba_mapArrival(st);
    var parts = []; tba_mapNodeParts(parts, st, e, "c", null);
    tba_mwSeen(st);      // a move of the game's cursor by the game itself starts the map walk again (map.hx)
    var key = parts.join("|");
    tba_mapSectionPart(parts, em, e);
    r = [st._pointer, [], -1, 0, null, null, parts, arr, key];
  }
  r;
});
// The town: the selected building's name box. The town's progress line is said once on arriving.
tba_screens.set("CityState", function(st) {
  var b = st.selectedBuilding; var r = null;
  if (b != null) {
    var parts = []; tba_boxParts(parts, b.nameChrome);
    if (parts.length == 0 && b.title != null) { parts.push("label"); parts.push(Std.string(b.title)); parts.push(""); }
    r = [b, [st.townLevelLabel, st.townLevelProgress, st.townLevelReward], -1, 0, null, null, parts];
  }
  r;
});
// A hero's quests: the general reader reads the quest boxes; the row of boss badges above them is pictures, all
// inside one box, so a move between badges changed nothing it could hear. Each badge is said by its picture
// (an unknown badge for a boss not yet met) and its place; the help line under it then gives the boss's name.
tba_screens.set("QuestState", function(st) {
  var r = null;
  if (st._selectedSection == 0 && st._badges != null && st._selectedBadge != null && st._selectedBadge >= 0 && st._selectedBadge < st._badges.length) {
    var b = st._badges[st._selectedBadge]; var fr = "";
    if (b != null && Reflect.field(b, "sprite") != null && b.sprite.animation != null) fr = Std.string(b.sprite.animation.frameName);
    var parts = ["label", fr.indexOf("unknown") >= 0 ? "unmet boss" : "boss badge", ""];
    // (Q7-UI: the line the game puts under the badge is the only place it names the boss, so it is part of the
    // badge's own line and not a help line that panel_auto can turn off)
    var bh = tba_uiBadgeLine(st); if (bh != "") { parts.push("text"); parts.push(bh); parts.push(""); }
    r = [b, [], st._selectedBadge, st._badges.length, null, null, parts];
  } else r = tba_pointed(st);
  r;
});
// All Heroes (the Inn): rows of hero figures with no words. A hero not yet rescued is drawn as a black
// silhouette and is said as "locked hero"; a rescued one by name and class (what the figure shows), with the
// skill point mark when the game draws it beside the figure and "all skills maxed" for the star. The mark is the
// skill point badge with its count drawn inside it (CharacterList.new L477, a SkillPointIcon; L478 hides it at 0), so
// the count is said: "3 skill points" (2026-12-06, a player's report; it said "skill points to spend").
// (2026-12-07, batch 3 item 46) The row's badge is the one made for the row's hero (tba_spRowBadge), no longer any badge
// within 60 pixels of the figure: CharacterList.new makes a badge only for a hero whose count is above 0 (L477 to L481,
// read: a badge whose count is 0 is never added, the star is shown instead when the skills are maxed), and the figures
// stand 80 pixels apart (L441 to L446), so a hero with no badge took his neighbour's ("Darius, Marine, 1 skill point",
// Javed's and every other Act One row with none, heard 2026-12-06).
tba_spRowBadge = function(t, i) {
  var c = t.characters[i]; var s = t.characterSprites[i]; var r = null; var byHero = false;
  var sps = t.skillPointIcons == null ? [] : t.skillPointIcons;
  for (sp in sps) if (sp != null && Reflect.field(sp, "character") != null) byHero = true;
  // (the badge's own hero, SkillPointIcon.character; only if no badge can say whose it is, the old nearness)
  for (sp2 in sps) if (r == null && sp2 != null && tba_spBadgeOn(sp2)) {
    if (byHero) { if (Reflect.field(sp2, "character") == c) r = sp2; }
    else if (s != null && Math.abs(sp2.x - s.x) < 60 && Math.abs(sp2.y - s.y) < 60) r = sp2;
  }
  r;
};
tba_screens.set("timegame.city.CharacterListState", function(st) {
  var t = st.selectedChrome; var r = null;
  if (t != null && t.characters != null && t.selectedOption != null && t.selectedOption >= 0 && t.selectedOption < t.characters.length) {
    var i = t.selectedOption; var c = t.characters[i]; var s = t.characterSprites[i]; var parts = [];
    if (s != null && (s.color & 0xFFFFFF) == 0) { parts.push("label"); parts.push("locked hero"); parts.push(""); }
    else {
      parts.push("label"); parts.push(Std.string(c.name)); parts.push("");
      var cdef = c.characterDefinition(); parts.push("label"); parts.push(cdef != null && Reflect.field(cdef, "className") != null ? Std.string(cdef.className) : c.getClassName()); parts.push("");
      var mark = tba_spRowBadge(t, i);
      if (mark != null) { parts.push("state"); parts.push(tba_spWords(mark, false)); parts.push(""); }
      if (c.areSkillsMaxed() == true) { parts.push("state"); parts.push("all skills maxed"); parts.push(""); }
      var qw = tba_uiHeroQuests(t, s); if (qw != "") { parts.push("state"); parts.push(qw); parts.push(""); }      // Q7-UI: the quest circles beside the figure
    }
    var tl = []; var ttl = tba_titleLabel(t.smallTitle); if (!tba_has(ttl)) ttl = tba_titleLabel(t.title);
    if (tba_has(ttl)) tl.push(ttl);
    r = [s, tl, i, t.characters.length, null, null, parts];
  }
  r;
});
tba_screens.set("LoadGameState", function(st) {
  var r = null;
  var sl = st.saveSlots[st.selectedIndex];
  if (sl != null) {
    if (Reflect.field(st, "delete") == true) r = [sl.deleteChrome, [st.title], -1, 0, tba_gather(sl.chrome, [], 0)[0], "Delete save"];   // a picture-only button (a bin)
    else {
      var parts = []; tba_boxParts(parts, sl.chrome);
      var aw = tba_actStars(sl); if (aw != "") { parts.push("state"); parts.push(aw); parts.push(""); }
      r = [sl.chrome, [st.title], st.selectedIndex, st.saveSlots.length, null, null, parts];
    }
  }
  r;
});
// The act stars beside a used slot's name (pictures only): a full star for an act completed, a half star for an act
// begun (its intro done), an empty one otherwise (the game's own rule, SaveSlot.new).
tba_actStars = function(sl) {
  var done = 0; var begun = 0; var all = 0; var r = "";
  var lab = tba_gather(sl.chrome, [], 0)[0];
  var kids = lab == null ? [] : tba_kids(lab);
  for (k in kids) if (k != null && k.visible != false && Reflect.field(k, "sprite") != null && k.sprite.animation != null) {
    var fn = Std.string(k.sprite.animation.frameName);
    if (fn.indexOf("small_star") == 0) { all++; if (fn == "small_star3.png") done++; else if (fn == "small_star2.png") begun++; }
  }
  if (all > 0) r = (done == 0 && begun == 0) ? "no acts begun" : ("acts: " + done + " complete, " + begun + " begun");
  r;
};

// ---- a screen's own help line or heading, said once before its menus' titles
tba_stateTitles = new haxe.ds.StringMap();
tba_stateTitles.set("GlossaryState", function(st) { var r = [st._helpText]; r; });
// Change Difficulty: the "Game Difficulty" box's title sits on a box beside the row, not around it
tba_stateTitles.set("DifficultyState", function(st) { var r = []; var d = st._difficulty; if (d != null && d.parent != null && Reflect.field(d.parent, "title") != null) { var tl = tba_titleLabel(d.parent.title); if (tba_has(tl)) r.push(tl); } r; });

// ---- pages: text a screen shows beside or instead of a selection, queued after the focus line.
// A page reader gives null or [key, records]; the records are spoken when the key changes.
tba_pageKey = "";
tba_pages = new haxe.ds.StringMap();
// the glossary: the chosen topic's text, one utterance per heading with its paragraphs
tba_pages.set("GlossaryState", function(st) {
  var ls = tba_kids(st.labelGroup); var recs = []; var cur = null; var key = "";
  for (l in ls) if (l != null && Std.is(l, tba_Label) && tba_has(l)) {
    var big = l.text != null && l.text.size >= 36;
    if (big || cur == null) { cur = ["Q", "page"]; recs.push(cur); }
    cur.push("text"); cur.push(tba_lt(l)); cur.push(tba_li(l));
    if (key == "") key = tba_lt(l);
  }
  var res = [key + "|" + ls.length, recs];
  res;
});
// the bestiary: the chosen enemy's entry beside the list, laid out the same way
tba_pages.set("BestiaryState", tba_pages.get("GlossaryState"));

// the changelog: one long text; one utterance per version section, each line its own statement
tba_pages.set("ChangelogState", function(st) {
  var recs = []; var key = "";
  for (g in st.members) if (g != null && Reflect.getProperty(g, "members") != null && !Std.is(g, tba_UIElement))
    for (m in Reflect.getProperty(g, "members")) if (m != null && Std.is(m, tba_FlxText) && m.text != null) {
      key = "changelog|" + m.text.length;
      for (sec in m.text.split("

")) {
        var rec = ["Q", "page"];
        for (ln in sec.split("
")) {
          var t = StringTools.trim(ln);
          if (t.substr(0, 2) == "- ") t = t.substr(2);
          if (t != "" && t.substr(0, 3) != "---") { rec.push("text"); rec.push(t); rec.push(""); }
        }
        if (rec.length > 2) recs.push(rec);
      }
    }
  var res = key == "" ? null : [key, recs];
  res;
});

// (the battle log screen is not a page: it is read line by line, panels.hx, "THE BATTLE LOG")

tba_syncPage = function(out, st) {
  var pg = tba_pages.get(tba_cn(st));
  if (pg == null) tba_pageKey = "";
  else {
    var p = pg(st);
    if (p != null && p[0] != tba_pageKey) { tba_pageKey = p[0]; for (pr in p[1]) out.push(pr); }
  }
  0;
};

// ---- dialogue: each page of each live dialog box is spoken once, whole, when it is set (the game types it
// out afterwards; the typing is never a trigger). The speaker's name leads a box's first page.
tba_dlgObjs = []; tba_dlgTexts = [];
// a speech bubble has no name line: its arrow points at the figure speaking. That figure's name, or "".
tba_bubbleWho = function(c) {
  var pc = Reflect.field(c, "parentCharacter"); var r = "";
  if (pc != null && Reflect.field(pc, "name") != null) r = Std.string(pc.name);
  r;
};
// ---- the dialogue history: every dialogue page and speech bubble shown, in order, kept by the mod (the game
// keeps none). Read with the dialogue keys without advancing anything. An entry is kept by its number, so
// new lines arriving do not move the place being read. The oldest lines fall away past 400. At either end the same
// entry is said again after "Oldest line" or "Newest line" (coordinator, 2026-12-03: the edge repeat's plain repeat is
// for the game's menus; two entries can be alike, so the word says that the end was reached).
tba_dh = []; tba_dhBase = 0; tba_dhAt = -1;
tba_dhAdd = function(speaker, sicons, text, ticons) {
  var e = [speaker, sicons, text, ticons];
  tba_dh.push(e);
  if (tba_dh.length > 400) { tba_dh.shift(); tba_dhBase++; }
  0;
};
tba_dhKey = function(k) {
  var r = []; var n = tba_dh.length; var last = tba_dhBase + n - 1;
  if (n == 0) r.push(["I", "key", "word", "No dialogue yet", ""]);
  else {
    var note = "";
    if (k == "m" || tba_dhAt < 0) tba_dhAt = last;
    else if (k == "p") { if (tba_dhAt > tba_dhBase) tba_dhAt--; else note = "Oldest line"; }
    else if (k == "n") { if (tba_dhAt < last) tba_dhAt++; else note = "Newest line"; }
    if (tba_dhAt < tba_dhBase) tba_dhAt = tba_dhBase;
    var e = tba_dh[tba_dhAt - tba_dhBase];
    var rec = ["I", "review"];
    if (note != "") { rec.push("title"); rec.push(note); rec.push(""); }
    if (e[0] != "") { rec.push("speaker"); rec.push(e[0]); rec.push(e[1]); }
    rec.push("text"); rec.push(e[2]); rec.push(e[3]);
    rec.push("pos"); rec.push((tba_dhAt - tba_dhBase + 1) + "," + n); rec.push("");
    r.push(rec);
  }
  r;
};
// An item gain box (after a battle, a chest in a scene, mission end, defeat) is three dialog boxes and two menus
// in one widget: the message, the list of what was gained, the highlighted item's description, Continue and
// Battle Log. The game draws the whole list at once, so it is said with the message. The description belongs to
// the highlighted item and is said after it, as its help line (tba_gainHelp), not as dialogue.
tba_gainOf = function(c) { var p = Reflect.field(c, "parent"); (p != null && tba_cn(p) == "timegame.ui.ItemDialog") ? p : null; };
// the vending machines (town and mission) are built the same way: a list, and a box describing the highlighted row.
// So is a relic gain (RelicDialog.new L22 to L49: relicTextDialog "You receive the following relics.", the list
// relicDialog, the box relicDescDialog that _onRelicDialogHighlight L63 to L65 fills for the highlighted relic, and
// Continue): its description was said as dialogue before the relic's name ("Increases Focus and Toughness by +5 and
// +15%." then "Hades Gem, 2 of 3", heard in play 2026-12-05); now the name comes first and the description after it,
// as an item's (2026-12-06).
tba_descOf = function(c) {
  var p = Reflect.field(c, "parent"); var n = p == null ? "" : tba_cn(p);
  (n == "timegame.ui.ItemDialog" || n == "timegame.city.CityVendorDialog" || n == "timegame.encounters.states.VendorDialog" || n == "timegame.ui.RelicDialog") ? p : null;
};
// of such a widget: the box describing the highlighted row, and the list
tba_descBox = function(g) { var r = null; if (g != null) { r = Reflect.field(g, "itemDescDialog"); if (r == null) r = Reflect.field(g, "relicDescDialog"); } r; };
tba_descList = function(g) { var r = null; if (g != null) { r = Reflect.field(g, "itemDialog"); if (r == null) r = Reflect.field(g, "relicDialog"); } r; };
// A price or cost is drawn as a number with the currency's picture beside it ("60" and the particle picture; "Restock
// 25" and the picture). The picture has no words, so its word follows the number it stands beside.
tba_curWords = function(o) {
  var marks = []; var words = []; var last = null;
  var walk = null;
  walk = function(x, d) {
    if (x != null && d < 7 && x.visible != false) {
      if (Std.is(x, tba_Label)) last = x;
      var fr = "";
      if (Reflect.field(x, "sprite") != null && x.sprite != null && x.sprite.animation != null && x.sprite.animation.frameName != null) fr = Std.string(x.sprite.animation.frameName);
      var w = fr == "particle_icon.png" ? "Particles" : (fr == "soul_gem.png" ? "Soul Gems" : "");
      if (w != "" && last != null && marks.indexOf(last) < 0) { marks.push(last); words.push(w); }
      // the unspent skill point mark on a hero row: a picture with the count drawn inside it
      if (tba_cn(x) == "timegame.ui.SkillPointIcon" && x.exists != false && tba_spBadgeOn(x)) for (sl in tba_gather(x, [], 0)) if (marks.indexOf(sl) < 0) { marks.push(sl); words.push("skill point"); }
      var m = Reflect.field(x, "members"); if (m != null) for (y in m) walk(y, d + 1);
    }
    0;
  };
  walk(o, 0);
  var r = [marks, words]; r;
};
// a label's text with the currency word after it, when its picture stands beside it
tba_curText = function(cur, l, t) { var k = cur[0].indexOf(l); var w = k >= 0 ? cur[1][k] : ""; if (w == "skill point" && tba_trim(t) != "1") w = "skill points"; if (w != "skill point") w = tba_countNoun(tba_trim(t), w); k >= 0 ? StringTools.rtrim(t) + " " + w : t; };
// (2026-12-07, batch 3, the log review's finding 15: "1 Encyclopedias") a counted thing's word in the singular after a
// count of exactly 1: the plural's last "s" dropped ("1 Encyclopedia", "1 Particle", "1 Soul Gem"); any other count, or a
// word not ending in "s", as it is
tba_countNoun = function(n, w) { var r = w; if (n == "1" && w != null && w.length > 1 && StringTools.endsWith(w, "s")) r = w.substr(0, w.length - 1); r; };
tba_gainHelp = function(rec, c) {
  var g = tba_descOf(c); var dd = tba_descBox(g);
  if (g != null && c == tba_descList(g) && dd != null && tba_has(dd.dialogText)) { rec.push("panel"); rec.push(tba_lt(dd.dialogText)); rec.push(tba_li(dd.dialogText)); }   // the item's description box: setting panel_auto
  0;
};
// the skill point badge (SkillPointIcon: the picture with the count drawn inside it, SkillPointIcon.updateCounter L27
// to L35) as words, with the count it draws: "1 skill point", "3 skill points"; spend (the panel review's form) adds
// "to spend". With no count drawn, "skill points to spend". (2026-12-06, a player's report: the count, wherever the
// game draws the badge with its number.)
tba_spWords = function(sp, spend) {
  var g = tba_gather(sp, [], 0); var nn = g.length > 0 ? tba_trim(tba_lt(g[0])) : "";
  var r = nn == "" ? "skill points to spend" : nn + (nn == "1" ? " skill point" : " skill points") + (spend ? " to spend" : "");
  r;
};
// SKILL POINTS, ONE RULE (2026-12-07, batch 3 item 46; owner: "Skill data is inaccurate though"). A hero counts only as
// the game counts him for its badges: his points (Character.skillPoints, earned less spent) above 0, and not every skill
// maxed unless he has forms (SkillPointIcon.updateCounter L29 to L35: the count is forced to 0 when areSkillsMaxed and
// multiForms is null, and the badge hides at 0; FaceIcon.new L90 to L91 and updateBars L118 to L121 hide the map's and
// the reserve row's mark on the same test, with the base form's points). Every badge the readers say goes through
// tba_spBadgeOn: drawn (UIElement.hide sets the badge's own visible false and each of its children's, L204 to L215,
// read; PARITY.md), inside a box that is drawn, and with a count above 0 where a count is drawn (a box that draws "0"
// is a hero with none). L asks tba_spCount, the same test made on the hero.
tba_spBadgeOn = function(sp) {
  var r = sp != null && tba_shown(sp) && tba_pvChainShown(sp);
  if (r) { var g = tba_gather(sp, [], 0); var nn = g.length > 0 ? tba_trim(tba_lt(g[0])) : ""; var n = Std.parseInt(nn); if (nn != "" && (n == null || n <= 0)) r = false; }
  r;
};
// (Batch 3 review, finding 6: checked, kept.) The forms test is on the hero object as held, not on its base form, as the
// game's own marks make it: FaceIcon.new L90 and updateBars L118 take the points from baseForm(c) but read multiForms
// (+0x1e8) and areSkillsMaxed on c itself; SkillPointIcon.updateCounter L29 to L30 reads all three on its character. L
// reads the same objects the marks hold (on a mission the party's members, the map's faces; in town the All Heroes
// list's heroes), so a hero held in a form is counted exactly as his mark shows him. Reading multiForms on the base
// form instead would part L from the mark.
tba_spCount = function(c) {
  var n = 0;
  if (c != null) {
    var bf = c.baseForm(); var k = (bf != null ? bf : c).skillPoints();
    if (k != null && k > 0) n = k;
    if (n > 0 && Reflect.field(c, "multiForms") == null && c.areSkillsMaxed() == true) n = 0;
  }
  n;
};
tba_tutKeys = function(t) {
  // the game's speed tutorial names keys the game does not use ("L1 or L2", "+ or -"): owner ruling, the real bindings
  StringTools.replace(t, "press L1 or L2 on your controller, or + or - on your keyboard", "press the left or right shoulder button on your controller, or minus or equals, or Page Up or Page Down, on your keyboard");
};
tba_syncDialogs = function(out) {
  var objs = []; var texts = [];
  for (c in Chrome.currentChromes) if (Std.is(c, tba_Dialog) && c.exists && c.alive) {
    var page = tba_lt(c.dialogText);
    var at = tba_dlgObjs.indexOf(c);
    var gain = tba_gainOf(c); var dsc = tba_descOf(c);
    var isDesc = (dsc != null && c == tba_descBox(dsc)) || tba_gsIsBox(c);      // said with the highlighted item (tba_gainHelp; a granted skill's box, ui.hx tba_gsPart)
    if (!isDesc && tba_trim(page) != "" && (at < 0 || tba_dlgTexts[at] != page)) {
      var rec = ["Q", "dialog"];
      if (at < 0) {
        var sp = tba_titleLabel(c.smallTitle); if (tba_has(sp)) { rec.push("speaker"); rec.push(tba_lt(sp)); rec.push(tba_li(sp)); }
        else if (tba_bubbleWho(c) != "") { rec.push("speaker"); rec.push(tba_bubbleWho(c)); rec.push(""); }
        var tt = tba_titleLabel(c.title); if (tba_has(tt)) { rec.push("title"); rec.push(tba_lt(tt)); rec.push(tba_li(tt)); }
      }
      var pli = tba_li(c.dialogText);
      rec.push("text"); rec.push(pli == "" ? tba_tutKeys(page) : page); rec.push(pli);
      // the gained items, as the list draws them ("10 Particles", "Disintegration Bomb (x2)")
      if (gain != null && c == gain.itemTextDialog && gain.itemDialog != null) for (io in gain.itemDialog.optionList) if (tba_has(io)) { rec.push("label"); rec.push(tba_lt(io)); rec.push(tba_li(io)); }
      out.push(rec);
      var hsp = tba_titleLabel(c.smallTitle);
      tba_dhAdd(tba_has(hsp) ? tba_lt(hsp) : tba_bubbleWho(c), tba_has(hsp) ? tba_li(hsp) : "", page, tba_li(c.dialogText));
      tba_tutShown(c);      // a tutorial's page said as its box shows it (TUTORIALS below)
    }
    objs.push(c); texts.push(page);
  }
  tba_dlgObjs = objs; tba_dlgTexts = texts;
  0;
};

// ---- TUTORIALS, NEVER LOST (2026-12-06, batch item 12; R16, a player's report: "an elite fight showed its rewards, even
// though there seemed to be a tutorial message beneath it. When I hit continue to acknowledge rewards, the screen closed,
// so I never saw what that tutorial message was"). The game makes a tutorial with DialogState.fromTutorial (or
// fromCharacterTutorial), which marks it seen (Unlocks.markTutorialViewed, DialogState.hx L37) before anything is shown,
// and opens it as a sub-screen; it never offers a tutorial twice. Read from the decompile (not run): mid-battle tutorials
// come from what an action does (a hero downed, a resist, a taunt, sleep, instability, a hero's first turn); a battle
// does not update under an open tutorial, so the rewards normally wait for it; but a tutorial opened after the victory's
// sequence has begun sits over the rewards box, which takes the focus beneath it; a second tutorial asked for in the same
// frame replaces the first's request (FlxState.openSubState keeps one), so the first, already marked seen, never opens;
// and a tutorial still open when the battle's screen is switched away is destroyed with it (FlxState.destroy).
// So every tutorial made is followed from the moment it is made (its name from the argument note on fromTutorial, its
// words from the DialogState noted as it is made, hooks.cpp): its pages are said as its box shows them, as before
// (tba_syncDialogs, which counts them here). At the first look in a later frame that finds it neither open nor waiting to
// open on any screen, the pages its box never showed are said then, queued, the first with the tutorial's small title
// ("Tutorial") and title, and each goes into the dialogue history (F2 to F4), so a tutorial whose screen closed or never
// opened is still heard, after whatever was said before (the rewards, if they came first), and can be read again later.
// A tutorial read to its end says nothing more. Its words are the game's own: the tutorial's entries as parsed into the
// screen's dialogs (DialogState.new L54) and, once its box is built, the box's own pages (Dialog.text: the page shown and
// those after it, Dialog.nextText L175 to L185).
// HOW FAR IT GOT (2026-12-07, the batch 2 review's finding 4). The pages shown are known by where the game's own screen
// stands, not by counting the pages said: at every look while the tutorial is open, the pages it has not yet shown are
// those after the page its box shows and every page of the entries still waiting in its dialogs (tba_tutLeft), so the
// pages shown are all the others. Counting the lines said fell one behind whenever the box moved two pages between two
// looks (two presses landing in one frame) or showed two pages alike, and the late part then said the last page again
// and lost its place. The count is still kept, and the further of the two is believed, so a screen whose fields cannot be
// read behaves as before. A page passed over by two presses at once is shown and gone, as in any dialogue, and is not
// said late.
tba_tutName = null;       // the name of a tutorial being made, until its screen's note comes (notes of one frame come together)
tba_tuts = [];            // tutorials made and not yet settled: [screen, name, pages, pages shown, frame made]; a page is [small title, title, text, entry]
tba_tutLogs = [];         // lines for the log, written at the next look
tba_tutOwn = function(id, v) { id == 14 || (id == 13 && v != null && v[0] == "tutorial"); };
tba_tutPages = function(o) {
  var r = []; var en = 0; var d = Reflect.field(o, "dialog");
  if (d != null) {
    var tx = Reflect.field(d, "text"); var sm = tba_titleLabel(Reflect.field(d, "smallTitle")); var tt = tba_titleLabel(Reflect.field(d, "title"));
    var smw = tba_has(sm) ? tba_lt(sm) : ""; var ttw = tba_has(tt) ? tba_lt(tt) : "";
    if (tx != null) for (p in tx) if (p != null) { var e = [smw, ttw, Std.string(p), en]; r.push(e); }
    en++;
  }
  var ds = Reflect.field(o, "dialogs");
  if (ds != null) for (de in ds) if (de != null) {
    var dt = Reflect.field(de, "text"); var ds2 = Reflect.field(de, "small_title"); var dti = Reflect.field(de, "title");
    var pl = dt == null ? [] : (Std.string(Type.typeof(dt)) == "TClass(String)" ? [dt] : dt);      // (a list of pages; a lone page as a string, to be safe)
    for (p2 in pl) if (p2 != null) { var e2 = [ds2 == null ? "" : Std.string(ds2), dti == null ? "" : Std.string(dti), Std.string(p2), en]; r.push(e2); }
    en++;
  }
  r;
};
// a note from the library's hand-off (battle.hx tba_events): 13 the name a tutorial is made from, 14 a dialogue screen made
tba_tutNote = function(id, v) {
  if (id == 13) tba_tutName = Std.string(v[1]);
  else if (tba_tutName != null && v != null) {
    var t = [v, tba_tutName, tba_tutPages(v), 0, FlxG.game.ticks];
    tba_tuts.push(t); tba_tutName = null;
    if (tba_tuts.length > 8) tba_tuts.shift();
    tba_tutLogs.push("tutorial made: " + t[1] + ", " + t[2].length + (t[2].length == 1 ? " page" : " pages"));
  }
  0;
};
tba_tutShown = function(c) { for (t in tba_tuts) if (Reflect.field(t[0], "dialog") == c) t[3] = t[3] + 1; 0; };
// the pages a tutorial's screen has not yet shown, counted as tba_tutPages counts them (HOW FAR IT GOT, above): those
// after the page its box shows, then every page of the entries still waiting in its dialogs; -1 when neither can be read
tba_tutLeft = function(o) {
  var n = 0; var ok = false; var d = Reflect.field(o, "dialog");
  if (d != null) {
    var tx = Reflect.field(d, "text");
    if (tx != null) { var c = 0; for (p in tx) if (p != null) c++; if (c > 0) n = n + c - 1; ok = true; }
  }
  var ds = Reflect.field(o, "dialogs");
  if (ds != null) {
    ok = true;
    for (de in ds) if (de != null) {
      var dt = Reflect.field(de, "text");
      var pl = dt == null ? [] : (Std.string(Type.typeof(dt)) == "TClass(String)" ? [dt] : dt);
      for (p2 in pl) if (p2 != null) n++;
    }
  }
  ok ? n : -1;
};
// at a look while the tutorial is open: the pages shown, from where its screen stands, when that is further than the count
tba_tutReach = function(t) {
  var lf = tba_tutLeft(t[0]);
  if (lf >= 0) { var sh = t[2].length - lf; if (sh > t[3]) t[3] = sh; }
  0;
};
// open on a screen of the game's, or asked to open (FlxState.openSubState keeps the request until the screen's next update)
tba_tutLive = function(o) {
  var live = false; var s = FlxG.state; var d = 0;
  while (s != null && d < 12) { if (s == o || Reflect.field(s, "_requestedSubState") == o) live = true; s = Reflect.field(s, "subState"); d++; }
  live;
};
tba_tutSettle = function(out) {
  for (l in tba_tutLogs) out.push(["C", "log", l]);
  tba_tutLogs = [];
  if (tba_tuts.length > 0) {
    var keep = []; var now = FlxG.game.ticks;
    for (t in tba_tuts) {
      if (t[4] == now || tba_tutLive(t[0])) { tba_tutReach(t); keep.push(t); }
      else {
        var pages = t[2]; var k = t[3]; var lastEntry = -1; var first = true;
        if (k < pages.length) out.push(["C", "log", "tutorial " + t[1] + ": its screen closed or never opened with " + (pages.length - k) + " of " + pages.length + " pages not shown; said now"]);
        while (k < pages.length) {
          var pg = pages[k]; var rec = ["Q", "dialog"];
          if (first || pg[3] != lastEntry) {
            if (pg[0] != "") { rec.push("speaker"); rec.push(pg[0]); rec.push(""); }
            if (pg[1] != "") { rec.push("title"); rec.push(pg[1]); rec.push(""); }
          }
          first = false; lastEntry = pg[3];
          rec.push("text"); rec.push(tba_tutKeys(pg[2])); rec.push("");
          out.push(rec);
          tba_dhAdd(pg[0], "", pg[2], "");
          k++;
        }
      }
    }
    tba_tuts = keep;
  }
  0;
};

// ---- help lines: a box on the front screen with no options and a single label ("Select a front-line hero to
// be your party leader.", a description that follows the selection). Its text is spoken when it is new: before
// the selection on arriving at a screen or menu, after it when it changed along with the selection.
tba_helpSeen = [];
// (2026-12-07, item 55, owner: "Yes") A BATTLE LIST'S DESCRIPTION ON ARRIVING. In battle the info box holds the
// description of the option highlighted in the action menu, the skill list, a sub-menu, the item list or the Break
// menu; the game sets it whenever the highlight lands, on a return too (BattleState._handleSkillHighlight L3566). Said:
// after Enter on Whirlwind and Escape from its target list, "Four Pillars. Whirlwind, 67, MP. Level 2, Shifts target
// randomly. ..." with no description (Chronophone.log 14:41:57; the older logs the same after a cancel on the main skill
// list: "Fire Blast, 116, MP. Level 2, ...", "Split Arrow, 43, MP. Level 2, ..."). The box held the description all
// along; the target list's look had taken it as seen (no help line of the target list says it), so the return left it out. Now, on
// arriving at one of those lists, what was seen before counts for nothing: the line says the box as it stands, which is
// the highlighted option's description. Moving within the list is as before.
tba_infoList = function(st, c) {
  var b = Reg.getBattleState();
  b != null && st == b && c != null && (c == b.actionChrome || c == b.skillChrome || c == b.itemChrome || c == Reflect.field(b, "breakChrome") || tba_isSubMenu(b, c));
};
tba_helpBoxes = function(st) {
  var r = []; var hb = Reg.getBattleState();
  // in battle only the game's own info boxes are help lines; the rest of the battle display's small boxes are not
  if (hb != null && hb == st) { for (ib in [hb.infoChrome, hb.infoChromeLv2, hb.infoChromeLv3]) if (ib != null && ib.exists && ib.alive && ib.visible && tba_gather(ib, [], 0).length == 1) r.push(ib); }
  else
  for (c in Chrome.currentChromes) if (c.exists && c.alive && c.visible && !c.hasInputFocus && c.optionList.length == 0 && tba_cn(c) == "timegame.ui.Chrome" && c.title == null && c.smallTitle == null && tba_cn(c.parent) == "" && tba_inState(st, c)) {
    var g = tba_gather(c, [], 0);
    // (a hero's story on the status sheet is part of a long stat block: left to the panel review, ruling 3b-2)
    // (polish review 2026-12-10, item 19) the Skills screen's description box is part of the skill row's line (panels.hx),
    // not a help line, so only the screen's real help ("Select a skill.") is kept as heard
    if (g.length == 1 && tba_kids(c).length <= 3 && !(tba_cn(st) == "StatusMenuState" && tba_lt(g[0]).length > 200) && !(tba_cn(st) == "SkillsMenuState" && c == Reflect.field(st, "_descriptionChrome")) && !(c == Reflect.field(st, "_helpChrome") && tba_imStale(st, 0))) r.push(c);      // (item 22, ui.hx: a used-up item's description beside the next item is left out)
  }
  r;
};
// Puts unseen help lines into the record. With arriving true (the selection has just come to this screen or
// menu), the boxes above the selection (refY) are said as headings; otherwise every unseen line is said as help.
// Owner ruling: the option comes first, then its help line. So on arriving only a screen's instruction ("Select a
// skill.", "Choose a Game Mode.") is said before the selection; a line that describes the option is said after it.
// A help box that only repeats words already in the line (the town's building name plate) is not said again.
// (Q7-UI: the item-use prompt "Use Potion on whom?" is the hero choice's instruction)
tba_isInstruction = function(t) { StringTools.startsWith(t, "Select") || StringTools.startsWith(t, "Choose") || StringTools.endsWith(t, " on whom?"); };
// screens whose one-line box above the list is the screen's title, said once, first, on arriving, as an instruction is.
// The distortion list (DistortionMenuState.create L47 to L52: "All active distortion effects." in a box of its own at
// the top, the list below it) said it after the first distortion, as a panel (2026-12-06, a player's report).
tba_helpTitleScreens = ["DistortionMenuState"];
tba_helpParts = function(rec, st, arriving, refY) {
  var seen = tba_helpSeen.copy();
  for (hb in tba_helpBoxes(st)) {
    var h = tba_gather(hb, [], 0)[0]; var ht = tba_lt(h);
    if (tba_helpSeen.indexOf(ht) < 0 && rec.indexOf(ht) < 0) {
      // (a line that changed with the selection describes it: a panel beside it, read only with panel_auto on)
      if (!arriving || (hb.y < refY && (tba_isInstruction(tba_trim(ht)) || tba_helpTitleScreens.indexOf(tba_cn(st)) >= 0))) { if (arriving || tba_panelAuto) { rec.push(arriving ? "title" : "help"); rec.push(ht); rec.push(tba_li(h)); } seen.push(ht); }
    }
  }
  if (!arriving) { seen = []; for (hb2 in tba_helpBoxes(st)) seen.push(tba_lt(tba_gather(hb2, [], 0)[0])); }
  tba_helpSeen = seen;
};
// The item pack screen's Begin and Cancel buttons are one-option menus that take the game's focus, so the menu
// reader speaks them like any menu ("Begin. Start your adventure!"). The game's own paths, confirmed with real
// keys on 2026-12-01: Right from the right-hand pack slot goes to Begin; Escape goes to Cancel; Up or Down moves
// between Cancel and Begin; Left goes back to the packs. The mod's own Begin key (B, 0.7.0 to 0.8.0) is retired.

// ---- the general reader for screens that keep their own selection and have no reader above: the game's
// shared pointer says where the selection is. The screen's own pointer object holds the point it points at;
// the selected thing is the smallest box of the front screen that the point lies in, and what is spoken is
// that box's labels (or, for a box that is one part of a group, the group's labels).
tba_ptrFields = new haxe.ds.StringMap();   // screen class -> names of its fields that hold a pointer
tba_Pointer = Type.resolveClass("timegame.ui.Pointer");
tba_CharGroup = Type.resolveClass("timegame.ui.CharacterSelectGroup");
tba_statePointer = function(st) {
  var cn = tba_cn(st); var names = tba_ptrFields.get(cn);
  if (names == null) {
    names = [];
    // (a screen may make its pointer later, as the distortion encounter does for its choice: a field named for a
    // pointer is kept even while it is still empty)
    for (f in Type.getInstanceFields(Type.getClass(st))) { var v = Reflect.field(st, f); if ((v != null && Std.is(v, tba_Pointer)) || (v == null && f.toLowerCase().indexOf("pointer") >= 0 && f.toLowerCase().indexOf("index") < 0)) names.push(f); }
    tba_ptrFields.set(cn, names);
  }
  var r = null;
  for (nm in names) { var pv = Reflect.field(st, nm); if (r == null && pv != null && pv.exists && pv.visible && pv.pointingAt != null) r = pv; }
  r;
};
// (Q7-UI: the boxes looked at may belong to another screen, host: the item-use hero choice points from the items
// sub-screen at the party menu's hero cards underneath it. tba_pointed is the usual case, the front screen's own.)
tba_pointed = function(st) { tba_pointedIn(st, st); };
tba_pointedIn = function(st, host) {
  var res = null;
  var ptr = tba_statePointer(st);
  if (ptr != null) {
    var px = ptr.pointingAt.x; var py = ptr.pointingAt.y; var best = null; var bestArea = 0.0; var peers = [];
    // (2026-12-07, batch 3, the log review's finding 8: the first Up into the second row of a ten-skill Skills screen said
    // nothing) A box inside a group the game has hidden is not drawn, and is passed over when a drawn box is under the
    // point too. The Skills screen hides the rows scrolled out of view by their own visible flag and leaves them where
    // they last stood (SkillsMenuState.updateSkillPositions L229 to L247, read): scrolled down one row, the hidden first
    // row lies exactly under the second, the top row in view, and won the tie as the box made first; its labels, hidden,
    // gave nothing to say. A hidden box loses only to a drawn one: with no drawn box under the point, the old choice stands.
    var bestS = null; var bestSArea = 0.0;
    for (c in Chrome.currentChromes) if (c.exists && c.alive && c.visible && !Std.is(c, tba_Dialog)) {
      var w = c.setWidth; var h = c.setHeight;
      if (w != null && h != null && w > 0 && h > 0 && px >= c.x - 4 && px <= c.x + w + 4 && py >= c.y - 4 && py <= c.y + h + 4 && tba_inState(host, c)) {
        var area = w * h + Math.abs(px - c.x);      // the smallest box; of equals, the one whose left edge is nearest
        if (best == null || area < bestArea) { best = c; bestArea = area; }
        if ((bestS == null || area < bestSArea) && tba_pvChainShown(c)) { bestS = c; bestSArea = area; }
      }
    }
    if (bestS != null) best = bestS;
    if (best != null) {
      // the box's peers: boxes of the same kind on this screen (and, for a plain box, the same size), in the game's own order
      var plain = tba_cn(best) == "timegame.ui.Chrome" && best.parent == null;
      for (c2 in Chrome.currentChromes) if (c2.exists && c2.alive && c2.visible && (!plain || (c2.setWidth == best.setWidth && c2.setHeight == best.setHeight)) && tba_cn(c2) == tba_cn(best) && tba_cn(c2.parent) == tba_cn(best.parent) && tba_inState(host, c2)) peers.push(c2);
      var root = best; var depth = 0;
      // the box may be one part of a larger one (a hero's card): take the largest surrounding box that is still one thing
      while (root.parent != null && depth < 4 && tba_gather(root.parent, [], 0).length <= 12) { root = root.parent; depth++; }
      res = [root, [], peers.indexOf(best), peers.length, null];
      // A big panel with many labels (a status sheet): the pointer is at one row of it. The row is the labels
      // level with the point, left to right: a name and its value.
      var all = tba_gather(root, [], 0);
      if (all.length > 14) {
        var near = null; var nd = 100000.0;
        for (al in all) if (al.x >= px - 24) { var dd = Math.abs(al.y + 12 - py) * 4 + Math.abs(al.x - px) * 0.05; if (dd < nd) { nd = dd; near = al; } }
        if (near != null && nd < 120) {
          var row = [];
          for (al2 in all) if (Math.abs(al2.y - near.y) <= 6) row.push(al2);
          row.sort(function(ra, rb) { ra.x < rb.x ? -1 : (ra.x > rb.x ? 1 : 0); });
          // of a row with several columns, the cell is the first label at or right of the point, and the label after it
          var ri = 0; var rk = 0;
          for (rl in row) { if (rl.x < px - 24) ri = rk + 1; rk++; }
          var parts = [];
          if (ri < row.length) { parts.push("label"); parts.push(tba_lt(row[ri])); parts.push(tba_li(row[ri])); near = row[ri]; }
          if (ri + 1 < row.length) { parts.push("value"); parts.push(tba_lt(row[ri + 1])); parts.push(tba_li(row[ri + 1])); }
          if (parts.length > 0) res = [near, [], -1, 0, null, null, parts];
        }
      }
    }
  }
  res;
};

// ---- tooltips: the game makes one inside a highlight (a relic's note, for example). Spoken once, after the
// selection's own line.
tba_tipObjs = [];
tba_syncTips = function(out) {
  var objs = [];
  for (c in Chrome.currentChromes) if (Std.is(c, tba_Tooltip) && c.exists && c.alive && c.visible) {
    objs.push(c);
    if (tba_tipObjs.indexOf(c) < 0 && tba_panelAuto) {      // (a tooltip beside the selection is a panel: setting panel_auto)
      var rec = ["Q", "tooltip"];
      var tt = tba_titleLabel(c.smallTitle); if (tba_has(tt)) { rec.push("title"); rec.push(tba_lt(tt)); rec.push(tba_li(tt)); }
      var tl = Reflect.field(c, "dialogText");
      if (tba_has(tl)) { rec.push("text"); rec.push(tba_lt(tl)); rec.push(tba_li(tl)); out.push(rec); }
      // (2026-12-04) the tooltip was said with the selection: the panel review counts its words as said (panels.hx tba_pvSaid)
      tba_pvSaid += "|" + (tba_has(tt) ? tba_lt(tt) : "") + "|" + (tba_has(tl) ? tba_lt(tl) : "");
    }
  }
  tba_tipObjs = objs;
  0;
};

// ---- widgets that keep their own selection inside another screen (the reward choice after a Singularity battle):
// found through the boxes they own. Gives the same shape as a screen reader, or null.
tba_widget = function(st) {
  var r = null;
  for (c in Chrome.currentChromes) if (r == null && c.exists && c.alive && c.parent != null && tba_cn(c.parent) == "timegame.ui.AscensionRewardDialog") {
    var w = c.parent;
    if (w.hasFocus == true && w.rewardChromes != null && w.selectedIndex != null && tba_inState(st, w)) {
      var it = w.rewardChromes[w.selectedIndex];
      if (it != null) r = [it, [], w.selectedIndex, w.rewardChromes.length, null];
    }
  }
  r;
};

// a name's colour as the health word (owner ruling: "health white", "health yellow", "health red"); the colour is
// the game's own judgement by its own thresholds for that surface
// ---- a screen's context line: who or what the screen is about, said when it changes (the fighter on the battle
// status screen, with HP and MP as the screen shows them)
tba_ctxLast = "";
tba_stateContext = new haxe.ds.StringMap();
// (the battle status screen's fighter is its own reader's line, tba_screens "BattleStatusState")
// a hero's status sheet (party menu, the Inn's hero list): the hero it is about, said on arriving, with the
// vitals; the rest of the sheet (story, attributes) stays for the panel review (owner ruling: long stat blocks
// read only their header or vitals automatically)
tba_stateContext.set("StatusMenuState", function(st) {
  var r = "";
  for (c in Chrome.currentChromes) if (r == "" && c.exists && c.visible && tba_inState(st, c)) {
    var g = tba_gather(c, [], 0);
    if (g.length >= 10) {
      r = tba_lt(g[0]) + ", " + tba_lt(g[1]);
      for (k in 2...8) if (k + 1 < g.length && (tba_lt(g[k]) == "HP" || tba_lt(g[k]) == "MP")) r += ", " + tba_lt(g[k]) + " " + tba_lt(g[k + 1]);
    }
  }
  r;
});
// the portal's act cards: a locked act shows only a darkened screenshot and its requirement ("Act 1 Incomplete");
// the picture is said as the act's number (the cards run in act order) and "locked"
tba_stateContext.set("timegame.city.PortalMenuState", function(st) {
  var r = ""; var i = st.selectedDifficulty;
  if (st.difficultyChromes != null && i != null && i >= 0 && i < st.difficultyChromes.length) {
    var card = st.difficultyChromes[i];
    for (k in tba_kids(card)) if (r == "" && Reflect.field(k, "sprite") != null && k.sprite != null && k.sprite.graphic != null && Std.string(k.sprite.graphic.key).indexOf("_locked") >= 0) r = "Act " + (i + 1) + ", locked";
  }
  r;
});
tba_contextParts = function(rec, st) {
  var f = tba_stateContext.get(tba_cn(st));
  if (f == null) tba_ctxLast = "";
  else { var t = f(st); if (t != tba_ctxLast) { tba_ctxLast = t; if (t != "") { rec.push("title"); rec.push(t); rec.push(""); } } }
  0;
};
// ---- lines that explain the selected option, drawn in a box of their own (an effect's source and what it does)
tba_stateDetail = new haxe.ds.StringMap();
// (2026-12-11, item 53) the effect's name in that box in full, as the row says it (review.hx tba_fxFull)
tba_fxBoxLine = function(st, l) {
  var t = tba_trim(tba_lt(l)); var f = tba_fxFull(Reflect.field(st, "_selectedCharacter"), t);
  var r = f == t ? l : ["panel", f, tba_li(l)];
  r;
};
tba_stateDetail.set("BattleStatusState", function(st) { var r = []; for (l in tba_gather(st._effectInfoChrome, [], 0)) r.push(tba_fxBoxLine(st, l)); r; });
// a building upgrade: what it is for (the detail box's second line; the box's name repeats the row), then, on the
// upgrade list, the next level (BUILDING UPGRADES below). The level rows in full stay for the panel review.
tba_stateDetail.set("timegame.city.BuildingMenuState", function(st) {
  var r = [];
  if (st._upgradeDetailList != null) for (dc in st._upgradeDetailList) if (r.length == 0 && dc != null && dc.exists && dc.visible) { var g = tba_gather(dc, [], 0); if (g.length > 1) r.push(g[1]); }
  if (tba_bldOnList(st)) for (np in tba_bldNext(st)) r.push(np);      // (not while Build or its Confirm is open: those say what they always said)
  r;
});
// a reader's entry is a label, said as drawn, or a part of its own, [type, text, icons]
tba_detailParts = function(rec, st) {
  var f = tba_stateDetail.get(tba_cn(st)); var key = "";
  if (f != null) for (l in f(st)) {
    if (Std.is(l, tba_Label)) { rec.push("panel"); rec.push(tba_lt(l)); rec.push(tba_li(l)); key += tba_lt(l) + "|"; }   // a panel beside the selection: setting panel_auto
    else { rec.push(l[0]); rec.push(l[1]); rec.push(l[2]); key += l[1] + "|"; }
  }
  key;
};

// ---- BUILDING UPGRADES (BuildingMenuState: a building's upgrade screen, at the Inn through Inn Upgrades; owner,
// 2026-12-03: he bought the Gym and nothing said what it granted, and what each level grants and costs was only in the
// panel review). The screen keeps its own selection, outside any menu: a row per upgrade in _upgradeList
// (BuildingUpgradeNameChrome: the name, and the level pips the composer says as "level 1 of 3"; an infinite upgrade
// draws none), the selected one at _selectedUpgrade, and that upgrade's detail box at the same index of
// _upgradeDetailList (BuildingUpgradeDetailChrome: the name, what the upgrade is for, "Upgrade Levels", then a row per
// level in upgradeLevels, each a BuildingUpgradeDetailLevel with the labels name, desc and cost and the picture costIcon).
// A three-level upgrade has three level rows, for levels 1 to 3, whose words never change; an infinite one has one row,
// always the level after the current one (BuildingUpgradeDetailChrome.new and setLevel, BuildingMenuState.hx lines 388
// to 411 and 428 to 430). While Build or its Confirm is open the game kills the screen's pointer (update, line 277) and
// brings it back on the way out (_onUpgradeCancel, line 185): the pointer shown is the list holding the selection.
tba_bldOnList = function(st) { tba_shown(Reflect.field(st, "_pointer")); };
// the selected row, as the general pointer reader read it before (the row's box: its name and pips; its place)
tba_bldRow = function(st) {
  var rows = Reflect.field(st, "_upgradeList"); var i = Reflect.field(st, "_selectedUpgrade"); var r = null;
  if (tba_bldOnList(st) && rows != null && i != null && i >= 0 && i < rows.length && rows[i] != null) {
    var parts = []; var key = tba_boxParts(parts, rows[i]); tba_bldPipWords(parts, st, i);
    r = [rows[i], [], i, rows.length, null, null, parts, null, key + i + "|" + rows.length];
  }
  r;
};
tba_screens.set("timegame.city.BuildingMenuState", tba_bldRow);
// The pips are two pictures: level_0_building.png at level 0, and at levels 1 to 3 level_N.png, the level badge the
// Skills screen also draws (BuildingUpgradeNameChrome.setLevel, BuildingMenuState.hx lines 562 to 572). The composer
// says the first "level 0 of 3" and the badge "level 1" (its Skills wording), so a bought upgrade's row said "Gym,
// level 1." (live, 2026-12-04). Here the picture is said as the row's level out of the levels its detail box lists,
// whichever of the two is drawn: "level 1 of 3".
tba_bldPipWords = function(parts, st, i) {
  var nc = st._upgradeList[i]; var dl = st._upgradeDetailList; var dc = (dl != null && i < dl.length) ? dl[i] : null;
  var ls = dc == null ? null : Reflect.field(dc, "upgradeLevels"); var lv = nc == null ? null : nc.level; var k = 0;
  while (k + 2 < parts.length) {
    if (parts[k] == "icon" && Std.string(parts[k + 1]).indexOf("level_") == 0 && lv != null && ls != null && ls.length > 0) { parts[k] = "state"; parts[k + 1] = "level " + lv + " of " + ls.length; parts[k + 2] = ""; }
    k += 3;
  }
  0;
};
// The next level, said after what the upgrade is for (owner-approved shape, 2026-12-03: "Gym, level 1 of 3. Provides
// equipment to stay in shape and improve heroes' physical attributes. Next: Cross Training Equipment, all heroes also
// gain +5 base Agility, 300."): that level row's name, its line as drawn without its closing full stop, and its cost
// with the word for the currency picture drawn beside it, as the Build option says its cost ("Build, 100 Particles",
// tba_curWords). At the top level, "Fully upgraded." An infinite upgrade's one row is always the next level. Then,
// while the building is not yet built, the game's line for the row (_updatePointerPosition, lines 140 to 149: "Purchase
// this upgrade to build this building." on the first row, "You must build this building before you can buy this
// upgrade." on the rest), so every row of an unbuilt building says why; the help reader leaves out a line already in
// the record, so it is not said twice.
tba_bldNext = function(st) {
  var r = []; var i = st._selectedUpgrade; var rows = st._upgradeList; var dl = st._upgradeDetailList;
  var nc = (rows != null && i != null && i >= 0 && i < rows.length) ? rows[i] : null;
  var dc = (dl != null && i != null && i >= 0 && i < dl.length) ? dl[i] : null;
  var up = nc == null ? null : Reflect.field(nc, "upgrade"); var ls = dc == null ? null : Reflect.field(dc, "upgradeLevels");
  if (nc != null && ls != null && ls.length > 0) {
    var inf = up != null && Reflect.field(up, "infinite") == true; var lv = nc.level == null ? 0 : nc.level;
    // (2026-12-05, a player's report after 0.9.5: an upgrade's levels already bought were only in the panel review, so
    // what they gave could not be heard on the row) each level owned, before the next: "Owned: Weight Bench, All heroes
    // gain +5 base Power", in the shape of "Next:" without the cost
    if (!inf) for (ok in 0...(lv < ls.length ? lv : ls.length)) {
      var orow = ls[ok]; var osegs = [];
      if (orow != null && tba_has(orow.name)) { var on = [tba_lt(orow.name), tba_li(orow.name)]; osegs.push(on); }
      if (orow != null && tba_has(orow.desc)) { var od = [tba_bldNoStop(tba_lt(orow.desc)), tba_li(orow.desc)]; osegs.push(od); }
      if (osegs.length > 0) { var oj = tba_joinIcons("Owned: ", osegs, ", "); var op = ["panel", oj[0], oj[1]]; r.push(op); }
    }
    if (!inf && lv >= ls.length) { var fu = ["panel", "Fully upgraded.", ""]; r.push(fu); }
    else {
      var nx = inf ? ls[0] : ls[lv]; var segs = [];
      if (nx != null && tba_has(nx.name)) { var sn = [tba_lt(nx.name), tba_li(nx.name)]; segs.push(sn); }
      if (nx != null && tba_has(nx.desc)) { var sd = [tba_bldNoStop(tba_lt(nx.desc)), tba_li(nx.desc)]; segs.push(sd); }
      var ct = (nx != null && tba_has(nx.cost)) ? tba_trim(tba_lt(nx.cost)) : "";
      if (ct != "") { var cw = tba_bldCurWord(nx.costIcon); var sc = [cw == "" ? ct : ct + " " + cw, ""]; segs.push(sc); }
      if (segs.length > 0) { var j = tba_joinIcons("Next: ", segs, ", "); var np = ["panel", j[0], j[1]]; r.push(np); }
    }
  }
  var b = Reflect.field(st, "building"); var ht = Reflect.field(st, "_helpText");
  if (b != null && Reflect.field(b, "isBuilt") == false && tba_has(ht)) { var hm = ["panel", tba_lt(ht), tba_li(ht)]; r.push(hm); }
  r;
};
// a line without its closing full stop, so that the cost can follow it after a comma (an icon's padding at the very
// end, never seen, keeps the line as it is)
tba_bldNoStop = function(t) { var s = StringTools.rtrim(t); var r = (s.length > 0 && s.charAt(s.length - 1) == ".") ? s.substr(0, s.length - 1) : t; r; };
// the currency picture beside a cost, as its word (the words of tba_curWords), or ""
tba_bldCurWord = function(o) {
  var fr = o == null ? "" : tba_uiFrame(o);
  if (fr == "" && o != null) { var fn = Reflect.field(o, "frameName"); if (fn != null) fr = Std.string(fn); }
  var r = fr == "particle_icon.png" ? "Particles" : (fr == "soul_gem.png" ? "Soul Gems" : ""); r;
};
// pieces of label text joined into the text of one part, after a prefix and with a separator; each piece's icon places
// (tba_li: "image@place", the place counted in that label's own text) are moved along with it, so the composer still
// finds each icon's padding
tba_joinIcons = function(prefix, segs, sep) {
  var t = prefix; var ics = []; var k = 0;
  for (sg in segs) {
    if (k > 0) t += sep;
    var base = t.length; var il = sg[1] == null ? "" : Std.string(sg[1]);
    if (il != "") for (e in il.split(",")) { var at = e.lastIndexOf("@"); var p = at < 0 ? null : Std.parseInt(e.substr(at + 1)); ics.push(at < 0 ? e : e.substr(0, at) + "@" + ((p == null || p < 0) ? -1 : p + base)); }
    t += Std.string(sg[0]); k++;
  }
  var r = [t, ics.join(",")]; r;
};
// A purchase (BuildingMenuState._onConfirmSelect, lines 198 to 240): in the frame Confirm is chosen the game takes the
// particles, sets the row's level one higher (BuildingUpgradeNameChrome.setLevel, line 204) and the detail box's
// (BuildingUpgradeDetailChrome.setLevel, 205), records it (Unlocks.setBuildingUpgrade, 208), plays "buff", and closes
// Confirm and Build, the list taking the selection again (_onConfirmCancel and _onUpgradeCancel, 239 and 240). No
// selection event comes with it. So every look at this screen compares each row's level with the last look's (owner
// rule, 2026-12-03: speech tied to events, never to delays): a row whose level went up was bought in that frame, and
// the look comes at the end of the frame of the press that chose Confirm (pump.cpp: input looks that frame and the next
// two). Said once, in place of the row the list returns to: the row as it is now drawn ("Gym, level 1 of 3") and the
// line of the level bought ("All heroes gain +5 base Power."). An infinite upgrade draws no pips: its level is the
// game's own name for it, the upgrade's second name with UPGRADE.LEVEL as the level (BuildingUpgradeDetailLevel.setLevel,
// lines 490 to 497: "Research Level 4"), and its line is that row as it now reads ("[Currently: +4]"). The row's line
// is then taken as said, and the help line the game put back ("Select a building upgrade.") as seen, so the next move
// reads as any move does.
tba_bldSt = null; tba_bldLv = [];
tba_bldBought = function(out, st) {
  var got = false;
  if (st != null && tba_cn(st) == "timegame.city.BuildingMenuState") {
    var rows = Reflect.field(st, "_upgradeList"); var now = [];
    if (rows != null) for (nc in rows) now.push((nc == null || nc.level == null) ? -1 : nc.level);
    if (st == tba_bldSt) for (bi in 0...now.length) if (!got && bi < tba_bldLv.length && tba_bldLv[bi] >= 0 && now[bi] > tba_bldLv[bi]) {
      var rec = ["I", "focus"]; tba_bldBuyParts(rec, st, bi); out.push(rec); got = true;
      // (polish review 2026-12-10, item 31) then the particles left, as P says them (the game updates its counter in the
      // frame of the purchase, BuildingMenuState._onConfirmSelect L201): "658 Particles left."
      var pl = tba_counterText(false); if (pl != "") { rec.push("word"); rec.push(pl + " left"); rec.push(""); }
      var d = tba_bldRow(st); if (d != null) { tba_focus = st; tba_item = d[0]; tba_itemKey = d[8]; }
      tba_helpParts([], st, false, 0);
    }
    tba_bldSt = st; tba_bldLv = now;
  }
  got;
};
tba_bldBuyParts = function(rec, st, i) {
  var nc = st._upgradeList[i]; var dl = st._upgradeDetailList; var dc = (dl != null && i < dl.length) ? dl[i] : null;
  var up = Reflect.field(nc, "upgrade"); var ls = dc == null ? null : Reflect.field(dc, "upgradeLevels"); var lv = nc.level;
  var bp = []; tba_boxParts(bp, nc); tba_bldPipWords(bp, st, i); for (x in bp) rec.push(x);
  var lr = null;
  if (up != null && Reflect.field(up, "infinite") == true) {
    var nm = Reflect.field(up, "name");
    if (nm != null && nm.length > 1) { rec.push("label"); rec.push(tba_bldLevelText(nm[1], lv)); rec.push(""); }
    if (ls != null && ls.length > 0) lr = ls[0];
  } else if (ls != null && lv >= 1 && lv <= ls.length) lr = ls[lv - 1];
  if (lr != null && tba_has(lr.desc)) { rec.push("text"); rec.push(tba_lt(lr.desc)); rec.push(tba_li(lr.desc)); }
  0;
};
// the game's own filling of an upgrade's level words (BuildingUpgradeDetailLevel.setLevel): UPGRADE.LEVEL_M1 is the
// level before, UPGRADE.LEVEL the level
tba_bldLevelText = function(s, lv) { var r = StringTools.replace(StringTools.replace(Std.string(s), "UPGRADE.LEVEL_M1", Std.string(lv - 1)), "UPGRADE.LEVEL", Std.string(lv)); r; };

tba_band = function(color) {
  var cr = (color >> 16) & 255; var cg = (color >> 8) & 255; var cb = color & 255; var r = "";
  if (cr > 200 && cg > 200 && cb > 200) r = "health white";
  else if (cr > 200 && cg > 150 && cb < 140) r = "health yellow";
  else if (cr > 180 && cg < 150 && cb < 150) r = "health red";
  r;
};

// the texts the game draws beside a figure while a skill is aimed at it (hit chance, resist charges, HP), as shown
tba_hitWords = function(c) {
  var r = []; var sp = c == null ? null : Reflect.field(c, "_sprite"); var h = sp == null ? null : Reflect.field(sp, "battleHitChance");
  if (h != null && h.exists && h.visible && h.members != null) for (m in h.members) if (m != null && Std.is(m, tba_FlxText) && m.exists && m.visible && m.text != null && tba_trim(m.text) != "") r.push(tba_trim(m.text));
  r;
};
tba_hitShort = function(c) { var w = tba_hitWords(c); var r = ""; for (x in w) if (x.substr(0, 4) == "Hit:") r = " " + x; r; };
// (Live rerun of batch 3) the drawn words for a line that also says the effect list fxNames (tba_fxRowNames): a drawn
// resist count is left to that list, whose first row it is since item 49 (1) ("effects: Resist x3, Core Surge"), so the
// count is said once, in the quick check's and Tab's form. Heard: "Armor Drn, front, health white, Hit: 99%, Resist x3,
// effects: Resist x3, Core Surge, 2 of 6". With no resist row in the list, every drawn word as before.
tba_hitWordsBeside = function(c, fxNames) {
  var res = false; for (n in fxNames) if (StringTools.startsWith(n, "Resist x")) res = true;
  var r = []; for (w in tba_hitWords(c)) if (!(res && StringTools.startsWith(w, "Resist x"))) r.push(w);
  r;
};
// A battle target row whose skill covers more than one figure (owner, 2026-12-02: a multi selection is terse, names
// only, as fast as possible). Returns the units the selection covers, or [] for a single target. The others are the
// rows the game highlights with this one; failing those, the figures of this side the game lights (Q7-8, B70: Ion
// Blast lit three Brutes and marked no row).
// (2026-12-06, owner, batch item 18: "Multi target would get name, hit chance, and column, front or back ... front
// row, top to bottom, back row, top to bottom. Lines would read the front target (nearest the skill user) first.")
// Each unit is its name, its hit chance (multi_target_detail 1) and its column, "front" or "back" (with place_words
// on, its place word instead, "front top", as on a single target); the caller joins the units with semicolons:
// "Brute A 99% hit, front; Brute B 95% hit, front; Wolf C 90% hit, back" (the word "hit" since item 34). The list runs in place order, the front row top to
// bottom and then the back row, a summon right after its host and in its host's column; it no longer starts from the
// aimed-at unit, which is not marked.
tba_multiNames = function(c, o, i) {
  var r = []; var bs = Reg.getBattleState();
  if (bs != null && o != null && (c == bs.enemyChrome || c == bs.allyChrome)) {
    var team = c == bs.enemyChrome ? bs.team2 : bs.team1;
    var tf = tba_atSlot(team, i); var others = []; var oi = 0;
    for (oo in c.optionList) { if (oo != o && oo.highlighted == true && tba_trim(tba_lt(oo)) != "") others.push([oi, tba_multiUnit(tba_trim(tba_lt(oo)), tba_atSlot(team, oi), oi)]); oi++; }
    if (others.length == 0 && tf != null) for (lf in team) if (lf != null && lf != tf && lf != bs.selectedCharacter && lf.isDummy != true && lf.isDead != true) {
      var lsp = Reflect.field(lf, "_sprite"); var lh = lsp == null ? null : Reflect.field(lsp, "battleHighlight");
      if (lh != null && lh.exists == true && lh.visible != false) others.push([lf.partyPosition, tba_multiUnit(tba_name(lf), lf, lf.partyPosition)]);
    }
    var me = tba_trim(tba_lt(o));
    if (others.length > 0) {
      var all = others.copy(); if (me != "") all.push([i, tba_multiUnit(me, tf, i)]);
      all.sort(function(ua, ub) { var ka = tba_multiKey(ua[0]); var kb = tba_multiKey(ub[0]); ka < kb ? -1 : (ka > kb ? 1 : 0); });
      for (u in all) r.push(u[1]);
    }
  }
  r;
};
// a unit's order in the list: places 0 to 5 in turn, a summon (6 to 11) right after its host, an unknown place last
tba_multiKey = function(p) { var q = tba_placeOf(p); q < 0 ? 99 : q * 2 + (p >= 6 ? 1 : 0); };
// one unit of the list: "Brute A 99% hit, front"
// (2026-12-07, item 49 (10)) a downed unit says so, after its hit chance where the game draws one and before its
// column: "Mech A 99% hit, front; Acolyte A, downed, back" (heard: "Acolyte A, back", the aimed-at unit downed, with no
// number, which read like a fault). A single target already said "downed".
tba_multiUnit = function(nm, f, p) {
  var w = tba_spotWord(p);      // (review.hx: the one rule for a place on a target line and the battle status screen)
  var dn = f != null && f.isDowned == true && f.isDead != true;
  nm + tba_multiHit(f) + (dn ? ", downed" : "") + (w == "" ? "" : ", " + w);
};
// Settings the library sets after loading (Chronophone.ini): multi_target_detail and target_detail (owner,
// 2026-12-02: how much a target row says), ally_target_hp (2026-12-06, R10, batch item 30: an ally target's HP as
// numbers in place of its health colour). These are the defaults until it does.
tba_multiDetail = 1; tba_targetDetail = 2; tba_allyTargetHp = false;
// a figure's hit chance as the game draws it beside the figure ("Hit: 99%"), shortened for a multi selection to
// " 99% hit"; nothing at multi_target_detail 0 or where the game draws none. (2026-12-06, item 34, R13: a player
// could not tell that a bare "Spiderling B 36%" was a hit chance; the word follows the number, so the number, which
// is what differs from unit to unit, still comes first: "Spiderling B 36% hit, front".)
tba_multiHit = function(f) {
  var h = tba_multiDetail >= 1 && f != null ? tba_hitShort(f) : "";
  h == "" ? "" : " " + tba_trim(StringTools.replace(h, "Hit:", "")) + " hit";
};
// (2026-12-07, item 49 (15), the log review: "S.Grenade, (x2)" and "ReflectShld, 24, MP" in the battle's lists,
// while combat lines and the Skills screen say "Smoke Grenade" and "Reflector Shield") The battle's skill, item and
// Break lists and their sub-menus draw a skill's short name when the full one would not fit (BattleState.showItemChrome
// L1435: Skill.get_shortName); the option says the full name. The option's skill is its own data (what the game hands
// _handleSkillHighlight; the item list's data is the item, as item 27's brackets read it), failing that the acting
// hero's skill of that short name. The battle status screen's Active Effects rows likewise (review.hx tba_fxFull).
// Any other option, or a name the game drew in full, is as drawn.
tba_SkillCls = Type.resolveClass("timegame.Skill");
// (2026-12-10, item 53, FULL NAMES outside battle) a hero's class on a hero list (the Temple's bind list, the party
// and reserve choices): CharacterSelectGroup.setCharacters (L168 to L169, outc) draws the definition's className when it
// has under 11 letters, else its battleName ("Jackal Prst", "Spr Soldier", "Plague Doc"). The option's data is the
// Character; the line inside the option that reads its battleName is said as the className ("Jackal Priest"), as L and
// All Heroes already say it. [short, full], or null where the two are the same.
tba_optClassFull = function(o) {
  var r = null; var ch = o == null ? null : Reflect.field(o, "data");
  if (ch != null && tba_CharacterCls != null && Std.is(ch, tba_CharacterCls)) {
    var cd = null; try { cd = ch.characterDefinition(); } catch (e:Dynamic) { cd = null; }
    var cl = cd == null ? null : Reflect.field(cd, "className"); var bn = cd == null ? null : Reflect.field(cd, "battleName");
    if (cl != null && bn != null) {
      var cs = tba_trim(Std.string(cl)); var bs = tba_trim(Std.string(bn));
      if (bs != "" && cs != "" && bs != "null" && cs != "null" && bs != cs) r = [bs, cs];
    }
  }
  r;
};
tba_fullName = function(st, c, o, text) {
  var r = text; var b = Reg.getBattleState(); var t = tba_trim(text);
  if (b != null && st == b && c != null && o != null && t != "" && (c == b.skillChrome || c == b.itemChrome || c == Reflect.field(b, "breakChrome") || tba_isSubMenu(b, c))) {
    var sk = null; var d = Reflect.field(o, "data"); var tk = d == null ? "" : Std.string(Type.typeof(d));
    if (StringTools.startsWith(tk, "TClass") && tk != "TClass(String)" && tk != "TClass(Array)" && tba_SkillCls != null && Std.is(d, tba_SkillCls)) sk = d;
    var sel = b.selectedCharacter;
    if (sk == null && sel != null && Reflect.field(sel, "allSkills") != null) for (s in sel.allSkills()) if (sk == null && s != null && tba_cn(s) != "String" && Std.string(s.get_shortName()) == t) sk = s;
    if (sk != null) { var sn = Std.string(sk.get_shortName()); var fn = Std.string(sk.get_name()); if (sn == t && fn != sn && fn != "" && fn != "null") r = fn; }
  }
  else if (st != null && tba_cn(st) == "BattleStatusState" && c != null && c == Reflect.field(st, "_effectChrome")) r = tba_fxFull(Reflect.field(st, "_selectedCharacter"), t);
  r;
};
// S37: on entering the Break menu, the particle total the game shows beside it ("133 Particles")
tba_breakTotal = function(rec, c) {
  var b = Reg.getBattleState(); var sc = b == null ? null : Reflect.field(b, "supplyChrome");
  if (b != null && c == Reflect.field(b, "breakChrome") && sc != null && tba_shown(sc)) {
    var ws = []; for (l in tba_gather(sc, [], 0)) { var t = tba_trim(tba_lt(l)); if (t != "") ws.push(t); }
    if (ws.length > 0) { rec.push("text"); rec.push(ws.join(" ")); rec.push(""); }
  }
  0;
};
// S36: at a skill's Confirm step (a fixed shape, a self or random skill: no target list), who the game highlights.
// The figures it covers carry their battle highlight (CharacterActor.battleHighlight exists, seen live: Fire Blast
// lights the front row); the acting hero's own highlight is always on and is not counted. Said after the option
// as the skill and whom it covers.
// (2026-12-07, item 39; owner, 2026-12-06 night: "Area should always say hit chance and positions for targets
// unless it's all. Respecting config of course.") A side the skill covers in part is said as item 18's list: each unit
// with its hit chance and front or back (multi_target_detail 0 leaves the hit chance out, place_words 1 says the place
// word in place of front or back), the front row top to bottom, then the back row, a summon after its host:
// "Confirm, Fire Blast on Raider 99% hit, front; Lizardman 99% hit, front" (was "on Raider, Lizardman"). A side it
// covers whole (every fighter of it that is not a summon, two or more: no target shape ever holds a summon, places 6 to
// 11, Skill.getHitMatrix, so a summon left unlit does not make it less than whole; summon_code_notes.md) is said by the
// setting multi_target_all: 0 the side, "all enemies" or "all allies", as before; 1 the names alone in the list's
// order, "Raider, Lizardman, Wolf"; 2 the full list, as a side covered in part. Two sides lit are said enemies first,
// apart by a semicolon where either holds a list.
tba_multiAll = 0;      // setting multi_target_all
tba_isSummonF = function(f) { f != null && (f.isSummoned == true || (f.partyPosition != null && f.partyPosition >= 6)); };
tba_confirmCover = function(rec, c) {
  var b = Reg.getBattleState();
  if (b != null && c == b.confirmChrome) {
    var me = b.selectedCharacter; var parts = []; var sep = ", ";
    for (side in [2, 1]) {
      var team = side == 2 ? b.team2 : b.team1; var lit = []; var all = 0; var litMain = 0;
      for (f in team) if (f != null && f.isDummy != true && f.isDead != true && f != me) {
        var sm = tba_isSummonF(f);
        if (!sm) all++;
        var sp = Reflect.field(f, "_sprite"); var h = sp == null ? null : Reflect.field(sp, "battleHighlight");
        if (h != null && h.exists == true && h.visible != false) { lit.push(f); if (!sm) litMain++; }
      }
      if (lit.length > 0) {
        lit.sort(function(fa, fb) { var ka = tba_multiKey(fa.partyPosition); var kb = tba_multiKey(fb.partyPosition); ka < kb ? -1 : (ka > kb ? 1 : 0); });
        var whole = litMain == all && all > 1;
        var ws = [];
        if (whole && tba_multiAll <= 0) parts.push(side == 2 ? "all enemies" : "all allies");
        else if (whole && tba_multiAll == 1) { for (f1 in lit) ws.push(tba_name(f1)); parts.push(ws.join(", ")); }
        else { for (f2 in lit) ws.push(tba_multiUnit(tba_name(f2), f2, f2.partyPosition)); parts.push(ws.join("; ")); sep = "; "; }
        if (ws.length > 1) sep = "; ";
      }
    }
    var sk = Reflect.field(b, "selectedSkill"); var sn = sk == null ? null : sk.get_name();
    if (parts.length > 0) { rec.push("state"); rec.push((sn == null || Std.string(sn) == "null" ? "" : tba_mechSay(tba_mechOfSkill(sk), Std.string(sn)) + " ") + "on " + parts.join(sep)); rec.push(""); }
  }
  0;
};
// ---- EDGE REPEAT (owner ruling, 2026-12-03): "In instances where selections don't wrap, we should universally speak
// the same item again so the player never gets a dead press." One rule for every selection the readers follow (menus,
// sliders, the screens' own selections, the map's cursor, the battle log's place), whether or not the game wraps it.
// It is tied to the game's own input event, never to a wait (owner rule, 2026-12-03: speech tied to events, not
// delays): in the look at the end of the frame in which the game read a fresh press of a direction or a page key
// (tba_navRead), if the selection is where it was and nothing else was said for that frame, the selection's line is
// said again as it is said arriving from a neighbour: the label, value, states, panel and place, never the titles,
// help or context said on entering a screen or menu. Where the game wraps, a press always moves, so nothing changes
// there; a direction the game does not read on that screen is not a move, and says nothing, as before.
// The game's reading, two ways (InputHandler.hx): its repeating questions (upWithRepeatDelay and the rest, which the
// menus, sliders and most screens ask) keep this frame's answers in InputHandler._lastState, stamped with the frame's
// ticks (_updateDelays, lines 669 and 670), and a fresh press sets that direction's _keyRepeatDelay to
// INITIAL_REPEAT_DELAY, a repeat while held to SECONDARY_REPEAT_DELAY (lines 62 and 63); its just-pressed questions (the
// map's cursor, the battle status screen, the main menu's boxes) are noted by the library at the question and handed
// over as tba_navJp (hooks.cpp, hold_query). Neither ever counts a question the walk's or the branch mode's hold
// answered.
// Held keys: only a fresh press is read, never the game's own repeat ticks, so holding an arrow against an end says
// the line once, at the press, and lets it finish (a held key's own repeats do not stop speech, keys.cpp); the game's
// repeated moves along the way speak as always.
// Not while the game is not taking the keys: a text field, its scripted input (InputHandler.inputLocked), a dialogue
// page holding the input, the map tutorial's movement lock, or a menu's own lock (a speech bubble in battle) or its
// start-up delay.
tba_navJp = 0; tba_navAgain = false;
tba_navUp = 0; tba_slSteps = 0;      // (2026-12-07, batch 3 item 45) the directions let go this frame (from the pump), and a slider's steps since the last release
tba_slHook = 0;      // (the batch 3 review's finding 7) the slider's own steps this frame, its change callback's calls (from the pump)
tba_navActs = ["up", "down", "left", "right", "pageLeft", "pageRight"];
// THE DOUBLED BUTTON (polish review 2026-12-10, item 20; keys.cpp): the game can answer one direction press as fresh
// twice, a frame apart (mission setup: the hero cards read Up or Down and hand the focus to a button, whose own
// question on the next frame has no delay entry for the held key yet). tba_navPress is the count of fresh direction
// presses the game has had (from the pump; -1 before the first); tba_navPressAt is that count when a selection's line
// was last said (sync.hx). A direction read counts as a press only when the count has moved since; the page keys are
// not counted and read as before.
tba_navPress = -1; tba_navPressAt = -2;
tba_navRead = function() {
  var fresh = tba_navPress != tba_navPressAt;
  var r = tba_navJp != 0 && fresh;
  var ls = Reflect.field(InputHandler, "_lastState"); var kd = Reflect.field(InputHandler, "_keyRepeatDelay");
  if (!r && ls != null && kd != null && Reflect.field(InputHandler, "_lastUpdateTicks") == FlxG.game.ticks) {
    var sec = Reflect.field(InputHandler, "SECONDARY_REPEAT_DELAY"); if (sec == null) sec = 0.05;
    for (a in tba_navActs) if (!r && (fresh || a == "pageLeft" || a == "pageRight") && ls.get(a) == true) { var dl = kd.get(a); if (dl != null && dl > sec + 0.001) r = true; }
  }
  r;
};
tba_navOk = function(st) {
  var ok = !tba_teOn && InputHandler.inputLocked != true;
  if (ok && Reflect.field(Type.getClass(st), "MOVEMENT_LOCKED") == true) ok = false;
  var dsb = tba_dsBox(st);      // (item 23) the distortion box is the one dialogue box whose selection says itself again
  if (ok) for (c in Chrome.currentChromes) if (ok && c != null && c != dsb && Std.is(c, tba_Dialog) && c.exists && c.alive && c.visible && c.hasInputFocus == true) ok = false;
  ok;
};
// THE DISTORTION BOX (polish review 2026-12-10, item 23; owner: "Yeah."). The box a map event opens for a distortion
// (DistortionDialogState.displayNextDialog L222 to L231: the distortion's own group, then the Dialog "We have experienced
// space-time distortion!") is said by the dialogue reader and the screen's page (panels.hx); its Dialog then holds the
// input and reads only select, though Chrome.update asks Up and Down every frame (it moves only with two or more rows).
// So Up and Down were dead presses (2026-12-08 202251 seq 3323 to 3337, eight presses, nothing said). Now the box is a
// selection like any other for the edge repeat: taken as said when it first shows (and when its words change), and said
// again, the dialogue's words and then the page's, at an Up or Down the game reads there. Left and Right stay silent: the
// game never asks them in a one-column box.
tba_dsBox = function(st) {
  var d = st == null || tba_cn(st) != "DistortionDialogState" ? null : Reflect.field(st, "distortionDialog");
  d != null && d.exists == true && d.alive == true && d.visible != false && d.hasInputFocus == true ? d : null;
};
// a focused menu that is not taking the keys this moment: its own lock, or the delay after it is made (Chrome.update)
tba_navHeld = function(c) { c != null && (Reflect.field(c, "inputLocked") == true || (Reflect.field(c, "inputDelay") != null && c.inputDelay > 0)); };
// (2026-12-06) which of up and down the game read as a fresh press this frame through its repeating questions, "" for
// neither: tba_navRead's test, one direction at a time (the Bestiary's entry text, ui.hx ENTRY TEXT)
tba_navDir = function() {
  var r = ""; var ls = Reflect.field(InputHandler, "_lastState"); var kd = Reflect.field(InputHandler, "_keyRepeatDelay");
  if (ls != null && kd != null && Reflect.field(InputHandler, "_lastUpdateTicks") == FlxG.game.ticks) {
    var sec = Reflect.field(InputHandler, "SECONDARY_REPEAT_DELAY"); if (sec == null) sec = 0.05;
    for (a in ["up", "down"]) if (r == "" && ls.get(a) == true) { var dl = kd.get(a); if (dl != null && dl > sec + 0.001) r = a; }
  }
  r;
};

tba_syncFocus = function(out, st) {
  var rec = ["I", "focus"]; var found = true;
  // Q7-UI: a cancel that brings the selection back to where it was (cancelling Build) is said again: the first look
  // after the cancel compares with nothing (the library sets tba_cancelSeen to 3 on Escape or the pad's B)
  // (2026-12-04, the audit) When the first look after the cancel finds the very selection the cancel is leaving still in
  // place (the game takes the key on its next frame), it says nothing yet; the next look compares with nothing instead.
  // So Escape no longer says the option being left ("Level Up" on leaving the skill details box) before where it lands,
  // and an Escape that changes nothing is still said again on that next look (no dead press).
  var cancelFirst = tba_cancelSeen == 3; var keyBefore = tba_itemKey;
  if (cancelFirst || (tba_cancelSeen == 2 && tba_cancelDefer)) tba_itemKey = "";
  tba_cancelDefer = false;
  var sl = tba_focusedSlider(st);
  var c = sl == null ? tba_focusedChrome(st) : null;
  // (2026-12-07, item 42) the battle status screen's Active Effects list with nothing in it (Enter on a fighter
  // with no effects): "No effects." once, on entering it, in place of the fighter's whole line, which the screen's own
  // selection said again on every Up and Down (heard: "Caveman, slot 2, front row, ..., no effects" six times). An Up or
  // Down the list reads there moves nothing, so the edge repeat says "No effects." again, never the fighter's line.
  var efx = c != null && c.optionList.length == 0 && tba_cn(st) == "BattleStatusState" && c == Reflect.field(st, "_effectChrome") ? c : null;
  // (Live run of batch 3, bug 2; item 13, R31) the Temple's relic list emptied by binding its last relic: the
  // game lists nothing and draws only its instruction, "Select a relic." (GemsListState._helpText), and the readers, with
  // a focused menu holding no option, said nothing at all: not on arriving, not on Down or Up, not after a restart. Now
  // the list says what the game shows and that it is empty, "Select a relic. No relics.", the same line on arriving and
  // on every press (the edge repeat: the game reads Up and Down on an empty menu too, Chrome.update L993), as the empty
  // effects list above says "No effects.".
  var erl = c != null && efx == null && c.optionList.length == 0 && tba_uiFormFirst(st) ? c : null;
  if (c != null && c.optionList.length == 0) c = null;      // a focused menu with nothing in it: the screen's own selection speaks instead
  // EDGE REPEAT: the game read a fresh move press this frame and nothing else was said for it; below, each kind of
  // selection says its line again only when it is the same selection, unchanged (tba_navAgain then marks the line)
  var said = false; for (o0 in out) if (o0[0] != "C") said = true;
  var again = !said && tba_navRead() && tba_navOk(st) && !tba_navHeld(efx != null ? efx : (erl != null ? erl : c));
  if (efx != null) {
    var sch = Reflect.field(st, "_selectedCharacter"); var ekey = "noeffects|" + (sch == null ? "" : Std.string(sch.name));
    var sameE = tba_focus == efx && tba_itemKey == ekey;
    if (!sameE || again) {
      tba_navAgain = sameE;
      rec.push("word"); rec.push("No effects"); rec.push("");      // (the mod's own sentence: "No effects.")
      tba_focus = efx; tba_item = null; tba_itemKey = ekey; tba_skAdopt = false;
      out.push(rec);
    }
  } else if (erl != null) {
    var rht = Reflect.field(st, "_helpText"); var rtx = rht == null ? "" : tba_trim(tba_lt(rht)); var rkey = "norelics|" + rtx;
    var sameR = tba_focus == erl && tba_itemKey == rkey;
    if (!sameR || again) {
      tba_navAgain = sameR;
      if (rtx != "") { rec.push("text"); rec.push(rtx); rec.push(tba_li(rht)); }      // what the game draws: "Select a relic."
      rec.push("word"); rec.push("No relics"); rec.push("");      // (the mod's own sentence: "No relics.")
      tba_focus = erl; tba_item = null; tba_itemKey = rkey; tba_skAdopt = false;
      out.push(rec);
    }
  } else if (sl != null) {
    var v = Std.string(Math.round(sl.bar.bar.percent)) + " percent";
    var skey = "slider|" + v;
    if (cancelFirst && tba_focus == sl && keyBefore == skey) { tba_itemKey = keyBefore; tba_cancelDefer = true; }
    var sameS = tba_focus == sl && tba_itemKey == skey;
    // A HELD SLIDER LET GO (2026-12-07, batch 3 item 45; owner, testing item 24: "Approximately fifty percent of attempts
    // yielded expected output. (sometimes the readout doesn't come when stopping)"). A held arrow moves the slider a step
    // every 0.05 s, and each step is said as an interruption, so the screen reader is cut off and restarted every few
    // frames; the last value, sent every time (heard in play, 2026-12-06), was often lost downstream. The
    // steps since the last release are counted here; when Left or Right is let go (the listener's release, tba_navUp,
    // hooks.cpp) after two or more, the value is said once more, queued behind the last, interrupting nothing. A tap (one
    // step) is said once, as before. Tied to the release, never to a wait. (Batch 3 review, finding 7) The steps are the
    // game's own: its change callback's calls this frame (tba_slHook, from the pump; hooks.cpp HOOK_STEPS), so two steps
    // that fall before one look (the game catching up after a slow frame) count two. Only where the callback was not
    // counted (its hook not placed) does a look that saw a new value count one, as before.
    if (tba_focus != sl) tba_slSteps = 0; else tba_slSteps += tba_slHook > 0 ? tba_slHook : (!sameS ? 1 : 0);
    var slLetGo = (tba_navUp & 12) != 0;
    if (!sameS || again) {
      // (arriving from a neighbour, a slider says its name and value; a change of value says the value alone)
      if (tba_focus != sl || sameS) {
        // the slider's own title is its name: spoken as the label, so it is not also a title
        if (tba_focus != sl) tba_titleParts(rec, tba_chain(sl.parent));
        rec.push("label"); rec.push(tba_lt(sl.title)); rec.push(tba_li(sl.title));
      }
      tba_navAgain = sameS;
      rec.push("value"); rec.push(v); rec.push("");
      tba_focus = sl; tba_item = sl; tba_itemKey = skey; tba_skAdopt = false;
      out.push(rec);
    }
    if (slLetGo) { if (tba_slSteps >= 2 && tba_focus == sl) { var slr = ["Q", "focus", "value", v, ""]; out.push(slr); } tba_slSteps = 0; }
  } else if (c != null && tba_menuHeld(c)) {
    // (2026-12-07, item 49 (12)) a hero's action menu once the battle is decided: not said, and not taken as said, so a
    // key, or the battle going on after all, says it then (battle.hx, THE BATTLE DECIDED)
    0;
  } else if (c != null) {
    var n = c.optionList.length;
    if (n == 0) found = false;
    if (n > 0) {
      var i = c.selectedOption; if (i < 0) i = 0; if (i >= n) i = n - 1;
      var o = c.optionList[i];
      var text = tba_lt(o);
      var ckey = text + "|" + o.enabled + "|" + i + "|" + n + "|" + (o.text == null ? "" : Std.string(o.text.color));
      for (okl in tba_gather(o, [], 1)) ckey += "|" + tba_lt(okl);
      ckey += tba_detailParts([], st);
      var umk = tba_uiMark(st, c, o); ckey += "|" + umk;      // Q7-UI: a filter's on or off mark (a recolour only)
      var mnames = tba_multiNames(c, o, i); if (mnames.length > 0) ckey += "|multi|" + mnames.join(",");
      if (cancelFirst && tba_focus == c && tba_item == o && keyBefore == ckey) { tba_itemKey = keyBefore; tba_cancelDefer = true; }
      // (2026-12-04, owner ruling 2) a skill level just bought: the Level Up option the selection returns to is taken as
      // said, so "Reached level 2." (panels.hx tba_skBought) is the only line
      if (tba_skAdopt && tba_skLvMenu(st, c)) {
        tba_skAdopt = false; tba_focus = c; tba_item = o; tba_itemKey = ckey;
        var adl = []; for (ae in tba_chain(c)) { var atl = tba_asLabel(ae); if (atl != null) adl.push(atl); } tba_spokenChain = adl;
        tba_helpParts([], st, false, 0);
      }
      var sameM = tba_focus == c && tba_item == o && tba_itemKey == ckey;
      if (mnames.length > 0 && (!sameM || again)) {
        // a selection covering several figures: the units alone (owner, 2026-12-02), nothing else on the line; each
        // unit's name, hit chance and column, the units apart by semicolons (2026-12-06, item 18)
        rec.push("label"); rec.push(mnames.join("; ")); rec.push("");
        tba_navAgain = sameM;
        tba_focus = c; tba_item = o; tba_itemKey = ckey;
        out.push(rec);
      } else if (!sameM || again) {
        tba_navAgain = sameM;
        var entering = tba_focus != c;
        tba_contextParts(rec, st);
        if (entering) tba_breakTotal(rec, c);
        if (entering) tba_helpParts(rec, st, true, c.y);
        tba_sectionParts(rec, st, c);      // SECTION NAMES (2026-12-06, ui.hx): the section's name as the selection crosses into it
        if (entering) { var ch = tba_secDrop(st, tba_chain(c)); var stt = tba_stateTitles.get(tba_cn(st)); if (stt != null) ch = stt(st).concat(ch); tba_titleParts(rec, ch); tba_subTitle(rec, c); }
        var cur = tba_curWords(o);
        var pw = tba_uiOptionWord(st, c, o);      // Q7-UI: a picture-only option's word (the main menu's Discord button)
        rec.push("label"); rec.push(pw != "" ? pw : (tba_trim(text) == "" ? "empty" : tba_curText(cur, o, tba_fullName(st, c, o, text)))); rec.push(tba_li(o));   // a blank option is an empty slot; (item 49 (15)) a skill's full name where the list drew the short one
        // (2026-12-06, ui.hx) a hero listed once per form: the form. (2026-12-07, batch 3 item 44) On the Temple's bind
        // list it comes right after the name, before every other word ("Claire, Armor, Genius, 2 skill points"); on any
        // other list in its old place, after the lines inside the option (ui.hx tba_uiFormFirst)
        var fmw = tba_uiFormWord(c, o); var fmFirst = fmw != "" && tba_uiFormFirst(st);
        if (fmFirst) { rec.push("state"); rec.push(fmw); rec.push(""); }
        tba_skAdopt = false;
        tba_confirmCover(rec, c);      // S36: whom a Confirm step's skill covers
        var bpl = Reg.getBattleState();
        // target_detail (owner, 2026-12-02) on a single battle target: 0 the name, its column and hit chance, 1 adds
        // health and states, 2 everything (effects, the lines inside the row, help, position); other menus are always 2
        var tgt = bpl != null && (c == bpl.enemyChrome || c == bpl.allyChrome);
        var td = tgt ? tba_targetDetail : 2;
        // a target's column (owner, 2026-12-06, batch item 18: "single target would just get column readout on focus
        // change"): "front" or "back" after the name on every target line, at every target_detail, each time the focus
        // lands. Option i is place i (the game's target options are the six places in order), so an empty place has a
        // column too. With place_words on, its place word instead ("front top", owner ruling 3), which holds the
        // column, so the column is never said twice. (2026-12-07) The battle status screen says a place by the same
        // rule (review.hx tba_spotWord) and ends with the same "N of 6" as the "pos" part below.
        if (tgt && i < 6) { rec.push("state"); rec.push(tba_spotWord(i)); rec.push(""); }
        if (!o.enabled) { rec.push("state"); rec.push((tba_cn(st) == "PartySelectState" || tba_cn(st) == "ReserveSelectState") && Std.is(c, tba_CharGroup) ? "already chosen" : "unavailable"); rec.push(""); }   // on the party and reserve screens a dimmed hero is one already placed
        if (!o.enabled && tba_heldStance(c, text)) { rec.push("state"); rec.push("active"); rec.push(""); }
        if (umk != "") { rec.push("state"); rec.push(umk); rec.push(""); }
        if (td >= 1) for (rp in tba_rowPics(o)) { rec.push("state"); rec.push(rp); rec.push(""); }      // S34: the row's own marks
        var sow = tba_subOwner(c, text); if (sow != "") { rec.push("state"); rec.push(sow); rec.push(""); }      // S40: whose skill a sub-menu row is
        // (2026-12-04) the skill details box's Level Up and Confirm (panels.hx); (2026-12-05) after the option's states,
        // so a sub-skill's box says "Level Up, unavailable" before its level lines
        for (skx in tba_skFocusPart(st, c, entering)) rec.push(skx);
        // a battle target: where the game shows no HP number, its name's colour is the health band
        var bs = Reg.getBattleState();
        if (td == 0 && tgt) { var h0 = tba_hitShort(tba_atSlot(c == bpl.enemyChrome ? bpl.team2 : bpl.team1, i)); if (h0 != "") { rec.push("state"); rec.push(tba_trim(h0)); rec.push(""); } }
        if (td >= 1 && bs != null && (c == bs.enemyChrome || c == bs.allyChrome) && tba_hpOnHighlight && o.text != null) {
          var shown = false; for (hk in tba_kids(o)) if (Std.is(hk, tba_Label) && hk.visible && hk.exists) shown = true;
          var team = c == bs.enemyChrome ? bs.team2 : bs.team1;
          var tf = tba_atSlot(team, i);
          // (2026-12-06, R10, batch item 30) setting ally_target_hp: an ally target's HP as numbers, "HP 543/668", in
          // place of its health colour; the numbers its own panel settles on (as the quick check and the turn line say
          // them). Not where the game itself draws the HP beside the figure ("HP: 386/386", below), nor on an empty place.
          var hpBeside = false; for (hb in tba_hitWords(tf)) if (hb.substr(0, 3) == "HP:") hpBeside = true;
          if (tba_allyTargetHp && c == bs.allyChrome && tf != null && !shown && !hpBeside) { rec.push("value"); rec.push("HP " + Std.string(Math.round(tf.hp)) + "/" + Std.string(Math.round(tf.maxHP()))); rec.push(""); }
          else if (!shown && tba_trim(text) != "") { var bw = tba_band(o.text.color); if (bw != "") { rec.push("state"); rec.push(bw); rec.push(""); } }
          // the others the skill's shape would also catch: the options the game highlights with this one
          // the lines the game draws beside the aimed-at figure: "Hit: 99%", "Resist x2", "HP: 386/386"
          // the states the figure shows: downed (with its drawn bleed-out count), asleep, stunned
          // (R-0.9: S28's word on a target row asks with the skill the hero chose, and never marks a row the game enables)
          if (tf != null) { tba_untFor = tf; tba_untSkill = Reflect.field(bs, "selectedSkill"); tba_untRowOn = o.enabled == true; tba_stateParts(rec, tf); tba_untFor = null; tba_untSkill = null; tba_untRowOn = false; }
          // (live rerun of batch 3: at target_detail 2, where the effects follow, a drawn resist count is left to them)
          var ten = tf != null && td >= 2 ? tba_fxRowNames(tf) : [];
          for (hw in tba_hitWordsBeside(tf, ten)) { rec.push("state"); rec.push(hw); rec.push(""); }
          // (a skill that covers several figures never reaches here: tba_multiNames speaks it as names alone, above)
          // the effects, said as effect names with their stacks ("effects: Honor x6, Protect x2"), never as bare numbers
          // (2026-12-07, item 49 (1): read from the fighter's records as the battle status screen lists them, review.hx
          // tba_fxRows, no longer from the pictures the row happens to hold, so a target, its quick check and Tab agree)
          if (tf != null && td >= 2) { if (ten.length > 0) { rec.push("state"); rec.push("effects: " + ten.join(", ")); rec.push(""); } }
        }
        // lines the game draws inside the option itself (a hero's description under the name); the numbers on a
        // battle row's effect pictures are said above as stacks
        var inBattleList = bs != null && (c == bs.enemyChrome || c == bs.allyChrome);
        // (2026-12-08, item 51) a cost drawn as its number with "MP" beside it, a battle skill row's "104" and "MP", is said
        // as one, "104 MP", as the Skills screen says a skill's cost ("18 MP", panels.hx); it had been "Melt Armor, 104, MP."
        var inner = [];
        var ocf = inBattleList ? null : tba_optClassFull(o);      // (2026-12-10, item 53) a hero list's class in full (tba_optClassFull)
        if (td >= 2) for (ol in (inBattleList ? tba_gatherNoFx(o, [], 1) : tba_gather(o, [], 1))) if (ol != o) { var ip = [tba_ownedText(c, o, tba_curText(cur, ol, tba_ltx(ol))), tba_li(ol)]; if (ocf != null && tba_trim(Std.string(ip[0])) == ocf[0]) ip[0] = ocf[1]; inner.push(ip); }
        var ii = 0;
        while (ii < inner.length) {
          var it0 = tba_trim(Std.string(inner[ii][0])); var nx0 = ii + 1 < inner.length ? tba_trim(Std.string(inner[ii + 1][0])) : "";
          if ((nx0 == "MP" || nx0 == "HP") && it0 != "" && tba_pvBareNum(it0)) { rec.push("help"); rec.push(it0 + " " + nx0); rec.push(inner[ii][1]); ii += 2; }
          else { rec.push("help"); rec.push(inner[ii][0]); rec.push(inner[ii][1]); ii++; }
        }
        if (fmw != "" && !fmFirst) { rec.push("state"); rec.push(fmw); rec.push(""); }      // (2026-12-06, ui.hx) a hero listed once per form: the form (above, on the bind list)
        if (td >= 2 && entering && tba_infoList(st, c)) tba_helpSeen = [];      // (item 55: A BATTLE LIST'S DESCRIPTION ON ARRIVING, above tba_helpBoxes)
        if (td >= 2) { tba_gainHelp(rec, c); tba_detailParts(rec, st); tba_helpParts(rec, st, false, 0); tba_battleLevels(rec, st, c); tba_gsPart(rec, st, o); }      // (tba_gsPart, 2026-12-06, ui.hx: a skill the item grants, in brackets after its text)
        if (n > 1 && td >= 2) { rec.push("pos"); rec.push((i + 1) + "," + n); rec.push(""); }
        tba_focus = c; tba_item = o; tba_itemKey = ckey;
        out.push(rec);
      }
    }
  } else if (c == null && tba_dsBox(st) != null) {
    // THE DISTORTION BOX (item 23, above tba_dsBox): its words and the page's, as one line, only at an edge repeat
    var dsb = tba_dsBox(st); var dt = tba_lt(dsb.dialogText);
    var pg = tba_pages.get("DistortionDialogState"); var pp = pg == null ? null : pg(st); var precs = pp == null ? [] : pp[1];
    var dkey = "distortion|" + dt; for (pr in precs) dkey += "|" + pr.join("|");
    var sameD = tba_focus == dsb && tba_itemKey == dkey;
    if (!sameD) { tba_focus = dsb; tba_item = dsb; tba_itemKey = dkey; tba_skAdopt = false; }
    else if (again) {
      tba_navAgain = true;
      if (tba_trim(dt) != "") { rec.push("text"); rec.push(dt); rec.push(tba_li(dsb.dialogText)); }
      for (pr2 in precs) { var k = 2; while (k + 2 < pr2.length) { rec.push(pr2[k]); rec.push(pr2[k + 1]); rec.push(pr2[k + 2]); k += 3; } }
      out.push(rec);
    }
  } else {
    var rd = tba_screens.get(tba_cn(st));
    var d = tba_widget(st);
    if (d == null) d = rd == null ? tba_pointed(st) : rd(st);
    if (d == null || d[0] == null) found = false;
    if (d != null && d[0] != null) {
      var body = [];
      var bkey = "";
      if (d.length > 6 && d[6] != null) { body = d[6]; bkey = d.length > 8 && d[8] != null ? d[8] : body.join("|"); }   // a reader that names its own parts
      else bkey = tba_boxParts(body, d[0]) + d[2] + "|" + d[3];
      if (body.length == 0) found = false;      // a box with nothing to say (an empty slot's frame): not a selection to announce
      if (cancelFirst && tba_focus == st && tba_item == d[0] && keyBefore == bkey) { tba_itemKey = keyBefore; tba_cancelDefer = true; }
      var sameP = tba_focus == st && tba_item == d[0] && tba_itemKey == bkey;
      if (body.length > 0 && (!sameP || again)) {
        tba_navAgain = sameP;
        tba_contextParts(rec, st);
        if (tba_focus != st) tba_helpParts(rec, st, true, Reflect.field(d[0], "y") == null ? 0 : d[0].y);
        // lines a reader wants said once before the selection, when their key is new (the map's size and counters)
        // ARRIVAL LINES (2026-12-07, batch 3): [key, parts] share one key, tba_preKey (the map's); [key, parts, slot]
        // keeps its key in a slot of its own, so it never puts the map's out of date (the Skills screen's skill points,
        // ui.hx tba_spArrival, which had made the map's whole arrival line come again on the way back)
        if (d.length > 7 && d[7] != null) {
          var pslot = d[7].length > 2 && d[7][2] != null ? Std.string(d[7][2]) : "";
          var pprev = pslot == "" ? tba_preKey : tba_preKeys.get(pslot);
          if (d[7][0] != pprev) { if (pslot == "") tba_preKey = d[7][0]; else tba_preKeys.set(pslot, d[7][0]); for (x in d[7][1]) rec.push(x); }
        }
        tba_sectionParts(rec, st, null);      // SECTION NAMES (2026-12-06, ui.hx)
        tba_titleParts(rec, d[1]);
        if (d.length > 5 && d[5] != null) { rec.push("label"); rec.push(d[5]); rec.push(""); }
        for (x in body) rec.push(x);
        if (tba_cn(st) != "BattleStatusState") tba_detailParts(rec, st);     // (the battle status screen's effect box belongs to its effects list)
        if (d[4] != null) { rec.push("label"); rec.push(tba_lt(d[4])); rec.push(tba_li(d[4])); }
        if (d[3] > 1 && d[2] >= 0) { rec.push("pos"); rec.push((d[2] + 1) + "," + d[3]); rec.push(""); }
        tba_helpParts(rec, st, false, 0);
        tba_focus = st; tba_item = d[0]; tba_itemKey = bkey; tba_skAdopt = false;
        out.push(rec);
      }
    }
  }
  found;
};

// ---- text entry (naming a favourite party): the keys belong to the game there, so the pump is told to
// suspend the mod's character keys. The prompt is said on arriving, and the field's text whenever it changes.
// NOT YET TESTED LIVE: written from the screen's field names.
tba_teOn = false; tba_teText = null;
tba_syncTextEntry = function(out, st) {
  var on = tba_cn(st) == "timegame.ui.TextEntryState";
  if (on != tba_teOn) { tba_teOn = on; tba_teText = null; out.push(["C", "textentry", on ? "1" : "0"]); }
  if (on) {
    var f = st.textEntryField; var t = f == null || f.text == null ? "" : Std.string(f.text);
    if (t != tba_teText) {
      var rec = ["I", "textentry"];
      if (tba_teText == null) {
        var tt = st.titleText;
        var ts = tt == null ? "" : (Std.is(tt, tba_Label) ? tba_lt(tt) : Std.string(tt));
        if (tba_trim(ts) != "") { rec.push("title"); rec.push(ts); rec.push(""); }
        rec.push("state"); rec.push("text field"); rec.push("");
      }
      rec.push("label"); rec.push(t == "" ? "blank" : t); rec.push("");
      tba_teText = t;
      out.push(rec);
    }
  }
  0;
};

"tba ok"
