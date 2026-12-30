// jnat.h - what a native family of the journal gives back to its readers (perf stage 6, dev\PLAN_stage6.md section 4).
//
// A family's native code (attachment's: jattach.cpp) answers a call from its readers with one list, already in the shape
// the family's readers apply, item by item: an Int, a text of the record store (by its string id: a kind, a function
// name, a word the family's readers compare), or a text made for this answer (a line of numbers joined, a sentence). Each
// host turns any family's answer into the readers' list with one translator: pump.cpp's nat_list in the game, and
// dev\journal_test\jstore.py's _nat_list offline, through the test library's nat_* functions (jnat.cpp). So the answer's
// layout is written once, in the family's code, and read once, in the family's readers.
//
// Nothing here allocates per item once a battle's answers have grown the vectors: the made texts are kept and reused.
#pragma once
#include <stdint.h>
#include <string>
#include <vector>

namespace jt {

struct Answer {
    enum : uint8_t { INT = 0, SID = 1, TXT = 2 };      // an item's sort: an Int, a store text by id, a made text
    std::vector<int32_t> v;      // each item: the Int, the string id, or the made text's place in txt
    std::vector<uint8_t> t;      // each item's sort
    std::vector<std::string> txt;
    size_t ntxt = 0;             // the made texts in use (txt keeps the rest for the next answer)
    void clear() { v.clear(); t.clear(); ntxt = 0; }
    bool empty() const { return v.empty(); }
    size_t size() const { return v.size(); }
    void num(int32_t x) { v.push_back(x); t.push_back(INT); }
    void sid(int32_t id) { v.push_back(id); t.push_back(SID); }
    // a made text, appended as the next item, to be written in place
    std::string &text() { if (ntxt == txt.size()) txt.emplace_back(); std::string &s = txt[ntxt]; s.clear(); v.push_back((int32_t)ntxt++); t.push_back(TXT); return s; }
    const std::string &text_of(size_t k) const { return txt[(size_t)v[k]]; }
};

}  // namespace jt
