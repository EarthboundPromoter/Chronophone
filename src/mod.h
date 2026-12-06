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

#define TBA_NAME "Chronophone"
#define TBA_VERSION "0.9.7"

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
void log_line(const char *kind, const char *fmt, ...);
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
    int combat_as_drawn;     // at combat_verbosity 2 and 3: 0 (default) every hit's number, 1 each number as the game draws it (owner, 2026-12-06)
    int turn_order_reports;  // 0 no reports of turn-order changes, 1 the new place, 2 how many places
    int class_counters;      // 1 adds a hero's class counter to the full fighter line of the battle review (the game shows it only under the mouse)
    int place_words;         // 1 speaks where a fighter stands in battle ("front top") in move reports; 0 (default, owner ruling 3) leaves place words out
    int side_words;          // 1 says "Allies" or "Enemies" when the battle status cursor crosses to the other side (owner ruling 3)
    int panel_auto;          // 1 reads the panel beside the selection after the selection's own line (owner ruling 3b-2)
    int target_detail;       // a single battle target's row: 0 name and hit chance, 1 adds health and states, 2 everything (owner, 2026-12-02)
    int multi_target_detail; // a target selection covering several figures: 0 names only, 1 names with hit chances (owner, 2026-12-02)
    int panel_ctrl_arrows;   // 1 makes Ctrl+Up and Ctrl+Down the panel review's line before and next line, kept from the game, wherever the map walk does not have them (owner, 2026-12-06); 0 (default) changes nothing
    int map_walk_one_node;   // the map walk: 0 (default) Ctrl+Right runs to the next fork; 1 Ctrl+Right and Ctrl+Left move one node (owner, 2026-12-06)
    char map_points[160];    // the mission map's points of interest: the kinds of node comma and period jump between, as written ("elite, vendor, camp")
};
extern Settings settings;
void settings_load();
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
std::string hx_guard(void (*fn)(void *), void *arg); // runs fn; "" or what the game's exception said

// ---- names.cpp: functions found by full name in the running executable ----
void names_want(const char *fullName);
void names_scan();                        // runs once, on its own thread, right after load
bool names_done();
unsigned long long names_rva(const char *fullName); // 0 when not found
int names_records();

// ---- hooks.cpp: a note-only call at the entry of a named game function ----
enum { HOOK_POINTER = 0, HOOK_SUBSTATE, HOOK_DIALOG_NEW, HOOK_DIALOG_NEXT, HOOK_TYPEWRITER, HOOK_TOOLTIP, HOOK_ROLLDOWN, HOOK_BATTLE, HOOK_DAMAGE, HOOK_WORD, HOOK_EFFECT, HOOK_BUBBLE, HOOK_SCENE, HOOK_ARGS, HOOK_COUNT };
void hooks_register_names();               // before the name scan starts
bool hooks_install(std::string &missing);
long hooks_take_flags();
// root: the collector's root that holds the object from the note to the hand-off (0 when none was taken); the
// pump hands the readers the root's value, never the bare address, and clears the root once it is handed on
struct ObjNote { int id; void *obj; value *root; };
void hooks_roots_init();                   // on the game's thread, once the interface is bound and before the hooks are placed
void hooks_roots_clear();                  // every root let go: the mod's start-up failed and nothing noted will be handed on
value hooks_note_value(void *obj, value *root);     // the value to hand on: the root's (current) one, or the bare address
void hooks_release_root(value *root);
extern volatile long note_rooted, note_unrooted;
extern volatile long hook_counts[HOOK_COUNT];
// argument notes: for the game's static routines (the floating pictures), a copy of chosen arguments of the call.
// seq is how many object notes came before it this frame, so the two kinds can be handed on in their true order.
struct ArgNote { int idx; long seq; void *obj[2]; value *root[2]; char text[112]; };
void hooks_take_notes(std::vector<ObjNote> &objs, std::vector<ArgNote> &args); // the game objects and argument notes noted this frame, each in order
const char *hooks_arg_tag(int idx);
extern volatile long argnote_taken, argnote_dropped, argnote_faults;
// the hold on the game's direction, select and cancel questions (the pad's branch mode, owner ruling 4; the map walk
// on Ctrl, 2026-12-02; the panel review on Ctrl and the arrows, 2026-12-06). It only ever answers "not pressed", and
// only while its lease is fresh: hold_renew(), hold_keep_walk() or hold_keep_panel() must be called every frame. Under
// the walk's lease it answers only while a Ctrl key is held; under the panel lease only the up and down questions, and
// only for an Up or Down arrow pressed with Ctrl until that arrow is let go (keys_panel_kept).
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
// the edge repeat: a direction (0 up, 1 down, 2 left, 3 right) pressed or let go, from the listener; and the directions
// whose fresh press the game read through a just-pressed question since the last call (bits 1 << d), for the pump
void hooks_dir_key(int d, bool down);
long hooks_take_dir_reads();

// ---- keys.cpp: the input ring fed at SDL's event watch; mod keys ----
bool keys_install();
struct KeyDrain { bool any_input; bool cancel; bool focus_lost; bool look; std::vector<int> actions; std::vector<int> syms; };   // cancel: Escape or the pad's B pressed this frame; focus_lost: the game window lost the keyboard this frame; look: a held direction or page key repeated (the readers look, speech is not stopped)
enum { ACT_HISTORY_PREV = 1, ACT_HISTORY_NEXT, ACT_HISTORY_NEWEST, ACT_REPEAT, ACT_READER_KEY = 1000 }; // ACT_READER_KEY + a key: handed to the readers
void keys_drain(KeyDrain &out, bool text_entry_active);
bool keys_bind(const char *name, const char *val);   // settings file: one key line
int keys_bind_count();
void keys_write(FILE *f);
const char *keys_name_of(int action);   // the key bound to an action, as written in the settings file ("b", "ctrl+home")
void keys_branch_mode(bool on);          // while on, the arrows, W A S D, Enter, Space, Escape and the pad's d-pad, A and B are handed to the readers as the branch mode's keys
bool keys_ctrl_down();                   // a Ctrl key is held down now (the listener follows the two Ctrl keys' own presses and releases; Windows' own key state must agree; AltGr's left Ctrl never counts)
bool keys_dir_pending(int d);            // a fresh press of direction d (0 up, 1 down, 2 left, 3 right) still waits in SDL's queue, not yet the game's (EDGE REPEAT, B2)
bool keys_panel_kept(int d);             // the Up (d 0) or Down (d 1) arrow was pressed with Ctrl as the panel review's step and is still held down (Windows must agree)
void keys_panel_forget();                // no arrow is the panel review's any more
bool keys_set_clipboard(const char *utf8);   // the system clipboard, through SDL's own clipboard call (the seed key)

// ---- compose.cpp ----
struct Part { std::string type, text, icons; };
std::string compose(const std::vector<Part> &parts);
std::string clean_game_text(const std::string &text, const std::string &icons);
void compose_set_skill_word(const std::string &tail, const std::string &word);

// ---- pump.cpp ----
void pump_tick();                         // once per frame, at the frame flip
void pump_request_sync(int frames);
bool pump_branch_mode();                  // the mission map's branch mode is on

