// keys.cpp - player input, as a listener on SDL's own event watch (SDL is inside the game's lime.ndll, which
// exports it). Keyboard, gamepad and mouse presses are seen above the device, as the game receives them. The
// listener writes the event into a small ring; the pump drains it once per frame: any press stops speech, and a
// mod key becomes an action. Nothing is withheld from the game but the gamepad's right stick (THE GAMEPAD,
// below), so the mod's keys are keys the game does not read. A direction or page key held down repeats by itself;
// those repeats are not presses and do not stop speech (EDGE REPEAT, at nav_key).
//
// Mod keys (following Words of Power, SKALD and the Citizen Sleeper mods): Z repeats the current line,
// left bracket and right bracket walk the speech history back and forward, backslash returns to the newest
// line. While a text field is active the mod's keys and its gamepad inputs are suspended, because every
// character key types there.
//
// A mod key fires only with exactly the modifiers its binding names: a plain key never fires while Ctrl, Shift,
// Alt or the Windows key is held (Ctrl+Z and Alt+F4 are the system's), and a binding may name a chord such as
// "ctrl+home". Ctrl, Shift, Alt, the Windows key, Insert and CapsLock pressed alone stop speech like every other
// key (owner ruling, 2026-12-01) and do nothing more. Insert and CapsLock are never mod keys: they are NVDA's.
//
// The readers' keys (Q7-KEYS, owner rulings of 2026-12-01: a key must earn its place): I instability; T the turn
// order as one line; 1 to 6 a quick check of the allies in battle (the hero faces on the mission map), Ctrl+1 to
// Ctrl+6 of the enemies; E Encyclopedias and P Particles wherever the game draws that counter; Ctrl+C on the map
// reads the seed and copies it; F2 to F4 the dialogue history; Home, End, Ctrl+Home, Ctrl+End the selection's
// panel. THE MAP WALK (owner design, 2026-12-02): on the mission map, Ctrl with the arrows walks the node graph and
// Ctrl+Enter puts the game's cursor on the walk's node (walk_key_of below: the game's own arrows and Enter, so not
// in the table). The keyboard's M toggle for the branch mode was taken out; a settings file that still names
// key_map_branch_mode gets the usual "unknown key" skip. THE MAP'S OVERVIEW KEYS (owner design, 2026-12-04): Ctrl+R
// the route summary, comma and period the points of interest (they move the game's cursor), slash a mark,
// Ctrl+Shift+slash every mark cleared. None of these is a key the game reads (its keys: the arrows, W A S D, Enter,
// Space, Escape, Tab, F1, minus, equals, Page Up, Page Down; comma and period only in developer cheats behind a flag
// this build keeps off). Ctrl+Space was the first proposal for the summary and is not used: Space is the game's
// select, and with a menu or dialogue box over the map (the node's own menu) nothing keeps it from the game, so a
// summary key there would enter the node.
//
// THE GAMEPAD (the owner's scheme, 2026-12-02; every mapping is one line of pad_binds below). The right stick
// up and down, and the left and right trigger, step the selection's panel: the line before and the next line,
// as Home and End. The right stick click repeats the current line, as Z. The left stick click reads the turn
// order in battle, as T, and turns the mission map's branch mode on and off (the pad has no Ctrl: in the mode
// the d-pad is the walk's Ctrl and arrows, A its Ctrl+Enter, B leaves); elsewhere it does nothing
// (the readers decide which, from where the player is). Right stick left and right are the map's points of interest,
// the previous and the next, as comma and period (2026-12-04; elsewhere they say "No map here"). Off the pad: the
// speech history, the dialogue history, the quick checks and hero faces, the counters, instability, the panel's
// top and bottom jumps, the seed, and every chord. A click acts when pressed. The right stick steps once per
// push: past half way, the stronger axis deciding a diagonal, and again only after it has come back near the
// centre; holding it does not repeat. A trigger steps once per press: past half way, and again after it is let go.
//
// THE RIGHT STICK IS TAKEN FROM THE GAME (owner, 2026-12-02). The game reads the right stick as a fourth set of
// directions (Flixel's ids 38 to 41) and would move its selection with it. The game hears a pad only through
// SDL's game controller events (lime's Gamepad, under OpenFL's GameInput, under Flixel), so the listener below,
// the one place where the mod changes what the game receives, notes each right stick motion (controller axes 2
// and 3) with its real value and then sets the event's value to the centre before SDL queues it. The game sees
// a right stick that never leaves the centre, in every direction; if a direction was held when the mod started,
// the next motion lets it go. It cannot send the game anything: the value only ever becomes the centre. If the
// mod's update stops, the listener still centres the right stick, which then does nothing at all; the d-pad and
// the left stick still move. The raw joystick events beside the controller events are left alone: the game does
// not read them.
#include "mod.h"
#include <ctype.h>

#define SDL_WINDOWEVENT 0x200
#define SDL_KEYDOWN 0x300
#define SDL_KEYUP 0x301
#define SDL_MOUSEBUTTONDOWN 0x401
#define SDL_JOYAXISMOTION 0x600
#define SDL_JOYHATMOTION 0x602
#define SDL_JOYBUTTONDOWN 0x603
#define SDL_CONTROLLERAXISMOTION 0x650
#define SDL_CONTROLLERBUTTONDOWN 0x651
#define SDL_CONTROLLERBUTTONUP 0x652

// THE ONE PLACE FOR THE MOD'S KEYBOARD KEYS. Each line: the name used in Chronophone.ini, what the key
// does, and the default key. The whole scheme is provisional (the owner redesigns it after the first build): a
// key is changed in the settings file, or its default here, and nowhere else. The readers never see the real
// key: they are handed the action's letter (the letter after ACT_READER_KEY), whatever key is bound to it.
// The gamepad has its own table, pad_binds, just below this one.
struct Bind { const char *name; int action; char key[32]; int sym; const char *help; int mods; };
static Bind binds[] = {
    { "key_repeat",            ACT_REPEAT,           "z",  0, "repeat the current line" },
    { "key_history_previous",  ACT_HISTORY_PREV,     "[",  0, "speech history: the line before" },
    { "key_history_next",      ACT_HISTORY_NEXT,     "]",  0, "speech history: the line after" },
    { "key_history_newest",    ACT_HISTORY_NEWEST,   "\\", 0, "speech history: back to the newest line" },
    { "key_instability",       ACT_READER_KEY + 'i', "i",  0, "battle: instability and its explanation" },
    { "key_turn_order",        ACT_READER_KEY + 't', "t",  0, "battle: the turn order, the names in sequence" },
    { "key_quick_1",           ACT_READER_KEY + 'A', "1",  0, "battle: the first ally's place at a glance (name, HP, MP, states, summon, counter, effects); mission map: the first hero's face" },
    { "key_quick_2",           ACT_READER_KEY + 'B', "2",  0, "battle: the second ally's place; mission map: the second hero's face" },
    { "key_quick_3",           ACT_READER_KEY + 'C', "3",  0, "battle: the third ally's place; mission map: the third hero's face" },
    { "key_quick_4",           ACT_READER_KEY + 'D', "4",  0, "battle: the fourth ally's place; mission map: the fourth hero's face" },
    { "key_quick_5",           ACT_READER_KEY + 'E', "5",  0, "battle: the fifth ally's place; mission map: the fifth hero's face" },
    { "key_quick_6",           ACT_READER_KEY + 'F', "6",  0, "battle: the sixth ally's place; mission map: the sixth hero's face" },
    { "key_quick_enemy_1",     ACT_READER_KEY + 'G', "ctrl+1", 0, "battle: the first enemy place at a glance" },
    { "key_quick_enemy_2",     ACT_READER_KEY + 'H', "ctrl+2", 0, "battle: the second enemy place" },
    { "key_quick_enemy_3",     ACT_READER_KEY + 'I', "ctrl+3", 0, "battle: the third enemy place" },
    { "key_quick_enemy_4",     ACT_READER_KEY + 'J', "ctrl+4", 0, "battle: the fourth enemy place" },
    { "key_quick_enemy_5",     ACT_READER_KEY + 'K', "ctrl+5", 0, "battle: the fifth enemy place" },
    { "key_quick_enemy_6",     ACT_READER_KEY + 'L', "ctrl+6", 0, "battle: the sixth enemy place" },
    { "key_encyclopedias",     ACT_READER_KEY + 'e', "e",  0, "Encyclopedias, wherever the game shows that counter (the mission map)" },
    { "key_particles",         ACT_READER_KEY + '$', "p",  0, "Particles, wherever the game shows that counter (the mission map, the Break menu, vendors)" },
    { "key_seed",              ACT_READER_KEY + 's', "ctrl+c", 0, "mission map: the seed, read and copied to the clipboard" },
    { "key_dialogue_previous", ACT_READER_KEY + 'p', "f2", 0, "dialogue history: the line before" },
    { "key_dialogue_next",     ACT_READER_KEY + 'n', "f3", 0, "dialogue history: the line after" },
    { "key_dialogue_newest",   ACT_READER_KEY + 'm', "f4", 0, "dialogue history: the newest line" },
    { "key_panel_line_back",   ACT_READER_KEY + '<', "home", 0, "panel review: the line before, through every box tied to the selection (after the selection moves, the first press reads its top line)" },
    { "key_panel_line_forward", ACT_READER_KEY + '>', "end", 0, "panel review: the next line, through every box tied to the selection (after the selection moves, the first press reads its top line)" },
    { "key_panel_jump_top",    ACT_READER_KEY + '{', "ctrl+home", 0, "panel review: the top line, with how many lines there are" },
    { "key_panel_jump_bottom", ACT_READER_KEY + '}', "ctrl+end", 0, "panel review: the bottom line" },
    { "key_map_route_summary", ACT_READER_KEY + 'r', "ctrl+r", 0, "mission map: the route summary, from the map walk's node once you have walked, else from the node under the game's cursor: for each kind of node, the fewest and the most on any route to the end of the map" },
    { "key_map_point_previous", ACT_READER_KEY + ',', ",", 0, "mission map: the game's cursor to the previous point of interest the party can reach (the kinds named in map_points_of_interest)" },
    { "key_map_point_next",    ACT_READER_KEY + '.', ".", 0, "mission map: the game's cursor to the next point of interest the party can reach" },
    { "key_map_mark",          ACT_READER_KEY + '/', "/", 0, "mission map: mark or unmark the node under the game's cursor; while marks are set, node lines say whether a route through them takes in every mark" },
    { "key_map_marks_clear",   ACT_READER_KEY + '?', "ctrl+shift+/", 0, "mission map: clear every mark" },
};

// THE ONE PLACE FOR THE MOD'S GAMEPAD INPUTS (the owner's scheme, 2026-12-02). Each line: the input's name and
// what it does, 0 for nothing. Not in the settings file. Every other input of the pad is the game's, untouched: A, B, X, Y, the shoulders, Back, Start, the d-pad and the left stick (in the
// branch mode the d-pad, A and B are read by the mod instead: branch_pad_of). The right stick is the mod's alone.
struct PadBind { const char *name; int action; };
enum { PAD_LEFT_CLICK, PAD_RIGHT_CLICK, PAD_LEFT_TRIGGER, PAD_RIGHT_TRIGGER, PAD_RIGHT_UP, PAD_RIGHT_DOWN, PAD_RIGHT_LEFT, PAD_RIGHT_RIGHT, PAD_INPUTS };
static const PadBind pad_binds[PAD_INPUTS] = {
    { "left stick click",  ACT_READER_KEY + '^' },   // battle: the turn order (T); mission map: branch mode on and off (the walk on the d-pad); elsewhere nothing
    { "right stick click", ACT_REPEAT },             // repeat the current line (Z)
    { "left trigger",      ACT_READER_KEY + '<' },   // the selection's panel: the line before (Home)
    { "right trigger",     ACT_READER_KEY + '>' },   // the selection's panel: the next line (End)
    { "right stick up",    ACT_READER_KEY + '<' },   // the selection's panel: the line before (Home)
    { "right stick down",  ACT_READER_KEY + '>' },   // the selection's panel: the next line (End)
    { "right stick left",  ACT_READER_KEY + ',' },   // the mission map: the previous point of interest (comma); elsewhere "No map here" (2026-12-04; the speech history stays off the pad)
    { "right stick right", ACT_READER_KEY + '.' },   // the mission map: the next point of interest (period)
};
#define PAD_HALF 16000      // a stick or trigger past this (of 32767) is pushed
#define PAD_QUARTER 8000    // the right stick back under this is near the centre again: the next push steps
enum { KMOD_C = 1, KMOD_S = 2, KMOD_A = 4 };
// the modifiers a binding names before its key: "ctrl+home", "shift+f5", "ctrl+alt+x"; returns the key part
static const char *mods_of(const char *v, int &mods)
{
    mods = 0;
    for (;;) {
        if (!strncmp(v, "ctrl+", 5)) { mods |= KMOD_C; v += 5; }
        else if (!strncmp(v, "shift+", 6)) { mods |= KMOD_S; v += 6; }
        else if (!strncmp(v, "alt+", 4)) { mods |= KMOD_A; v += 4; }
        else return v;
    }
}
// a key's name as written in the settings file, to SDL's key code: one character, or f1 to f12, home, end,
// delete, pageup, pagedown, kp0 to kp9, each with modifiers before it if wanted ("ctrl+home"). Insert and
// CapsLock are refused: they are NVDA's modifiers.
static int sym_of(const char *v)
{
    int mods; v = mods_of(v, mods);
    if (!v[0]) return 0;
    if (!v[1]) return tolower((unsigned char)v[0]);
    if (v[0] == 'f' && isdigit((unsigned char)v[1])) { int n = atoi(v + 1); if (n >= 1 && n <= 12) return 0x4000003A + n - 1; }
    if (v[0] == 'k' && v[1] == 'p' && isdigit((unsigned char)v[2]) && !v[3]) return v[2] == '0' ? 0x40000062 : 0x40000059 + (v[2] - '1');
    if (!strcmp(v, "home")) return 0x4000004A;
    if (!strcmp(v, "end")) return 0x4000004D;
    if (!strcmp(v, "delete")) return 127;
    if (!strcmp(v, "pageup")) return 0x4000004B;
    if (!strcmp(v, "pagedown")) return 0x4000004E;
    return 0;
}
// settings file: one "key_name = key" line; false when the name or the key is not known
bool keys_bind(const char *name, const char *val)
{
    char v[32]; size_t n = 0;
    for (; val[n] && !isspace((unsigned char)val[n]) && n < 31; n++) v[n] = (char)tolower((unsigned char)val[n]);
    v[n] = 0;
    for (auto &b : binds) if (!strcmp(b.name, name)) { if (!sym_of(v)) return false; strcpy(b.key, v); b.sym = sym_of(v); mods_of(v, b.mods); return true; }
    return false;
}
int keys_bind_count() { return (int)(sizeof binds / sizeof binds[0]); }
const char *keys_name_of(int action) { for (auto &b : binds) if (b.action == action) return b.key; return ""; }
void keys_write(FILE *f)
{
    fprintf(f, "\n# The mod's keys. A key is one character, or one of: f1 to f12, home, end, delete, pageup, pagedown, kp0 to kp9,\n# with ctrl+, shift+ or alt+ before it for a chord (ctrl+home). A key without them does not fire while Ctrl, Shift or Alt is held.\n# Insert and CapsLock cannot be used: they are NVDA's keys. Choose keys the game itself does not use. The keys are off while a text field is open.\n");
    for (auto &b : binds) fprintf(f, "# %s: %s\n%s = %s\n", b.name, b.help, b.name, b.key);
}

struct Ev { unsigned type; int a, b, c; };
static Ev ring[256]; static volatile long ring_w; static long ring_r;
static CRITICAL_SECTION ring_cs;
static void (*sdl_add_watch)(int (*)(void *, void *), void *);
static int (*sdl_set_clip)(const char *);
static void *(*sdl_ctrl_of)(int);             // SDL_GameControllerFromInstanceID: is this joystick also open as a game controller?

static void put(unsigned type, int a, int b, int c = 0)
{
    EnterCriticalSection(&ring_cs);
    Ev &e = ring[ring_w & 255]; e.type = type; e.a = a; e.b = b; e.c = c; ring_w++;
    LeaveCriticalSection(&ring_cs);
}

// THE BRANCH MODE'S OWN KEYS (owner ruling 4: the mod reads them itself, here, never through the game's input
// class, so they work whatever the hold is doing). While the mode is on, the keys the game would read as a
// direction, select or cancel are handed to the readers as the mode's keys: 8 up, 2 down, 4 left, 6 right,
// 5 select, 0 cancel (internal letters only, not the digit keys).
static volatile long branch_keys;
void keys_branch_mode(bool on) { InterlockedExchange(&branch_keys, on ? 1 : 0); }
static int branch_key_of(int sym)
{
    switch (sym) {
    case 0x40000052: case 'w': return '8';
    case 0x40000051: case 's': return '2';
    case 0x40000050: case 'a': return '4';
    case 0x4000004F: case 'd': return '6';
    case 13: case 32: return '5';
    case 27: return '0';
    }
    return 0;
}
static int branch_pad_of(int button)
{
    switch (button) { case 11: return '8'; case 12: return '2'; case 13: return '4'; case 14: return '6'; case 0: return '5'; case 1: return '0'; }
    return 0;
}
// THE MAP WALK'S KEYS: Ctrl with the arrows and Enter (the same letters as the branch mode's own). The listener
// follows the two Ctrl keys' own presses and releases (SDL sends a release for every held key when the window
// loses the keyboard, and the window event clears them too), and the hold reads that at the moment the game asks
// its question (hooks.cpp). Each key press in the ring carries whether a Ctrl key was down when it came
// (CTRL_DOWN), so a walk key is handed on exactly when the hold could have kept that press from the game.
static volatile long ctrl_keys;                // bit 1 the left Ctrl key, bit 2 the right one
bool keys_ctrl_down() { return ctrl_keys != 0; }
#define CTRL_DOWN 0x10000
static int walk_key_of(int sym)
{
    switch (sym) {
    case 0x40000052: return '8';
    case 0x40000051: return '2';
    case 0x40000050: return '4';
    case 0x4000004F: return '6';
    case 13: return '5';
    }
    return 0;
}

// EDGE REPEAT (owner ruling, 2026-12-03: "In instances where selections don't wrap, we should universally speak the
// same item again so the player never gets a dead press."). The readers decide from the game's own reading of a
// press (core.hx, EDGE REPEAT; hooks.cpp, hold_query); the listener's part is to tell which direction was pressed
// and let go, as the game sees it: the arrows and W A S D, the pad's d-pad, and the left stick past half way
// (dir_of, and the watch below). The keys the game reads as a move (its directions and its page keys: minus and Page
// Up, equals and Page Down) are nav_key: held down, their own repeats are no new presses and do not stop speech.
static bool nav_key(int sym)
{
    switch (sym) {
    case 0x40000052: case 0x40000051: case 0x40000050: case 0x4000004F:   // the arrows
    case 'w': case 'a': case 's': case 'd':
    case 0x4000004B: case 0x4000004E: case '-': case '=':                 // Page Up, Page Down, minus, equals
        return true;
    }
    return false;
}
// a key's direction for the game: 0 up, 1 down, 2 left, 3 right, or -1 (InputHandler.up and the rest: the arrows and W A S D)
static int dir_of(int sym)
{
    switch (sym) {
    case 0x40000052: case 'w': return 0;
    case 0x40000051: case 's': return 1;
    case 0x40000050: case 'a': return 2;
    case 0x4000004F: case 'd': return 3;
    }
    return -1;
}
// the left stick as the game's digital directions: each axis pushed past half way is a direction pressed, back near
// the centre it is let go (the game's own digital stick turns at half way)
static void stick_dir(int axis, int v)
{
    static int side[2];
    int s = v > PAD_HALF ? 1 : (v < -PAD_HALF ? -1 : (side[axis] && v < PAD_QUARTER && v > -PAD_QUARTER ? 0 : side[axis]));
    if (s == side[axis]) return;
    if (side[axis]) hooks_dir_key(axis ? (side[axis] < 0 ? 0 : 1) : (side[axis] < 0 ? 2 : 3), false);
    if (s) hooks_dir_key(axis ? (s < 0 ? 0 : 1) : (s < 0 ? 2 : 3), true);
    side[axis] = s;
}


// SDL calls this for every event it is about to queue, on the thread that raises it, with the very event it then
// queues. It notes the event in the ring, and changes one thing only: a game controller's right stick (axes 2 and
// 3) goes on to the queue, and so to the game, at the centre (THE RIGHT STICK IS TAKEN FROM THE GAME, at the top).
static int watch(void *, void *ev)
{
    unsigned type = *(unsigned *)ev; unsigned char *b = (unsigned char *)ev;
    switch (type) {
    case SDL_WINDOWEVENT: if (b[12] == 13) { InterlockedExchange(&ctrl_keys, 0); put(type, 13, 0); } break;   // the window lost the keyboard: the branch mode ends, no Ctrl is held
    case SDL_KEYDOWN: {
        int sym = *(int *)(b + 20);
        if (sym == 0x400000E0) InterlockedOr(&ctrl_keys, 1); else if (sym == 0x400000E4) InterlockedOr(&ctrl_keys, 2);
        if (!b[13] && dir_of(sym) >= 0) hooks_dir_key(dir_of(sym), true);         // EDGE REPEAT: a direction pressed (its own repeats are not)
        put(type, sym, b[13], *(unsigned short *)(b + 24) | (ctrl_keys ? CTRL_DOWN : 0)); break;   // keycode, repeat flag, modifiers held (and whether a Ctrl key is down)
    }
    case SDL_KEYUP: {
        int sym = *(int *)(b + 20);
        if (sym == 0x400000E0) InterlockedAnd(&ctrl_keys, ~1L); else if (sym == 0x400000E4) InterlockedAnd(&ctrl_keys, ~2L);
        if (dir_of(sym) >= 0) hooks_dir_key(dir_of(sym), false);                  // EDGE REPEAT: let go
        break;
    }
    case SDL_MOUSEBUTTONDOWN: put(type, 0, 0); break;
    case SDL_JOYBUTTONDOWN: put(type, b[12], 0, *(int *)(b + 8)); break;           // button, -, the joystick
    case SDL_JOYHATMOTION: if (b[13]) put(type, b[13], 0, *(int *)(b + 8)); break; // a d-pad direction pressed, -, the joystick
    case SDL_JOYAXISMOTION: put(type, b[12], *(short *)(b + 16), *(int *)(b + 8)); break;   // axis, value, the joystick
    case SDL_CONTROLLERBUTTONDOWN:                                                  // button
        if (b[12] >= 11 && b[12] <= 14) hooks_dir_key(b[12] - 11, true);           // EDGE REPEAT: the d-pad (up, down, left, right)
        put(type, b[12], 0); break;
    case SDL_CONTROLLERBUTTONUP:
        if (b[12] >= 11 && b[12] <= 14) hooks_dir_key(b[12] - 11, false);
        break;
    case SDL_CONTROLLERAXISMOTION:                                                  // axis, value
        if (b[12] == 0 || b[12] == 1) stick_dir(b[12], *(short *)(b + 16));         // EDGE REPEAT: the left stick's directions
        put(type, b[12], *(short *)(b + 16));
        if (b[12] == 2 || b[12] == 3) *(short *)(b + 16) = 0;                      // the right stick: the mod's; the game gets the centre
        break;
    }
    return 1;
}

bool keys_install()
{
    InitializeCriticalSection(&ring_cs);
    for (auto &b : binds) { if (!b.sym) b.sym = sym_of(b.key); mods_of(b.key, b.mods); }
    *(void **)&sdl_add_watch = GetProcAddress(g.real, "SDL_AddEventWatch");
    *(void **)&sdl_set_clip = GetProcAddress(g.real, "SDL_SetClipboardText");
    *(void **)&sdl_ctrl_of = GetProcAddress(g.real, "SDL_GameControllerFromInstanceID");
    if (!sdl_add_watch) return false;
    sdl_add_watch(watch, 0);
    return true;
}

// the seed key (owner ruling, Q7-KEYS): the text goes to the system clipboard through SDL's own call, on the game's
// thread (the pump), as UTF-8; false when SDL has no such call or refuses
bool keys_set_clipboard(const char *utf8) { return sdl_set_clip && sdl_set_clip(utf8) == 0; }

static int mag(int x, int y) { if (x < 0) x = -x; if (y < 0) y = -y; return x > y ? x : y; }   // how far a stick is out: its stronger axis

void keys_drain(KeyDrain &out, bool text_entry_active)
{
    static bool ls_out[2], trig_down[2], rs_out, raw_out[8];   // pushed: the left stick's two axes, the triggers, the right stick, a raw joystick's axes
    static int rs_x, rs_y;                                      // the right stick as last seen
    out.any_input = false; out.cancel = false; out.focus_lost = false; out.look = false;
    bool rs_moved = false; int rs_peak = 0, peak_x = 0, peak_y = 0;
    auto pad = [&](int i) { if (!text_entry_active && pad_binds[i].action) out.actions.push_back(pad_binds[i].action); };   // a pad input's action, if it has one
    for (;;) {
        Ev e;
        EnterCriticalSection(&ring_cs);
        bool have = ring_r != ring_w;
        if (have) { if (ring_w - ring_r > 256) ring_r = ring_w - 256; e = ring[ring_r & 255]; ring_r++; }
        LeaveCriticalSection(&ring_cs);
        if (!have) break;
        if (e.type == SDL_WINDOWEVENT) { out.focus_lost = true; continue; }
        if (e.type == SDL_KEYDOWN) {
            int sym = e.a;
            // Ctrl, Shift, Alt, the Windows key, Insert and CapsLock: a press cuts speech off like any other key
            // (owner ruling, 2026-12-01: in NVDA Ctrl stops speech), and does nothing else. Never a mod key, never
            // a key for the readers; a held modifier repeating is not a new press, so it does not cut off the
            // line its own chord (Ctrl+End) has just started.
            if ((sym >= 0x400000E0 && sym <= 0x400000E7) || sym == 0x40000049 || sym == 0x40000039) { if (!e.b) out.any_input = true; continue; }
            // A direction or page key held down: the system repeats its press, and that repeat is no new input. The
            // game moves the selection by its own clock while the key is held, and each move speaks and cuts in as
            // always (the repeats still make the readers look: a slider's value moves no pointer); against an end,
            // where nothing moves, the line already said is left to finish instead of being cut off by every repeat
            // (EDGE REPEAT, held keys). In a text field every repeat still stops speech.
            if (e.b && !text_entry_active && nav_key(sym)) { out.look = true; continue; }
            out.any_input = true; out.syms.push_back(sym);
            if (sym == 27 && !e.b) out.cancel = true;                             // Escape: the game's cancel (the readers say where a cancel moved the cursor)
            if (e.b || text_entry_active) continue;                               // a held key repeating is no new command
            if (e.c & 0x0C00) continue;                                           // with the Windows key held: the system's
            int held = ((e.c & 0x00C0) ? KMOD_C : 0) | ((e.c & 0x0003) ? KMOD_S : 0) | ((e.c & 0x0300) ? KMOD_A : 0);
            if (branch_keys && !held && branch_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + branch_key_of(sym)); continue; }   // the branch mode's own keys
            if (held == KMOD_C && (e.c & CTRL_DOWN) && walk_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + walk_key_of(sym)); continue; }   // the map walk: Ctrl and an arrow or Enter (the pump hands it on only while the hold kept it from the game)
            for (auto &bd : binds) if (bd.sym == sym && bd.mods == held) { out.actions.push_back(bd.action); break; }   // the table at the top of this file: the key with exactly its modifiers
        } else if (e.type == SDL_CONTROLLERBUTTONDOWN) {
            // THE GAMEPAD's buttons (the table pad_binds at the top): the two stick clicks, on press. While a text
            // field is open the pad does nothing of the mod's, like the keyboard's mod keys; a press still stops speech.
            out.any_input = true;
            if (e.a == 1) out.cancel = true;                                      // the pad's B: the game's cancel
            if (text_entry_active) continue;
            if (branch_keys && branch_pad_of(e.a)) out.actions.push_back(ACT_READER_KEY + branch_pad_of(e.a));   // the branch mode's own keys on the pad: d-pad, A, B
            else if (e.a == 7 || e.a == 8) pad(e.a == 7 ? PAD_LEFT_CLICK : PAD_RIGHT_CLICK);
        } else if (e.type == SDL_CONTROLLERAXISMOTION) {
            int axis = e.a, v = e.b;
            if (axis == 2 || axis == 3) {                                         // the right stick: read once the ring is empty, below
                if (axis == 2) rs_x = v; else rs_y = v;
                rs_moved = true;
                if (mag(rs_x, rs_y) > rs_peak) { rs_peak = mag(rs_x, rs_y); peak_x = rs_x; peak_y = rs_y; }
            } else if (axis == 4 || axis == 5) {                                  // a trigger: past half way is a press; it presses again after it is let go
                bool down = v > PAD_HALF;
                if (down && !trig_down[axis - 4]) { out.any_input = true; pad(PAD_LEFT_TRIGGER + axis - 4); }
                trig_down[axis - 4] = down;
            } else if (axis == 0 || axis == 1) {                                  // the left stick, the game's: a push past half way stops speech
                bool down = v > PAD_HALF || v < -PAD_HALF;
                if (down && !ls_out[axis]) out.any_input = true;
                ls_out[axis] = down;
            }
        } else if (e.type == SDL_JOYBUTTONDOWN || e.type == SDL_JOYHATMOTION || e.type == SDL_JOYAXISMOTION) {
            // A raw joystick event. SDL raises one beside every controller event of a pad it knows as a game
            // controller; for such a pad the controller event is the one read (a raw trigger rests at one end of its
            // axis, so its raw release would look like a push and cut speech off). A joystick that is not a game
            // controller, which the game cannot read, only stops speech, as any press does.
            if (sdl_ctrl_of && sdl_ctrl_of(e.c)) continue;
            if (e.type != SDL_JOYAXISMOTION) { out.any_input = true; continue; }
            int axis = e.a & 7, m = mag(e.b, 0);
            if (!raw_out[axis] && m > PAD_HALF) { raw_out[axis] = true; out.any_input = true; }
            else if (raw_out[axis] && m < PAD_QUARTER) raw_out[axis] = false;
        } else out.any_input = true;
    }
    // The right stick, once the ring is empty: SDL sends its two axes as two events, so a diagonal is read with
    // both and the stronger axis decides it. A push past half way steps once (and stops speech, sideways too); it
    // steps again only after it has come back under a quarter. A push and return inside one slow frame counts too,
    // read at the furthest point the frame saw.
    if (rs_moved) {
        int m = mag(rs_x, rs_y);
        if (!rs_out) {
            int x = m > PAD_HALF ? rs_x : peak_x, y = m > PAD_HALF ? rs_y : peak_y;
            if (mag(x, y) > PAD_HALF) {
                int ax = x < 0 ? -x : x, ay = y < 0 ? -y : y;
                int i = ay >= ax ? (y < 0 ? PAD_RIGHT_UP : PAD_RIGHT_DOWN) : (x < 0 ? PAD_RIGHT_LEFT : PAD_RIGHT_RIGHT);
                rs_out = true; out.any_input = true; pad(i);
            }
        }
        if (rs_out && m < PAD_QUARTER) rs_out = false;
    }
}

