// pump.cpp - the frame pump: the work the mod does once per frame, on the game's own thread, at the frame flip.
//
// Nothing here runs unless something happened: a hook's note (the pointer moved, a sub-screen opened or
// closed, a dialogue page was set), or player input. Then, at the frame's end, the readers look at what the
// game now shows (src/readers/*.hx, run by the game's own script interpreter, everything by name), hand back typed
// parts, the composer makes each utterance, and the speech service sends them. The readers compare against
// what was last spoken, so a selection is spoken once, when it really changed, and a list refilled in place
// under an unmoved cursor is caught by the identity of the option, not its index.
//
// Start-up: after the game's first frames, find the wanted functions by name, start the script interpreter,
// load the readers, check every name the mod needs, place the hooks, and say what is missing if anything is.
#include "mod.h"
#include <algorithm>

extern void hooks_register_names();
// the reader files, in the order of src/readers/manifest.txt (build/readers_inc.cpp, made by tools/embed_readers.py)
extern const unsigned readers_count; extern const char *const readers_names[]; extern const unsigned char *const readers_data[]; extern const unsigned readers_lens[];

static value *root_sync, *root_events, *root_key, *root_brok;
static int sync_frames;
static bool text_entry;
static bool greeted;

void pump_request_sync(int frames) { if (frames > sync_frames) sync_frames = frames; }

static std::string run_script(const std::string &src);

// ---- THE MISSION MAP'S BRANCH MODE (owner ruling 4) ----
// While the mode is on, the hold (hooks.cpp) answers "not pressed" to the game's direction, select and cancel
// questions, and the mod's own key listener hands those keys to the readers instead (keys.cpp). Everything here
// is built to let go:
//   - the hold needs its lease renewed every frame, and it is renewed only after the readers have answered,
//     this frame, that the mission map still has the input (tba_brOk gives "ok"; anything else, an error or no
//     answer at all ends the mode);
//   - any exception in the readers while the mode is on ends it;
//   - a mode key the readers do not acknowledge ends it;
//   - the window losing the keyboard, or a text field opening, ends it;
//   - if this update itself stops running, the lease runs out in a quarter of a second and the hold lets go alone.
static bool mode_on; static bool mode_ack;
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
    mode_on = true;
    hold_begin(); keys_branch_mode(true);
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

static void handle_records(value arr)
{
    int n = hx_array_size(arr);
    for (int i = 0; i < n; i++) {
        value rec = hx_array_i(arr, i); int m = hx_array_size(rec);
        if (m < 2) continue;
        std::string mode = hx_to_string(hx_array_i(rec, 0)), why = hx_to_string(hx_array_i(rec, 1));
        if (mode == "C") {                                  // a control record from the readers, not speech
            std::string a = m > 2 ? hx_to_string(hx_array_i(rec, 2)) : "", b = m > 3 ? hx_to_string(hx_array_i(rec, 3)) : "";
            if (why == "textentry") text_entry = a == "1";
            else if (why == "skillword") compose_set_skill_word(a, b);
            else if (why == "log") { log_line("readers", "%s", a.c_str()); if (mode_on && a.compare(0, 10, "sync error") == 0) mode_end("an error in the readers", true); }
            else if (why == "branch") { mode_ack = true; if (a == "1") mode_begin(); else if (a == "0") mode_end(b == "tail" ? "left by the player with select or cancel" : "left by the player with the mode's key", false, b == "tail"); }   // the readers' word on the branch mode: 1 entered, 0 left, ok still in it
            else if (why == "resync") pump_request_sync(atoi(a.c_str()));
            else if (why == "clip") { if (!keys_set_clipboard(a.c_str())) log_line("FAULT", "the clipboard could not be set"); }   // the seed key (Q7-KEYS): the text the game shows after "Seed:"
            else if (why == "battlespeed") speech_cap_on = atof(a.c_str()) > 1.01 ? 1 : 0;   // the backlog cap applies only above the game's normal battle speed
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
    { char cfg[400]; _snprintf(cfg, sizeof cfg, "tba_verbosity = %d; tba_hpOnHighlight = %s; tba_reportOrder = %d; tba_counterInReview = %s; tba_placeWords = %s; tba_sideWords = %s; tba_panelAuto = %s; 0", settings.combat_verbosity, settings.hp_on_highlight ? "true" : "false", settings.turn_order_reports, settings.class_counters ? "true" : "false", settings.place_words ? "true" : "false", settings.side_words ? "true" : "false", settings.panel_auto ? "true" : "false"); run_script(cfg); }   // the settings the readers follow
    run_script(hold_ready() ? "tba_brAvail = true; 0" : "tba_brAvail = false; 0");   // the branch mode is offered only when its hold is fully placed
    return true;
}

static void fail(const std::string &what)
{
    g.failed = true;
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
    KeyDrain kd; keys_drain(kd, text_entry);
    if (kd.any_input) { speech_stop(); pump_request_sync(3); }
    mode_frame(kd);                                   // the branch mode: its checks, then the hold's lease for this frame
    if (kd.cancel) run_script("tba_cancelSeen = 3; 0");     // the next looks know a cancel was pressed (the battle status screen says "back to" its fighter)
    for (int a : kd.actions) {
        if (a == ACT_HISTORY_PREV) history_prev();
        else if (a == ACT_HISTORY_NEXT) history_next();
        else if (a == ACT_HISTORY_NEWEST) history_newest();
        else if (a == ACT_REPEAT) history_repeat();
    }
    long flags = hooks_take_flags();
    if (flags) pump_request_sync(2);
    static std::vector<ObjNote> s_objs; static std::vector<int> s_keys; static std::vector<ArgNote> s_args;
    hooks_take_objects(s_objs); hooks_take_arg_notes(s_args); s_keys.clear();
    for (int a : kd.actions) if (a >= ACT_READER_KEY) s_keys.push_back(a - ACT_READER_KEY);
    if (!s_objs.empty() || !s_keys.empty() || !s_args.empty()) {
        // the objects the battle hooks noted this frame go to the readers first, in order; then the readers' own keys
        std::string ex2 = hx_guard([](void *) {
            if ((!s_objs.empty() || !s_args.empty()) && root_events && !hx_is_null(*root_events)) {
                value arr = hx_array_new(); size_t ai = 0;
                // an argument note goes in as [HOOK_ARGS, [tag, text, object, object]], at its true place among the object notes
                auto push_arg = [&](const ArgNote &a) {
                    value rec = hx_array_new();
                    hx_array_push(rec, hx_str(hooks_arg_tag(a.idx))); hx_array_push(rec, hx_str(a.text));
                    hx_array_push(rec, (value)a.obj[0]); hx_array_push(rec, (value)a.obj[1]);
                    hx_array_push(arr, hx_int(HOOK_ARGS)); hx_array_push(arr, rec);
                };
                for (size_t oi = 0; oi < s_objs.size(); oi++) {
                    while (ai < s_args.size() && s_args[ai].seq <= (long)oi) push_arg(s_args[ai++]);
                    hx_array_push(arr, hx_int(s_objs[oi].id)); hx_array_push(arr, (value)s_objs[oi].obj);
                }
                while (ai < s_args.size()) push_arg(s_args[ai++]);
                hx_call1(*root_events, arr);
            }
        }, 0);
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
    if (sync_frames > 0) {
        sync_frames--;
        static long s_flags; static bool s_input; s_flags = flags; s_input = kd.any_input;
        std::string ex = hx_guard([](void *) { handle_records(hx_call2(*root_sync, hx_int((int)s_flags), hx_bool(s_input))); }, 0);
        if (!ex.empty()) { static int n; if (n++ < 20) log_line("FAULT", "the readers raised an exception at frame %ld: %s", g.frames, ex.c_str()); mode_end("an error in the readers", true); }
    }
    speech_flush();
}
