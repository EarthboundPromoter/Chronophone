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
// its place only with place_words on; HP and MP as the screen's box shows them ("???" as shown; setting
// hp_on_highlight); the states its figure shows (downed with the drawn bleed-out count, asleep, stunned); the
// summon standing beside it, or the drone it launched; its class counter; and the names of the effects the
// screen lists for it. An empty place is "empty slot". The rest of the box (class, attributes, defences) and each
// effect's turns are the panel review's (Home and End). After the game's own first cancel, which takes the cursor
// back to the acting fighter, the line starts "back to".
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
      parts.push("label"); parts.push("empty slot"); parts.push("");
      if (tba_placeWords && idx != null && idx >= 0 && idx < 6) { parts.push("state"); parts.push(tba_slotWord(idx)); parts.push(""); }
    } else {
      parts.push("label"); parts.push(tba_name(ch)); parts.push("");
      if (tba_placeWords && ch.partyPosition != null && ch.partyPosition >= 0 && ch.partyPosition < 6) { parts.push("state"); parts.push(tba_slotWord(ch.partyPosition)); parts.push(""); }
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
    }
    var bk = parts.join("|") + "|" + key;
    if (tba_stBack && ch.isDummy != true) parts[1] = "back to " + parts[1];
    r = [ch, [], -1, 0, null, null, tba_stPre.concat(parts), null, bk];
    tba_stPre = []; tba_stBack = false;      // (said with this move only)
  }
  r;
});
// the Active Effects list's rows as the screen draws them: the name ("Demon Shield x2"), or with full true the name,
// its turn text ("1 turn", "Party effect", an infinity sign as "infinite turns") and " - not dispellable"
tba_stEffectRows = function(st, full) {
  var fx = st._effectChrome; var r = [];
  if (fx != null && fx.exists && fx.optionList != null) for (o in fx.optionList) {
    var nm = tba_trim(tba_lt(o));
    if (nm != "") {
      if (full) { var t = nm; for (k in tba_gather(o, [], 1)) if (k != o) { var kt = tba_trim(tba_ltx(k)); if (kt != "" && kt != nm) t += ", " + (kt == "infinite" ? "infinite turns" : StringTools.replace(kt, " - ", ", ")); } r.push(t); }
      else r.push(nm);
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
tba_bleedObjs = []; tba_bleedSaid = [];
// (Q7-6) a downed fighter who stands again with no revive record: ICU revives by its effect's end and writes none
// (heard: "Leon loses ICU." then "Leon gains a free turn, ICU.", and nothing for his rising, which the game draws).
// Said "Leon revived", with the effect he lost in the three seconds before as the cause ("Leon revived, ICU").
tba_downSeen = []; tba_riseSaid = []; tba_lostRing = []; tba_riseB = null; tba_risePend = [];
tba_riseCheck = function(out, b) {
  if (tba_riseB != b) { tba_riseB = b; tba_downSeen = []; tba_riseSaid = []; tba_lostRing = []; tba_risePend = []; for (c in tba_fighters(b)) if (c.isDowned == true) tba_downSeen.push(c); }
  else {
    var now = FlxG.game.ticks; var keep = []; var fs = tba_fighters(b);
    for (c in tba_downSeen) {
      if (c.isDowned == true && c.isDead != true && fs.indexOf(c) >= 0) keep.push(c);
      else if (c.isDead != true && c.isDowned != true && fs.indexOf(c) >= 0) tba_risePend.push([c, now]);
    }
    for (c in fs) if (c.isDowned == true && c.isDead != true && keep.indexOf(c) < 0) keep.push(c);
    tba_downSeen = keep;
    // (held 0.6 s: a revive record that comes a frame late says it instead)
    var pk = [];
    for (rp in tba_risePend) {
      var c2 = rp[0]; var said = false; for (rs in tba_riseSaid) if (rs[1] == c2 && rs[0] >= rp[1] - 1000) said = true;
      if (said || c2.isDead == true || c2.isDowned == true) { }
      else if (now - rp[1] < 600) pk.push(rp);
      else {
        var rc = ""; for (lr in tba_lostRing) if (lr[1] == c2 && rp[1] - lr[0] < 3000) rc = ", " + tba_mechCause(tba_mech(lr[2]), lr[2]);
        // S39 (Q7-6): the Immortal's Replacement and the Secret Service's Faceless put the same fighter back at full HP
        // after a death (no death, revive or join record; seen live): "Javed replaced, Replacement"
        var rpw = tba_entryOn(c2, "replaces", false);
        tba_riseSaid.push([now, c2]); tba_cline(out, tba_mechRecord("revived", c2, null, rpw != "" ? tba_name(c2) + " replaced, " + rpw : tba_name(c2) + " revived" + rc));
      }
    }
    tba_risePend = pk;
    if (tba_riseSaid.length > 12) tba_riseSaid = tba_riseSaid.slice(tba_riseSaid.length - 12);
  }
  0;
};
// a drawn bleed-out count that changed: said as it changes
tba_bleedCheck = function(out, b) {
  for (c in tba_fighters(b)) {
    var t = tba_bleedText(c); var at = tba_bleedObjs.indexOf(c);
    if (at < 0) { if (t != "") { tba_bleedObjs.push(c); tba_bleedSaid.push(t); tba_endLines.push(tba_name(c) + ": bleed out " + t); } }
    else if (tba_bleedSaid[at] != t) { tba_bleedSaid[at] = t; if (t != "") tba_endLines.push(tba_name(c) + ": bleed out " + t); }
  }
  0;
};
tba_teamOf = function(b, c) { b.team1.indexOf(c) >= 0 ? 1 : (b.team2.indexOf(c) >= 0 ? 2 : 0); };
tba_atSlot = function(team, slot) { var r = null; for (c in team) if (r == null && c != null && c.isDummy != true && c.partyPosition == slot) r = c; r; };
tba_slotWord = function(p) { (p < 3 ? "front " : "back ") + tba_rowWords[p % 3]; };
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
// one side's fighters in review order: front row top to bottom, then back row, each summon after the fighter it stands beside
tba_fieldList = function(b, side) {
  var r = []; var team = side == 2 ? b.team2 : b.team1; var order = [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 11];
  for (s in order) { var c = tba_atSlot(team, s); if (c != null && tba_onField(c)) r.push(c); }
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
// the change is said once, after the number that caused it: "Wensho critical", "Wensho no longer critical"
tba_critWho = [];
tba_critCheck = function(out, b) {
  if (b.postBattle == true) tba_critWho = [];
  else {
    var now = [];
    for (c in tba_fighters(b)) if (tba_critShown(c)) now.push(c);
    if (tba_verbosity >= 2) {
      for (c in now) if (tba_critWho.indexOf(c) < 0) tba_cline(out, tba_name(c) + " critical");
      for (c in tba_critWho) if (now.indexOf(c) < 0 && c.isDead != true && c.isDowned != true && c.isCritical() != true && tba_fighters(b).indexOf(c) >= 0) tba_cline(out, tba_name(c) + " no longer critical");
    }
    tba_critWho = now;
  }
  0;
};
// ---- S25, stun build-up. The game draws it: one, two or three stars turn over a stunned fighter's head, more
// stars for a longer stun (seen live: one star at a stun count of 15, two at 40, three at 90). The stars are the
// only meter there is; nothing is drawn for sleep building up. Said when the stars appear or their number rises
// ("Leon stunned, 2 stars"), and when they are gone ("Leon no longer stunned"); a falling number is not said.
tba_stunStars = function(c) {
  var n = 0; var sp = c == null ? null : Reflect.field(c, "_sprite"); var ss = sp == null ? null : Reflect.field(sp, "stunStars");
  if (ss != null && tba_shown(ss) && c.isDead != true) for (f in ["star1", "star2", "star3"]) { var st = Reflect.field(ss, f); if (st != null && st.exists == true && st.visible == true) n++; }
  n;
};
tba_stunWho = []; tba_stunN = []; tba_stunDue = [];      // tba_stunDue: [fighter, ticks] a change waiting a quarter second, so the Stun number that caused it is said first
tba_stunCheck = function(out, b) {
  if (b.postBattle == true) { tba_stunWho = []; tba_stunN = []; tba_stunDue = []; }
  else {
    var now = FlxG.game.ticks;
    for (c in tba_fighters(b)) {
      var n = tba_stunStars(c); var at = tba_stunWho.indexOf(c);
      if (at < 0) { tba_stunWho.push(c); tba_stunN.push(0); at = tba_stunWho.length - 1; }
      var due = -1; var di = 0; while (di < tba_stunDue.length) { if (tba_stunDue[di][0] == c) due = di; di++; }
      if (n == tba_stunN[at]) { if (due >= 0) tba_stunDue.splice(due, 1); }
      else if (due < 0) tba_stunDue.push([c, now]);
      else if (now - tba_stunDue[due][1] >= 250) {
        if (tba_verbosity >= 2) {
          if (n > tba_stunN[at]) tba_cline(out, tba_name(c) + " stunned, " + n + (n == 1 ? " star" : " stars"));
          else if (n == 0 && c.isDead != true && c.isDowned != true) tba_cline(out, tba_name(c) + " no longer stunned");
        }
        tba_stunN[at] = n; tba_stunDue.splice(due, 1);
      }
    }
    if (tba_stunDue.length > 0) out.push(["C", "resync", "6"]);
  }
  0;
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
  if ((sp != null && tba_shown(sp.sleepIcon)) || (ai != null && ai.isSleeping() == true)) { rec.push("state"); rec.push("asleep"); rec.push(""); }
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
// the stack number an effect picture draws on itself (a label among its children), or ""
tba_iconNum = function(sp) { var r = ""; for (k in tba_kids(sp)) if (r == "" && Std.is(k, tba_Label) && tba_shown(k)) r = tba_trim(tba_lt(k)); r; };
// the effect names for the short line: a name once, with a count when one icon carries it several times
tba_effectNames = function(sets) {
  var names = []; var counts = []; var icons = [];
  for (s in sets) {
    var at = names.indexOf(s[0]);
    if (at < 0) { names.push(s[0]); counts.push(1); icons.push(s[3]); }
    else if (icons[at] == s[3]) counts[at]++;
  }
  // where the picture draws its own stack number, that number is the count
  var ni = 0; while (ni < names.length) { var dn = Std.parseInt(tba_iconNum(icons[ni])); if (dn != null && dn > 0) counts[ni] = dn; ni++; }
  var r = []; var i = 0;
  while (i < names.length) { r.push(counts[i] > 1 ? names[i] + " x" + counts[i] : names[i]); i++; }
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

// ---- one fighter's review line. Short: name, place, health, states, effect names, counters. Full: the same
// with each icon's own description and turns left in place of the bare names.
tba_fighterParts = function(rec, b, c, full) {
  rec.push("label"); rec.push(tba_name(c)); rec.push("");
  // the place in the formation only with place_words on (owner ruling 3); a summon's "beside Iana" names its host and stays
  var pw = tba_posWord(b, c); if (!tba_placeWords && c.partyPosition != null && c.partyPosition < 6) pw = "";
  if (pw != "") { rec.push("state"); rec.push(pw); rec.push(""); }
  tba_healthParts(rec, b, c);
  tba_stateParts(rec, c);
  for (cw in tba_counterWords(b, c)) { rec.push("state"); rec.push(cw); rec.push(""); }
  var sets = tba_iconSets(c);
  if (!full) { var en = tba_effectNames(sets); if (en.length > 0) { rec.push("state"); rec.push("effects: " + en.join(", ")); rec.push(""); } }
  else if (sets.length == 0) { rec.push("state"); rec.push("no effects"); rec.push(""); }
  else for (s in sets) {
    var t = s[0]; if (s[1] != null && s[1] > 0) t += ", " + s[1] + (s[1] == 1 ? " turn" : " turns");
    rec.push("word"); rec.push(""); rec.push("");
    rec.push("text"); rec.push(t + ": " + s[2]); rec.push("");
  }
  0;
};

// ---- THE QUICK CHECKS (Q7-KEYS, owner rulings of 2026-12-01). In battle, 1 to 6 read the allies' places and
// Ctrl+1 to Ctrl+6 the enemies', from wherever focus sits, without moving it: one composed line per place, the
// name, HP and MP as drawn, the states the figure shows (critical among them), the summon beside it, the class
// counter and the effect names; an empty place is "empty". The places are numbered in the status grid's visual
// order (coordinator default): left to right across the screen, each column top to bottom. The allies stand on
// the right with their front row (places 0 to 2) nearest the middle, so 1 to 3 are the front row and 4 to 6 the
// back row; the enemies stand on the left with their back row (3 to 5) at the edge, so 1 to 3 are the enemy back
// row and 4 to 6 the enemy front row.
tba_qcSlots = [[0, 1, 2, 3, 4, 5], [3, 4, 5, 0, 1, 2]];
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
  if (c == null || !tba_onField(c)) { rec.push("label"); rec.push("empty"); rec.push(""); }
  else {
    rec.push("label"); rec.push(tba_name(c)); rec.push("");
    if (tba_placeWords) { var pw = tba_posWord(b, c); if (pw != "") { rec.push("state"); rec.push(pw); rec.push(""); } }      // setting place_words
    tba_qcHealth(rec, b, c);
    tba_stateParts(rec, c);
    for (sw in tba_summonWords(b, c)) { rec.push("state"); rec.push(sw); rec.push(""); }
    // the class counter: a hero's always (owner ruling); an enemy's (a husk) only while the game draws it
    var cws = side == 1 ? tba_counterWords(b, c) : [];
    if (side == 2) for (w2 in tba_counterWidgets(c)) if (tba_groupHas(b, w2, 3)) for (x in tba_widgetWords(w2)) cws.push(x);
    for (cw in cws) { rec.push("state"); rec.push(cw); rec.push(""); }
    var en = tba_effectNames(tba_iconSets(c)); if (en.length > 0) { rec.push("state"); rec.push("effects: " + en.join(", ")); rec.push(""); }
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
tba_toSnap = null; tba_toMark = -1; tba_toPending = ""; tba_toFree = []; tba_toCauseChars = []; tba_toCauseWords = [];
tba_orderKeys = function(chars, ids) {
  var ords = tba_ordinals(chars); var r = []; var i = 0;
  while (i < chars.length) { var id = ids.indexOf(chars[i]); if (id < 0) { ids.push(chars[i]); id = ids.length - 1; } r.push(id + "#" + ords[i]); i++; }
  r;
};
tba_without = function(keys, id) { var r = []; for (k in keys) if (k.substr(0, k.indexOf("#")) != "" + id) r.push(k); r; };
tba_orderCheck = function(out, b) {
  var sel = b.selectedCharacter;
  if (sel != null && b.postBattle != true) {
    var s = tba_strip(b);
    if (s.length > 1 && s[0][0] == sel) {
      var cur = []; for (e in s) cur.push(e[0]);
      // a new turn since the last look: the head is another fighter, or the same fighter with a new entry in the battle's turn list
      var mark = b.battleTurns.length > 0 ? b.battleTurns[b.battleTurns.length - 1] : null; var line = "";
      var same = tba_toSnap != null && tba_toSnap.length == cur.length; var si = 0;
      if (same) while (si < cur.length) { if (cur[si] != tba_toSnap[si]) same = false; si++; }
      var newTurn = tba_toSnap == null || cur[0] != tba_toSnap[0] || (!same && mark != tba_toMark && mark != null && mark.character == sel);
      // a fighter new to the strip (a drone has no join record) has arrived: placed, not moved, until its first turn (ruling 3d)
      if (tba_toSnap != null) for (c0 in cur) if (c0.isSummoned == true && tba_toSnap.indexOf(c0) < 0 && tba_toJoined.indexOf(c0) < 0) tba_toJoined.push(c0);
      if (tba_toSnap != null && tba_reportOrder > 0 && !same) {
        var exp = tba_toSnap.copy(); var prev = exp[0];
        if (newTurn) exp.shift();
        var cur2 = cur.copy(); var off = 0;
        // a free turn is put in at the head: an insertion, not a move (its gain was already spoken)
        var fi = tba_toFree.indexOf(cur2[0]);
        if (exp.length > 0 && cur2[0] != exp[0] && fi >= 0) { cur2.shift(); off = 1; }
        if (fi >= 0 && newTurn) tba_toFree.splice(fi, 1);
        var ids = []; var ek = tba_orderKeys(exp, ids); var ck = tba_orderKeys(cur2, ids);
        var ec = []; for (k in ek) if (ck.indexOf(k) >= 0) ec.push(k);
        var cc = []; for (k in ck) if (ek.indexOf(k) >= 0) cc.push(k);
        if (ec.join(",") != cc.join(",")) {
          // who moved: the one fighter without whom both orders agree; fighters with a known cause are tried first, then the one who just acted
          var cand = [];
          for (cz in tba_toCauseChars) if (ids.indexOf(cz) >= 0 && cand.indexOf(ids.indexOf(cz)) < 0) cand.push(ids.indexOf(cz));
          if (ids.indexOf(prev) >= 0 && cand.indexOf(ids.indexOf(prev)) < 0) cand.push(ids.indexOf(prev));
          var n = 0; while (n < ids.length) { if (cand.indexOf(n) < 0) cand.push(n); n++; }
          var mover = -1;
          for (id in cand) if (mover < 0 && tba_without(ec, id).join(",") == tba_without(cc, id).join(",")) mover = id;
          if (mover < 0) line = "Turn order changed";
          else {
            var mk = ""; for (k in cc) if (mk == "" && k.substr(0, k.indexOf("#")) == "" + mover && cc.indexOf(k) != ec.indexOf(k)) mk = k;
            if (mk != "") {
              var was = ek.indexOf(mk) + off; var now = ck.indexOf(mk) + off; var mc = ids[mover];
              // the last place churns as the strip's window slides: not reported
              // a fighter that has just arrived (a summon, a copy) is placed, not moved: no report until it has had a turn
              if (now != was && now < cur.length - 1 && ek.indexOf(mk) < exp.length - 1 && tba_toJoined.indexOf(mc) < 0) {
                var later = now > was; var cause = "";
                var ci = tba_toCauseChars.indexOf(mc); if (ci >= 0) cause = tba_toCauseWords[ci];
                var msp = mc._sprite;
                if (cause == "" && later && ((msp != null && tba_shown(msp.stunStars)) || (mc.battleAI != null && mc.battleAI.stunCounter > 0))) cause = "stunned";
                line = tba_name(mc) + (cause == "" ? "" : " " + cause + ",") + (later ? " pushed" : " pulled");
                if (tba_reportOrder == 2) line += (later ? " back " : " forward ") + Std.string(Math.abs(now - was)) + (Math.abs(now - was) == 1 ? " place" : " places");
                else line += " to " + (now + 1);
              }
            }
          }
        }
      }
      if (newTurn || line != "") { tba_toCauseChars = []; tba_toCauseWords = []; }
      if (line != "") {
        var wn = []; for (wc in tba_toSnap) wn.push(tba_name(wc)); var nn = []; for (wc in cur) nn.push(tba_name(wc));
        out.push(["C", "log", "turn order report [" + line + "] new turn " + newTurn + "; was " + wn.join(", ") + "; now " + nn.join(", ")]);
        // before a hero's menu opens the report waits a moment, so that it is said with the turn and not cut by it
        if (newTurn && tba_teamOf(b, sel) == 1 && sel.isSummoned != true) tba_toPending = line; else tba_cline(out, line);
      }
      var jh = tba_toJoined.indexOf(cur[0]); if (newTurn && jh >= 0) tba_toJoined.splice(jh, 1);
      tba_toSnap = cur; tba_toMark = mark;
    }
  }
  0;
};
tba_orderFlush = function(out) { if (tba_toPending != "") { tba_cline(out, tba_toPending); tba_toPending = ""; } 0; };

// ---- live report: a fighter changing place (Shift and the skills built on it). Compared when a battle hook fired.
tba_slotObjs = []; tba_slotPos = [];
// Place words ("front top") are off by the owner's ruling 3 unless the setting place_words is on: a move is then
// "Quinn and Zeke swap places" or "Quinn moves". The game putting the formation back after a won battle is not
// a move in the fight and is not said.
tba_placeWords = false;
tba_slotCheck = function(out, b) {
  var moved = []; var was = [];
  for (c in tba_fighters(b)) {
    var at = tba_slotObjs.indexOf(c);
    if (at < 0) { tba_slotObjs.push(c); tba_slotPos.push(c.partyPosition); }
    else if (tba_slotPos[at] != c.partyPosition) { var old = tba_slotPos[at]; tba_slotPos[at] = c.partyPosition; if (b.postBattle != true && c.partyPosition != null && c.partyPosition >= 0 && c.partyPosition < 6 && tba_onField(c)) { moved.push(c); was.push(old); } }
  }
  var parts = []; var done = [];
  var i = 0;
  while (i < moved.length) {
    var c = moved[i];
    if (done.indexOf(c) < 0) {
      done.push(c);
      if (tba_placeWords) parts.push(tba_name(c) + " moves to " + tba_posWord(b, c));
      else {
        // the fighter now standing where this one stood, if it came from this one's new place: a swap
        var mate = null; var j = 0;
        while (j < moved.length) { if (mate == null && j != i && done.indexOf(moved[j]) < 0 && tba_teamOf(b, moved[j]) == tba_teamOf(b, c) && moved[j].partyPosition == was[i] && was[j] == c.partyPosition) mate = moved[j]; j++; }
        if (mate != null) { done.push(mate); parts.push(tba_name(c) + " and " + tba_name(mate) + " swap places"); }
        else parts.push(tba_name(c) + " moves");
      }
    }
    i++;
  }
  if (parts.length > 0) tba_cline(out, parts.join(", "));
  0;
};

"tba ok"
