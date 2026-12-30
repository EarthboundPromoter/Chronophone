// jreads_pins.h - the pins (perf stage 6, the shared game reads; dev\PLAN_stage6.md section 14.3): one line a reader
// function the dll copies, its reader file, its name and the FNV-1a 64 hash of its text (jreads.h fn_text, fnv1a64).
//
// A copied function and its C++ copy change in the same commit. dev\journal_test\reads_test.py fails while a pinned
// function's text and its line here differ, so the commit that changes one changes the other and this line; the runtime
// guard (pump.cpp load_readers keeps each file's hashes as it loads, jr_ready compares them with these) turns the reads
// family off in a game whose loaded readers differ, and jstore.py does the same offline. A pin shows that the two copies
// changed together, not that they agree: reads_test's cases show that. Part A1 pins the ids' way back for the function
// names and the Damages (journal.hx THE IDS AND THE PICTURE NAMES) and tba_jnFn, whose function name of a frame the fn ids
// take; part A2 (2026-12-22) adds the units' and the skills' way back (tba_jrUidAns0, tba_jrUidTo, tba_jrSidAns0, the two
// helpers it calls for says and lk, tba_jnNm), the lookups' own, the picture names' own, and the shipping functions their
// cards and the picture names copy (battle.hx, review.hx, core.hx, sync.hx, mechanics.hx and floating.hx, each with a
// comment line above it saying so); part B (2026-12-22) the eleven, battle.hx's text functions the composer borrows (each
// with such a line; their data, tba_attr, tba_popOwn and tba_pluralNames, are handed over in the reads tables instead);
// part C (2026-12-22) the hand-off's look, journal.hx tba_jnUnitOf, tba_jnLook and tba_jnStackLook, and battle.hx tba_fxWho
// (with such a line; the look's kinds are handed over in the reads tables).
#pragma once
#include <stdint.h>

namespace jr {

struct Pin { const char *file, *name; uint64_t hash; };
static const Pin pins[] = {
    {"journal.hx", "tba_jnFn", 0xc0ce45fed93498d0ULL},
    {"journal.hx", "tba_jnNm", 0x7f1951d44e087c79ULL},
    {"journal.hx", "tba_jrApply0", 0x05c70a0a9a52e2afULL},
    {"journal.hx", "tba_jrFidAns0", 0x01098be903c8dfd8ULL},
    {"journal.hx", "tba_jrFidsAns0", 0x9b09a8f0ffc2a056ULL},
    {"journal.hx", "tba_jrFidOf0", 0xe10e54bbfaee6740ULL},
    {"journal.hx", "tba_jrDidAns0", 0x08eaee164590c571ULL},
    {"journal.hx", "tba_jrUidAns0", 0xc701af5e12065273ULL},
    {"journal.hx", "tba_jrUidTo", 0xa65d33b5070bbdc5ULL},
    {"journal.hx", "tba_jrUidOf0", 0xf92e19c52fb97784ULL},
    {"journal.hx", "tba_jrUnits0", 0x733e561c23456342ULL},
    {"journal.hx", "tba_jrUnitN0", 0xddf1babb39e41703ULL},
    {"journal.hx", "tba_jrObj0", 0x3856fdc8ae43f8d0ULL},
    {"journal.hx", "tba_jrSidAns0", 0x44ff7d4881741949ULL},
    {"journal.hx", "tba_jrSkSays", 0xdf1c83accc8a771cULL},
    {"journal.hx", "tba_jrSkLeft", 0x43f5f398d109d1ebULL},
    {"journal.hx", "tba_jrObjK0", 0xcf6e9ef17cad73e4ULL},
    {"journal.hx", "tba_jrSpriteStem0", 0x32bedca927c0673aULL},
    {"journal.hx", "tba_jrCallName0", 0xdadf6110ba8dc20aULL},
    {"battle.hx", "tba_name", 0x8cf8e3c222025306ULL},
    {"review.hx", "tba_teamOf", 0xed3c9ca20e991a2fULL},
    {"core.hx", "tba_cn", 0x29d43a1ceac71cb1ULL},
    {"sync.hx", "tba_fullWordCh", 0x05448f619a1f1492ULL},
    {"sync.hx", "tba_fullSwap", 0xe50fd0d1dfc14c44ULL},
    {"mechanics.hx", "tba_mech", 0x4e1b26e59f5a58b1ULL},
    {"mechanics.hx", "tba_mf", 0x88c3e01bf72ae7e4ULL},
    {"mechanics.hx", "tba_mechGet", 0x5a494f6ecace6a03ULL},
    {"mechanics.hx", "tba_mechOfSkill", 0x26b37bad0bff7fb9ULL},
    {"mechanics.hx", "tba_mechSay", 0x0cc0937e87797b4fULL},
    {"mechanics.hx", "tba_mechCause", 0x52c5400c2af070b5ULL},
    {"floating.hx", "tba_picStem", 0xdc3f87356b03a701ULL},
    {"floating.hx", "tba_picOfSprite", 0x564642fa52d06c97ULL},
    {"floating.hx", "tba_icCallName", 0x817f587b251cb9eeULL},
    {"battle.hx", "tba_popName", 0x75102c4b61d77602ULL},
    {"battle.hx", "tba_wordSpoken", 0x59e1705c16ef53d0ULL},
    {"battle.hx", "tba_popSay", 0xd6e0a64993d61182ULL},
    {"battle.hx", "tba_sideWho", 0xc7531f8d24ae2883ULL},
    {"battle.hx", "tba_pluralWho", 0xc30a8e09e27117ebULL},
    {"battle.hx", "tba_andJoin", 0x2c7fbc3231011558ULL},
    {"battle.hx", "tba_namesJoin", 0xcc37cac185574aceULL},
    {"battle.hx", "tba_capFirst", 0x54b0f27653803498ULL},
    {"battle.hx", "tba_popItems", 0xde5ebf46d930f395ULL},
    {"battle.hx", "tba_srcTimes", 0x66d37d54d4913774ULL},
    {"journal.hx", "tba_jnUnitOf", 0xedffccdb2f782ef0ULL},      // (part C)
    {"journal.hx", "tba_jnLook", 0x7789c942a4593098ULL},
    {"journal.hx", "tba_jnStackLook", 0x08f2ee03e6deb132ULL},
    {"battle.hx", "tba_fxWho", 0x12048718e318bc30ULL},
};

}  // namespace jr
