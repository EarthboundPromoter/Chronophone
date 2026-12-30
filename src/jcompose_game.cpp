// jcompose_game.cpp - the composer (jcompose.h) in the game: its family's row (nat.h), and the entries the readers ask
// (src\readers\journal_compose.hx). Each entry that reads records first takes the ones handed off since the last (jc_take):
// a record's words from the readers' list, a timer's place alone. The answers' items become the readers' lines, metas and
// play log rows here, so the readers only put them in place.
#include "nat.h"
#include "jcompose.h"
#include "jstates.h"
#include "jwords.h"
#include <stdlib.h>
static jc::Composer *jc_c;
static jt::Answer jc_out;
static jz::States *jc_z;      // (the units' states and the turn order between looks)
static jw::Words *jc_w;       // (the capture)
static bool jc_ready(const std::vector<std::vector<int32_t>> &t)
{
    if (!jc_c) { jc_c = new jc::Composer(*jt_s, *ji_s, *jr_r, *js_s); jc_z = new jz::States(nat_host()); jc_w = new jw::Words(*jt_s, *ji_s, *jr_r, *js_s, nat_host()); }
    if (t.size() != jc::Composer::T_N + 1) return false;      // (the composer's, then the capture's: the mechanics table's fields)
    std::vector<std::string> m; for (int32_t s : t.back()) m.push_back(jt_s->text(s)); jc_w->table(m);
    return nat_take_tables(*jc_c, std::vector<std::vector<int32_t>>(t.begin(), t.end() - 1));
}
const NatFamily jc_family = {"compose", "the one composer in the dll", "tba_jcTables", "tba_jcOn", "tba_jcCapN tba_jcStateN tba_jcToldN tba_jcLookN tba_jcFiredN tba_jcRunN tba_jcQuietN tba_jcHandN tba_jcHealthN",
    "tba_jcTables()", jc_ready, 0, "that look's lines of the composer not made", "inputs reads strikes"};

bool jc_use_action(int32_t st) { return jc_c && jc_c->use_action(st); }

enum { F_WHO, F_NAME, F_LANDED, F_PIC, F_JA, F_AT, F_UN, F_ST, F_U, F_EV, F_MA, F_MI, F_KIND, F_FAM, F_RS, F_CL, F_RL, F_FULL, F_N };
static int jc_f[F_N];
static value jc_get(value o, int f)
{
    static const char *const nm[F_N] = {"who", "name", "landed", "pic", "ja", "at", "un", "st", "u", "ev", "ma", "mi", "kind", "fam", "rs", "cl", "rl", "full"};
    if (!jc_f[F_WHO]) for (int i = 0; i < F_N; i++) jc_f[i] = hx_id(nm[i]);
    return hx_get(o, jc_f[f]);
}
static int32_t jc_num(value v) { bool ok = true; int32_t n = jt_whole(v, &ok); return ok ? n : 0; }
static bool jc_flag(value v) { double d = 0; return v && hx_num_of(v, &d) && d != 0; }
static std::string jc_text(value v) { return hx_type(v) == 3 ? hx_to_string(v) : std::string(); }
static value jc_str(const std::string &s) { return hx_str(s.c_str()); }
// the records handed off and not taken yet, of battle bn: false, the list is not the store's current one
static bool jc_take(value recs, value bn)
{
    if (!jc_c || jt_gen(recs) != 0) return false;
    if (jc_c->taken() > jt_s->count()) jc_c->battle(INT32_MIN);      // (the store begun again within the battle's number)
    jc_c->battle(jc_num(bn));
    static const int32_t k_timer = jt_s->kind_id("timer");
    for (int32_t at = jc_c->taken(), z = jt_s->count(); at < z; at++) {
        const jt::Rec &x = jt_s->rec(at); value o = x.kind == k_timer || x.lp < 0 ? 0 : hx_array_i(recs, x.lp);
        if (!o) { jc_c->take("", "", true, "", 0); continue; }
        int32_t an = 0; value ja = jc_get(o, F_JA);
        if (ja) { an = jc_num(jc_get(ja, F_AT)); value un = jc_get(ja, F_UN); if (hx_type(un) == 5) for (int i = 0, n = hx_array_size(un); i < n; i++) { int32_t s = jc_num(hx_array_i(un, i)); if (s > an) an = s; } }
        jc_c->take(jc_text(jc_get(o, F_WHO)), jc_text(jc_get(o, F_NAME)), jc_flag(jc_get(o, F_LANDED)), jc_text(jc_get(o, F_PIC)), an < 0 ? 0 : an);
    }
    jc_c->intake();
    return true;
}
// a list of the answer's whole numbers at k, its count first
static value jc_nums(const jt::Answer &a, size_t &k)
{
    value l = hx_array_new(); for (int32_t n = a.v[k++]; n > 0; n--) hx_array_push(l, hx_int(a.v[k++])); return l;
}
static void jc_row(const jt::Answer &a, size_t &k) { jn_row(a.text_of(k).c_str(), a.text_of(k + 1)); k += 2; }
static value jc_meta(int32_t ma, int32_t mi, value ev, value kind, const char *fam, value cl, value rl)
{
    jc_get(0, F_WHO); value m = hx_obj_new();
    hx_set(m, jc_f[F_MA], hx_int(ma)); hx_set(m, jc_f[F_MI], hx_int(mi)); hx_set(m, jc_f[F_EV], ev); hx_set(m, jc_f[F_KIND], kind); hx_set(m, jc_f[F_FAM], hx_str(fam));
    hx_set(m, jc_f[F_CL], cl); hx_set(m, jc_f[F_RL], rl); return m;
}
// an answer's line as the look's output record and its meta (journal.hx tba_dvMeta), each onto its list
static void jc_line(const jt::Answer &a, size_t &k, value es, value ms)
{
    int32_t ma = a.v[k], mi = a.v[k + 1]; value kind = jc_str(a.text_of(k + 2)), rl = jc_str(a.text_of(k + 3)), tx = jc_str(a.text_of(k + 4)), fu = jc_str(a.text_of(k + 5)); k += 6;
    value ev = hx_array_new(); for (int32_t n = a.v[k++]; n > 0; n--) hx_array_push(ev, jc_str(a.text_of(k++)));
    value cl = jc_nums(a, k), e = hx_array_new();
    hx_array_push(e, hx_str("Q")); hx_array_push(e, hx_str("combat")); hx_array_push(e, hx_str("word")); hx_array_push(e, tx); hx_array_push(e, hx_str(""));
    hx_array_push(es, e); value m = jc_meta(ma, mi, ev, kind, "c", cl, rl); hx_set(m, jc_f[F_FULL], fu); hx_array_push(ms, m);
}
// tba_jcLookN(records, battle, decided): the look's records taken, then the strikes' decisions since the last look (each a
// list of stamps); the stamps of the timers waited for, for the readers to ask the game of; null, the list is not the store's
static value jc_look_m(value *a, int n)
{
    if (n < 3) return 0;
    try {
        if (!jc_take(a[0], a[1])) return 0;
        for (int i = 0, z = hx_array_size(a[2]); i < z; i++) {
            value d = hx_array_i(a[2], i); std::vector<int32_t> s; for (int j = 0, m = hx_array_size(d); j < m; j++) s.push_back(jc_num(hx_array_i(d, j)));
            if (!s.empty()) jc_c->said(s.data(), (int)s.size());
        }
        jc_out.clear(); jc_c->waiting(jc_out); return nat_list(jc_out);
    } catch (...) { nat_fault(jc_family); return 0; }
}
// tba_jcCapN(records handed over, battle, the full names' list): THE CAPTURE (jwords.h)
static value jc_cap_m(value *a, int n) { try { if (jc_w && n >= 3) jc_w->take((jr::Obj)a[0], (jr::Obj)a[1], (jr::Obj)a[2]); } catch (...) { nat_fault(jc_family); } return hx_int(0); }
// tba_jcStateN(battle, speech detail, the reports' level): what changed that no record carries (jstates.h), for the next run;
// the turn order's report, [its line, 1 when a new turn began], or null: the readers say when it is said
static value jc_state_m(value *a, int n)
{
    if (!jc_c || !jc_z || n < 3) return 0;
    try {
        jz::States &z = *jc_z; std::vector<std::string> fr, pr, aw, fo; std::vector<std::pair<std::string, int>> sl; int lv = jc_num(a[2]);
        auto obj = [](const std::string &id) { return jr_r->obj((jr::Obj)hx_str(id.c_str())); }; auto id = [](jr::Obj o) { return jc_text((value)jr_r->uid_of(o)); };
        jc_c->turns(fr, pr); for (const std::string &x : fr) if (!x.empty()) z.free_turn(obj(x)); for (const std::string &x : pr) if (!x.empty()) z.progress(obj(x));
        z.look((jr::Obj)a[0]);
        for (jr::Obj o : z.awake) aw.push_back(id(o)); for (auto &x : z.sleepy) sl.emplace_back(id(x.first), x.second); for (jr::Obj o : z.forms) fo.push_back(id(o));
        jc_c->news(aw, sl, fo, jc_num(a[1]));
        if (!z.move.any || lv <= 0) return 0;
        value r = hx_array_new(); hx_array_push(r, jc_str(jc_c->order(z.move.who ? id(z.move.who) : std::string(), z.move.was, z.move.now, z.move.stunned, lv))); hx_array_push(r, hx_int(z.move.new_turn ? 1 : 0)); return r;
    } catch (...) { nat_fault(jc_family); return 0; }
}
// tba_jcToldN(line): a line for the next run
static value jc_told_m(value *a, int n) { try { if (jc_c && n >= 1) jc_c->told(jc_text(a[0])); } catch (...) { nat_fault(jc_family); } return hx_int(0); }
// tba_jcFiredN(stamp): a timer waited for that the game has finished or dropped
static value jc_fired_m(value *a, int n) { try { if (jc_c && n >= 1) jc_c->fired(jc_num(a[0])); } catch (...) { nat_fault(jc_family); } return hx_int(0); }
// tba_jcRunN(as drawn, the strikes on, the battle ending): what is ready, composed: [null (the rows are written here), the lines, their metas]
static value jc_run_m(value *a, int n)
{
    if (!jc_c || n < 3) return 0;
    try {
        jc_c->run(jc_flag(a[0]), jc_flag(a[1]), jc_flag(a[2]), jc_out);
        value r = hx_array_new(), es = hx_array_new(), ms = hx_array_new();
        for (size_t k = 0, z = jc_out.size(); k < z;) { int32_t it = jc_out.v[k++]; if (it == jc::Composer::I_ROW) jc_row(jc_out, k); else if (it == jc::Composer::I_LINE) jc_line(jc_out, k, es, ms); else throw jr::Fault(); }
        hx_array_push(r, 0); hx_array_push(r, es); hx_array_push(r, ms); return r;
    } catch (...) { nat_fault(jc_family); return 0; }
}
// tba_jcQuietN(records, battle, decisions): the pictures family's decisions of a look (journal_pictures.hx: st, their stamps
// joined by commas; u, the unit; ev, each event's third its reason): the rows of the silences written; null
static value jc_quiet_m(value *a, int n)
{
    if (n < 3) return 0;
    try {
        if (!jc_take(a[0], a[1])) return 0;
        std::vector<jc::Composer::Pic> ds;
        for (int i = 0, z = hx_array_size(a[2]); i < z; i++) {
            value d = hx_array_i(a[2], i); jc::Composer::Pic p; p.unit = jc_get(d, F_U) != 0;
            std::string st = jc_text(jc_get(d, F_ST)); for (const char *c = st.c_str(); *c;) { char *e; long v = strtol(c, &e, 10); if (e == c) { c++; continue; } p.recs.push_back((int32_t)v); c = e; }
            value ev = jc_get(d, F_EV); if (hx_type(ev) == 5) for (int j = 0, m = hx_array_size(ev); j < m; j++) p.why.push_back(jc_text(hx_array_i(hx_array_i(ev, j), 2)));
            ds.push_back(p);
        }
        jc_c->quiet(ds, jc_out);
        for (size_t k = 0, z = jc_out.size(); k < z;) { if (jc_out.v[k++] != jc::Composer::I_ROW) throw jr::Fault(); jc_row(jc_out, k); }
        return 0;
    } catch (...) { nat_fault(jc_family); return 0; }
}
// tba_jcHandN(records, battle, lines, metas, newest, as drawn, the strikes on, dev): THE HAND-IN (jcompose.h): each output record handed to
// the queue and its meta (null none): [null (the rows are written here), the lines kept in order, their metas, the lines whose text is joined and
// their new texts]
static value jc_hand_m(value *a, int n)
{
    if (!jc_c || n < 8) return 0;
    try {
        if (!jc_take(a[0], a[1])) return 0;      // (the look that threw before the composer's: journal.hx tba_dvFail)
        std::vector<jc::Composer::Line> ls; int32_t nw = jc_num(a[4]);
        for (int i = 0, z = hx_array_size(a[2]); i < z; i++) {
            value m = hx_array_i(a[3], i); jc::Composer::Line l; l.text = jc_text(hx_array_i(hx_array_i(a[2], i), 3)); l.meta = m != 0; l.has_recs = false;
            l.fam = "today"; l.kind = "line"; l.ma = l.mi = nw;
            if (m) {
                l.fam = jc_text(jc_get(m, F_FAM)); l.kind = jc_text(jc_get(m, F_KIND)); l.ma = jc_num(jc_get(m, F_MA)); l.mi = jc_num(jc_get(m, F_MI));
                value rs = jc_get(m, F_RS); if (hx_type(rs) == 5) { l.has_recs = true; for (int j = 0, y = hx_array_size(rs); j < y; j++) l.recs.push_back(jc_num(hx_array_i(rs, j))); }
            }
            ls.push_back(l);
        }
        jc_c->hand(ls, jc_flag(a[5]), jc_flag(a[6]), jc_flag(a[7]), jc_out);
        value r = hx_array_new(), es = hx_array_new(), ms = hx_array_new(), js = hx_array_new();
        for (size_t k = 0, z = jc_out.size(); k < z;) {
            int32_t it = jc_out.v[k++];
            if (it == jc::Composer::I_ROW) jc_row(jc_out, k);
            else if (it == jc::Composer::I_LINE) jc_line(jc_out, k, es, ms);
            else if (it == jc::Composer::I_KEEP) {
                int32_t i = jc_out.v[k++], own = jc_out.v[k++]; value rl = jc_str(jc_out.text_of(k++)), cl = jc_nums(jc_out, k), m = hx_array_i(a[3], i);
                if (!m) m = jc_meta(nw, nw, hx_array_new(), hx_str("line"), "today", cl, rl);
                else { hx_set(m, jc_f[F_CL], cl); hx_set(m, jc_f[F_RL], rl); if (own) hx_set(m, jc_f[F_FAM], hx_str("c")); }
                hx_array_push(es, hx_array_i(a[2], i)); hx_array_push(ms, m);
            }
            else if (it == jc::Composer::I_PASS) { int32_t i = jc_out.v[k++]; hx_array_push(es, hx_array_i(a[2], i)); hx_array_push(ms, hx_array_i(a[3], i)); }
            else if (it == jc::Composer::I_DROP) k++;
            else if (it == jc::Composer::I_JOIN) { value j = hx_array_new(); hx_array_push(j, hx_array_i(a[2], jc_out.v[k + 1])); hx_array_push(j, jc_str(jc_out.text_of(k + 2))); hx_array_push(js, j); k += 3; }
            else throw jr::Fault();
        }
        hx_array_push(r, 0); hx_array_push(r, es); hx_array_push(r, ms); hx_array_push(r, js); return r;
    } catch (...) { nat_fault(jc_family); return 0; }
}
// tba_jcHealthN(on): the composer's part of the battle's jn_health row
static value jc_health_m(value *a, int n) { try { return jc_c && n >= 1 ? jc_str(jc_c->health(jc_flag(a[0]))) : hx_str(""); } catch (...) { nat_fault(jc_family); return hx_str(""); } }
extern "C" {
__declspec(dllexport) void *tba_jcCapN__MULT() { return (void *)&jc_cap_m; }
__declspec(dllexport) void *tba_jcStateN__MULT() { return (void *)&jc_state_m; }
__declspec(dllexport) void *tba_jcToldN__MULT() { return (void *)&jc_told_m; }
__declspec(dllexport) void *tba_jcLookN__MULT() { return (void *)&jc_look_m; }
__declspec(dllexport) void *tba_jcFiredN__MULT() { return (void *)&jc_fired_m; }
__declspec(dllexport) void *tba_jcRunN__MULT() { return (void *)&jc_run_m; }
__declspec(dllexport) void *tba_jcQuietN__MULT() { return (void *)&jc_quiet_m; }
__declspec(dllexport) void *tba_jcHandN__MULT() { return (void *)&jc_hand_m; }
__declspec(dllexport) void *tba_jcHealthN__MULT() { return (void *)&jc_health_m; }
}
