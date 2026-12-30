// jreads.cpp - the shared game reads in the dll (jreads.h; perf stage 6, dev\PLAN_stage6.md section 14, parts A1 and A2). Built
// into lime.dll for the journal's builds (dev, ride) and into the test library (build.cmd test) beside the record store.
#include "jreads.h"
#include "jreads_pins.h"
#include <stdio.h>
#include <string.h>
#include <algorithm>

namespace jr {

// ---- the fields' and methods' names, in jreads.h's order (Field, Method)
const char *field_name(int f)
{
    static const char *const n[F_N] = {"who", "stamp", "isDead", "isDowned",
                                       "team1", "team2", "isDummy", "effects", "iconEffects", "skill", "iconOnly", "durationTurns", "hiddenCharacters",
                                       "name", "isSummoned", "summoner", "character", "level", "animation", "_sprite", "frame", "graphic", "key",
                                       "kind", "a", "b", "i0", "i1", "unit", "icon", "landed", "dm", "pic", "count", "inList", "target", "party", "type", "damage", "text",
                                       "battleEffects", "icons", "exists", "visible", "selectedCharacter", "postBattle", "mapTeam", "battleAI",
                                       "skipGrouping", "wasBlocked", "uses", "bleedCounter", "sleepIcon", "frameIndex", "partyPosition",
                                       "instabilityCounter", "valueLabel", "_typeWriterLength", "typewriterText",
                                       "stunStars", "star1", "star2", "star3", "frames", "turnOrderList", "members", "y", "battleTurns", "stunCounter",
                                       "targetCharacter", "flag", "isRedirect", "originalType", "reduction", "source", "didMiss", "didCrit", "value", "parent", "hp", "canBleedOut", "_headID", "skillNameText", "multiplier", "iconSprites", "frameName", "data"};
    return f >= 0 && f < F_N ? n[f] : "";
}
// (part C) the statics' names, in jreads.h's order (Static), each Reg's
const char *static_name(int s)
{
    static const char *const n[S_N] = {"party"};
    return s >= 0 && s < S_N ? n[s] : "";
}
const char *method_name(int m)
{
    static const char *const n[M_N] = {"get_name", "get_battleEffects", "isChanneling", "allSkills", "isCritical", "getByName", "maxHP", "canControl"};
    return m >= 0 && m < M_N ? n[m] : "";
}

// ---- (perf stage 6, step 5a) a unit's standing, as life polls it (jreads.h standing)
char standing(Host &h, Obj u)
{
    if (!u || h.kind(u) != V_OBJ) return 0;
    return h.is_true(h.get(u, F_DEAD)) ? 'x' : h.is_true(h.get(u, F_DOWNED)) ? 'd' : 'u';      // (the one Bool read: jreads.h Host::is_true)
}

// ---- THE PINS (jreads_pins.h; section 14.3): a function's text as the pins take it, and its hash
bool fn_text(const char *src, size_t n, const char *name, std::string &out)
{
    std::string head = std::string(name) + " = function(";
    // the lines, "\r" dropped: each line's start and end in a copy of the text without them
    std::string t; t.reserve(n);
    for (size_t i = 0; i < n; i++) if (src[i] != '\r') t.push_back(src[i]);
    size_t at = std::string::npos;
    for (size_t p = 0; p <= t.size(); ) {
        size_t e = t.find('\n', p); if (e == std::string::npos) e = t.size();
        if (e - p >= head.size() && t.compare(p, head.size(), head) == 0) at = p;      // (the last such line: the definition live after the file runs)
        p = e + 1;
    }
    if (at == std::string::npos) return false;
    size_t e = t.find('\n', at); if (e == std::string::npos) e = t.size();
    size_t r = e; while (r > at && (t[r - 1] == ' ' || t[r - 1] == '\t')) r--;
    if (r - at >= 2 && t.compare(r - 2, 2, "};") == 0) { out.assign(t, at, e - at); return true; }
    for (size_t p = e + 1; p < t.size(); ) {
        size_t q = t.find('\n', p); if (q == std::string::npos) q = t.size();
        if (q - p == 2 && t.compare(p, 2, "};") == 0) { out.assign(t, at, q - at); return true; }
        p = q + 1;
    }
    return false;
}
uint64_t fnv1a64(const std::string &s)
{
    uint64_t h = 0xcbf29ce484222325ULL;
    for (unsigned char c : s) { h ^= c; h *= 0x100000001b3ULL; }
    return h;
}
// the pinned functions as one reader file loaded: each one it defines has its hash kept by its name (the last file run that
// defines a name is the definition live, so another file's redefinition is what the guard compares, as the interpreter would
// run it), and a pin its own file no longer defines is dropped
void pin_scan(const std::string &file, const char *text, size_t n, std::unordered_map<std::string, uint64_t> &got)
{
    std::string fx;
    for (const Pin &p : pins) {
        std::string head = std::string(p.name) + " = function(";
        bool in = std::search(text, text + n, head.begin(), head.end()) != text + n;
        if (in && fn_text(text, n, p.name, fx)) got[p.name] = fnv1a64(fx);
        else if (file == p.file) got.erase(p.name);
    }
}
// a reader file whose run failed: each pin it owns or defines (its "<name> = function(" in the text) marked failed, since
// the run may have defined it before it stopped, with a text no hash was taken of; the next run of a file defining it
// that succeeds takes its hash again (pin_scan)
void pin_fail(const std::string &file, const char *text, size_t n, std::unordered_map<std::string, uint64_t> &got)
{
    for (const Pin &p : pins) {
        std::string head = std::string(p.name) + " = function(";
        if (file == p.file || std::search(text, text + n, head.begin(), head.end()) != text + n) got[p.name] = PIN_FAILED;
    }
}
// every pin's function loaded with its pinned text: false, why says which is not ("off: journal.hx's tba_jrFidAns0 ...")
bool pins_ok(const std::unordered_map<std::string, uint64_t> &got, std::string &why)
{
    for (const Pin &p : pins) {
        auto f = got.find(p.name);
        if (f == got.end()) { why = std::string("off: ") + p.file + "'s " + p.name + " is not loaded; the script copies answer"; return false; }
        if (f->second == PIN_FAILED) { why = std::string("off: ") + p.file + "'s " + p.name + " is from a reader load that failed; the script copies answer"; return false; }
        if (f->second != p.hash) { why = std::string("off: ") + p.file + "'s " + p.name + " is not the dll's copy; the script copies answer"; return false; }
    }
    return true;
}

// ---- THE READS FAMILY
Reads::Reads(jt::Store &s, ji::Inputs &i, Host &h) : S(s), in(i), H(h)
{
    fnv = H.keep_new(); ks = H.keep_new(); scd = H.keep_new(); dw.init(H, 256); ep = in.epoch();
    uo = H.keep_new(); ui = H.keep_new(); fpk = H.keep_new(); sw.init(H, 128); scu = H.keep_new(); scs = H.keep_new();
    for (int &k : kg) k = H.keep_new();
    lkk = H.keep_new();      // (part C: the look's game values)
}
// a whole number's text as the readers' tables give it (Std.string of an Int: an optional "-" and digits, in Int range)
static bool whole_text(const std::string &t, int32_t &out)
{
    size_t i = t.size() > 1 && t[0] == '-' ? 1 : 0;
    if (i >= t.size() || t.size() - i > 10) return false;
    int64_t v = 0;
    for (size_t j = i; j < t.size(); j++) { if (t[j] < '0' || t[j] > '9') return false; v = v * 10 + (t[j] - '0'); }
    if (i) v = -v;
    if (v < INT32_MIN || v > INT32_MAX) return false;
    out = (int32_t)v; return true;
}
bool Reads::tables(const int32_t *ids, const int32_t *lens, int ntab)
{
    ready_ = false;
    if (ntab != T_N) return false;
    const int32_t *t[T_N]; int c[T_N];
    for (int i = 0, at = 0; i < T_N; i++) { c[i] = lens[i] < 0 ? 0 : lens[i]; t[i] = ids + at; at += c[i]; }
    if (c[T_LETTERS] != 4 || c[T_KEYS] != 10 || c[T_CLASS] != 1 || c[T_SETK] != 1 || c[T_LOOKK] != LK_N) return false;
    // (part C) the look's kinds, each once, in LK's order
    std::unordered_map<std::string, int> lkm;
    for (int i = 0; i < LK_N; i++) if (!lkm.emplace(S.text(t[T_LOOKK][i]), i).second) return false;
    for (int x : {T_MSAY, T_MCAUSE, T_MMIN, T_MLEFT, T_ATTR}) if (c[x] % 2) return false;
    if (c[T_POPOWN] % 3) return false;
    // (part A2) the mechanics table: every key, then each field's (key, text) pairs; a pair whose key is not among the keys,
    // or a minLevel that is not a whole number, refuses the tables (the family off at this lookup, its line naming why)
    std::unordered_map<std::string, Mech> m;
    for (int i = 0; i < c[T_MKEYS]; i++) m[S.text(t[T_MKEYS][i])];
    for (int x : {T_MSAY, T_MCAUSE, T_MMIN, T_MLEFT})
        for (int i = 0; i < c[x]; i += 2) {
            auto e = m.find(S.text(t[x][i])); if (e == m.end()) return false;
            const std::string &v = S.text(t[x][i + 1]); Mech &me = e->second;
            if (x == T_MSAY) { me.has_say = true; me.say = v; }
            else if (x == T_MCAUSE) { me.has_cause = true; me.cause = v; }
            else if (x == T_MMIN) { if (!whole_text(v, me.min)) return false; me.has_min = true; }
            else { me.has_left = true; me.left = v; }
        }
    const int32_t *l = t[T_LETTERS], *k = t[T_KEYS];
    L_d = S.text(l[0]); L_n = S.text(l[1]); L_u = S.text(l[2]); L_k = S.text(l[3]);
    K_fn = S.text(k[0]); K_name = S.text(k[1]); K_full = S.text(k[2]); K_side = S.text(k[3]); K_dummy = S.text(k[4]);
    K_cls = S.text(k[5]); K_lv = S.text(k[6]); K_of = S.text(k[7]); K_says = S.text(k[8]); K_lk = S.text(k[9]);
    P_class = S.text(t[T_CLASS][0]);
    mech.swap(m);
    // (part B) the eleven's data: tba_attr by its stems (a stem given twice: the later, as the map's set keeps it), tba_popOwn's
    // triples and tba_pluralNames in their order, grouped_names' key
    attr.clear(); for (int i = 0; i < c[T_ATTR]; i += 2) attr[S.text(t[T_ATTR][i])] = S.text(t[T_ATTR][i + 1]);
    pop_own.clear(); for (int i = 0; i < c[T_POPOWN]; i++) pop_own.push_back(S.text(t[T_POPOWN][i]));
    plural.clear(); for (int i = 0; i < c[T_PLURAL]; i++) plural.push_back(S.text(t[T_PLURAL][i]));
    K_grouped = S.text(t[T_SETK][0]);
    lk_kinds.swap(lkm);
    ready_ = true;
    return true;
}
// the tables begin afresh with the inputs' cards (a new battle, or journal.hx loaded again: Inputs::battle answered true)
void Reads::sync() { if (in.epoch() != ep) { fresh(); ep = in.epoch(); } }
void Reads::fresh() { fn.clear(); fn_ix.clear(); H.keep_clear(fnv); dw.clear(); H.keep_clear(uo); H.keep_clear(ui); un = 0; sw.clear(); }

// THE ONE APPLIER (section 14.2): an answer's card writes, in order, through the inputs' card body
void Reads::apply(const Ask &a) { for (const Write &w : a.w) H.card(w.idv ? w.idv : H.text(w.id), w.id, w.k, w.v); }
// the answer as the readers' way back makes it: the id (null for none; for fids the joined ids, "" for no name), then each
// card write as id, key, value. It is built in a kept list, each value pushed as it is made, so nothing made here is held
// only in the dll's own memory, where the game's collector does not look, while the next is made (pump.cpp GameHost)
Obj Reads::as_list(const Ask &a, bool joined)
{
    H.keep_clear(ks);
    H.keep_push(ks, a.id ? a.id : (a.idt.empty() && !joined ? (Obj)0 : H.text(a.idt)));
    for (const Write &w : a.w) { H.keep_push(ks, w.idv ? w.idv : H.text(w.id)); H.keep_push(ks, H.text(w.k)); H.keep_push(ks, H.text(w.v)); }
    return H.keep_list(ks);
}

// a frame's function: its text up to the first ":" (journal.hx tba_jnFn, its tba_pfOn-true path)
static void fn_name(const std::string &f, std::string &nm) { size_t c = f.find(':'); nm.assign(f, 0, c == std::string::npos ? f.size() : c); }
// journal.hx tba_jrFidAns0: a function name's id, the letter n and its place in the battle's list from 1; a name not in the
// list is added, and its card (id, fn, name) written. A look adds nothing: a name new in this call is numbered after the
// list and the call's earlier new names, its card given once
void Reads::ask_fid(const std::string &nm, bool lk, Ask &a)
{
    a.clear();
    auto f = fn_ix.find(nm);
    if (f != fn_ix.end()) { a.id = H.keep_at(fnv, f->second); return; }
    if (lk) {
        auto s = sc_fn_ix.find(nm);
        if (s != sc_fn_ix.end()) { a.idt = L_n + std::to_string(fn.size() + (size_t)s->second + 1); return; }
        int32_t j = (int32_t)sc_fn.size(); sc_fn.push_back(nm); sc_fn_ix.emplace(nm, j);
        a.idt = L_n + std::to_string(fn.size() + (size_t)j + 1);
        a.w.push_back(Write{0, a.idt, K_fn, nm});
        return;
    }
    int32_t i = (int32_t)fn.size(); fn.push_back(nm); fn_ix.emplace(nm, i);
    a.idt = L_n + std::to_string(i + 1); a.id = H.text(a.idt); H.keep_push(fnv, a.id);
    a.w.push_back(Write{a.id, a.idt, K_fn, nm});
}
// journal.hx tba_jrDidAns0: a Damage's id, the letter d and the stamp of the first record carrying it, among the battle's
// last 256 (identity, as lastIndexOf compares); not among them, r (the record now carrying it) gives it one and it joins
// them; r null only looks. No card. A look adds nothing: the call's new Damages are found first, and the window's oldest
// are passed over as the call's new ones would have pushed them out
void Reads::ask_did(Obj d, Obj r, bool lk, Ask &a)
{
    a.clear();
    if (H.kind(d) == V_NULL) return;
    int gone = 0;
    if (lk) {
        bool ptr = H.kind(d) >= V_LIST; int ns = H.keep_size(scd);
        for (int j = ns; j-- > 0;) { Obj x = H.keep_at(scd, j); if (ptr ? x == d : H.same(x, d)) { a.idt = sc_did[(size_t)j]; return; } }
        gone = dw.size() + ns - dw.cap; if (gone < 0) gone = 0;
    }
    int p = dw.find(d, gone);
    if (p >= 0) { a.id = dw.id(p); return; }
    if (H.kind(r) == V_NULL) return;
    H.string_of(H.get(r, F_STAMP), tx_); a.idt = L_d + tx_;
    if (lk) { H.keep_push(scd, d); sc_did.push_back(a.idt); return; }
    a.id = H.text(a.idt); dw.push(d, a.id);
}

// the scripted asks
Obj Reads::fid(Obj f)
{
    if (!ready_) throw Fault();
    sync();
    if (!H.text_of(f, tx_)) throw Fault();      // (the readers' tba_jnFn throws on a value that is not a text)
    fn_name(tx_, nm_); ask_fid(nm_, false, a_); asks++;
    if (dry_) return as_list(a_);
    apply(a_);
    return a_.id;
}
// journal.hx tba_jrFidsAns0: a list of names' ids joined by ",", each as the list holds the name (tba_jrFidOf0), else as fid
// gives it (added, its card written); the card writes in the names' order, then the joined ids. An item that is not a text
// faults (the readers' tba_jnFn throws on it), as does a value that is not a list (their for loop). A store's fault keeps
// nothing (section 7; A1's architecture review, SHOULD-FIX 4): every item is tested before the table changes, so a later
// item that is not a text leaves no earlier new name in fn without its card
Obj Reads::fids(Obj l)
{
    if (!ready_) throw Fault();
    if (H.kind(l) != V_LIST) throw Fault();
    int n = H.length(l);
    for (int i = 0; i < n; i++) if (H.kind(H.item(l, i)) != V_TEXT) throw Fault();
    sync(); fa_.clear();
    for (int i = 0; i < n; i++) {
        if (!H.text_of(H.item(l, i), tx_)) throw Fault();
        if (i) fa_.idt += ',';
        auto f = fn_ix.find(tx_);
        if (f == fn_ix.end()) {
            fn_name(tx_, nm_); ask_fid(nm_, false, a_);
            for (Write &w : a_.w) fa_.w.push_back(std::move(w));
            f = fn_ix.find(nm_);
        }
        fa_.idt += L_n; fa_.idt += std::to_string(f->second + 1);
    }
    asks++;
    if (dry_) return as_list(fa_, true);      // (the joined ids, "" for no name, as the readers' join makes it)
    apply(fa_);
    return H.text(fa_.idt);      // (made after the card writes, so it is never held across them)
}
// journal.hx tba_jrFidOf0: a function name's id, or null when the battle's list does not hold it (nothing added, no card)
Obj Reads::fid_of(Obj nm)
{
    if (!ready_) throw Fault();
    sync(); asks++;
    if (!H.text_of(nm, tx_)) return 0;      // (indexOf of a value that is not a text: not in a list of texts)
    auto f = fn_ix.find(tx_);
    return f == fn_ix.end() ? (Obj)0 : H.keep_at(fnv, f->second);
}
Obj Reads::did(Obj d, Obj r)
{
    if (!ready_) throw Fault();
    sync(); ask_did(d, r, false, a_); asks++;
    if (dry_) return as_list(a_);
    apply(a_);
    return a_.id ? a_.id : (a_.idt.empty() ? (Obj)0 : H.text(a_.idt));
}

// the hand-over at a flip (section 14.2): give answers the tables as the readers keep them, take puts the readers' in place.
// (part A2) One list, [fn, d, uo, ui, un, s], each part built in a kept list of its own (as as_list builds an answer)
Obj Reads::give()
{
    sync();
    for (int k : kg) H.keep_clear(k);
    for (const std::string &s : fn) H.keep_push(kg[0], H.text(s));
    for (int p = 0, n = dw.size(); p < n; p++) { Obj two[2] = {dw.obj(p), dw.id(p)}; H.keep_push(kg[1], H.list(two, 2)); }
    for (int i = 0, n = H.keep_size(uo); i < n; i++) { H.keep_push(kg[2], H.keep_at(uo, i)); H.keep_push(kg[3], H.keep_at(ui, i)); }
    for (int p = 0, n = sw.size(); p < n; p++) { Obj two[2] = {sw.obj(p), sw.id(p)}; H.keep_push(kg[4], H.list(two, 2)); }
    Obj all[6] = {H.keep_list(kg[0]), H.keep_list(kg[1]), H.keep_list(kg[2]), H.keep_list(kg[3]), H.whole((int)un), H.keep_list(kg[4])};
    return H.list(all, 6);
}
void Reads::take(Obj x)
{
    if (!ready_) throw Fault();
    ep = in.epoch(); fresh();
    int nx = H.kind(x) == V_LIST ? H.length(x) : 0;
    Obj f = nx > 0 ? H.item(x, 0) : 0, d = nx > 1 ? H.item(x, 1) : 0, o = nx > 2 ? H.item(x, 2) : 0, i = nx > 3 ? H.item(x, 3) : 0,
        c = nx > 4 ? H.item(x, 4) : 0, s = nx > 5 ? H.item(x, 5) : 0;
    for (int j = 0, n = H.length(f); j < n; j++) {
        Obj v = H.item(f, j); if (!H.text_of(v, tx_)) H.string_of(v, tx_);
        int32_t at = (int32_t)fn.size(); fn.push_back(tx_); fn_ix.emplace(tx_, at);      // (emplace keeps a name's first place, as indexOf finds it)
        H.keep_push(fnv, H.text(L_n + std::to_string(at + 1)));
    }
    for (int j = 0, n = H.length(d); j < n; j++) { Obj pr = H.item(d, j); if (H.length(pr) >= 2) dw.push(H.item(pr, 0), H.item(pr, 1)); }
    // the units, place for place (ids that are not texts taken as their Std.string), and their count as the readers keep it
    // (a whole number, read by value; none or not one: the units' own count)
    for (int j = 0, n = std::min(H.length(o), H.length(i)); j < n; j++) {
        Obj v = H.item(i, j); if (H.kind(v) != V_TEXT) { H.string_of(v, tx_); v = H.text(tx_); }
        H.keep_push(uo, H.item(o, j)); H.keep_push(ui, v);
    }
    int32_t w = 0; un = H.kind(c) != V_NULL && H.whole_of(c, w) ? w : H.keep_size(uo);
    for (int j = 0, n = H.length(s); j < n; j++) { Obj pr = H.item(s, j); if (H.length(pr) >= 2) sw.push(H.item(pr, 0), H.item(pr, 1)); }
}

// ---- (part A2) THE SHIPPING COPIES (section 14.1, B and C): each the readers' function as its pinned text reads it, reading
// the game through the host. Each first asks the host whether the readers' own is to answer in its place (Host::owns: never
// in the game, where the guard has every pinned text loaded; offline, where a tool stands one in), so the suites run their
// stand-ins and the probe and reads_test the copies
bool Reads::own(int e, Obj a0, Obj a1, int n, Obj &out)
{
    if (!H.owns(e)) return false;
    Obj a[2] = {a0, a1};
    if (!H.own(e, a, n, out)) throw Fault();      // (the readers' own threw: no answer, nothing kept)
    return true;
}
// a text lowercased as the game's toLowerCase: ASCII letters here, a text holding any other byte by the game's own
bool Reads::lower(const std::string &t, std::string &out)
{
    for (unsigned char c : t) if (c >= 0x80) return H.lower(t, out);
    out = t; for (char &c : out) if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a');
    return true;
}
// a list's first place holding x, as the interpreter's indexOf compares (an object or a list by pointer), -1 none
static int index_in(Host &H, Obj l, Obj x)
{
    bool ptr = H.kind(x) >= V_LIST;
    for (int i = 0, n = H.length(l); i < n; i++) { Obj y = H.item(l, i); if (ptr ? y == x : H.same(y, x)) return i; }
    return -1;
}
// core.hx tba_cn: an object's class name (Type.getClassName(Type.getClass(o))), "" for none
void Reads::cn_of(Obj o, std::string &r)
{
    Obj x; if (own(E_CN, o, 0, 1, x)) { H.string_of(x, r); return; }
    r.clear();
    if (H.kind(o) != V_NULL && !H.class_name(o, r)) throw Fault();
}
// review.hx tba_teamOf: 1 when b's team1 holds c, 2 when its team2 does, else 0 (a team that is no list: the readers'
// indexOf throws, a fault)
int Reads::team_of(Obj b, Obj c)
{
    Obj x; int32_t v = 0;
    if (own(E_SIDE, b, c, 2, x)) { if (!H.whole_of(x, v)) throw Fault(); return v; }
    Obj t1 = H.get(b, F_TEAM1); if (H.kind(t1) != V_LIST) throw Fault();
    if (index_in(H, t1, c) >= 0) return 1;
    Obj t2 = H.get(b, F_TEAM2); if (H.kind(t2) != V_LIST) throw Fault();
    return index_in(H, t2, c) >= 0 ? 2 : 0;
}
// battle.hx tba_name: a unit's name in battle speech, "someone" for none; in a battle, for a unit that is no dummy, its
// three rules: "X's image" (a summon of a same-named summoner on its own side), else on the enemies' side, where a party
// unit (no dummy) has the same name, "hologram of X" (a summon whose summoner's class name holds "holo" or "ultradrone")
// or "enemy X". A unit, summoner or party unit the rules read a field of that is no object is not copied (a fault)
void Reads::name_of(Obj c, std::string &r)
{
    Obj x; if (own(E_NAME, c, 0, 1, x)) { H.string_of(x, r); return; }
    int kc = H.kind(c);
    if (kc == V_NULL) { r = "someone"; return; }
    if (kc != V_OBJ) throw Fault();
    H.string_of(H.get(c, F_NAME), r);
    Obj b = 0; if (!H.battle(b)) throw Fault();
    if (H.kind(b) == V_NULL || H.is_true(H.get(c, F_ISDUMMY))) return;
    Obj sm = H.get(c, F_SUMMONER); int side = team_of(b, c), ks_ = H.kind(sm);
    bool summoned = H.is_true(H.get(c, F_ISSUMMONED));
    if (summoned && ks_ != V_NULL) {
        if (ks_ != V_OBJ) throw Fault();
        std::string sn; H.string_of(H.get(sm, F_NAME), sn);
        if (sn == r && side != 0 && team_of(b, sm) == side) { r += "'s image"; return; }
    }
    if (side != 2) return;
    Obj t1 = H.get(b, F_TEAM1); bool clash = false; std::string an;
    for (int i = 0, n = H.length(t1); i < n; i++) {
        Obj a = H.item(t1, i); int ka = H.kind(a);
        if (ka == V_NULL) continue;
        if (ka != V_OBJ) throw Fault();
        if (H.is_true(H.get(a, F_ISDUMMY))) continue;
        H.string_of(H.get(a, F_NAME), an); if (an == r) clash = true;
    }
    if (!clash) return;
    bool holo = false;
    if (summoned && ks_ != V_NULL) {
        std::string smc, lc; cn_of(sm, smc); if (!lower(smc, lc)) throw Fault();
        holo = lc.find("holo") != std::string::npos || lc.find("ultradrone") != std::string::npos;
    }
    r = (holo ? "hologram of " : "enemy ") + r;
}
// sync.hx tba_fullWordCh: a word's character (an ASCII letter or digit, or "'"; a byte of a longer character is none, as
// its code is none of those)
static bool word_ch(unsigned char c) { return (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '\''; }
// tba_fullPairs as a list of [short, full] texts, read again only when it is a different list (tba_fullLearn assigns a new
// one at every change); a pair that is not two texts is not copied (a fault). (The review of 2026-12-22 on a744c73,
// SHOULD-FIX 1) Nor is a pair whose short name is empty (a fault, the readers' way back answering): the script's
// tba_fullSwap finds "" at every place and puts the full name in wherever both neighbours are no word character ("Mr.
// Smith" is "Mr.Ghost Smith", "" is "Ghost"), and never ends only where the full name itself ends in no word character,
// where sync.hx tba_fullNamesAll would already hang in the script. tba_fullLearn makes such a pair only for a unit with no
// name, or an empty battleName or className label; no recorded session holds one
void Reads::full_pairs(Obj pairs)
{
    if (H.keep_size(fpk) > 0 && H.keep_at(fpk, 0) == pairs) return;
    std::vector<std::pair<std::string, std::string>> v; std::string a, b;
    for (int i = 0, n = H.length(pairs); i < n; i++) {
        Obj p = H.item(pairs, i);
        if (H.kind(p) != V_LIST || H.length(p) < 2 || !H.text_of(H.item(p, 0), a) || !H.text_of(H.item(p, 1), b) || a.empty()) throw Fault();
        v.emplace_back(a, b);
    }
    fp.swap(v); H.keep_clear(fpk); H.keep_push(fpk, pairs);
}
// sync.hx tba_fullSwap: each pair's short name replaced by its full one where it stands as a word (no word character before
// or after it; a possessive "'s" after it, not followed by a word character, ends it), the pairs in their list's order. In
// UTF-8 bytes: the names' places and the word tests are the same as the game's (every byte of a longer character is no word
// character, and a name is found only where a character starts)
void Reads::full_of(const std::string &t, Obj pairs, std::string &r)
{
    if (H.owns(E_FULL)) { Obj a[1] = {H.text(t)}, x; if (!H.own(E_FULL, a, 1, x)) throw Fault(); H.string_of(x, r); return; }
    full_pairs(pairs);
    r = t;
    for (const auto &p : fp) {
        const std::string &s = p.first, &f = p.second;
        size_t at = r.find(s);
        while (at != std::string::npos) {
            size_t e = at + s.size();
            unsigned char pre = at == 0 ? ' ' : (unsigned char)r[at - 1], post = e >= r.size() ? ' ' : (unsigned char)r[e];
            if (post == '\'' && r.compare(e, 2, "'s") == 0 && (e + 2 >= r.size() || !word_ch((unsigned char)r[e + 2]))) post = ' ';
            if (!word_ch(pre) && !word_ch(post)) { r.replace(at, s.size(), f); at = r.find(s, at + f.size()); }
            else at = r.find(s, at + 1);
        }
    }
}
// journal.hx tba_jnNm: a skill's name, Std.string of its get_name() ("" for none; no such method: the readers' call throws)
void Reads::sk_name(Obj sk, std::string &r)
{
    Obj x; if (own(E_SKNM, sk, 0, 1, x)) { H.string_of(x, r); return; }
    if (H.kind(sk) == V_NULL) { r.clear(); return; }
    if (!H.call0(sk, M_GET_NAME, x)) throw Fault();
    H.string_of(x, r);
}
// journal.hx tba_jrSkSays: mechanics.hx tba_mechCause(tba_mechOfSkill(sk), nm) over the handed-over table. The entry for a
// skill object (not a String): its class's short name's key (the class prefix, then the name after its last "."), else its
// get_name()'s, when that is not null; none where its level is null or below the entry's minLevel. The words: the entry's
// cause, else its say, else nm
void Reads::sk_says(Obj sk, const std::string &nm, std::string &r)
{
    if (H.owns(E_SAYS)) { Obj a[2] = {sk, H.text(nm)}, x; if (!H.own(E_SAYS, a, 2, x)) throw Fault(); H.string_of(x, r); return; }
    const Mech *e = nullptr;
    if (H.kind(sk) != V_NULL) {
        std::string cn; cn_of(sk, cn);
        if (cn != "String") {
            size_t dot = cn.rfind('.');
            auto f = mech.find(P_class + cn.substr(dot == std::string::npos ? 0 : dot + 1));
            if (f != mech.end()) e = &f->second;
            else {
                Obj x; if (!H.call0(sk, M_GET_NAME, x)) throw Fault();
                if (H.kind(x) != V_NULL) { std::string k; H.string_of(x, k); auto g = mech.find(k); if (g != mech.end()) e = &g->second; }
            }
            if (e && e->has_min) {
                Obj lv = H.get(sk, F_LEVEL); int32_t l = 0;
                if (H.kind(lv) == V_NULL) e = nullptr;
                else if (!H.whole_of(lv, l)) throw Fault();
                else if (l < e->min) e = nullptr;
            }
        }
    }
    r = !e ? nm : e->has_cause ? e->cause : e->has_say ? e->say : nm;
}
// journal.hx tba_jrSkLeft: mechanics.hx tba_mechGet(nm, "blockLeft", ""), the kind of what a shield of that name has left
void Reads::sk_left(const std::string &nm, std::string &r)
{
    if (H.owns(E_LEFT)) { Obj a[1] = {H.text(nm)}, x; if (!H.own(E_LEFT, a, 1, x)) throw Fault(); H.string_of(x, r); return; }
    auto f = mech.find(nm);
    if (f != mech.end() && f->second.has_left) r = f->second.left; else r.clear();
}
// floating.hx tba_picStem: a path's file name, its extension dropped (a "." not first), lowercased (false: the game's
// lowercase not asked)
bool Reads::pic_stem(const std::string &path, std::string &r)
{
    std::string s = path;
    size_t sl = s.rfind('/'); if (sl != std::string::npos) s.erase(0, sl + 1);
    size_t dot = s.rfind('.'); if (dot != std::string::npos && dot > 0) s.erase(dot);
    return lower(s, r);
}
// journal.hx tba_jrSpriteStem0, floating.hx tba_picOfSprite: a picture's stem from its sprite: the animation's frameName (its
// getter's reads: the controller's own sprite, that sprite's frame, the frame's name), else the sprite's frame's name (each
// taken when its Std.string is neither "" nor "null"), else its graphic's key, through tba_picStem. 0, not asked, where the
// getter would throw (the controller's sprite or that sprite's frame none) or a value the readers read a field of is no
// object; the readers' own then answers (journal.hx tba_jrdStemW)
Obj Reads::stem(Obj sp)
{
    if (!ready_) throw Fault();
    asks++;
    Obj x; if (own(E_STEM, sp, 0, 1, x)) return x;
    std::string r, t;
    int k = H.kind(sp);
    if (k != V_NULL) {
        if (k != V_OBJ) return 0;
        Obj an = H.get(sp, F_ANIMATION); int ka = H.kind(an);
        if (ka != V_NULL) {
            if (ka != V_OBJ) return 0;
            Obj s2 = H.get(an, F_ASPRITE); if (H.kind(s2) != V_OBJ) return 0;
            Obj fr = H.get(s2, F_FRAME); if (H.kind(fr) != V_OBJ) return 0;
            Obj fv = H.get(fr, F_NAME);
            if (H.kind(fv) != V_NULL) { H.string_of(fv, t); if (!t.empty() && t != "null") r = t; }
        }
        if (r.empty()) {
            Obj fr = H.get(sp, F_FRAME); int kf = H.kind(fr);
            if (kf != V_NULL) {
                if (kf != V_OBJ) return 0;
                Obj nv = H.get(fr, F_NAME);
                if (H.kind(nv) != V_NULL) { H.string_of(nv, t); if (!t.empty() && t != "null") r = t; }
            }
        }
        if (r.empty()) {
            Obj g = H.get(sp, F_GRAPHIC); int kgr = H.kind(g);
            if (kgr != V_NULL) { if (kgr != V_OBJ) return 0; Obj kv = H.get(g, F_KEY); if (H.kind(kv) != V_NULL) H.string_of(kv, r); }
        }
    }
    if (!pic_stem(r, t)) return 0;
    return H.text(t);
}
// journal.hx tba_jrCallName0, floating.hx tba_icCallName: an effect entry's skill name: the skill itself when it is a String,
// else Std.string of its get_name(); "null" is "". 0, not asked, for an entry that is no object or a skill with no get_name
Obj Reads::call_name(Obj o)
{
    if (!ready_) throw Fault();
    asks++;
    Obj x; if (own(E_CALL, o, 0, 1, x)) return x;
    std::string r;
    int k = H.kind(o);
    if (k != V_NULL) {
        if (k != V_OBJ) return 0;
        Obj sk = H.get(o, F_SKILL);
        if (H.kind(sk) != V_NULL) {
            std::string cn; cn_of(sk, cn);
            if (cn == "String") H.string_of(sk, r);
            else { if (!H.call0(sk, M_GET_NAME, x)) return 0; H.string_of(x, r); }
        }
    }
    if (r == "null") r.clear();
    return H.text(r);
}

// ---- (part A2) THE UNITS' AND THE SKILLS' IDS
// the units' table: o's place, by identity as indexOf compares, -1 none
int Reads::unit_at(Obj o)
{
    bool ptr = H.kind(o) >= V_LIST;
    for (int i = 0, n = H.keep_size(uo); i < n; i++) { Obj x = H.keep_at(uo, i); if (ptr ? x == o : H.same(x, o)) return i; }
    return -1;
}
// journal.hx tba_jrUidTo's card writes for the unit o with the id idt, in its order: its name (tba_name); its full name where
// the full names change it (tba_fullSwap, while tba_fullPairs holds any: pairs, a list, as its length is read); its side
// where a battle is on and it is no dummy (tba_teamOf); dummy where it is one. Read whole before any table changes
void Reads::unit_cards(Obj o, const std::string &idt, Obj pairs, std::vector<Write> &w)
{
    std::string nm, fl; name_of(o, nm);
    w.push_back(Write{0, idt, K_name, nm});
    if (H.kind(pairs) != V_LIST) throw Fault();
    if (H.length(pairs) > 0) { full_of(nm, pairs, fl); if (fl != nm) w.push_back(Write{0, idt, K_full, fl}); }
    Obj b = 0; if (!H.battle(b)) throw Fault();
    bool dummy = H.is_true(H.get(o, F_ISDUMMY));
    if (H.kind(b) != V_NULL && !dummy) w.push_back(Write{0, idt, K_side, std::to_string(team_of(b, o))});
    if (dummy) w.push_back(Write{0, idt, K_dummy, "1"});
}
// journal.hx tba_jrUidAns0 (tba_jrUidTo): a unit's id, u and its number in order of first sight in the battle, its cards
// written at every ask; null for none. A unit that is no object is not copied (tba_name reads its fields): a fault. A look
// (a native caller's, its check in place) numbers a unit new to the battle after the table and the call's earlier new ones,
// and changes nothing but the call's scratch
void Reads::ask_uid(Obj o, Obj pairs, bool lk, Ask &a)
{
    a.clear();
    int k = H.kind(o);
    if (k == V_NULL) return;
    if (k != V_OBJ) throw Fault();
    int at = unit_at(o), sc = at < 0 && lk ? scratch_unit(o) : -1;
    if (at >= 0) H.text_of(H.keep_at(ui, at), a.idt);
    else a.idt = L_u + std::to_string((int64_t)un + (sc >= 0 ? sc : lk ? H.keep_size(scu) : 0) + 1);
    unit_cards(o, a.idt, pairs, a.w);      // (the whole answer worked out first)
    if (lk) { if (at < 0 && sc < 0) H.keep_push(scu, o); return; }
    if (at < 0) { H.keep_push(uo, o); H.keep_push(ui, H.text(a.idt)); un++; at = H.keep_size(uo) - 1; }
    a.id = H.keep_at(ui, at);
    for (Write &w : a.w) w.idv = a.id;
}
Obj Reads::uid(Obj o, Obj pairs)
{
    if (!ready_) throw Fault();
    sync(); ask_uid(o, pairs, false, a_);
    asks++;
    if (dry_) return as_list(a_);
    apply(a_);
    return a_.id;
}
// journal.hx tba_jrSidAns0: a skill object's id (not a String), k and the stamp of the first record carrying it, among the
// battle's last 128 (identity, newest first); not among them, r (the record now carrying it) gives it one, with its cards in
// order: name (tba_jnNm), cls (tba_cn), lv (its level, where not null), its owner's cards and of (where it has a character:
// tba_jrUidTo), says (tba_jrSkSays), lk (tba_jrSkLeft, where not ""); r null only looks. Everything is read and answered
// before the skill or a new owner joins the tables. A look finds the call's new skills first (newest first), passes over the
// window's oldest as they would push them out, and numbers a new owner as ask_uid's look does
void Reads::ask_sid(Obj sk, Obj r, Obj pairs, bool lk, Ask &a)
{
    a.clear();
    if (H.kind(sk) == V_NULL) return;
    std::string cn; cn_of(sk, cn);
    if (cn == "String") return;
    int gone = 0;
    if (lk) {
        bool ptr = H.kind(sk) >= V_LIST; int ns = H.keep_size(scs);
        for (int j = ns; j-- > 0;) { Obj x = H.keep_at(scs, j); if (ptr ? x == sk : H.same(x, sk)) { a.idt = sc_sid[(size_t)j]; return; } }
        gone = sw.size() + ns - sw.cap; if (gone < 0) gone = 0;
    }
    int p = sw.find(sk, gone);
    if (p >= 0) { a.id = sw.id(p); return; }
    if (H.kind(r) == V_NULL) return;
    std::string nm, t, oid;
    H.string_of(H.get(r, F_STAMP), t); a.idt = L_k + t;
    sk_name(sk, nm);
    a.w.push_back(Write{0, a.idt, K_name, nm});
    a.w.push_back(Write{0, a.idt, K_cls, cn});
    Obj lv = H.get(sk, F_LEVEL);
    if (H.kind(lv) != V_NULL) { H.string_of(lv, t); a.w.push_back(Write{0, a.idt, K_lv, t}); }
    Obj ow = H.get(sk, F_CHARACTER); int oat = -1, osc = -1; size_t ow0 = a.w.size();
    bool has_ow = H.kind(ow) != V_NULL;
    if (has_ow) {
        if (H.kind(ow) != V_OBJ) throw Fault();
        oat = unit_at(ow); if (oat < 0 && lk) osc = scratch_unit(ow);
        if (oat >= 0) H.text_of(H.keep_at(ui, oat), oid);
        else oid = L_u + std::to_string((int64_t)un + (osc >= 0 ? osc : lk ? H.keep_size(scu) : 0) + 1);
        unit_cards(ow, oid, pairs, a.w);
        a.w.push_back(Write{0, a.idt, K_of, oid});
    }
    size_t ow1 = a.w.size() - (has_ow ? 1 : 0);
    sk_says(sk, nm, t); a.w.push_back(Write{0, a.idt, K_says, t});
    sk_left(nm, t); if (!t.empty()) a.w.push_back(Write{0, a.idt, K_lk, t});
    // the tables change only now: the skill, then its owner when new (a look: the call's scratch)
    if (lk) {
        H.keep_push(scs, sk); sc_sid.push_back(a.idt);
        if (has_ow && oat < 0 && osc < 0) H.keep_push(scu, ow);
        return;
    }
    Obj idv = H.text(a.idt); sw.push(sk, idv); a.id = idv;
    if (has_ow) {
        if (oat < 0) { H.keep_push(uo, ow); H.keep_push(ui, H.text(oid)); un++; oat = H.keep_size(uo) - 1; }
        Obj oidv = H.keep_at(ui, oat);
        for (size_t j = ow0; j < ow1; j++) a.w[j].idv = oidv;
    }
    for (Write &w : a.w) if (!w.idv) w.idv = idv;
}
Obj Reads::sid(Obj sk, Obj r, Obj pairs)
{
    if (!ready_) throw Fault();
    sync(); ask_sid(sk, r, pairs, false, a_);
    asks++;
    if (dry_) return as_list(a_);
    apply(a_);
    return a_.id;
}
// the lookups: journal.hx tba_jrUidOf0 (a unit's id, no card written; null where the battle has not seen it), tba_jrUnits0
// (the units in order of first sight, a new list), tba_jrUnitN0 (how many), tba_jrObj0 (an id's unit, by the id's text),
// tba_jrObjK0 (a skill id's object, the oldest pair holding it)
Obj Reads::uid_of(Obj o)
{
    if (!ready_) throw Fault();
    sync(); asks++;
    if (H.kind(o) == V_NULL) return 0;
    int at = unit_at(o);
    return at < 0 ? (Obj)0 : H.keep_at(ui, at);
}
Obj Reads::units()
{
    if (!ready_) throw Fault();
    sync(); asks++;
    H.keep_clear(ks); for (int i = 0, n = H.keep_size(uo); i < n; i++) H.keep_push(ks, H.keep_at(uo, i));
    return H.keep_list(ks);
}
Obj Reads::unit_n()
{
    if (!ready_) throw Fault();
    sync(); asks++;
    return H.whole(H.keep_size(uo));
}
Obj Reads::obj(Obj id)
{
    if (!ready_) throw Fault();
    sync(); asks++;
    if (H.kind(id) == V_NULL) return 0;
    for (int i = 0, n = H.keep_size(ui); i < n; i++) if (H.same(H.keep_at(ui, i), id)) return H.keep_at(uo, i);
    return 0;
}
Obj Reads::objk(Obj id)
{
    if (!ready_) throw Fault();
    sync(); asks++;
    for (int p = 0, n = sw.size(); p < n; p++) if (H.same(sw.id(p), id)) return sw.obj(p);
    return 0;
}

// a native caller's call: opened with its family's name, its asks look only when that family's check was put in place
void Reads::open(const std::string &family)
{
    auto f = chk.find(family); look = f != chk.end() && f->second; in_call = true;
    scratch_clear();
}
void Reads::close() { in_call = false; look = false; scratch_clear(); }
// the call's scratch numbering emptied (the kept list made new only when it holds any: GameHost's keep_clear makes a list)
void Reads::scratch_clear()
{
    sc_fn.clear(); sc_fn_ix.clear(); if (H.keep_size(scd) > 0) H.keep_clear(scd); sc_did.clear();
    if (H.keep_size(scu) > 0) H.keep_clear(scu); if (H.keep_size(scs) > 0) H.keep_clear(scs); sc_sid.clear();
}
std::string Reads::fid_n(const std::string &frame)
{
    if (!ready_) throw Fault();
    sync(); fn_name(frame, nm_);
    bool lk = in_call && look; ask_fid(nm_, lk, a_);
    if (lk) looks++; else { asks++; apply(a_); }
    return id_text(a_);
}
std::string Reads::did_n(Obj d, Obj r)
{
    if (!ready_) throw Fault();
    sync();
    bool lk = in_call && look; ask_did(d, r, lk, a_);
    if (lk) looks++; else { asks++; apply(a_); }
    return id_text(a_);
}
// (step 2) a unit's and a skill's id for a native caller: a look changes only the call's scratch and writes nothing; else
// the ask advances the tables and the one applier writes its cards, as a scripted ask unchecked
std::string Reads::uid_n(Obj o, Obj pairs)
{
    if (!ready_) throw Fault();
    sync();
    bool lk = in_call && look; ask_uid(o, pairs, lk, a_);
    if (lk) looks++; else { asks++; apply(a_); }
    return id_text(a_);
}
std::string Reads::sid_n(Obj sk, Obj r, Obj pairs)
{
    if (!ready_) throw Fault();
    sync();
    bool lk = in_call && look; ask_sid(sk, r, pairs, lk, a_);
    if (lk) looks++; else { asks++; apply(a_); }
    return id_text(a_);
}
std::string Reads::id_text(const Ask &a)
{
    if (!a.idt.empty()) return a.idt;
    std::string t; if (a.id) H.text_of(a.id, t);
    return t;
}
// a look's: o's place among the call's new units (as unit_at compares), -1 none
int Reads::scratch_unit(Obj o)
{
    bool ptr = H.kind(o) >= V_LIST;
    for (int i = 0, n = H.keep_size(scu); i < n; i++) { Obj x = H.keep_at(scu, i); if (ptr ? x == o : H.same(x, o)) return i; }
    return -1;
}

// ---- the Damages' window: places 0 (the oldest) to size()-1; the older list a from off, then b; a push past cap passes
// over a's first live entry, and once a has none live, b becomes a and a new b begins
void Reads::Pairs::init(Host &h, int c) { H = &h; cap = c; ao = h.keep_new(); ai = h.keep_new(); bo = h.keep_new(); bi = h.keep_new(); off = 0; }
void Reads::Pairs::clear() { H->keep_clear(ao); H->keep_clear(ai); H->keep_clear(bo); H->keep_clear(bi); off = 0; }
int Reads::Pairs::size() const { return H->keep_size(ao) - off + H->keep_size(bo); }
Obj Reads::Pairs::obj(int p) const { int na = H->keep_size(ao) - off; return p < na ? H->keep_at(ao, off + p) : H->keep_at(bo, p - na); }
Obj Reads::Pairs::id(int p) const { int na = H->keep_size(ai) - off; return p < na ? H->keep_at(ai, off + p) : H->keep_at(bi, p - na); }
int Reads::Pairs::find(Obj o, int from) const
{
    bool ptr = H->kind(o) >= V_LIST;      // (a list or an object: by pointer, as the interpreter's == compares them)
    int na = H->keep_size(ao) - off, nb = H->keep_size(bo);
    for (int j = nb - 1; j >= 0 && na + j >= from; j--) { Obj x = H->keep_at(bo, j); if (ptr ? x == o : H->same(x, o)) return na + j; }
    for (int j = na - 1; j >= 0 && j >= from; j--) { Obj x = H->keep_at(ao, off + j); if (ptr ? x == o : H->same(x, o)) return j; }
    return -1;
}
void Reads::Pairs::push(Obj o, Obj idv)
{
    H->keep_push(bo, o); H->keep_push(bi, idv);
    if (size() > cap) {
        if (off >= H->keep_size(ao)) { std::swap(ao, bo); std::swap(ai, bi); H->keep_clear(bo); H->keep_clear(bi); off = 0; }
        off++;
    }
}

// ---- (part B) THE ELEVEN (section 14.1 D): battle.hx's text functions the composer borrows, each as its pinned text makes
// it. The texts are UTF-8 here and UTF-16 in the game, so every test at a place is of an ASCII character (a space, "+",
// "-", A to Z, ", "), which a byte of a longer character never is, and every case change of a text holding a byte of 0x80
// or more is the game's own (Host::lower, Host::cap: section 14.5, "Case")
static void join_of(const std::vector<std::string> &a, size_t n, const char *sep, std::string &r)
{
    r.clear();
    for (size_t i = 0; i < n; i++) { if (i) r += sep; r += a[i]; }
}
// a text with its first letter uppercased as s.charAt(0).toUpperCase() + s.substr(1), the rest lowercased too (rest_lower):
// ASCII letters here, a text holding any other byte by the game's own
bool Reads::cap(const std::string &t, bool rest_lower, std::string &out)
{
    for (unsigned char c : t) if (c >= 0x80) return H.cap(t, rest_lower, out);
    out = t;
    if (!out.empty() && out[0] >= 'a' && out[0] <= 'z') out[0] = (char)(out[0] - 'a' + 'A');
    if (rest_lower) for (size_t i = 1; i < out.size(); i++) if (out[i] >= 'A' && out[i] <= 'Z') out[i] = (char)(out[i] - 'A' + 'a');
    return true;
}
// grouped_names as the readers test it (tba_groupedNames == 1): the inputs' setting by its key, the value's cleaned text
// (journal.hx tba_jrClean: an Int 1 is "1"), read at each call, never kept (a push changes it within a battle); g given,
// that text. None handed: a fault (section 7: a native family reading a setting needs the inputs, which hand it first)
bool Reads::grouped(const std::string *g)
{
    const std::string *v = g ? g : in.setting(K_grouped);
    if (!v) throw Fault();
    return *v == "1";
}
// tba_popName: an attribute's stem in words, the table's name for it (tba_attr), else its words cased as words: the first
// with a capital, the rest lowercase, HP and MP as they are; empty words (two spaces) dropped
std::string Reads::pop_name(const std::string &stem)
{
    if (!ready_) throw Fault();
    auto f = attr.find(stem); if (f != attr.end()) return f->second;
    std::string r, w, p; bool first = true; size_t at = 0;
    for (;;) {
        size_t e = stem.find(' ', at); p.assign(stem, at, e == std::string::npos ? std::string::npos : e - at);
        if (!p.empty()) {
            if (p == "HP" || p == "MP") w = p;
            else if (first ? !cap(p, true, w) : !lower(p, w)) throw Fault();
            if (!first) r += ' ';
            r += w; first = false;
        }
        if (e == std::string::npos) break;
        at = e + 1;
    }
    return r;
}
// StringTools.trim: characters 9 to 13 and 32 taken off both ends (section 14.5)
static std::string trim_of(const std::string &s)
{
    auto sp = [](unsigned char c) { return (c > 8 && c < 14) || c == 32; };
    size_t a = 0, b = s.size();
    while (a < b && sp((unsigned char)s[a])) a++;
    while (b > a && sp((unsigned char)s[b - 1])) b--;
    return s.substr(a, b - a);
}
// tba_wordSpoken: a pop-up's word as said: a stat word ending "+" or "-" its name and "up" or "down" (tba_popSay of
// tba_popName), any other word lowercase
std::string Reads::word_spoken(const std::string &w)
{
    if (!ready_) throw Fault();
    char last = w.empty() ? 0 : w.back();
    if (last == '+' || last == '-') return pop_say(pop_name(trim_of(w.substr(0, w.size() - 1))), last == '+' ? "up" : "down");
    std::string r; if (!lower(w, r)) throw Fault();
    return r;
}
// tba_popSay: a stat's name and "up" or "down", or words of its own (tba_popOwn: [name, up or down, words], the last match)
std::string Reads::pop_say(const std::string &nm, const std::string &d)
{
    if (!ready_) throw Fault();
    std::string r = nm + " " + d;
    for (size_t i = 0; i + 2 < pop_own.size(); i += 3) if (pop_own[i] == nm && pop_own[i + 1] == d) r = pop_own[i + 2];
    return r;
}
// tba_joinText: the words for names joining the battle, [the line, the line with every name in full]: one "joins", more
// "join", three or more with ", and"; a line that groups the names (tba_namesJoin) said grouped
void Reads::join_text(const std::vector<std::string> &ps, std::string &said, std::string &whole, const std::string *g)
{
    if (!ready_) throw Fault();
    size_t n = ps.size(); std::string jt, x;
    if (n == 1) jt = ps[0] + " joins the battle";
    else if (n == 2) jt = ps[0] + " and " + ps[1] + " join the battle";
    else if (n > 2) { join_of(ps, n - 1, ", ", jt); jt += ", and " + ps[n - 1] + " join the battle"; }
    whole = jt;
    std::string jg = n > 1 ? names_join(ps, g) : "";
    join_of(ps, n, ", ", x);
    if (!jg.empty() && jg != x) jt = jg + " join the battle";
    said = jt;
}
// tba_sideWho: whether w is a side's words (tba_fxWho's), which take a plural verb
bool Reads::side_who(const std::string &w) { return w == "All allies" || w == "All enemies"; }
// tba_pluralWho: a side's words, or a unit whose name is plural (tba_pluralNames)
bool Reads::plural_who(const std::string &w)
{
    if (!ready_) throw Fault();
    return side_who(w) || std::find(plural.begin(), plural.end(), w) != plural.end();
}
// tba_andJoin: "", the one, or all but the last joined with ", " and the last with " and "
std::string Reads::and_join(const std::vector<std::string> &a)
{
    if (a.empty()) return "";
    if (a.size() == 1) return a[0];
    std::string r; join_of(a, a.size() - 1, ", ", r);
    return r + " and " + a.back();
}
// tba_namesJoin: names joined with ", "; with grouped_names 1 and more than one name, the names that end in a space and one
// capital (a base and its tag) given their base once with their tags joined ("Raider A, B and C"), at the first one's
// place; a base with one tag, and every other name, whole in its place
std::string Reads::names_join(const std::vector<std::string> &ns, const std::string *g)
{
    if (!ready_) throw Fault();
    std::string r; join_of(ns, ns.size(), ", ", r);
    if (ns.size() > 1 && grouped(g)) {
        std::vector<std::string> bases, whole; std::vector<std::vector<std::string>> tags;
        for (const std::string &s : ns) {
            std::string base, tag; size_t n = s.size();
            if (n > 2 && s[n - 2] == ' ' && s[n - 1] >= 'A' && s[n - 1] <= 'Z') { base = s.substr(0, n - 2); tag = s.substr(n - 1); }
            int at = -1;
            if (!base.empty()) for (size_t i = 0; i < bases.size(); i++) if (bases[i] == base) { at = (int)i; break; }
            if (at >= 0) tags[(size_t)at].push_back(tag);
            else { bases.push_back(base); tags.push_back(tag.empty() ? std::vector<std::string>() : std::vector<std::string>{tag}); whole.push_back(s); }
        }
        std::vector<std::string> ws;
        for (size_t i = 0; i < bases.size(); i++) ws.push_back(tags[i].size() > 1 ? bases[i] + " " + and_join(tags[i]) : whole[i]);
        join_of(ws, ws.size(), ", ", r);
    }
    return r;
}
// tba_capFirst: a text with its first letter uppercased, "" for none
std::string Reads::cap_first(const std::string &s)
{
    if (s.empty()) return "";
    if ((unsigned char)s[0] < 0x80) { std::string r = s; if (r[0] >= 'a' && r[0] <= 'z') r[0] = (char)(r[0] - 'a' + 'A'); return r; }      // (an ASCII first letter: the rest's bytes as they are)
    std::string r; if (!H.cap(s, false, r)) throw Fault();
    return r;
}
// tba_popItems: a grouped line's pop-ups ([name, up or down, count] each), the ups first, then the downs: each way's plain
// names joined ("Speed, Technique and Power up"), then its counted ones apart ("Discipline up x3"); words of their own
// (tba_popSay) apart and last, with their count
std::string Reads::pop_items(const std::vector<PopKey> &keys)
{
    if (!ready_) throw Fault();
    std::vector<std::string> parts, own;
    for (const char *d : {"up", "down"}) {
        std::vector<std::string> plain, counted;
        for (const PopKey &k : keys) if (k.d == d) {
            std::string sw = pop_say(k.name, d);
            if (sw != k.name + " " + d) own.push_back(sw + (k.n > 1 ? " x" + std::to_string(k.n) : ""));
            else if (k.n > 1) counted.push_back(k.name + " " + d + " x" + std::to_string(k.n));
            else plain.push_back(k.name);
        }
        if (!plain.empty()) parts.push_back(and_join(plain) + " " + d);
        for (const std::string &cw : counted) parts.push_back(cw);
    }
    for (const std::string &ow : own) parts.push_back(ow);
    std::string r; join_of(parts, parts.size(), ", ", r);
    return r;
}
// tba_srcTimes: a summed source's words with its count on the first of them ("Forgeborn x8"; "Bunker x3, 1114 left"); one,
// the words as they are
std::string Reads::src_times(const std::string &src, int32_t n)
{
    if (n < 2) return src;
    size_t i = src.find(", ");
    return i == std::string::npos ? src + " x" + std::to_string(n) : src.substr(0, i) + " x" + std::to_string(n) + src.substr(i);
}

// ---- PART C, THE HAND-OFF'S LOOK (jreads.h Reads::look_kept; dev\PLAN_stage6.md section 14.4, part C). The words below are the
// pinned texts' own (journal.hx tba_jnLook and tba_jnStackLook, battle.hx tba_fxWho); the kinds come in the readers' tables
// a field of a value the readers read a field of: none for none; anything but an object is not copied (Leave: the record is
// left to the readers, whose read answers as it does)
Obj Reads::field_of(Obj o, int f)
{
    int k = H.kind(o);
    if (k == V_NULL) return 0;
    if (k != V_OBJ) throw Leave();
    return H.get(o, f);
}
// a unit's name as the look says it (battle.hx tba_name): a unit that is neither none nor an object is not copied (Leave)
static void unit_name_ok(Host &H, Obj u) { int k = H.kind(u); if (k != V_NULL && k != V_OBJ) throw Leave(); }
// battle.hx tba_fxWho: whose effect list, its unit's name (tba_name), else for a list with no unit "All allies" where its
// party is Reg.party (the interpreter's ==: by identity), "All enemies" for another party, "someone" for none
void Reads::fx_who(Obj o, std::string &r)
{
    Obj x; if (own(E_FXWHO, o, 0, 1, x)) { if (!H.text_of(x, r)) throw Fault(); return; }
    int k = H.kind(o);
    if (k == V_NULL) { r = "someone"; return; }
    if (k != V_OBJ) throw Leave();
    Obj c = H.get(o, F_CHARACTER), p = H.get(o, F_PARTY);
    if (H.kind(c) != V_NULL) { unit_name_ok(H, c); name_of(c, r); return; }
    if (H.kind(p) == V_NULL) { r = "someone"; return; }
    Obj rp = 0; if (!H.stat(S_PARTY, rp)) throw Fault();
    r = H.same(p, rp) ? "All allies" : "All enemies";
}
// a game value the look writes, kept where the collector looks until the next look (lkk): its place, -1 none
int Reads::lk_keep(Obj v)
{
    if (H.kind(v) == V_NULL) return -1;
    H.keep_push(lkk, v); return H.keep_size(lkk) - 1;
}
// one record worked out as tba_jnLook works it out (tba_jnUnitOf's unit; the name, icon and landed of its kind; tba_fxWho's
// or tba_name's who; tba_jnStackLook's fields for a trait stack). Nothing written; a throw leaves the record to the readers:
// a Leave, a shape the copy does not read, with no fault; any other, a fault (look_kept)
void Reads::look_one(Obj r, Look &L)
{
    L = Look();
    if (H.kind(r) != V_OBJ) throw Leave();
    Obj kv = H.get(r, F_KIND); std::string t; int role = -1;
    if (H.text_of(kv, t)) { auto f = lk_kinds.find(t); if (f != lk_kinds.end()) role = f->second; }
    else if (H.kind(kv) != V_NULL) throw Leave();
    Obj a = H.get(r, F_A), b = H.get(r, F_B), u = 0;
    switch (role) {      // (tba_jnUnitOf)
    case LK_FXADD: case LK_FXREMOVE: case LK_FXCLEAR: case LK_SKILL: case LK_SHIFT: u = field_of(a, F_CHARACTER); break;
    case LK_TURNSTART: case LK_TURNEND: case LK_SKILLFIN: u = a; break;
    case LK_MEMADD: case LK_MEMREMOVE: u = b; break;
    case LK_ACTION: u = field_of(b, F_CHARACTER); break;
    case LK_INVALIDATE: u = field_of(a, F_TARGET); break;
    default: break;
    }
    if (role == LK_FXADD || role == LK_FXREMOVE) {
        if (H.kind(b) != V_NULL) {
            Obj sk = field_of(b, F_SKILL), x = 0;
            if (H.kind(sk) != V_NULL) { if (!H.call0(sk, M_GET_NAME, x)) throw Fault(); H.string_of(x, L.name); }
            L.icon = H.is_true(H.get(b, F_ICONONLY));
        }
        if (role == LK_FXADD) {
            Obj ef = field_of(a, F_EFFECTS); int ke = H.kind(ef);
            if (ke == V_NULL) L.landed = false;
            else if (ke != V_LIST) throw Leave();
            else L.landed = index_in(H, ef, b) >= 0;
        }
    } else if (role == LK_SKILL || role == LK_SKILLFIN) sk_name(b, L.name);
    else if (role == LK_ACTION && H.kind(b) != V_NULL) {
        if (H.kind(b) != V_OBJ) throw Leave();
        H.string_of(H.get(b, F_TYPE), t); L.name = "type " + t;
        Obj sk = H.get(b, F_SKILL);
        if (H.kind(sk) != V_NULL) { sk_name(sk, t); L.name += " " + t; }
        L.dm = true; L.dmv = lk_keep(H.get(b, F_DAMAGE));
    } else if (role == LK_WORD && H.kind(a) != V_NULL) {
        Obj wt = field_of(a, F_TEXT);
        if (H.kind(wt) != V_NULL) { H.string_of(wt, t); L.name = trim_of(t); }
    } else if (role == LK_SWAP) {
        std::string y; H.string_of(H.get(r, F_I0), t); H.string_of(H.get(r, F_I1), y); L.name = "places " + t + " and " + y;
    } else if (role == LK_INVALIDATE) {
        sk_name(b, t);
        Obj iv = H.get(r, F_I0); int ki = H.kind(iv); int32_t v = 0; const char *w = "not read";
        if (ki == V_INT || ki == V_NUM) { if (H.whole_of(iv, v)) w = v == 1 ? "true" : v == 0 ? "false" : v == 2 ? "unset" : "not read"; }
        else if (ki != V_NULL) throw Leave();
        L.name = t + ", immune " + w;
    }
    if (role == LK_FXADD || role == LK_FXREMOVE || role == LK_FXCLEAR) fx_who(a, L.who);
    else if (H.kind(u) != V_NULL) { unit_name_ok(H, u); name_of(u, L.who); }
    L.unit = lk_keep(u);
    if (role == LK_STACKADD || role == LK_STACKREMOVE) {      // (tba_jnStackLook)
        Obj ie = field_of(a, F_ICONEFFECTS);
        L.unit = lk_keep(field_of(a, F_CHARACTER)); fx_who(a, L.who);
        Obj p = call_name(b); if (!p) throw Leave();      // (0: not asked, the readers' own answers)
        if (!H.text_of(p, L.pic)) throw Fault();
        int ki = H.kind(ie);
        if (ki != V_NULL) {
            if (ki != V_LIST) throw Leave();
            std::string pe;
            for (int j = 0, m = H.length(ie); j < m; j++) {
                Obj e = H.item(ie, j); if (H.kind(e) == V_NULL) continue;
                if (H.same(e, b)) L.in_list = true;
                Obj q = call_name(e); if (!q) throw Leave();
                if (!H.text_of(q, pe)) throw Fault();
                if (pe == L.pic) L.count++;
            }
        }
        if (L.count > 255) throw Leave();      // (the readers' r.count + 1 is a Float box from 256, hxcpp's Dynamic(double): theirs)
        bool add = role == LK_STACKADD;
        L.name = L.pic + ", " + std::to_string(L.count) + " at the frame's end" + (add ? (L.in_list ? "" : ", this one not in the list then") : (L.in_list ? ", this one still in the list then" : ""));
        if (add) {
            Obj i1 = H.get(r, F_I1), i0 = H.get(r, F_I0); int32_t v1 = 0, v0 = 0; int k1 = H.kind(i1), k0 = H.kind(i0);
            if (!((k1 == V_INT || k1 == V_NUM) && H.whole_of(i1, v1)) || !((k0 == V_INT || k0 == V_NUM) && H.whole_of(i0, v0))) throw Leave();
            if (v1 > 0) { H.string_of(i1, t); L.name += ", " + t + " more added in a row"; }
            if (v0 > 0) { H.string_of(i0, t); L.name += ", " + t + " replaced in the call"; }
        }
        L.stack = true;
    }
}
// every kept record worked out first, then, not dry, the records worked out written in the order tba_jnLook first sets their
// fields; the answer built in the kept list the asks' answers are (ks), each value pushed as it is made. lk_done: 1 worked
// out, 0 left by its shape (Leave), 2 left at a fault (any other throw, the game's included, or a write refused), counted in
// lkf (the review of part C, SHOULD-FIX 1)
Obj Reads::look_kept(Obj kept)
{
    lkf = 0;
    if (!ready_ || H.kind(kept) != V_LIST) throw Fault();
    if (H.owns(E_LOOK)) return 0;      // (offline only: a function the look reaches is a tool's stand-in, or not run)
    int n = H.length(kept);
    if ((int)lks.size() < n) lks.resize((size_t)n);
    lk_done.assign((size_t)n, 0);
    H.keep_clear(lkk);
    for (int i = 0; i < n; i++) {
        try { look_one(H.item(kept, i), lks[(size_t)i]); lk_done[(size_t)i] = 1; }
        catch (const Leave &) { lk_done[(size_t)i] = 0; }
        catch (...) { lk_done[(size_t)i] = 2; lkf++; }
    }
    H.keep_clear(ks);
    for (int i = 0; i < n; i++) {
        const Look &L = lks[(size_t)i]; int done = lk_done[(size_t)i];
        if (dry_) {
            if (done == 0) { H.keep_push(ks, 0); continue; }
            if (done == 2) { H.keep_push(ks, H.list(nullptr, 0)); continue; }
            Obj y[9] = {L.unit < 0 ? 0 : H.keep_at(lkk, L.unit), 0, 0, 0, 0, 0, 0, 0, 0};
            y[1] = H.text(L.name); y[2] = H.truth(L.icon); y[3] = H.truth(L.landed); y[4] = H.text(L.who);
            if (L.dm && L.dmv >= 0) y[5] = H.keep_at(lkk, L.dmv);
            if (L.stack) { y[6] = H.text(L.pic); y[7] = H.whole(L.count); y[8] = H.truth(L.in_list); }
            H.keep_push(ks, H.list(y, 9));
        } else if (done != 1) H.keep_push(ks, H.whole(i));
        else {
            // (the review of part C, note 2) a write the host refuses (no record the store made) leaves the record to the
            // readers, a fault: the first refuses before any field is set, as the host's refusal is by the record
            Obj r = H.item(kept, i);
            bool ok = H.set(r, F_UNIT, L.unit < 0 ? 0 : H.keep_at(lkk, L.unit));
            if (ok) {      // (one statement a field: the writes in that order)
                ok &= H.set(r, F_NAME, H.text(L.name)); ok &= H.set(r, F_ICON, H.truth(L.icon)); ok &= H.set(r, F_LANDED, H.truth(L.landed));
                if (L.dm) ok &= H.set(r, F_DM, L.dmv < 0 ? 0 : H.keep_at(lkk, L.dmv));
                ok &= H.set(r, F_WHO, H.text(L.who));
                if (L.stack) { ok &= H.set(r, F_PIC, H.text(L.pic)); ok &= H.set(r, F_COUNT, H.whole(L.count)); ok &= H.set(r, F_INLIST, H.truth(L.in_list)); }
            }
            if (!ok) { lkf++; H.keep_push(ks, H.whole(i)); }
        }
    }
    return H.keep_list(ks);
}

}  // namespace jr

#ifdef JT_TEST
// ---- the test library's plain functions (dev\journal_test\jstore.py): the host offline, whose values are handles jstore.py
// gives (0 null; a text, a number or a bool one handle by its value, anything else one by its identity, kept while the
// session runs), so the interpreter's == is the handles' equality; its kept lists are vectors of handles here. The reads
// family on a store jt_new made and the inputs ji_new made. An ask's fault (jr::Fault, or anything thrown) is *fault 1
#define JR_API extern "C" __declspec(dllexport)
extern "C" void *ji_inputs(void *h);
namespace {
typedef intptr_t Hh;
struct CbHost : jr::Host {
    Hh (*c_rec)(int32_t); Hh (*c_get)(Hh, int); int (*c_kind)(Hh); int (*c_text)(Hh, int, char *, int); Hh (*c_mk)(const char *, int);
    int (*c_len)(Hh); Hh (*c_item)(Hh, int); Hh (*c_list)(const Hh *, int); void (*c_card)(Hh, const char *, const char *, const char *);
    int (*c_true)(Hh);      // (THE ONE BOOL READ: jstore.py ReadsHost._true)
    // (part A2) a method called by name (1 with its answer, 0 none), Reg.getBattleState() (1 with it, 0 none), a class name
    // (1 with its text, 0 not asked), a number read by value (1 a whole number), a whole number made, and the readers' own
    // where a tool stands one in (n < 0: whether it does, 1 or 0; else 1 with its answer, 0 it threw)
    int (*c_call0)(Hh, int, Hh *); int (*c_battle)(Hh *); int (*c_cls)(Hh, Hh *); int (*c_num)(Hh, int32_t *); Hh (*c_mkint)(int);
    int (*c_own)(int, const Hh *, int, Hh *);
    int (*c_set)(Hh, int, Hh); Hh (*c_mkbool)(int); int (*c_stat)(int, Hh *);      // (part C: a field set, a Bool made, a static read)
    int (*c_call1)(Hh, int, Hh, Hh *) = nullptr;      // (perf/look-checks-native step 7: a method with one argument, set by jr_host_call1)
    std::vector<std::vector<Hh>> keeps; std::vector<char> buf = std::vector<char>(4096);
    static Hh h(jr::Obj o) { return (Hh)o; }
    static jr::Obj o(Hh v) { return (jr::Obj)v; }
    bool txt(jr::Obj v, int how, std::string &out)      // how 0: the text (-1 none), 1: Std.string, 2: the text lowercased (-1 none); (part B) 3: its first letter uppercased, 4: that and the rest lowercased (-1 none)
    {
        int m = c_text(h(v), how, buf.data(), (int)buf.size()); if (m < 0) return false;
        if (m > (int)buf.size()) { buf.resize((size_t)m + 1); m = c_text(h(v), how, buf.data(), (int)buf.size()); }
        out.assign(buf.data(), (size_t)m); return true;
    }
    jr::Obj rec(int32_t at) override { return o(c_rec(at)); }
    jr::Obj get(jr::Obj v, int f) override { return v ? o(c_get(h(v), f)) : 0; }
    int kind(jr::Obj v) override { return v ? c_kind(h(v)) : jr::V_NULL; }
    bool text_of(jr::Obj v, std::string &out) override { return v && txt(v, 0, out); }
    bool is_true(jr::Obj v) override { return v && c_true(h(v)) != 0; }
    void string_of(jr::Obj v, std::string &out) override { if (!txt(v, 1, out)) out = "null"; }
    jr::Obj text(const std::string &s) override { return o(c_mk(s.data(), (int)s.size())); }
    bool same(jr::Obj a, jr::Obj b) override { return a == b; }
    int length(jr::Obj l) override { return l ? c_len(h(l)) : 0; }
    jr::Obj item(jr::Obj l, int i) override { return o(c_item(h(l), i)); }
    jr::Obj list(const jr::Obj *it, int n) override { std::vector<Hh> v((size_t)(n > 0 ? n : 1)); for (int i = 0; i < n; i++) v[(size_t)i] = h(it[i]); return o(c_list(v.data(), n)); }
    int keep_new() override { keeps.emplace_back(); return (int)keeps.size() - 1; }
    void keep_clear(int k) override { keeps[(size_t)k].clear(); }
    int keep_size(int k) override { return (int)keeps[(size_t)k].size(); }
    jr::Obj keep_at(int k, int i) override { return o(keeps[(size_t)k][(size_t)i]); }
    void keep_push(int k, jr::Obj v) override { keeps[(size_t)k].push_back(h(v)); }
    jr::Obj keep_list(int k) override { std::vector<jr::Obj> v; for (Hh x : keeps[(size_t)k]) v.push_back(o(x)); return list(v.data(), (int)v.size()); }
    void card(jr::Obj idv, const std::string &id, const std::string &k, const std::string &v) override { c_card(h(idv), id.c_str(), k.c_str(), v.c_str()); }
    bool call0(jr::Obj v, int m, jr::Obj &out) override { Hh x = 0; int ok = v ? c_call0(h(v), m, &x) : 0; out = o(x); return ok != 0; }
    bool call1(jr::Obj v, int m, jr::Obj a, jr::Obj &out) override { Hh x = 0; int ok = v && c_call1 ? c_call1(h(v), m, h(a), &x) : 0; out = o(x); return ok != 0; }
    jr::Obj whole(int v) override { return o(c_mkint(v)); }
    bool battle(jr::Obj &out) override { Hh x = 0; int ok = c_battle(&x); out = o(x); return ok != 0; }
    bool class_name(jr::Obj v, std::string &out) override { Hh x = 0; if (!c_cls(h(v), &x)) return false; return txt(o(x), 0, out); }
    bool lower(const std::string &in, std::string &out) override { return txt(text(in), 2, out); }
    bool cap(const std::string &in, bool rest_lower, std::string &out) override { return txt(text(in), rest_lower ? 4 : 3, out); }      // (part B: 3 the first letter uppercased, 4 the rest lowercased too)
    bool whole_of(jr::Obj v, int32_t &out) override { return v && c_num(h(v), &out) != 0; }
    bool owns(int e) override { return c_own(e, nullptr, -1, nullptr) != 0; }
    bool own(int e, const jr::Obj *a, int n, jr::Obj &out) override
    {
        Hh x = 0, aa[4] = {0, 0, 0, 0}; for (int i = 0; i < n && i < 4; i++) aa[i] = h(a[i]);
        int ok = c_own(e, aa, n, &x); out = o(x); return ok != 0;
    }
    bool set(jr::Obj v, int f, jr::Obj x) override { return v && jr::look_field(f) && c_set(h(v), f, h(x)) != 0; }      // (the review of part C, note 2: the look's fields only; jstore.py _set refuses an object with no whole stamp, the record's shape)
    jr::Obj truth(bool b) override { return o(c_mkbool(b ? 1 : 0)); }
    bool stat(int s, jr::Obj &out) override { Hh x = 0; int ok = c_stat(s, &x); out = o(x); return ok != 0; }
};
jr::Reads *R(void *r) { return (jr::Reads *)r; }
}
JR_API void *jr_host_new(Hh (*rec)(int32_t), Hh (*get)(Hh, int), int (*kind)(Hh), int (*text)(Hh, int, char *, int), Hh (*mk)(const char *, int),
                         int (*len)(Hh), Hh (*item)(Hh, int), Hh (*list)(const Hh *, int), void (*card)(Hh, const char *, const char *, const char *),
                         int (*truth)(Hh), int (*call0)(Hh, int, Hh *), int (*battle)(Hh *), int (*cls)(Hh, Hh *), int (*num)(Hh, int32_t *),
                         Hh (*mkint)(int), int (*own)(int, const Hh *, int, Hh *), int (*set)(Hh, int, Hh), Hh (*mkbool)(int), int (*stat)(int, Hh *))
{
    CbHost *c = new CbHost();
    c->c_set = set; c->c_mkbool = mkbool; c->c_stat = stat;
    c->c_rec = rec; c->c_get = get; c->c_kind = kind; c->c_text = text; c->c_mk = mk; c->c_len = len; c->c_item = item; c->c_list = list; c->c_card = card; c->c_true = truth;
    c->c_call0 = call0; c->c_battle = battle; c->c_cls = cls; c->c_num = num; c->c_mkint = mkint; c->c_own = own;
    return (jr::Host *)c;
}
// (perf/look-checks-native step 7) the offline host's method with one argument (jreads.h Host::call1), set apart from
// jr_host_new so its callbacks stand as every suite passes them
JR_API void jr_host_call1(void *h, int (*call1)(Hh, int, Hh, Hh *)) { ((CbHost *)(jr::Host *)h)->c_call1 = call1; }
// (perf stage 6, step 5a) a unit's standing through the host, as the skip reads it (jr::standing): 'x', 'd', 'u', 0 none
JR_API int jr_standing(void *h, Hh u) { return (int)jr::standing(*(jr::Host *)h, (jr::Obj)u); }
JR_API void jr_host_free(void *h) { delete (CbHost *)(jr::Host *)h; }
JR_API void *jr_new(void *store, void *ji, void *host) { return new jr::Reads(*(jt::Store *)store, *(ji::Inputs *)ji_inputs(ji), *(jr::Host *)host); }
JR_API void jr_free(void *r) { delete R(r); }
JR_API int jr_tables(void *r, const int32_t *ids, const int32_t *lens, int n) { return R(r)->tables(ids, lens, n) ? 1 : 0; }
JR_API void jr_dry(void *r, int on) { R(r)->dry(on != 0); }
JR_API void jr_checked(void *r, const char *family, int on) { R(r)->checked(family, on != 0); }
JR_API void jr_open(void *r, const char *family) { R(r)->open(family); }
JR_API void jr_close(void *r) { R(r)->close(); }
JR_API Hh jr_fid(void *r, Hh f, int *fault) { *fault = 0; try { return (Hh)R(r)->fid((jr::Obj)f); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_fids(void *r, Hh l, int *fault) { *fault = 0; try { return (Hh)R(r)->fids((jr::Obj)l); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_fid_of(void *r, Hh nm, int *fault) { *fault = 0; try { return (Hh)R(r)->fid_of((jr::Obj)nm); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_did(void *r, Hh d, Hh rr, int *fault) { *fault = 0; try { return (Hh)R(r)->did((jr::Obj)d, (jr::Obj)rr); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_give(void *r, int *fault) { *fault = 0; try { return (Hh)R(r)->give(); } catch (...) { *fault = 1; return 0; } }
JR_API void jr_take(void *r, Hh x, int *fault) { *fault = 0; try { R(r)->take((jr::Obj)x); } catch (...) { *fault = 1; } }
// (part A2) the units' and the skills' ids, their lookups and the picture names
JR_API Hh jr_uid(void *r, Hh o, Hh pairs, int *fault) { *fault = 0; try { return (Hh)R(r)->uid((jr::Obj)o, (jr::Obj)pairs); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_sid(void *r, Hh sk, Hh rr, Hh pairs, int *fault) { *fault = 0; try { return (Hh)R(r)->sid((jr::Obj)sk, (jr::Obj)rr, (jr::Obj)pairs); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_uid_of(void *r, Hh o, int *fault) { *fault = 0; try { return (Hh)R(r)->uid_of((jr::Obj)o); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_units(void *r, int *fault) { *fault = 0; try { return (Hh)R(r)->units(); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_unit_n(void *r, int *fault) { *fault = 0; try { return (Hh)R(r)->unit_n(); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_obj(void *r, Hh id, int *fault) { *fault = 0; try { return (Hh)R(r)->obj((jr::Obj)id); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_objk(void *r, Hh id, int *fault) { *fault = 0; try { return (Hh)R(r)->objk((jr::Obj)id); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_stem(void *r, Hh sp, int *fault) { *fault = 0; try { return (Hh)R(r)->stem((jr::Obj)sp); } catch (...) { *fault = 1; return 0; } }
JR_API Hh jr_call(void *r, Hh o, int *fault) { *fault = 0; try { return (Hh)R(r)->call_name((jr::Obj)o); } catch (...) { *fault = 1; return 0; } }
// (part C) *fault 1: the call faulted, no answer; (the review of part C, SHOULD-FIX 1) 2: it answered, and faulted at some
// records it left to the readers (one fault for the call, as pump.cpp's jr_look_m counts it)
JR_API Hh jr_look(void *r, Hh kept, int *fault) { *fault = 0; try { Hh x = (Hh)R(r)->look_kept((jr::Obj)kept); if (R(r)->look_faults() > 0) *fault = 2; return x; } catch (...) { *fault = 1; return 0; } }
// a native caller's asks: the id's text into buf, its length (-2 a fault)
static int jr_put(const std::string &s, char *buf, int n) { int m = (int)s.size(); if (n > 0) memcpy(buf, s.data(), (size_t)(m < n ? m : n)); return m; }
JR_API int jr_fid_n(void *r, const char *frame, char *buf, int n) { try { return jr_put(R(r)->fid_n(frame), buf, n); } catch (...) { return -2; } }
JR_API int jr_did_n(void *r, Hh d, Hh rr, char *buf, int n) { try { return jr_put(R(r)->did_n((jr::Obj)d, (jr::Obj)rr), buf, n); } catch (...) { return -2; } }
JR_API int jr_uid_n(void *r, Hh o, Hh pairs, char *buf, int n) { try { return jr_put(R(r)->uid_n((jr::Obj)o, (jr::Obj)pairs), buf, n); } catch (...) { return -2; } }
JR_API int jr_sid_n(void *r, Hh sk, Hh rr, Hh pairs, char *buf, int n) { try { return jr_put(R(r)->sid_n((jr::Obj)sk, (jr::Obj)rr, (jr::Obj)pairs), buf, n); } catch (...) { return -2; } }
JR_API int jr_count(void *r, int which) { return (int)(which == 0 ? R(r)->asks : R(r)->looks); }
// (part B) THE ELEVEN OFFLINE (jstore.py THE ELEVEN, wrap_texts): fn a jr::Text, a0 and a1 its arguments as the readers' call
// gives them, g grouped_names' text in the inputs' setting's place (null: the inputs'). The answer as the readers' function
// makes it: a text; tba_joinText's [said, whole]; tba_sideWho's and tba_pluralWho's Bool as 1 or 0. *how 0 answered; 1 not
// asked, an argument the copy does not take (no text where one is read or compared, no list, a key that is not [text,
// text, whole number], a count that is no whole number); 2 a fault. An item of a join is taken as its Std.string, as the
// readers' join and + take it
JR_API Hh jr_text(void *r, void *host, int fn, Hh a0, Hh a1, const char *g, int *how)
{
    jr::Reads &x = *R(r); jr::Host &H = *(jr::Host *)host; *how = 0;
    std::string gs; const std::string *gp = g ? &(gs = g) : nullptr;
    auto tx = [&](Hh v, std::string &out) { return H.kind((jr::Obj)v) == jr::V_TEXT && H.text_of((jr::Obj)v, out); };
    auto items = [&](Hh l, std::vector<std::string> &out) {
        if (H.kind((jr::Obj)l) != jr::V_LIST) return false;
        for (int i = 0, n = H.length((jr::Obj)l); i < n; i++) { out.emplace_back(); H.string_of(H.item((jr::Obj)l, i), out.back()); }
        return true;
    };
    try {
        std::string s, t; std::vector<std::string> v;
        switch (fn) {
        case jr::X_POPNAME: if (!tx(a0, s)) break; return (Hh)H.text(x.pop_name(s));
        case jr::X_WORDSPOKEN: if (!tx(a0, s)) break; return (Hh)H.text(x.word_spoken(s));
        case jr::X_POPSAY: if (!tx(a0, s) || !tx(a1, t)) break; return (Hh)H.text(x.pop_say(s, t));
        case jr::X_JOINTEXT: {
            if (!items(a0, v)) break;
            x.join_text(v, s, t, gp); jr::Obj two[2] = {H.text(s), H.text(t)}; return (Hh)H.list(two, 2);
        }
        case jr::X_SIDEWHO: if (!tx(a0, s)) break; return (Hh)H.whole(x.side_who(s) ? 1 : 0);
        case jr::X_PLURALWHO: if (!tx(a0, s)) break; return (Hh)H.whole(x.plural_who(s) ? 1 : 0);
        case jr::X_ANDJOIN: if (!items(a0, v)) break; return (Hh)H.text(x.and_join(v));
        case jr::X_NAMESJOIN: if (!items(a0, v)) break; return (Hh)H.text(x.names_join(v, gp));
        case jr::X_CAPFIRST: if (H.kind((jr::Obj)a0) == jr::V_NULL) return (Hh)H.text(""); if (!tx(a0, s)) break; return (Hh)H.text(x.cap_first(s));
        case jr::X_POPITEMS: {
            if (H.kind((jr::Obj)a0) != jr::V_LIST) break;
            std::vector<jr::Reads::PopKey> ks; bool ok = true;
            for (int i = 0, n = H.length((jr::Obj)a0); i < n && ok; i++) {
                jr::Obj k = H.item((jr::Obj)a0, i); jr::Reads::PopKey pk;
                ok = H.kind(k) == jr::V_LIST && H.length(k) >= 3 && tx((Hh)H.item(k, 0), pk.name) && tx((Hh)H.item(k, 1), pk.d) && H.whole_of(H.item(k, 2), pk.n);
                if (ok) ks.push_back(pk);
            }
            if (!ok) break;
            return (Hh)H.text(x.pop_items(ks));
        }
        case jr::X_SRCTIMES: { int32_t n = 0; if (!tx(a0, s) || !H.whole_of((jr::Obj)a1, n)) break; return (Hh)H.text(x.src_times(s, n)); }
        default: break;
        }
        *how = 1; return 0;
    } catch (...) { *how = 2; return 0; }
}
// the pins offline: a function's text as the dll's scanner takes it (its length, -1 none), and the pin file's lines
JR_API int jr_fn_text(const char *src, const char *name, char *buf, int n) { std::string t; if (!jr::fn_text(src, strlen(src), name, t)) return -1; return jr_put(t, buf, n); }
// the dll's guard over reader files run in order (each its name, its text, and whether its run answered "tba ok": ok null,
// every one did), as load_readers keeps their hashes and jr_ready compares them: -1 every pin loaded with its pinned text,
// else the length of the words why not (reads_test's guard cases)
JR_API int jr_guard(const char *const *files, const char *const *texts, const int *ok, int n, char *buf, int cap)
{
    std::unordered_map<std::string, uint64_t> got; std::string why;
    for (int i = 0; i < n; i++) {
        if (!ok || ok[i]) jr::pin_scan(files[i], texts[i], strlen(texts[i]), got);
        else jr::pin_fail(files[i], texts[i], strlen(texts[i]), got);
    }
    return jr::pins_ok(got, why) ? -1 : jr_put(why, buf, cap);
}
JR_API int jr_pins_n() { return (int)(sizeof jr::pins / sizeof jr::pins[0]); }
JR_API const char *jr_pin(int i, int part, uint64_t *hash) { const jr::Pin &p = jr::pins[i]; *hash = p.hash; return part == 0 ? p.file : p.name; }
#endif
