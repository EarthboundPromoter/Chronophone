// jstates.h - what a battle's units and its turn order look like now, kept between looks, and what changed (2026-12-24, "old
// path off"). The few facts no journal record carries: a stun that ran out, a sleep timer that rose, an enemy that changed
// form, the turn order's moves. The checks of review.hx and describe.hx that said them ran in script; here the dll keeps the
// state and reads the game once at a look. It says nothing itself: the changes are handed to jcompose_game.cpp, which words
// them with the composer's names.
#pragma once
#include "jreads.h"
#include <string>
#include <vector>

namespace jz {

using jr::Obj;
using jr::Host;

class States {
public:
    explicit States(Host &h);
    // THE TURN ORDER'S REPORT: who moved (null: the order changed and no one unit explains it), its place before and after
    // (from 0), whether a stun held it back, and whether a new turn began at this look
    struct Move { bool any = false, stunned = false, new_turn = false; Obj who = 0; int was = 0, now = 0; };
    // a look at battle b: the changes since the last, in these lists (units in party order); a new battle or a battle over
    // starts afresh, with nothing changed
    void look(Obj b);
    std::vector<Obj> awake;                          // stunned no longer
    std::vector<std::pair<Obj, int>> sleepy;         // a sleep timer's rise: the level drawn, 1 to 3
    std::vector<Obj> forms;                          // an enemy drawn in another form
    Move move;
    // what the records say that a turn-order report needs: a free turn given (put in at the head, no move), a unit whose
    // turn progress a skill changed (tried first as the one who moved)
    void free_turn(Obj c) { if (c) H.keep_push(k_free, c); }
    void progress(Obj c) { if (c && index(k_cause, c) < 0) H.keep_push(k_cause, c); }

private:
    Host &H;
    struct Unit { bool stunned = false; int sleep = 0; std::string form; bool has_form = false; };
    std::vector<Unit> units;                         // (k_who's, place for place)
    int k_b, k_who, k_snap, k_mark, k_free, k_cause, k_join, k_word;      // kept lists: the battle; the units; the strip last seen, its last turn entry; free turns; causes; units new to the strip
    void clear();
    int index(int k, Obj v) const;
    void drop(int k, int at);
    bool is_false(Obj v) const { return H.kind(v) == jr::V_BOOL && !H.is_true(v); }
    bool shown(Obj s) const { return !is_false(H.get(s, jr::F_EXISTS)) && !is_false(H.get(s, jr::F_VISIBLE)); }
    bool stunned(Obj c) const;
    int sleep_level(Obj c) const;
    std::string form(Obj c);
    static bool form_quiet(const std::string &now);
    void strip(Obj b, std::vector<Obj> &out);
    void order(Obj b);
};

}  // namespace jz
