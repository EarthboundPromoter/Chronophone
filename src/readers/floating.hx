// readers/floating.hx - FLOATING PICTURES (S04) AND ICON ROWS (S03): the argument notes, the pictures floated over a
// fighter, the icon row's picture-only effects and the words for wordless pictures.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// FLOATING PICTURES (S04). The game floats small pictures over a fighter (Bleeding, Burning, Poisoned, Stunned,
// Interrupted, the plus pictures, a skill's own picture) through static routines; an argument note brings each
// call here as [tag, text, object, object] (see hooks.cpp, ARGUMENT NOTES): tag "icon" with the image file and
// the figure, "atlas" with the picture's name and the figure, "sprite" with the picture and the figure, or the
// routine's own name with the figure. Each is said as its word after the fighter's name ("Acolyte: Bleeding").
// A picture that repeats what a line has just said about the same fighter is left out: it is held a third of a
// second, and dropped if a line naming the fighter in that time (or the second and a half before) holds its word.
// The buff and debuff arrows only underline a change: they are said ("Zane: Debuff") only when no line at all
// was said about the fighter in the four seconds before. A skill's own announcement never counts as such a line.
tba_anTrace = null;      // dev: set to [] through the bridge to note every argument note as it arrives
tba_anPending = false;   // the last note was "icon" or "atlas": the "sprite" note that follows is the same picture
tba_picHold = [];        // [ticks, fighter, word, root, kind]
tba_lineRing = [];       // [ticks, text]: the battle lines of the last seconds
tba_lineOff = false;
tba_lineNote = function(text) {
  if (!tba_lineOff) tba_lineRing.push([FlxG.game.ticks, text]);
  if (tba_lineRing.length > 40) tba_lineRing = tba_lineRing.slice(tba_lineRing.length - 40);
  0;
};
tba_picStem = function(path) {
  var s = Std.string(path); var sl = s.lastIndexOf("/"); if (sl >= 0) s = s.substr(sl + 1);
  var dot = s.lastIndexOf("."); if (dot > 0) s = s.substr(0, dot);
  s.toLowerCase();
};
// [word, root]: the word said, and the root looked for in the lines already said
// (the named pictures are the "float:" entries of the mechanics table, mechanics.hx)
tba_floatWord = function(stem) {
  var r = null; var fe = tba_mech("float:" + stem);
  if (fe != null) r = [tba_mechSay(fe, stem), tba_mf(fe, "root") == null ? "" : fe.root, tba_mf(fe, "withCause")];      // (withCause: the cause is added in tba_argNote, which knows the fighter)
  else if (stem != "") { var w = StringTools.replace(stem, "_", " "); r = [w.charAt(0).toUpperCase() + w.substr(1), w]; }
  r;
};
// the name of a picture a skill handed over ready-made: its frame's name, else its image file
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
// the calls that add or take away a picture-only effect (S03): [tag, the fighter's effects, the effect or its data]
tba_icCalls = [];
tba_icCallName = function(o) {
  var sk = o == null ? null : Reflect.field(o, "skill"); var r = "";
  if (sk != null) { var cn = tba_cn(sk); r = cn == "String" ? Std.string(sk) : Std.string(sk.get_name()); }
  r == "null" ? "" : r;
};
tba_icCall = function(tag, fx, o) {
  if (fx != null) tba_icCalls.push([tag, fx, tba_icCallName(o), o]);
  if (tba_anTrace != null) tba_anTrace.push("  " + tag + " " + (fx == null || fx.character == null ? "?" : Std.string(fx.character.name)) + " name=" + tba_icCallName(o) + " fields=" + (o == null ? "null" : Reflect.fields(o).join(",")));
  0;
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
tba_argNote = function(out, b, n) {
  var tag = Std.string(n[0]); var who = null; var wr = null; var kind = "pic"; var fig = null;
  if (tag == "dice") tba_cline(out, tba_diceLine(n));
  if (tag == "icon" || tag == "atlas") { fig = n[2]; wr = tba_floatWord(tba_picStem(n[1])); tba_anPending = true; }
  else if (tag == "sprite") {
    if (tba_anPending) tba_anPending = false;
    else { fig = n[3]; wr = tba_floatWord(tba_picOfSprite(n[2])); }
  }
  else if (tag == "AttackPlus") { fig = n[2]; wr = tba_floatWord("attack_plus"); }
  else if (tag == "GadgetPlus") { fig = n[2]; wr = tba_floatWord("gadget_plus"); }
  else if (tag == "Cleanse") { fig = n[2]; wr = ["Cleanse", " loses "]; kind = "cleanse"; }
  else if (tag == "BuffArrows") { fig = n[2]; wr = ["Buff", ""]; kind = "arrows"; }
  else if (tag == "DebuffArrows") { fig = n[2]; wr = ["Debuff", ""]; kind = "arrows"; }
  else if (tag == "addIcon" || tag == "removeIcon") { tba_icCall(tag, n[2], n[3]); }
  if (fig != null) who = Reflect.field(fig, "character");
  if (wr != null && wr.length > 2 && wr[2] != null && who != null) wr = [wr[0] + tba_recentCause(who, wr[2]), wr[1]];      // S19: "Brute B: Interrupted, Prank"
  if (tba_anTrace != null) tba_anTrace.push(tag + " | " + Std.string(n[1]) + " | " + tba_cn(n[2]) + " | " + tba_cn(n[3]) + " | " + (who == null ? "nobody" : tba_name(who)) + " | " + (wr == null ? "no word" : wr[0]) + (tag == "sprite" && n[2] != null ? " | " + tba_picOfSprite(n[2]) : ""));
  if (wr != null && who != null && who.isDummy != true) tba_picHold.push([FlxG.game.ticks, who, wr[0], wr[1], kind]);
  who;
};
// the held pictures whose third of a second is up: said, unless a line about the same fighter already says it
tba_picFlush = function(out) {
  if (tba_picHold.length > 0) {
    var now = FlxG.game.ticks; var keep = []; var said = [];
    for (h in tba_picHold) {
      if (now - h[0] < 300) keep.push(h);
      else {
        var nm = tba_name(h[1]); var dup = false; var lnm = nm.toLowerCase();
        for (l in tba_lineRing) if (l[0] >= h[0] - (h[4] == "arrows" ? 4000 : 1500)) {
          var lt = Std.string(l[1]).toLowerCase();
          if (lt.indexOf(lnm) >= 0) {
            if (h[4] == "arrows") dup = true;                                  // the arrows only underline a line already said about the fighter
            else if (h[3] != "" && lt.indexOf(Std.string(h[3]).toLowerCase()) >= 0) dup = true;
          }
        }
        var key = nm + ": " + h[2];
        if (!dup && said.indexOf(key) < 0 && tba_verbosity >= 2) {
          said.push(key);
          // (2026-12-07, item 52) at Full battle speech a plus picture ("Wensho: Attack up") is held and grouped with the
          // attribute popups, which read the same (battle.hx, HELD AND GROUPED); at Detailed it is a line as before
          var pw = Std.string(h[2]); var pdir = h[4] != "pic" ? "" : (StringTools.endsWith(pw, " up") ? "up" : (StringTools.endsWith(pw, " down") ? "down" : ""));
          if (tba_verbosity >= 3 && pdir != "") { tba_lineNote(key); tba_holdMark(out, "pop", [h[1], pw.substr(0, pw.length - pdir.length - 1), pdir, 1]); }
          else { out.push(["Q", "combat", "word", key, ""]); tba_lineNote(key); }
        }
      }
    }
    tba_picHold = keep;
    if (keep.length > 0) out.push(["C", "resync", "6"]);
  }
  0;
};
// ---- S03: pictures on a fighter's icon row that no effect record stands behind (a skill draws and hides them
// itself: the spirits' Presences over the party, Valor, Justice, AutoAid and the like). The effect lines never see
// them, so each fighter's row is compared with the last look. A picture counts only when its name is not one of
// the fighter's effect records, and only after it has been there (or gone) for several looks, so a record's own
// picture arriving a frame early or leaving a frame late is not said twice. A fighter's first row is not news.
tba_icWho = []; tba_icHave = []; tba_icPend = []; tba_icGone = []; tba_icTurn = []; tba_icSettled = []; tba_icParty = [];
tba_icNames = function(c) {
  // read from the fighter's own list of pictures (BattleEffects.iconEffects), not from the row as drawn: a row
  // with more pictures than fit scrolls, and holds only those in view at the moment
  var r = []; var fx = c.battleEffects; var ie = fx == null ? null : Reflect.field(fx, "iconEffects");
  var recs = tba_fxList(fx);
  if (ie != null) for (e in ie) if (e != null && e.skill != null) {
    var hc = Reflect.field(e, "hiddenCharacters");
    var sn = e.skill.get_name(); sn = sn == null ? "" : Std.string(sn);
    if (sn != "" && sn != "null" && recs.indexOf(sn) < 0 && r.indexOf(sn) < 0 && (hc == null || hc.indexOf(c) < 0)) r.push(sn);
  }
  r;
};
tba_iconCheck = function(out, b) {
  if (b.postBattle == true) { tba_icWho = []; tba_icHave = []; tba_icPend = []; tba_icGone = []; tba_icTurn = []; tba_icSettled = []; tba_icCalls = []; tba_icParty = []; }
  else {
    var gainN = []; var gainW = []; var loseL = [];
    // a fighter's row is taken as it stands, without a word, until that fighter's first turn is over: the passive
    // pictures of a kit come up one by one as the battle opens (Counter, Inner Peace at the first regeneration)
    var sc = b.selectedCharacter;
    if (sc != null && tba_icTurn.indexOf(sc) < 0) tba_icTurn.push(sc);
    for (tc in tba_icTurn) if (tc != sc && tba_icSettled.indexOf(tc) < 0) tba_icSettled.push(tc);
    // the game's own calls that added or took away a picture since the last look (argument notes on
    // BattleEffects.addIcon and removeIcon). They are the event itself, so a change is said at once and a
    // crowded row turning its pages can neither delay nor hide it. The comparison below stays as the net under
    // them: whatever a call has already settled, it finds nothing left to say about.
    var calls = tba_icCalls; tba_icCalls = [];
    // (Q7-8, B100) pictures on a PARTY's own list (no fighter): the Ninja's Caltrops puts five pictures on the enemy
    // party's list (Caltrops.proc, BattleAI.getOpposingParty) and takes one away per trigger (Caltrops.trigger,
    // removeIcon); seen live, five pictures then four. The count drawn is said when it changes:
    // "the enemy party gains Caltrops x5.", "the enemy party: Caltrops x4.", "the enemy party loses Caltrops."
    // (Q7-8 live: the call notes did not bring these to the readers, so each party's own list is read on every look;
    // a party's first look is taken as it stands, without a word, as a fighter's row is)
    var plists = [];
    for (pf in tba_fighters(b)) { var pp = Reflect.field(pf, "party"); var pfx = pp == null || pp == Reg.party ? null : Reflect.field(pp, "battleEffects");      // (the player's party's own lines are S16's, already said)
    if (pfx != null && plists.indexOf(pfx) < 0) plists.push(pfx); }
    for (pfx in plists) {
      var pnames = []; var pie = Reflect.field(pfx, "iconEffects");
      if (pie != null) for (pe in pie) if (pe != null && pe.skill != null && pnames.indexOf(Std.string(pe.skill.get_name())) < 0) pnames.push(Std.string(pe.skill.get_name()));
      var pi0 = 0; var pseen = false; while (pi0 < tba_icParty.length) { if (tba_icParty[pi0] == pfx) { pseen = true; if (pnames.indexOf(tba_icParty[pi0 + 1]) < 0 && tba_icParty[pi0 + 1] != "") pnames.push(tba_icParty[pi0 + 1]); } pi0 += 3; }
      if (!pseen) { tba_icParty.push(pfx); tba_icParty.push(""); tba_icParty.push(0); }
      for (pn in pnames) {
        var pk = 0; if (pie != null) for (pe2 in pie) if (pe2 != null && pe2.skill != null && Std.string(pe2.skill.get_name()) == pn) pk++;
        var pi = 0; var pold = 0; while (pi < tba_icParty.length) { if (tba_icParty[pi] == pfx && tba_icParty[pi + 1] == pn) pold = tba_icParty[pi + 2]; pi += 3; }
        if (pk != pold) {
          var pw = tba_mechNames([pn], pk > pold ? "gain" : "lose", null);
          if (pseen && pw.length > 0 && tba_verbosity >= 2) tba_cline(out, pold == 0 ? "the enemy party gains " + pw[0] + (pk > 1 ? " x" + pk : "") : (pk == 0 ? "the enemy party loses " + pw[0] : "the enemy party: " + pw[0] + " x" + pk));      // (heard "someone gains Caltrops x5": the party's own list names no party, so it is named here; only the other side's are read)
          var pj = 0; var pset = false; while (pj < tba_icParty.length) { if (tba_icParty[pj] == pfx && tba_icParty[pj + 1] == pn) { tba_icParty[pj + 2] = pk; pset = true; } pj += 3; }
          if (!pset) { tba_icParty.push(pfx); tba_icParty.push(pn); tba_icParty.push(pk); }
        }
      }
    }
    for (cl in calls) {
      var cfx = cl[1]; var cc = cfx == null ? null : cfx.character; var cat = cc == null ? -1 : tba_icWho.indexOf(cc); var cnm = cl[2];
      if (cat >= 0 && cnm != "" && cc.isDummy != true && cc.isDead != true) {
        var chave = tba_icHave[cat]; var crecs = tba_fxList(cfx); var chid = cl[3] == null ? null : Reflect.field(cl[3], "hiddenCharacters");
        if (cl[0] == "addIcon") {
          if (chave.indexOf(cnm) < 0 && crecs.indexOf(cnm) < 0 && (chid == null || chid.indexOf(cc) < 0)) {
            chave.push(cnm);
            var cp2 = []; for (pp in tba_icPend[cat]) if (pp != cnm) cp2.push(pp); tba_icPend[cat] = cp2;
            if (tba_icSettled.indexOf(cc) >= 0) { gainN.push(cnm); gainW.push(cc); }
          }
        } else if (chave.indexOf(cnm) >= 0) {
          // taken away: lost, unless another picture of the same name is still in the fighter's list
          var still = false; var cie = Reflect.field(cfx, "iconEffects");
          if (cie != null) for (e2 in cie) if (e2 != null && e2 != cl[3] && e2.skill != null && Std.string(e2.skill.get_name()) == cnm) still = true;
          if (!still) {
            chave.remove(cnm);
            var cg2 = []; var cgk = 0; while (cgk < tba_icGone[cat].length) { if (tba_icGone[cat][cgk] != cnm) { cg2.push(tba_icGone[cat][cgk]); cg2.push(tba_icGone[cat][cgk + 1]); } cgk += 2; } tba_icGone[cat] = cg2;
            if (crecs.indexOf(cnm) < 0 && tba_icSettled.indexOf(cc) >= 0) { loseL.push(cc); loseL.push(cnm); }
          }
        }
      }
    }
    for (c in tba_fighters(b)) {
      var fx = c.battleEffects; var ic = fx == null ? null : fx.icons;
      if (ic != null && tba_shown(ic) && c.isDead != true) {
        var cur = tba_icNames(c); var at = tba_icWho.indexOf(c);
        if (at < 0) { tba_icWho.push(c); tba_icHave.push(cur); tba_icPend.push([]); tba_icGone.push([]); }
        else {
          var have = tba_icHave[at]; var pend = tba_icPend[at]; var gone = tba_icGone[at]; var recs = tba_fxList(fx);
          var np = [];
          for (n in cur) if (have.indexOf(n) < 0) {
            var k = 0; for (p in pend) if (p == n) k++;
            if (tba_icSettled.indexOf(c) < 0) have.push(n);
            else if (k >= 2) { have.push(n); gainN.push(n); gainW.push(c); }
            else { var j = 0; while (j <= k) { np.push(n); j++; } }
          }
          tba_icPend[at] = np;
          // a picture gone from the list: lost, unless the row is crowded. A crowded row turns its pictures over
          // in pages every two seconds, and the game's list then holds only the page in view (seen live: a hero
          // with eight pictures "lost" and "regained" two of them every two seconds). So with four or more
          // effects on a fighter a missing picture is taken as turned away, until it has stayed away longer
          // than a whole round of the row; with fewer, it is lost at once.
          var ng = []; var keep = []; var nowT = FlxG.game.ticks;
          var total = have.length + recs.length;
          var wait = total >= 4 ? total * 2200 : 150;
          for (n in have) {
            if (cur.indexOf(n) >= 0) keep.push(n);
            else {
              var since = nowT; var gi2 = 0; while (gi2 < gone.length) { if (gone[gi2] == n) since = gone[gi2 + 1]; gi2 += 2; }
              if (nowT - since >= wait) { if (recs.indexOf(n) < 0) { loseL.push(c); loseL.push(n); } }
              else { keep.push(n); ng.push(n); ng.push(since); }
            }
          }
          tba_icHave[at] = keep; tba_icGone[at] = ng;
        }
      }
    }
    if (tba_verbosity >= 2) {
      // the names as said, through the mechanics table per fighter (say, silent, link, gainCause, handlers; Q7-5),
      // fighters gaining the same words folded into one line: "Harry, Ghalib gain Emergency Care"
      var gk = []; var gf = []; var i = 0;
      while (i < gainN.length) {
        var gws = tba_mechNames([gainN[i]], "gain", gainW[i]);
        if (gws.length > 0) { var gat = gk.indexOf(gws[0]); var gnm = tba_name(gainW[i]); if (gat < 0) { gk.push(gws[0]); gf.push([gnm]); } else if (gf[gat].indexOf(gnm) < 0) gf[gat].push(gnm); }
        i++;
      }
      i = 0; while (i < gk.length) { tba_clineNames(out, gf[i], (gf[i].length > 1 ? " gain " : " gains ") + gk[i]); i++; }      // (grouped_names: battle.hx, GROUPED NAMES)
      // (2026-12-06, R9, batch item 20) a picture lost by a fighter downed in this action is not said, as its effect
      // losses are not (battle.hx, C4); a dead fighter's row is not compared at all. Heard in a player's log: "Medic
      // downed." then, eleven frames on, "Medic loses Emergency Care."
      // (2026-12-07, item 49 (5): nor while it stays downed or dead, battle.hx tba_lossQuiet, NO LOSSES WHILE DOWNED)
      i = 0; while (i + 1 < loseL.length) { var lws = tba_mechNames([loseL[i + 1]], "lose", loseL[i]); if (lws.length > 0 && !tba_lossQuiet(loseL[i])) tba_cline(out, tba_name(loseL[i]) + " loses " + lws[0]); i += 2; }
    }
  }
  0;
};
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
