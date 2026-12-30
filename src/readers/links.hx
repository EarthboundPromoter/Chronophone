// readers/links.hx - BONDS: the links between two units (polish item 36, owner rulings of 2026-12-10).
//
// One of the mod's reader files. The library runs every file through the game's script interpreter in the order of
// manifest.txt. The functions are globals, so any file may call any other's. The HOUSE RULES at the top of core.hx bind
// every file. Each file ends with "tba ok", so the library can tell that it ran to its end.
//
// A LINK is an effect that ties one unit to another: Protect, Support, Taunt, Dark Bond, Duel, a caster's Blessing or
// Mark (mechanics.hx, the entries with `link`). The game writes it as effect records, one on each unit or one on the
// unit it lands on, and until now each record had a separate gain line and loss line: "Lydia gains Protect, from
// Leon." "Leon gains Protect, to Lydia." ... "Lydia loses Protect." "Leon loses Protect." A BOND is the tie itself, the
// effect's name, its acting unit and its other unit, whichever records stand for it:
//   the acting unit is the user of the skill behind the record (the protector, the taunter, Dark Bond's caster);
//   the other unit is the record's holder when that is another unit, else the record's targetCharacter (Leon's
//   Protect record, tied to Lydia), else, for the effects whose entry says `bondData`, the unit in the record's data
//   (Sic 'em on the pet, the target in its data; a swallower's record, the swallowed unit in its data). An actor's
//   record with no partner on it is tied to the units holding a record of the name from it, or, for a guard
//   (`bondParty`), to its side's list ("Javed's Bulwark on all allies."). A record on a side's list is the
//   acting unit's on that whole side.
// A record that gives no bond (no acting unit known, no partner found) leaves its name to the gain and loss lines as
// before, with the link words of S08 (mechanics.hx tba_linkWords): nothing is lost where the rule finds nothing.
//
// TWO SHAPES (owner: "Yes" to both). A link whose name is a plain English verb is said by its "-ing" words, the acting
// unit first (the entry's bondVerb): "Leon protecting Lydia.", "Leon taunting Blue Blob.", "Illia bargaining with
// Leon."; its end "Leon no longer protecting Lydia.". Every other name keeps the game's wording in "X's Effect on Y": "Brute
// A's Dark Bond on Zane.", "Lydia's Blessing on Wensho.", "Javed's Bulwark on all allies."; its end "Brute A's Dark
// Bond on Zane ends.". No verb is made from a name that is not one.
// ONE LINE PER BOND. A bond begun is one line, however many records stand for it, and the bonds one unit begins at one
// moment are one line: "Wrestler taunting Javed, Darius and Lydia." A bond's end is one line when its last record goes:
// "Leon no longer protecting Lydia, Claire and Wensho." after "Leon downed." (four lines had been said). A record
// added or taken away while another of the same bond stands (Squad Support recomputed after every action) says nothing.
// WHEN. The bond of the acting unit's cast of the link (the skill of that name) is said where its gain was, so the
// skill's line can fold it in (battle.hx, A SKILL AND ITS RESULT: "Leon: Protect on Lydia." and the bond to "Leon
// protecting Lydia."), waiting for its other unit's hit of the action as a gain does (A GAIN AFTER ITS STRIKE). Every
// other begin, and every end, is said at the end of the look, after the line of the event that caused it: the move
// line, the downed line (12-09 111142 11722 to 11736: "Ranger moves to back middle, Priestess moves to back top." then
// "Knight A no longer protecting Priestess.", where "Priestess loses Protect." and "Knight A loses Protect." had come
// before the move). An end a dispel made names it: "Leon no longer taunting Brute A, Shake Off."
// RIDERS (owner, 2026-12-10). An effect that comes with a link (the entry's riderOf: Trash Talker with Taunt,
// Racketeer with Protect) is folded into the link's line with "with" when its holder is the link's acting unit and it
// lands on exactly the link's units at the same moment: "Paul taunting Blue Blob and Red Blob, with Trash Talker.";
// otherwise it is a separate bond line: "Paul's Trash Talker on Blue Blob." The same for their ends.
// A RIDER THAT COMES LATE (polish fix 3, 2026-12-10; the entry's riderLate: Racketeer). Read (Racketeer.hx,
// onNewAllyBattleEffectPassive lines 64 to 71): when Protect's record lands on the ally the game adds a record of its
// own (BattleEffects.add) and its arrows, then puts up its pictures (updateIcons, lines 32 to 44, run again when the
// skill finishes, line 30); the bespoke reader has the ally's as a picture only (yakuza.hx, S03), so the
// picture may be read a look after the Protect line was said, and the two had been two lines. Now the bond of the
// link's cast, its acting unit holding such a rider and no bond of the rider on the same units standing, waits for the
// rider's bond: "[caster] protecting [unit], with Racketeer.", one line. It waits at the latest to the action's end,
// tied to events, never a timer: the turn passing (battle.hx tba_burstTurnEnd), the next skill record, a hero's turn
// line, the battle's end or a new battle (battle.hx tba_waitRelease, everything); with no rider by then the link's
// line is said alone there, and a rider that comes after it is its line of its own, as before.
// UNSAID ENDS. An end is said unless every unit that held its records is downed or dead and its losses are not said
// (battle.hx tba_lossQuiet: an enemy's): "Brute A loses Taunt." was never said after "Brute A dies.", nor is its end.

tba_bondRun = [];    // bonds begun, said with the gains of the same moment: [name, actor, other, cause words, stacks]
tba_bondSaid = [];   // the bond lines said in this look: [the record, name, actor, others]
tba_bondLoose = false;
tba_bondIs = function(n) { n != null && tba_mf(tba_mech(Std.string(n)), "link") != null; };
tba_bondUnit = function(x) { x != null && Reflect.field(x, "battleEffects") != null && Reflect.field(x, "isDummy") != true; };
// the effect list of a unit, or the list itself (a side's list)
tba_bondFx = function(x) { var f = x == null ? null : Reflect.field(x, "battleEffects"); f != null ? f : x; };
// every record of a unit or list: its effects, then its picture-only records
tba_bondRecs = function(x) {
  var r = []; var f = tba_bondFx(x);
  if (f != null) {
    var fe = Reflect.field(f, "effects"); if (fe != null) for (e in fe) if (e != null && e.skill != null) r.push(e);
    var ie = Reflect.field(f, "iconEffects"); if (ie != null) for (e2 in ie) if (e2 != null && e2.skill != null && r.indexOf(e2) < 0) r.push(e2);
  }
  r;
};
// a unit's side list, or null
tba_bondSideFx = function(c) { var pp = c == null ? null : Reflect.field(c, "party"); pp == null ? null : Reflect.field(pp, "battleEffects"); };
tba_bondPairIn = function(ps, a, o) { var r = false; for (p in ps) if (p[0] == a && p[1] == o) r = true; r; };
// (polish fix 5, 2026-12-10) the partner a record's data names (bondData), read in the game's code: a unit (Sic 'em's
// record on the pet, the enemy); a record, whose unit is the partner (Grab, Soul Eater, Invade Mind: the partner's
// record; BattleEffects.initEffect lines 259 and 260 give every record its list's unit and side), or, a record on a
// side's list, with no unit, that side's list (Arcane Conduit's). Anything else, a number among them (a swallower's
// damage count), names none and is not read further.
tba_bondDataOf = function(d) {
  var r = null; var k = d == null ? "" : Std.string(Type.typeof(d));
  if (k == "TObject" || (StringTools.startsWith(k, "TClass") && k != "TClass(String)" && k != "TClass(Array)")) {
    if (tba_bondUnit(d)) r = d;
    else if (Reflect.field(d, "skill") != null) {
      var dch = Reflect.field(d, "character"); var dpt = Reflect.field(d, "party");
      if (tba_bondUnit(dch)) r = dch; else if (dch == null && dpt != null) r = Reflect.field(dpt, "battleEffects");
    }
  }
  r;
};
// the bonds of name n the records of unit or list x stand for, as [acting unit, other] pairs; tba_bondLoose is left
// true when a record of that name gives none, tba_bondStack when two of its records stand for the same bond (a stack)
tba_bondPairs = function(x, n) {
  var r = []; var loose = false; var stack = false; var e0 = tba_mech(n); var side = !tba_bondUnit(x); var useData = tba_mf(e0, "bondData") == true; var looseBy = [];
  for (e in tba_bondRecs(x)) if (Std.string(e.skill.get_name()) == n) {
    var sc = Reflect.field(e.skill, "character"); var tc = Reflect.field(e, "targetCharacter"); var dc = useData ? tba_bondDataOf(Reflect.field(e, "data")) : null;
    var pa = null; var po = null;
    if (tba_bondUnit(sc)) {
      if (side) { pa = sc; po = x; }
      else if (dc != null && dc != sc && dc != x) { pa = sc; po = dc; }      // (polish fix 5: a unit, or a side's list, Arcane Conduit's)
      else if (sc != x) { pa = sc; po = x; }
      else if (tba_bondUnit(tc) && tc != x) { pa = x; po = tc; }
    }
    if (pa != null) { if (!tba_bondPairIn(r, pa, po)) r.push([pa, po]); else stack = true; }
    else if (tba_bondUnit(sc) && sc == x) {
      // the acting unit's record with no partner on it: the units holding a record of the name from it, or its side's list
      var found = false; var b = Reg.getBattleState();
      if (b != null) for (u in tba_fighters(b)) if (u != x) for (e3 in tba_bondRecs(u)) if (Std.string(e3.skill.get_name()) == n && Reflect.field(e3.skill, "character") == x) {
        var d3 = useData ? tba_bondDataOf(Reflect.field(e3, "data")) : null; var o3 = tba_bondUnit(d3) && d3 != x ? d3 : u;
        found = true; if (!tba_bondPairIn(r, x, o3)) r.push([x, o3]);
      }
      var sfx = tba_bondSideFx(x);
      if (sfx != null && tba_mf(e0, "bondParty") == true) for (e4 in tba_bondRecs(sfx)) if (Std.string(e4.skill.get_name()) == n && Reflect.field(e4.skill, "character") == x) { found = true; if (!tba_bondPairIn(r, x, sfx)) r.push([x, sfx]); }
      if (!found) { loose = true; looseBy.push(x); }
    }
    else { loose = true; looseBy.push(tba_bondUnit(tc) && tc != x ? tc : null); }
  }
  tba_bondLoose = loose;
  r;
};
tba_bondName = function(x) { tba_bondUnit(x) ? tba_name(x) : tba_bondSideName(x); };
// (rebuild battle-a, 2026-12-11) a side's list whose party the game left empty names no side (tba_fxWho's "someone"):
// "[unit]'s Bulwark on someone." in the owner's play of 12-10. The allies' list is known by its units (each unit's side
// list, tba_bondSideFx) and is "all allies", as the rule above has it. The enemies' list (seen live 12-11: it has no
// party) is "all enemies", known the same way, by its units (fix/old-path-doubles, 2026-12-15; dev\RULINGS.md, the held
// questions: "Bonds: 10, an enemy side's bond 'on someone' becomes 'on all enemies'"). It had kept "someone": "Brambler's
// Vine Guard on someone, automatic." (the play log of 2026-12-15 104319, f270537), and "Vine Guard on someone" in the
// review's list of effects (f290383).
tba_bondSideName = function(x) {
  var w = tba_fxWho(x).toLowerCase(); var b = Reg.getBattleState(); var sd = w == "someone" && b != null ? tba_sideOfList(x) : 0;
  if (sd == 1) w = "all allies"; else if (sd == 2) w = "all enemies";      // (review.hx: a side's list by its units)
  w;
};
// units' names joined, the last with "and", a shared base given once at grouped_names 1 ("Hvy Drone A and B")
tba_bondJoin = function(xs) {
  var ns = []; for (x in xs) ns.push(tba_bondName(x));
  var r = tba_andJoin(ns);
  if (tba_groupedNames == 1 && ns.length > 1) {
    var bases = []; var tags = []; var whole = [];
    for (s in ns) {
      var base = ""; var tag = "";
      if (s.length > 2 && s.charAt(s.length - 2) == " " && "ABCDEFGHIJKLMNOPQRSTUVWXYZ".indexOf(s.charAt(s.length - 1)) >= 0) { base = s.substr(0, s.length - 2); tag = s.charAt(s.length - 1); }
      var at = base == "" ? -1 : bases.indexOf(base);
      if (at >= 0) tags[at].push(tag); else { bases.push(base); tags.push(tag == "" ? [] : [tag]); whole.push(s); }
    }
    var ws = []; var i = 0; while (i < bases.length) { ws.push(tags[i].length > 1 ? bases[i] + " " + tba_andJoin(tags[i]) : whole[i]); i++; }
    r = tba_andJoin(ws);
  }
  r;
};
// a bond's words: begun ("Leon protecting Lydia and Claire", "Brute A's Dark Bond on Zane") or ended ("Leon no longer
// protecting Lydia", "Brute A's Dark Bond on Zane ends"), with its entry's bondCause after; the stacks on a single other
// unit, when more than one, after the name ("Graham's Debt x2 on Brute", "Leon taunting Brute A x2")
tba_bondWords = function(n, a, os, ks, ended) {
  var e = tba_mech(n); var v = tba_mf(e, "bondVerb"); var bc = tba_mf(e, "bondCause"); var r = "";
  var kw = os.length == 1 && ks.length == 1 && ks[0] != null && ks[0] > 1 ? " x" + Std.string(ks[0]) : "";
  if (v != null) r = tba_name(a) + (ended ? " no longer " : " ") + Std.string(v) + " " + tba_bondJoin(os) + kw;
  else r = tba_name(a) + "'s " + tba_mechSay(e, n) + kw + " on " + tba_bondJoin(os) + (ended ? " ends" : "");
  if (bc != null) r += ", " + Std.string(bc);
  r;
};
// bonds grouped: [name, actor, cause words, others, their stacks], in the order they came, one group per name, actor
// and cause (items: [name, actor, other, cause words, stacks])
tba_bondGroups = function(items) {
  var gs = [];
  for (it in items) {
    var at = -1; var i = 0; while (i < gs.length) { if (at < 0 && gs[i][0] == it[0] && gs[i][1] == it[1] && gs[i][2] == it[3]) at = i; i++; }
    if (at < 0) { gs.push([it[0], it[1], it[3], [it[2]], [it[4]]]); } else if (gs[at][3].indexOf(it[2]) < 0) { gs[at][3].push(it[2]); gs[at][4].push(it[4]); }
  }
  gs;
};
tba_bondSame = function(xs, ys) { var r = xs.length == ys.length; for (x in xs) if (ys.indexOf(x) < 0) r = false; r; };
// a rider's group folded into its link's group of the same acting unit and units: the group's index, or -1
tba_bondRideOn = function(gs, g) {
  var ro = tba_mf(tba_mech(g[0]), "riderOf"); var r = -1; var i = 0;
  if (ro != null) while (i < gs.length) { if (r < 0 && gs[i] != g && gs[i][0] == Std.string(ro) && gs[i][1] == g[1] && tba_bondSame(gs[i][3], g[3])) r = i; i++; }
  r;
};
// the lines of groups gs, a rider folded where it may: [line, group] each
tba_bondLines = function(gs, ended) {
  var rides = []; var res = [];
  for (g in gs) { var on = tba_bondRideOn(gs, g); if (on >= 0) rides.push([on, g]); }
  var i = 0;
  while (i < gs.length) {
    var g2 = gs[i]; var folded = false; for (rd in rides) if (rd[1] == g2) folded = true;
    if (!folded) {
      var l = tba_bondWords(g2[0], g2[1], g2[3], g2[4], ended) + g2[2];
      for (rd2 in rides) if (rd2[0] == i) l += ", with " + tba_mechSay(tba_mech(rd2[1][0]), rd2[1][0]);
      res.push([l, g2]);
    }
    i++;
  }
  res;
};
// the bonds begun with the gains of this moment, said (battle.hx tba_gainFlush), each line tagged ["bond", acting unit,
// other units, name] for A SKILL AND ITS RESULT
tba_bondFlush = function(out) {
  if (tba_bondRun.length > 0) {
    var run = tba_bondRun; tba_bondRun = [];
    for (lg in tba_bondLines(tba_bondGroups(run), false)) {
      var rec = ["Q", "combat", "word", lg[0], ""]; out.push(rec); tba_lineNote(lg[0]); tba_tag(out, ["bond", lg[1][1], lg[1][3], lg[1][0]]);
      tba_bondSaid.push([rec, lg[1][0], lg[1][1], lg[1][3]]);
    }
  }
  0;
};
// ---- (polish item 36, owner: "Yes they should.") PARTNERS IN EFFECT LISTS. A link in a unit's effect list (the quick
// checks, the target rows, the battle panel lines, the review lines: review.hx tba_fxRows) names its partners from the
// holder's side, as the turn line's "taunted by Biker" does: on Leon "protecting Lydia, Claire and Wensho" (for "Protect
// x3"), on Lydia "protected by Leon", on Zane "Brute A's Dark Bond", on Brute A "Dark Bond on Zane". The words of unit c's
// records of name n, or "" when a record of it gives no bond (the name is then said as before).
tba_bondListWords = function(c, n) {
  var ps = tba_bondPairs(c, n); var r = "";
  if (!tba_bondLoose && ps.length > 0) {
    var e = tba_mech(n); var v = tba_mf(e, "bondVerb"); var by = tba_mf(e, "bondBy"); var bc = tba_mf(e, "bondCause"); var said = tba_mechSay(e, n);
    var outs = []; var ins = []; for (p in ps) { if (p[0] == c) outs.push(p[1]); else if (ins.indexOf(p[0]) < 0) ins.push(p[0]); }
    var ws = [];
    if (outs.length > 0) ws.push(v != null ? Std.string(v) + " " + tba_bondJoin(outs) : said + " on " + tba_bondJoin(outs));
    if (ins.length > 0) { if (v != null) ws.push((by != null ? Std.string(by) : Std.string(v)) + " " + tba_bondJoin(ins)); else for (a in ins) ws.push(tba_name(a) + "'s " + said); }
    r = ws.join(", ");
    if (r != "" && bc != null) r += ", " + Std.string(bc);
  }
  r;
};

"tba ok"
