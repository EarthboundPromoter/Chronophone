// main.cpp - the loader and the pass-through.
//
// The loader method: this library is named lime.dll. The game's engine (hxcpp) looks for "lime.dll" before its
// own "lime.ndll" when it loads its Lime engine library by name, so the game loads this file with no shipped
// file renamed or changed. This library loads the real lime.ndll from the game's folder and passes every one
// of the 817 named functions straight through to it. One of them is wrapped: the frame flip, which the game
// calls once per frame on its own thread; the mod's pump runs there. Nothing in the game's files is modified.
#include "mod.h"

Mod g;

typedef void *(*PrimeFn)(const char *);

static void load_real()
{
    if (g.real) return;
    std::wstring p = std::wstring(g.game_dirw) + L"lime.ndll";   // wide: a game folder outside the system code page works (review B10)
    g.real = LoadLibraryW(p.c_str());
}

// ---- the Lime function list check (fail loudly on updates) ----
// Every name ending "__prime" that the shipped lime.ndll offers must also be offered here, or the game would
// stop when it asks for one this library has never heard of. Counted at load and said in speech if any is missing.
static int lime_missing(std::string &first)
{
    if (!g.real) return -1;
    unsigned char *b = (unsigned char *)g.real;
    IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(b + ((IMAGE_DOS_HEADER *)b)->e_lfanew);
    IMAGE_DATA_DIRECTORY d = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
    if (!d.VirtualAddress) return -1;
    IMAGE_EXPORT_DIRECTORY *e = (IMAGE_EXPORT_DIRECTORY *)(b + d.VirtualAddress);
    DWORD *names = (DWORD *)(b + e->AddressOfNames);
    int missing = 0, primes = 0;
    for (DWORD i = 0; i < e->NumberOfNames; i++) {
        const char *n = (const char *)(b + names[i]);
        size_t L = strlen(n);
        if (L < 7 || strcmp(n + L - 7, "__prime") != 0) continue;
        primes++;
        if (!GetProcAddress(g.self, n)) { if (!missing) first = n; missing++; }
    }
    log_line("loader", "the game's lime.ndll offers %d engine functions; %d unknown to this library", primes, missing);
    return missing;
}

// ---- the wrapped function: the frame flip ----
static void (*real_flip)(value) = 0;
static void my_flip(value window)
{
    InterlockedIncrement(&g.frames);
    __try { pump_tick(); }
    __except (EXCEPTION_EXECUTE_HANDLER) { static int said; if (!said++) log_line("FAULT", "the pump faulted (code %lx) at frame %ld", GetExceptionCode(), g.frames); }
    log_frame_end();                              // the frame's log lines go to the file in one write
    real_flip(window);
}

extern "C" {

__declspec(dllexport) void hx_set_loader(LoaderFn loader)
{
    load_real();
    g.loader = loader;
    typedef void (*SetLoader)(LoaderFn);
    SetLoader real = g.real ? (SetLoader)GetProcAddress(g.real, "hx_set_loader") : 0;
    if (real) real(loader);

    static bool once;
    if (once) return;
    once = true;
    log_open();
    log_line("loader", "%s %s%s loaded into pid %lu from %s", TBA_NAME, TBA_VERSION, g.dev ? " (dev build)" : "", GetCurrentProcessId(), g.own_dir);
    log_line("loader", "the game's own engine library %slime.ndll -> %p; extension interface %p", g.game_dir, (void *)g.real, (void *)loader);
    settings_load();
    bool spoke = speech_open();
    if (!g.real) { g.failed = true; speech_direct(TBA_NAME ": the game's own lime.ndll could not be loaded. The game cannot start with the mod installed.", true); return; }
    std::string first; int miss = lime_missing(first);
    if (miss > 0) {
        char t[400]; _snprintf(t, sizeof t, TBA_NAME ": the game's engine library has changed. %d of its functions are unknown to this version of the mod, the first being %s. The game may stop at start. The mod needs an update.", miss, first.c_str());
        speech_direct(t, true);
    }
    std::string missing;
    if (!hx_bind(loader, missing)) {
        g.failed = true;
        log_line("FAULT", "the game's extension interface lacks %s", missing.c_str());
        speech_direct(std::string(TBA_NAME ": this version of the game is not supported. Its extension interface lacks ") + missing + ". The mod will stay silent.", true);
        return;
    }
    (void)spoke;
    hooks_register_names();
    // The name scan runs here, on the game's own thread, before the game has made its window (2026-12-06, a player's
    // start-up deadlock: on its own thread the scan ran during the very stretch in which the game makes its window and
    // loads the graphics driver, and the game hung there, the driver's loader and the heap waiting on each other across
    // the two threads). About 130 ms more at start; the release build now starts no thread of its own. The private test
    // builds start their own threads at the first frame instead (pump_tick), after the window exists.
    names_scan();
}

#define FWD(n) __declspec(dllexport) void *n(const char *sig) { \
    static PrimeFn real = 0; load_real(); \
    if (!real && g.real) real = (PrimeFn)GetProcAddress(g.real, #n); \
    return real ? real(sig) : 0; }
#include "exports.inc"
#undef FWD

__declspec(dllexport) void *lime_window_context_flip__prime(const char *sig)
{
    load_real();
    PrimeFn real = g.real ? (PrimeFn)GetProcAddress(g.real, "lime_window_context_flip__prime") : 0;
    void *abstractPtr = real ? real(sig) : 0;
    if (!abstractPtr || !g.loader || g.failed) return abstractPtr;
    // The real answer is an hxcpp abstract holding the function's address. The mod hands back the same kind
    // of object holding its own function, which runs the pump and then calls the real flip.
    typedef void *(*DataFn)(value);
    DataFn val_data = (DataFn)g.loader("val_data");
    typedef value (*AllocAbs)(void *, void *);
    AllocAbs alloc_abstract = (AllocAbs)g.loader("alloc_abstract");
    if (!val_data || !alloc_abstract) { log_line("FAULT", "frame flip not wrapped: interface lacks val_data or alloc_abstract"); return abstractPtr; }
    *(void **)&real_flip = val_data(abstractPtr);
    log_line("loader", "frame flip wrapped; real %p", (void *)real_flip);
    if (!real_flip) return abstractPtr;
    return alloc_abstract((void *)(uintptr_t)(0x100 + 2), (void *)&my_flip);
}

} // extern "C"

BOOL WINAPI DllMain(HINSTANCE h, DWORD why, LPVOID)
{
    if (why == DLL_PROCESS_ATTACH) {
        DisableThreadLibraryCalls(h);
        g.self = h;
        // the two folders by their wide names (review B10: an ANSI name breaks outside the system code page), and in UTF-8
        GetModuleFileNameW(h, g.own_dirw, MAX_PATH);
        wchar_t *s = wcsrchr(g.own_dirw, L'\\'); if (s) s[1] = 0;
        GetModuleFileNameW(NULL, g.game_dirw, MAX_PATH);
        s = wcsrchr(g.game_dirw, L'\\'); if (s) s[1] = 0;
        WideCharToMultiByte(CP_UTF8, 0, g.own_dirw, -1, g.own_dir, sizeof g.own_dir, 0, 0);
        WideCharToMultiByte(CP_UTF8, 0, g.game_dirw, -1, g.game_dir, sizeof g.game_dir, 0, 0);
        g.base = (unsigned char *)GetModuleHandleA(NULL);
    } else if (why == DLL_PROCESS_DETACH) {
        log_exit();                                    // the game is closing: the log's held lines, and its closing line
    }
    return TRUE;
}
