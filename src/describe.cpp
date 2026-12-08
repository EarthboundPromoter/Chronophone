// describe.cpp - the describe key (X, key_describe; owner, 2026-12-08, item 61): what the selected unit looks like.
//
// The words live in a text file beside the library, Chronophone_descriptions.txt (made by dev\describe_gen.py from
// the visual description drafts), so they can be read and corrected without a new build: the file is read at the first
// press of X and read again whenever its time stamp changes. One line per picture: a key, " = ", the words. A line
// starting with "#" is a note. The readers (src\readers\describe.hx) find the unit and what is drawn of it and hand this
// file the keys to try, most particular first, as a control record ("C", "describe", keys, appends): the first key the
// file holds gives the unit's words; each append key the file holds adds its words after them (a husk's tint, the Soul
// Pod's gauge). Nothing found says nothing (and leaves a log line naming the keys); no file says so once per press.
#include "mod.h"
#include <map>

static std::map<std::string, std::string> table;
static FILETIME table_time; static bool table_read, table_missing;

static std::string trim(const std::string &s)
{
    size_t a = 0, b = s.size();
    while (a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\r' || s[a] == '\n')) a++;
    while (b > a && (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\r' || s[b - 1] == '\n')) b--;
    return s.substr(a, b - a);
}

// the file's lines into the table. A line is "key = words"; blank lines and "#" notes are passed over; a line with no
// " = ", an empty key or empty words is counted in bad; a key met again keeps its first words and is counted in dups.
// A UTF-8 byte order mark at the start is passed over. Returns the number of keys taken.
int desc_parse(const std::string &text, std::map<std::string, std::string> &out, int *dups, int *bad)
{
    int taken = 0; size_t pos = 0;
    if (text.compare(0, 3, "\xEF\xBB\xBF") == 0) pos = 3;
    while (pos < text.size()) {
        size_t e = text.find('\n', pos); if (e == std::string::npos) e = text.size();
        std::string line = trim(text.substr(pos, e - pos)); pos = e + 1;
        if (line.empty() || line[0] == '#') continue;
        size_t eq = line.find(" = ");
        std::string k = eq == std::string::npos ? "" : trim(line.substr(0, eq)), w = eq == std::string::npos ? "" : trim(line.substr(eq + 3));
        if (k.empty() || w.empty()) { if (bad) (*bad)++; continue; }
        if (out.count(k)) { if (dups) (*dups)++; continue; }
        out[k] = w; taken++;
    }
    return taken;
}

static std::vector<std::string> split_bar(const std::string &s)
{
    std::vector<std::string> r; size_t pos = 0;
    while (pos <= s.size()) {
        size_t e = s.find('|', pos); if (e == std::string::npos) e = s.size();
        std::string p = trim(s.substr(pos, e - pos)); if (!p.empty()) r.push_back(p);
        pos = e + 1;
    }
    return r;
}

// the words for a unit: the first of keys ("|" between them) the table holds, then the words of each of appends the
// table holds, each after the last with a space. "" when no key is held (appends alone say nothing). found_key: the key
// that gave the unit's words.
std::string desc_lookup(const std::map<std::string, std::string> &t, const std::string &keys, const std::string &appends, std::string *found_key)
{
    std::string r;
    for (auto &k : split_bar(keys)) {
        auto it = t.find(k);
        if (it != t.end()) { r = it->second; if (found_key) *found_key = k; break; }
    }
    if (r.empty()) return r;
    for (auto &a : split_bar(appends)) {
        auto it = t.find(a);
        if (it != t.end()) r += " " + it->second;
    }
    return r;
}

static std::wstring desc_path() { return std::wstring(g.own_dirw) + L"Chronophone_descriptions.txt"; }

// the table, read again when the file's time stamp changed since the last read (or it came back after being gone)
static void desc_refresh()
{
    WIN32_FILE_ATTRIBUTE_DATA fa;
    if (!GetFileAttributesExW(desc_path().c_str(), GetFileExInfoStandard, &fa)) {
        if (!table_missing) log_line("describe", "Chronophone_descriptions.txt is missing beside the library");
        table_missing = true; table.clear(); table_read = false; return;
    }
    table_missing = false;
    if (table_read && CompareFileTime(&fa.ftLastWriteTime, &table_time) == 0) return;
    FILE *f = _wfopen(desc_path().c_str(), L"rb");
    if (!f) { log_line("describe", "Chronophone_descriptions.txt could not be opened"); table.clear(); table_read = false; table_missing = true; return; }
    std::string text; char buf[8192]; size_t n;
    while ((n = fread(buf, 1, sizeof buf, f)) > 0) text.append(buf, n);
    fclose(f);
    table.clear(); int dups = 0, bad = 0;
    int got = desc_parse(text, table, &dups, &bad);
    table_time = fa.ftLastWriteTime; table_read = true;
    log_line("describe", "Chronophone_descriptions.txt read: %d keys%s", got,
             (dups || bad) ? (std::string(", ") + std::to_string(dups) + " repeated, " + std::to_string(bad) + " not of the form \"key = words\"").c_str() : "");
}

// the readers' record: the unit's keys and its appends; the words said at once (the key's own interrupting line)
void describe_say(const std::string &keys, const std::string &appends)
{
    desc_refresh();
    if (table_missing) { speech_hold("key", true, compose({ Part{ "word", "The descriptions file is missing.", "" } })); return; }
    std::string found, w = desc_lookup(table, keys, appends, &found);
    if (w.empty()) { log_line("describe", "no words for [%s]", keys.c_str()); return; }
    log_line("describe", "%s%s%s", found.c_str(), appends.empty() ? "" : " with ", appends.c_str());   // (the key that gave the words: a wrong line is found by it)
    speech_hold("key", true, compose({ Part{ "word", w, "" } }));      // (the file's own words: a sentence, no game-text cleanup)
}
