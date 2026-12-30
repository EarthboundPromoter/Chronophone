// readers/floating.hx - FLOATING PICTURES (S04) AND ICON ROWS (S03): the argument notes, the pictures floated over a
// fighter, the icon row's picture-only effects and the words for wordless pictures.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

tba_lineRing = [];       // [ticks, text, kind]: the battle lines of the last seconds (kind "turn": a hero's turn line)
tba_lineOff = false;
tba_lineNote = function(text) {
  if (!tba_lineOff) tba_lineRing.push([FlxG.game.ticks, text, ""]);
  if (tba_lineRing.length > 40) tba_lineRing = tba_lineRing.slice(tba_lineRing.length - 40);
  0;
};
// (perf stage 6, tba_jr: tba_picStem is copied in the dll, src\jreads.cpp Reads::pic_stem, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_picStem = function(path) {
  var s = Std.string(path); var sl = s.lastIndexOf("/"); if (sl >= 0) s = s.substr(sl + 1);
  var dot = s.lastIndexOf("."); if (dot > 0) s = s.substr(0, dot);
  s.toLowerCase();
};
// the name of a picture a skill handed over ready-made: its frame's name, else its image file
// (perf stage 6, tba_jr: tba_picOfSprite is copied in the dll, src\jreads.cpp Reads::stem, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_picOfSprite = function(sp) {
  var r = "";
  if (sp != null) {
    var an = Reflect.field(sp, "animation"); var fn = an == null ? null : Reflect.getProperty(an, "frameName");
    if (fn != null && Std.string(fn) != "" && Std.string(fn) != "null") r = Std.string(fn);
    if (r == "") { var fr = Reflect.field(sp, "frame"); var nm = fr == null ? null : Reflect.field(fr, "name"); if (nm != null && Std.string(nm) != "" && Std.string(nm) != "null") r = Std.string(nm); }
    if (r == "") { var g = Reflect.field(sp, "graphic"); var k = g == null ? null : Reflect.field(g, "key"); if (k != null) r = Std.string(k); }
  }
  tba_picStem(r);
};
// (perf stage 6, tba_jr: tba_icCallName is copied in the dll, src\jreads.cpp Reads::call_name, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_icCallName = function(o) {
  var sk = o == null ? null : Reflect.field(o, "skill"); var r = "";
  if (sk != null) { var cn = tba_cn(sk); r = cn == "String" ? Std.string(sk) : Std.string(sk.get_name()); }
  r == "null" ? "" : r;
};
// B41 (Q7-8): the Gambler's dice. RollDice._throwDice makes a dice picture from each of its two values and keeps
// them in no field; the "dice" argument note brings [tag, "4 3", the Roll Dice skill]. Said as the faces drawn,
// after the record and before the banner that names the outcome: "Chance rolls 4 and 3.", "Chance rolls 6 and 6,
// doubles." (default wording, from the census's "Rolled 4 and 3"; the sum is drawn nowhere, so it is not said).
tba_diceLine = function(n) {
  var sk = n[2]; var who = sk == null ? null : Reflect.field(sk, "character");
  var v = Std.string(n[1]).split(" "); var r = "";
  if (v.length == 2) r = (who == null ? "Rolled " : tba_name(who) + " rolls ") + v[0] + " and " + v[1] + (v[0] == v[1] ? ", doubles" : "");
  r;
};
// == perf/sync-native == (dev\PLAN_stage6.md section 17) tba_icNames and tba_icNamesOf are the look family's names: the scripted
// copies are tba_icNames0 and tba_icNamesOf0, put in those names here; the look family's switch (sync.hx THE LOOK'S NAME
// WALKS IN THE DLL) puts the dll's copies there or these back. The dll copies each text read for read (src\jsync.cpp),
// pinned by its hash: an edit here changes src\jsync.cpp's copy and pin too
tba_icNames0 = function(c) { var fx = c.battleEffects; tba_icNamesOf(c, fx, tba_fxList(fx)); };
tba_icNames = tba_icNames0;
// (2026-12-16, perf/effectwalks) the same names from list fx (the fighter's battleEffects) and recs (tba_fxList of it, read in
// this look), so tba_iconCheck reads the fighter's effect records once for both, not twice; and a picture's hidden list
// is read only for a name that could be kept (an effect record's own picture, most of the row, never needs it)
tba_icNamesOf0 = function(c, fx, recs) {
  // read from the fighter's own list of pictures (BattleEffects.iconEffects), not from the row as drawn: a row
  // with more pictures than fit scrolls, and holds only those in view at the moment
  var r = []; var ie = fx == null ? null : Reflect.field(fx, "iconEffects");
  if (ie != null) for (e in ie) if (e != null && e.skill != null) {
    var sn = e.skill.get_name(); sn = sn == null ? "" : Std.string(sn);
    if (sn != "" && sn != "null" && recs.indexOf(sn) < 0 && r.indexOf(sn) < 0) { var hc = Reflect.field(e, "hiddenCharacters"); if (hc == null || hc.indexOf(c) < 0) r.push(sn); }
  }
  r;
};
tba_icNamesOf = tba_icNamesOf0;
// words for an effect picture from its frame name. The game attaches no words to some pictures (the absorb,
// nullify, block, add and reflect families for several damage types, some stat pictures, the rune pictures);
// those are worded here after the sentences the game gives their sibling pictures. Any other picture falls back
// to its frame name in words.
tba_picTypes = new haxe.ds.StringMap(); for (pq in [["dark", "Dark"], ["energy", "Energy"], ["fire", "Fire"], ["holy", "Holy"], ["ice", "Ice"], ["lightning", "Lightning"], ["mp", "MP"], ["physical", "Physical"], ["poison", "Poison"], ["sonic", "Sonic"], ["stun", "Stun"], ["spell", "Spell"], ["sleep", "Sleep"]]) tba_picTypes.set(pq[0], pq[1]);
// (the pictures with fixed words are the "icon:" entries of the mechanics table, mechanics.hx)
tba_picWords = function(frame) {
  var st = StringTools.replace(StringTools.replace(frame, "ei_", ""), ".png", ""); var r = "";
  var fx = tba_mechGet("icon:" + st, "say", null);
  if (fx != null) r = fx;
  else {
    var ps = st.split("_");
    if (ps.length == 2 && ps[0] == "absorb" && tba_picTypes.get(ps[1]) != null) r = "Absorbs " + tba_picTypes.get(ps[1]) + " damage";
    else if (ps.length == 2 && ps[0] == "nullify" && tba_picTypes.get(ps[1]) != null) r = "Taken " + tba_picTypes.get(ps[1]) + " damage is nullified";
    else if (ps.length == 3 && ps[0] == "block" && ps[2] == "down" && tba_picTypes.get(ps[1]) != null) r = "Increased " + tba_picTypes.get(ps[1]) + " damage taken";
    else if (ps.length == 3 && ps[0] == "block" && ps[2] == "up" && tba_picTypes.get(ps[1]) != null) r = tba_picTypes.get(ps[1]) + " damage taken decreased";
    else if (ps.length == 2 && ps[0] == "block" && tba_picTypes.get(ps[1]) != null) r = tba_picTypes.get(ps[1]) + " damage taken decreased";
    else if (ps.length == 2 && ps[1] == "add" && tba_picTypes.get(ps[0]) != null) r = "Adds " + tba_picTypes.get(ps[0]) + " damage to hits";
    else if (ps.length == 2 && ps[1] == "reflect" && tba_picTypes.get(ps[0]) != null) r = "Melee attackers take " + tba_picTypes.get(ps[0]) + " damage";
    else r = tba_trim(StringTools.replace(st, "_", " "));
  }
  r;
};
// a Time Break link picture (defend, assist or support with two formation places in its name): the ally at the
// other place, or null. The places are never said.
tba_linkAlly = function(c, frame) {
  var r = null; var ps = StringTools.replace(StringTools.replace(frame, "ei_", ""), ".png", "").split("_");
  if (ps.length == 3 && (ps[0] == "defend" || ps[0] == "assist" || ps[0] == "support")) {
    var a = Std.parseInt(ps[1]); var b2 = Std.parseInt(ps[2]); var b = Reg.getBattleState();
    if (a != null && b2 != null && b != null) {
      var other = c.partyPosition == a ? b2 : (c.partyPosition == b2 ? a : -1);
      var team = b.team1.indexOf(c) >= 0 ? b.team1 : (b.team2.indexOf(c) >= 0 ? b.team2 : null);
      // (2026-12-07, item 48: the place lookup that takes a fighter on the field first, review.hx tba_atSlot)
      if (other >= 0 && team != null) { var m = tba_atSlot(team, other); if (m != null && m != c) r = m; }
    }
  }
  r;
};
tba_linkWord = function(frame) { var st = StringTools.replace(StringTools.replace(frame, "ei_", ""), ".png", "").split("_"); st[0] == "defend" ? "Defend" : (st[0] == "assist" ? "Assist" : "Support"); };
"tba ok"
