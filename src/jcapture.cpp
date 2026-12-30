// jcapture.cpp - capture-values' and capture-words' passes and walks in the dll (jcapture.h; perf stage 6, step 2:
// dev\PLAN_stage6.md section 13). Built into lime.dll for the journal's builds (dev, ride) and into the test library
// (build.cmd test) beside the record store (jstore.cpp), so they share one Store. A release compiles none of it, as it
// compiles none of the journal.
//
// Each part below is the readers' own pass its comment names (journal.hx tba_cvAns0, journal_capwords.hx tba_jrwAns0 and
// tba_jrwRest0), with the same records in the same order and the same answers: the script's record fields are the store's
// (kind, i1, the tree's parent, root and kids as the readers tie them, the frames), and its walks through tba_jnFind are
// walks through the store, where a chain ends at a parent the list does not hold, as tba_jnFind gives null. Nothing here
// allocates per record once its vectors have grown to a frame's needs.
//
// It names no kind and no function: the readers' tables (journal.hx tba_cpTables, which those passes use too) are handed
// over each time the readers load (tables(): pump.cpp nat_lookup in the game, jstore.py's capture family offline), so an
// edit to a table reaches both.
#include "jcapture.h"

namespace cp {

Capture::Capture(jt::Store &st) : S(st) {}
bool Capture::tables(const int32_t *ids, const int32_t *lens, int ntab)
{
    kcls.clear(); formfn.clear(); ready = false;
    if (ntab != T_N) return false;
    const int32_t *t[T_N]; int n[T_N];
    for (int i = 0, at = 0; i < T_N; i++) { n[i] = lens[i] < 0 ? 0 : lens[i]; t[i] = ids + at; at += n[i]; }
    for (int c = 0; c < T_FORMFN; c++)
        for (int i = 0; i < n[c]; i++) {
            int32_t id = t[c][i]; if (id < 0) continue;
            if (id >= (int32_t)kcls.size()) kcls.resize((size_t)id + 1, 0);
            kcls[(size_t)id] |= (uint16_t)(1u << c);
        }
    formfn.assign(t[T_FORMFN], t[T_FORMFN] + n[T_FORMFN]);
    set_pop = S.kind_set(t[T_POP], n[T_POP]); set_push = S.kind_set(t[T_PUSH], n[T_PUSH]); set_skill = S.kind_set(t[T_SKILL], n[T_SKILL]);
    ready = true;
    return true;
}
bool Capture::held(const int32_t *kept, int n) const
{
    for (int i = 0; i < n; i++) if (kept[i] < 0 || kept[i] >= S.count()) return false;
    return true;
}

// ---- CAPTURE-VALUES (journal.hx tba_cvAns0): its records, and the snapshot ties: a snapshot (T_SNAP) with no parent and a
// note's stamp in i1, under that note, its root the note's root as it stands once the ties before it are made (a note tied
// earlier in this answer gives the root it was tied with)
bool Capture::values(const int32_t *kept, int n, jt::Answer &out)
{
    out.clear();
    if (!ready || !held(kept, n)) return false;
    ov_at.clear(); ov_root.clear(); scr.clear();
    int ncv = 0;
    for (int i = 0; i < n; i++) {
        const jt::Rec &r = S.rec(kept[i]);
        if (!in(r.kind, T_CV)) continue;
        ncv++;
        if (in(r.kind, T_SNAP) && r.parent == 0 && r.i1 != 0) {
            int32_t sp = S.find(r.i1);
            if (sp < 0) continue;
            int32_t rt = S.rec(sp).root;
            for (size_t j = 0; j < ov_at.size(); j++) if (ov_at[j] == sp) rt = ov_root[j];
            scr.push_back(i); scr.push_back(S.rec(sp).stamp); scr.push_back(rt);
            ov_at.push_back(kept[i]); ov_root.push_back(rt);
        }
    }
    if (ncv == 0) return true;
    out.num((int32_t)(scr.size() / 3));
    for (int32_t v : scr) out.num(v);
    for (int i = 0; i < n; i++) if (in(S.rec(kept[i]).kind, T_CV)) out.num(i);
    return true;
}

// ---- CAPTURE-WORDS (journal_capwords.hx tba_jrwAns0)
bool Capture::words(const int32_t *kept, int n, const int32_t *tk, int ntk, bool second, jt::Answer &out)
{
    out.clear();
    if (!ready || !held(kept, n) || (second && ntk > 0 && !tk)) return false;
    if (!second) {
        // loop 1's records, each its class first: a push (T_PUSH), a delayed push (T_LATE, with its timer's parent's stamp),
        // a take (T_POP), tested in that order
        int n1 = 0; bool take = false;
        for (int i = 0; i < n; i++) {
            int32_t k = S.rec(kept[i]).kind;
            if (in(k, T_PUSH) || in(k, T_LATE)) n1++;
            else if (in(k, T_POP)) { n1++; take = true; }
        }
        out.num(n1); out.num(take ? 0 : 1);
        for (int i = 0; i < n; i++) {
            const jt::Rec &r = S.rec(kept[i]);
            if (in(r.kind, T_PUSH)) { out.num(0); out.num(i); }
            else if (in(r.kind, T_LATE)) {
                int32_t tm = r.tlink != 0 ? S.find(r.tlink) : -1, br = tm >= 0 && S.rec(tm).parent != 0 ? S.find(S.rec(tm).parent) : -1;
                out.num(1); out.num(i); out.num(br >= 0 ? S.rec(br).stamp : 0);
            } else if (in(r.kind, T_POP)) { out.num(2); out.num(i); }
        }
        size_t z = out.size();
        if (!take) loop2(kept, n, out);
        if (n1 == 0 && out.size() == z) out.clear();
        return true;
    }
    // after the pairing (tba_jrwAns0, tk given): a record of the frame after a take paired with its root moved,
    // whose root is that take's stamp, given the push's root; the pushes and takes themselves are not moved
    act.clear(); scr.clear();
    for (int i = 0; i < n; i++) {
        const jt::Rec &r = S.rec(kept[i]);
        if (in(r.kind, T_PUSH) || in(r.kind, T_LATE)) continue;
        if (in(r.kind, T_POP)) { for (int j = 0; j + 1 < ntk; j += 2) if (tk[j] == r.stamp) { act.push_back(tk[j]); act.push_back(tk[j + 1]); } }
        else if (!act.empty()) {
            for (size_t j = 0; j + 1 < act.size(); j += 2) if (act[j] == r.root) { scr.push_back(i); scr.push_back(act[j + 1]); break; }      // (the first, as indexOf)
        }
    }
    out.num((int32_t)(scr.size() / 2));
    for (int32_t v : scr) out.num(v);
    size_t z = out.size(); bool moved = !scr.empty();
    loop2(kept, n, out);      // (which uses scr again)
    if (!moved && out.size() == z) out.clear();
    return true;
}

// loop 2's records and their walks (journal_capwords.hx tba_jrwRest0), each by its table, tested in this order
void Capture::loop2(const int32_t *kept, int n, jt::Answer &out)
{
    for (int i = 0; i < n; i++) {
        int32_t at = kept[i]; const jt::Rec &r = S.rec(at); int32_t k = r.kind;
        if (in(k, T_WORD)) {
            // up to 8 records from the parent, until a push: the first take on the way, before the push
            int32_t ub = 0, b = S.nearest(0, at, set_push, 1, 8, &ub);
            int32_t p = S.nearest(0, at, set_pop, 1, b >= 0 ? ub - 1 : 8);
            out.num(0); out.num(i); out.num(p >= 0 ? S.rec(p).stamp : 0); out.num(b >= 0 ? 1 : 0);
        } else if (in(k, T_PIC)) { out.num(1); out.num(i); }
        else if (in(k, T_ADD)) {
            // its kids of the T_REMOVE kinds, in the order they were added; the frame's records from it on of the T_COUNT
            // kinds, which can change its count (the scan's other records only read a name, to no effect)
            out.num(2); out.num(i);
            int32_t m = 0; S.kids(at, [&](int32_t y) { if (in(S.rec(y).kind, T_REMOVE)) m++; });
            out.num(m); S.kids(at, [&](int32_t y) { if (in(S.rec(y).kind, T_REMOVE)) out.num(S.rec(y).stamp); });
            int32_t q = 0;
            for (int j = 0; j < n; j++) { const jt::Rec &x = S.rec(kept[j]); if (x.stamp >= r.stamp && in(x.kind, T_COUNT)) q++; }
            out.num(q);
            for (int j = 0; j < n; j++) { const jt::Rec &x = S.rec(kept[j]); if (x.stamp >= r.stamp && in(x.kind, T_COUNT)) out.num(j); }
        } else if (in(k, T_NUM)) { out.num(3); out.num(i); }
        else if (in(k, T_MEMBER)) {
            // a form change by its first frame's function (T_FORMFN); then the skill records within 64 from the parent, in order
            out.num(4); out.num(i);
            const std::vector<int32_t> &fr = S.frames(r.stack);
            bool fc = false;
            if (!fr.empty()) { int32_t f0 = S.fn_of(fr[0]); for (int32_t f : formfn) if (f == f0) fc = true; }
            if (!fc) { out.num(-1); continue; }
            scr.clear();
            int32_t left = 64, x = at;
            while (left > 0) { int32_t used = 0, f = S.nearest(0, x, set_skill, 1, left, &used); if (f < 0) break; scr.push_back(S.rec(f).stamp); left -= used; x = f; }
            out.num((int32_t)scr.size()); for (int32_t v : scr) out.num(v);
        }
    }
}

}  // namespace cp

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): a Capture on a store jt_new made. Its answer is read
// with the test library's nat_* functions (jnat.cpp), from cp_answer
#define CP_API extern "C" __declspec(dllexport)
namespace {
struct CpHost { cp::Capture c; jt::Answer out; explicit CpHost(jt::Store &s) : c(s) {} };
}
CP_API void *cp_new(void *store) { return new CpHost(*(jt::Store *)store); }
CP_API void cp_free(void *h) { delete (CpHost *)h; }
// the readers' tables (Capture::tables), as string ids of the store, flat with each table's length: 1 taken, 0 not
CP_API int cp_tables(void *h, const int32_t *ids, const int32_t *lens, int ntab) { return ((CpHost *)h)->c.tables(ids, lens, ntab) ? 1 : 0; }
// an answer (Capture::values, Capture::words): its length, -1 declined, -2 a fault
CP_API int cp_values(void *h, const int32_t *kept, int n)
{
    CpHost *c = (CpHost *)h;
    try { if (!c->c.values(kept, n, c->out)) return -1; }
    catch (...) { c->out.clear(); return -2; }
    return (int)c->out.size();
}
CP_API int cp_words(void *h, const int32_t *kept, int n, const int32_t *tk, int ntk, int second)
{
    CpHost *c = (CpHost *)h;
    try { if (!c->c.words(kept, n, tk, ntk, second != 0, c->out)) return -1; }
    catch (...) { c->out.clear(); return -2; }
    return (int)c->out.size();
}
CP_API void *cp_answer(void *h) { return &((CpHost *)h)->out; }
#endif
