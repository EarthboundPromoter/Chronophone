// keys.cpp - player input, as a listener on SDL's own event watch (SDL is inside the game's lime.ndll, which
// exports it). Keyboard, gamepad and mouse presses are seen above the device, as the game receives them. The
// listener writes the event into a small ring; the pump drains it once per frame: any press stops speech, and a
// mod key becomes an action. Nothing is withheld from the game but the gamepad's right stick (THE GAMEPAD,
// below), and every press while the settings menu is open (THE SETTINGS MENU'S HOLD ON INPUT, 2026-12-07), so the
// mod's keys are keys the game does not read. A direction or page key held down repeats by itself;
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
// one line, and on the mission map T says the party's next steps with their course (2026-12-06); 1 to 6 a quick
// check of the allies in battle (the hero faces on the mission map), Ctrl+1 to Ctrl+6 of the enemies, on both sides
// 1 to 3 the front row and 4 to 6 the back row, each top to bottom (owner, 2026-12-06; the enemies had gone across
// the screen, their back row first); E Encyclopedias and P Particles wherever the game draws that counter; Ctrl+C on
// the map reads the seed and copies it; F2 to F4 the dialogue history; Home, End, Ctrl+Home, Ctrl+End the selection's
// panel, and with the setting panel_ctrl_arrows Ctrl+Up and Ctrl+Down as Home and End (THE PANEL REVIEW ON CTRL AND
// THE ARROWS, at keys_panel_kept). THE MAP WALK (owner design, 2026-12-02): on the mission map, Ctrl with the arrows walks the node graph and
// Ctrl+Enter puts the game's cursor on the walk's node (walk_key_of below: the game's own arrows and Enter, so not
// in the table). With the settings map_cursor or map_no_wrap, the plain arrows on the mission map can be kept from the
// game for the readers to move the game's cursor themselves (THE MAP CURSOR, at keys_map_kept; no new key). The
// keyboard's M toggle for the branch mode was taken out; a settings file that still names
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
    { "key_turn_order",        ACT_READER_KEY + 't', "t",  0, "battle: the next entry of the turn order: the unit, its turn bar percent and its place (the first press after a turn starts reads the top); mission map: the party's next steps, each with its course while there are marks" },
    { "key_turn_order_previous", ACT_READER_KEY + 'T', "shift+t", 0, "battle: the entry of the turn order before" },
    { "key_turn_order_line",   ACT_READER_KEY + 'O', "ctrl+shift+t", 0, "battle: the whole turn order in one line, the names in sequence" },
    { "key_quick_1",           ACT_READER_KEY + 'A', "1",  0, "battle: your place 1, the front row's top, at a glance (name, then \"front\" or \"back\", HP, MP, states, summon, counter, effects); mission map: the hero in place 1" },
    { "key_quick_2",           ACT_READER_KEY + 'B', "2",  0, "battle: your place 2, the front row's middle; mission map: the hero in place 2" },
    { "key_quick_3",           ACT_READER_KEY + 'C', "3",  0, "battle: your place 3, the front row's bottom; mission map: the hero in place 3" },
    { "key_quick_4",           ACT_READER_KEY + 'D', "4",  0, "battle: your place 4, the back row's top; mission map: the hero in place 4" },
    { "key_quick_5",           ACT_READER_KEY + 'E', "5",  0, "battle: your place 5, the back row's middle; mission map: the hero in place 5" },
    { "key_quick_6",           ACT_READER_KEY + 'F', "6",  0, "battle: your place 6, the back row's bottom; mission map: the hero in place 6" },
    { "key_quick_enemy_1",     ACT_READER_KEY + 'G', "ctrl+1", 0, "battle: enemy place 1, their front row's top, at a glance" },
    { "key_quick_enemy_2",     ACT_READER_KEY + 'H', "ctrl+2", 0, "battle: enemy place 2, their front row's middle" },
    { "key_quick_enemy_3",     ACT_READER_KEY + 'I', "ctrl+3", 0, "battle: enemy place 3, their front row's bottom" },
    { "key_quick_enemy_4",     ACT_READER_KEY + 'J', "ctrl+4", 0, "battle: enemy place 4, their back row's top" },
    { "key_quick_enemy_5",     ACT_READER_KEY + 'K', "ctrl+5", 0, "battle: enemy place 5, their back row's middle" },
    { "key_quick_enemy_6",     ACT_READER_KEY + 'L', "ctrl+6", 0, "battle: enemy place 6, their back row's bottom" },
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
    // (2026-12-06, owner) the internal letter is x: L is already key_quick_enemy_6's, and k, j, h and l are the map
    // cursor's kept arrows (THE MAP CURSOR below; batch 2's merge moved this key off k, which the pump took for a kept Up)
    { "key_skill_points",      ACT_READER_KEY + 'x', "l",  0, "skill points: on a mission, each hero of the party with points and how many; in town, on All Heroes, the class of every hero with points" },
    // (2026-12-08, owner, item 61: "x will be the description key") the internal letter is d (x is key_skill_points').
    // X was free: the game reads no letter but W, A, S and D (KEY_INVENTORY.md section 3), and the mod's last use of X,
    // the map cursor of versions up to 0.8.2, was retired on 2026-12-02.
    { "key_describe",          ACT_READER_KEY + 'd', "x",  0, "what the selected unit looks like: the hero on All Heroes, a mission setup card, the party menu, the status, Skills and Relics screens; in battle the target, the battle status screen's unit, the unit of the panel line or quick check just read, or the hero whose turn it is" },
    // (2026-12-07, owner) the settings menu (settings_menu.cpp). Its action is ACT_SETTINGS, the library's, not a reader
    // letter (O is already key_turn_order_line's). Neither the game nor the mod had a use for Ctrl+O.
    { "key_settings",          ACT_SETTINGS,         "ctrl+o", 0, "anywhere: open or close Chronophone settings" },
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

// THE MAP CURSOR (owner, 2026-12-06, items 14 and 28; the settings map_cursor and map_no_wrap, both 0 by default,
// when nothing here ever marks a press). On every frame in which the mission map has the input, the readers say which
// plain arrows the mod is to move the game's cursor for (map.hx, tba_mcDirs; the pump hands the answer here,
// keys_map_dirs): all four under map_cursor 1 and 2; with map_no_wrap alone, Up at the top of the cursor's column and
// Down at its bottom; none otherwise. The listener marks a press as the map cursor's when SDL queues it: an arrow key
// itself (not W A S D, the d-pad or the stick), a fresh press, with no Ctrl (Ctrl and the arrows are the map walk's), Alt
// or Windows key held as Windows confirms them (Shift and AltGr are no matter), in one of those directions, while the
// walk's lease or its tail is fresh (hold_armed). From that press until that arrow is let go the hold answers the map's
// own question for that direction "not pressed" (keys_map_kept; hooks.cpp), and the drain hands the press to the readers
// as its letter: "k" up, "j" down, "h" left, "l" right. The pump passes it on only when the hold did keep it from the
// map's reading of it (hooks_take_map_held), so the readers act exactly when the game would have. A mark ends when the
// game has had the arrow's release (THE GAME'S OWN MOMENTS, below), when Windows says the arrow is up and a whole frame
// then passes without SDL's release, when the window loses the keyboard, and when a lease begins or is taken over
// (hold_begin).
// THE GAME'S OWN MOMENTS (2026-12-07, the batch 2 review's findings 2 and 3). The listener sees a press when SDL queues
// it, but the game has it only when lime takes it from SDL's queue, and lime runs a whole frame for each frame timer it
// takes from that queue: a press queued behind the timer still waits while that frame's map asks its question (THE
// DOUBLED LINE, below, is the same gap). So:
//   - the press is the game's to read only once it no longer waits in SDL's queue. The hold keeps the map's question
//     from it all along (the game could not have seen it anyway), but notes it as read (keys_map_read, and so map_held
//     in hooks.cpp) only at the first question after it has left the queue: the frame in which the map really reads
//     it. The drain's letter for a press still waiting is kept by the pump until that frame (pump.cpp), so a press
//     posted or queued after the frame's question is neither dropped nor swallowed;
//   - SDL's release ends the mark only once it too has left the queue: until then the game still holds the arrow down
//     (a short tap whose press and release came in one stretch of the queue, or during a slow frame, was read at its
//     press as the game reads it, never twice);
//   - Windows' "up" (a release SDL lost) is believed only after a whole frame without SDL's release, as the panel review's
//     mark does (panel_up_frame): Windows says up the moment the key is let go, while SDL's release reaches the listener
//     only at the next pump, and in between the map's question would have gone to the game and moved the cursor by the
//     game's own rule, or a second time.
// Frames and the game's own queue, never time. A press the game reads with no question kept from it (a menu came in front,
// the lease ended) is left to the game: the pump drops its letter and the press counts as read.
static volatile long map_dirs;                 // the readers' answer for this frame: bits 1 up, 2 down, 4 left, 8 right
static volatile long map_kept;                 // bits 1 << d, real presses (Windows must agree the arrow is down); bits 16 << d the same posted by the dev harness, which Windows never sees
static volatile long map_unread[4];            // marked presses of each arrow not yet read by the game (no question since they left SDL's queue) nor left to it, oldest first
static volatile long map_released;             // bits 1 << d: SDL has queued the marked arrow's release; the mark ends once the game has had it
static volatile long map_up_frame[4];          // the frame in which Windows first said the marked arrow was up, 0 while it is down
#define MAP_KEPT 0x80000                       // in a key press's modifiers (the ring's c): the press is the map cursor's, kept from the game by the hold
static const char map_letters[4] = { 'k', 'j', 'h', 'l' };
static const int map_syms[4] = { 0x40000052, 0x40000051, 0x40000050, 0x4000004F };   // the Up, Down, Left and Right arrows, as SDL names them
static int map_dir_of(int sym) { switch (sym) { case 0x40000052: return 0; case 0x40000051: return 1; case 0x40000050: return 2; case 0x4000004F: return 3; } return -1; }   // the four arrow keys only
static int key_queued(unsigned type, int sym);    // (below, beside dir_waiting)
static void map_end(int d)
{
    InterlockedAnd(&map_kept, ~(17L << d)); InterlockedExchange(&map_unread[d], 0); InterlockedAnd(&map_released, ~(1L << d)); map_up_frame[d] = 0;
}
static void map_unread_less(int d) { long n; do { n = map_unread[d]; if (n <= 0) return; } while (InterlockedCompareExchange(&map_unread[d], n - 1, n) != n); }
void keys_map_dirs(long dirs) { InterlockedExchange(&map_dirs, dirs & 15); }
bool keys_map_kept(int d)
{
    if (d < 0 || d > 3) return false;
    long k = map_kept;
    if (!(k & (17L << d))) return false;
    if (map_released & (1L << d)) {                          // SDL has queued the release: for the game the arrow is down until lime takes it
        if (key_queued(SDL_KEYUP, map_syms[d]) > 0) return true;
        map_end(d); return false;
    }
    if (k & (16L << d)) return true;                          // posted by the dev harness: Windows never sees it
    static const int vk[4] = { VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT };
    if (win_down(vk[d])) { map_up_frame[d] = 0; return true; }
    long f = g.frames, seen = map_up_frame[d];
    if (!seen) { map_up_frame[d] = f ? f : 1; return true; } // Windows says up first on every ordinary release: keep holding until SDL's release comes
    if (f - seen < 2) return true;
    map_end(d); return false;                                 // a whole frame on and still no release from SDL: it was lost
}
// The presses of an arrow reach the game in the order SDL queued them, so of the unread ones, the oldest has left the
// queue exactly when fewer of them are still queued than are unread.
// The oldest unread marked press of d still waits in SDL's queue, so the game has not had it: the pump keeps its letter.
bool keys_map_waiting(int d)
{
    if (d < 0 || d > 3 || !(map_kept & (17L << d))) return false;
    long n = map_unread[d];
    return n > 0 && key_queued(SDL_KEYDOWN, map_syms[d]) >= n;
}
// the hold, at a question of the map's for d with the mark live: true when the oldest unread press has left SDL's queue
// (the game's reading of it, which the hold keeps from the game); that press counts as read from then on
bool keys_map_read(int d)
{
    if (d < 0 || d > 3) return false;
    long n = map_unread[d];
    if (n <= 0 || key_queued(SDL_KEYDOWN, map_syms[d]) >= n) return false;   // none unread, or all still behind the frame the game is running
    map_unread_less(d); return true;
}
void keys_map_settle(int d) { if (d >= 0 && d < 4) map_unread_less(d); }   // the pump: the oldest press was left to the game
void keys_map_forget() { InterlockedExchange(&map_kept, 0); InterlockedExchange(&map_released, 0); for (int d = 0; d < 4; d++) { InterlockedExchange(&map_unread[d], 0); map_up_frame[d] = 0; } }

// THE SETTINGS MENU'S HOLD ON INPUT (owner, 2026-12-07: while the menu is open the game gets no keys). The hold in
// hooks.cpp answers only the game's input questions (up, down, select, cancel and the rest), and the game also reads
// Tab, F1, the page keys and the like by itself, so the menu keeps input from the game where SDL hands it over: the
// listener sees each event before SDL queues it for the game, and while the menu's hold is live it turns every key press
// (a held key's repeats included), typed text, gamepad button press, and mouse press, wheel turn and motion into
// SDL_KEYMAPCHANGED, an event with nothing in it that SDL itself sends when the keyboard layout changes and that the game
// passes over. The ring still gets the real event first, so the drain hands it to the menu. A gamepad's sticks and
// triggers go on at the centre, as the right stick always does. Releases (keys, buttons, the mouse) go to the game
// unchanged, so a key held down when the menu opened is let go for the game too, and a release the game never saw
// pressed does nothing there. Nothing is ever sent to the game. The hold is live only while the pump has renewed it in
// this frame or the one before (keys_menu_renew; the game's frame count, no clock): if the mod's update stops, the
// game has its input back two frames later. While it holds, a press marks nothing for the edge repeat, the panel review
// or the map cursor.
#define SDL_KEYMAPCHANGED 0x304
static volatile long menu_on;                  // the settings menu is open (the pump's word, keys_menu)
static volatile long menu_frame;               // the frame in which the pump last renewed the menu's hold
static volatile long menu_blocked;             // how many input events the hold has kept from the game since the start
void keys_menu(bool on) { menu_frame = g.frames; InterlockedExchange(&menu_on, on ? 1 : 0); }
void keys_menu_renew() { menu_frame = g.frames; }
long keys_menu_blocked() { return menu_blocked; }
static bool menu_live() { return menu_on && g.frames - menu_frame <= 1; }
static void menu_block(void *ev) { *(unsigned *)ev = SDL_KEYMAPCHANGED; InterlockedIncrement(&menu_blocked); }
// the menu's keys (settings_menu_key): the plain arrows, Enter and Escape, and Ctrl+Up and Ctrl+Down for its panel,
// whatever panel_ctrl_arrows says; 0 for any other key
static int menu_key_of(int sym, int held)
{
    if (!held) switch (sym) {
        case 0x40000052: return 'u';
        case 0x40000051: return 'd';
        case 0x40000050: return 'l';
        case 0x4000004F: return 'r';
        case 13: case 0x40000058: return 'e';              // Enter, the keypad's Enter
        case 27: return 'x';
    }
    if (held == KMOD_C && (sym == 0x40000052 || sym == 0x40000051)) return sym == 0x40000052 ? '<' : '>';
    return 0;
}
// the gamepad in the menu: the d-pad, A and B as the arrows, Enter and Escape (as the branch mode reads them)
static int menu_pad_of(int button)
{
    switch (button) { case 11: return 'u'; case 12: return 'd'; case 13: return 'l'; case 14: return 'r'; case 0: return 'e'; case 1: return 'x'; }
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
// THE DOUBLED BUTTON (polish review 2026-12-10, item 20): every fresh direction press the watch sees, counted (keys_dir_presses, below)
static volatile long dir_presses;
static void dir_press(int d) { InterlockedIncrement(&dir_presses); hooks_dir_key(d, true); }
// the left stick as the game's digital directions: each axis pushed past half way is a direction pressed, back near
// the centre it is let go (the game's own digital stick turns at half way)
static void stick_dir(int axis, int v)
{
    static int side[2];
    int s = v > PAD_HALF ? 1 : (v < -PAD_HALF ? -1 : (side[axis] && v < PAD_QUARTER && v > -PAD_QUARTER ? 0 : side[axis]));
    if (s == side[axis]) return;
    if (side[axis]) hooks_dir_key(axis ? (side[axis] < 0 ? 0 : 1) : (side[axis] < 0 ? 2 : 3), false);
    if (s) dir_press(axis ? (s < 0 ? 0 : 1) : (s < 0 ? 2 : 3));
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
// THE GAME'S OWN MOMENTS for the map cursor (above): how many events of this type for this key are still in SDL's queue,
// not yet the game's? SDL_KEYDOWN counts only the presses the map cursor could have marked: fresh (not a held key's
// repeats) and with no Ctrl, Alt or Windows key in SDL's own modifiers (a Ctrl and arrow is the walk's); SDL_KEYUP any
// release. Only peeks, as dir_waiting does; a full buffer counts as everything still waiting. With no SDL_PeepEvents nothing
// ever counts as waiting (a mark then ends at SDL's release and its press is read at the first question, as before
// 2026-12-07).
static int key_queued(unsigned type, int sym)
{
    if (!sdl_peep) return 0;
    unsigned char q[24][56];
    int n = sdl_peep(q, 24, 1 /* SDL_PEEKEVENT */, type, type);
    if (n >= 24) return 1 << 20;
    int c = 0;
    for (int i = 0; i < n; i++) if (*(int *)(q[i] + 20) == sym && (type != SDL_KEYDOWN || (!q[i][13] && !(*(unsigned short *)(q[i] + 24) & 0x0FC0)))) c++;
    return c;
}
bool keys_dir_pending(int d)
{
    if (!sdl_peep || d < 0 || d > 3) return false;
    if (!dir_waiting(d)) return false;
    InterlockedOr(&dir_waited, 1L << d);
    return true;
}
// THE DOUBLED BUTTON (polish review 2026-12-10, item 20). The game can read one press twice: on mission setup
// PartySelectState.update reads Up or Down on the hero cards with a plain just-pressed question and hands the focus
// to a button, and on the next frame the button's Chrome.update asks the repeat-delay form, which has no delay entry
// for the held key yet and so answers as for a fresh press (2026-12-08 202251 seq 17632 to 17634: "Continue. Move on
// to select reserves." then a bare "Continue" one frame later, cutting off the help). The readers' edge repeat took
// that second answer for a press at the list's end. So the watch counts every fresh direction press (dir_press: an
// arrow or W A S D key down, not a held key's repeat; the d-pad; the left stick past half way), and the pump hands the
// count to the readers each frame (tba_navPress): a selection is said again only when the count has moved since a
// selection's line was last said (core.hx, tba_navRead). Key and d-pad presses still waiting in SDL's queue are not
// yet the game's and are left out (only peeked, as dir_waiting does), so a press queued behind the frame the game is
// running counts in the frame the game reads it; the stick's pushes count when SDL queues them. Tied to the presses
// themselves; no time is measured.
long keys_dir_presses()
{
    long n = dir_presses;
    if (sdl_peep) {
        unsigned char q[24][56];
        int k = sdl_peep(q, 24, 1 /* SDL_PEEKEVENT */, SDL_KEYDOWN, SDL_KEYDOWN);
        for (int i = 0; i < k && i < 24; i++) if (!q[i][13] && dir_of(*(int *)(q[i] + 20)) >= 0) n--;
        k = sdl_peep(q, 24, 1, SDL_CONTROLLERBUTTONDOWN, SDL_CONTROLLERBUTTONDOWN);
        for (int i = 0; i < k && i < 24; i++) if (q[i][12] >= 11 && q[i][12] <= 14) n--;
    }
    return n;
}



// SDL calls this for every event it is about to queue, on the thread that raises it, with the very event it then
// queues. It notes the event in the ring, and changes one thing only: a game controller's right stick (axes 2 and
// 3) goes on to the queue, and so to the game, at the centre (THE RIGHT STICK IS TAKEN FROM THE GAME, at the top).
// (2026-12-07) And while the settings menu is open, the presses it keeps from the game (THE SETTINGS MENU'S HOLD ON
// INPUT, above). (2026-12-14) And, in the dev build's harness launches only, every real input event.
static int watch(void *, void *ev)
{
    unsigned type = *(unsigned *)ev; unsigned char *b = (unsigned char *)ev;
    switch (type) {
    case SDL_WINDOWEVENT: if (b[12] == 13) { InterlockedExchange(&ctrl_keys, 0); keys_panel_forget(); keys_map_forget(); put(type, 13, 0); } break;   // the window lost the keyboard: the branch mode ends, no Ctrl is held, no arrow is the panel review's or the map cursor's
    case SDL_KEYDOWN: {
        int sym = *(int *)(b + 20);
        bool posted = posting_tid != 0 && posting_tid == GetCurrentThreadId();   // the dev harness's own key, posted through SDL's queue, which Windows never sees
        if (sym == 0x400000E0) { if (posted) InterlockedOr(&ctrl_keys, 4); else if (!win_down(VK_RMENU)) InterlockedOr(&ctrl_keys, 1); }   // the left Ctrl, unless it is AltGr's (it comes with the right Alt down)
        else if (sym == 0x400000E4) InterlockedOr(&ctrl_keys, posted ? 8 : 2);
        bool mn = menu_live();                                                    // THE SETTINGS MENU'S HOLD ON INPUT: the press is the menu's alone, kept from the game below
        if (!mn && !b[13] && dir_of(sym) >= 0) dir_press(dir_of(sym));            // EDGE REPEAT: a direction pressed (its own repeats are not), counted
        unsigned km = key_mods(*(unsigned short *)(b + 24), posted); bool cd = keys_ctrl_down();
        // THE PANEL REVIEW ON CTRL AND THE ARROWS: a fresh Up or Down with exactly Ctrl, under the panel lease, is the mod's until let go
        int pd = panel_dir_of(sym);
        bool pk = !mn && pd >= 0 && !b[13] && cd && (km & 0x00C0) && !(km & (0x0F03u | ALTGR_HELD)) && hold_panel_live();
        if (pk) { InterlockedOr(&panel_kept, (posted ? 4L : 1L) << pd); panel_up_frame[pd] = 0; }
        // THE MAP CURSOR: a fresh plain arrow (no Ctrl, Alt or Windows key) in a direction the readers asked for, while the walk's lease or its tail is fresh
        int md = map_dir_of(sym);
        bool mk = !mn && md >= 0 && !b[13] && !cd && !(km & 0x0FC0u) && (map_dirs & (1L << md)) && hold_armed();
        if (mk) { InterlockedOr(&map_kept, (posted ? 16L : 1L) << md); InterlockedIncrement(&map_unread[md]); InterlockedAnd(&map_released, ~(1L << md)); map_up_frame[md] = 0; }   // a new press: one more unread, and its own release still to come
        put(type, sym, b[13], (int)km | (cd ? CTRL_DOWN : 0) | (pk ? PANEL_KEPT : 0) | (mk ? MAP_KEPT : 0));   // keycode, repeat flag, modifiers held as Windows confirms them (and whether a Ctrl key is down, and whether the press is the panel review's or the map cursor's)
        if (mn) menu_block(ev);
        break;
    }
    case SDL_KEYUP: {
        int sym = *(int *)(b + 20);
        if (sym == 0x400000E0) InterlockedAnd(&ctrl_keys, ~5L); else if (sym == 0x400000E4) InterlockedAnd(&ctrl_keys, ~10L);
        if (panel_dir_of(sym) >= 0) { InterlockedAnd(&panel_kept, ~(5L << panel_dir_of(sym))); panel_up_frame[panel_dir_of(sym)] = 0; }   // the panel review's arrow let go: the game has that direction back
        if (map_dir_of(sym) >= 0 && (map_kept & (17L << map_dir_of(sym)))) InterlockedOr(&map_released, 1L << map_dir_of(sym));   // the map cursor's arrow let go: the game has that direction back once lime has taken this release (keys_map_kept)
        if (dir_of(sym) >= 0) hooks_dir_key(dir_of(sym), false);                  // EDGE REPEAT: let go
        break;
    }
    case SDL_MOUSEBUTTONDOWN: put(type, 0, 0); if (menu_live()) menu_block(ev); break;
    case 0x302: case 0x303: case 0x400: case 0x403: if (menu_live()) menu_block(ev); break;   // typed text (SDL_TEXTEDITING, SDL_TEXTINPUT), the mouse's motion and wheel: the game's alone, unless the settings menu holds input
    // A raw joystick event. SDL raises one beside every controller event of a pad it has open as a game controller; for
    // such a pad the controller event is the one read, so its raw events stay out of the ring (B9; known_pad, and the
    // drain still asks SDL for any that come before the pad's first controller event). A joystick that is no game
    // controller, which the game cannot read, only stops speech.
    case SDL_JOYBUTTONDOWN: if (!known_pad(*(int *)(b + 8))) put(type, b[12], 0, *(int *)(b + 8)); break;              // button, -, the joystick
    case SDL_JOYHATMOTION: if (b[13] && !known_pad(*(int *)(b + 8))) put(type, b[13], 0, *(int *)(b + 8)); break;     // a d-pad direction pressed, -, the joystick
    case SDL_JOYAXISMOTION: if (!known_pad(*(int *)(b + 8))) raw_axis(b[12], *(short *)(b + 16), *(int *)(b + 8)); break;   // axis, value, the joystick: at its marks only
    case SDL_CONTROLLERBUTTONDOWN: {                                                // button
        note_pad(*(int *)(b + 8));
        bool mn = menu_live();
        if (!mn && b[12] >= 11 && b[12] <= 14) dir_press(b[12] - 11);              // EDGE REPEAT: the d-pad (up, down, left, right), counted
        put(type, b[12], 0);
        if (mn) menu_block(ev);                                                     // the settings menu's: kept from the game
        break;
    }
    case SDL_CONTROLLERBUTTONUP:
        note_pad(*(int *)(b + 8));
        if (b[12] >= 11 && b[12] <= 14) hooks_dir_key(b[12] - 11, false);
        break;
    case SDL_CONTROLLERAXISMOTION: {                                                // axis, value
        note_pad(*(int *)(b + 8));
        short v = *(short *)(b + 16);
        if (menu_live()) { if (v) InterlockedIncrement(&menu_blocked); *(short *)(b + 16) = 0; }   // the settings menu holds input: every stick and trigger at the centre for the game
        if (b[12] == 0 || b[12] == 1) stick_dir(b[12], *(short *)(b + 16));         // EDGE REPEAT: the left stick's directions, as the game gets them
        pad_axis(b[12], v);                                                         // into the ring at the drain's marks only; the right stick kept aside (B9)
        if (b[12] == 2 || b[12] == 3) *(short *)(b + 16) = 0;                      // the right stick: the mod's; the game gets the centre
        break;
    }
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

// the table at the top of this file: the action of a key pressed with exactly these modifiers (and AltGr or not), 0 for
// none: first a character the layout types with Shift or AltGr, on exactly that (KEYS AS TYPED); then the key with
// exactly its modifiers
static int bound_action(int sym, int held, bool altgr)
{
    int fs = fold(sym), typed = held | (altgr ? KMOD_G : 0);
    if (typed & (KMOD_S | KMOD_G)) { layout_refresh(); for (auto &bd : binds) if (bd.lay_sym && bd.lay_sym == fs && bd.lay_mods == typed) return bd.action; }
    for (auto &bd : binds) if (bd.sym == fs && bd.mods == held) return bd.action;
    return 0;
}

void keys_drain(KeyDrain &out, bool text_entry_active)
{
    static bool ls_out[2], trig_down[2], rs_out, raw_out[8];   // pushed: the left stick's two axes, the triggers, the right stick, a raw joystick's axes
    out.any_input = false; out.cancel = false; out.focus_lost = false; out.look = false;
    bool menu = menu_on != 0;                                   // the settings menu is open: every key is the menu's (THE SETTINGS MENU'S HOLD ON INPUT)
    // a pad input's action, if it has one; in the settings menu only the panel's steps (the menu's panel) and the repeat
    auto pad = [&](int i) {
        int a = pad_binds[i].action;
        if (text_entry_active || !a) return;
        if (menu) { if (a == ACT_READER_KEY + '<' || a == ACT_READER_KEY + '>') a = ACT_MENU + (a - ACT_READER_KEY); else if (a != ACT_REPEAT) return; }
        out.actions.push_back(a);
    };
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
            if (menu && e.b) continue;                                            // the settings menu: a held key's repeats do nothing at all (and leave its line to finish)
            out.any_input = true; out.syms.push_back(sym);
            if (sym == 27 && !e.b) out.cancel = true;                             // Escape: the game's cancel (the readers say where a cancel moved the cursor)
            if (text_entry_active && (e.c & PANEL_KEPT)) InterlockedAnd(&panel_kept, ~(5L << panel_dir_of(sym)));   // no step in a text field, so the hold keeps nothing either
            if (text_entry_active && (e.c & MAP_KEPT)) map_end(map_dir_of(sym));                                  // the same for the map cursor
            if (e.b || text_entry_active) continue;                               // a held key repeating is no new command
            if (e.c & 0x0C00) continue;                                           // with the Windows key held: the system's
            if (menu) {
                // THE SETTINGS MENU (settings_menu.cpp): its keys first (the plain arrows, Enter, Escape, Ctrl+Up and
                // Ctrl+Down); then from the table the speech history's keys and the repeat key as everywhere, the panel
                // review's four keys as the menu's panel, and key_settings to close it. Any other key does nothing.
                int mh = ((e.c & 0x00C0) ? KMOD_C : 0) | ((e.c & 0x0003) ? KMOD_S : 0) | ((e.c & 0x0300) ? KMOD_A : 0);
                if (int mk = menu_key_of(sym, mh)) { out.actions.push_back(ACT_MENU + mk); continue; }
                int a = bound_action(sym, mh, (e.c & ALTGR_HELD) != 0);
                if (a == ACT_HISTORY_PREV || a == ACT_HISTORY_NEXT || a == ACT_HISTORY_NEWEST || a == ACT_REPEAT || a == ACT_SETTINGS) out.actions.push_back(a);
                else if (a == ACT_READER_KEY + '<' || a == ACT_READER_KEY + '>' || a == ACT_READER_KEY + '{' || a == ACT_READER_KEY + '}') out.actions.push_back(ACT_MENU + (a - ACT_READER_KEY));
                continue;
            }
            // the panel review on Ctrl and the arrows: a press the watch marked, which the hold keeps from the game
            if (e.c & PANEL_KEPT) { out.actions.push_back(ACT_READER_KEY + (panel_dir_of(sym) == 0 ? '<' : '>')); continue; }
            // the map cursor: a plain arrow the watch marked (the pump passes it on only when the hold kept it from the map's question)
            if (e.c & MAP_KEPT) { out.actions.push_back(ACT_READER_KEY + map_letters[map_dir_of(sym)]); continue; }
            // the modifiers as the watch confirmed them with Windows (key_mods); AltGr is none of them
            int held = ((e.c & 0x00C0) ? KMOD_C : 0) | ((e.c & 0x0003) ? KMOD_S : 0) | ((e.c & 0x0300) ? KMOD_A : 0);
            if (branch_keys && !held && branch_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + branch_key_of(sym)); continue; }   // the branch mode's own keys
            if (held == KMOD_C && (e.c & CTRL_DOWN) && walk_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + walk_key_of(sym)); continue; }   // the map walk: Ctrl and an arrow or Enter (the pump hands it on only while the hold kept it from the game)
            // the table at the top of this file (bound_action)
            if (int a = bound_action(sym, held, (e.c & ALTGR_HELD) != 0)) out.actions.push_back(a);
        } else if (e.type == SDL_CONTROLLERBUTTONDOWN) {
            // THE GAMEPAD's buttons (the table pad_binds at the top): the two stick clicks, on press. While a text
            // field is open the pad does nothing of the mod's, like the keyboard's mod keys; a press still stops speech.
            out.any_input = true;
            if (e.a == 1) out.cancel = true;                                      // the pad's B: the game's cancel
            if (text_entry_active) continue;
            if (menu) { if (int mp = menu_pad_of(e.a)) out.actions.push_back(ACT_MENU + mp); else if (e.a == 8) pad(PAD_RIGHT_CLICK); continue; }   // the settings menu: the d-pad, A and B; the right stick click repeats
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

