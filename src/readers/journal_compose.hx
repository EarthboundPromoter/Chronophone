// ==== THE ONE COMPOSER, the readers' side (2026-12-24: the composer itself is the dll's, src\jcompose.cpp, whose header says
// what it composes and when; the script that did it is in git at e8ab1e8). Here: the tables handed over, the look's call,
// the timers waited for, and the turn order's report placed. What the lines read that no record carries the dll reads
// itself, as the records are handed over (src\jwords.h; journal.hx tba_jrHand). The dll's calls are the family
// "compose" (src\jcompose_game.cpp); tba_jcOn, its flag (journal.hx), is true while it runs. A ride: file: not in a release.

// the mechanics table's fields the capture reads (src\jwords.h), key, field and value over and over: true "1", a list's
// parts on lines of their own (recordFor alone is a list; the values told by their texts: the game's interpreter finds a text equal to false, and has no Array); then the uses set off by their unit going down (enemies.hx tba_downTrig)
tba_jcMechF = ["say", "cause", "minLevel", "link", "moves", "converts", "shields", "cutsHealing", "reflects", "swallows", "after", "redirects", "redirectHolds", "alwaysCause", "add", "recordAdd", "recordFor", "causesNext"];
tba_jcMech = function() {
  var r = [];
  if (tba_mechT != null) for (k in tba_mechT.keys()) { var e = tba_mechT.get(k); for (f in tba_jcMechF) { var v = Reflect.field(e, f); var s = Std.string(v); if (v != null && s != "false") { r.push(k); r.push(f); r.push(s == "true" ? "1" : f == "recordFor" ? v.join("\n") : s); } } }
  if (tba_downTrig != null) for (k in tba_downTrig.keys()) { var d = tba_downTrig.get(k); for (f in ["reach", "cause"]) { r.push("down:" + k); r.push(f); r.push(Std.string(Reflect.field(d, f))); } }
  var q = r; q;
};
// its tables, in jcompose.h's order: the pictures' words and roots in
// threes, the attribute strings and the game's words for them in pairs, the timers that write a use's hits, the others waited for;
// last the capture's, tba_jcMech
tba_jcTables = function() {
  var pc = []; var at = [];
  if (tba_mechT != null) for (k in tba_mechT.keys()) {
    var e = tba_mechT.get(k);
    if (StringTools.startsWith(k, "float:")) { var p = k.substr(6); var w = tba_mechSay(e, p); var rt = tba_mf(e, "root"); pc.push(p); pc.push(w); pc.push(rt == null ? w.toLowerCase() : Std.string(rt)); }
  }
  for (a in tba_attrKey.keys()) { at.push(a); at.push(tba_attrKey.get(a)); }
  var r = [pc, at, tba_jsHitW, tba_jsOtherW, tba_jcMech()]; r;      // (a list literal after a block is read as an index of it)
};
// what changed that no record carries (src\jstates.h) goes to the next run. The turn order's report, [its line, 1 when a new
// turn began]: none once the battle is decided; held for the turn line of a unit the player is about to choose for (review.hx
// tba_menuDue); any other said with the look's lines
tba_jcNews = function(b) {
  var o = b == null ? null : tba_jcStateN(b, tba_verbosity, tba_reportOrder);
  if (o != null && !tba_battleDecided(b)) { if (o[1] == 1 && tba_menuDue(b, b.selectedCharacter)) tba_toPending = o[0]; else tba_jcToldN(o[0]); }
  0;
};
tba_jcLive = function() { tba_jcOn && tba_jnOn && tba_dvOn; };
tba_jcRows = function(rs) { if (rs != null) for (x in rs) tba_jnRows.push(x); 0; };
// the look (battle.hx tba_syncBattle; ending: the battle is over): the records and the strikes' decisions since the last
// taken, the waited timers the game has finished or dropped told, and what is ready said, each line with its meta. A timer's
// end is asked of its end note first, then of the game's list (journal.hx THE WAITS ON A TIMER'S END)
tba_jcLook = function(out, b, ending) {
  var ds = tba_jcDec; tba_jcDec = [];      // (emptied with the delivery off too)
  if (tba_jcLive()) {
    var ws = tba_jcLookN(tba_jnRecs, tba_jnBN, ds);
    if (ws != null) {
      var lst = null;
      for (s in ws) {
        var r = tba_jnFind(s); var tm = r == null ? null : r.a; var w = tm == null ? -1 : tba_jtwGone(s);
        if (lst == null && w != 0) lst = tba_timerList();
        if (tba_jtwGo(tm, w, lst, "the composer's waited timer " + s)) tba_jcFiredN(s);
      }
      if (tba_pkPend.length > 0) { var pd = tba_pkPend; tba_pkPend = []; tba_pkQuiet(pd); }      // (a picture back as it was at the frame's end says nothing)
      tba_jcNews(b);
      var g = tba_jcRunN(tba_asDrawn, tba_jsOn, ending);
      if (g != null) {
        tba_jcRows(g[0]); var i = 0;
        while (i < g[1].length) { out.push(g[1][i]); tba_dvTagE.push(g[1][i]); tba_dvTagM.push(g[2][i]); i++; }
        if (i > 0) tba_jrLookIn("jc", Std.string(i));
      }
    }
  }
  0;
};
tba_jcPart = function() { tba_jcHealthN(tba_jcOn); };

tba_jrSets.push(["journal_compose", function() { tba_jcOn ? 1 : 0; }]);
tba_jrSets.push(["place_words", function() { tba_placeWords ? 1 : 0; }]);
tba_jrSets.push(["as_drawn", function() { tba_asDrawn ? 1 : 0; }]);      // (combat_as_drawn as the readers follow it: a replay composes the numbers as the run did)
tba_jrSets.push(["jc.picrecs", function() { 1; }]);      // (a run whose pictures lines carry their records: a replay of an earlier run hands them in with none)
// ==== end of THE ONE COMPOSER ====

"tba ok"
