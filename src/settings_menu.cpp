// settings_menu.cpp - the settings menu (owner, 2026-12-07): Chronophone's settings changed in the game, from any
// screen, with key_settings (Ctrl+O), each change applied and saved to Chronophone.ini at once.
//
// THE MENU. Two levels: the five sections, and a section's settings. Up and Down move through a list and go round from
// one end to the other, as the game's menus do (timegame.ui.Chrome.update, read: up from the first option goes to
// the last, L993 to L1004, and down from the last to the first, L1011 to L1021). Enter opens a section; Escape goes back
// a level, and at the top closes the menu; key_settings closes it from anywhere in it. Left and Right change the
// highlighted setting's value, in the order the table lists the values; values do not go round: at either end the value
// and its first panel line are said again. Where a key has nothing to do (Left and Right on a section, Enter on a
// setting) the highlighted line is said again, so no press is dead (the edge repeat's rule, 2026-12-03). The menu opens
// on its top level with the section last highlighted in this session (Battle the first time); a section opens on its
// first setting.
//
// A CHANGE. The setting's field is set, the whole Chronophone.ini is written again (settings_save: every setting, every
// key_ line and map_points_of_interest as they are in memory, each with the comment line the writer gives it), and the settings
// the readers follow are handed to them again (pump_push_settings). Everything else the library reads, it reads at the
// moment of use (compose.cpp, speech.cpp, the pump's panel lease), so every setting applies at once but two, which only
// the game's start reads: greeting (pump.cpp, startup) and update_check (update.cpp). Their panels say so.
//
// THE PANEL. A setting's panel: the line for its current value, its note if it has one, "Default: X." (the initialiser's
// value, settings_find), and "Chronophone.ini: name.". Its first line is said after the setting's line when it is
// highlighted, and after the value when it changes, and the review then stands on it. A section's panel is one line,
// its settings' names, not said by itself. The panel review's four keys as bound (key_panel_line_back,
// key_panel_line_forward, key_panel_jump_top, key_panel_jump_bottom: Home, End, Ctrl+Home, Ctrl+End by default), and
// Ctrl+Up and Ctrl+Down whatever panel_ctrl_arrows says, review it as the readers' panel review does (panels.hx,
// tba_prKey): after the highlight moves, the first press reads the top line; "Top." or "Bottom." before the line where
// there is none further; the two jumps add the line's place, "1 of 4", as Positions allows.
//
// THE WORDS. Every spoken text below is the table approved by the owner on 2026-12-07. "N of M" follows Positions and the
// section's name on entering it follows Titles, as everywhere in the mod. Each key gives one line, and the same event the
// same line every time; it goes out at the frame's end like every line, as the menu's ("settings"), and while the menu
// is open nothing else is spoken (speech.cpp, speech_menu_quiet: the game's and the readers' lines go to the speech
// history unspoken) and the game gets no input (keys.cpp, THE SETTINGS MENU'S HOLD ON INPUT). Closing says "Settings
// closed." and then the game's current line as the repeat key gives it: the newest line of the speech history that is
// not the menu's.
#include "mod.h"

struct MenuVal { int v; const char *word; const char *line; };
struct MenuItem { const char *label; const char *name; const char *note; int n; MenuVal vals[3]; };   // n 0: the speech history's steps (history_lines)
struct MenuSection { const char *name; const MenuItem *items; int n; };

static const MenuItem battle_items[] = {
    { "Battle speech", "combat_verbosity", 0, 3, {
        { 1, "Brief", "Skills used, and units downed, killed or joining." },
        { 2, "Detailed", "Adds every hit, heal and miss, effects gained and lost, and words such as Resisted." },
        { 3, "Full", "Adds the attribute popups, such as Power up." } } },
    { "Numbers", "combat_as_drawn", "Applies at Detailed and Full battle speech.", 2, {
        { 0, "Every hit", "Gives the number of every hit." },
        { 1, "As drawn", "Gives each number as the game draws it, so hits drawn as one number come as that number." } } },
    { "Turn order reports", "turn_order_reports", "T, Shift+T and Ctrl+Shift+T work either way.", 3, {
        { 0, "Off", "No report when the turn order changes." },
        { 1, "Place", "Gives the unit's new place: Knight back to 7." },
        { 2, "Distance", "Gives how far the unit moved: Knight back 3." } } },
    { "Class counters", "class_counters", 0, 2, {
        { 0, "Off", "Leaves class counters out." },
        { 1, "On", "Gives a hero's class counter, such as Honor or Combo, at turn start, in reviews, and when it changes." } } },
    { "Health", "hp_on_highlight", 0, 2, {
        { 0, "Off", "Leaves health out of those lines." },
        { 1, "On", "Gives health on targets, on the status screen and at a hero's turn start." } } },
    { "Places", "place_words", "Quick checks give the row either way.", 2, {
        { 0, "Row", "Gives front or back on targets, and names who moved or swapped." },
        { 1, "Exact", "Gives the exact place, such as front top, on targets and when a unit moves." } } },
    { "Sides", "side_words", 0, 2, {
        { 0, "Off", "Leaves that out." },
        { 1, "On", "Says Allies or Enemies when the cursor moves to the other side." } } },
    { "Grouped names", "grouped_names", "For lines that join several units, such as stuns and stat changes.", 2, {
        { 0, "Full", "Every unit by its whole name: Raider A, Raider B, Raider C." },
        { 1, "Short", "Units that share a name give it once: Raider A, B and C." } } },
};
static const MenuItem target_items[] = {
    { "Single target", "target_detail", "Health follows the Health setting under Battle.", 3, {
        { 0, "Brief", "Name, row and hit chance." },
        { 1, "Detailed", "Adds health and states, such as downed or stunned." },
        { 2, "Full", "Adds effects, the other lines on its row, and its place in the list." } } },
    { "Multi-target skills", "multi_target_detail", "For skills that hit part of a side, front row first.", 2, {
        { 0, "Brief", "Each name with front or back." },
        { 1, "Detailed", "Each name with hit chance and front or back." } } },
    { "All-unit skills", "multi_target_all", "For a skill's Confirm step when it covers a whole side.", 3, {
        { 0, "Side", "Says all enemies or all allies." },
        { 1, "Names", "Each name, front row first." },
        { 2, "Full list", "Each name as Multi-target skills gives it." } } },
    { "Ally health", "ally_target_hp", "Needs Health on, and Single target at Detailed or Full.", 2, {
        { 0, "Color", "An ally as a target gives health as white, yellow or red." },
        { 1, "Numbers", "An ally as a target gives HP as numbers: HP 543/668." } } },
};
static const MenuItem map_items[] = {
    { "Arrow keys", "map_cursor", "W, A, S and D still move as the game does. Ctrl and the arrows always walk the map.", 3, {
        { 0, "Free", "The game's movement, to any node." },
        { 1, "Reachable", "Only nodes the party can still reach, and the stops it made on the way." },
        { 2, "Lines", "Right follows the line, Left goes back the way the cursor came, and Up and Down change the way at a fork." } } },
    // the file's map_no_wrap, the other way round: Off is map_no_wrap 1, On is 0
    { "Wrapping", "map_no_wrap", 0, 2, {
        { 1, "Off", "Up and Down stop at the ends and say the node again, and a fork says only fork." },
        { 0, "On", "Up and Down go round from one end to the other, and a fork gives how many ways it has." } } },
    { "Walk", "map_walk_one_node", 0, 2, {
        { 0, "To fork", "Ctrl+Right runs to the next fork, and Ctrl+Left goes back to the last one." },
        { 1, "One node", "Ctrl+Right and Ctrl+Left move one node." } } },
};
static const MenuItem menu_items[] = {
    { "Positions", "positions", 0, 2, {
        { 0, "Off", "Leaves it out." },
        { 1, "On", "Gives an option's place in its menu, such as 2 of 4." } } },
    { "Titles", "menu_titles", 0, 2, {
        { 0, "Off", "Leaves titles out." },
        { 1, "On", "Gives a menu's title on entering it." } } },
    { "Help lines", "help_lines", 0, 2, {
        { 0, "Off", "Leaves them out." },
        { 1, "On", "Gives the help line or tooltip for the highlighted option." } } },
    { "Panels", "panel_auto", 0, 2, {
        { 0, "Keys", "Panels only through Home and End." },
        { 1, "Auto", "Gives the panel beside the selection after its line. Long blocks give only their first lines." } } },
    { "Ctrl panel keys", "panel_ctrl_arrows", "On the mission map, Ctrl and the arrows still walk the map.", 2, {
        { 0, "Off", "Ctrl and the arrows go to the game." },
        { 1, "On", "Ctrl+Up and Ctrl+Down review the panel as Home and End do, and the game doesn't get those presses." } } },
};
static const MenuItem start_items[] = {
    { "Greeting", "greeting", "Takes effect at the next launch.", 2, {
        { 0, "Off", "Leaves it out." },
        { 1, "On", "Says Chronophone's name and version when the game starts." } } },
    { "Update check", "update_check", "Takes effect at the next launch.", 2, {
        { 0, "Off", "Never asks." },
        { 1, "On", "Once per launch, asks GitHub whether a newer Chronophone is out, and says so if one is. Nothing about you is sent, and nothing is downloaded." } } },
    { "Log", "speech_log", 0, 2, {
        { 0, "Faults", "Writes only faults." },
        { 1, "Everything", "Writes every spoken line to Chronophone.log." } } },
    { "History", "history_size", 0, 0, {} },
};
#define COUNT(a) ((int)(sizeof a / sizeof a[0]))
static const MenuSection sections[] = {
    { "Battle", battle_items, COUNT(battle_items) },
    { "Targets", target_items, COUNT(target_items) },
    { "Map", map_items, COUNT(map_items) },
    { "Menus", menu_items, COUNT(menu_items) },
    { "Start-up and history", start_items, COUNT(start_items) },
};
static const int NSECTIONS = COUNT(sections);
// the speech history's steps (history_size); a value from the file between them is said as it is, and Left and Right
// go to the nearest step below or above it
static const int history_steps[] = { 50, 100, 250, 500, 1000, 2500, 5000 };

static bool is_open;
static int level;          // 0 the sections, 1 a section's settings
static int sec, item;      // the highlighted section, and setting within it
static int pline = -1;     // where the panel review stands: -1 when nothing of the panel has been said since the highlight moved

bool settings_menu_open() { return is_open; }

static void say(const std::string &t, bool interrupt = true) { speech_hold("settings", interrupt, t); }
static std::string num(int v) { char t[16]; _snprintf(t, sizeof t, "%d", v); t[sizeof t - 1] = 0; return t; }
static std::string place(int i, int n) { return settings.positions ? ", " + num(i + 1) + " of " + num(n) : std::string(); }   // "N of M", as Positions allows

// the setting's field in the settings, and its default (the initialiser's); a name the settings do not have (it cannot
// happen while the two tables agree) gives a field of its own, logged once
static int *field(const MenuItem &it, int *def = 0)
{
    int *f = settings_find(it.name, def, 0, 0);
    if (!f) {
        static int stray; static bool said;
        if (!said) { said = true; log_line("FAULT", "settings menu: no setting named %s in Chronophone.ini's table", it.name); }
        if (def) *def = 0;
        return &stray;
    }
    return f;
}
static std::string value_word(const MenuItem &it, int v)
{
    if (it.n == 0) return num(v) + " lines";
    for (int i = 0; i < it.n; i++) if (it.vals[i].v == v) return it.vals[i].word;
    return num(v);
}
static std::string value_line(const MenuItem &it, int v)
{
    if (it.n == 0) return "The speech history keeps the last " + num(v) + " lines.";
    for (int i = 0; i < it.n; i++) if (it.vals[i].v == v) return it.vals[i].line;
    return "";
}
static const MenuItem &cur_item() { return sections[sec].items[item]; }

static std::string section_line() { return std::string(sections[sec].name) + place(sec, NSECTIONS) + "."; }
static std::string item_line()
{
    const MenuItem &it = cur_item(); int v = *field(it);
    return std::string(it.label) + ", " + value_word(it, v) + place(item, sections[sec].n) + ". " + value_line(it, v);
}
static std::vector<std::string> panel_lines()
{
    std::vector<std::string> r;
    if (level == 0) {
        std::string t; const MenuSection &s = sections[sec];
        for (int i = 0; i < s.n; i++) { if (i) t += ", "; t += s.items[i].label; }
        r.push_back(t + ".");
        return r;
    }
    const MenuItem &it = cur_item(); int def; int v = *field(it, &def);
    r.push_back(value_line(it, v));
    if (it.note) r.push_back(it.note);
    r.push_back("Default: " + value_word(it, def) + ".");
    r.push_back(std::string("Chronophone.ini: ") + it.name + ".");
    return r;
}

// the panel review: "<" the line before, ">" the next line, "{" the top line, "}" the bottom line (panels.hx, tba_prKey)
static void panel_key(int k)
{
    std::vector<std::string> lines = panel_lines(); int n = (int)lines.size(), at; std::string note;
    if (k == '{') at = 0;
    else if (k == '}') at = n - 1;
    else if (pline < 0) at = 0;
    else if (k == '>') { at = pline + 1; if (at >= n) { at = n - 1; note = "Bottom. "; } }
    else { at = pline - 1; if (at < 0) { at = 0; note = "Top. "; } }
    pline = at;
    std::string t = note + lines[at];
    if ((k == '{' || k == '}') && settings.positions) t += " " + num(at + 1) + " of " + num(n);
    say(t);
}

// Left (-1) or Right (1) on a setting
static void change(int dir)
{
    const MenuItem &it = cur_item(); int *f = field(it); int was = *f, now = was;
    if (it.n == 0) {
        if (dir > 0) { for (int i = 0; i < COUNT(history_steps); i++) if (history_steps[i] > was) { now = history_steps[i]; break; } }
        else { for (int i = COUNT(history_steps) - 1; i >= 0; i--) if (history_steps[i] < was) { now = history_steps[i]; break; } }
    } else {
        int at = -1; for (int i = 0; i < it.n; i++) if (it.vals[i].v == was) at = i;
        if (at >= 0 && at + dir >= 0 && at + dir < it.n) now = it.vals[at + dir].v;
    }
    std::string t = value_word(it, now) + ". " + value_line(it, now);
    if (now != was) {
        *f = now;
        bool saved = settings_save();
        pump_push_settings();
        log_line("settings", "menu: %s %d -> %d; %s", it.name, was, now, saved ? "Chronophone.ini written" : "Chronophone.ini NOT written");
        if (!saved) t += " Couldn't save Chronophone.ini.";
    }
    pline = 0;
    say(t);
}

static void close_menu()
{
    is_open = false; level = 0; pline = -1;
    keys_menu(false); speech_menu_quiet(false);
    log_line("settings", "menu: closed");
    std::string cur = speech_newest_except("settings");   // the game's current line, as the repeat key gives it, the menu's lines left out
    say("Settings closed.");
    if (!cur.empty()) say(cur, false);
}

void settings_menu_toggle()
{
    if (is_open) { close_menu(); return; }
    is_open = true; level = 0; pline = -1;
    keys_menu(true); speech_menu_quiet(true);
    log_line("settings", "menu: opened");
    say(std::string(TBA_NAME) + " settings. " + section_line());
}

void settings_menu_key(int k)
{
    if (!is_open) return;
    if (k == '<' || k == '>' || k == '{' || k == '}') { panel_key(k); return; }
    if (level == 0) {
        if (k == 'u' || k == 'd') { sec = (sec + (k == 'd' ? 1 : NSECTIONS - 1)) % NSECTIONS; pline = -1; say(section_line()); }
        else if (k == 'l' || k == 'r') say(section_line());
        else if (k == 'e') { level = 1; item = 0; pline = 0; say((settings.menu_titles ? std::string(sections[sec].name) + ". " : std::string()) + item_line()); }
        else if (k == 'x') close_menu();
        return;
    }
    int n = sections[sec].n;
    if (k == 'u' || k == 'd') { item = (item + (k == 'd' ? 1 : n - 1)) % n; pline = 0; say(item_line()); }
    else if (k == 'l' || k == 'r') change(k == 'r' ? 1 : -1);
    else if (k == 'e') { pline = 0; say(item_line()); }
    else if (k == 'x') { level = 0; pline = -1; say(section_line()); }
}

void settings_menu_frame() { if (is_open) keys_menu_renew(); }

