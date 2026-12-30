// jstrikes.h - the strikes' passes and walks in the dll (perf stage 6, step 3: dev\PLAN_stage6.md section 15).
//
// The strikes from the journal (journal_strikes.hx) take each record of a hand-off into their table (tba_jsHandRec). Three of
// the questions that asks read only the record store, and are here: a record's use (its nearest step on its chain of
// parents, a skill, a finish, a turn's start or end, else the record its chain ends at: tba_jsUseOf's walk, through
// Store::nearest), whether a timer is one a use may wait for (tba_jsCand: its first function off the skip list against the
// readers' tables, and not restarted from a timer of the same function), and which such timer a record's timer link fires
// (tba_jsFired's timer). The rest stays the readers': the waits (tba_jsCounted, which follows tba_jsWaitLand and
// tba_jsWaitOther), every read of a record's inputs and of the cards (tba_jsDrawn, the hits' table), the use objects and
// every write to them. So nothing here reads the game or a recorded setting, and the same source builds into lime.dll (dev,
// ride) and the test library (build.cmd test). A release compiles none of it.
//
// Its answers (jnat.h) are lists of Ints, a stamp 0 none:
//   hand(at): for the records of the current list from place at to its end (a hand-off's records are the list's last), one
//     item for each record the table takes, in list order, five numbers each: k (the record's stamp: perf stage 6, step 5b, THE BOUNDARY; its place less at before), its class, the
//     stamp of the record its use is made from (0 none), the stamp of the timer its timer link fires (0 none), and x:
//       0 a number drawn (use 0, fired 0, x 0);
//       1 an action;
//       2 a timer a use may wait for, x 1 when it is a hit's landing (tba_jsLand), else 0;
//       3 a timer that is not, whose timer link fires one (use 0, x 0);
//       4 a turn's start;
//       5 a skill, x the stamp of the record its parent's use is made from (0: no parent in the list);
//       6 any other record.
//     A timer that is not one a use may wait for and fires none has no item. Nothing in the range: an empty answer.
//   use(g, at): the stamp of the record a record's use is made from (tba_jsUseOf), in generation g (jt::Store::gen).
// The readers' own code makes the same answers (journal_strikes.hx tba_jsAns0 and tba_jsStep0, the way back, when the dll
// gives none), and one function reads the hand-off's (tba_jsHandRec, which hands each item's values to tba_jsRec).
//
// (perf/strikes-capture, 2026-12-23: dev\PLAN_stage6.md 14.4, "After A2") THE STRIKES' CAPTURE. What tba_jsCapture reads of
// the game at each record handed (its unit's, its Damage's and its action's fields, the ids of its unit and Damage) and what
// tba_jsNumber reads of a number with no journal note are here too, through the shared game reads (jreads.h: the host for
// every game read, the reads family for every id), so this part reads the game, though only through the host, and builds
// into the test library as the rest does. It asks the ids in the readers' order, at the record (never folded into the
// hand-off's answer: 14.4), and with the strikes' check in place only looks (Reads::looking), writing nothing:
//   cap(R, H, I, r, pairs): a record's inputs (tba_jsCapAns0), written into the inputs I in the readers' order; with the
//     check, nothing written and out its writes, each key then its value's text (as Std.string gives it, cleaned where the
//     inputs write it), for the check to compare with the readers' own;
//   num(R, H, o, pairs): a number's reads (tba_jsNumAns0): its Damage's id (a look), its unit's id ("" none for either), its
//     type's text, then 1 when it has a unit that is no dummy, else 0.
// The keys and the texts it compares are the readers' (T_CAP): it names none.
#pragma once
#include "jstore.h"
#include "jnat.h"
#include "jreads.h"

namespace js {

class Strikes {
public:
    explicit Strikes(jt::Store &s);
    // the readers' tables (journal_strikes.hx tba_jsTables, in the order T_* gives), as the store's string ids, flat: table t
    // is the next lens[t] ids. Handed over each time the readers load. false (not T_N tables): every call is declined until
    // tables it can read are given. The kinds: a step, a number drawn, an action, a timer, a turn's start, a skill. The
    // timer's function: a hit's landing (whole), the content (a prefix), then what is not the content's own: the figures and
    // pictures, the sounds, other prefixes, texts inside it, its ends. The battle's core is the store's own list (journal.hx
    // tba_jnCore, which the store is handed at every lookup: Store::on_core), not a table of these (the architecture review of
    // 2026-12-21, SHOULD-FIX 1)
    // (perf/strikes-capture) T_CAP, the capture's words (tba_jsCapK, CK_* order): the inputs' keys (u, d, ty, sg, wb), then the
    // text of an action's type that makes it a hit, and a flag's value
    enum { T_STEP, T_DRAWN, T_ACTION, T_TIMER, T_TURN, T_SKILL, T_LAND, T_CONTENT, T_VISUAL, T_SOUND, T_NOTFROM, T_NOTIN, T_NOTEND, T_CAP, T_N };
    enum { CK_U, CK_D, CK_TY, CK_SG, CK_WB, CK_HIT, CK_ONE, CK_N };
    bool tables(const int32_t *ids, const int32_t *lens, int ntab);
    // a hand-off's answer: the records of the current list from place at to its end. out is cleared, and left empty when there
    // is nothing to take. false: no tables yet, or a place the store does not hold; nothing given, and the readers run their
    // own code
    bool hand(int32_t at, jt::Answer &out);
    // a record's use: the stamp of the record it is made from. false: no tables yet, or a place the store does not hold
    bool use(int g, int32_t at, int32_t &stamp);
    // (perf/strikes-capture) a record's capture and a number's reads (above). false: declined (no tables yet; r or o no object;
    // r's stamp no whole number), nothing asked or written. A fault throws (an id's ask: jr::Fault; the game's) and writes no
    // input: every read is made, and every id asked, before the first input is written. (An id asked unchecked before the
    // fault keeps its number and cards, which the readers' own ask, the way back, then finds again)
    bool cap(jr::Reads &R, jr::Host &H, ji::Inputs &I, jr::Obj r, jr::Obj pairs, jt::Answer &out);
    bool num(jr::Reads &R, jr::Host &H, jr::Obj o, jr::Obj pairs, jt::Answer &out);

private:
    jt::Store &S;
    bool ready = false;
    std::vector<uint8_t> kcls;      // the kinds' tables by string id: bit t for table t (T_DRAWN to T_SKILL)
    bool in(int32_t kind, int t) const { return kind >= 0 && kind < (int32_t)kcls.size() && ((kcls[(size_t)kind] >> t) & 1) != 0; }
    int32_t set_step = -1;          // the steps' kind set (Store::kind_set)
    std::vector<std::vector<std::string>> fx;      // the function's tables as texts (T_LAND to T_NOTEND)
    std::vector<std::string> kx[3];                // (the capture) the kinds it reads, as texts: an action's, a skill's, a number drawn's
    std::string ck[CK_N]; int32_t ckid[CK_N] = {};   // (the capture) its words, as texts and as the store's string ids
    std::string kt_, tx_, ty_, u_, d_, v_;         // (reused, so a call makes no heap text once they have grown)
    int kind_of(const std::string &k) const;       // 1 an action, 2 a skill, 3 a number drawn, 0 none of them
    std::vector<uint16_t> fcls, fver;               // a function's tests by string id, made when asked (fver against ver)
    uint16_t ver = 1;
    uint16_t fn_cls(int32_t id);
    int32_t first_fn(int32_t at);
    int cand(int32_t at);
    int32_t use_at(int g, int32_t at) const;
};

}  // namespace js
