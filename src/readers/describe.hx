// readers/describe.hx - THE DESCRIBE KEY (X; owner, 2026-12-08, item 61: "x will be the description key. Player should be
// able to use it wherever a character is selected"), THE FORM LINE ("Magma Beast changes form.") and THE SLEEP TIMER
// (S25: the three Z's the game draws over a unit as its sleep timer fills).
//
// One of the mod's reader files. The library runs every file through the game's own script interpreter in the order of
// manifest.txt. The functions are globals, so any file may call any other's. The HOUSE RULES at the top of core.hx bind
// every file. Each file ends with "tba ok", so the library can tell that it ran to its end.
//
// THE DESCRIBE KEY. The words are in Chronophone_descriptions.txt beside the library (made by dev\describe_gen.py from
// the visual description drafts), one line per picture, and the library looks them up (describe.cpp). This file finds
// the unit the player has selected and what of it is drawn at that moment, and hands the library the keys to try, most
// particular first, as one control record: ["C", "describe", keys joined by "|", appends joined by "|"]. A key is the
// picture's file name (the sprite's graphic, "assets/images/characters/enemy/magma_beast.png" is magma_beast), then
//   @N  the frame of the pose the unit is held in (its idle pose, or the pose an effect holds it in, or its kneel while
//       critical or asleep), where one picture holds several forms or units;
//   :X  the unit's class after "timegame.characters." ("enemy.Wolf", "summon.Cana"), where units share a picture;
//   +S  a lasting state drawn on the unit, from the effect that draws it (STATES below).
// Only the form and the states drawn now are asked for, so X never gives another form's words; a key the file lacks
// gives nothing. An append is a look laid over any unit while its condition holds (a husk's lavender, a hologram's cyan,
// the Soul Pod's gauge): its words follow the unit's. A hero not yet rescued is drawn on All Heroes as a black outline:
// there the key is silhouette/NAME and nothing else. A hero under Alt Reality is drawn as a clown toy: standin/punch_clown.
// A unit the battle does not draw at all (swallowed, under Possession) says nothing.
// WHERE (the unit selected): All Heroes' row; the hero card or list entry under the pointer (the party menu, mission
// setup and the reserve, the item-use hero choice); the status, Skills and Relics screens' hero; in battle the unit the
// battle status screen (Tab) is on, then the unit of the quick check (1 to 6, Ctrl+1 to 6) or the panel line (Home, End)
// the player read last, until the selection moves, then the target row's unit, then the hero whose turn it is.
// Nothing selected (an empty card, a reserve face, an enemy's turn with no menu up): no record, so X says nothing.

tba_dsActorCls = Type.resolveClass("timegame.actors.CharacterActor");
tba_dsLast = null;      // the unit a battle quick check or battle panel line named last (null: none, or a line of no unit)

tba_dsClassOf = function(o) { var n = null; if (o != null) { var k = Type.getClass(o); if (k != null) n = Type.getClassName(k); } n == null ? "" : n; };
tba_dsShort = function(o) { var n = tba_dsClassOf(o); var i = n.lastIndexOf("."); i >= 0 ? n.substr(i + 1) : n; };
// the class part of a key: the unit's class after "timegame.characters." ("enemy.Wolf", "summon.Cana", "Assassin")
tba_dsQual = function(c) { var n = tba_dsClassOf(c); StringTools.startsWith(n, "timegame.characters.") ? n.substr(20) : n; };
// the picture's name: the sprite's graphic's file name, without its folder and ".png", in lower case ("" for none)
tba_dsSheet = function(sp) {
  var r = ""; var gk = null;
  try { gk = (sp == null || sp.graphic == null) ? null : Std.string(sp.graphic.key); } catch (e:Dynamic) { gk = null; }
  if (gk != null) {
    var i = gk.lastIndexOf("/"); var n = i >= 0 ? gk.substr(i + 1) : gk;
    var d = n.indexOf(".png"); if (d >= 0) n = n.substr(0, d);
    r = n.toLowerCase();
  }
  r;
};
// the first frame of a named pose, or -1
tba_dsFrame0 = function(an, name) {
  var a = (an == null || name == null) ? null : an.getByName(name); var r = -1;
  if (a != null && a.frames != null && a.frames.length > 0) r = a.frames[0];
  r;
};
// the effects a battle unit holds, by their skill's class (short name: "DomeShield", "FreezeRay")
tba_dsFxClasses = function(c, inBattle) {
  var r = []; var fx = (inBattle && c != null) ? c.battleEffects : null;
  if (fx != null && fx.effects != null) for (e in fx.effects) if (e != null && e.skill != null) r.push(tba_dsShort(e.skill));
  r;
};
// THE POSE'S FRAME. What CharacterActor.update holds a unit in (CharacterActor.hx L1721 to L1733): an effect's idle
// override (BattleEffects.getIdleOverride: Burrow's "burrow", Flight's "fly", the guard's "block") when the figure has
// that pose, else the kneel while critical or asleep, else idle; the pose playing is taken when it is one of those (a
// stun plays the kneel too). The idle pose's frame follows, as the form's own frame when the held pose has no words.
tba_dsFrames = function(c, sp, inBattle) {
  var r = []; var an = sp == null ? null : sp.animation;
  if (an != null) {
    var ov = null;
    if (inBattle && c != null && c.battleEffects != null) { try { ov = c.battleEffects.getIdleOverride(); } catch (e:Dynamic) { ov = null; } }
    var cur = null; try { cur = an.name; } catch (e2:Dynamic) { cur = null; }
    var pose = null;
    if (cur != null && (cur == "idle" || cur == "kneel" || (ov != null && cur == ov))) pose = cur;
    else if (ov != null && an.getByName(ov) != null) pose = ov;
    else if (inBattle && c != null && an.getByName("kneel") != null && (c.isCritical() == true || (c.battleAI != null && c.battleAI.isSleeping() == true))) pose = "kneel";
    var pf = pose == null ? -1 : tba_dsFrame0(an, pose); var idf = tba_dsFrame0(an, "idle");
    if (pf >= 0) r.push(pf);
    if (idf >= 0 && idf != pf) r.push(idf);
  }
  r;
};
// STATES: a lasting state drawn on a unit, by the effect that draws it (its skill's class). The shields are drawn from
// their effect's start to its end (DomeShieldSprite, the CENCOM forcefields, the Anointed's capsule, the Mech Shield's
// outline and the Guardian's shield frames); the Psi Barrier over the Fate Weaver's side; the Ward's arc; the Flame Wreath; the Woodwraith's half
// opacity (Ethereal); Claire's ice block (Flash Freeze); the Jaguar's crouch on his prey (Pounce); the Cursed's flame
// (Rekindle); the Fallen's wings (Flight). The Husk Mind's cylinder is its actor's own picture ("shield"), taken away by
// ActorHuskMind.disableShield, so it is read from the picture.
tba_dsStateOf = new haxe.ds.StringMap();
// (The Psi Barrier is its own word: one barrier covers the Fate Weaver's whole party, and its effect may be held by each
// of them, so a unit's own shield must not be taken as up because of it.)
for (sp0 in [["DomeShield", "shield"], ["CencomForcefield", "shield"], ["AnointedBlessing", "shield"], ["PsiBarrier", "barrier"], ["MechShield", "shield"], ["GuardianShield", "shield"],
    ["Ward", "ward"], ["FlameWreath", "wreath"], ["Ethereal", "ethereal"], ["FlashFreeze", "ice"], ["Pounce", "pounce"], ["Rekindle", "burning"], ["Flight", "flight"]]) tba_dsStateOf.set(sp0[0], sp0[1]);
tba_dsStates = function(c, sp, fxs) {
  var r = [];
  for (f in fxs) { var st = tba_dsStateOf.get(f); if (st != null && r.indexOf(st) < 0) r.push(st); }
  if (tba_dsShort(sp) == "ActorHuskMind") { var sh = Reflect.field(sp, "shield"); if (sh != null && sh.exists == true && sh.visible == true && sh.alpha > 0 && r.indexOf("shield") < 0) r.push("shield"); }
  r;
};
// the Soul Pod's gauge (ActorXendros.meter, frames 7 to 23 by ActorXendros.setCharge): 7 empty, 8 to 13 green, 14 to 16
// yellow, 17 to 19 orange, 20 to 22 red, and 22 and 23 alternating at full charge
tba_dsGauge = function(g) {
  var an = g.animation; var r = ""; var ca = an == null ? null : an.curAnim;
  if (ca != null && ca.frames != null && ca.frames.length > 1 && ca.frames.indexOf(23) >= 0) r = "flashing";
  else {
    var fi = an == null ? -1 : an.frameIndex;
    if (fi == 7) r = "empty"; else if (fi >= 8 && fi <= 13) r = "green"; else if (fi >= 14 && fi <= 16) r = "yellow";
    else if (fi >= 17 && fi <= 19) r = "orange"; else if (fi >= 20 && fi <= 22) r = "red"; else if (fi == 23) r = "flashing";
  }
  r;
};
// APPENDS: looks laid over a unit's figure, by the colour the game gave its sprite (a sprite has one colour: the one set
// last is drawn) or the effect that holds it: a husk's lavender d5a7eb with its sparks (Character.isHusk; the sparks
// stop while downed), the cyan 00ffff of a hologram, of a Draw Soul spirit or of Spirit Walk, a Dark Mirror copy's
// pink-magenta ff62ea, Banish's deep purple 600086, the cool blue that Freeze Ray and Cryo Shot tween in; the Soul Pod's
// gauge
tba_dsAppends = function(c, sp, fxs, inBattle) {
  var r = []; var col = sp.color & 0xFFFFFF;
  var husk = false; if (inBattle && c != null) { try { husk = c.isHusk() == true; } catch (e:Dynamic) { husk = false; } }
  if (col == 0xD5A7EB && husk) r.push(c.isDowned == true ? "append/husk_downed" : "append/husk");
  if (col == 0x00FFFF) r.push(fxs.indexOf("SpiritWalk") >= 0 ? "append/spirit_walk" : (fxs.indexOf("DrawSoul") >= 0 ? "append/spirit" : "append/hologram"));
  if (col == 0xFF62EA) r.push("append/dark_mirror");
  if (col == 0x600086) r.push("append/banished");
  if (fxs.indexOf("FreezeRay") >= 0 || fxs.indexOf("CryoShot") >= 0) r.push("append/frozen");
  var g = tba_dsShort(sp) == "ActorXendros" ? Reflect.field(sp, "meter") : null;
  if (g != null && tba_shown(g)) { var band = tba_dsGauge(g); if (band != "") r.push("append/soul_pod_gauge_" + band); }
  r;
};
// the keys to try, most particular first: for each state drawn and then none, the frames with the class, the class,
// the frames, the picture alone
tba_dsKeys = function(sheet, frames, cls, states) {
  var r = []; var sts = []; for (s in states) sts.push("+" + s); sts.push("");
  for (st in sts) {
    if (cls != "") { for (f in frames) r.push(sheet + "@" + f + ":" + cls + st); r.push(sheet + ":" + cls + st); }
    for (f2 in frames) r.push(sheet + "@" + f2 + st);
    r.push(sheet + st);
  }
  r;
};
// the record for a unit c drawn as sp: silhouette (All Heroes' black outline) or the unit as drawn; null for nothing
tba_dsRecord = function(c, sp, sil, inBattle) {
  var r = null; var sheet = tba_dsSheet(sp);
  if (sheet != "") {
    if (sil) r = ["C", "describe", "silhouette/" + sheet, ""];
    else {
      var fxs = tba_dsFxClasses(c, inBattle);
      if (fxs.indexOf("AltReality") >= 0) r = ["C", "describe", "standin/punch_clown", ""];
      else if (!(inBattle && (sp.visible == false || sp.alpha < 0.05))) {
        var ks = tba_dsKeys(sheet, tba_dsFrames(c, sp, inBattle), c == null ? "" : tba_dsQual(c), inBattle ? tba_dsStates(c, sp, fxs) : []);
        r = ["C", "describe", ks.join("|"), tba_dsAppends(c, sp, fxs, inBattle).join("|")];
      }
    }
  }
  r;
};
// a hero's figure: the object itself when it is a CharacterActor, or the actor a UISprite holds
tba_dsActorOf = function(o) {
  var r = null;
  if (o != null && tba_dsActorCls != null) {
    if (Std.is(o, tba_dsActorCls)) r = o;
    else { var s = Reflect.field(o, "sprite"); if (s != null && Std.is(s, tba_dsActorCls)) r = s; }
  }
  r;
};
// the figure drawn for hero c somewhere under root: the first CharacterActor whose character is c, breadth first through
// groups' members, UI elements' children and UISprites (at most 4000 objects looked at)
tba_dsFind = function(root, c) {
  var r = null; var q = [root]; var i = 0;
  while (r == null && i < q.length && i < 4000) {
    var o = q[i]; i++;
    if (o != null) {
      if (tba_dsActorCls != null && Std.is(o, tba_dsActorCls)) { if (Reflect.field(o, "character") == c) r = o; }
      else {
        var ms = Reflect.field(o, "members"); if (ms != null) for (m in ms) if (m != null) q.push(m);
        for (k in tba_kids(o)) if (k != null) q.push(k);
        var s = Reflect.field(o, "sprite"); if (s != null) q.push(s);
      }
    }
  }
  r;
};
// the hero of a box: the box or one of its holders with a Character in its "character" field (a hero card), and its figure
tba_dsCharacterCls = Type.resolveClass("timegame.Character");
tba_dsHeroBox = function(o) {
  var r = null; var p = o; var d = 0;
  while (r == null && p != null && d < 6) {
    var ch = Reflect.field(p, "character");
    if (ch != null && tba_dsCharacterCls != null && Std.is(ch, tba_dsCharacterCls) && ch.isDummy != true) {
      var a = tba_dsActorOf(Reflect.field(p, "characterSprite")); if (a == null) a = tba_dsFind(p, ch);
      r = [ch, a];
    }
    p = Reflect.field(p, "parent"); d++;
  }
  r;
};
// the screens under the front one (a sub-screen's parent screens), front first
tba_dsStates0 = function(st) { var r = []; var p = st; var d = 0; while (p != null && d < 8) { r.push(p); p = Reflect.field(p, "_parentState"); d++; } r; };
// the unit selected now: [character, figure, silhouette, in battle], or null
tba_dsUnit = function() {
  var r = null; var st = Reg.getBottomLevelState(); var b = Reg.getBattleState(); var cn = tba_cn(st);
  var inBattle = b != null && b.postBattle != true;
  if (inBattle && cn == "BattleStatusState") {
    var ch = Reflect.field(st, "_selectedCharacter");
    if (ch != null && ch.isDummy != true) r = [ch, Reflect.field(ch, "_sprite"), false, true];
  }
  else if (inBattle && st == b) {
    var u = null;
    if (tba_dsLast != null && tba_fighters(b).indexOf(tba_dsLast) >= 0) u = tba_dsLast;
    if (u == null) {
      var fc = tba_focusedChrome(b);
      if (fc != null && (fc == b.enemyChrome || fc == b.allyChrome)) u = tba_atSlot(fc == b.enemyChrome ? b.team2 : b.team1, fc.selectedOption);
      else if (fc != null && b.selectedCharacter != null && b.team1.indexOf(b.selectedCharacter) >= 0) u = b.selectedCharacter;
    }
    if (u != null && u.isDummy != true) r = [u, Reflect.field(u, "_sprite"), false, true];
  }
  else if (!inBattle && cn == "timegame.city.CharacterListState") {
    var t = Reflect.field(st, "selectedChrome");
    if (t != null && t.characters != null && t.selectedOption != null && t.selectedOption >= 0 && t.selectedOption < t.characters.length) {
      var s = t.characterSprites == null || t.selectedOption >= t.characterSprites.length ? null : t.characterSprites[t.selectedOption];
      r = [t.characters[t.selectedOption], tba_dsActorOf(s), s != null && (s.color & 0xFFFFFF) == 0, false];
    }
  }
  else if (!inBattle && cn == "StatusMenuState") {
    var ch3 = Reflect.field(st, "character");
    if (ch3 != null) { var a3 = tba_dsActorOf(Reflect.field(st, "characterSprite")); if (a3 == null) a3 = tba_dsFind(st, ch3); r = [ch3, a3, false, false]; }
  }
  else if (!inBattle && (cn == "SkillsMenuState" || cn == "GemsMenuState")) {
    // the hero's figure on the screen; failing that, the same hero's card on the party menu underneath
    var ch4 = Reflect.field(st, "character"); var a4 = null;
    if (ch4 != null) for (ps in tba_dsStates0(st)) if (a4 == null) a4 = tba_dsFind(ps, ch4);
    if (ch4 != null && a4 != null) r = [ch4, a4, false, false];
  }
  else if (!inBattle && !(cn == "PartyMenuState" && Reflect.field(st, "_selectedReserveIndex") != null)) {
    // a hero list (a CharacterSelectGroup: mission setup's Available Heroes) with the focus: its entry's hero, when the
    // list draws the hero's figure; else the hero card under the screen's pointer (the party menu, mission setup, the
    // reserve, the item-use choice). The party menu's reserve row draws faces, not figures: nothing there.
    var fc2 = tba_focusedChrome(st);
    if (fc2 != null && tba_CharGroup != null && Std.is(fc2, tba_CharGroup) && fc2.optionList != null && fc2.selectedOption != null && fc2.selectedOption >= 0 && fc2.selectedOption < fc2.optionList.length) {
      var od = Reflect.field(fc2.optionList[fc2.selectedOption], "data");
      if (od != null && tba_dsCharacterCls != null && Std.is(od, tba_dsCharacterCls)) { var a5 = tba_dsFind(fc2, od); if (a5 != null) r = [od, a5, false, false]; }
    }
    else {
      // (the item-use hero choice: the items screen's list has given up the focus and its pointer is on the party
      // menu's cards underneath, ui.hx; the party menu's hero menu, Status, Skills and the rest, is for the hero chosen)
      var d0 = null; var pst = Reflect.field(st, "parent_state");
      if (cn == "ItemsMenuState") { if (fc2 == null && pst != null) d0 = tba_pointedIn(st, pst); }
      else d0 = tba_pointed(st);
      var hb = (d0 == null || d0[0] == null) ? null : tba_dsHeroBox(d0[0]);
      if (hb == null && cn == "PartyMenuState" && fc2 != null && (fc2 == Reflect.field(st, "_charMenuChrome") || fc2 == Reflect.field(st, "_formChrome"))) {
        var cards = Reflect.field(st, "characterChromes"); var ci = Reflect.field(st, "_selectedCharacterIndex");
        var card = (cards == null || ci == null) ? null : cards.get(ci);
        if (card != null) hb = tba_dsHeroBox(card);
      }
      if (hb != null && hb[1] != null) r = [hb[0], hb[1], false, false];
    }
  }
  r;
};
// X: the record for the unit selected, or nothing
tba_dsKey = function() {
  var r = []; var u = tba_dsUnit();
  if (u != null && u[1] != null) { var rec = tba_dsRecord(u[0], u[1], u[2], u[3]); if (rec != null) r.push(rec); }
  r;
};
// the unit a battle quick check reads (keys A to F the allies' places, G to L the enemies', as tba_quickLine reads them)
tba_dsQuick = function(b, side, n) {
  var slot = tba_qcSlots[side == 2 ? 1 : 0][n - 1]; var c = tba_atSlot(side == 2 ? b.team2 : b.team1, slot);
  (c != null && tba_onField(c)) ? c : null;
};
// a battle panel step (panels.hx tba_prKey): the unit of the line read, or none (the panel's own lines, tba_bpUnits)
tba_dsPanelStep = function(st, at) { var b = Reg.getBattleState(); tba_dsLast = (b != null && st == b && at >= 0 && at < tba_bpUnits.length) ? tba_bpUnits[at] : null; 0; };

// ---- THE FORM LINE (owner, 2026-12-08: "If the form changes, we might want to add a line 'changes form' composed per
// enemy sprite. Character sprites don't need this since they are player initiated."). An enemy-side unit's form is its
// picture and its idle pose's frame (tba_dsSheet, tba_dsFrame0 of "idle"): the form drawn when it stands, whatever
// action plays. When it differs from the last look's, "Magma Beast changes form." is said, the same line for the same
// change every time, at every battle speech level. A unit first seen (the battle's start, a newcomer) is only noted.
// The looks come with the game's own events; the form setters are hooked so that the look comes in the very frame of
// the change (hooks.cpp: setupBasicCharacterAnimations, Sin's changeFace, the Blob's changeColor, the Twins' setHead,
// the Hell Flame's grow, the Soul Pod's setFloating, the Forest Heart's frame setter).
// Not said where the change comes with a line of its own (Claude's reading of the owner's ruling, 2026-12-08: a shield
// breaking is told by its effect's loss): Sin's faces (the banner's "Sin changes face: Wrath"); the Magma Pup's, the
// Maggot's and the Living Snow's forms (each made and ended by an effect whose gain and loss are said: Rock Shell, Pupate,
// Blizzard Form); the Magma Beast turning molten (its Rock Shell lost); the Guardian's, the Devastator's and the Mech Mk
// II's frames (their shield lost); the Imp Bomber's bombs and the Sapper Drone's count (each throw and count is said:
// the skill, the floating number; X gives what is left). Burrowing and kneeling are poses, not forms, and are not looked
// at here.
tba_fcQuietSheets = ["magma_pup", "maggot", "snow_monster", "sin_boss", "imp_bomber", "sapper_drone", "guardian", "devastator", "mech_mk2"];
tba_fcQuiet = function(was, now) {
  var sh = now.indexOf("@") >= 0 ? now.substr(0, now.indexOf("@")) : now;
  tba_fcQuietSheets.indexOf(sh) >= 0 || now == "magma_beast@0";
};
tba_fcB = null; tba_fcWho = []; tba_fcKey = [];
tba_formOf = function(c) { var sp = Reflect.field(c, "_sprite"); sp == null ? "" : tba_dsSheet(sp) + "@" + tba_dsFrame0(sp.animation, "idle"); };
tba_formCheck = function(out, b) {
  if (b.postBattle == true || b != tba_fcB) { tba_fcB = b; tba_fcWho = []; tba_fcKey = []; }
  if (b.postBattle != true) for (c in b.team2) if (c != null && c.isDummy != true && c.isDead != true) {
    var k = tba_formOf(c); var at = tba_fcWho.indexOf(c);
    if (at < 0) { tba_fcWho.push(c); tba_fcKey.push(k); }
    else if (k != tba_fcKey[at]) {
      var was = tba_fcKey[at]; tba_fcKey[at] = k;
      if (was != "" && k != "" && StringTools.endsWith(k, "@-1") == false && !tba_fcQuiet(was, k)) tba_cline(out, tba_name(c) + " changes form.");
    }
  }
  0;
};

// ---- THE SLEEP TIMER (S25; settled 2026-12-08 from the code). Sleep damage adds to a unit's sleep timer
// (BattleAI.sleepCounter, Character.hurt); any other hit, and a heal or MP restore, takes its amount off unless the game
// marks it ignoreSleep; bosses and summons never gain any (BattleAI.adjustSleep). Each of the unit's turn starts takes
// 10% off (25% while asleep; heroes a quarter more with the Lab's lab.poison upgrade at level 2: BattleAI.recoverSleep).
// The unit is asleep while the timer is above 3 x Wisdom + 100 (BattleAI.isSleeping). The game draws the timer as three
// Z's over the unit (CharacterActor.setupSleepSprite: the field sleepIcon, sleep_damage.png): shown once the timer
// reaches a third of the unit's max MP (sleepDamagePct, the timer over max MP, at most 1), one Z lit from a third, two
// from two thirds, three at max MP; hidden below a third. (The game's own word, in its tutorial: "sleep timer ... denoted
// by the ZZZ icon over their head".) The meter is said as drawn: "sleep timer 2 of 3" among a unit's states (status
// line, quick check, target line) and, at Battle speech 2 and 3, a line when it rises ("Brute A sleep timer 2 of 3."),
// held and grouped like the stun stars (battle.hx, HELD AND GROUPED). A falling or emptied meter is not said, as a
// falling stun count is not; "asleep" and "awake" are the game's own floating words.
tba_sleepLevel = function(c) {
  var n = 0; var sp = c == null ? null : Reflect.field(c, "_sprite"); var si = sp == null ? null : Reflect.field(sp, "sleepIcon");
  if (si != null && si.exists == true && si.visible == true && c.isDead != true) {
    var fi = si.animation == null ? 0 : si.animation.frameIndex; n = fi + 1; if (n < 1) n = 1; if (n > 3) n = 3;
  }
  n;
};
tba_slB = null; tba_slWho = []; tba_slN = [];
tba_sleepCheck = function(out, b) {
  if (b.postBattle == true || b != tba_slB) { tba_slB = b; tba_slWho = []; tba_slN = []; }
  if (b.postBattle != true) for (c in tba_fighters(b)) {
    var n = tba_sleepLevel(c); var at = tba_slWho.indexOf(c);
    if (at < 0) { tba_slWho.push(c); tba_slN.push(n); }
    else { if (n > tba_slN[at] && tba_verbosity >= 2) tba_sleepHold(out, c, n); tba_slN[at] = n; }
  }
  0;
};
tba_sleepHold = function(out, c, n) {
  tba_lineNote(tba_name(c) + " sleep timer " + n + " of 3");
  tba_holdMark(out, "sleep", [c, n]);
  0;
};
// the held rises said as one line, a part per level, highest first: "Brute A, Brute B sleep timer 2 of 3; Brute C sleep
// timer 1 of 3."
tba_sleepLines = function(b) {
  var r = []; var segs = []; var n = 3;
  while (n >= 1) {
    var us = []; for (h in tba_sleepHeld) if (h[1] == n) us.push(h[0]);
    if (us.length > 0) segs.push(tba_unitWho(b, tba_unitSort(b, us)) + " sleep timer " + n + " of 3");
    n--;
  }
  if (segs.length > 0) r.push(tba_capFirst(segs.join("; ")));
  r;
};

"tba ok"
