// jreads.h - the shared game reads in the dll (perf stage 6, dev\PLAN_stage6.md section 14): the one host every native
// family reads the game, the records and the readers' lists through (Host), and the reads family (Reads): the ids' tables
// and their numbering, their card writes through one applier, dry mode for the dev check, a native caller's look-only
// asks, and the hand-over at a flip of the switch.
//
// Part A1 (2026-12-21; the coordinator's scope after part 0's architecture review, items 4 to 6): the Damages' ids (d,
// journal.hx tba_jrDid: the battle's last 256) and the function names' (n, tba_jrFid and tba_jrFidOf: the battle's list).
// Part A2 (2026-12-22, section 14.4): the units' and the skills' ids whole (u, k: tba_jrUid, tba_jrSid, their cards and their
// lookups tba_jrUidOf, tba_jrUnits, tba_jrUnitN, tba_jrObj, tba_jrObjK), with the copies of the shipping functions their
// cards are made by (battle.hx tba_name, review.hx tba_teamOf, core.hx tba_cn, sync.hx tba_fullSwap and tba_fullWordCh, the
// mechanics lookups over the readers' table, handed over), and the two picture names (floating.hx tba_picOfSprite with
// tba_picStem, tba_icCallName). The readers' functions these copy are pinned (jreads_pins.h): journal.hx's way back for the
// ids (the applier tba_jrApply0, tba_jrFidAns0, tba_jrFidsAns0, tba_jrFidOf0, tba_jrDidAns0, tba_jrUidAns0, tba_jrUidTo,
// tba_jrSidAns0 and the lookups' own), tba_jnFn and tba_jnNm, and every shipping function above.
// Part B (2026-12-22, section 14.4): the eleven, battle.hx's text functions the composer borrows (tba_popName and the rest),
// copied as pure text for the native callers to come, each pinned; their data handed over in the readers' tables, and
// grouped_names read through the inputs' setting. Nothing calls them in the game before their first native caller.
// Part C (2026-12-22, section 14.4): the hand-off's look (journal.hx tba_jnLook, with tba_jnUnitOf and tba_jnStackLook, and
// battle.hx tba_fxWho), copied whole for the hand-off's kept records: each record's fields written through the host, as the
// readers' look writes them, or the record left to the readers' own look.
//
// Nothing here names a reader's vocabulary: the id letters, the card keys and the mechanics table's "class:" prefix come in
// the readers' tables (journal.hx tba_jrdTables), with the mechanics table itself, and a game object's fields by Field. The
// shipping copies' own words (tba_name's "someone", "enemy " and the rest, tba_cn's "String") are their pinned texts'. Nothing here reads the game but through the host, and the same source
// builds into lime.dll (dev, ride: pump.cpp is the game's host, THE SHARED GAME READS) and the test library (build.cmd test:
// the host there is dev\journal_test\jstore.py's, through the jr_* functions at the end of jreads.cpp). A release compiles
// none of it.
#pragma once
#include <stdint.h>
#include <stdlib.h>
#include <string>
#include <vector>
#include <unordered_map>
#include "jstore.h"
#include "jinputs.h"

namespace jr {

typedef void *Obj;      // a host's value: in the game an hxcpp value; in the test library a handle jstore.py gives; 0 null

// a value's kind, as the interpreter's types are
enum Kind { V_NULL = 0, V_INT, V_NUM, V_BOOL, V_TEXT, V_LIST, V_OBJ };
// the fields a native family reads, a fixed set (section 14.2): the records' own (who: attachment's unit rule; stamp: a
// Damage's id), then the game members part A2 and later add. A family that needs another adds it here and to both hosts.
// (perf stage 6, step 5a) a unit's isDead and isDowned (the game's Character: plain Bool fields,
// DATA_ACCESS.md, +0xc1 and +0xc0), which life polls as its standing (standing, below; jskip.h)
// (perf/sync-native, 2026-12-22: the look family, jsync.h) the game members the look's name walks read, each as its readers
// read it: a battle's team1 and team2 and a unit's isDummy (NATIVE_READS_2026-12-14.md: plain
// fields), an effects list's effects and iconEffects (plain Arrays), and an effect or picture entry's skill, iconOnly,
// durationTurns and hiddenCharacters (anonymous entries: any name reads as the dot does). field_name gives each its name
// (part A2, 2026-12-22) the game members the shipping copies read (NATIVE_READS_2026-12-14.md: each a plain field, read as
// Reflect.field or the dot reads it): a unit's name, isSummoned and summoner (battle.hx tba_name); a skill's character and
// level (journal.hx tba_jrSidAns0, mechanics.hx tba_mechOfSkill); a sprite's animation, frame and graphic, the animation
// controller's _sprite (what its getter get_frameName reads first), a frame's name and a graphic's key (floating.hx
// tba_picOfSprite)
// (part C, 2026-12-22) the hand-off's look: a record's own fields, read (kind, a, b, i0, i1) and written (unit, name, icon,
// landed, dm, who, pic, count, inList), and the game members it reads (NATIVE_READS_2026-12-14.md, each plain: a Damage's
// target, an effect list's party, an action record's type and damage, a floating word's text, a stored String with no
// getter, so the readers' Reflect.getProperty reads what a field read does)
// (perf/look-checks-native, 2026-12-23: the look family's pictures check, jsync.h pics_quiet) the game members floating.hx
// tba_iconCheck reads (decomp\out_s9\s9_field_offsets.txt, each plain): a Party's battleEffects
// (+0x70, read with Reflect.field; a unit's is the getter, M_GET_BATTLEFX), an effects list's icons (+0x18), a sprite group's
// exists and visible (FlxBasic, +0xf and +0xd), a battle's selectedCharacter (+0x278) and postBattle (+0x2b9); (step 3) a
// battle's mapTeam (+0xe8, read with Reflect.field: battle.hx tba_placeCheck); (step 5) a unit's battleAI (+0x180, read with
// Reflect.field: battle.hx tba_chanCheck); (step 6) a skill's uses (Skill +0x140, a plain Int, read with Reflect.field:
// battle.hx tba_replUsesOf; NATIVE_READS_2026-12-14.md); (step 8) a figure's bleedCounter (CharacterActor +0x308, an object
// read with Reflect.field: review.hx tba_bleedText; NATIVE_READS_2026-12-14.md, DATA_ACCESS.md); (step 9) a figure's sleepIcon
// (CharacterActor +0x318, an object) and an animation controller's frameIndex (FlxAnimationController +0x8, a plain Int), each
// read with the dot: describe.hx tba_sleepLevel; NATIVE_READS_2026-12-14.md; (step 10) a unit's partyPosition (Character
// +0x1a8, a plain Int, read with the dot: review.hx tba_slotCheck; decomp\out_s9\s9_field_offsets.txt); (step 11) a battle's
// instabilityCounter (+0x230) and the counter's valueLabel (+0xc8), each a plain object read with the dot (battle.hx
// tba_instabCheck), and a Label's _typeWriterLength and typewriterText (+0x108 and +0xc8, read with the dot: core.hx tba_lt;
// a Label's text and a FlxText's text are "text", above); NATIVE_READS_2026-12-14.md; (step 12) a figure's stunStars
// (CharacterActor +0x328, a StunStars) and its star1, star2 and star3 (+0x218, +0x220, +0x228), each a plain object read
// with Reflect.field: review.hx tba_stunStars
// (perf/strikes-capture, 2026-12-23: the strikes' capture, jstrikes.h) a Damage's skipGrouping and wasBlocked, each a plain Bool
// (NATIVE_READS_2026-12-14.md: +0xd9 and +0x5a), read as the readers' Reflect.field reads them
enum Field { F_WHO = 0, F_STAMP, F_DEAD, F_DOWNED,
             F_TEAM1, F_TEAM2, F_ISDUMMY, F_EFFECTS, F_ICONEFFECTS, F_SKILL, F_ICONONLY, F_DURATION, F_HIDDEN,
             F_NAME, F_ISSUMMONED, F_SUMMONER, F_CHARACTER, F_LEVEL, F_ANIMATION, F_ASPRITE, F_FRAME, F_GRAPHIC, F_KEY,
             F_KIND, F_A, F_B, F_I0, F_I1, F_UNIT, F_ICON, F_LANDED, F_DM, F_PIC, F_COUNT, F_INLIST, F_TARGET, F_PARTY, F_TYPE, F_DAMAGE, F_TEXT,
             F_BATTLEFX, F_ICONS, F_EXISTS, F_VISIBLE, F_SELECTED, F_POSTBATTLE, F_MAPTEAM, F_BATTLEAI,
             F_SKIPGROUPING, F_WASBLOCKED,
             F_USES, F_BLEEDCOUNTER, F_SLEEPICON, F_FRAMEINDEX, F_PARTYPOS, F_INSTABCTR, F_VALUELABEL, F_TWLEN, F_TWTEXT,
             F_STUNSTARS, F_STAR1, F_STAR2, F_STAR3, F_FRAMES, F_TURNORDERLIST, F_MEMBERS, F_Y, F_BATTLETURNS, F_STUNCOUNTER,
             F_TARGETCHAR, F_FLAG, F_REDIRECT, F_ORIGTYPE, F_REDUCTION, F_SOURCE, F_DIDMISS, F_DIDCRIT, F_VALUE, F_PARENT, F_HP, F_BLEEDSOUT, F_HEADID, F_SKILLTEXT, F_MULTIPLIER, F_ICONSPRITES, F_FRAMENAME, F_DATA,
             F_N };
const char *field_name(int f);
// (perf/sync-native) the game methods a family calls, by name, with no argument: a Skill's get_name (what the readers'
// skill.get_name() answers) and a unit's get_battleEffects (what the dot read c.battleEffects runs, the getter: it makes
// the list when there is none; the raw field is what Reflect.field gives). method_name gives each its name. (perf/look-
// checks-native step 5) A BattleAI's isChanneling (battle.hx tba_chanCheck's ai.isChanneling(): the game's own answer, its
// unit's effects holding one flagged "channeling", BattleAI.hx:134 and BattleEffects.hasFlag, decomp\out\timegame.BattleAI.c).
// (step 6) A unit's allSkills (battle.hx tba_replUsesOf's c.allSkills(): Character.allSkills, Character.hx:1690, an Array;
// its body is not decompiled, so the list may be one made at the call; DATA_ACCESS.md).
// (step 7) A unit's isCritical (review.hx tba_critShown: Character.isCritical, Character.hx:2275, its hp below its maxHP()
// times a constant, decomp\out\timegame.Character.c) and an animation controller's getByName, called with one argument
// (Host::call1: FlxAnimationController.getByName, FlxAnimationController.hx:630)
enum Method { M_GET_NAME = 0, M_GET_BATTLEFX, M_IS_CHANNELING, M_ALL_SKILLS, M_IS_CRITICAL, M_GET_BY_NAME, M_MAX_HP, M_CAN_CONTROL, M_N };
const char *method_name(int m);
// (part C) the game statics a family reads, each through its class (Reg's): Reg.party (battle.hx tba_fxWho)
enum Static { S_PARTY = 0, S_N };
const char *static_name(int s);
// (the review of part C, note 2: the mod never writes the game's data) the fields a family may write, the hand-off's look's
// own on a record (unit, name, icon, landed, dm, who, pic, count, inList); Host::set refuses any other, in both hosts
inline bool look_field(int f) { return f == F_UNIT || f == F_NAME || f == F_ICON || f == F_LANDED || f == F_DM || f == F_WHO || f == F_PIC || f == F_COUNT || f == F_INLIST; }

// THE HOST (section 14.2, "One host for game reads"): how a native family reads the game, the records and the readers'
// lists, and keeps the game objects its tables hold. Those are kept only in lists the host made and roots, and identity is
// a compare against those lists' current entries, so a collector that moved objects would keep them current. The host has
// no switch and belongs to no family: reading the game through it needs nothing in a family's row.
struct Host {
    virtual ~Host() {}
    virtual Obj rec(int32_t at) = 0;                         // the call's records list's item at a place (0: none)
    virtual Obj get(Obj o, int field) = 0;                   // an object's field (0: none, or o not an object)
    virtual int kind(Obj v) = 0;
    virtual bool text_of(Obj v, std::string &out) = 0;       // a text's UTF-8; false: not a text
    // (perf stage 6, step 5a; the architecture review of 2026-12-22, note 2) THE ONE BOOL READ: true only for a Bool true (the
    // interpreter's == true), anything else (false, null, a number, a text) false; read as the value is, with no call into
    // the game (the game's host: hx_num_of on a Bool, as same reads one; the offline host: the value's own Bool). Every
    // Bool a native family reads goes through it (jr::standing; part A2's isDummy and isSummoned)
    virtual bool is_true(Obj v) = 0;
    virtual void string_of(Obj v, std::string &out) = 0;     // the game's Std.string of any value
    virtual Obj text(const std::string &s) = 0;              // a text made
    virtual bool same(Obj a, Obj b) = 0;                     // the interpreter's ==: texts and numbers by value, the rest by pointer
    virtual int length(Obj l) = 0;                           // a list's length (0: not a list)
    virtual Obj item(Obj l, int i) = 0;
    virtual Obj list(const Obj *items, int n) = 0;           // a list made for an answer (not kept): its items held where the
                                                             // collector looks (a kept list, the stack) while it is made
    virtual int keep_new() = 0;                              // a kept list, rooted for the host's life: its number
    virtual void keep_clear(int k) = 0;
    virtual int keep_size(int k) = 0;
    virtual Obj keep_at(int k, int i) = 0;
    virtual void keep_push(int k, Obj v) = 0;
    virtual Obj keep_list(int k) = 0;                        // the kept list itself, for an answer built in it (each value
                                                             // kept as it is made); the next keep_clear starts a new one
    // the inputs' card body, the one the inputs' own tba_jrCard runs (pump.cpp ji_card_body; jstore.py Inputs.card_body
    // offline): a card's field set, the value's text cleaned there, and a new id joining the battle's ids (tba_jrIds) as
    // idv, the id's held text
    virtual void card(Obj idv, const std::string &id, const std::string &k, const std::string &v) = 0;
    // (perf/sync-native) a method of o called by its name with no argument, as the interpreter calls it (the method read by
    // name, then called): true with its answer; false when o is no object or the name gives no function, and nothing was
    // called. (perf/look-checks-native, section 20) Both hosts: the offline one (jreads.cpp CbHost, dev\journal_test\jstore.py
    // ReadsHost._call0) calls the method of the Python object that stands in, so dev\journal_test\look_test.py runs the look
    // family offline; this default, false, is a host's that answers none
    virtual bool call0(Obj o, int m, Obj &out) { (void)o; (void)m; out = 0; return false; }
    // (perf/look-checks-native step 7) a method of o called by its name with one argument a, as the interpreter calls o.m(a)
    // (review.hx tba_critShown's an.getByName("kneel")): true with its answer; false when o is no object or the name gives no
    // function, and nothing was called. Both hosts: the game's (pump.cpp GameHost), the offline one's set by jr_host_call1
    // (jstore.py ReadsHost._call1); this default, false, is a host's that answers none
    virtual bool call1(Obj o, int m, Obj a, Obj &out) { (void)o; (void)m; (void)a; out = 0; return false; }
    // (perf/sync-native) a whole number made (the game's host: an Int, as the readers' literal 0 is); the offline host's
    // (CbHost) a Python int; this default, 0
    virtual Obj whole(int v) { (void)v; return 0; }
    // (part A2, 2026-12-22) what the shipping copies read beyond fields:
    // - Reg.getBattleState(), through a closure the host made once (false: none, and the copy faults);
    virtual bool battle(Obj &out) = 0;
    // - Type.getClassName(Type.getClass(o)), "" where the class is null (core.hx tba_cn), each class's name kept for the
    //   session (class objects never go); false: not asked;
    virtual bool class_name(Obj o, std::string &out) = 0;
    // - the game's own toLowerCase of a text, for a text holding a byte of 0x80 or more (C++ changes ASCII letters only:
    //   PLAN_stage6 14.5, "Case"); false: not asked;
    virtual bool lower(const std::string &in, std::string &out) = 0;
    // - (part B) the game's own s.charAt(0).toUpperCase() + s.substr(1), with the rest lowercased too (rest_lower: its
    //   toLowerCase), for a text holding a byte of 0x80 or more, as lower; false: not asked;
    virtual bool cap(const std::string &in, bool rest_lower, std::string &out) = 0;
    // - A NUMBER FROM THE GAME (fix/float-stamps' architecture review, its note on A2): a game object's number read by value,
    //   as jt::whole reads one (an Int as it is; a Float holding a whole number in Int range as that Int; false anything
    //   else), in both hosts, never an Int-only read: a skill's level here, a unit's HP and MP later
    virtual bool whole_of(Obj v, int32_t &out) = 0;
    // - any number of the game's, whole or not (a stun meter, a drawn place); false: no number
    virtual bool real_of(Obj v, double &out) { int k = kind(v); if (k != V_INT && k != V_NUM) return false; std::string s; string_of(v, s); out = strtod(s.c_str(), nullptr); return true; }
    // - (offline only; the game's host never does) THE READERS' OWN, WHERE A TOOL STANDS ONE IN: owns(e) is true when the
    //   readers' function e (Entry), one a copy stands for, is to answer in its place: offline, where a function it reaches is
    //   not the pinned text the interpreter loaded (a tool's stand-in, or a file not run: dev\journal_test\jstore.py
    //   ReadsHost). own(e, a, n, out) then calls it with its arguments: true with its answer, false when it threw (a fault)
    virtual bool owns(int e) { (void)e; return false; }
    virtual bool own(int e, const Obj *a, int n, Obj &out) { (void)e; (void)a; (void)n; out = 0; return false; }
    // (part C) the host's writes and makes beyond the cards, the hand-off's look's:
    // - a record's field set as the readers' r.f = v sets one (the object's own setter). Only a look_field, and in the game
    //   only on a record the store made (the review of part C, note 2): false, nothing set, for any other, and the look then
    //   leaves the record to the readers and counts a fault;
    virtual bool set(Obj o, int field, Obj v) { (void)o; (void)field; (void)v; return false; }
    // - a Bool made, as the readers' true and false;
    virtual Obj truth(bool b) { (void)b; return 0; }
    // - a game static (Static) as the readers read it through its class: in the game a field read of the class object, held
    //   from the lookup (the review of part C, SHOULD-FIX 2; no script call); false: not read, and the copy faults
    virtual bool stat(int s, Obj &out) { (void)s; out = 0; return false; }
};

// (part A2) THE READERS' FUNCTIONS THE COPIES STAND FOR, by number (Host::own; jstore.py ReadsHost.OWN names them in this
// order): what the ids and the picture names call of the readers. Each is answered by its C++ copy below (Reads), reading
// the game through the host; the copies inside one (tba_name's tba_teamOf and tba_cn) are its own, as the entry's text calls
// them. E_NAME battle.hx tba_name(c); E_FULL sync.hx tba_fullSwap(t); E_SIDE review.hx tba_teamOf(b, c); E_CN core.hx
// tba_cn(o); E_SKNM journal.hx tba_jnNm(sk); E_SAYS journal.hx tba_jrSkSays(sk, nm) (mechanics.hx tba_mechCause of
// tba_mechOfSkill); E_LEFT journal.hx tba_jrSkLeft(nm) (mechanics.hx tba_mechGet's blockLeft); E_STEM journal.hx
// tba_jrSpriteStem0(sp) (floating.hx tba_picOfSprite); E_CALL journal.hx tba_jrCallName0(o) (floating.hx tba_icCallName);
// (part C) E_FXWHO battle.hx tba_fxWho(o); E_LOOK journal.hx tba_jnLook, asked only whether it is owned: then the readers'
// own looks at every record
enum Entry { E_NAME = 0, E_FULL, E_SIDE, E_CN, E_SKNM, E_SAYS, E_LEFT, E_STEM, E_CALL, E_FXWHO, E_LOOK, E_N };
// (part B) THE ELEVEN, by number (the test library's jr_text; jstore.py TEXTS names them in this order): battle.hx's text
// functions the composer borrows (PLAN_stage6 section 14.1, D), each copied in Reads below
enum Text { X_POPNAME = 0, X_WORDSPOKEN, X_POPSAY, X_JOINTEXT, X_SIDEWHO, X_PLURALWHO, X_ANDJOIN, X_NAMESJOIN, X_CAPFIRST, X_POPITEMS, X_SRCTIMES, X_N };

// (perf stage 6, step 5a) a unit's standing as journal_life.hx tba_jlPollSt polls it: 'x' when its isDead == true, else 'd'
// when its isDowned == true, else 'u' (the interpreter's == true: a Bool true only); 0 when u is no object
char standing(Host &h, Obj u);

struct Fault {};      // an ask the readers' way back would have thrown at (a frame that is not a text): no answer, nothing kept
// (the review of part C, SHOULD-FIX 1) a record's look the copy does not read, by its shape (named where it is thrown): the
// record is left to the readers' own look, and no fault is counted. Any other throw at a record (a Fault, the game's) leaves
// it too, and is a fault, counted (Reads::look_faults)
struct Leave {};

// THE PINS (jreads_pins.h; section 14.3). A function's text as the pins take it: from the last line of the reader file that
// starts "<name> = function(" (the definition live after the file runs) to the first line after it that is exactly "};",
// or that line alone when it ends with "};", "\r" dropped (jstore.py fn_text is the same scanner offline). Its hash is
// FNV-1a 64 over the text's bytes. pin_scan keeps the hashes of one file's pinned functions as that file loaded (a missing
// one dropped), so a one-file reload updates its own; pins_ok compares them all with the pins compiled in (why: the
// log's words for the first that differs or is missing). A file whose run failed (it did not answer "tba ok") may have
// defined a pinned function before it stopped, so pin_fail marks each pin it owns or defines PIN_FAILED, which pins_ok
// refuses until a run of a file defining it succeeds (A1's correctness review, SHOULD-FIX 1). No pin's hash is 0
// (reads_test part 1)
const uint64_t PIN_FAILED = 0;
bool fn_text(const char *src, size_t n, const char *name, std::string &out);
uint64_t fnv1a64(const std::string &s);
void pin_scan(const std::string &file, const char *text, size_t n, std::unordered_map<std::string, uint64_t> &got);
void pin_fail(const std::string &file, const char *text, size_t n, std::unordered_map<std::string, uint64_t> &got);
bool pins_ok(const std::unordered_map<std::string, uint64_t> &got, std::string &why);

class Reads {
public:
    Reads(jt::Store &s, ji::Inputs &in, Host &h);
    // the readers' tables (tba_jrdTables, as the store's string ids, flat with each table's length): T_LETTERS the id letters
    // (d, n, u, k), T_KEYS the card keys (fn, name, full, side, dummy, cls, lv, of, says, lk), T_CLASS the mechanics table's
    // class prefix ("class:"); (part A2) the mechanics table: T_MKEYS every key of tba_mechT, then for each field the copies
    // read, the key and the Std.string text of every entry holding it, as pairs: T_MSAY say, T_MCAUSE cause, T_MMIN
    // minLevel (a whole number, else the tables are refused), T_MLEFT blockLeft; (part B) the eleven's data: T_ATTR battle.hx
    // tba_attr as (stem, name) pairs, T_POPOWN tba_popOwn as (name, up or down, words) triples, T_PLURAL tba_pluralNames,
    // T_SETK the key tba_jrSets gives tba_groupedNames (grouped_names), one; (part C) T_LOOKK the record kinds the look tests
    // (journal.hx tba_jrdLookK), sixteen, in LK's order, each once. false: not those, and every ask faults until tables it
    // can read are given
    enum { T_LETTERS, T_KEYS, T_CLASS, T_MKEYS, T_MSAY, T_MCAUSE, T_MMIN, T_MLEFT, T_ATTR, T_POPOWN, T_PLURAL, T_SETK, T_LOOKK, T_N };
    enum { LK_FXADD, LK_FXREMOVE, LK_FXCLEAR, LK_SKILL, LK_SKILLFIN, LK_SHIFT, LK_TURNSTART, LK_TURNEND, LK_MEMADD, LK_MEMREMOVE,
           LK_ACTION, LK_WORD, LK_SWAP, LK_INVALIDATE, LK_STACKADD, LK_STACKREMOVE, LK_N };
    bool tables(const int32_t *ids, const int32_t *lens, int ntab);
    bool ready() const { return ready_; }
    void dry(bool on) { dry_ = on; }
    bool is_dry() const { return dry_; }
    // (nat_lookup, at each lookup) whether a family's check was put in place; a native family's call, opened with its name
    void checked(const std::string &family, bool on) { chk[family] = on; }
    void open(const std::string &family);
    void close();
    // (perf/strikes-capture) whether the call now open only looks (its family's check in place): a native caller that writes
    // anything of its own beside its asks (the strikes' capture, its inputs) writes nothing then, and answers what it would
    bool looking() const { return in_call && look; }
    // the scripted asks (the dll's functions journal.hx's tba_jrdSwitch puts in tba_jrFid, tba_jrFids, tba_jrFidOf and
    // tba_jrDid). fids: a list of names' ids joined by "," in one call (journal_attach.hx tba_jaApFrames)
    Obj fid(Obj f);
    Obj fids(Obj l);
    Obj fid_of(Obj nm);
    Obj did(Obj d, Obj r);
    // (part A2) the units' and the skills' ids (the dll's functions journal.hx's wrappers tba_jrdUidW and tba_jrdSidW call,
    // with tba_fullPairs: pairs, the list the full names' swap reads, re-read only when it is a different list) and their
    // lookups (tba_jrUidOf, tba_jrUnits, tba_jrUnitN, tba_jrObj, tba_jrObjK), the readers' answers
    Obj uid(Obj o, Obj pairs);
    Obj sid(Obj sk, Obj r, Obj pairs);
    Obj uid_of(Obj o);
    Obj units();
    Obj unit_n();
    Obj obj(Obj id);
    Obj objk(Obj id);
    // (part A2) the two picture names (tba_jrSpriteStem, tba_jrCallName): the readers' answer, or 0 "not asked", where the
    // game's getter would throw or the copy cannot read what the readers' function would (their wrappers then call the
    // readers' own, journal.hx tba_jrdStemW and tba_jrdCallW)
    Obj stem(Obj sp);
    Obj call_name(Obj o);
    // the hand-over at a flip (tba_jrdGive, tba_jrdTake): the tables as the readers keep them, one list [fn, d, uo, ui, un, s]
    // (fn the names; d the [Damage, id] pairs, oldest first; uo the units and ui their ids, in order; un their count; s the
    // [skill, id] pairs, oldest first) in lists made for the answer; and the readers' own, in the same list, taken in place
    // of these (an item missing or null taken as empty)
    Obj give();
    void take(Obj x);
    // a native caller's asks (inside open and close): the id's text, "" none. (part A2, step 2) uid_n and sid_n, a unit's and
    // a skill's, with tba_fullPairs as the caller holds it (pairs); a look numbers the call's new units after the table and the
    // call's earlier new ones (a new skill's owner among them), and finds its new skills first, the skills' window's oldest
    // passed over as they would push them out, as did_n's Damages. A fault throws, as the scripted asks'
    std::string fid_n(const std::string &frame);
    std::string did_n(Obj d, Obj r);
    std::string uid_n(Obj o, Obj pairs);
    std::string sid_n(Obj sk, Obj r, Obj pairs);
    // PART B, THE ELEVEN (section 14.1 D; battle.hx, shipping, each pinned): the composer's borrowed text functions, pure text
    // for a native caller, each as its pinned text makes it. Their data are the readers' tables (T_ATTR, T_POPOWN, T_PLURAL);
    // grouped_names is read through the inputs' setting at each call that needs it (g given: that text in its place, the test
    // library's, where the inputs hold none). Each throws Fault where it cannot answer as the readers' would: the tables not
    // taken, the setting not handed, a case change of a text holding a byte of 0x80 or more that the host did not answer.
    // No ask is made and no table changes: none needs open and close
    std::string pop_name(const std::string &stem);                                   // tba_popName
    std::string word_spoken(const std::string &w);                                   // tba_wordSpoken
    std::string pop_say(const std::string &nm, const std::string &d);                // tba_popSay
    void join_text(const std::vector<std::string> &ps, std::string &said, std::string &whole, const std::string *g = nullptr);      // tba_joinText: [said, whole]
    bool side_who(const std::string &w);                                             // tba_sideWho
    bool plural_who(const std::string &w);                                           // tba_pluralWho
    std::string and_join(const std::vector<std::string> &a);                         // tba_andJoin
    std::string names_join(const std::vector<std::string> &ns, const std::string *g = nullptr);      // tba_namesJoin
    std::string cap_first(const std::string &s);                                     // tba_capFirst (null is "": the caller's)
    struct PopKey { std::string name, d; int32_t n; };                               // tba_popItems' key: [name, up or down, count]
    std::string pop_items(const std::vector<PopKey> &keys);                          // tba_popItems
    std::string src_times(const std::string &src, int32_t n);                        // tba_srcTimes
    const std::vector<std::string> &pop_own_table() const { return pop_own; }        // tba_popOwn, flat in threes (the composer: jcompose.cpp)
    // PART C, THE HAND-OFF'S LOOK (journal.hx tba_jnLook, tba_jnUnitOf and tba_jnStackLook; battle.hx tba_fxWho; each pinned):
    // the hand-off's kept records, each one's fields worked out as the readers' look works them out, then written in the
    // order it first sets them (unit, name, icon, landed, dm for an action, who, then pic, count and inList for a trait
    // stack). A record it does not copy is left to the readers' own look, which reads it as it does, and throws where it
    // throws: by its shape, with no fault (Leave: a value read a field of that is no object, a unit or a list that is none,
    // a kind that is no text, a picture name not asked, a count past 255, which the readers' + makes a Float, a number that
    // is no whole one); or at any other throw, the game's or a Fault, or a write the host refused, a fault (the review of
    // part C, SHOULD-FIX 1: look_faults counts them, and the entry counts the call's one fault). Not dry: the answer is the
    // places left, a list (empty: every record written). Dry (the dev check): nothing written, and the answer is each
    // record's fields as they would be written, [unit, name, icon, landed, who, dm, pic, count, inList] (none where a field
    // is not written), null for one left by its shape, or [] for one left at a fault. Null whole, owned offline
    // (Host::owns E_LOOK): the readers' own at every record. Not ready, or kept no list: a fault
    Obj look_kept(Obj kept);
    // the records the last look faulted at (left to the readers): the entries count one fault for a call with any
    int look_faults() const { return lkf; }
    // the asks answered and the native looks, for the hosts' counts
    uint32_t asks = 0, looks = 0;
    // (perf/look-checks-native step 17, a grant to the look family: jsync.cpp depart_quiet; PLAN_stage6 section 14, one native
    // copy of each shipping function) battle.hx tba_name and review.hx tba_teamOf, as name_of and team_of answer them. Each
    // throws Fault where they do
    void unit_name(Obj c, std::string &r) { name_of(c, r); }
    int unit_side(Obj b, Obj c) { return team_of(b, c); }

private:
    jt::Store &S; ji::Inputs &in; Host &H;
    bool ready_ = false, dry_ = false;
    std::string L_d, L_n, K_fn;      // the vocabulary (tables())
    std::string L_u, L_k, K_name, K_full, K_side, K_dummy, K_cls, K_lv, K_of, K_says, K_lk, P_class;      // (part A2)
    // (part A2) the mechanics table as handed over: each key's entry, with the fields the copies read
    struct Mech { bool has_say = false, has_cause = false, has_min = false, has_left = false; std::string say, cause, left; int32_t min = 0; };
    std::unordered_map<std::string, Mech> mech;
    // (part B) the eleven's data as handed over, and grouped_names' key
    std::unordered_map<std::string, std::string> attr; std::vector<std::string> pop_own, plural; std::string K_grouped;
    bool grouped(const std::string *g);
    bool cap(const std::string &t, bool rest_lower, std::string &out);
    uint32_t ep = 0;                 // the inputs' epoch the tables were made in
    void sync();
    void fresh();
    // an ask's answer: the id (its held text, or 0 for none) and its card writes in order
    struct Write { Obj idv; std::string id, k, v; };
    struct Ask { Obj id = 0; std::string idt; std::vector<Write> w; void clear() { id = 0; idt.clear(); w.clear(); } };
    Ask a_, fa_;
    void apply(const Ask &a);        // THE ONE APPLIER: each card write through the host's card body
    Obj as_list(const Ask &a, bool joined = false);      // the answer list the readers' way back makes (joined: fids', whose
                                                         // id is a text even when empty)
    int ks = -1;                     // the kept list the answers are built in (as_list, units)
    // fn
    std::vector<std::string> fn; std::unordered_map<std::string, int32_t> fn_ix; int fnv = -1;      // fnv: each name's id, held
    void ask_fid(const std::string &nm, bool look, Ask &a);
    // d: a window of the last cap (Damage, id) pairs in two kept lists each, the older from off, so nothing is shifted;
    // rooted: up to 2 cap + 1 Damages between asks (the older list cap + 1 with its passed-over ones), 2 cap + 2 inside the
    // push that swaps the lists (PLAN_stage6 14.2: up to 514)
    struct Pairs {
        Host *H = nullptr; int cap = 0, ao = -1, ai = -1, bo = -1, bi = -1, off = 0;
        void init(Host &h, int c);
        void clear();
        int size() const;
        Obj obj(int p) const;
        Obj id(int p) const;
        int find(Obj o, int from) const;      // the newest place at or after from holding o, -1 none
        void push(Obj o, Obj idv);
    } dw;
    void ask_did(Obj d, Obj r, bool look, Ask &a);
    // (part A2) units: uo and ui kept lists (the objects, their ids' texts, place for place), un the readers' count
    int uo = -1, ui = -1; int32_t un = 0;
    int unit_at(Obj o);
    int scratch_unit(Obj o);            // a look's: o's place among the call's new units, -1 none
    void unit_cards(Obj o, const std::string &idt, Obj pairs, std::vector<Write> &w);
    // (step 2) the units' and the skills' asks, the scripted (lk false) and a native caller's alike: the whole answer worked out,
    // then the tables advanced, or for a look the call's scratch
    void ask_uid(Obj o, Obj pairs, bool lk, Ask &a);
    void ask_sid(Obj sk, Obj r, Obj pairs, bool lk, Ask &a);
    std::string id_text(const Ask &a);   // an ask's id as text, "" none
    // skills: the window of the last 128 (skill, id) pairs
    Pairs sw;
    // tba_fullPairs as last given (kept in fpk, so "a different list" is an address compare no collector can fool) and its
    // pairs as texts
    int fpk = -1; std::vector<std::pair<std::string, std::string>> fp;
    void full_pairs(Obj pairs);
    // the copies of the shipping functions (each asks the host's own() first: offline, a tool's stand-in answers)
    void name_of(Obj c, std::string &r);                  // battle.hx tba_name
    int team_of(Obj b, Obj c);                            // review.hx tba_teamOf
    void cn_of(Obj o, std::string &r);                    // core.hx tba_cn
    void full_of(const std::string &t, Obj pairs, std::string &r);      // sync.hx tba_fullSwap (tba_fullWordCh)
    void sk_name(Obj sk, std::string &r);                 // journal.hx tba_jnNm
    void sk_says(Obj sk, const std::string &nm, std::string &r);        // journal.hx tba_jrSkSays: mechanics.hx tba_mechCause of tba_mechOfSkill
    void sk_left(const std::string &nm, std::string &r);  // journal.hx tba_jrSkLeft: mechanics.hx tba_mechGet's blockLeft
    bool pic_stem(const std::string &path, std::string &r);      // floating.hx tba_picStem (false: not asked)
    bool lower(const std::string &in, std::string &out);
    bool own(int e, Obj a0, Obj a1, int n, Obj &out);
    // (part C) the look: battle.hx tba_fxWho's copy, one record worked out, the kinds by their texts (tables()), and the
    // records' worked-out fields (the game values among them in a kept list, lkk, by place)
    void fx_who(Obj o, std::string &r);
    Obj field_of(Obj o, int f);
    struct Look { bool icon = false, landed = true, dm = false, stack = false, in_list = false; int unit = -1, dmv = -1; int32_t count = 0; std::string name, who, pic; };
    void look_one(Obj r, Look &L);
    int lk_keep(Obj v);
    std::unordered_map<std::string, int> lk_kinds;
    std::vector<Look> lks; std::vector<char> lk_done;
    int lkk = -1, lkf = 0;
    int kg[5] = {-1, -1, -1, -1, -1};      // give's kept lists
    // a native call: whether it looks, and its scratch numbering (new names and new Damages, in the order asked)
    std::unordered_map<std::string, bool> chk;
    bool in_call = false, look = false;
    std::vector<std::string> sc_fn; std::unordered_map<std::string, int32_t> sc_fn_ix;
    int scd = -1; std::vector<std::string> sc_did;      // scd: the call's new Damages, in a kept list (14.2: compared only as
                                                        // that list holds them now); sc_did their ids' texts, place for place
    int scu = -1, scs = -1; std::vector<std::string> sc_sid;      // (step 2) the call's new units (scu: numbered un + place + 1)
                                                        // and new skills (scs, sc_sid their ids' texts), in kept lists
    void scratch_clear();
    std::string nm_, tx_;
};

}  // namespace jr
