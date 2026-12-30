// jwords.h - THE CAPTURE IN THE DLL (2026-12-24, "old path off"): what the composer's lines read that no journal record
// carries, read from the game's objects as the records are handed over and written as the records' inputs (dev\
// REPLAY_INPUTS.md, "The composer's keys"). It took the place of journal_compose.hx tba_jcCapture, which made the old
// path's line for each hit and cut the words out of it (battle.hx tba_hitParts and what it called), and noted its own
// answers in the old path's variables. Here each fact is read where the game keeps it, and what set a hit off is the
// record's use (jstrikes.h), not the last skill read.
#pragma once
#include "jreads.h"
#include "jstrikes.h"
#include <string.h>
#include <string>
#include <unordered_map>
#include <vector>

namespace jw {

using jr::Obj;
using jr::Host;

class Words {
public:
    Words(jt::Store &s, ji::Inputs &i, jr::Reads &r, js::Strikes &k, Host &h);
    // the mechanics table's fields the capture reads (journal_compose.hx tba_jcMech): key, field, value, over and over
    void table(const std::vector<std::string> &t);
    // a hand-off's records, as the readers' objects; b the battle, pairs the full names' list (jreads.h uid_n)
    void take(Obj kept, Obj b, Obj pairs);

private:
    typedef std::string Str;
    jt::Store &S; ji::Inputs &I; jr::Reads &R; js::Strikes &J; Host &H;
    typedef std::unordered_map<Str, Str> Entry;
    std::unordered_map<Str, Entry> T;
    Obj B = 0, P = 0;                          // the call's battle and full names' list
    int k_acts, k_prev, k_sw, k_word; std::vector<Str> sw_words;      // kept lists: the uses' actions by their records' stamps; the last use's action; units last seen swallowed, with the words
    std::vector<int32_t> acts; int32_t prev_turns = -1, bn = INT32_MIN;

    const Entry *mech(const Str &key) const { auto f = T.find(key); return f == T.end() ? nullptr : &f->second; }
    static Str fld(const Entry *e, const char *k) { if (!e) return Str(); auto f = e->find(k); return f == e->end() ? Str() : f->second; }
    static bool on(const Entry *e, const char *k) { return fld(e, k) == "1"; }
    static bool lists(const Str &l, const Str &v) { return ("\n" + l + "\n").find("\n" + v + "\n") != Str::npos; }
    const Entry *of_skill(Obj sk);
    static Str say(const Entry *e, const Str &n) { Str s = fld(e, "say"); return s.empty() ? n : s; }
    static Str cause(const Entry *e, const Str &n) { Str s = fld(e, "cause"); return s.empty() ? say(e, n) : s; }
    Str cause_of(Obj sk) { return cause(of_skill(sk), skill_name(sk)); }
    Str skill_name(Obj sk);                    // "" none
    Str cls(Obj o);
    Str name(Obj c) { Str n; R.unit_name(c, n); return n; }
    Str id(Obj c) { return R.uid_n(c, P); }
    int side(Obj c) { return R.unit_side(B, c); }
    bool unit(Obj c) const { return H.kind(c) == jr::V_OBJ && !H.is_true(H.get(c, jr::F_ISDUMMY)); }
    bool really(Obj c) { return unit(c) && H.kind(H.get(c, jr::F_BATTLEFX)) == jr::V_OBJ; }
    double num(Obj o, int f) { double v = 0; H.real_of(H.get(o, f), v); return v; }
    Str text(Obj o, int f) { Obj v = H.get(o, f); Str t; if (H.kind(v) != jr::V_NULL) H.string_of(v, t); return t == "null" ? Str() : t; }
    void put(int32_t st, const char *k, const Str &v) { Str t = v; ji::clean(t); I.in(st, k, t); }
    bool has(int32_t st, const char *k) const { return I.get(st, k) != nullptr; }
    template <class F> void units(F f) { for (int s : {jr::F_TEAM1, jr::F_TEAM2}) { Obj t = H.get(B, s); for (int i = 0, n = H.length(t); i < n; i++) { Obj c = H.item(t, i); if (unit(c)) f(c); } } }
    template <class F> void effects(Obj c, bool pics, F f);      // each effect with a skill (pics: the picture-only ones and the pictures' own list too): (effect, its skill, its name)
    template <class F> void skills(Obj c, F f) { Obj l = 0; if (H.kind(c) != jr::V_OBJ || !H.call0(c, jr::M_ALL_SKILLS, l)) return; for (int i = 0, n = H.length(l); i < n; i++) { Obj s = H.item(l, i); if (H.kind(s) == jr::V_OBJ) f(s); } }
    Obj holder(const Str &c);                  // the unit that holds a skill or trait of class c
    Str held(Obj c, const char *field, bool traits);      // the words of what c holds with this field: its effects', then (traits) its skills'
    Obj partner(Obj c, const Str &n);          // the unit c's effect n ties it to
    bool reflects(Obj c);
    Str shield(int32_t at, Obj d, Obj t);      // the shield that took part of a hit
    Str swallowed(Obj t);
    Obj redirector(Obj c);                     // c's skill that moves its hits onto another
    Str share(Obj d, Obj t, const Str &cz);
    bool kneels(Obj c);
    static Str cause_class(const Str &frame);
    static bool of_game(const Str &c) { for (const char *p : {"timegame.traits.", "timegame.skills.", "timegame.distortions."}) if (c.compare(0, strlen(p), p) == 0) return true; return false; }

    struct UseOf { Obj act = 0, sk = 0, who = 0, target = 0; Str name; };
    UseOf use_of(int32_t at);
    void hit(int32_t at, int32_t st, Obj d);
    void use(int32_t at, int32_t st, Obj a);
    void effect(int32_t st, Obj r, bool add);
};

}  // namespace jw
