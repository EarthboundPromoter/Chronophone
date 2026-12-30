// jskip.h - the skip of a hand-off of timers only that owes the readers nothing (perf stage 6, step 5a: dev\PLAN_stage6.md
// section 16.2).
//
// A hand-off whose kept records are all timers, and that owes the readers nothing, does not call journal.hx tba_jnHanded.
// The records stay in the readers' list and their parents' kids lists, as at any hand-off; what the readers would have done
// for them is done by the dll (the fields tba_jnLook gives a timer, the jn_rec rows: pump.cpp jt_hand, jstore.py Host.notes)
// or carried here to the next hand-off that calls the readers, or to the battle's health row:
//   - the health counts (h.mod, h.interp, h.outside, h.nostack): carried, handed in the next call's k, or asked by
//     tba_jnHealth (tba_jtCarry) when a battle ends before one;
//   - (step 5b's step 1, dev\PLAN_stage6.md section 16.3) not the newest: attachment's frame and the strikes' newest stamp are
//     the store's latest record (jstore.h THE STORE'S LATEST RECORD), which a skipped hand-off's records are in, asked at the
//     readers' reads (journal_strikes.hx tba_jsNewest). 5a carried them here, each with the
//     skip's number (the readers' tba_jaLoadSeq and t.sq), handed in k[7] to k[10] and asked through tba_jtSkipNew;
//   - life's frame capture (journal_life.hx tba_jlFrameCap): the first stamp and the frame of the newest frame skipped with
//     life on, handed in the next call's k (each watched unit's tba_jlTrS, and tba_jlFrame, as the skipped polls set them).
// A hand-off owes the readers (owed(): the first reason, O_*) when it is not timers only; when the marks say so (the first
// hand-off with records after a battle change, a reader load, a lookup of the switches, a settings push, an eval: each until
// a hand-off with records calls); when a family the test reads is not the dll's (the inputs; the strikes while on; life's
// watched units while life is on); when the battle's settings row is due (the inputs' set_due, or tba_jrSetAgain: a bit of
// tba_jnPre's answer); when a card waits (the take flushes every frame, so only the pump's events and keys leave one); when
// the strikes' answer for its records has any item (a class 2 or 3 timer); or, at a new frame with life on, when a watched
// unit's standing is not the one life last polled (read through the host: jreads.h F_DEAD, F_DOWNED).
//
// One copy, built into lime.dll (dev, ride: pump.cpp) and the test library (build.cmd test: dev\journal_test\jstore.py,
// through the jk_* functions at the end of jskip.cpp). A release compiles none of it.
#pragma once
#include <stdint.h>
#include <string>
#include <vector>
#include "jstore.h"
#include "jnat.h"
#include "jinputs.h"
#include "jstrikes.h"
#include "jreads.h"

namespace jk {

// tba_jnPre's code (journal.hx): 1 a battle up, 2 the strikes on, 4 life on, 8 the inputs the dll's, 16 the settings to hand
// again (tba_jrSetAgain)
enum { B_UP = 1, B_STRIKES = 2, B_LIFE = 4, B_INPUTS = 8, B_AGAIN = 16 };
// why a hand-off owes the readers (O_NONE: it does not); O_ROWS is the host's (the readers' rows list took no push)
enum Why { O_NONE = 0, O_KIND, O_MARK, O_FAMILY, O_SET, O_CARDS, O_STRIKES, O_STANDING, O_ROWS, O_N };
extern const char *const why_text[O_N];

// a hand-off as the dll knows it once its records are added: each kept record's stamp, frame, and whether its note was
// marked no stack (flags & 2); the first one's place in the list; whether every one is a timer
struct Hand {
    int n = 0; bool timers = false; int32_t at = -1; int bits = 0;
    const int32_t *stamps = nullptr, *frames = nullptr; const uint8_t *nostack = nullptr;
};
// what a call hands the readers (the next call's k[4] to k[6], tba_jnHanded): the carried no-stack count, and life's newest
// frame skipped (its first record's stamp and the frame; stamp 0 none). h.mod, h.interp and h.outside are added to k[1] to
// k[3]. (step 5b's step 1: attachment's newest frame and the strikes' newest stamp, with their skips' numbers, k[7] to
// k[10], left the carry for the store's latest record; the check's rows moved from k[11] to k[7])
struct Carry { int32_t mod = 0, interp = 0, outside = 0, nostack = 0, life_stamp = 0, life_frame = 0; };
// THE ONE PACKER (the architecture review of 2026-12-22, SHOULD-FIX 3): k[4] to k[6] in their order (journal.hx
// tba_jnHanded reads them), for the game's host (pump.cpp jt_hand) and the test library's (jk_called, jk_shadow) alike
void pack(const Carry &c, int32_t out[3]);

class Skip {
public:
    explicit Skip(jr::Host &h);
    // a mark: the next hand-off with records calls the readers. full, a load of every reader file (every table the carry
    // is for made afresh: the health table and life's table): all of it let go. A load of one file keeps it: the files not
    // loaded keep their tables, and life's own load is told by its battle's table (tba_jlBN)
    void mark(bool full);
    // tba_jtBattle (a battle begins or ends): a mark, the counts let go (the readers' health table is made afresh; the
    // health row has already asked for them, tba_jtCarry). Life's stays: its table is its battle's, and the readers take
    // the newest frame only into their battle's table
    void battle();
    // why the hand-off owes the readers, O_NONE none. in: the inputs (null: not the dll's); st: the strikes (null: none)
    int owed(const Hand &o, ji::Inputs *in, js::Strikes *st);
    // a hand-off skipped: its counts carried, life's newest frame kept
    void skipped(const Hand &o, int mod, int interp, int outside);
    // a hand-off that calls the readers: what it hands them (then let go). n > 0 (records kept) ends the marks
    Carry called(const Hand &o);
    // THE SHADOW CARRY (the check, TBA_NATIVE_CHECK=1: the architecture review of 2026-12-22, SHOULD-FIX 3): a hand-off the
    // dll would have skipped, called anyway. What skipped() would have carried for it, and called() then handed: the
    // readers compare it with what they set themselves (journal.hx tba_jnSkipCheck) and apply none of it. Not a skip: no
    // count moves, and nothing stays carried. Its counts (h.mod, h.interp, h.outside) are not carried: the host adds the
    // hand-off's own to k[1] to k[3], as at any call
    Carry shadow(const Hand &o);
    // tba_jnHanded's answer: life's watched units and the standing each was last polled at, [unit, "d" or "x", ...]; null
    // (life off, or not the readers' answer) forgets them
    void watched(jr::Obj pairs);
    // tba_jtCarry (the health row): the counts carried, then let go
    void carry(int32_t out[4]);
    // the counts (pump_hist, TBA_JSTORE_STATS): hand-offs skipped, their records, and each reason a timers-only hand-off owed
    int64_t skips = 0, recs = 0, owes[O_N] = {0};
    int64_t check_would = 0;      // (the check: a hand-off the dll would have skipped, called with its rows to compare)
    int64_t watching = 0;         // (hand-offs skipped at a new frame while life watched a unit: their polls, the standing read here)
    bool watched_now = false;     // (the last owed() read a watched unit's standing: skipped() counts it)

private:
    jr::Host &H;
    bool marked = true;
    Carry c;
    int32_t last_frame = INT32_MIN;      // the frame of the last record handed off, called or skipped (life's new frame)
    int wk = -1; bool w_known = false;   // the watched units' kept list (host), and whether the readers gave it since a mark
    jt::Answer tmp;
    bool new_frame(const Hand &o) const;
    void forget();
};

}
