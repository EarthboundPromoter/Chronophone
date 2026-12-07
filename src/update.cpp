// update.cpp - the new-version notice (owner, 2026-12-06: "one ping to the repo isn't really that big of a deal").
//
// Once per launch the mod asks GitHub for Chronophone's latest release (the public releases API, metadata only: nothing is
// downloaded) and, when that release is newer than this library, says one line after the greeting: "Chronophone 0.9.8 is
// available." The request carries no word about the player or the game: a fixed address, the name Chronophone as the
// program asking, and the two headers GitHub's API asks for.
//
// Where it runs, and when (the start-up deadlock of 2026-12-06 came from work done at the wrong moment of start-up, on a
// thread of the mod's own, while the game was making its window):
//   - never in the start-up path and never on the game's thread. The pump starts it once, at the first frame after the
//     mod's start-up has said its greeting (pump.cpp), long after the window exists, on a thread of its own;
//   - Windows' web library (winhttp.dll, from the system folder by its full path) is loaded on that thread, then, not when
//     the game loads this library, so nothing is added to the game's start;
//   - every network step has a short limit of its own (NET_LIMIT_MS); the request either answers in that time or fails;
//   - silent on any failure: no network, a refusal, GitHub's hourly limit, an answer that is not a release, a tag that is
//     not three numbers, a draft or a prerelease. The log says which;
//   - the answer is handed back to the game's thread, which says the line through the normal queue (queued, never
//     interrupting) after whatever the frame says, and only ever once. The time the network takes decides only when the
//     line comes, never what it says.
// The setting update_check (1 by default) turns it off.
#include "mod.h"
#include <winhttp.h>

// ---- THE ANSWER'S WORDS: pure functions, tested offline against an answer GitHub really gave, and variants of it ----

// "v0.9.8" or "0.9.8": exactly three whole numbers with dots between, each at most a million, nothing before or after (the
// form the installer reads, installer\src\util.cpp parse_version, so the two agree on every tag)
bool update_parse_version(const std::string &s_in, int v[3])
{
    std::string s = s_in;
    if (!s.empty() && (s[0] == 'v' || s[0] == 'V')) s = s.substr(1);
    size_t i = 0;
    for (int part = 0; part < 3; part++) {
        if (i >= s.size() || s[i] < '0' || s[i] > '9') return false;
        long long x = 0;
        while (i < s.size() && s[i] >= '0' && s[i] <= '9') { x = x * 10 + (s[i] - '0'); if (x > 1000000) return false; i++; }
        v[part] = (int)x;
        if (part < 2) { if (i >= s.size() || s[i] != '.') return false; i++; }
    }
    return i == s.size();
}
int update_compare(const int a[3], const int b[3])
{
    for (int i = 0; i < 3; i++) if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
    return 0;
}

// A small reader for the release (one JSON object, RFC 8259): it walks the whole answer, so an answer cut short or not
// JSON at all is refused, and it takes only the object's own top-level fields "tag_name" (a string), "draft" and
// "prerelease" (true or false). Nothing nested counts (an uploader's or a release note's words never stand in for the
// tag). A field given twice keeps its first value.
namespace {
struct JsonWalk {
    const std::string &t; size_t i;
    explicit JsonWalk(const std::string &text) : t(text), i(0) {}
    void ws() { while (i < t.size() && (t[i] == ' ' || t[i] == '\t' || t[i] == '\n' || t[i] == '\r')) i++; }
    bool lit(const char *w) { size_t n = strlen(w); if (t.compare(i, n, w) != 0) return false; i += n; return true; }
    // a string at i (the opening quote), its text into out (escapes undone; \u kept only for plain ASCII, anything else
    // marks the text as not plain, which a tag never is)
    bool str(std::string *out, bool *plain)
    {
        if (i >= t.size() || t[i] != '"') return false;
        i++;
        if (plain) *plain = true;
        while (i < t.size()) {
            unsigned char c = (unsigned char)t[i++];
            if (c == '"') return true;
            if (c < 0x20) return false;                                 // a raw control character: not JSON
            if (c != '\\') { if (out) *out += (char)c; continue; }
            if (i >= t.size()) return false;
            char e = t[i++];
            switch (e) {
            case '"': case '\\': case '/': if (out) *out += e; break;
            case 'b': case 'f': case 'n': case 'r': case 't': if (plain) *plain = false; break;
            case 'u': {
                if (i + 4 > t.size()) return false;
                int u = 0;
                for (int k = 0; k < 4; k++) {
                    char h = t[i++]; u <<= 4;
                    if (h >= '0' && h <= '9') u |= h - '0'; else if (h >= 'a' && h <= 'f') u |= h - 'a' + 10; else if (h >= 'A' && h <= 'F') u |= h - 'A' + 10; else return false;
                }
                if (u >= 0x20 && u < 0x7F) { if (out) *out += (char)u; } else if (plain) *plain = false;
                break;
            }
            default: return false;
            }
        }
        return false;                                                   // the answer ended inside a string
    }
    bool number()
    {
        size_t s = i;
        if (i < t.size() && t[i] == '-') i++;
        if (i >= t.size() || t[i] < '0' || t[i] > '9') return false;
        while (i < t.size() && ((t[i] >= '0' && t[i] <= '9') || t[i] == '.' || t[i] == 'e' || t[i] == 'E' || t[i] == '+' || t[i] == '-')) i++;
        return i > s;
    }
    // any value, skipped; nesting followed with a stack of closers (no recursion), deep nesting refused
    bool skip()
    {
        std::string closers;
        for (;;) {
            ws();
            if (i >= t.size()) return false;
            char c = t[i];
            if (c == '{' || c == '[') {
                if (closers.size() >= 64) return false;
                closers += (c == '{' ? '}' : ']'); i++; ws();
                if (i < t.size() && t[i] == closers.back()) { i++; closers.pop_back(); goto after_value; }
                if (closers.back() == '}') { if (!str(0, 0)) return false; ws(); if (i >= t.size() || t[i] != ':') return false; i++; }
                continue;                                               // the first value inside
            }
            if (c == '"') { if (!str(0, 0)) return false; }
            else if (c == 't') { if (!lit("true")) return false; }
            else if (c == 'f') { if (!lit("false")) return false; }
            else if (c == 'n') { if (!lit("null")) return false; }
            else if (!number()) return false;
        after_value:
            for (;;) {
                if (closers.empty()) return true;
                ws();
                if (i >= t.size()) return false;
                if (t[i] == ',') {
                    i++; ws();
                    if (closers.back() == '}') { if (!str(0, 0)) return false; ws(); if (i >= t.size() || t[i] != ':') return false; i++; }
                    break;                                              // the next value
                }
                if (t[i] != closers.back()) return false;
                i++; closers.pop_back();
            }
        }
    }
};
}

// the release's own tag and flags; false when the answer is not one well-formed JSON object
bool update_read_release(const std::string &json, std::string &tag, bool &has_tag, bool &draft, bool &prerelease)
{
    tag.clear(); has_tag = false; draft = false; prerelease = false;
    JsonWalk w(json);
    if (json.compare(0, 3, "\xEF\xBB\xBF") == 0) w.i = 3;            // a UTF-8 byte order mark, if any
    w.ws();
    if (w.i >= json.size() || json[w.i] != '{') return false;
    w.i++; w.ws();
    bool seen_draft = false, seen_pre = false;
    if (w.i < json.size() && json[w.i] == '}') { w.i++; }
    else for (;;) {
        std::string key; bool plain;
        if (!w.str(&key, &plain)) return false;
        w.ws(); if (w.i >= json.size() || json[w.i] != ':') return false; w.i++; w.ws();
        if (key == "tag_name" && !has_tag && w.i < json.size() && json[w.i] == '"') {
            std::string v; bool vplain;
            if (!w.str(&v, &vplain)) return false;
            if (vplain) { tag = v; has_tag = true; } else { tag.clear(); has_tag = true; }   // a tag with control characters is no tag: kept as empty, so it fails as a version
        } else if ((key == "draft" && !seen_draft) || (key == "prerelease" && !seen_pre)) {
            bool v;
            if (w.lit("true")) v = true; else if (w.lit("false")) v = false; else if (!w.skip()) return false; else v = false;
            if (key == "draft") { draft = v; seen_draft = true; } else { prerelease = v; seen_pre = true; }
        } else if (!w.skip()) return false;
        w.ws();
        if (w.i >= json.size()) return false;
        if (json[w.i] == ',') { w.i++; w.ws(); continue; }
        if (json[w.i] == '}') { w.i++; break; }
        return false;
    }
    w.ws();
    return w.i == json.size();                                          // nothing after the object
}

// The whole decision for one answer: the line to say ("" for none) and, in why, a few words for the log.
// status: the HTTP status (0 when the request failed before any answer); current: this library's version.
std::string update_line_for(int status, const std::string &body, const char *current, std::string &why)
{
    char t[200];
    if (status != 200) {
        if (status == 403 || status == 429) _snprintf(t, sizeof t, "GitHub refused (HTTP %d, likely its hourly limit for this connection)", status);
        else _snprintf(t, sizeof t, "GitHub answered HTTP %d", status);
        t[sizeof t - 1] = 0; why = t; return "";
    }
    std::string tag; bool has_tag, draft, pre;
    if (!update_read_release(body, tag, has_tag, draft, pre)) { why = "the answer was not a release (not one JSON object)"; return ""; }
    if (!has_tag) { why = "the answer has no tag_name"; return ""; }
    int v[3], c[3];
    std::string shown = tag.size() > 40 ? tag.substr(0, 40) + "..." : tag;
    for (auto &ch : shown) if ((unsigned char)ch < 0x20 || (unsigned char)ch >= 0x7F) ch = '?';
    if (!update_parse_version(tag, v)) { why = "the latest release's tag \"" + shown + "\" is not a version (vX.Y.Z)"; return ""; }
    if (draft || pre) { why = "the latest release " + shown + " is marked " + (draft ? "a draft" : "a prerelease"); return ""; }
    if (!update_parse_version(current, c)) { why = std::string("this library's own version \"") + current + "\" is not X.Y.Z"; return ""; }
    int cmp = update_compare(v, c);
    _snprintf(t, sizeof t, "%d.%d.%d", v[0], v[1], v[2]); t[sizeof t - 1] = 0;
    if (cmp <= 0) { why = "the latest release is " + shown + " and this is " + current + (cmp == 0 ? ": nothing to say" : ", newer than the release: nothing to say"); return ""; }
    why = "the latest release is " + shown + ", newer than this " + current;
    return std::string(TBA_NAME) + " " + t + " is available.";
}

// ---- THE REQUEST, on its own thread ----
static const wchar_t *const UPD_HOST = L"api.github.com";
static const wchar_t *const UPD_PATH = L"/repos/EarthboundPromoter/Chronophone/releases/latest";
#define NET_LIMIT_MS 4000                 // each network step: the name lookup, the connection, sending, the answer's arrival
#define BODY_LIMIT (256 * 1024)           // a release's answer is about 12 KB; anything past this is not one

static volatile long upd_state;           // 0 not started; 1 asking (the thread runs); 2 answered (upd_line and upd_why set); 3 done or off
static std::string upd_line, upd_why;     // written by the thread before upd_state becomes 2, read by the game's thread after

static DWORD WINAPI update_thread(LPVOID)
{
    std::string why, body; int status = 0; DWORD err = 0;
    // Windows' web library, by its full path in the system folder (never a file of that name beside the game), on this
    // thread, now. Kept loaded: it may still have work of its own winding down after the handles close.
    wchar_t sys[MAX_PATH]; UINT n = GetSystemDirectoryW(sys, MAX_PATH);
    HMODULE w = (n && n < MAX_PATH - 16) ? LoadLibraryW((std::wstring(sys, n) + L"\\winhttp.dll").c_str()) : 0;
#define WF(name) decltype(&name) p##name = w ? (decltype(&name))GetProcAddress(w, #name) : 0
    WF(WinHttpOpen); WF(WinHttpSetTimeouts); WF(WinHttpSetOption); WF(WinHttpConnect); WF(WinHttpOpenRequest); WF(WinHttpSendRequest);
    WF(WinHttpReceiveResponse); WF(WinHttpQueryHeaders); WF(WinHttpQueryDataAvailable); WF(WinHttpReadData); WF(WinHttpCloseHandle);
#undef WF
    if (!pWinHttpOpen || !pWinHttpSetTimeouts || !pWinHttpSetOption || !pWinHttpConnect || !pWinHttpOpenRequest || !pWinHttpSendRequest ||
        !pWinHttpReceiveResponse || !pWinHttpQueryHeaders || !pWinHttpQueryDataAvailable || !pWinHttpReadData || !pWinHttpCloseHandle) {
        why = w ? "Windows' web library lacks a function" : "Windows' web library (winhttp.dll) could not be loaded";
    } else {
        HINTERNET s = pWinHttpOpen(L"Chronophone", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
        if (!s) s = pWinHttpOpen(L"Chronophone", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);   // (Windows before 8.1)
        HINTERNET c = 0, q = 0;
        if (s) {
            pWinHttpSetTimeouts(s, NET_LIMIT_MS, NET_LIMIT_MS, NET_LIMIT_MS, NET_LIMIT_MS);
            DWORD prot = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 | 0x00002000 /* TLS 1.3 */;
            if (!pWinHttpSetOption(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &prot, sizeof prot)) { prot = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2; pWinHttpSetOption(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &prot, sizeof prot); }
            c = pWinHttpConnect(s, UPD_HOST, INTERNET_DEFAULT_HTTPS_PORT, 0);
        }
        if (c) q = pWinHttpOpenRequest(c, L"GET", UPD_PATH, 0, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE);
        if (q) { DWORD lim = NET_LIMIT_MS; pWinHttpSetOption(q, WINHTTP_OPTION_RECEIVE_RESPONSE_TIMEOUT, &lim, sizeof lim); }
        if (!q || !pWinHttpSendRequest(q, L"Accept: application/vnd.github+json\r\nX-GitHub-Api-Version: 2022-11-28\r\n", (DWORD)-1L, WINHTTP_NO_REQUEST_DATA, 0, 0, 0) ||
            !pWinHttpReceiveResponse(q, 0)) {
            err = GetLastError();
        } else {
            DWORD code = 0, size = sizeof code;
            pWinHttpQueryHeaders(q, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &code, &size, WINHTTP_NO_HEADER_INDEX);
            status = (int)code;
            for (;;) {
                DWORD avail = 0, got = 0;
                if (!pWinHttpQueryDataAvailable(q, &avail)) { err = GetLastError(); break; }
                if (avail == 0) break;
                if (body.size() + avail > BODY_LIMIT) { status = -1; break; }
                size_t at = body.size(); body.resize(at + avail);
                if (!pWinHttpReadData(q, &body[at], avail, &got)) { err = GetLastError(); body.resize(at); break; }
                body.resize(at + got);
            }
        }
        if (q) pWinHttpCloseHandle(q);
        if (c) pWinHttpCloseHandle(c);
        if (s) pWinHttpCloseHandle(s);
    }
    std::string line;
    if (!why.empty()) {}
    else if (status == -1) why = "the answer was larger than any release's";
    else if (err) { char t[96]; _snprintf(t, sizeof t, "GitHub could not be reached (WinHTTP error %lu)", err); t[sizeof t - 1] = 0; why = t; }
    else line = update_line_for(status, body, TBA_VERSION, why);
    upd_line = line; upd_why = why;
    InterlockedExchange(&upd_state, 2);
    return 0;
}

// The game's thread, once per frame after the mod's start-up (pump.cpp). The first call starts the request (the greeting
// was said in an earlier frame); a later call, the first after the answer came, logs it and holds its line, once.
void update_check_frame()
{
    long st = upd_state;
    if (st == 3 || st == 1) return;
    if (st == 0) {
        upd_state = 3;
        if (!settings.update_check) { log_line("update", "the new-version check is off (update_check = 0)"); return; }
        upd_state = 1;
        HANDLE h = CreateThread(0, 0, update_thread, 0, 0, 0);
        if (!h) { upd_state = 3; log_line("update", "the new-version check could not start its thread (error %lu)", GetLastError()); return; }
        CloseHandle(h);
        log_line("update", "asking GitHub for the latest release");
        return;
    }
    // st == 2: the answer
    InterlockedExchange(&upd_state, 3);
    log_line("update", "%s%s", upd_why.c_str(), upd_line.empty() ? "" : "; said");
    if (!upd_line.empty()) speech_hold("update", false, upd_line);
}
