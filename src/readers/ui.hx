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
// unlike the badge on a hero card or in All Heroes, so it kept its words and no number was said.)
// (2026-12-08, item 51; the coordinator's word for the owner: the small square portrait with a plus below the bottom-left
// card is this reserve face, and its mark is skill_point_tiny.png, FaceIcon.new L83 to L91, shown by the badges' own rule
// on the hero's base form, FaceIcon.updateBars L118 to L121) The mark is said as the cards say their badge, with the
// game's own count (core.hx tba_spCount, the rule the mark itself is shown by): "Iana, Ranger, 2 skill points, reserve".
tba_uiReserveFace = function(st) {
  var r = null; var ri = Reflect.field(st, "_selectedReserveIndex"); var rc = Reflect.field(st, "reserveChromes");
  var f = (ri == null || rc == null) ? null : rc.get(ri);
  var ch = f == null ? null : Reflect.field(f, "character");
  if (ch != null) {
    var cdef = ch.characterDefinition();
    var parts = ["label", Std.string(ch.name), "", "label", (cdef != null && Reflect.field(cdef, "className") != null) ? Std.string(cdef.className) : ch.getClassName(), ""];
    var spi = Reflect.field(f, "skillPointIcon");
    if (tba_spBadgeOn(spi)) { var spn = tba_spCount(ch); parts.push("state"); parts.push(spn > 0 ? spn + (spn == 1 ? " skill point" : " skill points") : "skill points to spend"); parts.push(""); }      // (batch 3 item 46: core.hx tba_spBadgeOn)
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
  if (d != null && d[0] != null && idx != null && n > 0 && d.length < 7) {
    var card = tba_cardOf(d[0]);
    if (card == null) r = [d[0], d[1], idx, n, d[4]];
    else { var cl = tba_cardLine(card); var body = cl[0]; r = [d[0], d[1], idx, n, d[4], null, body, null, body.join("|") + "|" + idx + "|" + n]; }      // (item 51: THE PARTY CARD'S LINE below)
  }
  r;
};
// ---- THE PARTY CARD'S LINE (item 51; owner, 2026-12-07: "Yes. And I agree about your cleaner read as well."; and
// 2026-12-08: "I suggest we put in skill points in the menu, since that's the last place they don't show."). A hero
// card (PartyMenuGroup: the party menu with its Formation, mission setup and the reserve screen) draws each value above
// its label ("511/511" over "HP", "MAX" over "XP"), a skill point badge with its count inside (skillPointIcon, a
// SkillPointIcon) and, on the leader's card, the LEADER tag (leaderLabel, made visible by PartyMenuGroup.updateLeader L233
// for the party's leader). The line read the labels in drawn order and left the badge and the tag out: "Darius, Marine,
// HP, 511/511, MP, 205/205, MAX, XP, Stamina 100%". Now the name and class, "leader", the badge by the game's own rule
// (core.hx tba_spBadgeOn, as All Heroes and L say it), then each value after its label: "Claire, Genius, leader, 2 skill
// points, HP 727/727, MP 557/557, XP 243/400, stamina 100%, 3 of 6". The order is the owner's proposal, to settle in
// play. On Formation the column goes before HP (tba_uiFormation). The panel review's card lines are the same words.
tba_cardOf = function(o) {
  var p = o; var d = 0; var r = null;
  while (r == null && p != null && d < 5) { if (tba_cn(p) == "timegame.ui.PartyMenuGroup" && Reflect.field(p, "character") != null) r = p; p = Reflect.field(p, "parent"); d++; }
  r;
};
// the card's words: [the name and class, the values each after its label]
tba_cardText = function(card) {
  var ll = Reflect.field(card, "leaderLabel"); var ls = [];
  for (l in tba_gather(card, [], 0)) if (l != ll && !tba_underClass(l, "timegame.ui.SkillPointIcon")) ls.push(tba_trim(tba_lt(l)));
  var names = []; var stats = []; var k = 0;
  while (k < ls.length) {
    var t = ls[k]; var nx = k + 1 < ls.length ? ls[k + 1] : "";
    if (t == "") k++;
    else if ((t == "HP" || t == "MP") && nx != "") { stats.push(t + " " + nx); k += 2; }
    else if (nx == "XP") { stats.push("XP " + t); k += 2; }      // (the XP value is drawn above its word: "MAX", "243/400")
    else if (t.toUpperCase() == "LEADER") k++;      // (said from the tag's own visibility below)
    else if (StringTools.startsWith(t.toLowerCase(), "stamina")) { stats.push("stamina" + t.substr(7)); k++; }
    else { names.push(t); k++; }
  }
  var r = [names, stats]; r;
};
// THE LEADER TAG (polish review 2026-12-10, item 24; owner: "Yes" to "can't lead"). The tag is a picture, and two
// pictures share its place: PartyMenuGroup.new L184 to L196 makes it "no_leader.png" when the card's noLeader is set
// (PartySelectState.addSelectedCharacter L474: a mission that lets anyone lead, and a class that cannot), else
// "leader.png"; updateLeader L233 to L238 shows it when the hero is the leader or noLeader is set. The readers tested
// only that it was shown, so a hero who cannot lead was said "leader" (2026-12-08 202251 seq 17802 Claire, 17814 Javed,
// arrows only between). One test for every card line (tba_cardLine, panels.hx tba_cardMarks): the picture drawn,
// "leader" only for leader.png, "can't lead" for no_leader.png ("Javed, Immortal, can't lead."); a picture whose name
// cannot be read goes by the card's noLeader. "" when the tag is not shown.
tba_leaderWord = function(card, tag) {
  var r = "";
  if (tag != null && Reflect.field(tag, "exists") == true && Reflect.field(tag, "visible") == true) {
    var fr = tba_frameOf(tag); if (fr == null || Std.string(fr) == "") fr = tba_uiFrame(tag);
    var f = fr == null ? "" : Std.string(fr).toLowerCase();
    if (f.indexOf("no_leader") >= 0) r = "can't lead";
    else if (f.indexOf("leader") >= 0) r = "leader";
    else r = Reflect.field(card, "noLeader") == true ? "can't lead" : "leader";
  }
  r;
};
tba_cardLeader = function(card) { tba_leaderWord(card, Reflect.field(card, "leaderLabel")); };
// [the parts of the card's line, where the stats begin in them (Formation's column goes there)]
tba_cardLine = function(card) {
  var tx = tba_cardText(card); var parts = [];
  for (nm in tx[0]) { parts.push("label"); parts.push(nm); parts.push(""); }
  var lw = tba_cardLeader(card);
  if (lw != "") { parts.push("state"); parts.push(lw); parts.push(""); }
  var sp = Reflect.field(card, "skillPointIcon");
  if (tba_spBadgeOn(sp)) { parts.push("state"); parts.push(tba_spWords(sp, false)); parts.push(""); }
  var at = parts.length;
  for (s in tx[1]) { parts.push("value"); parts.push(s); parts.push(""); }
  var r = [parts, at]; r;
};
// the card's line as one text (the panel review's card lines): "Claire, Genius, leader, 2 skill points, HP 727/727, ..."
tba_cardLineText = function(card) { var ps = tba_cardLine(card)[0]; var ws = []; var k = 0; while (k + 2 < ps.length) { ws.push(Std.string(ps[k + 1])); k += 3; } ws.join(", "); };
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
      // (item 51) before the first value, HP, so after the name, class, leader and skill points; failing an HP value,
      // after the card's first two lines as before
      var at = -1; var q = 0; while (q + 2 < parts.length) { if (at < 0 && parts[q] == "value" && StringTools.startsWith(Std.string(parts[q + 1]), "HP ")) at = q; q += 3; }
      if (at < 0) at = parts.length > 6 ? 6 : parts.length;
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
// ---- FORMATION'S CHOICE AND PLACING (2026-12-07, batch 3 item 40; owner, in play: "Clicking on a character should say X
// selected, and when they're moved somewhere, a string should say swapped with Y, or moved to A, if the spot was
// empty."). The party menu's rearranging (PartyMenuState._handleRearrange L441 to L608, read): the first Enter takes the
// hero (a card, or a reserve face) into the game's own field _selectedRearrangeIndex, with _selectedRearrangeSource 0 for
// a card and 1 for a reserve face, makes him translucent and changes the help line to "Select the hero's new position.";
// the second Enter puts him on the place chosen (Party.swapMembers, or the reserve's hero taken in), clears the field
// (_cancelRearrange) and gives the help line back; Escape only clears it. No event comes with either, so every look at
// the party menu compares the field with the last look's (the method of building upgrades, core.hx tba_bldBought; no
// timer). Taken: "Iana selected." Put down: where he is now, against the places as they were when he was taken: the
// hero who stood there, "Swapped with Lydia."; nobody, "Moved to back, 5 of 6." (the column and the place as Formation
// reads a card), or "Moved to the reserve." for the reserve row. Said once, in place of the card the selection is on,
// which is then taken as said, with the help line the game put back as seen, so the next move reads as any move does.
// Put back where he was (Enter on himself, or Escape): nothing of its own; the game's own lines as before.
tba_fmSt = null; tba_fmPick = null; tba_fmCards = []; 
tba_fmHeroes = function(m) {      // the heroes of an IntMap of cards or faces, by index (null for an empty place or a placeholder)
  var r = []; var n = 0;
  if (m != null) for (k in m.keys()) if (k + 1 > n) n = k + 1;
  for (k2 in 0...n) { var x = m.get(k2); var h = x == null ? null : Reflect.field(x, "character"); r.push(h == null || h.isDummy == true ? null : h); }
  r;
};
// (polish review 2026-12-10, item 28) a swap says where the two heroes now stand, each as a move says its place: "Swapped
// with Zane. Seth front, 2 of 6; Zane back, 6 of 6." (2026-12-08 225309 seq 118: "Swapped with Zane." alone, and he then
// walked the cards to learn the places). A hero now in the reserve row is "in the reserve".
tba_fmPlace = function(h, cards, faces) {
  var i = cards.indexOf(h); var r = "";
  if (i >= 0) r = (i < 3 ? "front" : "back") + ", " + (i + 1) + " of " + cards.length;
  else if (faces.indexOf(h) >= 0) r = "in the reserve";
  r;
};
tba_fmSwapped = function(pc, o, cards, faces) {
  var a = tba_fmPlace(pc, cards, faces); var b = tba_fmPlace(o, cards, faces); var t = "Swapped with " + Std.string(o.name) + ".";
  if (a != "" && b != "") t += " " + Std.string(pc.name) + " " + a + "; " + Std.string(o.name) + " " + b + ".";
  t;
};
tba_fmEvent = function(out, st) {
  var got = false;
  if (st != null && tba_cn(st) == "PartyMenuState") {
    var ri = Reflect.field(st, "_selectedRearrangeIndex"); var src = Reflect.field(st, "_selectedRearrangeSource");
    var cards = tba_fmHeroes(Reflect.field(st, "characterChromes")); var faces = tba_fmHeroes(Reflect.field(st, "reserveChromes"));
    if (st != tba_fmSt) tba_fmPick = null;
    if (ri != null && tba_fmPick == null) {
      var h = src == 1 ? (ri < faces.length ? faces[ri] : null) : (ri < cards.length ? cards[ri] : null);
      if (h != null) {
        tba_fmPick = h; tba_fmCards = cards;
        var rec = ["I", "focus", "word", Std.string(h.name) + " selected.", ""]; out.push(rec); got = true;
      }
    } else if (ri == null && tba_fmPick != null) {
      var pc = tba_fmPick; tba_fmPick = null;
      var was = tba_fmCards.indexOf(pc); var now = cards.indexOf(pc); var nowR = faces.indexOf(pc);
      var t = "";
      // onto a place (from another place or from the reserve): whoever stood on that place when he was taken
      if (now >= 0 && now != was) {
        var o = now < tba_fmCards.length ? tba_fmCards[now] : null;
        t = (o != null && o != pc) ? tba_fmSwapped(pc, o, cards, faces) : "Moved to " + (now < 3 ? "front" : "back") + ", " + (now + 1) + " of " + cards.length + ".";
      }
      // from a place into the reserve row: whoever now stands on the place he left (the reserve's order may change)
      else if (now < 0 && nowR >= 0 && was >= 0) {
        var o2 = was < cards.length ? cards[was] : null;
        t = (o2 != null && o2 != pc) ? tba_fmSwapped(pc, o2, cards, faces) : "Moved to the reserve.";
      }
      if (t != "") {
        var rec2 = ["I", "focus", "word", t, ""]; out.push(rec2); got = true;
        var rdf = tba_screens.get("PartyMenuState"); var d = rdf == null ? null : rdf(st);
        if (d != null && d[0] != null) { var bk = (d.length > 6 && d[6] != null) ? (d.length > 8 && d[8] != null ? d[8] : d[6].join("|")) : tba_boxParts([], d[0]) + d[2] + "|" + d[3]; tba_focus = st; tba_item = d[0]; tba_itemKey = bk; }
        tba_helpParts([], st, false, 0);
      }
    }
  }
  tba_fmSt = st;
  got;
};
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
// (2026-12-11, item 81's ride finding, 2026-12-08 225309 seq 6731) The pointed card is a party menu hero card, so it is
// said as item 51 rules for every screen that draws these cards (THE PARTY CARD'S LINE above): "Wensho, Monk, HP
// 753/753, MP 293/293, XP MAX, stamina 85%", then the item's count this screen draws beside it ("Stimulant Pod x1",
// ItemsMenuState._onitemOK L257: the item's short name and Party.itemCount). It had been read in drawn order, "HP,
// 753/753, ..., MAX, XP, Stamina 85%".
tba_imCard = function(st, d) {
  var r = d;
  if (d != null && d[0] != null && d.length < 7) {
    var card = tba_cardOf(d[0]);
    if (card == null) { var q = [d[0]]; var k = 0; while (card == null && k < q.length && k < 60) { var x = q[k]; if (tba_cn(x) == "timegame.ui.PartyMenuGroup" && Reflect.field(x, "character") != null) card = x; else for (y in tba_kids(x)) q.push(y); k++; } }
    if (card != null) {
      var it = Reflect.field(st, "selectedItem"); var sn = "";
      if (it != null) { try { sn = Std.string(it.get_shortName()); } catch (e:Dynamic) { sn = ""; } }
      var cnt = ""; var inCard = tba_gather(card, [], 0); var extra = [];
      for (l in tba_gather(d[0], [], 0)) {
        var t = tba_trim(tba_lt(l));
        if (sn != "" && sn != "null" && cnt == "" && StringTools.startsWith(t, sn + " x")) { cnt = t; extra.push(l); }
        else if (inCard.indexOf(l) < 0) extra.push(l);
      }
      var ps = tba_cardLine(card)[0]; var parts = []; var j = 0;
      while (j + 2 < ps.length) { if (!(cnt != "" && tba_trim(Std.string(ps[j + 1])) == cnt)) { parts.push(ps[j]); parts.push(ps[j + 1]); parts.push(ps[j + 2]); } j += 3; }
      for (l2 in extra) { parts.push("text"); parts.push(tba_lt(l2)); parts.push(tba_li(l2)); }
      r = [d[0], d[1], d[2], d[3], d[4], null, parts, null, parts.join("|") + "|" + d[2] + "|" + d[3]];
    }
  }
  r;
};
tba_screens.set("ItemsMenuState", function(st) {
  var host = Reflect.field(st, "parent_state"); var p1 = Reflect.field(st, "_pointer"); var r = null;
  if (host != null && p1 != null && p1.exists && p1.visible && p1.pointingAt != null) r = tba_imCard(st, tba_uiEmpty(tba_pointedIn(st, host)));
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

// =====================================================================================================
// BATCH 2, SCREENS (2026-12-06): section names (item 10), a hero's forms in a hero list
// (item 21), the Bestiary's and the Glossary's entry text (item 23), a skill an item grants (item 27), the skill points
// said on opening a hero's Skills screen (item 31). The calls into this block from the other readers are one line each:
// core.hx (tba_sectionParts, tba_secDrop, tba_uiFormWord, tba_gsPart, tba_gsIsBox), panels.hx (tba_gsBoxWords,
// tba_gsPanel, tba_spArrival).
// =====================================================================================================

// ---- SECTION NAMES (owner, 2026-12-06: "Where the UI offers a multi-sectioned interface (i.e. choosing active heroes
// before a mission and then choosing the reserves) the mod should say names of sections as focus passes into them. So
// hero roster on the left, and active team/mission reserves on the right."). A screen in tba_secRules has a rule saying
// which of its sections holds the selection. The section's name is said once, as a title, when the selection passes
// from one section into another, before the first item there; nothing is said on a move within a section, and the same
// crossing always says the same words. A menu the game opens over a section (a sort menu, a hero's option menu, the
// form menu) is no section of its own: the selection is still in the section under it, so nothing is said going into
// that menu or coming back from it. Arriving at the screen, or coming back to it from a screen opened over it (a
// tutorial page, a hero's Skills), says the section the selection lands in. Where the screen draws a heading for the
// section, its words are said, read from the heading label as drawn, and that label is left out of the titles said on
// entering a menu on that screen, so it is never said twice; where the screen draws none, the mod's words.
// A rule gives [the section's id, its words] for the selection (c the focused menu, null for the screen's own
// selection), or null for a menu opened over a section.
tba_secRules = new haxe.ds.StringMap();
tba_secHeadRules = new haxe.ds.StringMap();      // screen -> the heading labels its rule says itself
tba_secSt = null; tba_secAt = null;
tba_sectionParts = function(rec, st, c) {
  var f = st == null ? null : tba_secRules.get(tba_cn(st));
  if (f == null || st != tba_secSt || tba_focus == null) tba_secAt = null;      // (tba_focus is null on a screen's first look: sync.hx)
  tba_secSt = f == null ? null : st;
  if (f != null) {
    var s = f(st, c);
    if (s != null && s[0] != tba_secAt) { tba_secAt = s[0]; if (s[1] != "") { rec.push("title"); rec.push(s[1]); rec.push(""); } }
  }
  0;
};
tba_secDrop = function(st, chain) {
  var f = st == null ? null : tba_secHeadRules.get(tba_cn(st)); var r = chain;
  if (f != null) { var heads = f(st); if (heads.length > 0) { r = []; for (e in chain) if (heads.indexOf(e) < 0) r.push(e); } }
  r;
};
// Mission setup, PartySelectState and ReserveSelectState (create, out_s7\PartySelectState.c L143 to L145 and
// out\ReserveSelectState.c): the heroes to choose from are the screen's menu fullSelectList, a CharacterSelectGroup on the
// left with the small title "Available Heroes" drawn over it (said as before: the game's heading); the six places on the
// right are the screen's own pointer over the hero cards (positionPointer, _pointerIndex), with no heading drawn, so the
// owner's words: "Active team" on the party screen, "Mission reserves" on the reserve screen. The buttons under the places
// (startButton Continue, cancelButton Cancel, and on the party screen faveButton Favorites) are a section with no name:
// crossing into them says the button as before, and crossing back out of them names the section again. The menus opened
// over a section (_optionChrome: Move, Remove, Make Leader, Skills...; _formChrome; the list's sort menu, inside the list)
// are none. Before: "Leon, Knight, HP 937/937, ..., 2 of 6". After: "Active team. Leon, Knight, HP 937/937, ..., 2 of 6".
tba_secSetupHead = function(st) {
  var g = Reflect.field(st, "fullSelectList"); var h = null;
  if (g != null) { h = tba_titleLabel(Reflect.field(g, "smallTitle")); if (!tba_has(h)) h = tba_titleLabel(Reflect.field(g, "title")); if (!tba_has(h)) h = null; }
  h;
};
tba_secSetup = function(st, c) {
  var g = Reflect.field(st, "fullSelectList"); var r = null;
  if (c == null) r = ["places", tba_cn(st) == "ReserveSelectState" ? "Mission reserves" : "Active team"];
  else if (c == g || (g == null && Std.is(c, tba_CharGroup))) { var h = tba_secSetupHead(st); r = ["list", h == null ? "" : tba_trim(tba_lt(h))]; }
  else if (c == Reflect.field(st, "_optionChrome") || c == Reflect.field(st, "_formChrome") || (g != null && tba_under(c, g))) r = null;
  else r = ["buttons", ""];
  r;
};
tba_secSetupHeads = function(st) { var h = tba_secSetupHead(st); var r = []; if (h != null) r.push(h); r; };
tba_secRules.set("PartySelectState", tba_secSetup); tba_secRules.set("ReserveSelectState", tba_secSetup);
tba_secHeadRules.set("PartySelectState", tba_secSetupHeads); tba_secHeadRules.set("ReserveSelectState", tba_secSetupHeads);

// ---- A HERO'S FORMS IN A HERO LIST (item 21; R30, a player's report: "Claire, Genius. Bind Ares Gem to Claire. 1 of 9",
// then "Claire, Genius, 2 of 9", "Claire, Genius, 3 of 9"). The Temple's bind list asks for the heroes with their forms
// (GemsListState._handleOptionMenuSelect L320 and create L91 call CharacterSelectGroup.getCharacterList with its last
// argument true): after each hero, every other form in the hero's multiForms (getCharacterList L242 to L245), each a
// Character of its own class (Genius, GeniusTank, GeniusScavenger...) whose option draws the same name and class
// (setCharacters). Each form keeps its own relics (_onConfirmSelect L431 to L462 equips and saves on the entry's own
// Character, under its own class name), so the entries are different choices. Such an entry now says its form after
// the name and class, in the game's own word for it, the definition's formName, the word every "Select Form" menu
// shows (PartySelectState._generateFormMenu L640 to L649): "Claire, Genius, Armor, 2 of 9"; the base form is the game's
// "Physicist". Only where two or more options of the same list draw the same name, so no other list changes.
tba_CharacterCls = Type.resolveClass("timegame.Character");
tba_uiFormWord = function(c, o) {
  var r = "";
  if (c != null && o != null && tba_CharGroup != null && Std.is(c, tba_CharGroup) && c.optionList != null) {
    var ch = Reflect.field(o, "data");
    if (ch != null && tba_CharacterCls != null && Std.is(ch, tba_CharacterCls)) {
      var t = tba_trim(tba_lt(o)); var same = 0;
      for (x in c.optionList) if (x != null && tba_trim(tba_lt(x)) == t) same++;
      if (same > 1) {
        var cd = null; try { cd = ch.characterDefinition(); } catch (e:Dynamic) { cd = null; }
        var fn = cd == null ? null : Reflect.field(cd, "formName");
        if (fn != null && tba_trim(Std.string(fn)) != "" && Std.string(fn) != "null") r = tba_trim(Std.string(fn));
      }
    }
  }
  r;
};
// (2026-12-07, batch 3 item 44; owner, after hearing item 21: "Category should follow target's name designation.
// (Claire, Armor) and only then should the other matter be indicated. Just on this screen, if plausible.") The screen
// where the form comes right after the name: the Temple's bind list (the hero choice of GemsListState). Before: "Claire,
// Genius, 2 skill points, Armor, 10 of 27". After: "Claire, Armor, Genius, 2 skill points, 10 of 27".
tba_uiFormFirst = function(st) { var n = tba_cn(st); n == "timegame.city.GemsListState" || n == "GemsListState"; };

// ---- THE BESTIARY'S AND THE GLOSSARY'S ENTRY TEXT (item 23; R33, a player's report: "if you press enter on one, it
// doesn't seem to work with the mod"). Enter on an entry opens nothing: the list's select callback is its own
// takeFocus (BestiaryState.create L121 to L122, out_s7), and while the list has no focus, up and down scroll the entry's
// text box by a fixed step and Escape gives the list its focus back (BestiaryState.update L309 to L336; GlossaryState
// .update L200 to L226, the same). No menu has the focus then and the screen has no pointer, so the mod said nothing,
// and every arrow only played the game's click. Now, while the list has no focus, the selection is a line of the entry,
// read from the entry's labels (labelGroup: the same the page said on the highlight and the panel review reads): Enter
// says the first line with its place ("Drone, 1 of 6"); each fresh press of Down or Up the game reads in that mode says
// the next line or the one before, and at either end the same line again (the edge repeat). The step is a line of the
// entry, not the game's scroll distance (the box moves by its own fixed step, so on a long entry the two can part; not
// checked live). Escape says the list's entry again, as before.
tba_esSt = null; tba_esAt = 0;
tba_entryText = function(st) {
  var cat = Reflect.field(st, "_catChrome"); var r = null;
  if (cat != null && tba_live(cat) && cat.hasInputFocus != true) {
    var ls = []; for (l in tba_kids(Reflect.field(st, "labelGroup"))) if (l != null && Std.is(l, tba_Label) && tba_has(l)) ls.push(l);
    if (ls.length > 0) {
      if (tba_focus != st || tba_esSt != st) { tba_esSt = st; tba_esAt = 0; }      // coming from the list: the top
      else { var dir = tba_navDir(); if (dir == "down" && tba_esAt + 1 < ls.length) tba_esAt++; else if (dir == "up" && tba_esAt > 0) tba_esAt--; }
      if (tba_esAt >= ls.length) tba_esAt = ls.length - 1;
      var el = ls[tba_esAt];
      var parts = ["label", tba_lt(el), tba_li(el)];
      r = [el, [], tba_esAt, ls.length, null, null, parts, null, "entry|" + tba_esAt + "|" + tba_lt(el)];
    }
  }
  r;
};
tba_screens.set("BestiaryState", tba_entryText); tba_screens.set("GlossaryState", tba_entryText);

// ---- A SKILL AN ITEM GRANTS (item 27; R32, a player's request; the owner: "the game is wrong in this case. As long as the
// description text is easily reachable I'll put it in."). Five items give a hero a skill for the rest of the mission or
// battle (the SkillGranter template: Celestial Call, Meteor Strike; Blood Contract, Dark Bargain; Ritual Rites, Ritual;
// Sapping Glove, Drain Punch; Medkit, Medkit), and their text only names it ("Target gains Meteor Strike skill for the
// rest of of the mission."). The game's mission vendor shows a relic's granted skills after the relic's text, in
// brackets (VendorDialog._onitemDialogHighlight L267 to L287: for each class in the relic's addedSkillClasses,
// Type.createInstance, then " (" + name + ": " + description + ")"), and its items menu draws an item's granted skills in
// a box of their own beside the list (ItemsMenuState._onitemHighlight L185 to L214, _skillDialog). The same words are now
// said for an item, after its text, in the vendor's brackets, wherever a list holds the item itself as its option's data:
// vendors, item gain boxes, the items menu (where the game's own box is said there, in brackets, instead of as dialogue
// ahead of the item), the battle's item list. "Celestial Call ... Target gains Meteor Strike skill for the rest of of the
// mission. (Meteor Strike: ...)". The bundle item (timegame.items.modifiers.Meteor, "[Bundle Item] Start mission with 1
// Celestial Call that grants Meteor Strike skill.") grants nothing itself: its processModifier (L24) gives the party a
// CelestialCall at the mission's start, which tba_gsGives records, read from that code; the pack picker's pack (a pack
// whose items are ["modifiers.Meteor"], ItemSelectState) reaches it the same way. Skills and items are made with
// Type.createInstance as the game's own vendor makes them, attached to nothing, once per class (kept by class name). A
// relic was left as it is (the game says its skills at its vendors); from 2026-12-10 (polish review, item 27) a relic's skills
// are said as an item's are wherever the game does not say them (a battle's reward list, the equipped list).
tba_ItemCls = Type.resolveClass("timegame.Item"); tba_GranterCls = Type.resolveClass("timegame.items.templates.SkillGranter");
tba_gsGives = new haxe.ds.StringMap(); tba_gsGives.set("timegame.items.modifiers.Meteor", "timegame.items.CelestialCall");
tba_gsSkillWords = new haxe.ds.StringMap(); tba_gsClassWords = new haxe.ds.StringMap();
// "Meteor Strike: <its description>" for a skill class, or ""
tba_gsSkill = function(sc) {
  var cn = Type.getClassName(sc); var r = cn == null ? "" : tba_gsSkillWords.get(cn);
  if (r == null) {
    r = "";
    try {
      var sk = Type.createInstance(sc, [null]);
      if (sk != null) {
        var nm = tba_trim(Std.string(sk.get_name())); var ds = Reflect.field(sk, "description"); var dt = ds == null ? "" : tba_trim(Std.string(ds));
        if (nm != "" && nm != "null") r = (dt == "" || dt == "null") ? nm : nm + ": " + dt;
      }
    } catch (e:Dynamic) { r = ""; }
    tba_gsSkillWords.set(cn, r);
  }
  r;
};
// the words of the skills an item object grants (its addedSkillClasses)
tba_gsOf = function(it) {
  var a = Reflect.field(it, "addedSkillClasses"); var ws = [];
  if (a != null) for (sc in a) if (sc != null) { var w = tba_gsSkill(sc); if (w != "" && ws.indexOf(w) < 0) ws.push(w); }
  ws;
};
tba_gsGranter = function(cl) { var k = cl; var r = false; var d = 0; while (k != null && d < 10) { if (k == tba_GranterCls) r = true; k = Type.getSuperClass(k); d++; } r; };
// an item class by its full name: the words of the skills it grants, or of those the item it gives at the mission's
// start grants (tba_gsGives); only a SkillGranter is made
tba_gsClass = function(cn) {
  var r = tba_gsClassWords.get(cn);
  if (r == null) {
    r = [];
    var g = tba_gsGives.get(cn); var cl = Type.resolveClass(g != null ? g : cn);
    if (cl != null && tba_GranterCls != null && tba_gsGranter(cl)) { try { var inst = Type.createInstance(cl, [null]); if (inst != null) r = tba_gsOf(inst); } catch (e:Dynamic) { r = []; } }
    tba_gsClassWords.set(cn, r);
  }
  r;
};
// the brackets for a list option whose data is an item or a pack, or ""
tba_gsWords = function(o) {
  var d = o == null ? null : Reflect.field(o, "data"); var ws = [];
  // (only an object is looked into: a menu's data may also be a number or a word)
  var tk = d == null ? "" : Std.string(Type.typeof(d)); var obj = tk == "TObject" || (StringTools.startsWith(tk, "TClass") && tk != "TClass(String)" && tk != "TClass(Array)");
  if (obj && tba_ItemCls != null && Std.is(d, tba_ItemCls)) {
    // (polish review 2026-12-10, item 27) a relic too: the game says a relic's skills only at its vendors (in its own
    // text, which tba_gsSaid finds, so they are not said twice), not on the reward lists or the equipped list
    ws = tba_gsOf(d); if (ws.length == 0 && tba_gsGives.get(tba_cn(d)) != null) ws = tba_gsClass(tba_cn(d));
  }
  else if (obj && !Std.is(d, tba_UIElement) && Reflect.field(d, "items") != null && Std.string(Type.typeof(Reflect.field(d, "items"))) == "TClass(Array)") {
    for (nm in Reflect.field(d, "items")) if (nm != null) for (w in tba_gsClass("timegame.items." + Std.string(nm))) if (ws.indexOf(w) < 0) ws.push(w);
  }
  ws.length == 0 ? "" : "(" + ws.join("; ") + ")";
};
// the items menu's own box of granted skills (ItemsMenuState._skillDialog) when it is shown, else the words made above.
// (polish review 2026-12-10, item 21, as item 41) The box's words are taken as drawn, blanks and all, with the pictures
// inside them (the damage types: "Deals 1.5x Focus Physical and 1.25x Focus Fire damage", where the brackets had said
// "Focus and 1.25x Focus damage"), their places moved one on for the opening bracket. [text, icons]; the mod's own
// words have no pictures.
tba_gsIsBox = function(c) { var fs = Reg.getBottomLevelState(); fs != null && c != null && tba_cn(fs) == "ItemsMenuState" && Reflect.field(fs, "_skillDialog") == c; };
tba_gsBracket = function(st, o) {
  var r = null;
  if (tba_gsOwnBox(st)) { var dt = Reflect.field(st, "_skillDialog").dialogText; r = ["(" + tba_lt(dt) + ")", tba_icShift(tba_li(dt), 1)]; }
  else r = [tba_gsWords(o), ""];
  r;
};
// AN ITEM USED UP ON THE ITEMS MENU (polish review 2026-12-10, item 22). When the last of an item is used, the game gives
// the list the focus back first (ItemsMenuState.update L379 to L384), and that highlights the old list's option at the
// same place, writing its description and building its granted skill box; only then does updateItemList put a new
// list in place at the first item, with no highlight. So the next item sat beside the used-up item's words until the
// next move ("Medical Drone, unavailable, (x1). Target gains Meteor Strike skill ...", 2026-12-08 202251 seq 6344), on
// the game's own screen too. Each look notes the list and its selected item; when the list is a new object and the
// selected item is another than at the last look, each of the description box's and the skill box's words that is
// still what the last look saw (the game drew nothing new for the new item) is marked stale for that option, and is left
// out of its line (tba_helpBoxes, tba_gsOwnBox) until the game draws it again (a move, which changes it). No timer: the
// marks are compared at each look.
tba_imList = null; tba_imItem = null; tba_imStaleO = null; tba_imStaleH = null; tba_imStaleB = null; tba_imHelpL = null; tba_imBoxL = null;
tba_imSel = function(st) {
  var mc = Reflect.field(st, "_menuChrome"); var ol = mc == null ? null : mc.optionList; var r = null;
  if (ol != null && ol.length > 0) { var i = mc.selectedOption; if (i == null || i < 0) i = 0; if (i >= ol.length) i = ol.length - 1; r = ol[i]; }
  r;
};
tba_imLook = function(st) {
  if (st != null && tba_cn(st) == "ItemsMenuState") {
    var mc = Reflect.field(st, "_menuChrome"); var ol = mc == null ? null : mc.optionList;
    var o = tba_imSel(st); var it = o == null ? null : Reflect.field(o, "data");
    var sd = Reflect.field(st, "_skillDialog");
    var hNow = tba_lt(Reflect.field(st, "_helpText")); var bNow = sd != null && tba_shown(sd) ? tba_lt(Reflect.field(sd, "dialogText")) : "";
    if (ol != null && tba_imList != null && ol != tba_imList && o != null && it != tba_imItem) {
      tba_imStaleO = o; tba_imStaleH = hNow == tba_imHelpL ? hNow : null; tba_imStaleB = bNow != "" && bNow == tba_imBoxL ? bNow : null;
    }
    tba_imList = ol; tba_imItem = it; tba_imHelpL = hNow; tba_imBoxL = bNow;
  } else { tba_imList = null; tba_imItem = null; tba_imStaleO = null; tba_imHelpL = null; tba_imBoxL = null; }
  0;
};
// the description box (which) 0, or the skill box 1, still holds the words marked stale for the selected option
tba_imStale = function(st, which) {
  var r = false;
  if (st != null && tba_imStaleO != null && tba_cn(st) == "ItemsMenuState" && tba_imSel(st) == tba_imStaleO) {
    if (which == 0) r = tba_imStaleH != null && tba_lt(Reflect.field(st, "_helpText")) == tba_imStaleH;
    else { var sd = Reflect.field(st, "_skillDialog"); r = tba_imStaleB != null && sd != null && tba_lt(Reflect.field(sd, "dialogText")) == tba_imStaleB; }
  }
  r;
};
// already said: some part holds the first skill's "Name:" (a relic at the vendor, the items menu's box in the review)
tba_gsSaid = function(arr, w) {
  var k = w.indexOf(":"); var key = k > 1 ? w.substr(1, k) : w.substr(1, w.length - 2); var r = false;
  for (x in arr) if (!r && x != null && Std.string(x).indexOf(key) >= 0) r = true;
  r;
};
// the focus line: after the item's text, as the panel beside it (setting panel_auto, as the item's description).
// (2026-12-07, batch 3: the batch 2 review's nit and owner decision 38) Where the game draws the box itself, the items
// menu's _skillDialog, the brackets are its words and are said whatever panel_auto says, as the box was before batch 2
// (read as dialogue, ahead of the item, at every setting): with panel_auto 0 it had gone silent. The brackets the mod
// adds where the game draws no box (vendors, gain boxes, the battle's item list, the pack picker) stay a panel part.
// (item 22) A box still holding a used-up item's skill is not the selected item's: the words made from the item stand in.
tba_gsOwnBox = function(st) { var box = (st != null && tba_cn(st) == "ItemsMenuState") ? Reflect.field(st, "_skillDialog") : null; box != null && tba_shown(box) && tba_has(Reflect.field(box, "dialogText")) && !tba_imStale(st, 1); };
tba_gsPart = function(rec, st, o) {
  var wb = tba_gsBracket(st, o); var w = wb[0];
  if (w != "" && !tba_gsSaid(rec, w)) { rec.push(tba_gsOwnBox(st) ? "text" : "panel"); rec.push(w); rec.push(wb[1]); }
  0;
};
// the panel review: a vendor's or gain box's description box carries the brackets after its text (panels.hx
// tba_pvLinesM); any other panel gets them as its last line when the focused list's option grants a skill and no line
// says it yet (tba_prPanelLines)
tba_gsBoxWords = function(box) {
  var g = tba_descOf(box); var r = "";
  if (g != null && box == tba_descBox(g)) {
    var l = tba_descList(g);
    if (l != null && l.optionList != null && l.selectedOption != null && l.selectedOption >= 0 && l.selectedOption < l.optionList.length) r = tba_gsWords(l.optionList[l.selectedOption]);
  }
  r;
};
tba_gsPanel = function(st, lines) {
  var c = st == null ? null : tba_focusedChrome(st);
  if (lines != null && c != null && c.optionList != null && c.optionList.length > 0) {
    var i = c.selectedOption; if (i < 0) i = 0; if (i >= c.optionList.length) i = c.optionList.length - 1;
    var wb = tba_gsBracket(st, c.optionList[i]); var w = wb[0];
    if (w != "") { var all = []; for (ln in lines) for (x in ln) all.push(x); if (!tba_gsSaid(all, w)) { var nl = ["text", w, wb[1]]; lines.push(nl); } }
  }
  0;
};

// ---- SKILL POINTS ON OPENING A HERO'S SKILLS SCREEN (item 31; R24, a player's request: "when opening the skills screen,
// it says how many you have"). Said once, on arriving at the screen, before the first skill, in the badge's words: the
// hero box's skill point badge with its count (CompactStatusChrome.new L215 to L219, the box's skillPointIcon;
// SkillsMenuState._statusChrome). "3 skill points to spend.", "1 skill point to spend."; nothing when the badge is hidden
// or draws no count above 0 (the box can draw a 0). Arriving is a new Skills screen (the
// game makes one each time it is opened); coming back to the same one from a tutorial page or a sub-screen says nothing
// again, and a point spent there is not said again (Home and End have the count). Returned as a screen reader's arrival
// lines (core.hx: said once before the selection, when their key is new).
tba_spArrSt = null; tba_spArrN = 0;
tba_spArrival = function(st) {
  if (st != tba_spArrSt) { tba_spArrSt = st; tba_spArrN++; }
  var parts = []; var sc = Reflect.field(st, "_statusChrome");
  var sp = sc == null ? null : Reflect.field(sc, "skillPointIcon");
  if (sp == null && sc != null) sp = tba_findClass(sc, "timegame.ui.SkillPointIcon", 0);
  if (tba_spBadgeOn(sp)) {
    var g = tba_gather(sp, [], 0); var nn = g.length > 0 ? tba_trim(tba_lt(g[0])) : ""; var n = Std.parseInt(nn);
    if (n != null && n > 0 && Std.string(n) == nn) { parts.push("word"); parts.push(tba_spWords(sp, true)); parts.push(""); }
  }
  // (2026-12-07, batch 3, the log review's finding 9) the arrival's key is kept apart from the shared one, in its own slot
  // "skills" (core.hx, ARRIVAL LINES): it had replaced the map's key on every visit, so coming back to the map from a
  // Skills screen said the whole map line again, without its section ("Mission map, 21 columns, 2 sections. 20
  // Particles, 0 Encyclopedias. Party is here, 0 4, fork, 2 ways")
  var r = ["skills arrival|" + tba_spArrN, parts, "skills"]; r;
};

// ---- DISTORTION CHOICES, NAME FIRST (polish review 2026-12-10, item 33; owner: "Name first on distortion is good."). The
// choice after a battle (DistortionChoiceState) draws each distortion's rarity picture before its name, so the general
// reader said "rarity 4, Beast Slayer. Affects: All Allies. ..." (2026-12-08 202251 seq 6137). The pictures before the
// first label now follow it, as the distortion event's box already says it ("Resolute", then "rarity 4"): "Beast
// Slayer, rarity 4. Affects: All Allies. ...". The words, the pictures and the key are the general reader's.
tba_screens.set("DistortionChoiceState", function(st) {
  var d = tba_pointed(st); var r = d;
  if (d != null && d[0] != null && d.length < 7) {
    var parts = []; var key = tba_boxParts(parts, d[0]);
    var pre = []; var k = 0; var out = [];
    while (k + 2 < parts.length && parts[k] == "icon") { pre.push(parts[k]); pre.push(parts[k + 1]); pre.push(parts[k + 2]); k += 3; }
    if (pre.length > 0 && k + 2 < parts.length && parts[k] == "label") { out.push(parts[k]); out.push(parts[k + 1]); out.push(parts[k + 2]); k += 3; }
    for (x in pre) out.push(x);
    while (k < parts.length) { out.push(parts[k]); k++; }
    r = [d[0], d[1], d[2], d[3], d[4], null, out, null, key + d[2] + "|" + d[3]];
  }
  r;
});

// ---- THE HERO ON SKILLS, RELICS AND QUESTS (polish review 2026-12-10, item 26; owner: "Yes"). Page Down and Page Up (the
// game's pageRight and pageLeft: main-row equals and minus, Page Down and Page Up, the shoulders) save the screen, close
// it and open a new one of the same class for the next or previous hero (SkillsMenuState.update L440 to L533,
// GemsMenuState L1203 to L1249, QuestState L414 to L489), and the readers took that as an ordinary arrival with no hero
// named. Each of the three now has a context line (core.hx tba_contextParts): the hero's name and class, said on
// arriving and after every page, first, as the status sheet says its hero. Skills and Relics read their hero box's first
// label, "Claire - Genius", as "Claire, Genius"; Quests draws no hero box, so its line is made from the screen's stored
// hero (QuestState.character), the name and the class as All Heroes shows it (sync.hx tba_spClass).
tba_heroBoxContext = function(st) {
  var sc = Reflect.field(st, "_statusChrome"); var r = "";
  // (the first label that is not the skill point badge's count: the badge is added after the box's labels, but is passed over in any case)
  if (sc != null && sc.exists == true && sc.alive != false) for (l in tba_gather(sc, [], 0)) if (r == "" && !tba_underClass(l, "timegame.ui.SkillPointIcon")) r = StringTools.replace(tba_trim(tba_lt(l)), " - ", ", ");
  r;
};
tba_stateContext.set("SkillsMenuState", tba_heroBoxContext);
tba_stateContext.set("GemsMenuState", tba_heroBoxContext);
tba_stateContext.set("QuestState", function(st) {
  var c = Reflect.field(st, "character"); var r = "";
  if (c != null && c.isDummy != true) { var nm = tba_trim(Std.string(c.name)); var cl = tba_trim(tba_spClass(c)); r = nm == "" || nm == "null" ? "" : nm + (cl == "" || cl == "null" ? "" : ", " + cl); }
  r;
});

// ---- A MISSION VENDOR'S PURCHASE (polish review 2026-12-10, item 31). Purchase in the vendor's confirm box
// (VendorDialog._onConfirmOK L292 to L323) takes the particles (Party.adjustSupplies, the counter updated at once,
// SupplyChrome.updateSuppliesFromParty), adds the item, rebuilds the list (fillItemList) and plays its sound: the readers
// said only the list's new first row (2026-12-09 111142 seq 10998), nothing of what was
// bought. Each look notes the vendor, whether its confirm box held the input, the item highlighted in its list (kept
// highlighted while the confirm box is open, _onItemDialogOK L255 to L264) and the party's particles; when the confirm
// box held the input at the last look and the particles are now fewer, the item was bought in this frame: "Bought
// Syrette. 135 Particles left.", before the list's row. A restock is confirmed in a box of its own
// (refreshConfirmDialog) and is not a purchase. No timer: the looks are compared.
// (2026-12-10, owner decision on the merged polish) The town vendor too. CityVendorDialog is a VendorDialog (its new,
// VendorState.hx L48, builds the base dialog): the same confirm box and item list. Its purchase (_onConfirmOK L183 to
// L223) takes the town's particles, not a party's (Unlocks.adjustSupplies L192, the counter updated at once,
// SupplyChrome.updateSupplies L193, which reads Unlocks.getSupplies), so its look notes Unlocks.getSupplies(). Its
// restock is confirmed in a separate box (_onRefreshOK L74 to L82, _onRefreshConfirmOK L93) and is not a purchase.
// The same line: "Bought Lizard Scale. 598 Particles left."
tba_vdV = null; tba_vdConf = false; tba_vdName = ""; tba_vdSup = null;
tba_vdOf = function() {
  var r = null;
  for (c in Chrome.currentChromes) if (r == null && c != null && c.exists && c.alive) { var p = Reflect.field(c, "parent"); var pn = p == null ? "" : tba_cn(p); if (pn == "timegame.encounters.states.VendorDialog" || pn == "timegame.city.CityVendorDialog") r = p; }
  r;
};
tba_vdBought = function(out, st) {
  var v = tba_vdOf(); var got = false;
  var pty = Reg.party; var town = v != null && tba_cn(v) == "timegame.city.CityVendorDialog";
  var sup = town ? Unlocks.getSupplies() : (pty == null ? null : Reflect.field(pty, "supplies"));
  if (v != null && v == tba_vdV && tba_vdConf && sup != null && tba_vdSup != null && sup < tba_vdSup) {
    var rec = ["I", "focus", "word", tba_vdName == "" ? "Bought." : "Bought " + tba_vdName + ".", ""];
    var pl = tba_counterText(false); if (pl != "") { rec.push("word"); rec.push(pl + " left"); rec.push(""); }
    out.push(rec); got = true;
  }
  tba_vdV = v; tba_vdConf = false; tba_vdName = ""; tba_vdSup = sup;
  if (v != null) {
    var cd = Reflect.field(v, "confirmDialog"); tba_vdConf = cd != null && cd.exists == true && cd.hasInputFocus == true;
    var il = Reflect.field(v, "itemDialog");
    if (il != null && il.optionList != null && il.selectedOption != null && il.selectedOption >= 0 && il.selectedOption < il.optionList.length) tba_vdName = tba_trim(tba_lt(il.optionList[il.selectedOption]));
  }
  got;
};

// ---- THE TOWN VENDOR'S COUNT (polish review 2026-12-10, item 34). CityVendorDialog.addItem (L146 to L178) draws, after
// an item's name, how many the player has in brackets: a relic's unbound copies (Unlocks.getUnboundGems), a bundle's
// count (Unlocks.getBundleCount), a book's (SkillBooks.bookCount). It was said as drawn, "<relic>, [0], 60 Particles"
// (2026-12-09 165446 seq 1062). Now in words: "0 unbound" for a relic (the option's item, isGem), "0 owned" for the
// rest: "Lizard Scale, 1 unbound, 60 Particles". Any other line is returned as it is.
tba_ownedText = function(c, o, t) {
  var r = t; var p = c == null ? null : Reflect.field(c, "parent");
  if (p != null && tba_cn(p) == "timegame.city.CityVendorDialog" && t != null) {
    var tt = tba_trim(Std.string(t));
    if (tt.length >= 3 && tt.charAt(0) == "[" && tt.charAt(tt.length - 1) == "]") {
      var ns = tt.substr(1, tt.length - 2); var n = Std.parseInt(ns);
      if (n != null && Std.string(n) == ns) { var d = o == null ? null : Reflect.field(o, "data"); r = ns + (d != null && Reflect.field(d, "isGem") == true ? " unbound" : " owned"); }
    }
  }
  r;
};

"tba ok"
