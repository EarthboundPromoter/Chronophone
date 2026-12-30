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
//                (Polish item 2: a hit the game's nullify record names its shield for takes the name from the record;
//                this field is then the fallback only, where no record stands behind the hit.)
//   blockLeft    (polish item 2) what a shield has left, said on the last line of a strike for it: "pool", the
//                effect's data ("Blocks up to N damage.": "120 left"); "uses", Block's and Barricade's count of hits
//                still to nullify ("2 uses left", "1 use left"); "maxUses", the skill's uses against its most (Junk
//                Armor). Unset: nothing (one-shot, chance, reducers, Infinity Barrier).
//   dispels      (S27) true: a skill that removes or takes effects; an effect loss said within three seconds of its
//                announcement, in the same turn, names it: "Brute loses Howl, Shatter". A number: from that skill
//                level up (not minLevel, which would also drop the entry's other fields below that level).
//   dispelsOnly  (Q7-5) with dispels: the effect names it takes; other losses just after it are not named with it
//                (Break Ice takes Frostbite only).
//   turnDispel   (polish fix 1, 2026-12-10) with dispels: a passive that takes its holder's debuffs at its turn start,
//                with no skill record (or an effect that does, Antibiotics). A debuff its holder loses then names it:
//                "Brute loses Burn, Thick Skin." (battle.hx, A PASSIVE'S DISPEL AT ITS HOLDER'S TURN START).
//   turnHeal     (polish follow-up, 2026-12-10) true, with turnDispel: the passive heals its holder at that moment too
//                (Shed Skin, Life Support System, Regeneration, Fighting Spirit); the loss waits for that heal's line:
//                "Seth heals 27, Shed Skin." "Seth loses Venom Spray, Shed Skin."
//   endDispel    (polish, 2026-12-10) true, with dispels: what takes debuffs at a turn's end, with no skill record
//                (battle.hx, A DISPEL AT A TURN'S END). With turnHeal it heals each unit just before (Healing Aria), and
//                the heal read since the last skill record shows it; without, its holder's turn ends (MU-N8). The
//                loss names it: "Claire loses Venom Spray, Healing Aria."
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
//   moves        (polish, 2026-12-10) true: a link that moves damage between its two units (a share the game flags
//                isRedirect), so a moved number may name it for its partner (S11, tba_numberExtra). A link that moves
//                none (Taunt) is never named there: "Wensho takes 30 Dark, Taunt for Brute A." was heard for Dark Bond.
//   (polish item 36, owner 2026-12-10: the links' two shapes; links.hx, BONDS) An entry with `link` is a bond: its
//                records are said as one line per bond, its acting unit first, and its end as one line.
//   bondVerb     for a link whose name is a plain English verb: its "-ing" words ("Leon protecting Lydia.", "Illia
//                bargaining with Leon."; the end "Leon no longer protecting Lydia."). Without it the game's name is said
//                "X's Effect on Y" ("Brute A's Dark Bond on Zane.", "Brute A's Dark Bond on Zane ends."). No verb is
//                made from a name that is not one.
//   bondBy       the words of a bondVerb link in the other unit's effect list ("protected by Leon"; default bondVerb)
//   bondCause    words after the bond's line, its end and its list words (Squad Support: "Harry supporting Ishikawa and
//                Seth, Squad Support.")
//   bondData     true: a record that keeps its other unit in its data, not its targetCharacter (Sic 'em, a swallower's
//                record)
//   bondParty    true: a guard its acting unit puts on its side's list: "Javed's Bulwark on all allies."
//   riderOf      the link a rider comes with (Trash Talker: Taunt): folded into that link's line with "with" when the
//                rider's holder is the link's acting unit and it lands on exactly the link's units at the same moment
//                ("Paul taunting Blue Blob and Red Blob, with Trash Talker."); otherwise a separate bond line
//   riderLate    (polish fix 3, 2026-12-10) true, with riderOf: a rider that may come a look after its link (Racketeer's
//                picture): the bond of the link's cast waits for it, at the latest to the action's end (links.hx, A
//                RIDER THAT COMES LATE)
//   bondFrom    a relic of the acting unit that gives the link by chance in another of its skills: named as the bond's
//                cause then ("Leon taunting Invoker, Leon's Sword."); bondFromNot: the skills that give the link
//                themselves, never its doing
//   rider        (polish item 36, riders) true: a skill that rides another (Thrash's Venom Bite: "Primary target is
//                also hit with Venom Bite"): a miss or a resist of it names it ("Seth misses Scorpion D, Venom Bite.",
//                "Hvy Drone A: resisted, Venom Bite."), and a resisted one's floating word is not said after it
//   resistTurn   (polish item 36, riders) the lowest level from which this effect or trait adds Resist at a turn's
//                boundary: a Resist count rising outside an action names it when it is the unit's only such source
//                ("Leon: Resist now 2, Haven's Fortify.")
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
//   reacts       (2026-12-10, EVENT FIRST keyed to the cause, battle.hx) the events on its holder that a rise in this
//                effect's count reacts to, so the count line waits for that event's line: a list of "hit" (a hit the
//                holder takes), "miss" (a hit that misses the holder, a dodge), "hits" (a hit the holder makes: a
//                reaction landing on the attacker), "own" (a hit or miss on the holder by a skill of the effect's name:
//                its tick, a trap's attack), "heal" (a heal the holder gets). Unset: a change is said at once.
//   reactsFall   the same for a fall in the count and for the loss of every stack, where it differs from reacts
//                ([]: a fall is said at once, as one at the turn's end). A fall or loss that carries cause words
//                (a dispel, fallCause) is said at once.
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
//                (polish item 37: a picture-only mark, an icon of that name on the unit's row, counts too)
//   reviveCause  (polish item 37) true: a skill or trait whose revive writes a record with no skill (Combust); named
//                on a revive read in the same look as a downing on the other side ("Zane revived, Combust").
//   (The fields below are read in enemies.hx and bosses.hx, drafts 5 and 6, merged in Q7-7.)
//   swallows     (S52) true: an effect by which one fighter holds another out of play (Big Slam, Devour); the
//                swallowed one's gain says "swallowed by <fighter>", its loss "released", its state and its untagged
//                ticks name it.
//   after        what the line of an effect's gain or loss says after its name (src\jwords.cpp effect): "countdown", a gain's
//                turns left (the effect's `data`); "block", a gain's damage type, from its picture; "hp", a loss's HP and
//                maximum; "watched", neither line said, a watcher's own line being the words
//   removes      (S52) true: a skill that takes a fighter out of the battle (Atomize); the leave or death line of the
//                fighter it was just aimed at names it.
//   fallTrigger  (S58) false: this skill's record made by an enemy at 0 HP is not worded "as it falls" (Detonate).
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
// (perf/look-checks-native step 4; dev\PLAN_stage6.md section 20) WRITTEN AT LOAD ONLY: every call of tba_mechAdd and every
// write of tba_mechT is a statement of a reader file at its load, never inside a function, and no entry's field is changed
// in place (e.swallows = ..., Reflect.setField on an entry) anywhere but here. The look family takes data from the table at
// each switch, after every reader load (look_native.hx tba_lkSwNames: the swallowing names, which src\jsync.cpp sw_quiet
// relies on; (step 6) tba_lkReplTables: the class keys and the replacing entries with their minLevel, repl_quiet's), so a
// write at another time would leave it stale. dev\journal_test\look_test.py checks the rule (the calls and the table's
// writes by name; not a write through another name for the table or an entry, of which there is none)
tba_mechAdd = function(key, e) {
  var old = tba_mechT.get(key);
  if (old == null) { tba_mechT.set(key, e); if (Reflect.field(e, "trigger") != null) tba_mechTriggers++; }
  else { if (Reflect.field(old, "trigger") == null && Reflect.field(e, "trigger") != null) tba_mechTriggers++; for (f in Reflect.fields(e)) Reflect.setField(old, f, Reflect.field(e, f)); }
  0;
};
tba_mechOn = function(point, f) { var l = tba_mechAll.get(point); if (l == null) { l = []; tba_mechAll.set(point, l); } l.push(f); 0; };

// the entry for a key, or null; one field of an entry (null when there is no entry or no such field)
// (perf stage 6, tba_jr: tba_mech and tba_mf are copied in the dll, src\jreads.cpp Reads::sk_says and Reads::sk_left, over the table handed over, their text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_mech = function(key) { key == null ? null : tba_mechT.get(Std.string(key)); };
tba_mf = function(e, field) { e == null ? null : Reflect.field(e, field); };
// a field of a key's entry, or the given default
// (perf stage 6, tba_jr: tba_mechGet is copied in the dll, src\jreads.cpp Reads::sk_left, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_mechGet = function(key, field, dflt) { var v = tba_mf(tba_mech(key), field); v == null ? dflt : v; };
// the entry for a skill object: by its class first ("class:FireTeam"), then by its display name; none below its minLevel
// (perf stage 6, tba_jr: tba_mechOfSkill is copied in the dll, src\jreads.cpp Reads::sk_says, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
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
// (perf stage 6, tba_jr: tba_mechSay is copied in the dll, src\jreads.cpp Reads::sk_says, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
tba_mechSay = function(e, name) { var w = tba_mf(e, "say"); w == null ? name : Std.string(w); };
// the words for a name as a cause: cause, else say, else the name
// (perf stage 6, tba_jr: tba_mechCause is copied in the dll, src\jreads.cpp Reads::sk_says, its text pinned in src\jreads_pins.h; a change here changes both in one commit, else the copy is off; the dev build and the ride build, not a release)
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

// S31 (Q7-6): the turns the aspect effect named n on fighter c runs (its record's durationTurns), or 0 when it is no
// aspect or carries no turns
tba_Aspect = Type.resolveClass("timegame.skills.templates.Aspect");
tba_isAspect = function(sk) { sk != null && tba_Aspect != null && tba_cn(sk) != "String" && Std.is(sk, tba_Aspect); };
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
// (His ruling e7520f5, the review of steps 4, 2 and 3, finding 4) a poll while a pick waits, and only then: test 1 (no work
// with none waiting), and test 3 (the picked value is read as drawn, up to 2 s, and asks its own looks, resync 6)
tba_pickCheck = function(out, b) {
  var keep = []; var now = FlxG.game.ticks;
  for (p in tba_pickPend) {
    var w = tba_pickValue(p[1], p[0], p[2]); var late = now - p[5] >= 2000;
    if (w != "" && (w != p[4] || late)) { var pw = tba_mf(p[1], "pickWords"); tba_cline(out, p[3] + ", " + (pw == null ? "" : Std.string(pw) + " ") + w); }
    else if (!late) keep.push(p);
  }
  tba_pickPend = keep;
  if (keep.length > 0) out.push(["C", "resync", "6", ""]);
  0;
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
// (polish item 36) Every link is now a bond (links.hx); `link` stays the word of the gain line said where a record gives
// no bond. The verbs are the names that are plain English verbs (owner, 2026-12-10: "X's Effect on Y" for every other
// name; Charm's verb is Claude's reading of the rulings, the owner may strike it).
tba_mechAdd("Dark Bond", {link: "with", moves: true});
tba_mechAdd("Protect", {link: "from", moves: true, bondVerb: "protecting", bondBy: "protected by"});
// (Leon's Sword: "Hits with SkillType.Attack skills have a 33% chance to taunt non-boss enemies"; the skills that give a
// Taunt themselves, the survey's list, are never its doing)
tba_mechAdd("Taunt", {link: "to", bondVerb: "taunting", bondBy: "taunted by", bondFrom: "Leon's Sword", bondFromNot: ["Taunt", "Goading Strike", "Feud", "Pander", "Boast", "Entice", "Barricade", "Bloom", "Berserker"]});
// (TrashTalk.onNewEnemyBattleEffectPassive, read: it puts an effect on any enemy gaining a Taunt, whoever's)
tba_mechAdd("Trash Talker", {link: "to", riderOf: "Taunt"});
tba_mechAdd("Support", {link: "from", moves: true, bondVerb: "supporting", bondBy: "supported by"});
// (Squad Support: the Medic's tie to each ally in formation, recomputed after every action; "Harry supporting Ishikawa
// and Seth, Squad Support.")
tba_mechAdd("Squad Support", {link: "from", bondVerb: "supporting", bondBy: "supported by", bondCause: "Squad Support"});
// the other plain verbs among the links' names (the survey's inventory)
for (lv in [["Track", "tracking", "tracked by"], ["Charm", "charming", "charmed by"], ["Bargain", "bargaining with", "bargaining with"], ["Analyze", "analyzing", "analyzed by"], ["Grab", "grabbing", "grabbed by"], ["Serve", "serving", "served by"], ["Assist", "assisting", "assisted by"], ["Extort", "extorting", "extorted by"], ["Entangle", "entangling", "entangled by"], ["Entomb", "entombing", "entombed by"], ["Pounce", "pouncing on", "pounced on by"], ["Devour", "devouring", "devoured by"]]) tba_mechAdd(lv[0], {link: "from", bondVerb: lv[1], bondBy: lv[2]});
// (polish fix 5, 2026-12-10, read in the game's code) the partner a record keeps in its data: Sic 'em's record on the
// pet keeps the enemy itself; Grab's on the grabber (Grab._handleTarget lines 66 and 77), Soul Eater's on the Dark Knight
// (Souleater.trigger lines 39 to 44) and Invade Mind's on the caster (lines 42 and 48) keep the partner's record, whose
// unit is the partner (links.hx tba_bondDataOf). The swallowers' records keep a damage count, a number (Big Slam's
// onBeingHitEffect lines 155 to 157): no partner in data, found from the swallowed unit's record (it had been read as one)
for (ldq in ["Grab", "Sic 'em", "Soul Eater", "Invade Mind"]) tba_mechAdd(ldq, {link: "from", bondData: true});
for (ldq2 in ["Devour", "Big Slam", "Toxic Slam", "Blazing Slam", "Drag Under"]) tba_mechAdd(ldq2, {link: "from"});
// the links whose names make no plain verb: "X's Effect on Y". Blessing, Mark, Debt and the "Limit one" casts are tied
// to their caster (owner, 2026-12-10: "Yes" to these as links): "Lydia's Blessing on Wensho ends."
for (lsq in ["Parasitic Bond", "Blessing", "Mark", "Debt", "Possession", "Draw Soul", "Assign Target", "Marked Target", "Motion Tracker", "Acquire Target", "Lover's Trance", "Restraining Order", "Absorb Soul", "Bloodlet", "Directive", "Nuisance", "Celebrity", "Bodyguard", "Wall of Ice", "Sleight of Hand", "Subpoena", "Gaze", "Suggestion", "Big Slam", "Toxic Slam", "Blazing Slam", "Drag Under", "Sic 'em", "Invade Mind"]) tba_mechAdd(lsq, {link: "from"});
// (owner, 2026-12-10: Parasitic Bond the same as Dark Bond) its share keeps "for" in S11's second pass (`moves`)
tba_mechAdd("Parasitic Bond", {moves: true});
// the party guards: on the acting unit's side list ("Javed's Bulwark on all allies."); their damage lines are
// left as they are (owner, 2026-12-10: "Let's leave it alone for now"). Inspire is a plain verb.
// (polish fix 5, read: Bulwark lines 34 and 37, BrambleBulwark 30 and 33, Forcefield 58 and 61, Inspire 50 and 53: a
// record on the side's list, and the user's with that record in its data.) Imperial Guard and Guardian Shield run
// Bulwark, so the side's record is named "Bulwark", and no record carries their names on the list (Guardian Shield's
// record sits on the Guardian, a number in its data): they are no links, as before the links wave
for (lpq in ["Bulwark", "Vine Guard", "Forcefield"]) tba_mechAdd(lpq, {link: "from", bondParty: true});
tba_mechAdd("Inspire", {link: "from", bondParty: true, bondVerb: "inspiring", bondBy: "inspired by"});

// S09: shields, absorbs and negations (the census's list)
for (shq in ["Holy Shield", "Blood Shield", "Block", "Balloon", "Red Balloon", "Surge Protector", "Bone Shield", "Biotic Battery", "Demon Shield", "Insurance", "Barkskin", "Flame Shield", "Bunker", "Flash Freeze", "Junk Armor", "Guard Strike", "Parmula", "Spellscreen", "Spirit Shield", "Sulfuric Residue", "Demon Handbook", "Frost Shield", "Kinetic Barrier", "Power Armor", "Football Pads", "Blind", "Smoke Grenade", "Stoneskin", "Invisible Wall", "Morph Core", "Smoke Bomb", "Divine Shield", "Great Shell", "Service Kevlar", "Heavy Armor", "No-Sell", "Temper", "Shield of Faith", "Personal Shield", "Defend"]) tba_mechAdd(shq, {shields: true});
// (polish item 2) what each shield has left, said on its last line of a strike (POLISH_REVIEW 2026-12-10, "What is left,
// per kind"): pools in the effect's data, use counts; the rest say nothing after their name
for (plq in ["Carapace", "No-Sell", "Bone Shield", "Flame Shield", "Frost Shield", "Holy Shield", "Blood Shield", "Great Shell", "Spellscreen", "Invisible Wall", "Heavy Armor", "Kinetic Barrier", "Insurance", "Channel", "Frozen Armor", "Biotic Battery", "Flame Wreath", "Frost Barrier", "Guardian Shield", "Mech Shield", "Dome Shield", "Cencom Forcefield", "Rock Shell", "Bunker"]) tba_mechAdd(plq, {blockLeft: "pool"});
tba_mechAdd("Block", {blockLeft: "uses"}); tba_mechAdd("Barricade", {blockLeft: "uses"}); tba_mechAdd("Junk Armor", {blockLeft: "maxUses"});

// S27: skills that remove or take effects (the census's list; level-gated ones apply from that level)
for (dq in ["Shatter", "Cleanse", "Shake Off", "Yoink", "Reprogram", "Firestorm", "Antibiotics", "Faith Healing", "Give Treat", "Magic Wand", "MU-N8", "Bloodlet", "Shed Skin", "Thick Skin", "Cauterize", "Meditate"]) tba_mechAdd(dq, {dispels: true});
for (dq2 in [["Hack", 2], ["Banish", 2], ["Curse", 2], ["Plunder", 2], ["Laugh", 2], ["Extort", 2], ["Healing Aria", 2], ["Healing Rain", 2], ["Self-Repair", 2], ["Penance", 2], ["Treat", 2], ["Mourn", 2], ["Loaf Off", 2], ["Edict", 3], ["Medkit", 3], ["Offering", 3], ["Chakra", 3], ["Regenerate", 3]]) tba_mechAdd(dq2[0], {dispels: dq2[1]});
// (polish fix 1) the passives that dispel at their holder's turn start, read from the game: Shed Skin, "Dispel one Debuff
// at the start of turn and heal for 20% of missing HP for each removed." (ShedSkin.new; 2 and 3 debuffs at levels 2 and
// 3, ShedSkin.onTurnStart L33 to L50); Life Support System, "Regenerate 10% of missing HP at the start of every turn.",
// level 2 "Removes one debuff" (its JSON; LifeSupportSystem.onTurnStartEffect L81 to L82, from level 2)
tba_mechAdd("Shed Skin", {turnDispel: true, turnHeal: true});
tba_mechAdd("Life Support System", {dispels: 2, turnDispel: true, turnHeal: true});
// (polish follow-up, 2026-12-10) the other turn-start dispellers, read in the game's code (every class whose turn
// start calls BattleEffects.removeDebuff, L847):
// - Regeneration, "Regenerate 20% of missing HP every turn. Prevented by damage over time.", level 2 "Chance to dispel
//   one Debuff" (Regeneration.onTurnStart, Regeneration.hx line 45 on: below full HP the heal, then from level 2 a
//   chance at one debuff; at full HP neither);
// - Fighting Spirit, level 2 "Regenerate 10-20% of Max HP when critical", level 3 "Dispel one Debuff when critical"
//   (FightingSpirit.onTurnStart, line 41 on: when critical, from level 2 the heal, then from level 3 one debuff);
// - Thick Skin, "35% chance to dispel one Debuff at the start of turn." (ThickSkin.onTurnStart, line 28 on: the chance,
//   removeDebuff, a sparkle picture; no heal, no level);
// - Cerean DNA (class AlienDNA), level 3 "Dispel up to 3 Debuff at the start of turn" (AlienDNA.onTurnStart, line 53
//   on: from level 3, up to three; no heal);
// - Antibiotics, "Dispels all Debuff on target every turn." (Antibiotics.onTurnStartEffect, line 49 on: the effect a
//   cast leaves, at each of its holder's turn starts, every debuff; no heal).
// Not at a turn start: MU-N8 and Healing Aria take a debuff at their holder's turn end (MUN8.onTurnEndEffect,
// HealingAria.onTurnEndEffect; marked below, `endDispel`); Dark Mandate and Tactical Advantage when a free turn is awarded; No-Sell when it
// counters; Pharmaceuticals with a healing item; Self-Repair with its cast (its record names it, dispels 2 above).
tba_mechAdd("Regeneration", {dispels: 2, turnDispel: true, turnHeal: true});
tba_mechAdd("Fighting Spirit", {dispels: 3, turnDispel: true, turnHeal: true});
tba_mechAdd("Thick Skin", {turnDispel: true});
tba_mechAdd("Cerean DNA", {dispels: 3, turnDispel: true});
tba_mechAdd("Antibiotics", {turnDispel: true});
// (polish, 2026-12-10) the two at a turn's end, read in the game's code:
// - Healing Aria, a Song: "Heals allies for 0.35x [singer]'s Technique at the end of [singer]'s turn.", level 2
//   "Dispels one Debuff when healing", level 3 "Heals weakest ally twice" (HealingAria.onTurnEndEffect, HealingAria.hx
//   line 74 on: for each ally, line 85 the heal, then from level 2 line 94 removeDebuff on that ally; from level 3 a
//   second heal after the loop, line 106). Heal, then dispel.
// - MU-N8, an aura: "Allies lose one Debuff effect every turn." (MUN8.onTurnEndEffect, MUN8.hx line 49 on: line 50
//   removeDebuff on the holder at any level, line 52 a "heal" sound if one went, no heal; from level 3 line 56 a Resist).
// Both run in the holder's turn end (Character.handleTurnEnd, through BattleEffects.handleTurnEndEffects L722: each
// effect's onTurnEndEffect, L732, then its count lowered, L733), while the unit is still selected: the game deselects
// it later, after a timer (BattleAI.handleTurnEnd L656, then L681 handleCharacterDeselect).
tba_mechAdd("Healing Aria", {endDispel: true, turnHeal: true});
tba_mechAdd("MU-N8", {endDispel: true});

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
// (polish item 37, 2026-12-10) the five the survey found missing, each with the game's "death" description ("Instantly
// die instead of bleeding out when downed."): Icy Grasp, Queen's Bite and Banish leave an effect of their name at any
// level; Burn Bright (a distortion) and Weigh Heart (at level 3: "Downed enemies are instantly killed") mark their units
// with pictures only, which the death record looks for too (battle.hx, the icon rows)
for (dq3 in ["Icy Grasp", "Queen's Bite", "Banish", "Burn Bright"]) tba_mechAdd(dq3, {deathMark: true});
tba_mechAdd("Weigh Heart", {deathMark: 3});

// Sin's seven faces: the banner shows the new face's name alone, said as the change it is (battle.hx tba_faceOwner)
for (fq in ["Pride", "Envy", "Gluttony", "Greed", "Lust", "Sloth", "Wrath"]) tba_mechAdd("banner:" + fq, {face: true});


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
// (2026-12-10, polish item 7, owner: "Yes") the same fold for the pairs the 12-08 and 12-09 logs show, each a gain line
// followed by its picture over the same unit: "Blue Blob gains Venom Bite." then "Blue Blob: Poisoned." becomes "Blue
// Blob gains Venom Bite, poisoned." (12-09 111142 251 to 253); the picture is then left out by the root rule above
tba_mechAdd("Venom Bite", {floatWord: "poisoned"});
tba_mechAdd("Envenom", {floatWord: "poisoned"});
tba_mechAdd("Seth's Toxin", {floatWord: "poisoned"});
tba_mechAdd("Zombie Bite", {floatWord: "poisoned"});
tba_mechAdd("Gamma Wave", {floatWord: "poisoned"});
tba_mechAdd("Flame Jet", {floatWord: "burning"});
tba_mechAdd("Chainsaw", {floatWord: "bleeding"});
// (owner, 2026-12-06 evening, item 36: an exception to C5, "Sure. Seems fine.") the Combust proc's damage keeps
// "Combust" as its cause although "Zane: Combust, automatic." (or "out of turn") was just said: Combust also leaves a
// burn whose later ticks say "Combust", so a proc line without the word read as something else
// ("Brute A takes 634 Fire, crit, Combust; Brute B 250 Fire, Combust.")
tba_mechAdd("Combust", {alwaysCause: true});
// (polish item 37) Combust's revive (Combust.onEnemyDownedPassive) writes a revive record with no skill: named after the
// revive when a unit of the other side was downed in the same look (battle.hx, the revive record)
tba_mechAdd("Combust", {reviveCause: true});

// (2026-12-10, owner: "Yes. Definitely.") EVENT FIRST keyed to the cause (battle.hx): only these changes wait, each
// for the kind of event that causes it on the unit (reacts, reactsFall above); every other count, stack and loss
// line is said at once. From the game's code:
//   Honor          Honor.onBeingHitPassive L27 adds (a hit taken); onTurnEndEffect L63 ends stacks at the turn's end
//   Acrobatics     Acrobatics.onBeingHitPassive L27 adds on a direct hit; onSkillDodge L34 clears every stack (a dodge)
//   Ancient Rage   AncientRage.onBeingHitPassive L24 (a direct hit taken)
//   Ancient Power  AncientPower.onBeingHitPassive L32; its rise from its holder's spell (onSkillFinishPassive L25) has
//                  no event to wait for and is said at once
//   Resolve        Resolve.onBeingHitPassive L38 (and onSacrificeHPPassive L45, damage its holder does to itself)
//   Seth's Toxin   SethsToxin.onBeingHitPassive L35 puts it on the wearer's attacker (a hit that unit made);
//                  onTurnEndEffect L56 its tick
//   Envenom        Envenom.onHitPassive L39 puts it on the unit the holder attacks; onTurnEndEffect L49 its tick. The
//                  12-09 logs show it rising where the attack missed (132513 5573 to 5574, a Caltrops miss), so a miss
//                  is its event too
//   Venom Bite     landed by its skill's hit; VenomBite.onBeingHitEffect L100 procs on a direct hit; onTurnEndEffect
//                  L125 its tick
//   Venom Spray    landed by its skill's hit (the Venom Queen's counter, VenomSpray.handleCounterPassive L46);
//                  onTurnEndEffect L91 its tick
//   Melt Armor     landed by its skill's hit (MeltArmor.onBeingHitEffect L73 is the fire proc it then gives)
//   Queen's Bite   landed by its skill's hit; QueensBite.onTurnEndEffect L47 its tick
//   Venom Library  landed by its holder's hit
//   Caltrops       Caltrops.trigger L94 to L101 takes a stack and attacks the unit that set it off (a hit or a miss
//                  of Caltrops); the side's count waits for that unit's line (floating.hx)
//   Morph Core     (night batch, 2026-12-10) MorphCore.onBeingHitEffect L26 to L39 cancels a hit taken and ends one of
//                  its records: the fall waits for the block line ("[unit]: blocked, Dark Bond, Morph Core." then
//                  "[unit]: Morph Core now 1.", said the other way round before); its gains (onBattleStart L42,
//                  onRevivedPassive L47) have no event to wait for and are said at once
// Not marked: Heroism's losses (fallCause, "an ally downed"), Mother's Rage and Counter (counter-attacks, said as their
// skill lines), Undeterred (its heal answers a debuff gained, said in the same look, no hit or heal before it).
tba_mechAdd("Honor", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Acrobatics", {reacts: ["hit"], reactsFall: ["miss"]});
tba_mechAdd("Ancient Rage", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Ancient Power", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Resolve", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Seth's Toxin", {reacts: ["hits"], reactsFall: ["own"]});
tba_mechAdd("Envenom", {reacts: ["hit", "miss"], reactsFall: ["own"]});
tba_mechAdd("Venom Bite", {reacts: ["hit"], reactsFall: ["own"]});
// (polish item 36, riders, owner 2026-12-10) Thrash's rider: "Primary target is also hit with Venom Bite" (game text). Its
// miss and its resist name it ("Seth misses Scorpion D, Venom Bite.", "Hvy Drone A: resisted, Venom Bite."); its gain
// stays a separate line, as Thrash's other units' lines are not its (the owner's exception to the riders' fold)
tba_mechAdd("Venom Bite", {rider: true});
// (polish item 36, riders) what adds Resist at a turn's boundary, from the level given (the survey of 2026-12-10): a
// Resist count rising outside an action names it when it is the unit's only such source (enemies.hx S26). Fortify's is
// in bespoke/inquisitor.hx.
for (rtq in [["Ballad", 2], ["Power Ballad", 2], ["Blessing", 3], ["Mantra", 3], ["MU-N8", 3], ["Healing Vapors", 2], ["Wasteborn", 2], ["Steadfast", 1], ["Firewall", 1], ["Root Clipping", 1]]) tba_mechAdd(rtq[0], {resistTurn: rtq[1]});
tba_mechAdd("Venom Spray", {reacts: ["hit"], reactsFall: ["own"]});
tba_mechAdd("Melt Armor", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Queen's Bite", {reacts: ["hit"], reactsFall: ["own"]});
tba_mechAdd("Venom Library", {reacts: ["hit"], reactsFall: []});
tba_mechAdd("Morph Core", {reactsFall: ["hit"]});
tba_mechAdd("Caltrops", {reacts: ["own"], reactsFall: ["own"]});
// (rebuild battle-a, 2026-12-11) shields whose fall or loss had come before the block that caused it, as Morph Core's had:
// Demon Shield (Demon.onTargetedEffect L65 writes the block record, L86 removes a stack, in one frame: "[unit]: Demon Shield
// now 1." then "[unit]: blocked, Demon Shield."), and the picture-only Red Balloon and Junk Armor (floating.hx: "[unit] loses
// Red Balloon." before "[unit]: blocked, Red Balloon."). Each now waits for the block line.
for (rfq in ["Demon Shield", "Red Balloon", "Junk Armor"]) tba_mechAdd(rfq, {reactsFall: ["hit"]});
// (rebuild battle-a, 2026-12-11) Poison Sting's count falls with its tick (PoisonSting.onTurnEndEffect L128), as Venom Spray's
// does; a blocked tick's count had come before its block line ("[unit]: Poison Sting now 3." then "[unit]: blocked, Poison
// Sting, Frost Shield, 465 left."). It now waits for the tick's line, a block line among them (battle.hx tba_evPend).
tba_mechAdd("Poison Sting", {reactsFall: ["own"]});

"tba ok"
