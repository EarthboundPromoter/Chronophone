// jcompose.h - the one composer in the dll (2026-12-24, the owner: "Ideally we just switch everything over to C++ and forget
// the script existed at all"; dev\RULINGS.md, "Newest"). It took the place of src\readers\journal_compose.hx, whose rules it
// carries: it reads the journal's records and makes every battle line it has a rule for, by step.
//
// WHEN A STEP IS COMPOSED
// - a use's line (its skill record and its type 0 record) at once, when the records before it are composed;
// - a use's numbers when the strikes say its records are complete (said()), or its step is done;
// - everything else of a step (effects, resists, free turns, stat words) when no timer it waits on is left, or at a fallback
//   end: the use's finish, a newer root's step, the battle's end.
// EACH RECORD IS CLAIMED ONCE, by the line that says it (R::claim, the rule's name) or a named silence ("silent:<name>"); a
// second claim is a failure row ("jn_cl - | twice:..."), never a second line. dev\proof\record_map.txt names every rule.
//
// THE HAND-IN: the families and the old look still hand lines to the queue. hand() says of each what becomes of it: taken as
// the composer's (the life and picture families' lines), left out (its facts said from records already), or kept as before
// and flagged (jc_old).
//
// What it reads: the record store (jstore.h), the records' inputs, cards and polls (jinputs.h), a record's use (jstrikes.h),
// the wording functions (jreads.h). A record's own words (who, name, landed, a stack's picture, its anchor) are taken once,
// at take(). It reads no game object, so the same source builds into lime.dll and the test library.
#pragma once
#include "jstore.h"
#include "jnat.h"
#include "jinputs.h"
#include "jreads.h"
#include "jstrikes.h"
#include <deque>
#include <map>

namespace jc {

class Composer {
public:
    Composer(jt::Store &s, ji::Inputs &i, jr::Reads &r, js::Strikes &k);
    // the readers' tables, in this order: the pictures' words (key,
    // words, root); the attribute strings and the game's words (pairs); the strikes' two lists of waited causes (hits, others)
    enum { T_PIC, T_ATTR, T_HITW, T_OTHERW, T_N };
    bool tables(const int32_t *ids, const int32_t *lens, int ntab);

    // a battle's table begun afresh when bn is not the one it has
    void battle(int32_t bn);
    // the store's records not taken yet, from place taken(): each given with its words (take), a timer with none
    int32_t taken() const { return (int32_t)recs.size(); }
    void take(const std::string &who, const std::string &name, bool landed, const std::string &pic, int32_t anchor);
    // the records taken since the last look, in record order; after it, waiting() is the timers waited for
    void intake();
    void waiting(jt::Answer &out) const { for (const Wait &w : waits) out.num(w.stamp); }
    void fired(int32_t stamp);
    // one strike's records, as the strikes decided them: complete, and drawn as one (its display event "js" and the first)
    void said(const int32_t *stamps, int n);
    // the look: what is ready composed, into out (the items below)
    void run(bool drawn, bool strikes_on, bool ending, jt::Answer &out);

    // WHAT NO RECORD CARRIES (jstates.h): the units no longer stunned, the sleep timers risen (unit, level), the enemies in
    // another form, by their ids; said at the next run's end. detail: the speech detail (states at 2 and up)
    void news(const std::vector<std::string> &awake, const std::vector<std::pair<std::string, int>> &sleepy, const std::vector<std::string> &forms, int detail);
    // the turn order's report: who moved ("" no one unit), its places before and after; level 1 the new place, 2 how far
    std::string order(const std::string &id, int was, int now, bool stunned, int level) const;
    bool use_action(int32_t stamp) { R *r = find(stamp); return r && r->k == K_ACTION && r->ty == 0; }
    void told(const std::string &text) { news_.push_back(text); }      // (a line for the next run's end: the report, when no turn line takes it)
    // the units given a free turn, and those whose turn progress a skill changed, since the last ask (the turn order's report needs both)
    void turns(std::vector<std::string> &freed, std::vector<std::string> &moved) { freed.swap(freed_); moved.swap(progress_); freed_.clear(); progress_.clear(); }

    // the pictures family's decisions of a look: each its records, whether it is a unit's, its events' reasons ("" said)
    struct Pic { std::vector<int32_t> recs; bool unit; std::vector<std::string> why; };
    void quiet(const std::vector<Pic> &ds, jt::Answer &out);

    // THE HAND-IN: one line another part made
    struct Line { std::string fam, kind, text; int32_t ma, mi; bool meta, has_recs; std::vector<int32_t> recs; };
    void hand(const std::vector<Line> &ls, bool drawn, bool strikes_on, bool dev, jt::Answer &out);

    // THE ANSWER'S ITEMS, each begun by its sort:
    //   I_ROW, the row's kind, its text: a play log row;
    //   I_LINE, ma, mi, kind, rule, text, its full text ("" the same: his ruling of 2026-12-24, the short form live, the
    //   full one in the log, and live when his setting asks), the count of its events and each, the count of its claims and each: a line;
    //   I_KEEP, the line's place in hand()'s list, 1 the composer's own now or 0 as before, the rule, the claims' count and each;
    //   I_DROP, the line's place;
    //   I_JOIN, the line's place, the place of the line it is joined into, the joined text;
    //   I_PASS, the line's place: the composer's own line (family "c"), handed on as it is.
    enum { I_ROW = 0, I_LINE, I_KEEP, I_DROP, I_JOIN, I_PASS };
    std::string health(bool on) const;      // the composer's part of jn_health

private:
    typedef std::string Str;
    typedef std::vector<Str> Strs;
    enum Kind { K_OTHER = 0, K_SKILL, K_FINISH, K_TURNSTART, K_TURNEND, K_ACTION, K_INVALIDATE, K_FXADD, K_FXREMOVE, K_FXCLEAR,
                K_RESADD, K_RESREMOVE, K_STADD, K_STREMOVE, K_WORD, K_WORDFALL, K_TIMER, K_NUM, K_MP, K_HP, K_SWAP, K_SHIFT, K_BUFF,
                K_INTERRUPT, K_BLEED, K_SLEEP, K_WAKE, K_PIC, K_PICATLAS, K_PICSPRITE, K_MEMADD, K_MEMREMOVE, K_DEATHCALL, K_POP, K_BANNER, K_SILENT };
    // a whole number, or none (a script's null)
    struct Num { bool has = false; int32_t v = 0; Num() {} Num(int32_t x) : has(true), v(x) {} bool is(const Num &o) const { return has == o.has && (!has || v == o.v); } };
    struct R {      // a record: its place in the store, its words, and what the composer has made of it
        int32_t at = 0, stamp = 0, frame = 0, parent = 0, root = 0, inv = 0, cause = 0; Kind k = K_OTHER; int ty = -1; uint8_t dmg = 0;
        bool silent_kind = false, resisted = false, landed = false;
        Str who, name, pic; int32_t anchor = 0;
        Str claim;                    // the rule or silence that has it, "" none
        std::vector<R *> with;        // the records folded into it (a picture's sprite, a number's MP change)
        bool renews = false, held = false;          // a remove its add's renewal says
        bool left = false;            // left to another part's line
        bool old_claim = false;       // claimed by a line said as before
        Num res_was;                  // the unit's Resist before this record
        Num fx_left;                  // the stacks this remove leaves
        R *brk = nullptr;             // the loss this block ends in
        R *tw = nullptr; bool tw_none = false;      // a turn's word: its add
        int32_t use = 0;              // its use's record, 0 not asked
        int32_t js = 0;               // its strike's first record, 0 none decided
        const char *lead = nullptr;   // what the hit does to its unit's health: "critical", "downed", "no longer critical"
        bool fell = false;            // it takes its unit to nothing, and the unit dies there: no lead, its death's line says it
        int pair = -1; bool on = false, loose = false;      // a bond's add or remove: its pair, whether the add stands, whether it gives no pair (an effect like any other)
        Strs ids; Str to;             // a shift's unit and the place it goes to
        int stars = 0;                // the stars a Stun hit gives its unit, when more than it had
    };
    typedef std::vector<R *> Rs;
    struct Wait { int32_t stamp, use; bool hit; Str cls; };
    struct Use { int32_t st = 0; Kind k = K_OTHER; int32_t of = 0, root = 0; bool out = false; int waiting = 0; int32_t fb = -1; };
    struct Cause { bool waits = false, hit = false, game = false; Str cls, fn, words; };
    struct Held { R *sr, *a0; Str words, reason; };
    struct Hit { Str id, type; int32_t v = 0; bool crit = false; Str src; bool sg = false; R *r = nullptr; Str tk, mk; bool has_mk = false; Str src0, cost; };
    struct Fall { Str id; int32_t stamp, use; };
    // a unit's health as its hits will leave it (life(), blow()): its HP as last recorded, and the hits not landed yet
    struct Blow { double v; int32_t land; };      // (land: the frame its delay ends at, the latest it lands, but for a few frames)
    struct Life { Str id; bool has = false; double hp = 0, mx = 0; std::vector<Blow> hits, stuns; };
    struct Led { Str id, what; int32_t frame, until; };      // what a hit's line said of its unit ("dies": it will, said by its death's line): the old look's line of it is left out
    struct Chan { Str id, name; int32_t stamp, turns, starts; };      // a channel: its unit, its effect's record, its turns and the turns begun since
    struct Swap { int32_t parent; Str p0, p1; Strs ids; };
    struct Moved { Str id, now, was; };
    struct Fx { Str key, id; Num n; };
    // a bond: an effect one unit keeps on another (its name, the verb a line says it by, its cause, the bond it rides with)
    struct Bond { const char *name, *verb, *why, *rides; };
    struct Pair { const Bond *b; Str a, o; int stand = 0, n = 0; bool told = false; int32_t use = 0, cleared = 0; };      // (stand: the effects standing; told: the last line said it stands; n: the count it said)
    struct BLine { const Bond *b; Str a, cs; int end; Strs os; int n; Rs recs; Str with; bool use; };      // (end: 0 begun, 1 ended, 2 its count)
    struct Said { int32_t use; Strs ids; Str text; int32_t frame = 0; };
    typedef std::vector<std::pair<Str, int32_t>> Counts;
    struct Grp { Str oc, nm, cs; Strs ids; Rs recs; std::vector<int32_t> cnt; Str sw, fw; };      // (fw: what its record says after the effect's name, jwords.cpp effect)
    struct Cnt { Str id, nm; Num n; Rs recs; Str sw; };
    typedef std::vector<jr::Reads::PopKey> Keys;

    jt::Store &S; ji::Inputs &I; jr::Reads &W; js::Strikes &J;
    bool ready = false;
    std::unordered_map<int32_t, Kind> kinds; std::vector<int32_t> silent_ids;
    std::unordered_map<Str, std::pair<Str, Str>> pics; std::unordered_map<Str, Str> attr; Strs hitw, otherw;
    std::unordered_map<int32_t, Cause> causes;

    // the battle's
    int32_t bn = INT32_MIN; int32_t cur = 0, step_root = 0;
    std::deque<R> recs; std::map<int32_t, Use> uses; std::vector<Wait> waits;
    Rs pend, wd, blanks; std::vector<Held> defer; std::vector<int32_t> fin; std::vector<Fall> dead, downs; std::vector<Swap> swaps; std::vector<Moved> moved;
    std::vector<Life> lives; std::vector<Led> led; std::vector<std::pair<R *, Str>> hsay; std::vector<Chan> chans;
    std::vector<Pair> pairs; std::vector<Fx> fx; std::unordered_map<Str, bool> fx_no, fx_gone; std::vector<std::pair<Str, Num>> resist; std::deque<Said> sl; Strs arr;
    int32_t stand_sv = INT32_MIN; Strs stand[2];
    int32_t n_out = 0, n_recs = 0, n_twice = 0, n_sil = 0, n_old = 0, n_mute = 0, n_adopt = 0; Counts c_rule, c_mute, c_old, c_fb;

    Strs news_, freed_, progress_;

    // the call's
    jt::Answer *O = nullptr; bool drawn_ = true, js_on = false, ending_ = false;

    const Cause &cause(int32_t id);
    const Cause &cause(const R *r) { return cause(r->cause); }
    R *find(int32_t stamp) { int32_t a = stamp > 0 ? S.find(stamp) : -1; return a < 0 || a >= (int32_t)recs.size() ? nullptr : &recs[(size_t)a]; }
    R *parent(const R *r) { return r->parent ? find(r->parent) : nullptr; }
    template <class F> void kids(const R *r, F f) { S.kids(r->at, [&](int32_t k) { if (k < (int32_t)recs.size()) f(&recs[(size_t)k]); }); }
    Use &use(R *r);
    int32_t step(R *r) { return use(r).st; }
    static bool is_step(const Use &u) { return u.k == K_SKILL || u.k == K_FINISH || u.k == K_TURNSTART || u.k == K_TURNEND; }
    R *use_rec(const Use &u) { return u.k == K_SKILL ? find(u.st) : (u.k == K_FINISH ? find(u.of) : nullptr); }

    // the record table: what a record says ("" none)
    Str in(const R *r, const char *k) const;
    Num in_num(const R *r, const char *k) const;
    Str card(const Str &id, const char *k) const;
    Str uid(const R *r) const;
    Str name_of(const Str &id) const;
    Str who(const R *r) const;
    Str f0(const R *r) const;
    static Str act_name(const R *r);
    Str pos(const Str &id) const;
    int32_t place(const Str &id) const;
    Strs by_place(const Strs &ids) const;
    void shift(R *r);
    const Strs &standing(int side);
    const Str *grouped() const;
    Str names_w(const Strs &ns);
    Str who_w(const Strs &ids);
    Str join(const Strs &ids) { return W.cap_first(who_w(ids)); }
    bool plural(const Strs &ids, const Str &w);
    Str arrival(R *r, const Str &id, const Rs &rs);
    Str cause_name(R *r);
    Str cause_w(R *r, const Str &skn);
    Str int_cause(R *r, const Str &skn);
    bool nq_direct(const R *r) const { Str f = f0(r); return !f.empty() && f != "timegame.Character.addDamage"; }
    bool stat_of(const R *r, Str &name, Str &dir);
    void pic_say(const Str &p, Str &say, Str &root) const;
    bool said_on(int32_t use, const Str &id, const Str &w) const;
    R *anchor(R *w);
    R *turn_word(R *w);
    Str turn_unit(R *w);
    Str word_said(const R *w);
    R *word_owner(R *w);
    static const Bond *bond_of(const Str &n);
    static bool bond(const Str &n) { return bond_of(n) != nullptr; }
    void bond_count(R *r);
    std::vector<BLine> bond_lines(int32_t u, const Rs &rs, const Str &skn, std::vector<Held> &held);
    Str bond_text(const BLine &l);
    std::vector<BLine> b_hold; void bond_put(const BLine &l); void bond_flush();      // (the bonds of steps next to each other, one giver's on one line: three casts of one trait)
    bool held_waits(const Held &d);
    static bool bond_says(const Str &tx);
    bool is_side(const R *r) const;
    static Str stack_name(const R *r, const Str &p);
    Str stack_name(const R *r) const { return stack_name(r, in(r, "p")); }
    bool dummy(const R *r) const;
    static bool is_life(const R *r) { return r->k == K_MEMADD || r->k == K_MEMREMOVE || r->k == K_DEATHCALL || r->ty == 2 || r->ty == 3 || r->ty == 4 || r->ty == 6; }
    bool is_num(const R *r) const { return r->ty == 1 || r->ty == 7 || (r->k == K_NUM && nq_direct(r)); }
    bool is_outcome(const R *r) const;
    bool elsewhere(const R *r);

    // the claims
    static Rs expand(const Rs &rs);
    std::vector<int32_t> claim(const Rs &rs, const Str &rule);
    void silence(const Rs &rs, const char *name);
    void silence(R *r, const char *name) { Rs v(1, r); silence(v, name); }
    void lead_said(const Str &id, const Str &what);
    void row(const char *kind, const Str &text) { O->num(I_ROW); O->text() = kind; O->text() = text; }
    void say(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full = Str());
    void line(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full, const std::vector<int32_t> &cl);
    // a turn's end being gathered: its step, its unit, and that unit's parts (t_join: the line being said may be one)
    struct TPart { int ord = 0; Str tail, full, rule, kind; Rs rs; Strs ev; std::vector<int32_t> cl; };
    std::vector<TPart> t_parts; int32_t t_use = 0; Str t_unit; bool t_join = false;
    bool turn_part(const Str &text, const Rs &rs, const char *rule, const char *kind, const Strs &ev, const Str &full, const std::vector<int32_t> &cl);
    void turn_say();
    static void count(Counts &c, const Str &k);

    // the rules
    Str reason(R *sr);
    void use_lines(const Rs &sks);
    static bool leads(const Str &reason) { return reason == "Spell Refraction"; }      // (a reason that goes first: his ruling of 2026-12-24)
    static Str use_text(const Str &who, const Str &words, const Str &reason, const char *sep = ": ");
    void hp_say(); Str banner(R *r);
    template <class Q> void moves(const Rs &rs, const Str &act, Q q);
    bool popup_said(R *w); Str word_unit(R *w); bool named(const Str &id, const Str &w) const; Chan *chan_of(const R *r);
    double in_real(const R *r, const char *k, double none) const;
    Life &life(const Str &id);
    void blow(R *r);
    void landed_hp(R *r);
    static double left(const Life &l, int32_t frame, int32_t by = INT32_MAX);
    int32_t frame_now() const { return recs.empty() ? 0 : recs.back().frame; }
    bool led_line(const Str &tx, const char *kind, Str &rest);
    Hit hit(R *r, const Str &skn, const Str &use_cls);
    bool src_named(const Hit &h) const;
    Str cost(const Hit &h, const Str &skn, const Str &actor);
    enum { P_OWN = 0, P_EXTRA, P_LEAD, P_MOVED }; struct Part { const Hit *h = nullptr; int kind = P_OWN; Str name, words; int main = -1; };
    Str lead_of(const std::vector<const Part *> &g, const Str &id, const Str &ty);
    Part part(const Hit &h, const Str &skn);
    void damage(const std::vector<Hit> &hits, const Rs &blocks, const Str &skn, const Str &actor, const Strs &ev);
    // a line's order key (jdeliver.cpp Queue::less_key, but the turn it came), the attacker's own damage lines held until the
    // hits that caused them are said, and those hits, each with the key its line comes to (damage)
    struct Key { int32_t ma, mi; Key(int32_t a, int32_t i) : ma(a), mi(i) {}
        bool operator<(const Key &o) const { if (ma != o.ma) return ma < o.ma; bool h = mi < ma, oh = o.mi < o.ma; int32_t m = h ? ma : mi, om = oh ? o.ma : o.mi; return m != om ? m < om : h != oh ? oh : mi < o.mi; } };
    struct Back { Str text, full; Rs rs; bool claimed; }; struct Pull { R *r; Key to; };
    std::vector<Back> backs; std::vector<Pull> pulls;
    static Str words_of(const std::vector<const Part *> &g, const Str &id, const Str &ty);
    Str amount(const std::vector<Part> &ps, const std::vector<const Part *> &g, const Str &id, const Str &ty, bool full, bool words, Str *shared);
    void numbers(int32_t u, const Rs &rs);
    void number_blocks(const Rs &blocks, const Strs &ev);
    static bool is_block(const R *r) { return r->ty == 7 && r->dmg != jt::D_IMMUNE && r->dmg != jt::D_NULLIFIED; }
    void pair_blocks(const Rs &blocks);
    struct HeldLoss { R *r; int32_t use; }; std::vector<HeldLoss> hloss;
    Str mover(const R *y) const; bool gift(const R *x, const Str &by); bool move_to(R *x, R *y);
    bool move_waits(R *x, const Rs &rs, const Use &us, const Str &skn);
    R *break_of(R *b, const Str &sn, const Rs &used, bool own);
    R *invalidate_of(R *x);
    void state(int32_t u, const Rs &rs);
    bool died_before(const Str &id, const R *r, int32_t u) const;
    static R *resist_last(const Rs &rs, const Str &id, const Composer &c, R *&first);
    bool resist_same(const Rs &rs, const Str &id) const;
    void fx_count(R *r);
    int32_t fx_left(const Rs &rs, const Str &id, const Str &nm) const;
    void held_say(const Held &d);
    void held_uses(int32_t u);
    void held_at(int32_t ma);

    // the schedule
    void wait_for(R *timer);
    bool waits_on(const Use &u, const R *r);
    Str fallback(const Use &u);
    bool done(const Use &u, const R *r) { return !waits_on(u, r) || !fallback(u).empty(); }
    void fb_count(Use &u, const R *r, const char *what);

    // the hand-in
    bool all_said(const Rs &rs) const;
    Rs adopted(const Rs &rs, const Str &fam);
    bool side_of(const Rs &rs) const;
    Str merge(const Str &a, const Str &b);
    bool mutes(const Line &l, Str &rest);
    bool says(const R *r, const Str &tx);
    bool bond_rec(const R *r) const { return (r->k == K_FXADD || r->k == K_FXREMOVE) && !r->loose && bond(r->name); }
    bool stat_line(const Str &tx) const;
    bool holds(const Str &tx);
    bool holds_pic(const Str &tx);
    bool holds_word(const Str &tx);
};

}  // namespace jc
