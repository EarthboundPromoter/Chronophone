// jsync.cpp - the readers' walks that ask names (jsync.h), in the dll. Each is the scripted copy its comment names, read for
// read, a member read with the dot running its getter. Answers are built in the host's kept lists, so a name the game made a
// moment ago is held for the collector until the readers hold the list.
#include "jsync.h"
#include <string.h>
#include <algorithm>

namespace sy {

using jr::V_NULL; using jr::V_INT; using jr::V_NUM; using jr::V_BOOL; using jr::V_TEXT; using jr::V_LIST; using jr::V_OBJ;

Look::Look(Host &h) : H(h)
{
    k_sk = H.keep_new(); k_nm = H.keep_new(); k_a = H.keep_new(); k_b = H.keep_new(); k_in = H.keep_new(); k_ru = H.keep_new();
}
// (the review of step (b), note 7: the lists are empty at every begin, the constructor's or the last end's, so only an end
// clears them, and only when a name was kept: a look that asked none makes no new list)
void Look::begin() { look_ = true; }
void Look::end() { look_ = false; if (H.keep_size(k_sk) > 0) { H.keep_clear(k_sk); H.keep_clear(k_nm); } }

// skill.get_name(), as the interpreter calls it: the method read by name, then called. In a look, each skill's answer is
// asked of the game once and kept by the skill (compared against the kept list's current entries, so a collector that moved
// the skill keeps it found)
bool Look::name_of(Obj skill, Obj &out)
{
    names++;
    if (look_) {
        for (int i = 0, n = H.keep_size(k_sk); i < n; i++) if (H.keep_at(k_sk, i) == skill) { out = H.keep_at(k_nm, i); kept++; return true; }
    }
    if (!H.call0(skill, jr::M_GET_NAME, out)) return false;
    if (look_) { H.keep_push(k_sk, skill); H.keep_push(k_nm, out); }
    return true;
}
// Std.string(v) as a value: a text is itself; anything else as the game's Std.string makes it
Obj Look::as_text(Obj v)
{
    if (H.kind(v) == V_TEXT) return v;
    H.string_of(v, t1_);
    return H.text(t1_);
}
// Std.string(v) as its text (the host's string_of: "null" for null, as Std.string)
void Look::str_of(Obj v, std::string &out)
{
    if (!H.text_of(v, out)) H.string_of(v, out);
}
// l.indexOf(t) >= 0, for the readers' list of names l (texts), t the text whose own value is v
bool Look::has_text(Obj l, Obj v, const std::string &t)
{
    for (int i = 0, n = H.length(l); i < n; i++) {
        Obj x = H.item(l, i);
        if (v && x == v) return true;
        if (H.kind(x) == V_TEXT && H.text_of(x, t2_) && t2_ == t) return true;
    }
    return false;
}

// battle.hx tba_fighters0:
//   var r = []; for (c in b.team1) if (c != null && !c.isDummy) r.push(c); for (c in b.team2) if (...) r.push(c); r;
bool Look::teams(Obj b, Obj &t1, Obj &t2)
{
    if (H.kind(b) != V_OBJ) return false;      // (b.team1 on null throws; a number or a text has no team)
    t1 = H.get(b, jr::F_TEAM1);
    if (H.kind(t1) != V_LIST) return false;
    t2 = H.get(b, jr::F_TEAM2);
    if (H.kind(t2) != V_LIST) return false;
    return true;
}
bool Look::fighter(Obj c) { return H.kind(c) != V_NULL && !H.is_true(H.get(c, jr::F_ISDUMMY)); }
bool Look::fighters(Obj b, Obj &out)
{
    Obj t1, t2;
    if (!teams(b, t1, t2)) return false;
    H.keep_clear(k_a);
    for (Obj t : {t1, t2})
        for (int i = 0, n = H.length(t); i < n; i++) {
            Obj c = H.item(t, i);
            if (fighter(c)) H.keep_push(k_a, c);
        }
    out = H.keep_list(k_a);
    return true;
}

// the roster against the last one kept: a side's slot is its place in the walk, so a unit changing sides or slots is a change
bool Look::same(Obj b, Obj &out)
{
    Obj t1, t2;
    if (!teams(b, t1, t2)) return false;
    bool eq = true; int at = 0;
    for (int pass = 0; pass < 2; pass++) {
        at = 0;
        if (pass == 1) { if (eq) break; H.keep_clear(k_ru); ru_.clear(); }
        for (Obj t : {t1, t2}) {
            for (int i = 0, n = H.length(t); i < n && (pass == 1 || eq); i++, at++) {
                Obj c = H.item(t, i);
                std::pair<int32_t, std::string> e(-1, "");
                if (H.kind(c) == V_OBJ) { if (!H.whole_of(H.get(c, jr::F_PARTYPOS), e.first)) e.first = -2; if (!H.is_true(H.get(c, jr::F_ISDUMMY))) str_of(H.get(c, jr::F_NAME), e.second); }
                if (pass == 1) { H.keep_push(k_ru, c); ru_.push_back(e); }
                else eq = at < (int)ru_.size() && H.keep_at(k_ru, at) == c && ru_[at] == e;
            }
            if (pass == 1) { H.keep_push(k_ru, t); ru_.push_back({-3, ""}); }      // (a side's end)
            else if (eq) eq = at < (int)ru_.size() && ru_[at].first == -3 && H.keep_at(k_ru, at) == t;
            at++;
        }
    }
    out = H.truth(eq);
    return out != 0;
}

// battle.hx tba_fxList0:
//   var r = []; if (fx != null && fx.effects != null) for (e in fx.effects) if (e != null && e.skill != null && e.iconOnly != true)
//   r.push(Std.string(e.skill.get_name())); r;
// built into kept list k (made afresh here; k < 0: none), and each name as its text into vs (when given)
bool Look::fx_list_in(Obj fx, int k, std::vector<std::string> *vs)
{
    int kf = H.kind(fx);
    Obj ef = 0;
    if (kf == V_OBJ) {
        ef = H.get(fx, jr::F_EFFECTS);
        int ke = H.kind(ef);
        if (ke != V_NULL && ke != V_LIST) return false;
    } else if (kf != V_NULL) return false;
    if (k >= 0) H.keep_clear(k);
    if (vs) vs->clear();
    if (ef && H.kind(ef) == V_LIST)
        for (int i = 0, n = H.length(ef); i < n; i++) {
            Obj e = H.item(ef, i);
            if (H.kind(e) == V_NULL) continue;
            Obj sk = H.get(e, jr::F_SKILL);
            int ks = H.kind(sk);
            if (ks == V_NULL || H.is_true(H.get(e, jr::F_ICONONLY))) continue;
            if (ks != V_OBJ) return false;      // (a skill held as a text: its get_name throws in the scripted copy)
            Obj nm; if (!name_of(sk, nm)) return false;
            if (k >= 0) H.keep_push(k, as_text(nm));
            if (vs) { vs->emplace_back(); str_of(nm, vs->back()); }
        }
    return true;
}
bool Look::fx_list(Obj fx, Obj &out)
{
    if (!fx_list_in(fx, k_a)) return false;
    out = H.keep_list(k_a);
    return true;
}

// floating.hx tba_icNamesOf0:
//   var r = []; var ie = fx == null ? null : Reflect.field(fx, "iconEffects");
//   if (ie != null) for (e in ie) if (e != null && e.skill != null) {
//     var sn = e.skill.get_name(); sn = sn == null ? "" : Std.string(sn);
//     if (sn != "" && sn != "null" && recs.indexOf(sn) < 0 && r.indexOf(sn) < 0) { var hc = Reflect.field(e, "hiddenCharacters");
//       if (hc == null || hc.indexOf(c) < 0) r.push(sn); }
//   }
//   r;
bool Look::ic_names_of(Obj c, Obj fx, Obj recs, Obj &out)
{
    if (!ic_walk(c, fx, recs, nullptr, k_b, v_ic)) return false;
    out = H.keep_list(k_b);
    return true;
}
bool Look::ic_walk(Obj c, Obj fx, Obj recs, const std::vector<std::string> *recv, int k, std::vector<std::string> &r)
{
    int kf = H.kind(fx);
    Obj ie = 0;
    if (kf == V_OBJ) ie = H.get(fx, jr::F_ICONEFFECTS);
    else if (kf != V_NULL) return false;
    int ki = H.kind(ie);
    if (ki != V_NULL && ki != V_LIST) return false;
    if (!recv && ki == V_LIST && H.length(ie) > 0 && H.kind(recs) != V_LIST) return false;      // (recs.indexOf on anything else: the scripted copy's own answer)
    if (k >= 0) H.keep_clear(k);
    r.clear();
    if (ki == V_LIST)
        for (int i = 0, n = H.length(ie); i < n; i++) {
            Obj e = H.item(ie, i);
            if (H.kind(e) == V_NULL) continue;
            Obj sk = H.get(e, jr::F_SKILL);
            int ks = H.kind(sk);
            if (ks == V_NULL) continue;
            if (ks != V_OBJ) return false;
            Obj v; if (!name_of(sk, v)) return false;
            std::string sn; Obj sv = 0;
            int kv = H.kind(v);
            if (kv == V_TEXT) { H.text_of(v, sn); sv = v; }
            else if (kv != V_NULL) H.string_of(v, sn);
            if (sn.empty() || sn == "null" || (recv ? std::find(recv->begin(), recv->end(), sn) != recv->end() : has_text(recs, sv, sn)) || std::find(r.begin(), r.end(), sn) != r.end()) continue;
            Obj hc = H.get(e, jr::F_HIDDEN);
            int kh = H.kind(hc);
            if (kh != V_NULL && kh != V_LIST) return false;
            bool hidden = false;
            if (kh == V_LIST) for (int j = 0, m = H.length(hc); j < m && !hidden; j++) if (H.item(hc, j) == c) hidden = true;      // (a list of units: the same object)
            if (hidden) continue;
            r.push_back(sn);
            if (k >= 0) H.keep_push(k, sv ? sv : H.text(sn));
        }
    return true;
}

// floating.hx tba_icNames0: var fx = c.battleEffects; tba_icNamesOf(c, fx, tba_fxList(fx));
bool Look::ic_names(Obj c, Obj &out)
{
    if (H.kind(c) != V_OBJ) return false;
    Obj fx; if (!H.call0(c, jr::M_GET_BATTLEFX, fx)) return false;      // (the dot read: the getter, which makes the list when there is none)
    if (!fx_list_in(fx, k_a)) return false;
    return ic_names_of(c, fx, H.keep_list(k_a), out);
}

}  // namespace sy
