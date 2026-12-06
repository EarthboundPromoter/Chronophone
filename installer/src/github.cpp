// GitHub: the release list (unauthenticated API), the zip download, and plain words for what can go wrong.
#include "app.h"
#include <winhttp.h>
#include <algorithm>
#include <cstdlib>

#ifndef WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3
#define WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3 0x00002000
#endif

static HINTERNET open_session()
{
    std::wstring ua = L"ChronophoneInstaller/" + widen(INSTALLER_VERSION);
    HINTERNET s = WinHttpOpen(ua.c_str(), WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!s) s = WinHttpOpen(ua.c_str(), WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!s) return nullptr;
    WinHttpSetTimeouts(s, 15000, 15000, 30000, 30000);
    DWORD protocols = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 | WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
    if (!WinHttpSetOption(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &protocols, sizeof protocols)) {
        protocols = WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
        WinHttpSetOption(s, WINHTTP_OPTION_SECURE_PROTOCOLS, &protocols, sizeof protocols);
    }
    return s;
}

static std::string header(HINTERNET req, const wchar_t *name)
{
    wchar_t buf[256];
    DWORD size = sizeof buf;
    if (!WinHttpQueryHeaders(req, WINHTTP_QUERY_CUSTOM, name, buf, &size, WINHTTP_NO_HEADER_INDEX)) return std::string();
    return narrow(std::wstring(buf, size / sizeof(wchar_t)));
}

HttpReply http_get(const std::wstring &url, bool api, size_t max_bytes)
{
    HttpReply r;
    URL_COMPONENTS uc;
    ZeroMemory(&uc, sizeof uc);
    uc.dwStructSize = sizeof uc;
    uc.dwHostNameLength = (DWORD)-1;
    uc.dwUrlPathLength = (DWORD)-1;
    uc.dwExtraInfoLength = (DWORD)-1;
    if (!WinHttpCrackUrl(url.c_str(), 0, 0, &uc)) { r.winerr = GetLastError(); return r; }
    std::wstring host(uc.lpszHostName, uc.dwHostNameLength);
    std::wstring path(uc.lpszUrlPath, uc.dwUrlPathLength);
    if (uc.lpszExtraInfo) path += std::wstring(uc.lpszExtraInfo, uc.dwExtraInfoLength);

    HINTERNET s = open_session();
    if (!s) { r.winerr = GetLastError(); return r; }
    HINTERNET c = WinHttpConnect(s, host.c_str(), uc.nPort, 0);
    HINTERNET q = c ? WinHttpOpenRequest(c, L"GET", path.c_str(), nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                         uc.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0)
                    : nullptr;
    std::wstring headers = api ? L"Accept: application/vnd.github+json\r\nX-GitHub-Api-Version: 2022-11-28\r\n"
                               : L"Accept: application/octet-stream\r\n";
    if (!q || !WinHttpSendRequest(q, headers.c_str(), (DWORD)-1L, WINHTTP_NO_REQUEST_DATA, 0, 0, 0) || !WinHttpReceiveResponse(q, nullptr)) {
        r.winerr = GetLastError();
        if (!r.winerr) r.winerr = ERROR_WINHTTP_CONNECTION_ERROR;
    } else {
        DWORD code = 0, size = sizeof code;
        WinHttpQueryHeaders(q, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &code, &size, WINHTTP_NO_HEADER_INDEX);
        r.status = (int)code;
        r.remaining = header(q, L"X-RateLimit-Remaining");
        r.reset = header(q, L"X-RateLimit-Reset");
        r.retry_after = header(q, L"Retry-After");
        while (true) {
            DWORD avail = 0;
            if (!WinHttpQueryDataAvailable(q, &avail)) { r.winerr = GetLastError(); break; }
            if (avail == 0) break;
            if (r.body.size() + avail > max_bytes) { r.too_large = true; break; }
            size_t at = r.body.size();
            r.body.resize(at + avail);
            DWORD got = 0;
            if (!WinHttpReadData(q, &r.body[at], avail, &got)) { r.winerr = GetLastError(); r.body.resize(at); break; }
            r.body.resize(at + got);
        }
    }
    if (q) WinHttpCloseHandle(q);
    if (c) WinHttpCloseHandle(c);
    WinHttpCloseHandle(s);
    return r;
}

Outcome classify_reply(const HttpReply &r)
{
    Outcome o;
    if (r.winerr) {
        switch (r.winerr) {
        case ERROR_WINHTTP_SECURE_FAILURE:
        case ERROR_WINHTTP_SECURE_INVALID_CA:
        case ERROR_WINHTTP_SECURE_CERT_DATE_INVALID:
        case ERROR_WINHTTP_SECURE_CERT_CN_INVALID:
            o.err = Err::Offline;
            o.message = L"Could not make a secure connection to GitHub. Check that the date and time on this computer are right, then try again.";
            return o;
        default:
            // name not resolved, no connection, timed out, connection reset: all the same to the player
            o.err = Err::Offline;
            o.message = L"Could not reach GitHub. Check that you are connected to the internet, then try again.";
            return o;
        }
    }
    if (r.too_large) {
        o.err = Err::Http;
        o.message = L"GitHub sent more data than a Chronophone release should hold, so the download was stopped.";
        return o;
    }
    bool limited = r.status == 429 || (r.status == 403 && (r.remaining == "0" || !r.retry_after.empty()));
    if (limited) {
        o.err = Err::RateLimit;
        std::wstring when;
        if (r.remaining == "0" && !r.reset.empty()) when = local_time_of_unix(_atoi64(r.reset.c_str()));
        else if (!r.retry_after.empty()) {
            FILETIME ft;
            GetSystemTimeAsFileTime(&ft);
            ULARGE_INTEGER u;
            u.LowPart = ft.dwLowDateTime;
            u.HighPart = ft.dwHighDateTime;
            long long now = (long long)(u.QuadPart / 10000000ULL) - 11644473600LL;
            when = local_time_of_unix(now + _atoi64(r.retry_after.c_str()));
        }
        o.message = L"GitHub limits how often it can be asked about releases, and your internet connection has reached that limit for now. ";
        o.message += when.empty() ? L"Try again in an hour." : L"Try again after " + when + L".";
        return o;
    }
    if (r.status != 200) {
        o.err = Err::Http;
        o.message = L"GitHub answered with an error (HTTP " + std::to_wstring(r.status) + L"). Try again later.";
        return o;
    }
    return o;
}

static std::string strip_digest(const std::string &d)
{
    std::string s = lower_a(d);
    if (s.compare(0, 7, "sha256:") != 0) return std::string();
    s = s.substr(7);
    if (s.size() != 64 || s.find_first_not_of("0123456789abcdef") != std::string::npos) return std::string();
    return s;
}

bool parse_releases(const std::string &text, std::vector<Release> &out)
{
    out.clear();
    Json root;
    if (!json_parse(text, root) || root.type != Json::Arr) return false;
    for (auto &j : root.a) {
        if (j.type != Json::Obj) continue;
        Release r;
        r.tag = j.str("tag_name");
        r.name = j.str("name");
        r.body = j.str("body");
        r.published = j.str("published_at").substr(0, 10);
        r.draft = j.flag("draft");
        r.prerelease = j.flag("prerelease");
        int v[3];
        if (!parse_version(r.tag, v)) continue;
        r.version = (r.tag[0] == 'v' || r.tag[0] == 'V') ? r.tag.substr(1) : r.tag;
        const Json *assets = j.get("assets");
        if (assets && assets->type == Json::Arr) {
            std::string want = lower_a("Chronophone-" + r.version + ".zip");
            for (auto &a : assets->a) {
                if (lower_a(a.str("name")) != want) continue;
                r.asset_name = a.str("name");
                r.asset_url = a.str("browser_download_url");
                r.asset_sha256 = strip_digest(a.str("digest"));
                r.asset_size = (long long)a.num("size");
                break;
            }
        }
        out.push_back(r);
    }
    return true;
}

ReleaseList fetch_releases(const std::wstring &url)
{
    ReleaseList list;
    HttpReply r = http_get(url, true, 8 << 20);
    list.result = classify_reply(r);
    if (!list.result.ok()) return list;
    if (!parse_releases(r.body, list.releases)) {
        list.result.err = Err::Http;
        list.result.message = L"GitHub's answer about releases could not be read. Try again later.";
    }
    return list;
}

const Release *latest_of(const std::vector<Release> &list)
{
    const Release *best = nullptr;
    for (auto &r : list) {
        if (r.draft || r.prerelease || r.asset_url.empty()) continue;
        if (!best || compare_versions(r.version, best->version) > 0) best = &r;
    }
    return best;
}

std::vector<const Release *> notes_between(const std::vector<Release> &list, const std::string &from, const std::string &to)
{
    std::vector<const Release *> out;
    int v[3];
    bool have_from = parse_version(from, v);
    for (auto &r : list) {
        if (r.draft || r.prerelease) continue;
        int c_to = compare_versions(r.version, to);
        if (c_to > 0) continue;
        if (have_from ? compare_versions(r.version, from) <= 0 : c_to != 0) continue;
        out.push_back(&r);
    }
    std::sort(out.begin(), out.end(), [](const Release *a, const Release *b) { return compare_versions(a->version, b->version) < 0; });
    return out;
}

// Release bodies are Markdown; the box shows them as plain lines.
std::wstring notes_text(const std::vector<const Release *> &list)
{
    std::wstring out;
    for (auto *r : list) {
        if (!out.empty()) out += L"\r\n\r\n";
        out += L"Version " + widen(r->version);
        if (!r->published.empty()) out += L", released " + widen(r->published);
        out += L"\r\n";
        std::string body;
        for (size_t i = 0; i < r->body.size(); i++) {
            char c = r->body[i];
            if (c == '\r' || c == '`') continue;
            if (c == '*' && i + 1 < r->body.size() && r->body[i + 1] == '*') { i++; continue; }
            body += c;
        }
        while (!body.empty() && (body.back() == '\n' || body.back() == ' ')) body.pop_back();
        if (body.empty()) body = "(No notes for this version.)";
        std::wstring w = widen(body);
        for (size_t i = 0; i < w.size(); i++) {
            if (w[i] == L'\n') out += L"\r\n";
            else out += w[i];
        }
    }
    return out;
}

Outcome download_release(const Release &r, std::string &data)
{
    data.clear();
    HttpReply reply = http_get(widen(r.asset_url), false, 100 << 20);
    Outcome o = classify_reply(reply);
    if (!o.ok()) return o;
    if (r.asset_size > 0 && (long long)reply.body.size() != r.asset_size) {
        o.err = Err::HashMismatch;
        o.message = L"The download stopped before the whole file arrived, so nothing was installed. Try again.";
        return o;
    }
    data.swap(reply.body);
    return o;
}
