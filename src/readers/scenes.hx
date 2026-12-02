// readers/scenes.hx - SCENES: speech bubbles and the scripted changes of an encounter scene.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

//@SCENE_START
// =====================================================================================================
// SCENES (slice 5): speech bubbles and the scripted changes of an encounter scene. The hooks on the bubble's
// creation and on the scene actions' start note the object; it is read here at the frame's end. A bubble's
// words are spoken and put in the dialogue history. A scene action is said in a few of the mod's own words,
// only for what the player sees happen (a figure appearing or leaving, a door, a switch, a pod).
// =====================================================================================================
tba_sceneLog = false;      // dev: log what every noted scene object carries
tba_dump = function(o) {
  var w = [];
  for (f in Type.getInstanceFields(Type.getClass(o))) {
    var v = Reflect.field(o, f);
    if (v != null && !Reflect.isFunction(v)) { var t = Std.string(v); if (t.length > 160) t = t.substr(0, 160); w.push(f + "=" + t); }
  }
  tba_cn(o) + " { " + w.join(" | ") + " }";
};
tba_sceneSaid = [];
tba_syncScene = function(out, st) {
  var keep = []; var mine = [];
  for (p in tba_evq) { var cn = tba_cn(p[1]); if (cn == "timegame.ui.SpeechBubble" || cn.indexOf("timegame.encounters.actions.") == 0) mine.push(p[1]); else keep.push(p); }
  tba_evq = keep;
  tba_syncSkip(out);
  for (o in mine) {
    if (tba_sceneLog) out.push(["C", "log", "scene object: " + tba_dump(o)]);
    var cn2 = tba_cn(o);
    // a bubble is a dialogue box of the game, so the dialogue reader below says it and keeps it in the history;
    // its hook only makes sure the look happens in the frame the bubble appears
    if (cn2 == "timegame.ui.SpeechBubble") { if (!Std.is(o, tba_Dialog)) tba_bubble(out, o); }
    else tba_sceneAction(out, st, o);
  }
  0;
};
// a speech bubble: its words, with the name of the figure it points at when the game gives one
tba_bubble = function(out, o) {
  var ls = tba_gather(o, [], 0); var text = ""; var icons = "";
  if (ls.length > 0) { text = tba_lt(ls[0]); icons = tba_li(ls[0]); }
  var who = "";
  var pc = Reflect.field(o, "parentCharacter"); if (pc != null && Reflect.field(pc, "name") != null) who = Std.string(pc.name);
  if (tba_trim(text) != "") {
    var rec = ["Q", "dialog"];
    if (who != "") { rec.push("speaker"); rec.push(who); rec.push(""); }
    rec.push("text"); rec.push(text); rec.push(icons);
    out.push(rec);
    tba_dhAdd(who, "", text, icons);
  }
  0;
};
//@SCENEACT_START
// ---- scene actions in words. Only what the player sees change: a figure arriving, leaving, falling or getting
// up; a portal, pod, chest, switch or light changing state; the party gaining or losing something. Walking,
// turning and gestures are not said. The words for each scenery object's commands follow what the game's own
// code does for that object (read from the decompile: the class named Door is the time portal).
tba_trigWords = new haxe.ds.StringMap();
tba_trigWords.set("Door", "portal"); tba_trigWords.set("Rescue", "rescue pod"); tba_trigWords.set("Reinforcement", "reinforcement crystal");
tba_trigWords.set("BigRescue", "large pod"); tba_trigWords.set("AncientLight", "ancient light"); tba_trigWords.set("Destructor", "explosive device");
tba_trigWords.set("Switch", "switch"); tba_trigWords.set("Crystal", "crystal"); tba_trigWords.set("Gem", "gem"); tba_trigWords.set("HealPod", "heal pod");
tba_trigWords.set("DistortionPod", "distortion pod"); tba_trigWords.set("Treasure", "chest"); tba_trigWords.set("FirePit", "fire pit");
tba_trigWords.set("GlowingPlant", "glowing plant"); tba_trigWords.set("DistortionEvent", "distortion"); tba_trigWords.set("LayerModifier", "scenery");
tba_trigActs = new haxe.ds.StringMap();
tba_trigActs.set("Door.activate", "opens"); tba_trigActs.set("Door.deactivate", "closes");
tba_trigActs.set("Door.signal.unstable", "turns unstable"); tba_trigActs.set("Door.signal.sparks", "throws sparks"); tba_trigActs.set("Door.signal.dark_clouds", ": dark clouds gather");
tba_trigActs.set("Rescue.deactivate", "switches off"); tba_trigActs.set("Rescue.signal.off", "switches off"); tba_trigActs.set("Rescue.signal.on", "switches on");
tba_trigActs.set("Rescue.signal.fade", ": prisoner fades away"); tba_trigActs.set("Rescue.signal.hide", ": prisoner vanishes"); tba_trigActs.set("Rescue.signal.fade_in", ": prisoner fades in");
tba_trigActs.set("Reinforcement.activate", "lights up"); tba_trigActs.set("Reinforcement.signal.off", "switches off"); tba_trigActs.set("Reinforcement.signal.on", "switches on");
tba_trigActs.set("BigRescue.activate", "switches on"); tba_trigActs.set("BigRescue.deactivate", "switches off"); tba_trigActs.set("BigRescue.signal.fadeaway", "fades away");
tba_trigActs.set("AncientLight.activate", "returns"); tba_trigActs.set("AncientLight.deactivate", "fades"); tba_trigActs.set("AncientLight.signal.unhide", "returns"); tba_trigActs.set("AncientLight.signal.hide", "fades");
tba_trigActs.set("AncientLight.signal.genius.appear", ": a figure appears in it"); tba_trigActs.set("AncientLight.signal.genius.stasis.off", ": stasis lines vanish"); tba_trigActs.set("AncientLight.signal.genius.stasis", ": stasis lines appear");
tba_trigActs.set("BigRescue.signal.ancient.genius.appear", ": a figure appears in the light"); tba_trigActs.set("BigRescue.signal.ancient.genius.stasis.off", ": stasis lines vanish"); tba_trigActs.set("BigRescue.signal.ancient.genius.stasis", ": stasis lines appear");
tba_trigActs.set("Destructor.activate", "goes off"); tba_trigActs.set("Switch.activate", "flips"); tba_trigActs.set("Crystal.activate", "lights up");
tba_trigActs.set("Gem.deactivate", "goes dark"); tba_trigActs.set("HealPod.activate", "switches on"); tba_trigActs.set("HealPod.deactivate", "switches off");
tba_trigActs.set("DistortionPod.activate", "switches on"); tba_trigActs.set("DistortionPod.deactivate", "switches off"); tba_trigActs.set("Treasure.activate", "opens");
tba_trigActs.set("LayerModifier.activate", "changes");
tba_animActs = new haxe.ds.StringMap();
tba_animActs.set("appear", "appears"); tba_animActs.set("hide", "leaves"); tba_animActs.set("kill", "falls"); tba_animActs.set("dead", "collapses");
tba_animActs.set("revive", "gets up"); tba_animActs.set("spin_out", "spins away"); tba_animActs.set("sleep", "falls asleep"); tba_animActs.set("wake", "wakes up");
tba_partyActs = new haxe.ds.StringMap();
tba_partyActs.set("add_member", "A hero joins the party"); tba_partyActs.set("remove_member", "A hero leaves the party"); tba_partyActs.set("add_item", "Item received");
tba_partyActs.set("take_item", "Item taken"); tba_partyActs.set("take_supplies_pct", "Particles taken"); tba_partyActs.set("unlock_class", "Class unlocked");
tba_partyActs.set("adjust_hp", "HP changed"); tba_partyActs.set("adjust_mp", "MP changed"); tba_partyActs.set("adjust_stamina", "Stamina changed");
// an id from the scene's script as a spoken word: "cultist_2" is "cultist"
tba_sceneId = function(id) {
  var s = StringTools.replace(Std.string(id), "_", " "); var n = s.length;
  while (n > 0 && (s.charAt(n - 1) == " " || (s.charCodeAt(n - 1) >= 48 && s.charCodeAt(n - 1) <= 57))) n--;
  n == 0 ? s : s.substr(0, n);
};
// who a figure in the scene is: the name of the character behind it when it has one, otherwise its script id
tba_sceneWho = function(st, o, id) {
  var a = Reflect.field(o, "actor"); var lg = Reflect.field(st, "levelSpriteGroup"); var r = "";
  if (a == null && lg != null && lg.players != null) a = lg.players.get(Std.string(id));
  var ch = a == null ? null : Reflect.field(a, "character"); var nm = ch == null ? null : Reflect.field(ch, "name");
  if (nm != null && tba_trim(Std.string(nm)) != "" && Std.string(nm) != "Character") r = Std.string(nm);
  else if (id == "leader" || id == "hero") r = "The leader";
  else r = tba_sceneId(id);
  r;
};
tba_sceneLast = ""; tba_sceneLastAt = 0.0;
tba_sceneSay = function(out, line) {
  var now = FlxG.game.ticks / 1000.0;      // (the interpreter does not know haxe.Timer or Date)
  if (line != "" && (line != tba_sceneLast || now - tba_sceneLastAt > 1.5)) { tba_sceneLast = line; tba_sceneLastAt = now; out.push(["Q", "scene", "word", line.charAt(0).toUpperCase() + line.substr(1), ""]); }
  0;
};
tba_sceneAction = function(out, st, o) {
  var cn = tba_cn(o); var ad = Reflect.field(o, "actionData"); var es = FlxG.game._state;
  if (cn == "timegame.encounters.actions.EncounterAnimationAction") {
    var d = Reflect.field(o, "animationData");
    var ty = d == null ? null : Reflect.field(d, "animType"); var tg = d == null ? null : Reflect.field(d, "target");
    var verb = ty == null ? null : tba_animActs.get(Std.string(ty));
    if (verb != null && tg != null && Std.string(tg) != "camera") tba_sceneSay(out, tba_sceneWho(es, o, Std.string(tg)) + " " + verb);
  }
  else if (cn == "timegame.encounters.actions.EncounterTriggerAction" && ad != null && ad.length >= 3) {
    var id = Std.string(ad[0]); var cmd = Std.string(ad[2]); var kinds = [];
    var lg = Reflect.field(es, "levelSpriteGroup");
    if (lg != null && lg.actors != null) for (a in lg.actors.members) if (a != null && tba_cn(a).indexOf("timegame.triggers.") == 0 && Reflect.field(a, "mapObject") != null && Std.string(a.mapObject.name) == id) { var k = tba_cn(a).substr(18); if (kinds.indexOf(k) < 0) kinds.push(k); }
    for (k in kinds) {
      var what = tba_trigWords.get(k); if (what == null) what = tba_sceneId(id);
      var act = null;
      if (cmd == "hide") act = "disappears";
      else if (cmd == "unhide") act = "appears";
      else if (cmd == "signal") {
        // the longest run of the signal's words the mod has a phrase for
        var n = ad.length;
        while (act == null && n > 3) { act = tba_trigActs.get(k + ".signal." + ad.slice(3, n).join(".")); n--; }
      }
      else act = tba_trigActs.get(k + "." + cmd);
      if (act != null) tba_sceneSay(out, what + (act.charAt(0) == ":" ? "" : " ") + act);
    }
  }
  else if (cn == "timegame.encounters.actions.EncounterMapActorAction" && ad != null && ad.length >= 3) {
    var mc = Std.string(ad[2]);
    if (mc == "hide" || mc == "unhide") tba_sceneSay(out, tba_sceneId(ad[0]) + (mc == "hide" ? " disappears" : " appears"));
  }
  else if ((cn == "timegame.encounters.actions.EncounterPartyAction" || cn == "timegame.encounters.actions.EncounterCharacterAction") && ad != null) {
    var said = false;
    for (x in ad) { var w = tba_partyActs.get(Std.string(x)); if (w != null && !said) { said = true; tba_sceneSay(out, w); } }
  }
  0;
};
//@SCENEACT_END
//@SCENEACT_END
//@SCENEACT_END
//@SCENEACT_END
// "Skip Scene": the prompt a scene shows after one press of select; a second press skips the whole scene.
// Said when it appears (the press that brings it up is itself the event), with what the second press does.
tba_skipShown = false;
tba_syncSkip = function(out) {
  var es = FlxG.game._state; var on = false;
  if (es != null && tba_cn(es) == "EncounterState" && Reg.getBottomLevelState() == es) {
    var sk = Reflect.field(es, "_skipText");
    if (sk != null && tba_shown(sk) && Reflect.field(sk, "alpha") != 0) {
      on = true;
      if (!tba_skipShown) {
        var ls = tba_gather(sk, [], 0); var t = ls.length > 0 ? tba_lt(ls[0]) : tba_lt(sk);
        if (tba_trim(t) == "") t = "Skip Scene";
        out.push(["I", "prompt", "label", t, "", "help", "press select again to skip this scene", ""]);
      }
    }
  }
  tba_skipShown = on;
  0;
};
//@SCENE_END
"tba ok"
