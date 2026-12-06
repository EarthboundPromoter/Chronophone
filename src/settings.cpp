// settings.cpp - the mod's settings: a plain "name = value" text file beside the library, Chronophone.ini.
// A missing file or line means the default; the file is written with every line on first run; a bad line is
// skipped and logged. Every line is in use. (2026-12-06: combat_backlog and speech_rate, the backlog cap's two lines,
// are retired: a file that still carries them loads without complaint, and is written again without them.)
#include "mod.h"
#include <ctype.h>

Settings settings = { 1, 1, 1, 1, 1, 500, 1, 2, 0, 1, 1, 0, 1, 1, 2, 1, 0, 0, "elite, vendor, camp, rescue, reinforcement, boss" };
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
    { "hp_on_highlight", &settings.hp_on_highlight, 0, 1, "1 speaks a fighter's health, as the game shows it, when a target is highlighted, on the battle status screen as the cursor moves, and at a hero's turn start; 0 leaves it out." },
    { "combat_verbosity", &settings.combat_verbosity, 1, 3, "battle speech: 1 skills used and fighters downed, killed or joining; 2 adds every hit, heal and miss, effects gained and lost, and outcome words such as RESISTED; 3 adds the attribute popups such as POW+. At 2 and 3, combat_as_drawn chooses how the numbers are said. Nothing is held back from speech at any battle speed." },
    // every hit or as drawn (owner, 2026-12-06, about 04:00: its own yes-or-no setting, not combat_verbosity 4 and 5)
    { "combat_as_drawn", &settings.combat_as_drawn, 0, 1, "battle speech at combat_verbosity 2 and 3: 0 says the number of every hit; 1 says each number as the game draws it, so hits the game draws as one number over a fighter are said as that one number (a Flurry's eighteen Melt Armor hits on a Broodmother: \"Broodmother takes 1770 Fire, Melt Armor\"). No effect at combat_verbosity 1." },
    { "turn_order_reports", &settings.turn_order_reports, 0, 2, "battle: a short report when the turn order really changes. 0 none; 1 the fighter and its new place, \"Knight pushed to 7\"; 2 the fighter and how far it moved, \"Knight pushed back 3 places\". The turn order itself is always there: T and Shift+T step through it, Ctrl+Shift+T reads it whole." },
    { "class_counters", &settings.class_counters, 0, 1, "battle: 1 speaks a hero's class counter (Honor, Combo and the like: the small picture and number beside the hero) at the hero's turn start, in the battle review, and when the game updates it; 0 leaves it out." },
    { "place_words", &settings.place_words, 0, 1, "battle: 1 says where a fighter stands (front top, back middle) when it moves and in the battle quick checks (1 to 6); 0 says only who moved, or who swapped places, and leaves the place out of the review." },
    { "side_words", &settings.side_words, 0, 1, "battle status screen: 1 says \"Allies\" or \"Enemies\" when the cursor crosses to the other side; 0 leaves it out." },
    { "panel_auto", &settings.panel_auto, 0, 1, "1 reads the panel beside the selection (a description, an effect's details, an upgrade's purpose) after the selection's own line; long stat blocks give only their header or vitals. 0 leaves panels to the panel review keys (Home, End, Ctrl+Home, Ctrl+End)." },
    { "target_detail", &settings.target_detail, 0, 2, "battle: what a single target says when highlighted. 0 its name and hit chance; 1 adds its health and states (downed, stunned, critical); 2 adds its effects, the lines inside its row and its place in the list." },
    { "multi_target_detail", &settings.multi_target_detail, 0, 1, "battle: what a skill aimed at several targets says when highlighted. 0 the names only; 1 each name with its hit chance." },
    { "panel_ctrl_arrows", &settings.panel_ctrl_arrows, 0, 1, "1 lets Ctrl+Up and Ctrl+Down read the panel beside the selection, the line before and the next line, as Home and End do (Home and End still work). The game does not get those two presses, so its selection stays where it is. On the mission map, where Ctrl and the arrows walk the map, they still walk it. Ctrl+Left and Ctrl+Right are not changed. 0 leaves Ctrl and the arrows to the game." },
    // the map walk's step (owner, 2026-12-06, for a player's request); 0, the run, is the default
    { "map_walk_one_node", &settings.map_walk_one_node, 0, 1, "mission map, Ctrl and the arrows (and the pad's branch mode): 0 Ctrl+Right runs along the line to the next fork and steps onto its default branch, Ctrl+Left goes back to the last fork branch; 1 Ctrl+Right moves one node (onto the default branch at a fork) and Ctrl+Left back one node. Ctrl+Up and Ctrl+Down are the same either way." },
};

static void write_file(const wchar_t *path)
{
    FILE *f = _wfopen(path, L"w");
    if (!f) return;
    fprintf(f, "# %s settings. One name = value per line; lines starting with # are comments.\n# A missing line means the default. The mod reads this file when the game starts.\n\n", TBA_NAME);
    for (auto &e : entries) fprintf(f, "# %s: %s\n%s = %d\n", e.name, e.help, e.name, *e.v);
    fprintf(f, "# map_points_of_interest: %s\nmap_points_of_interest = %s\n", MAP_POINTS_HELP, settings.map_points);
    keys_write(f);      // the mod's keys: their one table is in keys.cpp
    fclose(f);
}

void settings_load()
{
    std::wstring pathw = std::wstring(g.own_dirw) + L"Chronophone.ini"; const wchar_t *path = pathw.c_str();   // wide: any folder name works (review B10)
    FILE *f = _wfopen(path, L"r");
    if (!f) { write_file(path); log_line("settings", "written with defaults: %sChronophone.ini", g.own_dir); return; }
    char line[512]; int n = 0, seen = 0, keys_seen = 0; bool retired_seen = false, points_seen = false;
    while (fgets(line, sizeof line, f)) {
        n++;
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
