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

extern void hooks_register_names();
// the reader files, in the order of src/readers/manifest.txt (build/readers_inc.cpp, made by tools/embed_readers.py)
extern const unsigned readers_count; extern const char *const readers_names[]; extern const unsigned char *const readers_data[]; extern const unsigned readers_lens[];

static value *root_sync, *root_events, *root_key, *root_brok, *root_brwhy, *root_mcdirs;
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

struct ReaderFile { std::string name, text; bool missing; };
// The reader files in the manifest's order. A release has them embedded.
static std::vector<ReaderFile> reader_files()
{
    std::vector<ReaderFile> r;
    for (unsigned i = 0; i < readers_count; i++) { ReaderFile f; f.name = readers_names[i]; f.text.assign((const char *)readers_data[i], readers_lens[i]); f.missing = false; r.push_back(f); }
    return r;
}

// Runs every reader file in order. Each must answer
// "tba ok", its last line, or the load stops there and says which file and what the interpreter said.
static bool load_readers(std::string &why, const std::string &only = std::string())
{
    int ran = 0;
    for (auto &f : reader_files()) {
        if (!only.empty() && f.name != only) continue;
        if (f.missing) { why = f.name + ": the file could not be read"; return false; }
        std::string r = run_script(f.text); ran++;
        if (r != "tba ok") { why = f.name + ": " + (r.empty() ? "no answer" : r); return false; }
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
    if (!load_readers(why)) { fail("the readers script did not load (" + why + ")"); return; }
    // the self-check: every class and field name the readers need, checked by the readers themselves
    std::string missing = run_script("tba_selfcheck()");
    hooks_roots_init();      // (2026-12-05) the collector's roots for the noted objects, made here on the game's thread before any hook can note
    std::string hooks_missing; bool hooks_ok = hooks_install(hooks_missing);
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
    if (kd.any_input) { speech_stop(); if (!menu) pump_request_sync(3); }
    else if (kd.look && !menu) pump_request_sync(3);  // a held direction or page key repeating: look, as for a press, but let the line already said finish (EDGE REPEAT)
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
                    while (ai < s_args.size() && s_args[ai].seq <= (long)oi) push_arg(s_args[ai++]);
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
    if (settings_menu_open()) settings_menu_frame();  // the menu's hold on input, renewed for the next frame
    if (sync_frames > 0) {
        sync_frames--;
        static long s_flags; static bool s_input; s_flags = flags; s_input = (kd.any_input || kd.look) && !menu && !settings_menu_open();   // (a held key's repeats are still the player's input to the readers: a move they make cuts in; a key of the settings menu's is not the game's input)
        std::string ex = hx_guard([](void *) { handle_records(hx_call2(*root_sync, hx_int((int)s_flags), hx_bool(s_input))); }, 0);
        if (!ex.empty()) { static int n; if (n++ < 20) log_line("FAULT", "the readers raised an exception at frame %ld: %s", g.frames, ex.c_str()); mode_end("an error in the readers", true); }
    }
    // the new-version notice (update.cpp; the setting update_check): its request starts here at the first frame after
    // the greeting was said, on a thread of its own; its line, when the answer comes, is held after this frame's own
    // lines, queued, so it never cuts in front of what the player just did
    update_check_frame();
    speech_flush();
}
