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
// ---- L: SKILL POINTS (owner, 2026-12-06, batch item 15; R24, players asking how many points are left). The number is
// always the game's own Character.skillPoints() (Character.hx L395 to L401: the points earned from the hero's quests less
// the points spent, never below 0), called on request; the mod never works it out. The game keeps no stored total.
// (2026-12-07) Counted by the game's own rule for its badges: core.hx tba_spCount.
// (A hero's battleCachedSkillPoints is only skillPoints() taken at the battle's setup, Character.handleBattleSetup L2439,
// so that the victory can show a point gained, BattleState.handlePostBattle L3936 to L3941; the live call is the number
// at every moment, in battle too.)
// On a mission (the root screen is the mission map, a battle, a node's scene or the mission's results): the party's heroes
// (Party.members, not the reserve; never a placeholder or a summon), in the party's order, each with points by name and
// count: "Skill points: Claire 3, Iana 1." In town the owner wants the classes only, of every hero with points, in the
// All Heroes list's order: "Skill points: Ranger, Monk, Genius." The game holds those heroes only while All Heroes is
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
        if (c != null && !locked && tba_spCount(c) > 0) ws.push(tba_spClass(c));
        i++;
      }
    }
    r = tba_spLine(ws);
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
      if (input) tba_volleyRelease(out, "a key", true);      // (2026-12-03) a volley held for its last missile: a key stops everything, so the history only (battle.hx, VOLLEYS)
      tba_syncScene(out, st);
      tba_lookInput = input;      // (2026-12-07) battle.hx, THE BATTLE DECIDED: a key still says the menu it lands on
      tba_syncBattle(out, flags);
      tba_uiBattle(out);      // Q7-UI (ui.hx): battle speed and the turn order's Condense and Expand, said when the player changes them
      tba_syncTextEntry(out, st);
      tba_syncDialogs(out);
      tba_tutSettle(out);      // (2026-12-06) a tutorial whose screen closed or never opened: the pages it never showed (core.hx, TUTORIALS)
      if (flags != 0 || input) tba_settle = 120;
      // while the game has a screen change requested but not yet made, the old screen's selection is not news
      // (a sub-screen closing asks its parent screen for the change: the closing screen's selection is not news either,
      // which was the battle status screen's stale "empty slot, Active Effects" line on every close, ruling 3d)
      var pst = Reflect.field(st, "_parentState");
      var pending = FlxG.game._requestedState != FlxG.game._state || st._requestSubStateReset == true || (pst != null && pst._requestSubStateReset == true && pst.subState == st);
      var nrec0 = out.length; tba_navAgain = false;
      // a building upgrade bought in this frame: its level and what it granted, said once in place of the row the list
      // returns to (core.hx, BUILDING UPGRADES); looked for even while a screen change is pending (an upgrade that opens
      // a dialogue as it is bought, the Temple's temple.relic)
      tba_bldBought(out, st);
      tba_skBought(out, st);      // (2026-12-04, owner ruling 2) a skill level bought in this frame: "Reached level 2." (panels.hx)
      tba_fmEvent(out, st);      // (2026-12-07, batch 3 item 40) Formation on the party menu: "Iana selected.", "Swapped with Lydia." (ui.hx)
      var found = pending ? true : tba_syncFocus(out, st);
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
      if (pending) out.push(["C", "resync", "2"]);
      // while the game's own action queue still holds actions it has not taken (a test's actions, a scripted battle),
      // keep looking: the change they make comes on a later frame than the note that started the looks
      if (InputHandler.inputSimulation.length > 0) out.push(["C", "resync", "3"]);
      if (!found && tba_settle > 0) { tba_settle--; out.push(["C", "resync", "1"]); }
      if (found) tba_settle = 0;
      tba_syncTips(out);
      tba_syncPage(out, st);
      for (r3 in out) if (r3[1] == "page") tba_readPending = true;
      tba_panelGate(out);
      tba_hpDedup(out); tba_detokenAll(out); tba_rowPicDedup(out);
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
