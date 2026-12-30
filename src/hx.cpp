// hx.cpp - the game's extension interface (hxcpp's hx_cffi), by name throughout.
//
// The game hands every extension library one function that returns interface functions by name. With them
// the mod reads any object's fields by name and calls any method by name; no memory layouts are used.
// One game function is reached by address, found by its full name in the running executable (names.cpp):
// Type.resolveClass, which turns a class name into the class. The game's own compiled-in script
// interpreter (Flixel's ConsoleUtil over hscript) is reached by name and runs the mod's readers script.
#include "mod.h"

static int (*c_val_id)(const char *);
static value (*c_val_field)(value, int);
static value (*c_val_call0)(value);
static value (*c_val_call1)(value, value);
static value (*c_val_call2)(value, value, value);
static const char *(*c_val_string)(value);
static int (*c_val_strlen)(value);
static value (*c_alloc_string_len)(const char *, int);
static value (*c_alloc_int)(int);
static value (*c_alloc_bool)(bool);
static int (*c_val_type)(value);
static int (*c_val_int)(value);
static int (*c_val_array_size)(value);
static value (*c_val_array_i)(value, int);
static value *(*c_alloc_root)();
static value (*c_alloc_array)(int);
static void (*c_val_array_push)(value, value);
static double (*c_val_float)(value);      // (capture-values, 2026-12-12) optional (hx_bind): hx_num_of below
static bool (*c_val_bool)(value);      // (capture-values, 2026-12-12) optional (hx_bind): hx_num_of below, a boxed Bool (adjustHP's allowDeath)
static value (*c_alloc_empty_object)();      // (perf stage 2, 2026-12-14) optional: the record store's objects (pump.cpp), hx_objects below
static void (*c_alloc_field)(value, int, value);
static value (*c_alloc_float)(double);
static value (*c_val_callN)(value, value *, int);      // (perf/sync-native, 2026-12-22) optional: hx_callN below, the look family's way back with three arguments

bool hx_bind(LoaderFn loader, std::string &missing)
{
    if (!loader) { missing = "the interface itself"; return false; }
#define B(n) *(void **)&c_##n = loader(#n); if (!c_##n) { if (!missing.empty()) missing += ", "; missing += #n; }
    B(val_id) B(val_field) B(val_call0) B(val_call1) B(val_call2) B(val_string) B(val_strlen) B(alloc_string_len)
    B(alloc_int) B(alloc_bool) B(val_type) B(val_int) B(val_array_size) B(val_array_i) B(alloc_root) B(alloc_array) B(val_array_push)
#undef B
    *(void **)&c_val_float = loader("val_float");      // (capture-values, 2026-12-12) optional: hx_num_of reads a boxed Float with it; absent, a Float box is left unread
    *(void **)&c_val_bool = loader("val_bool");      // (capture-values, 2026-12-12) optional: hx_num_of reads a boxed Bool with it (1 or 0); absent, a Bool box is left unread
    *(void **)&c_alloc_empty_object = loader("alloc_empty_object");      // (perf stage 2) optional: absent, the record store is not used (hx_objects)
    *(void **)&c_alloc_field = loader("alloc_field");
    *(void **)&c_alloc_float = loader("alloc_float");
    *(void **)&c_val_callN = loader("val_callN");      // (perf/sync-native) optional: absent, hx_callN answers 0 past two arguments and the look family is not made ready
    return missing.empty();
}
// ==== capture-values (2026-12-12; dev\REBUILD_capture-values_2026-12-12.md) A BOXED NUMBER'S VALUE. A unit's HP (+0xb0) and MP
// (+0xb8) are Dynamic fields (read: Character.adjustMP L1931 adds to the box with the Dynamic add and compares it through the
// box's virtual), so the journal's hooks read them as the game's interface reads a value: its type (hxcpp's valtInt 0xff,
// valtFloat 1), then the Int or Float. Nothing is allocated; the calls are hxcpp's accessors, safe inside a hook's guard.
// A boxed Bool (valtBool 2) reads 1 or 0: Character.adjustHP's allowDeath is one (decomp pool pass 1339, adjustHP's r9)
bool hx_num_of(value v, double *out)
{
    if (!v || !c_val_type) return false;
    int t = c_val_type(v);
    if (t == 0xff) { *out = (double)c_val_int(v); return true; }
    if (t == 1 && c_val_float) { *out = c_val_float(v); return true; }
    if (t == 2 && c_val_bool) { *out = c_val_bool(v) ? 1.0 : 0.0; return true; }
    return false;
}
// ==== end of capture-values' block ====

value hx_str(const char *s) { return c_alloc_string_len(s, (int)strlen(s)); }
value hx_int(int i) { return c_alloc_int(i); }
value hx_bool(bool b) { return c_alloc_bool(b); }
bool hx_is_null(value v) { return !v || c_val_type(v) == 0; }
std::string hx_to_string(value v)
{
    if (!v || c_val_type(v) != 3) return std::string();
    const char *p = c_val_string(v);
    return p ? std::string(p) : std::string();
}
value hx_field(value o, const char *name) { return o ? c_val_field(o, c_val_id(name)) : 0; }
value hx_call0(value f) { return c_val_call0(f); }
value hx_call1(value f, value a) { return c_val_call1(f, a); }
value hx_call2(value f, value a, value b) { return c_val_call2(f, a, b); }
// (perf/sync-native) a call with n arguments: up to two through the calls above, more through the interface's val_callN
value hx_callN(value f, value *a, int n) { return n == 0 ? c_val_call0(f) : n == 1 ? c_val_call1(f, a[0]) : n == 2 ? c_val_call2(f, a[0], a[1]) : c_val_callN ? c_val_callN(f, a, n) : 0; }
bool hx_can_callN() { return c_val_callN != 0; }
bool hx_can_bool() { return c_val_bool != 0; }      // (perf/sync-native, the review of step (b), note 5: the look family reads Bools only with it)
int hx_array_size(value a) { return (a && c_val_type(a) == 5) ? c_val_array_size(a) : 0; }
value hx_array_i(value a, int i) { return c_val_array_i(a, i); }
value hx_array_new() { return c_alloc_array(0); }
void hx_array_push(value a, value v) { c_val_array_push(a, v); }
int hx_int_of(value v) { return v ? c_val_int(v) : 0; }
value *hx_root(value v) { value *r = c_alloc_root(); *r = v; return r; }
// ==== perf stage 2 (2026-12-14) THE RECORD'S OBJECT, MADE HERE: an anonymous object as the readers' {...} makes one (hxcpp's
// alloc_empty_object), its fields set by id through the interface (alloc_field, the object's own field setter), read by id
bool hx_objects() { return c_alloc_empty_object && c_alloc_field && c_alloc_float; }
value hx_obj_new() { return c_alloc_empty_object(); }
int hx_id(const char *name) { return c_val_id(name); }
void hx_set(value o, int id, value v) { c_alloc_field(o, id, v); }
value hx_get(value o, int id) { return o ? c_val_field(o, id) : 0; }
value hx_float(double d) { return c_alloc_float(d); }
int hx_type(value v) { return v ? c_val_type(v) : 0; }
// a push onto a list, and whether it took. The interface's val_array_push does nothing to a list the readers made with []
// (seen live, 2026-12-14: the readers' records list stayed empty and no jn_rec row reached the rows list); it works on a
// list made here (hx_array_new), and reads work on both. So native code writes only into lists it made (dev\PLAN_perf.md,
// stage 6's rules), and this says when a list was not one: false, the list did not grow. (The list's own push method,
// called through val_ocall1, was the way onto a reader's list until the stage 2 reviews; never seen to work in the game, it
// is gone: pump.cpp's hand-off makes a parent's kids list afresh instead, and leaves a records list it cannot add to.)
bool hx_push(value a, value v)
{
    if (!a || c_val_type(a) != 5) return false;
    int n = c_val_array_size(a); c_val_array_push(a, v);
    return c_val_array_size(a) == n + 1;
}
// ==== end of perf stage 2's block ====

// ---- Type.resolveClass, the one call by address (found by name per build) ----
struct HxStr { int len; int pad; const char *s; };
static unsigned long long resolve_rva;
bool hx_set_resolver(unsigned long long rva) { resolve_rva = rva; return rva != 0; }
value hx_resolve_class(const char *name)
{
    if (!resolve_rva) return 0;
    value sv = hx_str(name);
    HxStr hs; hs.len = c_val_strlen(sv); hs.pad = 0; hs.s = c_val_string(sv);
    void *outp = 0;
    typedef void **(*ResolveFn)(void **, HxStr *);
    ResolveFn f = (ResolveFn)(g.base + resolve_rva);
    f(&outp, &hs);
    return outp;
}

// ---- the game's script interpreter ----
static value g_Std, g_Console;
static value *root_run, *root_string;

bool hx_console_init(std::string &why)
{
    g_Std = hx_resolve_class("Std");
    g_Console = hx_resolve_class("flixel.system.debug.console.ConsoleUtil");
    if (!g_Std) { why = "the class Std"; return false; }
    if (!g_Console) { why = "the game's script interpreter (flixel.system.debug.console.ConsoleUtil)"; return false; }
    value init = hx_field(g_Console, "init"), reg = hx_field(g_Console, "registerObject"), run = hx_field(g_Console, "runCommand"), str = hx_field(g_Std, "string");
    if (hx_is_null(init) || hx_is_null(reg) || hx_is_null(run) || hx_is_null(str)) { why = "ConsoleUtil.init, registerObject or runCommand"; return false; }
    hx_call0(init);
    static const char *classes[][2] = {
        {"Type", "Type"}, {"Reflect", "Reflect"}, {"Std", "Std"}, {"Math", "Math"}, {"StringTools", "StringTools"},
        {"Lambda", "Lambda"}, {"FlxG", "flixel.FlxG"}, {"Reg", "Reg"},
        {"Chrome", "timegame.ui.Chrome"}, {"InputHandler", "timegame.InputHandler"},
        {"GlobalOptions", "timegame.GlobalOptions"}, {"Unlocks", "timegame.Unlocks"}, {0, 0}};
    for (int i = 0; classes[i][0]; i++) {
        value c = hx_resolve_class(classes[i][1]);
        if (!c) { if (!why.empty()) why += ", "; why += std::string("the class ") + classes[i][1]; continue; }
        hx_call2(reg, hx_str(classes[i][0]), c);
    }
    root_run = hx_root(run); root_string = hx_root(str);
    return why.empty();
}

value hx_eval_value(const std::string &src)
{
    if (!root_run) return 0;
    return hx_call1(*root_run, hx_str(src.c_str()));
}

std::string hx_eval(const std::string &src)
{
    if (!root_run) return "ERR: the script interpreter is not ready";
    value r = hx_eval_value(src);
    value s = hx_call1(*root_string, r);
    const char *p = s ? c_val_string(s) : 0;
    return p ? std::string(p) : std::string("null");
}
// == perf stage 6 == (the replay inputs in the dll, pump.cpp) a value as the game's own Std.string makes it: a String
value hx_string_of(value v) { return root_string ? hx_call1(*root_string, v) : 0; }

// ---- what a Haxe exception says ----
// The game's runtime throws a C++ object of its class "Dynamic", which holds one pointer to the thrown value.
// A class of the same name and shape here lets a catch clause receive it, so a fault can be logged in words.
class Dynamic { public: void *mPtr; };
std::string hx_guard(void (*fn)(void *), void *arg)
{
    try { fn(arg); return std::string(); }
    catch (Dynamic &d) {
        try { if (root_string && d.mPtr) { value sv = hx_call1(*root_string, d.mPtr); const char *p = sv ? c_val_string(sv) : 0; return p && *p ? std::string(p) : std::string("an exception with no text"); } } catch (...) {}
        return "an exception";
    }
    catch (...) { return "an exception of an unknown kind"; }
}
