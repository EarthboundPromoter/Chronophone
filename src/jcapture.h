// jcapture.h - capture-values' and capture-words' passes and walks in the dll (perf stage 6, step 2: dev\PLAN_stage6.md
// section 13).
//
// The two hand-offs that bring the frame's records in before the cards and the rows (journal.hx tba_cvFrame, CAPTURE-VALUES;
// journal_capwords.hx tba_jrwFrame) read the game, and that stays theirs. What is here is the part that reads only the
// record store: which of the frame's records each of them works on, the tree writes they decide (capture-values' snapshot
// ties; capture-words' root moves after a take is paired), and their walks through the store (a delayed push's timer, a
// word's take and push, an add's fx.remove kids and the frame's records that change its count, a form change's skill
// records). So neither hand-off touches a record it does nothing with: timers above all, which the timer boundary will take
// out of the readers' list (PLAN_stage6.md section 7, step 5). Nothing here reads the game, and the same source builds into
// lime.dll (dev, ride) and the test library (build.cmd test). A release compiles none of it.
//
// Its answers (jnat.h) are lists, every number an Int: k is a record's place in the hand-off's kept list, a stamp 0 none.
// The readers' own passes make the same answers in script (journal.hx tba_cvAns0, journal_capwords.hx tba_jrwAns0: the way
// back, when the dll gives none), and one function reads each (journal.hx tba_cvEach, journal_capwords.hx tba_jrwEach).
//   values(): t; t snapshot ties (k, the note's stamp, root), in kept order; then each capture-values record's k, in kept
//     order.
//   words(), first (no takes given): n, more; n loop-1 items in kept order, each its class first: a push 0, k; a delayed push
//     1, k, the stamp of its timer's parent (0 none); a take 2, k. Then, when more is 1, loop 2's items. more is 0 when the
//     frame has a take: loop 2's walks go through a take's parent, which the readers' pairing sets, so they ask again after it.
//   words(), again (the takes whose root the pairing moved, as take stamp, new root pairs): r; r root moves (k, root); then
//     loop 2's items.
//   Loop 2's items, in kept order: a word 0, k, its take's stamp (0 none), 1 if a push was found (else 0); a picture 1, k;
//     an add 2, k, m, its m fx.remove kids' stamps, q, the q places in kept of the frame's records from it on that can change
//     its count; a number 3, k; a member.add 4, k, m (-1: its first frame is not a form change), m skill stamps.
// An answer with nothing in it is empty (the host's one empty list).
#pragma once
#include "jstore.h"
#include "jnat.h"

namespace cp {

class Capture {
public:
    explicit Capture(jt::Store &s);
    // the readers' tables (journal.hx tba_cpTables, in the order T_* gives), as the store's string ids, flat: table t is the
    // next lens[t] ids. Handed over each time the readers load. false (not T_N tables): the passes decline every call until
    // tables they can read are given
    enum { T_CV, T_POP, T_SNAP, T_PUSH, T_LATE, T_WORD, T_PIC, T_ADD, T_NUM, T_MEMBER, T_REMOVE, T_COUNT, T_SKILL, T_FORMFN, T_N };
    bool tables(const int32_t *ids, const int32_t *lens, int ntab);
    // a hand-off's kept records, as places in the store's current list, in the hand-off's order. out is cleared, and left
    // empty when there is nothing to do. false: no tables yet, or a place the store does not hold; nothing given, and the
    // readers run their own code
    bool values(const int32_t *kept, int n, jt::Answer &out);
    // tk: the takes paired whose root moved, flat (stamp, new root), ntk numbers; second: the ask after the pairing (tk given,
    // maybe empty), else the first
    bool words(const int32_t *kept, int n, const int32_t *tk, int ntk, bool second, jt::Answer &out);

private:
    jt::Store &S;
    bool ready = false;
    std::vector<uint16_t> kcls;      // the kinds' tables by string id: bit t for table t (T_CV to T_SKILL)
    bool in(int32_t kind, int t) const { return kind >= 0 && kind < (int32_t)kcls.size() && ((kcls[(size_t)kind] >> t) & 1) != 0; }
    std::vector<int32_t> formfn;     // the form change's functions (T_FORMFN)
    int32_t set_pop = -1, set_push = -1, set_skill = -1;      // the walks' kind sets (Store::kind_set), from the tables
    std::vector<int32_t> ov_at, ov_root;      // values(): the records tied so far in this answer, and their roots
    std::vector<int32_t> act;                  // words(): the takes passed so far in kept order, flat (stamp, new root)
    std::vector<int32_t> scr;                  // an answer's part made before its count is known
    bool held(const int32_t *kept, int n) const;
    void loop2(const int32_t *kept, int n, jt::Answer &out);
};

}  // namespace cp
