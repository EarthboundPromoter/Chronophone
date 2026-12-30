// jstore.h - the battle journal's record store (perf stage 2, dev\PLAN_perf.md "Stage 2: what was done").
//
// The journal's records and their tree, kept in the dll: each record's note fields the tree is made from (stamp, frame,
// kind, flags, i0, i1, depth, the timer's stamp and depth, the frames' and bracket's ids), its parent, root, kids, cause,
// damage kind, invalidate stamp, resisted mark and delivery's outer use (perf stage 6, OUTER USE), and the index by stamp. The readers' objects hold the rest (a, b, the
// copied values, fs, claimed, and every field the looks and families set): dev\PLAN_perf.md, "What lives where". The tree is made exactly as journal.hx made it (tba_jnAdd,
// tba_jnDamage, tba_jnCause, tba_jnResisted); those functions, the old path beside the store, were retired at perf stage 6's
// step 1 (2026-12-21), so this is the tree's one copy, and without it the journal is off (pump.cpp). Nothing here reads the
// game: texts come in as string ids, made by the host (pump.cpp in the game; dev\journal_test\jstore.py offline), so the
// same source builds into lime.dll and into the test library the Python tools load (build.cmd test).
//
// Two kinds of caller. The C++ one (pump.cpp now, the battle path's native families later, PLAN_perf.md stage 6) uses the
// Store class: find by stamp, a record's fields, its kids in the order they were added, its root, its frames. The test
// library's callers use the plain functions at the end of jstore.cpp (jt_*), which wrap the same class.
//
// The checker's comparison of the readers' tree with the store's is here too (THE TREE CHECKED AFTER THE READERS' CHANGES,
// below), so the game and the offline tools run one copy of it.
#pragma once
#include <stdint.h>
#include <string.h>
#include <string>
#include <vector>
#include <unordered_map>

namespace jt {

// a record's damage kind (journal.hx DAMAGE RECORDS): its text is dmg_text[]
enum { D_NONE = 0, D_BLOCK, D_REDUCTION, D_IMMUNE, D_NULLIFIED };
extern const char *const dmg_text[5];
// why a note is left out (journal.hx tba_jnNotes): kept, the mod's own call, the interpreter's frames, no battle
enum { W_KEEP = 0, W_MOD, W_INTERP, W_OUTSIDE, W_END };      // (W_END: a watched timer's end, THE TIMERS' ENDS below: noted by the store, never a record)
// == perf stage 6 == THE TIMERS' ENDS (dev\PLAN_stage6.md section 16.6; hooks.cpp jn_end_note). A timer a reader waits on
// (pump.cpp tba_jtWatch, by its start record's stamp) gets a note of kind "timer.end" when it ends: tlink its start record's
// stamp, i0 how (END_*). Its last loop ran (FlxTimer.cancel from onLoopFinished, finished set); it was cancelled unfinished;
// its link was lost (pushed out of the hooks' table: the reader polls it again); it was started again (a new start record).
// The store notes it in the generation (Gen::ends) and never makes it a record: no tree, no list, no strikes item
// Where an end note falls in the stamps (the timerends review of 2026-12-22, note 5): END_LAST is made at cancel's entry,
// inside onLoopFinished before the timer's callback, so it comes before the records of the last firing (ended: its last
// records are in this hand-off or earlier, not none after this stamp); END_AGAIN before the new start's note, END_LOST after
// it. An end in the hand-off that turns the battle is in the new generation, its start record in the old
enum { END_LAST = 1, END_CANCEL, END_LOST, END_AGAIN };

// a note as the hooks hand it over (pump.cpp jn_hand; journal.hx tba_jnNotes, the note's fields 1 to 13 and 15 to 18),
// its texts as string ids of the store
struct Note {
    int32_t stamp, frame, kind, flags, i0, i1, depth, tlink, tdepth;
    int32_t stack, brk;      // the frames (Store::stack) and the bracket (Store::bracket)
    // the three below are given only by a test's own add (dev\journal_test\jstore.py, tba_jnAdd's contract); the game's
    // hand-off and the offline one give none, so the store finds them from the frames by its own rules (pump.cpp jt_hand)
    int32_t ci;              // the cause frame's place (the 15th field): -1 none; NO_CI not given, so the walk
    int32_t f0;              // the first frame's function (the 18th field), a string id; -1 not given, so read from the frame
    int32_t interp;          // an interpreter frame among the frames (the 16th field): 1 or 0; -1 not given, so the frames are read
};
static const int32_t NO_CI = INT32_MIN;

// A NUMBER FROM THE READERS, READ AS ANY WHOLE NUMBER (fix/float-stamps, 2026-12-22; dev\FAULTS.md, c8fa27a). The game's
// interpreter boxes what its arithmetic gives (+ - * / %, ++ --, unary minus) as a Float for any value outside -1 to 255
// (hxcpp 4.2.1 src/Dynamic.cpp:422-433), so a stamp, a place, a count or an id the readers worked out comes as a Float box:
// journal_life.hx tba_jlOwner's `rt.stamp - 1` is one. A host takes an Int box as it is and a Float box through this test:
// its value when it is a whole number in Int range (out), else none (false), refused as any value that is not a number is.
// One copy for both hosts: pump.cpp jt_whole in the game, dev\journal_test\jstore.py _whole offline (the test library's
// jt_whole), so a planted fault here is caught by the offline tools
inline bool whole(double d, int32_t &out)
{
    if (!(d >= -2147483648.0 && d <= 2147483647.0)) return false;      // (out of Int range, or NaN)
    int32_t i = (int32_t)d;
    if ((double)i != d) return false;      // (not a whole number)
    out = i; return true;
}

// a kept record. The texts are string ids (id 0 is ""); parent, root and inv are stamps, 0 none
struct Rec {
    int32_t stamp, frame, kind, flags, i0, i1, depth, tlink, tdepth;
    int32_t stack, brk;
    int32_t fn;              // the kind's place in the readers' kinds list (tba_jnKinds), -1 none
    int32_t parent, root, inv;
    int32_t cause;           // a string id: one of the record's frames, or ""
    int32_t cause_ix;        // that frame's place in the record's frames, -1 for ""
    int32_t kid0, kidz;      // the kids, first and last, as places in the store's kid links; -1 none
    uint8_t dmg, resisted;
    int32_t outer;           // delivery's outer use (perf stage 6, OUTER USE below): a stamp, 0 none
    // == perf stage 6 == (step 5b, THE BOUNDARY below) its place in the readers' list, -1 a record the list does not hold
    // (a timer); and for such a record its number among them (ox: the host's list of their game objects), -1 otherwise
    int32_t lp, ox;
};

// what one add did: the record's place (-1 not kept), its parent's place (-1 none: a kid pushed onto it otherwise), the
// add it showed resisted (-1 none), the fields the readers' object takes, and the place of the first frame off the skip
// list (-1 none: the strikes' fs, journal_strikes.hx tba_jsCand)
struct Added {
    int32_t at, par, resist;
    int32_t lat, lpar, lres;     // (perf stage 6, step 5b: THE BOUNDARY) the same three as places in the readers' list, -1 none or a record it does not hold
    int32_t fn, parent, root, cause_ix, cause, dmg, inv;
    int32_t skip_ix;
};

// why a generation's index went off (Gen::bad_why, Store::take_bad): a stamp out of order or repeated; one more than 16
// million past the first
enum { BAD_NONE = 0, BAD_ORDER, BAD_SPAN };


// one battle's records with their index by stamp
struct Gen {
    std::vector<Rec> recs;
    std::vector<int32_t> by;         // by[stamp - lo]: the record's place, -1 none
    int32_t lo = 0, hi = 0;
    bool bad = false;                // stamps out of order, repeated or too far apart: found by halving, as journal.hx's tba_pfFind0 (retired at perf stage 6's step 1)
    uint8_t bad_why = BAD_NONE;      // (step 5b's step 1) which of the two turned it bad (BAD_*)
    // == perf stage 6 == (step 5b, THE BOUNDARY below) the readers' list as it is: its count and its first and last stamps
    // (the records it holds, every record but the ones kept out), and how many records are kept out of it
    int32_t ln = 0, lfirst = 0, llast = 0, nout = 0;
    // == perf stage 6 == THE TIMERS' ENDS (dev\PLAN_stage6.md section 16.6): the battle's watched timers' ends, four each: the
    // timer's start record's stamp, how it ended (END_*), the frame, and the end note's own stamp, in the notes' order
    std::vector<int32_t> ends;
    void clear() { recs.clear(); by.clear(); lo = hi = 0; bad = false; bad_why = BAD_NONE; ln = lfirst = llast = nout = 0; ends.clear(); }
    int32_t find(int32_t stamp) const;
    void index_last();
    // == perf stage 6 == (step 5b's step 1, dev\PLAN_stage6.md section 16.3) STORE PLACES AS THE READERS' MEASURE. A scan of
    // the readers' list bounded by a count of records counts this generation's places (journal.hx tba_jnLo, tba_jnHi): the
    // stamp of the record d places on from the record of stamp s (d < 0: back; s 0: from the newest), clamped to the first
    // and the last; 0 no record here, -1 s not here, -2 a bad generation (a bound by stamp is a bound by place only while
    // the stamps rise). The places are the list's while every record is in the list (pump.cpp jt_place); they still count
    // every record once timers leave it (step 5)
    int32_t bound(int32_t s, int32_t d) const;
    // the newest record's stamp, 0 none (journal.hx tba_jnNewest: tba_dvNewest, the jn_look row; pump.cpp ji_look_m), a bad
    // generation's too: the last record added is the newest whatever the order
    int32_t newest() const;
    // the newest record's frame, -1 none (journal.hx tba_jnNewestFrame: journal_dev.hx tba_lkRecs's window of frames; the
    // architecture review of step 5b's step 1, SHOULD-FIX 3: a frame asked of the store, not of a record found as an object)
    int32_t newest_frame() const;
    // whether a list of n records, the first stamp first and the last last, is this one (journal.hx told its lists so:
    // THE LIST TOLD BY ITS STAMPS). (step 5b: THE BOUNDARY) The readers' list, the records it holds: the 5b review's
    // MUST-FIX 1, the generation told by the list's own count and stamps, not the store's, which counts timers too
    bool is(int32_t n, int32_t first, int32_t last) const { return ln == n && (n == 0 || (lfirst == first && llast == last)); }
    // (step 5b: THE BOUNDARY) the place in the readers' list of the record of a stamp: -1 none, -3 a record the list does not
    // hold (the readers ask its view, pump.cpp jt_view_m)
    int32_t lfind(int32_t stamp) const { int32_t at = find(stamp); return at < 0 ? -1 : (recs[(size_t)at].lp >= 0 ? recs[(size_t)at].lp : -3); }
    // the first record whose stamp is above s (the generation's count: none); by halving while the stamps rise, else a walk
    int32_t after(int32_t s) const;
};

// the text a jn_rec row is made from (journal.hx tba_jnText): read by the host from the readers' objects at the row's time,
// as the readers may have changed who, name, parent and root since the add
struct RowIn {
    int32_t stamp, frame, parent, tlink, depth;
    const char *kind, *dmg, *who, *name, *cause;
    bool resisted, landed;           // each: the field is the value true
    int root;                        // 0 no root record found, 1 the record itself, 2 another (its fields below)
    int32_t rt_stamp;
    const char *rt_kind, *rt_who, *rt_name;
};
void row_text(const RowIn &in, std::string &out);

// THE TREE CHECKED AFTER THE READERS' CHANGES (the checker: TBA_JTCHECK=1 in the dev build, and the offline tools; the stage
// 2 reviews). After the add, the readers change parent, root and kids (capture-values' snapshot, capture-words' pairing) and
// tell the store with tba_jtTie; stage 6's native families will read the store's tree, so the two are compared. Which
// records are checked, the comparison, the counts and the rows' text are the store's (Store::check_hand, check_all, check,
// check_summary), one copy for both hosts: a host (pump.cpp in the game, dev\journal_test\jstore.py offline) only reads the
// readers' object at each place the store names, hands it over as a TreeIn, and puts the rows where its rows go
static const int32_t NOT_INT = INT32_MIN;      // a field that is not an Int, as a host read it
struct TreeIn {
    bool has;                 // an object at the place, with an Int stamp
    int32_t stamp;
    bool ints;                // its parent and root both Ints
    int32_t parent, root;
    const int32_t *kids;      // its kids list's entries, NOT_INT for one that is not an Int
    int32_t nk;
    int32_t outer;            // (perf stage 6) the old walk's kept answer on the object (its dvOuter: journal_jwcheck.hx's tba_jwkUse0, journal.hx's tba_dvUseOf0 until step 1), NOT_INT none
};
// a list's end (Store::check_summary): swept, not swept as its records are not the store's, no list. (perf stage 6, step 1:
// CK_APART, not swept as the old path had the battle, retired with the old path; the numbers after it are one less)
enum { CK_SWEPT = 0, CK_NOT_STORES, CK_NONE };

// == perf stage 6 == (2026-12-16, dev\PLAN_stage6.md "Builder C: the store answers the walks") OUTER USE. Delivery's outer use of
// a record (jdeliver.h, EACH USE SAID WHOLE): the stamp of the outermost skill record among it and its parents, 0
// for none. The walk kept its answer on each record it walked; here it is each record's field, made at the add from its
// parent's: the parent's when that is not 0, else the record's own stamp when it is a skill, else 0. A tie (tba_jtTie: a
// reader gave a record another parent) works it out again for that record and, where it changed, for every record under it
// (each kid whose parent it still is). The walk stopped after 4096 records and kept nothing then; the field has no bound, so
// the two differ only past 4096 records with no answer kept, where a skill lies further up (the checker counts such uses).
// THE WALKS UP A RECORD'S PARENTS (stage 6's other walks through tba_jnFind): nearest() is the nearest record of a set of kinds on
// a record's chain, from d0 steps up (0 the record itself, 1 its parent) and at most n records looked at, as the walks count
// them; a chain ends at a parent the list does not hold. The kind sets are made once by their texts (kind_set).

class Store {
public:
    Store();
    // texts, kept for the store's life
    int32_t str(const char *s, size_t n);
    int32_t str(const std::string &s) { return str(s.data(), s.size()); }
    const std::string &text(int32_t id) const { return strs[id]; }
    int32_t fn_of(int32_t frame);    // a frame's function: its text up to the first ":" (journal.hx tba_jnFn)
    int32_t stack(const int32_t *ids, int n);
    int32_t bracket(const int32_t *v, int n);      // index, function pairs, flat
    const std::vector<int32_t> &frames(int32_t stack) const { return stacks[stack]; }
    const std::vector<int32_t> &bracket_of(int32_t b) const { return brackets[b]; }
    // the readers' lists: the kinds (tba_jnKinds), the engine's prefixes (tba_jnSkip) and the battle's core (tba_jnCore)
    void set_kinds(const int32_t *ids, int n);
    void set_lists(const int32_t *skip, int ns, const int32_t *core, int nc);
    // a battle begins or ends (journal.hx tba_jnBattle): its records become the last battle's, kept for the rows written
    // after its end (THE BATTLE'S END, SPREAD), and a fresh list begins
    void battle();
    // the current list given up for one the store did not make (the test library's host only: a test's own list)
    void reset(int32_t last_frame);
    // == perf stage 6 == (step 5b, dev\PLAN_stage6.md section 16) THE BOUNDARY. The records of one kind (a string id: the
    // timer's; -1 none) are kept out of the readers' list: the store keeps them and their tree as any record, the host makes
    // no object for one, pushes none onto a parent's kids, and the readers ask the store for them by stamp (their counts,
    // their kids, a view of one, the timers of a range). Set before a battle's first add and kept: a generation's records
    // are all held one way. Off (-1) every record is in the list, and a store place is a list place
    void set_out(int32_t kind) { out_kind = kind; }
    int32_t out_of() const { return out_kind; }
    int why(const Note &n, bool battle_up);
    // a note into the tree (the old tree's tba_jnAdd, with tba_jnDamage); resist: and tba_jnResisted after it, as the hand-off
    // runs it for a kept note (a test's own add, jstore.py's, does not)
    Added add(const Note &n, bool keep, bool resist);
#ifdef JT_TEST
    // (the composer's replay, dev\replay\composer_replay.py) a record as a play log's row gives it, its tree already made: its place
    int32_t put(const Note &n, int32_t parent, int32_t root, int32_t inv, int32_t dmg, bool resisted);
#endif
    // the readers changed a record's place in the tree after its add (capture-words' pairing, capture-values' snapshot):
    // its parent and root as they are now, and whether it was pushed onto its parent's kids. Its outer use, and those under it,
    // worked out again (OUTER USE, below)
    void tie(int32_t at, int32_t parent, int32_t root, bool pushed);

    // THE TREE CHECKED AFTER THE READERS' CHANGES (above). On: each add keeps the place of the parent it pushed a kid onto,
    // until the next hand-off's check
    void check_on(bool on) { ck_on = on; ck_pend.clear(); }
    // a hand-off's records to check, as places in the current list: each kept record (its stamp), its parent now in the
    // readers' object (parents: their stamps, 0 or NOT_INT none) and in the store, and the parents the adds since the last
    // check pushed a kid onto; sorted, each once (check_places)
    const std::vector<int32_t> &check_hand(const int32_t *stamps, const int32_t *parents, int n);
    // a list's end, before battle(): every record of the current list (check_places)
    const std::vector<int32_t> &check_all();
    const std::vector<int32_t> &check_places() const { return ck_at; }
    // one record against what the host read from the readers' object at its place: false the same; true a difference,
    // counted, with its row's text in row ("" once the list has given 40). end: found by check_all's sweep (the counts).
    // (perf stage 6) Its outer use too: against the old walk's kept answer on the object, where it has one, and against the
    // rule from its parent's outer use in the store, so an answer not carried down after a tie is found (OUTER USE, below)
    bool check(int32_t at, const TreeIn &in, bool end, std::string &row);
    // the list's end: the counts as a row's text ("" nothing to say), then they begin again. why: CK_*; copies, forced: the
    // host's kids lists made afresh this battle, and of them those the checker forced (pump.cpp jt_hand)
    std::string check_summary(int why, int copies, int forced);

    // the C++ interface (stage 6's families): the current battle's records
    int32_t count() const { return (int32_t)cur.recs.size(); }
    const Rec &rec(int32_t at) const { return cur.recs[at]; }
    int32_t find(int32_t stamp) const { return cur.find(stamp); }
    int32_t root_of(int32_t at) const { return cur.find(cur.recs[at].root); }
    template <class F> void kids(int32_t at, F f) const { for (int32_t k = cur.recs[at].kid0; k >= 0; k = links[k].next) f(links[k].rec); }
    // (step 5b: THE BOUNDARY) a record's kids in generation g, every one (the readers' kids lists hold the list's alone)
    template <class F> void kids_g(int g, int32_t at, F f) const { const std::vector<Link> &L = g == 0 ? links : prev_links; for (int32_t k = gen(g).recs[at].kid0; k >= 0; k = L[k].next) f(L[k].rec); }
    // (step 5b: THE BOUNDARY) a generation's health counts (journal.hx tba_jnHealth: its records by kind, its roots by kind,
    // the timers and those with a record under them by its timer link), every record counted, the ones kept out of the list
    // too: out = [records, timers, timers linked, n kinds, (kind id, count) n times, n root kinds, (kind id, count) ...], each
    // kind in the order it first comes
    void counts(int g, std::vector<int32_t> &out) const;
    // (step 5b: THE BOUNDARY) the first function of a record's frames off the skip list, a string id (0 none): the strikes' fs
    int32_t first_off_skip(int g, int32_t at);
    // (step 5b: THE BOUNDARY) the places of a generation's records of a kind with stamps above after and not above upto (0:
    // to the newest), in order: the composer's timers of a range (pump.cpp jt_timers_m)
    void of_kind(int g, int32_t kind, int32_t after, int32_t upto, std::vector<int32_t> &out) const;
    // == perf stage 6 == THE TIMERS' ENDS: how the timer whose start record has this stamp ended (END_*, its latest end), 0
    // not noted; frame its end's frame. ends_after: the generation's ends whose end notes' stamps are above after, four each
    int32_t ended(int g, int32_t stamp, int32_t &frame) const;
    void ends_after(int g, int32_t after, std::vector<int32_t> &out) const;
    // which generation a list is, as the readers hold it: 0 the current, 1 the last battle's, -1 neither
    int gen_of(int32_t n, int32_t first, int32_t last) const { return cur.is(n, first, last) ? 0 : (prev.is(n, first, last) ? 1 : -1); }
    const Gen &gen(int g) const { return g == 0 ? cur : prev; }
    // the bleed-out timer after record at in its frame (the delivery's scan), -1 none
    int32_t fade_after(int g, int32_t at);
    // a generation's first stamp and its index's length (journal.hx's tba_pfLo and tba_pfBy.length for the same list); false
    // when its stamps are out of order (the readers' index is off for such a list too)
    bool span(int g, int32_t &lo, int32_t &n) const { const Gen &G = gen(g); if (G.bad) return false; lo = G.lo; n = (int32_t)G.by.size(); return true; }
    const std::vector<int32_t> &open_list() const { return open; }
    int32_t last_frame() const { return lastf; }
    // == perf stage 6 == (step 5b's step 1) THE STORE'S LATEST RECORD: the stamp and the frame of the last record it kept, in
    // any battle (0 and -1 none). A battle's change and a reset keep them: they are what the readers handed off last, which
    // the strikes' newest is (journal_strikes.hx tba_jsNewest), read
    // between hand-offs, a skipped hand-off's records included (pump.cpp jt_hand: the skip, jskip.h). The one owner of the
    // newest: it replaced step 5a's carry of it (jskip.h Carry's ja_frame, ja_seq, js_stamp, js_seq)
    int32_t latest_stamp() const;
    int32_t latest_frame() const;
    // (step 5b's step 1; the architecture review's note 2) A GENERATION GONE BAD: the current generation's index turned off
    // since the last ask, so its bounds answer -2 and its finds go by halving. Why (BAD_ORDER, BAD_SPAN), with the stamp that
    // turned it and the generation's first and last indexed stamps then; BAD_NONE nothing new. Each turn is told once: a
    // generation stays bad to its battle's end, so the host's line (pump.cpp jt_hand) comes once a battle at most
    int take_bad(int32_t &stamp, int32_t &lo, int32_t &hi) { int w = bad_new; bad_new = BAD_NONE; stamp = bad_s; lo = bad_lo; hi = bad_hi; return w; }
    int32_t kind_id(const char *k) { return str(k, strlen(k)); }
    bool on_skip(int32_t id) { return (frame_cls(id) & 1) != 0; }      // (perf stage 6, attachment's rule A) a text on the skip list (C_SKIP), as journal.hx tba_jnHas(f, tba_jnSkip)
    bool on_core(int32_t id) { return (frame_cls(id) & 2) != 0; }      // (perf stage 6, step 3: the strikes' timer test, jstrikes.cpp) a text on the core list (C_CORE), as journal.hx tba_jnHas(f, tba_jnCore)
    // (perf stage 6) OUTER USE and THE WALKS UP A RECORD'S PARENTS, above: a record's outer use, in generation g; a kind set by
    // its kinds' string ids (the same set for the same kinds: its number); the nearest record of set's kinds, -1 none, -2 a set
    // it did not make
    int32_t outer_of(int g, int32_t at) const { return gen(g).recs[at].outer; }
    // A set's number lives as long as this Store: battles keep the sets, so the readers keep the numbers in their globals
    // (journal.hx tba_jnEvK, tba_jrWordK); a Store made afresh would let a kept number name another set (the game makes one
    // Store a session, pump.cpp jt_lookup; offline, one an interpreter, and the walks' mirror numbers its own, jstore.py)
    int32_t kind_set(const int32_t *ids, int n);
    // (perf stage 6, step 2: capture's walks) looked, when given: the records looked at up to the one found, it counted, so a
    // walk can ask again from the record found with the count left (PLAN_stage6.md section 7, "Walks up a record's parents").
    // (step 3: the strikes' use, jstrikes.cpp) last, when given: the place of the last record looked at, -1 none, so a walk
    // that finds none knows where its chain ended (the record its use is made from, journal_strikes.hx tba_jsStep0's top)
    int32_t nearest(int g, int32_t at, int32_t set, int32_t d0, int32_t n, int32_t *looked = nullptr, int32_t *last = nullptr) const;

private:
    struct Link { int32_t rec, next; };
    std::vector<std::string> strs;
    std::unordered_map<std::string, int32_t> str_ix;
    std::vector<uint8_t> cls;        // a string's class as a frame (C_*), made when asked; cls_ver tells it from the lists'
    std::vector<uint16_t> cls_v;
    uint16_t cls_ver = 1;
    std::vector<int32_t> fn_ix;      // a string's function (fn_of), -2 not made yet
    std::vector<std::vector<int32_t>> stacks, brackets;
    std::unordered_map<std::string, int32_t> stack_ix, bracket_ix;
    std::vector<int32_t> kind_fn;    // a string id's place in the kinds list, by id (-1 none)
    std::vector<std::string> skip, core;
    Gen cur, prev;
    std::vector<Link> links, prev_links;
    std::vector<int32_t> open, still;
    int32_t lastf = -1;
    int32_t out_kind = -1;                      // (THE BOUNDARY, above)
    int32_t late_s = 0, late_f = -1;            // (THE STORE'S LATEST RECORD, above)
#ifdef JT_TEST
    int32_t late_s0 = 0, late_f0 = -1;          // (the one before it: the test library's planted fault 2, jstore.cpp; build.cmd compiles every source of the test library with JT_TEST and none of lime.dll's, so each library has one layout)
#endif
    int bad_new = BAD_NONE;                     // (A GENERATION GONE BAD, above: the turn not yet asked for)
    int32_t bad_s = 0, bad_lo = 0, bad_hi = 0;
    bool ck_on = false;                         // (the checker, above)
    std::vector<int32_t> ck_pend, ck_at;
    long ck_hand_n = 0, ck_end_n = 0, ck_diffs = 0;
    int ck_rows = 0;
    int32_t k_action, k_invalidate, k_timer, k_fxadd, k_death, s_block, s_reduce, s_invalidate, s_resisted, s_bleed;
    uint8_t frame_cls(int32_t id);
    int32_t fn_kind(int32_t kind) const { return kind >= 0 && kind < (int32_t)kind_fn.size() ? kind_fn[kind] : -1; }
    void cause_walk(const std::vector<int32_t> &fr, int32_t &id, int32_t &ix, int32_t &skip_ix);
    void damage(Rec &r, const Note &n);
    void push_kid(int32_t par, int32_t at);
    // (perf stage 6) OUTER USE: the rule from a record's parent in the current list, and a changed answer carried down
    int32_t k_skill;
    int32_t k_tend;      // (THE TIMERS' ENDS: the kind "timer.end")
    long ck_walk_n = 0;                          // (the checker: records whose old walk's kept answer was compared)
    std::vector<std::vector<int32_t>> ksets;     // (THE WALKS UP A RECORD'S PARENTS: each set's kind ids, sorted)
    std::vector<int32_t> od_todo;
    int32_t outer_rule(int32_t at) const;
    void outer_down(int32_t at);
};
enum { C_SKIP = 1, C_CORE = 2, C_INTERP = 4, C_DAMAGE = 8, C_MADE = 128 };

}  // namespace jt
