// keys.cpp - player input, as a note-only listener on SDL's own event watch (SDL is inside the game's
// lime.ndll, which exports it). Keyboard, gamepad and mouse presses are seen above the device, as the game
// receives them. The listener only writes the event into a small ring; the pump drains it once per frame:
// any press stops speech, and a mod key becomes an action. Nothing is withheld from the game, so the mod's
// keys are keys the game does not read.
//
// Mod keys (following Words of Power, SKALD and the Citizen Sleeper mods): Z repeats the current line,
// left bracket and right bracket walk the speech history back and forward, backslash returns to the newest
// line. On a gamepad: left stick click repeats, left and right trigger walk back and forward, right stick
// click returns to the newest line. While a text field is active the mod's keys and pad chords are suspended,
// because every character key types there.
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
// panel; M the map's branch mode. On a gamepad the two stick clicks double as holds: with the left stick held
// in, the triggers step the selection's panel (as Home and End) and a right stick click reads its top line; with
// the right stick held in, the left trigger steps the allies' quick check (on the map the hero faces) and the
// right trigger the enemies' (on the map the counters), and a left stick click reads the turn order in battle
// (elsewhere the panel's top line). A stick click on its own acts when it is let go.
#include "mod.h"
#include <ctype.h>

#define SDL_WINDOWEVENT 0x200
#define SDL_KEYDOWN 0x300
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
// The gamepad chords are the block marked PAD CHORDS in keys_drain below, the only other place.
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
    { "key_map_branch_mode",   ACT_READER_KEY + 'w', "m",  0, "mission map: branch mode on and off. In the mode the arrows browse the routes ahead of the party (up and down between branches, right deeper, left back), select puts the game's cursor on the node and leaves the mode, Escape or this key leaves without moving" },
};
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


static int watch(void *, void *ev)
{
    unsigned type = *(unsigned *)ev; const unsigned char *b = (const unsigned char *)ev;
    switch (type) {
    case SDL_WINDOWEVENT: if (b[12] == 13) put(type, 13, 0); break;               // the window lost the keyboard: the branch mode ends
    case SDL_KEYDOWN: put(type, *(int *)(b + 20), b[13], *(unsigned short *)(b + 24)); break;   // keycode, repeat flag, modifiers held
    case SDL_MOUSEBUTTONDOWN: put(type, 0, 0); break;
    case SDL_JOYBUTTONDOWN: put(type, b[12], 0); break;
    case SDL_JOYHATMOTION: if (b[13]) put(type, b[13], 0); break;                 // a d-pad direction pressed
    case SDL_CONTROLLERBUTTONDOWN: case SDL_CONTROLLERBUTTONUP: put(type, b[12], 0); break; // button
    case SDL_CONTROLLERAXISMOTION: case SDL_JOYAXISMOTION: put(type, b[12], *(short *)(b + 16)); break; // axis, value
    }
    return 1;
}

bool keys_install()
{
    InitializeCriticalSection(&ring_cs);
    for (auto &b : binds) { if (!b.sym) b.sym = sym_of(b.key); mods_of(b.key, b.mods); }
    *(void **)&sdl_add_watch = GetProcAddress(g.real, "SDL_AddEventWatch");
    *(void **)&sdl_set_clip = GetProcAddress(g.real, "SDL_SetClipboardText");
    if (!sdl_add_watch) return false;
    sdl_add_watch(watch, 0);
    return true;
}

// the seed key (owner ruling, Q7-KEYS): the text goes to the system clipboard through SDL's own call, on the game's
// thread (the pump), as UTF-8; false when SDL has no such call or refuses
bool keys_set_clipboard(const char *utf8) { return sdl_set_clip && sdl_set_clip(utf8) == 0; }

void keys_drain(KeyDrain &out, bool text_entry_active)
{
    static bool axis_down[2][8]; static bool stick_held[2], stick_chord[2];   // [0] left stick click, [1] right
    out.any_input = false; out.cancel = false; out.focus_lost = false;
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
            out.any_input = true; out.syms.push_back(sym);
            if (sym == 27 && !e.b) out.cancel = true;                             // Escape: the game's cancel (the readers say where a cancel moved the cursor)
            if (e.b || text_entry_active) continue;                               // a held key repeating is no new command
            if (e.c & 0x0C00) continue;                                           // with the Windows key held: the system's
            int held = ((e.c & 0x00C0) ? KMOD_C : 0) | ((e.c & 0x0003) ? KMOD_S : 0) | ((e.c & 0x0300) ? KMOD_A : 0);
            if (branch_keys && !held && branch_key_of(sym)) { out.actions.push_back(ACT_READER_KEY + branch_key_of(sym)); continue; }   // the branch mode's own keys
            for (auto &bd : binds) if (bd.sym == sym && bd.mods == held) { out.actions.push_back(bd.action); break; }   // the table at the top of this file: the key with exactly its modifiers
        } else if (e.type == SDL_CONTROLLERBUTTONDOWN) {
            out.any_input = true;
            if (e.a == 1) out.cancel = true;                                      // the pad's B: the game's cancel
            if (branch_keys && !text_entry_active && branch_pad_of(e.a)) out.actions.push_back(ACT_READER_KEY + branch_pad_of(e.a));   // the branch mode's own keys on the pad: d-pad, A, B
            // PAD CHORDS: this block, the button-up block and the trigger block below are the gamepad's whole scheme
            // (Q7-KEYS: mapped by the same test as the keyboard). While a text field is open they do nothing, like the
            // keyboard's mod keys. Left stick held: the selection's panel (the keyboard's Home, End and Ctrl+Home, which
            // have no pad button). Right stick held: the quick checks (the triggers step the allies' and the enemies'
            // places, on the map the hero faces and the counters) and the turn order.
            if ((e.a == 7 || e.a == 8) && !text_entry_active) {                   // a stick click: alone it acts on release; held, it changes what the triggers and the other click do
                int me = e.a - 7, other = 1 - me;
                // left held, then the right click: the panel's top line (Ctrl+Home); right held, then the left click: the
                // turn order in battle, the panel's top line elsewhere (the readers decide)
                if (stick_held[other]) { out.actions.push_back(ACT_READER_KEY + (me == 1 ? '{' : '^')); stick_chord[other] = true; stick_chord[me] = true; }
                else stick_chord[me] = false;
                stick_held[me] = true;
            }
        } else if (e.type == SDL_CONTROLLERBUTTONUP) {
            if (e.a == 7 || e.a == 8) {
                int me = e.a - 7;
                if (stick_held[me] && !stick_chord[me] && !text_entry_active) { out.any_input = true; out.actions.push_back(me == 0 ? ACT_REPEAT : ACT_HISTORY_NEWEST); }
                stick_held[me] = false;
            }
        } else if (e.type == SDL_CONTROLLERAXISMOTION || e.type == SDL_JOYAXISMOTION) {
            int kind = e.type == SDL_CONTROLLERAXISMOTION ? 0 : 1, axis = e.a & 7;
            bool down = e.b > 16000 || e.b < -16000;
            if (down && !axis_down[kind][axis]) {                                 // a stick or trigger pushed past half way
                out.any_input = true;
                if (kind == 0 && (axis == 4 || axis == 5) && !text_entry_active) { // left trigger back, right trigger forward
                    bool fwd = axis == 5;
                    if (stick_held[0]) { out.actions.push_back(ACT_READER_KEY + (fwd ? '>' : '<')); stick_chord[0] = true; }      // the panel's next line, the line before
                    else if (stick_held[1]) { out.actions.push_back(ACT_READER_KEY + (fwd ? ')' : '(')); stick_chord[1] = true; } // the next enemy place (map: counters), the next ally place (map: hero face)
                    else out.actions.push_back(fwd ? ACT_HISTORY_NEXT : ACT_HISTORY_PREV);
                }
            }
            axis_down[kind][axis] = down;
        } else out.any_input = true;
    }
}

