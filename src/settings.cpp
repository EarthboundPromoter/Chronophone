// settings.cpp - the mod's settings: a plain "name = value" text file beside the library, Chronophone.ini.
// A missing file or line means the default; the file is written with every line on first run; a bad line is
// skipped and logged. Every line is in use.
#include "mod.h"
#include <ctype.h>

Settings settings = { 1, 1, 1, 1, 1, 500, 1, 2, 1, 6, 40, 1, 0, 1, 1, 2, 1 };

struct Entry { const char *name; int *v; int lo, hi; const char *help; };
static Entry entries[] = {
    { "speech_log", &settings.speech_log, 0, 1, "1 writes every spoken line to Chronophone.log, 0 writes only faults." },
    { "greeting", &settings.greeting, 0, 1, "1 speaks the mod's name and version when the game starts, 0 stays quiet." },
    { "positions", &settings.positions, 0, 1, "1 speaks an option's place in its menu, \"2 of 4\", after the option; 0 leaves it out." },
    { "menu_titles", &settings.menu_titles, 0, 1, "1 speaks a menu's title once on entering it, 0 leaves it out." },
    { "help_lines", &settings.help_lines, 0, 1, "1 speaks the help line or tooltip the game shows for the highlighted option, 0 leaves it out." },
    { "history_size", &settings.history_size, 50, 5000, "how many spoken lines the speech history keeps." },
    { "hp_on_highlight", &settings.hp_on_highlight, 0, 1, "1 speaks a fighter's health, as the game shows it, when a target is highlighted, on the battle status screen as the cursor moves, and at a hero's turn start; 0 leaves it out." },
    { "combat_verbosity", &settings.combat_verbosity, 1, 3, "battle speech: 1 skills used and fighters downed, killed or joining; 2 adds every hit, heal and miss, effects gained and lost, and outcome words such as RESISTED; 3 adds the attribute popups such as POW+." },
    { "combat_backlog", &settings.combat_backlog, 2, 60, "seconds of unspoken battle speech allowed to pile up when the battle runs faster than normal speed; past that, new battle lines go to the speech history only until speech catches up. At normal battle speed nothing is ever held back." },
    { "speech_rate", &settings.speech_rate, 5, 80, "characters per second your screen reader speaks, roughly; used only to estimate that backlog." },
    { "turn_order_reports", &settings.turn_order_reports, 0, 2, "battle: a short report when the turn order really changes. 0 none; 1 the fighter and its new place, \"Knight pushed to 7\"; 2 the fighter and how far it moved, \"Knight pushed back 3 places\". The turn order itself is always there to read with T." },
    { "class_counters", &settings.class_counters, 0, 1, "battle: 1 speaks a hero's class counter (Honor, Combo and the like: the small picture and number beside the hero) at the hero's turn start, in the battle review, and when the game updates it; 0 leaves it out." },
    { "place_words", &settings.place_words, 0, 1, "battle: 1 says where a fighter stands (front top, back middle) when it moves and in the battle quick checks (1 to 6); 0 says only who moved, or who swapped places, and leaves the place out of the review." },
    { "side_words", &settings.side_words, 0, 1, "battle status screen: 1 says \"Allies\" or \"Enemies\" when the cursor crosses to the other side; 0 leaves it out." },
    { "panel_auto", &settings.panel_auto, 0, 1, "1 reads the panel beside the selection (a description, an effect's details, an upgrade's purpose) after the selection's own line; long stat blocks give only their header or vitals. 0 leaves panels to the panel review keys (Home, End, Ctrl+Home, Ctrl+End)." },
    { "target_detail", &settings.target_detail, 0, 2, "battle: what a single target says when highlighted. 0 its name and hit chance; 1 adds its health and states (downed, stunned, critical); 2 adds its effects, the lines inside its row and its place in the list." },
    { "multi_target_detail", &settings.multi_target_detail, 0, 1, "battle: what a skill aimed at several targets says when highlighted. 0 the names only; 1 each name with its hit chance." },
};

static void write_file(const char *path)
{
    FILE *f = fopen(path, "w");
    if (!f) return;
    fprintf(f, "# %s settings. One name = value per line; lines starting with # are comments.\n# A missing line means the default. The mod reads this file when the game starts.\n\n", TBA_NAME);
    for (auto &e : entries) fprintf(f, "# %s: %s\n%s = %d\n", e.name, e.help, e.name, *e.v);
    keys_write(f);      // the mod's keys: their one table is in keys.cpp
    fclose(f);
}

void settings_load()
{
    char path[MAX_PATH + 40]; _snprintf(path, sizeof path, "%sChronophone.ini", g.own_dir);
    FILE *f = fopen(path, "r");
    if (!f) { write_file(path); log_line("settings", "written with defaults: %s", path); return; }
    char line[512]; int n = 0, seen = 0, keys_seen = 0; bool has_backlog = false;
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
        if (!isdigit((unsigned char)*val) && *val != '-') { log_line("settings", "line %d skipped (not a number): %s", n, p); continue; }
        int v = atoi(val); bool ok = false;
        if (strcmp(p, "combat_backlog") == 0) has_backlog = true;
        for (auto &en : entries) if (strcmp(en.name, p) == 0) { *en.v = v < en.lo ? en.lo : v > en.hi ? en.hi : v; ok = true; seen++; }
        if (!ok) log_line("settings", "line %d skipped (unknown name): %s", n, p);
    }
    fclose(f);
    if (!has_backlog) settings.hp_on_highlight = 1;   // a file from before the battle slice held a placeholder 0 for this; the real default is on
    if (seen < (int)(sizeof entries / sizeof entries[0]) || keys_seen < keys_bind_count()) write_file(path); // a newer version's lines are added, values kept
    std::string s; for (auto &en : entries) { char t[64]; _snprintf(t, sizeof t, "%s=%d ", en.name, *en.v); s += t; }
    log_line("settings", "%s", s.c_str());
}
