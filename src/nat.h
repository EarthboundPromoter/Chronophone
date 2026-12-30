// nat.h - a native family's fields, and what a family's own file reads of pump.cpp (2026-12-24, the owner: the pump is
// plumbing; a family that needs the game's objects has its entries in a file of its own, jcompose_game.cpp the first).
// What the fields do at a lookup: pump.cpp nat_lookup, THE NATIVE FAMILIES.
#pragma once
#include "mod.h"
#include "jstore.h"
#include "jnat.h"
#include "jinputs.h"
#include "jreads.h"
#include "jstrikes.h"
#include <string>
#include <vector>
struct NatFamily {
    const char *name;      // its name in TBA_NATIVE
    const char *what;      // the log's and the pause row's words for it
    const char *readers;   // a name its readers define for the way back: present when they are loaded
    const char *flag;      // the readers' flag, true while the family is on (a search: the dll asked first at each call; a store: the readers' functions the apply leaves in place ask the dll)
    const char *entry;     // the readers' names for the dll's functions, each also its export, joined by spaces
    const char *tables;    // the readers' list of its tables (each a list of texts), handed over in that order; 0 none
    bool (*ready)(const std::vector<std::vector<int32_t>> &tabs);      // its native code made, given the tables; false: it cannot run
    const char *apply;     // (builder B) a function its readers define that puts the dll's functions in place of their own, or theirs back, given the switch; 0 none: the switch is read at each call
    const char *fault;     // what a fault leaves (the log's words)
    const char *needs;     // (the shared game reads, section 14.2 "Needs") the families that must be on at the same lookup, by name, joined by spaces, each listed earlier in nat_families; 0 none. One that is not turns this one off ("off: needs inputs")
    const char *asks;      // (perf/look-checks-native step 19, the strikes' review N10 and step 17's review S1: ONE RULE FOR A FAMILY THAT ASKS ANOTHER) the families whose native objects its native code calls into without needing them on, by name, joined by spaces, each listed earlier in nat_families; 0 none. nat_lookup records whether it may (nat_ask): itself on, each family it asks on, and its own check in place or none of theirs (a check of theirs without its own runs only the readers' copy, so their tables and stores stay in step with the readers'). Its calls go only while that holds; it stays on either way
};
// (A1's architecture review, "Not now", done with A2) a family's tables handed to its native code as each tables() takes them:
// the string ids flat, with each table's length (the four ready functions' one loop)
template <class F> bool nat_take_tables(F &fam, const std::vector<std::vector<int32_t>> &t)
{
    std::vector<int32_t> ids, lens;
    for (const auto &x : t) { ids.insert(ids.end(), x.begin(), x.end()); lens.push_back((int32_t)x.size()); }
    return fam.tables(ids.data(), lens.data(), (int)lens.size());
}
extern std::string nat_why;      // (a family's ready may say why it cannot run)
jr::Host &nat_host();             // the game, as the native families read it
value nat_list(const jt::Answer &a);
void jn_row(const char *kind, const std::string &text);      // (pump.cpp THE LOG'S ROWS MADE HERE)
void nat_fault(const NatFamily &f);
int32_t jt_whole(value v, bool *ok);      // every number the dll reads from a script value (A NUMBER FROM THE READERS)
int jt_gen(value list);                   // which of the store's lists a readers' list is: 0 the current battle's, 1 the last one's, -1 neither
// the store and the families' native objects, null until made
extern jt::Store *jt_s; extern ji::Inputs *ji_s; extern jr::Reads *jr_r; extern js::Strikes *js_s;
// the families with files of their own (nat_families, pump.cpp)
extern const NatFamily jc_family;      // jcompose_game.cpp
extern const NatFamily jd_family;      // jdeliver_game.cpp
bool jc_use_action(int32_t stamp);       // (the composer's word on a record: a skill use's own action)
