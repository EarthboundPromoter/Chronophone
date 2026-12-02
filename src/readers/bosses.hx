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
tba_bossFallen = [];       // S48: holders of a `fells: true` skill that died: [fighter, side, look, ticks]
tba_bossDoomed = [];       // S50: fighters whose countdown effect just ended: [fighter, effect name, ticks]

tba_bossWatch = function(cls, f) { tba_bossW.push([cls, f]); 0; };
tba_fxWatch = function(names, f) { tba_fxW.push([names, f]); 0; };
tba_shortCn = function(o) { var n = tba_cn(o); n.substr(n.lastIndexOf(".") + 1); };
// a fighter's side (1 the party, 2 the enemies); one no longer in a team keeps the side the last look saw it on
tba_bossSide = function(b, c) {
  var r = tba_teamOf(b, c);
  if (r == 0) for (s in tba_bossSnap) if (r == 0 && s[0] == c) r = s[1];
  r;
};

// the boss watchers and the effect watchers, as one "frame" handler
// (Q7-7's merge: the point itself, tba_mechFrame, is in mechanics.hx, shared with enemies.hx; this handler keeps
// what the drafted tba_mechFrame did here: the reset at a new battle, the watchers only before the battle's end, and
// the snapshot and look count after them)
tba_bossFrame = function(point, ctx, line) {
  var b = ctx.battle;
  if (b != tba_bossB) { tba_bossB = b; tba_bossLook = 0; tba_bossAt = []; tba_bossSeen = []; tba_fxAt = []; tba_bossSnap = []; tba_bossFallen = []; tba_bossDoomed = []; }
  var r = b.postBattle == true ? "" : tba_bossWatchers(b);
  // the fighters as this look leaves them, with side and place (S49's replacements compare the next look with these)
  tba_bossSnap = [];
  for (c in tba_fighters(b)) { var sn = [c, tba_teamOf(b, c), c.partyPosition, tba_name(c)]; tba_bossSnap.push(sn); }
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
  if (tba_fxW.length > 0) {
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
  }
  lines.join("\n");
};
tba_mechOn("frame", tba_bossFrame);

// ---- S49: arrivals with no skill record of their own, and fighters replaced in place ----
// (read: BattleState.addParties is the one call behind every arrival here, LivingSnowForms.doPhase2, Nestled.onTurnStart,
// PitSummoner.onBattleStart and handleCounterPassive, HatchSpiderling.proc, Metamorphosis.proc, Zombify, ShardShatter.doSplit;
// the census observed that it writes a join record, and that it takes away whoever stands in a place it fills, silently.)
tba_bossRecent = function(b) {
  tba_lastSkill != null && tba_cn(tba_lastSkill) != "String" && tba_lastActor != null && b.battleTurns.length == tba_lastTurns && FlxG.game.ticks - tba_lastSkillAt < 4000;
};
// the record just before a join record in the battle's record list, passing over other joins (several fighters join
// in a row), or null: what the arrival came with
tba_bossJoinPrev = function(b, rec) {
  var all = []; for (t in b.battleTurns) if (t != null && t.actions != null) for (x in t.actions) all.push(x);
  var i = all.indexOf(rec) - 1; var r = null;
  while (rec != null && i >= 0 && r == null) { if (all[i] != null && all[i].type != 6) r = all[i]; i--; }
  r;
};
tba_bossJoin = function(b, c, rec, line) {
  var r = line; var side = tba_teamOf(b, c); var now = tba_fighters(b); var recent = tba_bossRecent(b);
  var prev = tba_bossJoinPrev(b, rec); var prevSkill = prev != null && prev.type == 0 ? prev.character : null;
  // the cause: a skill a fighter of this side holds whose entry says joinCause, unless the arrival came straight after
  // a skill record of another fighter of this side, which says what brought it ("Broodmother: Spawn Eggs." then "Egg A
  // joins the battle."). (The join record's own skill is not used: whether join records carry one is not read, and hero
  // summons' joins, heard plain, must not change.)
  var holder = null; var cause = "";
  // (Q7-7: the holders the last look saw on this side count too: the Hell Pit leaves the field in the same moment as
  // its last wave, the General, arrives)
  var pool = []; for (h0 in now) pool.push(h0); for (s0 in tba_bossSnap) if (s0[1] == side && pool.indexOf(s0[0]) < 0) pool.push(s0[0]);
  for (h in pool) if (cause == "" && h != c && tba_bossSide(b, h) == side && Reflect.field(h, "allSkills") != null) for (hs in h.allSkills()) if (cause == "" && hs != null) {
    var he = tba_mechOfSkill(hs); var jc = tba_mf(he, "joinCause");
    if (jc != null && Std.string(jc) != "false") { holder = h; cause = Std.string(jc) == "true" ? tba_mechCause(he, Std.string(hs.get_name())) : Std.string(jc); }
  }
  if (cause != "" && prevSkill != null && prevSkill != holder && prevSkill != c && tba_teamOf(b, prevSkill) == side) cause = "";
  // an enemy that stood in this place at the last look and is gone now with no death line, not a summon, is replaced
  // when the arrival came with its own skill (Hatch, Metamorphosis, Shatter, Burst: the record just before, or the
  // skill it announced just before) or it lay downed with a joinCause holder on its side (the Obelisk's Zombify).
  // Others taken away by an arrival (a forced mixed party under a Giant Blob's split, acceptance 28) keep S30's
  // departure line ("Blob A leaves, Burst").
  var old = null;
  if (side == 2) for (s in tba_bossSnap) if (old == null && s[0] != c && s[1] == side && s[2] == c.partyPosition && now.indexOf(s[0]) < 0 && tba_goneSaid.indexOf(s[0]) < 0 && s[0].isDead != true && s[0].isSummoned != true && (prevSkill == s[0] || (recent && tba_lastActor == s[0]) || (s[0].isDowned == true && cause != ""))) old = s;
  if (old != null) {
    // one line for both ends. The verb: the replaced fighter's own skill says it ("Hatch": "hatches into"); with no
    // verb, "becomes" with that skill as the cause (Crawl), else with the joinCause (Zombify)
    var verb = ""; var vc = cause; var osk = prevSkill == old[0] ? prev.skill : (recent && tba_lastActor == old[0] ? tba_lastSkill : null);
    if (osk != null && tba_cn(osk) != "String") {
      var ve = tba_mechOfSkill(osk); var vv = tba_mf(ve, "replaceVerb");
      if (vv != null) verb = Std.string(vv);
      else vc = tba_mechCause(ve, Std.string(osk.get_name()));
    }
    r = old[3] + " " + (verb == "" ? "becomes" : verb) + " " + tba_name(c) + (verb == "" && vc != "" ? ", " + vc : "");
    tba_goneSaid.push(old[0]);
  }
  else if (cause != "" && r == tba_name(c) + " joins the battle") r += ", " + cause;
  r;
};

// ---- S49 and S48: how a fighter goes ----
// goneWord: the holder's own word in place of "dies" or "leaves" ("Shard shatters"). Otherwise S48's fall: a death
// on a side whose boss died at an earlier look ("with Magma Beast"), or while a `fells` function holds ("Soul Pod").
tba_bossGone = function(b, c, kind, line) {
  var r = line; var nm = tba_name(c); var side = tba_bossSide(b, c);
  if (StringTools.startsWith(r, nm + " " + kind)) {
    var gw = ""; var fellsMe = false;
    if (Reflect.field(c, "allSkills") != null) for (gs in c.allSkills()) if (gs != null) {
      var ge = tba_mechOfSkill(gs); var gv = tba_mf(ge, "goneWord");
      if (gv != null && gw == "") gw = Std.string(gv);
      if (tba_mf(ge, "fells") == true) fellsMe = true;
    }
    if (gw != "") r = nm + " " + gw;
    else if (kind == "dies") {
      // a boss's own death: noted, so the deaths of its side that follow name it
      if (fellsMe) { var fn = [c, side, tba_bossLook, FlxG.game.ticks]; tba_bossFallen.push(fn); }
      var fw = tba_bossFell(b, c, side);
      if (fw != "") r = nm + " dies, " + fw;
    }
  }
  r;
};
tba_bossFell = function(b, c, side) {
  var r = "";
  // a boss of this side that died at an earlier look, in the last six seconds (BossLeader.onDeathPassive starts a
  // timer, then calls Character.handleBleedOut on every other active member: read)
  for (f in tba_bossFallen) if (r == "" && f[0] != c && f[1] == side && f[2] < tba_bossLook && FlxG.game.ticks - f[3] < 6000) r = "with " + tba_name(f[0]);
  // a `fells` function that holds now, on a fighter of this side, the dying one too, for a death with no hit just
  // before (the Soul Pod at full charge: XendrosPod.handleCounterPassive bleeds out its party, then Xendros himself)
  if (r == "" && (tba_hitRing.length == 0 || tba_hitRing[tba_hitRing.length - 1] != c)) {
    var pool = []; for (s in tba_bossSnap) if (s[1] == side) pool.push(s[0]);
    if (pool.indexOf(c) < 0) pool.push(c);
    for (h in pool) if (r == "" && Reflect.field(h, "allSkills") != null) for (hs in h.allSkills()) if (r == "" && hs != null) {
      var he = tba_mechOfSkill(hs); var fv = tba_mf(he, "fells");
      if (fv != null && fv != true && Std.string(fv) != "true") {
        if (tba_cn(fv) == "String") fv = tba_mechFns.get(fv);
        var yes = false; if (fv != null) { try { yes = fv(h, hs) == true; } catch (ex:Dynamic) { yes = false; } }
        if (yes) r = tba_mechCause(he, Std.string(hs.get_name()));
      }
    }
  }
  r;
};

// ---- S50: a countdown that downs its carrier (Seal Fate, Doom Lance; bespoke/fate_weaver.hx watches them) ----
// tba_bossDoomNames: the effect names whose end downs the carrier. The downed line names the countdown when the
// carrier held one at the last look and holds it no more, or lost it in the last three seconds.
tba_bossDoomNames = [];
tba_bossDowned = function(b, c, line) {
  var r = line; var dn = "";
  var held = []; if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null) held.push(Std.string(e.skill.get_name()));
  for (fa in tba_fxAt) if (dn == "" && fa[0] == c && tba_bossDoomNames.indexOf(fa[1]) >= 0 && held.indexOf(fa[1]) < 0) dn = fa[1];
  for (d in tba_bossDoomed) if (dn == "" && d[0] == c && FlxG.game.ticks - d[2] < 3000) dn = d[1];
  if (dn != "" && r == tba_name(c) + " downed") r += ", " + tba_mechCause(tba_mech(dn), dn);
  r;
};

// the record lines: joins (S49), dies and leaves (S49, S48), downed (S50)
tba_bossRecord = function(point, ctx, line) {
  var r = line; var c = ctx.who; var b = Reg.getBattleState();
  if (b != null && c != null && r != null && r != "") {
    if (ctx.kind == "joins") r = tba_bossJoin(b, c, ctx.record, r);
    else if (ctx.kind == "dies" || ctx.kind == "leaves") r = tba_bossGone(b, c, ctx.kind, r);
    else if (ctx.kind == "downed") r = tba_bossDowned(b, c, r);
  }
  r;
};
tba_mechOn("record", tba_bossRecord);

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
