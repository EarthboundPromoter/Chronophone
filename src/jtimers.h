// jtimers.h - the hooks' timer links (hooks.cpp jn_tab; perf stage 6, THE TIMERS' ENDS, dev\PLAN_stage6.md sections 16.6
// and 16.6.1). A timer started under battle code is linked: its object, its start record's stamp, whether a reader watches
// it, and whether it has ended. Here alone so the test library (build.cmd test, src\jnat.cpp jtt_*) runs the same decisions
// as lime.dll: hooks.cpp keeps the table, the slot choice and the end notes.
// Ended: FlxTimer.cancel ran on it (its last loop, or cancelled unfinished), watched or not; only a new start of the object
// (jtab_put) gives the place afresh. A watch of an ended link is refused (the timerends review of 2026-12-22, finding 1: a
// cancel of an unwatched timer left its link as if live, a later watch was answered yes, and no end note could ever come)
#pragma once

struct JTimer { void *timer; long stamp; bool watch; bool ended; };

// a new link in place p (FlxTimer.start: hooks.cpp note_journal, JN_START)
inline void jtab_put(JTimer &p, void *timer, long stamp, bool watch) { p.timer = timer; p.stamp = stamp; p.watch = watch; p.ended = false; }
// FlxTimer.cancel of timer: its link (one a timer: a start clears the object's old link first) marked ended, its watch gone.
// True when it was watched: its waiters' end note is to be made, of the start record's stamp put in stamp. False: no link,
// or not watched (no note and no stamp, as before); a second cancel of an ended link finds it unwatched
inline bool jtab_cancel(JTimer *t, int n, const void *timer, long &stamp)
{
    if (!timer) return false;
    for (int k = 0; k < n; k++) if (t[k].timer == timer) {
        bool w = t[k].watch; t[k].watch = false; t[k].ended = true; stamp = t[k].stamp; return w;
    }
    return false;
}
// a reader waits on the timer whose start record has this stamp: 1 watched, its end will be noted; 0 no link; 2 its link
// ended already (no end note will come: the reader polls it, and finds it gone)
inline int jtab_watch(JTimer *t, int n, long stamp)
{
    for (int k = 0; k < n; k++) if (t[k].timer && t[k].stamp == stamp) {
        if (t[k].ended) return 2;
        t[k].watch = true; return 1;
    }
    return 0;
}
