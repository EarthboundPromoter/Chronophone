// jstrikes.cpp - the strikes' passes and walks in the dll (jstrikes.h; perf stage 6, step 3: dev\PLAN_stage6.md section 15).
// Built into lime.dll for the journal's builds (dev, ride) and into the test library (build.cmd test) beside the record store
// (jstore.cpp), so they share one Store. A release compiles none of it, as it compiles none of the journal.
//
// Each part below is the readers' own code its comment names (journal_strikes.hx tba_jsAns0, tba_jsCand, tba_jsStep0), with
// the same records in the same order and the same answers: the script's record fields are the store's (kind, the tree's
// parent as the readers tie it, the timer link, the frames), and its walks through tba_jnFind are walks through the store,
// where a chain ends at a parent the list does not hold, as tba_jnFind gives null. The readers' walk stops at a record whose
// use it has kept (jsU), or whose walk it has kept (jsS): that is what its own walk would find, since a record's place in
// the tree is settled before the strikes take it (capture's ties come earlier in the hand-off), so the walk here keeps
// nothing. Neither walk has a bound but the list's length, a guard against a cycle only, as the walk before step 3 had in
// effect none (the correctness review of 2026-12-21, SHOULD-FIX 1: his rule "same event, same lines, always", as for
// delivery's outer use, STATE section 4). Nothing here allocates per record once its vectors
// have grown to a hand-off's needs. A record the table takes nothing from (a timer no use may wait for, whose link fires
// none) is walked by neither.
//
// It names no kind and no function: the readers' tables (journal_strikes.hx tba_jsTables, which their own code uses too) are
// handed over each time the readers load (tables(): pump.cpp nat_lookup in the game, jstore.py's strikes family offline), so
// an edit to a table reaches both.
//
// (perf/strikes-capture, 2026-12-23) THE STRIKES' CAPTURE (cap, num, at the end) reads the game, through the shared game
// reads' host alone (jreads.h), and asks its ids through the reads family, as journal_strikes.hx tba_jsCapAns0 and
// tba_jsNumAns0 read and ask them; the rest of this file still reads only the store.
#include "jstrikes.h"

namespace js {

namespace {
bool starts(const std::string &s, const std::string &p) { return s.size() >= p.size() && s.compare(0, p.size(), p) == 0; }
bool ends(const std::string &s, const std::string &p) { return s.size() >= p.size() && s.compare(s.size() - p.size(), p.size(), p) == 0; }
}

Strikes::Strikes(jt::Store &st) : S(st) {}
bool Strikes::tables(const int32_t *ids, const int32_t *lens, int ntab)
{
    kcls.clear(); fx.clear(); for (auto &k : kx) k.clear(); ready = false;
    if (++ver == 0) { ver = 1; fver.assign(fver.size(), 0); }      // (every function's tests made again)
    if (ntab != T_N) return false;
    const int32_t *t[T_N]; int n[T_N];
    for (int i = 0, at = 0; i < T_N; i++) { n[i] = lens[i] < 0 ? 0 : lens[i]; t[i] = ids + at; at += n[i]; }
    if (n[T_CAP] != CK_N) return false;      // (the capture's words, each a text: CK_* order)
    for (int i = 0; i < CK_N; i++) { if (t[T_CAP][i] < 0) return false; ckid[i] = t[T_CAP][i]; ck[i] = S.text(ckid[i]); }
    const int kc[3] = {T_ACTION, T_SKILL, T_DRAWN};
    for (int j = 0; j < 3; j++) for (int i = 0; i < n[kc[j]]; i++) if (t[kc[j]][i] >= 0) kx[j].push_back(S.text(t[kc[j]][i]));
    for (int c = T_DRAWN; c <= T_SKILL; c++)
        for (int i = 0; i < n[c]; i++) {
            int32_t id = t[c][i]; if (id < 0) continue;
            if (id >= (int32_t)kcls.size()) kcls.resize((size_t)id + 1, 0);
            kcls[(size_t)id] |= (uint8_t)(1u << c);
        }
    set_step = S.kind_set(t[T_STEP], n[T_STEP]);
    for (int c = T_LAND; c <= T_NOTEND; c++) { fx.emplace_back(); for (int i = 0; i < n[c]; i++) fx.back().push_back(t[c][i] >= 0 ? S.text(t[c][i]) : std::string()); }
    ready = true;
    return true;
}

// ---- A TIMER A USE MAY WAIT FOR (journal_strikes.hx tba_jsCand). Its function: the first frame's off the skip list, as the
// store found it at the add (the readers' r.fs; "" none). A hit's landing (T_LAND, the whole function), or the content's own
// code (a T_CONTENT prefix) that is none of the battle's core (the store's core list, Store::on_core, as it tells a frame's
// class: journal.hx tba_jnCore), the figures and pictures, the sounds (T_VISUAL, T_SOUND, T_NOTFROM: prefixes), a picture
// class's or the battle AI's (T_NOTIN: inside it) or an animation (T_NOTEND: its end); and not started from a timer of the
// same function (a timer restarted in its own firing). -1 not one, 0 one, 1 one that is a hit's landing
uint16_t Strikes::fn_cls(int32_t id)
{
    if (id < 0) return 0;
    if ((size_t)id >= fcls.size()) { fcls.resize((size_t)id + 1, 0); fver.resize((size_t)id + 1, 0); }
    if (fver[(size_t)id] != ver) {
        const std::string &f = S.text(id); uint16_t c = 0;
        for (int tb = T_LAND; tb <= T_NOTEND; tb++)
            for (const std::string &e : fx[(size_t)(tb - T_LAND)]) {
                bool hit = tb == T_LAND ? f == e : (tb == T_NOTIN ? f.find(e) != std::string::npos : (tb == T_NOTEND ? ends(f, e) : starts(f, e)));
                if (hit) { c |= (uint16_t)(1u << (tb - T_LAND)); break; }
            }
        fcls[(size_t)id] = c; fver[(size_t)id] = ver;
    }
    return fcls[(size_t)id];
}
int32_t Strikes::first_fn(int32_t at)
{
    for (int32_t f : S.frames(S.rec(at).stack)) if (!S.on_skip(f)) return S.fn_of(f);
    return 0;
}
int Strikes::cand(int32_t at)
{
    int32_t f = first_fn(at); uint16_t c = fn_cls(f);
    auto has = [&](int t) { return (c >> (t - T_LAND)) & 1; };
    bool land = has(T_LAND) != 0;
    bool ok = land || (has(T_CONTENT) && !S.on_core(f) && !has(T_VISUAL) && !has(T_SOUND) && !has(T_NOTFROM) && !has(T_NOTIN) && !has(T_NOTEND));
    int32_t tl = S.rec(at).tlink;
    if (ok && tl != 0) { int32_t q = S.find(tl); if (q >= 0 && in(S.rec(q).kind, T_TIMER) && first_fn(q) == f) ok = false; }
    return ok ? (land ? 1 : 0) : -1;
}

// ---- A RECORD'S USE (journal_strikes.hx tba_jsStep0, tba_jsUseOf's walk): the nearest step on its chain, itself first;
// none, the last record looked at (the chain's end). At most the generation's records are looked at (the kept-out timers
// among them: step 5b's boundary), so that bound only guards against a cycle (the readers' own walk guards by its stamps)
int32_t Strikes::use_at(int g, int32_t at) const
{
    int32_t last = -1, s = S.nearest(g, at, set_step, 0, (int32_t)S.gen(g).recs.size(), nullptr, &last);
    if (s == -2) return INT32_MIN;      // (a kind set the store did not make: declined)
    const jt::Gen &G = S.gen(g);
    return G.recs[(size_t)(s >= 0 ? s : (last >= 0 ? last : at))].stamp;
}
bool Strikes::use(int g, int32_t at, int32_t &stamp)
{
    if (!ready || (g != 0 && g != 1) || at < 0 || at >= (int32_t)S.gen(g).recs.size()) return false;
    int32_t s = use_at(g, at);
    if (s == INT32_MIN) return false;
    stamp = s;
    return true;
}

// ---- THE HAND-OFF (journal_strikes.hx tba_jsAns0): each record's class, its use, the timer its link fires, tested in the
// order tba_jsHandRec tested them
bool Strikes::hand(int32_t at, jt::Answer &out)
{
    out.clear();
    if (!ready || at < 0 || at >= S.count()) return false;
    for (int32_t p = at, z = S.count(); p < z; p++) {
        int32_t k = S.rec(p).kind, tl = S.rec(p).tlink, par = S.rec(p).parent;
        int c = -1; int32_t u = 0, f = 0, x = 0;
        if (in(k, T_DRAWN)) c = 0;
        else {
            if (tl != 0) { int32_t q = S.find(tl); if (q >= 0 && in(S.rec(q).kind, T_TIMER) && cand(q) >= 0) f = tl; }
            if (in(k, T_ACTION)) c = 1;
            else if (in(k, T_TIMER)) { int cd = cand(p); if (cd >= 0) { c = 2; x = cd; } else if (f != 0) c = 3; }
            else if (in(k, T_TURN)) c = 4;
            else if (in(k, T_SKILL)) {
                c = 5;
                int32_t q = par != 0 ? S.find(par) : -1;
                if (q >= 0) { x = use_at(0, q); if (x == INT32_MIN) { out.clear(); return false; } }
            } else c = 6;
            if (c > 0 && c != 3) { u = use_at(0, p); if (u == INT32_MIN) { out.clear(); return false; } }
        }
        if (c >= 0) { out.num(S.rec(p).stamp); out.num(c); out.num(u); out.num(f); out.num(x); }      // (perf stage 6, step 5b: each item told by its record's stamp, as a record kept out of the readers' list has no place there: THE BOUNDARY, jstore.h)
    }
    return true;
}

// ---- THE STRIKES' CAPTURE (perf/strikes-capture, 2026-12-23; journal_strikes.hx tba_jsCapAns0 and tba_jsNumAns0, the way back).
// A kind as the readers' tables hold it (their == of texts: a kind that is no text is none of them)
int Strikes::kind_of(const std::string &k) const
{
    for (int j = 0; j < 3; j++) for (const std::string &e : kx[j]) if (e == k) return j + 1;
    return 0;
}
namespace {
struct Call {      // (a native call of the reads family, closed however the call ends)
    jr::Reads &R;
    Call(jr::Reads &r, const std::string &fam) : R(r) { R.open(fam); }
    ~Call() { R.close(); }
};
const std::string FAMILY = "strikes";
}
// one record's capture: the game's values read first, then the inputs set already, then the ids asked in the readers' order
// (an action's unit, then its Damage; a skill's unit; a number drawn's unit, then its Damage, a look), then the writes, in
// the order the readers write them. Each value is the readers' text: an id's, or Std.string's (the host's string_of, the
// game's own), or the table's flag value; the inputs clean it as tba_jrIn does (ji::clean)
bool Strikes::cap(jr::Reads &R, jr::Host &H, ji::Inputs &I, jr::Obj r, jr::Obj pairs, jt::Answer &out)
{
    using namespace jr;
    out.clear();
    if (!ready || H.kind(r) != V_OBJ) return false;
    int32_t st = 0;
    if (!H.whole_of(H.get(r, F_STAMP), st)) return false;
    int c = H.text_of(H.get(r, F_KIND), kt_) ? kind_of(kt_) : 0;
    if (c == 0) return true;      // (no kind the capture reads: nothing to write)
    Obj u = 0, dm = 0, o = 0;
    bool ask_u = false, ask_d = false, has_ty = false, sg = false, wb = false;
    if (c == 1) {      // an action: its unit and its Damage where not set already; a hit's type and skipGrouping
        u = H.get(r, F_UNIT); dm = H.get(r, F_DM);
        ask_u = I.get(st, ck[CK_U]) == nullptr;
        ask_d = H.kind(dm) != V_NULL && I.get(st, ck[CK_D]) == nullptr;
        Obj b = H.get(r, F_B);
        if (H.kind(b) != V_NULL) { H.string_of(H.get(b, F_TYPE), tx_); has_ty = tx_ == ck[CK_HIT] && H.kind(dm) != V_NULL; }
        if (has_ty) { H.string_of(H.get(dm, F_TYPE), ty_); sg = H.is_true(H.get(dm, F_SKIPGROUPING)); }
    } else if (c == 2) { u = H.get(r, F_UNIT); ask_u = true; }      // a skill: its unit
    else {      // a number drawn: its unit (the Damage's target), type, Damage (a look) and flags
        o = H.get(r, F_A);
        if (H.kind(o) == V_NULL) return true;
        u = H.get(o, F_TARGET); ask_u = H.kind(u) != V_NULL;
        H.string_of(H.get(o, F_TYPE), ty_); has_ty = true;
        sg = H.is_true(H.get(o, F_SKIPGROUPING)); wb = H.is_true(H.get(o, F_WASBLOCKED));
    }
    bool dry;
    u_.clear(); d_.clear();
    {
        Call call(R, FAMILY); dry = R.looking();
        if (ask_u) u_ = R.uid_n(u, pairs);
        if (c == 1 && ask_d) d_ = R.did_n(dm, r);
        else if (c == 3) d_ = R.did_n(o, 0);
    }
    auto put = [&](int k, const std::string &v) {
        if (dry) { out.sid(ckid[k]); out.text() = v; return; }
        v_ = v; ji::clean(v_); I.in(st, ck[k], v_);
    };
    if (!u_.empty()) put(CK_U, u_);
    if (c == 1) {
        if (!d_.empty()) put(CK_D, d_);
        if (has_ty) { put(CK_TY, ty_); if (sg) put(CK_SG, ck[CK_ONE]); }
    } else if (c == 3) {
        put(CK_TY, ty_);
        if (!d_.empty()) put(CK_D, d_);
        if (sg) put(CK_SG, ck[CK_ONE]);
        if (wb) put(CK_WB, ck[CK_ONE]);
    }
    return true;
}
// a number with no journal note (tba_jsNumber's reads): its Damage's id (r null: a look, nothing numbered), its unit's id, its
// type's text, whether it has a unit that is no dummy. Nothing written here: the asks write what the readers' asks write
bool Strikes::num(jr::Reads &R, jr::Host &H, jr::Obj o, jr::Obj pairs, jt::Answer &out)
{
    using namespace jr;
    out.clear();
    if (!ready || H.kind(o) != V_OBJ) return false;
    Obj tu = H.get(o, F_TARGET);
    H.string_of(H.get(o, F_TYPE), ty_);
    bool live = H.kind(tu) != V_NULL && !H.is_true(H.get(tu, F_ISDUMMY));
    {
        Call call(R, FAMILY);
        d_ = R.did_n(o, 0);
        u_ = H.kind(tu) != V_NULL ? R.uid_n(tu, pairs) : std::string();
    }
    out.text() = d_; out.text() = u_; out.text() = ty_; out.num(live ? 1 : 0);
    return true;
}

}  // namespace js

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): a Strikes on a store jt_new made. Its answer is read
// with the test library's nat_* functions (jnat.cpp), from js_answer
#define JS_API extern "C" __declspec(dllexport)
namespace {
struct JsHost { js::Strikes s; jt::Answer out; explicit JsHost(jt::Store &st) : s(st) {} };
}
JS_API void *js_new(void *store) { return new JsHost(*(jt::Store *)store); }
JS_API void js_free(void *h) { delete (JsHost *)h; }
// the readers' tables (Strikes::tables), as string ids of the store, flat with each table's length: 1 taken, 0 not
JS_API int js_tables(void *h, const int32_t *ids, const int32_t *lens, int ntab) { return ((JsHost *)h)->s.tables(ids, lens, ntab) ? 1 : 0; }
// the hand-off's answer (Strikes::hand): its length, -1 declined, -2 a fault
JS_API int js_hand(void *h, int at)
{
    JsHost *c = (JsHost *)h;
    try { if (!c->s.hand(at, c->out)) return -1; }
    catch (...) { c->out.clear(); return -2; }
    return (int)c->out.size();
}
// a record's use (Strikes::use): the stamp, -1 declined, -2 a fault (a stamp is never below 1)
JS_API int js_use(void *h, int g, int at)
{
    JsHost *c = (JsHost *)h; int32_t s = 0;
    try { if (!c->s.use(g, at, s)) return -1; }
    catch (...) { return -2; }
    return s;
}
JS_API void *js_answer(void *h) { return &((JsHost *)h)->out; }
// (perf/strikes-capture) a record's capture and a number's reads (Strikes::cap, num) through the reads family r (jr_new), the
// inputs in (ji_inputs) and the host (jr_host_new), each value a handle of that host: the answer's length, -1 declined, -2
// a fault (the answer empty)
JS_API int js_cap(void *h, void *r, void *in, void *host, intptr_t x, intptr_t pairs, int num)
{
    JsHost *c = (JsHost *)h;
    try {
        bool ok = num ? c->s.num(*(jr::Reads *)r, *(jr::Host *)host, (jr::Obj)x, (jr::Obj)pairs, c->out)
                      : c->s.cap(*(jr::Reads *)r, *(jr::Host *)host, *(ji::Inputs *)in, (jr::Obj)x, (jr::Obj)pairs, c->out);
        if (!ok) return -1;
    } catch (...) { c->out.clear(); return -2; }
    return (int)c->out.size();
}
JS_API void *js_strikes(void *h) { return &((JsHost *)h)->s; }      // (perf stage 6, step 5a: the skip's owed test, jskip.cpp jk_owed)
#endif
