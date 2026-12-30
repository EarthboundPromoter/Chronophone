// jattach.h - attachment's solver in the dll (perf stage 6, dev\PLAN_stage6.md sections 2 to 6).
//
// The search journal_attach.hx makes for each state record's anchor (THE STEP, THE SHARED INVOCATION, THE RULES there):
// a step's records tracked against the stack as last seen, rule A from the call numbers, rules B, C and D from the tree,
// the timers' rule A (rule C) and the root's first skill, each kept per battle. It reads only the record store (jstore.h),
// the readers' own tables (tables(), handed over with the readers), and, for rule A's ties and the unit rule, a record's
// unit as the journal's row names it (its `who`), read through the one host every native family reads the game through
// (jreads.h Host: the record by its place in the call's list, its who field; in the game pump.cpp's, offline
// dev\journal_test\jstore.py's; the shared game reads, part A1, replaced the Who callback). Nothing else reads the game, and the same
// source builds into lime.dll (dev, ride) and the test library (build.cmd test). A release compiles none of it.
//
// What it gives back (jnat.h) is the list journal_attach.hx applies (tba_jaApply, reading it with tba_jaEach), already in
// the readers' shape, in the order the scripted search makes it:
//   the counts: rule A none in a step with an event, steps tracked, their records, steps over 300 whose frames are not
//     written (tba_jaN's below, steps, tracked, big), four Ints;
//   then items, each step's frames before its anchors:
//   0, k (the record's stamp: perf stage 6, step 5b, THE BOUNDARY; its place in the kept list before), n, n function names (store texts), their lines joined with ","
//     (a made text): the record's frames from its lowest index up, its own frame left out (tba_jaFrames: the inputs fn, ln);
//   1, k, the rule ("A" to "D"), the anchor's stamp (0 none), rule A's function ("" none), its index (-1 none), u, u stamps
//     (the unit rule), the answer's key ("", "aa", "ac").
// The row text, the inputs' ids and the counts' keys stay the script's, so their bytes cannot drift. The scripted search
// stays as the way back (tba_jaBatch0), and the replays run it unless TBA_NATIVE names attach.
#pragma once
#include "jstore.h"
#include "jnat.h"
namespace jr { struct Host; }      // (jreads.h: the one host for game reads)

namespace ja {

static const int32_t NO_IN = INT32_MIN;      // a replay's answer not given (the inputs aa, ac)
static const int32_t UNSET = INT32_MIN;      // an answer not asked yet (the script's null)

class Solver {
public:
    explicit Solver(jt::Store &s);
    // the readers' tables, as the store's string ids (journal_attach.hx tba_jaTables: tba_jaStateKinds, tba_jaEventKinds,
    // tba_jaParentKinds, tba_jaHookKinds, tba_jaHookFns, [tba_jaTimerK] and [tba_jaSkillK], in this order), flat: table t
    // is the next lens[t] ids. Handed over each time the readers load. false (not T_N tables, the two hook lists of
    // different lengths, or the timer's or the skill's table not one kind): the solver declines every call until tables
    // it can read are given
    enum { T_STATE, T_EVENT, T_PARENT, T_HOOKK, T_HOOKF, T_TIMER, T_SKILL, T_N };
    bool tables(const int32_t *ids, const int32_t *lens, int ntab);
    // a hand-off's kept records, as places in the store's current list, in the hand-off's order. dev: the dev build (frames
    // as inputs, tba_jnDev); aa, ac: the replay's answers by kept index (NO_IN none), null in the game. out is cleared, and
    // left empty when no record is a state record. false: no tables yet, or a record the search cannot read as the script
    // would (a depth below 0), nothing given, and the battle's answers kept here forgotten; the host then runs the scripted
    // search
    bool batch(const int32_t *kept, int n, bool dev, const int32_t *aa, const int32_t *ac, jr::Host &host, jt::Answer &out);
    // every answer kept for the battle forgotten (after a fault: the next call starts the battle's answers afresh)
    void reset() { first0 = INT32_MIN; }

private:
    jt::Store &S;
    enum { R_A = 0, R_B, R_C, R_D };      // the rules, and the answer's keys: none, aa, ac
    enum { K_NONE = 0, K_AA, K_AC };
    int32_t rule_sid[4], key_sid[3];      // their texts, as the readers have them ("A" to "D"; "", "aa", "ac")
    // the kinds, by string id: K_STATE, K_EVENT, and each kind's hooked function (tba_jaHookFn), 0 for "". (The parent kinds
    // are only walked to: their kind set, below.) ready: tables given
    enum { K_STATE = 1, K_EVENT = 2 };
    std::vector<uint8_t> kcls;
    std::vector<int32_t> hookfn;
    bool ready = false;
    int32_t k_timer = -1, k_skill = -1;      // the kinds the search names (tables(): T_TIMER, T_SKILL)
    // the state kinds and the parent kinds as the store's kind sets (Store::kind_set), for its walks up a record's parents
    int32_t set_state = -1, set_parent = -1;
    uint8_t cls(int32_t kind) const { return kind >= 0 && kind < (int32_t)kcls.size() ? kcls[kind] : 0; }
    int32_t hook(int32_t kind) const { return kind >= 0 && kind < (int32_t)hookfn.size() ? hookfn[kind] : 0; }
    // a frame's line (the text after its first ":", as Std.parseInt reads it; -1 none), kept by the frame's string id
    std::vector<int32_t> lines;
    int32_t line_of(int32_t frame);
    // the battle, told by its first record's stamp; by place, a timer's rule A (tm.jaA, UNSET not asked) and the root's
    // first skill (pfSkAt, pfSk: UNSET not asked, -1 none found)
    int32_t first0 = INT32_MIN;
    std::vector<int32_t> tmA, skAt, sk;
    void battle_check();
    // this call's units, by place, each read once (who_g: the call it was read in), through the host: a record's `who` as a
    // string id of the store, 0 for "" or none (no unit)
    jr::Host *hh = nullptr;
    std::vector<int32_t> who_v; std::vector<uint32_t> who_g; uint32_t call = 0; std::string who_t;
    int32_t unit(int32_t at);
    // ONE SOLVE (tba_jaSolve): the step's records by place (s); for each, its lowest index (lo) and its frames' functions,
    // lines and call numbers from there up to its own frame (off, len into fnv, lnv, idv); trk: call numbers made (jaId);
    // sa: an event's state record above it (jaSa); rA, rAf, rAi: rule A's answer (jaA, jaAf, jaAi; rA UNSET not asked)
    std::vector<int32_t> s, lo, off, len, sa, rA, rAf, rAi;
    std::vector<uint8_t> trk;
    std::vector<int32_t> fnv, lnv, idv;
    // the step's stack as last seen (tba_pfStep's st: f, l, id, raw, rl; stop its top), and the call numbers made (seq)
    std::vector<int32_t> F, L, I, SR, SN; int32_t stop = 0, seq = 0;
    // byId: the events under each call number, as lists linked in the order the script fills its own (head and tail by
    // number, link and the event's place in s)
    std::vector<int32_t> head, tail, link, linkev;
    std::vector<int32_t> cs;
    // the hand-off's steps (tba_jaBatch's keys and steps) and one step's records saved for its anchors (a timer's search in
    // an anchor makes a solve of its own)
    struct Key { int32_t t, id, frame; bool operator==(const Key &o) const { return t == o.t && id == o.id && frame == o.frame; } };
    Key key_of(int32_t at) const { const jt::Rec &r = S.rec(at); return r.tlink != 0 ? Key{1, r.tlink, r.frame} : Key{0, r.root, r.frame}; }
    std::vector<Key> keys;
    std::vector<int32_t> stepk;      // each kept record's step, as its place in keys (-1 none)
    std::vector<int32_t> oS, oK, oA, oAf, oAi, evs;
    void solve(int32_t tm, bool stepT, bool dev, const int32_t *kix, jt::Answer *out);
    void step(size_t x);
    void parse(size_t x);
    int32_t id(size_t x, int32_t i) const { return idv[off[x] + i - lo[x]]; }
    bool inside(size_t e, size_t t) const;
    int32_t parent_of(int32_t at) const { int32_t p = S.rec(at).parent; return p != 0 ? S.find(p) : -1; }
    int32_t state_above(int32_t at) const;
    bool under(int32_t t, int32_t x) const;
    bool may(size_t e, size_t t) const;
    int32_t pick(size_t t);
    void rule_a(size_t t);
    // the rules from the tree: B, the root's first skill, a timer's rule A
    int32_t rule_b(int32_t at) const;
    int32_t root_skill(int32_t rt);
    int32_t timer_a(int32_t tm);
    int32_t lower(int32_t stamp) const;      // where the scripts' halving search for a stamp ends
    void anchor(size_t t, const int32_t *aa, const int32_t *ac, jt::Answer &out);
};

}  // namespace ja
