// jattach.cpp - attachment's solver in the dll (jattach.h; perf stage 6, dev\PLAN_stage6.md sections 2 to 6). Built into
// lime.dll for the journal's builds (dev, ride) and into the test library (build.cmd test) beside the record store
// (jstore.cpp), so the solver and the store share one Store. A release compiles none of it, as it compiles none of the
// journal.
//
// Each function below is the journal_attach.hx function its comment names, with the same answers in the same order: the
// script's record fields are the store's (the tree's parent and root as the readers tie them), the fields the script kept
// on the records for one solve (jaLo, jaFn, jaLn, jaId, jaSa, jaA, jaAf, jaAi) are arrays by the record's place in the
// step, and those it kept for the battle (a timer's jaA, the root's pfSkAt and pfSk) arrays by the record's place in the
// store, set afresh when the battle changes. Call numbers count from 1 in each solve: the script reads them only less the
// solve's base. Nothing here allocates per record once its arrays have grown to a battle's needs.
//
// The kinds' tables are the readers' own, handed over each time the readers load (tables(): pump.cpp nat_lookup in the
// game, jstore.py's attach family offline), so an edit to a table in journal_attach.hx reaches the search here too, the
// two kinds the script names in its code (tba_jaTimerK, tba_jaSkillK) among them: no kind is named here.
#include "jattach.h"
#include "jreads.h"
#include <stdio.h>
#include <stdlib.h>

namespace ja {

namespace {
struct Decline {};      // a record the search cannot read as the script would (Solver::batch answers false)
}

Solver::Solver(jt::Store &st) : S(st)
{
    const char *rules[4] = {"A", "B", "C", "D"}, *keys_[3] = {"", "aa", "ac"};
    for (int i = 0; i < 4; i++) rule_sid[i] = S.kind_id(rules[i]);
    for (int i = 0; i < 3; i++) key_sid[i] = S.kind_id(keys_[i]);
}
bool Solver::tables(const int32_t *ids, const int32_t *lens, int ntab)
{
    kcls.clear(); hookfn.clear(); ready = false; k_timer = k_skill = -1;
    if (ntab != T_N) return false;
    const int32_t *t[T_N]; int c[T_N];
    for (int i = 0, at = 0; i < T_N; i++) { c[i] = lens[i] < 0 ? 0 : lens[i]; t[i] = ids + at; at += c[i]; }
    const int32_t *state = t[T_STATE], *event = t[T_EVENT], *parent = t[T_PARENT], *hk = t[T_HOOKK], *hf = t[T_HOOKF];
    int ns = c[T_STATE], ne = c[T_EVENT], np = c[T_PARENT], nhk = c[T_HOOKK], nhf = c[T_HOOKF];
    if (nhk != nhf || c[T_TIMER] != 1 || c[T_SKILL] != 1) return false;
    k_timer = t[T_TIMER][0]; k_skill = t[T_SKILL][0];
    auto mark = [&](const int32_t *v, int n, uint8_t cl) { for (int i = 0; i < n; i++) { int32_t id = v[i]; if (id < 0) continue; if (id >= (int32_t)kcls.size()) kcls.resize((size_t)id + 1, 0); kcls[(size_t)id] |= cl; } };
    mark(state, ns, K_STATE); mark(event, ne, K_EVENT);
    // the walks up a record's parents for the state and parent kinds, the store's (Store::nearest), by their kind sets
    auto kset = [&](const int32_t *v, int n) { std::vector<int32_t> k; for (int i = 0; i < n; i++) if (v[i] >= 0) k.push_back(v[i]); return S.kind_set(k.data(), (int)k.size()); };
    set_state = kset(state, ns); set_parent = kset(parent, np);
    for (int i = nhk; i-- > 0;) {      // (from the last, so the first of a kind is kept, as indexOf)
        int32_t id = hk[i]; if (id < 0) continue;
        if (id >= (int32_t)hookfn.size()) hookfn.resize((size_t)id + 1, 0);
        hookfn[(size_t)id] = hf[i];
    }
    ready = true;
    return true;
}

// a frame's line: Std.parseInt of its text after the first ":" (the frames are "Class.method:line", the line as %d)
int32_t Solver::line_of(int32_t f)
{
    if (f >= (int32_t)lines.size()) lines.resize((size_t)f + 1, UNSET);
    int32_t &v = lines[(size_t)f];
    if (v == UNSET) {
        const std::string &t = S.text(f); size_t c = t.find(':'); v = -1;
        if (c != std::string::npos) {
            const char *p = t.c_str() + c + 1; char *e = 0; long r = strtol(p, &e, 10);
            if (e != p && r != UNSET) v = (int32_t)r;
        }
    }
    return v;
}

void Solver::battle_check()
{
    int32_t n = S.count(), f0 = n > 0 ? S.rec(0).stamp : INT32_MIN;
    if (f0 != first0 || (int32_t)tmA.size() > n) { tmA.clear(); skAt.clear(); sk.clear(); who_v.clear(); who_g.clear(); first0 = f0; }
    tmA.resize((size_t)n, UNSET); skAt.resize((size_t)n, UNSET); sk.resize((size_t)n, -1); who_v.resize((size_t)n, 0); who_g.resize((size_t)n, 0);
}
// tba_jaUnit: its `who`, 0 none
int32_t Solver::unit(int32_t at)
{
    if (who_g[(size_t)at] != call) {
        who_g[(size_t)at] = call; jr::Obj o = hh->rec(at);
        who_v[(size_t)at] = o && hh->text_of(hh->get(o, jr::F_WHO), who_t) && !who_t.empty() ? S.str(who_t) : 0;
    }
    return who_v[(size_t)at];
}

// tba_jaSolve(s, tm): the step's records (s), tracked when it holds an event; rule A for its state records (tm < 0) or for
// the timer tm alone, with the step's other timers not yet asked when stepT (tba_pfStepT). The outer solve (out) counts
// and, in the dev build, gives its records' frames
void Solver::solve(int32_t tm, bool stepT, bool dev, const int32_t *kix, jt::Answer *out)
{
    size_t ns = s.size();
    rA.assign(ns, UNSET); rAf.assign(ns, 0); rAi.assign(ns, -1);
    bool ev = false;
    for (int32_t p : s) if (cls(S.rec(p).kind) & K_EVENT) { ev = true; break; }
    if (!ev) return;
    auto answered = [&](int32_t p) { const jt::Rec &r = S.rec(p); return tm < 0 ? (cls(r.kind) & K_STATE) != 0 : (p == tm || (stepT && r.kind == k_timer && tmA[(size_t)p] == UNSET)); };
    F.clear(); L.clear(); I.clear(); SR.clear(); SN.clear(); stop = 0; seq = 0;
    int32_t pfL = -1;      // (tba_pfLast: the last event, or the last record answered)
    for (size_t i = 0; i < ns; i++) if ((cls(S.rec(s[i]).kind) & K_EVENT) || answered(s[i])) pfL = (int32_t)i;
    bool pfW = tm < 0 && dev && ns <= 300;
    lo.assign(ns, 0); off.assign(ns, 0); len.assign(ns, 0); trk.assign(ns, 0); sa.assign(ns, -1);
    fnv.clear(); lnv.clear(); idv.clear();
    for (size_t i = 0; i < ns; i++) { if ((int32_t)i <= pfL) step(i); else if (pfW) parse(i); }
    // (byId: the events under each call number, each list in the order the script pushes onto its own, the step's order,
    // so a tie rule A's pick breaks by order comes out the same)
    head.assign((size_t)seq + 1, -1); tail.assign((size_t)seq + 1, -1); link.clear(); linkev.clear();
    for (size_t i = 0; i < ns; i++) {
        if (!(cls(S.rec(s[i]).kind) & K_EVENT)) continue;
        sa[i] = state_above(s[i]);
        for (int32_t j = 0; j < len[i]; j++) {
            size_t c = (size_t)idv[(size_t)(off[i] + j)]; int32_t nl = (int32_t)link.size();
            link.push_back(-1); linkev.push_back((int32_t)i);
            if (head[c] < 0) head[c] = nl; else link[(size_t)tail[c]] = nl;
            tail[c] = nl;
        }
    }
    for (size_t i = 0; i < ns; i++) {
        int32_t p = s[i];
        if (!answered(p)) continue;
        rule_a(i);
        if (tm >= 0) tmA[(size_t)p] = rA[i];
        else if (rA[i] == 0 && out) out->v[0]++;
    }
    if (tm < 0 && out) {
        out->v[1]++; out->v[2] += (int32_t)ns;
        if (dev) {
            if (ns <= 300) {      // (tba_jaFrames: each record's frames from its lowest index up to its caller)
                char b[16];
                for (size_t i = 0; i < ns; i++) {
                    int32_t n = len[i] - 1; if (n <= 0) continue;
                    out->num(0); out->num(S.rec(s[i]).stamp); out->num(n);      // (perf stage 6, step 5b: each item told by its record's stamp, THE BOUNDARY, jstore.h)
                    for (int32_t j = 0; j < n; j++) out->sid(fnv[(size_t)(off[i] + j)]);
                    std::string &ln = out->text();      // (the lines joined, as the script's join of its Ints)
                    for (int32_t j = 0; j < n; j++) { int c = _snprintf(b, sizeof b, j ? ",%d" : "%d", lnv[(size_t)(off[i] + j)]); if (c > 0) ln.append(b, (size_t)c); }
                }
            } else out->v[3]++;
        }
    }
}
// tba_pfStep(st, r): record x's functions, lines and call numbers from its lowest index up, against the stack as last seen
void Solver::step(size_t x)
{
    const jt::Rec &r = S.rec(s[x]);
    if (r.depth < 0) throw Decline();
    const std::vector<int32_t> &Fr = S.frames(r.stack);
    int32_t n = (r.flags & 2) ? 0 : (int32_t)Fr.size(); if (n > r.depth) n = r.depth;
    int32_t top = r.depth, l0 = top - n;
    if ((int32_t)F.size() <= top) { size_t z = (size_t)top + 1; F.resize(z, -1); L.resize(z, -1); I.resize(z, 0); SR.resize(z, -1); SN.resize(z, -1); }
    int32_t lim = top < stop ? top : stop; bool go = true;
    lo[x] = l0; off[x] = (int32_t)fnv.size(); len[x] = n + 1; trk[x] = 1;
    int32_t k = n - 1;
    for (int32_t i = l0; i < top; i++, k--) {
        size_t u = (size_t)i; int32_t raw = Fr[(size_t)k];
        if (go && i < lim && raw == SR[u]) { fnv.push_back(F[u]); lnv.push_back(SN[u]); idv.push_back(I[u]); continue; }      // (the call the stack holds)
        int32_t fn = S.fn_of(raw), ln = line_of(raw);
        bool keep = false;
        if (go && i < lim) {
            int32_t sf = F[u];
            if (sf < 0) keep = false;
            else if (sf != fn) go = false;
            else { int32_t sl = L[u]; if (ln >= 0 && sl >= 0 && ln != sl) { go = false; keep = ln > sl; } else keep = true; }
        }
        if (keep) { if (ln >= 0) L[u] = ln; }
        else { ++seq; I[u] = seq; F[u] = fn; L[u] = ln; }
        SR[u] = raw; SN[u] = ln;
        fnv.push_back(fn); lnv.push_back(ln); idv.push_back(I[u]);
    }
    size_t t = (size_t)top; int32_t hf = hook(r.kind);
    ++seq; I[t] = seq; F[t] = hf; L[t] = -1; SR[t] = -1; SN[t] = -1;
    fnv.push_back(hf); lnv.push_back(-1); idv.push_back(seq);
    stop = top + 1;
}
// tba_jaParse(r): a record after the last one read, its frames only (the dev build writes them)
void Solver::parse(size_t x)
{
    const jt::Rec &r = S.rec(s[x]);
    if (r.depth < 0) throw Decline();
    const std::vector<int32_t> &Fr = S.frames(r.stack);
    int32_t n = (r.flags & 2) ? 0 : (int32_t)Fr.size(); if (n > r.depth) n = r.depth;
    lo[x] = r.depth - n; off[x] = (int32_t)fnv.size(); len[x] = n + 1;
    for (int32_t k = n - 1; k >= 0; k--) { int32_t f = Fr[(size_t)k]; fnv.push_back(S.fn_of(f)); lnv.push_back(line_of(f)); idv.push_back(0); }
    fnv.push_back(hook(r.kind)); lnv.push_back(-1); idv.push_back(0);
}
// tba_jaInside(e, t): e made inside t's own call
bool Solver::inside(size_t e, size_t t) const
{
    const jt::Rec &re = S.rec(s[e]), &rt = S.rec(s[t]);
    return re.depth > rt.depth && lo[e] <= rt.depth && trk[t] && trk[e] && id(e, rt.depth) == id(t, rt.depth);
}
// tba_jaStateAbove(e): the nearest state record among its ancestors, from its parent, at most 8 looked at; -1 none
int32_t Solver::state_above(int32_t at) const { return S.nearest(0, at, set_state, 1, 8); }
// tba_jaUnderRec(t, x): x among t's ancestors, a few levels up
bool Solver::under(int32_t t, int32_t x) const
{
    int32_t p = parent_of(t), n = 0; bool r = false;
    while (p >= 0 && !r && n < 8) { if (p == x) r = true; else p = parent_of(p); n++; }
    return r;
}
// tba_jaMay(e, t)
bool Solver::may(size_t e, size_t t) const
{
    if (e == t || inside(e, t)) return false;
    int32_t x = sa[e];
    return x < 0 || x == s[t] || under(s[t], x);
}
// tba_jaPick(t, cs): on t's unit first, then the nearest before t, then the nearest after
int32_t Solver::pick(size_t t)
{
    int32_t st = S.rec(s[t]).stamp, u = unit(s[t]), best = -1;
    for (int pass = 0; pass < 2 && best < 0; pass++) {
        int32_t bef = -1, aft = -1, bs = 0, as = 0;
        for (int32_t e : cs) {
            if (!(pass == 1 || (u != 0 && unit(s[(size_t)e]) == u))) continue;
            int32_t es = S.rec(s[(size_t)e]).stamp;
            if (es < st) { if (bef < 0 || es > bs) { bef = e; bs = es; } }
            else if (aft < 0 || es < as) { aft = e; as = es; }
        }
        best = bef >= 0 ? bef : aft;
    }
    return best;
}
// tba_jaRuleA(t, byId, base): from t's deepest frame off the skip list up, the first call shared with an event that may
// anchor it
void Solver::rule_a(size_t t)
{
    rA[t] = 0; rAf[t] = 0; rAi[t] = -1;
    if (!trk[t]) return;
    int32_t got = -1;
    for (int32_t i = S.rec(s[t]).depth - 1; i >= lo[t] && got < 0; i--) {
        int32_t fn = fnv[(size_t)(off[t] + i - lo[t])];
        if (S.on_skip(fn)) continue;
        cs.clear();
        for (int32_t l = head[(size_t)id(t, i)]; l >= 0; l = link[(size_t)l]) { int32_t e = linkev[(size_t)l]; if (may((size_t)e, t)) cs.push_back(e); }
        if (!cs.empty()) { got = pick(t); rAf[t] = fn; rAi[t] = i; }
    }
    if (got >= 0) rA[t] = S.rec(s[(size_t)got]).stamp;
}
// tba_jaRuleB(r): the nearest record of a parent kind on its parent chain, from its parent, at most 4096 looked at; -1 none
int32_t Solver::rule_b(int32_t at) const { return S.nearest(0, at, set_parent, 1, 4096); }
int32_t Solver::lower(int32_t st) const
{
    int32_t l = 0, h = S.count() - 1;
    while (l < h) { int32_t m = (int32_t)(((int64_t)l + h) / 2); if (S.rec(m).stamp < st) l = m + 1; else h = m; }
    return l;
}
// tba_jaRootSkill(rt), asked once (perf): the first skill record under root rt within 2,000 records of the root; -1 none
int32_t Solver::root_skill(int32_t rt)
{
    int32_t rr = S.find(rt), n = S.count();
    if (rr < 0) {      // (tba_pfRootSkill0: the root not in the list)
        for (int32_t i = lower(rt), z = i + 2000; i < n && i < z; i++) { const jt::Rec &x = S.rec(i); if (x.kind == k_skill && x.root == rt) return i; }
        return -1;
    }
    size_t q = (size_t)rr;
    if (skAt[q] == UNSET) { skAt[q] = rr; sk[q] = -1; }
    int32_t i = skAt[q], z = rr + 2000;
    while (sk[q] < 0 && i < n && i < z) { const jt::Rec &x = S.rec(i); if (x.kind == k_skill && x.root == rt) sk[q] = i; i++; }
    skAt[q] = i;
    return sk[q];
}
// tba_jaTimerA(tm): the timer start record's rule A anchor, from its frame's step, found once; 0 none
int32_t Solver::timer_a(int32_t tm)
{
    if (tmA[(size_t)tm] == UNSET) {
        int32_t n = S.count(), fr = S.rec(tm).frame;
        int32_t j = lower(S.rec(tm).stamp), m = 0;
        while (j > 0 && S.rec(j - 1).frame == fr && m < 4000) { j--; m++; }
        int32_t mb = m; Key k = key_of(tm); m = 0;
        s.clear();
        while (j < n && S.rec(j).frame == fr && m < 4000) { if (key_of(j) == k) s.push_back(j); j++; m++; }
        bool stepT = mb < 4000 && m < 4000 && j < n;
        tmA[(size_t)tm] = 0; solve(tm, stepT, false, nullptr, nullptr);
    }
    return tmA[(size_t)tm];
}
// tba_jaAnchor(t, evs), up to its tail (the script's tba_jaTail): the rule, the anchor, rule A's frame, the unit rule and
// the answer's key, as one item of the steps
void Solver::anchor(size_t j, const int32_t *aa, const int32_t *ac, jt::Answer &out)
{
    int32_t p = oS[j], k = oK[j];
    int32_t stamp = S.rec(p).stamp, tlink = S.rec(p).tlink, root = S.rec(p).root;
    int32_t rule = R_D, at = 0, key = K_NONE;
    int32_t b = rule_b(p);      // (tba_jaRest: rules B, C's root skill and D)
    if (b >= 0) { rule = R_B; at = S.rec(b).stamp; }
    else if (tlink != 0) { int32_t rs = root_skill(root); if (rs >= 0 && S.rec(rs).stamp < stamp) { rule = R_C; at = S.rec(rs).stamp; } }
    int32_t a = oA[j];
    int32_t ra = aa && (a == UNSET || a == 0) ? aa[k] : NO_IN, rc = ac ? ac[k] : NO_IN;      // (the replay's answers)
    if (ra != NO_IN) a = stamp - ra;
    if (a != UNSET && a != 0) { if (a != at) key = K_AA; rule = R_A; at = a; }
    else if (rule != R_B && tlink != 0) {
        int32_t tm = S.find(tlink);
        int32_t ta = rc != NO_IN ? stamp - rc : (tm < 0 ? 0 : timer_a(tm));
        if (ta != 0) { if (ta != at) key = K_AC; rule = R_C; at = ta; }
    }
    out.num(1); out.num(stamp); out.sid(rule_sid[rule]); out.num(at); out.sid(oAf[j]); out.num(oAi[j]);
    size_t nu = out.size(); out.num(0);
    int32_t u = unit(p);
    if (u != 0) for (int32_t e : evs) { int32_t es = S.rec(e).stamp; if (es < stamp && es != at && unit(e) == u) { out.num(es); out.v[nu]++; } }
    out.sid(key_sid[key]);
}
// tba_jaBatch(recs): the steps holding a state record, in the order their first state records come; each solved, then
// each of its state records anchored
bool Solver::batch(const int32_t *kept, int n, bool dev, const int32_t *aa, const int32_t *ac, jr::Host &host, jt::Answer &out)
{
    out.clear();
    if (!ready) return false;
    battle_check(); hh = &host; ++call;
    keys.clear(); stepk.assign((size_t)(n > 0 ? n : 0), -1);
    for (int i = 0; i < n; i++) {
        if (!(cls(S.rec(kept[i]).kind) & K_STATE)) continue;
        Key k = key_of(kept[i]); bool has = false;
        for (const Key &x : keys) if (x == k) { has = true; break; }
        if (!has) keys.push_back(k);
    }
    if (keys.empty()) return true;
    for (int i = 0; i < n; i++) { Key k = key_of(kept[i]); for (size_t q = 0; q < keys.size(); q++) if (keys[q] == k) { stepk[(size_t)i] = (int32_t)q; break; } }
    for (int c = 0; c < 4; c++) out.num(0);      // (the counts, added to as the steps are solved)
    try {
        for (size_t q = 0; q < keys.size(); q++) {
            s.clear(); oK.clear();
            for (int i = 0; i < n; i++) if (stepk[(size_t)i] == (int32_t)q) { s.push_back(kept[i]); oK.push_back(i); }
            solve(-1, false, dev, oK.data(), &out);
            oS = s; oA = rA; oAf = rAf; oAi = rAi;      // (kept for the anchors: a timer's rule A solves a step of its own)
            evs.clear(); for (int32_t p : oS) if (cls(S.rec(p).kind) & K_EVENT) evs.push_back(p);
            for (size_t j = 0; j < oS.size(); j++) if (cls(S.rec(oS[j]).kind) & K_STATE) anchor(j, aa, ac, out);
        }
    } catch (Decline &) { out.clear(); reset(); return false; }
    return true;
}

}  // namespace ja

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): a solver on a store jt_new made. Its answer is read
// with the test library's nat_* functions (jnat.cpp), from ja_answer
#define JA_API extern "C" __declspec(dllexport)
namespace {
struct JaHost { ja::Solver sv; jt::Answer out; explicit JaHost(jt::Store &s) : sv(s) {} };
}
JA_API void *ja_new(void *store) { return new JaHost(*(jt::Store *)store); }
JA_API void ja_free(void *h) { delete (JaHost *)h; }
JA_API void ja_reset(void *h) { ((JaHost *)h)->sv.reset(); }
// the readers' tables (Solver::tables), as string ids of the solver's store, flat with each table's length: 1 taken, 0 not
JA_API int ja_tables(void *h, const int32_t *ids, const int32_t *lens, int ntab)
{
    return ((JaHost *)h)->sv.tables(ids, lens, ntab) ? 1 : 0;
}
// the hand-off's answer (Solver::batch): its length, -1 declined, -2 a fault (the solver's answers then forgotten)
// (the shared game reads, part A1) host: the offline host (jreads.cpp jr_host_new), whose rec() reads the call's records list
JA_API int ja_batch(void *h, const int32_t *kept, int n, int dev, const int32_t *aa, const int32_t *ac, void *host)
{
    JaHost *j = (JaHost *)h;
    try { if (!j->sv.batch(kept, n, dev != 0, aa, ac, *(jr::Host *)host, j->out)) return -1; }
    catch (...) { j->out.clear(); j->sv.reset(); return -2; }
    return (int)j->out.size();
}
JA_API void *ja_answer(void *h) { return &((JaHost *)h)->out; }
#endif
