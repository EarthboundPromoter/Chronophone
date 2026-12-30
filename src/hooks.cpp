// hooks.cpp - note-only hooks at the entry of named game functions, for the moments the game offers no
// callback slot or signal to listen on.
//
// Each hook is found by its full name at start (names.cpp), never by a fixed address. A hook does one thing:
// it sets a flag saying "this happened this frame" and passes straight on to the game's function, which runs
// unchanged. It reads nothing and speaks nothing; the pump does the reads at the frame's end. MinHook
// (third_party\minhook) places the hook; the small stub below saves the registers the game's function
// needs, calls the note function, restores them and continues into the game's function.
// Three hooks are not note-only: THE MUSIC GROUP below, fixes for two faults in the game's own version 0.9.5 (a crash on
// a change of music, and music that stops after one song).
#include "mod.h"
#include "MinHook.h"

struct Target { int id; const char *name; const char *what; };
static const Target targets[] = {
    { HOOK_POINTER,     "timegame.ui.Pointer.pointAt",        "selection speech on every screen (the shared pointer moving)" },
    { HOOK_SUBSTATE,    "flixel.FlxState.resetSubState",      "speech when a sub-screen opens or closes" },
    { HOOK_DIALOG_NEW,  "timegame.ui.Dialog.new",             "the first page of a dialogue" },
    { HOOK_DIALOG_NEXT, "timegame.ui.Dialog.nextText",        "later pages of a dialogue" },
    { HOOK_TYPEWRITER,  "timegame.ui.Label.startTypewriter",  "dialogue pages that are typed out" },
    { HOOK_TOOLTIP,     "timegame.ui.Tooltip.new",            "tooltips" },
    { HOOK_ROLLDOWN,    "timegame.ui.Chrome.animationRollDown#last", "menus that take the selection after rolling open" },
    // (2026-12-06, a player's report R21: "sometimes they read, sometimes they don't") the Game Options volume sliders'
    // change callback, run by Slider.update after every step of a key, a key's repeat, the pad or the mouse (ProgressBar.hx
    // L130, L137, L148). A step made on the game's own key repeat woke no look, so it went unsaid; now every step does.
    // (2026-12-07, the batch 3 review's finding 7) Its calls are also counted (HOOK_STEPS): the slider's steps, one per
    // call, however many fall before one look, so a held slider's extra line on release follows the game's own steps.
    { HOOK_POINTER | HOOK_STEPS, "OptionMenuState._handleVolumeChange", "a volume slider's value changing (Game Options)" },
    // battle: what no journal record carries: a hero's menu opening, the battle's end, a hero's own counter redrawn (its object
    // noted too, read at the frame's end). Everything else a battle does is a record of the journal's (jn_targets)
    { HOOK_BATTLE,      "BattleState.showActionChrome",       "battle: a hero's turn starting" },
    { HOOK_BATTLE,      "BattleState.endBattle",              "battle: the battle's end" },
    { HOOK_EFFECT,      "timegame.ui.BattleCurrencyIcon.setCount", "battle: a hero's class counter being updated" },
    { HOOK_EFFECT,      "timegame.actors.character.DruidAffinityList.updateCounts", "battle: the Druid's affinity counts being updated" },
    { HOOK_EFFECT,      "timegame.actors.character.WitchReagentList.updateCounts", "battle: the Witch's reagent counts being updated" },
    // speech bubbles and scripted scene actions: the object is noted, and read at the frame's end
    { HOOK_BUBBLE,      "timegame.ui.SpeechBubble.new",       "speech bubbles (lines that go away by themselves)" },
    { HOOK_SCENE,       "timegame.encounters.actions.EncounterTriggerAction.activate",   "scenes: doors, switches, pods and the like changing state" },
    { HOOK_SCENE,       "timegame.encounters.actions.EncounterMapActorAction.activate",  "scenes: figures appearing and leaving" },
    { HOOK_SCENE,       "timegame.encounters.actions.EncounterCharacterAction.activate", "scenes: a hero's HP, MP or stamina changed by the scene" },
    { HOOK_SCENE,       "timegame.encounters.actions.EncounterPartyAction.activate",     "scenes: items, particles or members given or taken" },
    { HOOK_SCENE,       "timegame.encounters.actions.EncounterAnimationAction.activate", "scenes: figures arriving, leaving, falling and getting up" },
    // (2026-12-06, a player's report: a tutorial lost under an elite's rewards) every dialogue screen as it is made, so a
    // tutorial made and marked seen is never lost, even one the game never opens or closes before it is read: the
    // readers keep its words from this object (DialogState.new L54 stores them, the parsed tutorial, in its dialogs)
    { HOOK_DIALOGSTATE, "DialogState.new",                    "tutorials: every tutorial's words kept, said even when its screen closes before it is read" },
    // what a look reads that no record of the journal's marks (jstates.h): the turn order, a stun run out, an enemy's form
    { HOOK_DRAWN,       "BattleState.handleTurnOrder",        "battle: a round step, the turn order rebuilt and the stuns lowered" },
    { HOOK_DRAWN,       "timegame.actors.CharacterActor.setupBasicCharacterAnimations", "battle: an enemy's form changing" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorForestHeart.setupBasicCharacterAnimations", "battle: an enemy's form changing (a figure's own)" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorSinBoss.changeFace", "battle: an enemy's face changing" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorBlob.changeColor", "battle: an enemy's color changing" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorMutant.setHead#outer", "battle: an enemy's heads changing" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorHellFlame.grow", "battle: an enemy growing" },
    { HOOK_DRAWN,       "timegame.actors.enemy.ActorXendros.setFloating", "battle: an enemy rising" },
};

// THE HOLD (owner ruling 4; the map walk, 2026-12-02): the one kind of hook in this mod that can change what the
// game sees. It sits on the game's own input questions ("is up pressed?") and, only under a fresh lease, answers
// "not pressed" in the game's place. It never answers "pressed", so it cannot send the game a key. With no lease
// the question goes straight on to the game's own function, unchanged. Three holders take the lease, one at a time
// (hold_kind): the pad's branch mode (every question answered while the mode is on), the map walk on Ctrl and the
// arrows (the questions answered only while a Ctrl key is held down: keys_ctrl_down, read at the moment of the
// question, so a Ctrl and an arrow that arrive in the same frame are both seen before the game asks), and the panel
// review on Ctrl and the arrows (2026-12-06, the setting panel_ctrl_arrows: wherever the walk's lease is not taken;
// only the up and down questions and their repeating forms, and only for an Up or Down arrow the listener marked as
// pressed with Ctrl, from that press until that arrow is let go: keys_panel_kept, keys.cpp). topMenu (the game menu on
// Escape) is held too (owner ruling, Q7-KEYS), so Escape only leaves the mode. menu, help and the page questions
// are not in this list: they always reach the game.
// THE MAP CURSOR (owner, 2026-12-06; the settings map_cursor and map_no_wrap). Under the walk's lease (and its tail) the
// hold also answers the map's own plain direction questions (up, down, left, right with "just pressed", the first four
// below; never their repeating forms, which the menus ask) "not pressed" for a plain arrow the listener marked as the
// map cursor's (keys_map_kept, keys.cpp), from its press until the game has had its release, Ctrl or not. The answer that
// kept the game's reading of the press (the first question after the press left SDL's queue: keys_map_read) is noted
// (map_held), and the pump hands the readers a marked press only when the hold kept the game's reading of it, so the
// readers move the game's cursor exactly when the game would have (2026-12-07, the batch 2 review's finding 2). In the
// frame of that reading the hold also answers the map's select and topMenu questions "not pressed" (finding 3): the
// map asks left, right, up, down, then menu, select and topMenu, each only when none before it was pressed
// (MapState.update L732 to L877), so with an arrow and Enter in one frame the game takes the arrow and skips Enter; with
// the arrow kept, Enter would otherwise open the old node's menu and the readers' move would be lost. The menu question
// is not one of the hold's (it always reaches the game), so an arrow and the menu key in one frame still open the menu.
static const Target holds[] = {
    { 0, "timegame.InputHandler.up",                   "the hold on up" },
    { 0, "timegame.InputHandler.down",                 "the hold on down" },
    { 0, "timegame.InputHandler.left",                 "the hold on left" },
    { 0, "timegame.InputHandler.right",                "the hold on right" },
    { 0, "timegame.InputHandler.select",               "the hold on select" },
    { 0, "timegame.InputHandler.cancel",               "the hold on cancel" },
    { 0, "timegame.InputHandler.topMenu",              "the hold on the menu key" },
    { 0, "timegame.InputHandler.upWithRepeatDelay",    "the hold on repeating up" },
    { 0, "timegame.InputHandler.downWithRepeatDelay",  "the hold on repeating down" },
    { 0, "timegame.InputHandler.leftWithRepeatDelay",  "the hold on repeating left" },
    { 0, "timegame.InputHandler.rightWithRepeatDelay", "the hold on repeating right" },
};
// The lease. The hold answers only while hold_on is set AND the mod's own per-frame update renewed the lease
// within the last HOLD_LEASE_MS. If that update stops for any reason, the next question the game asks finds the
// lease run out, switches the hold off by itself, and the game has its input back. Nothing here can fault: two
// reads, one clock read, one compare.
// The walk's lease is renewed on every frame in which the readers find the mission map with the input (no menu,
// dialogue, text field, battle, screen change or tutorial lock), whether or not Ctrl is down, so that it is
// already fresh when a Ctrl and an arrow arrive together; it answers nothing until a Ctrl key is held.
// The tail. When the player leaves the mode with select or cancel, or moves the game's cursor with Ctrl+Enter, the
// game must not see that same key press a frame later (it would open the node's menu). So the hold stays for
// HOLD_TAIL_MS more, with a fixed end time that nothing renews, whether or not Ctrl is still down, and then
// switches itself off here. An error never gets a tail: it lets go at once.
// The panel review's lease is renewed the same way, on every frame in which the setting is on and neither the branch
// mode nor the walk has the lease (and no text field is open); it answers nothing until an arrow is marked.
#define HOLD_LEASE_MS 250
#define HOLD_TAIL_MS 150
static volatile long hold_on;                 // 0 off, 1 on under the lease, 2 the tail
static volatile long hold_kind;               // under the lease: HOLD_BRANCH answers always (the pad's branch mode), HOLD_WALK only while a Ctrl key is held (the map walk), HOLD_PANEL only up and down for a marked arrow (the panel review)
static volatile unsigned long long hold_renewed_ms, hold_tail_until;
static bool hold_placed;
volatile long hold_answers, hold_expiries;
static volatile long map_held;                // directions (bits 1 << d) whose plain arrow, marked as the map cursor's, the hold kept from the game's reading of it since the pump last took them (the pump takes them at every frame flip, so while the game runs a frame these are that frame's)
long hooks_take_map_held() { return InterlockedExchange(&map_held, 0); }
static int hold_answer(int idx)
{
    long on = hold_on;
    if (!on) return 0;                                        // no lease: pure pass-through
    if (on == 2) {                                            // the tail after a select or cancel exit, or Ctrl+Enter
        if (GetTickCount64() >= hold_tail_until) { InterlockedExchange(&hold_on, 0); return 0; }
        InterlockedIncrement(&hold_answers);
        if (idx < 4 && keys_map_kept(idx) && keys_map_read(idx)) InterlockedOr(&map_held, 1L << idx);   // a marked plain arrow read in the tail: the readers still move the map's cursor for it
        return 1;
    }
    if (GetTickCount64() - hold_renewed_ms > HOLD_LEASE_MS) { // the mod's update has not renewed the lease: let go
        InterlockedExchange(&hold_on, 0); InterlockedIncrement(&hold_expiries);
        return 0;
    }
    long kind = hold_kind;
    if (kind == HOLD_WALK) {                                  // the walk's lease: every question while a Ctrl key is held; and the map's own plain question for a marked plain arrow (THE MAP CURSOR)
        bool mk = idx < 4 && keys_map_kept(idx);
        if (mk && keys_map_read(idx)) InterlockedOr(&map_held, 1L << idx);   // the game's reading of the press, kept from it: the readers move the cursor for it
        bool after_arrow = (idx == 4 || idx == 6) && map_held != 0;          // select or topMenu in the frame of that reading: skipped, as the map's own order skips them (finding 3)
        if (!mk && !after_arrow && !keys_ctrl_down()) return 0;              // no Ctrl held, no marked arrow, no arrow read this frame: pass-through
    }
    if (kind == HOLD_PANEL) {                                 // the panel review's lease: up and down (plain and repeating) for a marked arrow only
        int d = (idx == 0 || idx == 7) ? 0 : ((idx == 1 || idx == 8) ? 1 : -1);
        if (d < 0 || !keys_panel_kept(d)) return 0;           // every other question, and an arrow not pressed with Ctrl: pass-through
    }
    InterlockedIncrement(&hold_answers);
    return 1;                                                 // the game's question is answered "not pressed"
}

// EDGE REPEAT (owner ruling, 2026-12-03: where a selection does not wrap, the same item again, so no press is dead;
// and speech tied to events, never to a wait). The readers say a selection again when the game has read a fresh press
// of a direction and the selection is where it was, in the same frame (core.hx). The game asks for a direction in two
// ways. Its repeating questions (upWithRepeatDelay and the rest, the menus') keep their answers for the frame, which
// the readers read themselves. Its plain questions with "just pressed" set (the map's cursor, the battle status
// screen, the main menu's boxes) keep nothing, so they are noted here, at the question: the listener marks a direction
// fresh when one of its keys or pad inputs is pressed and clears it when let go (hooks_dir_key); the game's first
// question about that direction takes the mark, and when the question was a just-pressed one that the hold let
// through, the game has read that press (dir_read, handed to the readers by the pump at the frame's end). A held key's
// own repeats never mark anything, so a held key is read once, at its press. A question takes the mark only once the
// press has reached the game (the doubled line, B2 of the 2026-12-05 review): while the press still waits in SDL's
// queue behind the frame the game is running (keys_dir_pending), the game cannot hold it and answers no, so the mark
// waits for a later question, in this frame or the next, and nothing is read. A press at a list's end then still says
// its line once, in the frame the game really reads it.
static volatile long dir_fresh, dir_read;     // bits 1 up, 2 down, 4 left, 8 right
// A HELD SLIDER LET GO (2026-12-07, batch 3 item 45): every direction let go (a key, the d-pad, the left stick back to
// the centre) is also noted in dir_up, and the pump hands the bits to the readers for that frame's look (core.hx, the
// slider): a slider moved more than one step since the last release says its value once more, queued. The release is
// the event; no time is measured.
static volatile long dir_up;
void hooks_dir_key(int d, bool down) { long bit = 1L << d; if (down) InterlockedOr(&dir_fresh, bit); else { InterlockedAnd(&dir_fresh, ~bit); InterlockedOr(&dir_up, bit); } }
long hooks_take_dir_reads() { return InterlockedExchange(&dir_read, 0); }
long hooks_take_dir_releases() { return InterlockedExchange(&dir_up, 0); }
// the game's optional "just pressed" argument (a pointer to its two bytes: absent, value), read with care
static int just_pressed_arg(const unsigned char *a)
{
    __try { return a != 0 && a[0] == 0 && a[1] != 0; }
    __except (EXCEPTION_EXECUTE_HANDLER) { return 0; }
}
// every one of the game's input questions in the hold's list comes here first (idx: its place in holds[], arg: the
// question's first argument); the answer is the hold's, unchanged, and the edge repeat's note is taken beside it
static int hold_query(int idx, const unsigned char *arg)
{
    int held = hold_answer(idx);
    int d = idx < 4 ? idx : (idx >= 7 && idx <= 10 ? idx - 7 : -1);   // up, down, left, right; their repeating forms
    if (d >= 0 && (dir_fresh & (1L << d)) && !keys_dir_pending(d)) {
        long bit = 1L << d;
        bool fresh = (InterlockedAnd(&dir_fresh, ~bit) & bit) != 0;
        if (fresh && !held && idx < 4 && just_pressed_arg(arg)) InterlockedOr(&dir_read, bit);
    }
    return held;
}
bool hold_ready() { return hold_placed; }
bool hold_active() { return hold_on == 1 && GetTickCount64() - hold_renewed_ms <= HOLD_LEASE_MS; }
bool hold_armed() { return hold_on == 2 ? GetTickCount64() < hold_tail_until : hold_active() && hold_kind == HOLD_WALK; }
bool hold_panel_live() { return hold_active() && hold_kind == HOLD_PANEL; }
bool hold_answering()
{
    long on = hold_on, kind = hold_kind;
    if (on == 2) return GetTickCount64() < hold_tail_until;
    if (on != 1 || GetTickCount64() - hold_renewed_ms > HOLD_LEASE_MS) return false;
    bool map_mark = keys_map_kept(0) || keys_map_kept(1) || keys_map_kept(2) || keys_map_kept(3);
    return kind == HOLD_BRANCH || (kind == HOLD_WALK && (keys_ctrl_down() || map_mark)) || (kind == HOLD_PANEL && (keys_panel_kept(0) || keys_panel_kept(1)));
}
void hold_tail() { if (hold_on != 1 || hold_kind == HOLD_PANEL) return; hold_tail_until = GetTickCount64() + HOLD_TAIL_MS; InterlockedExchange(&hold_on, 2); }   // (the panel review's lease has no tail: it never holds select)
void hold_renew() { hold_renewed_ms = GetTickCount64(); }
// a lease begun, or taken over by another holder: an arrow marked under an earlier panel lease, or as the map cursor's
// under an earlier walk lease, is forgotten
void hold_begin(int kind) { if (!hold_placed) return; if (hold_on != 1 || hold_kind != kind) { keys_panel_forget(); keys_map_forget(); } hold_kind = kind; hold_renewed_ms = GetTickCount64(); InterlockedExchange(&hold_on, 1); }
// the walk's per-frame renewal: begins the lease or renews it, and leaves a running tail alone (it ends by itself)
void hold_keep_walk() { if (!hold_placed) return; if (hold_on == 2 && GetTickCount64() < hold_tail_until) return; hold_begin(HOLD_WALK); }
// the panel review's per-frame renewal: the same; a lease that ran out (the mod's update had stopped) begins again and forgets its marks
void hold_keep_panel() { if (!hold_placed) return; if (hold_on == 2 && GetTickCount64() < hold_tail_until) return; if (hold_panel_live()) hold_renew(); else hold_begin(HOLD_PANEL); }
void hold_drop() { InterlockedExchange(&hold_on, 0); }
void hold_drop_walk() { if (hold_on == 1 && hold_kind == HOLD_WALK) InterlockedExchange(&hold_on, 0); }   // the walk's lease only: the pad's mode and a running tail are left alone
void hold_drop_panel() { if (hold_on == 1 && hold_kind == HOLD_PANEL) InterlockedExchange(&hold_on, 0); keys_panel_forget(); }   // the panel review's lease only; its marks go with it

volatile long hook_counts[HOOK_COUNT];
static volatile long hook_flags;
static ObjNote obj_ring[512]; static volatile long obj_n;
volatile long objnote_overflow;               // (2026-12-10, the dev build only) object notes dropped because the ring was full (before, they went silently)
// THE ORDER STAMP (2026-12-10, hooks stage 1; the dev build only). Every note, object, argument or journal, takes the next number of one
// count, so the pump hands the kinds on merged in the order the game made them (it had been the number of object notes
// before an argument note in its frame, which ordered those two kinds only).
static volatile long note_stamp;

// ARGUMENT NOTES (owner ruling, 2026-12-01: the hook the floating pictures need). The game shows its floating
// pictures through static routines: no object is made that a note on "this" could keep, and what the picture is
// and whose it is are only in the call's arguments. So this kind of hook keeps a copy of chosen arguments. Like
// every note-only hook it changes nothing: the registers are saved before the note and restored after it, and the
// game's routine then runs with exactly what it was given. What is kept is told per routine by a short pattern,
// one letter per argument in order (the first four, which arrive in registers):
//   '-' not looked at;
//   'o' the address of an object reference: the reference is copied (it may be null), and kept only if it points
//       outside the game's own image (objects live in the game's memory store, never in the image) while the
//       object's first word points into the image, as every game object's does;
//   'O' an object reference itself (the object a method was called on), checked the same way;
//   's' the address of a string (a length and a pointer to its characters): the characters are copied into the
//       note's own buffer, and only if they are plain printable characters that fit;
//   'i' a whole number passed in the register itself (hxcpp passes an Int by value): its low 32 bits are written
//       into the note's text in decimal, after a space if the text already holds something (Q7-8, the dice).
// Nothing is allocated and nothing of the game's is written. Every read sits inside one guard: a fault of any
// kind, or an argument that does not look like what the pattern says, drops that one note and nothing else.
struct ArgTarget { const char *name; const char *tag; const char *spec; const char *what; };
static const ArgTarget arg_targets[] = {
    // the Gambler's dice (B41, Q7-8): RollDice._throwDice(this, first die, second die, delay, state) makes a
    // DiceSprite from each value; the faces are drawn only as pictures and kept in no field. (Of the three
    // functions of this name, the lowest line, 182, is the method; the two closures are on lines 206 and 210.)
    { "timegame.skills.defend.RollDice._throwDice", "dice", "Oii", "battle: the two dice the Gambler throws" },
    // tutorials (2026-12-06): the name a tutorial is made from (DialogState.fromTutorial(name), L34 to L38, and
    // fromCharacterTutorial(class name), L40 to L43; the first register is the slot for the screen returned). Each marks
    // the tutorial seen (Unlocks.markTutorialViewed) before anything is shown, then makes the DialogState noted above;
    // the readers take a dialogue screen as a tutorial only when one of these came just before it in the same frame
    { "DialogState.fromTutorial",                "tutorial", "-s", "tutorials: which dialogue screen is a tutorial" },
    { "DialogState.fromCharacterTutorial",       "tutorial", "-s", "tutorials: which dialogue screen is a hero's tutorial" },
};
#define ARG_TARGETS ((int)(sizeof arg_targets / sizeof arg_targets[0]))
// THE RING'S SIZE (2026-12-11; it was 128). A frame's argument notes wait here until the pump takes them at the frame's end,
// and a note made when it is full is dropped. Measured (the late boss's phase-change scene, drafts6 b152, its forced jump
// from the second phase to the sixth): three frames asked for 447, 1302 and 2106, nearly all BattleEffects.addIcon and
// removeIcon in equal numbers, so 3471 notes were dropped in that battle. Read: at each phase change the boss's Ancient
// Spirit raises its count by 5 for each of 9 attributes, and after each raise AncientSpirit.addIcons adds one picture per
// point the row is short of the count. Reasoned from those counts: the picture is kept to one (each add takes one away),
// so the asks grow by about 405 a phase change, and the sixth of a full run asks for about 4540 in one frame. 8192 holds
// that with room: 152 bytes a place, and two banks of two collector roots a place, made once at start.
#define ARG_RING 8192
static ArgNote arg_ring[ARG_RING]; static volatile long arg_n;
static unsigned char *image_lo, *image_hi;
volatile long argnote_taken, argnote_dropped, argnote_faults;

// THE NOTES' ROOTS (2026-12-05; the crash of 2026-12-04). A noted object waits in the rings until
// the pump hands it to the readers at the frame's end. A bare address in this library's memory is invisible to the
// game's collector, so a collection in between (the game's own work after its update, or the pump's own script runs
// before the hand-off) could free or move the object and leave the readers a reference to nothing. So each object
// noted is also written, at the note, into one of the collector's roots kept for its place in the ring (made once,
// at start, by the game's own alloc_root): the collector keeps it alive, and if it moves it the root follows. The pump
// hands the readers the root's value and clears the root as soon as the readers' list holds it. Writing a root is one
// store; nothing is allocated in a hook. Only a reference of an object's shape is rooted (outside the game's image,
// its first word inside it, read inside a guard); any other note goes on bare, as before.
// (2026-12-06) Two banks of these roots, used on alternate frames: the pump's take (hooks_take_notes) changes the bank,
// so a note made after the take and before the taken notes' roots are let go is held in the other bank, and letting
// go of the taken notes' roots can never clear it. And if the mod's start-up fails after the hooks are placed, the
// pump stops for the session and nothing noted is handed on, so every root is cleared then (hooks_roots_clear).
static value *obj_roots[2][512]; static value *arg_roots[2][ARG_RING][2]; static bool roots_ready; static int root_bank;
static value *jn_roots[2][JN_RING][2];      // the journal's (THE JOURNAL, below): made only when its hooks are to be placed
volatile long note_rooted, note_unrooted;
void hooks_roots_init()
{
    if (roots_ready) return;
    for (int b = 0; b < 2; b++) {
        for (int i = 0; i < 512; i++) obj_roots[b][i] = hx_root(0);
        for (int i = 0; i < ARG_RING; i++) { arg_roots[b][i][0] = hx_root(0); arg_roots[b][i][1] = hx_root(0); }
    }
    for (int b = 0; b < 2; b++) for (int i = 0; i < JN_RING; i++) { jn_roots[b][i][0] = hx_root(0); jn_roots[b][i][1] = hx_root(0); }
    roots_ready = true;
}
void hooks_roots_clear()
{
    if (!roots_ready) return;
    for (int b = 0; b < 2; b++) {
        for (int i = 0; i < 512; i++) *obj_roots[b][i] = 0;
        for (int i = 0; i < ARG_RING; i++) { *arg_roots[b][i][0] = 0; *arg_roots[b][i][1] = 0; }
    }
    for (int b = 0; b < 2; b++) for (int i = 0; i < JN_RING; i++) { if (jn_roots[b][i][0]) *jn_roots[b][i][0] = 0; if (jn_roots[b][i][1]) *jn_roots[b][i][1] = 0; }
}
static bool obj_shaped(void *o)
{
    __try {
        if (!o || ((unsigned char *)o >= image_lo && (unsigned char *)o < image_hi)) return false;
        unsigned char *vt = *(unsigned char **)o;
        return vt >= image_lo && vt < image_hi;
    } __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
}
static value *root_take(value *r, void *o)
{
    if (!roots_ready || g.failed || !r || !obj_shaped(o)) { if (o) InterlockedIncrement(&note_unrooted); return 0; }
    *r = (value)o; InterlockedIncrement(&note_rooted);
    return r;
}
value hooks_note_value(void *obj, value *root) { return root ? *root : (value)obj; }
void hooks_release_root(value *root) { if (root) *root = 0; }
static void note_args(int idx, void **saved)   // saved: the registers as the game's routine received them: [3] first argument, [2] second, [1] third, [0] fourth
{
    __try {
        if (idx < 0 || idx >= ARG_TARGETS) return;
        const ArgTarget &t = arg_targets[idx];
        ArgNote n; n.idx = idx; n.stamp = 0; n.obj[0] = n.obj[1] = 0; n.root[0] = n.root[1] = 0; n.text[0] = 0;
        int no = 0, tl = 0; bool ok = true;
        for (int i = 0; ok && i < 4 && t.spec[i]; i++) {
            void *p = saved[3 - i];
            if (t.spec[i] == 'o' || t.spec[i] == 'O') {
                void *o = t.spec[i] == 'O' ? p : (p ? *(void **)p : 0);
                if (o) {
                    if ((unsigned char *)o >= image_lo && (unsigned char *)o < image_hi) ok = false;
                    else { unsigned char *vt = *(unsigned char **)o; if (vt < image_lo || vt >= image_hi) ok = false; }
                }
                if (ok && no < 2) n.obj[no++] = o;
            } else if (t.spec[i] == 's') {
                if (!p) { ok = false; break; }
                int len = *(int *)p; const char *c = *(const char **)((char *)p + 8);
                if (len <= 0 || len >= (int)sizeof n.text || !c) { ok = false; break; }
                for (int k = 0; k < len; k++) { char ch = c[k]; if (ch < 0x20 || ch > 0x7e) { ok = false; break; } n.text[k] = ch; }
                n.text[len] = 0; tl = len;
            } else if (t.spec[i] == 'i') {
                int v = (int)(size_t)p; char d[12]; int nd = 0;
                unsigned int u = v < 0 ? 0u - (unsigned int)v : (unsigned int)v;
                do { d[nd++] = (char)('0' + u % 10); u /= 10; } while (u && nd < 11);
                if (tl + nd + 2 >= (int)sizeof n.text) { ok = false; break; }
                if (tl > 0) n.text[tl++] = ' ';
                if (v < 0) n.text[tl++] = '-';
                while (nd > 0) n.text[tl++] = d[--nd];
                n.text[tl] = 0;
            }
        }
        long at = arg_n;
        if (!ok || at >= ARG_RING) { InterlockedIncrement(&argnote_dropped); return; }
        n.stamp = InterlockedIncrement(&note_stamp);
        for (int k = 0; k < 2; k++) if (n.obj[k]) n.root[k] = root_take(arg_roots[root_bank][at][k], n.obj[k]);   // (2026-12-05) held for the collector until the hand-off
        arg_ring[at] = n; arg_n = at + 1;
        InterlockedIncrement(&argnote_taken);
        InterlockedOr(&hook_flags, 1L << HOOK_ARGS);
        InterlockedIncrement(&hook_counts[HOOK_ARGS]);
    } __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&argnote_faults); }
}
const char *hooks_arg_tag(int idx) { return idx >= 0 && idx < ARG_TARGETS ? arg_targets[idx].tag : ""; }

// For the hooks whose object matters, the object the game's function was called on is kept until the frame's end,
// in order, and held for the collector in its place's root (THE NOTES' ROOTS above). Nothing is read from it until
// the pump runs but its first word, the shape check.
static volatile long hook_steps;              // calls of the targets marked HOOK_STEPS since the pump last took them
static void note(int mark, void *self, void *)
{
    int id = mark & 0xff;                     // the kind (the mark above it, HOOK_STEPS, only counts)
    InterlockedOr(&hook_flags, 1L << id);
    InterlockedIncrement(&hook_counts[id]);
    if (mark & HOOK_STEPS) InterlockedIncrement(&hook_steps);
    if (id >= HOOK_DAMAGE && id != HOOK_DRAWN && self) { long n = obj_n; if (n < 512) { obj_ring[n].id = id; obj_ring[n].obj = self; obj_ring[n].root = root_take(obj_roots[root_bank][n], self); obj_ring[n].stamp = InterlockedIncrement(&note_stamp); obj_n = n + 1; } else InterlockedIncrement(&objnote_overflow); }
}
long hooks_take_steps() { return InterlockedExchange(&hook_steps, 0); }
// the pump's take, once per frame: this frame's object notes and argument notes, each in order, and both rings emptied;
// the roots' bank changes here, so the notes made from now on are held apart from the ones taken (THE NOTES' ROOTS)
void hooks_take_notes(std::vector<ObjNote> &objs, std::vector<ArgNote> &args)
{
    long n = obj_n; objs.assign(obj_ring, obj_ring + n); obj_n = 0;
    long m = arg_n; args.assign(arg_ring, arg_ring + m); arg_n = 0;
    root_bank ^= 1;
}

long hooks_take_flags() { return InterlockedExchange(&hook_flags, 0); }

static void jn_register_names();
static void pf_register_names();      // == perf == (THE NOTES NOT MADE: the three functions it matches callers by)
// ---- THE MUSIC GROUP: a fix for the game's own crash in its version 0.9.5 (2026-12-18) ----
// The one hook that does more than note. The game's 0.9.5 SoundManager.playMusic stops the playing track
// (stopMusic, line 195), which tears it down, and then takes it out of the music group (musicGroup.remove, line 196).
// The removal sets the torn-down track's volume, and the game stops with "Null Object Reference"
// (FlxSound.updateTransform, from FlxSound.set_group). It happens whenever the music changes while a track plays, as
// when a save loads onto the mission map. The game's 0.9.4 stopped the track and left it in the group.
// So at stopMusic's entry the mod takes the playing track out of the music group first, as the game's own
// handlePlaylist does before its stop (line 218). The stop then runs as the game wrote it, and playMusic's
// removal finds nothing left to remove. If a later version of the game takes the track out before its stop, it is
// already out here, and the removal does nothing. Nothing is said.
#define MUSIC_STOP "timegame.SoundManager.stopMusic"
static void (*music_stop_orig)();
static volatile long music_ungrouped, music_faults;
static void music_ungroup(void *)
{
    value sm = hx_resolve_class("timegame.SoundManager");
    if (hx_is_null(sm)) return;
    // the playing track is SoundManager.music, a FlxSound (read in the game; _currentlyPlaying is a StringMap)
    value track = hx_field(sm, "music"), group = hx_field(sm, "musicGroup");
    if (hx_is_null(track) || hx_is_null(group)) return;
    value remove = hx_field(group, "remove");
    if (hx_is_null(remove)) return;
    hx_call1(remove, track);
    InterlockedIncrement(&music_ungrouped);
}
static void music_stop_hook()
{
    long before = music_ungrouped;
    std::string ex = hx_guard(music_ungroup, 0);
    // the game's stop at once: taking the track out of the group sets its volume without the group's (the music
    // volume), so nothing slow, a log line included, comes between the two (the merge review, 2026-12-18)
    music_stop_orig();
    if (!ex.empty() && InterlockedIncrement(&music_faults) <= 3)
        log_line("FAULT", "music: the game raised an error while the playing track was taken out of the music group (%s); its stop ran after it as written", ex.c_str());
    if (before == 0 && music_ungrouped == 1)
        log_line("music", "the playing track out of the music group before the game stops it, taken out here if the game had not yet (the game's 0.9.5 crash on a change of music); logged once");
}

// The song that ends (2026-12-18, the owner: "Track plays to conclusion, the next track never gets queued in", and on a
// battle won, the victory fanfare plays and the won-battle song never comes). In 0.9.5 every song plays once, and the
// game starts the next from the ended song's own end: flixel's FlxSound.stopped (line 612) calls the sound's onComplete,
// which is SoundManager.handlePlaylist, and only after that tidies the sound (cleanup with its autoDestroy). handlePlaylist
// stops the ended song and starts the next through FlxG.sound.play, which reuses the first dead sound in flixel's list:
// most often the object that just ended, since the music's object comes first in that list. flixel's tidy-up then runs
// on that object and stops the new song, and with its onComplete gone nothing starts another. (ran, 2026-12-18: with this
// group off, the main menu's song ended and the music object stood revived, not playing; the game's own code, which the
// load crash had kept anyone from hearing.) The battle's "victory" music is a playlist of the same kind (BattleState
// calls playMusic("victory")), its fanfare the intro.
// So while the playing music's own stopped runs, a handlePlaylist call waits, and runs as soon as stopped has returned:
// flixel is done with the old object before the game takes it for the next song. Only the music's own end waits; any
// other call runs at once, as the game wrote it. Nothing is said.
#define SOUND_STOPPED "flixel.system.FlxSound.stopped"
#define MUSIC_NEXT "timegame.SoundManager.handlePlaylist"
static void (*sound_stopped_orig)(void *, void *);   // stopped(?_): the sound, and its unused event
static void (*music_next_orig)();
struct SongEnd { void *sound; int held; SongEnd *outer; };
static SongEnd *song_end;                             // the stopped running now, innermost first (the game's thread only)
static volatile long music_next_moved;
struct SongEndScope {                                 // restores song_end however stopped leaves, a game error included
    SongEnd e;
    SongEndScope(void *sound) { e.sound = sound; e.held = 0; e.outer = song_end; song_end = &e; }
    ~SongEndScope() { song_end = e.outer; }
};
static void music_is_ending(void *flag)
{
    value sm = hx_resolve_class("timegame.SoundManager");
    if (hx_is_null(sm)) return;
    *(bool *)flag = (void *)hx_field(sm, "music") == song_end->sound;
}
static void music_next_hook()
{
    if (song_end) {
        bool ending = false;
        std::string ex = hx_guard(music_is_ending, &ending);
        if (!ex.empty() && InterlockedIncrement(&music_faults) <= 3)
            log_line("FAULT", "music: the game raised an error while the mod checked whether the playing music had ended (%s); its next song runs at once, as the game wrote it", ex.c_str());
        if (ending) { song_end->held++; return; }
    }
    music_next_orig();
}
static void sound_stopped_hook(void *sound, void *ev)
{
    int held;
    {
        SongEndScope s(sound);
        sound_stopped_orig(sound, ev);
        held = s.e.held;
    }
    for (; held > 0; held--) {
        music_next_orig();
        if (InterlockedIncrement(&music_next_moved) == 1)
            log_line("music", "the music's next step ran after flixel finished with the song that ended (the game's 0.9.5 music that stops after one song); logged once");
    }
}

void hooks_register_names()
{
    names_want("Type.resolveClass");
    for (auto &t : targets) names_want(t.name);
    for (auto &t : holds) names_want(t.name);
    for (auto &t : arg_targets) names_want(t.name);
    names_want(MUSIC_STOP); names_want(SOUND_STOPPED); names_want(MUSIC_NEXT);
    jn_register_names();
    pf_register_names();     // == perf ==
}

// The stub: on entry the registers hold the game function's own arguments. Save them, call note(id, rcx, rdx),
// restore them, and jump to the copy of the function's first instructions that MinHook keeps.
// (capture-values, 2026-12-12) THE STUB PAGE'S SIZE, 32768 (it was 16384): 13280 bytes were used before this round (the play log of
// 2026-12-11), each stub takes 160, and this round adds about 25 journal hooks across the two capture agents
#define STUB_PAGE_BYTES 32768
static unsigned char *stub_page; static size_t stub_used;
static void *make_stub(int id, void ***slot_out, void (*fn)(int, void *, void *) = note)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, STUB_PAGE_BYTES, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > STUB_PAGE_BYTES) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
    EMIT(0x49, 0x89, 0xD0)                                                      // mov r8, rdx
    EMIT(0x48, 0x89, 0xCA)                                                      // mov rdx, rcx
    EMIT(0xB9) memcpy(c, &id, 4); c += 4;                                       // mov ecx, id
    EMIT(0x48, 0xB8) { void *f = (void *)fn; memcpy(c, &f, 8); c += 8; }       // mov rax, note (or the given note function)
    EMIT(0xFF, 0xD0)                                                            // call rax
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x6F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu xmm0..5, [rsp+..]
    EMIT(0x48, 0x81, 0xC4, 0x80, 0x00, 0x00, 0x00)                              // add rsp, 0x80
    EMIT(0x41, 0x5B, 0x41, 0x5A, 0x58, 0x41, 0x59, 0x41, 0x58, 0x5A, 0x59)      // pop r11 r10 rax r9 r8 rdx rcx
    EMIT(0xFF, 0x25, 0x00, 0x00, 0x00, 0x00)                                    // jmp [rip+0]
#undef EMIT
    *slot_out = (void **)c; c += 8;
    stub_used += (size_t)(c - s); stub_used = (stub_used + 15) & ~(size_t)15;
    return s;
}

// The argument note's stub: the same as the note-only stub, except that the note function is handed the address
// of the saved registers (the fourth argument's copy first, then the third, second and first) instead of two of
// them. The saved copies are read, never written, and are restored to the registers before the game's routine runs.
// (2026-12-10, hooks stage 1; the dev build only) The note function is a parameter: note_args, or the journal's note_journal.
static void *make_arg_stub(int idx, void ***slot_out, void (*fn)(int, void **) = note_args)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, STUB_PAGE_BYTES, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > STUB_PAGE_BYTES) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
    EMIT(0x48, 0x8D, 0x94, 0x24, 0x98, 0x00, 0x00, 0x00)                        // lea rdx, [rsp+0x98]   (the saved r9, r8, rdx, rcx)
    EMIT(0xB9) memcpy(c, &idx, 4); c += 4;                                      // mov ecx, idx
    EMIT(0x48, 0xB8) { void *f = (void *)fn; memcpy(c, &f, 8); c += 8; }       // mov rax, the note function (note_args; the dev build's journal, note_journal)
    EMIT(0xFF, 0xD0)                                                            // call rax
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x6F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu xmm0..5, [rsp+..]
    EMIT(0x48, 0x81, 0xC4, 0x80, 0x00, 0x00, 0x00)                              // add rsp, 0x80
    EMIT(0x41, 0x5B, 0x41, 0x5A, 0x58, 0x41, 0x59, 0x41, 0x58, 0x5A, 0x59)      // pop r11 r10 rax r9 r8 rdx rcx
    EMIT(0xFF, 0x25, 0x00, 0x00, 0x00, 0x00)                                    // jmp [rip+0]
#undef EMIT
    *slot_out = (void **)c; c += 8;
    stub_used += (size_t)(c - s); stub_used = (stub_used + 15) & ~(size_t)15;
    return s;
}

// The hold's stub: save the registers, ask hold_query(its place in the list, the game's first argument), restore
// them. If the answer is 0 (always, outside the branch mode) continue into the game's function exactly as a
// note-only stub does. If it is 1, return false to the game's caller without running the function: "not pressed".
static void *make_hold_stub(int idx, void ***slot_out)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, STUB_PAGE_BYTES, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > STUB_PAGE_BYTES) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
    EMIT(0xB9) memcpy(c, &idx, 4); c += 4;                                       // mov ecx, idx
    EMIT(0x48, 0x8B, 0x94, 0x24, 0xB0, 0x00, 0x00, 0x00)                        // mov rdx, [rsp+0xB0]   (the saved rcx: the game's first argument)
    EMIT(0x48, 0xB8) { void *f = (void *)&hold_query; memcpy(c, &f, 8); c += 8; } // mov rax, hold_query
    EMIT(0xFF, 0xD0)                                                            // call rax
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x6F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu xmm0..5, [rsp+..]
    EMIT(0x48, 0x81, 0xC4, 0x80, 0x00, 0x00, 0x00)                              // add rsp, 0x80
    EMIT(0x85, 0xC0)                                                            // test eax, eax   (the pops below leave the flags alone)
    EMIT(0x41, 0x5B, 0x41, 0x5A, 0x58, 0x41, 0x59, 0x41, 0x58, 0x5A, 0x59)      // pop r11 r10 rax r9 r8 rdx rcx
    EMIT(0x75, 0x06)                                                            // jnz held
    EMIT(0xFF, 0x25, 0x03, 0x00, 0x00, 0x00)                                    // jmp [rip+3]     (the game's function, unchanged)
    EMIT(0x31, 0xC0)                                                            // held: xor eax, eax   ("not pressed")
    EMIT(0xC3)                                                                  // ret
#undef EMIT
    *slot_out = (void **)c; c += 8;
    stub_used += (size_t)(c - s); stub_used = (stub_used + 15) & ~(size_t)15;
    return s;
}

#include <intrin.h>
#include <stdarg.h>
struct JTarget { const char *name; const char *kind; const char *spec; const char *what; };
// spec, one letter an argument (this first): O an object in the register, o an object through the pointer in it, i an
// int in it, - not read, b an optional Bool passed by reference (below, jn_optbool)
static const JTarget jn_targets[] = {
    // four the old readers already hook (targets[] above): their note-only signal is given first, exactly as before
    { "timegame.BattleEffects.add",           "fx.add",        "O-o", "an effect added (the list; the result slot; the effect)" },
    { "timegame.BattleEffects.remove",        "fx.remove",     "Oo",  "an effect ended (the list, the effect)" },
    { "timegame.Character.handleTurnStart",   "turn.start",    "O",   "a unit's turn starting (the unit)" },
    { "timegame.Party.swapMembers",           "swap",          "Oii", "two places swapped (the party, the two places)" },
    // the new
    { "timegame.BattleEffects.clearEffects",  "fx.clear",      "O",   "a list emptied with no remove (the list)" },
    { "timegame.Character.handleTurnEnd",     "turn.end",      "O",   "a unit's turn ending (the unit)" },
    { "timegame.BattleAI.handleSkill",        "skill",         "Oo",  "a skill used (the unit's BattleAI, the skill)" },
    { "timegame.Character.handleSkillFinish", "skill.finish",  "Oo",  "a skill finished (the unit, the skill)" },
    { "timegame.BattleAI.handleShift",        "shift",         "O",   "a unit shifted (its BattleAI)" },
    { "timegame.Party.addMember",             "member.add",    "O-o", "a member added (the party; the result slot; the unit)" },
    { "timegame.Party.removeMember",          "member.remove", "Oo",  "a member removed (the party, the unit)" },
    { "BattleState.addAction",                "action",        "Oo",  "a battle record written (the battle, the record)" },
    // the timer link
    { "flixel.util.FlxTimer.start",           "timer",         "O",   "a timer started under battle code (the timer)" },
    { "flixel.util.FlxTimer.onLoopFinished",  "fire",          "",    "a timer firing (the link only, never a note)" },
    // (2026-12-10, ruling 4 reopened) the immune flag: the record Damage.invalidate writes does not carry it
    { "timegame.Damage.invalidate",           "invalidate",    "Oo-b", "a hit stopped whole (the Damage; the skill; the immune flag)" },
    // (2026-12-11) TRAIT STACKS: a picture-only effect's count changing. Read (the decompiles of BattleEffects and
    // Acrobatics): every picture-only effect is added through BattleEffects.addIcon (pushed into the list at the call,
    // BattleEffects.hx L91; only its drawing may wait for a timer, L95) and taken away through BattleEffects.removeIcon
    // (removeId, L512, and removeSkill, L680, call it once a picture; addIcon calls it at L86 when a stack is at its most).
    // A trait's stack is a run of these: Acrobatics adds one in onBeingHitPassive (Acrobatics.hx L27, a hit's effect
    // handler, before Character.addDamage writes the hit's record) and takes them all away in resetHitCounter (L89,
    // through removeId; from onSkillDodge at L44, the dodge). Both functions already carry the old readers' argument notes
    // (arg_targets[]): the journal's stub gives that note first, exactly as before (jn_oldarg)
    { "timegame.BattleEffects.addIcon",       "stack.add",     "O-o", "a picture-only effect added, its stack one more (the list; the result slot; the picture)" },
    { "timegame.BattleEffects.removeIcon",    "stack.remove",  "Oo",  "a picture-only effect taken away, its stack one fewer (the list, the picture)" },
    // (2026-12-11, rebuild stage 2: word owners) A FLOATING WORD'S CAUSE. The game draws IMMUNE inside Damage.invalidate and
    // RESISTED inside BattleEffects.add (L125 to L127; the decompiles): each calls its hitfx routine (Immune.proc, L203;
    // Resisted.proc, L185), which starts a timer, and the timer's closure (L204; L186) makes the word, a RisingText. The
    // timer is linked (THE TIMER LINK), so the word's note is a child of that timer's start note, and the start note a
    // child of the invalidate or add note the routine was called under: whose word it is, from the bracket. The old
    // readers' note on this function (targets[], HOOK_WORD) is given first, exactly as before (jn_old)
    { "timegame.ui.RisingText.new",           "word",          "O",   "a floating word made (the word)" },
    // (2026-12-11, rebuild stage 3a: the effects) THE RESIST COUNT. A list's `resists` count rises in BattleEffects.addResist
    // (L229, rva 37e3cd0, the lowest line of its two functions, which names.cpp takes by default; it also draws the resist
    // picture, L248 to L249) and falls in BattleEffects.removeResist (L251, rva 37eed70: called by add at L125 when an add is
    // resisted, and by Hex._handleTarget at Hex.hx L40 before Hex's own add). Read in the decompiles; neither had a hook
    { "timegame.BattleEffects.addResist",     "resist.add",    "O",   "a Resist gained (the list)" },
    { "timegame.BattleEffects.removeResist",  "resist.remove", "O",   "a Resist spent (the list)" },
    // ---- (2026-12-11, rebuild stage 6: strikes; dev\REBUILD_stage6.md) A NUMBER DRAWN. Damage.createBattleDamage (Skill.hx
    // L633) is called for every number the game draws over a unit: a miss on its own Damage (CharacterActor.addDamage L1160
    // to 1163, in a timer), a skipGrouping hit on its own Damage at once (L1171), any other on the pending number of its unit
    // and type (L1187 to 1194, a new Damage summing the hits added into it, drawn by CharacterActor.update L1663 to 1675).
    // The note ties a number to the records it draws (journal_strikes.hx); it never makes a line, and never decides when
    // a strike is said (its skill use's record, once complete, decides: the owner's ruling of 2026-12-11). The old readers' note on this function
    // (targets[], HOOK_DAMAGE) is given first, exactly as before (jn_old). Its place in this table is the readers' (journal.hx
    // pushes "drawn" onto tba_jnKinds after "word"): a stage adding a kind after it keeps both lists in the same order
    { "timegame.Damage.createBattleDamage",   "drawn",         "O",   "a number drawn (the Damage drawn)" },
    // ==== (2026-12-11, rebuild stage 4, life and death; dev\STAGE4_SPEC.md "Gaps that need a new hook"; dev\REBUILD_stage4.md) ====
    // Two functions the old readers already hook (targets[], HOOK_BATTLE): their note-only signal is given first, exactly as
    // before (jn_old). Their kinds follow "word" in journal.hx's tba_jnKinds (its stage 4 block): the order here is theirs.
    // (merge, rebuild/next: after stage 3a's two resist kinds and stage 6's drawn, here and in tba_jnKinds: resist.add 18, resist.remove 19, drawn 20, teams 21, death.call 22)
    // BattleState.createTeams (BattleState.hx L972, rva 1db7080): every rebuild of the side lists passes through it (read,
    // its callers: addParties L2592, Skill.handleSummon L1346, Character.changeBattleForm L521, DroneItem.proc L35,
    // _handleBattleRound L2896, readyCheck L2641 when fillDummies changed a party, handleChainedBattle L3871, itself L984).
    // A unit taken away with no call of its own (replaced in place by addParties, a drone, a Fickle swap) is found by the
    // side lists' change in a frame with this note, under this note's tree.
    { "BattleState.createTeams",              "teams",         "O",   "the side lists rebuilt (the battle)" },
    // Character.handleDeath (Character.hx L3200, rva 2385ec0): its death record (type 3, L3219) is written inside it, after
    // the death passives (onDeathEffect, L3207 to L3214); a unit a passive replaced (the Faceless, Replacement) has this note
    // and no record under it
    { "timegame.Character.handleDeath",       "death.call",    "O",   "a unit's death handled (the unit)" },
    // ==== end of stage 4's block ====
    // ==== capture-values (2026-12-12; dev\REBUILD_capture-values_2026-12-12.md; reviews\2026-12-12\CAPTURE_SINKS.md section 5)
    // Values and timing that changed with no note. Each note also copies, before the call runs, what the call is about to change
    // (THE COPIED VALUES, below): the readers read the game's objects at the frame's end (journal.hx tba_jnLook, at the hand-off),
    // too late for a value the frame changes again. Their kinds follow stage 4's in journal.hx's tba_jnKinds, in this order.
    // Letters added here: f a Float in the argument's xmm register; F an optional Float passed by reference (a byte, 0 when
    // the caller gave it, the Float at +8; read: Skill.addCharge and BattleAI.adjustSleep open by testing [0] and taking +8);
    // d a boxed value (a Dynamic) passed by reference, read through the box as a number, a Bool 1 or 0 (read, decomp pool pass
    // 1339: adjustHP's r9 and addInterrupt's r8 open with mov reg,[r9] and mov reg,[r8], and build a default box when it is null)
    // (Corrected by pass 1339's instruction-level answers: adjustHP's and adjustMP's rdx is a hidden return slot, skipped with
    // the letter -; adjustHP's r9 is allowDeath, a boxed Bool, not a source; addInterrupt's r8 is the picture's delay, boxed)
    // P1. Character.adjustMP (Character.hx L1917, rva 236da90): every MP change but the direct field writes: the skill cost
    // (BattleAI.handleSkill's closure L770), regenerateMP (L1913), hurt's MP branches (L2139, L2152), 32 hero classes. The
    // amount is a Float (read: Std.int runs on it at L1931, and every call site in the decompiles passes a double), so xmm2
    // (pass 1339 confirms: xmm2, rdx a hidden return slot, r8 unused, r9 a holder for an object, null from hurt and
    // regenerateMP). It also sets the MP of the unit's other battle forms (+0x1e8 multiForms, L1941) with no call to note
    { "timegame.Character.adjustMP",          "mp.adjust",     "O-fo", "MP asked to change (the unit; the result slot; the amount; the source skill, may be null)" },
    // P2. CharacterActor.addDamage (CharacterActor.hx L1154, rva 2a71770): every number drawn over a unit enters here, before the
    // pending queue (L1167 to L1194) that update draws later: its true cause is on the stack here, and not at the drawn note
    { "timegame.actors.CharacterActor.addDamage", "num.queue", "Oo",  "a number put up to be drawn (the unit's sprite, the Damage)" },
    // P3. Character.adjustHP (L1948, rva 236cd00; the signature reads the amount as a double, xmm2): hurt's HP change (L2137,
    // L2192), sacrificeHP (L2030), about 44 hero classes; the revive record (type 4, L1970) is written under it
    // Pass 1339: r9 is allowDeath, a boxed Bool (null: true; at 0 HP or less, false or null keeps 1 HP, L1961 to L1966); hurt
    // passes the Damage's allowDeath, sacrificeHP false. Virtual at Character slot 0x128: 17 classes override it (the nine
    // summons, Dummy, seven TrainingBots), and an override that does not call the base is not seen here
    { "timegame.Character.adjustHP",          "hp.adjust",     "O-fd", "HP asked to change (the unit; the result slot; the amount; allowDeath, boxed)" },
    // P4. Character.sacrificeHP (L2015, rva 23958d0): a cause marker; its adjustHP note sits under it. The amount is passed on
    // to adjustHP's Float place (L2030), so it is read as a Float in xmm1, provisionally (the decomp agent's instruction check)
    { "timegame.Character.sacrificeHP",       "hp.sacrifice",  "Of",  "HP given up (the unit; the amount, provisionally a Float)" },
    // P5. BattleAI.addTurnProgress (BattleAI.hx L149, rva afc640: the amount a double in xmm1, an optional Bool by reference in
    // r8) and BattleAI.reduceCooldown (L142, rva b08480: the factor a double in xmm1; turnProgress += (100 - it) x factor, at
    // most 100). reduceCooldown is the Spirit Well's "forward N" (WellOfSouls.onTurnStart L35, onAllyDownedPassive L66)
    { "timegame.BattleAI.addTurnProgress",    "tp.add",        "Ofb", "turn progress added (the BattleAI; the amount; the optional Bool)" },
    { "timegame.BattleAI.reduceCooldown",     "tp.forward",    "Of",  "turn progress moved toward the turn (the BattleAI; the factor)" },
    // P7. BattleAI.addInterrupt (L795, rva afb200): the only interrupt function; it returns a Bool, nothing happens when the
    // unit is already interrupted (+0x34 is 1, L799), and it draws the Interrupted picture (L806). Pass 1339: rdx the source
    // object by reference, r8 the picture's delay, a boxed number (null: 0.0; drawn when 0 or more and the unit no boss)
    { "timegame.BattleAI.addInterrupt",       "interrupt",     "Ood", "an interrupt (the BattleAI; the source; the picture's delay, boxed)" },
    // P8. Character.handleSleep (L2641, rva 238e700; its one caller the sleep animation the frame poll starts) and
    // CharacterActor.startBattleAnimation_Wake (L1064, rva 2a8f8b0; both wake routes reach it); BattleAI.adjustSleep (L234,
    // rva afc820: the amount an optional Float by reference, unset 0; the meter +0x78, floored at 0)
    { "timegame.Character.handleSleep",       "sleep.start",   "O",   "a unit falls asleep (the unit)" },
    { "timegame.actors.CharacterActor.startBattleAnimation_Wake", "wake", "O", "a unit's wake drawn (its sprite)" },
    { "timegame.BattleAI.adjustSleep",        "sleep.adjust",  "OF",  "the sleep meter changed (the BattleAI; the amount)" },
    // P12. Character.handleBleedOut (L3143, rva 2385340, the lowest line of its two; the closure is L3183): after each turn's
    // decrement (handleTurnEnd L2612) and from the 14 forcing classes; the count +0xd8 at the call (pass 1339: AnkhStaff's +2,
    // onAllyDownedPassive, lands inside handleDowned after the downed record and before its handleBleedOut, L3139: counted here)
    { "timegame.Character.handleBleedOut",    "bleed",         "O",   "a downed unit's bleed-out count looked at (the unit)" },
    // P13. Skill.addCharge (Skill.hx L1302, rva 17a6980) and removeCharge (L1314, rva 17c74a0): the amount an optional Float
    // by reference (unset: 1.0, pass 1339); charges +0x110 (charge), the most +0x118 (maxCharge), both doubles. Virtual at Skill
    // slots 0x160 and 0x168: the overrides (ConcealedBlades, Eclipse, MagmaSpray, Posse) call the base, so every change is seen
    { "timegame.Skill.addCharge",             "charge.add",    "OF",  "a skill's charges added (the skill; the amount)" },
    { "timegame.Skill.removeCharge",          "charge.remove", "OF",  "a skill's charges taken (the skill; the amount)" },
    // P14. BattleState.incrementTurnCounter (BattleState.hx L300, rva 1dca6a0): instability (+0x110, a double; its field name is
    // turnCounter, read in BattleState's by-name read, rva 1d8fbb0; it is what InstabilityCounter.setValue shows) recomputed and
    // drawn; from the turn end (handleTurnEnd L2637) and four outside callers. Pass 1339: Hourglass, Carnage and Madness add
    // to +0x110 directly and then call it, so its "before" already holds their write; the boss trait's face change calls it
    // first and writes later, its next call coming through a timer
    { "BattleState.incrementTurnCounter",     "instab",        "O",   "the turn counter and instability moved (the battle)" },
    // P16, the lower-priority list: one note each, the object only (Party.adjustSupplies also its Int amount, rdx)
    { "timegame.Party.adjustSupplies",        "supplies",      "Oi",  "supplies changed (the party; the amount)" },
    { "timegame.Character.setAttribute",      "attr.set",      "O",   "an attribute set (the unit)" },
    { "timegame.Character.learnSkill",        "skill.learn",   "O",   "a skill learned in battle (the unit)" },
    { "timegame.Skill.addUse",                "use.add",       "O",   "a skill's use counted (the skill)" },
    { "timegame.BattleAI.removeFreeTurn",     "free.remove",   "O",   "a free turn spent (the BattleAI)" },
    // P6, option one. Not a hook: the snapshot notes the skill and skill.finish stubs make (THE SNAPSHOTS, below). Its row
    // keeps the kind's place in the table; nothing is placed for it (jn_install and jn_prepare pass over a row with no name)
    { "",                                     "unit.snap",     "",    "a unit's turn progress, stun meter and sleep meter at a skill use's start or finish (made by those stubs)" },
    // ==== end of capture-values' block ====
    // == capture-words == (2026-12-12 build round; dev\REBUILD_capture-words_2026-12-12.md; journal_capwords.hx reads them).
    // Their kinds follow in journal.hx's tba_jnKinds in this order (its capture-words block): a merge keeps the two in step.
    // POPUP WORDS WITH THEIR CAUSE (CAPTURE_SINKS P10; read, the CharacterActor and hitfx decompiles). A stat word is queued by
    // CharacterActor.addBuff (L1538): with no delay it pushes its entry onto the actor's buffAnims at once (L1549), with a
    // delay a timer's closure (addBuff, L1545, the last function of the name) pushes it later; a guard first (L1540) drops
    // it for an actor with no unit, a unit not up, or a hidden one. CharacterActor.update takes one entry each quarter second
    // (L1616 to L1620) and hands it to one of four routines (L1622 to L1651), which make the word (RisingText or FallingText,
    // at once or under a timer of their own). So a push is the addBuff note (no delay) or the closure's note, a take is the
    // routine's note, and the readers pair them first in, first out, per actor. The four routines and the three picture
    // routines already carry the old readers' argument notes (arg_targets[]): the journal's stub gives each first (jn_oldarg).
    { "timegame.actors.CharacterActor.addBuff",      "buff",        "Oo",  "a popup word queued (the actor; the entry)" },
    { "timegame.actors.CharacterActor.addBuff#last", "buff.late",   "",    "a delayed popup entry pushed by its timer's closure (the link only)" },
    { "timegame.hitfx.AttributeBuff.proc",           "pop.buff",    "o",   "a queued popup taken: a rising attribute word (the actor)" },
    { "timegame.hitfx.OtherBuff.proc",               "pop.obuff",   "o",   "a queued popup taken: a rising word of another kind (the actor)" },
    { "timegame.hitfx.AttributeDebuff.proc",         "pop.debuff",  "o",   "a queued popup taken: a falling attribute word (the actor)" },
    { "timegame.hitfx.OtherDebuff.proc",             "pop.odebuff", "o",   "a queued popup taken: a falling word of another kind (the actor)" },
    // the falling word itself (AttributeDebuff.proc L255, OtherDebuff.proc): the old readers' note on it (targets[], HOOK_WORD)
    // is given first, exactly as before (jn_old), as for RisingText
    { "timegame.ui.FallingText.new",                 "word.fall",   "O",   "a falling word made (the word)" },
    // PICTURES WITH THEIR CAUSE (CAPTURE_SINKS P11). Every named picture ends in RisingIcon.proc (an image file) or
    // procFromAtlas (a picture's name), each of which calls procSprite (BuffArrows.hx L89, L98); a skill drawing its own
    // picture calls procSprite alone. procSprite starts the timer whose closure shows it (L103, L104). Poisoned, Stunned
    // (inside Damage.createBattleDamage, L664: the stun's start) and Interrupted (inside BattleAI.addInterrupt) among them.
    // proc(result slot, image, &actor, &delay), procFromAtlas likewise, procSprite(&sprite, &actor, &delay)
    { "timegame.hitfx.RisingIcon.proc",              "pic",         "--o", "a picture floated over a unit, by image file (the actor)" },
    { "timegame.hitfx.RisingIcon.procFromAtlas",     "pic.atlas",   "--o", "a picture floated over a unit, by picture name (the actor)" },
    { "timegame.hitfx.RisingIcon.procSprite",        "pic.sprite",  "oo",  "a picture floated over a unit, ready made (the sprite, the actor)" },
    // == end of capture-words ==
    // == perf stage 6 == THE TIMERS' ENDS (dev\PLAN_stage6.md section 16.6; jstore.h END_*). FlxTimer.cancel (FlxTimer.hx L155)
    // is called by onLoopFinished when the timer is finished (+0x1d, read: decomp out_s8 flixel.util.FlxTimer.c L118-120, game
    // 0.9.4; the same in the installed 0.9.5, cancel at rva 280ae80: the timerends review of 2026-12-22, finding 3),
    // before its callback, and by the game's own code otherwise. Filtered here as the firing is: only a timer a reader
    // watches (hooks_journal_watch) makes a note, "timer.end", which the store notes and never keeps. Its kind follows
    // capture-words' in journal.hx's tba_jnKinds: a merge keeps the two in step
    { "flixel.util.FlxTimer.cancel",                "timer.end",   "",    "a watched timer's end: its last loop ran, or cancelled unfinished (the end note only)" },
    // == end of the timers' ends ==
    // (2026-12-24, "old path off") the skill banner put up with a text (displaySkillName: every use, and the traits and items
    // that show a name of their own), and the attack-plus and gadget-plus pictures
    { "BattleState.displaySkillName",               "banner",      "O",   "the skill banner shown (the battle)" },
    { "timegame.hitfx.AttackPlus.proc",             "pic.attack",  "o",   "the attack-plus picture floated (the actor)" },
    { "timegame.hitfx.GadgetPlus.proc",             "pic.gadget",  "o",   "the gadget-plus picture floated (the actor)" },
};
#define JN_TARGETS ((int)(sizeof jn_targets / sizeof jn_targets[0]))
enum { JN_START = 12, JN_FIRE = 13 };
enum { JN_SADD = 15, JN_SREMOVE = 16 };      // (2026-12-11, rebuild stage 3b) the trait stack's two (TRAIT STACKS FOLDED, below)
#define JN_TIMERS 256
#define SC_ALLOC 0x28
#define SC_COUNT 0x2c
#define SC_LIST 0x30
#define FR_REC 8
#define FR_LINE 0x10
static JNote jn_ring[JN_RING]; static volatile long jn_n;
static bool jn_want;                          // the journal is to be placed (the dev build, the setting on): decided at install
static bool jn_placed;                        // at least one of its hooks is placed
static bool jn_row_placed[JN_TARGETS];        // (perf/sync-native, the review of steps 4, 2 and 3, finding 1) each row's hook placed (jn_install)
static volatile long jn_paused;               // the readers' side failed too often (pump.cpp): no more notes, until a full reload of the readers (hooks_journal_resume)
static volatile long jn_stack_on;             // the stack copy: 0 off, 1 on, 2 its start-up check still to run (at the first note)
static int jn_slot = -1, jn_fastoff;          // the game's thread slot for its stack, and the offset it reads for a slot under 64
static unsigned jn_frec[JN_TARGETS];          // each hooked function's record (rva): what its frames on the stack carry
static int jn_old[JN_TARGETS];                // the old note-only hook on the same function (its mark in targets[]), or -1
static int jn_oldarg[JN_TARGETS];             // (2026-12-11) the old argument note on the same function (its place in arg_targets[]), or -1
#include "jtimers.h"      // JTimer: the timer, its start note's stamp, watch (THE TIMERS' ENDS, a reader waits on it) and ended (cancelled: jtab_cancel)
static JTimer jn_tab[JN_TIMERS]; static int jn_tab_next;
static int jn_end_idx = -1;                  // == perf stage 6 == THE TIMERS' ENDS: FlxTimer.cancel's row (jn_prepare)
static bool jn_watch_all;                    // (dev: TBA_TIMER_ENDS=all, every linked timer watched, for the launch check)
static bool jn_end_placed;                   // (its hook placed: jn_install)
static volatile long jn_ends[5];             // (the end notes made, by how: jstore.h END_*; [0] a watch asked of a timer not linked)
static volatile long jn_watch_ended;         // (a watch asked of a timer whose link had ended: jtab_watch 2)
static long jn_link_stamp; static int jn_link_depth = -1;   // the linked timer firing now: its start note's stamp, and the index of its onLoopFinished frame
volatile long jn_taken, jn_dropped, jn_faults, jn_nostack, jn_mod, jn_starts, jn_fires, jn_badframe;
volatile long jn_in_pump;
static volatile long jn_fold_rm, jn_fold_add;  // (rebuild stage 3b) the trait stack's notes folded: replacements, adds in a run (TRAIT STACKS FOLDED, below)
static char jn_why[400]; static volatile long jn_why_seq;
static void jn_say(const char *fmt, ...)
{
    va_list a; va_start(a, fmt); _vsnprintf(jn_why, sizeof jn_why, fmt, a); va_end(a);
    jn_why[sizeof jn_why - 1] = 0; InterlockedIncrement(&jn_why_seq);
}
long hooks_journal_why(std::string &out) { out = jn_why; return jn_why_seq; }
bool hooks_journal_live() { return jn_placed && !jn_paused; }
bool hooks_journal_stack() { return jn_stack_on == 1; }
void hooks_journal_pause() { InterlockedExchange(&jn_paused, 1); }
const char *hooks_journal_kind(int idx) { return idx >= 0 && idx < JN_TARGETS ? jn_targets[idx].kind : "?"; }
long hooks_journal_dropped() { return jn_dropped; }      // (perf/sync-native: the look's gate wakes every check after a note was dropped, pump.cpp THE LOOK'S GATE)
const char *hooks_journal_fn(int idx) { return idx >= 0 && idx < JN_TARGETS ? jn_targets[idx].name : "?"; }
// (perf/sync-native, the review's finding 1) a row's hook placed; a row with no function (unit.snap) has nothing to place
bool hooks_journal_placed(int idx) { return idx >= 0 && idx < JN_TARGETS && (!jn_targets[idx].name[0] || jn_row_placed[idx]); }
static const char *jn_recname(unsigned rva) { const char *s = rva ? *(const char **)(image_lo + rva + 16) : 0; return s ? s : "?"; }
const char *hooks_journal_recname(unsigned rva)
{
    __try { return jn_recname(rva); }
    __except (EXCEPTION_EXECUTE_HANDLER) { return "?"; }
}
std::string hooks_journal_meta()
{
    char t[240]; _snprintf(t, sizeof t, "%ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld", jn_taken, jn_dropped, jn_faults, jn_nostack, jn_mod, jn_starts, jn_fires, objnote_overflow, argnote_dropped, jn_stack_on, jn_badframe, jn_fold_rm, jn_fold_add);   // (rebuild stage 3b: the last two, TRAIT STACKS FOLDED)
    t[sizeof t - 1] = 0; return t;
}
static void jn_register_names() { for (auto &t : jn_targets) if (t.name[0]) names_want(t.name); names_want("timegame.BattleEffects.removeId"); }   // (capture-values: a row with no function, unit.snap, is passed over)   // (rebuild stage 3b: removeId's record, for TRAIT STACKS FOLDED)
// the game's stack context for this thread, read as the game reads it: gs:[offset] for a slot under 64; for a higher
// slot, the thread's TLS expansion slots (the thread block's +0x1780 on x64, reasoned: the standard layout; read
// directly rather than through TlsGetValue, which would touch the thread's last error)
static unsigned char *jn_ctx()
{
    if (jn_slot < 0) return 0;
    if (jn_slot < 64) return (unsigned char *)__readgsqword((unsigned long)jn_fastoff);
    unsigned char **ex = (unsigned char **)__readgsqword(0x1780);
    return ex ? ex[jn_slot - 64] : 0;
}
// the record a frame names, as an rva, or 0 when the pointer is outside the game's image
static unsigned jn_frame_rec(unsigned char *fr)
{
    unsigned char *rec = *(unsigned char **)(fr + FR_REC);
    return (rec >= image_lo && rec < image_hi) ? (unsigned)(rec - image_lo) : 0;
}
static int jn_target_of(unsigned rva) { if (!rva) return -1; for (int k = 0; k < JN_TARGETS; k++) if (jn_frec[k] == rva) return k; return -1; }
// the start-up check, on the game's thread: 1 passed, 0 failed (the copy goes off), -1 not yet possible (no Haxe frames)
static int jn_check()
{
    __try {
        unsigned char *ctx = jn_ctx();
        if (!ctx) return -1;
        int cnt = *(int *)(ctx + SC_COUNT), room = *(int *)(ctx + SC_ALLOC); unsigned char **arr = *(unsigned char ***)(ctx + SC_LIST);
        if (cnt == 0) return -1;
        if (cnt < 0 || cnt > 10000 || room < cnt || !arr) { jn_say("the stack check failed: the context gives count %d, room %d, list %p; the stack copy is off", cnt, room, (void *)arr); return 0; }
        for (int i = 0; i < cnt; i++) {
            unsigned r = jn_frame_rec(arr[i]); int line = *(int *)(arr[i] + FR_LINE);
            if (!r || !names_is_record(r)) { jn_say("the stack check failed: frame %d of %d names no function record the scan found (rva %x); the stack copy is off", i, cnt, r); return 0; }
            if (line < 0 || line > 1000000) { jn_say("the stack check failed: frame %d of %d has line %d; the stack copy is off", i, cnt, line); return 0; }
        }
        jn_say("the stack check passed: %d frames, every record one the scan found; the top %s line %d, the bottom %s", cnt,
               jn_recname(jn_frame_rec(arr[cnt - 1])), *(int *)(arr[cnt - 1] + FR_LINE), jn_recname(jn_frame_rec(arr[0])));
        return 1;
    } __except (EXCEPTION_EXECUTE_HANDLER) { jn_say("the stack check failed: a read faulted; the stack copy is off"); return 0; }
}
// the copy: the depth, the top frames, the bracket, the timer link. A frame whose record is not one the scan found turns
// the stack copy off (counted, and said in the dev log) and the note goes on without a stack
static void jn_copy(JNote &n)
{
    n.depth = 0; n.nfr = 0; n.nbr = 0; n.tlink = 0; n.tdepth = -1;
    if (jn_stack_on == 2) { int c = jn_check(); if (c >= 0) InterlockedExchange(&jn_stack_on, c); }
    if (jn_stack_on != 1) { n.flags |= 2; InterlockedIncrement(&jn_nostack); return; }
    unsigned char *ctx = jn_ctx();
    int cnt = ctx ? *(int *)(ctx + SC_COUNT) : -1; unsigned char **arr = ctx ? *(unsigned char ***)(ctx + SC_LIST) : 0;
    if (cnt < 0 || cnt > 100000 || (cnt > 0 && !arr)) { n.flags |= 2; InterlockedIncrement(&jn_nostack); return; }
    n.depth = cnt;
    for (int i = cnt - 1; i >= 0 && n.nfr < JN_FRAMES; i--) {
        unsigned r = jn_frame_rec(arr[i]);
        if (!r || !names_is_record(r)) {
            InterlockedExchange(&jn_stack_on, 0); InterlockedIncrement(&jn_badframe);
            jn_say("a note's frame %d of %d names no function record the scan found (rva %x, under %s); the stack copy is off", i, cnt, r, jn_targets[n.idx].name);
            n.depth = 0; n.nfr = 0; n.flags |= 2; return;
        }
        n.fr_rec[n.nfr] = r; n.fr_line[n.nfr] = *(int *)(arr[i] + FR_LINE); n.nfr++;
    }
    for (int i = cnt - 1; i >= 0 && n.nbr < JN_BRACKET; i--) {
        int w = jn_target_of(jn_frame_rec(arr[i]));
        if (w >= 0) { n.br_idx[n.nbr] = i; n.br_fn[n.nbr] = w; n.nbr++; }
    }
    if (jn_link_stamp) {
        if (jn_link_depth >= 0 && jn_link_depth < cnt && jn_frame_rec(arr[jn_link_depth]) == jn_frec[JN_FIRE]) { n.tlink = jn_link_stamp; n.tdepth = jn_link_depth; }
        else { jn_link_stamp = 0; jn_link_depth = -1; }      // that timer's firing has ended
    }
}
// FlxTimer.onLoopFinished: a timer not in the table only clears the link (a scan of the small table, no stack read)
static void jn_fire(void *timer)
{
    long s = 0;
    for (int k = 0; k < JN_TIMERS && !s; k++) if (jn_tab[k].timer == timer) s = jn_tab[k].stamp;
    jn_link_stamp = 0; jn_link_depth = -1;
    if (!s || jn_stack_on != 1) return;
    unsigned char *ctx = jn_ctx(); int cnt = ctx ? *(int *)(ctx + SC_COUNT) : -1;
    if (cnt < 0 || cnt > 100000) return;
    jn_link_stamp = s; jn_link_depth = cnt;       // onLoopFinished's frame goes at index cnt
    InterlockedIncrement(&jn_fires);
}
// == perf stage 6 == THE TIMERS' ENDS (the table's FlxTimer.cancel row; jstore.h END_*; dev\PLAN_stage6.md section 16.6).
// A watched timer's end note, kind "timer.end": its start record's stamp as its link, how it ended in i0, and its own stack
// (the store closes what that stack no longer holds, as for any note it leaves out). The link's depth is kept while the
// timer's own firing stands (its last loop, or its callback cancelling it), else none. A full ring: counted dropped, as any
// note. Made on the game's thread, as every note
static long jn_fold_at = -1;      // (TRAIT STACKS FOLDED, below, whose mark it is: the ring's place of the last note kept, when it is a stack.add, else -1; here for the end note, which ends a run)
static void jn_end_note(long tstamp, int how)
{
    if (jn_end_idx < 0) return;
    JNote n; n.idx = jn_end_idx; n.flags = jn_in_pump ? 1 : 0; n.frame = g.frames; n.stamp = 0;
    n.obj[0] = n.obj[1] = 0; n.root[0] = n.root[1] = 0; n.ival[0] = how; n.ival[1] = 0; n.ncv = 0;
    jn_copy(n);
    if (n.tlink != tstamp) { n.tlink = tstamp; n.tdepth = -1; }
    long at = jn_n;
    if (at >= JN_RING) { InterlockedIncrement(&jn_dropped); return; }
    n.stamp = InterlockedIncrement(&note_stamp);      // (not counted among the mod's own notes, jn_mod: the store counts it in none, W_END)
    jn_ring[at] = n; jn_n = at + 1; jn_fold_at = -1;
    InterlockedIncrement(&jn_taken); if (how >= 1 && how <= 4) InterlockedIncrement(&jn_ends[how]);
}
// FlxTimer.cancel: a linked timer's end. Its link is marked ended, watched or not (jtimers.h jtab_cancel: a later watch of
// it is refused, the timerends review's finding 1); a timer not watched costs the scan alone, no note and no stamp. A watched
// one's end note: finished (+0x1d) already set, called from onLoopFinished after its last loop (END_LAST); else cancelled
// unfinished (END_CANCEL). Its watch goes with it, so a second cancel makes no second note
static void jn_cancel(void *timer)
{
    long st = 0;
    if (!jtab_cancel(jn_tab, JN_TIMERS, timer, st)) return;
    int how = 2;
    __try { if (*((const unsigned char *)timer + 0x1d)) how = 1; } __except (EXCEPTION_EXECUTE_HANDLER) { how = 2; }
    jn_end_note(st, how);
}
// a reader waits on the timer whose start record has this stamp (pump.cpp tba_jtWatch): true, its end will be noted; false,
// it has no link (never linked, pushed out, or the journal paused) or its link has ended already (cancelled, watched or not:
// no end note will come), and the reader polls it as before
bool hooks_journal_watch(long stamp)
{
    if (stamp <= 0 || jn_paused || !jn_end_placed || jn_stack_on != 1) { InterlockedIncrement(&jn_ends[0]); return false; }
    int w = jtab_watch(jn_tab, JN_TIMERS, stamp);
    if (w == 1) return true;
    InterlockedIncrement(w == 2 ? &jn_watch_ended : &jn_ends[0]); return false;
}
// the end notes made so far, by how, and the watches asked of a timer with no link (the dev log, pump.cpp)
std::string hooks_journal_ends()
{
    char t[240]; _snprintf(t, sizeof t, "%ld last loop, %ld cancelled, %ld lost, %ld started again; %ld watches asked of a timer with no link, %ld of one already ended%s",
                           jn_ends[1], jn_ends[2], jn_ends[3], jn_ends[4], jn_ends[0], jn_watch_ended, jn_watch_all ? " (TBA_TIMER_ENDS=all)" : "");
    t[sizeof t - 1] = 0; return t;
}
// battle code among a note's top frames: a class of the game's ("timegame." but not its user interface, "timegame.ui.")
// or the battle screen ("BattleState"); the class name read from the record (its first field)
static bool jn_battle_frames(const JNote &n)
{
    for (int i = 0; i < n.nfr; i++) {
        const char *cls = *(const char **)(image_lo + n.fr_rec[i]);
        if (!cls) continue;
        if (strncmp(cls, "BattleState", 11) == 0) return true;
        if (strncmp(cls, "timegame.", 9) == 0 && strncmp(cls, "timegame.ui.", 12) != 0) return true;
    }
    return false;
}
// DAMAGE.INVALIDATE'S IMMUNE FLAG (verified: the Damage, Carapace, Damage.block and AlienDNA decompiles, 2026-12-10).
// invalidate(this = the Damage in rcx, &skill in rdx, &show in r8, &immune in r9): show and immune are optional Bools,
// each passed as the address of two bytes, [0] 0 when the caller gave it (1 when left unset), [1] its value. invalidate
// reads them first thing: show unset is true, immune unset is false; immune is true when [1] is not 0. Carapace
// (Carapace.hx L73) and Damage.block (L425) leave immune unset; AlienDNA (AlienDNA.hx L49) passes it given and true (the
// two bytes 00 01). Noted as an int: 0 given false, 1 given true, 2 left unset, -1 not read (no pointer, or the read
// faulted: a separate guard, so the note stands). Only the two bytes are read.
static int jn_optbool(const unsigned char *p)
{
    if (!p) return -1;
    __try { return p[0] != 0 ? 2 : (p[1] != 0 ? 1 : 0); }
    __except (EXCEPTION_EXECUTE_HANDLER) { return -1; }
}
static unsigned jn_rec_removeid;               // removeId's record (jn_prepare)
// (jn_fold_at, the ring's place of the last note kept when it is a stack.add: defined above, before THE TIMERS' ENDS)
static bool jn_stacks_placed[2];               // the trait stack's two hooks placed
bool hooks_journal_stacks() { return jn_stacks_placed[0] && jn_stacks_placed[1]; }
static bool jn_stack_fold(const JNote &n)
{
    if ((n.flags & 2) || n.nfr < 1) return false;
    long at = jn_n - 1;
    if (n.idx == JN_SREMOVE) {
        int ai = -1;     // the index of the addIcon frame it was made inside
        if (n.fr_rec[0] == jn_frec[JN_SADD]) ai = n.depth - 1;
        else if (n.nfr >= 2 && jn_rec_removeid && n.fr_rec[0] == jn_rec_removeid && n.fr_rec[1] == jn_frec[JN_SADD]) ai = n.depth - 2;
        if (ai < 0) return false;
        for (long k = at; k >= 0 && k > at - 32; k--) {      // the add's note: the newest kept at that depth (a note kept since, inside the add, is deeper)
            JNote &a = jn_ring[k];
            if (a.depth > ai && a.frame == n.frame) continue;
            if (a.idx == JN_SADD && a.frame == n.frame && a.depth == ai && a.obj[0] == n.obj[0] && (a.flags & 1) == (n.flags & 1)) { a.ival[0]++; InterlockedIncrement(&jn_fold_rm); return true; }
            break;
        }
        return false;
    }
    if (n.idx != JN_SADD || at < 0 || at != jn_fold_at) return false;
    JNote &a = jn_ring[at];
    if (a.idx == JN_SADD && a.frame == n.frame && a.depth == n.depth && a.obj[0] == n.obj[0] && a.nfr > 0 && a.fr_rec[0] == n.fr_rec[0]
        && a.fr_line[0] == n.fr_line[0] && (a.flags & 1) == (n.flags & 1) && a.tlink == n.tlink) { a.ival[1]++; InterlockedIncrement(&jn_fold_add); return true; }
    return false;
}
// ==== capture-values (2026-12-12; dev\REBUILD_capture-values_2026-12-12.md) ==========================================================
// THE COPIED VALUES. The readers read the game's objects at the frame's end (journal.hx tba_jnLook runs at the hand-off), so a
// value the frame changes twice, or changes after the note, is lost by then: the MP actually applied after the modifiers and
// the clamp, a unit's turn progress before a skill moved it. So these notes copy, at the call and before the game's function
// runs, the Float arguments (the letters f and F) and the fields the call is about to change (cv_fields), into the note's
// cv[] in that order. The value after the call is the next such note's "before" on the same object, or the field at the
// frame's end (the readers read it there). Every read sits in a guard of its own: a fault leaves that value unread (NaN, "-"
// in the text) and the note stands. Nothing of the game's is written; the boxed HP and MP are read through the game's
// interface (hx_num_of, hx.cpp). The offsets (read in the decompiles): Character +0xb0 HP and +0xb8 MP (Dynamic boxes;
// adjustHP L1957, adjustMP L1931), +0xd8 the bleed-out count (int), +0xdc canBleedOut and +0xc0 isDowned (bytes), +0x180 its BattleAI;
// BattleAI +0x8 the battle (getState L56, kept once found), +0x34 interrupted (byte, addInterrupt L799), +0x60 turn progress,
// +0x70 the stun meter, +0x78 the sleep meter (doubles: addTurnProgress L154, handleTurnOrder, adjustSleep L238); Skill
// +0x110 charges and +0x118 their most (doubles, addCharge L1305); BattleState +0x110 instability, the field turnCounter (incrementTurnCounter
// L304, read as a double)
enum { CV_NONE, CV_MP, CV_HP, CV_SAC, CV_TPADD, CV_TPFWD, CV_INT, CV_SLEEP, CV_SLADJ, CV_BLEED, CV_CHARGE, CV_INSTAB, CV_SKILL, CV_FINISH, CV_SNAP };
static unsigned char cv_kind[JN_TARGETS];
static int cv_snap_idx = -1;
static volatile long cv_snaps, cv_snap_nobattle, cv_snap_faults, cv_unread, cv_finish_nostart;
static void cv_prepare()
{
    static const struct { const char *kind; unsigned char cv; } m[] = {
        { "mp.adjust", CV_MP }, { "hp.adjust", CV_HP }, { "hp.sacrifice", CV_SAC }, { "tp.add", CV_TPADD }, { "tp.forward", CV_TPFWD },
        { "interrupt", CV_INT }, { "sleep.start", CV_SLEEP }, { "sleep.adjust", CV_SLADJ }, { "bleed", CV_BLEED }, { "charge.add", CV_CHARGE },
        { "charge.remove", CV_CHARGE }, { "instab", CV_INSTAB }, { "skill", CV_SKILL }, { "skill.finish", CV_FINISH }, { "unit.snap", CV_SNAP } };
    for (int k = 0; k < JN_TARGETS; k++) {
        cv_kind[k] = CV_NONE;
        for (auto &x : m) if (strcmp(jn_targets[k].kind, x.kind) == 0) cv_kind[k] = x.cv;
        if (cv_kind[k] == CV_SNAP) cv_snap_idx = k;
    }
}
static double cv_nan() { unsigned long long b = 0x7ff8000000000000ULL; double d; memcpy(&d, &b, 8); return d; }
static void cv_push(JNote &n, double v) { if (n.ncv < JN_CV) n.cv[n.ncv++] = v; }
// the letter f: argument i's Float, from its own xmm register as the stub saved it (make_arg_stub: xmm0 to xmm5 at
// [rsp+0x20+i*0x10], and saved is rsp+0x98, so xmm i is at saved - 0x78 + 0x10 i). The letter F: an optional Float passed by
// reference, [0] 0 when the caller gave it and the Float at +8 (read: Skill.addCharge, BattleAI.adjustSleep); left unset, NaN
// (the function's default applies: 0 for adjustSleep, 1.0 for the charges, the constant at rva 3c4e040). The letter d: a boxed
// value passed by reference, the box at [0] read through the game's interface (hx_num_of: an Int, a Float, a Bool 1 or 0); a
// null box NaN (the function's default applies: true for adjustHP's allowDeath, 0.0 for addInterrupt's delay)
static void cv_arg(JNote &n, char letter, int i, void **saved, void *p)
{
    double d = cv_nan();
    if (letter == 'f') memcpy(&d, (unsigned char *)saved - 0x78 + 0x10 * i, 8);
    else if (letter == 'd' && p) {
        __try { void *b = *(void **)p; double v; if (b && hx_num_of((value)b, &v)) d = v; }
        __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&cv_unread); }
    }
    else if (p) {
        __try { const unsigned char *q = (const unsigned char *)p; if (q[0] == 0) memcpy(&d, q + 8, 8); }
        __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&cv_unread); }
    }
    cv_push(n, d);
}
static double cv_box(unsigned char *o, int off) { double d; void *b = *(void **)(o + off); return b && hx_num_of((value)b, &d) ? d : cv_nan(); }
static unsigned char *cv_ai(void *unit) { unsigned char *ai = *(unsigned char **)((unsigned char *)unit + 0x180); return ai && obj_shaped(ai) ? ai : 0; }
// the fields the call is about to change, after the arguments' values (the order is the readers': journal.hx CAPTURE-VALUES)
static void cv_fields(int idx, JNote &n, void **saved)
{
    int k = cv_kind[idx];
    if (k == CV_NONE || k >= CV_SKILL) return;
    __try {
        unsigned char *o = (unsigned char *)saved[3];
        if (!o || !obj_shaped(o)) { InterlockedIncrement(&cv_unread); return; }
        switch (k) {
        case CV_MP: cv_push(n, cv_box(o, 0xb8)); break;
        case CV_HP: case CV_SAC: cv_push(n, cv_box(o, 0xb0)); break;
        case CV_TPADD: case CV_TPFWD: cv_push(n, *(double *)(o + 0x60)); break;
        case CV_SLADJ: cv_push(n, *(double *)(o + 0x78)); break;
        case CV_INT: cv_push(n, (double)*(unsigned char *)(o + 0x34)); break;
        case CV_SLEEP: { unsigned char *ai = cv_ai(o); cv_push(n, ai ? *(double *)(ai + 0x78) : cv_nan()); break; }
        case CV_BLEED: cv_push(n, (double)*(int *)(o + 0xd8)); cv_push(n, (double)*(unsigned char *)(o + 0xdc)); cv_push(n, (double)*(unsigned char *)(o + 0xc0)); break;      // (+0xc0 isDowned, decomp\out_s9\s9_field_offsets.txt: the capture check saw handleBleedOut called on units not downed, from the turn end and the Spirit Well's trait)
        case CV_CHARGE: cv_push(n, *(double *)(o + 0x110)); cv_push(n, *(double *)(o + 0x118)); break;
        case CV_INSTAB: cv_push(n, *(double *)(o + 0x110)); break;
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&cv_unread); }
}
// THE SNAPSHOTS (CAPTURE_SINKS P6, option one, and P9's stun end). No function is called for a skill's direct writes of turn
// progress (Halt, Stasis, TarPit, Plunder, ChainLaser, Hack and the rest), for the stun meter's drain in the turn order, or
// for its reaching 0. So the stubs of BattleAI.handleSkill (a use's start) and Character.handleSkillFinish (its finish) read
// every unit's turn progress, stun meter and sleep meter, and note what moved, one unit.snap note per unit, right after their
// own note, with its stack (the readers hang it under that note: its stamp is ival[1]):
// - at a use's start (ival[0] 0): each unit whose stun or sleep meter differs from the last snapshot (the drain, the stun's end);
// - at its finish (ival[0] 1): each unit whose turn progress, stun or sleep meter differs from its user's start (the use's
//   moves, addTurnProgress and reduceCooldown included: their notes say which part those were).
// The turn order does not run during a use (reasoned: _handleBattleRound returns at readyCheck, L2898), so a start-to-finish
// change is the use's. NOT ALWAYS (seen live, the capture check of 2026-12-12 2:02 PM): the battle's first use (its finish two
// frames after its start) carried every unit's turn-order tick, each unit's turn progress doubled (0.88 to 1.77 and the like);
// the six uses after it moved nothing between start and finish. So a finish snapshot can hold ticks with the use's moves.
// cv[]: before and now of turn progress, stun, sleep. The units are allFighters' (BattleState.hx L1189):
// the party (+0xf8), the encounter's two parties (+0x128, then +0x88 and +0x90), each a Party whose members are the Array at
// +0x28 (Party.getActiveMembers L694), and the Array at +0xf0 (L1194); an Array's length is at +0x10 and its items at +0x18
struct CvU { void *ai; double tp, st, sl; };
struct CvUse { void *user; int n; CvU u[24]; };
static CvU cv_last[48]; static int cv_nlast; static void *cv_bs;
static CvUse cv_use[8]; static int cv_nuse;
static CvU *cv_find(CvU *t, int n, void *ai) { for (int i = 0; i < n; i++) if (t[i].ai == ai) return &t[i]; return 0; }
static void cv_array(unsigned char *arr, void **out, int *n, int max)
{
    if (!arr || !obj_shaped(arr)) return;
    int len = *(int *)(arr + 0x10); void **base = *(void ***)(arr + 0x18);
    if (len < 0 || len > 64 || !base) return;
    for (int i = 0; i < len && *n < max; i++) {
        void *u = base[i];
        if (!u || !obj_shaped(u) || !cv_ai(u)) continue;
        bool dup = false; for (int j = 0; j < *n; j++) if (out[j] == u) dup = true;
        if (!dup) out[(*n)++] = u;
    }
}
static int cv_units(unsigned char *b, void **out, int max)
{
    int n = 0; unsigned char *parties[3] = { *(unsigned char **)(b + 0xf8), 0, 0 };
    unsigned char *enc = *(unsigned char **)(b + 0x128);
    if (enc && obj_shaped(enc)) { parties[1] = *(unsigned char **)(enc + 0x88); parties[2] = *(unsigned char **)(enc + 0x90); }
    for (int p = 0; p < 3; p++) if (parties[p] && obj_shaped(parties[p])) cv_array(*(unsigned char **)(parties[p] + 0x28), out, &n, max);
    cv_array(*(unsigned char **)(b + 0xf0), out, &n, max);
    return n;
}
static void cv_emit(const JNote &base, void *unit, int when, const double *v)
{
    long at = jn_n;
    if (at >= JN_RING) { InterlockedIncrement(&jn_dropped); return; }
    JNote s = base;      // its stack is its note's, and its bracket holds that note's frame (at the note's depth, where the
                         // function's frame stands once it runs): so the readers' tree keeps that note open and hangs this one under it
    if (s.nbr < JN_BRACKET && !(s.flags & 2)) { s.br_idx[s.nbr] = base.depth; s.br_fn[s.nbr] = base.idx; s.nbr++; }
    s.idx = cv_snap_idx; s.obj[0] = unit; s.obj[1] = 0; s.root[0] = s.root[1] = 0; s.ival[0] = when; s.ival[1] = (int)base.stamp;
    s.ncv = 6; for (int i = 0; i < 6; i++) s.cv[i] = v[i];
    s.stamp = InterlockedIncrement(&note_stamp);
    s.root[0] = root_take(jn_roots[root_bank][at][0], unit);
    jn_ring[at] = s; jn_n = at + 1; jn_fold_at = -1;
    InterlockedIncrement(&jn_taken); InterlockedIncrement(&cv_snaps);
}
static void cv_snapshot(const JNote &n, void **saved)
{
    int k = cv_kind[n.idx];
    if (cv_snap_idx < 0 || (k != CV_SKILL && k != CV_FINISH)) return;
    __try {
        unsigned char *o = (unsigned char *)saved[3];
        if (!o || !obj_shaped(o)) return;
        unsigned char *ai = k == CV_SKILL ? o : cv_ai(o);
        if (!ai) return;
        unsigned char *bs = *(unsigned char **)(ai + 8);
        if (!bs || !obj_shaped(bs)) { InterlockedIncrement(&cv_snap_nobattle); return; }
        if (bs != cv_bs) { cv_bs = bs; cv_nlast = 0; cv_nuse = 0; }      // a new battle: nothing carried over
        void *units[24]; CvU now[24]; int nu = cv_units(bs, units, 24);
        for (int i = 0; i < nu; i++) { unsigned char *a = cv_ai(units[i]); now[i].ai = a; now[i].tp = *(double *)(a + 0x60); now[i].st = *(double *)(a + 0x70); now[i].sl = *(double *)(a + 0x78); }
        double x = cv_nan();
        if (k == CV_SKILL) {
            for (int i = 0; i < nu; i++) {
                CvU *l = cv_find(cv_last, cv_nlast, now[i].ai);
                if (l && (l->st != now[i].st || l->sl != now[i].sl)) { double v[6] = { l->tp, now[i].tp, l->st, now[i].st, l->sl, now[i].sl }; cv_emit(n, units[i], 0, v); }
            }
            CvUse *u = 0; for (int j = 0; j < cv_nuse; j++) if (cv_use[j].user == ai) u = &cv_use[j];
            if (!u) { if (cv_nuse == 8) { memmove(cv_use, cv_use + 1, 7 * sizeof(CvUse)); cv_nuse = 7; } u = &cv_use[cv_nuse++]; }
            u->user = ai; u->n = nu; for (int i = 0; i < nu; i++) u->u[i] = now[i];
        } else {
            int j = -1; for (int q = cv_nuse - 1; q >= 0 && j < 0; q--) if (cv_use[q].user == ai) j = q;
            if (j < 0) InterlockedIncrement(&cv_finish_nostart);
            else {
                for (int i = 0; i < nu; i++) {
                    CvU *s = cv_find(cv_use[j].u, cv_use[j].n, now[i].ai);
                    if (!s) { double v[6] = { x, now[i].tp, x, now[i].st, x, now[i].sl }; cv_emit(n, units[i], 1, v); }      // a unit that came during the use
                    else if (s->tp != now[i].tp || s->st != now[i].st || s->sl != now[i].sl) { double v[6] = { s->tp, now[i].tp, s->st, now[i].st, s->sl, now[i].sl }; cv_emit(n, units[i], 1, v); }
                }
                memmove(&cv_use[j], &cv_use[j + 1], (cv_nuse - j - 1) * sizeof(CvUse)); cv_nuse--;
            }
        }
        for (int i = 0; i < nu; i++) { CvU *l = cv_find(cv_last, cv_nlast, now[i].ai); if (!l && cv_nlast < 48) l = &cv_last[cv_nlast++]; if (l) *l = now[i]; }
    } __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&cv_snap_faults); }
}
// the readers' text of a note's values (pump.cpp jn_hand): each "%.10g", "-" when not read; and the native counts
std::string hooks_cv_text(const JNote &n)
{
    std::string s; char b[40];
    for (int i = 0; i < n.ncv && i < JN_CV; i++) {
        double d = n.cv[i];
        if (d != d) strcpy(b, "-"); else _snprintf(b, sizeof b, "%.10g", d);
        b[sizeof b - 1] = 0; if (i) s += " "; s += b;
    }
    return s;
}
std::string hooks_cv_meta()
{
    char t[120]; _snprintf(t, sizeof t, " cv:%ld,%ld,%ld,%ld,%ld", cv_snaps, cv_snap_nobattle, cv_snap_faults, cv_unread, cv_finish_nostart);
    t[sizeof t - 1] = 0; return t;
}
// ==== end of capture-values' block ======================================================================================================
// == perf == (2026-12-12; dev\REBUILD_perf_2026-12-12.md) THE NOTES NOT MADE. Two kinds of note that no line and no replay input
// needs, left out at the hook after the stack copy and before the note takes a stamp (so the journal's numbers keep no gap),
// and counted (" pf:" in the meta text, pump.cpp; journal.hx tba_pfPart writes them into jn_health):
// - skill.learn while its unit is made: learnSkill called by Character.new itself, or by Character.chooseSkill called by
//   Character.new (read, the decompile: the constructor's two calls, decomp lines 285 and 349, and chooseSkill's at L3367).
//   Every unit made at a battle's start, a phase change or an arrival learns its skills so: all 59 skill.learn notes of
//   the merge's launch check, 17 to 19 in each phase change. A skill learned in battle (traits.PaleServants.activate L47,
//   the call CAPTURE_SINKS names) keeps its note.
// - hp.adjust from Character.currentHP when the call changes nothing. currentHP is a getter that calls adjustHP(0) (L1153,
//   both functions of the name), and the user interface's name groups read it (BattleNameGroup.new L50 and L64, update):
//   129 of the 146 hp.adjust notes of the launch check's battle 2, and all 7 of battle 1's, each "HP 0 asked, X to X", no record under any. adjustHP
//   changes nothing and writes no record when, at the call: the amount is 0 (no modifiers, L1951; no form's HP copied,
//   L2004 to L2005); the unit is in battle (+0x180) and its max HP is not marked to be counted again (+0x218, a byte), so
//   maxHP returns the kept box (+0x90, L1015) and counts nothing; 0 < HP <= that max (no clamp and no floor, L1957 to L1964);
//   and the unit is not downed (+0xc0: no revive record, L1970). Any other call keeps its note, as does a value not read.
// Only the frame's caller is matched, by the records the scan found for these names (a closure declared inside
// Character.new has a record of its own, and its calls keep their notes). A note left out ends a trait stack's run as a
// note made did (jn_fold_at), so the folding is unchanged.
static unsigned pf_rec_new, pf_rec_choose, pf_rec_curhp;
static int pf_idx_learn = -1, pf_idx_hp = -1;
static volatile long pf_learn_out, pf_hpread_out;
static void pf_register_names() { names_want("timegame.Character.new"); names_want("timegame.Character.chooseSkill"); names_want("timegame.Character.currentHP");
}      // == perf == (round 2: pump.cpp THE HAND-OFF'S PARTS reads the game's memory in use, the dev build only)
static void pf_prepare()
{
    pf_rec_new = names_record_of("timegame.Character.new"); pf_rec_choose = names_record_of("timegame.Character.chooseSkill"); pf_rec_curhp = names_record_of("timegame.Character.currentHP");
    for (int k = 0; k < JN_TARGETS; k++) { if (strcmp(jn_targets[k].kind, "skill.learn") == 0) pf_idx_learn = k; if (strcmp(jn_targets[k].kind, "hp.adjust") == 0) pf_idx_hp = k; }
    // (merge, 2026-12-12) pf_drop is not called (note_journal): the log says so, and that the functions were found
    log_line("journal", "perf: notes not made: none, every note is made (the owner's ruling, 2026-12-12); the functions the drops would match: Character.new %s, chooseSkill %s, currentHP %s",
             pf_rec_new ? "found" : "not found", pf_rec_choose ? "found" : "not found", pf_rec_curhp ? "found" : "not found");
}
static bool pf_drop(int idx, const JNote &n, void **saved)
{
    if ((n.flags & 2) || n.nfr < 1) return false;
    if (idx == pf_idx_learn && pf_rec_new) {
        if (n.fr_rec[0] == pf_rec_new || (pf_rec_choose && n.nfr >= 2 && n.fr_rec[0] == pf_rec_choose && n.fr_rec[1] == pf_rec_new)) { InterlockedIncrement(&pf_learn_out); return true; }
        return false;
    }
    if (idx == pf_idx_hp && pf_rec_curhp && n.fr_rec[0] == pf_rec_curhp && n.ncv >= 3) {
        double ask = n.cv[0], hp = n.cv[2];
        if (!(ask == 0.0) || !(hp > 0.0)) return false;      // (NaN, a value not read, fails both: the note stays)
        bool out = false;
        __try {
            unsigned char *o = (unsigned char *)saved[3];
            if (o && obj_shaped(o) && *(void **)(o + 0x180) && *(unsigned char *)(o + 0x218) == 0 && *(unsigned char *)(o + 0xc0) == 0) {
                double mx = cv_box(o, 0x90);
                out = mx == mx && hp <= mx;
            }
        } __except (EXCEPTION_EXECUTE_HANDLER) { out = false; }
        if (out) { InterlockedIncrement(&pf_hpread_out); return true; }
    }
    return false;
}
std::string hooks_pf_meta()
{
    char t[80]; _snprintf(t, sizeof t, " pf:%ld,%ld", pf_learn_out, pf_hpread_out); t[sizeof t - 1] = 0; return t;
}
// == end of perf's block ==
static void note_journal(int idx, void **saved)   // saved: the registers as the game's function received them: [3] first argument, [2] second, [1] third, [0] fourth
{
    __try {
        if (idx < 0 || idx >= JN_TARGETS) return;
        if (jn_old[idx] >= 0) note(jn_old[idx], saved[3], saved[2]);     // the old readers' signal first, exactly as their note-only hook gave it
        if (jn_oldarg[idx] >= 0) note_args(jn_oldarg[idx], saved);       // (2026-12-11) and the old argument note, exactly as its own stub made it; (rebuild stage 3b) not the trait stack's two while the pictures family reads their records
        if (jn_paused) return;
        const JTarget &t = jn_targets[idx];
        if (idx == JN_FIRE) { jn_fire(saved[3]); return; }
        if (idx == jn_end_idx) { jn_cancel(saved[3]); return; }      // == perf stage 6 == THE TIMERS' ENDS (above)
        if (idx == JN_START) for (int k = 0; k < JN_TIMERS; k++) if (jn_tab[k].timer == saved[3]) {   // a timer started again: its old link goes
            if (jn_tab[k].watch) jn_end_note(jn_tab[k].stamp, 4);      // == perf stage 6 == (THE TIMERS' ENDS: END_AGAIN, its waiters told before the new start's note)
            jn_tab[k].timer = 0; jn_tab[k].stamp = 0; jn_tab[k].watch = false;
        }
        JNote n; n.idx = idx; n.flags = jn_in_pump ? 1 : 0; n.frame = g.frames; n.stamp = 0;
        n.obj[0] = n.obj[1] = 0; n.root[0] = n.root[1] = 0; n.ival[0] = n.ival[1] = 0;
        n.ncv = 0;      // (capture-values, 2026-12-12) THE COPIED VALUES
        int no = 0, ni = 0;
        for (int i = 0; i < 4 && t.spec[i]; i++) {
            void *p = saved[3 - i];
            if (t.spec[i] == 'O' || t.spec[i] == 'o') {
                void *o = t.spec[i] == 'O' ? p : (p ? *(void **)p : 0);
                if (o && !obj_shaped(o)) o = 0;
                if (no < 2) n.obj[no++] = o;
            } else if (t.spec[i] == 'i') { if (ni < 2) n.ival[ni++] = (int)(size_t)p; }
            else if (t.spec[i] == 'b') { if (ni < 2) n.ival[ni++] = jn_optbool((const unsigned char *)p); }
            else if (t.spec[i] == 'f' || t.spec[i] == 'F' || t.spec[i] == 'd') cv_arg(n, t.spec[i], i, saved, p);      // (capture-values) the Float letters and the boxed value
        }
        cv_fields(idx, n, saved);      // (capture-values) the fields the call is about to change
        jn_copy(n);
        if ((idx == JN_SADD || idx == JN_SREMOVE) && jn_stack_fold(n)) return;      // (rebuild stage 3b) TRAIT STACKS FOLDED, above
        if (idx == JN_START && ((n.flags & 2) || !jn_battle_frames(n))) return;   // a timer outside battle code, or with no stack to tell: not linked
        // == perf == THE NOTES NOT MADE, above: not called. (merge, 2026-12-12) The owner's ruling: records are not cut, and
        // collection is made cheaper instead. Every note is made; the counts read 0. The call was:
        //     if (pf_drop(idx, n, saved)) { jn_fold_at = -1; return; }
        long at = jn_n;
        if (at >= JN_RING) { InterlockedIncrement(&jn_dropped); return; }
        if (n.flags & 1) InterlockedIncrement(&jn_mod);
        n.stamp = InterlockedIncrement(&note_stamp);
        for (int k = 0; k < 2; k++) if (n.obj[k]) n.root[k] = root_take(jn_roots[root_bank][at][k], n.obj[k]);
        jn_ring[at] = n; jn_n = at + 1;
        jn_fold_at = idx == JN_SADD ? at : -1;      // (rebuild stage 3b) TRAIT STACKS FOLDED: a run continues only right after its add
        InterlockedIncrement(&jn_taken);
        cv_snapshot(n, saved);      // (capture-values, 2026-12-12) THE SNAPSHOTS: after a use's start or finish note, in its stamp order
        if (idx == JN_START) {
            int slot = -1;
            for (int k = 0; k < JN_TIMERS && slot < 0; k++) if (!jn_tab[k].timer) slot = k;
            // (THE TIMERS' ENDS) a full table pushes out the next unwatched link; only a table all watched pushes out a watched
            // one, whose waiters are told (END_LOST: they poll it again)
            for (int t = 0; t < JN_TIMERS && slot < 0; t++) { int k = (jn_tab_next + t) % JN_TIMERS; if (!jn_tab[k].watch) { slot = k; jn_tab_next = (k + 1) % JN_TIMERS; } }
            if (slot < 0) { slot = jn_tab_next; jn_tab_next = (jn_tab_next + 1) % JN_TIMERS; }
            if (jn_tab[slot].timer && jn_tab[slot].watch) jn_end_note(jn_tab[slot].stamp, 3);
            jtab_put(jn_tab[slot], saved[3], n.stamp, jn_watch_all);      // (THE TIMERS' ENDS: not ended, the place afresh)
            InterlockedIncrement(&jn_starts);
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&jn_faults); }
}
void hooks_take_journal(std::vector<JNote> &out) { long n = jn_n; out.assign(jn_ring, jn_ring + n); jn_n = 0; jn_fold_at = -1; }
// ---- (2026-12-11, rebuild/fastfix-native) THE PAUSE LIFTED. pump.cpp lifts a pause after a full reload of the readers
// (jn_reload_resume): the hooks make notes again. While paused they saw no timer start and no firing, so the timer table
// may name a timer the game has since let go (its address now another timer's), and the link may name a firing long
// over: both are cleared first, and a timer started before this fires unlinked, as one the journal never saw. Called in
// the pump, on the game's thread, as every hook runs: no note is being made meanwhile.
bool hooks_journal_paused() { return jn_paused != 0; }
void hooks_journal_resume()
{
    for (int k = 0; k < JN_TIMERS; k++) { jn_tab[k].timer = 0; jn_tab[k].stamp = 0; jn_tab[k].watch = false; }      // (THE TIMERS' ENDS: the readers were reloaded whole, their waits with them)
    jn_tab_next = 0; jn_link_stamp = 0; jn_link_depth = -1; jn_fold_at = -1;
    InterlockedExchange(&jn_paused, 0);
}
// (perf/sync-native step 2 (b), 2026-12-22) a full reload of the readers that lifts no pause (pump.cpp jn_reload_resume):
// the reloaded readers ask their waits afresh (journal.hx THE WAITS ON A TIMER'S END), so the old watches are let go, and
// no end note is made for a waiter that is gone, nor a place kept for one (the slot choice passes over a watched place).
// The links stay: a waiter that asks again is answered 1 while its timer runs, 2 once it has ended (jtab_watch). On the
// game's thread, in the pump, as hooks_journal_resume
void hooks_journal_unwatch()
{
    for (int k = 0; k < JN_TIMERS; k++) jn_tab[k].watch = false;
}
// the slot, decoded from a named function's opening bytes: the pattern above, its two addresses four bytes apart
static bool jn_decode(const char *fn)
{
    unsigned long long rva = names_rva(fn);
    if (!rva) { log_line("journal", "slot decode: %s not found by name", fn); return false; }
    int at = -1, slot = 0, off = 0; unsigned long long t1 = 0; bool faulted = false;
    __try {
        const unsigned char *b = g.base + rva;
        for (int i = 0; i < 600 && at < 0; i++) {
            if (!(b[i] == 0x48 && b[i + 1] == 0x8b && b[i + 2] == 0x05 && b[i + 7] == 0x83 && b[i + 8] == 0xf8 && b[i + 9] == 0x40 && b[i + 10] == 0x7d
                  && b[i + 12] == 0x8b && b[i + 13] == 0x05 && b[i + 18] == 0x65 && b[i + 19] == 0x48 && b[i + 20] == 0x8b)) continue;
            int d1, d2; memcpy(&d1, b + i + 3, 4); memcpy(&d2, b + i + 14, 4);
            unsigned long long a1 = rva + i + 7 + d1, a2 = rva + i + 18 + d2;
            if (a2 != a1 + 4) continue;
            at = i; t1 = a1; slot = *(const int *)(g.base + a1); off = *(const int *)(g.base + a2);
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) { faulted = true; }
    if (faulted) { log_line("journal", "slot decode: %s: its opening bytes could not be read", fn); return false; }
    if (at < 0) { log_line("journal", "slot decode: %s: the slot's pattern is not in its first 600 bytes", fn); return false; }
    if (slot < 0 || slot >= 64 + 1024) { log_line("journal", "slot decode: %s at +%d: the slot read at rva %llx is %d, out of range", fn, at, t1, slot); return false; }
    jn_slot = slot; jn_fastoff = off;
    log_line("journal", "slot decode: %s at +%d: the stack's thread slot at rva %llx is %d, the thread block's offset %x%s", fn, at, t1, slot, off,
             slot < 64 ? (off == 0x1480 + slot * 8 ? " (as expected)" : " (NOT 0x1480 + slot * 8; the game's value is used)") : " (an expansion slot)");
    return true;
}
// before any hook is placed: the slot, the records, the old hooks on the same functions, the start-up check
static void jn_prepare()
{
    jn_want = true;
    cv_prepare();      // (capture-values, 2026-12-12) each row's copied values, by its kind
    IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(g.base + ((IMAGE_DOS_HEADER *)g.base)->e_lfanew);
    image_lo = g.base; image_hi = g.base + nt->OptionalHeader.SizeOfImage;
    for (int k = 0; k < JN_TARGETS; k++) {
        if (!jn_targets[k].name[0]) { jn_frec[k] = 0; jn_old[k] = -1; jn_oldarg[k] = -1; continue; }     // (capture-values, 2026-12-12) a row with no function (unit.snap)
        jn_frec[k] = names_record_of(jn_targets[k].name); jn_old[k] = -1; jn_oldarg[k] = -1;
        for (auto &t : targets) if (strcmp(t.name, jn_targets[k].name) == 0) jn_old[k] = t.id;
        for (int a = 0; a < ARG_TARGETS; a++) if (strcmp(arg_targets[a].name, jn_targets[k].name) == 0) jn_oldarg[k] = a;
        if (!jn_frec[k]) log_line("journal", "%s: no record found by name (its frames cannot be bracketed)", jn_targets[k].name);
    }
    jn_rec_removeid = names_record_of("timegame.BattleEffects.removeId");      // (rebuild stage 3b) TRAIT STACKS FOLDED
    for (int k = 0; k < JN_TARGETS; k++) if (strcmp(jn_targets[k].kind, "timer.end") == 0) jn_end_idx = k;      // == perf stage 6 == THE TIMERS' ENDS
    pf_prepare();      // == perf == THE NOTES NOT MADE: their records and rows
    if (!jn_rec_removeid) log_line("journal", "timegame.BattleEffects.removeId: no record found by name (a replacement through it is kept as a note of its own)");
    bool slot = jn_decode("timegame.BattleEffects.add") || jn_decode("timegame.BattleEffects.remove") || jn_decode("timegame.Character.handleTurnEnd");
    if (!slot) { jn_stack_on = 0; log_line("journal", "no slot decoded: the stack copy is off; the hooks still note"); return; }
    int c = jn_check();
    if (c < 0) { jn_stack_on = 2; log_line("journal", "the stack check waits for the first journal note (no Haxe frames on the game's thread at install)"); }
    else jn_stack_on = c;
}
static bool jn_devonly(int k)
{
    bool stack = strcmp(jn_targets[k].kind, "stack.add") == 0 || strcmp(jn_targets[k].kind, "stack.remove") == 0;
    (void)stack; return false;
}
// the old note-only hook on a function the journal hooks is skipped: the journal's stub gives its signal (jn_old)
static bool jn_converts(const char *name)
{
    if (!jn_want) return false;
    for (int k = 0; k < JN_TARGETS; k++) if (strcmp(jn_targets[k].name, name) == 0 && !jn_devonly(k)) return true;
    return false;
}
// the journal's hooks, after the others. One that cannot be placed is logged as a journal line, never a FAULT, and
// never said in the greeting; for one of the four the old readers hook, the old note-only hook is placed in its stead,
// and reported exactly as the targets loop reports it
static void jn_install(bool &all, std::string &missing)
{
    if (!jn_want) return;
    int placed = 0, devonly = 0, pseudo = 0;
    for (int k = 0; k < JN_TARGETS; k++) {
        if (!jn_targets[k].name[0]) { pseudo++; continue; }     // (capture-values, 2026-12-12) a row with no function (unit.snap): nothing to place
        if (jn_devonly(k)) { devonly++; continue; }
        const JTarget &t = jn_targets[k];
        unsigned long long rva = names_rva(t.name);
        const char *why = 0; MH_STATUS st; void *target = rva ? g.base + rva : 0; bool created = false;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_arg_stub(k, &slot, note_journal); void *orig = 0;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { created = true; *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); }
        }
        if (!why && (k == JN_SADD || k == JN_SREMOVE)) jn_stacks_placed[k - JN_SADD] = true;      // (rebuild stage 3b) the pictures family needs both
        if (!why && k == jn_end_idx) jn_end_placed = true;      // == perf stage 6 == (THE TIMERS' ENDS: a watch is answered yes only with it placed)
        if (!why) { placed++; jn_row_placed[k] = true; log_line("journal", "hook on %s placed at rva %llx (%s; notes %s%s)", t.name, rva, t.kind, t.spec[0] ? t.spec : "nothing", jn_old[k] >= 0 ? "; gives the old readers' signal too" : (jn_oldarg[k] >= 0 ? "; gives the old readers' argument note too" : "")); continue; }
        log_line("journal", "hook on %s not placed: %s", t.name, why);
        if (created) MH_RemoveHook(target);
        if (jn_oldarg[k] >= 0) {     // (2026-12-11) the old argument note's own stub in its stead, reported as the argument notes' loop reports it
            int a = jn_oldarg[k]; jn_oldarg[k] = -1; why = 0;
            if (!rva) why = "not found in this version of the game";
            else {
                void **slot = 0; void *stub = make_arg_stub(a, &slot); void *orig = 0;
                if (!stub) why = "no room for its stub";
                else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
                else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); }
            }
            if (why) {
                all = false;
                if (!missing.empty()) missing += "; ";
                missing += std::string(arg_targets[a].what) + " (" + arg_targets[a].name + ")";
                log_line("FAULT", "hook on %s not placed: %s", arg_targets[a].name, why);
            } else log_line("hooks", "hook on %s placed at rva %llx (notes its arguments: %s)", arg_targets[a].name, rva, arg_targets[a].spec);
        }
        if (jn_old[k] < 0) continue;
        const Target *ot = 0; for (auto &x : targets) if (strcmp(x.name, t.name) == 0) ot = &x;
        jn_old[k] = -1;
        if (!ot) continue;
        why = 0;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_stub(ot->id, &slot); void *orig = 0;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); }
        }
        if (why) {
            all = false;
            if (!missing.empty()) missing += "; ";
            missing += std::string(ot->what) + " (" + ot->name + ")";
            log_line("FAULT", "hook on %s not placed: %s", ot->name, why);
        } else log_line("hooks", "hook on %s placed at rva %llx", ot->name, rva);
    }
    jn_placed = placed > 0;
    log_line("journal", "%d of %d journal hooks placed%s; the stack copy %s; %u of %u bytes of the stub page used", placed, JN_TARGETS - devonly - pseudo,      // (capture-values: the rows with no function, pseudo)
             devonly ? " (the trait stack's 2 left out)" : "", jn_stack_on == 1 ? "on" : jn_stack_on == 2 ? "waits for its check" : "off", (unsigned)stub_used, (unsigned)STUB_PAGE_BYTES);
}
// one hook of the music group (above). Not one of the mod's features: a game version without the function is not
// reported as anything missing, only logged. Each of the three stands alone: placed without the others, it does no harm.
static void music_place(const char *name, void *detour, void **orig, const char *what)
{
    unsigned long long rva = names_rva(name); const char *why = 0; MH_STATUS st;
    void *target = rva ? g.base + rva : 0;
    if (!rva) why = "not found in this version of the game";
    else if ((st = MH_CreateHook(target, detour, orig)) != MH_OK) why = MH_StatusToString(st);
    else if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st);
    if (why) log_line("hooks", "hook on %s not placed: %s (%s)", name, why, what);
    else log_line("hooks", "hook on %s placed at rva %llx (%s)", name, rva, what);
}
bool hooks_install(std::string &missing)
{
    MH_STATUS st = MH_Initialize();
    if (st != MH_OK) { missing = "the hook library could not start"; log_line("FAULT", "MinHook: %s", MH_StatusToString(st)); return false; }
    bool all = true;
    jn_prepare();     // the journal (the dev build, the setting on): its slot and records, before any hook is placed
    for (auto &t : targets) {
        if (jn_converts(t.name)) continue;     // the journal's hook on this function gives this hook's signal (jn_install)
        unsigned long long rva = names_rva(t.name);
        const char *why = 0;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_stub(t.id, &slot); void *orig = 0;
            void *target = g.base + rva;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); }
        }
        if (why) {
            all = false;
            if (!missing.empty()) missing += "; ";
            missing += std::string(t.what) + " (" + t.name + ")";
            log_line("FAULT", "hook on %s not placed: %s", t.name, why);
        } else {
            log_line("hooks", "hook on %s placed at rva %llx", t.name, rva);
        }
    }
    // the argument notes (floating pictures)
    {
        IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(g.base + ((IMAGE_DOS_HEADER *)g.base)->e_lfanew);
        image_lo = g.base; image_hi = g.base + nt->OptionalHeader.SizeOfImage;
    }
    for (int i = 0; i < ARG_TARGETS; i++) {
        const ArgTarget &t = arg_targets[i];
        if (jn_converts(t.name)) continue;     // (2026-12-11) the journal's hook on this function gives this argument note (jn_install, jn_oldarg)
        unsigned long long rva = names_rva(t.name);
        const char *why = 0;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_arg_stub(i, &slot); void *orig = 0;
            void *target = g.base + rva;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); }
        }
        if (why) {
            all = false;
            if (!missing.empty()) missing += "; ";
            missing += std::string(t.what) + " (" + t.name + ")";
            log_line("FAULT", "hook on %s not placed: %s", t.name, why);
        } else log_line("hooks", "hook on %s placed at rva %llx (notes its arguments: %s)", t.name, rva, t.spec);
    }
    // the hold: all eleven or none. If one cannot be placed the others are taken off again and neither the map walk
    // on Ctrl nor the pad's branch mode is offered.
    void *placed[sizeof holds / sizeof holds[0]]; int np = 0; bool hold_all = true;
    for (auto &t : holds) {
        unsigned long long rva = names_rva(t.name);
        const char *why = 0;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_hold_stub((int)(&t - holds), &slot); void *orig = 0;
            void *target = g.base + rva;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); else placed[np++] = target; }
        }
        if (why) { hold_all = false; log_line("FAULT", "hook on %s not placed: %s", t.name, why); }
        else log_line("hooks", "hook on %s placed at rva %llx (%s: passes straight through unless the map walk holds Ctrl on the mission map, the map cursor keeps a plain arrow there, the pad's branch mode is on, or the panel review keeps an arrow pressed with Ctrl)", t.name, rva, t.what);
    }
    if (!hold_all) {
        for (int i = 0; i < np; i++) MH_DisableHook(placed[i]);
        all = false;
        if (!missing.empty()) missing += "; ";
        missing += "the map walk on the mission map (Ctrl and the arrows, and the pad's branch mode)";
        log_line("FAULT", "the hold is not complete: its hooks are taken off again and the map walk is not offered");
    }
    hold_placed = hold_all;
    jn_install(all, missing);     // the journal's hooks (the dev build, the setting on)
    // the music group (above). Not one of the mod's features: a game version without the function is not reported
    // as anything missing, only logged.
    music_place(MUSIC_STOP, (void *)&music_stop_hook, (void **)&music_stop_orig,
                "the fix for the game's 0.9.5 crash on a change of music: the playing track leaves the music group before the game stops it");
    music_place(SOUND_STOPPED, (void *)&sound_stopped_hook, (void **)&sound_stopped_orig,
                "the fix for the game's 0.9.5 music that stops after one song: the music's next song waits until flixel is done with the one that ended");
    music_place(MUSIC_NEXT, (void *)&music_next_hook, (void **)&music_next_orig,
                "the fix for the game's 0.9.5 music that stops after one song: the music's next song waits until flixel is done with the one that ended");
    return all;
}
