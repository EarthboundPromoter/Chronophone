// jstore.cpp - the battle journal's record store (jstore.h; perf stage 2, dev\PLAN_perf.md "Stage 2: what was done").
// No game dependency: built into lime.dll for the journal's builds (dev, ride) and on its own as the test library
// (build.cmd test, build\test\jstore_test.dll) that dev\journal_test\jstore.py loads for the offline tools. A release
// compiles none of it, as it compiles none of the journal.
#include "jstore.h"
#include <string.h>
#include <stdio.h>
#include <algorithm>

namespace jt {

const char *const dmg_text[5] = {"", "block", "reduction", "immune", "nullified"};

#ifdef JT_TEST
// == perf stage 6 == (step 5b's step 1) THE PLANTED FAULTS (the test library only: dev\journal_test\jstore.py, TBA_JT_PLANT),
// so the proof shows what catches a wrong answer to the readers' measure (journal_jwcheck.hx, TBA_JTCHECK=1: both bounds
// side by side): 1 a bound off by one (a place short of the count, each way), 2 the newest one stamp stale (the record before
// the newest, the generation's and the store's latest), 4 a bad generation answering a bound where it answers -2. build.cmd
// never puts one in lime.dll
static int jt_plant;
#define JT_PLANTED(b) ((jt_plant & (b)) != 0)
#else
#define JT_PLANTED(b) false
#endif

static bool starts(const std::string &s, const std::string &p) { return s.size() >= p.size() && memcmp(s.data(), p.data(), p.size()) == 0; }
static bool starts_any(const std::string &s, const std::vector<std::string> &ps) { for (auto &p : ps) if (starts(s, p)) return true; return false; }

// ---- the index by stamp (journal.hx THE STAMP INDEX: the same answers). Stamps rise through a battle, so a record's place
// is by[stamp - lo]. A stamp out of order, repeated or more than 16 million past the first turns the index off for the
// list, and a search by halving answers, journal.hx's tba_pfFind0 as it was (retired with the old tree, perf stage 6's step 1)
int32_t Gen::find(int32_t stamp) const
{
    if (!bad) { int64_t k = (int64_t)stamp - lo; return k >= 0 && k < (int64_t)by.size() ? by[(size_t)k] : -1; }
    int32_t l = 0, h = (int32_t)recs.size() - 1;
    while (l <= h) { int32_t m = (int32_t)(((int64_t)l + h) / 2); int32_t s = recs[m].stamp; if (s == stamp) return m; if (s < stamp) l = m + 1; else h = m - 1; }
    return -1;
}
void Gen::index_last()
{
    int32_t at = (int32_t)recs.size() - 1, s = recs[at].stamp;
    if (bad) return;
    if (at == 0) lo = s;
    int64_t k = (int64_t)s - lo;
    if (k < (int64_t)by.size() || k > 16000000) { bad = true; bad_why = k > 16000000 ? BAD_SPAN : BAD_ORDER; by.clear(); return; }
    by.resize((size_t)k, -1); by.push_back(at); hi = s;
}
// (STORE PLACES AS THE READERS' MEASURE, jstore.h) the newest record's place (the planted fault 2: the one before it)
static int32_t newest_at(const Gen &G) { int32_t n = (int32_t)G.recs.size(); return JT_PLANTED(2) && n >= 2 ? n - 2 : n - 1; }
int32_t Gen::newest() const { int32_t at = newest_at(*this); return at < 0 ? 0 : recs[(size_t)at].stamp; }
int32_t Gen::newest_frame() const { int32_t at = newest_at(*this); return at < 0 ? -1 : recs[(size_t)at].frame; }
// (THE BOUNDARY, jstore.h) the first record whose stamp is above s
int32_t Gen::after(int32_t s) const
{
    int32_t n = (int32_t)recs.size();
    if (bad) { for (int32_t i = 0; i < n; i++) if (recs[(size_t)i].stamp > s) return i; return n; }
    int32_t l = 0, h = n;
    while (l < h) { int32_t m = (int32_t)(((int64_t)l + h) / 2); if (recs[(size_t)m].stamp <= s) l = m + 1; else h = m; }
    return l;
}
int32_t Gen::bound(int32_t s, int32_t d) const
{
    if (bad && !JT_PLANTED(4)) return -2;
    int32_t n = (int32_t)recs.size();
    if (n == 0) return 0;
    int32_t at = s == 0 ? newest_at(*this) : find(s);
    if (at < 0) return -1;
    int64_t p = (int64_t)at + d;
    if (JT_PLANTED(1)) p += d < 0 ? 1 : (d > 0 ? -1 : 0);
    if (p < 0) p = 0;
    if (p > n - 1) p = n - 1;
    return recs[(size_t)p].stamp;
}

// ---- texts
Store::Store()
{
    str("", 0);
    k_action = kind_id("action"); k_invalidate = kind_id("invalidate"); k_timer = kind_id("timer"); k_fxadd = kind_id("fx.add"); k_death = kind_id("death.call");
    s_block = kind_id("timegame.Damage.block"); s_reduce = kind_id("timegame.Damage.reduce"); s_invalidate = kind_id("timegame.Damage.invalidate");
    s_resisted = kind_id("timegame.hitfx.Resisted.proc"); s_bleed = kind_id("timegame.Character.handleBleedOut");
    k_skill = kind_id("skill");      // (perf stage 6, OUTER USE)
    k_tend = kind_id("timer.end");      // (perf stage 6, THE TIMERS' ENDS)
}
int32_t Store::str(const char *s, size_t n)
{
    std::string k(s, n);
    auto it = str_ix.find(k);
    if (it != str_ix.end()) return it->second;
    int32_t id = (int32_t)strs.size();
    strs.push_back(k); str_ix.emplace(std::move(k), id); cls.push_back(0); cls_v.push_back(0); fn_ix.push_back(-2);
    return id;
}
int32_t Store::fn_of(int32_t id)
{
    if (fn_ix[id] == -2) { std::string t = strs[id]; size_t c = t.find(':'); int32_t v = c == std::string::npos ? id : str(t.data(), c); fn_ix[id] = v; }
    return fn_ix[id];
}
static std::string key_of(const int32_t *v, int n) { return std::string((const char *)v, (size_t)n * sizeof(int32_t)); }
int32_t Store::stack(const int32_t *ids, int n)
{
    std::string k = key_of(ids, n);
    auto it = stack_ix.find(k);
    if (it != stack_ix.end()) return it->second;
    int32_t id = (int32_t)stacks.size(); stacks.emplace_back(ids, ids + n); stack_ix.emplace(std::move(k), id);
    return id;
}
int32_t Store::bracket(const int32_t *v, int n)
{
    std::string k = key_of(v, n);
    auto it = bracket_ix.find(k);
    if (it != bracket_ix.end()) return it->second;
    int32_t id = (int32_t)brackets.size(); brackets.emplace_back(v, v + n); bracket_ix.emplace(std::move(k), id);
    return id;
}
void Store::set_kinds(const int32_t *ids, int n)
{
    kind_fn.assign(strs.size(), -1);
    for (int i = n - 1; i >= 0; i--) if (ids[i] >= 0 && ids[i] < (int32_t)kind_fn.size()) kind_fn[ids[i]] = i;      // (the first place, as indexOf)
}
void Store::set_lists(const int32_t *s, int ns, const int32_t *c, int nc)
{
    std::vector<std::string> a, b;
    for (int i = 0; i < ns; i++) a.push_back(strs[s[i]]);
    for (int i = 0; i < nc; i++) b.push_back(strs[c[i]]);
    if (a != skip || b != core) { skip.swap(a); core.swap(b); cls_ver++; }
}
// a frame's class: on the skip list, on the core list, the interpreter's (the old tree's journal.hx tba_jnInterp), Damage's own
uint8_t Store::frame_cls(int32_t id)
{
    if (cls_v[id] != cls_ver) {
        const std::string &f = strs[id]; uint8_t c = C_MADE;
        if (starts_any(f, skip)) c |= C_SKIP;
        if (starts_any(f, core)) c |= C_CORE;
        if (starts(f, "hscript.") || starts(f, "flixel.system.debug.console.ConsoleUtil")) c |= C_INTERP;
        if (starts(f, "timegame.Damage.")) c |= C_DAMAGE;
        cls[id] = c; cls_v[id] = cls_ver;
    }
    return cls[id];
}

// ---- the battle
void Store::battle()
{
    std::swap(prev, cur); cur.clear();
    prev_links.swap(links); links.clear();
    open.clear(); lastf = -1; ck_pend.clear();
}
void Store::reset(int32_t last_frame) { battle(); lastf = last_frame; }
#ifdef JT_TEST
int32_t Store::latest_stamp() const { return JT_PLANTED(2) ? late_s0 : late_s; }
int32_t Store::latest_frame() const { return JT_PLANTED(2) ? late_f0 : late_f; }
#else
int32_t Store::latest_stamp() const { return late_s; }
int32_t Store::latest_frame() const { return late_f; }
#endif

// ---- the tree (the old tree's journal.hx tba_jnNotes, tba_jnAdd, tba_jnCause, tba_jnDamage, tba_jnResisted: the same answers, in the
// same order. Those retired at perf stage 6's step 1, 2026-12-21: this is the tree's one copy)
int Store::why(const Note &n, bool up)
{
    if (n.kind == k_tend) return W_END;      // (THE TIMERS' ENDS, jstore.h: never a record, wherever it was made)
    if (n.flags & 1) return W_MOD;
    bool ip;
    if (n.interp >= 0) ip = n.interp == 1;
    else { ip = false; for (int32_t f : stacks[n.stack]) if (frame_cls(f) & C_INTERP) ip = true; }
    if (ip) return W_INTERP;
    return up ? W_KEEP : W_OUTSIDE;
}
// (the old tree's tba_jnCauseFrom(frames, 0)) the first frame on neither list, else the first not on the skip list, else ""; and the place of
// the first not on the skip list (skip_ix, -1 none)
void Store::cause_walk(const std::vector<int32_t> &fr, int32_t &id, int32_t &ix, int32_t &skip_ix)
{
    int32_t r = 0, rix = -1, c = 0, cix = -1;
    for (size_t i = 0; i < fr.size() && c == 0; i++) {
        uint8_t k = frame_cls(fr[i]);
        if (!(k & C_SKIP)) { if (r == 0) { r = fr[i]; rix = (int32_t)i; } if (!(k & C_CORE)) { c = fr[i]; cix = (int32_t)i; } }
    }
    if (c != 0) { id = c; ix = cix; } else { id = r; ix = rix; }
    skip_ix = rix;
}
void Store::push_kid(int32_t par, int32_t at)
{
    Rec &p = cur.recs[par];
    int32_t l = (int32_t)links.size(); links.push_back(Link{at, -1});
    if (p.kidz >= 0) links[p.kidz].next = l; else p.kid0 = l;
    p.kidz = l;
}
// (the old tree's tba_jnDamage) an action note's kind of damage record from its caller, its invalidate stamp, and its effect frame
void Store::damage(Rec &r, const Note &n)
{
    const std::vector<int32_t> &fr = stacks[r.stack];
    int32_t f0 = n.f0 >= 0 ? n.f0 : (fr.empty() ? 0 : fn_of(fr[0]));
    uint8_t k = D_NONE;
    if (f0 == s_block) k = D_BLOCK;
    else if (f0 == s_reduce) k = D_REDUCTION;
    else if (f0 == s_invalidate) {
        int32_t iv = r.parent != 0 ? cur.find(r.parent) : -1;
        if (iv >= 0 && (cur.recs[iv].kind != k_invalidate || cur.recs[iv].depth != r.depth - 1)) iv = -1;
        if (iv < 0) k = D_NULLIFIED;
        else { int32_t f = cur.recs[iv].i0; k = f == 1 ? D_IMMUNE : (f == 0 || f == 2 ? D_BLOCK : D_NULLIFIED); r.inv = cur.recs[iv].stamp; }
    }
    if (k != D_NONE) {
        r.dmg = k;
        size_t j = 1; while (j < fr.size() && (frame_cls(fr[j]) & C_DAMAGE)) j++;
        int32_t e = 0, eix = -1;
        while (j < fr.size() && e == 0) { if (!(frame_cls(fr[j]) & C_SKIP)) { e = fr[j]; eix = (int32_t)j; } j++; }
        if (e != 0) { r.cause = e; r.cause_ix = eix; }
    }
}
Added Store::add(const Note &n, bool keep, bool resist)
{
    Rec r;
    r.stamp = n.stamp; r.frame = n.frame; r.kind = n.kind; r.flags = n.flags; r.i0 = n.i0; r.i1 = n.i1; r.depth = n.depth; r.tlink = n.tlink; r.tdepth = n.tdepth;
    r.stack = n.stack; r.brk = n.brk; r.fn = fn_kind(n.kind); r.parent = 0; r.root = n.stamp; r.inv = 0; r.kid0 = r.kidz = -1; r.dmg = D_NONE; r.resisted = 0;
    r.outer = n.kind == k_skill ? n.stamp : 0;      // (perf stage 6, OUTER USE: with no parent; its parent's below)
    r.lp = -1; r.ox = -1;      // (perf stage 6, step 5b: THE BOUNDARY, below at the keep)
    const std::vector<int32_t> &fr = stacks[n.stack];
    int32_t wc, wix, sk; cause_walk(fr, wc, wix, sk);      // (the walk always: its first frame off the skip list is the strikes' fs)
    if (n.ci == -1) { r.cause = 0; r.cause_ix = -1; }
    else if (n.ci != NO_CI && n.ci >= 0 && n.ci < (int32_t)fr.size()) { r.cause = fr[n.ci]; r.cause_ix = n.ci; }
    else { r.cause = wc; r.cause_ix = wix; }
    if (n.frame != lastf) { open.clear(); lastf = n.frame; }
    if (n.kind == k_tend) { cur.ends.push_back(n.tlink); cur.ends.push_back(n.i0); cur.ends.push_back(n.frame); cur.ends.push_back(n.stamp); }      // (THE TIMERS' ENDS: noted; the caller keeps it out, W_END)
    int32_t par = -1;
    if ((n.flags & 2) == 0) {
        const std::vector<int32_t> &br = brackets[n.brk];
        still.clear();
        for (int32_t o : open) {
            const Rec &x = cur.recs[o]; bool in = false;
            for (size_t i = 0; i + 1 < br.size(); i += 2) if (br[i] == x.depth && br[i + 1] == x.fn) in = true;
            if (in) { still.push_back(o); if (n.tlink == 0 || x.depth > n.tdepth) par = o; }
        }
        open.swap(still);
    }
    Added a; a.at = -1; a.par = -1; a.resist = -1; a.lat = a.lpar = a.lres = -1;
    if (keep) {
        if (par < 0 && n.tlink != 0) par = cur.find(n.tlink);
        if (par >= 0) { r.parent = cur.recs[par].stamp; r.root = cur.recs[par].root; if (cur.recs[par].outer != 0) r.outer = cur.recs[par].outer; }      // (perf stage 6: OUTER USE)
        a.at = (int32_t)cur.recs.size();
        // == perf stage 6 == (step 5b: THE BOUNDARY, jstore.h) in the readers' list, or kept out of it with its number
        if (out_kind >= 0 && n.kind == out_kind) r.ox = cur.nout++;
        else { r.lp = cur.ln++; if (r.lp == 0) cur.lfirst = r.stamp; cur.llast = r.stamp; }
        a.lat = r.lp;
        bool was_bad = cur.bad;
        cur.recs.push_back(r); cur.index_last();
        if (cur.bad && !was_bad) { bad_new = cur.bad_why; bad_s = r.stamp; bad_lo = cur.lo; bad_hi = cur.hi; }      // (A GENERATION GONE BAD, jstore.h)
#ifdef JT_TEST
        late_s0 = late_s; late_f0 = late_f;      // (the planted fault 2's stale answer)
#endif
        late_s = r.stamp; late_f = r.frame;      // (THE STORE'S LATEST RECORD, jstore.h)
        if (par >= 0) { push_kid(par, a.at); a.par = par; if (ck_on) ck_pend.push_back(par); if (r.lp >= 0) a.lpar = cur.recs[par].lp; }      // (THE BOUNDARY: a kid the list holds, onto a parent's kids the list holds)
        if ((n.flags & 2) == 0) open.push_back(a.at);
    }
    Rec &w = keep ? cur.recs[a.at] : r;
    if (n.kind == k_action) damage(w, n);
    // (the old tree's tba_jnResisted) a kept note: the Resisted routine's timer under an add shows the add resisted
    if (keep && resist && n.kind == k_timer && w.parent != 0 && !fr.empty() && (n.f0 >= 0 ? n.f0 : fn_of(fr[0])) == s_resisted) {
        int32_t p = cur.find(w.parent);
        if (p >= 0 && cur.recs[p].kind == k_fxadd) { cur.recs[p].resisted = 1; a.resist = p; a.lres = cur.recs[p].lp; }
    }
    a.fn = w.fn; a.parent = w.parent; a.root = w.root; a.cause = w.cause; a.cause_ix = w.cause_ix; a.dmg = w.dmg; a.inv = w.inv; a.skip_ix = sk;
    return a;
}
#ifdef JT_TEST
int32_t Store::put(const Note &n, int32_t parent, int32_t root, int32_t inv, int32_t dmg, bool resisted)
{
    Rec r = {}; r.stamp = n.stamp; r.frame = n.frame; r.kind = n.kind; r.i0 = n.i0; r.i1 = n.i1; r.depth = n.depth; r.tlink = n.tlink; r.stack = n.stack; r.fn = fn_kind(n.kind);
    r.parent = parent; r.root = root; r.inv = inv; r.dmg = (uint8_t)dmg; r.resisted = resisted; r.kid0 = r.kidz = -1; r.ox = -1; r.lp = cur.ln++;
    const std::vector<int32_t> &fr = stacks[n.stack]; r.cause = fr.empty() ? 0 : fr[0]; r.cause_ix = fr.empty() ? -1 : 0;
    int32_t at = (int32_t)cur.recs.size(); cur.recs.push_back(r); cur.index_last();
    int32_t p = parent ? cur.find(parent) : -1; if (p >= 0) push_kid(p, at);
    cur.recs[(size_t)at].outer = outer_rule(at);
    return at;
}
#endif
void Store::tie(int32_t at, int32_t parent, int32_t root, bool pushed)
{
    if (at < 0 || at >= (int32_t)cur.recs.size()) return;
    cur.recs[at].parent = parent; cur.recs[at].root = root;
    if (pushed) { int32_t p = cur.find(parent); if (p >= 0) push_kid(p, at); }
    int32_t o = outer_rule(at);      // (perf stage 6, OUTER USE: worked out again, and carried down where it changed)
    if (o != cur.recs[at].outer) { cur.recs[at].outer = o; outer_down(at); }
}
// ---- OUTER USE (jstore.h): the parent's when not 0, else the record's own stamp when it is a skill, else 0 (the old walk:
// journal.hx tba_dvUseOf0 until perf stage 6's step 1, journal_jwcheck.hx's tba_jwkUse0 now)
int32_t Store::outer_rule(int32_t at) const
{
    const Rec &r = cur.recs[at];
    int32_t p = r.parent != 0 ? cur.find(r.parent) : -1;
    if (p >= 0 && cur.recs[p].outer != 0) return cur.recs[p].outer;
    return r.kind == k_skill ? r.stamp : 0;
}
// a record's answer changed: each kid whose parent it still is (a re-tied kid stays on its old parent's kids, as the readers'
// list keeps it) works its own out again, and so on down while answers change. Bounded, so a loop in the tree ends
void Store::outer_down(int32_t at)
{
    od_todo.clear(); od_todo.push_back(at);
    size_t steps = 0, cap = cur.recs.size() * 2 + 16;
    while (!od_todo.empty() && steps++ < cap) {
        int32_t x = od_todo.back(); od_todo.pop_back(); int32_t xs = cur.recs[x].stamp;
        kids(x, [&](int32_t k) { Rec &y = cur.recs[k]; if (y.parent != xs) return; int32_t o = outer_rule(k); if (o != y.outer) { y.outer = o; od_todo.push_back(k); } });
    }
}
// ---- THE WALKS UP A RECORD'S PARENTS (jstore.h)
int32_t Store::kind_set(const int32_t *ids, int n)
{
    std::vector<int32_t> k(ids, ids + (n > 0 ? n : 0));
    std::sort(k.begin(), k.end()); k.erase(std::unique(k.begin(), k.end()), k.end());
    for (size_t i = 0; i < ksets.size(); i++) if (ksets[i] == k) return (int32_t)i;
    ksets.push_back(k); return (int32_t)ksets.size() - 1;
}
int32_t Store::nearest(int g, int32_t at, int32_t set, int32_t d0, int32_t n, int32_t *looked, int32_t *last) const
{
    const Gen &G = gen(g);
    if (last) *last = -1;
    if (set < 0 || set >= (int32_t)ksets.size()) return -2;      // (a set it did not make: not asked, the walk answers)
    if (at < 0 || at >= (int32_t)G.recs.size()) return -1;
    const std::vector<int32_t> &ks = ksets[set]; int32_t x = at;
    for (int32_t i = 0; i < d0 && x >= 0; i++) x = G.recs[x].parent != 0 ? G.find(G.recs[x].parent) : -1;
    for (int32_t i = 0; i < n && x >= 0; i++) {
        if (last) *last = x;
        if (std::binary_search(ks.begin(), ks.end(), G.recs[x].kind)) { if (looked) *looked = i + 1; return x; }
        x = G.recs[x].parent != 0 ? G.find(G.recs[x].parent) : -1;
    }
    return -1;
}
// ---- (perf stage 6, step 5b) THE BOUNDARY's questions (jstore.h)
void Store::counts(int g, std::vector<int32_t> &out) const
{
    const Gen &G = gen(g); int32_t n = (int32_t)G.recs.size(), tm = 0, lk = 0;
    std::vector<int32_t> kk, kv, rk, rv; std::vector<uint8_t> mark((size_t)n, 0);
    auto cnt = [](std::vector<int32_t> &k, std::vector<int32_t> &v, int32_t x) { size_t i = 0; while (i < k.size() && k[i] != x) i++; if (i == k.size()) { k.push_back(x); v.push_back(1); } else v[i]++; };
    for (int32_t i = 0; i < n; i++) {
        const Rec &r = G.recs[(size_t)i];
        cnt(kk, kv, r.kind);
        if (r.parent == 0) cnt(rk, rv, r.kind);
        if (r.tlink != 0) { int32_t q = G.find(r.tlink); if (q >= 0) mark[(size_t)q] = 1; }
    }
    for (int32_t i = 0; i < n; i++) if (G.recs[(size_t)i].kind == k_timer) { tm++; if (mark[(size_t)i]) lk++; }
    out.clear(); out.push_back(n); out.push_back(tm); out.push_back(lk);
    out.push_back((int32_t)kk.size()); for (size_t i = 0; i < kk.size(); i++) { out.push_back(kk[i]); out.push_back(kv[i]); }
    out.push_back((int32_t)rk.size()); for (size_t i = 0; i < rk.size(); i++) { out.push_back(rk[i]); out.push_back(rv[i]); }
}
int32_t Store::ended(int g, int32_t stamp, int32_t &frame) const
{
    const std::vector<int32_t> &e = gen(g).ends; frame = 0;
    for (size_t i = e.size(); i >= 4; i -= 4) if (e[i - 4] == stamp) { frame = e[i - 2]; return e[i - 3]; }
    return 0;
}
void Store::ends_after(int g, int32_t after, std::vector<int32_t> &out) const
{
    const std::vector<int32_t> &e = gen(g).ends; out.clear();
    for (size_t i = 0; i + 3 < e.size(); i += 4) if (e[i + 3] > after) out.insert(out.end(), e.begin() + (long)i, e.begin() + (long)i + 4);
}
void Store::of_kind(int g, int32_t kind, int32_t after, int32_t upto, std::vector<int32_t> &out) const
{
    const Gen &G = gen(g); out.clear();
    for (int32_t i = G.after(after), z = (int32_t)G.recs.size(); i < z; i++) {
        const Rec &r = G.recs[(size_t)i];
        if (upto != 0 && r.stamp > upto) break;
        if (r.kind == kind) out.push_back(i);
    }
}
int32_t Store::first_off_skip(int g, int32_t at)
{
    for (int32_t f : stacks[gen(g).recs[(size_t)at].stack]) if (!(frame_cls(f) & C_SKIP)) return fn_of(f);
    return 0;
}
// the bleed-out timer's scan: from the record on, in its frame, until a death's call: a timer whose first frame is the bleed-out's
int32_t Store::fade_after(int g, int32_t at)
{
    const Gen &G = gen(g);
    if (at < 0) return -1;
    for (int32_t i = at + 1; i < (int32_t)G.recs.size(); i++) {
        const Rec &x = G.recs[i];
        if (x.frame != G.recs[at].frame || x.kind == k_death) return -1;
        if (x.kind == k_timer && !stacks[x.stack].empty() && fn_of(stacks[x.stack][0]) == s_bleed) return i;
    }
    return -1;
}

// ---- THE TREE CHECKED AFTER THE READERS' CHANGES (jstore.h)
const std::vector<int32_t> &Store::check_hand(const int32_t *stamps, const int32_t *parents, int n)
{
    ck_at.swap(ck_pend); ck_pend.clear();      // (the parents the adds pushed a kid onto)
    for (int i = 0; i < n; i++) {
        int32_t at = stamps[i] == NOT_INT ? -1 : cur.find(stamps[i]); if (at < 0) continue;
        ck_at.push_back(at);
        int32_t p1 = parents[i] != NOT_INT && parents[i] != 0 ? cur.find(parents[i]) : -1, p2 = cur.recs[at].parent != 0 ? cur.find(cur.recs[at].parent) : -1;
        if (p1 >= 0) ck_at.push_back(p1);
        if (p2 >= 0) ck_at.push_back(p2);
    }
    // (perf stage 6, step 5b: THE BOUNDARY) only the records the readers' list holds: one kept out of it has no object
    ck_at.erase(std::remove_if(ck_at.begin(), ck_at.end(), [&](int32_t a) { return cur.recs[(size_t)a].lp < 0; }), ck_at.end());
    std::sort(ck_at.begin(), ck_at.end()); ck_at.erase(std::unique(ck_at.begin(), ck_at.end()), ck_at.end());
    return ck_at;
}
const std::vector<int32_t> &Store::check_all()
{
    ck_at.clear(); ck_pend.clear();
    for (int32_t at = 0, n = count(); at < n; at++) if (cur.recs[(size_t)at].lp >= 0) ck_at.push_back(at);      // (THE BOUNDARY: the list's records)
    return ck_at;
}
static std::string num(int32_t v) { return std::to_string(v); }
bool Store::check(int32_t at, const TreeIn &in, bool end, std::string &row)
{
    row.clear();
    if (at < 0 || at >= count()) return false;
    (end ? ck_end_n : ck_hand_n)++;
    const Rec &s = cur.recs[at]; std::string d;
    if (!in.has || in.stamp != s.stamp) d = "place " + num(s.lp >= 0 ? s.lp : at) + ": the store's record " + num(s.stamp) + ", the readers' " + (in.has ? "record " + num(in.stamp) : std::string("none"));
    else if (!in.ints) d = "record " + num(s.stamp) + ": its parent or root is not an Int";
    else {
        if (in.parent != s.parent) d += ", parent " + num(in.parent) + " not the store's " + num(s.parent);
        if (in.root != s.root) d += ", root " + num(in.root) + " not the store's " + num(s.root);
        int32_t i = 0; bool same = true;      // (the kids by stamp, in the order they were added; step 5b, THE BOUNDARY: the ones the list holds)
        kids(at, [&](int32_t k) { if (cur.recs[k].lp < 0) return; if (i >= in.nk || in.kids[i] != cur.recs[k].stamp) same = false; i++; });
        if (!same || i != in.nk) {
            std::string ka, kb; i = 0;
            for (int32_t j = 0; j < in.nk; j++) ka += (j ? "," : "") + (in.kids[j] == NOT_INT ? std::string("?") : num(in.kids[j]));
            kids(at, [&](int32_t k) { if (cur.recs[k].lp < 0) return; kb += (i++ ? "," : "") + num(cur.recs[k].stamp); });
            d += ", kids [" + ka + "] not the store's [" + kb + "]";
        }
        // (perf stage 6, OUTER USE) the old walk's kept answer, where the object has one; and the store's own answer against
        // its parent's, which finds one a tie did not carry down
        if (in.outer != NOT_INT) { ck_walk_n++; if (in.outer != s.outer) d += ", outer use " + num(in.outer) + " (the old walk's) not the store's " + num(s.outer); }
        int32_t ow = outer_rule(at);
        if (ow != s.outer) d += ", the store's outer use " + num(s.outer) + " not " + num(ow) + " from its parent";
        if (!d.empty()) d = "record " + num(s.stamp) + ": " + d.substr(2);
    }
    if (d.empty()) return false;
    ck_diffs++;
    if (ck_rows < 40) { ck_rows++; row = "the tree after the readers' changes: " + d; }
    return true;
}
std::string Store::check_summary(int why, int copies, int forced)
{
    static const char *const whys[] = {"", "; the list not swept: its records are not the store's", ""};      // (perf stage 6, step 1: "the old path had the battle" retired with the old path)
    const char *w = why >= 0 && why <= CK_NONE ? whys[why] : "";
    std::string t;
    if (ck_hand_n || ck_end_n || copies || *w)
        t = "the tree after the readers' changes, at the list's end: " + std::to_string(ck_hand_n) + " records checked at the hand-offs, " + std::to_string(ck_end_n) + " at the end, "
            + std::to_string(ck_diffs) + " differences; " + num(copies) + " kids lists made afresh in place of one the dll could not push onto (" + num(forced) + " of them forced by the checker)" + w
            + (ck_walk_n ? "; delivery's outer use: the old walk's kept answer compared at " + std::to_string(ck_walk_n) + " of the records checked" : std::string());      // (perf stage 6)
    ck_hand_n = ck_end_n = ck_diffs = 0; ck_rows = 0; ck_walk_n = 0;
    return t;
}

// ---- the jn_rec row (journal.hx tba_jnText, the same text)
static void put_int(std::string &o, int32_t v) { char b[16]; snprintf(b, sizeof b, "%d", (int)v); o += b; }
void row_text(const RowIn &in, std::string &o)
{
    o.clear();
    put_int(o, in.stamp); o += " f"; put_int(o, in.frame); o += ' '; o += in.kind;
    if (*in.dmg) { o += " ("; o += in.dmg; o += ')'; }
    if (*in.who) { o += ' '; o += in.who; }
    if (*in.name) { o += ": "; o += in.name; }
    o += " | parent "; if (in.parent == 0) o += "none"; else put_int(o, in.parent);
    o += ", root ";
    if (in.root != 2) o += "itself";
    else { put_int(o, in.rt_stamp); o += ' '; o += in.rt_kind; if (*in.rt_who) { o += ' '; o += in.rt_who; } if (*in.rt_name) { o += ": "; o += in.rt_name; } }
    if (in.tlink != 0) { o += ", under timer "; put_int(o, in.tlink); }
    if (strcmp(in.kind, "fx.add") == 0) o += in.resisted ? "; resisted" : (in.landed ? "; landed" : "; not landed");
    o += " | cause "; o += *in.cause ? in.cause : "none";
    o += " | depth "; put_int(o, in.depth);
}

}  // namespace jt

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): the Store above, its texts as UTF-8
#define JT_API extern "C" __declspec(dllexport)
using namespace jt;
static Note note_of(const int32_t *v) { Note n; n.stamp = v[0]; n.frame = v[1]; n.kind = v[2]; n.flags = v[3]; n.i0 = v[4]; n.i1 = v[5]; n.depth = v[6]; n.tlink = v[7]; n.tdepth = v[8]; n.stack = v[9]; n.brk = v[10]; n.ci = v[11]; n.f0 = v[12]; n.interp = v[13]; return n; }
JT_API void *jt_new() { return new Store(); }
JT_API void jt_free(void *s) { delete (Store *)s; }
JT_API int jt_str(void *s, const char *t, int n) { return ((Store *)s)->str(t, (size_t)n); }
JT_API int jt_text(void *s, int id, char *out, int cap) { const std::string &t = ((Store *)s)->text(id); int n = (int)t.size(); if (n < cap) memcpy(out, t.data(), (size_t)n); return n; }
JT_API int jt_stack(void *s, const int32_t *ids, int n) { return ((Store *)s)->stack(ids, n); }
JT_API int jt_bracket(void *s, const int32_t *v, int n) { return ((Store *)s)->bracket(v, n); }
JT_API void jt_kinds(void *s, const int32_t *ids, int n) { ((Store *)s)->set_kinds(ids, n); }
JT_API void jt_lists(void *s, const int32_t *a, int na, const int32_t *b, int nb) { ((Store *)s)->set_lists(a, na, b, nb); }
JT_API void jt_battle(void *s) { ((Store *)s)->battle(); }
JT_API void jt_reset(void *s, int last_frame) { ((Store *)s)->reset(last_frame); }
JT_API int jt_why(void *s, const int32_t *note, int up) { return ((Store *)s)->why(note_of(note), up != 0); }
// out: at, par, resist, fn, parent, root, cause_ix, cause, dmg, inv, skip_ix; (perf stage 6, step 5b: THE BOUNDARY) lat, lpar, lres
JT_API void jt_add(void *s, const int32_t *note, int keep, int resist, int32_t *out)
{
    Added a = ((Store *)s)->add(note_of(note), keep != 0, resist != 0);
    out[0] = a.at; out[1] = a.par; out[2] = a.resist; out[3] = a.fn; out[4] = a.parent; out[5] = a.root; out[6] = a.cause_ix; out[7] = a.cause; out[8] = a.dmg; out[9] = a.inv; out[10] = a.skip_ix;
    out[11] = a.lat; out[12] = a.lpar; out[13] = a.lres;
}
JT_API int jt_put(void *s, const int32_t *v, int stack)
{
    jt::Note n = {}; n.stamp = v[0]; n.frame = v[1]; n.kind = v[2]; n.i0 = v[3]; n.i1 = v[4]; n.depth = v[5]; n.tlink = v[6]; n.stack = stack;
    return ((jt::Store *)s)->put(n, v[7], v[8], v[9], v[10], v[11] != 0);
}
JT_API int jt_whole(double d, int32_t *out) { return whole(d, *out) ? 1 : 0; }      // (fix/float-stamps: a Float box's value as the store reads one, jstore.h A NUMBER FROM THE READERS)
JT_API int jt_gen(void *s, int n, int first, int last) { return ((Store *)s)->gen_of(n, first, last); }
// (perf stage 6, step 5b) THE BOUNDARY (jstore.h): the kind kept out of the list (a string id, -1 none); a record's place in the
// list (Gen::lfind: -1 none, -3 kept out); its list place and out number (out[0], out[1]) by its store place; the health
// counts (their length, into out up to cap); the kids of a record in generation g, every one (their count, places into out
// up to cap); the first record above a stamp; the first function off the skip list
JT_API void jt_set_out(void *s, int kind) { ((Store *)s)->set_out(kind); }
JT_API int jt_lfind(void *s, int g, int stamp) { return ((Store *)s)->gen(g).lfind(stamp); }
JT_API void jt_lp(void *s, int g, int at, int32_t *out) { const Rec &r = ((Store *)s)->gen(g).recs[(size_t)at]; out[0] = r.lp; out[1] = r.ox; }
JT_API int jt_counts(void *s, int g, int32_t *out, int cap) { static std::vector<int32_t> v; ((Store *)s)->counts(g, v); for (int i = 0; i < (int)v.size() && i < cap; i++) out[i] = v[(size_t)i]; return (int)v.size(); }
JT_API int jt_kids_all(void *s, int g, int at, int32_t *out, int cap) { int n = 0; ((Store *)s)->kids_g(g, at, [&](int32_t k) { if (n < cap) out[n] = k; n++; }); return n; }
JT_API int jt_after(void *s, int g, int stamp) { return ((Store *)s)->gen(g).after(stamp); }
JT_API int jt_gen_count(void *s, int g) { return (int)((Store *)s)->gen(g).recs.size(); }
JT_API int jt_of_kind(void *s, int g, int kind, int after, int upto, int32_t *out, int cap) { static std::vector<int32_t> v; ((Store *)s)->of_kind(g, kind, after, upto, v); for (int i = 0; i < (int)v.size() && i < cap; i++) out[i] = v[(size_t)i]; return (int)v.size(); }
JT_API int jt_ended(void *s, int g, int stamp, int32_t *frame) { int32_t f = 0; int h = ((Store *)s)->ended(g, stamp, f); if (frame) *frame = f; return h; }      // (THE TIMERS' ENDS)
JT_API int jt_ends(void *s, int g, int after, int32_t *out, int cap) { static std::vector<int32_t> v; ((Store *)s)->ends_after(g, after, v); for (int i = 0; i < (int)v.size() && i < cap; i++) out[i] = v[(size_t)i]; return (int)v.size(); }
JT_API int jt_fs(void *s, int g, int at) { return ((Store *)s)->first_off_skip(g, at); }
// a record's fields by its store place: stamp, frame, kind, parent, root, tlink, cause, lp, depth, dmg, resisted, ox, flags, i0, i1, tdepth, fn, inv, stack
JT_API void jt_rec(void *s, int g, int at, int32_t *out)
{
    const Rec &r = ((Store *)s)->gen(g).recs[(size_t)at];
    out[0] = r.stamp; out[1] = r.frame; out[2] = r.kind; out[3] = r.parent; out[4] = r.root; out[5] = r.tlink; out[6] = r.cause; out[7] = r.lp; out[8] = r.depth; out[9] = r.dmg;
    out[10] = r.resisted; out[11] = r.ox; out[12] = r.flags; out[13] = r.i0; out[14] = r.i1; out[15] = r.tdepth; out[16] = r.fn; out[17] = r.inv; out[18] = r.stack;
}
JT_API int jt_out_of(void *s) { return ((Store *)s)->out_of(); }
JT_API int jt_find(void *s, int g, int stamp) { return ((Store *)s)->gen(g).find(stamp); }
// (perf stage 6, step 5b's step 1) STORE PLACES AS THE READERS' MEASURE and THE STORE'S LATEST RECORD (jstore.h): a bound in
// generation g; its newest stamp; the latest record's stamp and frame (out[0], out[1]); the planted faults' bits (above)
JT_API int jt_bound(void *s, int g, int stamp, int d) { return ((Store *)s)->gen(g).bound(stamp, d); }
JT_API int jt_newest(void *s, int g) { return ((Store *)s)->gen(g).newest(); }
JT_API int jt_newest_frame(void *s, int g) { return ((Store *)s)->gen(g).newest_frame(); }
JT_API void jt_latest(void *s, int32_t *out) { out[0] = ((Store *)s)->latest_stamp(); out[1] = ((Store *)s)->latest_frame(); }
JT_API void jt_plant_set(int bits) { jt_plant = bits; }
// A GENERATION GONE BAD (jstore.h): why (BAD_*, 0 nothing new), with the stamp, the first and the last indexed (out[0] to out[2])
JT_API int jt_take_bad(void *s, int32_t *out) { return ((Store *)s)->take_bad(out[0], out[1], out[2]); }
JT_API void jt_tie(void *s, int at, int parent, int root, int pushed) { ((Store *)s)->tie(at, parent, root, pushed != 0); }
JT_API int jt_fade(void *s, int g, int at) { return ((Store *)s)->fade_after(g, at); }
JT_API int jt_span(void *s, int g, int32_t *out) { return ((Store *)s)->span(g, out[0], out[1]) ? 1 : 0; }
JT_API int jt_count(void *s) { return ((Store *)s)->count(); }
JT_API int jt_last_frame(void *s) { return ((Store *)s)->last_frame(); }
JT_API int jt_open(void *s, int32_t *out, int cap) { const std::vector<int32_t> &o = ((Store *)s)->open_list(); int n = (int)o.size(); for (int i = 0; i < n && i < cap; i++) out[i] = o[i]; return n; }
// a record's tree, for the C++ interface's test: parent, root, root's place, kids count, then the kids' places
JT_API int jt_tree(void *s, int at, int32_t *out, int cap)
{
    Store *S = (Store *)s; const Rec &r = S->rec(at); int n = 4;
    out[0] = r.parent; out[1] = r.root; out[2] = S->root_of(at); out[3] = 0;
    S->kids(at, [&](int32_t k) { if (n < cap) out[n] = k; n++; out[3]++; });
    return n;
}
// (perf stage 6) OUTER USE and THE WALKS UP A RECORD'S PARENTS: a record's outer use in generation g; a kind set from its
// kinds' string ids; the nearest record of a set's kinds (its place, -1 none)
JT_API int jt_outer(void *s, int g, int at) { Store *S = (Store *)s; return at >= 0 && at < (int)S->gen(g).recs.size() ? S->outer_of(g, at) : -1; }
JT_API int jt_kset(void *s, const int32_t *ids, int n) { return ((Store *)s)->kind_set(ids, n); }
JT_API int jt_near(void *s, int g, int at, int set, int d0, int n) { return ((Store *)s)->nearest(g, at, set, d0, n); }
// THE TREE CHECKED AFTER THE READERS' CHANGES: the checker on; a hand-off's places or every record's (their count; then
// jt_ck_places); one record against what the host read (v: has, stamp, ints, parent, root, end, and from perf stage 6 the
// old walk's kept outer use, NOT_INT none; kids its kids list's entries), the row's text into out and its length returned,
// -1 the same, 0 a difference past the 40 rows; the list's end's counts (the row's length, 0 nothing to say). A text longer
// than cap is cut to it; its whole length is returned
static int put_text(const std::string &t, char *out, int cap) { int n = (int)t.size(); memcpy(out, t.data(), (size_t)(n < cap ? n : cap)); return n; }
JT_API void jt_ck_on(void *s, int on) { ((Store *)s)->check_on(on != 0); }
JT_API int jt_ck_hand(void *s, const int32_t *stamps, const int32_t *parents, int n) { return (int)((Store *)s)->check_hand(stamps, parents, n).size(); }
JT_API int jt_ck_all(void *s) { return (int)((Store *)s)->check_all().size(); }
JT_API void jt_ck_places(void *s, int32_t *out) { const std::vector<int32_t> &p = ((Store *)s)->check_places(); for (size_t i = 0; i < p.size(); i++) out[i] = p[i]; }
JT_API int jt_ck(void *s, int at, const int32_t *v, const int32_t *kids, int nk, char *out, int cap)
{
    TreeIn in; in.has = v[0] != 0; in.stamp = v[1]; in.ints = v[2] != 0; in.parent = v[3]; in.root = v[4]; in.kids = kids; in.nk = nk; in.outer = v[6];
    static std::string row;
    if (!((Store *)s)->check(at, in, v[5] != 0, row)) return -1;
    return put_text(row, out, cap);
}
JT_API int jt_ck_summary(void *s, int why, int copies, int forced, char *out, int cap) { return put_text(((Store *)s)->check_summary(why, copies, forced), out, cap); }
// the jn_rec row's text: the fields as RowIn's, its texts as UTF-8
JT_API int jt_row(const int32_t *nums, const char *const *texts, char *out, int cap)
{
    RowIn in; in.stamp = nums[0]; in.frame = nums[1]; in.parent = nums[2]; in.tlink = nums[3]; in.depth = nums[4]; in.resisted = nums[5] != 0; in.landed = nums[6] != 0; in.root = nums[7]; in.rt_stamp = nums[8];
    in.kind = texts[0]; in.dmg = texts[1]; in.who = texts[2]; in.name = texts[3]; in.cause = texts[4]; in.rt_kind = texts[5]; in.rt_who = texts[6]; in.rt_name = texts[7];
    static std::string o; row_text(in, o);
    int n = (int)o.size(); if (n < cap) memcpy(out, o.data(), (size_t)n);
    return n;
}
#endif
