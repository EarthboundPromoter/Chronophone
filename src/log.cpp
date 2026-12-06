// log.cpp - the mod's own log, beside the library. Chronophone.log is this run's; the four runs before it are kept
// as Chronophone.1.log (the last run) to Chronophone.4.log (four runs back), so a crashed run's log survives a few
// relaunches. One line per event worth keeping and, when speech_log is on, per spoken line.
//
// One handle stays open for the whole run (review E1: the file used to be opened and closed for every line). Lines
// are held in memory and written together once per frame, from the frame flip (log_frame_end). A FAULT line is
// written at once; so is everything before the frame flip is wrapped (start-up, or a mod that never starts). A fault
// that nothing in the game catches writes the held lines and one line saying where it struck, and the exit writes
// what is left and a closing line, so a log without that closing line ended in a crash or a forced stop. The file is
// written with WriteFile: what is written survives the process ending. Lines end in CR LF, as before.
#include "mod.h"
#include <stdarg.h>

static const int LOG_KEEP = 4;                     // the runs kept besides this one: Chronophone.1.log to .4.log
static HANDLE logh = INVALID_HANDLE_VALUE;
static CRITICAL_SECTION log_cs; static bool log_ready;
static std::string held;                           // lines not yet in the file (under log_cs)
static volatile long per_frame;                    // 1 once the frame flip writes the held lines each frame
static DWORD frame_thread;                         // the game's own thread, the one that runs the frame flip

std::wstring path_w(const std::string &s)
{
    // the mod holds its paths as UTF-8; text that is not valid UTF-8 (a settings file saved in the system's code
    // page) is read in that code page
    if (s.empty()) return std::wstring();
    UINT cp = CP_UTF8; DWORD fl = MB_ERR_INVALID_CHARS;
    int n = MultiByteToWideChar(cp, fl, s.data(), (int)s.size(), 0, 0);
    if (n <= 0) { cp = CP_ACP; fl = 0; n = MultiByteToWideChar(cp, fl, s.data(), (int)s.size(), 0, 0); }
    if (n <= 0) return std::wstring();
    std::wstring w((size_t)n, L'\0');
    MultiByteToWideChar(cp, fl, s.data(), (int)s.size(), &w[0], n);
    return w;
}

// one line as the file holds it: "hh:mm:ss.mmm f<frame> <kind> <text>", CR LF (a line break inside the text too)
static size_t format_line(char *out, size_t cap, const char *kind, const char *text)
{
    SYSTEMTIME t; GetLocalTime(&t);
    int h = _snprintf(out, cap - 3, "%02d:%02d:%02d.%03d f%ld %s ", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds, g.frames, kind);
    size_t n = h < 0 ? 0 : (size_t)h;
    for (const char *p = text; *p && n + 5 <= cap; p++) { if (*p == '\n') out[n++] = '\r'; out[n++] = *p; }
    out[n++] = '\r'; out[n++] = '\n'; out[n] = 0;
    return n;
}

static void write_raw(const char *p, size_t left)
{
    DWORD w = 0;
    while (left && WriteFile(logh, p, (DWORD)(left > (1u << 20) ? (1u << 20) : left), &w, 0) && w) { p += w; left -= w; }
}
static void write_held()     // under log_cs
{
    if (!held.empty() && logh != INVALID_HANDLE_VALUE) write_raw(held.data(), held.size());
    held.clear();
}

static std::wstring log_name(const std::wstring &dir, int i)
{
    wchar_t t[32];
    if (i) _snwprintf(t, 32, L"Chronophone.%d.log", i); else wcscpy(t, L"Chronophone.log");
    return dir + t;
}
static bool try_dir(const std::wstring &dir)
{
    // every kept run moves back one place, the oldest kept one replaced: 3 to 4, 2 to 3, 1 to 2, this file to 1. A
    // file another program holds open stays where it is; if that is Chronophone.log, this run is added to its end.
    for (int i = LOG_KEEP - 1; i >= 0; i--) MoveFileExW(log_name(dir, i).c_str(), log_name(dir, i + 1).c_str(), MOVEFILE_REPLACE_EXISTING);
    HANDLE h = CreateFileW(log_name(dir, 0).c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, 0, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if (h == INVALID_HANDLE_VALUE) return false;
    logh = h;
    return true;
}

// ---- a fault nothing caught: the held lines and where it struck, then the game's own handling as before ----
static LPTOP_LEVEL_EXCEPTION_FILTER prev_filter;
static bool lock_briefly()   // the thread that faulted may be waiting on one that holds the lock for a moment
{
    for (int i = 0; i < 50; i++) { if (TryEnterCriticalSection(&log_cs)) return true; Sleep(2); }
    return false;
}
static LONG WINAPI on_crash(EXCEPTION_POINTERS *ep)
{
    static volatile long once;
    if (!InterlockedExchange(&once, 1) && logh != INVALID_HANDLE_VALUE) {
        EXCEPTION_RECORD *er = ep ? ep->ExceptionRecord : 0;
        void *at = er ? er->ExceptionAddress : 0;
        char where[MAX_PATH * 3 + 48] = "an unknown place", what[96] = "", text[MAX_PATH * 3 + 400], line[MAX_PATH * 3 + 520];
        HMODULE m = 0;
        if (at && GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCWSTR)at, &m) && m) {
            wchar_t w[MAX_PATH]; DWORD n = GetModuleFileNameW(m, w, MAX_PATH); const wchar_t *b = L"?";
            if (n && n < MAX_PATH) { const wchar_t *s = wcsrchr(w, L'\\'); b = s ? s + 1 : w; }
            char nm[MAX_PATH * 3]; if (!WideCharToMultiByte(CP_UTF8, 0, b, -1, nm, sizeof nm, 0, 0)) strcpy(nm, "?");
            _snprintf(where, sizeof where - 1, "%s+0x%llx", nm, (unsigned long long)((char *)at - (char *)m)); where[sizeof where - 1] = 0;
        } else if (at) _snprintf(where, sizeof where - 1, "address %p", at);
        if (er && er->ExceptionCode == EXCEPTION_ACCESS_VIOLATION && er->NumberParameters >= 2)
            _snprintf(what, sizeof what - 1, " (%s address %llx)", er->ExceptionInformation[0] == 1 ? "writing" : er->ExceptionInformation[0] == 8 ? "running" : "reading", (unsigned long long)er->ExceptionInformation[1]);
        DWORD me = GetCurrentThreadId();
        _snprintf(text, sizeof text - 1, "the game stopped on a fault that nothing caught: code %08lx%s at %s, on %s (thread %lu). Every line the mod held is above.",
                  er ? er->ExceptionCode : 0, what, where, !frame_thread ? "a thread, before the first frame" : me == frame_thread ? "the game's own thread" : "another thread, not the game's own", me);
        text[sizeof text - 1] = 0;
        size_t n = format_line(line, sizeof line, "FAULT", text);
        if (lock_briefly()) { write_held(); write_raw(line, n); LeaveCriticalSection(&log_cs); }
        else write_raw(line, n);   // the held lines are left alone: another thread is in the middle of changing them
    }
    return prev_filter ? prev_filter(ep) : EXCEPTION_CONTINUE_SEARCH;
}

void log_open()
{
    if (log_ready) return;
    InitializeCriticalSection(&log_cs); log_ready = true;
    if (!try_dir(g.own_dirw)) {
        wchar_t alt[MAX_PATH]; DWORD n = GetEnvironmentVariableW(L"LOCALAPPDATA", alt, MAX_PATH - 40);
        if (n && n < MAX_PATH - 40) { std::wstring d = std::wstring(alt) + L"\\Chronophone\\"; CreateDirectoryW(d.c_str(), 0); try_dir(d); }
    }
    if (logh == INVALID_HANDLE_VALUE) return;
    prev_filter = SetUnhandledExceptionFilter(on_crash);
    SYSTEMTIME t; GetLocalTime(&t);
    log_line("log", "Chronophone.log is the log of this run of the game, begun %04d-%02d-%02d. Chronophone.1.log is the run before it, Chronophone.2.log the one before that, and so on to Chronophone.%d.log. After a crash, the crashed run is Chronophone.1.log once the game has been started again.",
             t.wYear, t.wMonth, t.wDay, LOG_KEEP);
}

void log_line(const char *kind, const char *fmt, ...)
{
    if (!log_ready || logh == INVALID_HANDLE_VALUE) return;
    char text[4096]; va_list ap; va_start(ap, fmt); _vsnprintf(text, sizeof text - 1, fmt, ap); va_end(ap); text[sizeof text - 1] = 0;
    char line[8400]; size_t n = format_line(line, sizeof line, kind, text);
    bool now = !per_frame || strcmp(kind, "FAULT") == 0;
    EnterCriticalSection(&log_cs);
    held.append(line, n);
    if (now || held.size() > 65536) write_held();
    LeaveCriticalSection(&log_cs);
}

void log_frame_end()
{
    if (!log_ready) return;
    if (!per_frame) { frame_thread = GetCurrentThreadId(); InterlockedExchange(&per_frame, 1); }
    EnterCriticalSection(&log_cs); write_held(); LeaveCriticalSection(&log_cs);
}

// the process is ending (DllMain): its other threads are gone, and one may have gone while holding the lock
void log_exit()
{
    if (!log_ready || logh == INVALID_HANDLE_VALUE) return;
    bool locked = TryEnterCriticalSection(&log_cs) != 0;
    write_held();
    char line[200]; size_t n = format_line(line, sizeof line, "log", "the game closed; the log ends here.");
    write_raw(line, n);
    if (locked) LeaveCriticalSection(&log_cs);
}
