// readers/mechanics.hx - THE MECHANICS TABLE: what a skill, an effect, a trait or a picture adds to or changes in
// the lines the battle readers compose, kept as data so that bespoke work is an entry, not a new code path.
//
// One of the mod's reader files (see manifest.txt); the HOUSE RULES at the top of core.hx bind it. Written Q7-R,
// 2026-12-01.
//
// KEYS. A skill, effect or trait by its display name, as the game gives it (`skill.get_name()`: "Fire Team",
// "Inner Peace"); an effect record carries the name of the skill that made it, so one key covers the skill line, the
// effect lines and the cause on a number. Where two different skills share a display name, a key "class:<the class's
// short name>" ("class:FireTeam") is looked for first, for skill objects. Pictures have keys of their own:
// "float:<stem>" a picture floated over a fighter (stem of its image file: "bleeding"), "icon:<stem>" an effect-row
// picture the game gives no words ("icon:crit_chance_down", the frame without "ei_" and ".png"), "row:<frame>" a
// picture on a skill row ("row:ei_bonus_action.png"), "counter:<picture word>" a class counter's picture ("honor"),
// "banner:<text>" a name the battle banner shows alone ("banner:Envy"), "word:<TEXT>" a floating word the game raises
// over a fighter, as drawn, a pop-up's sign kept ("word:PROGRESS+").
//
// FIELDS. Every field may be left out. An entry is an object: {say: "Hi Note", cause: "High Note"}. (A field that
// may hold true or words is tested with Std.string(w) == "true": in this interpreter a string compared with false
// is equal, found live in Q7-3.)
//   say          the words for the name wherever the mod composes it: the skill line, the effect gain, loss and renew
//                lines, the cause on a number, a free turn or a departure. For a picture key: the picture's words.
//   silent       true: the skill line, or this effect's name in a gain, loss or renew line, is left out.
//   add          words added after a comma at the end of this skill's own line ("automatic").
//   outOfTurn    words said instead of "out of turn" when this skill's record comes in another fighter's turn.
//   noOutOfTurn  (2026-12-06) true: nothing is said there instead (Counter, whose name says it: owner).
//   floatWord    (2026-12-06, C3) the word of the picture the game floats over a fighter as this effect is gained,
//                folded into the gain line after the name ("Wolf A gains Spiderling Bite, poisoned.") and into a rise
//                of its stacks after the count ("Leon: Honor x2, attack up."); the picture's own line ("Wolf A:
//                Poisoned.") is then left out as said (floating.hx: the picture's root found in the line).
//   trigger      words said instead of "out of turn" for a record made in another fighter's turn by a fighter who
//                HAS this skill, or whose summoner has it (a passive that makes it act: "Fire Team"; Pack Leader
//                making Ghalib's beast act). triggerFor: a list of the record skills it applies to (["Pulse Rifle"]);
//                left out, any. triggerSame: true, only when the record's skill is the one another fighter of the
//                same side announced just before (Spell Refraction repeating an ally's spell). triggerWhen: a
//                function (or registered name) called as f(ctx) with {who, skill, record, last, lastActor}; the
//                entry applies only when it gives true.
//   commands     (Q7-5) true: a skill by which its holder makes an ally act in the holder's turn (Command, Instruct,
//                Deja Vu); the ally's record names it in place of "out of turn".
//   cause        the words for this skill as the cause of a number, a free turn or a departure (instead of its name).
//   alwaysCause  true: a number carrying this skill names it even when it is the action just announced (a rider).
//   turn         words added to the hero's turn line while the hero carries this effect; true: the effect's own
//                name (its say), as for a stance held ("Blitz Stance").
//   state        words added to the fighter's states (target row, review line, status screen) while it carries this effect.
//   reflects     true: a fighter carrying this effect turns hits back (the number line's ", reflected").
//   root         ("float:" keys) the word looked for in lines just said, so the picture is not said twice.
//   face         ("banner:" keys) true: the banner is a boss changing face; the boss is named ("Sin changes face: Envy").
//   minLevel     the entry applies only when the skill object's level is at least this (L2 and L3 wordings).
//   shields      (S09) true: an effect that absorbs, blocks or cuts part of a hit; named, while held, on a hit the
//                game marks reduced ("Leon takes 20, Holy Shield"). Only effects held count, not skills known.
//   dispels      (S27) true: a skill that removes or takes effects; an effect loss said within three seconds of its
//                announcement, in the same turn, names it: "Brute loses Howl, Shatter". A number: from that skill
//                level up (not minLevel, which would also drop the entry's other fields below that level).
//   dispelsOnly  (Q7-5) with dispels: the effect names it takes; other losses just after it are not named with it
//                (Break Ice takes Frostbite only).
//   takesControl (S21) true: what makes its holder play itself; named on its turn line ("Keekuko's turn,
//                uncontrolled, Own Tempo").
//   converts     (S14) true: a skill, trait or effect that turns damage its holder takes into another type; named as
//                the cause on a converted number ("Emmy loses 40 MP, Runed Vestments").
//   cutsHealing  (S17) true: an effect or skill that cuts or nullifies its holder's healing; named on a heal of 0 or
//                a heal the game marks reduced ("Edgard heals 0, Bloodline").
//   link         (S08) words before the partner's name on this effect's gain line: the other fighter the record ties
//                its holder to, its targetCharacter, else the user of the skill that made it ("Wensho gains Dark
//                Bond, with Brute A", "Brute A gains Taunt, to Leon", "Paul gains Protect, from Leon"; seen live).
//                "from" is said "to" on the record the giver holds, tied to the partner by its targetCharacter ("Leon
//                gains Protect, to Harry", "Harry gains Support, to Leon"; 2026-12-02).
//   withCause    ("float:" and "word:" keys) true: the skill announced in the last four seconds of the same turn is
//                added as the cause ("Blue Blob loses turn progress, Hack"). "other": that skill only when another
//                fighter used it, else an effect the fighter carries with "interrupts" ("Brute B: Interrupted, Prank").
//   interrupts   true: an effect that interrupts its carrier's next skill (Prank's mark); named as the cause of the
//                Interrupted picture when no other fighter's skill was just announced.
//   verb         ("word:" keys) true: said as "Name <say>" ("Brute loses turn progress"), not "Name: <say>".
//   detail       ("word:" keys) the speech detail from which the word is said (default 2).
//   gainCause    (Q7-4) words after this effect's name on its gain line ("Leon gains Pacifist, Guru's vow"); true: the
//                skill announced in the last four seconds of the same turn, when it is not the effect itself.
//                A list of skill names: the skill just announced, only when it is one of them (Q7-5).
//   stackCause   (Q7-4) the same for this effect's running stack-count line ("Brute: Frost x3, Break Ice"; S06);
//                with true, not on the fighter the announced skill was aimed at (its own line said it).
//   departCause  (Q7-5) true: the same as deathCause for a departure ("leaves" line) of its holder (Fickle).
//   fallCause    (Q7-5) the same as stackCause, for a fall in the count only ("Charlie: Heroism x2, an ally downed"),
//                and for the loss of every stack ("Charlie loses Heroism x5, an ally downed").
//   recordAdd    (Q7-4) words added after a comma to every skill line of a fighter while it holds this effect
//                ("Rex: Leadstorm, Overdrive"); recordFor: a list of the record skills it applies to.
//   automatic    (Q7-5) true: a skill the game fires by itself in its holder's own turn without flagging it a
//                passive action; its line ends "automatic" as S23's do (Midnight Curse).
//   causesNext   (Q7-5) true: the same fighter's next skill record in the same battle turn names this skill (Pray at
//                level 3 with minLevel: 3: "Lydia: Renewal on Leon, Pray").
//   deathCause   (Q7-5) true: a skill, trait or relic whose holder's every death is its doing; named on the "dies"
//                line in place of any other cause ("Kazuo dies, Honor Code").
//   instability  (S53, Q7-5) true: an enemy skill that moves the Instability meter; a change of the drawn number
//                just after it is said with it ("Instability 45%, Carnage").
//   pick         (S41, Q7-4) a random pick the record does not carry: the name of a field on the record's skill
//                object ("throwee"), or a function f(skill, who) from the hero's file giving the picked thing. Read
//                when the record comes and again over the next two seconds; said once, when it holds something new,
//                as "<fighter>: <skill>, <pick>" (a fighter named, a skill by its name, a list joined). pickWords:
//                words before the pick ("throws" gives "Korr: Toss, throws Leon").
//   skipsTurn    (S21, Q7-6) true: an effect or skill that makes its holder lose turns (Bargain, Banish, a channel);
//                a turn that passes its holder with no record is said "Leon skips the turn, Bargain".
//   replaces     (S39, Q7-6) true: a skill or trait by which its holder is replaced, at its death, by another of the
//                same name (Replacement, Faceless); the newcomer's line is "Javed replaced, Replacement".
//   redirects    (S11, Q7-8, from drafts 7) true: a passive that moves a hit onto another fighter (Venerated, Sleight
//                of Hand, Pale Servants, Guard Imp). The moved hit carries the attacker's skill; it is said by its
//                mechanism and its host, the fighter holding the passive: "Zombie takes 60, Pale Servants for Sovras".
//                See REDIRECTED HITS below. redirectHolds: an effect the moved hit's fighter must hold (Venerated:
//                Fortify).
//   deathMark    (S29, Q7-8) true, or the giver's lowest level: an effect that makes its holder die at the downing
//                instead of bleeding out; the death line names it ("Brute A dies, Sever Soul"; battle.hx tba_deathMark).
//   (The fields below are read in enemies.hx and bosses.hx, drafts 5 and 6, merged in Q7-7.)
//   swallows     (S52) true: an effect by which one fighter holds another out of play (Big Slam, Devour); the
//                swallowed one's gain says "swallowed by <fighter>", its loss "released", its state and its untagged
//                ticks name it.
//   removes      (S52) true: a skill that takes a fighter out of the battle (Atomize); the leave or death line of the
//                fighter it was just aimed at names it.
//   targetTrigger (S55) words said instead of "out of turn" for a record whose TARGET holds this skill, trait or
//                effect (Coward: the ally in front made to Protect its holder). targetTriggerFor: the record skills.
//   fallTrigger  (S58) false: this skill's record made by an enemy at 0 HP is not worded "as it falls" (Detonate).
//   allyDeathBanner (S58) true: a trait whose banner shows on an ally's death; the banner names its holder and the
//                death ("Champion: Champion Nexus, from Cryo Trt's death").
//   allyDeathCause (S58) true: a living fighter holding this is the cause of a downed ally's death with no hit
//                ("Zombie dies, Well of Souls").
//   joinCause    (S49) true or words: an arrival on its holder's side is its doing, unless another fighter of that
//                side announced a skill just before ("Toxic Imp joins the battle, Pit Summoner").
//   replaceVerb  (S49) on the skill a fighter announces just before another takes its place with no death record:
//                the verb of the one line said for both ("Egg A hatches into Spiderling F").
//   goneWord     (S49) said in place of "dies" or "leaves" when the holder goes ("Shard shatters").
//   fells        (S48) true: a death on the holder's side within six seconds after the holder's own is said "with"
//                it ("Magma Pup A dies, with Magma Beast"); a function f(holder, skill): while it gives true, a death
//                on the holder's side with no hit is the skill's doing ("Cultist dies, Soul Pod").
//   volley       (owner, 2026-12-03) true on a skill that writes each missile's hit in its own timer (Missile Barrage,
//                Missile Pod): its strike is complete only when its last missile is written, so its hits are said
//                together then (battle.hx, VOLLEYS).
//   Words the owner can rename with a `say` entry of that key (enemies.hx): "resist count" ("Resist x2"),
//   "confused", "taunted by", "swallowed by", "released", "as it falls", "from the death of", "joins with".
//   fn           the rare case data cannot express: a function, or the name it was registered under with
//                tba_mechHandler. It is called as fn(point, ctx, line) and gives the line to say ("" says nothing).
//                point names where it is called (below); ctx holds what is known there (who, skill, target, record,
//                number, name, kind, text); line is the line as composed so far.
//
// WHERE THE TABLE IS CONSULTED (the points; a handler registered with tba_mechOn(point, f) is called at its point for
// every line, for things that belong to a fighter rather than a name):
//   "skill"   a skill record's line ("Carmen: Pulse Rifle on Brute A, Fire Team"), keyed by the record's skill.
//   "record"  downed, dies, leaves, revived, gains a free turn, joins the battle, renewed (kind "renew", ctx.record
//             the renewed names; B104); ctx.kind says which. A free turn's
//             cause and a departure's cause use the skill's `cause` or `say`. A revive names the skill its record
//             carries when that is not the skill just announced ("Rock revived, Enchanted Core"; alwaysCause: always).
//   "gain", "lose", "renew"   each effect name in those lines, keyed by the effect's name; ctx.who, ctx.name. A
//             handler gives the words for that one name ("" leaves it out).
//   "number"  a hit, heal, miss or MP line, keyed by the number's skill; the cause word uses `cause` or `say`.
//   "turn"    the hero's turn line: `turn` words of each effect the hero carries, and handlers (their result is added).
//   "state"   the states said on the target row, the review line and the status screen: `state` words, and handlers.
//   "banner"  a name the battle banner shows alone, keyed "banner:<text>".
//   "counter" a class counter's line when the game updates it ("Heroism 3"), keyed "counter:<picture word>";
//             ctx.who the hero, ctx.text the words now, ctx.before the words last said or seen (a handler can add a
//             cause: "Heroism 3, an ally downed").
//   "frame"   (Q7-7, drafts 5 and 6) once per look at a battle, after the departures, bleed-outs and rises
//             (tba_mechFrame below; one call in tba_syncBattle). Handlers only: f("frame", {out, battle}, "") says
//             lines with tba_cline(ctx.out, ...) or gives them back joined with "\n". Used by enemies.hx (S26's
//             resist words, S51's confused memory, S59's opening line) and bosses.hx (the boss and effect watchers:
//             tba_bossWatch, tba_fxWatch). A single-file reload of a file that registers on it doubles its handlers.
// Picture keys are read where the picture is worded: floating pictures, effect-row pictures, skill-row marks,
// class counters.
//
// WHERE ENTRIES LIVE. The entries below are the shared ones, moved here from the readers (Q7-R). A hero's or an enemy's
// own entries and handlers live in its own file under bespoke/ (bespoke/space_marine.hx), loaded after this file,
// so two agents working on different heroes never touch the same file.

tba_mechT = new haxe.ds.StringMap();      // key -> entry
tba_mechFns = new haxe.ds.StringMap();    // handler name -> function
tba_mechAll = new haxe.ds.StringMap();    // point -> the handlers called for every line at that point
tba_mechTriggers = 0;                     // how many entries carry "trigger" (the fighter's skills are looked at only when some do)

// an entry for a key that has one already is merged into it, field by field (Q7-3): the shared entries here and a
// hero's file may both speak of "Shake Off" or "Protect" without either losing its fields
tba_mechAdd = function(key, e) {
  var old = tba_mechT.get(key);
  if (old == null) { tba_mechT.set(key, e); if (Reflect.field(e, "trigger") != null) tba_mechTriggers++; }
  else { if (Reflect.field(old, "trigger") == null && Reflect.field(e, "trigger") != null) tba_mechTriggers++; for (f in Reflect.fields(e)) Reflect.setField(old, f, Reflect.field(e, f)); }
  0;
};
tba_mechHandler = function(name, f) { tba_mechFns.set(name, f); 0; };
tba_mechOn = function(point, f) { var l = tba_mechAll.get(point); if (l == null) { l = []; tba_mechAll.set(point, l); } l.push(f); 0; };

// the entry for a key, or null; one field of an entry (null when there is no entry or no such field)
tba_mech = function(key) { key == null ? null : tba_mechT.get(Std.string(key)); };
tba_mf = function(e, field) { e == null ? null : Reflect.field(e, field); };
// a field of a key's entry, or the given default
tba_mechGet = function(key, field, dflt) { var v = tba_mf(tba_mech(key), field); v == null ? dflt : v; };
// the entry for a skill object: by its class first ("class:FireTeam"), then by its display name; none below its minLevel
tba_mechOfSkill = function(sk) {
  var e = null;
  if (sk != null && tba_cn(sk) != "String") {
    var cn = tba_cn(sk); e = tba_mechT.get("class:" + cn.substr(cn.lastIndexOf(".") + 1));
    if (e == null) { var nm = sk.get_name(); if (nm != null) e = tba_mechT.get(Std.string(nm)); }
    if (e != null && tba_mf(e, "minLevel") != null) { var lv = Reflect.field(sk, "level"); if (lv == null || lv < e.minLevel) e = null; }
  }
  e;
};
// the words for a name: the entry's say, or the name itself
tba_mechSay = function(e, name) { var w = tba_mf(e, "say"); w == null ? name : Std.string(w); };
// the words for a name as a cause: cause, else say, else the name
tba_mechCause = function(e, name) { var w = tba_mf(e, "cause"); w == null ? tba_mechSay(e, name) : Std.string(w); };
// a class counter's picture word as said
tba_mechCounter = function(pic) { tba_mechSay(tba_mech("counter:" + pic), pic); };

// the entry's handler, then every handler for this point; each gives the line said ("" says nothing)
tba_mechRun = function(point, e, ctx, line) {
  var r = line; var f = tba_mf(e, "fn");
  if (f != null && tba_cn(f) == "String") f = tba_mechFns.get(f);
  if (f != null) r = f(point, ctx, r);
  var all = tba_mechAll.get(point);
  if (all != null) for (h in all) if (r != null) r = h(point, ctx, r);
  r == null ? "" : r;
};

// the "frame" point (Q7-7, from drafts 5 and 6): called once per look at a battle from tba_syncBattle (battle.hx),
// after the departures, the bleed-out counts and the rises, before the end lines. Each handler registered with
// tba_mechOn("frame", f) is called as f("frame", {out: the records of this look, battle: b}, ""). It may say lines
// itself with tba_cline(ctx.out, ...) or reword a line already in out (enemies.hx), or give lines back, several
// joined with "\n" (bosses.hx); "" says nothing.
tba_mechFrame = function(out, b) {
  var all = tba_mechAll.get("frame");
  if (all != null && b != null) for (h in all) { var w = h("frame", {out: out, battle: b}, ""); if (w != null && Std.string(w) != "") for (l in Std.string(w).split("\n")) if (l != "") tba_cline(out, l); }
  0;
};

// the skill line: the end of a record made in another fighter's turn. The record's own skill may name it
// (outOfTurn); otherwise a skill the fighter has whose entry carries "trigger" (and, with triggerFor, lists this
// record's skill); otherwise "out of turn".
tba_mechTrigger = function(e, a, sk) {
  var w = tba_mf(e, "outOfTurn");
  if (w == null && tba_mechTriggers > 0 && a != null && a.character != null) {
    // the fighter's own skills, then its summoner's (a summon made to act by its host's passive)
    var holders = [a.character]; var smn = Reflect.field(a.character, "summoner"); if (smn != null && smn != a.character) holders.push(smn);
    for (hc in holders) if (w == null && Reflect.field(hc, "allSkills") != null) for (s in hc.allSkills()) if (w == null && s != null) {
      var se = tba_mechOfSkill(s); var tg = tba_mf(se, "trigger");
      if (tg != null && tba_mechTriggerOk(se, a, sk)) w = tg;
    }
  }
  // commands (Q7-5, batch 4's gap): an ally made to act by the turn's owner, who holds a skill whose entry says
  // `commands` (Command, Instruct, Deja Vu): "Leon: Guard Strike on Brute A, Command."
  if (w == null && a != null && a.character != null) {
    var cb = Reg.getBattleState(); var ow = cb == null ? null : cb.selectedCharacter;
    // the skill just announced by an ally, when it says `commands` (Deja Vu: "Keekuko: Deja Vu on Leon." then "Leon:
    // Guard Strike on Brute A, Deja Vu."); this runs before the record is noted, so tba_lastSkill is the previous one
    var lps = tba_lastSkill; var lpa = tba_lastActor;
    if (cb != null && lps != null && tba_cn(lps) != "String" && lpa != null && lpa != a.character && tba_teamOf(cb, lpa) == tba_teamOf(cb, a.character) && cb.battleTurns.length == tba_lastTurns) { var lpe = tba_mechOfSkill(lps); if (tba_mf(lpe, "commands") == true) w = tba_mechCause(lpe, Std.string(lps.get_name())); }
    if (w == null && ow != null && ow != a.character && Reflect.field(ow, "allSkills") != null && tba_teamOf(cb, ow) == tba_teamOf(cb, a.character)) for (cs in ow.allSkills()) if (w == null && cs != null) { var ce = tba_mechOfSkill(cs); if (tba_mf(ce, "commands") == true) w = tba_mechCause(ce, Std.string(cs.get_name())); }
  }
  w == null ? "out of turn" : Std.string(w);
};
// a trigger entry's conditions: triggerFor (the record's skill listed), triggerSame (the same skill another fighter
// of the same side announced just before; this runs before the record itself is noted, so tba_lastSkill and
// tba_lastActor are still the previous record's), triggerWhen (a function's yes)
tba_mechTriggerOk = function(se, a, sk) {
  var ok = true; var tf = tba_mf(se, "triggerFor");
  if (tf != null && tf.indexOf(sk) < 0) ok = false;
  if (ok && tba_mf(se, "triggerSame") == true) {
    var pb = Reg.getBattleState(); var pa = tba_lastActor; var ps = tba_lastSkill;
    ok = pa != null && ps != null && pa != a.character && pb != null && tba_teamOf(pb, pa) == tba_teamOf(pb, a.character) && Std.string(ps.get_name()) == sk;
  }
  var tw = tba_mf(se, "triggerWhen"); if (tw != null && tba_cn(tw) == "String") tw = tba_mechFns.get(tw);
  if (ok && tw != null) ok = tw({who: a.character, skill: a.skill, record: a, last: tba_lastSkill, lastActor: tba_lastActor}) == true;
  ok;
};
// the skill line's own additions: "add" after a comma, then the handlers
tba_mechSkillLine = function(e, a, line) {
  var r = line; var ad = tba_mf(e, "add");
  if (ad != null && r != "") r += ", " + ad;
  // causesNext (Q7-5): the fighter's own skill just before, in this same battle turn, names itself on this record
  // (Pray at level 3 gives a free Holy skill: "Lydia: Renewal on Leon, Pray"). This runs before the record is
  // noted, so tba_lastSkill is still the previous record's.
  var nb = Reg.getBattleState(); var ps = tba_lastSkill;
  if (r != "" && a != null && nb != null && ps != null && tba_cn(ps) != "String" && tba_lastActor == a.character && nb.battleTurns.length == tba_lastTurns && a.skill != ps) {
    var pe = tba_mechOfSkill(ps); var psn = Std.string(ps.get_name());
    if (tba_mf(pe, "causesNext") == true && (a.skill == null || tba_cn(a.skill) == "String" || Std.string(a.skill.get_name()) != psn)) r += ", " + tba_mechCause(pe, psn);
  }
  // recordAdd (Q7-4): words from an effect the fighter holds while it acts
  var ru = a == null ? null : a.character; var rsn = a == null || a.skill == null || tba_cn(a.skill) == "String" ? "" : Std.string(a.skill.get_name());
  // (picture-only records count: Leadstorm's own effect may be one; Q7-5)
  var rfx = []; if (r != "" && ru != null && Reflect.field(ru, "battleEffects") != null && ru.battleEffects.effects != null) for (rx in ru.battleEffects.effects) if (rx != null && rx.skill != null) rfx.push(Std.string(rx.skill.get_name()));
  for (fxn in rfx) {
    var fe = tba_mech(fxn); var ra = tba_mf(fe, "recordAdd"); var rf = tba_mf(fe, "recordFor");
    if (ra != null && (rf == null || rf.indexOf(rsn) >= 0) && r.indexOf(", " + Std.string(ra)) < 0) r += ", " + Std.string(ra);
  }
  if (tba_mf(e, "pick") != null && a != null && a.skill != null && tba_cn(a.skill) != "String") tba_pickNote(e, a);
  if (tba_mf(e, "silent") == true) r = "";
  tba_mechRun("skill", e, {who: a.character, skill: a.skill, target: a.target, record: a}, r);
};
// a record line other than a skill's (downed, dies, leaves, revived, free turn, joins): the handlers for "record"
tba_mechRecord = function(kind, who, rec, line) {
  var all = tba_mechAll.get("record");
  all == null ? line : tba_mechRun("record", null, {kind: kind, who: who, record: rec}, line);
};
// effect names for a gain, loss or renew line: each by its say, left out when silent or when a handler gives ""
tba_mechNames = function(names, point, who) {
  var r = [];
  for (n in names) {
    // (Q7-7 live: an effect of a skill with no display name, VillainPhases' 5-turn mark on the finale's helper heroes,
    // was said "Wensho, Zeke, Lydia gain null."; a name the game draws nowhere is left out, as a silent one is)
    var e = tba_mech(n); var w = (tba_mf(e, "silent") == true || n == null || Std.string(n) == "null" || Std.string(n) == "") ? "" : tba_mechSay(e, n);
    // S31 (Q7-6): an aspect taken up (a skill made from the game's Aspect template: the Cyborg's weapons, the Samurai's
    // spirits, Flight, Death Shroud, Steam Mech) says the turns its record runs: "SK04-A gains Arm Missile Pod, 4 turns"
    if (w != "" && point == "gain") { var atn = tba_aspectTurns(who, n); if (atn > 0) w += ", " + atn + (atn == 1 ? " turn" : " turns"); }
    if (w != "" && point == "gain" && tba_mf(e, "gainCause") != null) { var gcw = tba_causeWords(tba_mf(e, "gainCause"), who, n); if (gcw != "") w += gcw; }
    // (2026-12-02, owner: a "from" link read on the record the giver holds is said "to". The Medic's Support puts one
    // record on the ally and one on the Medic, tied to the ally, and the Medic's line had said "Harry gains Support,
    // from Wensho"; now "Harry gains Support, to Wensho", while Wensho's stays "from Harry". Protect the same.)
    // (2026-12-07, item 49 (4)) every partner the fighter's records of this name tie it to, not only the first: "Leon:
    // Protect x3, to Lydia, Wensho, Claire" (it had been "Leon: Protect, to Lydia x3" after he protected three allies)
    if (w != "" && point == "gain" && tba_mf(e, "link") != null) w += tba_linkWords(who, n, Std.string(e.link));
    // (2026-12-06, review B5: copies, the number of this name in this one line, so that a handler counting the fighter's
    // records of the name can tell two stacks gained at once from a rise: guru.hx's Pacifist)
    if (w != "" && (tba_mf(e, "fn") != null || tba_mechAll.get(point) != null)) w = tba_mechRun(point, e, {who: who, name: n, copies: tba_countOf(names, n)}, w);
    if (w != "" && point == "gain") w += tba_floatFold(n);      // (C3: the floating picture's word, last)
    if (w != "") r.push(w);
  }
  r;
};
// (2026-12-06, C3) the floating picture's word an effect's gain is said with, as ", <word>", or ""
tba_floatFold = function(n) { var fw = tba_mechGet(n, "floatWord", null); fw == null || Std.string(fw) == "" ? "" : ", " + Std.string(fw); };
// S31 (Q7-6): the turns the aspect effect named n on fighter c runs (its record's durationTurns), or 0 when it is no
// aspect or carries no turns
tba_Aspect = Type.resolveClass("timegame.skills.templates.Aspect");
tba_isAspect = function(sk) { sk != null && tba_Aspect != null && tba_cn(sk) != "String" && Std.is(sk, tba_Aspect); };
tba_aspectTurns = function(c, n) {
  var r = 0;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (r == 0 && e != null && e.skill != null && Std.string(e.skill.get_name()) == n && tba_isAspect(e.skill)) { var dt = Reflect.field(e, "durationTurns"); if (dt != null && dt > 0) r = dt; }
  r;
};
// gainCause and stackCause: true, the skill just announced in the same turn (not the effect itself); words, those
// words; as ", <cause>" or ""
tba_causeWords = function(v0, who, n) {
  var r = ""; var v = v0;
  // (Q7-6: never once the turn's end ticks have come after the skill: what comes then is not its doing)
  if (tba_tickAt > tba_lastSkillAt && v != null && (tba_cn(v) == "Array" || Std.string(v) == "true")) v = null;
  // a list (Q7-5, batch 4's gap): the skill just announced, only when it is one of these ("Plague": ["Bubo Burst"])
  if (v != null && tba_cn(v) == "Array") { if (tba_lastSkill != null && tba_cn(tba_lastSkill) != "String" && v.indexOf(Std.string(tba_lastSkill.get_name())) >= 0) r = tba_recentCause(who, true); }
  else if (v != null && Std.string(v) == "true") { r = tba_recentCause(who, true); if (r == ", " + n) r = ""; }
  else if (v != null && Std.string(v) != "" && Std.string(v) != "false") r = ", " + Std.string(v);
  r;
};
// (stackCause true: not on the fighter the skill just announced was aimed at, whose line already says it: "Ivan:
// Ice Bolt on Brute A." then "Brute A: Frostbite x3"; a spread onto Brute B names it. Q7-5)
tba_stackCause = function(n, who) { var v = tba_mf(tba_mech(n), "stackCause"); v == null || (Std.string(v) == "true" && who != null && tba_lastTarget == who) ? "" : tba_causeWords(v, who, n); };
// S41, random picks (Q7-4): a record whose skill's entry has "pick" is noted; the pick is said once it holds something
tba_pickPend = [];      // [skill object, entry, fighter, line start, words when noted, ticks]
tba_pickValue = function(e, sk, who) {
  var p = tba_mf(e, "pick"); var v = null;
  try { v = tba_cn(p) == "String" ? Reflect.field(sk, p) : p(sk, who); } catch (ex:Dynamic) { v = null; }
  tba_pickWords(v);
};
tba_pickWords = function(v) {
  var r = "";
  if (v != null) {
    if (tba_cn(v) == "Array") { var ws = []; for (x in v) { var xw = tba_pickWords(x); if (xw != "") ws.push(xw); } r = ws.join(", "); }
    else if (Reflect.field(v, "battleEffects") != null || Reflect.field(v, "partyPosition") != null) r = tba_name(v);
    else if (Reflect.field(v, "get_name") != null) r = Std.string(v.get_name());
    else r = Std.string(v);
  }
  r == "null" ? "" : r;
};
tba_pickNote = function(e, a) {
  var sn = tba_mechSay(e, Std.string(a.skill.get_name()));
  tba_pickPend.push([a.skill, e, a.character, tba_name(a.character) + ": " + sn, tba_pickValue(e, a.skill, a.character), FlxG.game.ticks]);
  0;
};
tba_pickCheck = function(out, b) {
  var keep = []; var now = FlxG.game.ticks;
  for (p in tba_pickPend) {
    var w = tba_pickValue(p[1], p[0], p[2]); var late = now - p[5] >= 2000;
    if (w != "" && (w != p[4] || late)) { var pw = tba_mf(p[1], "pickWords"); tba_cline(out, p[3] + ", " + (pw == null ? "" : Std.string(pw) + " ") + w); }
    else if (!late) keep.push(p);
  }
  tba_pickPend = keep;
  if (keep.length > 0) out.push(["C", "resync", "6"]);
  0;
};
// S08: the fighter an effect record named n on fighter c ties it to: the record's targetCharacter, else the user
// of the skill that made it, when that is another fighter; or null. tba_linkGiven is left true when the partner is the
// record's targetCharacter and the record's skill is one of c's: c gave the effect to the partner (the Support
// record on the Medic, a Protect record on the Knight)
tba_linkGiven = false;
tba_linkPartner = function(c, n) {
  var r = null; tba_linkGiven = false;
  // (the effect records, then the picture-only records: Racketeer's picture, B147; Q7-5)
  var lrecs = []; if (c != null && c.battleEffects != null) { if (c.battleEffects.effects != null) for (x in c.battleEffects.effects) lrecs.push(x); var lie = Reflect.field(c.battleEffects, "iconEffects"); if (lie != null) for (x2 in lie) lrecs.push(x2); }
  for (e in lrecs) if (r == null && e != null && e.skill != null && Std.string(e.skill.get_name()) == n) {
    var tc = Reflect.field(e, "targetCharacter"); var sc = Reflect.field(e.skill, "character");
    if (tc != null && tc != c && Reflect.field(tc, "battleEffects") != null) { r = tc; tba_linkGiven = sc == c; }
    else if (sc != null && sc != c && Reflect.field(sc, "battleEffects") != null) r = sc;
  }
  r;
};
// (2026-12-07, item 49 (4)) the link words for every record named n on fighter c, as ", <word> <partner>, <partner>":
// each record's partner as tba_linkPartner finds it (its targetCharacter, else its skill's user), each named once, in the
// order of the records, with "from" said "to" on a record the holder gave (lw0: the entry's link word). Partners under
// different words are grouped by word, in order: "to Lydia, Claire, from Wensho" (a Knight protecting two allies and
// protected by a third). "" when no record names another fighter.
tba_linkWords = function(c, n, lw0) {
  var words = []; var groups = []; var seen = [];
  var lrecs = []; if (c != null && c.battleEffects != null) { if (c.battleEffects.effects != null) for (x in c.battleEffects.effects) lrecs.push(x); var lie = Reflect.field(c.battleEffects, "iconEffects"); if (lie != null) for (x2 in lie) lrecs.push(x2); }
  for (e in lrecs) if (e != null && e.skill != null && Std.string(e.skill.get_name()) == n) {
    var tc = Reflect.field(e, "targetCharacter"); var sc = Reflect.field(e.skill, "character"); var lp = null; var given = false;
    if (tc != null && tc != c && Reflect.field(tc, "battleEffects") != null) { lp = tc; given = sc == c; }
    else if (sc != null && sc != c && Reflect.field(sc, "battleEffects") != null) lp = sc;
    if (lp != null && seen.indexOf(lp) < 0) {
      seen.push(lp);
      var lw = lw0; if (lw == "from" && given) lw = "to";
      var gi = words.indexOf(lw); if (gi < 0) { words.push(lw); groups.push([]); gi = words.length - 1; }
      groups[gi].push(tba_name(lp));
    }
  }
  var ws = []; var i = 0; while (i < words.length) { ws.push(words[i] + " " + groups[i].join(", ")); i++; }
  ws.length == 0 ? "" : ", " + ws.join(", ");
};
// the words a point adds for a fighter (turn: the turn line; state: target row, review line, status screen): the
// field of that name on each effect the fighter carries, and what each handler for the point gives ("" nothing)
tba_mechStates = function(point, c) {
  var r = [];
  if (c != null && c.battleEffects != null) for (n in tba_fxList(c.battleEffects)) { var me = tba_mech(n); var w = tba_mf(me, point); if (w != null && Std.string(w) == "true") w = tba_mechSay(me, n); if (w != null && Std.string(w) != "false" && r.indexOf(Std.string(w)) < 0) r.push(Std.string(w)); }
  var all = tba_mechAll.get(point);
  if (all != null) for (h in all) { var hw = h(point, {who: c}, ""); if (hw != null && hw != "") r.push(hw); }
  r;
};

// ---- THE SHARED ENTRIES, moved here from the readers (Q7-R) ----

// floating pictures (S04, floating.hx tba_floatWord): the word said, and the root looked for in the lines just said.
// A stem with no entry is said as its own words.
tba_mechAdd("float:bleeding", {say: "Bleeding", root: "bleed"});
tba_mechAdd("float:burning", {say: "Burning", root: "burn"});
tba_mechAdd("float:poisoned", {say: "Poisoned", root: "poison"});
tba_mechAdd("float:stunned", {say: "Stunned", root: "stun"});
tba_mechAdd("float:interrupted", {say: "Interrupted", root: "interrupt", withCause: "other"});      // S19
tba_mechAdd("float:free_turn", {say: "Free turn", root: "free turn"});
tba_mechAdd("float:skill_point", {say: "Skill point", root: "skill point"});
tba_mechAdd("float:spell_plus", {say: "Spell up", root: "spell up"});
tba_mechAdd("float:attack_plus", {say: "Attack up", root: "attack up"});
tba_mechAdd("float:gadget_plus", {say: "Gadget up", root: "gadget up"});
tba_mechAdd("float:devils_mark", {say: "Devil's Mark", root: "devil's mark"});

// floating words with words of their own (battle.hx tba_battleEvents; any other word is said as drawn, the attribute
// pop-ups at detail 3). S18: the turn-progress word is a change of turn progress, said at detail 2 with its cause.
tba_mechAdd("word:PROGRESS+", {say: "gains turn progress", verb: true, withCause: true});
tba_mechAdd("word:PROGRESS-", {say: "loses turn progress", verb: true, withCause: true});

// effect-row pictures the game gives no words (S03, floating.hx tba_picWords), after the sentences of their siblings.
// (The absorb, nullify, block, add and reflect families are worded by rule there, not here.)
tba_mechAdd("icon:crit_chance_down", {say: "Critical chance decreased"});
tba_mechAdd("icon:crit_damage_down", {say: "Critical damage decreased"});
tba_mechAdd("icon:free_mp", {say: "free MP"});
tba_mechAdd("icon:healing_down", {say: "Healing decreased"});
tba_mechAdd("icon:hit_chance_up", {say: "Hit chance increased"});
tba_mechAdd("icon:mp_steal", {say: "MP steal"});
tba_mechAdd("icon:no_mp_regen", {say: "No MP regeneration"});
tba_mechAdd("icon:resistance_down", {say: "Resistance decreased"});
tba_mechAdd("icon:alt_reality", {say: "alternate reality"});
tba_mechAdd("icon:fate", {say: "fate"});
tba_mechAdd("icon:rune_cloak", {say: "cloak rune"});
tba_mechAdd("icon:rune_shield", {say: "shield rune"});
tba_mechAdd("icon:rune_swift", {say: "swift rune"});
tba_mechAdd("icon:rune_sword", {say: "sword rune"});
tba_mechAdd("icon:sin_face", {say: "Sin's face"});
tba_mechAdd("icon:mp_reflect", {say: "MP reflect"});
tba_mechAdd("icon:sleep_add", {say: "sleep add"});

// skill-row marks (S34, core.hx tba_rowPics): the pictures a skill row draws beside its name with no word
tba_mechAdd("row:ei_bonus_action.png", {say: "bonus action"});
tba_mechAdd("row:si_skillgroup.png", {say: "opens a menu"});

// names that mislead alone (S46): the Rune Scribe's Imbue Rune sub-skills are named as damage types ("Stun");
// said with their parent wherever the skill object is named (skill line, number cause). Keyed by class, as the
// bare names collide with the damage words.
tba_mechAdd("class:RuneHeal", {say: "Imbue Heal"});
tba_mechAdd("class:RuneEnergy", {say: "Imbue Energy"});
tba_mechAdd("class:RuneSonic", {say: "Imbue Sonic"});
tba_mechAdd("class:RuneStun", {say: "Imbue Stun"});

// links (S08): the word before the partner's name on the gain line. Shared ones seen live; a hero's own go in its file.
tba_mechAdd("Dark Bond", {link: "with"});
tba_mechAdd("Protect", {link: "from"});
tba_mechAdd("Taunt", {link: "to"});
tba_mechAdd("Trash Talker", {link: "to"});
tba_mechAdd("Support", {link: "from"});

// S09: shields, absorbs and negations (the census's list)
for (shq in ["Holy Shield", "Blood Shield", "Block", "Balloon", "Red Balloon", "Surge Protector", "Bone Shield", "Biotic Battery", "Demon Shield", "Insurance", "Barkskin", "Flame Shield", "Bunker", "Flash Freeze", "Junk Armor", "Guard Strike", "Parmula", "Spellscreen", "Spirit Shield", "Sulfuric Residue", "Demon Handbook", "Frost Shield", "Kinetic Barrier", "Power Armor", "Football Pads", "Blind", "Smoke Grenade", "Stoneskin", "Invisible Wall", "Morph Core", "Smoke Bomb", "Divine Shield", "Great Shell", "Service Kevlar", "Heavy Armor", "No-Sell", "Temper", "Shield of Faith", "Personal Shield", "Defend"]) tba_mechAdd(shq, {shields: true});

// S27: skills that remove or take effects (the census's list; level-gated ones apply from that level)
for (dq in ["Shatter", "Cleanse", "Shake Off", "Yoink", "Reprogram", "Firestorm", "Antibiotics", "Faith Healing", "Give Treat", "Magic Wand", "MU-N8", "Bloodlet", "Shed Skin", "Thick Skin", "Cauterize", "Meditate"]) tba_mechAdd(dq, {dispels: true});
for (dq2 in [["Hack", 2], ["Banish", 2], ["Curse", 2], ["Plunder", 2], ["Laugh", 2], ["Extort", 2], ["Healing Aria", 2], ["Healing Rain", 2], ["Self-Repair", 2], ["Penance", 2], ["Treat", 2], ["Mourn", 2], ["Loaf Off", 2], ["Edict", 3], ["Medkit", 3], ["Offering", 3], ["Chakra", 3], ["Regenerate", 3]]) tba_mechAdd(dq2[0], {dispels: dq2[1]});

// S21: what makes a hero play itself (the census's list; a hero's own may be added in its file)
for (tq in ["Own Tempo", "Erratic", "Rogue AI", "Lone Wolf", "Frenzy", "AutoAid"]) tba_mechAdd(tq, {takesControl: true});

// S31: a stance held is said on the hero's turn line (Q7-5: and an armed weapon, the effect id "weapon_skill", the
// Cyborg's, read by batch 4; Q7-6: and any aspect held, Steam Mech, Flight, a Samurai spirit). The game marks a
// stance's effect record with the id "stance"
// (seen live: Zen Trance, Blitz Stance), so this is a rule, not an entry per stance: "Paul's turn, Blitz Stance".
tba_mechOn("turn", function(point, ctx, line) {
  var r = []; var c = ctx.who;
  if (c != null && c.battleEffects != null && c.battleEffects.effects != null) for (e in c.battleEffects.effects) if (e != null && e.skill != null && e.iconOnly != true && (Std.string(Reflect.field(e, "id")) == "stance" || Std.string(Reflect.field(e, "id")) == "weapon_skill" || tba_isAspect(e.skill))) { var sn = Std.string(e.skill.get_name()); var w = tba_mechSay(tba_mech(sn), sn); if (r.indexOf(w) < 0) r.push(w); }
  r.join(", ");
});

// S28 (Q7-5): a fighter the other side cannot target now (Ambush, Hide, Smoke Bomb, Flight and the rest) has the
// state word "untargetable" on its target row, review line and status screen. The test is the game's own:
// BattleAI.cannotBeTargeted(skill), whose argument is the skill doing the targeting (read: BattleAI.canBeTargeted
// passes its own first argument, a Skill, whose field at 0x150 is the target type Skill.canTarget tests; and
// Skill.canTarget passes itself). The skill asked with is the first one a living fighter of the other side has;
// any failure is no word.
// R-0.9 (coordinator, 2026-12-01: "untargetable" said on a fighter the hero can hit is wrong information): Q7-5 asked
// with one stand-in skill, the first of the first fighter of the other side, so a fighter only that skill could not
// single out was "untargetable" (acceptance 09: the Knight-protected Priestess, on Harry's Shoot list, where the game
// let him aim at her). Now, on a target row (core.hx sets tba_untFor, tba_untSkill and tba_untRowOn around the row's
// states): an enabled row is never untargetable, the game itself lets the hero aim there; a dimmed one asks with the
// skill the hero chose (BattleState.selectedSkill). Everywhere else (review lines, the status screen, 1 to 6): only
// when no skill of any living fighter of the other side can single it out, counting the skills aimed at that side
// (Skill.targetsEnemy) that are not passives: a first try that counted every skill lost Ambush (seen in testing, Q7-5).
tba_untFor = null; tba_untSkill = null; tba_untRowOn = false;
tba_untargetable = function(c) {
  var r = false; var b = Reg.getBattleState();
  // (only once the battle is under way, and only a real skill, a class under timegame.skills., is handed to the game's
  // routine: a trait, gem or distortion in allSkills() is not; Q7-5, after two silent game exits as battles opened)
  if (c != null && b != null && b.battleTurns != null && b.battleTurns.length > 0 && c.isDead != true && c.isDummy != true && Reflect.field(c, "battleAI") != null && c.battleAI != null && c.battleEffects != null) {
    var sks = []; var onRow = tba_untFor != null && tba_untFor == c;
    if (onRow && tba_untRowOn != true && tba_untSkill != null && StringTools.startsWith(tba_cn(tba_untSkill), "timegame.skills.")) sks.push(tba_untSkill);
    if (onRow == false || (tba_untRowOn != true && sks.length == 0)) for (f in tba_fighters(b)) if (sks.length < 60 && f != c && f.isDummy != true && f.isDead != true && tba_teamOf(b, f) != tba_teamOf(b, c) && Reflect.field(f, "allSkills") != null) for (s in f.allSkills()) if (sks.length < 60 && s != null && StringTools.startsWith(tba_cn(s), "timegame.skills.") && Reflect.field(s, "targetsEnemy") == true && Reflect.field(s, "isPassive") != true) sks.push(s);
    // (Ambush and Hide answer through canBeTargetedEffect, so BattleAI.canBeTargeted(skill) is asked too; its second
    // argument is optional, read from the decompile: Q7-5's second try, the first, cannotBeTargeted alone, said false)
    if (sks.length > 0) { try { var hit = false; for (sk in sks) if (hit == false && c.battleAI.cannotBeTargeted(sk) != true && c.battleAI.canBeTargeted(sk) != false) hit = true; r = hit == false; } catch (ex:Dynamic) { r = false; } }
  }
  r;
};
tba_mechOn("state", function(point, ctx, line) { tba_untargetable(ctx.who) ? tba_mechGet("untargetable", "say", "untargetable") : ""; });

// conversions (S14): what turns the damage its holder takes into another type (the census's list)
for (cq in ["Runed Vestments", "Spirit Walk", "Spirit Shield", "Personal Shield", "Mana Shield", "Padded Helmet", "Lawman", "Undying Soul", "Rage"]) tba_mechAdd(cq, {converts: true});
// healing cut or nullified (S17)
tba_mechAdd("Bloodline", {cutsHealing: true});

// S53 (Q7-5): enemy skills that move the Instability meter (the enemy census's list); a change said with them
// (not Stasis or Haste: Stasis moves nothing beyond the turn's rise, acceptance 05, and was heard named for Carnage's
// change, "Instability 4%, Stasis", Q7-5)
for (iq in ["Carnage", "Madness", "Decay", "Prevent"]) tba_mechAdd(iq, {instability: true});

// S21 (Q7-6): what makes its holder lose its turns (the census's list: canTakeTurnEffect and canActEffect holders)
for (sq in ["Bargain", "Banish", "Possession", "Hypnotize", "Grab", "Endless Embers", "Reassemble", "Reform", "Reserve Battery", "Soulless", "Chaos Storm", "Salvation", "Safeguard", "Spirit Channeling", "Elk Spirit", "Iron Will", "Dominate Mind", "Freeze Ray", "Pounce", "Hibernate"]) tba_mechAdd(sq, {skipsTurn: true});

// S21 (Q7-6): an enemy made to act against its own side: its own record, in its own turn, names what makes it
// ("Brute A: Fight on Brute B, Charm")
for (mq in ["Charm", "Subpoena", "Suggestion"]) tba_mechAdd(mq, {recordAdd: mq});

// S39 (Q7-6): replacements by another of the same name
tba_mechAdd("Replacement", {replaces: true});
tba_mechAdd("Faceless", {replaces: true});

// effects that interrupt their carrier's next skill (S19): named as the Interrupted picture's cause
tba_mechAdd("Prank", {interrupts: true});

// effects that turn hits back (battle.hx tba_reflects; the plain reflect picture on the row is checked there too)
tba_mechAdd("Dome Shield", {reflects: true});
tba_mechAdd("Ward", {reflects: true});
tba_mechAdd("Mech Shield", {reflects: true});      // (Q7-6, S60: the enemy Mech Mk II's and Devastator's; written, not met)

// S29 (Q7-8): death marks, from the kit dump's level texts ("Target dies instantly if downed, instead of bleeding
// out"); Dark Bargain's ally "can no longer bleed out" at any level
for (dq in ["Sever Soul", "Soulflay", "Grave's Call", "Blessed Water"]) tba_mechAdd(dq, {deathMark: 3});
tba_mechAdd("Dark Bargain", {deathMark: true});

// Sin's seven faces: the banner shows the new face's name alone, said as the change it is (battle.hx tba_faceOwner)
for (fq in ["Pride", "Envy", "Gluttony", "Greed", "Lust", "Sloth", "Wrath"]) tba_mechAdd("banner:" + fq, {face: true});

// REDIRECTED HITS (S11's remainder, Q7-8; the shared form of drafts 7's look-alike handlers for Venerated, Pale
// Servants and Guard Imp; Sleight of Hand's moved hit carries Sleight of Hand itself, so S05 names it, heard). A hit
// the game moves onto another fighter is a new number flagged Damage.isRedirect that carries the attacker's skill
// (read in each passive's own routine), so S05 named the attack, not what moved it. A passive whose entry has
// `redirects` names the moved hit by its mechanism and its host, the fighter holding it: "Zombie takes 60, Pale
// Servants for Sovras". The host is found only by the passive's own tie to the hit fighter: the fighter's summoner
// holding such a passive (Pale Servants, Guard Imp), or, for an entry with `redirectHolds`, the fighter the hit's
// parent was aimed at, when the hit fighter holds that effect (Venerated: the Fortified ally).
tba_redirOf = function(c) {
  var r = null;
  if (c != null && Reflect.field(c, "allSkills") != null) for (s in c.allSkills()) if (r == null && s != null && tba_mf(tba_mechOfSkill(s), "redirects") == true) r = s;
  r;
};
tba_redirBase = function(d, t) {
  var ty = Std.string(d.type); var v = Std.string(Math.round(d.value)); var who = tba_name(t); var r = "";
  if (ty == "MP") r = who + " loses " + (StringTools.startsWith(v, "-") ? v.substr(1) : v) + " MP";
  else r = who + " takes " + v + (ty == "Physical" ? "" : " " + ty) + (d.didCrit == true ? ", crit" : "");      // ("crit": owner, 2026-12-06)
  r;
};
tba_mechOn("number", function(point, ctx, line) {
  var r = line; var d = ctx.number; var t = ctx.who; var b = Reg.getBattleState();
  if (r != "" && d != null && t != null && b != null && t.isDummy != true && d.didMiss != true) {
    var ty = Std.string(d.type); var red = Reflect.field(d, "isRedirect") == true; var dsk = Reflect.field(d, "skill");
    if (ty != "Healing" && ty != "MPHealing" && ty != "Miss" && ty != "Blocked") {
      var par = Reflect.field(d, "parent"); var host = null; var hs = null;
      // (Q7-8 live: a Protect share onto Leon whose parent hit was aimed at Sovras was said "Leon takes 5 Dark, Pale
      // Servants for Sovras". So a host counts only by the passive's own tie to the hit fighter: its summoner (Pale
      // Servants, Guard Imp), or the parent hit's target when the entry's redirectHolds effect is on the hit fighter
      // (Venerated: Fortify).)
      // (Q7-8 live: the Zombie's share of Pale Servants is NOT flagged isRedirect as the mod reads it, and has no
      // parent: Drain Punch aimed at Sovras gave "Sovras Physical 46" and "Zombie Physical 46" together. So on the
      // summoner route the share is also a hit on the summon carrying the very skill just aimed at its summoner.)
      var sm = Reflect.field(t, "summoner");
      var smHit = red || (tba_lastTarget == sm && tba_lastSkill != null && dsk != null && tba_cn(dsk) != "String" && Std.string(dsk.get_name()) == Std.string(tba_lastSkill.get_name()));
      if (sm != null && sm != t && Reflect.field(sm, "isDummy") != true && smHit) { var s1 = tba_redirOf(sm); if (s1 != null && tba_mf(tba_mechOfSkill(s1), "redirectHolds") == null) { host = sm; hs = s1; } }
      var pt = par == null ? null : Reflect.field(par, "target");
      if (hs == null && red && pt != null && pt != t && Reflect.field(pt, "isDummy") != true) {
        var s2 = tba_redirOf(pt); var need = s2 == null ? null : tba_mf(tba_mechOfSkill(s2), "redirectHolds");
        if (s2 != null && need != null && t.battleEffects != null && tba_fxList(t.battleEffects).indexOf(need) >= 0) { host = pt; hs = s2; }
      }
      if (hs != null) r = tba_redirBase(d, t) + ", " + tba_mechCause(tba_mechOfSkill(hs), Std.string(hs.get_name())) + " for " + tba_name(host);
    }
  }
  r;
});

// (owner, 2026-12-03) the two skills that write each missile's hit in its own timer, 0.15 s apart (RECORD_CENSUS.md, class 5): their strike waits for the last missile (battle.hx, VOLLEYS)
tba_mechAdd("Missile Barrage", {volley: true});
tba_mechAdd("Missile Pod", {volley: true});

// (owner, 2026-12-06) "out of turn" is not said after Counter: the skill's name says it ("Wensho: Counter on Wolf B.")
tba_mechAdd("Counter", {noOutOfTurn: true});
// C3 (owner, 2026-12-05 night): the floating picture an effect's gain brings, folded into the gain line. Only the pairs
// seen in the play logs of 2026-12-05 (battle_speech_review.md, C3); any other gain and picture are said as before.
tba_mechAdd("Spiderling Bite", {floatWord: "poisoned"});
tba_mechAdd("Snake Bite Coating", {floatWord: "poisoned"});
tba_mechAdd("Rend", {floatWord: "bleeding"});
tba_mechAdd("Honor", {floatWord: "attack up"});
tba_mechAdd("Zen Trance", {floatWord: "attack up"});
// (owner, 2026-12-06 evening, item 36: an exception to C5, "Sure. Seems fine.") the Combust proc's damage keeps
// "Combust" as its cause although "Zane: Combust, automatic." (or "out of turn") was just said: Combust also leaves a
// burn whose later ticks say "Combust", so a proc line without the word read as something else
// ("Brute A takes 634 Fire, crit, Combust; Brute B 250 Fire, Combust.")
tba_mechAdd("Combust", {alwaysCause: true});

"tba ok"
