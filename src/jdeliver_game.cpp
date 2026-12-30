// jdeliver_game.cpp - the queue (jdeliver.h) in the game: its family's row (nat.h) and the entries the look's end asks
// (src\readers\journal.hx DELIVERY). The queued lines, the readers' output records, are held here until they are said. Each
// entry's first three arguments: the battle's number, the look's frame, whether play log rows are written.
#include "nat.h"
#include "jdeliver.h"
#include <stdlib.h>
static jd::Queue *jd_q;
static value *jd_e;                                       // (rooted: the queued lines, each at its number)
static std::unordered_map<int32_t, bool> jd_watch;        // the timers waited for: whether the end of each will be noted
static int32_t jd_bn = -1;
static bool jd_ready(const std::vector<std::vector<int32_t>> &)
{
    if (!jd_q) { jd_q = new jd::Queue(*jt_s, *ji_s, jc_use_action); jd_e = hx_root(hx_array_new()); }
    return true;
}
const NatFamily jd_family = {"deliver", "the queue in the dll", "tba_dvLook", "tba_dqOn", "tba_dqInN tba_dqFireN tba_dqPollN tba_dqStepN tba_dqLinesN tba_dqSizeN tba_dqEndN tba_dqHealthN",
    0, jd_ready, 0, "that look's lines said without the queue", "inputs reads compose"};

static int32_t jd_num(value v) { bool ok = true; int32_t n = jt_whole(v, &ok); return ok ? n : 0; }
static bool jd_flag(value v) { double d = 0; return v && hx_num_of(v, &d) && d != 0; }
static std::string jd_text(value v) { return hx_type(v) == 3 ? hx_to_string(v) : std::string(); }
static bool jd_at(value *a, int n, int want)
{
    if (!jd_q || n < want) return false;
    int32_t bn = jd_num(a[0]); if (bn != jd_bn) { jd_bn = bn; jd_watch.clear(); }
    jd_q->at(bn, (int32_t)g.frames, jd_flag(a[2])); return true;
}
// the lines the queue gave up, in order
static value jd_said()
{
    value l = hx_array_new(); for (int32_t i : jd_q->out) hx_array_push(l, hx_array_i(*jd_e, i));
    jd_q->out.clear(); if (jd_q->size() == 0) *jd_e = hx_array_new();
    return l;
}
// tba_dqInN(.., lines, their metas (null none), the newest record's stamp): the lines said at once, being late
static value jd_in_m(value *a, int n)
{
    if (!jd_at(a, n, 6)) return 0;
    try {
        static int f[5]; static const char *const nm[5] = {"ma", "mi", "ev", "kind", "fam"}; if (!f[0]) for (int i = 0; i < 5; i++) f[i] = hx_id(nm[i]);
        static int f_cl = hx_id("cl"), f_rl = hx_id("rl"); int z = hx_array_size(a[3]), nw = jd_num(a[5]);
        for (int i = 0; i < z; i++) {
            value e = hx_array_i(a[3], i), m = hx_array_i(a[4], i); jd::Queue::Line l; l.id = hx_array_size(*jd_e); hx_push(*jd_e, e);
            l.text = jd_text(hx_array_i(e, 3)); l.ma = l.mi = nw; l.kind = "line"; l.fam = "today"; std::string cl;
            if (m) {
                l.ma = jd_num(hx_get(m, f[0])); l.mi = jd_num(hx_get(m, f[1])); l.kind = jd_text(hx_get(m, f[3])); l.fam = jd_text(hx_get(m, f[4]));
                value ev = hx_get(m, f[2]); for (int j = 0, y = hx_array_size(ev); j < y; j++) l.ev.push_back(jd_text(hx_array_i(ev, j)));
                value c = hx_get(m, f_cl); if (hx_type(c) == 5) { for (int j = 0, y = hx_array_size(c); j < y; j++) cl += (j ? "," : "") + std::to_string(jd_num(hx_array_i(c, j))); l.claims = jd_text(hx_get(m, f_rl)) + " | " + cl; }
            }
            jd_q->in(l);
        }
        jd_q->handed(z); return jd_said();
    } catch (...) { nat_fault(jd_family); return a[3]; }
}
// tba_dqFireN(.., name): a display event happened
static value jd_fire_m(value *a, int n) { try { if (jd_at(a, n, 4)) jd_q->fire(jd_text(a[3])); } catch (...) { nat_fault(jd_family); } return hx_int(0); }
// a downing's or a revive's event: whether its pose or rise has begun. A downing: the knocked-out pose (the sprite plays
// "dead", CharacterActor.startBattleAnimation_KO), or none to come (dead, up again, or no bleed-out). A revive: the unit not
// downed and its sprite no longer "dead"
static bool jd_stands(const std::string &v)
{
    jr::Host &H = nat_host(); size_t u = v.find('u'); jr::Obj c = jr_r->obj(H.text(v.substr(u == std::string::npos ? 2 : u)));
    if (H.kind(c) != jr::V_OBJ || H.is_true(H.get(c, jr::F_DEAD))) return true;
    std::string an; bool drawn = H.text_of(H.get(H.get(H.get(c, jr::F_ASPRITE), jr::F_ANIMATION), jr::F_NAME), an), down = H.is_true(H.get(c, jr::F_DOWNED));
    return v[0] == 'd' ? !drawn || an == "dead" || !down || !H.is_true(H.get(c, jr::F_BLEEDSOUT)) : !down && !(drawn && an == "dead");
}
// tba_dqPollN(..): the events waited for looked at. [1 when a wait has nothing that will wake the next look (a downing's
// pose, a revive's rise), 0 none, then each event only the readers can tell: a timer ended or not watched, an anchor's line]
static value jd_poll_m(value *a, int n)
{
    if (!jd_at(a, n, 3)) return 0;
    try {
        std::vector<std::string> theirs; bool self = false;
        jd_q->poll([&](const std::string &v) {
            if (v.compare(0, 2, "js") == 0) return false;      // (fired by its number's drawing)
            if (v.compare(0, 2, "dn") == 0 || v.compare(0, 2, "rv") == 0) { bool go = jd_stands(v); if (!go) self = true; return go; }
            if (v[0] == 't' || v.compare(0, 2, "df") == 0) {
                int32_t st = atoi(v.c_str() + (v[0] == 't' ? 1 : 2));
                if (v[0] == 'd') { int32_t at = jt_s->find(st), f = at < 0 ? -1 : jt_s->fade_after(0, at); if (f < 0) return true; st = jt_s->rec(f).stamp; }      // (no fade to wait for)
                auto w = jd_watch.find(st); if (w == jd_watch.end()) w = jd_watch.emplace(st, hooks_journal_watch((long)st)).first;
                int32_t fr = 0; if (w->second && jt_s->ended(0, st, fr) == 0) return false;      // (its end note will wake the look)
            }
            for (const std::string &x : theirs) if (x == v) return false;
            theirs.push_back(v); return false;
        });
        value l = hx_array_new(); hx_array_push(l, hx_int(self ? 1 : 0)); for (const std::string &v : theirs) hx_array_push(l, hx_str(v.c_str())); return l;
    } catch (...) { nat_fault(jd_family); return 0; }
}
// tba_dqStepN(.., step): 0 the head said while it is ready; 1 all, at the hand-off; 2 the turn line; 3 the menu; 4 the battle's
// end; 5 a new battle begun. The lines to say, in order
static value jd_step_m(value *a, int n)
{
    if (!jd_at(a, n, 4)) return 0;
    try { int s = jd_num(a[3]); if (s == 0) jd_q->run(); else if (s == 5) jd_q->begin(); else jd_q->all((jd::Queue::Why)(s - 1)); return jd_said(); }
    catch (...) { nat_fault(jd_family); return 0; }
}
// tba_dqLinesN(): the lines queued
static value jd_lines_m(value *, int) { try { value l = hx_array_new(); if (jd_q) for (int32_t i : jd_q->ids()) hx_array_push(l, hx_array_i(*jd_e, i)); return l; } catch (...) { nat_fault(jd_family); return 0; } }
// tba_dqEndN(..): the look over: [the look's steps for its play log row, null none]; the rows written
static value jd_end_m(value *a, int n)
{
    if (!jd_at(a, n, 3)) return 0;
    try {
    bool any = false; std::string s = jd_q->ops(any); value l = hx_array_new(); hx_array_push(l, any ? hx_str(s.c_str()) : 0);
    for (const auto &x : jd_q->rows) jn_row(x.first.c_str(), x.second);
    jd_q->rows.clear(); return l;
    } catch (...) { nat_fault(jd_family); return 0; }
}
// tba_dqSizeN(): how many are queued
static value jd_size_m(value *, int) { return hx_int(jd_q ? (int)jd_q->size() : 0); }
static value jd_health_m(value *, int) { try { return hx_str(jd_q ? jd_q->health().c_str() : ""); } catch (...) { nat_fault(jd_family); return hx_str(""); } }
extern "C" {
__declspec(dllexport) void *tba_dqInN__MULT() { return (void *)&jd_in_m; }
__declspec(dllexport) void *tba_dqFireN__MULT() { return (void *)&jd_fire_m; }
__declspec(dllexport) void *tba_dqPollN__MULT() { return (void *)&jd_poll_m; }
__declspec(dllexport) void *tba_dqStepN__MULT() { return (void *)&jd_step_m; }
__declspec(dllexport) void *tba_dqLinesN__MULT() { return (void *)&jd_lines_m; }
__declspec(dllexport) void *tba_dqSizeN__MULT() { return (void *)&jd_size_m; }
__declspec(dllexport) void *tba_dqEndN__MULT() { return (void *)&jd_end_m; }
__declspec(dllexport) void *tba_dqHealthN__MULT() { return (void *)&jd_health_m; }
}
