// jsync.h - the look's name walks in the dll (perf/sync-native, 2026-12-22; dev\PLAN_stage6.md section 17), the look family.
//
// His recording of 2026-12-22 (TimeBreak\profiles\2026-12-22_120307_report4.md) put the look (sync.hx tba_sync, called at
// pump.cpp's root_sync) at 47.7 s of a 368 s battle. Every sample of Unlocks._initSave, Unlocks.isCharacterUnlockedString,
// Skill.getClassName and Character.characterDefinition under it sits inside the readers' own skill.get_name() calls
// (2,671 ms inclusive, the largest game callee: TimeBreak\experiments\sync_native_2026-12-22\look_callees.txt). The game's
// get_name builds the unit's whole definition and its class name each call (decomp timegame.Skill.get_name L878), and the
// look asks the same skills' names several times a frame.
//
// So the readers' walks that ask names, and the fighters' list the look's checks walk, are here, each answering exactly as
// its scripted copy does (battle.hx tba_fighters0, tba_fxList0, tba_fxDurLists0; floating.hx tba_icNamesOf0, tba_icNames0),
// reading the game only through the reads host (jreads.h Host), and a skill's name is asked of the game once a look: the
// answer kept, by the skill, from the look's start to its end (begin, end: pump.cpp around root_sync). Within one call of
// tba_sync the game does not run (the pump runs between the game's frames, and the readers only read), so a name kept there
// is the name the game would give. Outside a look nothing is kept and every name is asked.
//
// Each walk answers false when what it is given is not what its scripted copy reads without a throw (no battle, a list that
// is not a list, a skill that is no object); the caller then runs the scripted copy (pump.cpp sy_own_call), which answers or
// throws as before. A release compiles none of it: there the scripted copies are the look's.
//
// (perf/look-checks-native, 2026-12-23; his ruling bb31b81: performance and the move to C++ come first; dev\PLAN_stage6.md
// section 20) The look's checks follow, each native in this family, first the pictures' fallback (pics_quiet). A check
// answers what its scripted copy would do at a look from the game and the readers' own state, handed in; where it cannot
// answer, or the answer is a change, the scripted copy runs as before.
#pragma once
#include "jreads.h"
#include <string>
#include <vector>
#include <unordered_map>

namespace sy {

using jr::Obj;
using jr::Host;

class Look {
public:
    explicit Look(Host &h);
    // a look begins (the names kept from here) and ends (none kept, none asked of the memo)
    void begin();
    void end();
    bool in_look() const { return look_; }
    // the readers' functions; each true with the answer list (a new list, which the readers own from then on), false: no
    // answer, the scripted copy answers that call
    bool fighters(Obj b, Obj &out);                          // tba_fighters(b)
    bool fx_list(Obj fx, Obj &out);                          // tba_fxList(fx)
    bool ic_names_of(Obj c, Obj fx, Obj recs, Obj &out);     // tba_icNamesOf(c, fx, recs)
    bool ic_names(Obj c, Obj &out);                          // tba_icNames(c)
    // tba_lkSame(b): true when the battle's units, their sides, places and names are as the last call left them (kept anew
    // when not), so what the look works out from them alone is worked out again only at a change
    bool same(Obj b, Obj &out);
    uint64_t names = 0, kept = 0;      // names asked, and of them kept from earlier in the same look

private:
    Host &H;
    bool look_ = false;
    int k_sk, k_nm;      // the look's names: the skills and the answers of their get_name, place for place
    int k_ru;            // the last roster: its units, each with its place and name in ru_
    std::vector<std::pair<int32_t, std::string>> ru_;
    int k_a, k_b, k_in;  // the kept lists answers are built in: a (fighters, fxList, the outer list of fxDurLists), b (icNamesOf), in (an inner list)
    std::string t1_, t2_, t3_, n1_, n2_;
    std::vector<std::string> v_ic, v_recs;      // (names as texts)
    bool name_of(Obj skill, Obj &out);       // skill.get_name() (false: the name gives no function, where the scripted copy throws)
    Obj as_text(Obj v);                      // Std.string(v): v itself when a text
    void str_of(Obj v, std::string &out);    // Std.string(v) as its text
    bool fx_list_in(Obj fx, int k, std::vector<std::string> *vs = nullptr);      // tba_fxList's walk into kept list k (k < 0: none), and its names into vs
    // tba_icNamesOf's walk: its names into r, and into kept list k as the copy answers them (k < 0: none); the records'
    // names the readers' list recs, or recv their texts in its place
    bool ic_walk(Obj c, Obj fx, Obj recs, const std::vector<std::string> *recv, int k, std::vector<std::string> &r);
    bool has_text(Obj l, Obj v, const std::string &t);      // l.indexOf(t) >= 0, l the readers' list of names (v: t's own value, the same object fast)
    bool teams(Obj b, Obj &t1, Obj &t2);     // b.team1 and b.team2, each a list (false: tba_fighters0 would throw or answer other)
    bool fighter(Obj c);                     // c != null && !c.isDummy (tba_fighters0's test)
};

}  // namespace sy
