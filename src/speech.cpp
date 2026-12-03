// speech.cpp - the speech service: Prism in process, the frame's hold-and-flush, the stop on player input,
// and the speech history.
//
// Prism is loaded by full path from this library's own folder and bound by name, so nothing links to it.
// Lines produced during a frame are held and go out at the frame's end, in order, each as its own utterance;
// the screen reader queues them. Only the first of a frame may interrupt, and it does when any line of the
// frame came from a focus change. Any player input stops everything (speech_stop), and what the input caused
// speaks next. Every line the mod produces goes into the history when it is produced, so a line that a key
// press cut off before it was heard is still there to review.
#include "mod.h"
#pragma warning(push)
#pragma warning(disable : 4309)
#include "prism.h"
#pragma warning(pop)

typedef PrismConfig(PRISM_CALL *f_config_init)(void);
typedef PrismContext *(PRISM_CALL *f_init)(PrismConfig *);
typedef void(PRISM_CALL *f_shutdown)(PrismContext *);
typedef PrismBackend *(PRISM_CALL *f_create_best)(PrismContext *);
typedef void(PRISM_CALL *f_backend_free)(PrismBackend *);
typedef const char *(PRISM_CALL *f_backend_name)(PrismBackend *);
typedef PrismError(PRISM_CALL *f_speak)(PrismBackend *, const char *, bool);
typedef PrismError(PRISM_CALL *f_stop)(PrismBackend *);
typedef const char *(PRISM_CALL *f_error_string)(PrismError);

static struct {
    HMODULE lib; f_config_init config_init; f_init init; f_shutdown shutdown; f_create_best create_best; f_backend_free backend_free;
    f_backend_name backend_name; f_speak speak; f_stop stop; f_error_string error_string; PrismContext *ctx; PrismBackend *be;
} P;

volatile long speech_mute_out = 0;
volatile long speech_out_calls = 0;   // lines handed to Prism since the start (dev checks read it: 0 while muted)

struct Held { std::string why, text; bool interrupt; };
static std::vector<Held> held;

struct HistEntry { unsigned n; std::string why, text; bool interrupt; unsigned long long ms; long frame; };   // ms and frame: when the line was produced (read only by the dev bridge)
static std::vector<HistEntry> hist;   // oldest first
static unsigned hist_n;               // count of lines ever produced (the tap's cursor)
static int hist_cursor = -1;          // -1: at the newest line
static CRITICAL_SECTION hist_cs; static bool hist_ready;

bool speech_open()
{
    if (!hist_ready) { InitializeCriticalSection(&hist_cs); hist_ready = true; }
    std::string path = std::string(g.own_dir) + "prism.dll";
    P.lib = LoadLibraryExA(path.c_str(), 0, LOAD_WITH_ALTERED_SEARCH_PATH);
    if (!P.lib) { log_line("speech", "prism.dll not loadable from %s (error %lu)", path.c_str(), GetLastError()); return false; }
#define S(field, name) P.field = (decltype(P.field))GetProcAddress(P.lib, name); if (!P.field) { log_line("speech", "prism.dll lacks %s", name); return false; }
    S(config_init, "prism_config_init") S(init, "prism_init") S(shutdown, "prism_shutdown") S(create_best, "prism_registry_create_best")
    S(backend_free, "prism_backend_free") S(backend_name, "prism_backend_name") S(speak, "prism_backend_speak") S(stop, "prism_backend_stop")
    S(error_string, "prism_error_string")
#undef S
    PrismConfig cfg = P.config_init(); P.ctx = P.init(&cfg);
    if (!P.ctx) { log_line("speech", "Prism did not initialize"); return false; }
    P.be = P.create_best(P.ctx);
    if (!P.be) { log_line("speech", "no screen reader or speech backend available"); return false; }
    log_line("speech", "Prism backend: %s", P.backend_name(P.be));
    return true;
}

void speech_close()
{
    if (P.be) P.backend_free(P.be);
    if (P.ctx) P.shutdown(P.ctx);
    P.be = 0; P.ctx = 0;
}

// A rough clock of how long the screen reader still has to talk: each line adds its length at the assumed rate.
// Used only to keep battle speech from piling up without end (see speech_flush).
static double busy_until;
static void out(const std::string &text, bool interrupt)
{
    double now = (double)GetTickCount64();
    if (interrupt || busy_until < now) busy_until = now;
    busy_until += (double)text.size() * 1000.0 / (settings.speech_rate > 0 ? settings.speech_rate : 25);
    if (!P.be || speech_mute_out || text.empty()) return;
    InterlockedIncrement(&speech_out_calls);
    PrismError r = P.speak(P.be, text.c_str(), interrupt);
    if (r != PRISM_OK) log_line("speech", "speak returned %d (%s)", (int)r, P.error_string(r));
}

static void record(const char *why, bool interrupt, const std::string &text)
{
    EnterCriticalSection(&hist_cs);
    HistEntry e; e.n = ++hist_n; e.why = why ? why : ""; e.text = text; e.interrupt = interrupt; e.ms = GetTickCount64(); e.frame = g.frames;
    hist.push_back(e);
    if ((int)hist.size() > settings.history_size) hist.erase(hist.begin(), hist.begin() + (hist.size() - settings.history_size));
    hist_cursor = -1;
    LeaveCriticalSection(&hist_cs);
    if (settings.speech_log) log_line("SAID", "[%s]%s %s", why ? why : "", interrupt ? " (interrupt)" : "", text.c_str());
}

void speech_hold(const char *why, bool interrupt, const std::string &text)
{
    if (text.empty()) return;
    Held h; h.why = why ? why : ""; h.text = text; h.interrupt = interrupt;
    held.push_back(h);
}

// After the start-up greeting nothing interrupts until the player's first input, so the first menu's line
// follows the greeting instead of cutting it off (the same rule as Augury's deferred interrupts).
static bool defer_interrupts;
void speech_defer_interrupts() { defer_interrupts = true; }

volatile long speech_cap_on;
void speech_flush()
{
    if (held.empty()) return;
    bool interrupt = false;
    for (auto &h : held) if (h.interrupt) interrupt = true;
    if (defer_interrupts) interrupt = false;
    bool first_done = false;
    for (size_t i = 0; i < held.size(); i++) {
        // A missile volley's lines the readers were holding for its last missile when the player pressed a key: they
        // were due before the key, which stops everything queued, so they go to the history only, as lines the key had
        // cut off would.
        if (held[i].why == "combat-unspoken") { record("combat-unspoken", false, held[i].text); continue; }
        bool first = !first_done && interrupt; first_done = true;
        // Battle lines beyond the allowed backlog are kept in the history (marked "unspoken") and not sent to be
        // spoken, until speech catches up. Nothing is lost; a fast battle cannot build an endless queue.
        if (!first && speech_cap_on && held[i].why == "combat" && busy_until - (double)GetTickCount64() > settings.combat_backlog * 1000.0) { record("combat-unspoken", false, held[i].text); continue; }
        record(held[i].why.c_str(), first, held[i].text);
        out(held[i].text, first);
    }
    held.clear();
}

void speech_direct(const std::string &text, bool interrupt)
{
    record("direct", interrupt, text);
    out(text, interrupt);
}

void speech_stop()
{
    defer_interrupts = false; busy_until = 0;
    if (P.be && !speech_mute_out) P.stop(P.be);
}

// ---- the history's keys. Reviewing never adds to the history; every press speaks. ----
static void say_review(const char *edge, int i)
{
    std::string t;
    EnterCriticalSection(&hist_cs);
    if (hist.empty()) t = "No speech yet.";
    else { if (edge) { t = edge; t += " "; } t += hist[i].text; }
    LeaveCriticalSection(&hist_cs);
    if (settings.speech_log) log_line("REVIEW", "%s", t.c_str());
    out(t, true);
}
void history_prev()
{
    int n = (int)hist.size(); if (!n) { say_review(0, 0); return; }
    int c = hist_cursor < 0 ? n - 1 : hist_cursor;
    if (c == 0) { hist_cursor = 0; say_review("Oldest.", 0); return; }
    hist_cursor = c - 1; say_review(0, hist_cursor);
}
void history_next()
{
    int n = (int)hist.size(); if (!n) { say_review(0, 0); return; }
    int c = hist_cursor < 0 ? n - 1 : hist_cursor;
    if (c >= n - 1) { hist_cursor = -1; say_review("Newest.", n - 1); return; }
    hist_cursor = c + 1; say_review(0, hist_cursor);
}
void history_newest()
{
    int n = (int)hist.size(); hist_cursor = -1; say_review(0, n ? n - 1 : 0);
}
void history_repeat()
{
    int n = (int)hist.size(); say_review(0, n ? (hist_cursor < 0 ? n - 1 : hist_cursor) : 0);
}

