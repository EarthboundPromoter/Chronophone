// settings.cpp - the mod's settings: a plain "name = value" text file beside the library, Chronophone.ini.
// A missing file or line means the default; the file is written with every line on first run; a bad line is
// skipped and logged. Every line is in use. (2026-12-06: combat_backlog and speech_rate, the backlog cap's two lines,
// are retired: a file that still carries them loads without complaint, and is written again without them.)
#include "mod.h"
#include <ctype.h>

// the defaults, the one copy: the settings start as these, and the settings menu reads its "Default" lines from here
static const Settings settings_defaults = { 1, 1, 1, 1, 1, 500, 1, 2, 1, 1, 1, 0, 1, 1, 2, 1, 0, 0, 0, 0, 0, 0, 1, 1, "elite, vendor, camp, rescue, reinforcement, boss" };
// (dev\REPLAY_INPUTS.md) the replay inputs in the play log, "journal_replay_log": 1 writes the rows a recorded battle is
// replayed from (jn_in, jn_id, jn_poll, jn_look, jn_set); 0 leaves them out, every spoken line the same. The dev and the ride
// build's, on by default there; a release has no such line and writes none. Outside the shared table
int settings_journal_replay_log = 0;
Settings settings = settings_defaults;
// the one setting that is words, not a number: the kinds of node the map's points of interest jump between
static const char *MAP_POINTS_HELP = "mission map: the kinds of node that comma and period (and the pad's right stick left and right) move the game's cursor between, among the nodes the party can still reach. Any of battle, elite, boss, reinforcement, rescue, camp, vendor, unknown, separated by commas.";
// keep letters, commas and spaces: the readers are handed this as text
static void set_map_points(const char *v)
{
    size_t n = 0;
    for (; *v && n + 1 < sizeof settings.map_points; v++) {
        char c = (char)tolower((unsigned char)*v);
        if ((c >= 'a' && c <= 'z') || c == ',' || c == ' ') settings.map_points[n++] = c;
    }
    while (n > 0 && settings.map_points[n - 1] == ' ') n--;
    settings.map_points[n] = 0;
}

struct Entry { const char *name; int *v; int lo, hi; const char *help; };
static Entry entries[] = {
    { "speech_log", &settings.speech_log, 0, 1, "1 writes every spoken line to Chronophone.log, 0 writes only faults." },
    { "greeting", &settings.greeting, 0, 1, "1 speaks the mod's name and version when the game starts, 0 stays quiet." },
    { "positions", &settings.positions, 0, 1, "1 speaks an option's place in its menu, \"2 of 4\", after the option; 0 leaves it out." },
    { "menu_titles", &settings.menu_titles, 0, 1, "1 speaks a menu's title once on entering it, 0 leaves it out." },
    { "help_lines", &settings.help_lines, 0, 1, "1 speaks the help line or tooltip the game shows for the highlighted option, 0 leaves it out." },
    { "history_size", &settings.history_size, 50, 5000, "how many spoken lines the speech history keeps." },
    { "hp_on_highlight", &settings.hp_on_highlight, 0, 1, "1 speaks a unit's health, as the game shows it, when a target is highlighted, on the battle status screen as the cursor moves, and at a hero's turn start; 0 leaves it out." },
    { "combat_verbosity", &settings.combat_verbosity, 1, 3, "battle speech: 1 skills used and units downed, killed or joining; 2 adds every hit, heal and miss, effects gained and lost, and outcome words such as RESISTED; 3 adds the attribute popups such as Power up. At 2 and 3, combat_as_drawn chooses how the numbers are said. Nothing is held back from speech at any battle speed." },
    // every hit or as drawn (owner, 2026-12-06, about 04:00: its own yes-or-no setting, not combat_verbosity 4 and 5)
    { "combat_as_drawn", &settings.combat_as_drawn, 0, 1, "battle speech at combat_verbosity 2 and 3: 0 says the number of every hit; 1 says each number as the game draws it, so hits the game draws as one number over a unit are said as that one number (a Flurry's eighteen Melt Armor hits on a Broodmother: \"Broodmother takes 1770 Fire, Melt Armor\"). No effect at combat_verbosity 1." },
    { "turn_order_reports", &settings.turn_order_reports, 0, 2, "battle: a short report when the turn order really changes. 0 none; 1 the unit and its new place, \"Knight back to 7\" or \"Knight forward to 3\"; 2 the unit and how far it moved, \"Knight back 3\" or \"Knight forward 2\". The turn order itself is always there: T and Shift+T step through it, Ctrl+Shift+T reads it whole." },
    { "class_counters", &settings.class_counters, 0, 1, "battle: 1 speaks a hero's class counter (Honor, Combo and the like: the small picture and number beside the hero) at the hero's turn start, in the battle review, and when the game updates it; 0 leaves it out." },
    { "place_words", &settings.place_words, 0, 1, "battle: 1 says where a unit stands (front top, back middle) when it moves, and on a target and the battle status screen in place of front or back; 0 says only who moved, or who swapped places, and front or back on a target and the status screen. The quick checks (1 to 6, Ctrl+1 to 6) say the row either way." },
    { "side_words", &settings.side_words, 0, 1, "battle status screen: 1 says \"Allies\" or \"Enemies\" when the cursor crosses to the other side; 0 leaves it out." },
    { "panel_auto", &settings.panel_auto, 0, 1, "1 reads the panel beside the selection (a description, an effect's details, an upgrade's purpose) after the selection's own line; long stat blocks give only their header or vitals. 0 leaves panels to the panel review keys (Home, End, Ctrl+Home, Ctrl+End)." },
    { "target_detail", &settings.target_detail, 0, 2, "battle: what a single target says when highlighted. 0 its name, front or back, and its hit chance; 1 adds its health and states (downed, stunned, critical); 2 adds its effects, the lines inside its row and its place in the list." },
    { "multi_target_detail", &settings.multi_target_detail, 0, 1, "battle: what a skill aimed at several targets says when highlighted, the front row top to bottom, then the back row. 0 each name with front or back; 1 each name with its hit chance, said with the word hit (\"Brute A 99% hit, front\"), and front or back." },
    { "panel_ctrl_arrows", &settings.panel_ctrl_arrows, 0, 1, "1 lets Ctrl+Up and Ctrl+Down read the panel beside the selection, the line before and the next line, as Home and End do (Home and End still work). The game does not get those two presses, so its selection stays where it is. On the mission map, where Ctrl and the arrows walk the map, they still walk it. Ctrl+Left and Ctrl+Right are not changed. 0 leaves Ctrl and the arrows to the game." },
    // the map walk's step (owner, 2026-12-06, for a player's request); 0, the run, is the default
    { "map_walk_one_node", &settings.map_walk_one_node, 0, 1, "mission map, Ctrl and the arrows (and the pad's branch mode): 0 Ctrl+Right runs along the line to the next fork and steps onto its default way, Ctrl+Left goes back to the last fork; 1 Ctrl+Right moves one node (onto the default way at a fork) and Ctrl+Left back one node. Ctrl+Up and Ctrl+Down, the fork's other ways, are the same at 0 and 1." },
    // your own party's HP as numbers on a target (owner, 2026-12-06, for a player's request, R10); 0, the colour, is the default
    { "ally_target_hp", &settings.ally_target_hp, 0, 1, "battle: 1 says an ally's HP as numbers when it is highlighted as a target (\"HP 543/668\") in place of its health colour; 0 says the colour (health white, yellow or red). Either is said only where a target's health is: hp_on_highlight 1 and target_detail 1 or 2." },
    // the game's cursor on the plain arrows, and its wrapping (owner, 2026-12-06, items 14 and 28); 0 is the game's own movement, as before
    { "map_cursor", &settings.map_cursor, 0, 2, "mission map, the plain arrow keys (they move the game's own cursor): 0 the game's own movement, to any node; 1 the game's own movement, kept to the nodes that still matter: the party's node, every node it can still reach, and the nodes it stopped at on its way here (a node it can neither reach nor has visited is passed over, and the cursor goes on the same way to the next one that matters); 2 follow the lines: Right goes on along a line, at a fork onto the way that keeps its direction; Left goes back the way the cursor came, and on back through the party's earlier stops; Up and Down move among the ways on from the node the cursor came from. At 1 and 2 W, A, S, D and the pad's d-pad still move as the game does. Ctrl and the arrows walk the map at every level." },
    { "map_no_wrap", &settings.map_no_wrap, 0, 1, "mission map, the plain arrow keys: 1 Up and Down stop at the top and bottom of a column (at map_cursor 2, of a fork's ways) and say the node again, and the cursor says just \"fork\" on a node with more than one way on; 0 Up and Down go round from one end to the other as the game does, and the cursor says how many ways a fork has (\"fork, 3 ways\")." },
    // a whole side at a Confirm step (owner, 2026-12-06 night, item 39); 0, the side alone, is today's words
    { "multi_target_all", &settings.multi_target_all, 0, 2, "battle: a skill's Confirm step when it covers a whole side. 0 the side, \"all enemies\"; 1 the names, front row top to bottom, then the back row; 2 each name with its hit chance and front or back, as multi_target_detail and place_words say them. Part of a side always gets that list." },
    // the new-version notice (owner, 2026-12-06, item 43; update.cpp); 1, asking, is the default. (The help line
    // stays under 400 bytes, as asked; read_line below takes a line of any length since batch 3's item 49 (11).)
    { "update_check", &settings.update_check, 0, 1, "1 asks GitHub once each time the game starts whether a newer Chronophone has been released, and if one has, says so after the greeting (\"Chronophone 0.9.8 is available.\"). Nothing about you or your game is sent, and nothing is downloaded. 0 never asks." },
    // the names in a line that joins several units (owner, 2026-12-07, item 54); 1, the shared name once, is the default
    { "grouped_names", &settings.grouped_names, 0, 1, "battle: a line that joins several units, such as stuns and stat changes. 1 gives a name the units share once, \"Raider A, B and C stunned, 1 star\"; 0 gives every unit its whole name, \"Raider A, Raider B, Raider C stunned, 1 star\"." },
};

// (2026-12-07, the settings menu) true when the whole file was written and closed
static bool write_file(const wchar_t *path)
{
    FILE *f = _wfopen(path, L"w");
    if (!f) return false;
    fprintf(f, "# %s settings. One name = value per line; lines starting with # are comments.\n# A missing line means the default. The mod reads this file when the game starts.\n\n", TBA_NAME);
    for (auto &e : entries) fprintf(f, "# %s: %s\n%s = %d\n", e.name, e.help, e.name, *e.v);
    fprintf(f, "# map_points_of_interest: %s\nmap_points_of_interest = %s\n", MAP_POINTS_HELP, settings.map_points);
    // ==== end of stage 4's block ====
    keys_write(f);      // the mod's keys: their one table is in keys.cpp
    bool ok = !ferror(f);
    if (fclose(f) != 0) ok = false;
    return ok;
}

// THE SETTINGS MENU'S SAVE (owner, 2026-12-07). After every change the menu makes, the whole file is written again by
// the writer above, from what is in memory: every setting, every key_ line and map_points_of_interest as they were read,
// each with its comment line as the writer writes it. It goes to Chronophone.ini.new first, which then replaces
// Chronophone.ini, so a write cut short never leaves half a file. False (and a FAULT line in the log) when either step
// fails, such as a read-only file; the .new file is then removed.
bool settings_save()
{
    std::wstring path = std::wstring(g.own_dirw) + L"Chronophone.ini", tmp = path + L".new";
    if (!write_file(tmp.c_str())) {
        DWORD e = GetLastError(); DeleteFileW(tmp.c_str());
        log_line("FAULT", "settings: %sChronophone.ini.new could not be written (error %lu)", g.own_dir, e);
        return false;
    }
    if (!MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        DWORD e = GetLastError(); DeleteFileW(tmp.c_str());
        log_line("FAULT", "settings: %sChronophone.ini could not be replaced (error %lu)", g.own_dir, e);
        return false;
    }
    return true;
}

// the settings menu's way to a number setting: by its name in the file, with its range, and its default read from the
// initialiser (settings_defaults) at the field's place in the struct
int *settings_find(const char *name, int *def, int *lo, int *hi)
{
    for (auto &e : entries) if (strcmp(e.name, name) == 0) {
        if (def) *def = *(const int *)((const char *)&settings_defaults + ((const char *)e.v - (const char *)&settings));
        if (lo) *lo = e.lo;
        if (hi) *hi = e.hi;
        return e.v;
    }
    return 0;
}

// One whole line of the file, however long, without its line end; false at the end of the file. (2026-12-07, batch 3,
// the log review's finding 11: the reader took 512 bytes at a time, so map_cursor's help line, 783 bytes, came back as two
// lines, the second "line 43 skipped (no '=')" at every start, every later line number one too high, and an "=" in such
// a tail would have been read as a setting.)
static bool read_line(FILE *f, std::vector<char> &line)
{
    line.clear();
    int c; bool any = false;
    while ((c = fgetc(f)) != EOF) { any = true; if (c == '\n') break; if (c != '\r') line.push_back((char)c); }
    line.push_back(0);
    return any;
}

void settings_load()
{
    std::wstring pathw = std::wstring(g.own_dirw) + L"Chronophone.ini"; const wchar_t *path = pathw.c_str();   // wide: any folder name works (review B10)
    FILE *f = _wfopen(path, L"r");
    if (!f) { write_file(path); log_line("settings", "written with defaults: %sChronophone.ini", g.own_dir); return; }
    std::vector<char> buf; int n = 0, seen = 0, keys_seen = 0; bool retired_seen = false, points_seen = false;
    while (read_line(f, buf)) {
        n++;
        char *line = buf.data();
        char *p = line; while (isspace((unsigned char)*p)) p++;
        if (!*p || *p == '#') continue;
        char *eq = strchr(p, '=');
        if (!eq) { log_line("settings", "line %d skipped (no '=')", n); continue; }
        *eq = 0; char *val = eq + 1;
        char *e = p + strlen(p); while (e > p && isspace((unsigned char)e[-1])) *--e = 0;
        while (isspace((unsigned char)*val)) val++;
        if (strncmp(p, "key_", 4) == 0) { if (keys_bind(p, val)) keys_seen++; else log_line("settings", "line %d skipped (unknown key name or key): %s", n, p); continue; }
        if (strcmp(p, "map_points_of_interest") == 0) { set_map_points(val); points_seen = true; continue; }
        if (!isdigit((unsigned char)*val) && *val != '-') { log_line("settings", "line %d skipped (not a number): %s", n, p); continue; }
        int v = atoi(val); bool ok = false;
        // the backlog cap's lines (retired 2026-12-06): read, and set nothing, without a complaint in the log
        if (strcmp(p, "combat_backlog") == 0 || strcmp(p, "speech_rate") == 0) { retired_seen = true; continue; }
        if (strncmp(p, "journal", 7) == 0) { retired_seen = true; continue; }   // (the journal's old switches, retired 2026-12-24: there is no other path to switch to)
        for (auto &en : entries) if (strcmp(en.name, p) == 0) { *en.v = v < en.lo ? en.lo : v > en.hi ? en.hi : v; ok = true; seen++; }
        if (!ok) log_line("settings", "line %d skipped (unknown name): %s", n, p);
    }
    fclose(f);
    // (2026-12-06: the old test here, "no combat_backlog line: a file from before the battle slice, whose hp_on_highlight
    // held a placeholder 0", is gone with that line. Such a file had the mod's name from before Chronophone, which is no longer read,
    // and every Chronophone.ini ever written carried combat_backlog, so no file read today ever met the test.)
    // a newer version's lines are added and a retired version's lines dropped, values kept
    if (seen < (int)(sizeof entries / sizeof entries[0]) || keys_seen < keys_bind_count() || !points_seen || retired_seen) write_file(path);
    std::string s; for (auto &en : entries) { char t[64]; _snprintf(t, sizeof t, "%s=%d ", en.name, *en.v); s += t; }
    s += std::string("map_points_of_interest=") + settings.map_points;
    log_line("settings", "%s", s.c_str());
}

// ---- THE MAP'S MARKS FILE (owner design, 2026-12-04), Chronophone_marks.txt beside the library. A comment line,
// then one line per mission seed, the latest first: "seed <seed> party <x>,<y> marks <x>,<y> <x>,<y>" (the game's
// own column and row numbers, the centre row 0; "party -" when not known). The readers own the marks: the file is
// read once when they load and written whenever they hand over new text. Only letters, digits, spaces, commas,
// minus and underscore pass, either way, so the text the readers are handed can never break out of its quotes.
static bool marks_char(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == ' ' || c == ',' || c == '-' || c == '_'; }
static std::wstring marks_path() { return std::wstring(g.own_dirw) + L"Chronophone_marks.txt"; }   // wide: any folder name works (review B10)
std::string marks_read()
{
    std::string out, line; FILE *f = _wfopen(marks_path().c_str(), L"rb");
    if (!f) return out;
    int c;
    auto flush = [&]() { if (!line.empty() && line[0] != '#') { std::string k; for (char ch : line) if (marks_char(ch)) k += ch; if (!k.empty()) { if (!out.empty()) out += "|"; out += k; } } line.clear(); };
    while ((c = fgetc(f)) != EOF) { if (c == '\n') flush(); else if (c != '\r') line += (char)c; }
    flush(); fclose(f);
    return out;
}
void marks_write(const std::string &lines)
{
    std::wstring path = marks_path(), tmp = path + L".new";
    FILE *f = _wfopen(tmp.c_str(), L"wb");
    if (!f) { log_line("FAULT", "the marks file could not be written: %sChronophone_marks.txt.new", g.own_dir); return; }
    fprintf(f, "# %s: the mission map's marks, one line per mission seed, the latest first: seed, the party's node when last checked, the marked nodes (the game's column and row, the centre row 0). Written by the mod; never the game's saves.\n", TBA_NAME);
    std::string cur;
    for (size_t i = 0; i <= lines.size(); i++) {
        char ch = i < lines.size() ? lines[i] : '|';
        if (ch == '|') { if (!cur.empty()) fprintf(f, "%s\n", cur.c_str()); cur.clear(); }
        else if (marks_char(ch)) cur += ch;
    }
    fclose(f);
    if (!MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING)) log_line("FAULT", "the marks file could not be replaced: %sChronophone_marks.txt", g.own_dir);
}
