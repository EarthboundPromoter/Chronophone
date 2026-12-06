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
// WHICH MODIFIERS ARE HELD (the 2026-12-05 review, B3 and B8). A modifier counts only while SDL says it is held AND
// Windows' own key state agrees (SDL lost a Ctrl release for about 35 seconds on 2026-12-05, and every plain key and
// the map's arrows were then read as Ctrl chords). AltGr (the right Alt on German, French and Nordic keyboards,
// which Windows sends as the left Ctrl with the right Alt) is no modifier of the mod's: its left Ctrl is never the
// map walk's Ctrl, and AltGr with a key counts as that key alone, unless the keyboard's layout makes a character a
// binding names with it. A binding of one character follows the layout the player types with: "[" fires on AltGr
// and 8 on a German keyboard, "/" on Shift and 7 (KEYS AS TYPED, at layout_refresh). Keys the dev harness posts
// carry exactly the modifiers it gives, since Windows never sees them.
//
// The readers' keys (Q7-KEYS, owner rulings of 2026-12-01: a key must earn its place): I instability; T and Shift+T
// step through the turn order, the next entry and the one before (owner, 2026-12-06), Ctrl+Shift+T the whole order in
// one line; 1 to 6 a quick check of the allies in battle (the hero faces on the mission map), Ctrl+1 to
// Ctrl+6 of the enemies; E Encyclopedias and P Particles wherever the game draws that counter; Ctrl+C on the map
// reads the seed and copies it; F2 to F4 the dialogue history; Home, End, Ctrl+Home, Ctrl+End the selection's
// panel, and with the setting panel_ctrl_arrows Ctrl+Up and Ctrl+Down as Home and End (THE PANEL REVIEW ON CTRL AND
// THE ARROWS, at keys_panel_kept). THE MAP WALK (owner design, 2026-12-02): on the mission map, Ctrl with the arrows walks the node graph and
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
// as Home and End. The right stick click repeats the current line, as Z. The left stick click reads the whole turn
// order in battle, as Ctrl+Shift+T, and turns the mission map's branch mode on and off (the pad has no Ctrl: in the mode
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
// not read them. (The ring's share of the pad, B9: see THE PAD IN THE RING, at pad_axis.)
#include "mod.h"
#include <ctype.h>
#pragma comment(lib, "user32.lib")   // Windows' own key state and keyboard layout (GetAsyncKeyState, VkKeyScanExW): B3 and B8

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
// sym: the key's code, a character's in lower case (fold); lay_sym and lay_mods: where the player's layout puts the
// character with Shift or AltGr (layout_refresh), 0 when it is typed alone or not at all
struct Bind { const char *name; int action; char key[32]; int sym; const char *help; int mods; int lay_sym; int lay_mods; };
static Bind binds[] = {
    { "key_repeat",            ACT_REPEAT,           "z",  0, "repeat the current line" },
    { "key_history_previous",  ACT_HISTORY_PREV,     "[",  0, "speech history: the line before" },
    { "key_history_next",      ACT_HISTORY_NEXT,     "]",  0, "speech history: the line after" },
    { "key_history_newest",    ACT_HISTORY_NEWEST,   "\\", 0, "speech history: back to the newest line" },
    { "key_instability",       ACT_READER_KEY + 'i', "i",  0, "battle: instability and its explanation" },
    { "key_turn_order",        ACT_READER_KEY + 't', "t",  0, "battle: the next entry of the turn order: the fighter, its turn bar percent and its place (the first press after a turn starts reads the top)" },
    { "key_turn_order_previous", ACT_READER_KEY + 'T', "shift+t", 0, "battle: the entry of the turn order before" },
    { "key_turn_order_line",   ACT_READER_KEY + 'O', "ctrl+shift+t", 0, "battle: the whole turn order in one line, the names in sequence" },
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
    { "left stick click",  ACT_READER_KEY + '^' },   // battle: the whole turn order (Ctrl+Shift+T); mission map: branch mode on and off (the walk on the d-pad); elsewhere nothing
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
enum { KMOD_C = 1, KMOD_S = 2, KMOD_A = 4, KMOD_G = 8 };   // KMOD_G: AltGr, only ever part of a character's layout match (KEYS AS TYPED)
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
// A key code as the bindings compare it: a character in lower case, by the invariant culture's rules (SDL 2.0.12 on
// Windows can give a letter beyond A to Z as its capital, "Ö" for the ö key); every other key code unchanged.
static int fold(int k)
{
    if (k >= 'A' && k <= 'Z') return k + 32;
    if (k < 0x80 || k > 0xFFFF) return k;
    WCHAR in = (WCHAR)k, out = 0;
    return LCMapStringEx(LOCALE_NAME_INVARIANT, LCMAP_LOWERCASE, &in, 1, &out, 1, 0, 0, 0) == 1 ? (int)out : k;
}
// the one character a name is, as UTF-8 (the settings file's own encoding), or as a single byte of the system's code
// page (a file saved by an editor in its "ANSI" form); 0 when the name is not exactly one character
static int one_char(const char *v)
{
    const unsigned char *s = (const unsigned char *)v;
    int n = s[0] < 0x80 ? 1 : (s[0] & 0xE0) == 0xC0 ? 2 : (s[0] & 0xF0) == 0xE0 ? 3 : (s[0] & 0xF8) == 0xF0 ? 4 : 0;
    if (n == 1) return s[1] ? 0 : s[0];
    if (n > 1 && (int)strlen(v) == n) {
        int c = s[0] & (0x7F >> n);
        for (int i = 1; i < n; i++) { if ((s[i] & 0xC0) != 0x80) { c = -1; break; } c = (c << 6) | (s[i] & 0x3F); }
        if (c >= 0x80) return c;
    }
    if (s[0] >= 0x80 && !s[1]) { WCHAR w = 0; if (MultiByteToWideChar(CP_ACP, MB_ERR_INVALID_CHARS, v, 1, &w, 1) == 1 && w >= 0x80) return w; }
    return 0;
}
static int (*sdl_key_from_name)(const char *);   // SDL_GetKeyFromName
// a key's name as written in the settings file, to SDL's key code: one character (any the keyboard types, ö and ü
// as much as z), or f1 to f12, home, end, delete, pageup, pagedown, kp0 to kp9, or failing those a key's name as
// SDL itself gives it (pause, scrolllock, f13), each with modifiers before it if wanted ("ctrl+home"). Insert and
// CapsLock are refused: they are NVDA's modifiers. So are the modifiers themselves, and, among SDL's names, the keys
// the game moves, selects and cancels with (the arrows, Enter, Space, Escape, Tab), so that no binding can make one
// of them a mod key as well.
static int sym_of(const char *v)
{
    int mods; v = mods_of(v, mods);
    if (!v[0]) return 0;
    if (!v[1]) return tolower((unsigned char)v[0]) < 0x80 ? tolower((unsigned char)v[0]) : fold(one_char(v));
    if (v[0] == 'f' && isdigit((unsigned char)v[1])) { int n = atoi(v + 1); if (n >= 1 && n <= 12) return 0x4000003A + n - 1; }
    if (v[0] == 'k' && v[1] == 'p' && isdigit((unsigned char)v[2]) && !v[3]) return v[2] == '0' ? 0x40000062 : 0x40000059 + (v[2] - '1');
    if (!strcmp(v, "home")) return 0x4000004A;
    if (!strcmp(v, "end")) return 0x4000004D;
    if (!strcmp(v, "delete")) return 127;
    if (!strcmp(v, "pageup")) return 0x4000004B;
    if (!strcmp(v, "pagedown")) return 0x4000004E;
    if (int c = one_char(v)) return fold(c);
    if (!sdl_key_from_name && g.real) *(void **)&sdl_key_from_name = GetProcAddress(g.real, "SDL_GetKeyFromName");
    int k = sdl_key_from_name ? sdl_key_from_name(v) : 0;
    if (k == 0x40000049 || k == 0x40000039 || (k >= 0x400000E0 && k <= 0x400000E7)) return 0;        // Insert, CapsLock, the modifiers
    if ((k >= 0x4000004F && k <= 0x40000052) || k == 13 || k == 0x40000058 || k == 32 || k == 27 || k == 9) return 0;   // the game's arrows, Enter, Space, Escape, Tab
    return fold(k);
}
// settings file: one "key_name = key" line; false when the name or the key is not known
bool keys_bind(const char *name, const char *val)
{
    char v[32]; size_t n = 0;
    for (; val[n] && !isspace((unsigned char)val[n]) && n < 31; n++) v[n] = (val[n] >= 'A' && val[n] <= 'Z') ? (char)(val[n] + 32) : val[n];   // ASCII letters only: the bytes of a UTF-8 character stay as they are
    v[n] = 0;
    if (n == 31 && val[n] && !isspace((unsigned char)val[n])) return false;   // longer than any key name
    for (auto &b : binds) if (!strcmp(b.name, name)) { if (!sym_of(v)) return false; strcpy(b.key, v); b.sym = sym_of(v); mods_of(v, b.mods); return true; }
    return false;
}
int keys_bind_count() { return (int)(sizeof binds / sizeof binds[0]); }
const char *keys_name_of(int action) { for (auto &b : binds) if (b.action == action) return b.key; return ""; }
void keys_write(FILE *f)
{
    fprintf(f, "\n# The mod's keys. A key is one character (any your keyboard types, such as o or \xC3\xB6; save this file as UTF-8), or one of: f1 to f12, home, end, delete,\n# pageup, pagedown, kp0 to kp9, or a key's name as SDL gives it (pause, scrolllock), with ctrl+, shift+ or alt+ before it for a chord (ctrl+home).\n# A key without them does not fire while Ctrl, Shift or Alt is held. AltGr is not Ctrl or Alt: a character your keyboard types with AltGr or Shift\n# (such as [ on a German keyboard) fires as you type it. Insert and CapsLock cannot be used: they are NVDA's keys. Choose keys the game itself\n# does not use. The keys are off while a text field is open.\n");
    for (auto &b : binds) fprintf(f, "# %s: %s\n%s = %s\n", b.name, b.help, b.name, b.key);
}

struct Ev { unsigned type; int a, b, c; };
static Ev ring[256]; static volatile long ring_w; static long ring_r;
static CRITICAL_SECTION ring_cs;
static void (*sdl_add_watch)(int (*)(void *, void *), void *);
static int (*sdl_set_clip)(const char *);
static void *(*sdl_ctrl_of)(int);             // SDL_GameControllerFromInstanceID: is this joystick also open as a game controller?
static int (*sdl_peep)(void *, int, int, unsigned, unsigned);   // SDL_PeepEvents: what SDL's queue still holds for the game (EDGE REPEAT, keys_dir_pending; the dev pad test)

static void put(unsigned type, int a, int b, int c = 0)
{
    EnterCriticalSection(&ring_cs);
    Ev &e = ring[ring_w & 255]; e.type = type; e.a = a; e.b = b; e.c = c; ring_w++;
    LeaveCriticalSection(&ring_cs);
}
// THE PAD IN THE RING (the 2026-12-05 review, B9). A pad reports its sticks and triggers many times a second, more
// with a PlayStation pad over HIDAPI, and the ring holds 256 events between two frames; full, it gives up the oldest,
// which could be a button press. So an axis goes into the ring only when it crosses a mark the drain reads (the left
// stick and the triggers past half way, a raw joystick's axis past half way or back under a quarter), the right stick
// not at all (the watch keeps its position and the frame's furthest point, which the drain reads once per frame, as it
// always did), and an axis never takes the ring's last 64 places: only keys and buttons can fill it.
#define RING_AXIS_ROOM 192
static bool put_axis(unsigned type, int a, int b, int c = 0)
{
    EnterCriticalSection(&ring_cs);
    bool room = ring_w - ring_r < RING_AXIS_ROOM;
    if (room) { Ev &e = ring[ring_w & 255]; e.type = type; e.a = a; e.b = b; e.c = c; ring_w++; }
    LeaveCriticalSection(&ring_cs);
    return room;
}
static int mag(int x, int y) { if (x < 0) x = -x; if (y < 0) y = -y; return x > y ? x : y; }   // how far a stick is out: its stronger axis
static int rs_x, rs_y, rs_peak, rs_peak_x, rs_peak_y; static bool rs_moved;   // the right stick as last seen, and its furthest point since the last drain (under ring_cs)
// a game controller's axis, as the watch sees it: into the ring only at a mark the drain reads (above)
static void pad_axis(int axis, int v)
{
    static bool out[6];                                   // the left stick's two axes and the triggers, as last put in the ring
    if (axis == 2 || axis == 3) {
        EnterCriticalSection(&ring_cs);
        if (axis == 2) rs_x = v; else rs_y = v;
        rs_moved = true;
        if (mag(rs_x, rs_y) > rs_peak) { rs_peak = mag(rs_x, rs_y); rs_peak_x = rs_x; rs_peak_y = rs_y; }
        LeaveCriticalSection(&ring_cs);
        return;
    }
    if (axis < 0 || axis > 5) return;                     // no other axis is read
    bool o = axis <= 1 ? (v > PAD_HALF || v < -PAD_HALF) : v > PAD_HALF;
    if (o != out[axis] && put_axis(SDL_CONTROLLERAXISMOTION, axis, v)) out[axis] = o;
}
// The joysticks that have sent a game controller event (SDL's instance numbers, which it never gives out twice): their
// raw events stay out of the ring. Learnt from the events themselves, so the watch calls nothing of SDL's while SDL is
// raising an event (SDL 2.0.12 raises the controller event from its own watch, before this one sees the raw event).
static volatile long pad_ids[8], pad_ids_n;    // instance number + 1; 0 empty
static void note_pad(int which) { for (int i = 0; i < 8; i++) if (pad_ids[i] == which + 1) return; pad_ids[pad_ids_n++ & 7] = which + 1; }
static bool known_pad(int which) { for (int i = 0; i < 8; i++) if (pad_ids[i] == which + 1) return true; return false; }
// a raw joystick's axis (a joystick that is no game controller, which only stops speech): into the ring only when it
// goes past half way, or back under a quarter, as the drain reads it
static void raw_axis(int axis, int v, int which)
{
    static bool out[8];
    int m = mag(v, 0); axis &= 7;
    if (!out[axis] && m > PAD_HALF) { if (put_axis(SDL_JOYAXISMOTION, axis, v, which)) out[axis] = true; }
    else if (out[axis] && m < PAD_QUARTER) { if (put_axis(SDL_JOYAXISMOTION, axis, v, which)) out[axis] = false; }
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
// Windows has the last word (B3 of the 2026-12-05 review): a Ctrl SDL holds counts only while Windows' own key state
// says a Ctrl key is down, and when Windows says none is, SDL's held Ctrl is forgotten (it had lost a release). The
// left Ctrl Windows sends with AltGr is never the walk's Ctrl (B8): not noted when it comes with the right Alt down,
// and not counted while the right Alt is down without the right Ctrl.
static volatile long ctrl_keys;                // bit 1 the left Ctrl key, bit 2 the right one; bits 4 and 8 the same keys posted by the dev harness through SDL's queue, which Windows never sees
#define CTRL_REAL 3
#define CTRL_POSTED 12
static volatile DWORD posting_tid;             // the thread posting a key through SDL's queue (the dev harness's key poster), while it posts
static volatile long mods_dropped;             // modifiers SDL held that Windows did not, since the drain last looked (1 Ctrl, 2 Shift, 4 Alt, 8 the Windows key): logged
static bool win_down(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }
bool keys_ctrl_down()
{
    long k = ctrl_keys;
    if (!k) return false;
    if (k & CTRL_POSTED) return true;
    if (!win_down(VK_CONTROL)) { InterlockedAnd(&ctrl_keys, ~(long)CTRL_REAL); return false; }   // (not logged: Windows also says up first on every ordinary release, until SDL takes it)
    if (k == 1 && win_down(VK_RMENU) && !win_down(VK_RCONTROL)) return false;   // the left Ctrl with the right Alt: AltGr
    return true;
}
#define CTRL_DOWN 0x10000
#define ALTGR_HELD 0x20000                     // in a key press's modifiers (the ring's c): AltGr was held, its left Ctrl and right Alt taken out
// the modifiers a key press counts with, in SDL's own bits: SDL's, each confirmed by Windows unless the dev harness
// posted the key; then AltGr (the left Ctrl with the right Alt) taken out and marked
static unsigned key_mods(unsigned m, bool posted)
{
    if (!posted) {
        unsigned was = m;
        if ((m & 0x00C0) && !win_down(VK_CONTROL)) m &= ~0x00C0u;
        if ((m & 0x0003) && !win_down(VK_SHIFT)) m &= ~0x0003u;
        if ((m & 0x0300) && !win_down(VK_MENU)) m &= ~0x0300u;
        if ((m & 0x0C00) && !win_down(VK_LWIN) && !win_down(VK_RWIN)) m &= ~0x0C00u;
        if (m != was) InterlockedOr(&mods_dropped, ((was & ~m & 0x00C0) ? 1 : 0) | ((was & ~m & 0x0003) ? 2 : 0) | ((was & ~m & 0x0300) ? 4 : 0) | ((was & ~m & 0x0C00) ? 8 : 0));
    }
    // AltGr: the right Alt with the left Ctrl, in SDL's state or (should SDL ever leave the fake Ctrl out) in Windows'
    if ((m & 0x0200) && ((m & 0x0040) || (!posted && win_down(VK_LCONTROL)))) m = (m & ~0x0240u) | ALTGR_HELD;
    return m;
}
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
// THE PANEL REVIEW ON CTRL AND THE ARROWS (owner, 2026-12-06, item 8 of the batch; the setting panel_ctrl_arrows, off
// by default). While the setting is on, wherever the map walk does not hold Ctrl and the arrows, Ctrl+Up and Ctrl+Down
// step the panel review as Home and End do. The listener marks a press as the panel review's when SDL queues it: the
// Up or Down arrow, a fresh press (not a held key's repeat), with exactly Ctrl held as Windows confirms it
// (keys_ctrl_down; AltGr's left Ctrl never counts) and no Shift, Alt or Windows key, while the hold's panel lease is
// fresh (hooks.cpp, hold_panel_live). From that press until that arrow is let go, the hold answers the game's questions
// about that one direction "not pressed" (keys_panel_kept), so the game's selection does not move, also when Ctrl is let
// go before the arrow (a menu asks whether the arrow is held, InputHandler.upWithRepeatDelay, and would move as soon as
// Ctrl came up). The drain hands exactly the marked presses to the readers as the panel review's steps, so the step and
// the hold come from one mark. A press made without Ctrl is never marked. The mark ends when SDL gives the arrow's
// release, when Windows says the arrow is up (a release SDL lost), when the window loses the keyboard, and when a lease
// begins or ends (hold_begin, hold_drop_panel); the hold reads it only under a fresh panel lease.
static volatile long panel_kept;               // bit 1 Up, bit 2 Down, real presses (Windows must agree the arrow is down); bits 4 and 8 the same posted by the dev harness through SDL's queue, which Windows never sees
#define PANEL_KEPT 0x40000                     // in a key press's modifiers (the ring's c): the press is the panel review's, kept from the game by the hold
static int panel_dir_of(int sym) { return sym == 0x40000052 ? 0 : (sym == 0x40000051 ? 1 : -1); }   // the Up and Down arrows only
// The lost-release check waits a frame (owner, in play, 2026-12-06: a Ctrl+Up held about 130 ms at the panel's top said
// "Top." and then moved the game's selection 8 frames later, with no key in between). Windows says an arrow is up the
// moment it is let go, but the game learns of the release only when SDL's queue is next read, at the start of the
// next frame. Clearing the mark at Windows' word let the game's repeating question (upWithRepeatDelay) see the arrow
// still held, past its repeat delay, in that gap: the press slipped through. So Windows' "up" is believed only once a
// whole frame has passed without SDL delivering the release (the release reaches the listener with that frame's events
// and clears the mark there); then it was truly lost. Frames, not time: tied to the game's own frame flip.
static volatile long panel_up_frame[2];        // the frame in which Windows first said the marked arrow was up, 0 while it is down
bool keys_panel_kept(int d)
{
    if (d < 0 || d > 1) return false;
    long k = panel_kept;
    if (k & (4L << d)) return true;
    if (!(k & (1L << d))) return false;
    if (win_down(d ? VK_DOWN : VK_UP)) { panel_up_frame[d] = 0; return true; }
    long f = g.frames, seen = panel_up_frame[d];
    if (!seen) { panel_up_frame[d] = f ? f : 1; return true; }   // Windows says up first on every ordinary release: keep holding until SDL's release arrives
    if (f - seen < 2) return true;
    InterlockedAnd(&panel_kept, ~(1L << d)); panel_up_frame[d] = 0; return false;   // a whole frame on and still no release from SDL: it was lost
}
void keys_panel_forget() { InterlockedExchange(&panel_kept, 0); panel_up_frame[0] = panel_up_frame[1] = 0; }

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
// THE DOUBLED LINE (the 2026-12-05 review, B2). The watch marks a direction fresh when SDL queues its press, but the
// game does not have the press until lime takes it from SDL's queue and hands it to Flixel, which lime does at once,
// event by event. Lime runs the game's frame when it takes SDL's frame timer from that same queue, so a press queued
// just behind the timer is still waiting while the game asks "up just pressed?": the game answers no, and a read
// taken then made the readers say the unmoved selection again, with the real move a frame later. So the hold asks
// this first (hooks.cpp, hold_query): is a fresh press of direction d (0 up, 1 down, 2 left, 3 right) still waiting
// in SDL's queue: an arrow or W A S D key pressed (not a held key's repeat), the d-pad, or the left stick past half
// way? While one is, the game cannot hold the press, and its question is not yet a reading of it. Only reads SDL's
// queue (SDL_PeepEvents peeks and takes nothing), on the game's thread, and only while a press is marked fresh; if a
// peek fills its whole buffer it counts as still waiting (the next question looks again).
static volatile long dir_waited;               // directions a question found still waiting since the drain last looked (logged)
static bool dir_waiting(int d)
{
    unsigned char q[24][56];
    int n = sdl_peep(q, 24, 1 /* SDL_PEEKEVENT */, SDL_KEYDOWN, SDL_KEYDOWN);
    if (n >= 24) return true;
    for (int i = 0; i < n; i++) if (!q[i][13] && dir_of(*(int *)(q[i] + 20)) == d) return true;
    n = sdl_peep(q, 24, 1, SDL_CONTROLLERAXISMOTION, SDL_CONTROLLERBUTTONDOWN);
    if (n >= 24) return true;
    for (int i = 0; i < n; i++) {
        if (*(unsigned *)q[i] == SDL_CONTROLLERBUTTONDOWN) { if (q[i][12] == 11 + d) return true; continue; }
        int axis = q[i][12], v = *(short *)(q[i] + 16);
        if (axis == (d < 2 ? 1 : 0) && ((d == 0 || d == 2) ? v < -PAD_HALF : v > PAD_HALF)) return true;
    }
    return false;
}
bool keys_dir_pending(int d)
{
    if (!sdl_peep || d < 0 || d > 3) return false;
    if (!dir_waiting(d)) return false;
    InterlockedOr(&dir_waited, 1L << d);
    return true;
}


// SDL calls this for every event it is about to queue, on the thread that raises it, with the very event it then
// queues. It notes the event in the ring, and changes one thing only: a game controller's right stick (axes 2 and
// 3) goes on to the queue, and so to the game, at the centre (THE RIGHT STICK IS TAKEN FROM THE GAME, at the top).
static int watch(void *, void *ev)
{
    unsigned type = *(unsigned *)ev; unsigned char *b = (unsigned char *)ev;
    switch (type) {
    case SDL_WINDOWEVENT: if (b[12] == 13) { InterlockedExchange(&ctrl_keys, 0); keys_panel_forget(); put(type, 13, 0); } break;   // the window lost the keyboard: the branch mode ends, no Ctrl is held, no arrow is the panel review's
    case SDL_KEYDOWN: {
        int sym = *(int *)(b + 20);
        bool posted = posting_tid != 0 && posting_tid == GetCurrentThreadId();   // the dev harness's own key, posted through SDL's queue, which Windows never sees
        if (sym == 0x400000E0) { if (posted) InterlockedOr(&ctrl_keys, 4); else if (!win_down(VK_RMENU)) InterlockedOr(&ctrl_keys, 1); }   // the left Ctrl, unless it is AltGr's (it comes with the right Alt down)
        else if (sym == 0x400000E4) InterlockedOr(&ctrl_keys, posted ? 8 : 2);
        if (!b[13] && dir_of(sym) >= 0) hooks_dir_key(dir_of(sym), true);         // EDGE REPEAT: a direction pressed (its own repeats are not)
        unsigned km = key_mods(*(unsigned short *)(b + 24), posted); bool cd = keys_ctrl_down();
        // THE PANEL REVIEW ON CTRL AND THE ARROWS: a fresh Up or Down with exactly Ctrl, under the panel lease, is the mod's until let go
        int pd = panel_dir_of(sym);
        bool pk = pd >= 0 && !b[13] && cd && (km & 0x00C0) && !(km & (0x0F03u | ALTGR_HELD)) && hold_panel_live();
        if (pk) { InterlockedOr(&panel_kept, (posted ? 4L : 1L) << pd); panel_up_frame[pd] = 0; }
        put(type, sym, b[13], (int)km | (cd ? CTRL_DOWN : 0) | (pk ? PANEL_KEPT : 0)); break;   // keycode, repeat flag, modifiers held as Windows confirms them (and whether a Ctrl key is down, and whether the press is the panel review's)
    }
    case SDL_KEYUP: {
        int sym = *(int *)(b + 20);
        if (sym == 0x400000E0) InterlockedAnd(&ctrl_keys, ~5L); else if (sym == 0x400000E4) InterlockedAnd(&ctrl_keys, ~10L);
        if (panel_dir_of(sym) >= 0) { InterlockedAnd(&panel_kept, ~(5L << panel_dir_of(sym))); panel_up_frame[panel_dir_of(sym)] = 0; }   // the panel review's arrow let go: the game has that direction back
        if (dir_of(sym) >= 0) hooks_dir_key(dir_of(sym), false);                  // EDGE REPEAT: let go
        break;
    }
    case SDL_MOUSEBUTTONDOWN: put(type, 0, 0); break;
    // A raw joystick event. SDL raises one beside every controller event of a pad it has open as a game controller; for
    // such a pad the controller event is the one read, so its raw events stay out of the ring (B9; known_pad, and the
    // drain still asks SDL for any that come before the pad's first controller event). A joystick that is no game
    // controller, which the game cannot read, only stops speech.
    case SDL_JOYBUTTONDOWN: if (!known_pad(*(int *)(b + 8))) put(type, b[12], 0, *(int *)(b + 8)); break;              // button, -, the joystick
    case SDL_JOYHATMOTION: if (b[13] && !known_pad(*(int *)(b + 8))) put(type, b[13], 0, *(int *)(b + 8)); break;     // a d-pad direction pressed, -, the joystick
    case SDL_JOYAXISMOTION: if (!known_pad(*(int *)(b + 8))) raw_axis(b[12], *(short *)(b + 16), *(int *)(b + 8)); break;   // axis, value, the joystick: at its marks only
    case SDL_CONTROLLERBUTTONDOWN:                                                  // button
        note_pad(*(int *)(b + 8));
        if (b[12] >= 11 && b[12] <= 14) hooks_dir_key(b[12] - 11, true);           // EDGE REPEAT: the d-pad (up, down, left, right)
        put(type, b[12], 0); break;
    case SDL_CONTROLLERBUTTONUP:
        note_pad(*(int *)(b + 8));
        if (b[12] >= 11 && b[12] <= 14) hooks_dir_key(b[12] - 11, false);
        break;
    case SDL_CONTROLLERAXISMOTION:                                                  // axis, value
        note_pad(*(int *)(b + 8));
        if (b[12] == 0 || b[12] == 1) stick_dir(b[12], *(short *)(b + 16));         // EDGE REPEAT: the left stick's directions
        pad_axis(b[12], *(short *)(b + 16));                                        // into the ring at the drain's marks only; the right stick kept aside (B9)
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
    *(void **)&sdl_peep = GetProcAddress(g.real, "SDL_PeepEvents");
    if (!sdl_peep) log_line("FAULT", "SDL_PeepEvents not found: a press is read the moment SDL queues it (the doubled line on a move can come back)");
    if (!sdl_add_watch) return false;
    sdl_add_watch(watch, 0);
    return true;
}

// the seed key (owner ruling, Q7-KEYS): the text goes to the system clipboard through SDL's own call, on the game's
// thread (the pump), as UTF-8; false when SDL has no such call or refuses
bool keys_set_clipboard(const char *utf8) { return sdl_set_clip && sdl_set_clip(utf8) == 0; }

// KEYS AS TYPED (the 2026-12-05 review, B8). SDL names a key by the character it types alone, so on a German keyboard
// the key that types "[" with AltGr is "8", and a binding of "[" matched no key at all. For each binding of one
// character other than a letter or digit, and with no modifiers named, Windows says where the player's keyboard
// layout puts that character (VkKeyScanExW); when it takes Shift or AltGr, the binding also fires on that key with
// exactly that, the key named as SDL names it (its unshifted character, as SDL 2.0.12 builds its own key map; the
// number row is always its digits). Looked up again whenever the game's thread changes layout. Letters and digits are
// left as they are (a French keyboard types digits with Shift, and SDL already names the number row by its digits).
static HKL lay_hkl; static bool lay_done;
static int sdl_key_of_vk(int vk, HKL h)
{
    if (vk >= '0' && vk <= '9') return vk;                        // the number row: SDL keeps its digits on every layout
    if (vk >= 'A' && vk <= 'Z') return vk + 32;
    if (vk >= VK_NUMPAD0 && vk <= VK_DIVIDE) return 0;            // the numpad: SDL names those keys apart
    int c = (int)(MapVirtualKeyExW((UINT)vk, MAPVK_VK_TO_CHAR, h) & 0x7FFF);
    return c > 0x20 ? fold(c) : 0;
}
static void layout_refresh()
{
    HKL h = GetKeyboardLayout(0);
    if (lay_done && h == lay_hkl) return;
    lay_hkl = h; lay_done = true;
    for (auto &b : binds) {
        b.lay_sym = 0; b.lay_mods = 0;
        int c = b.sym;
        if (b.mods || c <= 0x20 || c == 127 || c > 0xFFFF || (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z')) continue;
        SHORT r = VkKeyScanExW((WCHAR)c, h);
        if (r == -1) continue;                                    // the layout has no such character
        int vk = r & 0xFF, st = (r >> 8) & 0xFF;
        if (vk == 0xFF || st == 0 || (st & ~7)) continue;          // typed alone (the usual match), or with a state the mod does not follow
        if ((st & 6) && (st & 6) != 6) continue;                   // Ctrl or Alt alone types no character; AltGr is both
        int k = sdl_key_of_vk(vk, h);
        if (!k) continue;
        b.lay_sym = k; b.lay_mods = ((st & 1) ? KMOD_S : 0) | ((st & 6) == 6 ? KMOD_G : 0);
    }
}

void keys_drain(KeyDrain &out, bool text_entry_active)
{
    static bool ls_out[2], trig_down[2], rs_out, raw_out[8];   // pushed: the left stick's two axes, the triggers, the right stick, a raw joystick's axes
    out.any_input = false; out.cancel = false; out.focus_lost = false; out.look = false;
    auto pad = [&](int i) { if (!text_entry_active && pad_binds[i].action) out.actions.push_back(pad_binds[i].action); };   // a pad input's action, if it has one
    // the modifiers SDL held that Windows did not (B3): logged, a few times a session, so a player's log shows it
    if (long md = InterlockedExchange(&mods_dropped, 0)) {
        static int n;
        if (n++ < 20) log_line("keys", "SDL said %s%s%s%sheld on a key press and Windows did not: not counted", (md & 1) ? "Ctrl " : "", (md & 2) ? "Shift " : "", (md & 4) ? "Alt " : "", (md & 8) ? "the Windows key " : "");
    }
    // a direction the game asked about while its press still waited in SDL's queue (B2, keys_dir_pending): the read was
    // left for the frame in which the game has the press; noted so a play log shows where the doubled line would have come
    if (long dw = InterlockedExchange(&dir_waited, 0)) {
        static const char *nm[4] = { "up", "down", "left", "right" };
        std::string s; for (int d = 0; d < 4; d++) if (dw & (1L << d)) { if (!s.empty()) s += " "; s += nm[d]; }
        static int n;
        if (n++ < 20) log_line("keys", "frame %ld: the game asked for %s while the press still waited in SDL's queue; read on a later question", g.frames, s.c_str());
    }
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
            if (text_entry_active && (e.c & PANEL_KEPT)) InterlockedAnd(&panel_kept, ~(5L << panel_dir_of(sym)));   // no step in a text field, so the hold keeps nothing either
            if (e.b || text_entry_active) continue;                               // a held key repeating is no new command
            if (e.c & 0x0C00) continue;                                           // with the Windows key held: the system's
            // the panel review on Ctrl and the arrows: a press the watch marked, which the hold keeps from the game
            if (e.c & PANEL_KEPT) { out.actions.push_back(ACT_READER_KEY + (panel_dir_of(sym) == 0 ? '<' : '>')); continue; }
            // the modifiers as the watch confirmed them with Windows (key_mods); AltGr is none of them
            int held = ((e.c & 0x00C0) ? KMOD_C : 0) | ((e.c & 0x0003) ? KMOD_S : 0) | ((e.c & 0x0300) ? KMOD_A : 0);
            if (branch_keys && !held && branch_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + branch_key_of(sym)); continue; }   // the branch mode's own keys
            if (held == KMOD_C && (e.c & CTRL_DOWN) && walk_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + walk_key_of(sym)); continue; }   // the map walk: Ctrl and an arrow or Enter (the pump hands it on only while the hold kept it from the game)
            // the table at the top of this file: first a character the layout types with Shift or AltGr, on exactly
            // that (KEYS AS TYPED); then the key with exactly its modifiers
            int fs = fold(sym), typed = held | ((e.c & ALTGR_HELD) ? KMOD_G : 0); bool fired = false;
            if (typed & (KMOD_S | KMOD_G)) { layout_refresh(); for (auto &bd : binds) if (bd.lay_sym && bd.lay_sym == fs && bd.lay_mods == typed) { out.actions.push_back(bd.action); fired = true; break; } }
            if (!fired) for (auto &bd : binds) if (bd.sym == fs && bd.mods == held) { out.actions.push_back(bd.action); break; }
        } else if (e.type == SDL_CONTROLLERBUTTONDOWN) {
            // THE GAMEPAD's buttons (the table pad_binds at the top): the two stick clicks, on press. While a text
            // field is open the pad does nothing of the mod's, like the keyboard's mod keys; a press still stops speech.
            out.any_input = true;
            if (e.a == 1) out.cancel = true;                                      // the pad's B: the game's cancel
            if (text_entry_active) continue;
            if (branch_keys && branch_pad_of(e.a)) out.actions.push_back(ACT_READER_KEY + branch_pad_of(e.a));   // the branch mode's own keys on the pad: d-pad, A, B
            else if (e.a == 7 || e.a == 8) pad(e.a == 7 ? PAD_LEFT_CLICK : PAD_RIGHT_CLICK);
        } else if (e.type == SDL_CONTROLLERAXISMOTION) {
            // (only at the marks below: the watch puts no other axis event in the ring, and the right stick none, B9)
            int axis = e.a, v = e.b;
            if (axis == 4 || axis == 5) {                                         // a trigger: past half way is a press; it presses again after it is let go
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
            // controller, which the game cannot read, only stops speech, as any press does. (The watch leaves a pad's
            // raw events out of the ring once the pad has sent a controller event, B9; this check catches the rest.)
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
    // read at the furthest point the frame saw. (The watch keeps the stick's position and that furthest point since
    // the last drain, pad_axis; taken here and the point started again.)
    EnterCriticalSection(&ring_cs);
    bool moved = rs_moved; int sx = rs_x, sy = rs_y, peak_x = rs_peak_x, peak_y = rs_peak_y;
    rs_moved = false; rs_peak = 0;
    LeaveCriticalSection(&ring_cs);
    if (moved) {
        int m = mag(sx, sy);
        if (!rs_out) {
            int x = m > PAD_HALF ? sx : peak_x, y = m > PAD_HALF ? sy : peak_y;
            if (mag(x, y) > PAD_HALF) {
                int ax = x < 0 ? -x : x, ay = y < 0 ? -y : y;
                int i = ay >= ax ? (y < 0 ? PAD_RIGHT_UP : PAD_RIGHT_DOWN) : (x < 0 ? PAD_RIGHT_LEFT : PAD_RIGHT_RIGHT);
                rs_out = true; out.any_input = true; pad(i);
            }
        }
        if (rs_out && m < PAD_QUARTER) rs_out = false;
    }
}

