// hooks.cpp - note-only hooks at the entry of named game functions, for the moments the game offers no
// callback slot or signal to listen on.
//
// Each hook is found by its full name at start (names.cpp), never by a fixed address. A hook does one thing:
// it sets a flag saying "this happened this frame" and passes straight on to the game's function, which runs
// unchanged. It reads nothing and speaks nothing; the pump does the reads at the frame's end. MinHook
// (third_party\minhook) places the hook; the small stub below saves the registers the game's function
// needs, calls the note function, restores them and continues into the game's function.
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
};

// THE HOLD (owner ruling 4): the one kind of hook in this mod that can change what the game sees. It sits on the
// game's own input questions ("is up pressed?") and, only while the mission map's branch mode holds a fresh
// lease, answers "not pressed" in the game's place. It never answers "pressed", so it cannot send the game a key.
// With no lease the question goes straight on to the game's own function, unchanged. topMenu (the game menu on
// Escape) is held too (owner ruling, Q7-KEYS), so Escape only leaves the mode. menu, help and the page questions
// are not in this list: they always reach the game.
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
// The tail. When the player leaves the mode with select or cancel, the game must not see that same key press a
// frame later (it would open the node's menu). So the hold stays for HOLD_TAIL_MS more, with a fixed end time
// that nothing renews, and then switches itself off here. An error never gets a tail: it lets go at once.
#define HOLD_LEASE_MS 250
#define HOLD_TAIL_MS 150
static volatile long hold_on;                 // 0 off, 1 on under the lease, 2 the tail
static volatile unsigned long long hold_renewed_ms, hold_tail_until;
static bool hold_placed;
volatile long hold_answers, hold_expiries;
static int hold_query()
{
    long on = hold_on;
    if (!on) return 0;                                        // the mode is off: pure pass-through
    if (on == 2) {                                            // the tail after a select or cancel exit
        if (GetTickCount64() >= hold_tail_until) { InterlockedExchange(&hold_on, 0); return 0; }
        InterlockedIncrement(&hold_answers);
        return 1;
    }
    if (GetTickCount64() - hold_renewed_ms > HOLD_LEASE_MS) { // the mod's update has not renewed the lease: let go
        InterlockedExchange(&hold_on, 0); InterlockedIncrement(&hold_expiries);
        return 0;
    }
    InterlockedIncrement(&hold_answers);
    return 1;                                                 // the game's question is answered "not pressed"
}
bool hold_ready() { return hold_placed; }
bool hold_active() { return hold_on == 1 && GetTickCount64() - hold_renewed_ms <= HOLD_LEASE_MS; }
bool hold_answering() { long on = hold_on; return on == 1 ? GetTickCount64() - hold_renewed_ms <= HOLD_LEASE_MS : on == 2 ? GetTickCount64() < hold_tail_until : false; }
void hold_tail() { if (hold_on != 1) return; hold_tail_until = GetTickCount64() + HOLD_TAIL_MS; InterlockedExchange(&hold_on, 2); }
void hold_renew() { hold_renewed_ms = GetTickCount64(); }
void hold_begin() { if (!hold_placed) return; hold_renewed_ms = GetTickCount64(); InterlockedExchange(&hold_on, 1); }
void hold_drop() { InterlockedExchange(&hold_on, 0); }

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
};
#define ARG_TARGETS ((int)(sizeof arg_targets / sizeof arg_targets[0]))
static ArgNote arg_ring[128]; static volatile long arg_n;
static unsigned char *image_lo, *image_hi;
volatile long argnote_taken, argnote_dropped, argnote_faults;
static void note_args(int idx, void **saved)   // saved: the registers as the game's routine received them: [3] first argument, [2] second, [1] third, [0] fourth
{
    __try {
        if (idx < 0 || idx >= ARG_TARGETS) return;
        const ArgTarget &t = arg_targets[idx];
        ArgNote n; n.idx = idx; n.seq = obj_n; n.obj[0] = n.obj[1] = 0; n.text[0] = 0;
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
        arg_ring[at] = n; arg_n = at + 1;
        InterlockedIncrement(&argnote_taken);
        InterlockedOr(&hook_flags, 1L << HOOK_ARGS);
        InterlockedIncrement(&hook_counts[HOOK_ARGS]);
    } __except (EXCEPTION_EXECUTE_HANDLER) { InterlockedIncrement(&argnote_faults); }
}
void hooks_take_arg_notes(std::vector<ArgNote> &out)
{
    long n = arg_n; out.assign(arg_ring, arg_ring + n); arg_n = 0;
}
const char *hooks_arg_tag(int idx) { return idx >= 0 && idx < ARG_TARGETS ? arg_targets[idx].tag : ""; }

// For the hooks whose object matters, the object the game's function was called on is kept until the frame's end,
// in order. Only the address is kept here; nothing is read from it until the pump runs.
static void note(int id, void *self, void *)
{
    InterlockedOr(&hook_flags, 1L << id);
    InterlockedIncrement(&hook_counts[id]);
    if (id >= HOOK_DAMAGE && self) { long n = obj_n; if (n < 512) { obj_ring[n].id = id; obj_ring[n].obj = self; obj_n = n + 1; } }
}
void hooks_take_objects(std::vector<ObjNote> &out)
{
    long n = obj_n; out.assign(obj_ring, obj_ring + n); obj_n = 0;
}

long hooks_take_flags() { return InterlockedExchange(&hook_flags, 0); }

void hooks_register_names()
{
    names_want("Type.resolveClass");
    for (auto &t : targets) names_want(t.name);
    for (auto &t : holds) names_want(t.name);
    for (auto &t : arg_targets) names_want(t.name);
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

// The hold's stub: save the registers, ask hold_query(), restore them. If the answer is 0 (always, outside the
// branch mode) continue into the game's function exactly as a note-only stub does. If it is 1, return false to
// the game's caller without running the function: "not pressed".
static void *make_hold_stub(void ***slot_out)
{
    if (!stub_page) stub_page = (unsigned char *)VirtualAlloc(0, 16384, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
    if (!stub_page || stub_used + 160 > 16384) return 0;
    unsigned char *c = stub_page + stub_used, *s = c;
#define EMIT(...) { unsigned char b[] = { __VA_ARGS__ }; memcpy(c, b, sizeof b); c += sizeof b; }
    EMIT(0x51, 0x52, 0x41, 0x50, 0x41, 0x51, 0x50, 0x41, 0x52, 0x41, 0x53)      // push rcx rdx r8 r9 rax r10 r11
    EMIT(0x48, 0x81, 0xEC, 0x80, 0x00, 0x00, 0x00)                              // sub rsp, 0x80
    for (int i = 0; i < 6; i++) EMIT(0xF3, 0x0F, 0x7F, (unsigned char)(0x44 | (i << 3)), 0x24, (unsigned char)(0x20 + i * 0x10)) // movdqu [rsp+..], xmm0..5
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
    // the hold: all eleven or none. If one cannot be placed the others are taken off again and the branch mode is
    // simply not offered (the route tree on the mod's keys still works).
    void *placed[sizeof holds / sizeof holds[0]]; int np = 0; bool hold_all = true;
    for (auto &t : holds) {
        unsigned long long rva = names_rva(t.name);
        const char *why = 0;
        if (!rva) why = "not found in this version of the game";
        else {
            void **slot = 0; void *stub = make_hold_stub(&slot); void *orig = 0;
            void *target = g.base + rva;
            if (!stub) why = "no room for its stub";
            else if ((st = MH_CreateHook(target, stub, &orig)) != MH_OK) why = MH_StatusToString(st);
            else { *slot = orig; if ((st = MH_EnableHook(target)) != MH_OK) why = MH_StatusToString(st); else placed[np++] = target; }
        }
        if (why) { hold_all = false; log_line("FAULT", "hook on %s not placed: %s", t.name, why); }
        else log_line("hooks", "hook on %s placed at rva %llx (%s: passes straight through unless the branch mode is on)", t.name, rva, t.what);
    }
    if (!hold_all) {
        for (int i = 0; i < np; i++) MH_DisableHook(placed[i]);
        all = false;
        if (!missing.empty()) missing += "; ";
        missing += "branch mode on the mission map (the route tree on the mod's keys still works)";
        log_line("FAULT", "the hold is not complete: its hooks are taken off again and the branch mode is not offered");
    }
    hold_placed = hold_all;
    return all;
}
