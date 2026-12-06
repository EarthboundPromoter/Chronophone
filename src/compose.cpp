// compose.cpp - the composer: typed parts in, one utterance out. A pure function of its parts.
//
// The pump hands over structured parts (a title, a label, a state word, a value, a block of text, a
// position), never preformatted sentences. Cleanup happens per part, before joining: the game's icon tokens
// become the game's own words, the blank padding a label leaves where an icon was drawn becomes that icon's
// word, the battle log's colour marker is removed, and layout line breaks become spaces. No content-changing
// pass ever runs across the joined utterance. Joining rules live here and only here: a title is its own
// sentence and comes first, state words follow their label after a comma, and a browse position ("2 of 4")
// always trails the utterance.
#include "mod.h"
#include <map>
#include <ctype.h>

static std::map<std::string, std::string> skill_words; // lowercased token tail -> the game's own word

static std::string lower(const std::string &s) { std::string r = s; for (auto &c : r) c = (char)tolower((unsigned char)c); return r; }

void compose_set_skill_word(const std::string &tail, const std::string &word) { if (!tail.empty() && !word.empty()) skill_words[lower(tail)] = word; }

static std::string spaced(const std::string &tail) { std::string r = tail; for (auto &c : r) if (c == '_') c = ' '; return r; }

// family: "skilltype", "effecticon" or "sprite"; tail as written in the token or the image name
static std::string icon_word(const std::string &family, const std::string &tail_in)
{
    std::string tail = lower(tail_in);
    if (family == "skilltype") {
        // owner rulings 2026-11-30: the game's own words; "MP healing" and "MP" fill the two gaps; the game's
        // misspelled "Lighting" token (one hidden trait) is spoken "Lightning"
        if (tail == "mphealing") return "MP healing";
        if (tail == "mp") return "MP";
        if (tail == "lighting") tail = "lightning";
        auto it = skill_words.find(tail);
        if (it != skill_words.end()) return it->second;
        if (tail == "alcohol") return "Booze";
        std::string r = tail; if (!r.empty()) r[0] = (char)toupper((unsigned char)r[0]);
        return r;
    }
    if (family == "sprite") {
        if (tail == "infinity_med") return "infinite";
        if (tail == "particle_icon") return "particle";
    }
    return spaced(tail);
}

static std::string icon_word_from_image(const std::string &img_in)
{
    std::string img = lower(img_in);
    size_t dot = img.rfind(".png"); if (dot != std::string::npos) img = img.substr(0, dot);
    if (img.compare(0, 3, "si_") == 0) return icon_word("skilltype", img.substr(3));
    if (img.compare(0, 3, "ei_") == 0) return icon_word("effecticon", img.substr(3));
    // a building upgrade's level pips ("level_1_building"): three pips, so many filled (the game's tutorial: "Each
    // upgrade has three potential levels")
    if (img.compare(0, 6, "level_") == 0 && img.size() > 15 && img.compare(img.size() - 9, 9, "_building") == 0)
        return "level " + img.substr(6, img.size() - 15) + " of 3";
    // a distortion's rarity picture (tinted by rarity; the game has no words for the four rarities): "rarity 1" to
    // "rarity 4", and "negative" for the negative ones
    if (img == "dist_negative") return "negative";
    if (img.compare(0, 5, "dist_") == 0 && img.size() == 6 && isdigit((unsigned char)img[5])) return std::string("rarity ") + (char)(img[5] + 1);
    return icon_word("sprite", img);
}

// does one of the next few words repeat the icon's word? ("Power" after the power-up icon, "Beasts" after the beast icon)
// Only within the same sentence: "designated by the [Stun] icon. Stun damage stops..." keeps its word.
static bool next_repeats(const std::string &word, const std::string &s, size_t from, int lookahead)
{
    std::string w = lower(word); size_t sp = w.find(' '); if (sp != std::string::npos) w = w.substr(0, sp);
    if (w.empty()) return true;
    size_t i = from;
    for (int k = 0; k < lookahead; k++) {
        while (i < s.size() && !isalnum((unsigned char)s[i]) && s[i] != 1) { if (s[i] == '.' || s[i] == '!' || s[i] == '?' || s[i] == ':' || s[i] == '\n') return false; i++; }
        if (i >= s.size() || s[i] == 1) return false;
        size_t j = i; while (j < s.size() && isalnum((unsigned char)s[j])) j++;
        std::string nx = lower(s.substr(i, j - i));
        if (nx.compare(0, w.size(), w) == 0) return true;
        i = j;
    }
    return false;
}

std::string clean_game_text(const std::string &text, const std::string &icons)
{
    std::string s = text;
    // 1. the battle log's colour marker
    for (size_t p; (p = s.find("|C|")) != std::string::npos;) s.erase(p, 3);
    // 2. icon padding: a label keeps blank spaces where each icon was drawn. Each icon arrives as "image@position",
    //    the position being where its spaces start in the label's text (the game's own bookkeeping for the icon).
    //    The spaces become a marker holding the icon's word. Without a position, runs of spaces are matched in order.
    if (!icons.empty()) {
        struct Ic { std::string name; int pos; };
        std::vector<Ic> ics; size_t a = 0; bool positioned = true;
        while (a <= icons.size()) {
            size_t b = icons.find(',', a); if (b == std::string::npos) b = icons.size();
            if (b > a) { Ic ic; std::string e = icons.substr(a, b - a); size_t at = e.find('@'); ic.name = e.substr(0, at); ic.pos = at == std::string::npos ? -1 : atoi(e.c_str() + at + 1); if (ic.pos < 0) positioned = false; ics.push_back(ic); }
            a = b + 1;
        }
        for (size_t k = 0; k < ics.size(); k++) {     // the game puts a line break before an icon that starts a wrapped line
            while (positioned && ics[k].pos < (int)s.size() && (s[ics[k].pos] == '\n' || s[ics[k].pos] == '\r')) s[ics[k].pos] = ' ';   // a line break AT an icon's position is the game's layout: a plain space
            if (positioned && (ics[k].pos >= (int)s.size() || s[ics[k].pos] != ' ')) positioned = false;
            if (positioned && k > 0 && ics[k].pos <= ics[k - 1].pos) positioned = false;
        }
        std::string o; size_t k = 0;
        for (size_t i = 0; i < s.size();) {
            if (positioned && k < ics.size() && (int)i == ics[k].pos) {
                size_t stop = k + 1 < ics.size() ? (size_t)ics[k + 1].pos : s.size();
                size_t j = i; while (j < s.size() && j < stop && s[j] == ' ') j++;
                o += ' '; o += '\x01'; o += icon_word_from_image(ics[k++].name); o += '\x02'; o += ' '; i = j; continue;
            }
            if (!positioned && s[i] == ' ' && k < ics.size()) {
                size_t j = i; while (j < s.size() && s[j] == ' ') j++;
                bool at_line_start = (i == 0 || s[i - 1] == '\n');
                if (j - i >= 2 || (at_line_start && j - i >= 1)) { o += ' '; o += '\x01'; o += icon_word_from_image(ics[k++].name); o += '\x02'; o += ' '; i = j; continue; }
            }
            o += s[i++];
        }
        for (; k < ics.size(); k++) { o += ' '; o += '\x01'; o += icon_word_from_image(ics[k].name); o += '\x02'; } // an icon with no padding found: kept, at the end
        s = o;
    }
    // 3. raw icon tokens (text taken from a live object's own description rather than a label)
    {
        static const char *fam[] = { "skilltype.", "effecticon.", "sprite." };
        std::string low = lower(s), o; size_t i = 0;
        while (i < s.size()) {
            int f = -1;
            for (int k = 0; k < 3; k++) if (low.compare(i, strlen(fam[k]), fam[k]) == 0 && (i == 0 || !isalnum((unsigned char)s[i - 1]))) f = k;
            if (f < 0) { o += s[i++]; continue; }
            size_t j = i + strlen(fam[f]), e = j;
            while (e < s.size() && !isspace((unsigned char)s[e]) && s[e] != ':' && s[e] != '.' && s[e] != ',') e++;
            std::string family(fam[f]); family.erase(family.size() - 1);
            o += '\x01'; o += icon_word(family, s.substr(j, e - j)); o += '\x02';
            i = e;
        }
        s = o;
    }
    // 4. each marked icon becomes its word, unless the next word already says it
    {
        std::string o; size_t i = 0;
        while (i < s.size()) {
            if (s[i] != 1) { o += s[i++]; continue; }
            size_t e = s.find('\x02', i); if (e == std::string::npos) { i++; continue; }
            std::string w = s.substr(i + 1, e - i - 1);
            if (!next_repeats(w, s, e + 1, 2)) { o += w; }
            i = e + 1;
        }
        s = o;
    }
    // 4b. the game's attribute abbreviations ("Increases POW and TGH based on TEC") become the attribute names the
    //     game itself uses on the status screen; a speech engine reads the bare capitals as words or letters. Only a
    //     whole word in capitals is changed. (The same words as tba_attr in readers.hx.)
    {
        static const char *ab[][2] = { {"POW","Power"}, {"TGH","Toughness"}, {"END","Endurance"}, {"FCS","Focus"}, {"DSC","Discipline"},
                                       {"WIS","Wisdom"}, {"SPD","Speed"}, {"AGI","Agility"}, {"TEC","Technique"}, {"DEF","Defense"} };
        std::string o; size_t i = 0;
        while (i < s.size()) {
            if (isupper((unsigned char)s[i]) && (i == 0 || !isalnum((unsigned char)s[i - 1]))) {
                size_t j = i; while (j < s.size() && isalnum((unsigned char)s[j])) j++;
                std::string w = s.substr(i, j - i); const char *rep = nullptr;
                for (auto &p : ab) if (w == p[0]) rep = p[1];
                if (rep) { o += rep; i = j; continue; }
                o += w; i = j; continue;
            }
            o += s[i++];
        }
        s = o;
    }
    // 4c. stage directions in dialogue ("*sigh*", "*sniff sniff* Korr?"): the asterisks mark an action, and a speech
    //     engine may say "star". The words are kept, in brackets, which screen readers pass over at the usual setting.
    {
        std::string o; size_t i = 0;
        while (i < s.size()) {
            if (s[i] == '*') {
                size_t e = s.find('*', i + 1);
                if (e != std::string::npos && e > i + 1 && e - i <= 40 && s.find('\n', i) > e && !isspace((unsigned char)s[i + 1])) {
                    o += '('; o += s.substr(i + 1, e - i - 1); o += ')'; i = e + 1; continue;
                }
            }
            o += s[i++];
        }
        s = o;
    }
    // 5. layout: a blank line is a break between statements; other line breaks and runs of spaces are one space
    {
        std::string o;
        for (size_t i = 0; i < s.size(); i++) {
            char c = s[i];
            if (c == '\r') continue;
            if (c == '\n') {
                size_t j = i; int nl = 0; while (j < s.size() && (s[j] == '\n' || s[j] == '\r' || s[j] == ' ')) { if (s[j] == '\n') nl++; j++; }
                while (!o.empty() && o.back() == ' ') o.pop_back();
                // a blank line always separates statements; a single authored line break does when a new statement plainly starts after it
                bool starts = j < s.size() && (isupper((unsigned char)s[j]) || isdigit((unsigned char)s[j]) || s[j] == 1);
                if ((nl >= 2 || starts) && !o.empty() && j < s.size()) { size_t q = o.size() - 1; while (q > 0 && (o[q] == '"' || o[q] == '\'' || o[q] == ')')) q--; char l = o[q]; if (l != '.' && l != '!' && l != '?' && l != ':' && l != ';' && l != ',') o += '.'; }
                o += ' '; i = j - 1; continue;
            }
            if (c == '\t') c = ' ';
            if (c == ' ' && (o.empty() || o.back() == ' ')) continue;
            if ((c == ',' || c == '.' || c == ';') && !o.empty() && o.back() == ' ') o.pop_back();   // an icon's padding before punctuation
            o += c;
        }
        while (!o.empty() && o.back() == ' ') o.pop_back();
        s = o;
    }
    return s;
}

static bool ends_sentence(const std::string &u)
{
    if (u.empty()) return true;
    size_t k = u.size() - 1;
    // a closing quote or bracket after the sentence's own stop ("the "conduit space."") still ends it
    while (k > 0 && (u[k] == '"' || u[k] == '\'' || u[k] == ')')) k--;
    char l = u[k];
    // a value the game hides as question marks ("HP ???/???") is not a question: it runs on like any value
    if (l == '?' && k > 0 && u[k - 1] == '?') return false;
    // a line the game ends with a comma or semicolon runs on into the next one: no full stop is added after it
    return l == '.' || l == '!' || l == '?' || l == ':' || l == ',' || l == ';';
}

std::string compose(const std::vector<Part> &parts)
{
    std::string u, pos; bool last_fragment = false;
    // A picture beside a label that already names it (the skill details box draws each type's picture and then its
    // name, SkillMenuMoreInfo.new lines 74 and 76; a skill row draws "PASSIVE" and the passive type's picture) is said
    // once: an icon part whose word is the whole text of another part of the same utterance is left out (2026-12-04).
    std::vector<std::string> said_words;
    for (auto &p : parts)
        if (p.type == "label" || p.type == "value" || p.type == "text" || p.type == "title" || p.type == "help" || p.type == "panel")
            said_words.push_back(lower(clean_game_text(p.text, p.icons)));
    auto fragment = [&](const std::string &t) {
        if (t.empty()) return;
        if (u.empty()) u = t; else if (last_fragment && !ends_sentence(u)) u += ", " + t; else u += " " + t;
        last_fragment = true;
    };
    // (2026-12-06) whether the utterance ends in the full stop the composer itself put after a "lead" part, which the
    // state words right after it take back: "Leon's turn continues, no honor" (it had been "Leon's turn continues. no
    // honor", heard). Any other part after a lead starts after the stop, as after a word: "Iana's turn. HP 596/596".
    bool lead_stop = false;
    auto sentence = [&](const std::string &t) {
        if (t.empty()) return;
        if (!u.empty()) { if (!ends_sentence(u)) u += "."; u += " "; }
        u += t; if (!ends_sentence(u)) u += ".";
        last_fragment = false;
    };
    for (auto &p : parts) {
        bool after_lead = lead_stop; lead_stop = false;
        if (p.type == "lead") {                     // the mod's own sentence whose state words follow it after a comma (the turn line)
            if (p.text.empty()) continue;
            bool own = !p.text.empty() && ends_sentence(p.text);
            sentence(p.text);
            lead_stop = !own && !u.empty() && u.back() == '.';
            continue;
        }
        if (after_lead && p.type == "state" && !p.text.empty()) { u.pop_back(); u += ", " + p.text; last_fragment = true; continue; }
        if (p.type == "pos") {                      // "n,m": always trails
            if (!settings.positions) continue;
            size_t c = p.text.find(','); if (c == std::string::npos) continue;
            pos = p.text.substr(0, c) + " of " + p.text.substr(c + 1);
        }
        else if (p.type == "title") { if (settings.menu_titles) sentence(clean_game_text(p.text, p.icons)); }
        else if (p.type == "help" || p.type == "panel") {
            // "panel": the panel beside the selection, read after it automatically (setting panel_auto, owner ruling 3b-2)
            if (p.type == "help" ? settings.help_lines : settings.panel_auto) { std::string t = clean_game_text(p.text, p.icons); if (t.size() <= 28 && !ends_sentence(t)) fragment(t); else sentence(t); }
        }
        else if (p.type == "text") {
            // a short line with no full stop of its own ("HP", "662/662", "Ranger") joins its neighbours with commas;
            // a line that is a statement stands as its own sentence
            std::string t = clean_game_text(p.text, p.icons);
            if (t.size() <= 28 && !ends_sentence(t)) fragment(t); else sentence(t);
        }
        else if (p.type == "word") sentence(p.text);                                   // the mod's own sentence
        else if (p.type == "speaker") { std::string t = clean_game_text(p.text, p.icons); if (!t.empty()) { if (!u.empty()) { if (!ends_sentence(u)) u += "."; u += " "; } u += t; if (!ends_sentence(u)) u += ":"; last_fragment = false; } }
        else if (p.type == "icon") {                                                   // a meaningful picture in a box, by its image name
            std::string w = icon_word_from_image(p.text);
            if (w == "lock") w = "locked";
            bool named = false; for (auto &s : said_words) if (s == lower(w)) named = true;
            if (!named) fragment(w);
        }
        else if (p.type == "state") fragment(p.text);                                  // the mod's own state word
        else fragment(clean_game_text(p.text, p.icons));                               // label, value
    }
    if (!pos.empty()) { if (u.empty()) u = pos; else if (ends_sentence(u)) u += " " + pos; else u += ", " + pos; }
    return u;
}
