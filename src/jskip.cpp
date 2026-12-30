// jskip.cpp - the skip of a hand-off of timers only that owes the readers nothing (jskip.h; perf stage 6, step 5a,
// dev\PLAN_stage6.md section 16.2). Built into lime.dll for the journal's builds (dev, ride) and into the test library.
#include "jskip.h"
#include <string.h>

namespace jk {

const char *const why_text[O_N] = {"none", "not timers only", "a mark (a battle's first records, a load, a lookup, a settings push, an eval)",
    "a family the test reads is not the dll's", "the settings row due", "a card waiting", "a strikes item", "a watched unit's standing changed",
    "the readers' rows list took no push"};

Skip::Skip(jr::Host &h) : H(h) {}

#ifdef JT_TEST
// THE PLANTED FAULTS (the test library only: dev\journal_test\jstore.py, TBA_SKIP_PLANT): a test of the owed tests leaves one
// out, so the proof shows what catches a hand-off skipped that owed the readers (1 the strikes item, 2 the settings row due,
// 4 a watched unit's standing changed, 16 a card waiting: the correctness review of 2026-12-22, SHOULD-FIX 1), or the
// packer puts two of k's numbers in each other's place (8: the architecture review of 2026-12-22, SHOULD-FIX 3; life's
// newest frame's stamp, k[5], and its frame, k[6], since step 5b's step 1 took attachment's and the strikes' newest, k[7]
// and k[9], out of the carry: caught at a hand-off the check would skip with life on at a new frame). build.cmd
// never puts one in lime.dll: a dev build compiled by hand with /DJK_PLANT_PACK has the packer's alone, for a launch's check
static int jk_plant;
#define JK_PLANTED(b) ((jk_plant & (b)) != 0)
#elif defined(JK_PLANT_PACK)
#define JK_PLANTED(b) ((b) == 8)
#else
#define JK_PLANTED(b) false
#endif

void pack(const Carry &c, int32_t out[3])
{
    out[0] = c.nostack; out[1] = c.life_stamp; out[2] = c.life_frame;
    if (JK_PLANTED(8)) { int32_t t = out[1]; out[1] = out[2]; out[2] = t; }
}

// everything carried let go (a load of every reader file: mark)
void Skip::forget()
{
    c = Carry();
    last_frame = INT32_MIN;
}

void Skip::mark(bool full)
{
    marked = true;
    if (full) forget();
}

void Skip::battle() { marked = true; c.mod = c.interp = c.outside = c.nostack = 0; }

// whether a record of the hand-off begins a frame life has not captured (journal_life.hx tba_jlCapture: r.frame against
// tba_jlFrame, the frame of the last record it captured)
bool Skip::new_frame(const Hand &o) const
{
    int32_t f = last_frame;
    for (int i = 0; i < o.n; i++) { if (o.frames[i] != f) return true; f = o.frames[i]; }
    return false;
}

int Skip::owed(const Hand &o, ji::Inputs *in, js::Strikes *st)
{
    int why = O_NONE; watched_now = false;
    if (o.n <= 0 || !o.timers || (o.bits & B_UP) == 0) why = O_KIND;
    else if (marked) why = O_MARK;
    else if (!in || (o.bits & B_INPUTS) == 0 || ((o.bits & B_STRIKES) && !st) || ((o.bits & B_LIFE) && !w_known)) why = O_FAMILY;
    else if ((in->set_due() || (o.bits & B_AGAIN)) && !JK_PLANTED(2)) why = O_SET;
    else if (in->cards_due() && !JK_PLANTED(16)) why = O_CARDS;
    else if (o.bits & B_STRIKES) {
        if (!st->hand(o.at, tmp)) why = O_FAMILY;
        else if (!tmp.empty() && !JK_PLANTED(1)) why = O_STRIKES;
    }
    if (why == O_NONE && (o.bits & B_LIFE) && wk >= 0 && H.keep_size(wk) > 0 && new_frame(o) && !JK_PLANTED(4)) {
        // (journal_life.hx tba_jlFrameCap: each watched unit polled at a new frame, tba_jlPollSt; its standing as polled
        // there, against the one the readers last polled)
        for (int i = 0, n = H.keep_size(wk); i + 1 < n && why == O_NONE; i += 2) {
            std::string was; char now = jr::standing(H, H.keep_at(wk, i));
            if (!now || !H.text_of(H.keep_at(wk, i + 1), was) || was.size() != 1 || was[0] != now) why = O_STANDING;
        }
        watched_now = why == O_NONE;
    }
    if (why != O_KIND) owes[why]++;
    return why;
}

void Skip::skipped(const Hand &o, int mod, int interp, int outside)
{
    skips++; recs += o.n; if (watched_now) watching++;
    c.mod += mod; c.interp += interp; c.outside += outside;
    for (int i = 0; i < o.n; i++) if (o.nostack[i]) c.nostack++;
    if (o.n > 0) {
        if (o.bits & B_LIFE) {      // (the first record of each new frame: the last one is the stamp the skipped polls left in tba_jlTrS)
            int32_t f = last_frame;
            for (int i = 0; i < o.n; i++) if (o.frames[i] != f) { f = o.frames[i]; c.life_stamp = o.stamps[i]; c.life_frame = f; }
        }
        last_frame = o.frames[o.n - 1];
    }
}

Carry Skip::called(const Hand &o)
{
    Carry r = c; c = Carry();
    if (o.n > 0) { marked = false; last_frame = o.frames[o.n - 1]; }
    return r;
}

Carry Skip::shadow(const Hand &o)
{
    int64_t s0 = skips, r0 = recs, w0 = watching;
    skipped(o, 0, 0, 0);
    skips = s0; recs = r0; watching = w0;
    return called(o);
}

void Skip::watched(jr::Obj pairs)
{
    if (wk < 0) wk = H.keep_new();
    if (H.keep_size(wk) > 0) H.keep_clear(wk);      // (an empty kept list is not made again: the game's host makes a list at a clear)
    w_known = false;
    if (!pairs || H.kind(pairs) != jr::V_LIST) return;
    for (int i = 0, n = H.length(pairs); i < n; i++) H.keep_push(wk, H.item(pairs, i));
    w_known = true;
}

void Skip::carry(int32_t out[4])
{
    out[0] = c.mod; out[1] = c.interp; out[2] = c.outside; out[3] = c.nostack;
    c.mod = c.interp = c.outside = c.nostack = 0;
}

}

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py Host.notes and the tools): one Skip on the reads host
// jr_host_new made; the inputs and the strikes the handles ji_new and js_new gave (0 none)
#define JK_API extern "C" __declspec(dllexport)
extern "C" void *ji_inputs(void *h);
extern "C" void *js_strikes(void *h);
namespace { jk::Skip *K(void *k) { return (jk::Skip *)k; } }
JK_API void *jk_new(void *host) { return new jk::Skip(*(jr::Host *)host); }
JK_API void jk_free(void *k) { delete K(k); }
JK_API void jk_mark(void *k, int full) { K(k)->mark(full != 0); }
JK_API void jk_battle(void *k) { K(k)->battle(); }
// a hand-off: n records, their stamps, frames and no-stack marks, every one a timer or not, the first one's place, the code
JK_API int jk_owed(void *k, int n, const int32_t *stamps, const int32_t *frames, const uint8_t *nostack, int timers, int at, int bits, void *ji, void *js)
{
    jk::Hand o; o.n = n; o.stamps = stamps; o.frames = frames; o.nostack = nostack; o.timers = timers != 0; o.at = at; o.bits = bits;
    try { return K(k)->owed(o, ji ? (ji::Inputs *)ji_inputs(ji) : nullptr, js ? (js::Strikes *)js_strikes(js) : nullptr); }
    catch (...) { return -1; }
}
JK_API void jk_skipped(void *k, int n, const int32_t *stamps, const int32_t *frames, const uint8_t *nostack, int bits, int mod, int interp, int outside)
{
    jk::Hand o; o.n = n; o.stamps = stamps; o.frames = frames; o.nostack = nostack; o.bits = bits;
    K(k)->skipped(o, mod, interp, outside);
}
// a call: out h.mod, h.interp and h.outside carried, then k[4] to k[6] as the one packer writes them (jk::pack)
static void jk_out(const jk::Carry &c, int32_t *out) { out[0] = c.mod; out[1] = c.interp; out[2] = c.outside; jk::pack(c, out + 3); }
JK_API void jk_called(void *k, int n, const int32_t *frames, int32_t *out)
{
    jk::Hand o; o.n = n; o.frames = frames;
    jk_out(K(k)->called(o), out);
}
// the check's call of a hand-off it would have skipped (Skip::shadow): out as jk_called's
JK_API void jk_shadow(void *k, int n, const int32_t *stamps, const int32_t *frames, const uint8_t *nostack, int bits, int32_t *out)
{
    jk::Hand o; o.n = n; o.stamps = stamps; o.frames = frames; o.nostack = nostack; o.bits = bits;
    jk_out(K(k)->shadow(o), out);
}
JK_API void jk_watched(void *k, intptr_t pairs) { K(k)->watched((jr::Obj)pairs); }
JK_API void jk_carry(void *k, int32_t *out) { K(k)->carry(out); }
// the counts: 0 skips, 1 records, 2 the check's would-skip calls, 3 skips at a new frame with life watching a unit, 10 + a
// reason the hand-offs that owed for it
JK_API long long jk_count(void *k, int which) { jk::Skip *s = K(k); return which == 0 ? s->skips : which == 1 ? s->recs : which == 2 ? s->check_would : which == 3 ? s->watching : which >= 10 && which < 10 + jk::O_N ? s->owes[which - 10] : -1; }
JK_API void jk_check_would(void *k) { K(k)->check_would++; }
JK_API void jk_owe(void *k, int why) { if (why > 0 && why < jk::O_N) K(k)->owes[why]++; }      // (the host's own reason: O_ROWS)
JK_API void jk_plant_set(int bits) { jk::jk_plant = bits; }      // (THE PLANTED FAULTS, above)
#endif
