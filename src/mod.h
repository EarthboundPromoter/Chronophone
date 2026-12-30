// Chronophone: a screen-reader accessibility mod for Time Break Chronicles.
// Shared declarations. The pipeline, in order:
//   joins (note-only: a flag per named game function, an input ring)  ->  the pump (once per frame, on the
//   game's thread, does every read)  ->  the composer (typed parts in, one utterance out, cleanup per part)
//   ->  the speech service (Prism; interrupt, queue, history).
#pragma once
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef _CRT_SECURE_NO_WARNINGS
#define _CRT_SECURE_NO_WARNINGS
#endif
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <vector>
#include <map>

#define TBA_NAME "Chronophone"
#define TBA_VERSION "0.9.84"

typedef void *value;
typedef void *(*LoaderFn)(const char *);

// ---- shared state ----
struct Mod {
    HMODULE self;            // this library
    HMODULE real;            // the game's own lime.ndll
    // the two folders, with trailing backslash. Files are opened by the wide forms (a folder name outside the system
    // code page works, review B10); the UTF-8 forms are for the log and for paths built as text (path_w)
    wchar_t own_dirw[MAX_PATH], game_dirw[MAX_PATH];   // this library's folder; the game's executable's folder
    char own_dir[MAX_PATH * 3], game_dir[MAX_PATH * 3]; // the same in UTF-8
    unsigned char *base;     // the game executable's image base
    LoaderFn loader;         // the game's extension interface (hx_cffi)
    volatile long frames;
    bool started, failed;
    bool dev;
};
extern Mod g;

// ---- log.cpp ----
void log_open();
void log_line(const char *kind, _Printf_format_string_ const char *fmt, ...);      // (sal.h: cl /analyze checks each call's arguments)
void log_frame_end();       // once per frame, from the frame flip: the frame's lines go to the file in one write (a FAULT line goes at once)
void log_exit();            // the process is ending: what is held, and a closing line
std::wstring path_w(const std::string &utf8);   // a path held as UTF-8 text, for the wide Windows calls

// ---- settings.cpp ----
struct Settings {
    int speech_log;          // 1 writes every spoken line to the log
    int greeting;            // 1 speaks the mod's name and version at start
    int positions;           // 1 speaks "n of m" after a menu option
    int menu_titles;         // 1 speaks a menu's title on entering it
    int help_lines;          // 1 speaks an option's help line or tooltip after it
    int history_size;        // lines kept in the speech history
    int hp_on_highlight;     // later slices
    int combat_verbosity;    // battle speech detail 1 to 3
    int combat_as_drawn;     // at combat_verbosity 2 and 3: 0 every hit's number, 1 (default from 2026-12-12, ruling 12) each number as the game draws it (owner, 2026-12-06)
    int turn_order_reports;  // 0 no reports of turn-order changes, 1 the new place, 2 how many places
    int class_counters;      // 1 adds a hero's class counter to the full fighter line of the battle review (the game shows it only under the mouse)
    int place_words;         // 1 speaks where a unit stands in battle ("front top") in move reports, on targets and on the battle status screen, in place of "front" or "back"; 0 (default, owner ruling 3) leaves place words out
    int side_words;          // 1 says "Allies" or "Enemies" when the battle status cursor crosses to the other side (owner ruling 3)
    int panel_auto;          // 1 reads the panel beside the selection after the selection's own line (owner ruling 3b-2)
    int target_detail;       // a single battle target's row: 0 name, front or back, and hit chance, 1 adds health and states, 2 everything (owner, 2026-12-02)
    int multi_target_detail; // a target selection covering several figures: 0 names with front or back, 1 adds hit chances (owner, 2026-12-02)
    int panel_ctrl_arrows;   // 1 makes Ctrl+Up and Ctrl+Down the panel review's line before and next line, kept from the game, wherever the map walk does not have them (owner, 2026-12-06); 0 (default) changes nothing
    int map_walk_one_node;   // the map walk: 0 (default) Ctrl+Right runs to the next fork; 1 Ctrl+Right and Ctrl+Left move one node (owner, 2026-12-06)
    int ally_target_hp;      // 1 says an ally target's HP as numbers ("HP 543/668") in place of its health colour; 0 (default) the colour (R10, batch item 30, 2026-12-06)
    int map_cursor;          // the mission map's plain arrows: 0 (default) the game's own movement; 1 the game's movement kept to the hem (the party's node, what it can still reach, its previous stops); 2 following the lines (owner, 2026-12-06)
    int map_no_wrap;         // the mission map's plain arrows: 1 Up and Down stop at an end and say the node again, and a fork is just "fork"; 0 (default) they wrap as the game does (owner, 2026-12-06)
    int multi_target_all;    // a Confirm step's skill covering a whole side: 0 (default) the side, "all enemies"; 1 the names; 2 each with hit chance and front or back (owner, 2026-12-06 night, item 39)
    int update_check;        // 1 (default) asks GitHub once per launch, after the greeting, whether a newer Chronophone is out, and says so; 0 never asks (owner, 2026-12-06; item 43)
    int grouped_names;       // a battle line joining several units: 1 (default) a shared base name once, "Raider A, B and C"; 0 every unit by its whole name (owner, 2026-12-07; item 54)
    char map_points[160];    // the mission map's points of interest: the kinds of node comma and period jump between, as written ("elite, vendor, camp")
};
extern Settings settings;
void settings_load();
// (2026-12-07, the settings menu) Chronophone.ini written again from the settings and keys in memory, every line as the
// first-run writer writes it (through a new file that then replaces the old); false when it could not be written
bool settings_save();
// a number setting by its name in Chronophone.ini: its field, and its range and its default (the initialiser's value);
// 0 when there is no such setting
int *settings_find(const char *name, int *def, int *lo, int *hi);
// the mission map's marks (owner design, 2026-12-04): a small file beside the library, Chronophone_marks.txt. The
// readers own the marks; the library only reads the file at start (its lines joined by "|", letters, digits, spaces,
// commas, minus and underscore only) and writes what the readers hand it. Never the game's saves.
std::string marks_read();
void marks_write(const std::string &lines);

// ---- speech.cpp ----
bool speech_open();
void speech_close();
void speech_hold(const char *why, bool interrupt, const std::string &text); // held until the frame's end
void speech_flush();        // the frame's held lines go out, in order; only the first may interrupt
void speech_defer_interrupts(); // nothing interrupts until the next player input
void speech_stop();         // any player input: everything queued or speaking stops
void speech_direct(const std::string &text, bool interrupt); // start-up and fault lines, outside a frame
void history_prev(); void history_next(); void history_newest(); void history_repeat();
void speech_menu_quiet(bool on);   // (the settings menu) while on, every line held but the menu's ("settings") goes to the history unspoken
std::string speech_newest_except(const char *why);   // the newest line of the history whose why is not this one ("" for none)
extern volatile long speech_out_calls;
extern volatile long speech_mute_out; // dev only: 1 keeps lines in the history and tap but not to Prism

// ---- hx.cpp: the game's extension interface, everything by name ----
bool hx_bind(LoaderFn loader, std::string &missing);
value hx_str(const char *s);
value hx_int(int i);
value hx_bool(bool b);
std::string hx_to_string(value v);       // a Haxe String value to UTF-8 ("" for null or non-strings)
value hx_field(value o, const char *name);
value hx_call0(value f); value hx_call1(value f, value a); value hx_call2(value f, value a, value b);
value hx_callN(value f, value *a, int n); bool hx_can_callN(); bool hx_can_bool();      // (perf/sync-native) n arguments; past two, only where the interface offers val_callN
int hx_array_size(value a); value hx_array_i(value a, int i);
value hx_array_new(); void hx_array_push(value a, value v);
bool hx_is_null(value v);
int hx_int_of(value v);
value *hx_root(value v);                  // keeps a value alive for the mod's whole life
bool hx_set_resolver(unsigned long long rva);
value hx_resolve_class(const char *name);
bool hx_console_init(std::string &why);  // the game's own compiled-in script interpreter
std::string hx_eval(const std::string &src); // evaluate script text; result as text
value hx_eval_value(const std::string &src);
value hx_string_of(value v);              // (perf stage 6) the game's Std.string of a value, a String
std::string hx_guard(void (*fn)(void *), void *arg); // runs fn; "" or what the game's exception said
// (perf stage 2, 2026-12-14) a record's object made natively (pump.cpp THE RECORD STORE IN THE DLL): an empty anonymous object,
// a field set or read by its id (made once from its name), a Float, a value's type (hxcpp's: 0 null, 1 Float, 2 Bool, 3
// String, 5 Array, 0xff Int). hx_objects false: the interface does not offer the first two, and the store is not used
bool hx_objects();
value hx_obj_new();
int hx_id(const char *name);
void hx_set(value o, int id, value v);
value hx_get(value o, int id);
value hx_float(double d);
int hx_type(value v);
bool hx_push(value a, value v);         // a push, and whether it took: false on a list the readers made ([]), which val_array_push leaves as it was

// ---- names.cpp: functions found by full name in the running executable ----
void names_want(const char *fullName);
void names_scan();                        // runs once, on the game's thread, in hx_set_loader (before the game makes its window)
bool names_done();
unsigned long long names_rva(const char *fullName); // 0 when not found
int names_records();
int names_count(const char *fullName);              // (the askers3 review, N1) the records that carry a wanted name (a method and its closures); 0 when not found
bool names_is_record(unsigned rva);                 // (hooks stage 1) rva is one of the function records the scan found
unsigned names_record_of(const char *fullName);     // the record the found function names itself by (its frames on the game's stack carry it); 0 when not found

// ---- hooks.cpp: a note-only call at the entry of a named game function ----
// (HOOK_DIALOGSTATE, 2026-12-06: a dialogue screen being made, its object noted; after HOOK_ARGS so the readers' numbers
// for the others stay as they were: 13 is an argument note, 14 a dialogue screen)
enum { HOOK_POINTER = 0, HOOK_SUBSTATE, HOOK_DIALOG_NEW, HOOK_DIALOG_NEXT, HOOK_TYPEWRITER, HOOK_TOOLTIP, HOOK_ROLLDOWN, HOOK_BATTLE, HOOK_DAMAGE, HOOK_WORD, HOOK_EFFECT, HOOK_BUBBLE, HOOK_SCENE, HOOK_ARGS, HOOK_DIALOGSTATE, HOOK_DRAWN, HOOK_COUNT };      // (HOOK_DRAWN: something drawn changed with no record of its own; it asks for a look and notes no object)
// (2026-12-07, the batch 3 review's finding 7) a mark on one target's kind, above the kind's own bits: its calls are also
// counted apart (hooks_take_steps). Only the volume sliders' change callback carries it; its kind stays HOOK_POINTER.
#define HOOK_STEPS 0x100
void hooks_register_names();               // before the name scan starts
bool hooks_install(std::string &missing);
long hooks_take_flags();
// root: the collector's root that holds the object from the note to the hand-off (0 when none was taken); the
// pump hands the readers the root's value, never the bare address, and clears the root once it is handed on
// stamp (2026-12-10, hooks stage 1; the dev build only): the one order stamp every note takes, object, argument and
// journal notes alike, so the pump hands them on in the order they were made
struct ObjNote { int id; void *obj; value *root; long stamp; };
void hooks_roots_init();                   // on the game's thread, once the interface is bound and before the hooks are placed
void hooks_roots_clear();                  // every root let go: the mod's start-up failed and nothing noted will be handed on
value hooks_note_value(void *obj, value *root);     // the value to hand on: the root's (current) one, or the bare address
void hooks_release_root(value *root);
extern volatile long note_rooted, note_unrooted;
extern volatile long hook_counts[HOOK_COUNT];
// argument notes: for the game's static routines (the floating pictures), a copy of chosen arguments of the call.
// seq is how many object notes came before it this frame, so the two kinds can be handed on in their true order.
// (2026-12-10, hooks stage 1; the dev build only) stamp, the shared order stamp (above), in place of seq
struct ArgNote { int idx; long stamp; void *obj[2]; value *root[2]; char text[112]; };
void hooks_take_notes(std::vector<ObjNote> &objs, std::vector<ArgNote> &args); // the game objects and argument notes noted this frame, each in order
const char *hooks_arg_tag(int idx);
extern volatile long argnote_taken, argnote_dropped, argnote_faults;
extern volatile long objnote_overflow;     // (2026-12-10) object notes dropped because the ring was full (it had been silent)
std::string hooks_argnote_why();           // (2026-12-11) the argument notes' drops by cause (ring full, shape check) and the most one frame asked for, for GET /argnote
extern int settings_journal_replay_log;    // (settings.cpp, 2026-12-11, rebuild stage 2) "journal_replay_log": 1 (default) the replay inputs written (dev\REPLAY_INPUTS.md)
bool hooks_journal_stacks();               // (hooks.cpp, rebuild stage 3b) both trait stack hooks are placed
#define JN_FRAMES 24
#define JN_BRACKET 12
// (2026-12-11) 8192, as the argument notes' ring (hooks.cpp, THE RING'S SIZE): the trait stacks' hooks (BattleEffects.addIcon
// and removeIcon) make one note a picture, and the late boss's phase change makes about 2100 in one frame (4540 reasoned at
// the sixth phase change of a full run); it was 512
#define JN_RING 8192
// ==== capture-values (2026-12-12; dev\REBUILD_capture-values_2026-12-12.md) JN_CV: the values a note copies at the call (THE
// COPIED VALUES, hooks.cpp): a Float or boxed argument (the letters f, F and d) and the fields the call is about to change, read before it
// runs. NaN: not read. The readers get them as text after the note's last field (pump.cpp jn_hand)
#define JN_CV 6
// ==== end of capture-values' block ====
struct JNote { long stamp, frame; int idx, flags; void *obj[2]; value *root[2]; int ival[2]; int depth, nfr, nbr; unsigned fr_rec[JN_FRAMES]; int fr_line[JN_FRAMES]; int br_idx[JN_BRACKET]; int br_fn[JN_BRACKET]; long tlink; int tdepth;
               int ncv; double cv[JN_CV]; };      // (capture-values, 2026-12-12: the copied values, JN_CV above)
std::string hooks_cv_text(const JNote &n);         // (capture-values) a note's copied values as text, "" when none (hooks.cpp; pump.cpp jn_hand)
std::string hooks_cv_meta();                       // (capture-values) its native counts, " cv:..." (appended to the meta text the readers get)
std::string hooks_pf_meta();                       // == perf == the notes the hooks left out, " pf:learn,hp" (before " cv:"; journal.hx tba_pfPart)
bool hx_num_of(value v, double *out);              // (capture-values; hx.cpp) a boxed Int, Float or Bool's value, through the game's interface (no layout read)
void hooks_take_journal(std::vector<JNote> &out);   // this frame's journal notes, in order (before hooks_take_notes, which changes the roots' bank)
bool hooks_journal_live();                 // the journal's hooks are placed
bool hooks_journal_stack();                // the stack copy passed its start-up check and is on
const char *hooks_journal_kind(int idx);   // a journal note's kind ("fx.add", "turn.end", ...)
long hooks_journal_dropped();             // (perf/sync-native) the journal's notes dropped so far (the ring full)
const char *hooks_journal_fn(int idx);     // the hooked function's full name, as the bracket names it
bool hooks_journal_placed(int idx);       // (perf/sync-native) its row's hook placed (a row with no function: true)
std::string hooks_journal_meta();          // the native counters, as text: taken, dropped, faults, no stack, the mod's, timer starts linked, timer fires linked, object ring overflow, argument notes dropped, stack on
extern volatile long jn_in_pump;           // the pump is running (pump.cpp): a note made now comes from a call the mod made
const char *hooks_journal_recname(unsigned rva);   // a frame's record, by rva: its full name ("Class.method"), or "?"
long hooks_journal_why(std::string &out);  // the stack check's latest words (the start-up check, or why the copy went off), and their number: the pump logs each new one
void hooks_journal_pause();                // the readers' side failed too often: the hooks go on passing straight through, the old signal still given, no journal note made
bool hooks_journal_paused();               // (2026-12-11, rebuild/fastfix-native) the pause above is on
void hooks_journal_unwatch();              // (perf/sync-native step 2 (b)) a full reload that lifts no pause: the timers' watches let go, their links kept
void hooks_journal_resume();               // (rebuild/fastfix-native) the pause lifted (pump.cpp, after a full reload of the readers): notes made again; the timer table and link cleared first
bool hooks_journal_watch(long stamp);      // == perf stage 6 == THE TIMERS' ENDS (hooks.cpp): a reader waits on this timer; false, it has no link and is polled
std::string hooks_journal_ends();          // (THE TIMERS' ENDS) the end notes made, by how, for the dev log
// the hold on the game's direction, select and cancel questions (the pad's branch mode, owner ruling 4; the map walk
// on Ctrl, 2026-12-02; the panel review on Ctrl and the arrows, 2026-12-06). It only ever answers "not pressed", and
// only while its lease is fresh: hold_renew(), hold_keep_walk() or hold_keep_panel() must be called every frame. Under
// the walk's lease it answers only while a Ctrl key is held, or (2026-12-06, the map cursor) the map's own plain
// direction questions for a plain arrow the listener marked (keys_map_kept); under the panel lease only the up and down
// questions, and only for an Up or Down arrow pressed with Ctrl until that arrow is let go (keys_panel_kept).
enum { HOLD_BRANCH = 0, HOLD_WALK = 1, HOLD_PANEL = 2 };   // the lease's holder: the pad's branch mode, the map walk, the panel review's Ctrl arrows
bool hold_ready();                         // every one of its hooks is placed
void hold_begin(int kind); void hold_renew(); void hold_drop();
void hold_keep_walk();                     // the walk's lease for this frame (begun or renewed; a running tail is left to end)
void hold_drop_walk();                     // the walk's lease ends (the pad's mode and a running tail are left alone)
void hold_keep_panel();                    // the panel review's lease for this frame (begun or renewed; a running tail is left to end)
void hold_drop_panel();                    // the panel review's lease ends (the others are left alone); its marked arrows are forgotten
bool hold_panel_live();                    // the panel review's lease is fresh: a Ctrl+Up or Ctrl+Down pressed now is the mod's (read by the listener)
bool hold_active();                        // on, and the lease has not run out
bool hold_armed();                         // the walk's lease is fresh (or a tail is running): a Ctrl and arrow press now is kept from the game
void hold_tail();                          // leave by select or cancel, or Ctrl+Enter: the hold stays 150 ms more, then ends by itself
bool hold_answering();                     // the game's questions are being answered "not pressed" right now (the lease with Ctrl held where it needs it, or the tail)
extern volatile long hold_answers, hold_expiries;
long hooks_take_map_held();                // the directions (bits 1 << d) whose plain arrow, marked for the map's cursor, the hold kept from the game's reading of it since the last call (the pump hands those presses to the readers)
// the edge repeat: a direction (0 up, 1 down, 2 left, 3 right) pressed or let go, from the listener; and the directions
// whose fresh press the game read through a just-pressed question since the last call (bits 1 << d), for the pump
void hooks_dir_key(int d, bool down);
long hooks_take_dir_reads();
long hooks_take_dir_releases();            // (2026-12-07, batch 3 item 45) the directions let go since the last call (bits 1 << d): a held slider says its value once more (core.hx)
long hooks_take_steps();                   // (2026-12-07, the batch 3 review's finding 7) the volume sliders' change callbacks since the last call: the game's own steps of a slider

// ---- keys.cpp: the input ring fed at SDL's event watch; mod keys ----
bool keys_install();
struct KeyDrain { bool any_input; bool cancel; bool focus_lost; bool look; std::vector<int> actions; std::vector<int> syms; };   // cancel: Escape or the pad's B pressed this frame; focus_lost: the game window lost the keyboard this frame; look: a held direction or page key repeated (the readers look, speech is not stopped)
// ACT_READER_KEY + a key: handed to the readers. ACT_SETTINGS (2026-12-07): key_settings, the settings menu opened or
// closed. ACT_MENU + a key: one of the settings menu's keys while it is open (settings_menu_key), below ACT_READER_KEY
enum { ACT_HISTORY_PREV = 1, ACT_HISTORY_NEXT, ACT_HISTORY_NEWEST, ACT_REPEAT, ACT_SETTINGS, ACT_RELOAD, ACT_MENU = 500, ACT_READER_KEY = 1000 };
void keys_drain(KeyDrain &out, bool text_entry_active);
// THE SETTINGS MENU'S HOLD ON INPUT (2026-12-07): while on, the drain hands every key to the menu, and the listener keeps
// every key press, typed text, gamepad press and stick, and mouse press, wheel and motion from the game. It holds only
// while the pump renews it (keys_menu_renew) at every frame: two frames without a renewal and the game has its input back.
void keys_menu(bool on);
void keys_menu_renew();
long keys_menu_blocked();                // how many input events the hold has kept from the game since the start
bool keys_bind(const char *name, const char *val);   // settings file: one key line
int keys_bind_count();
void keys_write(FILE *f);
const char *keys_name_of(int action);   // the key bound to an action, as written in the settings file ("b", "ctrl+home")
void keys_branch_mode(bool on);          // while on, the arrows, W A S D, Enter, Space, Escape and the pad's d-pad, A and B are handed to the readers as the branch mode's keys
bool keys_ctrl_down();                   // a Ctrl key is held down now (the listener follows the two Ctrl keys' own presses and releases; Windows' own key state must agree; AltGr's left Ctrl never counts)
bool keys_dir_pending(int d);            // a fresh press of direction d (0 up, 1 down, 2 left, 3 right) still waits in SDL's queue, not yet the game's (EDGE REPEAT, B2)
long keys_dir_presses();                 // the fresh direction presses the game has had so far (keys, the d-pad, the left stick), less those still waiting in SDL's queue (EDGE REPEAT, the doubled button, 2026-12-10)
bool keys_panel_kept(int d);             // the Up (d 0) or Down (d 1) arrow was pressed with Ctrl as the panel review's step and is still held down (Windows must agree)
void keys_panel_forget();                // no arrow is the panel review's any more
void keys_map_dirs(long dirs);           // the directions (1 up, 2 down, 4 left, 8 right) whose plain arrow the mod keeps from the game on the mission map for now (the readers' answer each frame; 0 off the map)
bool keys_map_kept(int d);               // a plain arrow of direction d (0 up, 1 down, 2 left, 3 right) was pressed on the mission map as the map cursor's, and the game still holds it down (its release not yet taken from SDL's queue; Windows' "up" believed after a whole frame)
bool keys_map_waiting(int d);            // that marked press still waits in SDL's queue: the game has not had it yet (2026-12-07)
bool keys_map_read(int d);               // the hold, at the map's question with the mark live: true once, the first time the press is no longer waiting (the game's reading of it); it then counts as read
void keys_map_settle(int d);             // the pump: the marked press was left to the game; it counts as read
void keys_map_forget();                  // no arrow is the map cursor's any more
bool keys_set_clipboard(const char *utf8);   // the system clipboard, through SDL's own clipboard call (the seed key)

// ---- compose.cpp ----
struct Part { std::string type, text, icons; };
std::string compose(const std::vector<Part> &parts);
std::string clean_game_text(const std::string &text, const std::string &icons);
void compose_set_skill_word(const std::string &tail, const std::string &word);

// ---- update.cpp: the new-version notice (owner, 2026-12-06; item 43; the setting update_check) ----
void update_check_frame();                // the game's thread, every frame after start-up: the first call starts the one request on its own thread; a later one says the answer's line, once
bool update_parse_version(const std::string &s, int v[3]);   // "v0.9.8" or "0.9.8", as the installer reads a tag
int update_compare(const int a[3], const int b[3]);
bool update_read_release(const std::string &json, std::string &tag, bool &has_tag, bool &draft, bool &prerelease);   // the release's own top-level fields; false when the answer is not one JSON object
std::string update_line_for(int status, const std::string &body, const char *current, std::string &why);   // the line to say ("" for none) and the log's words

// ---- describe.cpp: the describe key (X, key_describe; owner, 2026-12-08, item 61): what the selected unit looks like ----
// The words are in Chronophone_descriptions.txt beside the library ("key = words" lines; dev\describe_gen.py makes it).
int desc_parse(const std::string &text, std::map<std::string, std::string> &out, int *dups, int *bad);   // the file's lines into a table; the keys taken
std::string desc_lookup(const std::map<std::string, std::string> &t, const std::string &keys, const std::string &appends, std::string *found_key);   // the first of keys held ("|" between), then each append held; "" for none
void describe_say(const std::string &keys, const std::string &appends);   // the readers' "describe" record: the words said (the file read again if it changed)

// ---- settings_menu.cpp: the settings menu (owner, 2026-12-07; key_settings, Ctrl+O) ----
bool settings_menu_open();
void settings_menu_toggle();              // key_settings: opened (from any screen) or closed
void settings_menu_key(int k);            // one of the menu's keys while it is open (keys.cpp: "u" "d" "l" "r" "e" "x" "<" ">" "{" "}")
void settings_menu_frame();               // once per frame while it is open: the hold on input renewed

// ---- pump.cpp ----
void pump_tick();                         // once per frame, at the frame flip
void pump_request_sync(int frames);
void pump_push_settings();                // the settings the readers follow handed to them again (at load, and after a change in the settings menu)
void pump_menu_opens();                   // the settings menu is opening: the branch mode, the walk's and the panel review's holds let go, quietly
bool pump_branch_mode();                  // the mission map's branch mode is on

inline void event_row(const char *, const std::string &) {}      // (a release keeps no such list)
