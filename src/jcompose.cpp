// jcompose.cpp - the one composer (jcompose.h). In four parts: the record table (what a record says), the claims and the
// line, the rules (uses, numbers, states), the schedule and the hand-in. The rulings are named as dev\RULINGS.md and
// TimeBreak\reviews\2026-12-12\RULINGS_2026-12-12.md number them.
#include "jcompose.h"
#include <algorithm>
#include <utility>

namespace jc {

typedef std::string Str;
typedef std::vector<Str> Strs;

// ---- small text helpers
static bool begins(const Str &s, const char *p) { return s.compare(0, strlen(p), p) == 0; }
static bool ends(const Str &s, const Str &e) { return s.size() >= e.size() && s.compare(s.size() - e.size(), e.size(), e) == 0; }
static bool has(const Str &s, const Str &w) { return s.find(w) != Str::npos; }
static bool has(const Strs &l, const Str &x) { return std::find(l.begin(), l.end(), x) != l.end(); }
template <class T> static bool in_list(const std::vector<T> &l, const T &x) { return std::find(l.begin(), l.end(), x) != l.end(); }
static Str num(int32_t n) { return std::to_string(n); }
static Str times(int32_t n) { return n > 1 ? " x" + num(n) : Str(); }
static Str joined(const Strs &v, const char *sep) { Str r; for (size_t i = 0; i < v.size(); i++) { if (i) r += sep; r += v[i]; } return r; }
static Str lower(Str s) { for (char &c : s) if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a'); return s; }
static Str upper(Str s) { for (char &c : s) if (c >= 'a' && c <= 'z') c = (char)(c - 'a' + 'A'); return s; }
static Str trim(const Str &s) { size_t a = 0, b = s.size(); while (a < b && (unsigned char)s[a] <= ' ') a++; while (b > a && (unsigned char)s[b - 1] <= ' ') b--; return s.substr(a, b - a); }
static Strs split(const Str &s, const char *sep) { Strs r; size_t n = strlen(sep), a = 0, e; while ((e = s.find(sep, a)) != Str::npos) { r.push_back(s.substr(a, e - a)); a = e + n; } r.push_back(s.substr(a)); return r; }
static Str before(const Str &s, char c) { size_t i = s.find(c); return i == Str::npos ? s : s.substr(0, i); }
// letters only, lower case: "Non-Combatant" and the class NonCombatant are one name
static Str bare(const Str &s) { Str r; for (char c : s) { if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a'); if (c >= 'a' && c <= 'z') r += c; } return r; }
// a sentence's end
static Str dot(const Str &s) { return !s.empty() && (s.back() == '.' || s.back() == '!' || s.back() == '?') ? s : s + "."; }
// a text's leading whole number; false: none
static bool whole(const Str &s, int32_t &out)
{
    size_t i = 0; while (i < s.size() && (unsigned char)s[i] <= ' ') i++;
    bool neg = false; if (i < s.size() && (s[i] == '-' || s[i] == '+')) { neg = s[i] == '-'; i++; }
    int64_t v = 0; size_t d = i; for (; i < s.size() && s[i] >= '0' && s[i] <= '9' && v < 4000000000LL; i++) v = v * 10 + (s[i] - '0');
    if (i == d) return false;
    out = (int32_t)(neg ? -v : v); return true;
}
static int32_t magnitude(int32_t v) { return v < 0 ? -v : v; }
template <class T> static void drop(std::vector<T> &l, const T &x) { auto f = std::find(l.begin(), l.end(), x); if (f != l.end()) l.erase(f); }
static const char *const ALLIES = "n:All allies", *const ENEMIES = "n:All enemies";
static bool side_id(const Str &id) { return id == ALLIES || id == ENEMIES; }

// ==== THE TABLES
Composer::Composer(jt::Store &s, ji::Inputs &i, jr::Reads &r, js::Strikes &k) : S(s), I(i), W(r), J(k)
{
    static const struct { const char *n; Kind k; } ks[] = {{"skill", K_SKILL}, {"skill.finish", K_FINISH}, {"turn.start", K_TURNSTART}, {"turn.end", K_TURNEND},
        {"action", K_ACTION}, {"invalidate", K_INVALIDATE}, {"fx.add", K_FXADD}, {"fx.remove", K_FXREMOVE}, {"fx.clear", K_FXCLEAR}, {"resist.add", K_RESADD},
        {"resist.remove", K_RESREMOVE}, {"stack.add", K_STADD}, {"stack.remove", K_STREMOVE}, {"word", K_WORD}, {"word.fall", K_WORDFALL}, {"timer", K_TIMER},
        {"num.queue", K_NUM}, {"mp.adjust", K_MP}, {"hp.adjust", K_HP}, {"swap", K_SWAP}, {"shift", K_SHIFT}, {"buff", K_BUFF}, {"interrupt", K_INTERRUPT},
        {"bleed", K_BLEED}, {"sleep.start", K_SLEEP}, {"wake", K_WAKE}, {"pic", K_PIC}, {"pic.atlas", K_PICATLAS}, {"pic.sprite", K_PICSPRITE},
        {"member.add", K_MEMADD}, {"member.remove", K_MEMREMOVE}, {"death.call", K_DEATHCALL},
        {"banner", K_BANNER}, {"pic.attack", K_PIC}, {"pic.gadget", K_PIC}};
    for (const auto &x : ks) kinds[S.kind_id(x.n)] = x.k;
    for (const char *x : {"pop.buff", "pop.obuff", "pop.debuff", "pop.odebuff"}) kinds[S.kind_id(x)] = K_POP;
    // the kinds no line says: a hit's HP and sleep meter (its number says the hit), a use's HP given up, the popups' plumbing
    // (the buff record carries the word), turn progress, charges, instability, supplies, attributes set, skills learned, uses
    // counted, free turns removed, the units' snapshots
    for (const char *x : {"fire", "drawn", "teams", "hp.sacrifice", "sleep.adjust", "buff.late", "tp.add",
                          "tp.forward", "charge.add", "charge.remove", "instab", "supplies", "attr.set", "skill.learn", "use.add", "free.remove", "unit.snap"}) kinds[S.kind_id(x)] = K_SILENT;
}
bool Composer::tables(const int32_t *ids, const int32_t *lens, int ntab)
{
    ready = false;
    if (ntab != T_N) return false;
    const int32_t *t[T_N]; int c[T_N];
    for (int i = 0, at = 0; i < T_N; i++) { c[i] = lens[i] < 0 ? 0 : lens[i]; t[i] = ids + at; at += c[i]; }
    if (c[T_PIC] % 3 || c[T_ATTR] % 2) return false;
    pics.clear(); attr.clear(); hitw.clear(); otherw.clear(); causes.clear();
    for (const auto &x : {std::make_pair("stunned", std::make_pair("Stunned", "stun")), {"poisoned", {"Poisoned", "poison"}}, {"bleeding", {"Bleeding", "bleed"}},
                          {"burning", {"Burning", "burn"}}, {"interrupted", {"Interrupted", "interrupt"}}, {"free_turn", {"Free turn", "free turn"}}, {"resist", {"Resist", "resist"}}})
        pics[x.first] = std::make_pair(Str(x.second.first), Str(x.second.second));
    for (int i = 0; i < c[T_PIC]; i += 3) pics[S.text(t[T_PIC][i])] = std::make_pair(S.text(t[T_PIC][i + 1]), S.text(t[T_PIC][i + 2]));
    for (int i = 0; i < c[T_ATTR]; i += 2) attr[S.text(t[T_ATTR][i])] = S.text(t[T_ATTR][i + 1]);
    for (int i = 0; i < c[T_HITW]; i++) hitw.push_back(S.text(t[T_HITW][i]));
    for (int i = 0; i < c[T_OTHERW]; i++) otherw.push_back(S.text(t[T_OTHERW][i]));
    ready = true;
    return true;
}
void Composer::battle(int32_t b)
{
    if (b == bn) return;
    bn = b; cur = 0; step_root = 0;
    recs.clear(); uses.clear(); waits.clear(); pend.clear(); wd.clear(); blanks.clear(); defer.clear(); hloss.clear(); lives.clear(); led.clear(); hsay.clear(); chans.clear(); t_parts.clear(); t_use = 0; fin.clear(); dead.clear(); downs.clear(); swaps.clear(); moved.clear();
    pairs.clear(); b_hold.clear(); fx.clear(); fx_no.clear(); fx_gone.clear(); resist.clear(); sl.clear(); arr.clear(); stand_sv = INT32_MIN;
    n_out = n_recs = n_twice = n_sil = n_old = n_mute = n_adopt = 0; c_rule.clear(); c_mute.clear(); c_old.clear(); c_fb.clear();
}
void Composer::take(const Str &who, const Str &name, bool landed, const Str &pic, int32_t anchor)
{
    int32_t at = (int32_t)recs.size();
    if (at >= S.count()) return;
    const jt::Rec &x = S.rec(at);
    recs.emplace_back(); R &r = recs.back();
    r.at = at; r.stamp = x.stamp; r.frame = x.frame; r.parent = x.parent; r.root = x.root; r.inv = x.inv; r.cause = x.cause; r.dmg = x.dmg; r.resisted = x.resisted != 0;
    auto k = kinds.find(x.kind); r.k = k == kinds.end() ? K_OTHER : k->second;
    if (r.k == K_TIMER) return;
    r.silent_kind = r.k == K_SILENT || r.k == K_POP || r.k == K_FINISH || r.k == K_TURNSTART || r.k == K_TURNEND || r.k == K_HP;
    r.who = who; r.name = name; r.landed = landed; r.pic = pic; r.anchor = anchor;
    if (r.k == K_WORD || r.k == K_WORDFALL) { size_t c = r.name.find(": "); if (c != Str::npos && (r.who.empty() || r.who == r.name.substr(0, c))) { r.who = r.name.substr(0, c); r.name = r.name.substr(c + 2); } }      // ("Hell Pit: ROOTED")
    if (r.k == K_ACTION && begins(name, "type ")) { int32_t v; if (whole(name.substr(5), v)) r.ty = v; }
}

// a cause, worked out once: whether a step waits for a timer it started (a hit's, or another record's), its class
// ("timegame.traits.enemy.Reactionary"), its function, whether it is a trait or skill of the game, its class as words
const Composer::Cause &Composer::cause(int32_t id)
{
    auto f = causes.find(id); if (f != causes.end()) return f->second;
    Cause &c = causes[id]; const Str &t = S.text(id);
    for (const Str &x : hitw) if (ends(t, x)) c.hit = true;
    c.waits = c.hit; for (const Str &x : otherw) if (ends(t, x)) c.waits = true;
    Str p = before(t, ':'); size_t d = p.rfind('.');
    c.fn = d == Str::npos ? p : p.substr(d + 1); c.cls = d == Str::npos ? "" : p.substr(0, d);
    c.game = begins(c.cls, "timegame.traits.") || begins(c.cls, "timegame.skills.") || begins(c.cls, "timegame.distortions.");
    size_t l = c.cls.rfind('.'); Str last = l == Str::npos ? c.cls : c.cls.substr(l + 1);
    auto up = [](char x) { return x >= 'A' && x <= 'Z'; };
    for (size_t i = 0; i < last.size(); i++) { if (last[i] == '_') continue; if (i > 0 && up(last[i]) && !up(last[i - 1])) c.words += ' '; c.words += last[i]; }
    if (c.words == "Leons Sword") c.words = "Leon's Sword";      // (its name as the game writes it)
    return c;
}
Composer::Use &Composer::use(R *r)
{
    if (r->use == 0) { int32_t st = 0; r->use = J.use(0, r->at, st) && st > 0 ? st : r->stamp; }
    auto f = uses.find(r->use); if (f != uses.end()) return f->second;
    Use u; u.st = r->use; R *x = find(u.st);
    if (x) {
        u.k = x->k; u.root = x->root;
        if (x->k == K_FINISH) { R *p = parent(x); if (p) { const Use &pu = use(p); u.of = pu.k == K_SKILL ? pu.st : pu.of; } }
    } else u.root = u.st;
    return uses[u.st] = u;
}

// ==== THE RECORD TABLE: what a record says, from its kind, text, inputs and cards only
Str Composer::in(const R *r, const char *k) const { const Str *v = I.get(r->stamp, k); return !v || *v == "null" ? Str() : *v; }
Composer::Num Composer::in_num(const R *r, const char *k) const { Str v = in(r, k); int32_t n; return !v.empty() && whole(v, n) ? Num(n) : Num(); }
Str Composer::card(const Str &id, const char *k) const { if (id.empty() || begins(id, "n:")) return ""; const Str *v = I.card_of(id, k); return v ? *v : Str(); }
// a unit: its id (input u), a side's list (s or l), else its name as the record has it
Str Composer::uid(const R *r) const
{
    Str u = in(r, "u"); if (!u.empty()) return u;
    Str sd = in(r, "s"); if (sd.empty()) sd = in(r, "l");
    return !sd.empty() ? Str(sd == "1" ? ALLIES : ENEMIES) : (r->who.empty() ? Str() : "n:" + r->who);
}
Str Composer::name_of(const Str &id) const
{
    Str n = card(id, "name"); if (n.empty()) n = card(id, "full");
    return n.empty() && begins(id, "n:") ? id.substr(2) : n;
}
Str Composer::who(const R *r) const { Str n = name_of(uid(r)); return n.empty() ? r->who : n; }
// the function that made the call (capture-values' f0: a function id, its card "fn")
Str Composer::f0(const R *r) const { const Str *id = I.get(r->stamp, "f0"); if (!id) return ""; const Str *f = I.card_of(*id, "fn"); return f ? *f : Str(); }
// the name after an action's type: "type 5 Haste" gives "Haste"
Str Composer::act_name(const R *r)
{
    if (!begins(r->name, "type ")) return "";
    size_t i = r->name.find(' ', 5); return i == Str::npos ? Str() : r->name.substr(i + 1);
}

// ---- PLACES (ruling 10: front to back, top to bottom, the formation keys' order): a unit's side, then its place; a summon's
// is its host's, just after it. A place swapped in this battle is the composer's own until the card agrees or moves again
Str Composer::pos(const Str &id) const
{
    Str c = card(id, "pos");
    for (const Moved &m : moved) if (m.id == id && (c.empty() || c == m.was || c == m.now)) return m.now;
    return c;
}
int32_t Composer::place(const Str &id) const
{
    int32_t s = 9, p = -1; whole(card(id, "side"), s); whole(pos(id), p);
    return s * 100 + (p < 0 || p >= 12 ? 99 : (p >= 6 ? (p - 6) * 2 + 1 : p * 2));
}
Strs Composer::by_place(const Strs &ids) const
{
    std::vector<std::pair<int32_t, Str>> v; for (const Str &x : ids) v.emplace_back(place(x), x);
    std::stable_sort(v.begin(), v.end(), [](const std::pair<int32_t, Str> &a, const std::pair<int32_t, Str> &b) { return a.first < b.first; });
    Strs r; for (auto &x : v) r.push_back(x.second);
    return r;
}
// a swap (Displacement: "swap: places 1 and 2", then a shift of each unit, under one parent): the two units shifted trade the
// places they held, when they held the swap's two
void Composer::shift(R *r)
{
    Swap *sw = nullptr; if (r->parent) for (Swap &x : swaps) if (!sw && x.parent == r->parent) sw = &x;
    Str id = uid(r); if (!sw || id.empty()) return;
    if (begins(id, "n:")) {      // (a shift with no unit input: the card of that name that holds one of the two places)
        Str nm = id.substr(2); id.clear();
        for (const Str &c : I.ids()) if (begins(c, "u") && name_of(c) == nm) { Str p = pos(c); if (p == sw->p0 || p == sw->p1) id = c; }
        if (id.empty()) return;
    }
    sw->ids.push_back(id); r->ids.assign(1, id); { Str p = pos(id); r->to = p == sw->p0 ? sw->p1 : p == sw->p1 ? sw->p0 : p; }
    if (sw->ids.size() != 2) return;
    Str a = sw->ids[0], b = sw->ids[1], pa = pos(a), pb = pos(b);
    if (pa == pb || (pa != sw->p0 && pa != sw->p1) || (pb != sw->p0 && pb != sw->p1)) return;
    Moved ms[2] = {{a, pb, card(a, "pos")}, {b, pa, card(b, "pos")}};
    for (const Moved &m : ms) { bool f = false; for (Moved &x : moved) if (x.id == m.id) { x = m; f = true; } if (!f) moved.push_back(m); }
}

// the units a shift moved, the acting one first: "Claire moves to back bottom, Seb moves to front bottom."; with place_words off,
// "Claire and Seb swap places." or "Claire moves."
template <class Q> void Composer::moves(const Rs &rs, const Str &act, Q q)
{
    static const char *const P[] = {"front top", "front middle", "front bottom", "back top", "back middle", "back bottom"};
    const Str *pw = I.setting("place_words"); bool words = !pw || *pw == "1"; std::vector<int32_t> ps; for (R *r : rs) if (!in_list(ps, r->parent)) ps.push_back(r->parent);
    for (int32_t p : ps) {
        Rs g; for (R *r : rs) if (r->parent == p) { if (uid(r).empty()) silence(r, "a move of no unit"); else g.push_back(r); } if (g.empty()) continue;
        std::stable_sort(g.begin(), g.end(), [&](R *a, R *b) { return uid(a) == act && uid(b) != act; });
        Strs ns, ts; for (R *r : g) { Str id = uid(r); if (r->ids.size() == 1) id = r->ids[0]; int32_t n = -1; whole(!r->to.empty() ? r->to : pos(id), n); ns.push_back(name_of(id)); ts.push_back(name_of(id) + " moves" + (n >= 0 && n < 6 ? Str(" to ") + P[n] : Str())); }
        q(dot(words ? joined(ts, ", ") : ns.size() == 2 ? ns[0] + " and " + ns[1] + " swap places" : joined(ns, ", ") + " moves"), g, "place", "line");
    }
}

// ---- THE SIDE IN WORDS (his polish item 15): a side whose every standing unit is on the line, more than one standing, is
// "all allies" or "all enemies"; both sides, "everyone"; any other unit by name, in place order. Standing: on the side's
// list, not downed or dead, no dummy, no summon (the cards and the life family's polls). Worked out again only when a card
// or poll has changed
const Strs &Composer::standing(int side)
{
    if (stand_sv != I.sv()) {
        stand[0].clear(); stand[1].clear(); stand_sv = I.sv();
        for (const Str &id : I.ids()) if (begins(id, "u")) {
            Str sd = card(id, "side"), p = card(id, "pos"); int32_t pv = -1; if ((sd != "1" && sd != "2") || card(id, "dummy") == "1" || card(id, "smd") == "1") continue;
            if (whole(p, pv) && pv >= 6) continue;
            const Str *on = I.polled(id, "in"), *st = I.polled(id, "st");
            if (on && *on == "1" && (!st || *st == "u")) stand[sd == "1" ? 0 : 1].push_back(id);
        }
    }
    return stand[side == 1 ? 0 : 1];
}
// grouped_names as the battle's settings give it; a log from before the key, its default, on
const Str *Composer::grouped() const { static const Str ON = "1"; const Str *g = I.setting("grouped_names"); return g ? g : &ON; }
// names joined, a base and its tags given once ("Zombie A and C"), the last joined by "and"
Str Composer::names_w(const Strs &ns)
{
    if (*grouped() != "1") return W.and_join(ns);
    Strs bases, whole_; std::vector<Strs> tags;
    for (const Str &s : ns) {
        Str base, tag; size_t n = s.size(); if (n > 2 && s[n - 2] == ' ' && s[n - 1] >= 'A' && s[n - 1] <= 'Z') { base = s.substr(0, n - 2); tag = s.substr(n - 1); }
        size_t at = base.empty() ? bases.size() : (size_t)(std::find(bases.begin(), bases.end(), base) - bases.begin());
        if (at < bases.size()) tags[at].push_back(tag); else { bases.push_back(base); tags.push_back(tag.empty() ? Strs() : Strs(1, tag)); whole_.push_back(s); }
    }
    Strs ws; for (size_t i = 0; i < bases.size(); i++) ws.push_back(tags[i].size() > 1 ? bases[i] + " " + W.and_join(tags[i]) : whole_[i]);
    return W.and_join(ws);
}
// the words for units, in place order, lower case ("all allies"); a line's start takes join()
Str Composer::who_w(const Strs &ids)
{
    Strs by = by_place(ids), items; bool done[2] = {false, false}; int sides = 0, others = 0;
    for (const Str &x : by) {
        bool is_side = side_id(x), all = is_side; Str sd = is_side ? Str(x == ALLIES ? "1" : "2") : card(x, "side");
        if (!is_side && (sd == "1" || sd == "2")) { const Strs &st = standing(sd == "1" ? 1 : 2); size_t got = 0; for (const Str &s : st) if (has(by, s)) got++; all = st.size() > 1 && got == st.size(); }
        if (all) { int i = sd == "1" ? 0 : 1; if (!done[i]) { done[i] = true; items.push_back(i == 0 ? "all allies" : "all enemies"); sides++; } }
        else { items.push_back(name_of(x)); others++; }
    }
    return sides == 2 && others == 0 ? Str("everyone") : names_w(items);
}
bool Composer::plural(const Strs &ids, const Str &w) { return lower(w) != "everyone" && (ids.size() > 1 || W.plural_who(w)); }

// A UNIT ARRIVING WITH AN EFFECT OF ITS OWN NAME: a unit made outside the side lists, which a hero's skill marks with an
// effect of the unit's own name, has arrived (the Wizzar Drone). Said in the JOINS words, in place of the gain, once a unit a
// battle. The summoner's id, or none
Str Composer::arrival(R *r, const Str &id, const Rs &rs)
{
    Str us = in(r, "us");
    if (id.empty() || us.empty() || us == id || begins(id, "n:") || r->name != name_of(id) || card(us, "side") != "1" || has(arr, id)) return "";
    Str sd = card(id, "side"); const Str *on = I.polled(id, "in");
    if (sd == "1" || sd == "2" || card(id, "dummy") == "1" || (on && *on == "1")) return "";
    for (R *x : rs) if (x->ty == 6 && uid(x) == id) return "";      // (a join record of its own: the join look's line)
    return us;
}

// ---- CAUSES. The trait or skill whose call made a record: its name as captured (rs), else its class as words
Str Composer::cause_name(R *r) { Str n = in(r, "rs"); return !n.empty() ? n : cause(r).words; }
// a state change's cause words (C5, ruling 17): none under the announced use's own name, nor for the effect's own class
Str Composer::cause_w(R *r, const Str &skn)
{
    Str w = cause(r).game && bare(r->name) != bare(skn) ? cause_name(r) : "";
    return w.empty() || bare(w) == bare(skn) || bare(w) == bare(r->name) ? Str() : w;
}
// an interrupt's: the skill that gave it (input k, its card), else the call's ("Caltrops")
Str Composer::int_cause(R *r, const Str &skn) { Str w = card(in(r, "k"), "name"); if (w.empty()) w = cause_w(r, skn); return bare(w) == bare(skn) ? Str() : w; }

// a stat word: the stat's name as the popups say it, "up" or "down"; the attribute, else the attribute string in the game's
// word for it as drawn ("max_hp" is MAX HP); false when neither was read
bool Composer::stat_of(const R *r, Str &name, Str &dir)
{
    Str at = in(r, "at"), s = !at.empty() ? at : in(r, "as"); if (s.empty()) return false;
    if (at.empty()) { auto g = attr.find(lower(trim(s))); if (g != attr.end()) s = g->second; }
    name = W.pop_name(upper(trim(s))); dir = in(r, "ib") == "1" ? "up" : "down"; return true;
}
// a picture's words, and the root a line names it by
void Composer::pic_say(const Str &p, Str &say, Str &root) const
{
    auto f = pics.find(p); if (f != pics.end()) { say = f->second.first; root = f->second.second; return; }
    root = p; for (char &c : root) if (c == '_') c = ' ';
    say = root; if (!say.empty()) say[0] = upper(say.substr(0, 1))[0];
}
bool Composer::said_on(int32_t u, const Str &id, const Str &w) const { for (const Said &x : sl) if (x.use == u && has(x.ids, id) && has(x.text, w)) return true; return false; }
// the record a word was drawn for (a stat word's buff, a sleep or wake, an interrupt, a picture), up its parents
Composer::R *Composer::anchor(R *w)
{
    R *x = parent(w);
    for (int n = 0; x && n < 10; n++, x = parent(x))
        if (x->k == K_BUFF || x->k == K_SLEEP || x->k == K_WAKE || x->k == K_INTERRUPT || x->k == K_PIC || x->k == K_PICATLAS || x->k == K_PICSPRITE) return x;
    return nullptr;
}
// ---- A WORD A TURN'S EFFECT DRAWS (Pollen): a word with no unit and no anchor, drawn by a trait or skill at a turn's start or
// end and not worded by the mechanics table, and the first add made by the same class after it under the same parent, before
// that class draws its next word. "Thorg: pollen x11.", one line a unit. The add, or none
Composer::R *Composer::turn_word(R *w)
{
    if (w->tw || w->tw_none) return w->tw;
    Str nm = trim(w->name);
    if (w->k != K_WORD || nm.empty() || nm == "RESISTED" || !in(w, "u").empty() || !cause(w).game || anchor(w) || nm == "PROGRESS+" || nm == "PROGRESS-" || lower(nm) == "refraction" || turn_unit(w).empty()) { w->tw_none = true; return nullptr; }
    R *p = parent(w); if (!p) return nullptr;
    const Str &wc = cause(w).cls; bool on = false, stop = false; R *got = nullptr;
    kids(p, [&](R *x) {
        if (x == w) { on = true; return; }
        if (!on || stop || x->k == K_TIMER || cause(x).cls != wc) return;
        if (x->k == K_WORD) stop = true; else if (x->k == K_FXADD) { got = x; stop = true; }
    });
    return w->tw = got;
}
// the unit of a record's step when the step is a turn's start or end, else none
Str Composer::turn_unit(R *w) { R *s = find(step(w)); return s && (s->k == K_TURNSTART || s->k == K_TURNEND) ? uid(s) : Str(); }
Str Composer::word_said(const R *w) { return W.word_spoken(trim(w->name)); }
// a popup's word whose trait gave its unit an effect or a stat in the same call: that line says it (Forgeborn's ALL+)
bool Composer::popup_said(R *w)
{
    R *x = parent(w); for (int n = 0; x && x->k != K_POP && n < 4; n++) x = parent(x);
    if (!x || x->k != K_POP || !cause(x).game) return false;
    const Str id = uid(x), &cls = cause(x).cls; bool r = named(id, cause(x).words);      // (or a line of its unit's names the trait: "Maximus: 30 MP, Forgeborn.")
    for (size_t i = (size_t)w->at, lo = i > 800 ? i - 800 : 0; !r && i-- > lo;) { R *y = &recs[i]; if ((y->k == K_FXADD || y->k == K_BUFF || y->k == K_STADD) && y->root == w->root && uid(y) == id && cause(y).cls == cls) r = true; }
    return r;
}
// the unit a word was drawn over: its own, its popup's, its owner's, else that of the first record beside it that has one
Str Composer::word_unit(R *w)
{
    Str id = in(w, "u"); R *p = parent(w), *o = word_owner(w); if (id.empty() && p) id = in(p, "u");
    if (id.empty() && !w->who.empty()) { for (const Str &c : I.ids()) if (begins(c, "u") && name_of(c) == w->who) id = c; if (id.empty()) id = uid(w); }
    if (id.empty() && o) id = uid(o);
    if (id.empty() && p) kids(p, [&](R *x) { if (id.empty() && x->k != K_TIMER) id = in(x, "u"); });
    return id.empty() ? in(w, "wu") : id;
}
// whether a line of its unit's in the last second and a half names a word (a skill's name drawn beside its number); a stat's word never
bool Composer::named(const Str &id, const Str &w) const
{
    if (ends(w, " up") || ends(w, " down")) return false;
    for (size_t i = sl.size(); i-- > 0;) { if (sl[i].frame + 90 < frame_now()) break; if ((id.empty() || has(sl[i].ids, id)) && has(sl[i].text, lower(w))) return true; }
    return false;
}
// the channel a record takes off
Composer::Chan *Composer::chan_of(const R *r) { Str e = in(r, "e"); for (Chan &c : chans) if (e == "e" + num(c.stamp)) return &c; return nullptr; }
// a word's owner: the unit of the nearest add or action above it
Composer::R *Composer::word_owner(R *w)
{
    R *x = parent(w);
    for (int n = 0; x && n < 8; n++, x = parent(x)) if ((x->k == K_FXADD || x->k == K_ACTION) && !uid(x).empty()) return x;
    return nullptr;
}
bool Composer::is_side(const R *r) const { return W.side_who(r->who) || (in(r, "u").empty() && (!in(r, "s").empty() || !in(r, "l").empty())); }
// a trait stack's name, its count left off ("Caltrops, 4 at the frame's end" gives "Caltrops")
Str Composer::stack_name(const R *r, const Str &p) { return before(!r->pic.empty() ? r->pic : (!p.empty() ? p : r->name), ','); }
// a record of one of the game's place holders (its card "dummy", a blank name): nothing the game shows
bool Composer::dummy(const R *r) const
{
    if (card(uid(r), "dummy") == "1") return true;
    return !r->who.empty() && trim(r->who).empty() && (r->k == K_ACTION || r->k == K_FXADD || r->k == K_FXREMOVE || r->k == K_FXCLEAR || r->k == K_STADD || r->k == K_STREMOVE);
}
// a record that is a use's result (not its cost, its structure or a drawing)
bool Composer::is_outcome(const R *r) const
{
    switch (r->k) { case K_FXADD: case K_FXREMOVE: case K_FXCLEAR: case K_STADD: case K_STREMOVE: case K_RESADD: case K_RESREMOVE: case K_BUFF: case K_INTERRUPT: case K_SLEEP:
        case K_WAKE: case K_BLEED: case K_PIC: case K_SWAP: case K_SHIFT: return true; default: break; }
    return is_life(r) || r->ty == 5 || is_num(r);
}
// a side's list told to remove an effect another list holds (its e: the add's stamp, or a standing effect's card "on"): the
// game's remove does nothing (Frost Shield's, at each hit it takes)
bool Composer::elsewhere(const R *r)
{
    Str e = in(r, "e"), l = in(r, "l"), on; if (e.empty() || l.empty() || !in(r, "u").empty()) return false;
    if (e[0] == 'e') { int32_t s; R *a = whole(e.substr(1), s) ? find(s) : nullptr; if (a && a->k == K_FXADD) { on = in(a, "u"); if (on.empty()) { Str al = in(a, "l"); if (!al.empty()) on = "p" + al; } } }
    else if (e[0] == 's') on = card(e, "on");
    return !on.empty() && on != "p" + l;
}

// ==== THE CLAIMS AND THE LINE
void Composer::count(Counts &c, const Str &k) { for (auto &x : c) if (x.first == k) { x.second++; return; } c.emplace_back(k, 1); }
// records with the ones folded into them
Composer::Rs Composer::expand(const Rs &rs) { Rs o; for (R *r : rs) if (r) { o.push_back(r); for (R *x : r->with) if (!in_list(o, x)) o.push_back(x); } return o; }
static Str stamps(std::vector<int32_t> v) { std::sort(v.begin(), v.end()); Str t; for (int32_t s : v) { if (!t.empty()) t += ','; t += num(s); } return t; }
// records claimed for a rule: the stamps newly claimed; one claimed already is a failure row
std::vector<int32_t> Composer::claim(const Rs &rs, const Str &rule)
{
    std::vector<int32_t> got, dup;
    for (R *r : expand(rs)) if (!r->claim.empty()) { if (!in_list(dup, r->stamp)) dup.push_back(r->stamp); } else { r->claim = rule; got.push_back(r->stamp); }
    if (!dup.empty()) { n_twice++; row("jn_cl", "- | twice:" + rule + " | " + stamps(dup)); }
    n_recs += (int32_t)got.size(); count(c_rule, rule); std::sort(got.begin(), got.end());
    return got;
}
// records left unsaid by a named silence: one row
void Composer::silence(const Rs &rs, const char *name)
{
    std::vector<int32_t> ss; for (R *r : expand(rs)) if (r->claim.empty()) { r->claim = Str("silent:") + name; ss.push_back(r->stamp); }
    if (!ss.empty()) { n_sil += (int32_t)ss.size(); row("jn_cl", Str("- | silent:") + name + " | " + stamps(ss)); }
}
// one line: its order key the oldest record, or the newest anchor of a state record (attachment's); its display events the
// icons its adds draw by a timer, and the numbers of its strikes (ev)
void Composer::say(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full)
{
    std::vector<int32_t> cl = claim(rs, rule);
    if (text.empty() || turn_part(text, rs, rule, kind, ev, full, cl)) return;
    line(text, rs, rule, kind, ev, full, cl);
}
// A TURN'S END IS ONE LINE A UNIT (his ruling of 2026-12-24): what the unit whose turn ends gets back, gains and loses in that
// step, each part with its cause, the amounts first: "William: 46 MP, Inspirational; Resist now 1, Ballad; loses Hide."
// Damage, blocks, immunities, a resisted effect, a line several units share and another unit's keep their own lines
bool Composer::turn_part(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full, const std::vector<int32_t> &cl)
{
    if (!t_join || t_use == 0 || rs.empty()) return false;
    const Str nm = name_of(t_unit); bool by_name = begins(t_unit, "n:");      // (by its name in a log from before a turn's end gave its unit)
    for (R *r : rs) if (by_name ? name_of(uid(r)) != nm : uid(r) != t_unit) return false;
    if (nm.empty() || text.compare(0, nm.size(), nm) != 0 || has(text, ": resisted ")) return false;
    TPart p; p.tail = text.substr(nm.size()); if (!begins(p.tail, ": ") && !begins(p.tail, " ")) return false;
    p.full = full.empty() ? p.tail : full.substr(nm.size()); p.rs = rs; p.ev = ev; p.cl = cl; p.rule = rule; p.kind = kind;
    p.ord = p.rule == "number" ? (has(p.tail, " MP") ? 1 : 0) : begins(p.tail, ": Resist now ") ? 2 : 3; t_parts.push_back(p); return true;
}
void Composer::turn_say()
{
    std::vector<TPart> ps; ps.swap(t_parts); t_use = 0; if (ps.empty()) return;
    std::stable_sort(ps.begin(), ps.end(), [](const TPart &a, const TPart &b) { return a.ord < b.ord; });
    Str s = name_of(t_unit), f = s; Rs rs; Strs ev; std::vector<int32_t> cl; Str kind = "line";
    auto add = [](Str &t, Str x, bool first) { if (!x.empty() && x.back() == '.') x.pop_back(); t += first ? x : "; " + x.substr(begins(x, ": ") ? 2 : 1); };
    for (size_t i = 0; i < ps.size(); i++) {
        const TPart &p = ps[i]; add(s, p.tail, i == 0); add(f, p.full, i == 0); rs.insert(rs.end(), p.rs.begin(), p.rs.end()); cl.insert(cl.end(), p.cl.begin(), p.cl.end());
        for (const Str &e : p.ev) if (!has(ev, e)) ev.push_back(e); if (p.kind == "strike") kind = p.kind;
    }
    std::sort(cl.begin(), cl.end()); line(dot(s), rs, ps.size() == 1 ? ps[0].rule.c_str() : "turn end", kind.c_str(), ev, dot(f), cl);
}
void Composer::line(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full, const std::vector<int32_t> &cl)
{
    if (!b_hold.empty()) bond_flush();
    int32_t ma = 0, mi = 0; Strs evs; Said s; s.use = 0;
    for (R *r : rs) if (r) {
        if (r->held) continue;      // (a loss that waited for its gain: the line is the gain's, in its place)
        ma = std::max(ma, r->anchor); if (mi == 0 || r->stamp < mi) mi = r->stamp;
        if (r->k == K_FXADD || r->k == K_STADD) {
            const char *fn = r->k == K_FXADD ? "timegame.BattleEffects.add" : "timegame.BattleEffects.addIcon";
            kids(r, [&](R *x) { if (x->k != K_TIMER) return; const std::vector<int32_t> &f = S.frames(S.rec(x->at).stack); if (f.empty() || S.text(S.fn_of(f[0])) != fn) return; Str e = "t" + num(x->stamp); if (!has(evs, e)) evs.push_back(e); });
        }
        Str id = uid(r); if (!id.empty() && !has(s.ids, id)) s.ids.push_back(id);
    }
    if (mi == 0) mi = S.gen(0).newest();
    if (ma == 0) ma = mi;
    for (const Pull &p : pulls) if (in_list(rs, p.r) && p.to < Key(ma, mi)) { ma = p.to.ma; mi = p.to.mi; }      // (DAMAGE SENT BACK: damage)
    for (const Str &e : ev) if (!has(evs, e)) evs.push_back(e);
    if (!rs.empty() && rs[0]) s.use = step(rs[0]);
    s.text = lower(text); s.frame = frame_now(); sl.push_back(s); if (sl.size() > 200) sl.pop_front();
    O->num(I_LINE); O->num(ma); O->num(mi); O->text() = kind; O->text() = rule; O->text() = W.cap_first(text); O->text() = full.empty() || full == text ? Str() : W.cap_first(full);
    O->num((int32_t)evs.size()); for (const Str &e : evs) O->text() = e;
    O->num((int32_t)cl.size()); for (int32_t c : cl) O->num(c);
    n_out++;
}

// ==== RULE "use" (ruling 14): "Actor: Skill on Target[, reason]." The reason: the trait that set it off when it is not the
// skill itself ("Reactionary"); "counter" when its own counter passive did (Trample); "turn end" when its own turn-end hook
// did; a downed trigger keeps "when downed" after its trait
Str Composer::reason(R *sr)
{
    const Cause &c = cause(sr); if (!c.game) return "";
    Str w; if (c.cls == card(in(sr, "k"), "cls")) { if (c.fn == "handleCounterPassive") w = "counter"; else if (c.fn == "onTurnEnd") w = "turn end"; } else w = cause_name(sr);
    if (!w.empty() && c.fn == "onDownedPassive") w += ", when downed";
    return lower(w) == lower(sr->name) ? Str() : w;
}
// "Actor: Skill on Target, reason"; Spell Refraction goes first, "Spell Refraction: Gabrielle, Lightning on Spirit Well" (his
// ruling of 2026-12-24: "Refraction is a huge effect and the player needs to know it's triggering")
Str Composer::use_text(const Str &who, const Str &words, const Str &reason, const char *sep) { return leads(reason) ? reason + ": " + who + (*sep == ':' ? ", " : sep) + words : who + sep + words + (reason.empty() || ends(words, ", " + reason) ? "" : ", " + reason); }      // (a reason the words end with is said once: "confused, Carnage")
void Composer::use_lines(const Rs &sks)
{
    struct G { Str words, reason; Strs ids; Rs recs; }; std::vector<G> gs;
    for (R *sr : sks) {
        R *a0 = nullptr; kids(sr, [&](R *x) { if (!a0 && x->ty == 0) a0 = x; });
        const Cause &c = cause(sr); Str id = uid(sr); Rs both(1, sr); if (a0) both.push_back(a0);
        if (sr->name == "Shift" && c.game && c.cls != card(in(sr, "k"), "cls")) { silence(both, "forced move"); continue; }      // (another skill moved the unit: the place line says the move)
        if (!a0) { silence(sr, "a use the game refused"); continue; }      // (no type 0 under it: BattleAI.handleSkill returned at canUse)
        // the words after "Actor: ": the capture's (sx), else the skill's name as the mechanics table says it and its target
        Str sx = in(a0, "sx"), tg = in(a0, "tg"), ws = sx, rw = reason(sr);
        if (ws.empty()) { ws = in(sr, "sy"); if (ws.empty()) ws = sr->name; if (!tg.empty() && tg != id && card(tg, "dummy") != "1") ws += " on " + name_of(tg); }
        // A SKILL AND ITS RESULT (polish items 10 and 18): a skill on its own unit or another of its side waits for what it gives
        bool own = tg.empty() || tg == id, held = bond(sr->name) ? true : own ? !has(sx, " on ") : (sx.empty() && !card(tg, "side").empty() && card(tg, "side") == card(id, "side"));
        if (held) { Held h; h.sr = sr; h.a0 = a0; h.words = ws; h.reason = rw; defer.push_back(h); continue; }
        G *g = nullptr; if (!rw.empty()) for (G &x : gs) if (!g && x.words == ws && x.reason == rw && !has(x.ids, id)) g = &x;      // (one trigger's alike uses are one line: "Zombie A and C: Zombie Bite on Maximus, Reactionary.")
        if (!g) { gs.emplace_back(); g = &gs.back(); g->words = ws; g->reason = rw; }
        g->ids.push_back(id); g->recs.push_back(sr); g->recs.push_back(a0);
    }
    for (const G &g : gs) say(dot(use_text(join(g.ids), g.words, g.reason)), g.recs, "use", "use", Strs());
}

// ==== A UNIT'S HEALTH AS ITS HITS WILL LEAVE IT (his rulings of 2026-12-24, dev\RULINGS.md "Newest"). A hit's record comes up
// to two seconds before its HP does, and its line is said at its first number, so what the hit will do is worked out here: the
// unit's HP, less the hits recorded and not landed. A hit that takes its unit below 35% of its max HP ("critical": the game's
// Character.isCritical, for a figure that kneels), to nothing when it bleeds out ("downed"), or a heal back above it leads its
// line with that, the unit's name first: "Disciple critical, takes 1954, crit, with Inspirational." A Stun hit gives its stars
// (StunStars.update: one above 0, two from 33, three from 66 of a counter that goes up by the damage over max HP, times 250)
double Composer::in_real(const R *r, const char *k, double none) const { Str v = in(r, k); if (v.empty()) return none; char *e = nullptr; double d = strtod(v.c_str(), &e); return e == v.c_str() ? none : d; }
Composer::Life &Composer::life(const Str &id) { for (Life &l : lives) if (l.id == id) return l; lives.emplace_back(); lives.back().id = id; return lives.back(); }
// its HP when the hits not landed yet have (those landing by a frame); one long past its delay never landed: something stopped it
static const int32_t LATE = 12;      // (hits land at most 8 frames after their delay: 5,141 of 5,141 in three sessions of 2026-12-22 and 12-23)
double Composer::left(const Life &l, int32_t frame, int32_t by) { double h = l.hp; for (const Blow &b : l.hits) if (b.land + LATE >= frame && b.land <= by) h = std::min(l.mx, std::max(0.0, h + b.v)); return h; }
static int stars_of(double c) { return c <= 0 ? 0 : c < 33 ? 1 : c < 66 ? 2 : 3; }
void Composer::blow(R *r)
{
    Str id = uid(r), ty = in(r, "ty"); double v = in_real(r, "v", 0), mx = in_real(r, "mx", 0); if (id.empty() || v <= 0 || ty == "Miss" || ty == "Sleep" || ty == "MP" || ty == "MPHealing") return;
    Life &l = life(id); int32_t land = r->frame + (int32_t)(in_real(r, "dl", 0) * 60 + 0.5); if (mx > 0) l.mx = mx;
    for (std::vector<Blow> *b : {&l.hits, &l.stuns}) b->erase(std::remove_if(b->begin(), b->end(), [&](const Blow &x) { return x.land + (b == &l.stuns ? 2 : LATE) < r->frame; }), b->end());
    if (ty == "Stun") {
        if (mx <= 0) return;
        if (l.has && left(l, r->frame, land) < 0.5) return;      // (Character.hurt does nothing to a unit at nothing: no stars)
        double was = in_real(r, "sc", 0), add = v / mx * 250; for (const Blow &b : l.stuns) was += b.v;
        if (stars_of(was + add) > stars_of(was)) r->stars = stars_of(was + add);
        Blow b = {add, land}; l.stuns.push_back(b); return;
    }
    // (the HP read with the hit is the frame's end's: where an HP change of this frame follows the hit, the HP before that change)
    double hp = in_real(r, "hp", -1); for (size_t i = (size_t)r->at + 1; i < recs.size() && recs[i].frame == r->frame; i++) if (recs[i].k == K_HP && uid(&recs[i]) == id) { hp = in_real(&recs[i], "b", hp); break; }
    if (hp >= 0) { l.hp = hp; l.has = true; }
    Blow b = {ty == "Healing" ? v : -v, land};
    if (l.has && mx > 0) {
        auto go = [&](double h, double d) { return std::min(mx, std::max(0.0, h + d)); };
        double was = left(l, r->frame);
        double now = go(was, b.v), low = mx * 0.35; bool kn = in(r, "kn") == "1";
        if (was > 0 && b.v < 0 && now < 0.5) { if (in(r, "gd") == "1") r->lead = "downed"; else r->fell = true; }
        else if (was > 0 && kn && was >= low && now < low) r->lead = "critical";
        else if (was > 0 && kn && was < low && now >= low) r->lead = "no longer critical";
    }
    l.hits.push_back(b);
}
void Composer::landed_hp(R *r)
{
    Str id = uid(r); double a = in_real(r, "a", -1), ask = in_real(r, "ask", 0); if (id.empty() || a < 0) return;
    Life &l = life(id); double was = l.has ? l.hp : a; bool hit_ = ask == 0; l.hp = a; l.has = true;
    if (a <= 0) l.hits.erase(std::remove_if(l.hits.begin(), l.hits.end(), [](const Blow &x) { return x.v < 0; }), l.hits.end());      // (the rest of the hits on a unit at nothing change nothing)
    else if (ask != 0) for (size_t i = 0; i < l.hits.size(); i++) if (l.hits[i].v - ask <= 1 && ask - l.hits[i].v <= 1) { l.hits.erase(l.hits.begin() + (long)i); hit_ = true; break; }
    // (HP given up or set with no hit, a cost's or the Kraken's: critical by it is said by itself)
    l.mx = in_real(r, "mx", 0); double low = l.mx * 0.35; if (!hit_ && l.mx > 0 && in(r, "kn") == "1" && a > 0 && was > 0 && (was >= low) != (a >= low)) hsay.push_back(std::make_pair(r, Str(a < low ? "critical" : "no longer critical")));
}
void Composer::hp_say() { std::vector<std::pair<R *, Str>> v; v.swap(hsay); for (auto &x : v) { Str id = uid(x.first); lead_said(id, x.second); say(dot(name_of(id) + " " + x.second), Rs(1, x.first), "health", "line", Strs()); } }
// what one unit's hits of one type ("" all) do to its health; downed by any of the use's, no other says critical
Str Composer::lead_of(const std::vector<const Part *> &g, const Str &id, const Str &ty)
{
    Str w; bool down = false, fell = false; for (const Part *p : g) if (p->h->id == id && p->h->r->fell) fell = true;
    if (fell) { lead_said(id, "dies"); return ""; }
    for (const Part *p : g) if (p->h->id == id && p->h->r->lead) { bool d = strcmp(p->h->r->lead, "downed") == 0; if (d) down = true; if ((ty.empty() || p->h->type == ty) && (w.empty() || d)) w = p->h->r->lead; }
    if (down && w != "downed") w.clear();
    if (!w.empty()) lead_said(id, w);
    return w;
}
void Composer::lead_said(const Str &id, const Str &what)
{
    bool st = begins(what, "stunned"); for (size_t i = led.size(); i-- > 0;) if (led[i].id == id && begins(led[i].what, "stunned") == st) led.erase(led.begin() + (long)i);
    int32_t f = frame_now(); Led x = {id, what, f, f + (what == "downed" || what == "dies" ? 600 : 240)}; led.push_back(x); if (led.size() > 60) led.erase(led.begin());      // (the old look's line comes as the hit lands, a downing up to a few seconds after)
}
// a line of the old look's a hit's line said already: "Ninja critical", "Raider A and B stunned, 2 stars; Raider C stunned, 1 star"
// (rest: what is left of a stun line of which it said a part)
bool Composer::led_line(const Str &tx, const char *kind, Str &rest)
{
    led.erase(std::remove_if(led.begin(), led.end(), [&](const Led &x) { return x.until < frame_now(); }), led.end());
    Str s = ends(tx, ".") ? tx.substr(0, tx.size() - 1) : tx; bool st = strcmp(kind, "stun") == 0;
    auto low = [](const Str &x) { return lower(x); };
    if (!st) {
        for (size_t i = 0; i < led.size(); i++) {
            Str nm = name_of(led[i].id); if ((led[i].what == "downed" || led[i].what == "dies") && s == nm + " critical") return left(life(led[i].id), frame_now()) < 0.5;      // (critical on its way to nothing: only that is said; a unit saved after all, as before)
            if (!begins(led[i].what, "stunned") && s == nm + " " + led[i].what) { led.erase(led.begin() + (long)i); return true; }
        }
        return false;
    }
    std::vector<size_t> gone; Strs keep;
    for (const Str &p : split(s, "; ")) {
        size_t c = p.find(" stunned, "); if (c == Str::npos) return false;
        Str w = low(p.substr(0, c)), what = p.substr(c + 1); std::vector<size_t> ix; Strs ids; bool ok = false;
        for (size_t i = 0; i < led.size(); i++) if (led[i].what == what) { ix.push_back(i); ids.push_back(led[i].id); }
        for (size_t i = 0; i < ix.size() && !ok; i++) if (low(name_of(ids[i])) == w) { gone.push_back(ix[i]); ok = true; }
        for (size_t i = 0; i < ix.size() && !ok; i++) {      // (several units: those one line said together, by their frame)
            Strs f; std::vector<size_t> fx_; for (size_t k = 0; k < ix.size(); k++) if (led[ix[k]].frame == led[ix[i]].frame) { f.push_back(ids[k]); fx_.push_back(ix[k]); }
            Strs ns; for (const Str &id : by_place(f)) ns.push_back(name_of(id));
            if (low(who_w(by_place(f))) == w || low(joined(ns, ", ")) == w) { gone.insert(gone.end(), fx_.begin(), fx_.end()); ok = true; }
        }
        if (!ok) keep.push_back(p);
    }
    if (gone.empty()) return false;
    rest = joined(keep, "; ");
    std::sort(gone.begin(), gone.end()); for (size_t i = gone.size(); i-- > 0;) led.erase(led.begin() + (long)gone[i]);
    return true;
}

// ==== RULE "number" (rulings 1, 8, 11, 15): one use's hits, heals, MP, misses, immunities and blocks
Composer::Hit Composer::hit(R *r, const Str &skn, const Str &use_cls)
{
    Hit h; h.r = r; h.id = uid(r); bool nq = r->k == K_NUM; Str sn = in(r, "sn"), tl = in(r, "tl");
    h.type = in(r, "ty"); if (h.type.empty()) h.type = "Physical";
    if (nq) {      // (a number put up directly: its value the Damage's, rounded, its source the call's trait or skill)
        Str d = in(r, "dmg"); int32_t v = 0; if (whole(d, v)) { size_t p = d.find('.'); if (p != Str::npos && p + 1 < d.size() && d[p + 1] >= '5' && d[p + 1] <= '9') v += d[0] == '-' ? -1 : 1; } h.v = magnitude(v);
        h.src = cause_w(r, skn);
    } else { h.v = in_num(r, "v").v; h.src = act_name(r); }
    h.crit = in(r, "cr") == "1";
    if (h.src.empty()) h.src = sn;
    if (h.src.empty() && !nq && cause(r).cls != use_cls) h.src = cause_w(r, skn);      // (no name on the hit: the trait or skill whose call made it, "Wolf takes 71, Caltrops.")
    if (begins(tl, ", ")) h.src = tl.substr(2);      // (words after the number: "Protect for [unit]", "Squad Support")
    h.src0 = h.src; if (bare(h.src) == bare(skn)) h.src.clear();      // (src0: the use's own skill too, which a miss names always)
    h.tk = in(r, "tk"); if (!h.tk.empty() && h.src.compare(0, h.tk.size(), h.tk) == 0) h.src = h.src.substr(h.tk.size());
    if (begins(h.src, ", ")) h.src = h.src.substr(2);
    h.sg = in(r, "sg") == "1"; h.mk = in(r, "mk"); h.has_mk = !h.mk.empty();
    return h;
}
// whether a hit's words name its own source first (a tick's or a share's words are no source): only then does its count go on it
bool Composer::src_named(const Hit &h) const
{
    if (h.src.empty() || !in(h.r, "tk").empty()) return false;
    Str sn = in(h.r, "sn"), f = h.src.substr(0, h.src.find(", "));
    return !sn.empty() ? bare(f) == bare(sn) : in(h.r, "tl").empty();
}
// A COST: damage or MP a unit loses to its own side's skill is named even when it is the skill just announced; another
// unit's skill names its user, "Leon takes 120, Bloodlet by Ambroise."
Str Composer::cost(const Hit &h, const Str &skn, const Str &actor)
{
    Str sd = card(actor, "side");
    if (h.type == "Miss" || h.type == "Healing" || h.type == "MPHealing" || !h.src.empty() || !h.tk.empty() || h.src0.empty() || skn.empty() || bare(h.src0) != bare(skn)) return "";
    if (h.id.empty() || (sd != "1" && sd != "2") || card(h.id, "side") != sd || card(h.id, "dummy") == "1") return "";
    return h.src0 + (h.id != actor ? " by " + name_of(actor) : "");
}
// ---- A HIT WITH SEVERAL SOURCES (his rulings of 2026-12-24, dev\RULINGS.md "Newest": grouped by damage type, each total with
// everything counted, then its extras; live speech names them, the log gives their amounts; nothing joined past its cause).
// What a hit is to its use, from the call that made it: the use's own; an extra, damage the game adds to a hit or splits
// off it (its addedDamage and splitTakenDamage calls: Inspirational, Holy Blade, a gem), written just before the hit it
// belongs to; or a trigger's own (Imbue Energy, Caltrops, a poison's tick), which leads its line: "Imbue Energy: Kraken
// takes 455 Energy, crit, with Inspirational." "With" is an extra in a total, "from" an extra that is all of it
Composer::Part Composer::part(const Hit &h, const Str &skn)
{
    Part p; p.h = &h; Str sn = in(h.r, "sn"), tl = in(h.r, "tl"), fn = cause(h.r).fn;
    if (sn == "null") sn.clear(); if (sn.empty() && tl.empty()) sn = h.src0.substr(0, h.src0.find(", "));
    if (begins(tl, ", ")) tl = tl.substr(2);
    if (!h.tk.empty()) { p.kind = P_LEAD; p.name = h.tk; }
    else {
        p.name = sn;
        if (sn.empty() || bare(sn) == bare(skn)) p.kind = P_OWN;
        else if (fn.find("addedDamage") != Str::npos || begins(fn, "splitTakenDamage")) p.kind = P_EXTRA;
        else p.kind = begins(fn, "redirectDamage") ? P_MOVED : P_LEAD;
    }
    // the other words after the number ("Protect for Iana", "Temper", "reflected, Ward"): not the source's own name
    size_t c = tl.find(", "); Str f = tl.substr(0, c);
    if (!f.empty() && (bare(f) == bare(p.name) || bare(f) == bare(sn))) tl = c == Str::npos ? "" : tl.substr(c + 2);
    if (!h.cost.empty()) tl = h.cost;
    p.words = tl; return p;
}
void Composer::damage(const std::vector<Hit> &hits, const Rs &blocks, const Str &skn, const Str &actor, const Strs &ev)
{
    std::vector<Part> ps; for (const Hit &h : hits) ps.push_back(part(h, skn));
    // a hit another unit took for its target (Protect) keeps its source's name and loses its call: an extra when the hit it
    // came with follows it on the same unit, else a trigger's own
    for (size_t i = 0; i < ps.size(); i++) if (ps[i].kind == P_MOVED) {
        ps[i].kind = P_LEAD;
        for (size_t k = i + 1; k < ps.size() && ps[i].kind == P_LEAD; k++) if (ps[k].h->id == ps[i].h->id && ps[k].name != ps[i].name) ps[i].kind = P_EXTRA;
    }
    // a hit in an extra's name is that extra's (a building's Stun on every hit, the Temple's, says the hit it was put on)
    Strs xs; for (const Part &p : ps) if (p.kind == P_EXTRA && !has(xs, p.name)) xs.push_back(p.name);
    for (Part &p : ps) if (p.kind == P_LEAD && p.h->tk.empty() && has(xs, p.name)) p.kind = P_EXTRA;
    // each extra goes with the hit after it on its unit, else the last before it; its line's lead is that hit's
    for (size_t i = 0; i < ps.size(); i++) {
        ps[i].main = (int)i; if (ps[i].kind != P_EXTRA) continue;
        int m = -1; for (size_t k = i + 1; k < ps.size() && m < 0; k++) if (ps[k].h->id == ps[i].h->id && ps[k].kind != P_EXTRA) m = (int)k;
        for (size_t k = i; k-- > 0 && m < 0;) if (ps[k].h->id == ps[i].h->id && ps[k].kind != P_EXTRA) m = (int)k;
        ps[i].main = m;
    }
    auto lead = [&](const Part &p) { return p.main >= 0 && ps[(size_t)p.main].kind == P_LEAD ? ps[(size_t)p.main].name : Str(); };
    std::vector<Back> ls; auto put = [&](const Str &text, const Rs &rr, const Str &full) { Back b = {text, full, rr, false}; ls.push_back(b); };
    Strs leads; for (const Part &p : ps) { Str l = lead(p); if (!has(leads, l)) leads.push_back(l); }
    if (has(leads, "")) { drop(leads, Str()); leads.insert(leads.begin(), Str()); }      // (the use's own first)
    for (const Str &ld : leads) {
        std::vector<const Part *> g; Strs ids, tys; for (const Part &p : ps) if (lead(p) == ld) { g.push_back(&p); if (!has(ids, p.h->id)) ids.push_back(p.h->id); if (!has(tys, p.h->type)) tys.push_back(p.h->type); }
        // the types: those the hit itself has, then those only an extra has, each the larger total first, Stun last ("takes 260; 280 Stun")
        auto rank = [&](const Str &ty) { int64_t t = 0; bool own = false; for (const Part *p : g) if (p->h->type == ty) { t += p->h->v; if (p->kind != P_EXTRA) own = true; } return (ty == "Stun" ? 0 : t) + (own ? (int64_t)1 << 40 : 0); };
        std::stable_sort(tys.begin(), tys.end(), [&](const Str &a, const Str &b) { return rank(a) > rank(b); });
        Strs order = by_place(ids); if (!actor.empty() && order.size() > 1 && has(order, actor)) { drop(order, actor); order.push_back(actor); }      // (the attacker's own damage last)
        bool said = !ld.empty(); for (const Part *p : g) if (p->kind != P_EXTRA && p->words.compare(0, ld.size() + 5, ld + " for ") != 0) said = false;
        Str hd = ld.empty() || said ? "" : ld + ": ";      // (a hit taken for another unit says its skill after it: "Dark Bond for Brute")
        auto takes = [&](const Str &id, bool first, const Str &ty) { Str nm = name_of(id), l = lead_of(g, id, ty); return nm + (l.empty() ? "" : " " + l + ",") + (first || !l.empty() ? (W.plural_who(nm) ? " take " : " takes ") : " "); };
        // (a Stun hit's stars, the most its hits give; none for a unit the line says is downed)
        auto stars = [&](const Str &id) { int n = 0; for (const Part *p : g) if (p->h->id == id) { if (p->h->r->fell || (p->h->r->lead && strcmp(p->h->r->lead, "downed") == 0)) return 0; n = std::max(n, p->h->r->stars); } return n; };
        auto stunned = [&](int n) { return "stunned, " + num(n) + (n == 1 ? " star" : " stars"); };
        if (order.size() == 1) {      // one unit: every type in one line
            Strs s, f; Rs rr; for (const Part *p : g) rr.push_back(p->h->r);
            Str w; bool same = true; for (size_t i = 0; i < tys.size(); i++) { Str x = words_of(g, order[0], tys[i]); if (i == 0) w = x; else if (x != w) same = false; }
            for (size_t i = 0; i < tys.size(); i++) { bool ws = !same || i + 1 == tys.size(); s.push_back(amount(ps, g, order[0], tys[i], false, ws, nullptr)); f.push_back(amount(ps, g, order[0], tys[i], true, ws, nullptr)); }
            Str h = hd + takes(order[0], true, ""); int n = stars(order[0]); if (n > 0) { Str w = stunned(n); s.push_back(w); f.push_back(w); lead_said(order[0], w); }
            put(dot(h + joined(s, "; ")), rr, dot(h + joined(f, "; ")));
        } else for (const Str &ty : tys) {      // several: a line a type, each unit once
            Str s, f, x0; Rs rr; Strs us; bool one = true;      // (extras every unit's hits share: once, at the end)
            for (const Str &id : order) {
                bool any = false; for (const Part *p : g) if (p->h->id == id && p->h->type == ty) { any = true; rr.push_back(p->h->r); }
                if (!any) continue;
                Str x; amount(ps, g, id, ty, false, true, &x); if (us.empty()) x0 = x; else if (x != x0) one = false; us.push_back(id);
            }
            if (us.size() < 2 || x0.empty()) one = false;
            for (const Str &id : us) { Str t = (s.empty() ? hd : Str("; ")) + takes(id, s.empty(), ty), x; s += t + amount(ps, g, id, ty, false, true, one ? &x : nullptr); f += t + amount(ps, g, id, ty, true, true, nullptr); }
            if (one) s += ", each " + x0;
            put(dot(s), rr, dot(f));
            if (ty != "Stun") continue;
            Strs ws; for (int n = 3; n > 0; n--) { Strs st; for (const Str &id : us) if (stars(id) == n) st.push_back(id); if (st.empty()) continue; ws.push_back(who_w(by_place(st)) + " " + stunned(n)); for (const Str &id : st) lead_said(id, stunned(n)); }
            if (!ws.empty()) { put(dot(joined(ws, "; ")), rr, ""); ls.back().claimed = true; }      // (several units' stun: its own line, by how long; the hits are claimed above)
        }
    }
    // DAMAGE SENT BACK IS SAID AFTER THE HIT THAT CAUSED IT (his ruling of 2026-12-06, "Fix thorns."): the game records it inside
    // that hit, before it (Thorns, a Burning Skin, Caleb's Malice), and a line is ordered by its first record. So for a line of
    // the attacker's damage alone, the hit or block its first record stands inside, the next on another unit under the same call
    // in the same frame, brings its own line to the same key, and the attacker's is composed after it. Only the cause moves:
    // what the damage sent back set off still follows it
    Rs on; for (const Hit &h : hits) if (h.id != actor) on.push_back(h.r); for (R *x : blocks) if (uid(x) != actor) on.push_back(x);
    for (Back &l : ls) {
        bool back = !actor.empty() && !l.claimed; R *r0 = nullptr, *c = nullptr; int32_t ma = 0;
        for (R *r : l.rs) { if (uid(r) != actor) back = false; if (!r0 || r->stamp < r0->stamp) r0 = r; ma = std::max(ma, r->anchor); }
        if (back) for (R *x : on) if (x->stamp > r0->stamp && x->frame == r0->frame && x->parent == r0->parent && (!c || x->stamp < c->stamp)) c = x;
        if (c) { Pull q = {c, Key(ma > 0 ? ma : r0->stamp, r0->stamp)}; pulls.push_back(q); backs.push_back(l); l.rs.clear(); }
    }
    for (const Back &l : ls) if (l.claimed) line(l.text, l.rs, "number", "strike", ev, "", std::vector<int32_t>()); else if (!l.rs.empty()) say(l.text, l.rs, "number", "strike", ev, l.full);
}
// the words after a unit's numbers of one type that name no source, each once
Str Composer::words_of(const std::vector<const Part *> &g, const Str &id, const Str &ty)
{
    Strs w; for (const Part *p : g) if (p->h->id == id && p->h->type == ty && !p->words.empty() && !has(w, p->words)) w.push_back(p->words);
    return joined(w, ", ");
}
// one unit's damage of one type in a line: "236 Holy, crit, with Holy Blade" (full: "236 Holy, crit, 65 from Holy Blade").
// The game draws a unit's hits of one type as one number, but a hit marked to be drawn alone (and, with as drawn off, every
// hit) by itself: each such hit with its own extras, "35, 48, crit, 35"
Str Composer::amount(const std::vector<Part> &ps, const std::vector<const Part *> &g, const Str &id, const Str &ty, bool full, bool words, Str *shared)
{
    struct Src { Str name; int32_t v, n; bool crit; }; struct E { int32_t v, n; bool own, crit; std::vector<Src> xs; int main; };
    std::vector<E> es;
    for (const Part *p : g) if (p->h->id == id && p->h->type == ty) {
        bool alone = p->main >= 0 && (ps[(size_t)p->main].h->sg || !drawn_); int key = alone ? p->main : -1; E *e = nullptr;
        for (E &x : es) if (x.main == key) e = &x;
        if (!e) { E x = {0, 1, false, false, {}, key}; es.push_back(x); e = &es.back(); }
        e->v += p->h->v;
        if (p->kind != P_EXTRA) { if (!e->own) e->crit = false; e->own = true; if (p->h->crit) e->crit = true; continue; }
        if (!e->own && p->h->crit) e->crit = true;
        Src *s = nullptr; for (Src &x : e->xs) if (x.name == p->name) s = &x;
        if (!s) { Src x = {p->name, 0, 0, false}; e->xs.push_back(x); s = &e->xs.back(); }
        s->v += p->h->v; s->n++; if (p->h->crit) s->crit = true;
    }
    bool mixed = false; for (const Part *p : g) if (p->h->id == id && p->h->type != ty) mixed = true;
    Str tw = ty == "Physical" && !(full && mixed) ? "" : " " + ty; Strs out, tails;      // (Physical named only in the full text, beside another type)
    auto tail = [&](const E &e) {
        if (e.xs.empty()) return Str();
        if (full && (e.own || e.xs.size() > 1)) { Str t; for (const Src &x : e.xs) t += ", " + num(x.v) + " from " + x.name + (x.crit ? ", crit" : ""); return t; }
        Strs n; for (const Src &x : e.xs) n.push_back(!e.own && e.xs.size() == 1 ? W.src_times(x.name, x.n) : x.name);
        return (e.crit ? Str(", ") : Str(" ")) + (e.own ? "with " : "from ") + W.and_join(n);
    };
    for (size_t i = 0; i < es.size();) {      // (the same number again, told once with its count)
        size_t k = i + 1; Str t = tail(es[i]); while (k < es.size() && es[k].v == es[i].v && es[k].crit == es[i].crit && tail(es[k]) == t) k++;
        out.push_back(num(es[i].v) + tw + times((int32_t)(k - i)) + (es[i].crit ? ", crit" : "")); tails.push_back(t); i = k;
    }
    // (the same extras on each hit drawn alone: once, "35, 48, crit, each with Inspirational"; handed back when shared asks)
    auto body = [](const Str &t) { return begins(t, ", ") ? t.substr(2) : t.empty() ? t : t.substr(1); };
    bool same = !full && !tails[0].empty(); for (const Str &t : tails) if (body(t) != body(tails[0])) same = false;
    Str r; if (shared) *shared = same ? body(tails[0]) : Str();
    if (same && (shared || out.size() > 1)) r = joined(out, ", ") + (shared ? Str() : ", each " + body(tails[0])); else for (size_t i = 0; i < out.size(); i++) r += (i ? ", " : "") + out[i] + tails[i];
    Str w = words ? words_of(g, id, ty) : ""; return r + (w.empty() ? "" : ", " + w);
}
// the invalidate a stopped hit came with, claimed with it
Composer::R *Composer::invalidate_of(R *x) { R *v = x->inv ? find(x->inv) : nullptr; if (!v) { v = parent(x); if (v && v->k != K_INVALIDATE) v = nullptr; } return v; }
void Composer::numbers(int32_t u, const Rs &rs)
{
    held_uses(u);
    R *sr = use_rec(uses[u]); Str skn = sr ? sr->name : "", actor = sr ? uid(sr) : "", sk = sr ? in(sr, "k") : "", use_cls = sk.empty() ? "" : card(sk, "cls"); if (!sk.empty() && use_cls.empty()) use_cls = "none";
    std::vector<Hit> hits, heals, misses, mps; Rs blocks, imms; Strs ev;
    for (R *r : rs) {
        if (r->k == K_NUM) { R *p = parent(r); if (p) kids(p, [&](R *y) { if (y->k == K_MP && y->claim.empty() && y->stamp < r->stamp && uid(y) == uid(r) && !in_list(r->with, y)) r->with.push_back(y); }); }      // (its MP change beside it, under the same call: said with it)
        if (r->k == K_NUM || r->ty == 1) {
            Hit h = hit(r, skn, use_cls); h.cost = cost(h, skn, actor);
            if (h.type == "Miss") misses.push_back(h); else if (h.type == "Healing") heals.push_back(h); else if (h.type == "MP" || h.type == "MPHealing") mps.push_back(h);
            else hits.push_back(h);
        } else if (r->ty == 7) { if (r->dmg == jt::D_IMMUNE || r->dmg == jt::D_NULLIFIED) imms.push_back(r); else blocks.push_back(r); }
        if (r->js) { Str e = "js" + num(r->js); if (!has(ev, e)) ev.push_back(e); }
    }
    pulls.clear(); backs.clear(); damage(hits, blocks, skn, actor, ev);
    t_join = true;
    // heals: a unit healed by several sources is one line, its total then each source's share (C1); a source healing several
    // units alone is one sentence, the units with the same amount bundled (ruling 8)
    struct HU { Str id; Strs srcs; }; std::vector<HU> hu;
    for (const Hit &h : heals) { HU *x = nullptr; for (HU &y : hu) if (y.id == h.id) x = &y; if (!x) { hu.emplace_back(); x = &hu.back(); x->id = h.id; } if (!has(x->srcs, h.src)) x->srcs.push_back(h.src); }
    auto heal_lead = [&](const Str &id) { Str w; for (const Hit &h : heals) if (h.id == id && h.r->lead) w = h.r->lead; if (!w.empty()) lead_said(id, w); return w.empty() ? w : " " + w + ","; };
    Strs single, multi; for (const HU &x : hu) (x.srcs.size() > 1 ? multi : single).push_back(x.id);
    for (const Str &mu : by_place(multi)) {
        std::vector<std::pair<Str, int32_t>> ss; int32_t tot = 0; Rs rr;
        for (const Hit &h : heals) if (h.id == mu) { rr.push_back(h.r); tot += h.v; bool f = false; for (auto &s : ss) if (s.first == h.src) { s.second += h.v; f = true; } if (!f) ss.emplace_back(h.src, h.v); }
        Str t, nm = name_of(mu); for (auto &s : ss) if (!s.first.empty()) t += ", " + s.first + " " + num(s.second);
        say(dot(nm + heal_lead(mu) + (W.plural_who(nm) ? " heal " : " heals ") + num(tot) + t), rr, "number", "strike", ev);
    }
    Strs srcs; for (const Hit &h : heals) if (has(single, h.id) && !has(srcs, h.src)) srcs.push_back(h.src);
    for (const Str &sc : srcs) {
        Strs ids; std::vector<int32_t> vs; Rs rr; bool named = true;
        for (const Hit &h : heals) if (h.src == sc && has(single, h.id)) { rr.push_back(h.r); if (!src_named(h)) named = false; size_t i = (size_t)(std::find(ids.begin(), ids.end(), h.id) - ids.begin()); if (i == ids.size()) { ids.push_back(h.id); vs.push_back(h.v); } else vs[i] += h.v; }
        std::vector<int32_t> amts; std::vector<Strs> bys; Strs lds;      // (the amounts in place order of their first unit, each with its units)
        for (const Str &id : by_place(ids)) { int32_t v = vs[(size_t)(std::find(ids.begin(), ids.end(), id) - ids.begin())]; Str ld = heal_lead(id); size_t j = 0; while (j < amts.size() && (amts[j] != v || !ld.empty() || !lds[j].empty())) j++; if (j == amts.size()) { amts.push_back(v); bys.emplace_back(); lds.push_back(ld); } bys[j].push_back(id); }
        Strs ps; for (size_t k = 0; k < amts.size(); k++) { Str nm = k == 0 ? join(bys[k]) : who_w(bys[k]); ps.push_back(nm + lds[k] + (k == 0 || !lds[k].empty() ? (plural(bys[k], nm) ? " heal " : " heals ") : " ") + num(amts[k])); }
        say(dot(joined(ps, "; ") + (sc.empty() ? "" : ", " + (ids.size() == 1 && rr.size() > 1 && named ? W.src_times(sc, (int32_t)rr.size()) : sc))), rr, "number", "strike", ev);
    }
    // MP: a unit's changes from one named source, one way, summed with their count on the source ("Maximus: 19 MP, Forgeborn
    // x8."); one naming no source repeated with the same amount, "x4". A return says only its amount, a loss "loses" (his ruling
    // of 2026-12-24); one source's returns to several units are one line: "Gabrielle: 106 MP; William 65; Claire 53."
    struct MG { Str key, id, src, cost; bool gain; int32_t v, sum, n; Rs rr; }; std::vector<MG> mg;
    for (const Hit &h : mps) {
        Str k = h.id + "|" + h.type + "|" + (!h.src.empty() ? h.src : "=" + num(magnitude(h.v)) + "|" + h.cost); MG *g = nullptr; for (MG &x : mg) if (x.key == k) g = &x;
        if (!g) { MG x = {k, h.id, h.src, h.cost, h.type != "MP", magnitude(h.v), 0, 0, Rs()}; mg.push_back(x); g = &mg.back(); }
        g->sum += magnitude(h.v); g->n++; g->rr.push_back(h.r);
    }
    auto mp_words = [&](const MG &g) { return g.src.empty() ? num(g.v) + " MP" + times(g.n) + (g.cost.empty() ? "" : ", " + g.cost) : num(g.sum) + " MP, " + W.src_times(g.src, g.n); };
    auto of_unit = [&](const Str &id) { int n = 0; for (const MG &x : mg) if (x.gain && x.id == id) n++; return n; };
    Strs told;
    for (const MG &g : mg) {
        Str nm = name_of(g.id);
        if (!g.gain) { say(dot(nm + (W.plural_who(nm) ? " lose " : " loses ") + mp_words(g)), g.rr, "number", "strike", ev); continue; }
        if (has(told, g.id)) continue;
        Strs ids(1, g.id); if (of_unit(g.id) == 1) for (const MG &x : mg) if (x.gain && x.id != g.id && x.src == g.src && of_unit(x.id) == 1) ids.push_back(x.id);
        Str t; Rs rr;
        if (ids.size() == 1) for (const MG &x : mg) { if (x.gain && x.id == g.id) { t += (t.empty() ? nm + ": " : Str("; ")) + mp_words(x); rr.insert(rr.end(), x.rr.begin(), x.rr.end()); } }
        else {
            for (const Str &id : by_place(ids)) for (const MG &x : mg) if (x.gain && x.id == id) { t += (t.empty() ? name_of(id) + ": " + num(x.sum) + " MP" : "; " + name_of(id) + " " + num(x.sum)); rr.insert(rr.end(), x.rr.begin(), x.rr.end()); }
            if (!g.src.empty()) t += ", " + g.src;
        }
        told.insert(told.end(), ids.begin(), ids.end()); say(dot(t), rr, "number", "strike", ev);
    }
    t_join = false;
    // misses (his ruling of 2026-12-14: "we still need the skill that missed no matter what"): the unit that missed, whom, and
    // the skills that missed that unit as often, the use's own first: "Claire misses Living Snow, Powerfist and Flamecoat."
    // With no unit that missed ("-"): "Living Snow: miss, Caleb's Malice."
    Str skw = sr ? in(sr, "sy") : ""; if (skw.empty()) skw = skn;
    struct M { Str key, by, words; std::vector<const Hit *> hs; size_t line; }; std::vector<M> ms; std::vector<size_t> of;
    for (const Hit &h : misses) {
        Str by = h.has_mk ? (h.mk == "-" ? Str() : h.mk) : (h.id == actor ? Str() : actor), w = !h.src0.empty() ? h.src0 : skw, key = by + ">" + h.id + ">" + w; size_t i = 0;
        while (i < ms.size() && ms[i].key != key) i++;
        if (i == ms.size()) { ms.emplace_back(); ms[i].key = key; ms[i].by = by; ms[i].words = w; }
        ms[i].hs.push_back(&h); of.push_back(i);
    }
    struct ML { Str key; Strs words; }; std::vector<ML> mls;
    for (M &m : ms) {
        Str key = m.words.empty() ? "" : m.by + ">" + m.hs[0]->id + ">" + num((int32_t)m.hs.size()); size_t i = key.empty() ? mls.size() : 0;
        while (i < mls.size() && mls[i].key != key) i++;
        if (i == mls.size()) { mls.emplace_back(); mls[i].key = key; }
        if (m.words == skw) mls[i].words.insert(mls[i].words.begin(), m.words); else mls[i].words.push_back(m.words);
        m.line = i;
    }
    for (size_t l = 0; l < mls.size(); l++) {
        Rs rr; const M *m0 = nullptr; const Hit *h0 = nullptr; for (size_t j = 0; j < misses.size(); j++) if (ms[of[j]].line == l) { rr.push_back(misses[j].r); if (!m0) { m0 = &ms[of[j]]; h0 = &misses[j]; } }
        const Strs &w = mls[l].words;
        say(dot((m0->by.empty() ? name_of(h0->id) + ": miss" : name_of(m0->by) + " misses " + name_of(h0->id)) + times((int32_t)m0->hs.size()) + (w[0].empty() ? "" : ", " + W.and_join(w))), rr, "number", "strike", ev);
    }
    // immunities (rulings 1 and 15): one line a unit and reason, its count "x5"; an absorb's amount only while as drawn is off
    std::vector<std::pair<Str, Rs>> ig;
    for (R *r : imms) { Str k = uid(r) + "|" + act_name(r); bool f = false; for (auto &g : ig) if (g.first == k) { g.second.push_back(r); f = true; } if (!f) ig.emplace_back(k, Rs(1, r)); }
    for (const auto &g : ig) {
        Str why = act_name(g.second[0]); Rs cl = g.second; int32_t tot = 0;
        for (R *x : g.second) { tot += in_num(x, "v").v; R *v = invalidate_of(x); if (v && v->claim.empty() && !in_list(cl, v)) cl.push_back(v); }
        say(dot(who(g.second[0]) + ": " + (begins(why, "Absorb") && !drawn_ ? "absorbed " + num(tot) : "immune" + times((int32_t)g.second.size())) + (why.empty() ? "" : ", " + why)), cl, "number", "strike", ev);
    }
    number_blocks(blocks, ev);
    for (const Back &b : backs) say(b.text, b.rs, "number", "strike", ev, b.full);      // (after the lines pulled before them, their keys the same)
    pulls.clear(); backs.clear();
}
// blocks (ruling 15): one unit's by one shield are one line, the amounts as a hit's, then what is left. A shield that counts
// hits is not worded like one that absorbs an amount (his ruling of 2026-12-24): "now N" is always uses, "N left" always damage
// still absorbed. "Dave: blocked 105, Demon Shield now 2.", "Dave: blocked 210, Demon Shield x2, now 1.", "Emmy: blocked 70,
// Spellscreen, 263 left."; the block that ends it "broken", the shield's loss claimed with it
void Composer::number_blocks(const Rs &blocks, const Strs &ev)
{
    std::vector<std::pair<Str, Rs>> bg;
    auto over = [&](const R *b) { return b->brk && b->brk->fx_left.v <= 0; };      // (a stack taken off leaves the others)
    for (R *b : blocks) {
        Str k = uid(b) + "|" + act_name(b) + "|" + num(b->dmg); size_t i = 0; while (i < bg.size() && bg[i].first != k) i++;
        if (i == bg.size()) bg.emplace_back(k, Rs(1, b)); else bg[i].second.push_back(b);
        if (over(b)) bg[i].first = "done|" + num(b->stamp);
    }
    for (const auto &g : bg) {
        R *b = g.second.back(); int32_t n = (int32_t)g.second.size(), sum = 0; std::vector<int32_t> vs; Str sn = act_name(b), left = in(b, "left"), lk = card(in(b, "k"), "lk"); Rs cl; Num now;
        for (R *x : g.second) {
            cl.push_back(x); Num v = in_num(x, "v"); if (v.has) { vs.push_back(v.v); sum += v.v; }
            R *iv = invalidate_of(x); if (iv && iv->claim.empty() && !in_list(cl, iv)) cl.push_back(iv);
            if (x->brk) { cl.push_back(x->brk); if (!over(x) && (!now.has || x->brk->fx_left.v < now.v)) now = x->brk->fx_left; }
        }
        Strs am; if (drawn_) am.push_back(num(sum)); else for (size_t i = 0; i < vs.size();) { size_t k = i + 1; while (k < vs.size() && vs[k] == vs[i]) k++; am.push_back(num(vs[i]) + times((int32_t)(k - i))); i = k; }
        bool all = (int32_t)vs.size() == n, uses_ = lk == "uses" || lk == "maxUses", many = all && n > 1 && drawn_ && !sn.empty(); int32_t lv = 0; if (uses_ && whole(left, lv) && lv > 0) now = Num(lv);
        if (many) sn = W.src_times(sn, n);
        Str end = over(b) ? ", broken" : now.has ? (many ? ", now " : " now ") + num(now.v) : left.empty() || uses_ ? "" : ", " + left + " left";
        say(dot(who(b) + ": " + (b->dmg == jt::D_REDUCTION ? "reduced" : "blocked") + (all ? " " + joined(am, ", ") : times(n)) + ", " + sn + end), cl, "number", "strike", ev);
    }
}
// each block with the loss it made, before any of the run's lines are said (renews: the state says no loss of its own for it)
void Composer::pair_blocks(const Rs &blocks)
{
    Rs used;
    for (bool own : {true, false}) for (R *b : blocks) if (!b->brk) { b->brk = break_of(b, act_name(b), used, own); if (b->brk) { used.push_back(b->brk); b->brk->renews = true; } }
}
// the shield record a block ends or takes a stack off: the unclaimed remove of the same name on the same unit under the same
// root, among the 60 records after it; first each block's own (before another block by the shield), then one left over by
// several blocks at once
Composer::R *Composer::break_of(R *b, const Str &sn, const Rs &used, bool own)
{
    for (size_t i = (size_t)b->at + 1; i < recs.size() && i <= (size_t)b->at + 60; i++) {
        R *x = &recs[i];
        if (x->k == K_FXREMOVE && x->claim.empty() && !in_list(used, x) && x->root == b->root && x->name == sn && uid(x) == uid(b)) return x;
        if (own && x->ty == 7 && uid(x) == uid(b) && act_name(x) == sn) return nullptr;
    }
    return nullptr;
}

// ==== BONDS: an effect one unit keeps on another, said by both units and never as a gain: "Dark Knight protecting Disciple,
// Coward.", "Leon no longer taunting Raider.", "Lydia's Blessing on Wensho ends." (his rulings of 2026-12-10). An add gives its
// unit and its giver, a remove names its add, so what stands is counted here from the records, and no list is read
const Composer::Bond *Composer::bond_of(const Str &n)
{
    static const Bond T[] = {{"Protect", "protecting"}, {"Taunt", "taunting"}, {"Trash Talker", nullptr, nullptr, "Taunt"}, {"Support", "supporting"}, {"Squad Support", "supporting", "Squad Support"},
        {"Inspire", "inspiring"}, {"Track", "tracking"}, {"Charm", "charming"}, {"Bargain", "bargaining with"}, {"Analyze", "analyzing"}, {"Grab", "grabbing"}, {"Serve", "serving"}, {"Assist", "assisting"},
        {"Extort", "extorting"}, {"Entangle", "entangling"}, {"Entomb", "entombing"}, {"Pounce", "pouncing on"}, {"Devour", "devouring"},
        {"Dark Bond"}, {"Parasitic Bond"}, {"Blessing"}, {"Mark"}, {"Debt"}, {"Possession"}, {"Draw Soul"}, {"Assign Target"}, {"Marked Target"}, {"Motion Tracker"}, {"Acquire Target"}, {"Lover's Trance"},
        {"Restraining Order"}, {"Absorb Soul"}, {"Bloodlet"}, {"Directive"}, {"Nuisance"}, {"Celebrity"}, {"Bodyguard"}, {"Wall of Ice"}, {"Sleight of Hand"}, {"Subpoena"}, {"Gaze"}, {"Suggestion"},
        {"Big Slam"}, {"Toxic Slam"}, {"Blazing Slam"}, {"Drag Under"}, {"Sic 'em"}, {"Invade Mind"}, {"Soul Eater"}, {"Bulwark"}, {"Vine Guard"}, {"Forcefield"},
        {"Loan"}, {"Smart Pistol"}, {"Fortify"}, {"Duel"}, {"Arcane Conduit"}, {"Love Potion"}, {"Racketeer"}};
    static const std::unordered_map<Str, const Bond *> M = [] { std::unordered_map<Str, const Bond *> m; for (const Bond &b : T) m[b.name] = &b; return m; }();
    auto f = M.find(n); return f == M.end() ? nullptr : f->second;
}
// (pt: the other unit where the effect keeps it in its data, Sic 'em's and Grab's; else the unit it is on)
void Composer::bond_count(R *r)
{
    if (r->k == K_FXCLEAR) { Str id = uid(r); for (Pair &p : pairs) if (p.o == id) { p.stand = 0; p.told = false; p.cleared = r->stamp; } return; }
    const Bond *b = bond_of(r->name); if (!b) return;
    if (r->k == K_FXADD) {
        Str o = in(r, "pt"), a = in(r, "us"); if (o.empty()) o = uid(r); if (a.empty()) a = uid(r); if (r->resisted || a.empty() || a == o) return;
        for (size_t i = 0; i < pairs.size(); i++) if (pairs[i].b == b && pairs[i].a == a && pairs[i].o == o) r->pair = (int)i;
        if (r->pair < 0) { Pair p; p.b = b; p.a = a; p.o = o; r->pair = (int)pairs.size(); pairs.push_back(p); }
        if (r->landed) { r->on = true; pairs[(size_t)r->pair].stand++; }
        return;
    }
    Str e = in(r, "e"); int32_t s; R *a = e.size() > 1 && e[0] == 'e' && whole(e.substr(1), s) ? find(s) : nullptr; if (!a || a->k != K_FXADD || elsewhere(r)) return;
    r->pair = a->pair; if (a->on && a->stamp > pairs[(size_t)a->pair].cleared) { a->on = false; pairs[(size_t)a->pair].stand--; }
}
// a step's bonds: those begun, ended or gone to another count, each kind a giver's on one line; a cast named for its bond is that
// line, and its renewal on the same unit is said again. What a pair's records come to is what is said: one put on and taken off,
// or taken off and put back, says nothing
std::vector<Composer::BLine> Composer::bond_lines(int32_t u, const Rs &rs, const Str &skn, std::vector<Held> &held)
{
    std::vector<BLine> ls; std::vector<std::pair<int, Rs>> by; R *sr = use_rec(uses[u]);
    for (R *r : rs) if (r->claim.empty() && bond_rec(r)) {
        if (r->pair < 0) {
            Str e = in(r, "e"), id = uid(r); int32_t s; R *a = r->k == K_FXREMOVE && e.size() > 1 && whole(e.substr(1), s) ? find(s) : nullptr; bool own = false;
            for (const Pair &p : pairs) if (p.b == bond_of(r->name) && p.a == id) own = true;
            if (r->resisted || (a ? a->loose : !own)) r->loose = true; else silence(r, "the giver's own record of a bond");
            continue;
        }
        size_t i = 0; while (i < by.size() && by[i].first != r->pair) i++; if (i == by.size()) by.emplace_back(r->pair, Rs()); by[i].second.push_back(r);
    }
    for (auto &x : by) {
        Pair &p = pairs[(size_t)x.first]; R *add = nullptr; for (R *r : x.second) if (r->k == K_FXADD && r->landed) add = r;
        bool mine = sr && sr->name == p.b->name && uid(sr) == p.a; int end = -1; const char *no = "a bond renewed"; const Held *h = nullptr;
        for (const Held &d : held) if (d.sr->name == p.b->name && uid(d.sr) == p.a) h = &d;
        if (p.stand > 0) {
            if (add && (!p.told || (mine && p.use != u))) {
                end = 0; R *a0 = nullptr; if (mine && !h) kids(sr, [&](R *k) { if (!a0 && k->ty == 0) a0 = k; });
                if (a0 && in(a0, "tg") == p.o && !sr->claim.empty() && !begins(sr->claim, "silent:")) { end = -1; no = "a bond its use's line says"; }
            } else if (p.told && !p.b->verb && p.stand != p.n) end = 2;
            p.told = true; p.use = u;
        } else if (p.told) {
            p.told = false; end = 1; const Str *st = I.polled(p.o, "st"); bool gone = st && *st != "u"; for (const Fall &d : dead) if (d.id == p.o) gone = true; for (const Fall &d : downs) if (d.id == p.o && d.use == u) gone = true;
            bool over = false; for (R *y : rs) if (y->k == K_FXCLEAR && side_id(uid(y))) over = true;      // (the battle's end clears both sides)
            if (over) { end = -1; no = "a bond's end, the battle's"; }
            else if (gone && card(p.o, "side") != "1") { end = -1; no = "a bond's end, its unit downed or dead"; }
        } else no = "a bond gone as it came";
        p.n = p.stand; if (end < 0) {
            if (h && p.told) { Rs hr(1, h->sr); if (h->a0) hr.push_back(h->a0); silence(hr, "a cast on a bond that stands"); held.erase(held.begin() + (h - held.data())); }      // (one trait set off by several hits casts it as many times)
            silence(x.second, no); continue;
        }
        // (its cause: an add's own call is often the bond's skill, run by a trait's or relic's timer, Leon's Sword's)
        R *by_ = end == 1 ? x.second[0] : add, *up = by_ && cause_w(by_, skn).empty() ? parent(by_) : nullptr; bool turn = uses[u].k == K_TURNEND || uses[u].k == K_TURNSTART;
        Str cs = h ? h->reason : (by_ && !(turn && end == 1) ? cause_w(by_, skn) : Str()); if (!h && cs.empty() && end == 0 && up && up->k == K_TIMER) { cs = cause(up).game || begins(cause(up).cls, "timegame.gems.") ? cause(up).words : Str(); if (bare(cs) == bare(skn) || bare(cs) == bare(p.b->name)) cs.clear(); }
        if (p.b->why) cs = p.b->why; else if (end == 1 && has(cause(by_).cls, ".hidden.")) cs.clear(); BLine *l = nullptr;
        for (BLine &y : ls) if (!l && y.b == p.b && y.a == p.a && y.end == end && y.cs == cs && (end != 2 || y.n == p.stand)) l = &y;
        if (!l) { BLine y = {p.b, p.a, cs, end, Strs(), end == 1 ? 0 : p.stand, Rs(), Str(), h != nullptr}; if (h) { y.recs.push_back(h->sr); if (h->a0) y.recs.push_back(h->a0); } ls.push_back(y); l = &ls.back(); }
        l->os.push_back(p.o); l->recs.insert(l->recs.end(), x.second.begin(), x.second.end());
    }
    for (size_t i = held.size(); i-- > 0;) for (const BLine &l : ls) if (l.use && in_list(l.recs, held[i].sr)) { held.erase(held.begin() + (long)i); break; }
    for (size_t i = ls.size(); i-- > 0;) if (ls[i].b->rides) for (size_t j = 0; j < ls.size(); j++) if (j != i && Str(ls[j].b->name) == ls[i].b->rides && ls[j].a == ls[i].a && ls[j].end == ls[i].end && ls[j].os == ls[i].os) {
        ls[j].with += Str(", with ") + ls[i].b->name; ls[j].recs.insert(ls[j].recs.end(), ls[i].recs.begin(), ls[i].recs.end()); ls.erase(ls.begin() + (long)i); break;
    }
    return ls;
}
Str Composer::bond_text(const BLine &l)
{
    const Str a = name_of(l.a), nm = l.b->name, on = who_w(l.os), k = l.end == 0 && l.os.size() == 1 ? times(l.n) : Str();
    if (l.b->verb) return use_text(a, (l.end == 1 ? "no longer " : "") + Str(l.b->verb) + " " + on + k + l.with, l.cs, " ");
    return use_text(a + "'s", nm + (l.end == 2 ? " now " + num(l.n) : k) + " on " + on + (l.end == 1 ? " ends" : "") + l.with, l.cs, " ");
}
// lines alike but for their units, one after another, are one: "Imp Champ protecting Red Imp A and B and Slasher, Protective."
void Composer::bond_put(const BLine &l)
{
    if (!b_hold.empty()) { BLine &h = b_hold.back(); if (h.b == l.b && h.a == l.a && h.end == l.end && h.cs == l.cs && h.with == l.with && l.end != 2) { for (const Str &o : l.os) if (!has(h.os, o)) h.os.push_back(o); h.recs.insert(h.recs.end(), l.recs.begin(), l.recs.end()); h.use = h.use || l.use; return; } bond_flush(); }
    b_hold.push_back(l);
}
void Composer::bond_flush() { std::vector<BLine> ls; ls.swap(b_hold); for (const BLine &l : ls) { bool j = t_join; t_join = false; say(dot(bond_text(l)), l.recs, "bond", l.use ? "use" : "line", Strs()); t_join = j; } }
// a cast named for its bond waits for the bond, a few frames after it, whatever comes between
bool Composer::held_waits(const Held &d) { return bond(d.sr->name) && !ending_ && !in_list(fin, step(d.sr)) && frame_now() - d.sr->frame < 300; }
// a line of the old look's about a bond
bool Composer::bond_says(const Str &tx)
{
    size_t q = tx.find("'s "); if (q != Str::npos) { Str t = tx.substr(q + 3); size_t e = std::min({t.find(" on "), t.find(" now "), t.find(" x")}); if (e != Str::npos && bond(t.substr(0, e))) return true; }
    if (has(tx, ": ")) return false;
    for (const char *v : {"protecting", "taunting", "supporting", "inspiring", "tracking", "charming", "bargaining with", "analyzing", "grabbing", "serving", "assisting", "extorting", "entangling", "entombing", "pouncing on", "devouring"}) if (has(tx, Str(" ") + v + " ")) return true;
    return false;
}

// ==== THE STATE: one step's effects, resists, free turns, sides, interrupts, bleed-out, sleep, stat words, pictures, turn words
// and arrivals (rulings 2 to 7, 16, 17), once they are complete, said in record order
static Str cap_words(bool turns, int32_t cap) { return num(cap) + (turns ? (cap == 1 ? " turn" : " turns") : (cap == 1 ? " stack" : " stacks")); }
bool Composer::died_before(const Str &id, const R *r, int32_t u) const { for (const Fall &d : dead) if (d.id == id && d.stamp < r->stamp && d.use == u) return true; return false; }
// a unit's Resist count left where it stood by a step's records (ruling 2: a count line only when the count changes)
bool Composer::resist_same(const Rs &rs, const Str &id) const
{
    R *f = nullptr, *l = nullptr; for (R *y : rs) if ((y->k == K_RESADD || y->k == K_RESREMOVE) && uid(y) == id) { if (!f || y->stamp < f->stamp) f = y; if (!l || y->stamp > l->stamp) l = y; }
    return f && f->res_was.has && in_num(l, "n").is(f->res_was);
}
// a unit's stacks of an effect, kept in record order (ruling 3: a stack taken off says the count left, "loses" only the last).
// A landed add of a stacking effect gives the count before it (was); a remove of a stack standing takes one off; a clear ends
// them all. Not known, so "loses" as before: a count no add's was has given, a duration's, a remove naming no add seen
void Composer::fx_count(R *r)
{
    Str id = uid(r); if (id.empty()) return;
    if (r->k == K_FXCLEAR) { for (Fx &x : fx) if (x.id == id) x.n = Num(0); return; }
    if (r->name.empty()) return;
    Str k = id + "|" + r->name; Fx *f = nullptr; for (Fx &x : fx) if (x.key == k) f = &x;
    if (!f) { fx.emplace_back(); f = &fx.back(); f->key = k; f->id = id; }
    if (r->k == K_FXADD) {
        if (r->resisted) return;
        Num was = in_num(r, "was");
        if (!r->landed) fx_no["e" + num(r->stamp)] = true; else f->n = in(r, "ck") != "t" && was.has ? Num(was.v + 1) : Num();
        return;
    }
    Str e = in(r, "e"); if (e.empty() || e[0] == 'x' || fx_no.count(e) || fx_gone.count(e) || elsewhere(r)) return;
    fx_gone[e] = true; if (f->n.has && f->n.v > 0) { f->n.v--; r->fx_left = f->n; }
}
// the stacks a step's last remove of an effect leaves on a unit (0 when not known: "loses")
int32_t Composer::fx_left(const Rs &rs, const Str &id, const Str &nm) const
{
    R *l = nullptr; for (R *y : rs) if (y->k == K_FXREMOVE && !y->renews && y->name == nm && uid(y) == id && (!l || y->stamp > l->stamp)) l = y;
    return l ? l->fx_left.v : 0;
}
// MOVES: a loss that may be half of one waits for its gain, which the game makes when the skill's picture arrives (Rune Spell's,
// about 0.7 seconds after the loss): a trait or skill took off the acting unit's own gift, no gain of it yet, the use not over
// (the gain often comes with no parent, its picture's own call: the giver it names, "us", joins them, never its time)
Str Composer::mover(const R *y) const { Str by = in(y, "us"); return by.empty() ? uid(y) : by; }
bool Composer::gift(const R *x, const Str &by)
{
    Str e = in(x, "e"); int32_t s; R *a = !by.empty() && e.size() > 1 && e[0] == 'e' && whole(e.substr(1), s) ? find(s) : nullptr;
    return a && a->k == K_FXADD && mover(a) == by;
}
bool Composer::move_to(R *x, R *y) { return y->k == K_FXADD && y->landed && y->stamp > x->stamp && y->name == x->name && uid(y) != uid(x) && cause(y).cls == cause(x).cls && gift(x, mover(y)); }
bool Composer::move_waits(R *x, const Rs &rs, const Use &us, const Str &skn)
{
    R *sr = use_rec(us); if (!sr || us.k != K_SKILL || !fallback(us).empty() || cause_w(x, skn).empty() || !gift(x, uid(sr)) || fx_left(rs, uid(x), x->name) > 0) return false;
    for (R *y : rs) if (move_to(x, y)) return false;
    return true;
}
void Composer::state(int32_t u, const Rs &rs)
{
    const Use us = uses[u]; R *sr = use_rec(us); Str skn = sr ? sr->name : ""; bool turn = us.k == K_TURNSTART || us.k == K_TURNEND;
    // the uses held for this step's result; a batch with only its cost holds none
    std::vector<Held> held; bool result = false; for (R *r : rs) if (r->k != K_MP && r->k != K_NUM && r->k != K_HP && r->k != K_WORD && r->k != K_WORDFALL) result = true;
    if (result) { std::vector<Held> keep; for (const Held &d : defer) (step(d.sr) == u ? held : keep).push_back(d); defer.swap(keep); }

    std::deque<Grp> grp_; std::deque<Cnt> cnt_; std::vector<Grp *> groups; std::vector<Cnt *> cnts;
    auto add_g = [&](Str oc, const Str &nm, const Str &cs, const Str &id, const Rs &add) {
        if (side_id(id)) oc += " side";
        const Str fw = add.empty() ? Str() : in(add[0], "fw");
        Grp *g = nullptr; for (Grp *x : groups) if (!g && x->oc == oc && x->nm == nm && x->cs == cs && x->fw == fw) g = x;
        if (!g) { grp_.emplace_back(); g = &grp_.back(); g->oc = oc; g->nm = nm; g->cs = cs; g->fw = fw; groups.push_back(g); }
        size_t i = (size_t)(std::find(g->ids.begin(), g->ids.end(), id) - g->ids.begin()); if (i == g->ids.size()) { g->ids.push_back(id); g->cnt.push_back(1); } else g->cnt[i]++;
        g->recs.insert(g->recs.end(), add.begin(), add.end());
    };
    // a count ("now N"): a unit's or side's highest in the step; a stack taken off, the count it leaves (last)
    auto add_c = [&](const Str &id, const Str &nm, const Num &n, const Rs &add, bool last) {
        Cnt *c = nullptr; for (Cnt *x : cnts) if (!c && x->id == id && x->nm == nm) c = x;
        if (!c) { cnt_.emplace_back(); c = &cnt_.back(); c->id = id; c->nm = nm; c->n = n; cnts.push_back(c); } else if (n.has && (last || !c->n.has || n.v > c->n.v)) c->n = n;
        c->recs.insert(c->recs.end(), add.begin(), add.end());
    };
    struct Res { Str id; Strs names; std::vector<int32_t> n; Rs recs; Num left; }; std::deque<Res> res;
    auto res_of = [&](const Str &id) -> Res & { for (Res &x : res) if (x.id == id) return x; res.emplace_back(); res.back().id = id; return res.back(); };
    struct Free { Str why; Strs ids; Rs recs; bool gone = false; }; std::deque<Free> frees;
    struct Buff { R *r; Str id, st, dir; }; std::vector<Buff> buffs;
    struct PicR { R *r; Str id, p; }; std::vector<PicR> picl;
    struct TW { Str key, id, words; Rs recs; }; std::vector<TW> tws, lws;
    Rs shifts;
    Strs arr_names; Rs arr_recs, rsame;
    struct Q { int32_t at; Str text; Rs recs; const char *rule, *kind; const BLine *b = nullptr; }; std::vector<Q> qs;      // (the step's lines in record order, each by its oldest record)
    auto q = [&](const Str &tx, const Rs &rr, const char *rule, const char *kind) {
        int32_t m = -1; for (R *r : expand(rr)) if (m < 0 || r->stamp < m) m = r->stamp;
        size_t at = qs.size(); while (at > 0 && qs[at - 1].at > m) at--;
        Q x; x.at = m; x.text = tx; x.recs = rr; x.rule = rule; x.kind = kind; qs.insert(qs.begin() + (long)at, x);
    };
    const std::vector<BLine> bls = bond_lines(u, rs, skn, held); for (const BLine &l : bls) { q(Str(), l.recs, "bond", "line"); for (Q &x : qs) if (x.recs == l.recs) x.b = &l; }
    for (R *r : rs) if (r->claim.empty() && !bond_rec(r)) {
        const Str id = uid(r); const Rs one(1, r);
        switch (r->k) {
        case K_INVALIDATE: { bool st = false; kids(r, [&](R *x) { if (x->ty == 7) st = true; }); if (!st) silence(r, "an immunity with no stopped hit"); break; }
        case K_RESREMOVE: { Res &g = res_of(id); g.recs.push_back(r); g.left = in_num(r, "n"); break; }
        case K_RESADD: if (resist_same(rs, id)) rsame.push_back(r); else { Num n = in_num(r, "n"); add_g("resist", "Resist", n.has ? num(n.v) : "", id, one); } break;
        case K_WORD: case K_WORDFALL:
            if (r->name == "RESISTED") { R *o = word_owner(r); if (o) res_of(uid(o)).recs.push_back(r); }
            else if (lower(trim(r->name)) == "refraction") silence(r, "a word its cast's line says");
            else if (r->name == "PROGRESS+" || r->name == "PROGRESS-" || r->name == "IMMUNE" || popup_said(r)) silence(r, "a word its record's line says");
            else if (r->k == K_WORDFALL || !turn_word(r)) { Str id_ = word_unit(r), w = W.word_spoken(trim(r->name)), k = id_ + "|" + w; if (w.empty()) { silence(r, "an empty word"); break; } TW *t = nullptr; for (TW &x : lws) if (!t && x.key == k) t = &x; if (!t) { lws.emplace_back(); t = &lws.back(); t->key = k; t->id = id_; t->words = w; } t->recs.push_back(r); }
            else { Str tu = turn_unit(r), w = word_said(r), k = tu + "|" + w; TW *t = nullptr; for (TW &x : tws) if (!t && x.key == k) t = &x; if (!t) { tws.emplace_back(); t = &tws.back(); t->key = k; t->id = tu; t->words = w; } t->recs.push_back(r); }
            break;
        case K_BANNER: { Str w = banner(r); if (w.empty()) silence(r, "a banner its use or line says"); else q(w, one, "banner", "line"); break; }
        case K_ACTION: if (r->ty == 5) { Str w = act_name(r); Free *f = nullptr; for (Free &x : frees) if (!f && x.why == w) f = &x; if (!f) { frees.emplace_back(); f = &frees.back(); f->why = w; } if (!has(f->ids, id)) f->ids.push_back(id); f->recs.push_back(r); } break;
        case K_FXADD: {
            if (r->resisted) { Res &g = res_of(id); size_t i = (size_t)(std::find(g.names.begin(), g.names.end(), r->name) - g.names.begin()); if (i == g.names.size()) { g.names.push_back(r->name); g.n.push_back(1); } else g.n[i]++; g.recs.push_back(r); break; }
            if (r->name.empty() || r->name == "null") { silence(r, "a gain with no name"); break; }
            if (in(r, "fq") == "1") { silence(r, "an effect its watcher says"); break; }
            Str by = arrival(r, id, rs); if (!by.empty()) { arr.push_back(id); arr_names.push_back(name_of(by) + "'s " + name_of(id)); arr_recs.push_back(r); break; }
            // the caps (rulings 3 and 4): ck t a duration, s a stack count; was, what stood before; a re-apply at or above the cap
            // is "maxed" with the cap; a stack added onto others is its count
            Str ck = in(r, "ck"); Num cap = in_num(r, "cap"), was = in_num(r, "was"); bool on = was.has && was.v > 0, full = cap.has && was.has && was.v >= cap.v;
            R *ren = nullptr, *gone = nullptr; kids(r, [&](R *x) { if (!ren && x->k == K_FXREMOVE && x->name == r->name && uid(x) == id && x->claim.empty()) ren = x; });
            if (!ren) for (R *y : rs) if (!gone && y->k == K_FXREMOVE && y->stamp > r->stamp && y->frame == r->frame && y->name == r->name && uid(y) == id && y->claim.empty() && y->parent != r->stamp) gone = y;
            Rs both = one; if (ren) { ren->renews = true; both.push_back(ren); }
            Str cw = cause_w(r, skn);
            // A CHANNEL: its unit's own effect says it with its turns, "Dave channels Binding Ritual, 1 turn."; its other records nothing
            if (in(r, "ch") == "1") {
                Str us_ = in(r, "us"); if (!us_.empty() && us_ != id) { silence(both, "a channel's other record"); break; }
                Str tc = in(r, "pt"); Chan c = {id, r->name, r->stamp, cap.has ? cap.v : 0, 0}; chans.push_back(c);
                add_g("channel|" + (tc.empty() || tc == id ? Str() : " on " + name_of(tc)) + (cap.has ? ", " + cap_words(true, cap.v) : Str()), r->name, "", id, both); break;
            }
            if (ck == "t" && on && (ren || in(r, "rw") == "1")) add_g(full ? "maxed|" + cap_words(true, cap.v) : "renewed", r->name, cw, id, both);
            else if (ck == "s" && full) add_g("maxed|" + cap_words(false, cap.v), r->name, cw, id, both);
            else if ((ck == "s" || ck.empty()) && on) add_c(id, r->name, Num(was.v + 1), both, false);
            else if (ren) add_g("renewed", r->name, cw, id, both);
            else if (gone && !r->landed) { gone->renews = true; both.push_back(gone); silence(both, "flicker"); }
            else if (r->landed) add_g("gain", r->name, cw, id, one);
            else r->left = true;      // (a count gone up on an effect in place, no caps read)
            break; }
        case K_FXREMOVE:
            if (r->renews) break;
            if (Chan *c = chan_of(r)) { bool cut_ = c->turns - c->starts > 1 && !died_before(id, r, u); Str nm = c->name; chans.erase(chans.begin() + (c - chans.data())); if (cut_) q(dot(name_of(id) + "'s channel broken, " + nm), one, "effect", "line"); else silence(r, "a channel run out"); }
            else if (r->name.empty()) silence(r, "a loss with no name");
            else if (in(r, "fq") == "1") silence(r, "an effect its watcher says");
            else if (begins(in(r, "e"), "x")) silence(r, "a remove of an effect that wasn't there");      // (its record found none: the game's own just-in-case call, Divine Shield's at each cast)
            else if (elsewhere(r)) silence(r, "a remove of an effect another list holds");
            else if (died_before(id, r, u)) silence(r, "losses at a recorded death");
            else if (move_waits(r, rs, us, skn)) { HeldLoss h = {r, u}; hloss.push_back(h); }
            else { int32_t l = fx_left(rs, id, r->name); if (l > 0) add_c(id, r->name, Num(l), one, true); else add_g("loss", r->name, turn ? "" : cause_w(r, skn), id, one); }
            break;
        case K_FXCLEAR: { bool any = false; for (R *y : rs) if (y->k == K_FXREMOVE && uid(y) == id && y->parent == r->parent) any = true; silence(r, any ? "a clear said by its losses" : "a clear with nothing listed"); break; }
        case K_STADD: case K_STREMOVE:
            if (is_side(r)) {
                Num cap = in_num(r, "cap"), was = in_num(r, "was"); Str nm = stack_name(r);
                if (r->k == K_STADD && in(r, "ck") == "s" && cap.has && was.has && was.v >= cap.v) add_g("maxed|" + cap_words(false, cap.v), nm, "", id, one); else add_c(id, nm, in_num(r, "n"), one, false);
            }
            break;
        case K_NUM: silence(r, "a number its hit record says"); break;
        case K_MP: {
            R *p = parent(r), *sib = nullptr; if (p) kids(p, [&](R *y) { if (!sib && y->k == K_NUM && nq_direct(y) && uid(y) == id) sib = y; }); Str f = f0(r);
            if (sib) { if (!sib->claim.empty()) silence(r, "an MP change its number says"); }      // (else its number's line claims it)
            else if (f == "timegame.Character.hurt") silence(r, "part of its hit");
            else if (!in(r, "k").empty() || (p && p->k == K_SKILL) || f == "timegame.BattleAI.handleSkill") silence(r, "a use's cost");
            else silence(r, "an MP change with no number drawn");
            break; }
        case K_INTERRUPT: if (in(r, "was") == "1") silence(r, "an interrupt on a unit already interrupted"); else add_g("interrupted", "Interrupted", int_cause(r, skn), id, one); break;
        case K_BLEED:      // (a tick only when the unit is downed and can bleed out: it also runs at a turn's end for units not downed)
            if (in(r, "dn") != "1" || in(r, "can") != "1") silence(r, "not a bleed-out tick");
            else if (in_num(r, "n").has && in_num(r, "n").v < 0) silence(r, "a bleed-out count run out: its death");      // (below zero the game draws no count: Character.handleBleedOut L3150 goes to handleDeath, L3156, not the counter, L3195)
            else { bool d = false; for (const Fall &x : downs) if (x.id == id && x.use == u) d = true; Num n = in_num(r, "n"); if (d) silence(r, "a bleed-out count its downed line says"); else add_g("bleed", "bleed out", n.has ? num(n.v) : "", id, one); }
            break;
        case K_SHIFT: shifts.push_back(r); break;
        case K_SLEEP: add_g("asleep", "asleep", "", id, one); break;
        case K_WAKE: if (f0(r) == "timegame.Character.handleDowned") silence(r, "a downing's sprite"); else add_g("awake", "awake", "", id, one); break;
        case K_BUFF: {
            Str st, dir; bool known = stat_of(r, st, dir);
            if (in(r, "dr") == "1") silence(r, "a stat word never drawn");
            else if (known && bond(st)) silence(r, "a stat word its bond line says");
            else if (died_before(id, r, u)) silence(r, "stat words at a recorded death");
            else if (!known || id.empty()) r->left = true;
            else { Buff b = {r, id, st, dir}; buffs.push_back(b); }
            break; }
        case K_PIC: case K_PICATLAS: case K_PICSPRITE: {
            Str pn = in(r, "p"); R *pp = parent(r);
            if (r->k == K_PICSPRITE && pn.empty() && pp && (pp->k == K_PIC || pp->k == K_PICATLAS)) { if (pp->claim.empty()) pp->with.push_back(r); else silence(r, "a picture's sprite, with its picture"); }
            else if (pn.empty() || id.empty()) r->left = true;
            else { PicR p = {r, id, pn}; picl.push_back(p); }
            break; }
        default: break;
        }
    }
    auto put = [](Rs &a, const Rs &b) { a.insert(a.end(), b.begin(), b.end()); };
    // a side's gain or renewal and its count in one step are one apply, said by the count: "All enemies: Caltrops now 5."
    { std::vector<Grp *> sg; for (Grp *g : groups) if (g->oc == "gain side" || g->oc == "renewed side") sg.push_back(g);
      for (Grp *g : sg) { Cnt *c = nullptr; for (Cnt *x : cnts) if (!c && has(g->ids, x->id) && bare(x->nm) == bare(g->nm)) c = x; if (c && g->ids.size() == 1) { put(c->recs, g->recs); drop(groups, g); } } }
    // a count taken to its cap and an apply at the cap in one cast are one line, the maxed apply's
    { std::vector<Grp *> mx; for (Grp *g : groups) if (begins(g->oc, "maxed|") && has(g->oc, " stack")) mx.push_back(g);
      for (Grp *g : mx) {
          Num cap; for (R *r : g->recs) if (!cap.has) cap = in_num(r, "cap");
          std::vector<Cnt *> cs; for (Cnt *c : cnts) if (has(g->ids, c->id) && bare(c->nm) == bare(g->nm) && c->n.has && cap.has && c->n.v == cap.v) cs.push_back(c);
          for (Cnt *c : cs) { put(g->recs, c->recs); drop(cnts, c); }
      } }
    // a gain and a count of one effect on one unit in one step are one apply, the gain with its count; the units with
    // different counts, a group for each count
    { std::vector<Cnt *> used; std::vector<Grp *> more;
      for (Grp *g : groups) if (g->oc == "gain") {
          std::vector<int32_t> ks, kd;
          for (size_t i = 0; i < g->ids.size(); i++) { int32_t k = g->cnt[i]; for (Cnt *c : cnts) if (c->id == g->ids[i] && c->nm == g->nm && c->n.has && c->n.v > 0 && !in_list(used, c)) { k = c->n.v; put(g->recs, c->recs); used.push_back(c); } ks.push_back(k); if (!in_list(kd, k)) kd.push_back(k); }
          g->cnt = ks; if (kd.size() < 2) continue;
          const Grp all = *g;
          for (size_t j = 0; j < kd.size(); j++) {
              Grp p = all; p.ids.clear(); p.recs.clear(); p.cnt.clear(); for (size_t i = 0; i < ks.size(); i++) if (ks[i] == kd[j]) { p.ids.push_back(all.ids[i]); p.cnt.push_back(kd[j]); }
              for (R *r : all.recs) if (has(p.ids, uid(r))) p.recs.push_back(r);
              if (j == 0) *g = p; else { grp_.push_back(p); more.push_back(&grp_.back()); }
          }
      }
      groups.insert(groups.end(), more.begin(), more.end()); for (Cnt *c : used) drop(cnts, c); }
    // A MOVE (his ruling of 2026-12-24, "based on parentage not mere effects"): a loss and a gain of one effect by one call are
    // one line only when the loss names the add that put it there and the unit now acting is that add's giver: "Emmy gives
    // Shield Rune to William."; off a third unit, "William moves Divine Shield from Seb to Claire."
    auto take_unit = [&](Grp *g, const Str &id) { Rs got, rest; for (R *x : g->recs) (uid(x) == id ? got : rest).push_back(x); g->recs = rest; size_t k = (size_t)(std::find(g->ids.begin(), g->ids.end(), id) - g->ids.begin()); if (k < g->ids.size()) { g->ids.erase(g->ids.begin() + (long)k); g->cnt.erase(g->cnt.begin() + (long)k); } if (g->ids.empty()) drop(groups, g); return got; };
    { Rs lost; for (Grp *g : groups) if (g->oc == "loss") for (R *x : g->recs) if (x->k == K_FXREMOVE) lost.push_back(x);
      for (R *x : lost) {
          Grp *lg = nullptr, *gg = nullptr; Str to, by; const Str from = uid(x);
          for (Grp *g : groups) { if (g->oc == "loss" && in_list(g->recs, x)) lg = g; if (!gg && g->oc == "gain" && g->nm == x->name) for (R *y : g->recs) if (!gg && move_to(x, y)) { gg = g; to = uid(y); by = mover(y); } }
          if (!lg || !gg) continue;
          size_t li = (size_t)(std::find(lg->ids.begin(), lg->ids.end(), from) - lg->ids.begin()), gi = (size_t)(std::find(gg->ids.begin(), gg->ids.end(), to) - gg->ids.begin()); if (li >= lg->ids.size() || gi >= gg->ids.size() || lg->cnt[li] != gg->cnt[gi]) continue;
          grp_.emplace_back(); Grp *m = &grp_.back(); m->oc = "moved|" + by + "|" + from; m->nm = x->name; m->ids.push_back(to); m->cnt.push_back(gg->cnt[gi]); m->recs = take_unit(lg, from); Rs gr = take_unit(gg, to); put(m->recs, gr); groups.push_back(m);
      } }
    // A SKILL AND ITS RESULT: a held use folds into the gain or renewal of the effect it is named for, on its own unit or its
    // side ("Brand gains Holy Shield, Blessed Mace."); on one other unit, "Claire gives Haste to Brand, a free turn."; else its
    // use line comes first
    struct Pre { Str text; Rs recs; }; std::vector<Pre> pre;
    for (const Held &d : held) {
        Str bn_ = bare(d.sr->name), act = uid(d.sr), tg = in(d.a0, "tg"), side = card(act, "side") == "1" ? ALLIES : ENEMIES; bool own = tg.empty() || tg == act; Rs both(1, d.sr); if (d.a0) both.push_back(d.a0);
        Grp *g = nullptr;
        for (Grp *x : groups) if ((x->oc == "gain" || x->oc == "renewed" || ((x->oc == "gain side" || x->oc == "renewed side") && has(x->ids, side)) || begins(x->oc, "maxed|") || begins(x->oc, "channel|")) && bare(x->nm) == bn_ && (!g || (!has(g->ids, act) && has(x->ids, act)))) g = x;
        Cnt *c = nullptr; if (!g && own && d.reason.empty()) for (Cnt *x : cnts) if (!c && x->id == act && bare(x->nm) == bn_) c = x;
        if (g && g->oc == "gain" && !own && g->ids.size() == 1 && g->ids[0] == tg) {
            Free *ft = nullptr; for (Free &f : frees) if (!ft && !f.gone && f.ids.size() == 1 && f.ids[0] == tg && bare(f.why) == bn_) ft = &f;
            Pre p; p.recs = both; put(p.recs, g->recs); if (ft) { put(p.recs, ft->recs); ft->gone = true; }
            p.text = use_text(name_of(act), g->nm + " to " + name_of(tg) + (ft ? ", a free turn" : "") + (g->fw.empty() ? "" : ", " + g->fw), d.reason, " gives "); pre.push_back(p); drop(groups, g);
        } else if (g && own) { put(g->recs, both); if (g->cs.empty()) g->cs = d.reason; }
        else if (c) put(c->recs, both);      // (a self-cast adding a stack onto its own: its count, "Barricade B: Solidify now 2, Toughness up.")
        else { Pre p; p.text = use_text(name_of(act), d.words, d.reason); p.recs = both; pre.push_back(p); }
    }
    // STAT WORDS (ruling 7): a stat word folds into the gain, renewal, maxed apply or count of the same unit whose add the same
    // trait or skill made; a line on several units takes its words when every unit has the same; any other is said alone, the
    // units with the same words on one line: "Maximus, Ishikawa and Elgeon: All attributes up."
    struct SW { Grp *g; Cnt *c; Str id; Keys keys; Rs recs; }; std::vector<SW> bt, lone;
    auto key_add = [](Keys &ks, const Str &st, const Str &dr, int32_t n) { for (auto &k : ks) if (k.name == st && k.d == dr) { k.n += n; return; } jr::Reads::PopKey k; k.name = st; k.d = dr; k.n = n; ks.push_back(k); };
    auto lone_of = [&](const Str &id) -> SW & { for (SW &x : lone) if (x.id == id) return x; SW s; s.g = nullptr; s.c = nullptr; s.id = id; lone.push_back(s); return lone.back(); };
    for (const Buff &b : buffs) {
        const Str &cls = cause(b.r).cls; Grp *tg = nullptr; Cnt *tc = nullptr;
        if (!cls.empty() && b.st != "Turn progress") {
            for (Grp *g : groups) if (!tg && (g->oc == "gain" || g->oc == "renewed" || begins(g->oc, "channel|") || begins(g->oc, "maxed|") || begins(g->oc, "moved|")) && has(g->ids, b.id)) for (R *x : g->recs) if (x->k == K_FXADD && uid(x) == b.id && cause(x).cls == cls) tg = g;
            if (!tg) for (Cnt *c : cnts) if (!tc && c->id == b.id) for (R *x : c->recs) if (x->k == K_FXADD && cause(x).cls == cls) tc = c;
        }
        SW *e = nullptr;
        if (tg || tc) { for (SW &x : bt) if (!e && x.g == tg && x.c == tc && x.id == b.id) e = &x; if (!e) { SW s; s.g = tg; s.c = tc; s.id = b.id; bt.push_back(s); e = &bt.back(); } } else e = &lone_of(b.id);
        key_add(e->keys, b.st, b.dir, 1); e->recs.push_back(b.r);
    }
    for (size_t i = 0; i < bt.size(); i++) {
        bool first = true; for (size_t j = 0; j < i; j++) if (bt[j].g == bt[i].g && bt[j].c == bt[i].c) first = false; if (!first) continue;
        std::vector<SW *> es; for (SW &x : bt) if (x.g == bt[i].g && x.c == bt[i].c) es.push_back(&x);
        Str w = W.pop_items(es[0]->keys); bool same = es.size() == (bt[i].c ? 1 : bt[i].g->ids.size()); for (SW *x : es) if (W.pop_items(x->keys) != w) same = false;
        for (SW *x : es) if (same) { if (x->c) { x->c->sw = w; put(x->c->recs, x->recs); } else { x->g->sw = w; put(x->g->recs, x->recs); } }
            else { SW &l = lone_of(x->id); for (const auto &k : x->keys) key_add(l.keys, k.name, k.d, k.n); put(l.recs, x->recs); }
    }
    // effects (rulings 3, 4, 17): a unit's effects of one outcome and cause on one line when the same units share them (not with a
    // stat word folded in: each gain keeps the words it drew)
    struct L { Str oc, cs, key; Strs ids, names; Rs recs; Str sw; }; std::vector<L> lines;
    for (Grp *g : groups) {
        Strs ids = by_place(g->ids); Str key = joined(ids, ","); int32_t n = 0; for (int32_t c : g->cnt) n = std::max(n, c);
        Str nm = g->nm + (g->oc == "gain" || begins(g->oc, "moved|") ? times(n) : ""); const Str &o = g->oc, gw = g->fw + (g->fw.empty() || g->sw.empty() ? "" : ", ") + g->sw; L *l = nullptr;
        if (o != "interrupted" && o != "bleed" && o != "asleep" && o != "awake" && o != "resist" && o != "resist side" && gw.empty()) for (L &x : lines) if (!l && x.oc == o && x.cs == g->cs && x.key == key && x.sw.empty()) l = &x;
        if (l) { l->names.push_back(nm); put(l->recs, g->recs); } else { L x; x.oc = o; x.cs = g->cs; x.key = key; x.ids = ids; x.names.push_back(nm); x.recs = g->recs; x.sw = gw; lines.push_back(x); }
    }
    struct CL { Str nm; Num n; Str sw; Strs ids; Rs recs; }; std::vector<CL> clines;      // (the units, or the sides, with the same name and count on one line)
    for (Cnt *c : cnts) {
        CL *l = nullptr; if (c->sw.empty()) for (CL &x : clines) if (!l && x.nm == c->nm && x.n.is(c->n) && x.sw.empty() && begins(x.ids[0], "n:") == begins(c->id, "n:")) l = &x;
        if (l) { l->ids.push_back(c->id); put(l->recs, c->recs); } else { CL x; x.nm = c->nm; x.n = c->n; x.sw = c->sw; x.ids.push_back(c->id); x.recs = c->recs; clines.push_back(x); }
    }
    // pictures: said with the line that names them (a free turn's with the free turn, "poison" for Poisoned), a stun's with its
    // stars line; else "Brand and Claire: Poisoned."
    struct PL { Str say; Strs ids; Rs recs; }; std::vector<PL> plines;
    for (const PicR &p : picl) {
        Str say_, root; pic_say(p.p, say_, root); bool done = false;
        if (p.p == "stunned") { silence(p.r, "a stun its stars line says"); continue; }
        if (root == "free turn") for (Free &f : frees) if (!done && !f.gone && has(f.ids, p.id)) { f.recs.push_back(p.r); done = true; }
        if (!done && root == "free turn") for (Pre &x : pre) if (!done && has(x.text, "a free turn")) { bool f = false; for (R *r : x.recs) if (r->ty == 5 && uid(r) == p.id) f = true; if (f) { x.recs.push_back(p.r); done = true; } }
        if (!done) for (L &l : lines) if (!done && has(l.ids, p.id) && has(lower(joined(l.names, " ") + " " + l.oc + " " + l.cs), root)) { l.recs.push_back(p.r); done = true; }
        if (!done) for (CL &l : clines) if (!done && has(l.ids, p.id) && has(lower(l.nm), root)) { l.recs.push_back(p.r); done = true; }
        if (!done && root == "resist") for (Res &g : res) if (!done && g.id == p.id) { g.recs.push_back(p.r); done = true; }
        if (!done && said_on(u, p.id, root)) { silence(p.r, "a picture its line names"); done = true; }
        if (!done) { PL *l = nullptr; for (PL &x : plines) if (!l && x.say == say_) l = &x; if (!l) { plines.emplace_back(); l = &plines.back(); l->say = say_; } if (!has(l->ids, p.id)) l->ids.push_back(p.id); l->recs.push_back(p.r); }
    }
    for (R *r : rsame) { Res *g = nullptr; for (Res &x : res) if (!g && x.id == uid(r)) g = &x; if (g) g->recs.push_back(r); else silence(r, "a Resist count unchanged"); }

    // ---- the lines
    for (const Pre &p : pre) q(dot(p.text), p.recs, "use", "use");
    // resisted (ruling 2): "Spirit Well: resisted Chill, Frostbite x2, Resist spent."; "Resist now 2" on a partial spend
    for (const Res &g : res) if (!g.names.empty() || g.left.has) {
        Strs ws; for (size_t i = 0; i < g.names.size(); i++) ws.push_back(g.names[i] + times(g.n[i]));
        Str tl = !g.left.has || resist_same(rs, g.id) ? "" : (g.left.v == 0 ? "Resist spent" : "Resist now " + num(g.left.v));
        if (ws.empty() && tl.empty()) silence(g.recs, "a Resist count unchanged");
        else q(dot(name_of(g.id) + ": " + (ws.empty() ? tl : "resisted " + joined(ws, ", ") + (tl.empty() ? "" : ", " + tl))), g.recs, "resisted", "line");
    }
    if (!arr_recs.empty()) { Str said_, all; W.join_text(arr_names, said_, all, grouped()); q(dot(said_), arr_recs, "arrival", "line"); }
    // (his ruling of 2026-12-24: a line that names its cause says it with "gives" or "takes": "Summon Imp gives Binding Ritual to
    // Dave.", "Rune Spell takes Sword Rune from Emmy."; one with no cause, or a reason that is no name, "gains" and "loses")
    auto giver = [](const Str &c) { return !c.empty() && c[0] >= 'A' && c[0] <= 'Z' && !has(c, ", "); };
    for (const Free &f : frees) if (!f.gone && giver(f.why)) q(dot(f.why + " gives a free turn to " + who_w(f.ids)), f.recs, "free turn", "line");
        else if (!f.gone) { Str nm = join(f.ids); q(dot(nm + (plural(f.ids, nm) ? " gain" : " gains") + " a free turn" + (f.why.empty() ? "" : ", " + f.why)), f.recs, "free turn", "line"); }
    for (const L &l : lines) {
        Str w = join(l.ids), what = W.and_join(l.names), cs = l.cs.empty() ? "" : ", " + l.cs, sw = l.sw.empty() ? "" : ", " + l.sw; bool pl = plural(l.ids, w), sd = ends(l.oc, " side"); Str oc = sd ? l.oc.substr(0, l.oc.size() - 5) : l.oc, tx;
        const char *rule = sd ? "side" : "effect";
        if (begins(oc, "moved|")) { size_t bar = oc.find('|', 6); Str by = oc.substr(6, bar - 6), fr = oc.substr(bar + 1); tx = name_of(by) + (fr == by ? " gives " + what : " moves " + what + " from " + name_of(fr)) + " to " + who_w(l.ids) + sw; }
        else if (oc == "gain" && giver(l.cs)) tx = l.cs + " gives " + what + " to " + who_w(l.ids) + sw;
        else if (oc == "loss" && giver(l.cs)) tx = l.cs + " takes " + what + " from " + who_w(l.ids) + sw;
        else if (oc == "gain") tx = w + (pl ? " gain " : " gains ") + what + sw + cs;
        else if (oc == "loss") tx = w + (pl ? " lose " : " loses ") + what + sw + cs;
        else if (oc == "renewed") tx = w + ": " + what + " renewed" + sw + cs;
        else if (begins(oc, "channel|")) tx = w + (pl ? " channel " : " channels ") + what + oc.substr(8) + sw;
        else if (begins(oc, "maxed|")) tx = w + ": " + what + " maxed, " + oc.substr(6) + sw + cs;
        else if (oc == "resist") { Str cz = us.k == K_TURNEND ? cause_w(l.recs[0], skn) : Str(); tx = w + ": Resist now " + l.cs + (cz.empty() ? "" : ", " + cz); rule = "resisted"; }
        else if (oc == "interrupted") { tx = w + ": Interrupted" + cs; rule = "interrupt"; }
        else if (oc == "bleed") { tx = w + ": bleed out " + l.cs; rule = "bleed"; }
        else { tx = w + ": " + oc; rule = "sleep"; }
        q(dot(tx), l.recs, rule, "line");
    }
    for (const CL &l : clines) q(dot(join(l.ids) + ": " + l.nm + " now " + (l.n.has ? num(l.n.v) : "?") + (l.sw.empty() ? "" : ", " + l.sw)), l.recs, begins(l.ids[0], "n:") ? "side" : "effect", "line");
    // stat words said alone; turn progress in its own words
    std::vector<PL> sws;
    for (const SW &e : lone) {
        Rs tp, other; Str up; for (R *r : e.recs) { Str st, dir; stat_of(r, st, dir); if (st == "Turn progress") { if (tp.empty()) up = dir; tp.push_back(r); } else other.push_back(r); }
        Keys rest; for (const auto &k : e.keys) if (k.name != "Turn progress") rest.push_back(k);
        if (!tp.empty()) { Str cz = cause_w(tp[0], skn), nm = name_of(e.id); bool pl = W.plural_who(nm); q(dot(nm + (up == "up" ? (pl ? " gain" : " gains") : (pl ? " lose" : " loses")) + " turn progress" + (cz.empty() ? "" : ", " + cz)), tp, "stat word", "line"); }
        if (!rest.empty()) { Str w = W.pop_items(rest); PL *l = nullptr; for (PL &x : sws) if (!l && x.say == w) l = &x; if (!l) { sws.emplace_back(); l = &sws.back(); l->say = w; } l->ids.push_back(e.id); put(l->recs, other); }
    }
    for (const PL &l : sws) q(dot(join(l.ids) + ": " + l.say), l.recs, "stat word", "line");
    for (const PL &l : plines) q(dot(join(l.ids) + ": " + l.say), l.recs, "picture word", "line");
    for (const TW &t : tws) q(dot(name_of(t.id) + ": " + t.words + times((int32_t)t.recs.size())), t.recs, "turn word", "line");
    for (const TW &t : lws) { Str w = W.cap_first(t.words); q(dot(t.id.empty() ? w + times((int32_t)t.recs.size()) : name_of(t.id) + ": " + t.words + times((int32_t)t.recs.size())), t.recs, "word", t.words.c_str()); }
    if (!shifts.empty()) moves(shifts, sr ? uid(sr) : Str(), q);
    for (const Q &x : qs) if (Str(x.rule) == "word") { Str id_ = word_unit(x.recs[0]); if (named(id_, x.kind)) silence(x.recs, "a word its unit's lines name"); else say(x.text, x.recs, "word", "line", Strs()); } else if (x.b) bond_put(*x.b); else { t_join = Str(x.rule) != "use" && Str(x.rule) != "arrival" && Str(x.rule) != "side"; say(x.text, x.recs, x.rule, x.kind, Strs()); }
    t_join = false;
}

// ---- the held uses whose step ended with nothing to fold into: their use lines
void Composer::held_say(const Held &d) { Rs v(1, d.sr); v.push_back(d.a0); say(dot(use_text(name_of(uid(d.sr)), d.words, d.reason)), v, "use", "use", Strs()); }
void Composer::held_uses(int32_t u) { std::vector<Held> keep, go; for (const Held &d : defer) (step(d.sr) == u ? go : keep).push_back(d); defer.swap(keep); for (const Held &d : go) held_say(d); }
// a use's own line taken as before (the dice's) says the held use it is keyed at first
void Composer::held_at(int32_t ma) { std::vector<Held> keep, go; for (const Held &d : defer) (d.sr->stamp == ma || (d.a0 && d.a0->stamp == ma) ? go : keep).push_back(d); defer.swap(keep); for (const Held &d : go) held_say(d); }

// ==== THE SCHEDULE: a step's records are complete when the timers it started whose firing writes a record of it have fired
// and run (the strikes' two lists, by the call that started them). A timer has fired when a record is written under it, or
// when the game has finished or dropped it (fired(), the caller's poll)
void Composer::intake()
{
    for (; cur < (int32_t)recs.size(); cur++) {
        R *r = &recs[(size_t)cur]; int32_t tl = S.rec(r->at).tlink;
        if (tl && !waits.empty()) fired(tl);
        if (r->k == K_TIMER) { const Cause &c = cause(r); if (c.waits) { Use &u = use(r); Wait w; w.stamp = r->stamp; w.use = u.st; w.hit = c.hit; w.cls = c.cls; waits.push_back(w); u.waiting++; } continue; }
        if (r->k == K_WORD) wd.push_back(r);
        if (r->k == K_SWAP) { const jt::Rec &x = S.rec(r->at); if (x.i0 >= 0 && x.i0 < 6 && x.i1 >= 0) { Swap s; s.parent = r->parent; s.p0 = num(x.i0); s.p1 = num(x.i1); swaps.push_back(s); } }
        if (r->k == K_SHIFT) shift(r);
        if (r->ty == 5) freed_.push_back(uid(r)); else if (r->k == K_WORD && (r->name == "PROGRESS+" || r->name == "PROGRESS-")) progress_.push_back(word_unit(r));
        if (r->k == K_TURNSTART) { Str id = uid(r); for (Chan &c : chans) if (c.id == id) c.starts++; }
        if (r->ty == 1) blow(r); else if (r->k == K_HP) landed_hp(r);
        if (!r->silent_kind && r->k != K_SWAP) (dummy(r) ? blanks : pend).push_back(r);
        if (r->k == K_FXADD || r->k == K_FXREMOVE || r->k == K_FXCLEAR) { fx_count(r); bond_count(r); }
        if (r->k == K_RESADD || r->k == K_RESREMOVE) { Str id = uid(r); Num n = in_num(r, "n"); bool f = false; for (auto &x : resist) if (x.first == id) { r->res_was = x.second; x.second = n; f = true; } if (!f) resist.emplace_back(id, n); }
        Use &u = use(r);
        if (is_outcome(r)) u.out = true;
        if (r->k == K_FINISH && u.of && !in_list(fin, u.of)) fin.push_back(u.of);
        if (is_step(u) && u.st == r->stamp && u.k != K_FINISH) step_root = u.root;
    }
}
void Composer::fired(int32_t stamp) { for (size_t i = 0; i < waits.size(); i++) if (waits[i].stamp == stamp) { uses[waits[i].use].waiting--; waits.erase(waits.begin() + (long)i); return; } }
void Composer::said(const int32_t *st, int n) { for (int i = 0; i < n; i++) { R *r = find(st[i]); if (r) r->js = st[0]; } }
// what a record waits for: a hit, the step's timers that write its hits; a resist, every waited timer of its step (a unit's
// resists are one line); any other, the waited timers of its own trait or skill
bool Composer::waits_on(const Use &u, const R *r)
{
    if (u.waiting <= 0) return false;
    bool n = is_num(r), all = !n && (r->resisted || r->k == K_RESREMOVE || r->k == K_RESADD || (r->k == K_WORD && r->name == "RESISTED")); const Str &cls = cause(r).cls;
    for (const Wait &w : waits) if (w.use == u.st && (n ? w.hit : (all || (!cls.empty() && w.cls == cls)))) return true;
    return false;
}
// a fallback end: the battle's end, the use's finish, a newer root's step begun
Str Composer::fallback(const Use &u) { return ending_ ? "the battle's end" : (u.k == K_SKILL && in_list(fin, u.st) ? "the use's finish" : (u.root != step_root ? "a newer root" : "")); }
void Composer::fb_count(Use &u, const R *r, const char *what) { if (!waits_on(u, r)) return; Str f = fallback(u); if (!f.empty() && u.fb != cur) { u.fb = cur; count(c_fb, Str(what) + " at " + f); } }
void Composer::run(bool drawn, bool strikes_on, bool ending, jt::Answer &out)
{
    out.clear(); O = &out; drawn_ = drawn; js_on = strikes_on; ending_ = ending;
    if (!ready) throw jr::Fault();
    for (R *r : blanks) silence(r, "a dummy unit"); blanks.clear();      // (the place holders' records: nothing the game shows)
    enum { J_USE, J_NUM, J_STATE }; struct Job { int32_t at; int kind; bool frame; int32_t key, use; Rs recs; }; std::vector<Job> jobs;
    auto job = [&](int kind, const Use &u, R *r) {
        bool fr = kind == J_STATE && !is_step(u); int32_t key = fr ? r->frame : u.st; Job *j = nullptr;
        if (kind == J_USE) { if (!jobs.empty() && jobs.back().kind == J_USE) j = &jobs.back(); }
        else for (Job &x : jobs) if (!j && x.kind == kind && x.frame == fr && x.key == key) j = &x;
        if (!j) { Job x = {r->stamp, kind, fr, key, u.st, Rs()}; jobs.push_back(x); j = &jobs.back(); }
        j->recs.push_back(r);
    };
    Rs keep; bool nstop = false, sstop = false;      // (each part when its records are complete: the numbers in their order, the states in theirs)
    Rs bw;      // (the blocks still waiting: the loss one of them made waits with it)
    for (R *r : pend) {
        Use &u = use(r); bool take = false;
        if (r->k == K_FXREMOVE && r->claim.empty()) { bool w = false; for (R *b : bw) if (r->at - b->at <= 60 && b->root == r->root && act_name(b) == r->name && uid(b) == uid(r)) w = true; if (w) { keep.push_back(r); continue; } }
        auto state_job = [&]() { if (!sstop && done(u, r)) { fb_count(u, r, "state"); job(J_STATE, u, r); take = true; } else sstop = true; };
        if (!r->claim.empty()) take = true;
        else if (is_life(r) || ((r->k == K_STADD || r->k == K_STREMOVE) && !is_side(r))) {      // (the life and pictures families' lines, taken at the hand-in)
            take = true; if (r->ty == 2 || r->ty == 3) { Fall f; f.id = uid(r); f.stamp = r->stamp; f.use = u.st; (r->ty == 3 ? dead : downs).push_back(f); }
        }
        else if (r->k == K_SKILL) { if (!nstop) { job(J_USE, u, r); take = true; } }
        else if (r->ty == 0) take = true;      // (with its skill record)
        else if (is_num(r)) { if (!nstop && ((js_on && r->js) || done(u, r))) { fb_count(u, r, "number"); job(J_NUM, u, r); take = true; } else nstop = true; }
        else if ((r->k == K_WORD || r->k == K_WORDFALL) && r->name != "RESISTED") {
            // a word drawn for a record the composer says is said with it, and waits for it; a turn's word is the state's; any
            // other is another part's
            R *an = anchor(r);
            if (!an || an->left) state_job();
            else if (!an->claim.empty()) { silence(r, "a word its record's line says"); take = true; }
        }
        else state_job();
        if (!take) { keep.push_back(r); if (is_block(r)) bw.push_back(r); }
    }
    pend.swap(keep);
    // a loss held for its gain (MOVES): said with the step's states, or by itself once its use is over
    { std::vector<HeldLoss> rest; for (const HeldLoss &h : hloss) {
          Job *j = nullptr; for (Job &x : jobs) if (!j && x.kind == J_STATE) for (R *y : x.recs) if (move_to(h.r, y)) j = &x;
          h.r->held = j != nullptr; if (j) j->recs.insert(j->recs.begin(), h.r); else if (!fallback(uses[h.use]).empty()) { Job x = {h.r->stamp, J_STATE, false, h.use, h.use, Rs(1, h.r)}; jobs.push_back(x); } else rest.push_back(h);
      } hloss.swap(rest); }
    std::stable_sort(jobs.begin(), jobs.end(), [](const Job &a, const Job &b) { return a.at < b.at; });
    { Rs bs; for (const Job &j : jobs) if (j.kind == J_NUM) for (R *r : j.recs) if (is_block(r)) bs.push_back(r); pair_blocks(bs); }
    for (const Job &j : jobs) {
        // a held use older than a line of another step is said before it
        std::vector<int32_t> rel; for (const Held &d : defer) { int32_t du = step(d.sr); if (du != j.use && d.sr->stamp < j.at && !in_list(rel, du) && !held_waits(d)) rel.push_back(du); }
        for (int32_t x : rel) held_uses(x);
        if (j.kind == J_USE || j.use != t_use) turn_say();
        if (j.kind != J_USE && !j.frame && uses[j.use].k == K_TURNEND) { t_use = j.use; t_unit = uid(find(uses[j.use].st)); }
        if (j.kind == J_USE) use_lines(j.recs); else if (j.kind == J_NUM) numbers(j.use, j.recs); else state(j.use, j.recs);
    }
    turn_say();
    // a held use whose result came and folded nothing, or none by a fallback end: its use line
    std::vector<int32_t> dl; for (const Held &d : defer) { const Use &du = use(d.sr); if ((!fallback(du).empty() && !held_waits(d)) || (du.out && du.waiting <= 0)) dl.push_back(du.st); }
    for (int32_t x : dl) held_uses(x);
    bond_flush();
    hp_say();
    { Strs v; v.swap(news_); for (const Str &x : v) say(dot(x), Rs(), "state", "line", Strs()); }
    // the words whose record was composed in this run: said with it
    keep.clear();
    for (R *w : pend) { R *an = (w->k == K_WORD || w->k == K_WORDFALL) && w->claim.empty() ? anchor(w) : nullptr; if (an && !an->claim.empty()) silence(w, "a word its record's line says"); else if (!an || !an->left) keep.push_back(w); }
    pend.swap(keep);
}

// ==== WHAT NO RECORD CARRIES (jstates.h), and the banner
void Composer::news(const Strs &awake, const std::vector<std::pair<Str, int>> &sleepy, const Strs &forms, int detail)
{
    if (detail >= 2 && !awake.empty()) news_.push_back(join(awake) + " no longer stunned");
    Str w; for (int n = 3; n > 0 && detail >= 2; n--) { Strs ids; for (const auto &x : sleepy) if (x.second == n) ids.push_back(x.first); if (!ids.empty()) w += (w.empty() ? join(ids) : "; " + who_w(ids)) + " sleep timer " + num(n) + " of 3"; }
    if (!w.empty()) news_.push_back(w);
    if (!forms.empty()) { Str f = join(forms); news_.push_back(f + (plural(forms, f) ? " change form" : " changes form")); }
}
Str Composer::order(const Str &id, int was, int now, bool stunned, int level) const
{
    if (id.empty()) return "Turn order changed";
    return name_of(id) + (stunned ? " stunned," : "") + (now > was ? " back " : " forward ") + (level == 2 ? num(now > was ? now - was : was - now) : "to " + num(now + 1));
}
// the text the game puts on the skill banner: a use's own is its line's; any other is a trait or an item showing its name,
// said with the unit that holds it: "Dominator: Soul Nexus, from Acolyte's death.", "Sin changes face: Envy."
Str Composer::banner(R *r)
{
    const Cause &c = cause(r); Str w = in(r, "tx"), id = in(r, "wu"); if (w.empty() || c.cls == "timegame.BattleAI") return "";
    for (int32_t i = r->at; i-- > 0 && recs[(size_t)i].frame + 240 >= r->frame;) { R *x = &recs[(size_t)i]; if (x->k == K_SKILL && (x->name == w || in(x, "sy") == w)) return ""; }
    if (begins(c.fn, "onTurn")) { R *t = find(use(r).st); if (t && !uid(t).empty()) id = uid(t); }
    if (named(id, w) || w == "Crawl" || ends(c.cls, ".Crawl")) return "";      // (Crawl: "Zombie B revives as Crawler." is the event, his ruling of 2026-12-10)
    if (id.empty()) return dot(w);
    if (c.fn == "changeFace") return dot(name_of(id) + " changes face: " + w);
    if (ends(c.cls, ".DroneBattery")) return dot(name_of(id) + ": power down");
    Str d; if (c.fn == "onAllyDeathPassive") for (int32_t i = r->at; i-- > 0 && d.empty() && recs[(size_t)i].frame + 300 >= r->frame;) { R *x = &recs[(size_t)i]; Str o = uid(x); if (x->ty == 3 && o != id && card(o, "side") == card(id, "side")) d = ", from " + name_of(o) + "'s death"; }
    return dot(name_of(id) + ": " + w + d);
}

// ==== THE PICTURES FAMILY'S SILENCES: a unit's picture decision that says nothing leaves its records to no line, so they are
// named as a silence, by its first reason other than the frame's result
void Composer::quiet(const std::vector<Pic> &ds, jt::Answer &out)
{
    out.clear(); O = &out; const Str RES = "said as the frame's result";
    std::vector<int32_t> said_; for (const Pic &d : ds) if (!d.unit || has(d.why, "")) said_.insert(said_.end(), d.recs.begin(), d.recs.end());
    for (const Pic &d : ds) if (d.unit && !has(d.why, "")) {
        Str w; for (const Str &x : d.why) if (w.empty() && x != RES) w = x; if (w.empty() && !d.why.empty()) w = d.why[0];
        const char *n = d.why.empty() ? "a picture unchanged at the frame's end" : w == "a dummy" ? "a dummy unit" : w == "also one of its unit's effect records" ? "a picture also one of its unit's effect records"
            : w == "hidden from its unit" ? "a picture hidden from its unit" : w == "before its unit's first turn is over" ? "a picture before its unit's first turn is over"
            : w == "switched off, tba_pkSayGone" || w == "switched off, tba_pkSayFlip" ? "a picture put on and gone in one frame" : w == "switched off, tba_pkSayClear" ? "a picture a clear took off"
            : w == RES ? "a picture's change within one frame, said as its result" : "a picture the family left unsaid";
        Rs rs; for (int32_t s : d.recs) if (!in_list(said_, s)) { R *r = find(s); if (r) rs.push_back(r); }
        silence(rs, n);
    }
}

// ==== THE HAND-IN: a life or picture line is taken as the composer's, its records claimed (rule "life" or "picture"); a line
// whose facts the composer said is left out; anything else is said as before and flagged
bool Composer::all_said(const Rs &rs) const
{
    int n = 0; for (R *r : rs) if (r->k != K_TIMER) { n++; if (r->claim.empty() || begins(r->claim, "silent:") || r->claim == "life" || r->claim == "picture") return false; }
    return n > 0;
}
// a family line's records as the composer takes them: no timer or other silent kind (a key the family gave); a death.call with
// its type 3 record
Composer::Rs Composer::adopted(const Rs &rs, const Str &fam)
{
    Rs o; for (R *r : rs) if (r->k != K_TIMER && !r->silent_kind) o.push_back(r);
    if (fam == "4") for (R *r : rs) if (r->ty == 3) { R *d = parent(r); if (d && d->k == K_DEATHCALL && d->claim.empty() && !in_list(o, d)) o.push_back(d); }
    return o;
}
// a family line about a side ("All enemies: Caltrops now 5"): the composer's own side rule
bool Composer::side_of(const Rs &rs) const { for (R *r : rs) if ((r->k == K_STADD || r->k == K_STREMOVE || r->k == K_FXADD || r->k == K_FXREMOVE) && is_side(r)) return true; return false; }
// two lines of one unit and outcome as one: "X loses A" and "X loses B" give "X loses A and B"; none when they differ
Str Composer::merge(const Str &a, const Str &b)
{
    for (const char *v : {" loses ", " gains ", " lose ", " gain "}) {
        size_t ia = a.find(v), ib = b.find(v), n = strlen(v); if (ia == Str::npos || ib == Str::npos || ia == 0 || a.substr(0, ia) != b.substr(0, ib)) continue;
        Strs its; for (const Str &p : split(a.substr(ia + n), " and ")) for (const Str &x : split(p, ", ")) its.push_back(x);
        for (const Str &p : split(b.substr(ib + n), " and ")) for (const Str &x : split(p, ", ")) if (!has(its, x)) its.push_back(x);
        return a.substr(0, ia) + v + W.and_join(its);
    }
    return "";
}
void Composer::hand(const std::vector<Line> &ls, bool drawn, bool strikes_on, bool dev, jt::Answer &out)
{
    out.clear(); O = &out; drawn_ = drawn; js_on = strikes_on;
    if (!ready) throw jr::Fault();
    struct Took { int32_t i; Str text; Rs recs; }; std::vector<Took> took;
    for (size_t i = 0; i < ls.size(); i++) {
        if (ls[i].fam == "c") { O->num(I_PASS); O->num((int32_t)i); continue; }
        const Line &l = ls[i]; Rs rs, own; bool fam = (l.fam == "4" || l.fam == "3b") && l.has_recs;
        if (fam) { for (int32_t s : l.recs) { R *r = find(s); if (r) rs.push_back(r); } own = adopted(rs, l.fam); }
        if (fam && all_said(rs)) { n_mute++; count(c_mute, l.fam + " " + l.kind); O->num(I_DROP); O->num((int32_t)i); continue; }
        // a downing its hit's line led with: its bleed-out count alone, "Dave: bleed out 3."; with none, nothing
        Str less; if (l.fam == "4" && l.kind == "downed") for (size_t k = 0; k < led.size() && less.empty(); k++) if (led[k].what == "downed" && led[k].until >= frame_now()) {
            Str nm = name_of(led[k].id), h = nm + " downed", tl = begins(l.text, h.c_str()) ? l.text.substr(h.size()) : Str("?"); if (!tl.empty() && tl.back() == '.') tl.pop_back();
            if (tl.empty()) less = "-"; else if (begins(tl, ", bleed out ") && tl.find(", ", 2) == Str::npos) less = nm + ": " + tl.substr(2); if (!less.empty()) led.erase(led.begin() + (long)k);
        }
        if (less == "-") { silence(own, "a downing its hit's line says"); n_mute++; count(c_mute, l.fam + " " + l.kind); O->num(I_DROP); O->num((int32_t)i); continue; }
        if (fam && !own.empty() && !(l.fam == "3b" && side_of(rs))) {
            const char *rule = l.fam == "4" ? "life" : "picture"; Took *t = nullptr; Str mt;
            for (Took &x : took) { bool in_ = true; for (R *r : own) if (!in_list(x.recs, r)) in_ = false; Str m = in_ ? merge(x.text, l.text) : ""; if (!m.empty()) { t = &x; mt = m; } }      // (one record behind two lines of the family, a clear's two losses: one line, ruling 4)
            if (t) { t->text = mt; n_mute++; count(c_mute, l.fam + " " + l.kind + " merged"); O->num(I_JOIN); O->num((int32_t)i); O->num(t->i); O->text() = mt; continue; }
            Rs fr; for (R *r : own) if (r->claim.empty()) fr.push_back(r);
            std::vector<int32_t> cl = claim(fr, rule); n_adopt++; Took x = {(int32_t)i, less.empty() ? l.text : less, own}; took.push_back(x);
            if (!less.empty()) { O->num(I_JOIN); O->num((int32_t)i); O->num((int32_t)i); O->text() = less; }      // (its own text given anew)
            O->num(I_KEEP); O->num((int32_t)i); O->num(1); O->text() = rule; O->num((int32_t)cl.size()); for (int32_t c : cl) O->num(c);
            continue;
        }
        Str fk = l.fam + " " + l.kind, tx = l.text; ji::clean(tx);
        if (l.fam == "today" && has(tx, ": refraction")) { n_mute++; count(c_mute, fk + " refraction"); O->num(I_DROP); O->num((int32_t)i); continue; }
        Str part_; if (mutes(l, part_) && part_.empty()) { n_mute++; count(c_mute, fk); if (dev) row("jc_mute", fk + " | " + tx + " | said by the composer from its records"); O->num(I_DROP); O->num((int32_t)i); continue; }
        n_old++; count(c_old, fk);
        if (l.kind == "dice") held_at(l.ma);
        // (a line said as before claims its records that no line, silence or earlier such line holds)
        std::vector<int32_t> cl; if (l.has_recs) for (int32_t s : l.recs) { R *r = find(s); if (!r) cl.push_back(s); else if (r->claim.empty() && !r->old_claim) { r->old_claim = true; cl.push_back(s); } }
        if (!part_.empty()) { O->num(I_JOIN); O->num((int32_t)i); O->num((int32_t)i); O->text() = part_; tx = part_; }      // (what its hit's line had not said of it)
        row("jc_old", fk + " | " + tx + " | no rule of the composer said it, taken as before");
        O->num(I_KEEP); O->num((int32_t)i); O->num(0); O->text() = "fallback:" + fk; O->num((int32_t)cl.size()); for (int32_t c : cl) O->num(c);
    }
}
bool Composer::mutes(const Line &l, Str &rest)
{
    const Str &tx = l.text;
    if (l.fam == "6") return js_on;
    if (l.fam == "today" && l.kind == "record" && l.meta) {
        R *r = find(l.mi), *p = r ? parent(r) : nullptr;
        size_t c = tx.find(": ");
        if (r && r->ty == 0 && c != Str::npos && c > 0 && !has(tx, "'s turn")) return true;
        if (r && r->ty == 5 && has(tx, " a free turn")) return true;
        return holds(tx);
    }
    if (l.fam == "today" && (l.kind == "stun" || l.kind == "line") && led_line(tx, l.kind.c_str(), rest)) return true;
    if (l.fam == "today" && l.kind == "stun") return false;
    if (l.fam == "today" && bond_says(tx)) return true;
    // (what the composer says from records in its own words: a channel, a move, a drawn word; an effect's arrows and flash, "Buff" and "Cleanse", whose records say what was given and taken)
    if (l.fam == "today" && l.kind == "line" && (has(tx, " channels ") || has(tx, "'s channel broken") || has(tx, " moves to ") || has(tx, " swap places") || ends(tx, ": Buff") || ends(tx, ": Cleanse"))) return true;
    if (l.fam == "today" && l.kind == "line") { size_t c = tx.find(": "); if (c != Str::npos) { Str w = lower(tx.substr(c + 2)); size_t x = w.rfind(" x"); int32_t n; if (x != Str::npos && whole(w.substr(x + 2), n)) w = w.substr(0, x); for (size_t i = recs.size(), k = 0; i-- > 0 && k < 600; k++) if ((recs[i].k == K_WORD || recs[i].k == K_WORDFALL) && lower(W.word_spoken(trim(recs[i].name))) == w) return true; } }
    return l.fam == "3b" || l.fam == "5" || l.fam == "3a" || l.fam == "today" ? (l.fam != "3b" || side_of([&] { Rs v; for (int32_t s : l.recs) { R *r = find(s); if (r) v.push_back(r); } return v; }())) && holds(tx) : false;
}
// a stat word line, the popups' ("Harry: Discipline up x2", "Maximus: Smith's Training now 2, Toughness up")
bool Composer::stat_line(const Str &tx) const
{
    Str s = ends(tx, ".") ? tx.substr(0, tx.size() - 1) : tx; Strs ws; ws.push_back(" up"); ws.push_back(" down"); const Strs &po = W.pop_own_table(); for (size_t i = 2; i < po.size(); i += 3) ws.push_back(" " + po[i]);
    for (const Str &w : ws) if (ends(s, w) || has(s, w + ",") || has(s, w + " x")) return true;
    return false;
}
// a record of a kind the composer says only when its inputs let it
bool Composer::says(const R *r, const Str &tx)
{
    bool now = has(tx, " now "); Str a, b;
    switch (r->k) {
    case K_NUM: return nq_direct(r);
    case K_BLEED: return in(r, "dn") == "1" && in(r, "can") == "1";
    case K_FXADD: { if (!now) return true; Str ck = in(r, "ck"); return ck == "s" || (ck.empty() && !in(r, "was").empty()); }
    case K_FXREMOVE: return !now || r->fx_left.v > 0;
    case K_BUFF: return in(r, "dr") != "1" && stat_of(r, a, b);
    default: return true;
    }
}
// whether the composer holds a line's facts: among the last 600 records, one of its kind on its unit (and with its effect, where
// it names one); a line naming a side, one for every unit standing there, more than one ("All allies: Max HP up.")
bool Composer::holds(const Str &tx)
{
    static const std::vector<Kind> PICS = {K_PIC, K_PICATLAS, K_PICSPRITE};
    static const std::vector<std::pair<const char *, std::vector<Kind>>> CATS = {
        {"resisted", {K_FXADD, K_RESREMOVE, K_RESADD}}, {"Resist", {K_RESREMOVE, K_RESADD}}, {"immune", {K_ACTION}}, {"absorbed", {K_ACTION}}, {"blocked", {K_ACTION}},
        {" MP", {K_NUM}}, {"turn progress", {K_BUFF}}, {": Interrupted", {K_INTERRUPT, K_PIC, K_PICATLAS, K_PICSPRITE}}, {": Poisoned", PICS}, {": Bleeding", PICS},
        {": Burning", PICS}, {": Free turn", PICS}, {": Stunned", PICS}, {" bleed out ", {K_BLEED}}, {": asleep", {K_SLEEP}}, {": awake", {K_WAKE}},
        {" gives ", {K_SKILL}}, {" free turn", {K_ACTION}}, {" gains ", {K_FXADD, K_STADD}}, {" gain ", {K_FXADD, K_STADD}}, {" loses ", {K_FXREMOVE, K_FXCLEAR, K_STREMOVE}}, {" lose ", {K_FXREMOVE, K_FXCLEAR, K_STREMOVE}},
        {" renewed", {K_FXADD}}, {" maxed", {K_FXADD, K_STADD}}, {" now ", {K_STADD, K_STREMOVE, K_FXADD, K_FXREMOVE}}};
    static const std::vector<Kind> STAT = {K_BUFF, K_PIC, K_PICATLAS, K_PICSPRITE};
    const std::vector<Kind> *ks = stat_line(tx) ? &STAT : nullptr; for (const auto &c : CATS) if (!ks && has(tx, c.first)) ks = &c.second;
    int sides = begins(tx, "All allies") ? 1 : (begins(tx, "All enemies") ? 2 : (begins(tx, "Everyone") ? 3 : 0)); Strs on;
    if (ks) for (size_t i = recs.size(), lo = recs.size() > 600 ? recs.size() - 600 : 0; i-- > lo;) {
        R *r = &recs[i]; bool st = r->k == K_STADD || r->k == K_STREMOVE;
        if (!in_list(*ks, r->k) || (r->k == K_ACTION && r->ty != 7 && r->ty != 5) || (st && !is_side(r)) || !says(r, tx) || bond_rec(r)) continue;
        Str w = who(r), nm = st ? stack_name(r) : r->name;
        if (in_list(PICS, r->k)) { Str p = in(r, "p"), root; nm.clear(); if (!p.empty()) pic_say(p, nm, root); }
        bool by_unit = r->k == K_ACTION || r->k == K_RESADD || r->k == K_RESREMOVE || r->resisted || nm.empty() || r->k == K_NUM || r->k == K_INTERRUPT || r->k == K_BLEED || r->k == K_SLEEP || r->k == K_WAKE || r->k == K_BUFF;
        if (!w.empty() && has(tx, w) && (by_unit || has(tx, nm))) return true;
        Str id = in(r, "u"); if (!sides || id.empty() || has(on, id)) continue;
        Str cs = card(id, "side"), sn, sd; if (!(cs == "1" && (sides & 1)) && !(cs == "2" && (sides & 2))) continue;
        if (r->k == K_BUFF ? stat_of(r, sn, sd) && (has(tx, W.pop_say(sn, sd)) || (has(tx, sn) && has(tx, " " + sd))) : !by_unit && has(tx, nm)) on.push_back(id);
    }
    if (sides && on.size() > 1) {
        bool all = true; for (int s = 1; s <= 2; s++) if (sides & s) { const Strs &st = standing(s); if (st.size() < 2) all = false; for (const Str &x : st) if (!has(on, x)) all = false; }
        if (all) return true;
    }
    size_t c = tx.find(": "); if (c == Str::npos || c == 0) return false;
    return (!ks && holds_pic(tx)) || holds_word(tx);
}
// a picture word the composer says, "Claire: Skill point": a picture record of that unit with that word
bool Composer::holds_pic(const Str &tx)
{
    size_t c = tx.find(": ");
    for (size_t i = recs.size(), lo = recs.size() > 600 ? recs.size() - 600 : 0; i-- > lo;) {
        R *r = &recs[i]; if (r->k != K_PIC && r->k != K_PICATLAS && r->k != K_PICSPRITE) continue;
        Str p = in(r, "p"), w = who(r), nm, root; if (p.empty() || w.empty()) continue;
        pic_say(p, nm, root); size_t a = tx.find(w); if (!nm.empty() && a != Str::npos && a < c && tx.find(nm, c + 1) != Str::npos) return true;
    }
    return false;
}
// a turn's word the composer says, "Thorg: pollen x3": a word record of that turn's unit with those words, its running count aside
bool Composer::holds_word(const Str &tx)
{
    Str s = ends(tx, ".") ? tx.substr(0, tx.size() - 1) : tx; size_t c = s.find(": "); if (c == Str::npos || c == 0 || wd.empty()) return false;
    Str w = s.substr(0, c), x = s.substr(c + 2); x = x.substr(0, x.find(", "));
    size_t m = x.rfind(" x"); if (m != Str::npos) { int32_t n; Str t = x.substr(m + 2); if (whole(t, n) && num(n) == t) x = x.substr(0, m); }
    for (size_t i = wd.size(); i-- > 0;) {
        R *r = wd[i]; if (r->at + 600 < (int32_t)recs.size()) break;
        if (!turn_word(r)) continue;
        Str id = turn_unit(r); if ((name_of(id) == w || card(id, "full") == w) && word_said(r) == x) return true;
    }
    return false;
}

// ==== THE COUNTS: the composer's part of jn_health
Str Composer::health(bool on) const
{
    auto pairs = [](const Counts &c) { Str t; for (const auto &x : c) { if (!t.empty()) t += ", "; t += x.first + " " + num(x.second); } return t.empty() ? Str("none") : t; };
    int32_t left = 0; for (R *r : pend) if (r->claim.empty()) left++;
    return Str("; the composer (") + (on ? "on" : "off") + "): " + num(n_out) + " lines composed from " + num(n_recs) + " records claimed (by rule: " + pairs(c_rule) + "); " + num(n_adopt)
        + " family lines taken as the composer's; " + num(n_mute) + " lines left out, said by the composer (" + pairs(c_mute) + "); " + num(n_old) + " taken as before (" + pairs(c_old) + "); claimed twice " + num(n_twice)
        + "; silent " + num(n_sil) + "; records not composed at the end " + num(left) + "; parts composed at a fallback end (" + pairs(c_fb) + ")";
}

}  // namespace jc

#ifdef JT_TEST
// ---- the test library's calls (dev\journal_test\jcomp.py)
#define JC_API extern "C" __declspec(dllexport)
namespace { struct JcHost { jc::Composer c; jt::Answer out; JcHost(jt::Store &s, ji::Inputs &i, jr::Reads &r, js::Strikes &k) : c(s, i, r, k) {} }; }
JC_API void *jc_new(void *store, void *in, void *reads, void *strikes) { return new JcHost(*(jt::Store *)store, *(ji::Inputs *)in, *(jr::Reads *)reads, *(js::Strikes *)strikes); }
JC_API void jc_free(void *h) { delete (JcHost *)h; }
JC_API int jc_tables(void *h, const int32_t *ids, const int32_t *lens, int n) { return ((JcHost *)h)->c.tables(ids, lens, n) ? 1 : 0; }
JC_API void *jc_answer(void *h) { return &((JcHost *)h)->out; }
JC_API void jc_battle(void *h, int bn) { ((JcHost *)h)->c.battle(bn); }
JC_API int jc_taken(void *h) { return ((JcHost *)h)->c.taken(); }
JC_API void jc_take(void *h, const char *who, const char *name, int landed, const char *pic, int anchor) { ((JcHost *)h)->c.take(who, name, landed != 0, pic, anchor); }
// what no record carries: sort 0 a unit no longer stunned, 1 to 3 a sleep timer's level, 4 another form (news); the turn order's report (told)
JC_API void jc_news(void *h, const char *id, int sort, int detail) { std::vector<std::string> a, f; std::vector<std::pair<std::string, int>> s; if (sort == 0) a.push_back(id); else if (sort == 4) f.push_back(id); else s.emplace_back(id, sort); ((JcHost *)h)->c.news(a, s, f, detail); }
JC_API void jc_order(void *h, const char *id, int was, int now, int stunned, int level) { ((JcHost *)h)->c.told(((JcHost *)h)->c.order(id, was, now, stunned != 0, level)); }
JC_API void jc_intake(void *h) { ((JcHost *)h)->c.intake(); }
JC_API void jc_said(void *h, const int32_t *st, int n) { ((JcHost *)h)->c.said(st, n); }
JC_API int jc_run(void *h, int drawn, int strikes, int ending) { JcHost *c = (JcHost *)h; try { c->c.run(drawn != 0, strikes != 0, ending != 0, c->out); } catch (...) { return -2; } return (int)c->out.size(); }
// the decisions flat: each its unit flag, its records' count and each, its reasons' count, the reasons in why in order
JC_API int jc_quiet(void *h, const int32_t *v, int n, const char *const *why)
{
    JcHost *c = (JcHost *)h; std::vector<jc::Composer::Pic> ds; int w = 0;
    for (int i = 0; i < n;) { jc::Composer::Pic p; p.unit = v[i++] != 0; for (int k = v[i++]; k > 0; k--) p.recs.push_back(v[i++]); for (int k = v[i++]; k > 0; k--) p.why.push_back(why[w++]); ds.push_back(p); }
    try { c->c.quiet(ds, c->out); } catch (...) { return -2; } return (int)c->out.size();
}
// the lines flat: each its key (ma, mi), whether it has a meta, its records' count (-1 none kept) and each; its family, kind and text in t
JC_API int jc_hand(void *h, const int32_t *v, int n, const char *const *t, int drawn, int strikes, int dev)
{
    JcHost *c = (JcHost *)h; std::vector<jc::Composer::Line> ls; int w = 0;
    for (int i = 0; i < n;) { jc::Composer::Line l; l.ma = v[i++]; l.mi = v[i++]; l.meta = v[i++] != 0; int k = v[i++]; l.has_recs = k >= 0; for (; k > 0; k--) l.recs.push_back(v[i++]); l.fam = t[w++]; l.kind = t[w++]; l.text = t[w++]; ls.push_back(l); }
    try { c->c.hand(ls, drawn != 0, strikes != 0, dev != 0, c->out); } catch (...) { return -2; } return (int)c->out.size();
}
JC_API int jc_health(void *h, char *buf, int n) { std::string s = ((JcHost *)h)->c.health(true); int m = (int)s.size(), c = m < n - 1 ? m : n - 1; memcpy(buf, s.data(), (size_t)c); buf[c] = 0; return m; }
#endif
