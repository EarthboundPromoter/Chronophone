// readers/ui.hx - THE SELECTABLE INVENTORY'S FLAGS (Q7-UI, drafts batch 1, branch ui-drafts-1, 2026-12-01): the
// item-use hero choice, an empty hero card, battle speed, the turn order's Condense and Expand, filters on and off,
// relic loadouts, quest circles, a reinforcement card's pictures, the Discord button, the boss badge's line, and the
// town progress tooltip. Each one is a selection or a mark the game draws that the readers did not put into words
// (SELECTABLE_INVENTORY.md, "Flagged"). The calls into this file from the other readers are one line each, marked
// "Q7-UI" there: core.hx (tba_pointedIn, tba_uiMark, tba_uiOptionWord, tba_uiBadgeLine, tba_uiHeroQuests, the cancel
// line), sync.hx (tba_uiBattle) and panels.hx (tba_uiHoverBoxes).
//
// One of the mod's reader files. The library runs every file through the game's own script interpreter in the order
// of manifest.txt. The functions are globals, so any file may call any other's. The HOUSE RULES at the top of
// core.hx bind every file. Each file ends with "tba ok", so the library can tell that it ran to its end.

// ---- pictures inside a box: the image name of every visible picture under it (a UISprite's sprite, or a sprite's
// own animation frame), each object once
// (Flixel's frameName reads the sprite's frame without a check: only asked of a sprite that has a frame)
tba_uiFrame = function(x) {
  var r = ""; var sp = Reflect.field(x, "sprite");
  if (sp != null && Reflect.field(sp, "frame") != null && Reflect.field(sp, "animation") != null && sp.animation.frameName != null) r = Std.string(sp.animation.frameName);
  else if (Reflect.field(x, "frame") != null) { var an = Reflect.field(x, "animation"); var fn = an == null ? null : Reflect.getProperty(an, "frameName"); if (fn != null && Std.string(fn) != "null") r = Std.string(fn); }
  r;
};
tba_uiPics = null;
tba_uiPics = function(o, d, acc, seen) {
  if (o != null && d < 6 && seen.indexOf(o) < 0 && Reflect.field(o, "visible") != false && Reflect.field(o, "exists") != false) {
    seen.push(o);
    if (!Std.is(o, tba_Label)) { var fr = tba_uiFrame(o); if (fr != "") acc.push(fr); }
    // (Q7-7 live: a UISprite gives its inner sprite's frame and also holds that sprite as a child, so each picture
    // was counted twice: "0 of 6 quests complete" for three circles. The inner sprite is marked seen here.)
    var isp = Reflect.field(o, "sprite"); if (isp != null && seen.indexOf(isp) < 0) seen.push(isp);
    var ms = Reflect.field(o, "members"); if (ms != null) for (m in ms) tba_uiPics(m, d + 1, acc, seen);
    for (k in tba_kids(o)) tba_uiPics(k, d + 1, acc, seen);
  }
  acc;
};
// the quest circles the game draws for a hero (CharacterList.new L461 to L465, NewCharacterChrome.new L329 to L334,
// read): an empty circle for each quest not done, a filled one for each done, all of them gold once every quest is
// done. Said as a count: "1 of 3 quests complete", "all 3 quests complete".
tba_uiQuestWords = function(frames) {
  var done = 0; var all = 0; var gold = false;
  for (f in frames) {
    if (f.indexOf("empty_circle") == 0) all++;
    else if (f.indexOf("filled_circle_gold") == 0) { all++; done++; gold = true; }
    else if (f.indexOf("filled_circle") == 0) { all++; done++; }
  }
  var r = "";
  if (all == 1) r = done == 1 ? "quest complete" : "quest not complete";
  else if (all > 1) r = (gold || done == all) ? "all " + all + " quests complete" : done + " of " + all + " quests complete";
  r;
};
// All Heroes (the Inn): the circles are children of the picture box that holds the hero's figure (CharacterList.new
// L440 and L465: a UISprite wrapping the figure, the circles added to it). Found as the box that wraps this figure;
// failing that, the box with circles nearest the figure.
tba_uiHeroQuests = function(t, s) {
  var w = s == null ? "" : tba_uiQuestWords(tba_uiPics(s, 0, [], []));
  if (w == "" && s != null) {
    var box = null; var bd = 100000.0;
    for (k in tba_kids(t)) if (k != null && box == null && Reflect.field(k, "sprite") == s) box = k;
    if (box == null) for (k2 in tba_kids(t)) if (k2 != null && Reflect.field(k2, "x") != null && k2 != s) {
      var kw = tba_uiQuestWords(tba_uiPics(k2, 0, [], []));
      var dd = Math.abs(k2.x - s.x) + Math.abs(k2.y - s.y);
      if (kw != "" && dd < bd && dd < 160) { bd = dd; box = k2; }
    }
    if (box != null) w = tba_uiQuestWords(tba_uiPics(box, 0, [], []));
  }
  w;
};

// ---- a pointed box with nothing to say: the empty frame the game draws for an empty place (PartyMenuState
// .generateCharacterChromes L194 to L197, read: a PartyMenuGroup with no hero in each empty position). Said "empty",
// as a blank menu option is.
// (only a hero card with no hero: a box of pictures elsewhere stays as it was; a reserve face is read below)
tba_uiNoHero = function(o) {
  var p = o; var k = 0; var r = false;
  while (p != null && k < 4) { if (tba_cn(p) == "timegame.ui.PartyMenuGroup" && Reflect.field(p, "character") == null) r = true; p = Reflect.field(p, "parent"); k++; }
  r;
};
tba_uiEmpty = function(d) {
  var r = d;
  if (d != null && d[0] != null && d.length < 7 && tba_gatherBox(d[0], [], 0).length == 0 && tba_uiNoHero(d[0])) r = [d[0], d[1], d[2], d[3], null, null, ["label", "empty", ""], null, "empty|" + d[2] + "|" + d[3]];
  r;
};
// ---- the party menu's reserve row (PartyMenuState.generateReserveChromes L202 to L218, _updatePointerPosition L645
// to L656, _handleRearrange L446 to L564, read; live 2026-12-03, player report "it reads wrong character names and
// blank instead of the true reserve"). Each reserve hero is a FaceIcon: a face picture with a stamina bar and a skill
// point mark, no words, and not a box (Chrome), so tba_pointedIn could not find it. It found the box around the
// pointer's point instead: on every face the point is at y 650, inside the bottom-left hero card (y 462 to 656), so
// the row said that card's hero ("Elgeon, Ice Mage, ..., 3 of 6", or "empty, 6 of 6" with that place empty) once,
// then nothing as the selection moved along it, in the hero step and in Formation alike. While the game's
// _selectedReserveIndex is set, the face under the pointer is said by its hero: name and class (what the face shows),
// "skill points to spend" when the face draws the mark (as All Heroes does), the word "reserve" (the row has no
// title of its own; the word is the mod's, kept by the owner on 2026-12-03), and the face's place in the row.
// (2026-12-06: the face's mark is a picture with no count drawn in it, FaceIcon.new L83 to L91, "skill_point_tiny.png",
// unlike the badge on a hero card or in All Heroes, so it keeps its words and no number is said.)
tba_uiReserveFace = function(st) {
  var r = null; var ri = Reflect.field(st, "_selectedReserveIndex"); var rc = Reflect.field(st, "reserveChromes");
  var f = (ri == null || rc == null) ? null : rc.get(ri);
  var ch = f == null ? null : Reflect.field(f, "character");
  if (ch != null) {
    var cdef = ch.characterDefinition();
    var parts = ["label", Std.string(ch.name), "", "label", (cdef != null && Reflect.field(cdef, "className") != null) ? Std.string(cdef.className) : ch.getClassName(), ""];
    var spi = Reflect.field(f, "skillPointIcon");
    if (spi != null && spi.visible == true && spi.exists == true) { parts.push("state"); parts.push("skill points to spend"); parts.push(""); }
    parts.push("state"); parts.push("reserve"); parts.push("");
    var n = 0; for (k in rc.keys()) n++;
    r = [f, [], ri, n, null, null, parts];
  }
  r;
};
// A hero card's number is its place, from the screen's index (the party menu's _selectedCharacterIndex, the party and
// reserve screens' _pointerIndex), not the order the general reader met the boxes in: that order put an empty third
// place last ("empty, 6 of 6"), numbered the card after it one short ("Jack, ..., 5 of 6" on the sixth), and on the
// reserve screen made the first place "6 of 6" (live 2026-12-03).
tba_uiCardPlace = function(d, idx, cards) {
  var r = d; var n = 0;
  if (cards != null) for (k in cards.keys()) n++;
  if (d != null && d[0] != null && idx != null && n > 0 && d.length < 7) r = [d[0], d[1], idx, n, d[4]];
  r;
};
// FRONT AND BACK (owner, 2026-12-06, promised to a player): the formation's two columns are the front (places 1 to 3,
// drawn on the left of the party menu) and the back (places 4 to 6, on the right): PartyMenuGroup.setDefaultPosition
// L338 to L353 puts a place below 3 in the left column and the rest in the right one, top to bottom, the same places
// the battle's place words call front and back. Said always, whatever place_words says (that setting is the battle's,
// owner ruling 3), in two places only: the party menu's Formation step (here) and the map's 1 to 6 (map.hx
// tba_faceWords). A hero's column from its place in the party; "" for a hero with no place there (a reserve hero).
tba_frontBack = function(ch) {
  var p = ch == null ? null : Reflect.field(ch, "partyPosition"); var mem = Reg.party == null ? null : Reflect.field(Reg.party, "members");
  var r = (p == null || p < 0 || p > 5 || mem == null || mem.indexOf(ch) < 0) ? "" : (p < 3 ? "front" : "back");
  r;
};
// the party menu's Formation step (_selectedMenuOption "formation": set when Formation is chosen, PartyMenuState
// .update L316, cleared by _resetInterface L380 to L384), both "Select the hero you want to reposition." and "Select the
// hero's new position.": a hero card says its column after the hero's name and class ("Wensho, Monk, front, HP ...,
// 1 of 6"), an empty place after "empty" ("empty, back, 5 of 6"). The column is the card's place, so an empty one has
// one too. Reserve faces stay "reserve".
// (owner, in play, 2026-12-06: "Front and back don't show up in formation.") _selectedMenuOption is the chosen option
// object, not its name: PartyMenuState.update (out\PartyMenuState.c, L316 region) compares a string field of it
// (offset 0x78) with "formation". The field's name is not recovered, so an option is taken to be "formation" when any
// of its fields holds that word (only looked at on the party menu, a handful of fields).
tba_uiOptIs = function(o, id) {
  var r = o == id;
  if (!r && o != null) for (f in ["id", "name", "key", "value", "data", "type", "action", "tag"]) if (!r && Reflect.field(o, f) == id) r = true;
  if (!r && o != null) { var fs = null; try { fs = Reflect.fields(o); } catch (e:Dynamic) { fs = null; } if (fs != null) for (f in fs) if (!r && Reflect.field(o, f) == id) r = true; }
  r;
};
tba_uiFormation = function(st, d) {
  var r = d; var i = Reflect.field(st, "_selectedCharacterIndex");
  if (d != null && d[0] != null && tba_uiOptIs(Reflect.field(st, "_selectedMenuOption"), "formation") && i != null && i >= 0 && i < 6) {
    var parts = []; var w = ["state", i < 3 ? "front" : "back", ""];
    if (d.length > 6 && d[6] != null) { for (x in d[6]) parts.push(x); }
    else tba_boxParts(parts, d[0]);
    if (parts.length > 0) {
      var at = parts.length > 6 ? 6 : parts.length;      // after the name and class, the card's first two lines
      var out = parts.slice(0, at).concat(w).concat(parts.slice(at));
      r = [d[0], d[1], d[2], d[3], d[4], d.length > 5 ? d[5] : null, out, null, out.join("|") + "|" + d[2] + "|" + d[3]];
    }
  }
  r;
};
tba_screens.set("PartyMenuState", function(st) {
  var rf = tba_uiReserveFace(st);
  rf != null ? rf : tba_uiFormation(st, tba_uiEmpty(tba_uiCardPlace(tba_pointed(st), Reflect.field(st, "_selectedCharacterIndex"), Reflect.field(st, "characterChromes"))));
});
// The party and reserve screens before a mission: the same cards, so the same number, and an empty place is said
// "empty" as on the party menu (it said nothing: an earned reserve place with no hero, and the place the pointer goes
// to when a hero is picked from the list, live 2026-12-03). A locked place keeps its "Locked".
tba_uiSetupCards = function(st) { tba_uiEmpty(tba_uiCardPlace(tba_pointed(st), Reflect.field(st, "_pointerIndex"), Reflect.field(st, "_characterChromes"))); };
tba_screens.set("PartySelectState", tba_uiSetupCards);
tba_screens.set("ReserveSelectState", tba_uiSetupCards);

// ---- the item-use hero choice (ItemsMenuState._onitemOK L224 to L257, _updatePointerPosition L288 to L297, update
// L402 to L428, read). After an item is chosen the list gives up focus, the help line becomes "Use Potion on
// whom?", and the arrows move the screen's own pointer over the party menu's hero cards, which belong to the
// screen underneath (parent_state). An item for the whole party shows a pointer on every card instead
// (_pointers): its line is "all" and the heroes pointed at.
tba_uiBoxAt = function(host, px, py) {
  var best = null; var bestArea = 0.0;
  for (c in Chrome.currentChromes) if (c.exists && c.alive && c.visible && !Std.is(c, tba_Dialog)) {
    var w = c.setWidth; var h = c.setHeight;
    if (w != null && h != null && w > 0 && h > 0 && px >= c.x - 4 && px <= c.x + w + 4 && py >= c.y - 4 && py <= c.y + h + 4 && tba_inState(host, c)) {
      var area = w * h; if (best == null || area < bestArea) { best = c; bestArea = area; }
    }
  }
  var root = best; var depth = 0;
  while (root != null && root.parent != null && depth < 4 && tba_gather(root.parent, [], 0).length <= 12) { root = root.parent; depth++; }
  root;
};
tba_uiAllPointed = function(st, host) {
  var names = []; var ps = Reflect.field(st, "_pointers"); var list = [];
  if (ps != null) for (p in ps) list.push(p);
  for (p2 in list) if (p2 != null && Std.is(p2, tba_Pointer) && p2.exists && p2.visible && p2.pointingAt != null) {
    var bx = tba_uiBoxAt(host, p2.pointingAt.x, p2.pointingAt.y); var g = bx == null ? [] : tba_gather(bx, [], 0);
    if (g.length > 0 && names.indexOf(tba_trim(tba_lt(g[0]))) < 0) names.push(tba_trim(tba_lt(g[0])));
  }
  names;
};
tba_screens.set("ItemsMenuState", function(st) {
  var host = Reflect.field(st, "parent_state"); var p1 = Reflect.field(st, "_pointer"); var r = null;
  if (host != null && p1 != null && p1.exists && p1.visible && p1.pointingAt != null) r = tba_uiEmpty(tba_pointedIn(st, host));
  else if (host != null) {
    var names = tba_uiAllPointed(st, host);
    if (names.length > 0) { var parts = ["label", "all", "", "text", names.join(", "), ""]; r = [st, [], -1, 0, null, null, parts]; }
  }
  if (r == null) r = tba_pointed(st);
  r;
});

// ---- battle speed and the turn order's Condense and Expand, said when the player changes them during a battle.
// Speed: the page keys (Minus or Page Up, Equals or Page Down, the shoulder buttons) change BattleState.animSpeed
// between 1 and 4 and set the speed box's text (BattleState.update L1979 to L1991, updateSpeedChrome L771 to L777,
// read). Said as the box shows it: "Speed x2". The toggle: F1 (help) flips condensedTurnProgress (BattleState
// .update L2061 to L2062, toggleCondensed L1608, read); the strip's caption then reads "Expand" or "Condense"
// (positionTurnOrder L2841). Said as what happened: "Turn order condensed", "Turn order expanded". The values a
// battle opens with are not news.
tba_uiB = null; tba_uiSpeed = -1.0; tba_uiCond = null;
tba_uiBattle = function(out) {
  var b = Reg.getBattleState();
  if (b == null) tba_uiB = null;
  else {
    var sp = Reflect.field(b, "animSpeed"); var cd = Reflect.field(b, "condensedTurnProgress");
    if (b != tba_uiB) { tba_uiB = b; tba_uiSpeed = sp; tba_uiCond = cd; }
    else {
      if (sp != null && sp != tba_uiSpeed) {
        tba_uiSpeed = sp; var stx = Reflect.field(b, "speedText"); var w = stx == null ? "" : tba_trim(tba_lt(stx));
        if (w == "") w = "x" + Std.int(sp);
        out.push(["I", "key", "word", "Speed " + w, ""]);
      }
      if (cd != tba_uiCond) { tba_uiCond = cd; out.push(["I", "key", "word", cd == true ? "Turn order condensed" : "Turn order expanded", ""]); }
    }
  }
  0;
};

// ---- the filter menus' on and off (GemsListState.addFilter L571 to L581, removeFilter L597 to L601, and
// GemsMenuState's, read): a filter that is on is drawn with its option highlighted (Label.highlight), off without.
// "All" and "None" are actions that set every filter, not filters themselves, and get no mark.
tba_uiMark = function(st, c, o) {
  var r = "";
  if (st != null && c != null && o != null && c == Reflect.field(st, "_filterMenu")) {
    var t = tba_trim(tba_lt(o)).toLowerCase();
    // (Q7-7 live: "Reset Filters, off, 1 of 45" was heard; it is an action, as All and None are)
    if (t != "all" && t != "none" && t != "reset filters") r = Reflect.field(o, "highlighted") == true ? "on" : "off";
  }
  r;
};

// ---- a picture-only option's word. The main menu's Discord button is a one-option menu whose option is the
// Discord picture with a one-character label (MainMenuState.create, out_s7 L1703 to L1741, read: style "blank",
// "assets/images/ui/discord.png", select calls openDiscord, which opens the game's Discord page in the browser).
tba_uiGraphicHas = null;
tba_uiGraphicHas = function(o, word, d) {
  var r = false;
  if (o != null && d < 5) {
    var g = Reflect.field(o, "graphic"); var k = g == null ? null : Reflect.field(g, "key");
    if (k != null && Std.string(k).indexOf(word) >= 0) r = true;
    var sp = Reflect.field(o, "sprite");
    if (!r && sp != null && Reflect.field(sp, "graphic") != null && sp.graphic != null && Std.string(Reflect.field(sp.graphic, "key")).indexOf(word) >= 0) r = true;
    var ms = Reflect.field(o, "members"); if (!r && ms != null) for (m in ms) if (!r && tba_uiGraphicHas(m, word, d + 1)) r = true;
    if (!r) for (kk in tba_kids(o)) if (!r && tba_uiGraphicHas(kk, word, d + 1)) r = true;
  }
  r;
};
tba_uiOptionWord = function(st, c, o) {
  var r = "";
  if (tba_cn(st) == "MainMenuState" && c != null && (c == Reflect.field(st, "discordLogo") || (c.optionList.length == 1 && tba_trim(tba_lt(o)).length <= 1 && tba_uiGraphicHas(o, "discord", 0)))) r = "Discord";
  r;
};

// ---- a hero's quests: the boss badge's line (QuestState._updatePointer L282 to L288, read): "Find and defeat this
// boss with Claire in the party to earn a Skill Point." for a boss not met, "Defeat <boss> with <hero> in the party
// to earn a Skill Point.", "<boss> has been defeated with <hero> in the party!"
tba_uiBadgeLine = function(st) {
  var h = Reflect.field(st, "_helpText"); var r = "";
  if (h != null && Reflect.field(h, "visible") != false && tba_has(h)) r = tba_trim(tba_lt(h));
  r;
};

// ---- relic loadouts (GemsMenuState.createLoadoutList L347 to L368, updateCurrentLoadout L371 to L377,
// LoadoutChrome.new, setGemList and highlight, out_s8\LoadoutChrome.c, read). A loadout box is titled "Loadout N"
// and draws its relics as pictures only, each made from the relic's class name by GemFactory.generateGem; the loadout
// the hero has equipped is highlighted (LoadoutChrome.highlight: its title label highlighted). Said: "Loadout 2,
// equipped, Sol, Ward Stone". The names come from the same factory call the box makes for its pictures, kept once
// per class name; failing that, the class name with its words spaced.
tba_GemFactory = Type.resolveClass("timegame.GemFactory");
tba_uiGemNames = new haxe.ds.StringMap();
tba_uiSplitName = function(cn) {
  var s = cn; var dot = s.lastIndexOf("."); if (dot >= 0) s = s.substr(dot + 1);
  var r = ""; var i = 0;
  while (i < s.length) { var ch = s.charAt(i); if (i > 0 && ch != ch.toLowerCase() && s.charAt(i - 1) == s.charAt(i - 1).toLowerCase()) r += " "; r += ch; i++; }
  r;
};
tba_uiGemName = function(cn) {
  var r = tba_uiGemNames.get(cn);
  if (r == null) {
    r = "";
    if (tba_GemFactory != null) { try { var gem = tba_GemFactory.generateGem(cn); if (gem != null) r = Std.string(gem.get_name()); } catch (e:Dynamic) { r = ""; } }
    if (r == "" || r == "null") r = tba_uiSplitName(cn);
    tba_uiGemNames.set(cn, r);
  }
  r;
};
tba_uiLoadoutAt = function(st) {
  var r = null; var ptr = tba_statePointer(st); var ls = Reflect.field(st, "_loadoutChromes");
  if (ptr != null && ls != null) for (lc in ls) if (r == null && lc != null && lc.exists && lc.visible && lc.setWidth != null && lc.setHeight != null) {
    var px = ptr.pointingAt.x; var py = ptr.pointingAt.y;
    if (px >= lc.x - 4 && px <= lc.x + lc.setWidth + 4 && py >= lc.y - 4 && py <= lc.y + lc.setHeight + 4) r = lc;
  }
  r;
};
tba_screens.set("GemsMenuState", function(st) {
  var lc = tba_uiLoadoutAt(st); var r = null;
  if (lc != null) {
    var parts = []; var tl = tba_titleLabel(Reflect.field(lc, "smallTitle"));
    parts.push("label"); parts.push(tba_has(tl) ? tba_trim(tba_lt(tl)) : "Loadout"); parts.push("");
    if ((tl != null && Reflect.field(tl, "highlighted") == true) || Reflect.field(lc, "highlighted") == true) { parts.push("state"); parts.push("equipped"); parts.push(""); }
    var names = []; var gl = Reflect.field(lc, "gemList");
    if (gl != null) for (g in gl) if (g != null && Std.string(g) != "" && Std.string(g) != "null") names.push(tba_uiGemName(Std.string(g)));
    parts.push("text"); parts.push(names.length == 0 ? "no relics" : names.join(", ")); parts.push("");
    var all = Reflect.field(st, "_loadoutChromes"); var idx = -1; var n = 0;
    if (all != null) for (x in all) { if (x == lc) idx = n; n++; }
    r = [lc, [], idx, n, null, null, parts];
  }
  else r = tba_pointed(st);
  r;
});

// ---- a reinforcement candidate's card (NewCharacterChrome.new, RescueEncounterState.hx L306 to L359, read): a
// star when the hero's skills are all maxed ("small_star3.png", L340 to L342) and the quest circles (L327 to L334)
// are pictures beside the card's words. Said after the card's own words, in the All Heroes list's words.
tba_screens.set("timegame.encounters.states.ReinforcementEncounterState", function(st) {
  var d = tba_pointed(st); var r = d;
  if (d != null && d[0] != null && d.length < 7) {
    var parts = []; tba_boxParts(parts, d[0]);
    var pics = tba_uiPics(d[0], 0, [], []);
    if (pics.indexOf("small_star3.png") >= 0) { parts.push("state"); parts.push("all skills maxed"); parts.push(""); }
    var qw = tba_uiQuestWords(pics); if (qw != "") { parts.push("state"); parts.push(qw); parts.push(""); }
    if (parts.length > 0) r = [d[0], d[1], d[2], d[3], null, null, parts];
  }
  r;
});

// ---- tooltips the game shows only under the mouse, as boxes for the panel review (Home and End). The town's
// progress tooltip (CityState.create L211 to L222, update L667 to L677, read): small title "Town Progress", "Rescue
// new heroes or train skills for heroes other than Claire to earn town progress toward the next reward." It is
// hidden until the mouse is over the town level bar; no key shows it. While hidden it is given to the panel review
// as a box of its own, beside the town level box; shown, it is one of the screen's boxes already.
tba_uiAllLabels = null;
tba_uiAllLabels = function(o, d, acc) {
  if (o != null && d < 6) {
    if (Std.is(o, tba_Label) && tba_trim(tba_lt(o)) != "") acc.push(o);
    for (k in tba_kids(o)) if (!Std.is(o, tba_Label) || Std.is(k, tba_Label)) tba_uiAllLabels(k, d + 1, acc);
  }
  acc;
};
tba_uiHoverBoxes = function(st) {
  var r = [];
  if (tba_cn(st) == "CityState") {
    var tip = Reflect.field(st, "_townLevelTooltip");
    // (Q7-7 live: the game hides it with exists false, visible staying true; the draft had skipped such a box)
    if (tip != null && (tip.exists == false || tip.visible == false || !tba_pvChainShown(tip))) {
      var titles = []; var t2 = tba_titleLabel(Reflect.field(tip, "smallTitle")); if (tba_has(t2)) titles.push(t2);
      var items = []; for (l in tba_uiAllLabels(tip, 0, [])) if (titles.indexOf(l) < 0) items.push(l);
      if (items.length > 0) { var e = [tip, titles, items]; r.push(e); }
    }
  }
  r;
};

"tba ok"
