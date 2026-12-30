// jinputs.h - the replay inputs in the dll (perf stage 6, builder B; dev\PLAN_stage6.md section 7, dev\REPLAY_INPUTS.md).
//
// What journal.hx's REPLAY INPUTS block kept in the readers: each record's inputs (r.inp: tba_jrIn, tba_jrGet), the ids'
// cards (tba_jrCard, tba_jrCardOf), the polled facts (tba_jrPoll, tba_jrPolled), the look's inputs (tba_jrLookIn,
// tba_jrLooked) and the battle's settings mark, kept here instead, the inputs by their record's stamp. The five rows the
// replays read (jn_in, jn_id, jn_poll, jn_look, jn_set) are made here too, in the order and with the text the script
// made them. Values come in as texts, each the game's own Std.string of the value the readers gave (the host makes it: in
// the game pump.cpp, Std.string itself for anything but a String or an Int; offline dev\journal_test\jstore.py, the small
// evaluator's), and are kept cleaned as tba_jrClean cleans them. Nothing here reads the game, and the same source builds
// into lime.dll (dev, ride) and the test library (build.cmd test). A release compiles none of it.
//
// The battle is the readers' (journal.hx tba_jnBN): battle() is told when it changes, and the cards, the polls, the look
// and the settings mark (with the battle's settings) begin afresh, as tba_jrTab's table does. A record's inputs are kept by stamp, which no two
// records share, for the battle they were set in and the one after (a record of the battle before last is no longer read:
// its list is let go when the next one begins, journal.hx tba_jnBattle).
//
// Rows come back in a family's answer (jnat.h): for each row its kind (a store text: "jn_in" and the rest) and its text
// (a made text), in order. The readers add them to their rows (journal.hx tba_jrRowsIn).
#pragma once
#include <stdint.h>
#include <string>
#include <vector>
#include <unordered_map>
#include "jstore.h"
#include "jnat.h"

namespace ji {

// a value's text as tba_jrClean leaves it: "|" made "/", a tab or a newline a space. true when it changed anything
bool clean(std::string &s);

class Inputs {
public:
    explicit Inputs(jt::Store &s);
    // the readers' battle number: a different one begins the battle's cards, polls, look and settings mark afresh, and the
    // inputs set so far become the last battle's. Fresh (journal.hx loaded again, its table made afresh, its number set
    // back to 0) begins the cards, polls, look and settings mark afresh but keeps the inputs where they are: the records
    // from before the load are still held by the families that were not loaded again, and keep their r.inp on the
    // readers' side, so the battle the readers then find again (a new number) moves them to the last battle's, still read
    // (the merge review's finding 2). true when it began afresh
    bool battle(int32_t bn, bool fresh);
    int32_t battle_no() const { return bn; }
    // (perf stage 6, the shared game reads' part A1) how many times battle() has begun afresh: the reads family's tables
    // (jreads.h) begin afresh when it moves, exactly as the cards do
    uint32_t epoch() const { return epoch_; }

    // tba_jrIn(r, k, v): record stamp's input k, the value's cleaned text v (a key set again keeps its place)
    void in(int32_t stamp, const std::string &k, const std::string &v);
    // tba_jrGet(r, k): the text, or null
    const std::string *get(int32_t stamp, const std::string &k) const;
    // tba_jrCard(id, k, v): a card's field, the id's text; a change (or a new field) waits for the next jn_id row and counts
    // in sv. true when the id is new (the host's list of the battle's ids grows)
    bool card(const std::string &id, const std::string &k, const std::string &v);
    const std::string *card_of(const std::string &id, const std::string &k) const;
    // tba_jrCardFlush(): the cards changed since the last flush, one jn_id row an id, in the order the changes came (log:
    // tba_jrLog; off, the changes are let go with no row)
    void cards(bool log, jt::Answer &out);
    // tba_jrPoll(id, k, v): the polled fact, id and k as the readers' texts (the key is "id k"); a change counts in sv and,
    // with log, makes its jn_poll row
    void poll(const std::string &id, const std::string &k, const std::string &v, bool log, jt::Answer &out);
    const std::string *polled(const std::string &id, const std::string &k) const;
    // tba_jrLookIn(k, v), tba_jrLooked(); look(): after the take's cards, this look's jn_look row (newest: the stamp of the
    // newest record as its text, "0" none) when a composer took anything, and the look's inputs let go
    void look_in(const std::string &k, const std::string &v) { lk.push_back(k); lv.push_back(v); looked_ = true; }
    void looked() { looked_ = true; }
    bool look_due() const { return looked_; }      // (the look took inputs: look() writes its row)
    void look(bool log, const std::string &newest, jt::Answer &out);
    // the battle's settings row (journal.hx tba_jrSetRow, the first step of a battle's first hand-off, before any family's
    // work): due once a battle; set() marks it written, keeps the keys and the values' cleaned texts with the log on or off,
    // and, with log, makes the row from them. Handed again within the battle (journal.hx tba_jrSetAgain: a setting may have
    // changed), set() keeps the new in place of the old, and with log makes a later row, "again=1 | " and the settings, only
    // when they differ from the battle's last row (none made yet: the row as at the first)
    bool set_due() const { return !set_; }
    // (perf stage 6, step 5a) a card changed since the last flush, waiting for the next jn_id row (jskip.h: a hand-off with
    // one waiting owes the readers their tba_jrCardFlush)
    bool cards_due() const { return !pend.empty(); }
    void set(const std::vector<std::string> &keys, const std::vector<std::string> &vals, bool log, jt::Answer &out);
    // a setting as this battle's settings were last handed (its first hand-off, or the first after a settings push,
    // journal.hx tba_jrSetAgain; a tba_jrSets key, recorded in jn_set: dev\PLAN_stage6.md section 7, "Its settings"): its
    // value's cleaned text, as the row has it; null when no such key was handed this battle (the settings not yet handed,
    // the inputs family off, or a fault at the battle's first hand; a fault at a later hand leaves the earlier values). The
    // one way a native family reads a setting: at each call, never kept, since a push replaces the values within a battle.
    // A family with settings needs inputs, so a null for a key named in its row is its fault (nat_fault), not a hold-back
    const std::string *setting(const std::string &k) const;
    // tba_jrInRows(kept): one jn_in row for each of the hand-off's records that has an input, in the hand-off's order
    void in_rows(const int32_t *stamps, int n, jt::Answer &out);
    // the card and poll values changed this battle (the table's sv)
    int32_t sv() const { return sv_; }
    // the battle's card ids, in the order first carded (the table's ck)
    const std::vector<std::string> &ids() const { return card_ids; }

private:
    jt::Store &S;
    int32_t k_in, k_id, k_poll, k_look, k_set;      // the rows' kinds, as store texts
    int32_t bn = INT32_MIN;
    uint32_t epoch_ = 0;
    // the inputs: a record's keys and values as a chain of nodes, its first node by stamp; this battle's and the last's
    struct Node { int32_t key; int32_t next; std::string val; };
    struct Gen { std::unordered_map<int32_t, int32_t> first; std::vector<Node> nodes; void clear() { first.clear(); nodes.clear(); } };
    Gen gens[2]; int cur = 0;
    int32_t find(int32_t stamp, int &g) const;      // a record's first node and its generation (g), -1 none
    std::vector<std::string> keys; std::unordered_map<std::string, int32_t> key_ix;      // the inputs' keys, for the session
    int32_t key_of(const std::string &k);
    int32_t key_find(const std::string &k) const { auto f = key_ix.find(k); return f == key_ix.end() ? -1 : f->second; }
    // the cards: by id, each its fields in the order first set; the changes waiting for the next flush
    struct Card { std::vector<std::string> k, v; };
    std::vector<std::string> card_ids; std::vector<Card> cards_; std::unordered_map<std::string, int32_t> card_ix;
    struct Pend { int32_t card; std::string k, v; };
    std::vector<Pend> pend;
    std::vector<int32_t> pend_ids;      // (a flush's ids in the order first changed, reused)
    std::unordered_map<std::string, std::string> polls;
    std::vector<std::string> lk, lv; bool looked_ = false;
    bool set_ = false;
    std::vector<std::string> set_k, set_v;      // (the battle's settings as set() was handed them, in tba_jrSets' order)
    bool set_row_ = false; std::string set_row, set_txt;      // (a row made this battle, and its settings' text; set_txt the text being made)
    int32_t sv_ = 0;
    void row(int32_t kind, const std::string &text, jt::Answer &out) { out.sid(kind); out.text() = text; }
};

}  // namespace ji
