// jinputs.cpp - the replay inputs in the dll (jinputs.h; perf stage 6, builder B). Built into lime.dll for the journal's
// builds (dev, ride) and into the test library (build.cmd test) beside the record store. A release compiles none of it.
//
// Each function below is journal.hx's REPLAY INPUTS function its comment names, with the same answers and the same rows,
// byte for byte: the script's lists (r.inp, the table's ck and cv, pend, pk and pv, lk and lv, set, sv) are the vectors
// and maps here. The texts are the hosts' (each value's Std.string), so nothing here formats a number.
#include "jinputs.h"
#include <stdio.h>
#include <string.h>

namespace ji {

bool clean(std::string &s)
{
    bool ch = false;
    for (char &c : s) {
        if (c == '|') { c = '/'; ch = true; }
        else if (c == '\t' || c == '\n') { c = ' '; ch = true; }
    }
    return ch;
}

Inputs::Inputs(jt::Store &s) : S(s)
{
    k_in = S.kind_id("jn_in"); k_id = S.kind_id("jn_id"); k_poll = S.kind_id("jn_poll"); k_look = S.kind_id("jn_look"); k_set = S.kind_id("jn_set");
}

// tba_jrTab: a new battle's table (tba_jrFreshT), the last battle's inputs kept beside this one's; fresh, the table only
bool Inputs::battle(int32_t n, bool fresh)
{
    if (!fresh && n == bn) return false;
    bn = n;
    if (!fresh) { cur = 1 - cur; gens[cur].clear(); }
    card_ids.clear(); cards_.clear(); card_ix.clear(); pend.clear();
    polls.clear(); lk.clear(); lv.clear(); looked_ = false; set_ = false; set_k.clear(); set_v.clear(); set_row_ = false; set_row.clear(); sv_ = 0;
    epoch_++;
    return true;
}

int32_t Inputs::key_of(const std::string &k)
{
    auto f = key_ix.find(k);
    if (f != key_ix.end()) return f->second;
    int32_t id = (int32_t)keys.size(); keys.push_back(k); key_ix.emplace(k, id);
    return id;
}

int32_t Inputs::find(int32_t stamp, int &g) const
{
    for (int i = 0; i < 2; i++) {
        g = i == 0 ? cur : 1 - cur;
        auto f = gens[g].first.find(stamp);
        if (f != gens[g].first.end()) return f->second;
    }
    return -1;
}

// tba_jrIn: the key's place kept when it is set again
void Inputs::in(int32_t stamp, const std::string &k, const std::string &v)
{
    int32_t key = key_of(k); int g = cur;
    int32_t at = find(stamp, g);
    Gen &G = gens[at < 0 ? cur : g];
    if (at < 0) { G.first.emplace(stamp, (int32_t)G.nodes.size()); G.nodes.push_back(Node{key, -1, v}); return; }
    for (;;) {
        Node &x = G.nodes[(size_t)at];
        if (x.key == key) { x.val = v; return; }
        if (x.next < 0) break;
        at = x.next;
    }
    int32_t nx = (int32_t)G.nodes.size();
    G.nodes.push_back(Node{key, -1, v});
    G.nodes[(size_t)at].next = nx;
}

const std::string *Inputs::get(int32_t stamp, const std::string &k) const
{
    int32_t key = key_find(k); int g = cur;
    if (key < 0) return nullptr;
    for (int32_t at = find(stamp, g); at >= 0; at = gens[g].nodes[(size_t)at].next)
        if (gens[g].nodes[(size_t)at].key == key) return &gens[g].nodes[(size_t)at].val;
    return nullptr;
}

// tba_jrCard: a new field or a changed value waits for the flush, and counts
bool Inputs::card(const std::string &id, const std::string &k, const std::string &v)
{
    bool fresh = false; int32_t c;
    auto f = card_ix.find(id);
    if (f == card_ix.end()) { c = (int32_t)card_ids.size(); card_ids.push_back(id); cards_.emplace_back(); card_ix.emplace(id, c); fresh = true; }
    else c = f->second;
    Card &x = cards_[(size_t)c];
    size_t j = 0; while (j < x.k.size() && x.k[j] != k) j++;
    if (j == x.k.size() || x.v[j] != v) {
        if (j == x.k.size()) { x.k.push_back(k); x.v.push_back(v); } else x.v[j] = v;
        pend.push_back(Pend{c, k, v}); sv_++;
    }
    return fresh;
}

const std::string *Inputs::card_of(const std::string &id, const std::string &k) const
{
    auto f = card_ix.find(id);
    if (f == card_ix.end()) return nullptr;
    const Card &x = cards_[(size_t)f->second];
    for (size_t j = 0; j < x.k.size(); j++) if (x.k[j] == k) return &x.v[j];
    return nullptr;
}

// tba_jrCardFlush: the changes grouped by id, the ids in the order first changed, each id's in the order they came
void Inputs::cards(bool log, jt::Answer &out)
{
    if (pend.empty()) return;
    if (log) {
        pend_ids.clear();
        for (const Pend &p : pend) { bool has = false; for (int32_t c : pend_ids) if (c == p.card) { has = true; break; } if (!has) pend_ids.push_back(p.card); }
        for (int32_t c : pend_ids) {
            out.sid(k_id); std::string &s = out.text(); s = card_ids[(size_t)c];
            for (const Pend &p : pend) if (p.card == c) { s += " | "; s += p.k; s += '='; s += p.v; }
        }
    }
    pend.clear();
}

// tba_jrPoll: kept by "id k"; a change counts, and its row is written when it comes
void Inputs::poll(const std::string &id, const std::string &k, const std::string &v, bool log, jt::Answer &out)
{
    std::string key = id; key += ' '; key += k;
    auto f = polls.find(key);
    if (f != polls.end() && f->second == v) return;
    if (f == polls.end()) polls.emplace(key, v); else f->second = v;
    sv_++;
    if (log) { out.sid(k_poll); std::string &s = out.text(); s = id; s += " | "; s += k; s += '='; s += v; }
}

const std::string *Inputs::polled(const std::string &id, const std::string &k) const
{
    std::string key = id; key += ' '; key += k;
    auto f = polls.find(key);
    return f == polls.end() ? nullptr : &f->second;
}

// tba_jrLookFlush, after its card flush: the look's row when anything was taken, and its inputs let go
void Inputs::look(bool log, const std::string &newest, jt::Answer &out)
{
    if (!looked_) return;
    if (log) {
        out.sid(k_look); std::string &s = out.text(); s = newest;
        for (size_t i = 0; i < lk.size(); i++) { s += " | "; s += lk[i]; s += '='; s += lv[i]; }
    }
    lk.clear(); lv.clear(); looked_ = false;
}

// tba_jrSetRow (tba_jnTail's first step): the battle's settings kept, the log on or off; its settings row, with log, at
// the first, and at a later hand (journal.hx tba_jrSetAgain) only when the settings differ from the battle's last row,
// that row beginning "again=1 | " (as the readers' own, tba_jrSetRow0)
void Inputs::set(const std::vector<std::string> &ks, const std::vector<std::string> &vs, bool log, jt::Answer &out)
{
    set_ = true;
    size_t n = ks.size() < vs.size() ? ks.size() : vs.size();
    set_k.assign(ks.begin(), ks.begin() + (ptrdiff_t)n); set_v.assign(vs.begin(), vs.begin() + (ptrdiff_t)n);
    if (!log) return;
    std::string &s = set_txt; s.clear();
    for (size_t i = 0; i < n; i++) { if (i > 0) s += " | "; s += set_k[i]; s += '='; s += set_v[i]; }
    if (set_row_ && s == set_row) return;
    out.sid(k_set); std::string &o = out.text(); o.clear();
    if (set_row_) o = "again=1 | ";
    o += s; set_row.swap(s); set_row_ = true;
}

// a setting as handed: the last of its key, as the replays read the row (jstore.py set_row). A reader file loaded again alone
// pushes its keys onto tba_jrSets again, each reading the same flag, so the two give the same value
const std::string *Inputs::setting(const std::string &k) const
{
    for (size_t i = set_k.size(); i-- > 0; ) if (set_k[i] == k) return &set_v[i];
    return nullptr;
}

// tba_jrInRows: each record's inputs in the order their keys were first set
void Inputs::in_rows(const int32_t *stamps, int n, jt::Answer &out)
{
    char b[16];
    for (int i = 0; i < n; i++) {
        int g = cur; int32_t at = find(stamps[i], g);
        if (at < 0) continue;
        out.sid(k_in); std::string &s = out.text();
        snprintf(b, sizeof b, "%d", stamps[i]); s = b;
        for (; at >= 0; at = gens[g].nodes[(size_t)at].next) { const Node &x = gens[g].nodes[(size_t)at]; s += " | "; s += keys[(size_t)x.key]; s += '='; s += x.val; }
    }
}

}  // namespace ji

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): the inputs on a store jt_new made. Texts in are
// the values' Std.string as the small evaluator makes it (cleaned here, as pump.cpp cleans them); texts out are copied to
// the caller's buffer (their length; -1 none). Rows are an answer, read with the nat_* functions (jnat.cpp) from ji_answer
#define JI_API extern "C" __declspec(dllexport)
namespace {
struct JiHost { ji::Inputs in; jt::Answer out; std::vector<std::string> ks, vs; explicit JiHost(jt::Store &s) : in(s) {} };
int put(const std::string *t, char *buf, int n) { if (!t) return -1; int m = (int)t->size(); if (n > 0) memcpy(buf, t->data(), (size_t)(m < n ? m : n)); return m; }
std::string cleaned(const char *v) { std::string s = v ? v : ""; ji::clean(s); return s; }
}
JI_API void *ji_new(void *store) { return new JiHost(*(jt::Store *)store); }
JI_API void ji_free(void *h) { delete (JiHost *)h; }
JI_API void *ji_inputs(void *h) { return &((JiHost *)h)->in; }      // (the reads family's inputs: jreads.cpp jr_new)
JI_API int ji_battle(void *h, int bn, int fresh) { return ((JiHost *)h)->in.battle(bn, fresh != 0) ? 1 : 0; }
JI_API int ji_bn(void *h) { return ((JiHost *)h)->in.battle_no(); }
JI_API void ji_in(void *h, int stamp, const char *k, const char *v) { ((JiHost *)h)->in.in(stamp, k, cleaned(v)); }
JI_API int ji_get(void *h, int stamp, const char *k, char *buf, int n) { return put(((JiHost *)h)->in.get(stamp, k), buf, n); }
JI_API int ji_card(void *h, const char *id, const char *k, const char *v) { return ((JiHost *)h)->in.card(id, k, cleaned(v)) ? 1 : 0; }
JI_API int ji_card_of(void *h, const char *id, const char *k, char *buf, int n) { return put(((JiHost *)h)->in.card_of(id, k), buf, n); }
JI_API int ji_cards(void *h, int log) { JiHost *j = (JiHost *)h; j->out.clear(); j->in.cards(log != 0, j->out); return (int)j->out.size(); }
JI_API int ji_poll(void *h, const char *id, const char *k, const char *v, int log) { JiHost *j = (JiHost *)h; j->out.clear(); j->in.poll(id, k, cleaned(v), log != 0, j->out); return (int)j->out.size(); }
JI_API int ji_polled(void *h, const char *id, const char *k, char *buf, int n) { return put(((JiHost *)h)->in.polled(id, k), buf, n); }
JI_API void ji_look_in(void *h, const char *k, const char *v) { ((JiHost *)h)->in.look_in(k, cleaned(v)); }
JI_API void ji_looked(void *h) { ((JiHost *)h)->in.looked(); }
JI_API int ji_look(void *h, int log, const char *newest) { JiHost *j = (JiHost *)h; j->out.clear(); j->in.look(log != 0, newest, j->out); return (int)j->out.size(); }
JI_API int ji_set_due(void *h) { return ((JiHost *)h)->in.set_due() ? 1 : 0; }
// the settings row: n keys and n values, each value's Std.string (cleaned here)
JI_API int ji_set(void *h, const char **ks, const char **vs, int n, int log)
{
    JiHost *j = (JiHost *)h; j->out.clear(); j->ks.clear(); j->vs.clear();
    for (int i = 0; i < n; i++) { j->ks.push_back(ks[i]); j->vs.push_back(cleaned(vs[i])); }
    j->in.set(j->ks, j->vs, log != 0, j->out); return (int)j->out.size();
}
// a setting as the battle's settings row handed it (Inputs::setting; -1: not handed)
JI_API int ji_setting(void *h, const char *k, char *buf, int n) { return put(((JiHost *)h)->in.setting(k ? k : ""), buf, n); }
JI_API int ji_in_rows(void *h, const int32_t *stamps, int n) { JiHost *j = (JiHost *)h; j->out.clear(); j->in.in_rows(stamps, n, j->out); return (int)j->out.size(); }
JI_API int ji_sv(void *h) { return ((JiHost *)h)->in.sv(); }
JI_API int ji_ids_n(void *h) { return (int)((JiHost *)h)->in.ids().size(); }
JI_API int ji_id(void *h, int i, char *buf, int n) { const std::vector<std::string> &v = ((JiHost *)h)->in.ids(); return i < 0 || i >= (int)v.size() ? -1 : put(&v[(size_t)i], buf, n); }
JI_API void *ji_answer(void *h) { return &((JiHost *)h)->out; }
#endif
