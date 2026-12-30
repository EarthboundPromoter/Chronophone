// jdeliver.h - DELIVERY: the one queue every battle line waits in (2026-12-24, "old path off"; it was journal.hx's block
// DELIVERY, whose rules dev\DELIVERY.md gives). The owner, 2026-12-11: "Compose at the record, drop in animation by
// animation." A line is ordered by its key, its first record's stamp (a state line tied to a cause: the cause's stamp
// first), and is said when every display event it waits for has happened and everything ahead of it has been said. Display
// events only delay; they never reorder, and nothing is discarded: at the hand-off, the turn line, the menu and the
// battle's end everything queued is said in order, shown or not, counted. No delay or window decides a drop; frames are
// for the measure.
//
// EACH USE SAID WHOLE (his ruling of 2026-12-14): "we always want to group skills to their downstream effects in serial
// output to maintain continuity for the player." A line's group is the outer use of its key record: the outermost skill
// record among it and its parents, with everything under it (jstore.h OUTER USE). A line under no skill, or with no record
// of its own, is its own group, begun at its key. The queue orders by group, then by key. A use is open until a later use's
// line is said; an open use's line queues in its group; a use passed is closed, its later lines their own groups. A line
// that sorts, by key alone, before one already said waits for no display event of its own (`now`). His exception, "unless
// something about timing of two simultaneous skills would change the outcomes" (tangled): where the later use acted on a
// unit, or its side, before a record of the earlier use on that unit or on its actor, the two are one group, by key.
//
// The queue holds no line itself: each is a number its caller gave it, and `out` gives back the numbers to say, in order.
// Its inputs (each line, and each look's `ops`) are play log rows, so dev\journal_test\deliver_test.py makes every drop of a
// recorded session again.
#pragma once
#include "jinputs.h"
#include "jstore.h"
#include <functional>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

namespace jd {

class Queue {
public:
    typedef std::string Str;
    typedef std::vector<Str> Strs;
    // is_use: whether a record (its stamp) is a skill use's own action, which acts on nobody
    Queue(jt::Store &s, ji::Inputs &i, std::function<bool(int32_t)> is_use) : S(s), I(i), use_action(is_use) {}
    // a line handed in. kind and fam its maker's words for it; ev the display events it waits for: "t<stamp>" a timer's end,
    // "df<stamp>" a death's fade begun, "dn<stamp><unit>" and "rv<stamp><unit>" a downing's pose and a revive's rise begun,
    // "js<stamp>" a strike's first number drawn, "s<stamp>" the line of the hit it hangs on composed. claims: the records the
    // composer says by it, for the proof ("" none)
    struct Line { int32_t id = 0, ma = 0, mi = 0; Str kind, fam, text, claims; Strs ev; };
    void at(int32_t bn, int32_t frame, bool log);      // each entry's battle number, frame, and whether rows are written
    void in(const Line &l);
    void handed(int n) { if (n > 0) op("i" + std::to_string(n)); }
    void fire(const Str &name);
    bool has(const Str &name) const { return fired_bn == bn && fired.count(name) != 0; }
    // each display event still waited for, asked of `ask`: whether it has happened
    void poll(const std::function<bool(const Str &)> &ask);
    void run();                                        // the head said while its events have all happened
    enum Why { BACKSTOP, TURN, MENU, END };
    void all(Why w);                                   // everything queued said in order
    void begin();                                      // a new battle: nothing said yet
    Str ops(bool &any);                                // the look's steps since the last ask, as its play log input writes them
    size_t size() const { return q.size(); }
    std::vector<int32_t> ids() const { std::vector<int32_t> r; for (const Item &x : q) r.push_back(x.id); return r; }
    std::vector<int32_t> out;                          // the lines to say, in order; the caller empties it
    std::vector<std::pair<Str, Str>> rows;             // play log rows, likewise
    Str health();                                      // the battle's counts, begun again
#ifdef JT_TEST
    void seq_for_test(int32_t n) { seq = n; }          // (a log that starts after the session's first line)
#endif

private:
    struct Item : Line { int32_t sq = 0, at = 0, g = 0, gu = 0; bool now = false; };      // sq its number; at the frame it came; g its group; gu its outer use, 0 none or passed
    struct Mark { bool any = false; Item x; void take(const Item &y) { any = true; x = y; } };
    struct Pair { int32_t a, b, from; Strs units, sides; };      // two uses (a began first): how far b's records are read, and what it had acted on by then
    struct Count { Str kind; int32_t n = 0, frames = 0, most = 0; };
    jt::Store &S; ji::Inputs &I; std::function<bool(int32_t)> use_action;
    int32_t bn = 0, frame = 0, fired_bn = -1, tab_bn = -1, seq = 0; bool log = false;
    std::vector<Item> q;
    Mark last, last_use, last_key;                     // the newest said in the queue's order; the newest said of an outer use; the newest by key alone
    std::unordered_map<Str, int32_t> fired;            // each display event and its frame
    std::vector<std::pair<Str, int32_t>> fresh;        // those since the last step written
    Strs steps;
    std::vector<std::pair<int32_t, int32_t>> joined;   // a use joined to an earlier one
    std::vector<Pair> pairs;
    int32_t n_in = 0, n_shown = 0, n_place = 0, n_back = 0, n_turn = 0, n_menu = 0, n_end = 0, n_late = 0, n_inord = 0; std::vector<Count> kinds;

    void op(const Str &s) { if (log) steps.push_back(s); }
    void fire_op();
    void battle_tab() { if (tab_bn != bn) { tab_bn = bn; joined.clear(); pairs.clear(); } }
    static bool less_key(const Item &a, const Item &b);
    static bool less(const Item &a, const Item &b) { return a.g < b.g || (a.g == b.g && less_key(a, b)); }
    static Str key(const Item &x) { return std::to_string(x.ma) + "." + std::to_string(x.mi) + "." + std::to_string(x.sq); }
    bool ready(const Item &x) const { for (const Str &v : x.ev) if (!has(v)) return false; return true; }
    int32_t group_of(int32_t use) const;
    bool acts(const jt::Rec &r) const;
    Str tangled(int32_t a, int32_t b, int32_t upto);
    void group(Item &x);
    void put(const Item &x);
    void drop(const Item &x, const char *how, int32_t &n);
    int32_t &count_of(Why w) { return w == BACKSTOP ? n_back : w == TURN ? n_turn : w == MENU ? n_menu : n_end; }
};

}  // namespace jd
