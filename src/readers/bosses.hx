// readers/bosses.hx - THE BOSS RULES: the shared machinery for boss phases and forms (S47), leader and boss falls
// (S48), arrivals with no skill record (S49), countdowns drawn on a fighter (S50) and counters drawn beside an enemy
// (S54), and the shared enemy entries those rules read. Each boss's own entries and watchers are in its file under
// bespoke/ (bespoke/living_snow.hx, bespoke/fate_weaver.hx and the rest).
//
// DRAFT (bespoke-drafts-6, 2026-12-01), written without the game; nothing here has been run. What was read in the
// decompile and what was reasoned is said beside each rule.
//
// One of the mod's reader files (see manifest.txt), loaded after mechanics.hx and before bespoke/*.hx, whose boss files
// call tba_bossWatch and tba_fxWatch as they load. The HOUSE RULES at the top of core.hx bind it, and it ends with
// "tba ok".
//
// A NEW POINT, "frame" (defined in mechanics.hx since Q7-7's merge, shared with enemies.hx). battle.hx's
// tba_syncBattle calls tba_mechFrame(out, b) once per look at a battle, after the departures, the bleed-out counts
// and the rises, before the end lines. Every handler registered with tba_mechOn("frame", f) is called as
// f("frame", {out: out, battle: b}, "") and gives the line or lines to say, several joined with "\n" ("" says
// nothing). One handler here uses it, for the boss watchers and the effect watchers.
//
// BOSS WATCHERS. tba_bossWatch(classShortName, f): for each fighter holding a skill, trait or relic of that class (its
// short class name: "MagmaBeastForms"), f(fighter, skillObject, battle, memo) is called at every look while the fighter
// is on the field, and gives the line to say ("" nothing). memo is an object kept per fighter and skill: memo.first is
// true at the first call (what is there when first seen is not news), and the watcher keeps what it needs in it
// (memo.phase, memo.on). A fighter's skills are looked through once, when it is first seen.
//
// EFFECT WATCHERS. tba_fxWatch([effect names], f): for each fighter carrying an effect record of one of those names,
// f(fighter, effectRecord, battle, memo) at every look, and once more with effectRecord null when it is gone. memo as
// above, kept per fighter and effect name.
//
// NEW TABLE FIELDS, read here (the header of mechanics.hx should list them when this merges):
//   joinCause   (S49) true or words, on a skill, trait or relic: an arrival on its holder's side is its doing when no
//               fighter of that side other than the holder announced a skill just before: "Toxic Imp joins the battle,
//               Pit Summoner". True: the skill's cause words (cause, say or name).
//   replaceVerb (S49) on the skill a fighter announces just before another takes its place with no death record: the
//               verb of the one line said for both ("Egg A hatches into Spiderling F"). With no replaceVerb, a
//               replacement is "Thrall becomes Zombie, Zombify".
//   goneWord    (S49) on a skill its holder holds: said in place of "dies" or "leaves" when the holder goes ("Shard
//               shatters", "Giant Blob bursts").
//   fells       (S48) on a skill its holder holds. True: a death on the holder's side in a later look than the holder's
//               own death, within six seconds, is said "with" the holder ("Magma Pup A dies, with Magma Beast").
//               A function f(holder, skill), or the name of one registered with tba_mechHandler: while it gives true,
//               a death on the holder's side (the holder's own too) with no hit just before is the skill's doing
//               ("Cultist dies, Soul Pod").

// ---- the frame point ----
tba_bossB = null;          // the battle the lists below belong to
tba_bossLook = 0;          // looks at this battle so far
tba_bossW = [];            // boss watchers: [class short name, f]
tba_bossAt = [];           // this battle: [fighter, skill object, watcher index, memo]
tba_bossSeen = [];         // fighters whose skills were looked through
tba_fxW = [];              // effect watchers: [effect names, f]
tba_fxAt = [];             // this battle: [fighter, effect name, watcher index, memo]
tba_bossSnap = [];         // the fighters as the last look left them: [fighter, side, place, name as said]
tba_bossDoomed = [];       // S50: fighters whose countdown effect just ended: [fighter, effect name, ticks]

tba_bossWatch = function(cls, f) { tba_bossW.push([cls, f]); 0; };
// an effect watcher: [names, f], the entry src\jsync.cpp fx_quiet reads
tba_fxWatch = function(names, f) { tba_fxW.push([names, f]); 0; };
tba_shortCn = function(o) { var n = tba_cn(o); n.substr(n.lastIndexOf(".") + 1); };

// the boss watchers and the effect watchers, as one "frame" handler
// (Q7-7's merge: the point itself, tba_mechFrame, is in mechanics.hx, shared with enemies.hx; this handler keeps
// what the drafted tba_mechFrame did here: the reset at a new battle, the watchers only before the battle's end, and
// the snapshot and look count after them)
tba_bossFrame = function(point, ctx, line) {
  var b = ctx.battle;
  if (b != tba_bossB) { tba_bossB = b; tba_bossLook = 0; tba_bossAt = []; tba_bossSeen = []; tba_fxAt = []; tba_bossSnap = []; tba_bossDoomed = []; }
  // (nobody new, no watched unit or effect, and no effect added: no watcher has anything to look at)
  var r = b.postBattle == true || !(tba_lkRost || tba_lkFx || tba_bossLook == 0 || tba_bossAt.length > 0 || tba_fxAt.length > 0) ? "" : tba_bossWatchers(b);
  // the fighters as this look leaves them, with side and place (S49's replacements compare the next look with these)
  if (tba_lkRost || tba_bossLook == 0) { tba_bossSnap = []; for (c in tba_fighters(b)) { var sn = [c, tba_teamOf(b, c), c.partyPosition, tba_name(c)]; tba_bossSnap.push(sn); } }
  tba_bossLook++;
  r;
};
tba_bossWatchers = function(b) {
  var lines = []; var now = tba_fighters(b);
  // a fighter first seen: its skills looked through once for a watched class
  for (c in now) if (tba_bossSeen.indexOf(c) < 0) {
    tba_bossSeen.push(c);
    if (tba_bossW.length > 0 && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (s != null) {
      var sh = tba_shortCn(s); var wi = 0;
      while (wi < tba_bossW.length) { if (tba_bossW[wi][0] == sh) { var at = [c, s, wi, {first: true}]; tba_bossAt.push(at); } wi++; }
    }
  }
  for (w in tba_bossAt) if (now.indexOf(w[0]) >= 0) {
    var r = ""; try { r = tba_bossW[w[2]][1](w[0], w[1], b, w[3]); } catch (ex:Dynamic) { r = ""; }
    w[3].first = false;
    if (r != null && Std.string(r) != "") lines.push(Std.string(r));
  }
  // the effect watchers
  if (tba_fxW.length > 0) tba_fxWatchRun(now, b, lines);
  lines.join("\n");
};
// (perf/look-checks-native step 15, 2026-12-23) THE EFFECT WATCHERS' WALK, lifted out of tba_bossWatchers as it was, line for
// line, and called from the same place: for each unit of now, each effect record whose name a watcher lists, its slot in
// tba_fxAt (found or made) and its watcher's line once a look; then each slot not seen told once with no record and dropped.
// Its lines go on lines, as before.
tba_fxWatchRun = function(now, b, lines) {
  var seenNow = [];
  for (c2 in now) if (c2.battleEffects != null && c2.battleEffects.effects != null) for (e in c2.battleEffects.effects) if (e != null && e.skill != null) {
    var en = Std.string(e.skill.get_name()); var wj = 0;
    while (wj < tba_fxW.length) {
      if (tba_fxW[wj][0].indexOf(en) >= 0) {
        var slot = null; for (fa in tba_fxAt) if (slot == null && fa[0] == c2 && fa[1] == en) slot = fa;
        if (slot == null) { slot = [c2, en, wj, {first: true, opening: tba_bossLook == 0}]; tba_fxAt.push(slot); }
        if (seenNow.indexOf(slot) < 0) {
          seenNow.push(slot);
          var r2 = ""; try { r2 = tba_fxW[wj][1](c2, e, b, slot[3]); } catch (ex2:Dynamic) { r2 = ""; }
          slot[3].first = false;
          if (r2 != null && Std.string(r2) != "") lines.push(Std.string(r2));
        }
      }
      wj++;
    }
  }
  // an effect gone: its watcher is told once with no effect, then the slot is dropped
  var keep = [];
  for (fa2 in tba_fxAt) {
    if (seenNow.indexOf(fa2) >= 0) keep.push(fa2);
    else { var r3 = ""; try { r3 = tba_fxW[fa2[2]][1](fa2[0], null, b, fa2[3]); } catch (ex3:Dynamic) { r3 = ""; } if (r3 != null && Std.string(r3) != "") lines.push(Std.string(r3)); }
  }
  tba_fxAt = keep;
  0;
};
tba_mechOn("frame", tba_bossFrame);


// ---- S50: a countdown that downs its carrier (Seal Fate, Doom Lance; bespoke/fate_weaver.hx watches them) ----
// tba_bossDoomNames: the effect names whose end downs the carrier. The downed line names the countdown when the
// carrier held one at the last look and holds it no more, or lost it in the last three seconds.
tba_bossDoomNames = [];


// ---- shared enemy entries (the enemy census; class keys where the display name is shared or unsure) ----
// S48: the Boss trait (BossLeader, display name "Boss": "When this enemy dies, all other enemies also die."; read).
tba_mechAdd("class:BossLeader", {fells: true});
// S49: hatching and turning into another (read: HatchSpiderling and HatchMaggot, both named "Hatch", end the Egg's
// effects and add the newcomer at the Egg's place with addParties; Metamorphosis adds a Gorgeworm in the Maggot's place)
tba_mechAdd("Hatch", {replaceVerb: "hatches into"});
tba_mechAdd("Metamorphosis", {replaceVerb: "becomes"});
// splits (read: BigSlimeSplit.doSplit, MedSlimeSplitTop and Bottom doSplit, ShardShatter.doSplit; the Giant Blob's
// Burst record was heard: "Giant Blob: Burst."). The split fighter's going is its own word; a newcomer landing in its
// place is said with it ("Giant Blob bursts into Med Blob").
tba_mechAdd("class:BigSlimeSplit", {goneWord: "bursts", replaceVerb: "bursts into"});
tba_mechAdd("class:MedSlimeSplitTop", {goneWord: "splits", replaceVerb: "splits into"});
tba_mechAdd("class:MedSlimeSplitBottom", {goneWord: "splits", replaceVerb: "splits into"});
tba_mechAdd("class:ShardShatter", {goneWord: "shatters", replaceVerb: "shatters into"});
// zombies raised in a fallen fighter's place by the Obelisk (read: Zombify.handleCounterPassive shows its banner, then
// addParties "Zombie" where the downed fighter stood, and gives it a free turn)
tba_mechAdd("class:Zombify", {joinCause: true});

"tba ok"
