// jstates.cpp - the units' states and the turn order between looks (jstates.h)
#include "jstates.h"
#include <algorithm>
#include <stdlib.h>

namespace jz {

States::States(Host &h) : H(h)
{
    k_b = H.keep_new(); k_who = H.keep_new(); k_snap = H.keep_new(); k_mark = H.keep_new(); k_free = H.keep_new(); k_cause = H.keep_new(); k_join = H.keep_new(); k_word = H.keep_new();
}
void States::clear()
{
    units.clear(); for (int k : {k_b, k_who, k_snap, k_mark, k_free, k_cause, k_join}) H.keep_clear(k);
}
int States::index(int k, Obj v) const { for (int i = 0, n = H.keep_size(k); i < n; i++) if (H.same(H.keep_at(k, i), v)) return i; return -1; }
void States::drop(int k, int at)
{
    std::vector<Obj> l;      // (units, each held in k_who)
    for (int i = 0, n = H.keep_size(k); i < n; i++) if (i != at) l.push_back(H.keep_at(k, i));
    H.keep_clear(k); for (Obj o : l) H.keep_push(k, o);
}

// a stun runs while its counter is above 0: a Stun hit raises it, each round step lowers it (BattleState.handleTurnOrder)
bool States::stunned(Obj c) const
{
    double v = 0; return H.real_of(H.get(H.get(c, jr::F_BATTLEAI), jr::F_STUNCOUNTER), v) && v > 0;
}
// the sleep timer as drawn: the Z's lit over the unit, 0 hidden (CharacterActor.setupSleepSprite)
int States::sleep_level(Obj c) const
{
    Obj si = H.get(H.get(c, jr::F_ASPRITE), jr::F_SLEEPICON);
    if (!H.is_true(H.get(si, jr::F_EXISTS)) || !H.is_true(H.get(si, jr::F_VISIBLE))) return 0;
    int32_t f = 0; H.whole_of(H.get(H.get(si, jr::F_ANIMATION), jr::F_FRAMEINDEX), f);
    return f < 0 ? 1 : f > 2 ? 3 : f + 1;
}
// an enemy's form: its picture's sheet and its idle pose's first frame, "" what it does not have
std::string States::form(Obj c)
{
    Obj sp = H.get(c, jr::F_ASPRITE); if (H.kind(sp) != jr::V_OBJ) return "";
    std::string k; if (!H.text_of(H.get(H.get(sp, jr::F_GRAPHIC), jr::F_KEY), k)) return "";
    size_t s = k.rfind('/'); s = s == std::string::npos ? 0 : s + 1; size_t e = k.find(".png", s); if (e == std::string::npos) e = k.size();
    k = k.substr(s, e - s); for (char &x : k) if (x >= 'A' && x <= 'Z') x = (char)(x - 'A' + 'a');
    if (H.keep_size(k_word) == 0) H.keep_push(k_word, H.text("idle"));
    Obj an = H.get(sp, jr::F_ANIMATION), a = 0; int32_t f = 0;
    if (H.kind(an) != jr::V_OBJ || !H.call1(an, jr::M_GET_BY_NAME, H.keep_at(k_word, 0), a)) return "";
    Obj fr = H.get(a, jr::F_FRAMES); if (H.length(fr) < 1 || !H.whole_of(H.item(fr, 0), f)) return "";
    return k + "@" + std::to_string(f);
}
// the forms with a line of their own: an effect's gain or loss, a skill, a banner says them (the owner's ruling of
// 2026-12-08): the Magma Pup's, the Maggot's and the Living Snow's forms, Sin's faces, the Imp Bomber's bombs, the Sapper
// Drone's count, the shields of the Guardian, the Devastator and the Mech Mk II, the Magma Beast turning molten
bool States::form_quiet(const std::string &now)
{
    static const char *const q[] = {"magma_pup", "maggot", "snow_monster", "sin_boss", "imp_bomber", "sapper_drone", "guardian", "devastator", "mech_mk2"};
    std::string s = now.substr(0, now.find('@')); for (const char *x : q) if (s == x) return true;
    return now == "magma_beast@0";
}

void States::look(Obj b)
{
    awake.clear(); sleepy.clear(); forms.clear(); move = Move();
    if (H.kind(b) != jr::V_OBJ || H.is_true(H.get(b, jr::F_POSTBATTLE))) { if (H.keep_size(k_b)) clear(); return; }
    if (H.keep_size(k_b) == 0 || !H.same(H.keep_at(k_b, 0), b)) { clear(); H.keep_push(k_b, b); }
    int side = 0;
    for (Obj t : {H.get(b, jr::F_TEAM1), H.get(b, jr::F_TEAM2)}) {
        side++;
        for (int i = 0, n = H.length(t); i < n; i++) {
            Obj c = H.item(t, i); if (H.kind(c) != jr::V_OBJ || H.is_true(H.get(c, jr::F_ISDUMMY))) continue;
            bool dead = H.is_true(H.get(c, jr::F_DEAD)), first = false; int at = index(k_who, c);
            if (at < 0) { at = H.keep_size(k_who); H.keep_push(k_who, c); units.emplace_back(); first = true; }
            Unit &u = units[(size_t)at];
            bool st = !dead && stunned(c); int sl = dead ? 0 : sleep_level(c);
            if (!first && u.stunned && !st && !dead && !H.is_true(H.get(c, jr::F_DOWNED))) awake.push_back(c);
            if (!first && sl > u.sleep) sleepy.emplace_back(c, sl);
            u.stunned = st; u.sleep = sl;
            if (side == 2 && !dead) { std::string f = form(c); if (!f.empty() && u.has_form && f != u.form && !form_quiet(f)) forms.push_back(c); if (!f.empty()) { u.form = f; u.has_form = true; } }
        }
    }
    order(b);
}

// ---- THE TURN ORDER: the strip's units, top to bottom, as drawn (BattleState.turnOrderList: groups of TurnProgress entries,
// each with its unit and its y), read while a unit's turn is under way: the strip is settled then
void States::strip(Obj b, std::vector<Obj> &out)
{
    out.clear(); std::vector<std::pair<double, Obj>> es; std::string cn;
    Obj top = H.get(H.get(b, jr::F_TURNORDERLIST), jr::F_MEMBERS);
    for (int i = 0, n = H.length(top); i < n; i++) {
        Obj ms = H.get(H.item(top, i), jr::F_MEMBERS);
        for (int j = 0, m = H.length(ms); j < m; j++) {
            Obj e = H.item(ms, j), c = H.get(e, jr::F_CHARACTER); double y = 0;
            if (H.kind(c) != jr::V_OBJ || !shown(e) || !H.class_name(e, cn) || cn != "timegame.ui.TurnProgress" || !H.real_of(H.get(e, jr::F_Y), y)) continue;
            es.emplace_back(y, c);
        }
    }
    std::stable_sort(es.begin(), es.end(), [](const std::pair<double, Obj> &a, const std::pair<double, Obj> &z) { return a.first < z.first; });
    for (const auto &e : es) out.push_back(e.second);
}

// the strip is compared with the one last seen. What is compared is each unit's entries by which of its turns they are, never
// the bare places, so one turn on, a free turn put in at the head, a unit leaving and a new last entry are no moves
namespace {
struct Ent { int id, nth; bool operator==(const Ent &o) const { return id == o.id && nth == o.nth; } };
typedef std::vector<Ent> Ents;
int at(const Ents &l, const Ent &e) { for (size_t i = 0; i < l.size(); i++) if (l[i] == e) return (int)i; return -1; }
Ents both(const Ents &a, const Ents &b) { Ents r; for (const Ent &e : a) if (at(b, e) >= 0) r.push_back(e); return r; }
Ents without(const Ents &a, int id) { Ents r; for (const Ent &e : a) if (e.id != id) r.push_back(e); return r; }
int count(const Ents &a, int id) { int n = 0; for (const Ent &e : a) if (e.id == id) n++; return n; }
}
void States::order(Obj b)
{
    Obj sel = H.get(b, jr::F_SELECTED); if (H.kind(sel) != jr::V_OBJ) return;
    std::vector<Obj> cur; strip(b, cur);
    if (cur.size() < 2 || !H.same(cur[0], sel)) return;
    Obj bt = H.get(b, jr::F_BATTLETURNS); int nt = H.length(bt); Obj mark = nt > 0 ? H.item(bt, nt - 1) : 0;
    std::vector<Obj> was; for (int i = 0, n = H.keep_size(k_snap); i < n; i++) was.push_back(H.keep_at(k_snap, i));
    bool had = !was.empty(), same = was.size() == cur.size(); for (size_t i = 0; same && i < cur.size(); i++) same = H.same(cur[i], was[i]);
    bool nt_ = !had || !H.same(cur[0], was[0]) || (!same && mark && !H.same(mark, H.keep_at(k_mark, 0)) && H.same(H.get(mark, jr::F_CHARACTER), sel));
    if (same && !nt_) { if (!H.same(mark, H.keep_size(k_mark) ? H.keep_at(k_mark, 0) : 0)) { H.keep_clear(k_mark); if (mark) H.keep_push(k_mark, mark); } return; }
    move.new_turn = nt_;
    // a summon new to the strip has arrived: placed, not moved, until its first turn
    if (had) for (Obj c : cur) if (H.is_true(H.get(c, jr::F_ISSUMMONED)) && index(k_snap, c) < 0 && index(k_join, c) < 0) H.keep_push(k_join, c);
    if (had) {
        std::vector<Obj> ids; auto id = [&](Obj o) { for (size_t i = 0; i < ids.size(); i++) if (H.same(ids[i], o)) return (int)i; return -1; };
        auto ents = [&](const std::vector<Obj> &l) { Ents r; for (Obj o : l) { int i = id(o); if (i < 0) { i = (int)ids.size(); ids.push_back(o); } r.push_back({i, count(r, i)}); } return r; };
        std::vector<Obj> ex = was, c2 = cur; Obj prev = was[0]; int off = 0;
        if (nt_) ex.erase(ex.begin());
        int fi = index(k_free, c2[0]);
        if (!ex.empty() && !H.same(c2[0], ex[0]) && fi >= 0) { c2.erase(c2.begin()); off = 1; }
        if (fi >= 0 && nt_) drop(k_free, fi);
        Ents ek = ents(ex), ck = ents(c2), ec = both(ek, ck), cc = both(ck, ek);
        if (!(ec == cc)) {
            // WHO MOVED: a unit without whom both orders agree. A move of one place can be explained by either of the two
            // units: then, in this order, one whose turn progress a skill changed; one with more entries than before (made
            // faster); the one who just acted; one moving back that is stunned; one moving forward; the old order's first
            std::vector<int> ca, cand, valid; int who = -1, pv = id(prev);
            for (int i = 0, n = H.keep_size(k_cause); i < n; i++) { int x = id(H.keep_at(k_cause, i)); if (x >= 0) ca.push_back(x); }
            cand = ca; auto add = [&](int x) { if (x >= 0 && std::find(cand.begin(), cand.end(), x) == cand.end()) cand.push_back(x); };
            add(pv); for (int i = 0; i < (int)ids.size(); i++) add(i);
            for (int x : cand) if (without(ec, x) == without(cc, x)) valid.push_back(x);
            auto moved = [&](int x) -> const Ent * { for (size_t i = 0; i < cc.size(); i++) if (cc[i].id == x && at(ec, cc[i]) != (int)i) return &cc[i]; return nullptr; };
            auto dir = [&](int x) { const Ent *e = moved(x); return e ? at(ck, *e) - at(ek, *e) : 0; };
            for (int x : valid) if (who < 0 && std::find(ca.begin(), ca.end(), x) != ca.end()) who = x;
            if (valid.size() > 1) {
                for (int x : valid) if (who < 0 && count(ck, x) > count(ek, x)) who = x;
                if (who < 0 && std::find(valid.begin(), valid.end(), pv) != valid.end()) who = pv;
                for (int x : valid) if (who < 0 && dir(x) > 0 && stunned(ids[(size_t)x])) who = x;
                for (int x : valid) if (who < 0 && dir(x) < 0) who = x;
            }
            if (who < 0 && !valid.empty()) who = valid[0];
            const Ent *e = who < 0 ? nullptr : moved(who);
            if (who < 0) move.any = true;
            else if (e) {
                // the last place changes as the strip's window slides, and a unit that has just arrived is placed: neither is a move
                int w = at(ek, *e), n = at(ck, *e); Obj c = ids[(size_t)who];
                if (n != w && n + off < (int)cur.size() - 1 && w < (int)ex.size() - 1 && index(k_join, c) < 0) { move.any = true; move.who = c; move.was = w + off; move.now = n + off; move.stunned = n > w && stunned(c); }
            }
        }
    }
    if (nt_ || move.any) H.keep_clear(k_cause);
    if (nt_) { int j = index(k_join, cur[0]); if (j >= 0) drop(k_join, j); }
    H.keep_clear(k_snap); for (Obj c : cur) H.keep_push(k_snap, c);
    H.keep_clear(k_mark); if (mark) H.keep_push(k_mark, mark);
}

}  // namespace jz

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\states_test.py), objects as the host's handles
#define JZ_API extern "C" __declspec(dllexport)
JZ_API void *jz_new(void *host) { return new jz::States(*(jr::Host *)host); }
JZ_API void jz_free(void *s) { delete (jz::States *)s; }
JZ_API void jz_note(void *s, int cause, intptr_t c) { if (cause) ((jz::States *)s)->progress((jr::Obj)c); else ((jz::States *)s)->free_turn((jr::Obj)c); }
// a look: sort by sort, each its count then its units (a sleep timer's with its level); the move's any, who, was, now, stunned, new turn
JZ_API int jz_look(void *s, intptr_t b, intptr_t *o, int cap)
{
    jz::States &z = *(jz::States *)s; std::vector<intptr_t> r;
    try { z.look((jr::Obj)b); } catch (...) { return -1; }
    r.push_back((intptr_t)z.awake.size()); for (jr::Obj c : z.awake) r.push_back((intptr_t)c);
    r.push_back((intptr_t)z.sleepy.size()); for (auto &p : z.sleepy) { r.push_back((intptr_t)p.first); r.push_back(p.second); }
    r.push_back((intptr_t)z.forms.size()); for (jr::Obj c : z.forms) r.push_back((intptr_t)c);
    for (intptr_t v : {(intptr_t)z.move.any, (intptr_t)z.move.who, (intptr_t)z.move.was, (intptr_t)z.move.now, (intptr_t)z.move.stunned, (intptr_t)z.move.new_turn}) r.push_back(v);
    if ((int)r.size() > cap) return -1; for (size_t i = 0; i < r.size(); i++) o[i] = r[i]; return (int)r.size();
}
#endif
