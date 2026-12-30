// pump.cpp - the frame pump: the work the mod does once per frame, on the game's own thread, at the frame flip.
//
// Nothing here runs unless something happened: a hook's note (the pointer moved, a sub-screen opened or
// closed, a dialogue page was set), or player input. Then, at the frame's end, the readers look at what the
// game now shows (src/readers/*.hx, run by the game's own script interpreter, everything by name), hand back typed
// parts, the composer makes each utterance, and the speech service sends them. The readers compare against
// what was last spoken, so a selection is spoken once, when it really changed, and a list refilled in place
// under an unmoved cursor is caught by the identity of the option, not its index.
//
// Start-up: after the game's first frames, with the wanted functions already found by name (names_scan, run at load
// in hx_set_loader), start the script interpreter, load the readers, check every name the mod needs, place the hooks,
// and say what is missing if anything is. At the next frame, with the greeting said, the new-version check starts on a
// thread of its own (update.cpp), never earlier.
#include "mod.h"
#include <algorithm>
#include <unordered_map>      // == perf == (round 3: ONE STRING A FRAME, below)

extern void hooks_register_names();
// the reader files, in the order of src/readers/manifest.txt (build/readers_inc.cpp, made by tools/embed_readers.py)
extern const unsigned readers_count; extern const char *const readers_names[]; extern const unsigned char *const readers_data[]; extern const unsigned readers_lens[];

static value *root_sync, *root_events, *root_key, *root_brok, *root_brwhy, *root_mcdirs;
static value *root_jntake;
static bool jn_loaded;       // (perf stage 6, step 1) the journal's readers loaded, as the last lookup found them (jn_lookup)
static int sync_frames;
static bool text_entry;
static bool greeted;

void pump_request_sync(int frames) { if (frames > sync_frames) sync_frames = frames; }

static std::string run_script(const std::string &src);

// ---- THE MISSION MAP'S WALK AND THE PAD'S BRANCH MODE (owner ruling 4; the map walk, 2026-12-02) ----
// THE WALK ON CTRL. On every frame the readers are asked whether the mission map has the input (tba_brWhy: no
// menu, dialogue, text field, battle, screen change or tutorial lock). While it has, the hold (hooks.cpp) holds
// the walk's lease, renewed each frame, and answers "not pressed" to the game's direction, select and cancel
// questions only while a Ctrl key is down; the listener hands Ctrl and an arrow or Enter to the readers as the
// walk's keys (keys.cpp), and the pump passes them on only when the lease was fresh, so the walk moves exactly
// when the game was kept from that press. The lease is let go at once when a reason appears, when a text field
// opens, when the window loses the keyboard, or when the readers raise an error or give no answer; if this update
// stops, it runs out in a quarter of a second. Ctrl+Enter keeps the hold for its short tail.
// THE MAP CURSOR (2026-12-06). On the same frames the readers also say which plain arrows the mod moves the game's
// cursor for (map_cursor_frame; none at the defaults), and a marked plain arrow goes to the readers only when the hold
// kept it from the map's own question (hooks_take_map_held).
// THE PAD'S BRANCH MODE. While the mode is on, the hold answers every one of those questions, and the listener
// hands the d-pad, A and B (and the keyboard's arrows, Enter and Escape) to the readers as the mode's keys.
// Everything here is built to let go:
//   - the hold needs its lease renewed every frame, and it is renewed only after the readers have answered,
//     this frame, that the mission map still has the input (tba_brOk gives "ok"; anything else, an error or no
//     answer at all ends the mode);
//   - any exception in the readers while the mode is on ends it;
//   - a mode key the readers do not acknowledge ends it;
//   - the window losing the keyboard, or a text field opening, ends it;
//   - if this update itself stops running, the lease runs out in a quarter of a second and the hold lets go alone.
static bool mode_on; static bool mode_ack;
static bool walk_armed;                               // the walk's lease was taken this frame
bool pump_branch_mode() { return mode_on; }
static void mode_end(const char *why, bool say, bool tail = false)
{
    if (!mode_on) return;
    mode_on = false;
    if (tail) hold_tail(); else hold_drop();          // only a select or cancel exit keeps the hold for its short tail; everything else lets go at once
    keys_branch_mode(false);
    run_script("tba_brOn = false; 0");
    log_line("branch", "branch mode off: %s", why);
    if (say) speech_hold("key", false, "Free movement.");
    pump_request_sync(2);
}
static void mode_begin()
{
    if (mode_on) return;
    if (!hold_ready()) { run_script("tba_brOn = false; 0"); return; }
    mode_on = true; walk_armed = false;
    keys_map_dirs(0);                                 // the branch mode's own keys are the arrows: none is the map cursor's
    hold_begin(HOLD_BRANCH); keys_branch_mode(true);
    log_line("branch", "branch mode on");
}
static bool is_mode_key(int k) { return k == 'w' || k == '^' || k == '8' || k == '2' || k == '4' || k == '6' || k == '5' || k == '0'; }   // '^': the pad's left stick click, which is M on the map
// once per frame while the mode is on: the checks that keep the hold, then the lease
static void mode_frame(const KeyDrain &kd)
{
    if (!mode_on) return;
    if (!hold_active()) { mode_end("the hold's lease had run out (the mod's update was not running)", true); return; }
    if (kd.focus_lost) { mode_end("the game window lost the keyboard", true); return; }
    if (text_entry) { mode_end("a text field opened", true); return; }
    static std::string s_ans; s_ans.clear();
    std::string ex = hx_guard([](void *) {
        if (root_brok && !hx_is_null(*root_brok)) s_ans = hx_to_string(hx_call0(*root_brok));
    }, 0);
    if (!ex.empty()) { mode_end(("an error in the mode's code: " + ex).c_str(), true); return; }
    if (s_ans != "ok") { mode_end(("the mission map no longer has the input: " + (s_ans.empty() ? std::string("no answer") : s_ans)).c_str(), true); return; }
    hold_renew();
}
// once per frame while the pad's mode is off: the walk's lease, taken or renewed only on the readers' empty reason
static void walk_disarm(const char *why)
{
    if (walk_armed && why) {
        log_line("branch", "the map walk's hold let go: %s", why);
    }
    walk_armed = false; hold_drop_walk(); keys_map_dirs(0);
}
// THE MAP CURSOR (owner, 2026-12-06; the settings map_cursor and map_no_wrap): on every frame the walk's lease is taken,
// the readers say which plain arrows the mod is to move the game's cursor for (tba_mcDirs: none at the defaults); the
// listener marks only those (keys.cpp, keys_map_kept). Any error or no answer: none.
static void map_cursor_frame()
{
    static long s_dirs; s_dirs = 0;
    std::string ex = hx_guard([](void *) {
        if (root_mcdirs && !hx_is_null(*root_mcdirs)) { value v = hx_call0(*root_mcdirs); if (!hx_is_null(v)) s_dirs = atol(hx_to_string(v).c_str()); }   // (as text, the way tba_brWhy's answer is read)
    }, 0);
    if (!ex.empty()) { static int n; if (n++ < 20) log_line("FAULT", "the map cursor's check raised at frame %ld: %s", g.frames, ex.c_str()); s_dirs = 0; }
    keys_map_dirs(s_dirs);
}
static void walk_frame(const KeyDrain &kd)
{
    if (mode_on || !hold_ready()) return;
    if (kd.focus_lost) { walk_disarm("the game window lost the keyboard"); return; }
    if (text_entry) { walk_disarm(0); return; }
    static std::string s_why; static bool s_got; s_why.clear(); s_got = false;
    std::string ex = hx_guard([](void *) {
        if (root_brwhy && !hx_is_null(*root_brwhy)) { value v = hx_call0(*root_brwhy); s_got = !hx_is_null(v); s_why = hx_to_string(v); }
    }, 0);
    if (!ex.empty()) { static int n; if (n++ < 20) log_line("FAULT", "the map walk's check raised at frame %ld: %s", g.frames, ex.c_str()); walk_disarm("an error in the walk's check"); return; }
    if (!s_got) { walk_disarm("the walk's check gave no answer"); return; }
    if (!s_why.empty()) { walk_disarm(0); return; }   // a reason: the map does not have the input (said nowhere: Ctrl and the arrows then reach the game)
    hold_keep_walk(); walk_armed = true;
    map_cursor_frame();
}
static bool is_walk_key(int k) { return k == '8' || k == '2' || k == '4' || k == '6' || k == '5'; }
static int cursor_dir_of(int k) { return k == 'k' ? 0 : k == 'j' ? 1 : k == 'h' ? 2 : k == 'l' ? 3 : -1; }   // the map cursor's letters (keys.cpp): up, down, left, right
// THE PANEL REVIEW ON CTRL AND THE ARROWS (owner, 2026-12-06, item 8; the setting panel_ctrl_arrows, off by default).
// With the setting off nothing here runs: the panel lease is never taken, no arrow is ever marked, and input is as it
// was. With it on, on every frame in which neither the pad's branch mode nor the map walk took the lease (so on the
// mission map the walk keeps Ctrl and the arrows wherever it has them), the panel review's lease is begun or renewed,
// after the walk's own check in the same frame. It lets go at once when a text field opens or the window loses the
// keyboard, and if this update stops it runs out in a quarter of a second like the others. The lease itself answers
// nothing: the hold answers only for an Up or Down arrow the listener marked as pressed with Ctrl (keys.cpp, at
// keys_panel_kept), and the drain hands exactly those presses to the readers as "<" and ">", Home's and End's steps.
static bool panel_armed;                              // the panel review's lease was taken this frame
static void panel_frame(const KeyDrain &kd)
{
    if (!settings.panel_ctrl_arrows) return;
    if (mode_on || walk_armed || !hold_ready()) { panel_armed = false; return; }   // another holder has the lease (it took it over), or there is no hold
    if (kd.focus_lost || text_entry) { if (panel_armed) hold_drop_panel(); panel_armed = false; return; }
    hold_keep_panel(); panel_armed = true;
}

static void handle_records(value arr)
{
    int n = hx_array_size(arr);
    for (int i = 0; i < n; i++) {
        value rec = hx_array_i(arr, i); int m = hx_array_size(rec);
        if (m < 2) continue;
        std::string mode = hx_to_string(hx_array_i(rec, 0)), why = hx_to_string(hx_array_i(rec, 1));
        if (mode == "C") {                                  // a control record from the readers, not speech
            std::string a = m > 2 ? hx_to_string(hx_array_i(rec, 2)) : "", b = m > 3 ? hx_to_string(hx_array_i(rec, 3)) : "";
            if (why == "textentry") { text_entry = a == "1"; if (text_entry && panel_armed) { hold_drop_panel(); panel_armed = false; } }   // (the panel review's lease lets go at once: a text field keeps every key)
            else if (why == "skillword") compose_set_skill_word(a, b);
            else if (why == "log") { log_line("readers", "%s", a.c_str()); if (mode_on && a.compare(0, 10, "sync error") == 0) mode_end("an error in the readers", true); }
            else if (why == "branch") { mode_ack = true; if (a == "1") mode_begin(); else if (a == "0") mode_end(b == "tail" ? "left by the player with select or cancel" : "left by the player with the mode's key", false, b == "tail"); }   // the readers' word on the branch mode: 1 entered, 0 left, ok still in it
            else if (why == "walk") { if (a == "tail" && !mode_on) hold_tail(); }   // Ctrl+Enter moved the game's cursor: the game must not see that Enter a frame later
            else if (why == "resync") pump_request_sync(atoi(a.c_str()));
            else if (why == "clip") { if (!keys_set_clipboard(a.c_str())) log_line("FAULT", "the clipboard could not be set"); }   // the seed key (Q7-KEYS): the text the game shows after "Seed:"
            else if (why == "describe") describe_say(a, b);   // the describe key (X): the unit's keys and its appends (describe.cpp)
            else if (why == "marks") marks_write(a);       // the map's marks changed (map.hx, MARKS): the file beside the library, never the game's saves
            else if (why == "devrow") {   // (2026-12-14, perf stage 0) a dev row from the dev readers (keylook_dev.hx THE KEY'S LOOK): the events list and the play log only
            }
            else if (why == "burstnote") {   // a strike said, a number paired, a mismatch, an undrawn hit (readers, battle.hx STRIKES): noted in dev builds only
            }
            continue;
        }
        std::vector<Part> parts;
        for (int k = 2; k + 2 < m; k += 3) {
            Part p; p.type = hx_to_string(hx_array_i(rec, k)); p.text = hx_to_string(hx_array_i(rec, k + 1)); p.icons = hx_to_string(hx_array_i(rec, k + 2));
            parts.push_back(p);
        }
        std::string u = compose(parts);
        if (!u.empty()) speech_hold(why.c_str(), mode == "I", u);
    }
}

// Script text is evaluated by the game's interpreter directly, and a script error comes back as text.
// (The interpreter's own try and catch cannot be trusted with its own error values in this build, so the
// catching is done here, in the library.)
static std::string run_script(const std::string &src)
{
    static const std::string *s_src; static std::string s_out; s_src = &src; s_out.clear();
    std::string ex = hx_guard([](void *) { s_out = hx_eval(*s_src); }, 0);
    return ex.empty() ? s_out : "ERR: " + ex;
}
static void jk_eval_mark();      // == perf stage 6 == (step 5a: THE SKIP: an eval may set any reader global, so it is a mark)
// (the architecture review of 2026-12-22, note 6) a mark at a raw eval, a "\x01load" and the ride's embedded scripts; not at
// the harness's "\x01state" snapshot (bridge.cpp), which only reads, so a launch check skips as his session does

struct ReaderFile { std::string name, text; bool missing; };
// The reader files in the manifest's order. A release has them embedded.
static std::vector<ReaderFile> reader_files()
{
    std::vector<ReaderFile> r;
    for (unsigned i = 0; i < readers_count; i++) { ReaderFile f; f.name = readers_names[i]; f.text.assign((const char *)readers_data[i], readers_lens[i]); f.missing = false; r.push_back(f); }
    return r;
}

static int jn_hand_faults;          // the readers' faults (the hand-off's tba_jnPre and tba_jnHanded, tba_jnTake); at 30 the journal pauses. (2026-12-11, rebuild/fastfix-native) Set back to 0 by a full reload of the readers (jn_reload_resume)
static long jn_paused_at = -1;      // (rebuild/fastfix-native) the frame the journal paused in, for the resume's row
static const char *nat_pause_due;   // == perf stage 6 == (a native family's 30th fault among the readers' (nat_fault): what faulted, the pause made after the readers' call, nat_pause_check)
// (2026-12-11, rebuild/harness) a paused journal tells the readers so: tba_jnOn false stops the old readers' shadow notes (no
// tba_jnTake drains them any more), and the harness's turn ends (harness.hx) go back to its per-frame look
static void jn_paused_off() { run_script("tba_jnOn = false; tba_jrOn = false; 0"); run_script("tba_jrFx = false; 0"); run_script("tba_jrPics = false; 0"); run_script("tba_jsOn = false; 0"); run_script("tba_jrLife = false; 0"); run_script("tba_dvOn = false; 0"); }   // (rebuild stage 3a: the effects family too; rebuild stage 3b: and the pictures family, its old argument notes back; rebuild stage 6: the strikes too; rebuild stage 4: and the life family)
// == perf stage 6 == the journal paused after 30 faults in its readers (or in a native family's code, nat_fault): its hooks pass
// straight through, the old signal still given, every journal family off (the look family, the old path's, stays: THE LOOK
// FAMILY). why: the log's words after "in its readers"; what: the row's
static void jn_pause(const char *why, const std::string &what) { hooks_journal_pause(); jn_paused_off(); jn_paused_at = g.frames; log_line("journal", "the journal is paused after 30 faults in its readers%s: its hooks pass straight through, the old signal still given", why); event_row("jn_paused", what); }
static void nat_pause_check() { if (nat_pause_due) { std::string w = nat_pause_due; nat_pause_due = 0; jn_pause((" and " + w).c_str(), w); } }      // == perf stage 6 ==
// == perf stage 6 == (step 1, 2026-12-21; dev\PLAN_stage6.md section 12) THE JOURNAL OFF FOR THE SESSION. The journal runs
// only through the dll's record store: journal.hx's old tree, the way it ran without the store, is retired. Where the store
// cannot run, the journal is off until a full reload of the readers finds that cause gone (in practice, the rest of
// the session), as a pause leaves it (jn_pause): its hooks pass straight through, the old signal still given, every family
// off, so battle speech stops (nothing else makes it). One log line says why, and one "jn_off" row. The cases: at a lookup (jt_lookup), with the
// journal's readers loaded, the interface making no objects, the cause frame's lists not read, the readers' hand-off
// functions or the store's functions not found; at a lookup (nat_lookup, the 5b5 review's finding 1), timers kept out of the
// readers' list (jt_bound) and attachment, the inputs or the strikes off (THE BOUNDARY NEEDS ITS FAMILIES, there); at a
// hand-off (jt_hand), the readers saying the store is not to be used
// (tba_jnPre's -1), their records list not the store's, or a record the list took no push of. A hand-off's case is found
// inside the readers' call, so the journal is turned off after that call (jn_off_due, jn_off_check), as a native family's
// pause is. A full reload lifts it as it lifts a pause (jn_reload_resume, the merge reviews of 2026-12-21): the readers'
// own causes are made afresh by the reload, and the environment's (no objects, the store's functions not loading, a push
// that fails) are tested again at once, by the lookup the lift makes or at the next hand-off, which turn it off again
static std::string jn_off_why;      // why the journal is off; empty: it is not
static std::string jn_off_due;      // (a hand-off's case, found inside the readers' call; jn_off_check turns the journal off after it)
static void jn_off(const std::string &why)
{
    if (!jn_off_why.empty()) return;
    jn_off_why = why; hooks_journal_pause(); jn_paused_off(); jn_paused_at = g.frames;
    log_line("journal", "the journal is off for the session: %s; its hooks pass straight through and nothing in a battle is said from its records, until a full reload of the readers finds that cause gone", why.c_str());
    event_row("jn_off", why);
}
static void jn_off_check() { if (!jn_off_due.empty()) { std::string w = jn_off_due; jn_off_due.clear(); jn_off(w); } }
static const char *jn_not_live() { return jn_off_why.empty() ? "off, the journal not placed" : "off, the journal off for the session (its line above says why)"; }      // (the launch's lines: why a family is off when the journal is not live)
// THE SWITCHES: the readers' families run while the journal is live with its readers loaded, and stop together with it. No
// setting turns one off: there is no other path that says what they say. The pictures need both trait stack hooks as well
static bool jn_switches(bool jn)
{
    bool on = hooks_journal_live() && jn;
    run_script(hooks_journal_live() ? "tba_jnOn = true; 0" : "tba_jnOn = false; 0");
    run_script(on ? "tba_jrOn = tba_jaOn = tba_dvOn = tba_jrFx = tba_jsOn = tba_jrLife = true; 0" : "tba_jrOn = tba_jaOn = tba_dvOn = tba_jrFx = tba_jsOn = tba_jrLife = false; 0");
    run_script(on && hooks_journal_stacks() ? "tba_jrPics = true; 0" : "tba_jrPics = false; 0");
    run_script(settings_journal_replay_log ? "tba_jrLog = true; 0" : "tba_jrLog = false; 0");      // (the replay inputs written or not, dev\REPLAY_INPUTS.md)
    return on;
}
static void pf_lists_read();      // == perf == (round 3, below jn_lookup: the cause frame's two lists)
static void jt_lookup(bool jn);      // == perf stage 2 == (below: THE RECORD STORE IN THE DLL)
static void nat_lookup();      // == perf stage 6 == (below: THE NATIVE FAMILIES)
static void jn_lookup()
{
    value jt = 0;
    bool jn = run_script("tba_jnPre; tba_jnTake; 1") == "1";      // (the journal's readers loaded; perf stage 6, step 1: tba_jnPre, the hand-off's first call, where tba_jnNotes was)
    if (jn) jt = hx_eval_value("tba_jnTake");
    jn_loaded = jn;
    if (root_jntake) *root_jntake = jt; else root_jntake = hx_root(jt);
    jn_switches(jn);
    pf_lists_read();      // == perf == (round 3: the cause frame's two lists, read again with the readers)
    jt_lookup(jn);      // == perf stage 2 == (THE RECORD STORE IN THE DLL: after the lists, which it is given)
    nat_lookup();      // == perf stage 6 == (the native families: with the store, which they read)
}
static void jn_log_why()
{
    static long seen; std::string w; long s = hooks_journal_why(w);
    if (s != seen) { seen = s; log_line("journal", "%s", w.c_str()); event_row("jn_stack", w); }
}
static std::vector<JNote> *s_jnp;
#define PF_START() ((void)0)
#define PF_MARK(i) ((void)0)
#define PF_COUNT(n) ((void)0)
#define PF_SEE(place, i) ((void)0)
#define PF_BATTLE_END() ((void)0)
#define PF_BATTLE_START() ((void)0)
// == end of perf's block ==
// == perf == (round 3, 2026-12-12; dev\REBUILD_perf_2026-12-12.md "Round 3") ONE STRING A FRAME, AND THE CAUSE FRAME FOUND
// HERE. Both in the loop that writes each note, so the readers get them in the same pass.
// (1) Each frame's text ("Class.method:line") was made afresh for every note, and every record keeps its frames for the
// whole battle: the owner's elite fight kept 22,534 records, some 20 frames each, nearly all the same few thousand texts.
// Every one is an object the collector marks at each collection, and new ones each hand-off set collections off; in that
// fight a hand-off of one to three notes took 25 ms or more 41 times, 62 ms on average (seen: his play log's frame_time
// rows), where the short phase scene's collections took 17 to 22. Now each text is made once and kept (pf_frs, rooted;
// at most 65,536 texts, past that made afresh as before), and every note with that frame holds the same string: the same
// text, so nothing a reader compares or prints changes. The kinds' names likewise (pf_kinds). pf_intern false: the old way.
// (2) The cause frame (journal.hx's tba_jnCause, THE CAUSE FRAME FROM THE HAND-OFF, both retired with the old tree at perf
// stage 6's step 1; jstore.cpp's rule now): the first frame on neither tba_jnSkip nor
// tba_jnCore, else the first not on tba_jnSkip, -1 none. The two lists are read from the readers at jn_lookup (pf_lists_read);
// each record's answer is kept by its rva (pf_cls). A prefix with no ":" in it can only match within the record's name, so
// testing the name is testing the frame's text; a list with a ":" in a prefix, or not read, sends no place (the walk runs).
// The place is the note's 15th field; its 14th, the capture-values text, is then always sent ("" when none: tba_cvParse
// gives [] for "" as for no field). (perf stage 2: the record store finds the place by the same rules from the same lists,
// jstore.cpp; perf stage 6, step 1: the note arrays are retired, and the lists not read turn the journal off for the
// session, jt_lookup. pf_class's answers now go only to the raw notes, pf_facts.)
static const bool pf_intern = true;
static std::unordered_map<unsigned long long, value *> pf_frs;
static std::unordered_map<int, value *> pf_kinds;
static value *pf_empty = 0;
static std::vector<std::string> pf_skip, pf_core;
static bool pf_lists = false;
static std::unordered_map<unsigned, int> pf_cls;      // by rva: 1 on the skip list, 2 on the core list
static void pf_lists_read()
{
    pf_lists = false; pf_skip.clear(); pf_core.clear(); pf_cls.clear();
    std::string ex = hx_guard([](void *) {
        value a = hx_eval_value("tba_jnSkip"), b = hx_eval_value("tba_jnCore");
        if (hx_is_null(a) || hx_is_null(b)) return;
        for (int i = 0, n = hx_array_size(a); i < n; i++) pf_skip.push_back(hx_to_string(hx_array_i(a, i)));
        for (int i = 0, n = hx_array_size(b); i < n; i++) pf_core.push_back(hx_to_string(hx_array_i(b, i)));
        bool ok = !pf_skip.empty();
        for (auto &p : pf_skip) if (p.find(':') != std::string::npos) ok = false;
        for (auto &p : pf_core) if (p.find(':') != std::string::npos) ok = false;
        pf_lists = ok;
    }, 0);
    if (!ex.empty()) pf_lists = false;
    log_line("journal", "perf: the cause frame %s (the skip list %d prefixes, the core list %d)", pf_lists ? "found in the hand-off" : "not found: its lists not read, and the record store cannot run without them", (int)pf_skip.size(), (int)pf_core.size());
}
static int pf_class(unsigned rva)
{
    auto it = pf_cls.find(rva); if (it != pf_cls.end()) return it->second;
    const char *nm = hooks_journal_recname(rva); int c = 0;
    for (auto &p : pf_skip) if (strncmp(nm, p.c_str(), p.size()) == 0) { c |= 1; break; }
    for (auto &p : pf_core) if (strncmp(nm, p.c_str(), p.size()) == 0) { c |= 2; break; }
    if (strncmp(nm, "hscript.", 8) == 0 || strncmp(nm, "flixel.system.debug.console.ConsoleUtil", 39) == 0) c |= 4;      // == perf stage 1 == (THE STACK'S FACTS, below)
    pf_cls[rva] = c; return c;
}
static value pf_frame(unsigned rva, int line)
{
    unsigned long long key = ((unsigned long long)rva << 32) | (unsigned)line;
    if (pf_intern) { auto it = pf_frs.find(key); if (it != pf_frs.end()) return *it->second; }
    char s[300]; _snprintf(s, sizeof s, "%s:%d", hooks_journal_recname(rva), line); s[sizeof s - 1] = 0;
    value v = hx_str(s);
    if (pf_intern && pf_frs.size() < 65536) pf_frs[key] = hx_root(v);
    return v;
}
// == perf stage 1 == (2026-12-14, dev\PLAN_perf.md stage 1) THE STACK'S FACTS, FOUND HERE. Three answers the readers worked out
// from a note's frames, for every note, are found here as its frames are written, and sent as its 16th, 17th and 18th fields:
// - whether a frame is the script interpreter's (its function starting "hscript." or "flixel.system.debug.console.ConsoleUtil"):
//   journal.hx tba_jnInterp (the old tree's, retired at stage 6's step 1), which joined every frame of every note into one
//   text to search it (about 850 bytes a note);
// - the first frame's function not on the skip list (tba_jnSkip), "" none: strikes' tba_jsCand (step 3: their way back) walks the
//   frames for it on every timer. Sent only when the lists were read (pf_lists), as the cause frame's place is; else null, and the walk runs;
// - the first frame's function, "" none: tba_jnFn(frames[0]) in tba_jnResisted and tba_jnDamage (the old tree's; jstore.cpp's
//   add and resist now).
// A function's text is a frame's up to its first ":", as tba_jnFn takes it, made once a function and kept (pf_fns, rooted;
// at most 65,536, past that made afresh). Each answer is what the readers' walk gives: the frame's text is the function's
// name, ":" and its line, and neither list has a ":" in a prefix when pf_lists holds. The 14th and 15th fields are then
// always sent ("" and null when there is nothing for them: the readers take those as absent). pf_stack false: the old way.
// (perf stage 2: the record store finds all three by the same rules, jstore.cpp, and a timer's record is given the second
// as r.fs, pf_fname; perf stage 6, step 1: the note arrays are retired with the old tree, so the three are worked out here
// only for the raw notes, pf_facts, and pf_stack false would turn the journal off for the session, jt_lookup.)
static const bool pf_stack = true;
static std::unordered_map<unsigned, value *> pf_fns;
static value pf_fname(unsigned rva)
{
    auto it = pf_fns.find(rva); if (it != pf_fns.end()) return *it->second;
    const char *nm = hooks_journal_recname(rva); const char *c = strchr(nm, ':');
    value v = c ? hx_str(std::string(nm, c - nm).c_str()) : hx_str(nm);
    if (pf_fns.size() < 65536) pf_fns[rva] = hx_root(v);
    return v;
}
static value pf_kind(int idx)
{
    if (pf_intern) { auto it = pf_kinds.find(idx); if (it != pf_kinds.end()) return *it->second; }
    value v = hx_str(hooks_journal_kind(idx));
    if (pf_intern) pf_kinds[idx] = hx_root(v);
    return v;
}
// == perf == (round 3, part 4, 2026-12-12; dev\REBUILD_perf_2026-12-12.md "Round 3") ONE LIST A STACK. Every record keeps
// its frames list and its bracket list to the battle's end, and each note made two new ones: his battle 3 ended holding
// 30,843 of each, the frames' 446,930 entries among them, every one walked at each collection (dev\perf's live-set walk).
// The collector's pauses, not the readers' steps, are what his boss fight's hand-offs cost (seen: his play log). No reader
// changes either list or compares one with ==, and none keeps one past its battle but through its record (read: every
// reader). So a note whose stack is one already sent this battle gets that same list: the same entries, so nothing a
// reader reads changes. Kept by the stack's records and lines (the bracket's by its pairs), rooted; at most 32,768 of
// each, past that made afresh as before; let go at the battle's end (its jn_health row), the roots kept for the next.
// pf_share false: the old way.
static const bool pf_share = true;
static std::unordered_map<std::string, value *> pf_frl, pf_brl;
static std::vector<value *> pf_lfree;
static long pf_lmade, pf_lsame;
static value *pf_lroot(value v) { if (pf_lfree.empty()) return hx_root(v); value *r = pf_lfree.back(); pf_lfree.pop_back(); *r = v; return r; }
static void pf_share_end()      // the battle's end: the lists let go (the records still hold theirs), the counts logged
{
    for (auto &kv : pf_frl) { *kv.second = 0; pf_lfree.push_back(kv.second); }
    for (auto &kv : pf_brl) { *kv.second = 0; pf_lfree.push_back(kv.second); }
    if (pf_share) log_line("journal", "perf: the battle's frames and bracket lists: %ld made, %ld notes given one already made (%d stacks, %d brackets)", pf_lmade, pf_lsame, (int)pf_frl.size(), (int)pf_brl.size());
    pf_frl.clear(); pf_brl.clear(); pf_lmade = pf_lsame = 0;
}
// == perf stage 2 == (2026-12-14, dev\PLAN_perf.md "Stage 2: what was done") THE RECORD STORE IN THE DLL. The journal's tree
// (parent, root, kids, cause, damage kind), the index by stamp and the jn_rec rows' text are made here, by src\jstore.cpp,
// with the answers journal.hx's old tree's tba_jnAdd, tba_jnDamage, tba_jnCause, tba_jnResisted, tba_jnFind and tba_jnText gave (the
// same source built as a test library runs every offline replay and test: dev\journal_test\jstore.py). The hand-off asks the
// readers about the battle first (journal.hx tba_jnPre), adds each note to the store, makes each kept record's object with
// the fields the old path's tba_jnNotes gave it (the same names, the same values, in the same order), adds it to the readers' list, pushes
// its parent's kid and marks a resisted add, and hands the kept records to tba_jnHanded, which looks at each and runs the
// families as before. No note array is made for a note left out, and no record's tree is worked out by the readers.
// The readers ask the store through functions of this library they load by name (cpp.Lib.load, the "__MULT" exports at
// this file's end): tba_jtAt, tba_jtTie, tba_jtRows, tba_jtFade, tba_jtSpan, tba_jtBattle (and, from perf stage 6,
// tba_jtUse, tba_jtNear, tba_jtKinds). (perf stage 6, step 1, 2026-12-21) The store is the journal's only way: the old
// path, the note arrays and tba_jnNotes with journal.hx's old tree, is retired. Where the store cannot run (the readers
// saying it is not to be used, the interface lacking what makes an object, the readers' list not the store's, a record
// that could not be pushed onto it) the journal is off for the session (THE JOURNAL OFF FOR THE SESSION, above).
#include "jstore.h"
#include "jreads.h"      // (perf stage 6, the shared game reads: the host, the reads family and its pins, THE NATIVE FAMILIES below)
#include "jskip.h"       // (perf stage 6, step 5a: the skip of a hand-off of timers only that owes the readers nothing, jt_hand)
#include "jsync.h"       // (perf/sync-native: the look family's walks and pins, THE LOOK FAMILY below)
#include <limits>
#include <string.h>
jt::Store *jt_s;
// (the shared game reads, part A1) the pinned functions' hashes as their reader files loaded (load_readers: jreads.h pin_scan),
// for the reads family's guard (jr_ready): a one-file reload updates that file's
static std::unordered_map<std::string, uint64_t> jr_pin_got;
static void sy_look(bool in);      // (a look begins or ends, around root_sync; THE LOOK FAMILY below)
static bool jt_ready;                 // the readers' side found and the store's functions loaded by them (jn_lookup)
static value *root_jnpre, *root_jnhanded, *root_jntext;
static std::unordered_map<unsigned long long, int32_t> jt_frid;      // a frame (rva, line): its text's string id in the store
static std::unordered_map<unsigned, int32_t> jt_fnid;                // a function (rva): its name's string id
static std::unordered_map<int, int32_t> jt_kid;                      // a hook's kind: its name's string id
static std::unordered_map<std::string, int32_t> jt_stk, jt_brk;      // a stack's (bracket's) records and lines: its id in the store
static value *jt_dmgv[5], *jt_truev, *jt_zerov, *jt_falsev;
static int32_t jt_k_timer;
static int jt_copies, jt_forced;      // this battle's kids lists made afresh by the dll in place of a reader's (jt_hand), and of them those the checker forced
// == perf stage 6 == (step 5b, dev\PLAN_stage6.md section 16; jstore.h THE BOUNDARY) THE BOUNDARY: timers kept out of the
// readers' list. jt_bound: on from the store's making (step 5: on by default; TBA_BOUND=0 in the environment keeps every record
// in the list, master's shape, for the byte-for-byte comparisons; read once). It needs attachment, the inputs and the strikes
// native (TBA_NATIVE naming them, or unset): their readers' own copies walk the list, and with the boundary on a native
// family's missing answer has no way back (journal_strikes.hx tba_jsMissed). The readers are told at each lookup (tba_jtOut).
// TBA_NATIVE naming the three is read here, once; whether each comes on is decided at every lookup, and one that comes up off
// with the boundary on turns the journal off for the session (nat_lookup, THE BOUNDARY NEEDS ITS FAMILIES; the 5b5 review's
// finding 1), since timers already kept out cannot be given back to the list.
// Per generation (0 the current battle's, 1 the last one's, swapped with the store's: jt_gen_turn): the game objects a and b
// of each record kept out, two by its number (Rec::ox), and the views of them the readers asked for (jt_view, made once a
// generation and held), by number. THE HAND-OFF'S RANGE: the hand-off's kept records as store places (from jt_ho_at, jt_ho_n
// of them, the store's adds being in a row) and of them the ones kept out (jt_ho_out), the one owner of the range for the
// rows (jt_rows_m), the inputs' rows (ji_in_rows_m), attachment (ja_solve_m) and the readers' k (the strikes' range and
// life's first record), read while the readers' call runs (jt_in_hand)
static bool jt_bound = true, jt_bound_fams = true;
static bool nat_on(const char *name);
static value *jt_ta[2], *jt_tv[2], *jt_nonev;
static std::vector<int32_t> jt_tvx[2];
static bool jt_in_hand; static int32_t jt_ho_at = -1, jt_ho_n = 0; static std::vector<int32_t> jt_ho_out;
enum { JF_STAMP, JF_FRAME, JF_KIND, JF_FLAGS, JF_A, JF_B, JF_I0, JF_I1, JF_DEPTH, JF_FRAMES, JF_BR, JF_TLINK, JF_TDEPTH, JF_CV, JF_FS, JF_FN, JF_PARENT,
       JF_ROOT, JF_KIDS, JF_CLAIMED, JF_CAUSE, JF_DMG, JF_INV, JF_RESISTED, JF_WHO, JF_NAME, JF_LANDED,
       JF_UNIT, JF_ICON, JF_ISDEAD, JF_ISDOWNED, JF_N };      // (perf stage 6, step 5a: tba_jnLook's unit and icon on a skipped hand-off's timers; a unit's isDead and isDowned, jreads.h F_DEAD and F_DOWNED)
static const char *const jt_fname[JF_N] = {"stamp", "frame", "kind", "flags", "a", "b", "i0", "i1", "depth", "frames", "br", "tlink", "tdepth", "cv", "fs", "fn", "parent",
                                           "root", "kids", "claimed", "cause", "dmg", "inv", "resisted", "who", "name", "landed",
                                           "unit", "icon", "isDead", "isDowned"};
static int jt_f[JF_N];
static int32_t jt_frame_id(unsigned rva, int line)
{
    unsigned long long key = ((unsigned long long)rva << 32) | (unsigned)line;
    auto it = jt_frid.find(key); if (it != jt_frid.end()) return it->second;
    char s[300]; _snprintf(s, sizeof s, "%s:%d", hooks_journal_recname(rva), line); s[sizeof s - 1] = 0;      // (pf_frame's text)
    int32_t id = jt_s->str(s, strlen(s)); jt_frid[key] = id; return id;
}
static int32_t jt_fn_id(unsigned rva)
{
    auto it = jt_fnid.find(rva); if (it != jt_fnid.end()) return it->second;
    const char *nm = hooks_journal_recname(rva); const char *c = strchr(nm, ':');      // (pf_fname's text)
    int32_t id = c ? jt_s->str(nm, (size_t)(c - nm)) : jt_s->str(nm, strlen(nm)); jt_fnid[rva] = id; return id;
}
static int32_t jt_kind_id(int idx)
{
    auto it = jt_kid.find(idx); if (it != jt_kid.end()) return it->second;
    const char *k = hooks_journal_kind(idx); int32_t id = jt_s->str(k, strlen(k)); jt_kid[idx] = id; return id;
}
// the readers' side, read with the readers (jn_lookup): the hand-off's two functions, the kinds list, the lists the cause
// frame is found by (pf_lists_read, already read), and the store's functions loaded by the readers. With the journal's
// readers loaded, any of them missing turns the journal off for the session (perf stage 6, step 1: THE JOURNAL OFF FOR THE
// SESSION, above; it was the old path throughout)
static void jt_lookup(bool jn)
{
    jt_ready = false;
    if (!jt_s) {
        jt_s = new jt::Store(); jt_k_timer = jt_s->kind_id("timer");
        { char e[8] = {0}; if (GetEnvironmentVariableA("TBA_BOUND", e, sizeof e)) jt_bound = e[0] != '0'; }      // == perf stage 6 == (step 5b: THE BOUNDARY, above; set before the store's first add, kept for its life)
        jt_bound_fams = nat_on("attach") && nat_on("inputs") && nat_on("strikes");      // (step 5: the families that walk timers native, or the boundary off: THE BOUNDARY WITH NO WAY BACK, journal_strikes.hx tba_jsMissed)
        jt_bound = jt_bound && jt_bound_fams;
        jt_s->set_out(jt_bound ? jt_k_timer : -1);
        for (int g = 0; g < 2; g++) { jt_ta[g] = hx_root(hx_array_new()); jt_tv[g] = hx_root(hx_array_new()); }
        for (int i = 0; i < JF_N; i++) jt_f[i] = hx_id(jt_fname[i]);
        for (int i = 0; i < 5; i++) jt_dmgv[i] = hx_root(hx_str(jt::dmg_text[i]));
        jt_truev = hx_root(hx_bool(true)); jt_zerov = hx_root(hx_int(0)); jt_falsev = hx_root(hx_bool(false));
        if (!pf_empty) pf_empty = hx_root(hx_str(""));      // (jt_hand's "" for a record with no cause frame and a timer's fs with none; before perf stage 6's step 1 jn_arr made it too)
    }
    value pre = 0, handed = 0, text = 0;
    if (jn && hx_objects() && pf_lists && pf_stack && run_script("tba_jnPre; tba_jnHanded; tba_jnText; tba_jnKinds; 1") == "1") { pre = hx_eval_value("tba_jnPre"); handed = hx_eval_value("tba_jnHanded"); text = hx_eval_value("tba_jnText"); }
    if (root_jnpre) *root_jnpre = pre; else root_jnpre = hx_root(pre);
    if (root_jnhanded) *root_jnhanded = handed; else root_jnhanded = hx_root(handed);
    if (root_jntext) *root_jntext = text; else root_jntext = hx_root(text);
    if (!pre) {
        run_script("tba_jtOn = false; 0");
        if (!jn) log_line("journal", "perf stage 2: the record store not used (the journal's readers not loaded)");
        else jn_off(std::string("the record store cannot run: ") + (!hx_objects() ? "the interface does not make objects" : !pf_lists ? "the cause frame's lists not read" : "the readers' hand-off functions not found"));
        return;
    }
    std::vector<int32_t> kinds; std::vector<int32_t> skip, core;
    value kl = hx_eval_value("tba_jnKinds");
    for (int i = 0, n = hx_array_size(kl); i < n; i++) { std::string k = hx_to_string(hx_array_i(kl, i)); kinds.push_back(jt_s->str(k)); }
    for (auto &p : pf_skip) skip.push_back(jt_s->str(p));
    for (auto &p : pf_core) core.push_back(jt_s->str(p));
    jt_s->set_kinds(kinds.data(), (int)kinds.size()); jt_s->set_lists(skip.data(), (int)skip.size(), core.data(), (int)core.size());
    std::string r = run_script("var L = Type.resolveClass(\"cpp.Lib\"); tba_jtAt = L.load(\"lime\", \"tba_jtAt\", -1); tba_jtTie = L.load(\"lime\", \"tba_jtTie\", -1); tba_jtRows = L.load(\"lime\", \"tba_jtRows\", -1); "
                               "tba_jtFade = L.load(\"lime\", \"tba_jtFade\", -1); tba_jtSpan = L.load(\"lime\", \"tba_jtSpan\", -1); tba_jtBattle = L.load(\"lime\", \"tba_jtBattle\", -1); "
                               "tba_jtOn = tba_jtAt != null && tba_jtTie != null && tba_jtRows != null && tba_jtFade != null && tba_jtSpan != null && tba_jtBattle != null; tba_jtOn ? 1 : 0");
    jt_ready = r == "1";
    if (jt_ready) jt_ready = run_script("var L = Type.resolveClass(\"cpp.Lib\"); tba_jtUse = L.load(\"lime\", \"tba_jtUse\", -1); tba_jtNear = L.load(\"lime\", \"tba_jtNear\", -1); "      // == perf stage 6 == (THE STORE ANSWERS THE WALKS, below)
                                        "tba_jtKinds = L.load(\"lime\", \"tba_jtKinds\", -1); tba_jtCarry = L.load(\"lime\", \"tba_jtCarry\", -1); tba_jtList = L.load(\"lime\", \"tba_jtList\", -1); "      // (step 5a: THE SKIP's questions)
                                        "tba_jtBound = L.load(\"lime\", \"tba_jtBound\", -1); tba_jtNewest = L.load(\"lime\", \"tba_jtNewest\", -1); "      // (step 5b's step 1: STORE PLACES AS THE READERS' MEASURE, THE STORE'S LATEST RECORD)
                                        "tba_jtLatest = L.load(\"lime\", \"tba_jtLatest\", -1); tba_jtLatestFrame = L.load(\"lime\", \"tba_jtLatestFrame\", -1); tba_jtNewestFrame = L.load(\"lime\", \"tba_jtNewestFrame\", -1); "
                                        "tba_jtView = L.load(\"lime\", \"tba_jtView\", -1); tba_jtCounts = L.load(\"lime\", \"tba_jtCounts\", -1); tba_jtTimers = L.load(\"lime\", \"tba_jtTimers\", -1); tba_jtKidsAll = L.load(\"lime\", \"tba_jtKidsAll\", -1); tba_jtMoveOut = L.load(\"lime\", \"tba_jtMoveOut\", -1); tba_jtWatch = L.load(\"lime\", \"tba_jtWatch\", -1); tba_jtEnded = L.load(\"lime\", \"tba_jtEnded\", -1); tba_jtEnds = L.load(\"lime\", \"tba_jtEnds\", -1); "      // == perf stage 6 == (step 5b: THE BOUNDARY)
                                        "tba_jtUse != null && tba_jtNear != null && tba_jtKinds != null && tba_jtCarry != null && tba_jtList != null && tba_jtBound != null && tba_jtNewest != null && tba_jtLatest != null && tba_jtLatestFrame != null && tba_jtNewestFrame != null"
                                        " && tba_jtView != null && tba_jtCounts != null && tba_jtTimers != null && tba_jtKidsAll != null && tba_jtMoveOut != null && tba_jtWatch != null && tba_jtEnded != null && tba_jtEnds != null ? 1 : 0") == "1";
    if (!jt_ready) { run_script("tba_jtOn = false; 0"); jn_off("the record store cannot run: the readers could not load its functions"); return; }
    run_script(jt_bound ? "tba_jtOut = true; 0" : "tba_jtOut = false; 0");      // == perf stage 6 == (step 5b: THE BOUNDARY told the readers at every lookup, journal.hx tba_jtOut)
    log_line("journal", "perf stage 2: the record store used: the tree, the index and the record rows made in the dll (%d kinds, the lists %d and %d prefixes; timers %s)%s%s",
             (int)kinds.size(), (int)skip.size(), (int)core.size(), jt_bound ? "kept out of the readers' list, step 5b's boundary" : !jt_bound_fams ? "in the readers' list (TBA_NATIVE leaves out attach, inputs or strikes, which the boundary needs)" : "in the readers' list (TBA_BOUND=0)",
             "",
             jn_off_why.empty() ? "" : "; but the journal is off for the session until a full reload of the readers finds its cause gone (THE JOURNAL OFF FOR THE SESSION)");      // (perf stage 6, step 1: a reload after the journal went off)
}
// (fix/float-stamps, 2026-12-22) A NUMBER FROM THE READERS, READ AS ANY WHOLE NUMBER. The one rule: every number the dll
// reads from a script value (an entry's argument, a record's field, a list's element) is read through jt_whole, and nothing
// else; an entry never tests hx_type for a number itself. An Int box is read as it is (first, so an Int costs what it did);
// a Float box holding a whole number in Int range as that Int (jstore.h jt::whole, the one copy of the test, which the test
// library runs too); anything else refused (ok false), and the entry answers as for a value it cannot read (a find takes none
// and the reader writes its jn_store row). Why: the interpreter boxes what its arithmetic gives (+ - * / %, ++ --, unary
// minus) as a Float for any value outside -1 to 255 (hxcpp 4.2.1 src/Dynamic.cpp:422-433), so a stamp, a place, a count or a
// battle number the readers worked out comes as a Float box; journal_life.hx tba_jlOwner's rt.stamp - 1 did, and an Int-only
// read lost 14 causes in his 2026-12-21 night session (dev\FAULTS.md, Closed, b0ef8ad). Offline: dev\journal_test\jstore.py
// _whole, through the test library's jt_whole
int32_t jt_whole(value v, bool *ok)
{
    int t = hx_type(v);
    if (t == 0xff) return hx_int_of(v);
    double d = 0; int32_t i = 0;
    if (t == 1 && hx_num_of(v, &d) && jt::whole(d, i)) return i;
    *ok = false; return 0;
}
// a record's stamp (INT32_MIN: none, or not a whole number), through jt_whole
static int32_t jt_stamp_of(value o) { bool ok = true; int32_t s = jt_whole(hx_get(o, jt_f[JF_STAMP]), &ok); return ok ? s : INT32_MIN; }
// which of the store's lists a readers' list is: 0 the current battle's, 1 the last one's, -1 neither (told by its count and its
// first and last stamps, as journal.hx told its lists: THE LIST TOLD BY ITS STAMPS)
int jt_gen(value list)
{
    if (hx_type(list) != 5) return -1;
    int n = hx_array_size(list);
    int32_t a = n ? jt_stamp_of(hx_array_i(list, 0)) : 0, b = n ? jt_stamp_of(hx_array_i(list, n - 1)) : 0;
    if (a == INT32_MIN || b == INT32_MIN) return -1;
    return jt_s->gen_of(n, a, b);
}
// == perf stage 6 == (step 5b) THE BOUNDARY (above). A battle's change or a reset in the store: the kept-out records' game
// objects and views follow their generation, and the hand-off's range is let go
static void jt_gen_turn()
{
    std::swap(jt_ta[0], jt_ta[1]); std::swap(jt_tv[0], jt_tv[1]); jt_tvx[0].swap(jt_tvx[1]);
    *jt_ta[0] = hx_array_new(); *jt_tv[0] = hx_array_new(); jt_tvx[0].clear();
    jt_ho_out.clear(); jt_ho_at = -1; jt_ho_n = 0;
    { static std::string last; std::string e = hooks_journal_ends(); if (e != last) { last = e; log_line("journal", "the timers' ends noted so far: %s", e.c_str()); } }      // (THE TIMERS' ENDS, below: the launch check's count)
}
static value nat_text(int32_t id);
// a view's frames: the stack's frames as the readers' texts, one list a stack, made once and held (as a record's are shared
// within a battle: ONE LIST A STACK)
static std::unordered_map<int32_t, value *> jt_vfr;
static value jt_view_frames(int32_t stack)
{
    auto f = jt_vfr.find(stack);
    if (f != jt_vfr.end()) return *f->second;
    value l = hx_array_new();
    for (int32_t id : jt_s->frames(stack)) hx_array_push(l, nat_text(id));
    if (jt_vfr.size() < 32768) jt_vfr[stack] = hx_root(l);
    return l;
}
// the view of a record kept out of the list, in generation g at store place at: an object with the fields the hand-off gave
// a record (its fields from the store, its game objects a and b, its kids the ones the list holds) and the ones
// tba_jnLook gives a timer (no unit, no name, no icon, landed, no who); made at the first ask a generation and held, so a
// reader's field on it stays (a timer's use, journal_strikes.hx jsU; its fade, journal.hx dvFade). 0: a record the list holds
static value jt_view(int g, int32_t at, bool make)
{
    const jt::Rec &r = jt_s->gen(g).recs[(size_t)at];
    if (r.ox < 0) return 0;
    std::vector<int32_t> &vx = jt_tvx[g];
    if ((size_t)r.ox < vx.size() && vx[(size_t)r.ox] >= 0) return hx_array_i(*jt_tv[g], vx[(size_t)r.ox]);
    if (!make) return 0;
    value none = jt_nonev ? *jt_nonev : hx_array_new(), ta = *jt_ta[g];
    int na = hx_array_size(ta); value va = 2 * r.ox < na ? hx_array_i(ta, 2 * r.ox) : 0, vb = 2 * r.ox + 1 < na ? hx_array_i(ta, 2 * r.ox + 1) : 0;
    value o = hx_obj_new();      // (the fields in the order the hand-off sets them: jt_hand)
    hx_set(o, jt_f[JF_STAMP], hx_int((int)r.stamp)); hx_set(o, jt_f[JF_FRAME], hx_int((int)r.frame)); hx_set(o, jt_f[JF_KIND], nat_text(r.kind)); hx_set(o, jt_f[JF_FLAGS], hx_int(r.flags));
    hx_set(o, jt_f[JF_A], va); hx_set(o, jt_f[JF_B], vb);
    hx_set(o, jt_f[JF_I0], hx_int(r.i0)); hx_set(o, jt_f[JF_I1], hx_int(r.i1)); hx_set(o, jt_f[JF_DEPTH], hx_int(r.depth));
    hx_set(o, jt_f[JF_FRAMES], jt_view_frames(r.stack)); hx_set(o, jt_f[JF_BR], none);
    hx_set(o, jt_f[JF_TLINK], hx_int((int)r.tlink)); hx_set(o, jt_f[JF_TDEPTH], hx_int(r.tdepth)); hx_set(o, jt_f[JF_CV], none);
    hx_set(o, jt_f[JF_FS], nat_text(jt_s->first_off_skip(g, at)));
    hx_set(o, jt_f[JF_FN], hx_int(r.fn)); hx_set(o, jt_f[JF_PARENT], hx_int(r.parent)); hx_set(o, jt_f[JF_ROOT], hx_int(r.root));
    value ks = none; const jt::Gen &G = jt_s->gen(g);
    jt_s->kids_g(g, at, [&](int32_t k) { if (G.recs[(size_t)k].lp < 0) return; if (ks == none) ks = hx_array_new(); hx_array_push(ks, hx_int((int)G.recs[(size_t)k].stamp)); });
    hx_set(o, jt_f[JF_KIDS], ks);
    hx_set(o, jt_f[JF_CLAIMED], *jt_zerov); hx_set(o, jt_f[JF_CAUSE], nat_text(r.cause)); hx_set(o, jt_f[JF_DMG], *jt_dmgv[r.dmg]); hx_set(o, jt_f[JF_INV], hx_int(r.inv));
    hx_set(o, jt_f[JF_UNIT], 0); hx_set(o, jt_f[JF_NAME], *pf_empty); hx_set(o, jt_f[JF_ICON], *jt_falsev); hx_set(o, jt_f[JF_LANDED], *jt_truev); hx_set(o, jt_f[JF_WHO], *pf_empty);
    if (vx.size() <= (size_t)r.ox) vx.resize((size_t)r.ox + 1, -1);
    vx[(size_t)r.ox] = hx_array_size(*jt_tv[g]); hx_array_push(*jt_tv[g], o);
    return o;
}
// the readers' object of the record at store place at in generation g: the list's (list: the readers' list for g), else
// its view (made when make); 0 none
static value jt_obj(value list, int g, int32_t at, bool make)
{
    if (at < 0 || at >= (int32_t)jt_s->gen(g).recs.size()) return 0;
    int32_t lp = jt_s->gen(g).recs[(size_t)at].lp;
    if (lp >= 0) return list && lp < hx_array_size(list) ? hx_array_i(list, lp) : 0;
    return jt_view(g, at, make);
}
// the copied values as tba_cvParse made them from the text: each "%.10g" read back (Std.parseFloat), "-" null
static value jt_cv(const JNote &n)
{
    value a = hx_array_new(); char b[40];
    for (int i = 0; i < n.ncv && i < JN_CV; i++) {
        double d = n.cv[i];
        if (d != d) { hx_array_push(a, 0); continue; }
        _snprintf(b, sizeof b, "%.10g", d); b[sizeof b - 1] = 0;
        char *e = b; double v = strtod(b, &e);
        hx_array_push(a, hx_float(e == b ? std::numeric_limits<double>::quiet_NaN() : v));
    }
    return a;
}
// the frames' list and the bracket's, shared within a battle as the old path's arrays shared them (ONE LIST A STACK)
static value jt_frames_list(const JNote &n, const std::string &fk)
{
    auto fi = pf_frl.find(fk);
    if (fi != pf_frl.end()) { pf_lsame++; return *fi->second; }
    value fr = hx_array_new();
    for (int i = 0; i < n.nfr; i++) hx_array_push(fr, pf_frame(n.fr_rec[i], n.fr_line[i]));
    pf_lmade++; if (pf_frl.size() < 32768) pf_frl[fk] = pf_lroot(fr);
    return fr;
}
static value jt_bracket_list(const JNote &n, const std::string &bk)
{
    auto bi = pf_brl.find(bk);
    if (bi != pf_brl.end()) return *bi->second;
    value br = hx_array_new();
    for (int i = 0; i < n.nbr; i++) { hx_array_push(br, hx_int(n.br_idx[i])); hx_array_push(br, hx_int(n.br_fn[i])); }
    if (pf_brl.size() < 32768) pf_brl[bk] = pf_lroot(br);
    return br;
}
// THE LOG'S ROWS MADE HERE: a row of the events list and the play log that this library makes is kept here until the frame's
// take (jn_after_look), and never made for the readers: their list, their two texts and the copy back were three things for
// the collector a row. at: how many rows the readers' list (tba_jnRows, the one tba_jtList last gave) held when it was made,
// so the two sets go out in the order they were made. A release keeps none
struct JnRow { int at; std::string kind, text; };
static std::vector<JnRow> jn_rows; static size_t jn_rows_n; static value *jn_rows_l;
void jn_row(const char *kind, const std::string &text)
{
    (void)kind; (void)text;
}
// a kid that could not be added to its parent's list: said once a session
static void jt_fault(const char *what)
{
    static bool said; if (said) return; said = true;
    log_line("journal", "perf stage 2: %s (said once)", what);
}
// == perf stage 6 == (step 5a) THE SKIP's parts the hand-off reads (jskip.h; jt_hand below, at its end): the kept records'
// stamps, frames and no-stack marks, whether every one is a timer, the first one's place; the skip itself (on the game's
// host, THE SHARED GAME READS below); the inputs and the strikes while their families are the dll's (nat_lookup sets
// jk_ji_on, jk_js_on, and jk_chk, the check, TBA_NATIVE_CHECK=1); whether this hand-off was skipped (pump_hist's count)
static std::vector<int32_t> jk_st, jk_fr; static std::vector<uint8_t> jk_ns; static bool jk_all_t; static int32_t jk_at;
static bool jk_skipped_now, jk_ji_on, jk_js_on;
static jk::Skip &jk_get();
static ji::Inputs *jk_inputs();
static js::Strikes *jk_strikes();
static value jt_rows_m(value *a, int n);
// the hand-off through the store (tba_jnPre asked first). Where the store cannot take it (the readers saying it is not to
// be used, their records list not the store's, a record the list took no push of) the journal is to be off for the
// session: jn_off_due, the journal turned off after the readers' call (jn_off_check; perf stage 6, step 1: it was the old
// path, to the battle's end). The store is given no cause place, first function or interpreter's mark: it finds them from
// the frames by its own rules (jstore.cpp), so the rules the game runs are the ones the offline tools test; pf_class's
// answers go only to the raw notes (the stage 2 reviews)
static void jt_hand(std::vector<JNote> &v, const std::string &meta)
{
    value pre = hx_call1(*root_jnpre, hx_str(meta.c_str()));      // (at a battle's start or end it calls tba_jtBattle)
    bool cok = hx_array_size(pre) >= 3; int code = cok ? jt_whole(hx_array_i(pre, 0), &cok) : -2; if (!cok) code = -2;      // (jt_whole, the one rule)
    value recs = code >= 0 ? hx_array_i(pre, 1) : 0, none = code >= 0 ? hx_array_i(pre, 2) : 0;
    char off[200] = {0};      // (why the journal is to be off; empty: it is not)
    if (code == -2) _snprintf(off, sizeof off - 1, "the readers' answer at the hand-off was not the battle's list (journal.hx tba_jnPre)");
    else if (code < 0) _snprintf(off, sizeof off - 1, "the readers said the record store is not to be used (journal.hx tba_jnPre: tba_jtOn false)");
    else if (jt_gen(recs) != 0) {
        if (hx_type(recs) != 5 || hx_array_size(recs) != 0) _snprintf(off, sizeof off - 1, "the readers' records list is not the store's (%d records)", hx_array_size(recs));
        else { jt_s->reset(-1); jt_gen_turn(); }      // (perf stage 6, step 5b: THE BOUNDARY's lists follow the generation)
    }
    jt_ho_out.clear(); jt_ho_at = -1; jt_ho_n = 0; jt_in_hand = false;      // == perf stage 6 == (step 5b: THE HAND-OFF'S RANGE, above)
    if (none) { if (jt_nonev) *jt_nonev = none; else jt_nonev = hx_root(none); }
    int nlist = 0;      // (THE BOUNDARY: the kept records the list holds, each an object in kept)
    bool up = (code & 1) != 0, js = (code & 2) != 0;
    value kept = hx_array_new();
    jk_st.clear(); jk_fr.clear(); jk_ns.clear(); jk_all_t = true; jk_at = -1; jk_skipped_now = false;      // == perf stage 6 == (step 5a: THE SKIP, below)
    int nmod = 0, nint = 0, nout = 0; size_t done = off[0] ? 0 : v.size();
    static std::string fk, bk; static std::vector<int32_t> ids;
    for (size_t i = 0; i < done; i++) {
        JNote &n = v[i];
        fk.assign((const char *)n.fr_rec, n.nfr * sizeof n.fr_rec[0]); fk.append((const char *)n.fr_line, n.nfr * sizeof n.fr_line[0]);
        bk.assign((const char *)n.br_idx, n.nbr * sizeof n.br_idx[0]); bk.append((const char *)n.br_fn, n.nbr * sizeof n.br_fn[0]);
        int32_t sid, bid;
        auto si = jt_stk.find(fk);
        if (si != jt_stk.end()) sid = si->second;
        else { ids.resize(n.nfr); for (int k = 0; k < n.nfr; k++) ids[k] = jt_frame_id(n.fr_rec[k], n.fr_line[k]); sid = jt_s->stack(ids.data(), n.nfr); jt_stk[fk] = sid; }
        auto bi = jt_brk.find(bk);
        if (bi != jt_brk.end()) bid = bi->second;
        else { ids.clear(); for (int k = 0; k < n.nbr; k++) { ids.push_back(n.br_idx[k]); ids.push_back(n.br_fn[k]); } bid = jt_s->bracket(ids.data(), (int)ids.size()); jt_brk[bk] = bid; }
        jt::Note jn;
        jn.stamp = (int32_t)n.stamp; jn.frame = (int32_t)n.frame; jn.kind = jt_kind_id(n.idx); jn.flags = n.flags; jn.i0 = n.ival[0]; jn.i1 = n.ival[1]; jn.depth = n.depth;
        jn.tlink = (int32_t)n.tlink; jn.tdepth = n.tdepth; jn.stack = sid; jn.brk = bid; jn.ci = jt::NO_CI; jn.f0 = -1; jn.interp = -1;      // (none given: the store's own rules)
        int why = jt_s->why(jn, up); bool keep = why == jt::W_KEEP;
        jt::Added a = jt_s->add(jn, keep, true);
        if (why == jt::W_MOD) nmod++; else if (why == jt::W_INTERP) nint++; else if (why == jt::W_OUTSIDE) nout++;
        if (!keep) continue;
        jk_st.push_back(jn.stamp); jk_fr.push_back(jn.frame); jk_ns.push_back((n.flags & 2) != 0 ? 1 : 0); if (jn.kind != jt_k_timer) jk_all_t = false;      // == perf stage 6 == (step 5a: THE SKIP, below)
        if (jk_at < 0) jk_at = a.at;      // == perf stage 6 == (step 5a: the first kept record's place, the store's own, as the offline host takes it; the architecture review of 2026-12-22, SHOULD-FIX 4)
        if (jt_ho_at < 0) jt_ho_at = a.at; jt_ho_n++;      // == perf stage 6 == (step 5b: THE HAND-OFF'S RANGE)
        if (a.lat < 0) {
            // == perf stage 6 == (step 5b) THE BOUNDARY: a record kept out of the list has no object, is on no kids list, and
            // keeps its game objects here, by its number, for its view (jt_view) and the polls
            value ta = *jt_ta[0]; int32_t ox = jt_s->rec(a.at).ox;
            while (hx_array_size(ta) < 2 * ox) hx_array_push(ta, 0);
            hx_array_push(ta, hooks_note_value(n.obj[0], n.root[0])); hx_array_push(ta, hooks_note_value(n.obj[1], n.root[1]));
            jt_ho_out.push_back(a.at);
            if (a.lres >= 0 && a.lres < hx_array_size(recs)) hx_set(hx_array_i(recs, a.lres), jt_f[JF_RESISTED], *jt_truev);      // (the add it shows resisted: a Resisted timer marks its fx.add, which the list holds)
            continue;
        }
        value fr = jt_frames_list(n, fk);
        value o = hx_obj_new();      // (the record's object as the old path's tba_jnNotes made it: its fields in its order)
        hx_set(o, jt_f[JF_STAMP], hx_int((int)n.stamp)); hx_set(o, jt_f[JF_FRAME], hx_int((int)n.frame)); hx_set(o, jt_f[JF_KIND], pf_kind(n.idx)); hx_set(o, jt_f[JF_FLAGS], hx_int(n.flags));
        hx_set(o, jt_f[JF_A], hooks_note_value(n.obj[0], n.root[0])); hx_set(o, jt_f[JF_B], hooks_note_value(n.obj[1], n.root[1]));
        hx_set(o, jt_f[JF_I0], hx_int(n.ival[0])); hx_set(o, jt_f[JF_I1], hx_int(n.ival[1])); hx_set(o, jt_f[JF_DEPTH], hx_int(n.depth));
        hx_set(o, jt_f[JF_FRAMES], fr); hx_set(o, jt_f[JF_BR], jt_bracket_list(n, bk));
        hx_set(o, jt_f[JF_TLINK], hx_int((int)n.tlink)); hx_set(o, jt_f[JF_TDEPTH], hx_int(n.tdepth));
        hx_set(o, jt_f[JF_CV], n.ncv > 0 ? jt_cv(n) : none);      // (the text is never empty when there are values: "%.10g" or "-" each)
        if (js && jn.kind == jt_k_timer) hx_set(o, jt_f[JF_FS], a.skip_ix >= 0 && a.skip_ix < n.nfr ? pf_fname(n.fr_rec[a.skip_ix]) : *pf_empty);      // (the store's first frame off the skip list)
        hx_set(o, jt_f[JF_FN], hx_int(a.fn)); hx_set(o, jt_f[JF_PARENT], hx_int(a.parent)); hx_set(o, jt_f[JF_ROOT], hx_int(a.root)); hx_set(o, jt_f[JF_KIDS], none);
        hx_set(o, jt_f[JF_CLAIMED], *jt_zerov); hx_set(o, jt_f[JF_CAUSE], a.cause_ix >= 0 ? hx_array_i(fr, a.cause_ix) : *pf_empty);
        hx_set(o, jt_f[JF_DMG], *jt_dmgv[a.dmg]); hx_set(o, jt_f[JF_INV], hx_int(a.inv));
        // THE RECORDS LIST IS THE DLL'S (tba_jtBattle made it), and the interface's push reaches only a list the dll made. A list
        // it does not reach turns the journal off for the session (perf stage 6, step 1; it was the old path to the battle's
        // end): the records already pushed in this hand-off are handed on, the rest left out, said
        if (!hx_push(recs, o)) {
            _snprintf(off, sizeof off - 1, "a record could not be added to the readers' records list (%d records)", hx_array_size(recs));
            done = i; log_line("journal", "perf stage 2: %d notes of frame %ld left out of the journal: the readers' records list took no more", (int)(v.size() - i), (long)n.frame);
            break;
        }
        int nr = hx_array_size(recs); nlist++;
        // (perf stage 6, step 5b: THE BOUNDARY) the parent's place in the list (a.lpar), or a kept-out parent's view, when the
        // readers have one (a view made later takes its kids from the store); the same as the store's places with it off
        value p = a.lpar >= 0 && a.lpar < nr ? hx_array_i(recs, a.lpar) : (a.lpar < 0 && a.par >= 0 ? jt_view(0, a.par, false) : 0);
        if (p) {      // (a list of its own first: ONE EMPTY LIST)
            // the kid's stamp onto its parent's kids. A list the dll made takes the interface's push. The one empty list, and a
            // list a reader made (capture-words' pairing, capture-values' snapshot), are replaced: a new list of the dll's with
            // the kids before and this one, set on the parent, as a field set on the dll's own objects is (every record here is one)
            value ks = hx_get(p, jt_f[JF_KIDS]); int nk = hx_array_size(ks); value kid = hx_int((int)n.stamp);
            const bool force = false;
            if (nk == 0 || force || !hx_push(ks, kid)) {
                value nl = hx_array_new();
                for (int k = 0; k < nk; k++) hx_array_push(nl, hx_array_i(ks, k));
                hx_array_push(nl, kid); hx_set(p, jt_f[JF_KIDS], nl);
                if (nk > 0) { jt_copies++; if (force) jt_forced++; }
                if (hx_array_size(hx_get(p, jt_f[JF_KIDS])) != nk + 1) jt_fault("a kid could not be added to its parent's list");
            }
        }
        if (a.lres >= 0 && a.lres < nr) hx_set(hx_array_i(recs, a.lres), jt_f[JF_RESISTED], *jt_truev);      // (step 5b: the list's place)
        hx_array_push(kept, o);
    }
    {      // == perf stage 6 == (step 5b's step 1; the architecture review's note 2) A GENERATION GONE BAD (jstore.h): from here to the
        // battle's end its bounds answer -2 (the readers' scans by count take no record, each with its row: journal.hx
        // tba_jnLo, tba_jtMiss) and its finds go by halving. Said once, with why
        int32_t bs, blo, bhi; int bw = jt_s->take_bad(bs, blo, bhi);
        if (bw != jt::BAD_NONE)
            log_line("journal", "perf stage 6: the battle's record index is off from stamp %ld (first stamp %ld, last indexed %ld): %s; its finds go by halving and its bounds by count answer none to the battle's end",
                (long)bs, (long)blo, (long)bhi, bw == jt::BAD_SPAN ? "the stamp is more than 16,000,000 past the battle's first" : "the stamp is out of order or repeated");
    }
    for (size_t i = 0; i < v.size(); i++) {
        if (i < done) PF_COUNT(v[i]);
    }
    for (auto &n : v) { hooks_release_root(n.root[0]); hooks_release_root(n.root[1]); }
    PF_MARK(1); PF_SEE(CP_BUILD, 1);
    if (off[0]) jn_off_due = off;
    if (!off[0] || hx_array_size(kept) > 0) {      // (the records already pushed, when a push failed, are handed on as any)
        // == perf stage 6 == (step 5a) THE SKIP (jskip.h; dev\PLAN_stage6.md section 16.2): a hand-off of timers only that owes
        // the readers nothing is not handed to them. Its records are in the list and their parents' kids already; here each
        // takes the fields tba_jnLook gives a timer, its jn_rec row goes into the readers' rows list (tba_jnPre's answer: the
        // list the take made, the dll's, so the push reaches it; one that takes no push calls the readers), and its counts
        // and newest are carried (jk::Skip). With the check (TBA_NATIVE_CHECK=1) the readers are called anyway, with the rows
        // the dll would have written, and journal.hx tba_jnSkipCheck compares what the hand-off wrote
        jk::Skip &K = jk_get();
        jk::Hand ho; ho.n = (int)jk_st.size(); ho.timers = jk_all_t; ho.at = jk_at; ho.bits = code; ho.stamps = jk_st.data(); ho.frames = jk_fr.data(); ho.nostack = jk_ns.data();
        int why = off[0] || hx_array_size(kept) + (int)jt_ho_out.size() != ho.n ? (int)jk::O_KIND : K.owed(ho, jk_inputs(), (code & jk::B_STRIKES) ? jk_strikes() : nullptr);      // (step 5b: the list's records and the ones kept out of it, every kept record: a note the list took no more of is owed, THE BOUNDARY)
        jt_in_hand = true;      // (step 5b: THE HAND-OFF'S RANGE read, the skip's rows and the readers' call)
        if (why == jk::O_NONE) {
            for (int i = 0; i < nlist; i++) {      // (journal.hx tba_jnLook on a timer: no unit, no name, no icon, landed, no who; step 5b: on the list's alone, a kept-out record's view takes them at its making)
                value o = hx_array_i(kept, i);
                hx_set(o, jt_f[JF_UNIT], 0); hx_set(o, jt_f[JF_NAME], *pf_empty); hx_set(o, jt_f[JF_ICON], *jt_falsev); hx_set(o, jt_f[JF_LANDED], *jt_truev); hx_set(o, jt_f[JF_WHO], *pf_empty);
            }
            value a2[2] = {kept, recs}; jt_rows_m(a2, 2);
            K.skipped(ho, nmod, nint, nout); jk_skipped_now = true;
        }
        if (!jk_skipped_now) {
            jk::Carry c = K.called(ho);
            value k = hx_array_new(); hx_array_push(k, kept); hx_array_push(k, hx_int(nmod + c.mod)); hx_array_push(k, hx_int(nint + c.interp)); hx_array_push(k, hx_int(nout + c.outside));
            int32_t more[3]; jk::pack(c, more);      // (THE ONE PACKER, jskip.h: k[4] to k[6])
            for (int32_t x : more) hx_array_push(k, hx_int((int)x));
            hx_array_push(k, 0);      // (k[7]: a place kept)
            // == perf stage 6 == (step 5b: THE HAND-OFF'S RANGE) k[8], k[9]: the hand-off's first record's stamp and frame when it
            // is kept out of the list (life's frame begins there: journal.hx tba_jnHanded), else 0; k[10], k[11]: its first and
            // last records' stamps, every one counted (the strikes' answer for the range), 0 none
            const jt::Rec *f0 = jt_ho_n > 0 ? &jt_s->rec(jt_ho_at) : nullptr, *fz = jt_ho_n > 0 ? &jt_s->rec(jt_ho_at + jt_ho_n - 1) : nullptr;
            bool fo = f0 && f0->lp < 0;
            hx_array_push(k, hx_int(fo ? (int)f0->stamp : 0)); hx_array_push(k, hx_int(fo ? (int)f0->frame : 0));
            hx_array_push(k, hx_int(f0 ? (int)f0->stamp : 0)); hx_array_push(k, hx_int(fz ? (int)fz->stamp : 0));
            int nso = 0; for (int32_t p : jt_ho_out) if (jt_s->rec(p).flags & 2) nso++;
            hx_array_push(k, hx_int(nso));      // (step 5b's step 5: k[12], the no-stack count of its records kept out of the list, which the readers count as their own: a carry holds only skipped hand-offs')
            K.watched(0);      // (life's watched units: forgotten until the readers' answer gives them, so a call that raises leaves none)
            value ans = hx_call1(*root_jnhanded, k);
            K.watched(hx_type(ans) == 5 ? (jr::Obj)ans : 0);
        }
        jt_in_hand = false;
    }
    PF_MARK(2); PF_SEE(CP_READERS, 2);
}
static void jn_hand(std::vector<JNote> &v)
{
    s_jnp = &v;
    if (!v.empty() && hooks_journal_live() && jn_loaded && jt_ready && root_jnpre && !hx_is_null(*root_jnpre)) {      // (perf stage 6, step 1: the store's hand-off, the only one; without it the journal is off, jt_lookup)
        std::string ex = hx_guard([](void *) {
            PF_START();      // == perf == THE HAND-OFF'S PARTS, above
            std::string meta = hooks_journal_meta();      // (perf stage 2: made first, for the store's hand-off)
            meta += hooks_pf_meta();      // == perf == the notes the hooks left out (" pf:", before capture-values' " cv:", which journal.hx reads as the text's end)
            meta += hooks_cv_meta();      // (capture-values, 2026-12-12) its counts, one " cv:" word at the end (journal.hx CAPTURE-VALUES finds it by its prefix)
            jt_hand(*s_jnp, meta);      // == perf stage 2 == (THE RECORD STORE IN THE DLL, above)
        }, 0);
        jt_in_hand = false;      // == perf stage 6 == (step 5b: a call that raised leaves the hand-off's range unread)
        if (!ex.empty()) {
            if (jn_hand_faults < 20) log_line("journal", "the journal's readers raised an exception at frame %ld: %s", g.frames, ex.c_str());
            if (++jn_hand_faults == 30) jn_pause("", ex);      // (== perf stage 6 ==: jn_pause)
        }
        jn_off_check();      // == perf stage 6 == (step 1: THE JOURNAL OFF FOR THE SESSION, above)
        nat_pause_check();      // == perf stage 6 ==
    }
    for (auto &n : v) { hooks_release_root(n.root[0]); hooks_release_root(n.root[1]); }   // (already let go when the list was made; otherwise here)
    v.clear();
}
// == perf == (round 2, 2026-12-12; dev\REBUILD_perf_2026-12-12.md "Round 2") THE HEALTH ROW IN THE LOG, IN PIECES. A row
// logged here goes through log_line, whose line holds 4,095 characters: battle 2's jn_health row of the phase scene ran past
// it, and its tail was lost from Chronophone.log (seen live: a 4,122-character line, cut). The row itself is whole: the
// bridge's list, /events, the harness's events.tsv and the ride's play log keep every character (read: bridge.cpp
// event_row and play_write; seen: a 4,072-character jn_health row in events.tsv); "tbh.py events" prints only the
// first 300 of each, a display cut. So the row is not split; its log line is: pieces of at most 3,000 characters, each cut
// just before a "; " where one falls in its last 3,000, the first "jn_health ...", the rest "jn_health (more) ...", the
// pieces end to end the row as it was. A row of 3,000 characters or fewer is one line, as before. No reader reads this row
// from Chronophone.log (read: dev\, every .py)
static void jn_log_row(const std::string &name, const std::string &d)
{
    const size_t lim = 3000; size_t at = 0; bool first = true;
    do {
        size_t end = d.size();
        if (end - at > lim) { size_t cut = d.rfind("; ", at + lim); end = (cut != std::string::npos && cut > at) ? cut : at + lim; }
        log_line("journal", first ? "%s %s" : "%s (more) %s", name.c_str(), d.substr(at, end - at).c_str());
        at = end; first = false;
    } while (at < d.size());
}
// one row to the events list and the play log, and what a battle's first and last rows set going
static void jn_emit(const std::string &name, const std::string &detail)
{
    event_row(name.c_str(), detail);
    if (name == "jn_health" || name == "jn_disagree") jn_log_row(name, detail);      // == perf == (round 2: THE HEALTH ROW IN THE LOG, IN PIECES, above)
    if (name == "jn_set") PF_BATTLE_START();      // == perf == (part 4: THE BATTLE'S MEMORY)
    if (name == "jn_health") { PF_BATTLE_END(); pf_share_end(); }      // == perf == (round 3: THE SLOW FRAME'S ROW's count; part 4: ONE LIST A STACK's lists let go)
}
// after a frame's look: the take (journal.hx tba_jnTake), only in a frame that brought a record or ran a look (went): nothing
// else changes what it reads. Then the rows, the readers' and those made here, in the order they were made
static void jn_after_look(bool went)
{
    jn_log_why();
    if (!hooks_journal_live() || !root_jntake || hx_is_null(*root_jntake)) return;
    static value s_rows; s_rows = 0;
    if (went) {
        std::string ex = hx_guard([](void *) { s_rows = hx_call1(*root_jntake, hx_int((int)g.frames)); }, 0);
        nat_pause_check();      // == perf stage 6 == (a native family asked in the take)
        if (!ex.empty()) {
            if (jn_hand_faults < 20) log_line("journal", "tba_jnTake raised an exception at frame %ld: %s", g.frames, ex.c_str());
            if (++jn_hand_faults == 30) jn_pause("", ex);      // (== perf stage 6 ==: jn_pause)
            return;
        }
        int n = hx_is_null(s_rows) ? 0 : hx_array_size(s_rows); size_t at = 0;
        for (int i = 0; i < n; i++) {
            while (at < jn_rows_n && jn_rows[at].at <= i) { jn_emit(jn_rows[at].kind, jn_rows[at].text); at++; }
            value r = hx_array_i(s_rows, i); if (hx_array_size(r) >= 2) jn_emit(hx_to_string(hx_array_i(r, 0)), hx_to_string(hx_array_i(r, 1)));
        }
        for (; at < jn_rows_n; at++) jn_emit(jn_rows[at].kind, jn_rows[at].text);
        jn_rows_n = 0;
    }
    s_rows = 0;
}
// ---- (2026-12-11, rebuild/fastfix-native) A FULL RELOAD STARTS THE FAULTS OVER (the native review of f1c27a8, finding 1).
// The faults above were counted for the whole session, and nothing lifted the pause: Shift+F5 reloaded the readers but
// jn_lookup saw the journal paused and kept every family off, until a restart. Now, once every reader file has run again
// (journal.hx's state and every family's made afresh, as at launch), the count goes back to 0, and a pause is lifted: the
// hooks make notes again (hooks_journal_resume), and jn_lookup sets again, from the settings, every reader flag
// jn_paused_off turned off and the trait stack's old argument notes (jn_pics_set). Called after the readers loaded and
// before tba_init, the launch's order, so the journal then runs exactly as at launch. Not after one file's reload (the
// dev bridge's /reload?file=): the other files' state, journal.hx's among them, is the paused one. The journal is not
// resumed at a battle's start without a reload: while paused, the hand-off and tba_jnTake are not called, so journal.hx's
// battle (tba_jnB) stays the one that faulted; resumed there, its first hand-off would close that battle over the state
// the faults came from, and a throw there leaves tba_jnB unchanged, so every frame would fault again and the journal
// would pause again within 30 frames, in every battle. Nor does the native side know when a battle starts. (perf stage 6,
// step 1) A journal off for the session (THE JOURNAL OFF FOR THE SESSION, above) is lifted the same way, its cause cleared
// first: the lookup the lift makes turns it off again at once, with its line, when the store still cannot run.
static bool s_jn_resumed;    // a pause was lifted by the reload being made (reload_key's line)
static bool jn_reload_resume()
{
    int faults = jn_hand_faults; jn_hand_faults = 0;
    if (!hooks_journal_paused()) {      // (off for the session is always paused too)
        hooks_journal_unwatch();      // (perf/sync-native step 2 (b): the reloaded readers ask their timers' ends afresh; a pause lifted clears the whole table, below)
        if (faults) log_line("journal", "the readers reloaded: their fault count set back to 0 (it was %d of 30)", faults);
        return false;
    }
    if (!jn_off_why.empty() && jn_paused_at == g.frames) { log_line("journal", "the readers reloaded, but the journal stays off: %s", jn_off_why.c_str()); return false; }      // (the fix review's note B: turned off by this reload's own lookup, its cause just tested; lifted, the lookup below would write a second jn_off row)
    std::string off = jn_off_why; jn_off_why.clear(); jn_off_due.clear();      // == perf stage 6 == (step 1: off lifted as a pause is; its cause tested again by the lookup below)
    hooks_journal_resume(); jn_lookup();
    if (!jn_off_why.empty()) { log_line("journal", "the readers reloaded, but the journal stays off: %s", jn_off_why.c_str()); return false; }      // (jn_off said so again, with its row)
    char t[512];
    if (!off.empty()) _snprintf(t, sizeof t, "on again after a full reload of the readers at frame %ld, its cause gone; off since frame %ld (%s); every family set again from the settings, as at launch", g.frames, jn_paused_at, off.c_str());
    else _snprintf(t, sizeof t, "resumed by a full reload of the readers at frame %ld; paused since frame %ld, after 30 faults in its readers; every family set again from the settings, as at launch", g.frames, jn_paused_at);
    t[sizeof t - 1] = 0;
    log_line("journal", "the journal %s", t);
    event_row("jn_resumed", t);
    jn_paused_at = -1; s_jn_resumed = true;
    return true;
}
// the pump is running: a journal note made now comes from a call the mod made (flag 1), never from the game
struct JnInPump { JnInPump() { jn_in_pump = 1; } ~JnInPump() { jn_in_pump = 0; } };
// Runs every reader file in order. Each must answer
// "tba ok", its last line, or the load stops there and says which file and what the interpreter said.
static bool load_readers(std::string &why, const std::string &only = std::string())
{
    int ran = 0;
    jk_get().mark(only.empty());      // == perf stage 6 == (step 5a: THE SKIP: a load is a mark; a load of every file lets go of all it carries, jskip.h)
    for (auto &f : reader_files()) {
        if (!only.empty() && f.name != only) continue;
        if (f.missing) { why = f.name + ": the file could not be read"; return false; }
        std::string r = run_script(f.text); ran++;
        if (r != "tba ok") {
            jr::pin_fail(f.name, f.text.data(), f.text.size(), jr_pin_got);      // (A1's correctness review, SHOULD-FIX 1: the file may have defined a pinned function before it stopped, so the reads family's guard refuses its pins until it loads whole)
            why = f.name + ": " + (r.empty() ? "no answer" : r); return false;
        }
        jr::pin_scan(f.name, f.text.data(), f.text.size(), jr_pin_got);      // (perf stage 6, the shared game reads: the pinned functions as this file loaded, for the reads family's guard)
    }
    if (ran == 0) { why = only.empty() ? std::string("no reader files") : "no reader file named " + only; return false; }
    value f = hx_eval_value("tba_sync");
    if (hx_is_null(f)) { why = "tba_sync missing"; return false; }
    if (root_sync) *root_sync = f; else root_sync = hx_root(f);
    value fe = hx_eval_value("tba_events"), fk = hx_eval_value("tba_key");
    if (root_events) *root_events = fe; else root_events = hx_root(fe);
    if (root_key) *root_key = fk; else root_key = hx_root(fk);
    value fb = hx_eval_value("tba_brOk");
    if (root_brok) *root_brok = fb; else root_brok = hx_root(fb);
    value fw = hx_eval_value("tba_brWhy");
    if (root_brwhy) *root_brwhy = fw; else root_brwhy = hx_root(fw);
    value fm = hx_eval_value("tba_mcDirs");
    if (root_mcdirs) *root_mcdirs = fm; else root_mcdirs = hx_root(fm);
    pump_push_settings();
    run_script(hold_ready() ? "tba_brAvail = true; 0" : "tba_brAvail = false; 0");   // the walk and the branch mode are offered only when the hold is fully placed
    // the map's points of interest (the settings file's kinds) and its marks (the marks file); both texts hold only
    // letters, digits, spaces, commas, minus, underscore and the "|" between lines (settings.cpp)
    run_script(std::string("tba_poiKinds = \"") + settings.map_points + "\"; tba_mkFile = \"" + marks_read() + "\"; tba_mkLoad(); 0");
    jn_lookup();
    return true;
}


// THE SETTINGS THE READERS FOLLOW, handed to them as their globals: when the readers load, and again after every change
// the settings menu makes (settings_menu.cpp), so a change applies at once. The readers read these globals each time
// they compose a line; nothing of theirs is reset. (map_points_of_interest is handed over with the marks, at load only:
// the menu does not change it.)
void pump_push_settings()
{
    { char cfg[400]; _snprintf(cfg, sizeof cfg, "tba_verbosity = %d; tba_asDrawn = %s; tba_hpOnHighlight = %s; tba_reportOrder = %d; tba_counterInReview = %s; tba_placeWords = %s; tba_sideWords = %s; tba_panelAuto = %s; tba_targetDetail = %d; tba_multiDetail = %d; 0", settings.combat_verbosity, settings.combat_as_drawn && settings.combat_verbosity >= 2 ? "true" : "false", settings.hp_on_highlight ? "true" : "false", settings.turn_order_reports, settings.class_counters ? "true" : "false", settings.place_words ? "true" : "false", settings.side_words ? "true" : "false", settings.panel_auto ? "true" : "false", settings.target_detail, settings.multi_target_detail); run_script(cfg); }   // the settings the readers follow (combat_as_drawn: each number as the game draws it, at combat_verbosity 2 and 3 only)
    run_script(settings.map_walk_one_node ? "tba_mwOne = true; 0" : "tba_mwOne = false; 0");   // the walk's step: one node, or the run to the next fork (map.hx)
    run_script(settings.ally_target_hp ? "tba_allyTargetHp = true; 0" : "tba_allyTargetHp = false; 0");   // an ally target's HP as numbers, not its colour (core.hx)
    { char mc[80]; _snprintf(mc, sizeof mc, "tba_mapCursor = %d; tba_mapNoWrap = %s; 0", settings.map_cursor, settings.map_no_wrap ? "true" : "false"); mc[sizeof mc - 1] = 0; run_script(mc); }   // the game's cursor on the plain arrows: the hem, following the lines, no wrapping (map.hx)
    { char ma[48]; _snprintf(ma, sizeof ma, "tba_multiAll = %d; 0", settings.multi_target_all); ma[sizeof ma - 1] = 0; run_script(ma); }   // a Confirm step covering a whole side: the side, the names, or the full list (core.hx tba_confirmCover)
    { char gn[48]; _snprintf(gn, sizeof gn, "tba_groupedNames = %d; 0", settings.grouped_names); gn[sizeof gn - 1] = 0; run_script(gn); }   // a line joining several units: a shared base name once, or every name whole (battle.hx, GROUPED NAMES)
    // (perf stage 6, before step 3, 2026-12-21) a recorded setting may have changed (verbosity and as_drawn from the menu,
    // which is open in a battle too; any of them at a reader load): the next hand-off in a battle (a frame with notes:
    // jn_hand) hands the battle's settings to the dll again, and with journal_replay_log writes a later settings row if they
    // differ (journal.hx tba_jrSetAgain, tba_jrSetRow). At a load the readers have just run; a first hand-off hands them anyway
    run_script("tba_jrSetAgain = true; 0");
    jk_get().mark(false);      // == perf stage 6 == (step 5a: THE SKIP: a settings push is a mark)
}

// THE SETTINGS MENU OPENS (settings_menu.cpp): the mod's holds on the game's input let go, quietly (no "Free
// movement": the menu's line is what is said). The pad's branch mode ends; the walk's and the panel review's leases end
// and their marked arrows are forgotten. None is taken again while the menu is open (pump_tick); the menu's hold on
// input (keys.cpp) keeps every press from the game instead. After the menu closes they come back as before, at the next
// frame in which their checks pass.
void pump_menu_opens()
{
    mode_end("the settings menu opened", false);
    walk_disarm("the settings menu opened");
    if (panel_armed) { hold_drop_panel(); panel_armed = false; }
    keys_panel_forget(); keys_map_forget();
}



static void fail(const std::string &what)
{
    g.failed = true;
    hooks_roots_clear();      // (2026-12-06) the pump stops here for the session and hands nothing on, so nothing noted may stay held for the collector
    log_line("FAULT", "start-up failed: %s", what.c_str());
    speech_direct(std::string(TBA_NAME) + " cannot run on this version of the game: " + what + ". The mod will stay silent.", true);
}

static void startup()
{
    g.started = true;
    unsigned long long r = names_rva("Type.resolveClass");
    if (!r) { fail("the function Type.resolveClass was not found by name"); return; }
    hx_set_resolver(r);
    std::string why;
    if (!hx_console_init(why)) { fail(why + " is missing"); return; }
    bool loaded = load_readers(why);
    if (!loaded) { fail("the readers script did not load (" + why + ")"); return; }
    // the self-check: every class and field name the readers need, checked by the readers themselves
    std::string missing = run_script("tba_selfcheck()");
    hooks_roots_init();      // (2026-12-05) the collector's roots for the noted objects, made here on the game's thread before any hook can note
    std::string hooks_missing; bool hooks_ok = hooks_install(hooks_missing);
    { bool on = jn_switches(jn_loaded); jn_log_why();
      log_line("journal", "%s; replay inputs in the play log (journal_replay_log %d): %s", on ? (hooks_journal_stacks() ? "on, every family" : "on, but for the pictures: the trait stack's hooks not placed") : (!hooks_journal_live() ? jn_not_live() : "off, the journal's readers not loaded"), settings_journal_replay_log, settings_journal_replay_log ? "on" : "off"); }   // (dev\REPLAY_INPUTS.md)
    bool keys_ok = keys_install();
    run_script(hold_ready() ? "tba_brAvail = true; 0" : "tba_brAvail = false; 0");
    handle_records(hx_eval_value("tba_init()"));
    std::string line;
    if (settings.greeting) line = std::string(TBA_NAME) + " " + TBA_VERSION + (g.dev ? ", dev build." : ".");
    if ((!missing.empty() && missing != "null") || !hooks_ok || !keys_ok) {
        line += std::string(line.empty() ? TBA_NAME : "") + " This version of the game differs from the one the mod was made for. Not available: ";
        std::string list = (missing == "null") ? "" : missing;
        if (!hooks_ok) { if (!list.empty()) list += "; "; list += hooks_missing; }
        if (!keys_ok) { if (!list.empty()) list += "; "; list += "the mod's keys and the stop on key press"; }
        line += list + ". The rest will work.";
        log_line("FAULT", "self-check: %s", list.c_str());
    } else log_line("pump", "self-check passed: every name found");
    if (!line.empty()) { speech_hold("greeting", false, line); speech_defer_interrupts(); }
    greeted = true;
    pump_request_sync(2);
    log_line("pump", "started at frame %ld", g.frames);
}

void pump_tick()
{
    JnInPump jn_pumping;     // (2026-12-10, hooks stage 1) the journal's notes made from here on come from calls the mod made
    if (g.failed) return;
    if (!g.started) {
        if (g.frames < 30 || !names_done()) return;   // let the game finish its own start-up first
        std::string ex = hx_guard([](void *) { startup(); }, 0);
        if (!ex.empty()) fail("the game raised an exception during the mod's start-up (" + ex + ")");
        speech_flush();
        return;
    }
    // THE SETTINGS MENU (settings_menu.cpp, key_settings): while it is open every key is the menu's and the game gets
    // none (keys.cpp, THE SETTINGS MENU'S HOLD ON INPUT); the game and the readers go on, and their lines go to the
    // speech history unspoken. So, for this frame's keys: no look for the player's input, no branch mode, walk or panel
    // lease, no cancel for the readers, no reader key, no text field (nothing types while the menu holds input).
    bool menu = settings_menu_open();
    KeyDrain kd; keys_drain(kd, text_entry && !menu);
    if (kd.any_input) { speech_stop(); if (!menu) { pump_request_sync(3); } }
    else if (kd.look && !menu) { pump_request_sync(3); }  // a held direction or page key repeating: look, as for a press, but let the line already said finish (EDGE REPEAT)
    bool walk_live = hold_armed();                    // the walk's lease as the game found it this frame: was a Ctrl and arrow press kept from the game?
    if (!menu) {
        mode_frame(kd);                               // the branch mode: its checks, then the hold's lease for this frame
        walk_frame(kd);                               // the walk on Ctrl: its check, then its lease for the next frame
        panel_frame(kd);                              // the panel review on Ctrl and the arrows (setting panel_ctrl_arrows): its lease wherever the walk's is not
    }
    if (kd.cancel && !menu) run_script("tba_cancelSeen = 3; 0");     // the next looks know a cancel was pressed (the battle status screen says "back to" its fighter)
    // EDGE REPEAT (owner ruling, 2026-12-03): the directions whose fresh press the game read this frame through a
    // just-pressed question (hooks.cpp, hold_query), for this frame's look (core.hx, tba_navRead). A question the hold
    // answered for the walk or the branch mode is never one of them.
    { long dr = hooks_take_dir_reads(); if (dr) { char t[48]; _snprintf(t, sizeof t, "tba_navJp = %ld; 0", dr); t[sizeof t - 1] = 0; run_script(t); pump_request_sync(1); } }
    // (2026-12-10, item 20, THE DOUBLED BUTTON in keys.cpp) the count of fresh direction presses the game has had, handed
    // over when it moves: the edge repeat says a selection again only for a press made since its line was said
    { static long last_presses = -1; long np = keys_dir_presses(); if (np != last_presses) { last_presses = np; char t[48]; _snprintf(t, sizeof t, "tba_navPress = %ld; 0", np); t[sizeof t - 1] = 0; run_script(t); } }
    // A HELD SLIDER LET GO (2026-12-07, batch 3 item 45): the directions let go since the last frame, for this frame's
    // look (core.hx, the slider); a release is no input (it stops no speech), only a reason to look
    { long du = hooks_take_dir_releases(); if (du) { char t[48]; _snprintf(t, sizeof t, "tba_navUp = %ld; 0", du); t[sizeof t - 1] = 0; run_script(t); pump_request_sync(1); } }
    // (2026-12-07, the batch 3 review's finding 7) the slider's own steps since the last frame (its change callback's
    // calls, hooks.cpp HOOK_STEPS), for this frame's look: the held slider's count follows the game's steps, not the looks
    {
        long ss = hooks_take_steps(); if (ss) { char t[48]; _snprintf(t, sizeof t, "tba_slHook = %ld; 0", ss); t[sizeof t - 1] = 0; run_script(t); pump_request_sync(1); }
    }
    for (int a : kd.actions) {
        if (a == ACT_SETTINGS) { if (!settings_menu_open()) pump_menu_opens(); settings_menu_toggle(); }   // the settings menu opened (its holds let go first) or closed
        else if (a >= ACT_MENU && a < ACT_READER_KEY) { if (settings_menu_open()) settings_menu_key(a - ACT_MENU); }
        else if (a == ACT_HISTORY_PREV) history_prev();
        else if (a == ACT_HISTORY_NEXT) history_next();
        else if (a == ACT_HISTORY_NEWEST) history_newest();
        else if (a == ACT_REPEAT) history_repeat();
    }
    long flags = hooks_take_flags();
    if (flags) pump_request_sync(2);
    static std::vector<ObjNote> s_objs; static std::vector<int> s_keys; static std::vector<ArgNote> s_args;
    static std::vector<JNote> s_jn;
    hooks_take_journal(s_jn);     // the journal's notes first: hooks_take_notes changes the roots' bank for both
    // a record asks for this pump's look and the next's (what is drawn may follow its call by a frame); a timer's start alone does not (its end is a record of its own), and what waits on
    // anything else asks for its own next look (battle.hx tba_syncBattle)
    for (const JNote &n : s_jn) if (strcmp(hooks_journal_kind(n.idx), "timer") != 0) { pump_request_sync(2); break; }
    hooks_take_notes(s_objs, s_args); s_keys.clear();
    // THE MAP CURSOR: the directions whose marked plain arrow the hold kept from the game's reading of it this frame. A
    // marked press's letter goes to the readers in the frame of that reading (once per direction a frame); while the press
    // still waits in SDL's queue (queued behind the frame the game was running, or posted by the dev harness at the flip)
    // its letter is kept here for the frame in which the game reads it (2026-12-07, the batch 2 review's finding 2: it was
    // either acted on a frame early, from a question the game could not have answered, or dropped and then swallowed);
    // a press the game read with no question kept from it is left to the game (keys.cpp, THE GAME'S OWN MOMENTS).
    long map_held = hooks_take_map_held();
    static std::vector<int> cur_waiting;              // the directions of marked presses drained while they still waited in SDL's queue, in order of press
    auto cur_settle = [&](int d) -> int {             // the oldest unread press of d: 1 handed to the readers; 0 left to the game; -1 still waiting
        long bit = 1L << d;
        if (map_held & bit) { map_held &= ~bit; s_keys.push_back(d == 0 ? 'k' : d == 1 ? 'j' : d == 2 ? 'h' : 'l'); return 1; }
        if (keys_map_waiting(d)) return -1;
        keys_map_settle(d);
        static int n4; if (n4++ < 20) log_line("keys", "frame %ld: a plain arrow marked for the map cursor was read with no question kept from the game, so it is left to the game", g.frames);
        return 0;
    };
    {   // the letters kept from earlier frames first, in their order of press (SDL's queue gives the game its presses in that order)
        std::vector<int> still;
        for (int d : cur_waiting) if (cur_settle(d) < 0) still.push_back(d);
        cur_waiting.swap(still);
    }
    for (int a : kd.actions) if (a >= ACT_READER_KEY) {
        int k = a - ACT_READER_KEY;
        if (!mode_on && is_walk_key(k) && !walk_live) continue;   // a walk key the hold did not keep from the game (off the map, a menu in front): the game had it, the walk does not move
        int cd = cursor_dir_of(k);
        if (cd >= 0) {                                // a plain arrow marked as the map cursor's: the readers move the cursor only for the game's reading of it, kept from the game
            if (std::find(cur_waiting.begin(), cur_waiting.end(), cd) != cur_waiting.end() || cur_settle(cd) < 0) cur_waiting.push_back(cd);   // behind an earlier press of its arrow still waiting, or itself still waiting
            if (cur_waiting.size() > 16) cur_waiting.erase(cur_waiting.begin());   // (a bound that the game's own queue never reaches)
            continue;
        }
        s_keys.push_back(k);
    }
    // (2026-12-05) the roots that held this frame's noted objects for the collector (hooks.cpp, THE NOTES' ROOTS) are
    // let go once the readers' list holds every object, before the readers run, so a note their own calls cause keeps
    // its root; if the list is never made, they are let go after
    static bool s_released; s_released = false;
    auto release_notes = []() {
        for (auto &o : s_objs) hooks_release_root(o.root);
        for (auto &a : s_args) { hooks_release_root(a.root[0]); hooks_release_root(a.root[1]); }
        s_released = true;
    };
    if (!s_objs.empty() || !s_keys.empty() || !s_args.empty()) {
        // the objects the battle hooks noted this frame go to the readers first, in order; then the readers' own keys
        std::string ex2 = hx_guard([](void *) {
            if ((!s_objs.empty() || !s_args.empty()) && root_events && !hx_is_null(*root_events)) {
                value arr = hx_array_new(); size_t ai = 0;
                // an argument note goes in as [HOOK_ARGS, [tag, text, object, object]], at its true place among the object notes
                auto push_arg = [&](const ArgNote &a) {
                    value rec = hx_array_new();
                    hx_array_push(rec, hx_str(hooks_arg_tag(a.idx))); hx_array_push(rec, hx_str(a.text));
                    hx_array_push(rec, hooks_note_value(a.obj[0], a.root[0])); hx_array_push(rec, hooks_note_value(a.obj[1], a.root[1]));
                    hx_array_push(arr, hx_int(HOOK_ARGS)); hx_array_push(arr, rec);
                };
                for (size_t oi = 0; oi < s_objs.size(); oi++) {
                    while (ai < s_args.size() && s_args[ai].stamp < s_objs[oi].stamp) push_arg(s_args[ai++]);   // (2026-12-10) by the shared order stamp: the same order as before (an argument note before the first object note made after it)
                    hx_array_push(arr, hx_int(s_objs[oi].id)); hx_array_push(arr, hooks_note_value(s_objs[oi].obj, s_objs[oi].root));
                }
                while (ai < s_args.size()) push_arg(s_args[ai++]);
                for (auto &o : s_objs) hooks_release_root(o.root);
                for (auto &a : s_args) { hooks_release_root(a.root[0]); hooks_release_root(a.root[1]); }
                s_released = true;
                hx_call1(*root_events, arr);
            }
        }, 0);
        if (!s_released) release_notes();
        if (!ex2.empty()) { static int n2; if (n2++ < 20) log_line("FAULT", "the readers raised an exception on a battle event at frame %ld: %s", g.frames, ex2.c_str()); mode_end("an error in the readers", true); }
        // each key on its own, so that one key's error cannot take another with it; a branch-mode key must be
        // acknowledged by the readers (a "branch" control record), or the mode ends
        for (int k : s_keys) {
            static int s_k; s_k = k; bool was_on = mode_on; mode_ack = false;
            std::string ex3 = hx_guard([](void *) {
                if (root_key && !hx_is_null(*root_key)) { char t[2] = { (char)s_k, 0 }; handle_records(hx_call1(*root_key, hx_str(t))); }
            }, 0);
            if (!ex3.empty()) { static int n3; if (n3++ < 20) log_line("FAULT", "the readers raised an exception on a key at frame %ld: %s", g.frames, ex3.c_str()); mode_end("an error in the mode's code", true); }
            else if (was_on && mode_on && is_mode_key(k) && !mode_ack) mode_end("the mode's code gave no answer to a key", true);
        }
    }
    jn_hand(s_jn);     // the journal's notes to journal.hx (THE JOURNAL'S HAND-OFF); nothing is spoken
    if (settings_menu_open()) settings_menu_frame();  // the menu's hold on input, renewed for the next frame
    bool looked = sync_frames > 0;
    if (looked) {
        sync_frames--;
        static long s_flags; static bool s_input; s_flags = flags; s_input = (kd.any_input || kd.look) && !menu && !settings_menu_open();   // (a held key's repeats are still the player's input to the readers: a move they make cuts in; a key of the settings menu's is not the game's input)
        sy_look(true);      // (perf/sync-native: the look family keeps each skill's name from here to the look's end, THE LOOK FAMILY)
        std::string ex = hx_guard([](void *) { handle_records(hx_call2(*root_sync, hx_int((int)s_flags), hx_bool(s_input))); }, 0);
        sy_look(false);
        if (!ex.empty()) { static int n; if (n++ < 20) log_line("FAULT", "the readers raised an exception at frame %ld: %s", g.frames, ex.c_str()); mode_end("an error in the readers", true); }
    }
    jn_after_look(looked || !s_jn.empty());                   // the journal's shadow and health rows, after the old readers' look
    // the new-version notice (update.cpp; the setting update_check): its request starts here at the first frame after
    // the greeting was said, on a thread of its own; its line, when the answer comes, is held after this frame's own
    // lines, queued, so it never cuts in front of what the player just did
    update_check_frame();
    speech_flush();
}


// == perf stage 2 == (2026-12-14) THE STORE'S FUNCTIONS THE READERS LOAD (THE RECORD STORE IN THE DLL, jt_lookup): each loaded
// by journal.hx through cpp.Lib.load("lime", name, -1), so each is a "__MULT" export, called with the readers' arguments as
// (value *args, int n) (perf stage 0's probe: THE DIRECT CALL'S PROBE, above)
// Every number these read from a script value goes through jt_whole (A NUMBER FROM THE READERS, above jt_stamp_of)
// tba_jtAt(list, stamp): the record's place in the list, -1 none; -2 the list is not one of the store's, or the stamp not a
// whole number (jt_whole: journal_life.hx tba_jlOwner asks rt.stamp - 1, a Float box from 256 on)
static value jt_at_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return hx_int(-2);
    int32_t st = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    return hx_int(g < 0 ? -2 : jt_s->gen(g).lfind(st));      // (perf stage 6, step 5b: THE BOUNDARY, its place in the list; -3 a record kept out of it, whose view tba_jtView gives)
}
// == perf stage 6 == (step 5b) THE BOUNDARY's questions. tba_jtView(list, stamp): the record of that stamp as the readers'
// object: the list's own, or a kept-out record's view (jt_view), null none or a list not the store's (journal.hx tba_jnFind)
static value jt_view_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return 0;
    int32_t st = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    return g < 0 ? 0 : jt_obj(a[0], g, jt_s->gen(g).find(st), true);
}
// tba_jtCounts(list): the list's battle's health counts, every record counted (jstore.h Store::counts): [records, timers,
// timers linked, kinds and counts (each kind's text, its count; n of them after their number), roots by kind the same]; null
// a list not the store's (journal.hx tba_jnHealth)
static value jt_counts_m(value *a, int n)
{
    int g = jt_s && n >= 1 ? jt_gen(a[0]) : -1;
    if (g < 0) return 0;
    static std::vector<int32_t> v; jt_s->counts(g, v);
    value l = hx_array_new(); size_t i = 0;
    for (int j = 0; j < 3; j++) hx_array_push(l, hx_int((int)v[i++]));
    for (int part = 0; part < 2; part++) { int32_t m = v[i++]; hx_array_push(l, hx_int((int)m)); for (int32_t j = 0; j < m; j++) { hx_array_push(l, nat_text(v[i])); hx_array_push(l, hx_int((int)v[i + 1])); i += 2; } }
    return l;
}
// == perf stage 6 == THE TIMERS' ENDS (dev\PLAN_stage6.md section 16.6; jstore.h END_*; hooks.cpp jn_end_note). A reader that
// waits on a timer asks for its end by its start record's stamp: tba_jtWatch(stamp) 1, the end will be noted (a note of
// kind "timer.end", which the gate sees and the store notes, never a record); 0, it has no link and the reader polls it.
// tba_jtEnded(list, stamp): [how, frame] once it has ended (END_*), null while it has not; -2 a list the store does not hold
// or a stamp not a whole number, as tba_jtAt (the reader's jn_store row, journal.hx tba_jtMiss; the timerends review of
// 2026-12-22, finding 2: null had stood for all three). tba_jtEnds(list, after): the list's battle's ends whose end notes'
// stamps are above after, four each (the timer's stamp, how, frame, the end note's stamp), for a pass at each look (null: a
// list the store does not hold, apart from the one empty list)
static value jt_watch_m(value *a, int n)
{
    bool ok = true; int32_t st = n >= 1 ? jt_whole(a[0], &ok) : 0;
    return hx_int(ok && st > 0 && hooks_journal_watch((long)st) ? 1 : 0);
}
static value jt_ended_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return hx_int(-2);
    int32_t st = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    if (g < 0) return hx_int(-2);
    int32_t fr = 0, how = jt_s->ended(g, st, fr);
    if (how == 0) return 0;
    value l = hx_array_new(); hx_array_push(l, hx_int((int)how)); hx_array_push(l, hx_int((int)fr)); return l;
}
static value jt_ends_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return 0;
    int32_t af = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    if (g < 0) return 0;
    static std::vector<int32_t> e; jt_s->ends_after(g, af, e);
    if (e.empty()) return jt_nonev ? *jt_nonev : hx_array_new();
    value l = hx_array_new(); for (int32_t x : e) hx_array_push(l, hx_int((int)x)); return l;
}
// tba_jtTimers(list, after, upto): the battle's timers (the timer's kind, in the list or kept out of it) with stamps above
// after and not above upto (0: to the newest), in order, as [stamp, timer link, cause frame, frame] each (the composer's look,
// journal_compose.hx tba_jcLook: each timer's waits); the one empty list none; null a list not the store's
static value jt_timers_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 3) return 0;
    int32_t af = jt_whole(a[1], &ok), up = jt_whole(a[2], &ok); int g = ok ? jt_gen(a[0]) : -1;
    if (g < 0) return 0;
    const jt::Gen &G = jt_s->gen(g); value l = 0;
    static std::vector<int32_t> pl; jt_s->of_kind(g, jt_k_timer, af, up, pl);
    for (int32_t i : pl) {
        const jt::Rec &r = G.recs[(size_t)i];
        if (!l) l = hx_array_new();
        hx_array_push(l, hx_int((int)r.stamp)); hx_array_push(l, hx_int((int)r.tlink)); hx_array_push(l, nat_text(r.cause)); hx_array_push(l, hx_int((int)r.frame));
    }
    return l ? l : (jt_nonev ? *jt_nonev : hx_array_new());
}
// tba_jtKidsAll(list, stamp): a record's kids as stamps, every one (the list's kids lists hold the list's alone: journal.hx
// tba_jnUnder, the end's root rows, delivery's timer events); the one empty list none; null a list not the store's or a stamp
// it does not hold
static value jt_kids_all_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return 0;
    int32_t st = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    int32_t at = g < 0 ? -1 : jt_s->gen(g).find(st);
    if (at < 0) return 0;
    value l = 0; const jt::Gen &G = jt_s->gen(g);
    jt_s->kids_g(g, at, [&](int32_t k) { if (!l) l = hx_array_new(); hx_array_push(l, hx_int((int)G.recs[(size_t)k].stamp)); });
    return l ? l : (jt_nonev ? *jt_nonev : hx_array_new());
}
// tba_jtMoveOut(list, tk): (step 5b's step 5) capture's root moves reaching the hand-off's records kept out of the list. tk:
// the takes the pairing moved, each a take's stamp then its new root (journal_capwords.hx tba_jrwFrame's c.tk). A kept-out
// record of the range after such a take whose root is that take's stamp is given the new root, in the store and on its view
// if one was made: the rule tba_jrwAns0 and src\jcapture.cpp answer for the list's records, which the boundary keeps these
// out of (a Routine's timer under a take paired in its frame, and every record later under it). Made nothing new: 0
static value jt_move_out_m(value *a, int n)
{
    if (!jt_s || n < 2 || !jt_in_hand || jt_ho_out.empty() || hx_type(a[1]) != 5 || jt_gen(a[0]) != 0) return *jt_zerov;
    int m = hx_array_size(a[1]);
    for (int32_t p : jt_ho_out) {
        const jt::Rec &r = jt_s->rec(p);
        for (int i = 0; i + 1 < m; i += 2) {
            bool ok = true; int32_t ts = jt_whole(hx_array_i(a[1], i), &ok), nr = jt_whole(hx_array_i(a[1], i + 1), &ok);
            if (!ok || r.root != ts || r.stamp <= ts) continue;
            jt_s->tie(p, r.parent, nr, false);
            value v = jt_view(0, p, false); if (v) hx_set(v, jt_f[JF_ROOT], hx_int((int)nr));
            break;
        }
    }
    return *jt_zerov;
}
// tba_jtTie(r, pushed): a record's parent and root as a reader set them (journal_capwords.hx's pairing, capture-values'
// snapshot), and whether it was pushed onto its parent's kids
static value jt_tie_m(value *a, int n)
{
    bool ok = true;
    if (jt_s && n >= 2) {
        int32_t st = jt_whole(hx_get(a[0], jt_f[JF_STAMP]), &ok), par = jt_whole(hx_get(a[0], jt_f[JF_PARENT]), &ok), rt = jt_whole(hx_get(a[0], jt_f[JF_ROOT]), &ok);
        double pu = 0; hx_num_of(a[1], &pu);
        if (ok) { int32_t at = jt_s->find(st); if (at >= 0) jt_s->tie(at, par, rt, pu != 0); }
    }
    return *jt_zerov;
}
// one jn_rec row's text from a record's fields as they are now (journal.hx tba_jnText); false: a field the game's readers never
// give of that type, and their own text is used
static bool jt_row(value r, value recs, int g, std::string &out)
{
    bool ok = true; std::string s[8];
    jt::RowIn in;
    in.stamp = jt_whole(hx_get(r, jt_f[JF_STAMP]), &ok); in.frame = jt_whole(hx_get(r, jt_f[JF_FRAME]), &ok); in.parent = jt_whole(hx_get(r, jt_f[JF_PARENT]), &ok);
    in.tlink = jt_whole(hx_get(r, jt_f[JF_TLINK]), &ok); in.depth = jt_whole(hx_get(r, jt_f[JF_DEPTH]), &ok);
    int32_t root = jt_whole(hx_get(r, jt_f[JF_ROOT]), &ok);
    static const int tf[5] = {JF_KIND, JF_DMG, JF_WHO, JF_NAME, JF_CAUSE};
    for (int i = 0; i < 5 && ok; i++) { value v = hx_get(r, jt_f[tf[i]]); if (hx_type(v) != 3) ok = false; else s[i] = hx_to_string(v); }
    if (!ok) return false;
    value rs = hx_get(r, jt_f[JF_RESISTED]), ld = hx_get(r, jt_f[JF_LANDED]); double d = 0;
    in.resisted = hx_type(rs) == 2 && hx_num_of(rs, &d) && d != 0; d = 0;
    in.landed = hx_type(ld) == 2 && hx_num_of(ld, &d) && d != 0;
    int32_t at = jt_s->gen(g).find(root);
    const jt::Rec *ro = at >= 0 && jt_s->gen(g).recs[(size_t)at].lp < 0 ? &jt_s->gen(g).recs[(size_t)at] : nullptr;      // (perf stage 6, step 5b: THE BOUNDARY, a root kept out of the list: its text from the store, as tba_jnLook leaves a timer's)
    value rt = ro ? 0 : jt_obj(recs, g, at, false);
    in.root = ro ? 2 : (!rt ? 0 : (rt == r ? 1 : 2)); in.rt_stamp = 0;
    if (ro) { in.rt_stamp = ro->stamp; s[5] = jt_s->text(ro->kind); s[6].clear(); s[7].clear(); }
    else if (in.root == 2) {
        in.rt_stamp = jt_whole(hx_get(rt, jt_f[JF_STAMP]), &ok);
        static const int rf[3] = {JF_KIND, JF_WHO, JF_NAME};
        for (int i = 0; i < 3 && ok; i++) { value v = hx_get(rt, jt_f[rf[i]]); if (hx_type(v) != 3) ok = false; else s[5 + i] = hx_to_string(v); }
        if (!ok) return false;
    }
    in.kind = s[0].c_str(); in.dmg = s[1].c_str(); in.who = s[2].c_str(); in.name = s[3].c_str(); in.cause = s[4].c_str(); in.rt_kind = s[5].c_str(); in.rt_who = s[6].c_str(); in.rt_name = s[7].c_str();
    jt::row_text(in, out);
    return true;
}
// == perf stage 6 == (step 5b) THE BOUNDARY: a kept-out record's jn_rec row, from the store (journal.hx tba_jnText, with the
// fields tba_jnLook leaves a timer: no who, no name, landed), in the current generation at store place at
static void jt_row_out(int32_t at, value recs, std::string &out)
{
    const jt::Rec &x = jt_s->rec(at); std::string s5, s6, s7;
    jt::RowIn in; in.stamp = x.stamp; in.frame = x.frame; in.parent = x.parent; in.tlink = x.tlink; in.depth = x.depth;
    in.resisted = x.resisted != 0; in.landed = true; in.rt_stamp = 0;
    int32_t rp = x.root == x.stamp ? at : jt_s->find(x.root);
    if (rp == at) in.root = 1;
    else if (rp < 0) in.root = 0;
    else {
        const jt::Rec &y = jt_s->rec(rp); in.root = 2; in.rt_stamp = y.stamp; s5 = jt_s->text(y.kind);
        value rt = y.lp >= 0 ? jt_obj(recs, 0, rp, false) : 0;
        if (rt) { value w = hx_get(rt, jt_f[JF_WHO]), nm = hx_get(rt, jt_f[JF_NAME]); if (hx_type(w) == 3) s6 = hx_to_string(w); if (hx_type(nm) == 3) s7 = hx_to_string(nm); }
    }
    in.kind = jt_s->text(x.kind).c_str(); in.dmg = jt::dmg_text[x.dmg]; in.who = ""; in.name = ""; in.cause = jt_s->text(x.cause).c_str();
    in.rt_kind = s5.c_str(); in.rt_who = s6.c_str(); in.rt_name = s7.c_str();
    jt::row_text(in, out);
}
// tba_jtRows(kept, records): the hand-off's jn_rec rows, in order, its kept-out records' rows too, each at its place by stamp
// among the kept records' (THE HAND-OFF'S RANGE); written here (THE LOG'S ROWS MADE HERE), so the answer is the one empty
// list. A release writes none
static value jt_rows_m(value *a, int n)
{
    value none = jt_nonev ? *jt_nonev : hx_array_new();
    (void)a; (void)n;
    return none;
}
// tba_jtFade(list, stamp): the bleed-out timer after the record: its stamp, 0 none; -2 not the
// store's, or the stamp not a whole number (jt_whole). (perf stage 6, step 5b: by stamp, as the timer may be kept out of the
// list: THE BOUNDARY; its place before)
static value jt_fade_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 2) return hx_int(-2);
    int32_t st = jt_whole(a[1], &ok); int g = ok ? jt_gen(a[0]) : -1;
    int32_t at = g < 0 ? -1 : jt_s->gen(g).find(st);
    if (at < 0) return hx_int(-2);
    int32_t f = jt_s->fade_after(g, at);
    return hx_int(f < 0 ? 0 : (int)jt_s->gen(g).recs[(size_t)f].stamp);
}
// tba_jtSpan(list): [its first stamp, its index's length] (journal.hx's tba_pfLo and tba_pfBy.length for it), null otherwise
static value jt_span_m(value *a, int n)
{
    int32_t lo = 0, len = 0;
    int g = jt_s && n >= 1 ? jt_gen(a[0]) : -1;
    if (g < 0 || !jt_s->span(g, lo, len)) return 0;
    value r = hx_array_new(); hx_array_push(r, hx_int(lo)); hx_array_push(r, hx_int(len)); return r;
}
// tba_jtBattle(): a battle begins or ends (journal.hx tba_jnBattle): its records kept as the last battle's, and a fresh list
// made here, which the readers take as their records list, so the hand-off's pushes reach it (hx_push)
static value jt_battle_m(value *a, int n)
{
    (void)a; (void)n;
    if (!jt_s) return hx_array_new();
    if (jt_copies > jt_forced) log_line("journal", "perf stage 2: %d kids lists made afresh this battle, a reader's list that took no push from the dll", jt_copies - jt_forced);
    jt_copies = jt_forced = 0;
    jt_s->battle(); jt_gen_turn();      // (perf stage 6, step 5b: THE BOUNDARY's lists follow the generation)
    jk_get().battle();      // == perf stage 6 == (step 5a: THE SKIP's counts let go, the battle's first records owed; the rest kept, jskip.h)
    value l = hx_array_new();
    return l;
}
// == perf stage 6 == (step 5a) THE SKIP's questions (jskip.h). tba_jtCarry(): the health counts carried over skipped hand-offs,
// [mod, interp, outside, nostack], then let go (journal.hx tba_jnHealth). tba_jtList(): an empty list of the dll's (journal.hx
// tba_jnTake makes tba_jnRows with it, so a skipped hand-off's rows reach it: hx_push). Neither takes an argument. (step 5b's
// step 1: tba_jtSkipNew, the carried newest frame and stamp, retired for the store's latest record, tba_jtLatest below)
static value jt_carry_m(value *a, int n)
{
    (void)a; (void)n; int32_t c[4]; jk_get().carry(c);
    value l = hx_array_new(); for (int32_t x : c) hx_array_push(l, hx_int((int)x)); return l;
}
static value jt_list_m(value *a, int n) { (void)a; (void)n; value l = hx_array_new(); if (jn_rows_l) *jn_rows_l = l; else jn_rows_l = hx_root(l); return l; }
// == perf stage 6 == (step 5b's step 1, dev\PLAN_stage6.md section 16.3) STORE PLACES AS THE READERS' MEASURE and THE STORE'S
// LATEST RECORD (jstore.h). tba_jtBound(list, stamp, d): the stamp of the record d store places on from the record of that
// stamp (d < 0 back; stamp 0: from the list's newest), clamped to the list's first and last (journal.hx tba_jnLo, tba_jnHi:
// every scan the readers bound by a count of records); 0 an empty list, -1 a stamp not in it, -2 a list not the store's, a
// bad generation, or a stamp or count not a whole number (jt_whole: the readers' 1 - n is a Float box past -1)
static value jt_bound_m(value *a, int n)
{
    bool ok = true;
    if (!jt_s || n < 3) return hx_int(-2);
    int32_t st = jt_whole(a[1], &ok), d = jt_whole(a[2], &ok); int g = ok ? jt_gen(a[0]) : -1;
    return hx_int(g < 0 ? -2 : jt_s->gen(g).bound(st, d));
}
// tba_jtNewest(list): the list's newest record's stamp, 0 an empty list; -2 a list not the store's (journal.hx tba_jnNewest:
// tba_dvNewest, the readers' jn_look row; ji_look_m asks the store itself)
static value jt_newest_m(value *a, int n)
{
    int g = jt_s && n >= 1 ? jt_gen(a[0]) : -1;
    return hx_int(g < 0 ? -2 : jt_s->gen(g).newest());
}
// tba_jtNewestFrame(list): the list's newest record's frame, -1 an empty list; -2 a list not the store's (journal.hx
// tba_jnNewestFrame: journal_dev.hx tba_lkRecs; the architecture review of step 5b's step 1, SHOULD-FIX 3)
static value jt_newest_frame_m(value *a, int n)
{
    int g = jt_s && n >= 1 ? jt_gen(a[0]) : -1;
    return hx_int(g < 0 ? -2 : jt_s->gen(g).newest_frame());
}
// tba_jtLatest(), tba_jtLatestFrame(): the stamp and the frame of the last record the store kept, in any battle, a skipped
// hand-off's too (0 and -1 none: journal_strikes.hx tba_jsNewest). Neither takes an argument.
// Each answer's box is kept in a root and handed out again until the value changes, at most once a hand-off with a kept
// record: an Int past 255 is a new box at every hx_int, and tba_jsPumpEnd reads the latest stamp every pump, timers-only
// frames among them (dev\PLAN_stage6.md section 5: nothing made at a read that has nothing new; as 5a's jt_skip_new_m kept
// its list; the correctness review of step 5b's step 1, SHOULD-FIX 1). The box is never changed in place: a reader that
// kept an earlier answer keeps its value
struct JtKept { value *r = nullptr; int32_t v = 0; };
static value jt_kept_int(JtKept &k, int32_t v)
{
    if (!k.r || k.v != v) { value b = hx_int((int)v); if (!k.r) k.r = hx_root(b); else *k.r = b; k.v = v; }
    return *k.r;
}
static JtKept jt_late_s, jt_late_f;
static value jt_latest_m(value *a, int n) { (void)a; (void)n; return jt_kept_int(jt_late_s, jt_s ? jt_s->latest_stamp() : 0); }
static value jt_latest_frame_m(value *a, int n) { (void)a; (void)n; return jt_kept_int(jt_late_f, jt_s ? jt_s->latest_frame() : -1); }
// == perf stage 6 == (2026-12-16; dev\PLAN_stage6.md, sections 2 to 7) THE NATIVE FAMILIES. A family's work made in the dll,
// in one of two shapes (section 7, "Two shapes"). A search (attachment: tba_jaSolveN, from journal_attach.hx tba_jaAsk)
// has one entry and a flag its readers read at each call; it answers one list already in the readers' shape (jnat.h), or
// null, and the readers run their own code at that call, the way back: the store does not hold the records list, a record
// the search cannot read as the script would, or a fault. (With timers kept out of the readers' list, step 5b's boundary,
// attachment's and the strikes' null is a missed answer instead, a jn_store row, as their own code walks the list; and one of
// the three families the boundary needs that is off at a lookup turns the journal off: THE BOUNDARY NEEDS ITS FAMILIES,
// nat_lookup.) A store read many times a record (the replay inputs, builder B:
// tba_jiIn and fifteen more) has an apply: a function of its readers' that puts the dll's functions in their own names, or
// their own back, so the hot reads are the dll's functions themselves; a fault answers null and keeps nothing, and its way
// back takes effect from the next battle. Faults are logged and counted toward the journal's pause (jn_hand_faults:
// nat_fault; the pause itself made after the readers' call, nat_pause_check). One translator gives the readers any
// family's list answer (nat_list): its store texts made once and held (nat_text), a made text made each time, and the one
// empty list (nat_none) when there is nothing to do, so a timers-only hand-off makes nothing (a store's single values have
// their own small reads: the inputs' ji_text and ji_str). Each family is one line of nat_families (the fields below). With
// the readers (jn_lookup, after the store's jt_lookup, so after every reader load, one file's too) each family is switched:
// on by default (his ruling of 2026-12-14, "native by default"); TBA_NATIVE set turns on only the families it names
// (nat_on: TBA_NATIVE=0 names none). In the dev build TBA_NATIVE_CHECK=1 also calls the family's check, a function its dev:
// reader file defines (attachment: journal_jacheck.hx tba_jakOn, which wraps only what it has not yet wrapped; the inputs:
// journal_jicheck.hx tba_jikOn, which wraps at every call, since the apply has just put the dll's functions back); without
// TBA_NATIVE_CHECK=1 nothing is wrapped. The order at each lookup is a contract both hosts keep (nat_lookup; jstore.py
// _family offline): the entries loaded, then the flag, then the apply, then the check. (fix/float-stamps) Every number an
// entry reads from the readers, an argument, a record's field or a list's element, is read through jt_whole (A NUMBER FROM
// THE READERS, above jt_stamp_of) and offline through jstore.py _whole: the readers' arithmetic hands a whole number from 256
// on as a Float box. Each new entry that takes a number gets a suite case with a Float of 256 or more (life_test.py
// scenario 14's shape), and its proofs run under hscript_mini's model (THE GAME'S NUMBERS)
#include "nat.h"          // (2026-12-24: a family's fields, and what a family's own file reads of this one)
#include "jattach.h"
#include "jinputs.h"      // (builder B: the replay inputs, below attachment)
#include "jcapture.h"     // (step 2: capture-values' and capture-words' passes and walks, below the inputs)
#include "jstrikes.h"     // (step 3: the strikes' passes and walks, below capture)
std::string nat_why;      // (a family's ready may say why it cannot run: the log's words, "off: ...")
static std::vector<value *> nat_texts;      // a store text as the readers' string, by string id, made once and held
static value *nat_none;                     // the one empty list: an answer with nothing to do (never added to)
static value nat_text(int32_t id)
{
    if (id <= 0) return *pf_empty;
    if ((size_t)id < nat_texts.size() && nat_texts[(size_t)id]) return *nat_texts[(size_t)id];
    value v = hx_str(jt_s->text(id).c_str());
    if (id < (1 << 20)) { if ((size_t)id >= nat_texts.size()) nat_texts.resize((size_t)id + 1, nullptr); nat_texts[(size_t)id] = hx_root(v); }
    return v;
}
// any family's answer as the readers' list, item by item
value nat_list(const jt::Answer &a)
{
    if (a.empty()) return *nat_none;
    value l = hx_array_new();
    for (size_t k = 0, z = a.size(); k < z; k++) {
        if (a.t[k] == jt::Answer::SID) hx_array_push(l, nat_text(a.v[k]));
        else if (a.t[k] == jt::Answer::TXT) hx_array_push(l, hx_str(a.text_of(k).c_str()));
        else hx_array_push(l, hx_int(a.v[k]));
    }
    return l;
}
// a family's fault: logged (the first 20 of the readers' faults), counted toward the journal's pause, the pause made after
// the readers' call (nat_pause_check)
void nat_fault(const NatFamily &f)
{
    if (jn_hand_faults < 20) log_line("journal", "perf stage 6: %s faulted at frame %ld; %s", f.what, g.frames, f.fault);
    if (++jn_hand_faults == 30) nat_pause_due = f.what;
}
// a family's tables: the readers' list (by its name) of lists of texts, each text as a string id of the store; false: not that
static bool nat_tables(const char *name, std::vector<std::vector<int32_t>> &out)
{
    out.clear();
    if (run_script(std::string(name) + "; 1") != "1") return false;
    value l = hx_eval_value(name);
    if (!l || hx_type(l) != 5) return false;
    for (int i = 0, n = hx_array_size(l); i < n; i++) {
        value t = hx_array_i(l, i);
        if (!t || hx_type(t) != 5) return false;
        out.emplace_back();
        for (int j = 0, m = hx_array_size(t); j < m; j++) { value v = hx_array_i(t, j); if (!v || hx_type(v) != 3) return false; out.back().push_back(jt_s->str(hx_to_string(v))); }
    }
    return true;
}
// a hand-off's kept records (a search's first argument) as places in the store's current list, found by their stamps (the
// kept records are the list's last, as the hand-off added them); false: one the store does not hold
static bool nat_kept(value kept, std::vector<int32_t> &out)
{
    int k = hx_array_size(kept), c = jt_s->count();
    out.resize((size_t)k);
    for (int i = 0; i < k; i++) {
        int32_t st = jt_stamp_of(hx_array_i(kept, i)), at = c - k + i;
        if (st == INT32_MIN) return false;
        if (at < 0 || jt_s->rec(at).stamp != st) { at = jt_s->find(st); if (at < 0) return false; }
        out[(size_t)i] = at;
    }
    return true;
}

// ---- (the shared game reads, part A1, 2026-12-21; dev\PLAN_stage6.md section 14.2, "One host for game reads") THE HOST every
// native family reads the game, the records and the readers' lists through (jreads.h Host), and nothing else: a record of
// the call's list by its place, a field by a fixed set of names (the records' fields' ids made once: jt_f), a value's kind
// as hxcpp's types, the game's Std.string (ji_text: a String as it is, an Int in decimal, anything else through
// hx_string_of), identity as the interpreter's == (texts and numbers by value, the rest by pointer), and lists the dll made
// and roots for the game objects a family keeps (each a root cell, emptied by putting a new list in it). Its card body is
// the inputs' own (ji_card_body, THE REPLAY INPUTS below). Attachment reads a record's unit through it; the reads family
// its Damages' records and the readers' lists. It has no switch and belongs to no family
struct GameHost : jr::Host {
    value recs = 0;      // the call's records list (a family's entry sets it, and clears it after)
    std::vector<value *> keeps;
    static value V(jr::Obj o) { return (value)o; }
    jr::Obj rec(int32_t at) override { return recs && jt_s ? (jr::Obj)jt_obj(recs, 0, at, false) : 0; }      // (a store place; perf stage 6, step 5b: the list's object at its list place, none for a record kept out of it, THE BOUNDARY, whose fields tba_jnLook leaves empty)
    // a field's id: the records' own four by jt_f, the rest made once by name (jreads.h field_name)
    static int fid(int f)
    {
        static const int jf[jr::F_TEAM1] = {JF_WHO, JF_STAMP, JF_ISDEAD, JF_ISDOWNED};
        if (f < jr::F_TEAM1) return jt_f[jf[f]];
        static int gid[jr::F_N]; static bool made[jr::F_N];      // (perf/sync-native: the game members' ids, made once by name, jreads.h field_name)
        if (!made[f]) { gid[f] = hx_id(jr::field_name(f)); made[f] = true; }
        return gid[f];
    }
    jr::Obj get(jr::Obj o, int f) override
    {
        if (f < 0 || f >= jr::F_N || kind(o) != jr::V_OBJ) return 0;
        return (jr::Obj)hx_get(V(o), fid(f));
    }
    // (part C, the hand-off's look) a record's field set, as the readers' r.f = v sets one (hx_set: the object's own setter,
    // as the hand-off sets a record's fields). (The review of part C, note 2: the mod never writes the game's data, by the
    // host's own test, not its caller's care) only the look's fields (jreads.h look_field), and only on a record the store
    // made: an object whose stamp is a whole number the store holds; false, nothing set, for any other
    bool set(jr::Obj o, int f, jr::Obj v) override
    {
        if (!jr::look_field(f) || kind(o) != jr::V_OBJ || !jt_s) return false;
        int32_t st = jt_stamp_of(V(o));
        if (st == INT32_MIN || jt_s->find(st) < 0) return false;
        hx_set(V(o), fid(f), V(v)); return true;
    }
    // a Bool, the hand-off's own true and false
    jr::Obj truth(bool b) override { return (jr::Obj)(jt_truev && jt_falsev ? (b ? *jt_truev : *jt_falsev) : hx_bool(b)); }
    // (the review of part C, SHOULD-FIX 2) a game static read natively, a field of its class object held from the lookup
    // (Reg, jr_host_ready), as NATIVE_READS_2026-12-14.md reads statics (Reg.party a plain static): no script call
    bool stat(int s, jr::Obj &out) override
    {
        out = 0;
        if (s != jr::S_PARTY || !c_reg || !*c_reg) return false;
        static int pid = hx_id(jr::static_name(jr::S_PARTY));
        out = (jr::Obj)hx_get(*c_reg, pid); return true;
    }
    // (perf/sync-native) a method by its name, as the interpreter calls one: read by name (a closure bound to o), then called
    bool call0(jr::Obj o, int m, jr::Obj &out) override
    {
        out = 0;
        if (m < 0 || m >= jr::M_N || kind(o) != jr::V_OBJ) return false;
        static int mid[jr::M_N]; static bool made[jr::M_N];
        if (!made[m]) { mid[m] = hx_id(jr::method_name(m)); made[m] = true; }
        value f = hx_get(V(o), mid[m]);
        if (hx_type(f) != 6) return false;      // (valtFunction: no method of that name)
        out = (jr::Obj)hx_call0(f);
        return true;
    }
    // (perf/look-checks-native step 7) the same with one argument, as the interpreter calls o.m(a)
    bool call1(jr::Obj o, int m, jr::Obj a, jr::Obj &out) override
    {
        out = 0;
        if (m < 0 || m >= jr::M_N || kind(o) != jr::V_OBJ) return false;
        static int mid[jr::M_N]; static bool made[jr::M_N];
        if (!made[m]) { mid[m] = hx_id(jr::method_name(m)); made[m] = true; }
        value f = hx_get(V(o), mid[m]);
        if (hx_type(f) != 6) return false;      // (valtFunction: no method of that name)
        out = (jr::Obj)hx_call1(f, V(a));
        return true;
    }
    jr::Obj whole(int v) override { return (jr::Obj)hx_int(v); }
    int kind(jr::Obj v) override
    {
        switch (hx_type(V(v))) { case 0: return jr::V_NULL; case 0xff: return jr::V_INT; case 1: return jr::V_NUM; case 2: return jr::V_BOOL; case 3: return jr::V_TEXT; case 5: return jr::V_LIST; default: return jr::V_OBJ; }
    }
    bool text_of(jr::Obj v, std::string &out) override { if (hx_type(V(v)) != 3) return false; out = hx_to_string(V(v)); return true; }
    bool is_true(jr::Obj v) override { double d = 0; return hx_type(V(v)) == 2 && hx_num_of(V(v), &d) && d != 0; }      // (a Bool read as same reads one: no call into the game)
    void string_of(jr::Obj v, std::string &out) override;      // (ji_text, below)
    jr::Obj text(const std::string &s) override { return (jr::Obj)(s.empty() && pf_empty ? *pf_empty : hx_str(s.c_str())); }      // (the review of part C, note 4: "" the hand-off's rooted one, as jt_view gives a record's)
    bool same(jr::Obj a, jr::Obj b) override
    {
        if (a == b) return true;
        int ka = kind(a), kb = kind(b); double x = 0, y = 0;
        if (ka == jr::V_TEXT && kb == jr::V_TEXT) return hx_to_string(V(a)) == hx_to_string(V(b));
        if ((ka == jr::V_INT || ka == jr::V_NUM) && (kb == jr::V_INT || kb == jr::V_NUM)) return hx_num_of(V(a), &x) && hx_num_of(V(b), &y) && x == y;
        if (ka == jr::V_BOOL && kb == jr::V_BOOL) return hx_num_of(V(a), &x) && hx_num_of(V(b), &y) && x == y;
        return false;
    }
    int length(jr::Obj l) override { return hx_array_size(V(l)); }
    jr::Obj item(jr::Obj l, int i) override { return i >= 0 && i < hx_array_size(V(l)) ? (jr::Obj)hx_array_i(V(l), i) : 0; }
    jr::Obj list(const jr::Obj *it, int n) override { value l = hx_array_new(); for (int i = 0; i < n; i++) hx_array_push(l, V(it[i])); return (jr::Obj)l; }
    int keep_new() override { keeps.push_back(hx_root(hx_array_new())); return (int)keeps.size() - 1; }
    void keep_clear(int k) override { *keeps[(size_t)k] = hx_array_new(); }
    int keep_size(int k) override { return hx_array_size(*keeps[(size_t)k]); }
    jr::Obj keep_at(int k, int i) override { return (jr::Obj)hx_array_i(*keeps[(size_t)k], i); }
    void keep_push(int k, jr::Obj v) override { hx_push(*keeps[(size_t)k], V(v)); }
    jr::Obj keep_list(int k) override { return (jr::Obj)*keeps[(size_t)k]; }      // (the rooted list itself: an answer built in it)
    void card(jr::Obj idv, const std::string &id, const std::string &k, const std::string &v) override;      // (ji_card_body, below)
    // (the shared game reads, part A2, 2026-12-22) what the shipping copies call beyond fields, through closures the host's
    // own step makes at every lookup (jr_host_ready, below: never inside a readers' call, where the interpreter cannot be
    // entered again), each rooted: Reg.getBattleState, Type.getClass and Type.getClassName (each class's name kept for the
    // session: class objects never go), and a text's toLowerCase as the interpreter calls it (a script function of one line,
    // for a text holding a byte of 0x80 or more); (part B) the same for a first letter uppercased, s.charAt(0).toUpperCase()
    // + s.substr(1), with the rest lowercased too or not; (part C, as the review of part C's SHOULD-FIX 2 made it) the class
    // Reg, whose static party battle.hx tba_fxWho reads, held rooted (c_reg: a class object, no closure). Null until made: a
    // family asking then faults (the reads family's ready refuses first)
    value *f_battle = nullptr, *f_class = nullptr, *f_cname = nullptr, *f_lower = nullptr, *f_cap = nullptr, *f_capl = nullptr, *c_reg = nullptr;
    bool made() const { return fn_ok(f_battle) && fn_ok(f_class) && fn_ok(f_cname) && fn_ok(f_lower) && fn_ok(f_cap) && fn_ok(f_capl) && c_reg && *c_reg; }
    std::unordered_map<value, std::string> cnames;
    static bool fn_ok(value *f) { return f && hx_type(*f) == 6; }
    bool battle(jr::Obj &out) override { out = 0; if (!fn_ok(f_battle)) return false; out = (jr::Obj)hx_call0(*f_battle); return true; }
    bool class_name(jr::Obj o, std::string &out) override
    {
        out.clear();
        if (!fn_ok(f_class) || !fn_ok(f_cname)) return false;
        if (hx_type(V(o)) == 0) return true;
        value c = hx_call1(*f_class, V(o));
        if (hx_type(c) == 0) return true;
        auto f = cnames.find(c); if (f != cnames.end()) { out = f->second; return true; }
        value n = hx_call1(*f_cname, c); if (hx_type(n) != 3) return false;
        out = hx_to_string(n); cnames.emplace(c, out); return true;
    }
    bool lower(const std::string &in, std::string &out) override
    {
        if (!fn_ok(f_lower)) return false;
        value r = hx_call1(*f_lower, hx_str(in.c_str())); if (hx_type(r) != 3) return false;
        out = hx_to_string(r); return true;
    }
    bool cap(const std::string &in, bool rest_lower, std::string &out) override
    {
        value *f = rest_lower ? f_capl : f_cap; if (!fn_ok(f)) return false;
        value r = hx_call1(*f, hx_str(in.c_str())); if (hx_type(r) != 3) return false;
        out = hx_to_string(r); return true;
    }
    bool real_of(jr::Obj v, double &out) override { int t = hx_type(V(v)); return (t == 1 || t == 0xff) && hx_num_of(V(v), &out); }
    bool whole_of(jr::Obj v, int32_t &out) override { bool ok = true; out = jt_whole(V(v), &ok); return ok; }      // (A NUMBER FROM THE GAME: jt_whole, as every number the dll reads)
};
static GameHost jr_gh;
jr::Host &nat_host() { return jr_gh; }
// (the A2 step 1 review, SHOULD-FIX 1, 2026-12-22) THE HOST'S OWN STEP: the closures GameHost calls (above) made at every
// lookup, before any family's ready (nat_lookup's first step), whatever families are on, so the host needs no family, as
// it has no switch (dev\PLAN_stage6.md section 14.2): a family reading the game through it names no need of reads. Each
// made again at every lookup (a reader load may change what its words name). One not made leaves its method answering
// false, and a family asking it faults; the reads family's ready refuses with its line first (jr_ready). Logged when one
// is not made, once a session
static bool jr_closure(value *&cell, const char *src)
{
    value f = hx_eval_value(src);
    if (!cell) cell = hx_root(f); else *cell = f;
    return hx_type(f) == 6;
}
static void jr_host_ready()
{
    static bool said = false;
    bool ok = jr_closure(jr_gh.f_battle, "Reg.getBattleState") & jr_closure(jr_gh.f_class, "Type.getClass") & jr_closure(jr_gh.f_cname, "Type.getClassName")
              & jr_closure(jr_gh.f_lower, "function(s) { s.toLowerCase(); }")
              & jr_closure(jr_gh.f_cap, "function(s) { s.charAt(0).toUpperCase() + s.substr(1); }")      // (part B: battle.hx tba_capFirst's)
              & jr_closure(jr_gh.f_capl, "function(s) { s.charAt(0).toUpperCase() + s.substr(1).toLowerCase(); }");      // (part B: tba_popName's first word)
    // (part C; the review of part C, SHOULD-FIX 2) the class Reg, resolved once and rooted, its party read natively (stat)
    if (!jr_gh.c_reg || !*jr_gh.c_reg) { value rg = hx_resolve_class("Reg"); if (!jr_gh.c_reg) jr_gh.c_reg = hx_root(rg); else *jr_gh.c_reg = rg; }
    ok = ok && *jr_gh.c_reg;
    if (!ok && !said) { said = true; log_line("journal", "perf stage 6: the shared game reads' host could not make one of its calls (the game's Reg.getBattleState, Type.getClass or Type.getClassName, the class Reg, or a text's toLowerCase or first letter uppercased); a family asking it faults"); }
}
static jk::Skip &jk_get() { static jk::Skip *k = new jk::Skip(jr_gh); return *k; }
static void jk_eval_mark() { jk_get().mark(false); }      // == perf stage 6 == (step 5a: THE SKIP, on the game's host)

// ---- attachment (journal_attach.hx, src\jattach.cpp): asked as tba_jaSolveN(kept, records, dev, aa, ac)
static ja::Solver *ja_sv;
static std::vector<int32_t> ja_kept, ja_aa, ja_ac;
static jt::Answer ja_out;
static bool ja_ints(value l, int k, std::vector<int32_t> &out)      // (the replay's answers by record: tba_jaIns)
{
    out.assign((size_t)k, ja::NO_IN);
    if (!l || hx_is_null(l) || hx_type(l) != 5) return false;
    for (int i = 0, n = hx_array_size(l); i < k && i < n; i++) { value v = hx_array_i(l, i); bool ok = true; int32_t x = v ? jt_whole(v, &ok) : 0; if (v && ok) out[(size_t)i] = x; }      // (fix/float-stamps: any whole number, jt_whole)
    return true;
}
// the solver made once; the readers' tables handed over at each lookup (journal_attach.hx tba_jaTables: the state kinds,
// the event kinds, the parent kinds, the hook kinds, the hook functions, the timer's kind and the skill's, in jattach.h's
// order), flat with each table's length
static bool ja_ready(const std::vector<std::vector<int32_t>> &t)
{
    if ((int)t.size() != ja::Solver::T_N) return false;
    if (!ja_sv) ja_sv = new ja::Solver(*jt_s);
    return nat_take_tables(*ja_sv, t);
}
static const NatFamily ja_family = {"attach", "attachment's solver in the dll", "tba_jaBatch0", "tba_jaNat", "tba_jaSolveN", "tba_jaTables", ja_ready, 0, "the readers' own code answered", 0 /* needs: none */};
static value ja_solve_m(value *a, int n)
{
    if (!jt_s || !ja_sv || n < 3) return 0;
    try {
        value kept = a[0], recs = a[1];
        if (hx_type(kept) != 5 || jt_gen(recs) != 0 || !nat_kept(kept, ja_kept)) return 0;
        int k = (int)ja_kept.size();
        double dv = 0; bool dev = hx_num_of(a[2], &dv) && dv != 0;
        bool ra = n >= 5 && ja_ints(a[3], k, ja_aa), rc = n >= 5 && ja_ints(a[4], k, ja_ac);
        if (jt_in_hand && jt_ho_n > k && k > 0 && ja_kept[0] >= jt_ho_at && ja_kept[(size_t)k - 1] < jt_ho_at + jt_ho_n) {
            // == perf stage 6 == (step 5b: THE HAND-OFF'S RANGE) the hand-off's records kept out of the list are in its steps
            // too (a timer's rule A): the range solved, each item told by its record's stamp; the replay's answers by stamp
            std::vector<int32_t> pk(ja_kept), qa(ja_aa), qc(ja_ac); size_t j = 0;
            ja_kept.clear(); ja_aa.clear(); ja_ac.clear();
            for (int32_t p = jt_ho_at; p < jt_ho_at + jt_ho_n; p++) {
                bool mine = j < pk.size() && pk[j] == p;
                ja_kept.push_back(p); ja_aa.push_back(mine && ra ? qa[j] : ja::NO_IN); ja_ac.push_back(mine && rc ? qc[j] : ja::NO_IN);
                if (mine) j++;
            }
            if (j != pk.size()) return 0;
            k = (int)ja_kept.size();
        }
        jr_gh.recs = recs;      // (a record's unit read through the host, only where the search needs it)
        bool got = ja_sv->batch(ja_kept.data(), k, dev, ra ? ja_aa.data() : 0, rc ? ja_ac.data() : 0, jr_gh, ja_out);
        jr_gh.recs = 0;
        if (!got) return 0;
        return nat_list(ja_out);
    } catch (...) {
        jr_gh.recs = 0;
        nat_fault(ja_family);
        ja_sv->reset();
        return 0;
    }
}

// ---- (builder B, 2026-12-16) the replay inputs (journal.hx REPLAY INPUTS and THE REPLAY INPUTS IN THE DLL; src\jinputs.cpp).
// Once the readers' switch (tba_jrNat, the family's apply) has put them in place, tba_jrIn, tba_jrGet, tba_jrCard,
// tba_jrCardOf, tba_jrPolled, tba_jrLookIn, tba_jrLooked, tba_jrIds and tba_jrSv are these functions themselves; the
// readers' functions that write rows (tba_jrCardFlush, tba_jrPoll, tba_jrLookRow, tba_jrSetRow, tba_jrInRows) ask
// tba_jiCards, tba_jiPoll, tba_jiLook, tba_jiSet and tba_jiInRows, and add the rows each answers (one answer, jnat.h: each
// row's kind, a store text, then its text). A value is taken as the game's Std.string gives its text: a String as it is, an
// Int in decimal, anything else (a Float, a Bool) through Std.string itself (hx_string_of), so a number's text is the
// game's own. A text read back is the readers' string, made once a battle and held in a list the dll made (ji_pool), so a
// read makes nothing after the first; the battle's card ids are a list the dll made and adds to (tba_jrIds). The readers
// tell the battle (tba_jiBattle: tba_jnBattle's new number, and the switch after journal.hx loads). A record is told by its
// object's stamp. A fault answers null and keeps nothing for that call, and counts toward the journal's pause (nat_fault)
ji::Inputs *ji_s;
static ji::Inputs *jk_inputs() { return jk_ji_on ? ji_s : nullptr; }      // == perf stage 6 == (step 5a: THE SKIP reads the inputs while they are the dll's)
static jt::Answer ji_out;
static value *ji_pool, *ji_idl, *ji_false;      // this battle's texts read back, by place (ji_pool_ix); this battle's card ids
static std::unordered_map<std::string, int32_t> ji_pool_ix;
static std::string ji_a, ji_b, ji_c;      // (reused, so a call makes no heap text once they have grown)
static std::vector<std::string> ji_ks, ji_vs;
static std::vector<int32_t> ji_st;
static bool ji_ready(const std::vector<std::vector<int32_t>> &)
{
    if (!hx_string_of(hx_int(0))) return false;      // (the game's Std.string not found: a number's text could not be the game's, so the readers keep their own)
    if (!ji_s) { ji_s = new ji::Inputs(*jt_s); ji_pool = hx_root(hx_array_new()); ji_idl = hx_root(hx_array_new()); ji_false = hx_root(hx_bool(false)); }
    return true;
}
static const NatFamily ji_family = {"inputs", "the replay inputs in the dll", "tba_jrIn0", "tba_jiNat",
    "tba_jiIn tba_jiGet tba_jiCard tba_jiCardOf tba_jiPolled tba_jiLookIn tba_jiLooked tba_jiIds tba_jiSv tba_jiCards tba_jiPoll tba_jiLook tba_jiSetDue tba_jiSet tba_jiInRows tba_jiBattle",
    0, ji_ready, "tba_jrNat", "the call answered nothing, and what it would have kept is not kept", 0 /* needs: none */};
// a value's text as Std.string makes it; cleaned as tba_jrClean cleans it
static void ji_text(value v, std::string &out)
{
    int t = hx_type(v);
    if (t == 3) out = hx_to_string(v);
    else if (t == 0xff) { char b[16]; _snprintf(b, sizeof b, "%d", hx_int_of(v)); b[sizeof b - 1] = 0; out = b; }
    else if (t == 0) out = "null";
    else out = hx_to_string(hx_string_of(v));
}
static void ji_clean(value v, std::string &out) { ji_text(v, out); ji::clean(out); }
// a text read back, as the readers' string (0, null: none)
static value ji_str(const std::string *t)
{
    if (!t) return 0;
    auto f = ji_pool_ix.find(*t);
    if (f != ji_pool_ix.end()) return hx_array_i(*ji_pool, f->second);
    value v = hx_str(t->c_str()); int32_t at = hx_array_size(*ji_pool);
    if (hx_push(*ji_pool, v)) ji_pool_ix.emplace(*t, at);
    return v;
}
// a record's stamp off its object (INT32_MIN: no record)
static int32_t ji_stamp(value r)
{
    int t = hx_type(r);
    return t == 0 || t == 0xff || t == 1 || t == 2 || t == 3 || t == 5 ? INT32_MIN : jt_stamp_of(r);
}
static value ji_rows()
{
    auto tx = [](size_t k) -> const std::string & { return ji_out.t[k] == jt::Answer::SID ? jt_s->text(ji_out.v[k]) : ji_out.text_of(k); };
    for (size_t k = 0; k + 1 < ji_out.size(); k += 2) jn_row(tx(k).c_str(), tx(k + 1));      // (each row's kind, then its text: THE LOG'S ROWS MADE HERE)
    return *nat_none;
}
// tba_jiBattle(bn, fresh): the readers' battle; a new one (or fresh: journal.hx loaded again) lets this battle's texts and
// card ids go with its cards. The number is read as any number is (an Int or a Float: the merge review's finding 1), through
// jt_whole (fix/float-stamps' architecture review: one that is not whole is refused, and the inputs' battle stays as it was)
static value ji_battle_m(value *a, int n)
{
    try {
        double d = 0; bool fresh = n >= 2 && hx_num_of(a[1], &d) && d != 0, ok = n >= 1;
        int32_t b = ok ? jt_whole(a[0], &ok) : 0;      // (the battle number, tba_jnBN++: jt_whole, the one rule; one that is not a whole number is refused)
        if (ji_s && ok && ji_s->battle(b, fresh)) { *ji_pool = hx_array_new(); ji_pool_ix.clear(); *ji_idl = hx_array_new(); }
    } catch (...) { nat_fault(ji_family); }
    return *jt_zerov;
}
// tba_jrIn(r, k, v)
static value ji_in_m(value *a, int n)
{
    try {
        int32_t st = ji_s && n >= 3 && !hx_is_null(a[2]) ? ji_stamp(a[0]) : INT32_MIN;
        if (st != INT32_MIN) { ji_text(a[1], ji_a); ji_clean(a[2], ji_b); ji_s->in(st, ji_a, ji_b); }
    } catch (...) { nat_fault(ji_family); }
    return *jt_zerov;
}
// tba_jrGet(r, k)
static value ji_get_m(value *a, int n)
{
    try {
        int32_t st = ji_s && n >= 2 ? ji_stamp(a[0]) : INT32_MIN;
        if (st == INT32_MIN) return 0;
        ji_text(a[1], ji_a); return ji_str(ji_s->get(st, ji_a));
    } catch (...) { nat_fault(ji_family); return 0; }
}
// THE CARD BODY, the one both its callers run (the shared game reads, part A1; section 14.2, "One applier"): the readers'
// tba_jrCard (ji_card_m) and the reads family's applier (jreads.cpp Reads::apply, through the host). A card's field set, the
// value's text (v, as Std.string gives it) cleaned here; a new id's string onto the battle's ids (tba_jrIds): idv, the
// caller's own text of it, or one made
static void ji_card_body(value idv, const std::string &id, const std::string &k, std::string &v)
{
    ji::clean(v);
    if (ji_s->card(id, k, v)) hx_push(*ji_idl, idv ? idv : hx_str(id.c_str()));
}
// tba_jrCard(id, k, v)
static value ji_card_m(value *a, int n)
{
    try {
        if (ji_s && n >= 3 && !hx_is_null(a[0]) && !hx_is_null(a[2])) {
            ji_text(a[0], ji_a); ji_text(a[1], ji_b); ji_text(a[2], ji_c);
            ji_card_body(hx_type(a[0]) == 3 ? a[0] : 0, ji_a, ji_b, ji_c);
        }
    } catch (...) { nat_fault(ji_family); }
    return *jt_zerov;
}
// the host's card body and Std.string (GameHost, above)
void GameHost::card(jr::Obj idv, const std::string &id, const std::string &k, const std::string &v) { if (!ji_s) return; std::string c = v; ji_card_body((value)idv, id, k, c); }
void GameHost::string_of(jr::Obj v, std::string &out) { ji_text((value)v, out); }
// tba_jrCardOf(id, k)
static value ji_card_of_m(value *a, int n)
{
    try {
        if (!ji_s || n < 2 || hx_is_null(a[0])) return 0;
        ji_text(a[0], ji_a); ji_text(a[1], ji_b); return ji_str(ji_s->card_of(ji_a, ji_b));
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jrPolled(id, k): the key is the two as texts joined, as the script joins them ("null" for a null id)
static value ji_polled_m(value *a, int n)
{
    try {
        if (!ji_s || n < 2) return 0;
        ji_text(a[0], ji_a); ji_text(a[1], ji_b); return ji_str(ji_s->polled(ji_a, ji_b));
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jrLookIn(k, v), tba_jrLooked()
static value ji_look_in_m(value *a, int n)
{
    try { if (ji_s && n >= 2) { ji_text(a[0], ji_a); ji_clean(a[1], ji_b); ji_s->look_in(ji_a, ji_b); } } catch (...) { nat_fault(ji_family); }
    return *jt_zerov;
}
static value ji_looked_m(value *a, int n) { (void)a; (void)n; if (ji_s) ji_s->looked(); return *jt_zerov; }
// tba_jrIds(): the battle's card ids (a list the dll made: the readers only read it); tba_jrSv(): the values changed
static value ji_ids_m(value *a, int n) { (void)a; (void)n; return ji_idl ? *ji_idl : 0; }
static value ji_sv_m(value *a, int n) { (void)a; (void)n; return hx_int(ji_s ? ji_s->sv() : 0); }
// tba_jiCards(log): the jn_id rows (tba_jrCardFlush)
static value ji_cards_m(value *a, int n)
{
    try {
        double d = 0; if (!ji_s || n < 1) return 0;
        ji_out.clear(); ji_s->cards(hx_num_of(a[0], &d) && d != 0, ji_out); return ji_rows();
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jiPoll(id, k, v, log): its jn_poll row, when it changed (tba_jrPoll)
static value ji_poll_m(value *a, int n)
{
    try {
        double d = 0; if (!ji_s || n < 4) return 0;
        ji_out.clear();
        if (!hx_is_null(a[0]) && !hx_is_null(a[2])) { ji_text(a[0], ji_a); ji_text(a[1], ji_b); ji_clean(a[2], ji_c); ji_s->poll(ji_a, ji_b, ji_c, hx_num_of(a[3], &d) && d != 0, ji_out); }
        return ji_rows();
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jiLook(log, records): the jn_look row (tba_jrLookRow), when the look took inputs; it begins with the newest record's
// stamp, read only when the row is written. (perf stage 6, step 5b's step 1) The store's newest for the list (Gen::newest,
// as journal.hx tba_jnNewest asks it: THE STORE'S NEWEST, jstore.h), in decimal; "0" when the list is empty, or not one the
// store holds (the readers' own row writes a jn_store row there; in the game the readers' list is always the store's)
static value ji_look_m(value *a, int n)
{
    try {
        double d = 0; if (!ji_s || n < 2) return 0;
        ji_out.clear();
        bool log = hx_num_of(a[0], &d) && d != 0;
        if (ji_s->look_due() && log) { int g = jt_s ? jt_gen(a[1]) : -1; char b[16]; _snprintf(b, sizeof b, "%d", g >= 0 ? (int)jt_s->gen(g).newest() : 0); b[sizeof b - 1] = 0; ji_a = b; }
        ji_s->look(log, ji_a, ji_out); return ji_rows();
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jiSetDue(): the battle's settings row not yet made; tba_jiSet(kv, log): kv a list of each key then its value
// (tba_jrSetRow, the first step of a battle's first hand-off, and of the first after a settings push, tba_jrSetAgain),
// handed with the log on or off and kept as the battle's settings (ji_s->setting, the one way a native family reads a
// setting: dev\PLAN_stage6.md section 7, "Its settings"), and the row made from them with log (a later one only when
// they differ from the battle's last: jinputs.cpp Inputs::set)
static value ji_set_due_m(value *a, int n) { (void)a; (void)n; return ji_s && ji_s->set_due() ? *jt_truev : *ji_false; }
static value ji_set_m(value *a, int n)
{
    try {
        double d = 0; if (!ji_s || n < 2) return 0;
        ji_ks.clear(); ji_vs.clear();
        for (int i = 0, m = hx_array_size(a[0]); i + 1 < m; i += 2) { ji_ks.emplace_back(); ji_text(hx_array_i(a[0], i), ji_ks.back()); ji_vs.emplace_back(); ji_clean(hx_array_i(a[0], i + 1), ji_vs.back()); }
        ji_out.clear(); ji_s->set(ji_ks, ji_vs, hx_num_of(a[1], &d) && d != 0, ji_out); return ji_rows();
    } catch (...) { nat_fault(ji_family); return 0; }
}
// tba_jiInRows(kept): the jn_in rows of a hand-off's records (tba_jrInRows, with tba_jrLog)
static value ji_in_rows_m(value *a, int n)
{
    try {
        if (!ji_s || n < 1) return 0;
        ji_st.clear();
        for (int i = 0, k = hx_array_size(a[0]); i < k; i++) { int32_t st = ji_stamp(hx_array_i(a[0], i)); if (st != INT32_MIN) ji_st.push_back(st); }
        if (jt_in_hand && !jt_ho_out.empty()) {      // == perf stage 6 == (step 5b: THE HAND-OFF'S RANGE, the kept-out records' inputs at their places by stamp)
            std::vector<int32_t> m; size_t j = 0;
            for (int32_t st : ji_st) { while (j < jt_ho_out.size() && jt_s->rec(jt_ho_out[j]).stamp < st) m.push_back(jt_s->rec(jt_ho_out[j++]).stamp); m.push_back(st); }
            while (j < jt_ho_out.size()) m.push_back(jt_s->rec(jt_ho_out[j++]).stamp);
            ji_st.swap(m);
        }
        ji_out.clear(); ji_s->in_rows(ji_st.data(), (int)ji_st.size(), ji_out); return ji_rows();
    } catch (...) { nat_fault(ji_family); return 0; }
}

// ---- (perf stage 6, step 2, 2026-12-21; dev\PLAN_stage6.md section 13) capture-values' and capture-words' passes and
// walks (journal.hx CAPTURE-VALUES, journal_capwords.hx; src\jcapture.cpp): asked through journal.hx's asks, as
// tba_cpValN(kept, records) at tba_cvFrame and tba_cpWordsN(kept, records, takes) at tba_jrwFrame, takes null first and,
// when the frame has a take,
// again after the readers' pairing with the takes whose root moved (a list of Ints: stamp, new root). A search: each
// answers one list, the one empty list, or null (the readers' own code: the list not the store's, a record or takes it
// cannot read, a fault: their own passes then make the answer). The readers apply the ties themselves, on their objects
// and through tba_jtTie, as before
static cp::Capture *cp_c;
static std::vector<int32_t> cp_kept, cp_tk;
static jt::Answer cp_out;
// made once; the readers' tables handed over at each lookup (journal.hx tba_cpTables, in jcapture.h's order: the kinds and
// the function its passes name, so the dll names none), flat with each table's length
static bool cp_ready(const std::vector<std::vector<int32_t>> &t)
{
    if ((int)t.size() != cp::Capture::T_N) return false;
    if (!cp_c) cp_c = new cp::Capture(*jt_s);
    return nat_take_tables(*cp_c, t);
}
static const NatFamily cp_family = {"capture", "capture-values' and capture-words' passes and walks in the dll", "tba_cvAns0", "tba_cpNat", "tba_cpValN tba_cpWordsN",
    "tba_cpTables", cp_ready, 0, "the readers' own code answered", 0 /* needs: none */};
      // (its settings, dev\PLAN_stage6.md section 7: none; capture-values and capwords follow no recorded setting, and no longer tba_pfOn)
static value cp_val_m(value *a, int n)
{
    if (!jt_s || !cp_c || n < 2) return 0;
    try {
        if (hx_type(a[0]) != 5 || jt_gen(a[1]) != 0 || !nat_kept(a[0], cp_kept)) return 0;
        if (!cp_c->values(cp_kept.data(), (int)cp_kept.size(), cp_out)) return 0;
        return nat_list(cp_out);
    } catch (...) { nat_fault(cp_family); return 0; }
}
static value cp_words_m(value *a, int n)
{
    if (!jt_s || !cp_c || n < 3) return 0;
    try {
        if (hx_type(a[0]) != 5 || jt_gen(a[1]) != 0 || !nat_kept(a[0], cp_kept)) return 0;
        bool second = a[2] && !hx_is_null(a[2]);
        cp_tk.clear();
        if (second) {
            if (hx_type(a[2]) != 5) return 0;
            for (int i = 0, m = hx_array_size(a[2]); i < m; i++) { value v = hx_array_i(a[2], i); bool ok = true; int32_t x = v ? jt_whole(v, &ok) : 0; if (!v || !ok) return 0; cp_tk.push_back(x); }      // (fix/float-stamps: any whole number, jt_whole)
        }
        if (!cp_c->words(cp_kept.data(), (int)cp_kept.size(), cp_tk.data(), (int)cp_tk.size(), second, cp_out)) return 0;
        return nat_list(cp_out);
    } catch (...) { nat_fault(cp_family); return 0; }
}

// ---- (the shared game reads, part A1, 2026-12-21; dev\PLAN_stage6.md section 14) THE READS FAMILY (src\jreads.cpp;
// journal.hx THE IDS AND THE PICTURE NAMES, "THE IDS IN THE DLL"). A store: its apply (tba_jrdSwitch) puts tba_jrdFid,
// tba_jrdFids, tba_jrdFidOf and tba_jrdDid in the readers' tba_jrFid, tba_jrFids, tba_jrFidOf and tba_jrDid, so the function names' ids and the
// Damages' are the dll's, with the fn cards written through the one applier into the inputs' store (hence it needs inputs);
// going off, the apply hands the dll's tables to the readers through tba_jrdGive, the one it kept at its last lookup with
// the family on (tba_jrdGiveHeld: this lookup has nulled the entries), and going on takes the readers' (tba_jrdTake). Its
// tables are the readers' vocabulary, gathered by a call (tba_jrdTables(), which nat_tables evaluates twice: it has no side
// effects). Its ready is also the guard (section 14.3): every pinned function loaded with its pinned text (jr_pin_got,
// load_readers), else the family is off at this lookup with one line naming the first that is not, and the script copies
// answer. Dry is the check's (tba_jrdDry(1), journal_rdcheck.hx); the apply sets it back (0) at every lookup. A fault
// answers null and keeps nothing for that call, and counts toward the journal's pause.
// (part A2, 2026-12-22) The units' and the skills' ids whole, with their lookups and the two picture names: the apply puts
// tba_jrdUidW and tba_jrdSidW (journal.hx's wrappers, which pass tba_fullPairs to tba_jrdUid and tba_jrdSid), tba_jrdUidOf,
// tba_jrdUnits, tba_jrdUnitN, tba_jrdObj, tba_jrdObjK, and tba_jrdStemW and tba_jrdCallW (which call the readers' own where
// tba_jrdStem or tba_jrdCall answers null, not asked) in the readers' names. The ready also makes the closures the shipping
// copies call (GameHost, above), here at a lookup, where the interpreter may be entered
// (the A2 step 1 review, SHOULD-FIX 1) The host makes its closures itself, at its own step before every family's ready
// (jr_host_ready); the ready only checks they were made.
// (part C, 2026-12-22) The hand-off's look: the apply puts tba_jrdLookW (journal.hx's wrapper of tba_jrdLook) in tba_jrLook,
// which tba_jnHanded calls with its kept records; the dll writes their fields (the host's set) and answers the places it
// left to the readers' own look.
jr::Reads *jr_r;
static bool jr_ready(const std::vector<std::vector<int32_t>> &t)
{
    std::string why;
    if (!jr::pins_ok(jr_pin_got, why)) { nat_why = why; return false; }
    if (!ji_s) return false;      // (needs inputs: its store made)
    if (!jr_gh.made())
    { nat_why = "off: the game's Reg.getBattleState, Type.getClass or Type.getClassName, the class Reg, or a text's toLowerCase or first letter uppercased, not found; the script copies answer"; return false; }
    if (!jr_r) jr_r = new jr::Reads(*jt_s, *ji_s, jr_gh);
    return nat_take_tables(*jr_r, t);
}
static const NatFamily jr_family = {"reads", "the shared game reads in the dll", "tba_jrFid0", "tba_jrdNat",
    "tba_jrdFid tba_jrdFids tba_jrdFidOf tba_jrdDid tba_jrdGive tba_jrdTake tba_jrdDry tba_jrdUid tba_jrdSid tba_jrdUidOf tba_jrdUnits tba_jrdUnitN tba_jrdObj tba_jrdObjK tba_jrdStem tba_jrdCall tba_jrdFaults tba_jrdLook",
    "tba_jrdTables()", jr_ready, "tba_jrdSwitch", "the call answered nothing, and what it would have kept is not kept (the hand-off's look: the records it faulted at left to the readers' own look)", "inputs"};
      // (its settings, section 7: none; the ids follow no recorded setting, and the copies take no tba_pfOn)
// (the A2 step 1 review, note 1) the family's faults counted for the session, every entry's alike, and answered by
// tba_jrdFaults, so the dev check tells a picture name the dll faulted at (no answer) from one it did not ask (null both)
static int jr_nfaults;
static void jr_fault() { jr_nfaults++; nat_fault(jr_family); }
static value jr_faults_m(value *a, int n) { (void)a; (void)n; return (value)jr_gh.whole(jr_nfaults); }
static value jr_fid_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->fid((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_fids_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->fids((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_fid_of_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->fid_of((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_did_m(value *a, int n) { try { return jr_r && n >= 2 ? (value)jr_r->did((jr::Obj)a[0], (jr::Obj)a[1]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_give_m(value *a, int n) { (void)a; (void)n; try { return jr_r ? (value)jr_r->give() : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_take_m(value *a, int n) { try { if (jr_r && n >= 1) jr_r->take((jr::Obj)a[0]); } catch (...) { jr_fault(); } return *jt_zerov; }
// (part A2)
static value jr_uid_m(value *a, int n) { try { return jr_r && n >= 2 ? (value)jr_r->uid((jr::Obj)a[0], (jr::Obj)a[1]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_sid_m(value *a, int n) { try { return jr_r && n >= 3 ? (value)jr_r->sid((jr::Obj)a[0], (jr::Obj)a[1], (jr::Obj)a[2]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_uid_of_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->uid_of((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_units_m(value *a, int n) { (void)a; (void)n; try { return jr_r ? (value)jr_r->units() : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_unit_n_m(value *a, int n) { (void)a; (void)n; try { return jr_r ? (value)jr_r->unit_n() : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_obj_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->obj((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_objk_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->objk((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_stem_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->stem((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
static value jr_call_m(value *a, int n) { try { return jr_r && n >= 1 ? (value)jr_r->call_name((jr::Obj)a[0]) : 0; } catch (...) { jr_fault(); return 0; } }
// (part C) the hand-off's look; (the review of part C, SHOULD-FIX 1) a call that faulted at any record, which it left to the
// readers' own look, counts one fault, logged, as a call that faulted whole does
static value jr_look_m(value *a, int n)
{
    try { value x = jr_r && n >= 1 ? (value)jr_r->look_kept((jr::Obj)a[0]) : 0; if (jr_r && jr_r->look_faults() > 0) jr_fault(); return x; }
    catch (...) { jr_fault(); return 0; }
}
static value jr_dry_m(value *a, int n) { double d = 0; if (jr_r && n >= 1) jr_r->dry(hx_num_of(a[0], &d) && d != 0); return *jt_zerov; }

// ---- (perf stage 6, step 3, 2026-12-21; dev\PLAN_stage6.md section 15) the strikes' passes and walks (journal_strikes.hx;
// src\jstrikes.cpp): asked through journal_strikes.hx's asks, as tba_jsHandN(records, r) at a hand-off's first record the
// strikes take (the answer for r and the records after it in the list, a hand-off's records being its last) and
// tba_jsUseN(records, r) where the readers ask a record's use (tba_jsUseOf). A search: the first answers one list, the one
// empty list, or null; the second a stamp or null (the readers' own code: the list not the store's, a record it does not
// hold, a fault: their own passes and walk then make the answer). The readers apply it themselves, on their table and their
// use objects, as before. Its settings (dev\PLAN_stage6.md section 7, "Its settings"): none. The waits, which follow
// tba_jsWaitLand and tba_jsWaitOther, stay the readers' (tba_jsCounted), so the native code reads no setting. Its needs: none
static int32_t jt_place(value list, value r, int &g);      // (THE STORE ANSWERS THE WALKS, below)
js::Strikes *js_s;
static js::Strikes *jk_strikes() { return jk_js_on ? js_s : nullptr; }      // == perf stage 6 == (step 5a: THE SKIP asks the strikes while they are the dll's)
static jt::Answer js_out;
// made once; the readers' tables handed over at each lookup (journal_strikes.hx tba_jsTables, in jstrikes.h's order: the
// kinds and the timer's function tests, so the dll names none; the battle's core is the store's own list, Store::on_core),
// flat with each table's length; any other number of tables than js::Strikes::T_N gives the family no answer
static bool js_ready(const std::vector<std::vector<int32_t>> &t)
{
    if ((int)t.size() != js::Strikes::T_N) return false;
    if (!js_s) js_s = new js::Strikes(*jt_s);
    return nat_take_tables(*js_s, t);
}
static const NatFamily js_family = {"strikes", "the strikes' passes and walks in the dll", "tba_jsAns0", "tba_jsNat", "tba_jsHandN tba_jsUseN tba_jsCapN tba_jsNumN",
    "tba_jsTables", js_ready, 0, "the readers' own code answered", 0 /* needs: none */, "reads inputs" /* asks: its capture (js_cap_ok) */};
static value js_hand_m(value *a, int n)
{
    if (!jt_s || !js_s || n < 2) return 0;
    try {
        int g; int32_t at = jt_place(a[0], a[1], g);
        if (at < 0 && (hx_type(a[1]) == 0xff || hx_type(a[1]) == 1)) {      // == perf stage 6 == (step 5b: from a stamp, the hand-off's first record, which may be kept out of the list: THE BOUNDARY)
            bool ok = true; int32_t st = jt_whole(a[1], &ok); g = ok ? jt_gen(a[0]) : -1; at = g == 0 ? jt_s->find(st) : -1;
        }
        if (at < 0 || g != 0 || !js_s->hand(at, js_out)) return 0;
        return nat_list(js_out);
    } catch (...) { nat_fault(js_family); return 0; }
}
static value js_use_m(value *a, int n)
{
    if (!jt_s || !js_s || n < 2) return 0;
    try {
        int g; int32_t at = jt_place(a[0], a[1], g), s = 0;
        if (at < 0 || !js_s->use(g, at, s)) return 0;
        return hx_int(s);
    } catch (...) { nat_fault(js_family); return 0; }
}
// (perf/strikes-capture, 2026-12-23; dev\PLAN_stage6.md 14.4, "After A2") THE STRIKES' CAPTURE: tba_jsCapN(r, tba_fullPairs) at
// each record handed (journal_strikes.hx tba_jsCapture, through tba_jsCapAsk), tba_jsNumN(o, tba_fullPairs) at a number with no
// journal note (tba_jsNumber, through tba_jsNumAsk): the game read through the shared game reads' host (jr_gh), the ids
// asked of the reads family (jr_r), a record's inputs written into the inputs' store (ji_s). Each answers a list (the
// capture's: the one empty list once written; with the strikes' check in place, its writes, nothing written, as the ids'
// asks only look), or null: declined, the readers' own (tba_jsCapAns0, tba_jsNumAns0) answering, or a fault, counted toward
// the journal's pause. Asked only while js_cap_ok (nat_lookup, from the family's asks, NatFamily): the reads family and the inputs on at this lookup, and
// either the strikes' check in place or neither of theirs (a check of theirs without the strikes' runs only the readers'
// capture, so their tables and stores stay in step with the readers'). The strikes do not name reads or inputs in their
// needs: with timers kept out of the readers' list the boundary turns the journal off when the strikes come up off (THE
// BOUNDARY NEEDS ITS FAMILIES), and the capture has a way back that the passes have not, so the reads being off leaves the
// capture to the readers and the journal on
static bool js_cap_ok;
static jt::Answer js_cout;
static value js_cap_m(value *a, int n)
{
    if (!js_cap_ok || !js_s || !jr_r || !ji_s || n < 2) return 0;
    try { return js_s->cap(*jr_r, jr_gh, *ji_s, (jr::Obj)a[0], (jr::Obj)a[1], js_cout) ? nat_list(js_cout) : 0; }
    catch (...) { nat_fault(js_family); return 0; }
}
static value js_num_m(value *a, int n)
{
    if (!js_cap_ok || !js_s || !jr_r || n < 2) return 0;
    try { return js_s->num(*jr_r, jr_gh, (jr::Obj)a[0], (jr::Obj)a[1], js_cout) ? nat_list(js_cout) : 0; }
    catch (...) { nat_fault(js_family); return 0; }
}


// ---- THE LOOK FAMILY: the readers' walks that ask names (battle.hx tba_fighters, tba_fxList; floating.hx
// tba_icNamesOf, tba_icNames) in the dll (src\jsync.cpp), each skill's name asked of the game once a look (sy_look, around
// root_sync). The switch (sync.hx tba_lkSwitch) puts the dll's functions in the five names and hands over the readers' own,
// which answer a call the dll cannot read (sy_own_call). Its 30th fault turns it off for the session, the journal untouched.
enum { SY_FIGHTERS, SY_FXLIST, SY_ICOF, SY_IC, SY_SAME, SY_N };      // (sync.hx tba_lkSwitch's order of the copies it hands over)
static sy::Look *sy_l;
static value *sy_own[SY_N];
static bool sy_faulted;
static uint64_t sy_faults_n;
static bool sy_dead, sy_off_due;      // (30 faults: off for the session, sy_fault; the switch made after the readers' call, sy_off_check)
static bool sy_ready(const std::vector<std::vector<int32_t>> &t)
{
    (void)t;
    if (sy_dead) { nat_why = "off: its walks faulted 30 times this session; the readers' own copies answer"; return false; }
    if (!hx_can_callN()) { nat_why = "off: the interface offers no val_callN, which the way back with three arguments needs"; return false; }
    if (!hx_can_bool()) { nat_why = "off: the interface offers no val_bool, so the walks could not read a Bool (iconOnly, isDummy) as the readers do"; return false; }      // (the review of step (b), note 5)
    if (!hx_string_of(hx_int(0))) { nat_why = "off: the game's Std.string not found, which a name that is not a text needs"; return false; }
    if (!sy_l) sy_l = new sy::Look(jr_gh);
    return true;
}
static const NatFamily sy_family = {"look", "the look's name walks in the dll", "tba_fighters0", "tba_lkNat",
    "tba_lkFighters tba_lkFxList tba_lkIcNamesOf tba_lkIcNames tba_lkSameN tba_lkOwn", 0, sy_ready, "tba_lkSwitch", "the readers' own copy answered that call", 0 /* needs: none */};
// a fault of the look's (logged as nat_fault logs one; counted toward its own 30, not the journal's pause)
static void sy_fault()
{
    sy_faults_n++;
    if (sy_faults_n <= 20) log_line("journal", "perf stage 6: %s faulted at frame %ld; %s", sy_family.what, g.frames, sy_family.fault);
    if (sy_faults_n == 30) sy_off_due = true;
}
// after the readers' call: the 30th fault turns the family off, the scripted copies back in the five names, the journal untouched
static void sy_off_check()
{
    if (!sy_off_due) return;
    sy_off_due = false; sy_dead = true;
    run_script("tba_lkNat = false; tba_lkSwitch(false); 0");
    log_line("journal", "perf stage 6: %s off for the session after 30 faults: the readers' own copies answer, and the journal runs on", sy_family.what);
    event_row("jn_off", "the look family, after 30 faults");
}
static void sy_look(bool in) { if (sy_l) { if (in) sy_l->begin(); else sy_l->end(); } if (!in) sy_off_check(); }
// a call the dll did not answer: the readers' own copy, with the call's arguments (a throw there is the readers' own)
static value sy_own_call(int i, value *a, int n)
{
    bool f = sy_faulted; sy_faulted = false;
    if (!sy_own[i] || hx_type(*sy_own[i]) != 6) { sy_fault(); return 0; }      // (never handed over: the switch hands every copy before it puts a dll function in place)
    value r = hx_callN(*sy_own[i], a, n);
    if (f) sy_fault();
    return r;
}
#define SY_ENTRY(fname, idx, argc, call) \
    static value fname(value *a, int n) \
    { \
        if (sy_l && n == argc) { try { jr::Obj o = 0; if (sy_l->call) { return (value)o; } } catch (...) { sy_faulted = true; } } \
        return sy_own_call(idx, a, n); \
    }
SY_ENTRY(sy_fighters_m, SY_FIGHTERS, 1, fighters((jr::Obj)a[0], o))
SY_ENTRY(sy_fx_list_m, SY_FXLIST, 1, fx_list((jr::Obj)a[0], o))
SY_ENTRY(sy_ic_of_m, SY_ICOF, 3, ic_names_of((jr::Obj)a[0], (jr::Obj)a[1], (jr::Obj)a[2], o))
SY_ENTRY(sy_ic_m, SY_IC, 1, ic_names((jr::Obj)a[0], o))
SY_ENTRY(sy_same_m, SY_SAME, 1, same((jr::Obj)a[0], o))
#undef SY_ENTRY
// tba_lkOwn(copies): the readers' own copies, in SY_*'s order, held for the way back
static value sy_own_m(value *a, int n)
{
    if (n >= 1 && hx_type(a[0]) == 5)
        for (int i = 0; i < SY_N && i < hx_array_size(a[0]); i++) { value f = hx_array_i(a[0], i); if (sy_own[i]) *sy_own[i] = f; else sy_own[i] = hx_root(f); }
    return *jt_zerov;
}
static const NatFamily *const nat_families[] = { &ja_family, &ji_family, &cp_family, &jr_family, &js_family, &sy_family, &jc_family, &jd_family };
static std::unordered_map<std::string, bool> nat_now, nat_ask;      // (this lookup) each family on, its check put in place, and whether it may ask the families it asks (NatFamily's asks)
// whether TBA_NATIVE names the family: names joined by commas, each read whole (spaces and tabs around it left out), so
// "capwords" does not name "words", nor "noattach" "attach". Unset: every family on. dev\journal_test\jstore.py's nat_on
// reads the list the same way; offline, unset is every family off, so the replays run the readers' own code
static bool nat_on(const char *name)
{
    char e[512] = {0}; SetLastError(0); DWORD got = GetEnvironmentVariableA("TBA_NATIVE", e, sizeof e);
    if (got == 0) return GetLastError() == ERROR_ENVVAR_NOT_FOUND;      // (set and empty: names none; an empty value leaves the last error as it was, so it is cleared first)
    if (got >= sizeof e) return false;
    size_t nl = strlen(name);
    for (const char *p = e; ; ) {
        const char *c = strchr(p, ','), *a = p, *b = c ? c : p + strlen(p);
        while (a < b && (*a == ' ' || *a == '\t')) a++;
        while (b > a && (b[-1] == ' ' || b[-1] == '\t')) b--;
        if ((size_t)(b - a) == nl && strncmp(a, name, nl) == 0) return true;
        if (!c) return false;
        p = c + 1;
    }
}
// Each family, in this order (the contract a check that wraps at every call relies on; dev\journal_test\jstore.py _family
// keeps it offline): its entries loaded from the dll, its flag set, its apply called (on or off), then its check
static void nat_lookup()
{
    if (!nat_none) nat_none = hx_root(hx_array_new());
    jr_host_ready();      // (the A2 step 1 review, SHOULD-FIX 1: THE HOST'S OWN STEP, before any family's ready)
    nat_now.clear(); nat_ask.clear();
    std::unordered_map<std::string, std::string> sts;      // (this lookup) each family's line words, "on" or "off: ..." (THE BOUNDARY NEEDS ITS FAMILIES, below)
    for (const NatFamily *f : nat_families) {
        bool want = nat_on(f->name), tabs_ok = true, made = false, on = false; char q[512];
        std::string need_off;      // (a family it needs that is not on at this lookup: the rows are in order, so it was switched already)
        for (const char *p = f->needs ? f->needs : ""; *p; ) { const char *e = strchr(p, ' '); if (!e) e = p + strlen(p); std::string w(p, (size_t)(e - p)); if (!w.empty() && !nat_now[w] && need_off.empty()) need_off = w; p = *e ? e + 1 : e; }
        nat_why.clear();
        if (want && need_off.empty() && jt_ready && jt_s) { std::vector<std::vector<int32_t>> tabs; tabs_ok = !f->tables || nat_tables(f->tables, tabs); made = tabs_ok && f->ready(tabs); }
        std::vector<std::string> ents; for (const char *p = f->entry; *p; ) { const char *e = strchr(p, ' '); if (!e) e = p + strlen(p); if (e > p) ents.emplace_back(p, (size_t)(e - p)); p = *e ? e + 1 : e; }
        std::string ld = std::string(f->readers) + "; var L = Type.resolveClass(\"cpp.Lib\"); ", ok = "true", off = std::string(f->flag) + " = false; ";
        for (const std::string &e : ents) { ld += e + " = L.load(\"lime\", \"" + e + "\", -1); "; ok = "(" + ok + " && " + e + " != null)"; off += e + " = null; "; }
        if (made) on = run_script(ld + ok + " ? 1 : 0") == "1";
        run_script(on ? std::string(f->flag) + " = true; 0" : off + "0");
        if (f->apply) { _snprintf(q, sizeof q, "%s; %s(%s); 0", f->readers, f->apply, on ? "true" : "false"); q[sizeof q - 1] = 0; run_script(q); }      // (its readers loaded: their functions or the dll's put in place)
        nat_now[f->name] = on;
        {   // (step 19) ONE RULE FOR A FAMILY THAT ASKS ANOTHER (NatFamily's asks): it on, each it asks on, and its check in place or none of theirs
            bool ok = on;
            for (const char *p = f->asks ? f->asks : ""; *p; ) { const char *e = strchr(p, ' '); if (!e) e = p + strlen(p); std::string w(p, (size_t)(e - p)); if (!w.empty()) ok = ok && nat_now[w]; p = *e ? e + 1 : e; }
            nat_ask[f->name] = ok;
        }
        std::string &st = sts[f->name]; st = on ? "on" : !want ? "off: TBA_NATIVE does not name it" : !need_off.empty() ? "off: needs " + need_off : !jt_ready || !jt_s ? "off: the record store not used" : !tabs_ok ? "off: its readers' tables not read" : !made ? (!nat_why.empty() ? nat_why : f->tables ? "off: its readers' tables not taken" : "off: its native code could not be made ready (the inputs: the game's Std.string not found)") : "off: its readers or the dll's functions not found";
        log_line("journal", "perf stage 6: %s %s%s", f->what, st.c_str(),
                 on && !jn_off_why.empty() ? (f == &sy_family ? "; the journal is off, and the look's walks, the old path's, still answer" : "; but the journal is off, so it is asked nothing until a full reload of the readers lifts that") : "");      // (perf stage 6, step 1, the merge reviews: a lookup while the journal is off)
    }
    // (perf/strikes-capture) the strikes' capture asked of the dll at this lookup (js_cap_m), else the readers' own, with its line
    // (step 19) from the strikes' asks ("reads inputs"): its meaning as before, byte for byte, the strikes, the reads and the inputs
    // on, and the strikes' check in place or neither of theirs; then the two objects made
    js_cap_ok = nat_ask["strikes"] && jr_r && ji_s;
    if (nat_now["strikes"] && !js_cap_ok)
        log_line("journal", "perf stage 6: the strikes' capture is the readers' own at this lookup (%s)",
                 !nat_now["reads"] ? "the shared game reads are off" : !nat_now["inputs"] ? "the replay inputs are off" : "the reads' or the inputs' check is in place without the strikes'");
    // == perf stage 6 == (step 5a) THE SKIP reads the inputs and the strikes while they are the dll's, and checks itself with
    // the families' check (TBA_NATIVE_CHECK=1: the readers called anyway, journal.hx tba_jnSkipCheck); a lookup is a mark
    jk_ji_on = nat_now["inputs"]; jk_js_on = nat_now["strikes"];
    jk_get().mark(false);
    // == perf stage 6 == (the 5b5 review's finding 1, 2026-12-22; dev\PLAN_stage6.md 16.5.1) THE BOUNDARY NEEDS ITS FAMILIES. With
    // timers kept out of the readers' list (jt_bound, fixed when the store was made, before its first add), attachment, the
    // inputs and the strikes have no way back in the readers' own code, which walks the list. TBA_NATIVE naming them is read
    // once (jt_lookup); whether each comes on is this lookup's. One that comes up off (its tables not read or not taken, its
    // ready false, an entry not loaded: a reader file and the dll out of step after a reload) would run on a list with no
    // timers, unflagged (attachment's search moved 7 of the probe battle's 134 anchors ahead of their hits), and the timers
    // kept out cannot be given back to the list. So the journal is turned off for the session: its line and its jn_off row,
    // and battle speech stops (no other path is kept: his ruling of 2026-12-24). A full reload that finds the family on lifts it
    // (jn_reload_resume runs this lookup again). Not where the store is not used (the journal's readers not loaded: every
    // family off for that) or the journal is off already. Offline: dev\journal_test\jstore.py install (Host.go_off)
    if (jt_bound && jt_ready && jt_s && jn_off_why.empty())
        for (const NatFamily *f : nat_families)
            if ((!strcmp(f->name, "attach") || !strcmp(f->name, "inputs") || !strcmp(f->name, "strikes")) && !nat_now[f->name]) {
                jn_off(std::string("timers are kept out of the readers' list (step 5b's boundary), which needs ") + f->what + ", and it is " + sts[f->name]);
                break;
            }
}
extern "C" {
__declspec(dllexport) void *tba_jtAt__MULT() { return (void *)&jt_at_m; }
__declspec(dllexport) void *tba_jtTie__MULT() { return (void *)&jt_tie_m; }
__declspec(dllexport) void *tba_jtRows__MULT() { return (void *)&jt_rows_m; }
__declspec(dllexport) void *tba_jtFade__MULT() { return (void *)&jt_fade_m; }
__declspec(dllexport) void *tba_jtSpan__MULT() { return (void *)&jt_span_m; }
__declspec(dllexport) void *tba_jtBattle__MULT() { return (void *)&jt_battle_m; }
__declspec(dllexport) void *tba_jtCarry__MULT() { return (void *)&jt_carry_m; }      // == perf stage 6 == (step 5a: THE SKIP's questions)
__declspec(dllexport) void *tba_jtList__MULT() { return (void *)&jt_list_m; }
__declspec(dllexport) void *tba_jtBound__MULT() { return (void *)&jt_bound_m; }      // == perf stage 6 == (step 5b's step 1: STORE PLACES AS THE READERS' MEASURE, THE STORE'S LATEST RECORD)
__declspec(dllexport) void *tba_jtNewest__MULT() { return (void *)&jt_newest_m; }
__declspec(dllexport) void *tba_jtNewestFrame__MULT() { return (void *)&jt_newest_frame_m; }
__declspec(dllexport) void *tba_jtLatest__MULT() { return (void *)&jt_latest_m; }
__declspec(dllexport) void *tba_jtLatestFrame__MULT() { return (void *)&jt_latest_frame_m; }
__declspec(dllexport) void *tba_jaSolveN__MULT() { return (void *)&ja_solve_m; }      // == perf stage 6 ==
// (builder B) the replay inputs
__declspec(dllexport) void *tba_jiIn__MULT() { return (void *)&ji_in_m; }
__declspec(dllexport) void *tba_jiGet__MULT() { return (void *)&ji_get_m; }
__declspec(dllexport) void *tba_jiCard__MULT() { return (void *)&ji_card_m; }
__declspec(dllexport) void *tba_jiCardOf__MULT() { return (void *)&ji_card_of_m; }
__declspec(dllexport) void *tba_jiPolled__MULT() { return (void *)&ji_polled_m; }
__declspec(dllexport) void *tba_jiLookIn__MULT() { return (void *)&ji_look_in_m; }
__declspec(dllexport) void *tba_jiLooked__MULT() { return (void *)&ji_looked_m; }
__declspec(dllexport) void *tba_jiIds__MULT() { return (void *)&ji_ids_m; }
__declspec(dllexport) void *tba_jiSv__MULT() { return (void *)&ji_sv_m; }
__declspec(dllexport) void *tba_jiCards__MULT() { return (void *)&ji_cards_m; }
__declspec(dllexport) void *tba_jiPoll__MULT() { return (void *)&ji_poll_m; }
__declspec(dllexport) void *tba_jiLook__MULT() { return (void *)&ji_look_m; }
__declspec(dllexport) void *tba_jiSetDue__MULT() { return (void *)&ji_set_due_m; }
__declspec(dllexport) void *tba_jiSet__MULT() { return (void *)&ji_set_m; }
__declspec(dllexport) void *tba_jiInRows__MULT() { return (void *)&ji_in_rows_m; }
__declspec(dllexport) void *tba_jiBattle__MULT() { return (void *)&ji_battle_m; }
// (step 2) capture-values' and capture-words' passes and walks
__declspec(dllexport) void *tba_cpValN__MULT() { return (void *)&cp_val_m; }
__declspec(dllexport) void *tba_cpWordsN__MULT() { return (void *)&cp_words_m; }
// (the shared game reads, part A1) the reads family
__declspec(dllexport) void *tba_jrdFid__MULT() { return (void *)&jr_fid_m; }
__declspec(dllexport) void *tba_jrdFids__MULT() { return (void *)&jr_fids_m; }
__declspec(dllexport) void *tba_jrdFidOf__MULT() { return (void *)&jr_fid_of_m; }
__declspec(dllexport) void *tba_jrdDid__MULT() { return (void *)&jr_did_m; }
__declspec(dllexport) void *tba_jrdGive__MULT() { return (void *)&jr_give_m; }
__declspec(dllexport) void *tba_jrdTake__MULT() { return (void *)&jr_take_m; }
__declspec(dllexport) void *tba_jrdDry__MULT() { return (void *)&jr_dry_m; }
__declspec(dllexport) void *tba_jrdUid__MULT() { return (void *)&jr_uid_m; }      // (part A2)
__declspec(dllexport) void *tba_jrdSid__MULT() { return (void *)&jr_sid_m; }
__declspec(dllexport) void *tba_jrdUidOf__MULT() { return (void *)&jr_uid_of_m; }
__declspec(dllexport) void *tba_jrdUnits__MULT() { return (void *)&jr_units_m; }
__declspec(dllexport) void *tba_jrdUnitN__MULT() { return (void *)&jr_unit_n_m; }
__declspec(dllexport) void *tba_jrdObj__MULT() { return (void *)&jr_obj_m; }
__declspec(dllexport) void *tba_jrdObjK__MULT() { return (void *)&jr_objk_m; }
__declspec(dllexport) void *tba_jrdStem__MULT() { return (void *)&jr_stem_m; }
__declspec(dllexport) void *tba_jrdCall__MULT() { return (void *)&jr_call_m; }
__declspec(dllexport) void *tba_jrdFaults__MULT() { return (void *)&jr_faults_m; }      // (the A2 step 1 review, note 1)
__declspec(dllexport) void *tba_jrdLook__MULT() { return (void *)&jr_look_m; }      // (part C)
// (step 3) the strikes' passes and walks
__declspec(dllexport) void *tba_jsHandN__MULT() { return (void *)&js_hand_m; }
__declspec(dllexport) void *tba_jsUseN__MULT() { return (void *)&js_use_m; }
__declspec(dllexport) void *tba_jsCapN__MULT() { return (void *)&js_cap_m; }      // (perf/strikes-capture)
__declspec(dllexport) void *tba_jsNumN__MULT() { return (void *)&js_num_m; }
// (perf/sync-native) the look family
__declspec(dllexport) void *tba_lkFighters__MULT() { return (void *)&sy_fighters_m; }
__declspec(dllexport) void *tba_lkFxList__MULT() { return (void *)&sy_fx_list_m; }
__declspec(dllexport) void *tba_lkIcNamesOf__MULT() { return (void *)&sy_ic_of_m; }
__declspec(dllexport) void *tba_lkIcNames__MULT() { return (void *)&sy_ic_m; }
__declspec(dllexport) void *tba_lkSameN__MULT() { return (void *)&sy_same_m; }
__declspec(dllexport) void *tba_lkOwn__MULT() { return (void *)&sy_own_m; }
}
// == perf stage 6 == (2026-12-16, dev\PLAN_stage6.md "Builder C") THE STORE ANSWERS THE WALKS (jstore.h OUTER USE, THE WALKS UP
// A RECORD'S PARENTS). Each takes the record itself, found in the list by its stamp and told by being the same object there;
// -2 for a list that is not the store's or a record that is not the list's (perf stage 6, step 1: the readers then take none
// and write a "jn_store" row, journal.hx THE STORE'S ANSWER MISSING; the old walks they ran are retired)
static int32_t jt_place(value list, value r, int &g)
{
    int t = hx_type(r); g = -1;
    if (t == 0 || t == 0xff || (t >= 1 && t <= 3) || t == 5) return -1;      // (no record: null, a number, a bool, a text, a list)
    g = jt_gen(list); int32_t st = g < 0 ? INT32_MIN : jt_stamp_of(r);
    int32_t at = st == INT32_MIN ? -1 : jt_s->gen(g).find(st);
    return at >= 0 && jt_obj(list, g, at, false) == r ? at : -1;      // (perf stage 6, step 5b: the store's place, told by the list's object or a kept-out record's view, THE BOUNDARY)
}
// tba_jtUse(list, r): delivery's outer use of record r: a stamp, 0 none; -2 not the store's
static value jt_use_m(value *a, int n)
{
    int g; int32_t at = jt_s && n >= 2 ? jt_place(a[0], a[1], g) : -1;
    return hx_int(at < 0 ? -2 : jt_s->outer_of(g, at));
}
// tba_jtNear(list, r, set, d0, n): the nearest record of set's kinds on r's chain, from d0 steps up, at most n records looked
// at (journal.hx tba_jnNear, tba_jrWordUp): its place in the list, -1 none; -2 not the store's, a set it did not make, or a
// set or count not a whole number (jt_whole)
static value jt_near_m(value *a, int n)
{
    bool ok = true; int g;
    if (!jt_s || n < 5) return hx_int(-2);
    int32_t set = jt_whole(a[2], &ok), d0 = jt_whole(a[3], &ok), lim = jt_whole(a[4], &ok);
    int32_t at = ok ? jt_place(a[0], a[1], g) : -1;
    if (at < 0) return hx_int(-2);
    int32_t f = jt_s->nearest(g, at, set, d0, lim);
    return hx_int(f < 0 ? f : jt_s->gen(g).recs[(size_t)f].lp);      // (perf stage 6, step 5b: its place in the list; a kept-out record, which no set asked names, -1)
}
// tba_jtKinds(kinds): a kind set's number, for tba_jtNear (made once a set: the same kinds, the same number); -1 not a list of texts
static value jt_kinds_m(value *a, int n)
{
    if (!jt_s || n < 1 || hx_type(a[0]) != 5) return hx_int(-1);
    std::vector<int32_t> ids;
    for (int i = 0, k = hx_array_size(a[0]); i < k; i++) { value v = hx_array_i(a[0], i); if (hx_type(v) != 3) return hx_int(-1); std::string s = hx_to_string(v); ids.push_back(jt_s->str(s)); }
    return hx_int(jt_s->kind_set(ids.data(), (int)ids.size()));
}
extern "C" {
__declspec(dllexport) void *tba_jtUse__MULT() { return (void *)&jt_use_m; }
__declspec(dllexport) void *tba_jtView__MULT() { return (void *)&jt_view_m; }      // == perf stage 6 == (step 5b: THE BOUNDARY)
__declspec(dllexport) void *tba_jtCounts__MULT() { return (void *)&jt_counts_m; }
__declspec(dllexport) void *tba_jtTimers__MULT() { return (void *)&jt_timers_m; }
__declspec(dllexport) void *tba_jtKidsAll__MULT() { return (void *)&jt_kids_all_m; }
__declspec(dllexport) void *tba_jtMoveOut__MULT() { return (void *)&jt_move_out_m; }
__declspec(dllexport) void *tba_jtWatch__MULT() { return (void *)&jt_watch_m; }
__declspec(dllexport) void *tba_jtEnded__MULT() { return (void *)&jt_ended_m; }
__declspec(dllexport) void *tba_jtEnds__MULT() { return (void *)&jt_ends_m; }
__declspec(dllexport) void *tba_jtNear__MULT() { return (void *)&jt_near_m; }
__declspec(dllexport) void *tba_jtKinds__MULT() { return (void *)&jt_kinds_m; }
}
