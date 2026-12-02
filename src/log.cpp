// log.cpp - the mod's own log, beside the library: Chronophone.log, with the previous run kept as
// Chronophone.1.log. One line per event worth keeping and, when speech_log is on, per spoken line.
#include "mod.h"
#include <share.h>
#include <stdarg.h>

static char logpath[MAX_PATH + 40];
static CRITICAL_SECTION log_cs; static bool log_ready;

static bool try_dir(const char *dir)
{
    char a[MAX_PATH + 40], b[MAX_PATH + 40];
    _snprintf(a, sizeof a, "%sChronophone.log", dir);
    _snprintf(b, sizeof b, "%sChronophone.1.log", dir);
    DeleteFileA(b); MoveFileA(a, b);
    FILE *f = _fsopen(a, "a", _SH_DENYNO);
    if (!f) return false;
    fclose(f); strcpy(logpath, a);
    return true;
}

void log_open()
{
    if (log_ready) return;
    InitializeCriticalSection(&log_cs); log_ready = true;
    if (try_dir(g.own_dir)) return;
    char alt[MAX_PATH]; DWORD n = GetEnvironmentVariableA("LOCALAPPDATA", alt, MAX_PATH - 40);
    if (n && n < MAX_PATH - 40) { strcat(alt, "\\Chronophone\\"); CreateDirectoryA(alt, 0); try_dir(alt); }
}

void log_line(const char *kind, const char *fmt, ...)
{
    if (!log_ready || !logpath[0]) return;
    char text[4096]; va_list ap; va_start(ap, fmt); _vsnprintf(text, sizeof text - 1, fmt, ap); va_end(ap); text[sizeof text - 1] = 0;
    SYSTEMTIME t; GetLocalTime(&t);
    EnterCriticalSection(&log_cs);
    FILE *f = _fsopen(logpath, "a", _SH_DENYNO);
    if (f) { fprintf(f, "%02d:%02d:%02d.%03d f%ld %s %s\n", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds, g.frames, kind, text); fclose(f); }
    LeaveCriticalSection(&log_cs);
}
