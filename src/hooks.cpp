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
    // battle: moments that only set the flag (the pump then reads the battle's own record list, banner and turn)
    { HOOK_BATTLE,      "timegame.Character.handleSkillStart", "battle: a skill being used" },
    { HOOK_BATTLE,      "BattleState.displaySkillName",       "battle: the skill-name banner" },
    { HOOK_BATTLE,      "BattleState.displayCustomName",      "battle: the banner's other texts" },
    { HOOK_BATTLE,      "BattleState.showActionChrome",       "battle: a hero's turn starting" },
    { HOOK_BATTLE,      "timegame.Character.handleDowned",    "battle: a fighter downed" },
    { HOOK_BATTLE,      "timegame.Character.handleDeath",     "battle: a fighter's death" },
    { HOOK_BATTLE,      "timegame.BattleAI.addFreeTurn",      "battle: free turns" },
    { HOOK_BATTLE,      "timegame.Skill.handleSummon",        "battle: summons" },
    { HOOK_BATTLE,      "BattleState.endBattle",              "battle: the battle's end" },
    { HOOK_BATTLE,      "timegame.Character.handleTurnStart", "battle: every fighter's turn starting (turn-order reports)" },
    { HOOK_BATTLE,      "timegame.Party.swapMembers",         "battle: fighters changing place" },
    { HOOK_BATTLE,      "BattleState.createTeams",            "battle: the sides being rebuilt (arrivals, departures)" },
    // (2026-12-07, item 49 (12)) a revive: Character.adjustHP writes the revive record (Character.hx L1970) and then tells
    // each ally and each foe (L1993, L1997). No other hook fired for it, so a revive at a battle's end waited for the next
    // key ("Zane revived." 213 frames after its record, heard in play); now its own frame looks.
    { HOOK_BATTLE,      "timegame.Character.handleAllyRevived",  "battle: a fighter revived (its allies told)" },
    { HOOK_BATTLE,      "timegame.Character.handleEnemyRevived", "battle: a fighter revived (its foes told)" },
    // (2026-12-08, item 61) an enemy's drawn form changing, so that the form line ("Magma Beast changes form.",
    // describe.hx) is said in the frame of the change (dev\visual_descriptions\enemy_form_changes.md): the one-frame
    // setter most forms go through (the Magma Beast, the Maggot, the Imp Bomber...; also called once as every figure is
    // made, which the readers note without a line) and the setters of their own
    { HOOK_BATTLE,      "timegame.actors.CharacterActor.setupBasicCharacterAnimations", "battle: an enemy's form changing (the one-frame setter)" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorForestHeart.setupBasicCharacterAnimations", "battle: the Forest Heart's form changing" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorSinBoss.changeFace", "battle: Sin's face changing" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorBlob.changeColor", "battle: the Frozen Blob thawing" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorMutant.setHead#outer", "battle: the Twins' heads waking" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorHellFlame.grow", "battle: the Hell Flame growing" },
    { HOOK_BATTLE,      "timegame.actors.enemy.ActorXendros.setFloating", "battle: the Soul Pod's Xendros rising" },
    // battle: moments whose own object is noted too (the number being shown, the floating word, the fighter's effects)
    { HOOK_DAMAGE,      "timegame.Damage.createBattleDamage", "battle: each hit, heal and miss as its number appears" },
    { HOOK_WORD,        "timegame.ui.RisingText.new",         "battle: floating words" },
    { HOOK_WORD,        "timegame.ui.FallingText.new",        "battle: floating words" },
    { HOOK_EFFECT,      "timegame.BattleEffects.add",         "battle: effects gained" },
    { HOOK_EFFECT,      "timegame.BattleEffects.remove",      "battle: effects lost" },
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
    { "timegame.hitfx.RisingIcon.proc",          "icon",   "-so", "battle: floating pictures (by image file)" },
    { "timegame.hitfx.RisingIcon.procFromAtlas", "atlas",  "-so", "battle: floating pictures (by picture name)" },
    { "timegame.hitfx.RisingIcon.procSprite",    "sprite", "oo",  "battle: floating pictures a skill draws itself" },
    { "timegame.hitfx.AttackPlus.proc",          "AttackPlus",   "o", "battle: the floating attack-plus picture" },
    { "timegame.hitfx.GadgetPlus.proc",          "GadgetPlus",   "o", "battle: the floating gadget-plus picture" },
    { "timegame.hitfx.Cleanse.proc#outer",       "Cleanse",      "o", "battle: the cleanse flash" },
    { "timegame.hitfx.BuffArrows.proc",          "BuffArrows",   "o", "battle: the rising arrows of a buff" },
    { "timegame.hitfx.DebuffArrows.proc",        "DebuffArrows", "o", "battle: the falling arrows of a debuff" },
    // a fighter's picture-only effects (S03): the calls that add and take away a picture, so a crowded row that
    // shows its pictures a page at a time cannot hide a change
    { "timegame.BattleEffects.addIcon",          "addIcon",    "O-o", "battle: a picture-only effect added to a fighter's row" },
    { "timegame.BattleEffects.removeIcon",       "removeIcon", "Oo",  "battle: a picture-only effect taken off a fighter's row" },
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
static ArgNote arg_ring[128]; static volatile long arg_n;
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
static value *obj_roots[2][512]; static value *arg_roots[2][128][2]; static bool roots_ready; static int root_bank;
volatile long note_rooted, note_unrooted;
void hooks_roots_init()
{
    if (roots_ready) return;
    for (int b = 0; b < 2; b++) {
        for (int i = 0; i < 512; i++) obj_roots[b][i] = hx_root(0);
        for (int i = 0; i < 128; i++) { arg_roots[b][i][0] = hx_root(0); arg_roots[b][i][1] = hx_root(0); }
    }
    roots_ready = true;
}
void hooks_roots_clear()
{
    if (!roots_ready) return;
    for (int b = 0; b < 2; b++) {
        for (int i = 0; i < 512; i++) *obj_roots[b][i] = 0;
        for (int i = 0; i < 128; i++) { *arg_roots[b][i][0] = 0; *arg_roots[b][i][1] = 0; }
    }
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
        ArgNote n; n.idx = idx; n.seq = obj_n; n.obj[0] = n.obj[1] = 0; n.root[0] = n.root[1] = 0; n.text[0] = 0;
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
        if (!ok || at >= 128) { InterlockedIncrement(&argnote_dropped); return; }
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
    if (id >= HOOK_DAMAGE && self) { long n = obj_n; if (n < 512) { obj_ring[n].id = id; obj_ring[n].obj = self; obj_ring[n].root = root_take(obj_roots[root_bank][n], self); obj_n = n + 1; } }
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
}

// The stub: on entry the registers hold the game function's own arguments. Save them, call note(id, rcx, rdx),
// restore them, and jump to the copy of the function's first instructions that MinHook keeps.
static unsigned char *stub_page; static size_t stub_used;
static void *make_stub(int id, void ***slot_out)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, 16384, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > 16384) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
    EMIT(0x49, 0x89, 0xD0)                                                      // mov r8, rdx
    EMIT(0x48, 0x89, 0xCA)                                                      // mov rdx, rcx
    EMIT(0xB9) memcpy(c, &id, 4); c += 4;                                       // mov ecx, id
    EMIT(0x48, 0xB8) { void *f = (void *)&note; memcpy(c, &f, 8); c += 8; }     // mov rax, note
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
static void *make_arg_stub(int idx, void ***slot_out)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, 16384, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > 16384) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
    EMIT(0x48, 0x8D, 0x94, 0x24, 0x98, 0x00, 0x00, 0x00)                        // lea rdx, [rsp+0x98]   (the saved r9, r8, rdx, rcx)
    EMIT(0xB9) memcpy(c, &idx, 4); c += 4;                                      // mov ecx, idx
    EMIT(0x48, 0xB8) { void *f = (void *)&note_args; memcpy(c, &f, 8); c += 8; } // mov rax, note_args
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
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, 16384, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > 16384) return 0;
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
    for (auto &t : targets) {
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
        } else log_line("hooks", "hook on %s placed at rva %llx", t.name, rva);
    }
    // the argument notes (floating pictures)
    {
        IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(g.base + ((IMAGE_DOS_HEADER *)g.base)->e_lfanew);
        image_lo = g.base; image_hi = g.base + nt->OptionalHeader.SizeOfImage;
    }
    for (int i = 0; i < ARG_TARGETS; i++) {
        const ArgTarget &t = arg_targets[i];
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
