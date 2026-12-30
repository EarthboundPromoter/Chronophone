// readers/review.hx - BATTLE REVIEW AND THE STATUS SCREEN: the battle status screen's unit review, summons beside a
// fighter, the battlefield and turn-order keys, health, states, critical, stun stars, icon rows as review lines, class
// counters, the live turn-order and place reports.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// The battle status screen while choosing a fighter: the unit review (owner rulings 2, 3, 3a-1, 3b, 3d). The
// cursor is the game's own, over both sides of the field. Each move says: "Allies" or "Enemies" when the cursor
// crosses to the other side (setting side_words); the fighter's name (Q5a's names: "enemy Cana", "Viper's image");
// its column, front or back; HP and MP as the screen's box shows them ("???" as shown; setting
// hp_on_highlight); the states its figure shows (downed with the drawn bleed-out count, asleep, stunned); the
// summon standing beside it, or the drone it launched; its class counter; the names of the effects the
// screen lists for it; and last its place, "N of 6". An empty place is "empty" with its column and place. The rest of
// the box (class, attributes, defences) and each effect's turns are the panel review's (Home and End). After the
// game's own first cancel, which takes the cursor back to the acting fighter, the line starts "back to".
// THE PLACE, AS A TARGET SAYS IT (owner ruling, 2026-12-07: "bring the status screen in line with targeting"). Until
// then (R8, a player's request: "Quin, slot 1, front row"; batch item 32) the slot and row came right after the name: "Wensho,
// slot 1, front row, HP ...", "empty, slot 5, back row". Now the words and their order are a single target's (core.hx,
// the target line): the column after the name, "front" or "back" (with place_words on, its place word instead, "front
// top", as a target says it: tba_spotWord), and the place's number as the line's last part, "1 of 6", the same "pos"
// part the target list ends with (so the setting positions governs both alike): "Wensho, front, HP 924/924, MP
// 329/377, effects: ..., 1 of 6"; an empty place "empty, back, 5 of 6", as an empty target place and Formation say
// it. The number is unchanged: N of 6 is the place 1 to 6 and Ctrl+1 to Ctrl+6 read, each row top to bottom, on both
// sides (the screen's index is the place: validateSelection asks Party.getPosition with it, BattleStatusState L404).
// A summon has no place of its own: "Cana, beside Iana, back", its host's column, and no number. (The quick checks say
// the bare row after the name too, but never a place word and never a number: "Iana, front, HP ...", THE QUICK CHECKS.)
tba_sideWords = true;     // setting side_words
tba_cancelSeen = 0;       // looks left in which a cancel counts as just pressed (set by the library on Escape or the pad's B)
tba_stFor = null; tba_stSide = 1; tba_stLast = null; tba_stKey = ""; tba_stPre = []; tba_stBack = false;
tba_stLabels = function(st) { var sc = st._statusChrome; sc != null && sc.exists && sc.alive ? tba_gather(sc, [], 0) : []; };
tba_screens.set("BattleStatusState", function(st) {
  var r = null; var ch = st._selectedCharacter; var b = Reg.getBattleState(); var ls = tba_stLabels(st);
  // (while the screen closes its box is already taken down: nothing is said for it, the stale line of 3d)
  if (ch != null && b != null && (ch.isDummy == true || ls.length >= 5)) {
    if (tba_stFor != st) { tba_stFor = st; tba_stSide = 1; tba_stLast = null; tba_stKey = ""; tba_stPre = []; }
    var pre = []; var parts = [];
    var side = st._team == 2 ? 2 : 1; var idx = st._pointerIndex;
    var key = idx + "|" + side + "|" + (ch.isDummy == true ? "" : Std.string(ch.name));
    // (the side and "back to" words are said once, with the move; they are not part of what the line is, so a
    // later look does not say the line again without them)
    if (key != tba_stKey) {
      if (side != tba_stSide) { if (tba_sideWords) { pre.push("state"); pre.push(side == 2 ? "Enemies" : "Allies"); pre.push(""); } tba_stSide = side; }
      var back = tba_cancelSeen > 0 && tba_stLast != null && tba_stLast != ch && ch == st._defaultCharacter;
      tba_stBack = back;
      tba_stLast = ch; tba_stKey = key; tba_stPre = pre;
    }
    if (ch.isDummy == true) {
      parts.push("label"); parts.push("empty"); parts.push("");
      tba_stSlotParts(parts, tba_placeOf(idx));
      tba_stPosPart(parts, tba_placeOf(idx));
    } else {
      parts.push("label"); parts.push(tba_name(ch)); parts.push("");
      var spl = tba_placeOf(ch.partyPosition); if (spl < 0) spl = tba_placeOf(idx);
      // (2026-12-07, the batch 2 review's nit) a summon (places 6 to 11) stands beside its host and has no place of its
      // own: "Cana, beside Iana, back", its host's column (with place_words on, its host's place word), and no number,
      // not the host's place said for both
      var spp = ch.partyPosition; var smn = spp != null && spp >= 6 && spp < 12;
      if (smn) { parts.push("state"); parts.push(tba_posWord(b, ch)); parts.push(""); parts.push("state"); parts.push(tba_spotWord(spp)); parts.push(""); }
      else tba_stSlotParts(parts, spl);
      if (tba_hpOnHighlight) { parts.push("value"); parts.push(tba_lt(ls[1]) + " " + tba_lt(ls[2])); parts.push(""); parts.push("value"); parts.push(tba_lt(ls[3]) + " " + tba_lt(ls[4])); parts.push(""); }
      tba_stateParts(parts, ch);
      for (sw in tba_summonWords(b, ch)) { parts.push("state"); parts.push(sw); parts.push(""); }
      // the class counter: a hero's always (owner ruling: vital, spoken either way); an enemy's (a husk) only while
      // the game draws it (fidelity rule, Q1b)
      var cws = tba_teamOf(b, ch) == 1 ? tba_counterWords(b, ch) : [];
      if (tba_teamOf(b, ch) == 2) for (w2 in tba_counterWidgets(ch)) if (tba_groupHas(b, w2, 3)) for (x in tba_widgetWords(w2)) cws.push(x);
      for (cw in cws) { parts.push("state"); parts.push(cw); parts.push(""); }
      var names = tba_stEffectRows(st, false);
      parts.push("state"); parts.push(names.length == 0 ? "no effects" : "effects: " + names.join(", ")); parts.push("");
      if (!smn) tba_stPosPart(parts, spl);
    }
    var bk = parts.join("|") + "|" + key;
    if (tba_stBack && ch.isDummy != true) parts[1] = "back to " + parts[1];
    r = [ch, [], -1, 0, null, null, tba_stPre.concat(parts), null, bk];
    tba_stPre = []; tba_stBack = false;      // (said with this move only)
  }
  r;
});
// a status line's column after the name, as a target says it (2026-12-07): "front" or "back", with place_words on the
// place word ("front top"); nothing for a place outside 0 to 5
tba_stSlotParts = function(parts, p) {
  if (p >= 0 && p < 6) { parts.push("state"); parts.push(tba_spotWord(p)); parts.push(""); }
  0;
};
// a status line's place number, its last part as on a target line: "1 of 6" (a "pos" part, which the composer puts
// last and the setting positions governs); nothing for a place outside 0 to 5
tba_stPosPart = function(parts, p) {
  if (p >= 0 && p < 6) { parts.push("pos"); parts.push((p + 1) + ",6"); parts.push(""); }
  0;
};
// the Active Effects list's rows as the screen draws them: the name ("Demon Shield x2"), or with full true the name,
// its turn text ("1 turn", "Party effect", an infinity sign as "infinite turns") and " - not dispellable"
// (2026-12-07, item 49 (15) and (1)) a row's name is said in full where the screen shortened it to fit ("Rallying
// Pres." is "Rallying Presence"), so Tab, the quick checks and the targets name an effect alike (tba_fxFull)
tba_stEffectRows = function(st, full) {
  var fx = st._effectChrome; var r = []; var who = Reflect.field(st, "_selectedCharacter");
  if (fx != null && fx.exists && fx.optionList != null) for (o in fx.optionList) {
    var nm = tba_trim(tba_lt(o));
    if (nm != "") {
      var fnm = tba_fxFull(who, nm);
      if (full) { var t = fnm; for (k in tba_gather(o, [], 1)) if (k != o) { var kt = tba_trim(tba_ltx(k)); if (kt != "" && kt != nm) t += ", " + (kt == "infinite" ? "infinite turns" : StringTools.replace(kt, " - ", ", ")); } r.push(t); }
      else r.push(fnm);
    }
  }
  r;
};
// The summon standing beside a fighter (the game's own link: the fighter's summon, or the place six on), and the
// drones it launched, said on its line (owner ruling 3a-1; wording the coordinator's defaults): "with Cana";
// a summon whose HP can change (a drone, a Pale Servant, a bound imp) adds the health colour behind its face
// on the turn strip; a timed summon adds the turns left on the effect it was summoned with; a drone adds its
// battery turns and "power down" once the game shows that banner for it.
tba_hpSummons = ["PaleServant", "BoundRedImp", "BoundDarkImp", "BoundMageImp"];
tba_summonWords = function(b, host) {
  var r = []; var list = [];
  var s = Reflect.field(host, "summon");
  if (s == null && host.partyPosition != null && host.partyPosition < 6) s = tba_atSlot(tba_teamOf(b, host) == 2 ? b.team2 : b.team1, host.partyPosition + 6);
  if (s != null && s.isDummy != true && s.isDead != true && s != host) list.push(s);
  for (d in tba_dronesOf(b, host)) if (list.indexOf(d) < 0) list.push(d);
  for (x in list) {
    var w = "with " + tba_name(x); var cls = tba_cn(x); var drone = cls.indexOf("Drone") >= 0;
    var hpMoves = drone; for (hs in tba_hpSummons) if (cls.indexOf(hs) >= 0) hpMoves = true;
    var band = hpMoves ? tba_faceBand(b, x) : "";
    if (band != "") w += ", health " + band;
    var left = tba_summonTurns(x, drone);
    if (left != "") w += ", " + left;
    if (drone && x.isDowned == true) w += ", power down";
    r.push(w);
  }
  r;
};
// the colour behind a fighter's face on the turn strip, read even while the status screen covers the strip
tba_faceBand = function(b, x) {
  var r = ""; var tl = b.turnOrderList;
  if (tl != null) { var top = Reflect.field(tl, "members"); if (top == null) top = tba_kids(tl);
    for (g in top) if (g != null && Reflect.field(g, "members") != null) for (m in g.members) if (r == "" && m != null && Std.is(m, tba_TurnProgress) && m.character == x && m.face != null) {
      var bg = Reflect.field(m.face, "bg"); if (bg != null && bg.animation != null && bg.animation.name != null) r = Std.string(bg.animation.name);
    } }
  r;
};
// turns left: on a timed summon, the turn count of the effect it carries from the skill that summoned it (Call Nurse,
// 5 turns); on a drone, its battery: the game powers a drone down once its own turn count reaches the lifespan its
// class has in the drone battery's table (DroneBattery.onTurnEnd; a built "lab.drone" upgrade adds a turn, reasoned)
tba_summonTurns = function(x, drone) {
  var r = ""; var fx = x.battleEffects == null ? null : x.battleEffects.effects;
  if (drone) {
    var DB = Type.resolveClass("timegame.skills.drone.DroneBattery"); var m = DB == null ? null : Reflect.field(DB, "lifespans");
    var life = m == null ? null : m.get(x.getClassName()); var ai = x.battleAI;
    if (life != null && ai != null && ai.turnCounter != null) {
      var up = Unlocks.getBuildingUpgrade("lab.drone"); if (up != null && up >= 1) life = life + 1;
      var left = life - ai.turnCounter; if (left > 0) r = left + (left == 1 ? " turn left" : " turns left");
    }
  }
  else if (fx != null) for (e in fx) if (r == "" && e != null && e.skill != null) {
    var dt = Reflect.field(e, "durationTurns"); var nm = tba_trim(Std.string(e.skill.get_name()));
    var timed = dt != null && dt > 0 && (StringTools.startsWith(nm, "Call ") || StringTools.startsWith(nm, "Summon ") || StringTools.startsWith(nm, "Healing Wisp") || nm.indexOf("Hologram") >= 0 || nm.indexOf("Holo") >= 0);
    if (timed) r = dt + (dt == 1 ? " turn left" : " turns left");
  }
  r;
};
// the drones a fighter launched: drones keep no link to anyone (SUMMONS_REPORT), so the launcher is the fighter
// whose own record names the drone's skill or item just before the drone arrived ("Harry: Medical Drone.")
tba_droneHost = []; tba_droneObjs = [];
tba_dronesOf = function(b, host) {
  var r = []; var ds = Reflect.field(b, "drones");
  if (ds != null) for (d in ds) if (d != null && d.isDead != true) {
    var at = tba_droneObjs.indexOf(d);
    if (at < 0) {
      var who = null; var dn = tba_trim(Std.string(d.name));
      for (t in b.battleTurns) if (t != null && t.actions != null) for (a in t.actions) if (a != null && a.type == 0 && a.skill != null && a.character != null && tba_trim(Std.string(a.skill.get_name())) == dn) who = a.character;
      tba_droneObjs.push(d); tba_droneHost.push(who); at = tba_droneObjs.length - 1;
    }
    if (tba_droneHost[at] == host) r.push(d);
  }
  r;
};
// =====================================================================================================
// BATTLE REVIEW (slice 3): the battlefield and the turn order, read with the mod's own keys without moving
// the game's selection. Nothing here is kept by sweeping: a review line is read from what the battle screen
// shows at the moment its key is pressed (the hero panels, the target rows, the icon rows, the figures' state
// pictures, the turn strip), and the two live reports (a fighter changing place, the turn order really
// changing) are compared only when a battle hook has fired.
// =====================================================================================================
tba_TurnProgress = Type.resolveClass("timegame.ui.TurnProgress");
tba_counterClasses = [Type.resolveClass("timegame.ui.BattleCurrencyIcon"), Type.resolveClass("timegame.actors.character.DruidAffinityList"), Type.resolveClass("timegame.actors.character.WitchReagentList")];
tba_rowWords = ["top", "middle", "bottom"];
tba_ordWords = ["", "", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"];
tba_reportOrder = 1;      // setting turn_order_reports: 0 off, 1 the new place, 2 how many places

// (fix/banner-hide, 2026-12-23) why exists as well as visible: the game hides a chrome by its kill (FlxBasic.kill, vtable
// 0x108), which clears exists and leaves visible set. The banner's hide is one (displaySkillName's closure L3700 and
// displayCustomName's L3720, the same kill), and so is the action menu's at three places with no takeFocus first
// (initBattleScript L2257, handleChainedBattle L3904, handlePostBattle L3924; hideActionChrome takes the focus, L1353, before
// its kill). Every showing revives the chrome first (the review of fix/banner-hide). battle.hx's banner reads this test;
// journal.hx tba_dvMenu keeps it inline, since the offline delivery test loads journal.hx alone
tba_shown = function(o) { o != null && Reflect.field(o, "exists") != false && Reflect.field(o, "visible") != false; };
// a fighter the battlefield shows: not an empty slot, not gone. (The figure's isHidden flag is not a test: the
// game sets it while it fades a back-row fighter during another's animation, and no encounter keeps a fighter
// hidden once the battle screen is up, checked live 2026-12-01.)
tba_onField = function(c) {
  var sp = c == null ? null : Reflect.field(c, "_sprite");
  c != null && c.isDummy != true && c.isDead != true && sp != null;
};
// the bleed-out count the game draws on a downed fighter's figure, or ""
tba_bleedText = function(c) {
  var sp = c == null ? null : Reflect.field(c, "_sprite"); var bc = sp == null ? null : Reflect.field(sp, "bleedCounter"); var r = "";
  if (c != null && c.isDowned == true && tba_shown(bc)) { r = tba_trim(tba_lt(bc)); if (r == "" && Reflect.field(bc, "text") != null && !Std.is(Reflect.field(bc, "text"), tba_FlxText)) r = tba_trim(Std.string(bc.text)); }
  r;
};
// (perf stage 6, tba_jr: tba_teamOf is copied in the dll, src\jreads.cpp Reads::team_of, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
// (perf/look-checks-native step 17) src\jsync.cpp depart_quiet compares the sides as last looked with the reads family's copy
// (jreads.cpp Reads::team_of, through Reads::unit_side; its pin above covers both)
tba_teamOf = function(b, c) { b.team1.indexOf(c) >= 0 ? 1 : (b.team2.indexOf(c) >= 0 ? 2 : 0); };
// the side (tba_teamOf: 1 the party, 2 the enemies) whose own effect list l is (a unit's party's battleEffects), or 0 when
// no unit's party holds it. By team membership: a side's list can have no party, which tba_fxWho calls "someone" (the
// 12-13 play logs' "All enemies gain Power Ballad"). A list found is kept for the battle (journal_effects.hx tba_jeSide,
// journal_pictures.hx, links.hx tba_bondSideName)
tba_sideLB = null; tba_sideLL = []; tba_sideLS = [];
tba_sideOfList = function(l) {
  var sd = 0; var b = Reg.getBattleState();
  if (b != null && l != null) {
    if (b != tba_sideLB) { tba_sideLB = b; tba_sideLL = []; tba_sideLS = []; }
    var i = tba_sideLL.indexOf(l);
    if (i >= 0) sd = tba_sideLS[i];
    else {
      for (c in tba_fighters(b)) if (sd == 0) { var pp = Reflect.field(c, "party"); if (pp != null && Reflect.field(pp, "battleEffects") == l) sd = tba_teamOf(b, c); }
      if (sd != 0) { tba_sideLL.push(l); tba_sideLS.push(sd); }
    }
  }
  sd;
};
// the fighter standing at a place of a side (0 to 5, a summon's 6 to 11), or null.
// (2026-12-07, item 48, owner: "Immortal is showing as empty.") The battle after the Immortal's Replacement,
// 2 said "empty, front row" while Tab, the targets and the map's 1 to 6 all found Javed there. The lookup took the first
// fighter of the side's list at that place, and the quick line says "empty" only for none or one not on the field: so
// either a fighter off the field (the one that died, or one with no figure) stood first at his place, or none had his
// place (read from the code; which of the two was not seen). One on the field is now taken first. Failing any, the game's
// own lookup, the one the battle status screen moves by (Party.getPosition, BattleStatusState.validateSelection L404:
// it matches partyPosition or realPartyPosition), when it gives a fighter on the field whose place is this one or none.
// Only then a fighter that is not on the field (so an empty place still reads "empty").
tba_atSlot = function(team, slot) {
  var r = null; var any = null;
  if (team != null) for (c in team) if (c != null && c.isDummy != true && c.partyPosition == slot) { if (any == null) any = c; if (r == null && tba_onField(c)) r = c; }
  if (r == null && team != null && slot != null && slot >= 0 && slot < 6) {
    var pp = null; for (c in team) if (pp == null && c != null && c.isDummy != true) pp = Reflect.field(c, "party");
    var g = pp == null || Reflect.field(pp, "getPosition") == null ? null : pp.getPosition(slot);
    if (g != null && g.isDummy != true && tba_onField(g) && (g.partyPosition == slot || tba_placeOf(g.partyPosition) < 0)) r = g;
  }
  if (r == null) r = any;
  r;
};
tba_slotWord = function(p) { (p < 3 ? "front " : "back ") + tba_rowWords[p % 3]; };
// FRONT AND BACK (owner, 2026-12-06, batch items 16, 18 and 32): a place's column in the mod's two short forms, said
// whatever place_words says. Places 0 to 2 are the front row and 3 to 5 the back row, each top to bottom (the same
// numbers on both sides: the front row is the column nearest the middle). A summon's place, 6 to 11, takes its host's
// column (its place minus 6). tba_fbWord is "front" or "back" (target lines, the battle status screen, and since
// 2026-12-07 the quick checks and the map's 1 to 6, which had said "front row" or "back row" last); "" for anything else.
tba_placeOf = function(p) { var r = -1; if (p != null && p >= 0 && p < 6) r = p; else if (p != null && p >= 6 && p < 12) r = p - 6; r; };
tba_fbWord = function(p) { var q = tba_placeOf(p); q < 0 ? "" : (q < 3 ? "front" : "back"); };
// (2026-12-07) a place as every target line says it after the name, one rule for the single target, a multi-target
// unit and the battle status screen: its column, "front" or "back", or with place_words on its place word, "front top",
// which holds the column (a summon's, its host's); "" for anything else
tba_spotWord = function(p) { var q = tba_placeOf(p); q < 0 ? "" : (tba_placeWords ? tba_slotWord(q) : tba_fbWord(q)); };
// where a fighter stands, in the words of the screen's layout: slots 0 to 2 are the front row from the top,
// 3 to 5 the back row from the top; a summon in 6 to 11 stands beside the fighter in its slot minus 6
tba_posWord = function(b, c) {
  var p = c.partyPosition; var r = "";
  if (p != null && p >= 0 && p < 6) r = tba_slotWord(p);
  else if (p != null && p >= 6 && p < 12) {
    var host = tba_atSlot(tba_teamOf(b, c) == 2 ? b.team2 : b.team1, p - 6);
    r = host != null ? "beside " + tba_name(host) : "beside the empty " + tba_slotWord(p - 6) + " place";
  }
  r;
};

// ---- the turn strip as drawn, top to bottom: [fighter, bar percent, the face's health colour, the strip entry]
tba_strip = function(b) {
  var ws = []; var tl = b.turnOrderList;
  if (tl != null) {
    var top = Reflect.field(tl, "members"); if (top == null) top = tba_kids(tl);
    for (g in top) if (g != null) {
      var ms = Reflect.field(g, "members");
      if (ms != null) for (m in ms) if (m != null && Std.is(m, tba_TurnProgress) && tba_shown(m) && m.character != null) ws.push(m);
    }
  }
  ws.sort(function(wa, wb) { wa.y < wb.y ? -1 : (wa.y > wb.y ? 1 : 0); });
  var r = [];
  for (w in ws) {
    var band = "";
    var bg = w.face == null ? null : Reflect.field(w.face, "bg");
    if (bg != null && bg.animation != null && bg.animation.name != null) band = Std.string(bg.animation.name);
    var e = [w.character, w.progressBar == null ? -1 : Math.round(w.progressBar.percent), band, w];
    r.push(e);
  }
  r;
};
// which of a fighter's entries each strip entry is: 1 for its first, 2 for its second
tba_ordinals = function(chars) {
  var r = []; var i = 0;
  while (i < chars.length) { var n = 1; var j = 0; while (j < i) { if (chars[j] == chars[i]) n++; j++; } r.push(n); i++; }
  r;
};

// ---- health as the battle screen shows it for this fighter
tba_healthParts = function(rec, b, c) {
  var side = tba_teamOf(b, c); var p = c.partyPosition; var said = false;
  // a hero's own panel: the numbers
  if (side == 1 && b.nameChromes != null) for (nc in b.nameChromes) if (!said && tba_shown(nc)) {
    var ls = tba_gather(nc, [], 0); var mine = false;
    for (l in ls) if (tba_lt(l) == c.name) mine = true;
    if (mine) { var i = 0; while (i + 1 < ls.length) { var nm = tba_lt(ls[i + 1]); if (nm == "HP" || nm == "MP") { rec.push("value"); rec.push(nm + " " + tba_settled(c, nm, tba_lt(ls[i]))); rec.push(""); said = true; } i += 2; } }
  }
  // the fighter's row in the target list: the HP number when the game shows it there, otherwise the name's colour
  if (!said && p != null && p >= 0 && p < 6) {
    var ch = side == 2 ? b.enemyChrome : b.allyChrome; var o = null;
    if (ch != null && ch.optionList != null) {
      o = ch.optionList[p];
      if (o == null || tba_trim(tba_lt(o)) != tba_trim(Std.string(c.name))) { o = null; for (oo in ch.optionList) if (o == null && tba_trim(tba_lt(oo)) == tba_trim(Std.string(c.name))) o = oo; }
    }
    if (o != null && o.text != null) {
      var hp = null; for (hk in tba_kids(o)) if (hp == null && Std.is(hk, tba_Label) && hk.visible && hk.exists && tba_has(hk)) hp = hk;
      if (hp != null) { rec.push("value"); rec.push(tba_lt(hp)); rec.push(tba_li(hp)); said = true; }
      else { var bw = tba_band(o.text.color); if (bw != "") { rec.push("state"); rec.push(bw); rec.push(""); said = true; } }
    }
  }
  // a fighter with neither (a summon): the colour behind its face on the turn strip, while it has an entry there
  if (!said) for (e in tba_strip(b)) if (!said && e[0] == c && e[2] != "") { rec.push("state"); rec.push("health " + e[2]); rec.push(""); said = true; }
  said;
};
// ---- S07, critical HP as a state. The game shows it: a fighter at critical HP kneels (the figure's "kneel"
// pose, seen live for heroes and enemies alike at a third of HP and below, where Character.isCritical turns
// true). It is said for every fighter the game draws kneeling.
tba_critShown = function(c) {
  var r = false; var b = Reg.getBattleState();
  if (b != null && c != null && c.isDummy != true && c.isDead != true && c.isDowned != true && c.isCritical() == true) {
    // (coordinator ruling, 2026-12-01: the kneel is drawn for every fighter at a third of HP or below, heroes,
    // summons and enemies alike, also for an enemy whose HP shows "???". What the game draws, the mod says: so the
    // test is the game's own condition for the kneel plus a figure that has the kneel to play, never HP numbers.)
    var sp = Reflect.field(c, "_sprite"); var an = sp == null ? null : Reflect.field(sp, "animation");
    if (an != null && an.getByName("kneel") != null) r = true;
  }
  r;
};
// ---- S25, stun build-up. The game draws it: one, two or three stars turn over a stunned fighter's head, more
// stars for a longer stun (seen live: one star at a stun count of 15, two at 40, three at 90). Stun has no build-up:
// Stun damage stuns at once, its counter (damage over max HP, times 250) standing in for the turn bar until it runs out
// (BattleState.handleTurnOrder); the stars show its size. (Sleep does build up, and the game draws it: THE SLEEP TIMER,
// describe.hx; this comment had said nothing was drawn for it, 2026-12-08.) Said when the stars appear or their number rises
// ("Leon stunned, 2 stars"), and when they are gone ("Leon no longer stunned"); a falling number is not said.
// (2026-12-07, item 54) Several units at once are one line, by star count (battle.hx, HELD AND GROUPED).
tba_stunStars = function(c) {
  var n = 0; var sp = c == null ? null : Reflect.field(c, "_sprite"); var ss = sp == null ? null : Reflect.field(sp, "stunStars");
  if (ss != null && tba_shown(ss) && c.isDead != true) for (f in ["star1", "star2", "star3"]) { var st = Reflect.field(ss, f); if (st != null && st.exists == true && st.visible == true) n++; }
  n;
};
// ---- the states the figure itself shows: downed with its bleed-out count, critical, asleep, stunned
tba_stateParts = function(rec, c) {
  var sp = c._sprite; var ai = c.battleAI;
  if (c.isDowned == true) {
    var w = "downed"; var bt = tba_bleedText(c);
    if (bt != "") w += ", bleed out " + bt;
    rec.push("state"); rec.push(w); rec.push("");
  }
  else if (tba_critShown(c)) { rec.push("state"); rec.push("critical"); rec.push(""); }
  // (2026-12-08, S25) asleep by the game's own test; the figure's sleepIcon is the sleep timer's three Z's
  // (CharacterActor.setupSleepSprite), drawn from a third of the timer, so it is said as the timer (describe.hx), never
  // as "asleep" (it had made every unit with one Z lit "asleep")
  if (ai != null && ai.isSleeping() == true) { rec.push("state"); rec.push("asleep"); rec.push(""); }
  var slv = tba_sleepLevel(c); if (slv > 0) { rec.push("state"); rec.push("sleep timer " + slv + " of 3"); rec.push(""); }
  if ((sp != null && tba_shown(sp.stunStars)) || (ai != null && ai.stunCounter > 0)) { var stn = tba_stunStars(c); rec.push("state"); rec.push(stn > 0 ? "stunned, " + stn + (stn == 1 ? " star" : " stars") : "stunned"); rec.push(""); }
  for (mw in tba_mechStates("state", c)) { rec.push("state"); rec.push(mw); rec.push(""); }      // the mechanics table's words for the fighter's states
  0;
};
// ---- the fighter's icon row: one entry per effect behind each icon drawn, [name, turns left or null, the icon's own description]
tba_iconSets = function(c) {
  var r = []; var fx = c.battleEffects; var ic = fx == null ? null : fx.icons;
  if (ic != null && tba_shown(ic) && ic.iconSprites != null) for (sp in ic.iconSprites) if (sp != null && Reflect.field(sp, "exists") != false && sp.descriptionSets != null)      // a long row scrolls and hides pictures for a moment; they still count
    for (ds in sp.descriptionSets) if (ds != null) {
      var nm = ds.skillNames == null ? "" : ds.skillNames.join(", ");
      var fr = Std.string(sp.frameName); var la = tba_linkAlly(c, fr);
      if (nm == "") nm = la != null ? tba_linkWord(fr) : tba_picWords(fr);
      if (la != null) nm += " on " + tba_name(la);      // a link picture: the effect and the ally it ties to, never the places
      var dsc = ds.description == null ? "" : Std.string(ds.description);
      if (tba_trim(dsc) == "" && nm != tba_picWords(fr)) dsc = tba_picWords(fr);      // a picture the game gives no sentence: its own words
      var e = [nm, ds.turns, dsc, sp];
      r.push(e);
    }
  r;
};
// ---- A FIGHTER'S EFFECTS AS THE GAME LISTS THEM (2026-12-07, item 49 (1), the log review's first finding).
// The quick checks (1 to 6, Ctrl+1 to 6), a target's effects, the battle panels' fighter lines and item 29's effect
// lines read the fighter's own effect records, no longer the icon row. The row is a strip of pictures that holds part of
// them at a time: reading it left most effects out and changed with nothing happening (heard: Wensho's ten effects on
// one press of 1, "Zen Trance, Counter" on the next, no event between; and every poison left out of a hero being
// poisoned). It is also why a stack count could land on the wrong effect (the "to check" note on Lydia: "Lydia's Ankh
// x24, Piety x5", then "Piety x5, Lydia's Ankh, Piety x24"): the count read was the number drawn on a picture, which
// counts every record behind it, and a picture standing for two skills gave its whole count to the two names joined.
// The list is built as the battle status screen's Active Effects list builds it (BattleStatusState.handleEffects, read
// in out_s10\BattleStatusState.c and out_s9\condensed), so the quick check, Tab and the targets agree:
// - first "Resist x2" when the fighter holds resist charges (BattleEffects.resists);
// - then every record on the fighter's list of pictures (BattleEffects.iconEffects) that has pictures and is not hidden
//   from it (hiddenCharacters), sorted by the skill's name; records of one skill with the same flag are one row with
//   their count, "Plague x5" (the game compares skill, flag and pictures; the pictures are not compared here);
// - the rows go by kind, each kind in name order (the game's EffectIcons._parseEffectType: a town skill, a party
//   effect, a passive that cannot be dispelled, else a debuff or a buff): for an ally debuffs, buffs, party debuffs,
//   party buffs, town effects, passives; for an enemy (Character.isEnemy) buffs, debuffs, party buffs, party debuffs,
//   town effects, passives. The decompile shows the two orders swapping pairs by isEnemy; which pair is which was read
//   off Tab lines heard (Wensho's for an ally, a Knight's for an enemy). No line heard has a town effect, so its place
//   before the passives is a guess.
// Only that list is read, as both the status screen and the icon row read it (EffectIcons.updateIcons, the same offset
// 0x20, iconEffects by the by-name read): a party effect the screen lists ("Party effect") is on the fighter's own
// list too, so the party's own list (where Command and Bunker have been seen) is not read again, which could count it
// twice. The name is the skill's full name; the status screen shortens a name too long for its row ("Rallying
// Pres."), the mod does not.
// Each row: [the name with its count, the first record's turns left (0 for none), the game's sentence for the effect
// (from the icon its pictures carry, tba_fxDescs, "" when the row shows none of its pictures), the first record].
tba_fxKinds1 = ["debuff", "buff", "party_debuff", "party_buff", "town_debuff", "passive"];
tba_fxKinds2 = ["buff", "debuff", "party_buff", "party_debuff", "town_debuff", "passive"];
// a skill of the Passive type (Skill.isType, which looks through skillTypes)
tba_skPassive = function(sk) {
  var r = Reflect.field(sk, "isPassive") == true; var ts = Reflect.field(sk, "skillTypes");
  if (!r && ts != null) for (t in ts) if (t != null && Std.string(t) == "Passive") r = true;
  r;
};
tba_fxKind = function(e) {
  var sk = e.skill; var r = "";
  if (Reflect.field(sk, "isCity") == true) r = "town_debuff";
  else if (Reflect.field(e, "character") == null) r = Reflect.field(e, "debuff") == true ? "party_debuff" : "party_buff";
  else if (Reflect.field(e, "dispellable") != true && tba_skPassive(sk)) r = "passive";
  else r = Reflect.field(e, "debuff") == true ? "debuff" : "buff";
  r;
};
tba_fxRecs = function(c) {
  var r = []; var fx = c == null ? null : Reflect.field(c, "battleEffects"); var l = fx == null ? null : Reflect.field(fx, "iconEffects");
  if (l != null) for (e in l) if (e != null && e.skill != null && tba_cn(e.skill) != "String" && Reflect.field(e, "icons") != null && r.indexOf(e) < 0) {
    var hc = Reflect.field(e, "hiddenCharacters");
    if (hc == null || hc.indexOf(c) < 0) r.push(e);
  }
  r;
};
// the sentence each skill name's picture carries in the icon row (the row's description sets, the words the game shows
// for the effect under the mouse, with its owner and target filled in): [names, sentences]
tba_fxDescs = function(c) {
  var ns = []; var ds = []; var fx = c == null ? null : Reflect.field(c, "battleEffects"); var ic = fx == null ? null : fx.icons;
  if (ic != null && ic.iconSprites != null) for (sp in ic.iconSprites) if (sp != null && sp.descriptionSets != null) for (d in sp.descriptionSets) if (d != null && d.skillNames != null && d.description != null) {
    var t = tba_trim(Std.string(d.description));
    if (t != "" && t != "null") for (sn in d.skillNames) if (sn != null && ns.indexOf(Std.string(sn)) < 0) { ns.push(Std.string(sn)); ds.push(t); }
  }
  var r = [ns, ds]; r;
};
tba_fxRows = function(c) {
  var rows = []; var fx = c == null ? null : Reflect.field(c, "battleEffects");
  var rs = fx == null ? null : Reflect.field(fx, "resists");
  if (rs != null && rs > 0) { var rr = ["Resist x" + Std.string(rs), 0, "Block one incoming resistable SkillType.Debuff.", null]; rows.push(rr); }
  var recs = tba_fxRecs(c);
  recs.sort(function(ea, eb) { var na = Std.string(ea.skill.get_name()); var nb = Std.string(eb.skill.get_name()); na < nb ? -1 : (na > nb ? 1 : 0); });
  var keys = []; var groups = [];
  for (e in recs) { var k = Std.string(e.skill.get_name()) + "|" + Std.string(Reflect.field(e, "flag")); var at = keys.indexOf(k); if (at < 0) { keys.push(k); var g = [e]; groups.push(g); } else groups[at].push(e); }
  var order = c != null && Reflect.field(c, "isEnemy") == true ? tba_fxKinds2 : tba_fxKinds1;
  var descs = tba_fxDescs(c);
  // (polish item 36, owner 2026-12-10: "Yes they should.") a link names its partners from the holder's side, in place of
  // its name and count: "protecting Lydia, Claire and Wensho" for "Protect x3", "protected by Leon", "Brute A's Dark Bond"
  // (links.hx tba_bondListWords); a name whose records give no bond is said as before
  var bw = [];
  for (kd in order) for (g2 in groups) if (tba_fxKind(g2[0]) == kd) {
    var nm = Std.string(g2[0].skill.get_name()); var dt = Reflect.field(g2[0], "durationTurns"); var di = descs[0].indexOf(nm);
    var lw = tba_bondIs(nm) ? tba_bondListWords(c, nm) : "";
    var row = [lw != "" ? lw : (g2.length > 1 ? nm + " x" + g2.length : nm), dt == null ? 0 : dt, di < 0 ? "" : descs[1][di], g2[0]];
    if (lw == "" || bw.indexOf(nm) < 0) rows.push(row);
    if (lw != "") bw.push(nm);
  }
  rows;
};
// the names alone, as the short lines say them: "Plague x5, Rallying Presence, Counter". (Live run of batch 3, bug 1:
// this was tba_fxNames, the name battle.hx has long given its effect tracker's lists, `tba_fxNames = []` at load and at
// every battle's start; battle.hx loads first and reset it at each battle, so from the first battle on every quick
// check, a target's effects and the panels' fighter line had no effects. A name of its own now, checked unique across
// every reader file.)
tba_fxRowNames = function(c) { var r = []; for (w in tba_fxRows(c)) r.push(w[0]); r; };
// a name as the status screen's Active Effects list draws it ("Rallying Pres.", "Rallying Pres. x2"), with the skill's
// full name in place of the short one it was given to fit the row (the same words as tba_fxRows); anything else as it is.
// (2026-12-11, item 53) The effect's box beside the list draws the short name too, before its source ("Snk Bite Coat
// (from Iana)"): said "Snake Bite Coating (from Iana)".
tba_fxFull = function(c, t) {
  var r = t;
  for (e in tba_fxRecs(c)) if (r == t) {
    var sn = Std.string(e.skill.get_shortName()); var fn = Std.string(e.skill.get_name());
    if (sn != fn && sn != "" && sn != "null" && fn != "" && fn != "null" && (t == sn || StringTools.startsWith(t, sn + " x") || StringTools.startsWith(t, sn + " ("))) r = fn + t.substr(sn.length);
  }
  r;
};
// ---- class counters: the small picture and number some heroes show beside the figure while it is highlighted
// (the Druid's and the Witch's lists too). Spoken only while the game is showing them.
tba_ctrSprites = []; tba_ctrFields = [];
tba_picWord = function(o) {
  var fn = o == null ? null : Reflect.field(o, "frameName");
  if (fn == null && o != null && o.animation != null) fn = o.animation.frameName;
  if (fn == null && o != null && o.animation != null) fn = o.animation.name;
  var r = fn == null ? "" : Std.string(fn);
  r = StringTools.replace(StringTools.replace(StringTools.replace(r, ".png", ""), "_icon", ""), "_", " ");
  tba_trim(r);
};
tba_counterInReview = true;      // setting class_counters
// the words of one counter widget: its picture's name and its number, as the widget holds them ("honor 3")
tba_widgetWords = function(w) {
  var r = []; var pics = []; var nums = [];
  var ic = Reflect.field(w, "icon"); var ct = Reflect.field(w, "count");
  if (ic != null && ct != null && Std.is(ct, tba_FlxText)) { pics.push(tba_picWord(ic)); nums.push(tba_trim(Std.string(ct.text))); }
  else {
    var ms = Reflect.field(w, "members"); if (ms == null) ms = tba_kids(w);
    if (ms != null) for (m in ms) if (m != null) { if (Std.is(m, tba_FlxText)) nums.push(tba_trim(Std.string(m.text))); else if (Reflect.field(m, "animation") != null) pics.push(tba_picWord(m)); }
  }
  var i = 0;
  while (i < nums.length) { var nw = nums[i]; if (nw.charAt(0) == "x") nw = nw.substr(1); if (nw != "") r.push((i < pics.length && pics[i] != "" ? tba_mechCounter(pics[i]) + " " : "") + nw); i++; }
  r;
};
// a hero's counter widgets, found once per figure among the figure's own fields
tba_counterWidgets = function(c) {
  var r = []; var sp = c == null ? null : Reflect.field(c, "_sprite");
  if (sp != null) {
    var at = tba_ctrSprites.indexOf(sp);
    if (at < 0) {
      var names = [];
      for (f in Type.getInstanceFields(Type.getClass(sp))) { var v = Reflect.field(sp, f); if (v != null) for (k in tba_counterClasses) if (k != null && Std.is(v, k)) names.push(f); }
      tba_ctrSprites.push(sp); tba_ctrFields.push(names); at = tba_ctrSprites.length - 1;
    }
    for (f in tba_ctrFields[at]) { var w = Reflect.field(sp, f); if (w != null) r.push(w); }
  }
  r;
};
// Where the game shows a counter (established live with the Knight and the Fire Mage): beside the hero's
// figure, in the battle screen's own drawing list, only while that hero is highlighted (its own turn, or aimed
// at) AND the count is above zero; the number is refreshed only then. The mod says it whenever asked (owner
// ruling). While it is drawn the number is the one on screen. While it is not drawn: the number of the hero's
// effect records that carry the counter's name (the game's own source for these counters) when there are any;
// "no honor" for the hero whose turn it is (highlighted, and the game draws none); otherwise what the counter
// said when it was last shown.
tba_normName = function(t) { StringTools.replace(StringTools.replace(Std.string(t).toLowerCase(), " ", ""), "_", ""); };
tba_ctrLastObjs = []; tba_ctrLastWords = [];
tba_counterWords = function(b, c) {
  var r = [];
  if (tba_counterInReview) for (w in tba_counterWidgets(c)) {
    var words = tba_widgetWords(w); var res = words;
    if (!tba_groupHas(b, w, 3)) {
      var ic = Reflect.field(w, "icon"); var pic = ic == null ? "" : tba_picWord(ic); var n = 0;
      if (pic != "" && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && (tba_normName(Reflect.field(e, "id")) == tba_normName(pic) || tba_normName(e.skill.get_name()) == tba_normName(pic))) n++;
      var la = tba_ctrLastObjs.indexOf(w);
      if (n > 0) res = [tba_mechCounter(pic) + " " + n];
      else if (pic != "" && (c == b.selectedCharacter || la < 0)) res = ["no " + tba_mechCounter(pic)];
      else if (la >= 0) res = tba_ctrLastWords[la];
    }
    var li = tba_ctrLastObjs.indexOf(w);
    if (c == b.selectedCharacter || tba_groupHas(b, w, 3)) { if (li < 0) { tba_ctrLastObjs.push(w); tba_ctrLastWords.push(res); } else tba_ctrLastWords[li] = res; }
    for (x in res) r.push(x);
  }
  r;
};
// a counter the game has just updated: said when its words changed since they were last said or seen
tba_ctrSeenObjs = []; tba_ctrSeenWords = []; tba_ctrPending = []; tba_ctrHeld = [];
tba_counterEvent = function(b, w) {
  var words = tba_widgetWords(w).join(", "); var at = tba_ctrSeenObjs.indexOf(w);
  var owner = Reflect.field(w, "character");
  if (owner == null) for (c in tba_fighters(b)) if (tba_counterWidgets(c).indexOf(w) >= 0) owner = c;
  if (at < 0) { tba_ctrSeenObjs.push(w); tba_ctrSeenWords.push(words); }
  else if (tba_ctrSeenWords[at] != words) {
    var before = tba_ctrSeenWords[at]; tba_ctrSeenWords[at] = words;
    if (tba_counterInReview && words != "") {
      // the mechanics table's "counter" point (a cause after the count: "Heroism 3, an ally downed"), keyed by the picture
      var ic = Reflect.field(w, "icon"); var pw = ic == null ? "" : tba_picWord(ic);
      var ln = tba_mechRun("counter", tba_mech("counter:" + pw), {who: owner, text: words, before: before, name: pw}, (owner == null ? "" : tba_name(owner) + ": ") + words);
      if (ln != "") tba_ctrPending.push([owner, ln]);
    }
  }
  0;
};
tba_counterNote = function(c) { for (w in tba_counterWidgets(c)) { var at = tba_ctrSeenObjs.indexOf(w); var words = tba_widgetWords(w).join(", "); if (at < 0) { tba_ctrSeenObjs.push(w); tba_ctrSeenWords.push(words); } else tba_ctrSeenWords[at] = words; } 0; };


// ---- THE QUICK CHECKS (Q7-KEYS, owner rulings of 2026-12-01). In battle, 1 to 6 read the allies' places and
// Ctrl+1 to Ctrl+6 the enemies', from wherever focus sits, without moving it: one composed line per place, the
// name, HP and MP as drawn, the states the figure shows (critical among them), the summon beside it, the class
// counter and the effect names; an empty place is "empty".
// BY ROW (owner, 2026-12-06, batch item 16: "1-3 should be front row top to bottom. Ctrl+1-3 should be enemy front
// row ... top to bottom. Back rows working same way on 4-6."): on both sides 1 to 3 are the front row (places 0 to 2,
// the column nearest the middle) and 4 to 6 the back row (places 3 to 5), each top to bottom. The allies were already
// so; the enemies had been numbered in the status grid's visual order, left to right across the screen, so Ctrl+1 to
// 3 had been their back row at the screen's left edge ([3, 4, 5, 0, 1, 2] until 2026-12-06). The numbers now match the
// target list's "N of 6" and the battle status screen's slots.
// THE ROW (owner, 2026-12-07, approved for batch3/status: "Front and back suffice I think for now"): every quick line
// gives its row right after the name as a bare "front" or "back", an empty place too, whatever place_words says, and
// no number (the key is the number): "Iana, front, HP 681/681, MP 325/325, with Cana, effects: Scout's Flag", "empty,
// back", a downed unit "Javed, front, HP 0/780, MP 321/321, downed, bleed out 0". Until then (batch item 16) the row
// came last, "..., front row". A summon is never a quick line's own unit (the keys read places 0 to 5); it is named on
// its host's line ("with Cana"), unchanged.
tba_qcSlots = [[0, 1, 2, 3, 4, 5], [0, 1, 2, 3, 4, 5]];
// HP and MP as drawn: a hero's own panel (the numbers it shows, settled); an enemy's as the battle status screen's
// box draws them, the numbers where the game lets the party see them (BattleAI.canViewStatus: Scan, Targeting
// Systems) and "???" where it does not
tba_qcHealth = function(rec, b, c) {
  if (tba_teamOf(b, c) == 1) tba_healthParts(rec, b, c);
  else {
    var ai = c.battleAI; var see = false;
    try { see = ai != null && ai.canViewStatus() == true; } catch (e:Dynamic) { see = false; }
    var hp = see ? Std.string(Math.round(c.hp)) + "/" + Std.string(Math.round(c.maxHP())) : "???/???";
    var mp = see ? Std.string(Math.round(c.mp)) + "/" + Std.string(Math.round(c.maxMP())) : "???/???";
    rec.push("value"); rec.push("HP " + hp); rec.push("");
    rec.push("value"); rec.push("MP " + mp); rec.push("");
  }
  0;
};
tba_quickLine = function(b, side, n) {
  var slot = tba_qcSlots[side == 2 ? 1 : 0][n - 1]; var team = side == 2 ? b.team2 : b.team1;
  var c = tba_atSlot(team, slot); var rec = ["I", "review"];
  var none = c == null || !tba_onField(c);
  rec.push("label"); rec.push(none ? "empty" : tba_name(c)); rec.push("");
  rec.push("state"); rec.push(tba_fbWord(slot)); rec.push("");      // the row, right after the name, always (2026-12-07)
  if (!none) {
    tba_qcHealth(rec, b, c);
    tba_stateParts(rec, c);
    for (sw in tba_summonWords(b, c)) { rec.push("state"); rec.push(sw); rec.push(""); }
    // the class counter: a hero's always (owner ruling); an enemy's (a husk) only while the game draws it
    var cws = side == 1 ? tba_counterWords(b, c) : [];
    if (side == 2) for (w2 in tba_counterWidgets(c)) if (tba_groupHas(b, w2, 3)) for (x in tba_widgetWords(w2)) cws.push(x);
    for (cw in cws) { rec.push("state"); rec.push(cw); rec.push(""); }
    // (2026-12-07, item 49 (1)) the effects as the battle status screen lists them, from the records (tba_fxRows), not
    // the pictures the icon row happens to hold: the same names and counts as Tab says for the fighter
    var en = tba_fxRowNames(c); if (en.length > 0) { rec.push("state"); rec.push("effects: " + en.join(", ")); rec.push(""); }
  }
  var out = [rec]; out;
};
// Ctrl+Shift+T (and the pad's left stick click): the whole turn order as the strip draws it, top to bottom, the names
// only (owner ruling, about 11:40; until 2026-12-06 this was T)
tba_orderLine = function(b) {
  var s = tba_strip(b); var names = [];
  for (e in s) names.push(tba_name(e[0]));
  names.length == 0 ? [["I", "key", "word", "No turn order shown", ""]] : [["I", "review", "text", names.join(", "), ""]];
};
// ---- THE TURN ORDER AS A LIST TO STEP THROUGH (owner, 2026-12-06, items 7 and 9 of the batch). T says the next entry
// of the turn strip, Shift+T the entry before. Each step says what the strip draws for that entry: the fighter's name,
// which of its turns the entry is when it is not its first, the turn bar's percent (tba_strip's second field, never
// spoken before), and the entry's place among those drawn. The words are made in one place, tba_tsParts.
// Where it starts: the first press after a turn starts says the top entry, whichever key it is. The step starts again
// when the game records a new turn (BattleState.addTurn, as Character.handleTurnStart begins it: the last entry of the
// battle's turn list is another one), so it is tied to that event, never to a time; a new battle starts it again too.
// The ends: no wrapping; at the top or the bottom a press says the same entry again (the edge repeat ruling,
// 2026-12-03). The step keeps its place, not its fighter: if a skill moves the order within the turn, the same place
// says whoever the strip now draws there.
tba_tsAt = -1; tba_tsB = null; tba_tsMark = null; tba_tsLen = -1;
// THE STEP'S WORDS: "Iana, 91 percent, 2 of 8"; a fighter's second entry "Iana, second turn, 40 percent, 5 of 8"; an
// entry drawn with no bar leaves the percent out
tba_tsParts = function(rec, c, nth, pct, at, n) {
  rec.push("label"); rec.push(tba_name(c)); rec.push("");
  if (nth > 1) { rec.push("state"); rec.push(nth < tba_ordWords.length ? tba_ordWords[nth] + " turn" : "turn " + nth); rec.push(""); }
  if (pct != null && pct >= 0) { rec.push("state"); rec.push(Std.string(pct) + " percent"); rec.push(""); }
  rec.push("state"); rec.push(Std.string(at) + " of " + Std.string(n)); rec.push("");
  rec;
};
tba_turnStep = function(b, forward) {
  var s = tba_strip(b); var n = s.length; var r = [];
  var len = b.battleTurns == null ? 0 : b.battleTurns.length;
  var mark = len > 0 ? b.battleTurns[len - 1] : null;
  if (b != tba_tsB || mark != tba_tsMark || len != tba_tsLen) { tba_tsB = b; tba_tsMark = mark; tba_tsLen = len; tba_tsAt = -1; }
  if (n == 0) r.push(["I", "key", "word", "No turn order shown", ""]);
  else {
    var at = tba_tsAt < 0 ? 0 : (forward ? tba_tsAt + 1 : tba_tsAt - 1);
    if (at >= n) at = n - 1;
    if (at < 0) at = 0;
    tba_tsAt = at;
    var chars = []; for (e in s) chars.push(e[0]);
    var ords = tba_ordinals(chars); var ent = s[at];
    r.push(tba_tsParts(["I", "review"], ent[0], ords[at], ent[1], at + 1, n));
  }
  r;
};

// ---- live report: the turn order really changing. Looked at only while a fighter's turn is under way (the strip
// is settled then; between turns the game redraws it every frame). The strip is compared with the one remembered
// from the last look: one turn on, the old head is gone and everyone else should follow in the same order. What
// is compared is each fighter's entries by which of its turns they are, never the bare places, so a free turn
// put in at the head, a fighter leaving, or a new last entry is not a move. The last place is ignored.
tba_toPending = ""; 
// THE REPORT AT A HERO'S TURN (2026-12-07, item 49 (7), owner rule: same event, same lines). A report made as
// a turn starts in which the player will choose (a hero of the party, not a summon, not on auto battle, under the
// player's control: the turn's line comes with its menu) waits for that turn's line and is said inside it, whatever
// the game does first: "Claire heals 17, Life Support System." then "Claire's turn. HP 1102/1251, MP 209/217, Armor
// form. Wensho forward to 2." Until now any record flushed it as a line of its own, so a hero with a heal or an
// automatic skill at its turn's start heard it alone before the heal ("Lydia back to 3." "Claire heals 17, ...") and
// everyone else heard it in the turn line. Every other report is said at once. A held report whose turn passes with no
// menu after all (a hero downed by a tick at its turn's start) is said alone as the turn passes (battle.hx
// tba_syncBattle); at the battle's end it is dropped, its turn never coming (the end is the battle decided, item 49 (12):
// a side with nobody standing, battle.hx tba_battleDecided).
tba_menuDue = function(b, sel) {
  var r = sel != null && tba_teamOf(b, sel) == 1 && sel.isSummoned != true && Reflect.field(sel, "isCPU") != true;
  var ai = r ? Reflect.field(sel, "battleAI") : null;
  if (ai != null) { var ctl = true; try { ctl = ai.canControl(); } catch (e:Dynamic) { ctl = true; } if (ctl == false) r = false; }
  r;
};
tba_orderFlush = function(out) { if (tba_toPending != "") { tba_cline(out, tba_toPending); tba_toPending = ""; } 0; };

// Place words ("front top") are off by the owner's ruling 3 unless the setting place_words is on: a move is then
// "Quinn and Zeke swap places" or "Quinn moves". The game putting the formation back after a won battle is not
// a move in the fight and is not said.
tba_placeWords = false;

"tba ok"
