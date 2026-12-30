// jwords.cpp - the capture in the dll (jwords.h)
#include "jwords.h"
#include <algorithm>
#include <math.h>
#include <stdlib.h>

namespace jw {

namespace {
struct Call { jr::Reads &R; Call(jr::Reads &r) : R(r) { R.open("compose"); } ~Call() { R.close(); } };
bool begins(const std::string &s, const char *p) { return s.compare(0, strlen(p), p) == 0; }
std::string last_part(const std::string &c) { size_t d = c.rfind('.'); return d == std::string::npos ? c : c.substr(d + 1); }
}

Words::Words(jt::Store &s, ji::Inputs &i, jr::Reads &r, js::Strikes &k, Host &h) : S(s), I(i), R(r), J(k), H(h) { k_acts = H.keep_new(); k_prev = H.keep_new(); k_sw = H.keep_new(); k_word = H.keep_new(); }
void Words::table(const std::vector<Str> &t) { T.clear(); for (size_t i = 0; i + 2 < t.size(); i += 3) T[t[i]][t[i + 1]] = t[i + 2]; }

// ---- the game's objects
Words::Str Words::cls(Obj o) { Str c; if (H.kind(o) == jr::V_OBJ) H.class_name(o, c); return c; }
Words::Str Words::skill_name(Obj sk)
{
    Obj v = 0; Str n; if (H.kind(sk) != jr::V_OBJ || !H.call0(sk, jr::M_GET_NAME, v) || H.kind(v) == jr::V_NULL) return n;
    H.string_of(v, n); return n == "null" ? Str() : n;
}
// a skill's entry: by its class, else its name; from its level on, where the entry says one
const Words::Entry *Words::of_skill(Obj sk)
{
    if (H.kind(sk) != jr::V_OBJ) return nullptr;
    const Entry *e = mech("class:" + last_part(cls(sk))); if (!e) e = mech(skill_name(sk));
    Str m = fld(e, "minLevel"); return !m.empty() && num(sk, jr::F_LEVEL) < atof(m.c_str()) ? nullptr : e;
}
template <class F> void Words::effects(Obj c, bool pics, F f)
{
    Obj fx = H.get(c, jr::F_BATTLEFX);
    for (int l : {jr::F_EFFECTS, jr::F_ICONEFFECTS}) {
        if (l == jr::F_ICONEFFECTS && !pics) break;
        Obj es = H.get(fx, l);
        for (int i = 0, n = H.length(es); i < n; i++) { Obj e = H.item(es, i), sk = H.get(e, jr::F_SKILL); if (H.kind(sk) != jr::V_OBJ || (!pics && H.is_true(H.get(e, jr::F_ICONONLY)))) continue; f(e, sk, skill_name(sk)); }
    }
}
Obj Words::holder(const Str &c) { Obj r = 0; units([&](Obj u) { if (!r) skills(u, [&](Obj s) { if (!r && cls(s) == c) r = u; }); }); return r; }
Words::Str Words::held(Obj c, const char *field, bool traits)
{
    Str r; effects(c, false, [&](Obj, Obj, const Str &n) { const Entry *e = mech(n); if (r.empty() && on(e, field)) r = cause(e, n); });
    if (r.empty() && traits) skills(c, [&](Obj s) { if (!r.empty()) return; const Entry *e = of_skill(s); if (on(e, field)) r = cause(e, skill_name(s)); });
    return r;
}
Obj Words::partner(Obj c, const Str &name)
{
    Obj r = 0;
    effects(c, true, [&](Obj e, Obj sk, const Str &n) {
        if (r || n != name) return; Obj t = H.get(e, jr::F_TARGETCHAR), s = H.get(sk, jr::F_CHARACTER);
        if (really(t) && !H.same(t, c)) r = t; else if (really(s) && !H.same(s, c)) r = s;
    });
    return r;
}
bool Words::reflects(Obj c)
{
    if (!held(c, "reflects", false).empty()) return true;
    Obj l = H.get(H.get(H.get(c, jr::F_BATTLEFX), jr::F_ICONS), jr::F_ICONSPRITES);
    for (int i = 0, n = H.length(l); i < n; i++) if (text(H.item(l, i), jr::F_FRAMENAME) == "ei_reflect.png") return true;
    return false;
}
Obj Words::redirector(Obj c) { Obj r = 0; skills(c, [&](Obj s) { if (!r && on(of_skill(s), "redirects")) r = s; }); return r; }
// the unit is held inside another: the words of the effect that does it
Words::Str Words::swallowed(Obj t)
{
    Str r; effects(t, true, [&](Obj, Obj sk, const Str &n) { const Entry *e = mech(n); Obj u = H.get(sk, jr::F_CHARACTER); if (r.empty() && on(e, "swallows") && really(u) && !H.same(u, t)) r = cause(e, n); });
    return r;
}

// ---- a use: its skill's action, kept by its record while the battle goes on
Words::UseOf Words::use_of(int32_t at)
{
    UseOf u; int32_t st = 0; if (!J.use(0, at, st) || st <= 0) return u;
    for (size_t i = acts.size(); i-- > 0;) if (acts[i] == st) { u.act = H.keep_at(k_acts, (int)i); break; }
    if (!u.act) return u;
    u.sk = H.get(u.act, jr::F_SKILL); u.who = H.get(u.act, jr::F_CHARACTER); u.target = H.get(u.act, jr::F_TARGET); u.name = skill_name(u.sk); return u;
}
Words::Str Words::cause_class(const Str &f) { Str p = f.substr(0, f.find(':')); size_t d = p.rfind('.'); return d == Str::npos ? Str() : p.substr(0, d); }

// ---- A HIT'S WORDS: sn, the skill that made it; tl, what else a line says after its number; tk, a tick's cause
Words::Str Words::shield(int32_t at, Obj d, Obj t)
{
    // the rest of a hit a shield took part of: its record stands under the shield's own (Damage.block)
    const jt::Rec &x = S.rec(at); const std::vector<int32_t> &f = S.frames(x.stack);
    if (f.size() > 1 && S.text(S.fn_of(f[1])) == "timegame.Damage.block")
        for (int32_t p = at - 1; p >= 0 && p > at - 64 && S.rec(p).frame == x.frame; p--) if (S.rec(p).dmg == jt::D_BLOCK) {
            const Str *k = I.get(S.rec(p).stamp, "k"), *w = k ? I.card_of(*k, "says") : nullptr; if (!w && k) w = I.card_of(*k, "name"); if (w) return *w; break;
        }
    return num(d, jr::F_REDUCTION) > 0 ? held(t, "shields", false) : Str();
}
// a share moved onto t from the unit an effect ties to it: "Protect for Harry". The effect the hit names first, then any
// that moves damage
Words::Str Words::share(Obj d, Obj t, const Str &cz)
{
    if (!H.is_true(H.get(d, jr::F_REDIRECT))) return Str();
    Str r; bool own = !cz.empty() && !fld(mech(cz), "link").empty();
    for (int pass = own ? 0 : 1; pass < (own ? 1 : 2) && r.empty(); pass++) units([&](Obj x) {
        if (!r.empty() || H.same(x, t)) return;
        effects(x, false, [&](Obj, Obj, const Str &n) {
            const Entry *e = mech(n); if (!r.empty() || fld(e, "link").empty() || (pass == 1 && !on(e, "moves"))) return;
            Str w = cause(e, n); if (pass == 0 && w != cz) return;
            if (H.same(partner(x, n), t)) r = (w == cz ? Str(" for ") : ", " + w + " for ") + name(x);
        });
    });
    return r;
}
void Words::hit(int32_t at, int32_t st, Obj d)
{
    Obj t = H.get(d, jr::F_TARGET), sk = H.get(d, jr::F_SKILL); Str ty = text(d, jr::F_TYPE), nm = skill_name(sk), src = nm.empty() ? Str() : cause_of(sk);
    bool miss = H.is_true(H.get(d, jr::F_DIDMISS)) || ty == "Miss", heal = ty == "Healing" || ty == "MPHealing", real = unit(t);
    if (!src.empty()) put(st, "sn", src);
    if (real && !miss) {      // the unit as the hit is recorded, before it lands: its HP and max HP, its stun meter; whether its figure kneels when critical, whether it bleeds out at nothing
        Obj m = 0; if (H.call0(t, jr::M_MAX_HP, m)) { Str v; H.string_of(m, v); put(st, "mx", v); } Str hp = text(t, jr::F_HP); if (!hp.empty()) put(st, "hp", hp);
        if (ty == "Stun") { Str s = text(H.get(t, jr::F_BATTLEAI), jr::F_STUNCOUNTER); if (!s.empty()) put(st, "sc", s); }
        else { if (kneels(t)) put(st, "kn", "1"); if (H.is_true(H.get(t, jr::F_BLEEDSOUT)) && !H.is_true(H.get(t, jr::F_ISSUMMONED))) put(st, "gd", "1"); }
    }
    if (miss) { Obj s = H.get(d, jr::F_SOURCE); put(st, "mk", unit(s) && !H.same(s, t) ? id(s) : Str("-")); return; }
    if (ty == "Blocked" || H.is_true(H.get(d, jr::F_WASBLOCKED))) return;
    Str flag = text(d, jr::F_FLAG); if (flag == "Added") flag.clear();      // (Added: a skill's own added part, or an effect's on being hit; no tick)
    UseOf u = use_of(at); const Entry *me = of_skill(sk); bool tick = flag == "TurnEnd", moved = H.is_true(H.get(d, jr::F_REDIRECT));
    bool own = !nm.empty() && nm == u.name;      // (the use's own skill: its line has said it)
    Str cz = nm.empty() || (own && !tick && !on(me, "alwaysCause")) ? Str() : src, tl;
    if (heal) {      // (a heal cut down names what cut it: "Echinos heals 46, Healthy Aura, Cerean DNA.")
        Obj by = H.get(sk, jr::F_CHARACTER); double mul = num(d, jr::F_MULTIPLIER); bool cut = floor(num(d, jr::F_VALUE) + 0.5) == 0 || num(d, jr::F_REDUCTION) > 0 || (mul > 0 && mul < 0.999), his = false;
        Str c = ty == "Healing" && real ? held(t, "cutsHealing", cut) : Str();
        if (c.empty() && ty == "Healing" && really(by) && !H.same(by, t)) {
            skills(t, [&](Obj s) { if (skill_name(s) == nm) his = true; }); if (!his) c = held(t, "cutsHealing", true);
        }
        if (cz.empty() && ty == "MPHealing" && real && moved) units([&](Obj f) { if (cz.empty() && !H.same(f, t) && side(f) == side(t)) skills(f, [&](Obj s) { if (cz.empty() && skill_name(s) == "Spirit Nexus") cz = cause_of(s); }); });      // (MP past its holder's maximum, given to its allies: the number names no skill)
        if (!cz.empty()) tl += ", " + cz; if (!c.empty()) tl += ", " + c; if (!tl.empty()) put(st, "tl", tl); return;
    }
    if (ty == "MP") {      // (HP loss turned into MP loss by the unit's own trait)
        Obj by = H.get(sk, jr::F_CHARACTER); if (real && (!flag.empty() || num(t, jr::F_HP) <= 1) && (!really(by) || side(by) != side(t))) skills(t, [&](Obj s) { if (tl.empty() && skill_name(s) == "Undying Soul") tl = ", " + cause(mech("Undying Soul"), "Undying Soul"); });
        if (!tl.empty()) put(st, "tl", tl); return;
    }
    // turned back by the unit it was aimed at: it lands on its user's side
    if (own && !H.same(t, u.target) && really(u.target) && u.who) {
        int ts = H.is_true(H.get(t, jr::F_ISDUMMY)) ? 0 : side(t); if (ts != 0 && ts == side(u.who) && side(u.target) != ts && reflects(u.target)) { tl += ", reflected"; Str w = held(u.target, "reflects", false); if (!w.empty()) tl += ", " + w; }
    }
    bool back = !tl.empty();
    if (!cz.empty()) tl += ", " + cz;
    if (own && cz.empty() && !back && flag.empty() && !moved && real) { Obj by = H.get(sk, jr::F_CHARACTER); if (really(by) && side(by) != 0 && side(by) == side(t)) tl += ", " + src + (H.same(by, t) ? Str() : " by " + name(by)); }      // (a cost its own side pays)
    Str ot = text(d, jr::F_ORIGTYPE); if (real && !ot.empty() && ot != ty) { tl += ", from " + ot; Str w = held(t, "converts", true); if (!w.empty()) tl += ", " + w; }
    if (real) {
        tl += share(d, t, cz);
        Str s = shield(at, d, t); if (!s.empty() && s != cz && tl.find(s) == Str::npos) tl += ", " + s;
        if (nm.empty()) {      // (a tick inside another unit: its words, the last known once it is out)
            Str w = swallowed(t); int k = -1; for (int i = 0, n = H.keep_size(k_sw); i < n; i++) if (H.same(H.keep_at(k_sw, i), t)) k = i;
            if (!w.empty()) { if (k < 0) { H.keep_push(k_sw, t); sw_words.push_back(w); } else sw_words[(size_t)k] = w; } else if (tick && k >= 0) w = sw_words[(size_t)k];
            if (!w.empty() && tl.find(", " + w) == Str::npos) { tl += ", " + w; if (tick) cz = w; }
        }
        // a hit a unit's own passive moved here: onto its summon, or onto the unit under its effect
        Obj sm = H.get(t, jr::F_SUMMONER), from = 0, by = 0;
        if (unit(sm) && !H.same(sm, t) && (moved || (own && H.same(u.target, sm)))) { by = redirector(sm); if (by && fld(of_skill(by), "redirectHolds").empty()) from = sm; else by = 0; }
        Obj pt = H.get(H.get(d, jr::F_PARENT), jr::F_TARGET);
        if (!from && moved && unit(pt) && !H.same(pt, t)) { by = redirector(pt); Str need = fld(of_skill(by), "redirectHolds"); bool h = false; if (!need.empty()) effects(t, false, [&](Obj, Obj, const Str &n) { if (n == need) h = true; }); if (h) from = pt; }
        if (from) { tl = ", " + cause_of(by) + " for " + name(from); }
        if (tick && !cz.empty() && !from && begins(tl, (", " + cz).c_str()) && (tl.size() == cz.size() + 2 || tl[cz.size() + 2] == ',')) { put(st, "tk", cz); tl = tl.substr(cz.size() + 2); }
    }
    if (!tl.empty()) put(st, "tl", tl);
}
bool Words::kneels(Obj c)
{
    if (H.keep_size(k_word) == 0) H.keep_push(k_word, H.text("kneel"));
    Obj an = H.get(H.get(c, jr::F_ASPRITE), jr::F_ANIMATION), k = 0; return H.kind(an) == jr::V_OBJ && H.call1(an, jr::M_GET_BY_NAME, H.keep_at(k_word, 0), k) && H.kind(k) != jr::V_NULL;
}

// ---- A USE'S WORDS: tg, its target; sx, the words after its unit when they are more than its skill and target; sy, on its
// skill record, the skill as the mechanics table says it
void Words::use(int32_t at, int32_t st, Obj a)
{
    Obj c = H.get(a, jr::F_CHARACTER), t = H.get(a, jr::F_TARGET), sk = H.get(a, jr::F_SKILL); bool on_t = unit(t) && !H.same(t, c);
    int32_t us = 0; if (J.use(0, at, us) && us > 0) { acts.push_back(us); H.keep_push(k_acts, a); }
    Obj pa = H.keep_size(k_prev) ? H.keep_at(k_prev, 0) : 0; int turns = H.length(H.get(B, jr::F_BATTLETURNS)); bool same_turn = pa && prev_turns == turns && H.same(H.get(pa, jr::F_CHARACTER), c); Obj ps = H.get(pa, jr::F_SKILL);
    if (on_t) put(st, "tg", id(t));
    if (H.kind(sk) == jr::V_OBJ) {
        Str nm = skill_name(sk), w; const Entry *e = of_skill(sk), *pe = same_turn ? of_skill(ps) : nullptr; w = say(e, nm); Str aim = on_t ? " on " + name(t) : Str(), base = w + aim, add;
        auto more = [&](const Str &x) { if (!x.empty() && (add + ",").find(", " + x + ",") == Str::npos) add += ", " + x; };
        more(fld(e, "add"));
        if (on(pe, "causesNext") && skill_name(ps) != nm) more(cause(pe, skill_name(ps)));
        effects(c, true, [&](Obj, Obj, const Str &n) { const Entry *f = mech(n); Str x = fld(f, "recordAdd"), fr = fld(f, "recordFor"); if (!x.empty() && (fr.empty() || lists(fr, nm))) more(x); });
        if (unit(c) && side(c) == 1) {      // (confused: said on what it does to its own side, or on a turn with no menu, whose line would say it)
            Str cw; effects(c, true, [&](Obj f, Obj, const Str &n) { if (cw.empty() && text(f, jr::F_FLAG) == "confused") cw = cause(mech(n), n); });
            if (!cw.empty()) { bool turn = H.same(H.get(B, jr::F_SELECTED), c), ally = on_t && side(t) == 1, menu = false; Obj v = 0; if (turn && !H.is_true(H.get(c, jr::F_ISSUMMONED)) && H.call0(H.get(c, jr::F_BATTLEAI), jr::M_CAN_CONTROL, v)) menu = H.is_true(v); if ((turn || ally) && !menu) { more(fld(mech("confused"), "say").empty() ? Str("confused") : fld(mech("confused"), "say")); more(cw); } }
        }
        Str sc = last_part(cls(sk));
        if (sc == "AwakenTwin") { double h = num(sk, jr::F_HEADID); if (h == 1) more("second head wakes"); else if (h == 2) more("third head wakes"); }
        // set off by its unit going down: with what it reaches, in place of the one unit the record names
        const jt::Rec &x = S.rec(at); const Str *dn = x.parent ? I.get(x.parent, "dn") : nullptr; const Entry *de = mech("down:" + sc);
        if (de && dn && *dn == "1") {
            Str by = fld(de, "cause"), rc = fld(de, "reach"); bool h = by.empty(); if (!h) skills(c, [&](Obj s) { if (skill_name(s) == by) h = true; });
            if (h) {
                bool en = side(c) == 2; Str to = rc == "opposing" ? (en ? "all allies" : "all enemies") : rc == "own" ? (en ? "all enemies" : "all allies") : rc == "three" ? (en ? "three allies" : "three enemies") : ""; if (!to.empty()) aim = " on " + to;
                more(by); more("when downed");
            }
        }
        if (w + aim + add != base) put(st, "sx", w + aim + add);
        if (w != nm && x.parent) { int32_t p = S.find(x.parent); if (p >= 0 && S.text(S.rec(p).kind) == "skill") put(x.parent, "sy", w); }
    }
    H.keep_clear(k_prev); H.keep_push(k_prev, a); prev_turns = turns;
}

// ---- AN EFFECT'S WORDS, by its entry's `after` and `swallows` (mechanics.hx): fw, on its gain or loss, what the line says
// after the effect's name; fq, 1 when a watcher's own line says the gain and the loss
void Words::effect(int32_t st, Obj r, bool add)
{
    Str nm = text(r, jr::F_NAME), w; const Entry *e = mech(nm); if (!e) return;
    Obj u = H.get(r, jr::F_UNIT), x = H.get(r, jr::F_B); if (!unit(u)) return;
    const Str a = fld(e, "after"); int32_t n = 0;
    if (a == "watched") { put(st, "fq", "1"); return; }
    if (a == "countdown" && add && H.whole_of(H.get(x, jr::F_DATA), n)) w = n == 1 ? Str("downed after next turn") : "downed after " + std::to_string(n) + " turns";
    else if (a == "block" && add) {      // (the type its picture draws, "block_physical_up", in the pictures' own list)
        Obj l = H.get(H.get(u, jr::F_BATTLEFX), jr::F_ICONEFFECTS);
        for (int i = 0, c = H.length(l); i < c && w.empty(); i++) {
            Obj p = H.item(l, i); if (skill_name(H.get(p, jr::F_SKILL)) != nm) continue; Obj ic = H.get(p, jr::F_ICONS); Str s; if (H.length(ic) > 0) H.string_of(H.item(ic, 0), s);
            if (s.size() > 9 && begins(s, "block_") && s.compare(s.size() - 3, 3, "_up") == 0) { w = s.substr(6, s.size() - 9) + " block up"; if (w[0] >= 'a' && w[0] <= 'z') w[0] = (char)(w[0] - 32); }
        }
    } else if (a == "hp" && !add) { Obj m = 0; Str t; if (H.call0(u, jr::M_MAX_HP, m)) { H.string_of(m, t); char v[48]; _snprintf(v, sizeof v, "HP %d/%d", (int)floor(num(u, jr::F_HP) + 0.5), (int)floor(atof(t.c_str()) + 0.5)); v[47] = 0; w = v; } }
    else if (on(e, "swallows")) {
        if (add) { Obj by = H.get(H.get(x, jr::F_SKILL), jr::F_CHARACTER); if (really(by) && !H.same(by, u)) w = say(mech("swallowed by"), "swallowed by") + " " + name(by); }
        else if (side(u) == 1 && !H.is_true(H.get(u, jr::F_DEAD)) && !H.is_true(H.get(u, jr::F_DOWNED))) w = say(mech("released"), "released");
    }
    if (!w.empty()) put(st, "fw", w);
}

void Words::take(Obj kept, Obj b, Obj pairs)
{
    B = b; P = pairs; if (H.kind(b) != jr::V_OBJ) return;
    if (I.battle_no() != bn) { bn = I.battle_no(); acts.clear(); sw_words.clear(); prev_turns = -1; for (int k : {k_acts, k_prev, k_sw}) H.keep_clear(k); }
    Call call(R); Str kd, tx;
    for (int i = 0, n = H.length(kept); i < n; i++) {
        Obj r = H.item(kept, i); int32_t st = 0; if (!H.whole_of(H.get(r, jr::F_STAMP), st) || !H.text_of(H.get(r, jr::F_KIND), kd)) continue;
        int32_t at = S.find(st); if (at < 0) continue;
        if (kd == "action") {
            Obj a = H.get(r, jr::F_B), d = H.get(r, jr::F_DM); int32_t ty = -1; if (H.kind(a) != jr::V_OBJ || !H.whole_of(H.get(a, jr::F_TYPE), ty)) continue;
            if ((ty == 1 || ty == 7) && H.kind(d) == jr::V_OBJ && !has(st, "v")) { char v[24]; _snprintf(v, sizeof v, "%d", (int)(num(d, jr::F_VALUE) + 0.5)); v[23] = 0; put(st, "v", v); if (H.is_true(H.get(d, jr::F_DIDCRIT)) && !has(st, "cr")) put(st, "cr", "1"); }
            if (ty == 1 && H.kind(d) == jr::V_OBJ) hit(at, st, d); else if (ty == 0) use(at, st, a);
        } else if (kd == "skill") {      // what set a use off: the trait or skill whose call made it, one its unit (or its summoner) holds
            Str c = cause_class(S.text(S.rec(at).cause)); Obj u = H.get(r, jr::F_UNIT); if (H.kind(u) != jr::V_OBJ || !of_game(c)) continue;
            Str w; for (Obj h : {u, H.get(u, jr::F_SUMMONER)}) if (w.empty()) skills(h, [&](Obj s) { if (w.empty() && cls(s) == c) w = skill_name(s); }); if (!w.empty()) put(st, "rs", w);
        } else if (kd == "fx.add") {      // the unit an effect is tied to besides its holder
            Obj e = H.get(r, jr::F_B), t = H.get(e, jr::F_TARGETCHAR); if (really(t) && !H.same(t, H.get(r, jr::F_UNIT))) put(st, "pt", id(t));
            effect(st, r, true);
        } else if (kd == "fx.remove") { effect(st, r, false);
        } else if (kd == "hp.adjust") {      // HP changed: what its unit's health is of, and whether its figure kneels
            Obj u = H.get(r, jr::F_A), m = 0; if (unit(u) && H.call0(u, jr::M_MAX_HP, m)) { H.string_of(m, tx); put(st, "mx", tx); if (kneels(u)) put(st, "kn", "1"); }
        } else if (kd == "word" || kd == "word.fall") {      // a word drawn by a trait for no unit the record names: the trait's holder
            Str c = cause_class(S.text(S.rec(at).cause)); if (!has(st, "u") && of_game(c)) { Obj h = holder(c); if (h) put(st, "wu", id(h)); }
        } else if (kd == "banner") {      // the text on the skill banner, and the unit whose trait or skill put it up
            Obj l = H.get(B, jr::F_SKILLTEXT); Str w = text(l, jr::F_TWTEXT); if (H.kind(H.get(l, jr::F_TWLEN)) == jr::V_NULL || w.empty()) { Obj ft = H.get(l, jr::F_TEXT); w = H.kind(ft) == jr::V_OBJ ? text(ft, jr::F_TEXT) : text(l, jr::F_TEXT); }
            Str c = cause_class(S.text(S.rec(at).cause)); if (!w.empty()) put(st, "tx", w); if (of_game(c)) { Obj h = holder(c); if (h) put(st, "wu", id(h)); }
        } else if (kd == "pic.attack" || kd == "pic.gadget") put(st, "p", kd == "pic.attack" ? "attack_plus" : "gadget_plus");
    }
    B = P = 0;
}

}  // namespace jw

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\words_test.py), objects as the host's handles
#define JW_API extern "C" __declspec(dllexport)
JW_API void *jw_new(void *store, void *in, void *reads, void *strikes, void *host) { return new jw::Words(*(jt::Store *)store, *(ji::Inputs *)in, *(jr::Reads *)reads, *(js::Strikes *)strikes, *(jr::Host *)host); }
JW_API void jw_table(void *w, const char *const *t, int n) { ((jw::Words *)w)->table(std::vector<std::string>(t, t + n)); }
JW_API int jw_take(void *w, intptr_t kept, intptr_t b, intptr_t pairs) { try { ((jw::Words *)w)->take((jr::Obj)kept, (jr::Obj)b, (jr::Obj)pairs); } catch (...) { return -1; } return 0; }
#endif
