// readers/bespoke/villain.hx - the finale's Xendros (class Villain) in the mechanics table (mechanics.hx), for B152.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B152 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): the finale's phases. Read (the census, from
// VillainPhases.handleCounterPassive at line 246 and the class's own fields _phase and _maxPhase, 6): at each phase
// change the old party is bled out (Character.handleBleedOut), the next is added (BattleState.addParties), Xendros's
// battle form changes (ActorVillain.setBattleForm), and the scenery changes (InlayTilemapSprite.activate and deactivate,
// LevelSpriteGroup.enableBackdrop and disableBackdrop); a dialog follows ("villain_" and the phase number, said as
// dialogue). The scenery is drawn and nothing else says it, so one line comes before the death and join lines the game
// writes: "The scene changes." It is said at the look where _phase is seen to rise.
// Reasoned, not read: that _phase rises in the same moment as the scenery changes (the census reads both in the one
// handler), and the order of the lines (the deaths may already be said when the watcher sees the phase).
// Q7-7 (from FINALE_NOTES.md, read by a research agent): during phases 1 to 5 Xendros is in b.mapTeam, in no team,
// so a boss watcher (fighters of team1 and team2 only) never saw him. This file's own "frame" handler watches the
// VillainPhases object instead: found once per battle on the map team (phase 1 happens before the first look),
// then its _phase read at each look; a rise says the line. Not at first sight. The object never changes identity.
tba_vpB = null; tba_vpS = null; tba_vpLast = null; tba_vpAt = -100000;
tba_mechOn("frame", function(point, ctx, line) {
  var b = ctx.battle; var r = "";
  if (b != tba_vpB) { tba_vpB = b; tba_vpS = null; tba_vpLast = null; tba_vpAt = -100000; }
  var mt = Reflect.field(b, "mapTeam");
  if (tba_vpS == null && mt != null && mt.length > 0) for (c in mt) if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (s != null && tba_shortCn(s) == "VillainPhases") tba_vpS = s;
  if (tba_vpS != null && b.postBattle != true) {
    var ph = Reflect.field(tba_vpS, "_phase");
    if (ph != null) { if (tba_vpLast != null && ph > tba_vpLast) { r = "The scene changes"; tba_vpAt = FlxG.game.ticks; } tba_vpLast = ph; }
  }
  r;
});

// Q7-8: the phase change's own deaths and departures name no cause. At phase 6 VillainPhases kills every active
// member of the enemy party itself (forcedDeath, a death record with no skill; FINALE_NOTES, lines 362 to 368), and
// S30's rule took the hero's Defend announced just before as the cause (Q7-7 heard "Thrall C dies, Defend."); at phase
// 1 Xendros is moved to the map team with no death, and a same-side Protect was taken as the cause of his going (Q7-7
// heard "Xendros leaves, Protect."). So a death or departure within eight seconds of a phase rise (the deaths come
// about 1.2 seconds after _phase rises), or a departure into the map team, is said bare: "Thrall C dies."
tba_vpBare = function(line, who) {
  var r = line; var c = r.indexOf(", ");
  if (c > 0 && who != null && StringTools.startsWith(r, tba_name(who) + " ")) r = r.substr(0, c);
  r;
};
tba_mechOn("record", function(point, ctx, line) {
  var r = line; var b = Reg.getBattleState(); var k = Std.string(ctx.kind);
  // (Q7-8 live: Xendros's departure into the map team is composed before this file's frame handler first finds the
  // VillainPhases object, so the map-team test stands on its own; "Xendros leaves, Protect." was heard again)
  if (r != "" && b != null && (k == "dies" || k == "leaves")) {
    var mt = Reflect.field(b, "mapTeam"); var inMap = k == "leaves" && mt != null && ctx.who != null && mt.indexOf(ctx.who) >= 0;
    if (inMap || (tba_vpS != null && b == tba_vpB && FlxG.game.ticks - tba_vpAt < 8000)) r = tba_vpBare(r, ctx.who);
  }
  r;
});

// Not drafted here, by the census: the helper heroes' arrival and turns (S38, S63), Atomize (S52, drafts 5), Alt
// Reality's Wobble (S51, drafts 5), Dark Mirror's copies (S39), the barrier's ending (its dialog "villain_7" is said as
// dialogue; nothing more), the helper-hero countdown (drawn nowhere: silent). The phase parties' arrivals are join lines
// after the old party's deaths; the census asks no cause on them.

"tba ok"
