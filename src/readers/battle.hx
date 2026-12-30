// readers/battle.hx - THE BATTLE STREAM: the battle events queue, the record lines (skills, downed, death, revive, free
// turns, joins), departures, effect gains and losses, the number lines and their causes, the banner, the hero turn
// line and the per-frame battle look.
//
// One of the mod's reader files, split by area from the single readers.hx (Q7-R, 2026-12-01). The library runs
// every file through the game's own script interpreter in the order of manifest.txt. The functions are globals,
// so any file may call any other's. The HOUSE RULES at the top of core.hx bind every file. Each file ends with
// "tba ok", so the library can tell that it ran to its end.

// ---- battle events: the objects the battle hooks noted this frame, in order, as [hook number, object] pairs
// Every look empties the queue (tba_battleEvents in battle, tba_syncBattle when no battle is up), so it holds one
// frame's notes, at most 640. A look that keeps failing before it gets there would let the queue grow for as long as
// the failure lasts, holding every object in it alive; so only the newest 1000 are kept (2026-12-06, the crash batch,
// which also removed tba_evlast: a copy of the last 60 that nothing read).
tba_jnOn = false;      // (dev build only, tba_jn: the battle journal's switch and the old readers' inferences for its shadow, journal.hx; left out of the ride build and a release)
tba_evq = [];
// (2026-12-06) A tutorial's notes (its name, and every dialogue screen made) go to the tutorials' own list, on any screen,
// never into the queue (core.hx, TUTORIALS); a name and its screen always come in the same frame's notes.
tba_events = function(a) {
  var i = 0;
  while (i + 1 < a.length) { var pair = [a[i], a[i + 1]]; if (tba_tutOwn(a[i], a[i + 1])) tba_tutNote(a[i], a[i + 1]); else tba_evq.push(pair); i += 2; }
  tba_tutName = null;
  if (tba_evq.length > 1000) tba_evq = tba_evq.slice(tba_evq.length - 1000);
  0;
};

// =====================================================================================================
// BATTLE: the live combat stream. Composed for live play, never copied from the battle log screen.
// Sources: the battle's own record list (a skill used, downed, death, revive, free turn, a fighter joining), read
// when a battle hook has fired; the number object at the moment its number appears (each hit, heal, miss); the
// floating word objects; and each fighter's effect list, compared when the game's effect functions ran.
// Verbosity: 1 skills and downed, death, revive, joins; 2 adds hits, heals, misses, effects and outcome words;
// 3 adds the attribute popups.
// =====================================================================================================
tba_b = null; tba_turnChar = null; tba_turnCount = -1; 
tba_postSaid = false;      // names of skills just spoken from the record list, so the banner does not say them again
// (2026-12-07, items 50 and 52) every popup word the game can draw, by its full name. The game draws a popup
// from two tables, each word with "+" or "-" after it: the nine attributes (hitfx.AttributeBuff, BuffArrows.hx L229,
// which AttributeDebuff reads too) and the other stats (hitfx.OtherBuff, BuffArrows.hx L270, which OtherDebuff reads
// too; CharacterActor.update L1620 to L1652 picks the table and the sign). A short form is said in full (POW Power, CRIT
// Critical hit, HEAL Healing, ALL All attributes, as the effect pictures describe it); a whole word as it is, cased as
// words ("HP REGEN" HP regen, not "Hp regen"; "MAX HP" Max HP, as the game's effect descriptions write it). A word the
// tables lack (a later version's) is cased the same way (tba_popName).
tba_attr = new haxe.ds.StringMap();
for (pa in [["POW", "Power"], ["TGH", "Toughness"], ["END", "Endurance"], ["FCS", "Focus"], ["DSC", "Discipline"], ["WIS", "Wisdom"], ["SPD", "Speed"], ["AGI", "Agility"], ["TEC", "Technique"],
    ["ALL", "All attributes"], ["ATTACK", "Attack"], ["BLOCK", "Block"], ["BLADE", "Blade"], ["CRIT", "Critical hit"], ["DODGE", "Dodge"], ["DEATH", "Death"], ["FREE TURN", "Free turn"],
    ["HEAL", "Healing"], ["MAX HP", "Max HP"], ["MAX MP", "Max MP"], ["NO DEATH", "No death"], ["ACCURACY", "Accuracy"], ["HONOR", "Honor"], ["HP STEAL", "HP steal"], ["PAIN", "Pain"],
    ["PIETY", "Piety"], ["PIERCE", "Pierce"], ["PROTECT", "Protect"], ["RESOLVE", "Resolve"], ["ERRATIC", "Erratic"], ["HP REGEN", "HP regen"], ["RESIST", "Resist"], ["SPELL", "Spell"],
    ["STAMINA", "Stamina"], ["ROOTED", "Rooted"], ["PROGRESS", "Turn progress"], ["LIGHTNING", "Lightning"], ["RAM", "RAM"], ["NIRVANA", "Nirvana"], ["DOOM", "Doom"]]) tba_attr.set(pa[0], pa[1]);
// (perf stage 6, tba_jr, part B: tba_popName is copied in the dll, src\jreads.cpp Reads::pop_name, its text pinned in src\jreads_pins.h; its table tba_attr handed over with the reads tables, journal.hx tba_jrdTables; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_popName = function(stem) {
  var r = tba_attr.get(stem);
  if (r == null) {
    var ws = [];
    for (p in stem.split(" ")) if (p != "") ws.push(p == "HP" || p == "MP" ? p : (ws.length == 0 ? p.charAt(0).toUpperCase() + p.substr(1).toLowerCase() : p.toLowerCase()));
    r = ws.join(" ");
  }
  r;
};

// (tba_fighters and tba_fxList are answered by the dll, src\jsync.cpp, these the way back: sync.hx tba_lkSwitch; an edit here changes both)
tba_fighters0 = function(b) {
  var r = [];
  for (c in b.team1) if (c != null && !c.isDummy) r.push(c);
  for (c in b.team2) if (c != null && !c.isDummy) r.push(c);
  r;
};
tba_fighters = tba_fighters0;
tba_fxList0 = function(fx) {
  var r = [];
  if (fx != null && fx.effects != null) for (e in fx.effects) if (e != null && e.skill != null && e.iconOnly != true) r.push(Std.string(e.skill.get_name()));
  r;
};
tba_fxList = tba_fxList0;
tba_cline = function(out, text) { if (text != null && text != "") out.push(["Q", "combat", "word", text, ""]); };      // a battle line, said with the look's
// a fighter's name in battle speech. The game gives copies and husks the very name of the hero they copy, so
// (default chosen 2026-12-01, for the owner's ear): a copy made by its own hero (Mirror Image) is "Viper's image";
// an enemy copy of a hero made by a hologram skill is "hologram of Iana"; any other enemy-side fighter whose name
// is also a hero's or a hero summon's on the party's side (a husk, a clone, the Ranger husk's Cana) is "enemy Cana".
// (perf stage 6, tba_jr: tba_name is copied in the dll, src\jreads.cpp Reads::name_of, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
// (perf/look-checks-native step 17) src\jsync.cpp depart_quiet compares the names as last looked with the reads family's copy
// (jreads.cpp Reads::name_of, through Reads::unit_name; its pin above covers both)
tba_name = function(c) {
  var r = c == null ? "someone" : Std.string(c.name);
  var b = c == null ? null : Reg.getBattleState();
  if (b != null && c.isDummy != true) {
    var sm = Reflect.field(c, "summoner"); var side = tba_teamOf(b, c);
    if (c.isSummoned == true && sm != null && Std.string(sm.name) == r && side != 0 && tba_teamOf(b, sm) == side) r = r + "'s image";
    else if (side == 2) {
      var clash = false; for (a in b.team1) if (a != null && a.isDummy != true && Std.string(a.name) == r) clash = true;
      var smc = sm == null ? "" : tba_cn(sm).toLowerCase();
      if (clash) r = (c.isSummoned == true && (smc.indexOf("holo") >= 0 || smc.indexOf("ultradrone") >= 0)) ? "hologram of " + r : "enemy " + r;
    }
  }
  r;
};

// (perf stage 6, tba_jr, part B: tba_wordSpoken is copied in the dll, src\jreads.cpp Reads::word_spoken, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_wordSpoken = function(w) {
  var r = w; var last = w.charAt(w.length - 1);
  if (last == "+" || last == "-") r = tba_popSay(tba_popName(StringTools.trim(w.substr(0, w.length - 1))), last == "+" ? "up" : "down");
  else r = w.toLowerCase();      // (any other word lowercase, as before: his ruling of 2026-12-14. The RESISTED and IMMUNE lines are matched in lowercase, enemies.hx, journal_effects.hx, journal_compose.hx)
  r;
};
// an attribute pop-up's words: the stat's name and "up" or "down", or words of its own (tba_popOwn: [name, up or down,
// words]). DEATH- (the attribute "death": "Instantly die instead of bleeding out when downed.") is "skip bleed out" (his
// ruling of 2026-12-14: "Jack: skip bleed out."). The composer's hand-in knows a stat word's line by these words too
// (journal_compose.hx tba_jcStatLine), so a word added here is muted there
tba_popOwn = [["Death", "down", "skip bleed out"]];
// (perf stage 6, tba_jr, part B: tba_popSay is copied in the dll, src\jreads.cpp Reads::pop_say, its text pinned in src\jreads_pins.h; its table tba_popOwn handed over with the reads tables, journal.hx tba_jrdTables; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_popSay = function(nm, d) { var r = nm + " " + d; for (o in tba_popOwn) if (o[0] == nm && o[1] == d) r = o[2]; r; };

// the skill records handed over since the last look (journal.hx tba_jrHand): who acted last and with what, for the turn
// line and for a skill whose own pick is said (mechanics.hx tba_pickCheck). Its line is the composer's
tba_battleRecords = function(out, b) {
  var as = tba_lkActs; tba_lkActs = [];
  if (as.length > 0 && tba_ctrHeld.length > 0) { for (ch3 in tba_ctrHeld) tba_cline(out, ch3[1]); tba_ctrHeld = []; }
  for (a in as) {
    var tsc = b.selectedCharacter; var sn = a.skill == null ? "" : Std.string(a.skill.get_name());
    // (a unit put elsewhere in another's turn, the game's Shift: a move, not an act of its own)
    var forced = (sn == "Shift" || (a.skill != null && tba_cn(a.skill) == "timegame.skills.Shift")) && tsc != null && a.character != null && tsc != a.character && tsc.isDummy != true && b.postBattle != true;
    if (!forced) {
      var mx = tba_mechOfSkill(a.skill);
      if (tba_mf(mx, "pick") != null && a.skill != null && tba_cn(a.skill) != "String") tba_pickNote(mx, a);
      tba_lastActor = a.character; tba_lastSkill = a.skill;
      if (tba_skipWho != null) tba_skipActed = true;
      var lgl = tba_lastGaspLine(b, a.character); if (lgl != "") tba_cline(out, lgl);
    }
  }
  0;
};
tba_lkPlace = false;      // (whether the battlefield's own effects are to be looked at)
// the words for the names held (ps, as tba_joinPend holds them): [the line, the line with every name in full]. The
// composer says an arrival with no join record in them too (journal_compose.hx tba_jcArrival)
// (perf stage 6, tba_jr, part B: tba_joinText is copied in the dll, src\jreads.cpp Reads::join_text, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_joinText = function(ps) { var g = tba_namesJoin(ps); var n = ps.length; (g != ps.join(", ") ? g : (n == 2 ? ps[0] + " and " + ps[1] : ps.slice(0, n - 1).join(", ") + ", and " + ps[n - 1])) + " join the battle"; };
// ---- (2026-12-07, item 49 (5)) NO LOSSES WHILE DOWNED. Item 20 (C4 extended) left out a fighter's lost effects only
// within the action that downed it, and the action ended with the turn (tba_burstTurnEnd). The game takes a downed
// fighter's effects in Character.handleDowned (BattleEffects.endAllEffects, keeping only those marked noRemoveOnDowned),
// which waits, on a timer, until the figure has finished its animation (Character.hx 3111 to 3119, read): so the clearing
// came after the turn had passed in 2 of 34 downings (heard in play, 2026-12-06: "Claire downed." then, the turn over, "Claire
// loses Quantum Mechanics, Life Support System, Reflector Shield, Hydraulic Suit x2, Flame Jet." and "Claire loses
// Adaptive Armor."). Now a fighter whose downed or death record was read has no loss lines while it stays downed or
// dead, whenever the game takes the effects; standing again, it is said as anyone. Picture losses the same (floating.hx).
// (polish item 37, 2026-12-10, settled by the owner's rulings: "nothing about a downed unit is cut by kind") A downed
// HERO's losses are said: the game ends them for good at the downing (BattleEffects.endAllEffects; a revival restores
// none, only traits add their standing effects again), so the quiet hid a lasting change. As the 12-06 build said it,
// "Iana loses Iana's Bow x10, Howl." after "Iana downed.". An enemy's stay quiet.
// (tba_downAt, polish item 37: the last downed or death record read, [ticks, unit], for Combust's revive below)
tba_downQuiet = [];
// (review fix, 2026-12-10, owner: "Event, then state") A LOSS AFTER ITS DOWNING. A hero's losses are said (above), in the
// look that reads them, and the downed and bleed-out lines at the look's end (tba_endFlush), so when the game took the
// effects in the frame of the downing the losses came before "[unit] downed."; a frame later, after it (12-06 121928 7409
// to 7411 "Iana downed." "Iana: bleed out 3." "Iana loses Iana's Bow x10, Howl.", one frame on; 14 such in the 12-06
// logs, every one a frame later). Now a loss of a unit whose downed or death record was read in the same look waits for
// the end lines, so it is always downed, bleed out (said in the downing's frame in all 166 downings of the logs that have
// one), then the losses. An enemy's stay unsaid (tba_lossQuiet).
tba_downLook = [];      // the units whose downed or death record was read in this look
tba_afterDown = [];     // their losses read in this look: ["run", who, what] (grouped as losses are) or ["line", text]
tba_lossQuiet = function(c) {
  var r = false; var qb = Reg.getBattleState();
  if (c != null && !(qb != null && c.isDummy != true && tba_teamOf(qb, c) == 1)) {
    if (tba_actDead.indexOf(c) >= 0) r = true;
    var qi = tba_downQuiet.indexOf(c);
    if (qi >= 0) { if (c.isDowned == true || c.isDead == true) r = true; else tba_downQuiet.splice(qi, 1); }
  }
  r;
};
// ---- (2026-12-06) THIS ACTION'S RECORDS: the fighters the records of the action under way landed on (a hit, not a
// miss: tba_actHit), its nullify records ([fighter, given a word, skill name]: tba_actNull) and its death records
// (tba_actDead; since 2026-12-06, item 20, its downed records too). An action runs from a skill record to the next one
// or to the turn's passing. Read by the floating words (tba_wordFighter), the resist word's cause (enemies.hx, B4) and
// the lost effects at a death or a downing (C4).
tba_actDead = [];
// ---- (polish item 2, owner 2026-12-10) SHIELDS. A hit a shield takes writes a nullify record (type 7) naming the
// shield as its skill; the game then draws "Blocked" over the unit (one number for all of a strike's blocks on it).
// The blocked line had named the shield from a table, against the unit's live effects, and so missed most (a name not
// in the table, a shield used up by the hit, a party's shield on its caster): "Venom Queen: blocked." Now:
// - the shield is named from its record ("Venom Queen: blocked, Carapace."); a hit the shield took only part of (its
//   record followed at once by the rest of the hit on the same unit, same type) names it on the rest's line, as a
//   reducer's always did ("Wensho takes 47 Fire, Stoneskin");
// - a block is said with its strike, in landing order, like any hit (it had come alone at its drawn number); the drawn
//   "Blocked" number is then not said again;
// - on the last line of a strike for that shield: what is left, read live so it matches the game's own figure ("Blocks
//   up to 120 damage": Std.int of the effect's data, "120 left"), or the uses left ("2 uses left", "1 use left": Block,
//   Barricade, Junk Armor); nothing for the others (one-shot, chance, reducers; Infinity Barrier its name only). Never a
//   value worked back from the records (owner: "left" only on the last blocked hit of the strike);
// - a shield the strike used up (lost in the same action as one of its records) is "broken" on the hit that used it up,
//   "Venom Queen takes 80, Carapace broken." (or "Venom Queen: blocked, Block broken." for a last use), in place of
//   "left"; its loss line and Carapace's "Block down" popup from that hit are not said (the ending said once). A shield
//   ending any other way keeps its loss line. The break splits the strike as a proc does: the hits before it as one
//   line, the break line, the hits after it as another (owner: "It would split the way other proc kinds of things do").
// A nullify record is a block unless its skill is an immunity: the game's Damage.invalidate takes an `immune` flag, and
// the classes that set it (read in the decompiles: the flag passed as 0x100, set and true) draw the word IMMUNE, not
// "Blocked", and stop the whole hit. Absorb Fire was read; the other Absorb traits are taken to match it. Every other
// class that writes the record (Carapace, Block, Barricade, No-Sell, Junk
// Armor, Bone Shield, Channel and the rest) passes it unset, and the game draws "Blocked". A class not read counts as a
// block. (The record's own Damage does not carry wasBlocked: the game sets it on the drawn number's Damage only.)
tba_immuneCls = new haxe.ds.StringMap();
for (iq in ["timegame.traits.enemy.AbsorbFire", "timegame.traits.enemy.AbsorbDark", "timegame.traits.enemy.AbsorbHoly", "timegame.traits.enemy.AbsorbIce", "timegame.traits.enemy.AbsorbLightning", "timegame.traits.enemy.AbsorbMPDamage", "timegame.traits.enemy.AbsorbPoison", "timegame.traits.Mindless", "timegame.traits.ThickSkull", "timegame.traits.AlienDNA", "timegame.traits.Daywalker", "timegame.traits.Desiccated", "timegame.traits.EnergyBody", "timegame.traits.Incorruptible", "timegame.traits.Interdimensional", "timegame.traits.PsionicShield", "timegame.traits.Soulless", "timegame.traits.Spritely", "timegame.traits.SteamTanks", "timegame.traits.UndeadCurse", "timegame.skills.DrawSoul", "timegame.skills.defend.Bloodlet", "timegame.skills.tbreak.Metabolism", "timegame.traits.Bloodline"]) tba_immuneCls.set(iq, true);
tba_isNum = function(v) { var k = v == null ? "" : Std.string(Type.typeof(v)); k == "TFloat" || k == "TInt"; };
// the effect shield skill sk keeps: on the unit, its party's list, or its caster (Bunker, Psi Barrier)
tba_shieldEffect = function(c, sk) {
  var r = null; var lists = [];
  if (c != null && Reflect.field(c, "battleEffects") != null) lists.push(c.battleEffects);
  var pt = c == null ? null : Reflect.field(c, "party"); var pfx = pt == null ? null : Reflect.field(pt, "battleEffects"); if (pfx != null) lists.push(pfx);
  var ow = Reflect.field(sk, "character"); if (ow != null && ow != c && Reflect.field(ow, "battleEffects") != null) lists.push(ow.battleEffects);
  for (fx in lists) if (r == null && fx.effects != null) for (ef in fx.effects) if (r == null && ef != null && ef.skill == sk) r = ef;
  r;
};
// (Q7-8, S29) whether an effect name is a death mark now: its entry's `deathMark`, and, when that is a level, some
// fighter on the field holding the skill of that name at that level or more
tba_deathMark = function(n, b) {
  var dmv = tba_mechGet(n, "deathMark", null); var r = false;
  if (dmv == true) r = true;
  else if (dmv != null && b != null) for (f in tba_fighters(b)) if (!r && Reflect.field(f, "allSkills") != null) for (s in f.allSkills()) if (!r && s != null && Std.string(s.get_name()) == Std.string(n) && Reflect.field(s, "level") != null && s.level >= dmv) r = true;
  r;
};
tba_lastActor = null; tba_lastSkill = null; 


// whose effect list: its fighter, or, for a list with no fighter (a party effect: the General's Bunker, Command and
// Strategize, seen live), "All allies" or "All enemies" (2026-12-10, polish item 15, owner: "'The enemy party' is a
// terrible construction. All enemies: X probably saves syllables.", "We would do the same for allies. All allies:"; it
// had been "the party" and "the enemy party"). The words take a plural verb, tba_sideWho.
// (perf stage 6, tba_jr, part C: tba_fxWho is copied in the dll, src\jreads.cpp Reads::fx_who, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_fxWho = function(o) {
  var c = o == null ? null : o.character; var p = o == null ? null : Reflect.field(o, "party");
  c != null ? tba_name(c) : (p != null && p == Reg.party ? "All allies" : (p != null ? "All enemies" : "someone"));
};
// whether w is a side's words from tba_fxWho, which take a plural verb: "All allies lose Smoke Grenade."
// (perf stage 6, tba_jr, part B: tba_sideWho is copied in the dll, src\jreads.cpp Reads::side_who, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_sideWho = function(w) { w == "All allies" || w == "All enemies"; };
// (rebuild battle-a, 2026-12-11) a unit whose name is plural takes a plural verb, as a side's words do: "The Twins gain a
// free turn, Awaken Twin." (it had been "The Twins gains"). The one such name met (B158).
tba_pluralNames = ["The Twins"];
// (perf stage 6, tba_jr, part B: tba_pluralWho is copied in the dll, src\jreads.cpp Reads::plural_who, its text pinned in src\jreads_pins.h; tba_pluralNames handed over with the reads tables, journal.hx tba_jrdTables; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_pluralWho = function(w) { tba_sideWho(w) || tba_pluralNames.indexOf(w) >= 0; };
tba_lookN = 0;      // the looks counted (tba_syncBattle), so records read in one look are known as one moment
// ---- (2026-12-10, polish fix 1) A PASSIVE'S DISPEL AT ITS HOLDER'S TURN START. Shed Skin ("Dispel one Debuff at the
// start of turn and heal for 20% of missing HP for each removed.", 2 and 3 debuffs at levels 2 and 3; ShedSkin.onTurnStart
// L39 to L50: removeDebuff, then the heal) and Life Support System ("Regenerate 10% of missing HP at the start of every
// turn.", from level 2 "Removes one debuff"; LifeSupportSystem.onTurnStartEffect L75 to L82: the heal, then
// removeDebuff) take a debuff at their holder's turn start, with no skill record to name. The loss was said bare, and
// before the heal line that names the passive: "Seth loses Venom Spray." "Seth heals 27, Shed Skin." (12-08 225309 9954,
// 9956); "Claire loses Venom Spray." "Claire heals 11, Life Support System." (12-09 132513 14283, 14285). The polish/effects
// build had said the loss after the heal only because any event on the unit released it; the wait keyed to the cause
// (accf174) undid that. Now the loss names the passive and waits for its heal line: "Seth heals 27, Shed Skin." "Seth
// loses Venom Spray, Shed Skin." At full HP there is no heal (12-09 191213 887, "Seth loses Zombie Bite." at HP
// 1499/1499 with no heal record, taken for Shed Skin's doing, reasoned): the loss waits for the hero's turn line, which
// says it first, or an enemy's first skill record. Tied to events, never a time. The cause applies when the unit's turn has begun and it has had no skill record
// yet (tba_tsWho), it holds a skill whose entry has `turnDispel` at a level that dispels, and the names it lost are known
// as dispellable debuffs (tba_debuffs); a buff or an undispellable debuff that ends at the same moment is said apart, as
// before. The same goes for a count the passive lowered ("Claire: Venom Spray now 1, Life Support System.", 12-09
// 132513 13584).
// (2026-12-10, polish follow-up) THE OTHER TURN-START DISPELLERS, read in the game's code (mechanics.hx, where they are
// marked). With a heal of their own (`turnHeal`), the loss waits for that heal line, as above: Regeneration (heal, then
// from level 2 a chance at one debuff, only below full HP) and Fighting Spirit (when critical: from level 2 the heal,
// from level 3 one debuff). With none, the loss names the passive and is said at once: Thick Skin (a 35% chance at one
// debuff), Cerean DNA (from level 3, up to three), and Antibiotics, an effect an ally's cast leaves on its holder (all of
// its debuffs at each of its turn starts): "Brute loses Burn, Thick Skin." The effects the unit holds are looked
// through after its skills, so a cast's lasting effect is found too.
// (review fix, 2026-12-10) A SKIPPED TURN. A unit that is stunned, asleep or swallowed makes no skill record, so its
// turn start lasted through its turn end, where its counts run down (BattleEffects.handleTurnEndEffects L733; at a turn
// start only a side's records are counted down, Character._handleTurnStartEffects L2563 to L2571): a debuff that ran out
// there was named for the passive ("[unit] loses Venom Spray, Shed Skin."), and with a heal its loss waited for a heal
// line that never came. Now:
// - a debuff that had one turn left (tba_endLast) is named only when the passive's heal on the unit was read in the same
//   look: the game runs a turn start (Character.handleTurnStart, from BattleState._handleBattleRound L2896) and then,
//   after a timer, asks whether the unit can act and, when it cannot, ends its turn (the other _handleBattleRound,
//   L3045 canTakeTurn, L3051), so a skipped turn's end is a later frame than its start (reasoned from the calls' order);
//   otherwise it is said bare, as before polish fix 1 (a passive with no heal, Thick Skin's; Shed Skin at full HP);
// - the turn start closes at the unit's first skill record, its skip line (tba_skipCheck), the turn passing or a new
//   battle, and a loss waiting for a heal line is said at any of them (tba_healWaitGo).
tba_tsWho = null;      // the unit whose turn began, until its first skill record, its skip line or the turn passing
// (review fix, A SKIPPED TURN) the lines waiting for a passive's heal said, in the order read: the turn passing or a
// skip line ends the moment the heal belonged to (the next skill record and a hero's turn line let everything go)
tba_healWaitGo = function(out) {
  var go = []; var ek = [];
  for (ew in tba_evWait) { if (ew[3].indexOf("healOf") >= 0) go.push(ew); else ek.push(ew); }
  if (go.length > 0) { tba_evWait = ek; for (g in go) tba_evOut(out, g[0], g[1], true); tba_gainFlush(out); tba_lossFlush(out); }
  0;
};
// a list of names with repeats folded, the count written as the status screen writes stacks: "Howl, Poison Sting x3"
tba_fold = function(a) { tba_foldList(a).join(", "); };
// (polish item 9) the same, as a list of the folded names
tba_foldList = function(a) {
  var names = []; var counts = [];
  for (n in a) { var at = names.indexOf(n); if (at < 0) { names.push(n); counts.push(1); } else counts[at]++; }
  var r = []; var i = 0;
  // (Q7-6: a name that carries words after a comma, a cause or a link, takes the count before them: "Plague x3, Bubo
  // Burst", not "Plague, Bubo Burst x3", heard)
  while (i < names.length) { var fc = names[i].indexOf(", "); r.push(counts[i] <= 1 ? names[i] : (fc < 0 ? names[i] + " x" + counts[i] : names[i].substr(0, fc) + " x" + counts[i] + names[i].substr(fc))); i++; }
  r;
};
// effects gained by several fighters at once are one line: "Harry, Ghalib, Cana gain Howl"
// (2026-12-07, item 47) a party's own list beside named fighters (the party's record of Bulwark and the Immortal's own,
// Smoke Grenade's and the Marine's) had been listed as one more name, first: "the party, Javed gain Bulwark." Now the
// fighters come first as before and the side last, after "and": "Javed and all allies gain Bulwark.", "Harry, Ghalib and
// all allies gain Howl."; the side alone, "All allies gain Bulwark." (polish item 15: "the party" had been said here;
// owner, 2026-12-10, the joined line stays joined: "Darius and all allies gain Smoke Grenade.")
// (2026-12-10, polish item 9: one effect on several units in one line) The gains said together are kept as a run, each
// unit with the names it gained ([who words, unit or null, names as said, the action's own]), and said by name: the units
// gaining a name are one line, names with the same units joined as before. An opening effect gained by six heroes, two
// of them gaining other effects with it, had been four lines, a line for each different set (12-08 202251 284 to 287:
// "Wensho gains A, B." "Javed, Claire gain A." "Darius gains A, B, C." "Lydia, Zane gain A."); now "Wensho, Javed,
// Claire, Darius, Lydia, Zane gain A." "Wensho, Darius gain B." "Darius gains C." Every unit and name is said; units and
// names keep the order they came in.
tba_gainRun = [];
tba_gainAdd = function(out, who, c, names, own) {
  tba_lossFlush(out);
  var again = false; for (g0 in tba_gainRun) if (g0[0] == who) again = true;
  if (again) tba_gainFlush(out);
  tba_gainRun.push([who, c, names, own]);
  if (tba_dvOn) tba_dvGainM = tba_dvRunAdd(tba_dvGainM, tba_gainRun.length);      // (rebuild delivery, tba_jr: the part keeps the meta of the line being composed, journal.hx DELIVERY)
  0;
};
// (full: every name whole, whatever grouped_names says: the form noted in the recent lines, GROUPED NAMES below)
tba_gainWhoWords = function(ws, full) {
  var ns = []; var ps = [];
  for (gw in ws) { if (tba_sideWho(gw)) ps.push(gw); else ns.push(gw); }
  var r = full ? ns.join(", ") : tba_namesJoin(ns);
  if (ps.length > 0) { var psl = []; for (pw0 in ps) psl.push(r == "" && psl.length == 0 ? pw0 : pw0.toLowerCase()); r = (r == "" ? "" : r + " and ") + psl.join(" and "); }
  r;
};
tba_gainFlush = function(out) {
  var dvm = tba_dvOn && tba_gainRun.length > 0 ? tba_dvJoin(tba_dvGainM) : null; var dvn = out.length; tba_dvGainM = [];      // (rebuild delivery, tba_jr: the run's metas, joined for its lines, journal.hx DELIVERY)
  if (tba_gainRun.length > 0) {
    var run = tba_gainRun; tba_gainRun = [];
    var its = []; var holders = [];
    for (g in run) for (it in g[2]) { var at = its.indexOf(it); if (at < 0) { its.push(it); holders.push([g]); } else if (holders[at].indexOf(g) < 0) holders[at].push(g); }
    var sigs = []; var grpN = []; var grpH = []; var i = 0;
    while (i < its.length) { var sg = ""; for (h in holders[i]) sg += Std.string(run.indexOf(h)) + "|"; var at2 = sigs.indexOf(sg); if (at2 < 0) { sigs.push(sg); grpN.push([its[i]]); grpH.push(holders[i]); } else grpN[at2].push(its[i]); i++; }
    var j = 0;
    while (j < sigs.length) {
      var ws = []; var us = []; var own = true; for (h2 in grpH[j]) { ws.push(h2[0]); us.push(h2[1]); if (h2[3] != true) own = false; }
      var gv = (ws.length > 1 || tba_pluralWho(ws[0]) ? " gain " : " gains ") + grpN[j].join(", "); var gl = tba_gainWhoWords(ws, false) + gv;
      out.push(["Q", "combat", "word", gl, ""]); tba_lineNote(gl); tba_noteFull(gl, tba_gainWhoWords(ws, true) + gv);
      tba_tag(out, ["gain", us, grpN[j], own]);
      j++;
    }
  }
  tba_bondFlush(out);      // (polish item 36) the bonds begun at the same moment, after the gains (links.hx)
  if (tba_dvOn) tba_dvTag(out, dvn, dvm);      // (rebuild delivery, tba_jr: the run's lines, journal.hx DELIVERY)
  0;
};
// ---- (2026-12-10, owner: "Event, then state ... Enemy attacks, they fire, they drop, next enemy attacks, they fire,
// count drops.") EVENT FIRST. A count that changed on a unit, or an effect it lost, while a hit, miss or heal on that
// unit was recorded in this turn and its line not yet said, came before that line: "Seth: Venom Spray x2." "Claire:
// Venom Spray x2." "Harry: Venom Spray x2." "Ishikawa loses Acrobatics." then "Venom Queen misses Wensho." "Seth takes 43
// Poison; Claire 84 Poison, crit; Harry 49 Poison." "Venom Queen misses Darius." "Venom Queen misses Ishikawa." (12-09
// 132513 12943 to 12953: a dodge cleared Acrobatics). Now the line waits for the unit's event line and is said right
// after it: "Venom Queen misses Ishikawa." "Seth, Claire, Harry: Venom Spray now 2." "Ishikawa loses Acrobatics." What
// waits: a count line said at once, a stack held through the action (it waits, then is held as before: STACKS HELD
// THROUGH AN ACTION), a loss, and a count on a side's own list (the enemies' Caltrops), which waits for the line of a
// unit with a hit or miss of that name recorded: "Ishikawa misses Wolf C." "All enemies: Caltrops now 2." (132513 5573 to
// 5579, where the count had come first). A count said at once also waits for the line of a hit its unit made (a
// reaction landing on the attacker: "Seth takes 72." "Wolf C: Seth's Toxin now 2.", 132513 5568 to 5571). A line that
// names the unit and leaves none of its events of the turn unsaid releases it. Tied to the line, never to a time:
// should no such line come, the next skill record, a hero's turn line or the battle's end says it, as for the waits
// above. Everything that waits is said in the order it was read.
// (2026-12-10, owner: "Yes. Definitely.") KEYED TO THE CAUSE. The wait had been keyed to the unit, so any event on it
// released the line, which then sounded caused by it: 12-09 111142 11722 to 11736, the Ranger's Shift ends Knight A's
// Protect, and "Knight A loses Protect." waited for "Knight A heals 1, Undeterred.", while "Priestess loses Protect."
// was said at once, one ending in two lines. Now only a reaction waits, and only for the kind of event that causes it
// (mechanics.hx reacts and reactsFall: Acrobatics a hit to rise, a dodge to clear; Caltrops a hit or miss of
// Caltrops; Envenom, Venom Bite and the like the hit that lands them, their tick to fall; Seth's Toxin the hit its
// unit made), on that unit. Everything else, and a fall or loss that carries cause words (a dispel, an ally
// downed), is said at once: "Priestess and Knight A lose Protect." A heal releases nothing unless the effect reacts
// to heals.
tba_evWait = [];      // [kind ("line": [text, tag]; "stack": the hold's item; "loss": [who, what, unit]; "gain": [who, unit, names, own]; "bond": links.hx's item), what, units, kinds waited for, order read, effect names]
tba_waitDirect = false;      // a stack said outside a look's records (a key's volley, a battle dropped) is held at once, with no mark (tba_holdPass reads the marks)
tba_evOut = function(out, kind, what, waited) {
  if (kind == "stack") { if (tba_waitDirect) tba_holdAdd("stack", what); else tba_holdMark(out, "stack", what); }
  else if (kind == "loss") { if (what[2] != null && tba_lossQuiet(what[2])) out.push(["C", "log", "held loss [" + what[0] + ": " + what[1] + "] not said: its unit is downed or dead"]); else if (what[2] != null && tba_downLook.indexOf(what[2]) >= 0) tba_afterDown.push(["run", what[0], what[1]]); else tba_lossRunAdd(out, what[0], what[1]); }
  else if (kind == "gain") tba_gainAdd(out, what[0], what[1], what[2], what[3]);      // (polish item 13: a reaction's first stack, [who, unit, names, own])
  else if (kind == "bond") tba_bondRun.push(what);      // (polish item 36: a bond the action's cast began, links.hx)
  else {
    var tg0 = what[1]; if (waited && tg0 != null && tg0[0] == "rcount") tg0 = ["rcount", tg0[1], true];      // (a count that waited takes in its unit's popups held since: tba_holdPass)
    tba_cline(out, what[0]); if (tg0 != null && out.length > 0 && out[out.length - 1][3] == what[0]) tba_tag(out, tg0);
  }
  0;
};
// ---- (2026-12-10, polish items 5, 10 and 18) TAGS. A line's kind for the end of the look (tba_holdPass), kept beside
// the look's records: ["num"] a hit, heal or miss line (STRIKES); ["gain", units, names, the action's own]; ["act", ...]
// a skill's line that may wait for its result (A SKILL AND ITS RESULT); ["ft", unit, cause] a free turn; ["rcount",
// unit] a count line said at once; ["renew", unit, names]; ["bond", acting unit, other units, name] a bond begun
// (links.hx). Emptied at the end of every look.
tba_tagR = []; tba_tagI = [];
tba_tag = function(out, info) { if (out.length > 0) { tba_tagR.push(out[out.length - 1]); tba_tagI.push(info); } 0; };
// ---- (2026-12-07, item 54, owner: "I agree with that, as a config.") GROUPED NAMES. A line that joins several
// units' names (stuns and their ends, popups, effects gained by several, summons joining, an enemy opening's "have" line,
// a place's effect) gives a base name the units share once at grouped_names 1, the default: "Raider A, B and C", the
// last joined with "and"; at 0 every unit by its whole name, "Raider A, Raider B, Raider C", as before. A shared base is
// a name that ends in a space and one capital letter, the letter the game gives units of the same kind; other names stay
// whole and keep their place: "Wensho, Darius". The game's names are kept as the game gives them. The recent lines
// (floating.hx tba_lineRing) also note the whole names, so a picture that repeats a line about "Raider B" is still left
// out after "Raider A and B gain Rend".
tba_groupedNames = 1;      // the setting grouped_names, handed over by the library (pump.cpp)
// (perf stage 6, tba_jr, part B: tba_andJoin is copied in the dll, src\jreads.cpp Reads::and_join, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_andJoin = function(a) { a.length == 0 ? "" : (a.length == 1 ? Std.string(a[0]) : a.slice(0, a.length - 1).join(", ") + " and " + a[a.length - 1]); };
// (perf stage 6, tba_jr, part B: tba_namesJoin is copied in the dll, src\jreads.cpp Reads::names_join, its text pinned in src\jreads_pins.h; tba_groupedNames read there as the inputs' setting grouped_names; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_namesJoin = function(ns) {
  var r = ns.join(", ");
  if (tba_groupedNames == 1 && ns.length > 1) {
    var bases = []; var tags = []; var whole = [];
    for (n in ns) {
      var s = Std.string(n); var base = ""; var tag = "";
      if (s.length > 2 && s.charAt(s.length - 2) == " " && "ABCDEFGHIJKLMNOPQRSTUVWXYZ".indexOf(s.charAt(s.length - 1)) >= 0) { base = s.substr(0, s.length - 2); tag = s.charAt(s.length - 1); }
      var at = base == "" ? -1 : bases.indexOf(base);
      if (at >= 0) tags[at].push(tag); else { bases.push(base); tags.push(tag == "" ? [] : [tag]); whole.push(s); }
    }
    var ws = []; var i = 0;
    while (i < bases.length) { ws.push(tags[i].length > 1 ? bases[i] + " " + tba_andJoin(tags[i]) : whole[i]); i++; }
    r = ws.join(", ");
  }
  r;
};
tba_noteFull = function(said, full) { if (full != said) tba_lineNote(full); 0; };
// a battle line that joins the names ns, then rest: said with grouped_names, noted whole as well
tba_clineNames = function(out, ns, rest) { var sl = tba_namesJoin(ns) + rest; tba_cline(out, sl); tba_noteFull(sl, ns.join(", ") + rest); 0; };
// (perf stage 6, tba_jr, part B: tba_capFirst is copied in the dll, src\jreads.cpp Reads::cap_first, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_capFirst = function(s) { s == null || s == "" ? "" : s.charAt(0).toUpperCase() + s.substr(1); };

// ---- (2026-12-07, items 52 and 54, owner: "Stats up should be compressed.", "Stun application should batch
// by severity to compress.") HELD AND GROUPED. At Full battle speech every attribute popup was a line, one per unit per
// popup, in waves a quarter second apart: 37 lines at one battle's start ("Darius: Speed up." for each of six heroes,
// then Technique, Power, Toughness, "Hp regen", and three more). A stun's stars were a line per unit: five after one Fire
// Blast ("Hvy Drone A stunned, 1 star." to E). Now each is held from the first until the next battle line that is not
// one of them (a hero's turn line, an enemy's action, a hit, a heal, a gain, "Victory": whatever comes next, an event,
// never a timer), and said grouped just before that line:
//   popups: a line per set of units, the popups joined, the units in place order: "All allies: Speed, Technique, Power,
//     Toughness and HP regen up." "Wensho, Darius: Attack up." "Wensho: Accuracy up." A popup going down joins the same
//     way, "down". A popup drawn again over the same unit in the turn keeps its running count (tba_actWords), the last
//     one held: "Lydia: Discipline up x12." At Full the plus pictures (Attack up, Spell up, Gadget up; floating.hx) are
//     held with the popups, as they read the same.
//   stuns: one line, a part per star count, highest first, apart by semicolons: "Raider A, Raider B stunned, 2 stars;
//     Raider C stunned, 1 star."; the ends next: "Raider A, Raider B no longer stunned." A unit's latest count is kept;
//     a unit's stun turned around before the next battle line (it ends while its stun is held, or comes back while its
//     end is held) says what is held first (tba_stunTurns), so neither change is lost.
// Every hero standing (when two or more stand), the party's summons with them, is "all allies" (polish item 15, owner,
// 2026-12-10: it had been "the party"), as the gain lines say it;
// every enemy standing (summons aside, as the Confirm line counts a side) is "all enemies": "All enemies stunned, 1
// star." Both: "everyone". Otherwise the names, by GROUPED NAMES above. Popups and stuns held together do not release
// each other; the kind held first is said first. The same popups or stuns give the same lines, however the frames fall.
// Each held line is noted in the recent lines as the single line would have been, so a floating picture or an arrow
// that repeats it is still left out (floating.hx). A new battle, or none, drops what is held, with a dev log note.
// How: a held item goes into tba_holdNew and leaves a control record ("C", "hold") where its line would have been; at
// the end of the look (tba_holdPass) the look's records are read in order, each item taken into the held lists, and the
// held lists said and emptied before each battle line. Everything else keeps its order.
tba_holdNew = []; tba_popHeld = []; tba_stunHeld = []; tba_holdSeq = 0;      // popHeld: [unit, name, up or down, count, order]; stunHeld: [unit, stars (0: no longer stunned), order]
tba_sleepHeld = [];      // (2026-12-08, S25) [unit, the sleep timer's Z's lit, order]: a rise of the timer, held and grouped as the stuns are (describe.hx, THE SLEEP TIMER)
tba_holdMark = function(out, kind, item) { tba_gainFlush(out); tba_lossFlush(out); tba_holdNew.push(item); out.push(["C", "hold", kind, Std.string(tba_holdNew.length - 1)]); 0; };
// (night batch, 2026-12-10) a queued popup's [attributeString] is the key of the game's table, not the drawn word
// (hitfx.OtherBuff.boot, BuffArrows.hx L270, pairs them): "regen" is drawn HP REGEN, "hit" ACCURACY, "lifesteal" HP
// STEAL. Counted by its key, a popup was counted again when drawn under its word: Rallying Presence's "All allies:
// Speed, Technique, Power, Toughness and Regen up." then "All allies: HP regen up." for the same five popups. The
// key is read as the word it draws; a key the table lacks (a later version's) is read as it is, as before.
tba_attrKey = new haxe.ds.StringMap();
for (pk in [["all", "ALL"], ["attack", "ATTACK"], ["block", "BLOCK"], ["blade", "BLADE"], ["crit", "CRIT"], ["dodge", "DODGE"], ["death", "DEATH"], ["free_turn", "FREE TURN"],
    ["healing", "HEAL"], ["max_hp", "MAX HP"], ["max_mp", "MAX MP"], ["no_death", "NO DEATH"], ["hit", "ACCURACY"], ["honor", "HONOR"], ["lifesteal", "HP STEAL"], ["pain", "PAIN"],
    ["piety", "PIETY"], ["pierce", "PIERCE"], ["protect", "PROTECT"], ["resolve", "RESOLVE"], ["erratic", "ERRATIC"], ["regen", "HP REGEN"], ["resist", "RESIST"], ["spell", "SPELL"],
    ["stamina", "STAMINA"], ["rooted", "ROOTED"], ["turn_progress", "PROGRESS"], ["lightning", "LIGHTNING"], ["ram", "RAM"], ["nirvana", "NIRVANA"], ["doom", "DOOM"]]) tba_attrKey.set(pk[0], pk[1]);
tba_holdAdd = function(kind, it) {
  if (kind == "stack") {
    var sk = -1; var si = 0; while (si < tba_stackHeld.length) { if (sk < 0 && tba_stackHeld[si][0] == it[0] && tba_stackHeld[si][1] == it[1]) sk = si; si++; }
    tba_holdSeq++;
    if (sk >= 0) tba_stackHeld[sk][2] = it[2]; else tba_stackHeld.push([it[0], it[1], it[2], tba_holdSeq]);
  }
  else tba_holdAdd2(kind, it);
  0;
};
tba_holdAdd2 = function(kind, it) {
  var pop = kind == "pop"; var lst = pop ? tba_popHeld : (kind == "sleep" ? tba_sleepHeld : tba_stunHeld); var k = -1; var i = 0;
  while (i < lst.length) { var h = lst[i]; if (k < 0 && h[0] == it[0] && (!pop || (h[1] == it[1] && h[2] == it[2]))) k = i; i++; }
  tba_holdSeq++;
  if (pop) { if (k >= 0) lst[k][3] = it[3]; else lst.push([it[0], it[1], it[2], it[3], tba_holdSeq]); }
  else { if (k >= 0) lst[k][1] = it[1]; else lst.push([it[0], it[1], tba_holdSeq]); }
  0;
};
// a grouped line's popups: [name, up or down, count] in order, "Speed, Technique and Power up", a counted one apart with
// its count, "Discipline up x3", the ups first; a word said in words of its own (tba_popSay: DEATH-, "skip bleed out")
// apart and last: "Agility up, All attributes down, skip bleed out"
// (perf stage 6, tba_jr, part B: tba_popItems is copied in the dll, src\jreads.cpp Reads::pop_items, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_popItems = function(keys) {
  var parts = []; var own = [];
  for (d in ["up", "down"]) {
    var plain = []; var counted = [];
    for (k in keys) if (k[1] == d) {
      var sw = tba_popSay(k[0], d);
      if (sw != k[0] + " " + d) own.push(sw + (k[2] > 1 ? " x" + k[2] : ""));
      else if (k[2] > 1) counted.push(k[0] + " " + d + " x" + k[2]); else plain.push(k[0]);
    }
    if (plain.length > 0) parts.push(tba_andJoin(plain) + " " + d);
    for (cw in counted) parts.push(cw);
  }
  for (ow in own) parts.push(ow);
  parts.join(", ");
};
// ---- (2026-12-10, polish item 5, owner: "We have to coalesce the stack counts and any progressive changes that come
// with them") STACKS HELD THROUGH AN ACTION. A stack count rising in the acting unit's action, from its skill (Iana's
// Bow, Piety, Warm Up, and the stacks it lands on its targets: Envenom, Venom Spray, Melt Armor), is held as the
// popups are, numbers and the action's own gains not releasing it, and said once, per unit, at its final count,
// with the unit's popups held with it: "Wrestler takes 125, crit." "Darius: Iana's Bow now 6, Technique up x6." (12-08
// 202251 529 to 539 had said "Darius: Iana's Bow x4." "x5." "Technique up x4." and on). Any other battle line splits
// it, a proc first among them (a free turn, a skill, a count falling or spent, a unit going critical, a reaction): the
// counts so far are said before that line, the rest after. A count that falls, a stack of another unit's skill (a
// reaction: Caltrops, Acrobatics, Honor) and a link's count are said at once, as before; a reaction after the line of
// the event it reacts to when that is still to come (EVENT FIRST, keyed to the cause). A count line says "now" in
// place of the "x" (owner: "Agree about now", "Now."): "Darius: Iana's Bow now 6.", "Brute B: Ancient Rage now 3.";
// a link's count keeps its "x" (the links' own wording is to come), and snapshot lists keep "xN". Units whose held
// lines are the same are one line (item 9): "Seth, Claire, Harry: Venom Spray now 2."
tba_stackHeld = [];      // [unit, effect name, its words with the count, order]
// ---- (2026-12-10, polish items 10 and 18, owner: "Yes as long as we don't lose any data fidelity in the bargain"; "X
// gives A to Y is probably the right construction") A SKILL AND ITS RESULT. A skill a unit casts on itself, or on another
// unit of its side, waits from its record for what it gives: until its result, the next battle line or the end of the
// look's records when no more come (an event, never a time). Its result folds it in, one line carrying every part of
// both:
//   on itself, the gain's line with the skill line's words after it: "Darius: Ambush." "Darius gains Ambush." to "Darius
//     gains Ambush." (12-08 202251 2595 and 2596); "Soul Mstr A gains Hide, Coward, as it falls."; "Javed and all allies
//     gain Bulwark."; a free turn the skill gave, "Mech A gains a free turn, Core Surge, out of turn." (the gain line
//     after it is its own); a count, "Darius: Warm Up now 2, Power up."; renewed, "Wensho: Stoneskin renewed."
//   on another unit of its side, the giver first: "Claire: Haste on Darius." "Darius gains a free turn, Haste."
//     "Darius gains Haste." to "Claire gives Haste to Darius, a free turn." (12-09 111142 602 to 608); "Lydia gives
//     Renewal to Claire, Pray." The gain must be the skill's own effect, to the target alone, from the caster.
//   (polish item 36, owner 2026-12-10) a link cast by its acting unit, on either side, and the bond line it gives
//     (links.hx, BONDS): "Leon: Protect on Lydia." "Leon protecting Lydia." to "Leon protecting Lydia."; the words after
//     the skill line's name and target kept, "Brute B: Protect on Disciple, Coward." to "Brute B protecting Disciple,
//     Coward."; a free turn the cast gave, "Leon protecting Lydia, a free turn." The bond must have the skill's name,
//     from the caster, to the target alone (or, cast on no unit, from the caster): "Wrestler: Taunt on Javed." and
//     "Wrestler taunting Javed, Darius and Lydia." stay two lines.
// Anything else keeps both lines as today, in order: another line between them (a heal, a count, a hit), a gain to
// someone else or of another name, a cast across sides that is no link (an enemy's Debuff). Held skill lines and what
// they hold are said before anything else at the battle's end.
// what the hooks noted that no record carries: a hero's own counter redrawn (review.hx tba_counterEvent), the dice thrown
tba_battleEvents = function(out, b) {
  var q = tba_evq; tba_evq = [];
  for (p in q) {
    var o = p[1];
    if (p[0] == 13) { if (Std.string(o[0]) == "dice") { var dl = tba_diceLine(o); tba_cline(out, dl); if (tba_dvOn) tba_dvDice(out, dl, o[2]); } }
    else { var cn = tba_cn(o); if (cn == "timegame.ui.BattleCurrencyIcon" || cn == "timegame.actors.character.DruidAffinityList" || cn == "timegame.actors.character.WitchReagentList") tba_counterEvent(b, o); }
  }
  0;
};
// the cause words of the first effect, then skill or trait (not with fxOnly), fighter c holds whose table entry
// has the field set, or ""
// (every call passes all three arguments: the interpreter refuses a call with fewer, and S21's turn line, S14's
// converter and S17's heal cut had silently stopped, "Caleb heals 65null." heard in Q7-5)
tba_entryOn = function(c, field, fxOnly) {
  var r = "";
  if (c != null && c.battleEffects != null) for (n in tba_fxList(c.battleEffects)) if (r == "" && tba_mechGet(n, field, false) == true) r = tba_mechCause(tba_mech(n), n);
  if (r == "" && fxOnly != true && c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (r == "" && s != null) { var se = tba_mechOfSkill(s); if (tba_mf(se, field) == true) r = tba_mechCause(se, Std.string(s.get_name())); }
  r;
};

// a hero panel's "HP" or "MP" value as it will settle: the panel counts up or down to the hero's stored value
// after regeneration or a cost, so the stored value is spoken in the panel's own "now/most" form
tba_settled = function(c, nm, shown) {
  var r = shown; var sl = shown.indexOf("/");
  if (c != null && sl > 0) {
    var cur = nm == "HP" ? c.hp : c.mp; var most = nm == "HP" ? c.maxHP() : c.maxMP();
    if (cur != null && most != null) r = Std.string(Math.round(cur)) + "/" + Std.string(Math.round(most));
  }
  r;
};
// S21: a hero the game plays itself (canControl false: Keekuko's Own Tempo, seen live) gets no action menu, so its
// turn has no line; it is said when the turn comes to it: "Keekuko's turn, uncontrolled, Own Tempo" (the cause is a
// skill, trait or effect it holds whose table entry has "takesControl"). Summons and enemies are left as before, and
// so is auto battle: it marks every hero isCPU (seen live), which the game's own passives do not.
tba_ownTurnChar = null; tba_ownTurnCount = -1;
// S21 (Q7-6): a skipped turn. The game gives the turn to a fighter and, when canAct or canTakeTurn says no (BattleState's
// turn routine, read), passes it on with no record. The readers call neither (they only watch): the fighter the turn
// came to, in whose turn no skill record was made before the turn moved on, and who holds an effect or skill whose entry says
// `skipsTurn`, "skips the turn", with that as the cause: "Leon skips the turn, Bargain".
tba_skipWho = null; tba_skipActed = false;
// (His ruling e7520f5, the review's finding 4) tba_skipCheck, tba_ownTurn and tba_battleTurn below run at every battle look, the
// gate's groups aside: a few field reads a look until the selected unit or the turn count changes, test 1 (efficiency). The
// turn line also waits on the action menu's focus, which only the old flags report
// (HOOK_ROLLDOWN, showActionChrome) and the roll-down tween's end gives back with no call (test 3)
tba_skipCheck = function(out, b, sc) {
  if (tba_skipWho != null && sc != tba_skipWho) {
    var w = tba_skipWho; var acted = tba_skipActed;
    // (polish item 36) a unit swallowed skips its turn for the swallowing: "Seth skips the turn, Med Blob B's Big Slam."
    // (12-09 111142 16625, 17134, 17846: it had been "Seth skips the turn, Hibernate.", the first skill of his that
    // can make its holder lose turns, his Hibernate skill, for no effect of that name was on him)
    if (tba_tsWho == w) tba_tsWho = null;      // (review fix, A SKIPPED TURN: its turn start is over)
    tba_healWaitGo(out);
    if (!acted && w.isDead != true && w.isDowned != true && b.postBattle != true && tba_fighters(b).indexOf(w) >= 0) { var swu = tba_enSwallower(w); var sw = swu != null && tba_enSwWords(w) != "" ? tba_name(swu) + "'s " + tba_enSwWords(w) : tba_entryOn(w, "skipsTurn", false); if (sw != "" && tba_verbosity >= 2) tba_cline(out, tba_name(w) + " skips the turn, " + sw); }
    tba_skipWho = null;
  }
  if (sc != null && sc != tba_skipWho && (tba_skipWho == null)) { tba_skipWho = sc; tba_skipActed = false; }
  0;
};
tba_ownTurn = function(out, b) {
  var sc = b.selectedCharacter;
  tba_skipCheck(out, b, sc);
  // (rebuild battle-a, 2026-12-11) the same unit's turn going on after a bonus action of its own (the game files a new
  // battle turn for it, BattleAI.handleSkillSelect L617 to L621) is the turn said already, not a new one: its line was said
  // again right after the action ("[unit]: Biobomb." then "[unit]'s turn, uncontrolled, Erratic." a second time). The
  // test is the hero turn line's for a turn that continues (tba_battleTurn).
  if (sc != null && sc == tba_ownTurnChar && b.battleTurns.length != tba_ownTurnCount && tba_lastActor == sc && tba_lastSkill != null && Reflect.field(tba_lastSkill, "isBonusAction") == true) tba_ownTurnCount = b.battleTurns.length;
  if (sc != null && (sc != tba_ownTurnChar || b.battleTurns.length != tba_ownTurnCount) && !tba_battleDecided(b)) {
    tba_ownTurnChar = sc; tba_ownTurnCount = b.battleTurns.length;
    var ai = Reflect.field(sc, "battleAI"); var ctl = true;
    if (ai != null && sc.isDummy != true && sc.isSummoned != true && tba_teamOf(b, sc) == 1 && b.postBattle != true && Reflect.field(sc, "isCPU") != true) { try { ctl = ai.canControl(); } catch (e:Dynamic) { ctl = true; } }
    if (ctl == false) { var cw = tba_entryOn(sc, "takesControl", false); tba_cline(out, tba_name(sc) + "'s turn, uncontrolled" + (cw == "" ? "" : ", " + cw)); }
    // S38 (Q7-4): a timed summon's or a drone's own turn says the turns it has left, the same count its host's
    // status line gives (the summoning effect's turns, the drone's battery): "Nurse, 3 turns left"
    else if (sc.isDummy != true && b.postBattle != true && (sc.isSummoned == true || tba_cn(sc).indexOf("Drone") >= 0) && tba_verbosity >= 2) {
      var left = tba_summonTurns(sc, tba_cn(sc).indexOf("Drone") >= 0);
      if (left != "") tba_cline(out, tba_name(sc) + ", " + left);
    }
  }
  0;
};
// ---- (2026-12-07, item 49 (12)) THE BATTLE DECIDED. Once one side has nobody standing (no fighter that is not a summon,
// not dead and not downed: the game ends a battle then, killing a side's downed when its last one falls), the battle is
// over in all but the game's own word for it, which can come a frame later. Heard in play (2026-12-06, the blobs): the last
// Red Blob died, "Zane back to 7." (a turn-order report), then "Javed's turn. HP 366/956, MP 331/341, Resist x2" and
// "Skill. Show your available skills. 1 of 8" in the frame before "Victory.": the game opened Javed's menu for one frame.
// While the battle is decided, the next turn is not said: no hero's turn line and no line for its action menu
// (core.hx), no uncontrolled turn or summon's turns-left line, and no turn-order report. A key pressed meanwhile still
// says the menu it lands on, and if the battle goes on after all (a new wave arriving), the turn and its menu are said
// as soon as someone stands on both sides again. Once the game has ended the battle (postBattle), never.
tba_lookInput = false;      // a key or button came with this look (sync.hx)
tba_standing = function(team) { var n = 0; if (team != null) for (c in team) if (c != null && c.isDummy != true && c.isSummoned != true && c.isDead != true && c.isDowned != true) n++; n; };
// (Batch 3 review, finding 2) the game's own end test, BattleState.checkForEnd (L1714 to L1724, read in the decompile),
// ends a side's battle a second way: any fighter of it that is a boss (isBoss), downed and marked forcedDeath (the Hell
// Pit's Demon General: "its death fells the rest"), whoever else still stands. So the battle is decided then too.
tba_bossFelled = function(team) { var r = false; if (team != null) for (c in team) if (c != null && Reflect.field(c, "isBoss") == true && c.isDowned == true && Reflect.field(c, "forcedDeath") == true) r = true; r; };
tba_battleDecided = function(b) { b != null && (b.postBattle == true || tba_standing(b.team1) == 0 || tba_standing(b.team2) == 0 || tba_bossFelled(b.team1) || tba_bossFelled(b.team2)); };
// whether a hero's turn line and its action menu's line are held: the battle decided, and no key this look (or over)
tba_turnHeld = function(b) { b != null && tba_battleDecided(b) && (b.postBattle == true || !tba_lookInput); };
tba_menuHeld = function(c) { var hb = Reg.getBattleState(); hb != null && c != null && c == hb.actionChrome && tba_turnHeld(hb); };
// a hero's turn: said when the action menu takes the selection for a new turn; HP and MP as the hero's name panel shows them
tba_battleTurn = function(out, b) {
  var ac = b.actionChrome; var ch = b.selectedCharacter;
  if (ac != null && ac.hasInputFocus && ac.exists && ch != null && Reg.getBottomLevelState() == b && (ch != tba_turnChar || b.battleTurns.length != tba_turnCount) && !tba_turnHeld(b)) {
    // the same hero's menu again straight after a bonus action of its own: the turn goes on (census S34 wording)
    var cont = ch == tba_turnChar && tba_lastActor == ch && tba_lastSkill != null && Reflect.field(tba_lastSkill, "isBonusAction") == true;
    tba_turnChar = ch; tba_turnCount = b.battleTurns.length;
    // (2026-12-06: a "lead" part, compose.cpp: its state words follow after a comma, "Leon's turn continues, no honor")
    var rec = ["I", "turn", "lead", tba_name(ch) + (cont ? "'s turn continues" : "'s turn"), ""];
    if (tba_hpOnHighlight && !cont) for (nc in b.nameChromes) {
      var ls = tba_gather(nc, [], 0); var mine = false;
      for (l in ls) if (tba_lt(l) == ch.name) mine = true;
      // the panel's labels come as value then name ("675/675", "HP"); spoken name first, and the value as it
      // will settle (the panel may still be counting after regeneration or a cost)
      if (mine) { var i = 0; while (i + 1 < ls.length) { if (tba_lt(ls[i + 1]) == "HP" || tba_lt(ls[i + 1]) == "MP") { rec.push("label"); rec.push(tba_lt(ls[i + 1]) + " " + tba_settled(ch, tba_lt(ls[i + 1]), tba_lt(ls[i]))); rec.push(""); } i += 2; } }
    }
    if (!cont && tba_critShown(ch)) { rec.push("state"); rec.push("critical"); rec.push(""); }
    for (cw in tba_counterWords(b, ch)) { rec.push("state"); rec.push(cw); rec.push(""); }      // the class counter the game shows beside the hero now
    for (mw in tba_mechStates("turn", ch)) { rec.push("state"); rec.push(mw); rec.push(""); }      // the mechanics table's words for the turn line
    tba_counterNote(ch);
    if (tba_toPending != "") { rec.push("word"); rec.push(tba_toPending); rec.push(""); tba_toPending = ""; }
    out.push(rec);
    tba_focus = null; tba_uiLeft = 3;      // the action menu's option follows, said afresh (sync.hx: with its readers run)
  }
  0;
};


// S56 (Q7-5): a battle effect of the place (the encounter's battle_effects: Draining Cloud, Freezing Wind,
// Radioactive Sludge, Searing Heat, Strange Moonlight; their skills are timegame.skills.map.*) is said once per
// battle, early, with the game's own description: "Draining Cloud: Causes MP damage after every turn." Its gains at
// the opening are not news, as for every opening effect; its ticks name it (S05).
tba_placeB = null; tba_placeSaid = [];
// who holds a place's effect named pn as its line is said: "everyone" (every fighter on the field), "all allies" or "all
// enemies" (all of one side and none of the other; polish item 15, they had been "the party" and "the enemy party"), else
// their names
tba_placeWho = function(b, pn) {
  var all = tba_fighters(b); var has = []; var s1 = 0; var s2 = 0; var n1 = 0; var n2 = 0;
  for (c in all) {
    var side = tba_teamOf(b, c); if (side == 1) n1++; else if (side == 2) n2++;
    var got = false; if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (!got && e != null && e.skill != null && Std.string(e.skill.get_name()) == pn && StringTools.startsWith(tba_cn(e.skill), "timegame.skills.map.")) got = true;
    if (got) { has.push(c); if (side == 1) s1++; else if (side == 2) s2++; }
  }
  var r = "";
  if (has.length > 0 && has.length == all.length) r = "everyone";
  else if (s1 > 0 && s1 == n1 && s2 == 0 && has.length == s1) r = "all allies";
  else if (s2 > 0 && s2 == n2 && s1 == 0 && has.length == s2) r = "all enemies";
  else { var nms = []; for (h in has) nms.push(tba_name(h)); r = tba_namesJoin(nms); tba_placeWhole = nms.join(", "); }      // (GROUPED NAMES)
  r;
};
tba_placeWhole = "";      // the names tba_placeWho joined, each whole
// (2026-12-16, perf/effectwalks) EACH SKILL CLASS ASKED ONCE. Whether an effect's skill is a place's is a test of its class's
// name ("timegame.skills.map."), so the answer is kept for each class met (tba_placeCls, tba_placeIs; a class's name never
// changes), and each effect asks its class only: the class's name was read and tested, through a script call, for every
// effect of every unit on every look. The same test; a side check in a long test battle compared the two on every effect.
tba_placeCls = []; tba_placeIs = [];
tba_placeCheck = function(out, b) {
  if (tba_placeB != b) { tba_placeB = b; tba_placeSaid = []; }
  // (Q7-6: no "first turns only" test: at the first hero turn battleTurns already holds 9 entries, seen live, so the old
  // test "fewer than 3" never passed and the line never came; the list said once per battle keeps it to one)
  for (c in tba_fighters(b)) if (c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null) {
    var ecl = Type.getClass(e.skill); var eci = tba_placeCls.indexOf(ecl);
    if (eci < 0) { eci = tba_placeCls.length; tba_placeCls.push(ecl); tba_placeIs.push(ecl != null && StringTools.startsWith(Type.getClassName(ecl), "timegame.skills.map.")); }
    if (tba_placeIs[eci]) {
      var pn = Std.string(e.skill.get_name());
      if (tba_placeSaid.indexOf(pn) < 0) {
        tba_placeSaid.push(pn); var pd = "";
        try { pd = Std.string(e.skill.get_description()); } catch (ex:Dynamic) { pd = ""; }
        pd = pd == null || pd == "null" ? "" : StringTools.trim(pd);
        // (Q7-6: get_description() gave nothing for Draining Cloud, heard "Draining Cloud."; the icon row's own description
        // of the effect is read instead when there is one)
        if (pd == "") for (st in tba_iconSets(c)) if (pd == "" && st[0] != null && Std.string(st[0]) == pn && st[2] != null) pd = StringTools.trim(Std.string(st[2]));
        pd = StringTools.replace(pd, "SkillType.", "");      // (the raw description keeps the type marker the screen draws as a picture: heard "Take SkillType.MP damage")
        // (2026-12-06, owner: a field effect at the opening in one line, who holds it, its gains left out of the gain
        // lines, tba_placeOpening: "Draining Cloud on everyone: Take MP damage after every turn.")
        if (tba_verbosity >= 2) {
          tba_placeWhole = ""; var pw = tba_placeWho(b, pn); var pl = pn + (pw == "" ? "" : " on " + pw) + (pd == "" ? "" : ": " + pd);
          tba_cline(out, pl); if (tba_placeWhole != "") tba_noteFull(pl, pn + " on " + tba_placeWhole + (pd == "" ? "" : ": " + pd));
        }
      }
    }
  }
  // (Q7-8, S56's remainder: "Heat Wave present.") A fighter of the place's own party (the encounter's map_party: the
  // Heat Wave of the Magma Beast's and the Fire Spirit's battles, the Obelisk, the Tesla Coil) stands drawn at its
  // spawn point off the battle line, in b.mapTeam, in no team; it is said once per battle as present. The finale's
  // Xendros, in the map party during phases 1 to 5, is left to bespoke/villain.hx (VillainPhases).
  var mt = Reflect.field(b, "mapTeam");
  if (mt != null) for (mc in mt) if (mc != null && mc.isDummy != true && tba_placeSaid.indexOf(mc) < 0) {
    var vph = false; if (Reflect.field(mc, "allSkills") != null) for (vs in mc.allSkills()) if (vs != null && tba_shortCn(vs) == "VillainPhases") vph = true;
    tba_placeSaid.push(mc);
    if (!vph) tba_cline(out, tba_name(mc) + " present");
  }
  0;
};

// ---- STRIKES (owner, 2026-12-03: "coalesce identical strings in combat output ... say the damage, x times, and give
// differing damage outputs their own string"; "start at the first number, per strike"; output tied to events, never to
// delays; the same event always says the same lines). Read: the game writes the record of every hit when the skill
// strikes (Character.addDamage, Character.hx lines 2075 to 2116: the record at once through BattleState.addAction; the
// number after the hit's delay, through CharacterActor.addDamage and Damage.createBattleDamage, whose hook brings each
// number here). Flurry, Gatling Laser (Unload.shootTarget) and nearly every multi-hit skill write all their hits in one
// call; Missile Barrage and Missile Pod write each missile's hit as it is fired (a timer per missile), and Leadstorm
// each War shot as a use of its own. So the first number drawn for hits not yet said is the first number of a strike:
// every hit recorded in this action and not yet said is said then, in the order the hits land (tba_landOrder: a rider
// after the hit that caused it), and a line said
// more than once among them is said once, where the first of its kind fell, with the count after it (Flurry's 120, 120,
// 95, 120 on Brute A: "Brute A takes 120, 3 times." then "Brute A takes 95."). The strike's later numbers are paired with
// its hits and say nothing more. The group is what the game recorded together, never what happens to share a frame:
// nothing else is merged, and two strikes never merge. The speech history keeps each line as said. Each strike,
// pairing, mismatch and undrawn hit is handed to the library as a "burstnote" control record, which only a dev build
// logs.
tba_burstWho = null; tba_burstB = null;
// (2026-12-21, his ruling: "Same source same result events should collapse with number of times and accumulations
// basically.") SAME SOURCE, SUMMED: the words after a summed number, its count on the source, the first of the words
// (src "Forgeborn", n 8: "Forgeborn x8"; "Bunker, 1114 left", 3: "Bunker x3, 1114 left"); one, the words as they are.
// The composer's MP lines (journal_compose.hx tba_jcNumbers) and the old path's (tba_sayRun, below) say it alike.
// ONE KEY, both paths (the composer's MP lines and tba_sayRun's): a unit's MP changes in one use (the composer's numbers
// of one step; the old path's strike run) are one line when they share the unit, the way (lost or regained) and the
// source, the skill or trait the change names (tba_hitParts's source, the journal's sn), the use's own skill counting as
// none. With a source, the amounts summed and the count on the source, "Maximus regains 19 MP, Forgeborn x8."; with
// none, the same amount once with ruling 11's count, "Brand regains 78 MP x4.", different amounts a line each. Amounts
// without their sign; the verb agreed with the unit's name (tba_pluralWho). One change is said as before.
// (perf stage 6, tba_jr, part B: tba_srcTimes is copied in the dll, src\jreads.cpp Reads::src_times, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_srcTimes = function(src, n) { var i = src.indexOf(", "); n < 2 ? src : (i < 0 ? src + " x" + n : src.substr(0, i) + " x" + n + src.substr(i)); };
// (2026-12-10, polish item 9) losses of the same names said together are one line: "Darius loses Smoke Grenade." "the
// party loses Smoke Grenade." (12-09 191213 9787 and 9788) to "Darius and all allies lose Smoke Grenade." A loss that
// waits for its tick is said alone, as before. ([who words, the names lost and their cause])
tba_lossRun = [];
tba_lossRunAdd = function(out, who, what) {
  tba_gainFlush(out);
  if (tba_lossRun.length > 0 && (tba_lossRun[0][1] != what || tba_lossRun[0][0] == who)) tba_lossFlush(out);
  tba_lossRun.push([who, what]);
  if (tba_dvOn) tba_dvLossM = tba_dvRunAdd(tba_dvLossM, tba_lossRun.length);      // (rebuild delivery, tba_jr: journal.hx DELIVERY)
  0;
};
tba_lossFlush = function(out) {
  var dvm = tba_dvOn && tba_lossRun.length > 0 ? tba_dvJoin(tba_dvLossM) : null; var dvn = out.length; tba_dvLossM = [];      // (rebuild delivery, tba_jr: journal.hx DELIVERY)
  if (tba_lossRun.length > 0) {
    var ws = []; for (lr in tba_lossRun) ws.push(lr[0]);
    var lv = (ws.length > 1 || tba_pluralWho(ws[0]) ? " lose " : " loses ") + tba_lossRun[0][1]; var ll = tba_gainWhoWords(ws, false) + lv;
    tba_lossRun = [];
    out.push(["Q", "combat", "word", ll, ""]); tba_lineNote(ll); tba_noteFull(ll, tba_gainWhoWords(ws, true) + lv);
  }
  if (tba_dvOn) tba_dvTag(out, dvn, dvm);      // (rebuild delivery, tba_jr: journal.hx DELIVERY)
  0;
};
tba_FlxTimer = Type.resolveClass("flixel.util.FlxTimer");
tba_timerList = function() {
  var mgr = tba_FlxTimer == null ? null : Reflect.field(tba_FlxTimer, "globalManager");
  var ts = mgr == null ? null : Reflect.field(mgr, "_timers");
  ts == null ? [] : ts;
};


// ==== THE BATTLE LOOK. It runs when a journal record came (pump.cpp pump_tick), at a key and at a screen change; what waits on
// anything else asks for the next look at its end
tba_syncBattle = function(out, flags) {
  var b = Reg.getBattleState(); var hs0 = out.length;      // (this look's records start at hs0)
  tba_dvLk = [out, hs0, b];      // (this look's queue step is still to run; a throw before it hands the look to the queue from sync.hx, journal.hx tba_dvFail)
  tba_lookN++;
  if (b == null) { tba_b = null; tba_evq = []; tba_lkActs = []; tba_burstB = null; tba_burstWho = null; }
  else {
    if (b != tba_b) {
      // a new battle: nothing of the last one's is news
      tba_b = b; tba_turnChar = null; tba_turnCount = -1; tba_lkNew = 2;
      tba_toPending = "";
      tba_ctrSprites = []; tba_ctrFields = []; tba_ctrSeenObjs = []; tba_ctrSeenWords = []; tba_ctrPending = []; tba_ctrLastObjs = []; tba_ctrLastWords = []; tba_ctrHeld = [];
      tba_lastActor = null; tba_lastSkill = null; tba_pickPend = [];
    }
    // a turn-order report held for a hero's turn line: dropped once the battle is decided, said alone when the turn passes
    // with no menu
    if (tba_toPending != "" && tba_battleDecided(b)) { out.push(["C", "log", "turn order report [" + tba_toPending + "] held for a turn line, dropped: the battle is decided"]); tba_toPending = ""; }
    if (b != tba_burstB || b.selectedCharacter != tba_burstWho) {
      // the turn passing to another unit, or a new battle: every use of the turn before has ended (journal_strikes.hx), and
      // what is still queued is due (the marker "dvact", which tba_dvLook takes away)
      if (b == tba_burstB) tba_orderFlush(out);
      if (tba_jsOn) tba_jsTurnEnd();
      tba_burstB = b; tba_burstWho = b.selectedCharacter;
      if (tba_dvOn) out.push(["C", "dvact"]);
    }
    if (tba_jrLife) tba_jlSay(out);      // who joined, left, was downed, died or rose (journal_life.hx)
    tba_battleRecords(out, b);
    if (tba_jsOn) tba_jsAfter(out, b.postBattle == true);      // the uses whose hits are complete (journal_strikes.hx), for the composer
    tba_battleEvents(out, b);
    tba_pickCheck(out, b);
    // what only a unit's own watcher tells (bosses.hx, bespoke\, enemies.hx), and the battlefield's own effects: looked at when
    // a record came, never at a quiet look
    if (tba_lkNew > 0) {      // (two looks after a record, as the pump asks for: what is drawn may follow its call by a frame)
      tba_lkNew--; tba_lkRost = !tba_lkSame(b);
      if (tba_lkRost || tba_lkFx) tba_lkPlace = true;
      tba_mechFrame(out, b);
      if (tba_lkNew == 0) { tba_lkFx = false; tba_lkPic = false; }
    }
    if (tba_lkPlace && b.battleTurns != null && b.battleTurns.length > 0) { tba_lkPlace = false; tba_placeCheck(out, b); }
    if (tba_jcOn) tba_jcLook(out, b, b.postBattle == true);      // the composer's lines (journal_compose.hx)
    var nturn = out.length;
    tba_battleTurn(out, b);
    tba_ownTurn(out, b);
    // counters the game updated this frame: said, unless the hero's own turn line has just said them
    // (one updated just before the hero's menu opens waits for that line; if no menu comes, as on auto battle, it is said before the next battle record)
    if (out.length > nturn) { var hk = []; for (ch2 in tba_ctrHeld) if (ch2[0] != tba_turnChar) hk.push(ch2); tba_ctrHeld = hk; }
    for (cp in tba_ctrPending) {
      if (out.length > nturn && cp[0] == tba_turnChar) { }
      else if (cp[0] != null && cp[0] == b.selectedCharacter && (tba_turnChar != cp[0] || b.battleTurns.length != tba_turnCount)) tba_ctrHeld.push(cp);
      else tba_cline(out, cp[1]);
    }
    tba_ctrPending = [];
    if (tba_dvOn) tba_dvTurnMark(out, nturn);      // (rebuild delivery, tba_jr: the turn line, the own-turn line and the counters, kept apart: what is queued drops before them, journal.hx DELIVERY)
    // the battle's end: the outcome in a word (the game shows it as a picture and music), then what was recovered
    if (b.postBattle == true && !tba_postSaid) {
      tba_postSaid = true;
      var foes = 0; for (c in b.team2) if (c != null && !c.isDummy && !c.isDead) foes++;
      var up = 0; for (c in b.team1) if (c != null && !c.isDummy && !c.isDead && c.isDowned != true && c.isSummoned != true) up++;
      tba_cline(out, foes == 0 ? "Victory" : (up == 0 ? "Defeat" : "Battle over"));
      var gotItems = false;
      var known = [b.allyChrome, b.enemyChrome, b.actionChrome, b.skillChrome, b.itemChrome, b.confirmChrome, b.breakChrome, b.speedChrome, b.autoChrome];
      for (c in Chrome.currentChromes) if (c.exists && c.alive && c.visible && !c.hasInputFocus && known.indexOf(c) < 0 && b.nameChromes.indexOf(c) < 0 && c.optionList.length > 0 && tba_inState(b, c)) {
        var items = []; for (o in c.optionList) if (tba_trim(tba_lt(o)) != "") items.push(tba_trim(tba_lt(o)));
        if (items.length > 0 && c.optionList.length < 30 && !gotItems) { gotItems = true; out.push(["Q", "rewards", "word", items.join(", "), ""]); }   // the first such list is the recovered items
      }
    }
    if (b.postBattle != true) tba_postSaid = false;
  }
  if (tba_dvOn) tba_dvLook(out, hs0, b);      // (the look's lines into the queue, and what drops, journal.hx DELIVERY)
  // waits no record ends: a timer only the game's list tells of, a downing's pose, the battle won or lost before the game says so
  if ((tba_dqOn && tba_dvSelf && tba_dqSizeN() > 0) || tba_jtwWalk || (b != null && b.postBattle != true && tba_battleDecided(b))) out.push(["C", "resync", "1", ""]);
  tba_jtwWalk = false;
  0;
};

"tba ok"
