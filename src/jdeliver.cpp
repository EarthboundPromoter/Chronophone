// jdeliver.cpp - the one queue every battle line waits in (jdeliver.h)
#include "jdeliver.h"
#include <algorithm>
#include <string.h>

namespace jd {

namespace {
bool among(const std::vector<std::string> &l, const std::string &v) { return std::find(l.begin(), l.end(), v) != l.end(); }
std::string joined_by(const std::vector<std::string> &l, const char *by) { std::string r; for (const std::string &x : l) r += (r.empty() ? "" : by) + x; return r; }
std::string clean(std::string s) { ji::clean(s); return s; }
}

void Queue::at(int32_t b, int32_t f, bool l) { bn = b; frame = f; log = l; }

// ---- the order
// by key: the major stamp, the minor, the turn it came. A line whose major is above its minor hangs on a record written
// after its own first (a reaction recorded inside a hit before the hit): it follows every line keyed at that major, and
// among such lines the minor decides
bool Queue::less_key(const Item &a, const Item &b)
{
    if (a.ma != b.ma) return a.ma < b.ma;
    bool ha = a.mi < a.ma, hb = b.mi < b.ma; int32_t am = ha ? a.ma : a.mi, bm = hb ? b.ma : b.mi;
    if (am != bm) return am < bm;
    if (ha != hb) return hb;
    return a.mi != b.mi ? a.mi < b.mi : a.sq < b.sq;
}
int32_t Queue::group_of(int32_t u) const
{
    for (int n = 0; n < 50; n++) { bool go = false; for (const auto &p : joined) if (p.first == u) { u = p.second; go = true; } if (!go) break; }
    return u;
}
// a record that acts on a unit or a side: no use's own action, no timer, no drawing, none of the game's plumbing
bool Queue::acts(const jt::Rec &r) const
{
    static const char *const ks[] = {"action", "fx.add", "fx.remove", "fx.clear", "stack.add", "stack.remove", "resist.add", "resist.remove", "buff", "swap", "shift",
                                     "member.add", "member.remove", "death.call", "interrupt", "sleep.start", "wake", "bleed", "invalidate"};
    const Str &k = S.text(r.kind); for (const char *x : ks) if (k == x) return k != "action" || !use_action(r.stamp);
    return false;
}
// his exception between uses a and b (a began first), up to a stamp: what tangles them, "" nothing. A pair asked again reads
// on from where it stopped
Queue::Str Queue::tangled(int32_t a, int32_t b, int32_t upto)
{
    Pair *p = nullptr; for (Pair &x : pairs) if (x.a == a && x.b == b) p = &x;
    if (!p) { Pair n = {a, b, b, Strs(), Strs()}; pairs.push_back(n); p = &pairs.back(); }
    const Str *actor = I.get(a, "u");
    int32_t lo = 0, hi = S.count(); while (lo < hi) { int32_t m = (lo + hi) / 2; if (S.rec(m).stamp < p->from) lo = m + 1; else hi = m; }
    for (int32_t i = lo, n = S.count(); i < n && S.rec(i).stamp <= upto; i++) {
        const jt::Rec &r = S.rec(i); if (!acts(r)) continue;
        int32_t g = group_of(r.outer); const Str *id = I.get(r.stamp, "u");
        if (g == b) {
            if (id) { if (!among(p->units, *id)) p->units.push_back(*id); } else if (const Str *l = I.get(r.stamp, "l")) { if (!among(p->sides, *l)) p->sides.push_back(*l); }
        } else if (g == a && (!p->units.empty() || !p->sides.empty())) {
            const Str *side = id ? I.card_of(*id, "side") : nullptr; Str st = std::to_string(r.stamp);
            if (id && among(p->units, *id)) return st + " on " + *id;
            if (actor && among(p->units, *actor)) return st + ", the actor " + *actor;
            if (side && among(p->sides, *side)) return st + " on " + *id + ", side " + *side;
        }
    }
    if (upto + 1 > p->from) p->from = upto + 1;
    return "";
}
void Queue::group(Item &x)
{
    battle_tab(); x.g = x.ma; x.gu = 0;
    int32_t at = x.fam == "today" && x.kind == "line" ? -1 : S.find(x.ma), u = at < 0 ? 0 : S.rec(at).outer;      // (in place: no record of its own)
    if (u) { x.g = x.gu = group_of(u); if (last_use.any && x.g < last_use.x.g) { x.g = x.ma; x.gu = 0; } }
    // each use whose order against x the grouping changes, asked once
    struct Ask { int32_t a, b, upto; }; std::vector<Ask> as;
    if (x.gu) for (const Item &y : q) if (y.gu && y.g != x.g && (x.g < y.g) != less_key(x, y)) {
        Ask k = {std::min(x.g, y.g), std::max(x.g, y.g), std::max(x.ma, y.ma)}; bool had = false;
        for (Ask &o : as) if (o.a == k.a && o.b == k.b) { had = true; o.upto = std::max(o.upto, k.upto); }
        if (!had) as.push_back(k);
    }
    for (const Ask &k : as) {
        int32_t a = group_of(k.a), b = group_of(k.b), lo_ = std::min(a, b), hi_ = std::max(a, b); if (a == b) continue;
        Str why = tangled(lo_, hi_, k.upto); if (why.empty()) continue;
        joined.emplace_back(hi_, lo_); pairs.clear();      // (a join changes which use a record's group is)
        for (Item &y : q) if (y.g == hi_) y.g = y.gu = lo_;
        if (x.g == hi_) x.g = x.gu = lo_;
        if (last.any && last.x.g == hi_) last.x.g = lo_;
        if (last_use.any && last_use.x.g == hi_) last_use.x.g = last_use.x.gu = lo_;
        std::vector<Item> was; was.swap(q); for (const Item &y : was) put(y);
        if (log) rows.emplace_back("jn_dvg", std::to_string(lo_) + " " + std::to_string(hi_) + " | joined: " + why);
    }
}
void Queue::put(const Item &x) { size_t i = q.size(); while (i > 0 && less(x, q[i - 1])) i--; q.insert(q.begin() + (long)i, x); }

// ---- in and out
void Queue::in(const Line &l)
{
    Item x; static_cast<Line &>(x) = l; x.sq = ++seq; x.at = frame; n_in++; fire_op();
    if (log) rows.emplace_back("jn_dvq", key(x) + " | " + x.fam + " " + x.kind + " | composed f" + std::to_string(x.at) + " | " + (x.ev.empty() ? Str("-") : joined_by(x.ev, ",")) + " | " + clean(x.text));
    if (log && !x.claims.empty()) rows.emplace_back("jn_cl", key(x) + " | " + x.claims);
    group(x);
    const Mark &m = x.gu ? last_use : last;      // (an open use's line is late only against a line of a use)
    if (m.any && less(x, m.x)) { drop(x, "late", n_late); return; }
    x.now = last_key.any && less_key(x, last_key.x); put(x);
}
void Queue::drop(const Item &x, const char *how, int32_t &n)
{
    bool is_late = &n == &n_late; out.push_back(x.id); n++;
    if (!is_late) {
        if (!last.any || less(last.x, x)) last.take(x);
        if (x.gu && (!last_use.any || less(last_use.x, x))) last_use.take(x);
        if (!last_key.any || less_key(last_key.x, x)) last_key.take(x);
    }
    Count *c = nullptr; for (Count &k : kinds) if (k.kind == x.kind) c = &k;
    if (!c) { kinds.emplace_back(); c = &kinds.back(); c->kind = x.kind; }
    int32_t f = frame - x.at; c->n++; c->frames += f; c->most = std::max(c->most, f);
    if (log || is_late || &n == &n_inord || &n == &n_back) {
        Strs es; for (const Str &v : x.ev) { auto i = fired.find(v); es.push_back(i != fired.end() ? v + "@f" + std::to_string(i->second) : v + " not fired"); }
        rows.emplace_back("jn_dv", key(x) + " | " + x.fam + " " + x.kind + " | composed f" + std::to_string(x.at) + " | " + (es.empty() ? Str("no display event") : joined_by(es, ", ")) + " | dropped f" + std::to_string(frame) + " " + how + " | " + clean(x.text));
    }
}
void Queue::run()
{
    fire_op();
    while (!q.empty()) {
        Item x = q.front(); bool shown = ready(x); if (!shown && !x.now) break;
        q.erase(q.begin()); if (!shown) drop(x, "late in order", n_inord); else if (x.ev.empty()) drop(x, "in place", n_place); else drop(x, "shown", n_shown);
    }
    op("r");
}
void Queue::all(Why w)
{
    static const char *const how[] = {"backstop", "turn", "menu", "end"}, *const ch[] = {"x", "t", "m", "e"};
    fire_op(); op(ch[w]); std::vector<Item> l; l.swap(q);
    for (const Item &x : l) if (ready(x)) { if (x.ev.empty()) drop(x, "in place", n_place); else drop(x, "shown", n_shown); } else if (x.now) drop(x, "late in order", n_inord); else drop(x, how[w], count_of(w));
}
void Queue::begin() { last = last_use = last_key = Mark(); op("n"); }

// ---- the display events (unit ids are a battle's: a new battle's events begin afresh)
void Queue::fire(const Str &name)
{
    if (fired_bn != bn) { fired_bn = bn; fired.clear(); fresh.clear(); op("b"); }
    if (fired.emplace(name, frame).second && log) fresh.emplace_back(name, frame);
}
void Queue::poll(const std::function<bool(const Str &)> &ask)
{
    Strs go; for (const Item &x : q) for (const Str &v : x.ev) if (!has(v) && !among(go, v) && ask(v)) go.push_back(v);
    for (const Str &v : go) fire(v);
    fire_op();
}
void Queue::fire_op()
{
    if (fresh.empty()) return; Strs s; for (const auto &e : fresh) s.push_back(e.first + "@" + std::to_string(e.second));
    op("f" + joined_by(s, ",")); fresh.clear();
}
Queue::Str Queue::ops(bool &any)
{
    any = false; for (const Str &s : steps) if (s != "r") any = true;
    Str r = "F" + std::to_string(frame) + ";" + joined_by(steps, ";"); steps.clear(); return r;
}
Queue::Str Queue::health()
{
    auto n = [](int32_t v) { return std::to_string(v); }; Str s;
    for (const Count &k : kinds) s += (s.empty() ? "" : ", ") + k.kind + " " + n(k.n) + " (frames from composition to drop: mean " + n(k.frames / k.n) + ", most " + n(k.most) + ")";
    s = "; delivery (journal_delivery on): " + n(n_in) + " outputs queued; dropped shown " + n(n_shown) + ", in place " + n(n_place) + ", at the hand-off not shown (backstop) " + n(n_back) + ", at the turn line " + n(n_turn)
        + ", at the menu " + n(n_menu) + ", at the battle's end " + n(n_end) + ", late " + n(n_late) + ", late in order " + n(n_inord) + "; by kind: " + (s.empty() ? Str("none") : s);
    n_in = n_shown = n_place = n_back = n_turn = n_menu = n_end = n_late = n_inord = 0; kinds.clear(); return s;
}

}  // namespace jd

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\deliver_test.py)
#include <set>
#define JD_API extern "C" __declspec(dllexport)
struct JdHost { std::set<int32_t> uses; jd::Queue q; JdHost(jt::Store &s, ji::Inputs &i) : q(s, i, [this](int32_t st) { return uses.count(st) != 0; }) {} };
JD_API void *jd_new(void *store, void *in) { return new JdHost(*(jt::Store *)store, *(ji::Inputs *)in); }
JD_API void jd_free(void *h) { delete (JdHost *)h; }
JD_API void jd_use(void *h, int stamp) { ((JdHost *)h)->uses.insert(stamp); }
JD_API void jd_at(void *h, int bn, int frame) { ((JdHost *)h)->q.at(bn, frame, true); }
JD_API void jd_battle(void *h) { ((JdHost *)h)->uses.clear(); }
JD_API void jd_in(void *h, int id, int ma, int mi, const char *kind, const char *fam, const char *ev, const char *text, const char *claims)
{
    jd::Queue::Line l; l.id = id; l.ma = ma; l.mi = mi; l.kind = kind; l.fam = fam; l.text = text; l.claims = claims;
    for (const char *p = ev; *p;) { const char *e = strchr(p, ','); if (!e) e = p + strlen(p); if (e > p) l.ev.emplace_back(p, e); p = *e ? e + 1 : e; }
    ((JdHost *)h)->q.in(l);
}
JD_API void jd_seq(void *h, int n) { ((JdHost *)h)->q.seq_for_test(n); }
JD_API void jd_handed(void *h, int n) { ((JdHost *)h)->q.handed(n); }
JD_API void jd_fire(void *h, const char *name) { ((JdHost *)h)->q.fire(name); }
JD_API void jd_step(void *h, int s) { jd::Queue &q = ((JdHost *)h)->q; if (s == 0) q.run(); else if (s == 5) q.begin(); else q.all((jd::Queue::Why)(s - 1)); }
JD_API void jd_poll(void *h, int (*ask)(const char *)) { ((JdHost *)h)->q.poll([ask](const std::string &v) { return ask(v.c_str()) != 0; }); }
JD_API int jd_ids(void *h, int32_t *out, int cap) { auto v = ((JdHost *)h)->q.ids(); for (int i = 0; i < (int)v.size() && i < cap; i++) out[i] = v[(size_t)i]; return (int)v.size(); }
JD_API int jd_size(void *h) { return (int)((JdHost *)h)->q.size(); }
// the lines to say, into out, and let go: their count
JD_API int jd_out(void *h, int32_t *out, int cap) { auto &o = ((JdHost *)h)->q.out; int n = (int)o.size(); for (int i = 0; i < n && i < cap; i++) out[i] = o[(size_t)i]; o.clear(); return n; }
// the rows, "kind\ttext\n" each, and let go: their length, -1 more than cap
JD_API int jd_rows(void *h, char *buf, int cap) { auto &r = ((JdHost *)h)->q.rows; std::string s; for (auto &x : r) s += x.first + "\t" + x.second + "\n"; r.clear(); if ((int)s.size() >= cap) return -1; memcpy(buf, s.c_str(), s.size() + 1); return (int)s.size(); }
JD_API int jd_ops(void *h, char *buf, int cap) { bool any = false; std::string s = ((JdHost *)h)->q.ops(any); if (!any) s.clear(); if ((int)s.size() >= cap) return -1; memcpy(buf, s.c_str(), s.size() + 1); return (int)s.size(); }
#endif
