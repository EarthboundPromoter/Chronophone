// The test modes. Both work only in fake game folders they make under the folder they are given: a folder named
// "Time Break Chronicles" holding a dummy TimeBreak.exe (and a dummy lime.ndll, which must never be touched).
//
//   --selftest <dir> [--zip <release zip>]   offline: zips built here, every install path, every refusal
//   --livetest <dir>                         online: the latest GitHub release and the one before it
//
// The report goes to <dir>\selftest-report.txt or <dir>\livetest-report.txt, and to the console when there is one.
// The exit code is 0 when everything passed.
#include "app.h"
#include "../third_party/miniz/miniz.h"
#include <winhttp.h>
#include <aclapi.h>
#include <algorithm>
#include <cstdio>
#include <cstring>

namespace {

struct Report {
    std::wstring file;
    std::string text;
    int pass = 0, fail = 0;
    HANDLE out = nullptr;

    void open(const std::wstring &path)
    {
        file = path;
        out = GetStdHandle(STD_OUTPUT_HANDLE);
        if (out == INVALID_HANDLE_VALUE || out == nullptr || GetFileType(out) == FILE_TYPE_UNKNOWN) {
            out = nullptr;
            if (AttachConsole(ATTACH_PARENT_PROCESS)) {
                out = CreateFileW(L"CONOUT$", GENERIC_WRITE, FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, 0, nullptr);
                if (out == INVALID_HANDLE_VALUE) out = nullptr;
            }
        }
    }
    void line(const std::string &s)
    {
        text += s + "\r\n";
        if (out) {
            std::string t = s + "\r\n";
            DWORD n = 0;
            WriteFile(out, t.data(), (DWORD)t.size(), &n, nullptr);
        }
    }
    void wline(const std::wstring &s) { line(narrow(s)); }
    bool check(bool ok, const std::string &what)
    {
        (ok ? pass : fail)++;
        line(std::string(ok ? "  pass  " : "  FAIL  ") + what);
        return ok;
    }
    int finish()
    {
        line("");
        line(std::to_string(pass) + " passed, " + std::to_string(fail) + " failed.");
        if (!file.empty()) write_whole(file, text);
        return fail ? 1 : 0;
    }
};

Report rep;

bool never_running() { return false; }
bool always_running() { return true; }

// Denies (or stops denying) the current user writes in a fake game folder and everything in it: the case in which
// the window offers to restart as administrator.
bool deny_writes(const std::wstring &dir, bool on)
{
    HANDLE tok = nullptr;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &tok)) return false;
    DWORD n = 0;
    GetTokenInformation(tok, TokenUser, nullptr, 0, &n);
    std::vector<BYTE> buf(n);
    bool ok = GetTokenInformation(tok, TokenUser, buf.data(), n, &n) != 0;
    CloseHandle(tok);
    if (!ok) return false;
    PSID sid = ((TOKEN_USER *)buf.data())->User.Sid;
    PACL old = nullptr, acl = nullptr;
    PSECURITY_DESCRIPTOR sd = nullptr;
    if (GetNamedSecurityInfoW(dir.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, &old, nullptr, &sd) != ERROR_SUCCESS) return false;
    if (on) {
        EXPLICIT_ACCESSW ea = {};
        ea.grfAccessPermissions = FILE_WRITE_DATA | FILE_APPEND_DATA | FILE_WRITE_EA | DELETE | FILE_DELETE_CHILD;
        ea.grfAccessMode = DENY_ACCESS;
        ea.grfInheritance = SUB_CONTAINERS_AND_OBJECTS_INHERIT;
        ea.Trustee.TrusteeForm = TRUSTEE_IS_SID;
        ea.Trustee.TrusteeType = TRUSTEE_IS_USER;
        ea.Trustee.ptstrName = (LPWSTR)sid;
        ok = SetEntriesInAclW(1, &ea, old, &acl) == ERROR_SUCCESS &&
             SetNamedSecurityInfoW((LPWSTR)dir.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, acl, nullptr) == ERROR_SUCCESS;
        if (acl) LocalFree(acl);
    } else {
        // REVOKE_ACCESS removes only allow entries, so the deny entry this test added is deleted by hand
        ACL_SIZE_INFORMATION info = {};
        ok = old && GetAclInformation(old, &info, sizeof info, AclSizeInformation);
        for (int i = (int)info.AceCount - 1; ok && i >= 0; i--) {
            ACE_HEADER *h = nullptr;
            if (!GetAce(old, i, (void **)&h)) continue;
            if (h->AceType == ACCESS_DENIED_ACE_TYPE && !(h->AceFlags & INHERITED_ACE) && EqualSid(sid, &((ACCESS_DENIED_ACE *)h)->SidStart))
                DeleteAce(old, i);
        }
        ok = ok && SetNamedSecurityInfoW((LPWSTR)dir.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, old, nullptr) == ERROR_SUCCESS;
    }
    if (sd) LocalFree(sd);
    return ok;
}

LogFn logger()
{
    return [](const std::wstring &s) {
        std::wstring t = s;
        for (auto &c : t) if (c == L'\n' || c == L'\r') c = L' ';
        rep.line("        | " + narrow(t));
    };
}

std::string slurp(const std::wstring &p)
{
    std::string s;
    read_whole(p, s);
    return s;
}

// Every file (with its hash) and folder below dir, sorted: two equal snapshots mean nothing changed.
void tree_walk(const std::wstring &abs, const std::string &rel, std::vector<std::string> &out)
{
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(long_path(join_w(abs, L"*")).c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return;
    do {
        std::wstring n = fd.cFileName;
        if (n == L"." || n == L"..") continue;
        std::string r = rel.empty() ? narrow(n) : rel + "/" + narrow(n);
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            out.push_back(r + "/");
            tree_walk(join_w(abs, n), r, out);
        } else {
            out.push_back(r + " " + sha256_hex(slurp(join_w(abs, n))).substr(0, 16));
        }
    } while (FindNextFileW(h, &fd));
    FindClose(h);
}

std::string tree(const std::wstring &dir)
{
    std::vector<std::string> v;
    tree_walk(dir, "", v);
    std::sort(v.begin(), v.end());
    std::string s;
    for (auto &x : v) s += x + "\n";
    return s;
}

typedef std::vector<std::pair<std::string, std::string>> Entries;

std::string make_zip(const Entries &entries, mz_uint level = MZ_DEFAULT_LEVEL)
{
    mz_zip_archive z;
    memset(&z, 0, sizeof z);
    if (!mz_zip_writer_init_heap(&z, 0, 0)) return std::string();
    for (auto &e : entries) mz_zip_writer_add_mem(&z, e.first.c_str(), e.second.data(), e.second.size(), level);
    void *buf = nullptr;
    size_t size = 0;
    std::string out;
    if (mz_zip_writer_finalize_heap_archive(&z, &buf, &size)) out.assign((const char *)buf, size);
    if (buf) mz_free(buf);
    mz_zip_writer_end(&z);
    return out;
}

// A zip holding a name the zip writer refuses to write: written under a placeholder of the same length, then
// the placeholder is swapped for the real name in both the local header and the central directory.
std::string make_bad_zip(const Entries &good, const std::string &bad_name)
{
    std::string placeholder(bad_name.size(), 'q');
    Entries e = good;
    e.push_back({ placeholder, "payload that must never be written" });
    std::string z = make_zip(e, 0);
    size_t at = 0;
    int swapped = 0;
    while ((at = z.find(placeholder, at)) != std::string::npos) { z.replace(at, placeholder.size(), bad_name); at += bad_name.size(); swapped++; }
    return swapped == 2 ? z : std::string();
}

// A stand-in for the release lime.dll, laid out like the real one: "<version>\0\0\0Chronophone\0".
std::string fake_lime(const std::string &ver, const std::string &salt)
{
    std::string d = "MZ fake lime.dll for the Chronophone installer tests, " + salt;
    d.append(40, '\0');
    d += "hx_set_loader";
    d.append(3, '\0');
    d += " (dev build)";
    d.append(4, '\0');
    if (!ver.empty()) { d += ver; d.append(3, '\0'); }
    d += "Chronophone";
    d.append(5, '\0');
    d += "%s %s%s loaded into pid %lu from %s";
    d.append(5, '\0');
    d += "a player's report after 0.9.5: reader text";
    d.append(40, '\0');
    return d;
}

std::wstring make_game(const std::wstring &base, const std::wstring &name)
{
    std::wstring root = join_w(base, name);
    remove_tree(root);
    std::wstring g = join_w(root, GAME_DIR_DEFAULT);
    make_dirs(g);
    write_whole(join_w(g, GAME_EXE), "dummy TimeBreak.exe for the installer tests; not the game");
    write_whole(join_w(g, L"lime.ndll"), "dummy engine library: the installer must never touch it");
    return g;
}

Package pkg_of(const std::string &zip, const std::string &version)
{
    Package p;
    p.data = zip;
    p.version = version;
    p.name = "Chronophone-" + version + ".zip";
    p.source = "self-test";
    p.expected_sha256 = sha256_hex(zip);
    p.from_github = true;
    return p;
}

void put(const std::wstring &g, const std::string &rel, const std::string &data)
{
    std::wstring p = join(g, rel);
    make_dirs(parent_of(p));
    write_whole(p, data);
}

bool has_text(const std::wstring &hay, const wchar_t *needle) { return hay.find(needle) != std::wstring::npos; }

void user_data(const std::wstring &g)
{
    put(g, "Chronophone.ini", "# player settings\nkey_repeat = z\ncombat_verbosity = 2\n");
    put(g, "Chronophone_marks.txt", "mission 3: 4,2 5,6\n");
    put(g, "Chronophone.log", "newest log\n");
    put(g, "Chronophone.1.log", "older log\n");
    put(g, "Chronophone.4.log", "oldest log, kept by a coming release\n");
}

std::string user_data_snapshot(const std::wstring &g)
{
    std::string s;
    for (auto n : { "Chronophone.ini", "Chronophone_marks.txt", "Chronophone.log", "Chronophone.1.log", "Chronophone.4.log" })
        s += std::string(n) + "=" + (is_file(join(g, n)) ? sha256_hex(slurp(join(g, n))) : std::string("missing")) + "\n";
    return s;
}

bool files_match(const std::wstring &g, const Entries &e)
{
    for (auto &f : e) if (slurp(join(g, f.first)) != f.second || !is_file(join(g, f.first))) return false;
    return true;
}

bool game_untouched(const std::wstring &g)
{
    return slurp(join_w(g, GAME_EXE)) == "dummy TimeBreak.exe for the installer tests; not the game" &&
           slurp(join_w(g, L"lime.ndll")) == "dummy engine library: the installer must never touch it";
}

// The work folder must not be, or be inside, a folder holding TimeBreak.exe: tests only ever touch fake games.
bool inside_real_game(const std::wstring &dir)
{
    for (std::wstring d = dir; !d.empty(); ) {
        if (is_game_folder(d)) return true;
        std::wstring up = parent_of(d);
        if (up == d || up.size() < 3) break;
        d = up;
    }
    return false;
}

int refuse(const std::wstring &dir, const wchar_t *name)
{
    rep.open(L"");
    rep.line("Refused: " + narrow(dir) + " is, or is inside, a folder holding TimeBreak.exe. Give the tests a separate work folder.");
    MessageBoxW(nullptr, (dir + L" is, or is inside, a folder holding TimeBreak.exe.\n\nThe " + name +
                          L" works only in fake game folders. Give it a separate work folder.").c_str(),
                L"Chronophone Installer", MB_OK | MB_ICONERROR);
    return 2;
}

} // namespace

int run_selftest(const std::wstring &dir_in, const std::wstring &real_zip)
{
    if (inside_real_game(normalize_dir(dir_in))) return refuse(normalize_dir(dir_in), L"self-test");
    std::wstring base = join_w(normalize_dir(dir_in), L"selftest");
    make_dirs(base);
    rep.open(join_w(normalize_dir(dir_in), L"selftest-report.txt"));
    rep.line("Chronophone Installer " INSTALLER_VERSION " self-test, offline, in " + narrow(base));
    rep.line(std::string("(The real game running right now: ") + (real_game_running() ? "yes" : "no") +
             ". These tests replace that check with a stand-in, so they don't depend on it.)");
    game_running = never_running;

    const Entries v1 = {
        { "lime.dll", fake_lime("1.0.0", "v1") },
        { "prism.dll", "prism.dll bytes" },
        { "Chronophone/README.md", "readme" },
        { "Chronophone/LICENSE", "MIT licence" },
        { "Chronophone/old-notes.txt", "a file 1.1.0 no longer ships" },
        { "Chronophone/licenses/prism/NOTICE", "notice" },
    };
    const Entries v2 = {
        { "lime.dll", fake_lime("1.1.0", "v2") },
        { "prism.dll", "prism.dll bytes" },
        { "Chronophone/README.md", "readme" },
        { "Chronophone/LICENSE", "MIT licence" },
        { "Chronophone/licenses/prism/NOTICE", "notice" },
    };
    const std::string z1 = make_zip(v1), z2 = make_zip(v2);
    const Package p1 = pkg_of(z1, "1.0.0"), p2 = pkg_of(z2, "1.1.0");
    LogFn log = logger();
    Outcome o;
    Record rec;
    std::wstring problem;

    // ---------------------------------------------------------------- units
    rep.line("");
    rep.line("Names and versions");
    {
        std::string r;
        rep.check(safe_rel_path("Chronophone/licenses/prism/NOTICE", r) && r == "Chronophone/licenses/prism/NOTICE", "a nested name is accepted");
        rep.check(safe_rel_path("Chronophone\\README.md", r) && r == "Chronophone/README.md", "backslashes become forward slashes");
        const char *bad[] = { "../evil.dll", "..\\evil.dll", "a/../../evil.dll", "/evil.dll", "\\evil.dll", "C:/evil.dll", "C:evil.dll",
                              "lime.dll:stream", "CON", "aux.txt", "evil.dll.", "evil.dll ", "a//b", "./lime.dll", "" };
        bool all = true;
        for (auto b : bad) if (safe_rel_path(b, r)) { all = false; rep.line(std::string("        accepted: ") + b); }
        rep.check(all, "every unsafe name is rejected (.., absolute, drive, stream, device, trailing dot or space, empty part)");
        rep.check(lime_version_from_bytes(fake_lime("0.9.5", "x")) == "0.9.5", "the version beside the name in lime.dll is read");
        rep.check(lime_version_from_bytes(fake_lime("", "x")).empty() && lime_is_chronophone(fake_lime("", "x")), "no version beside the name: unknown, still Chronophone");
        std::string two = fake_lime("0.9.5", "x");
        two.insert(two.find(std::string("\0Chronophone\0", 13)) + 13, std::string("0.9.6") + std::string(3, '\0'));
        rep.check(lime_version_from_bytes(two).empty(), "two different versions beside the name: unknown rather than a guess");
        rep.check(!lime_is_chronophone("some other program's lime.dll"), "a lime.dll without the name is not Chronophone");
        rep.check(is_user_data_name("Chronophone.ini") && is_user_data_name("chronophone_marks.txt") && is_user_data_name("Chronophone.log") &&
                  is_user_data_name("Chronophone.1.log") && is_user_data_name("Chronophone.4.log") && is_user_data_name("Chronophone.12.log") &&
                  !is_user_data_name("Chronophone.x.log") && !is_user_data_name("ChronophoneFanArt.txt") && !is_user_data_name("Chronophone/Chronophone.ini"),
                  "settings, marks and logs (up to Chronophone.N.log) are recognised, nothing else");
        const char *vdf =
            "\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"C:\\\\Program Files (x86)\\\\Steam\"\n\t\t\"label\"\t\t\"\"\n"
            "\t\t\"apps\"\n\t\t{\n\t\t\t\"228980\"\t\t\"1\"\n\t\t}\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"D:\\\\SteamLibrary\"\n"
            "\t\t\"apps\"\n\t\t{\n\t\t\t\"1393500\"\t\t\"188537532\"\n\t\t}\n\t}\n}\n";
        auto libs = vdf_library_paths(vdf);
        rep.check(libs.size() == 2 && libs[0] == L"C:\\Program Files (x86)\\Steam" && libs[1] == L"D:\\SteamLibrary",
                  "libraryfolders.vdf with two libraries gives both paths, D:\\SteamLibrary included");
        rep.check(compare_versions("0.9.10", "0.9.9") > 0 && compare_versions("0.9.6", "v0.9.6") == 0 && compare_versions("1.0.0", "0.99.99") > 0,
                  "versions compare by number");
    }

    rep.line("");
    rep.line("GitHub's release list");
    {
        const char *json =
            "[{\"tag_name\":\"v0.9.7\",\"name\":\"draft\",\"draft\":true,\"prerelease\":false,\"body\":\"x\",\"assets\":[{\"name\":\"Chronophone-0.9.7.zip\",\"browser_download_url\":\"https://x/7\",\"digest\":\"sha256:" "aa\",\"size\":1}]},"
            "{\"tag_name\":\"v0.9.6-beta\",\"prerelease\":true,\"assets\":[]},"
            "{\"tag_name\":\"v0.9.6\",\"name\":\"Chronophone 0.9.6\",\"draft\":false,\"prerelease\":false,\"published_at\":\"2026-12-05T17:48:12Z\","
            "\"body\":\"**Skills**\\r\\n- Entering a skill\\u2019s box reads `levels`.\",\"assets\":[{\"name\":\"Chronophone-0.9.6.zip\","
            "\"browser_download_url\":\"https://github.com/x/Chronophone-0.9.6.zip\",\"digest\":\"sha256:EFD6671E03BF3E665B75C39C126EE759D688ED7D1DEF208466721344A6DB05E8\",\"size\":887261}]},"
            "{\"tag_name\":\"v0.9.5\",\"prerelease\":false,\"published_at\":\"2026-12-04T19:57:09Z\",\"body\":\"five\",\"assets\":[{\"name\":\"Chronophone-0.9.5.zip\",\"browser_download_url\":\"https://x/5\",\"size\":3}]},"
            "{\"tag_name\":\"v0.9.1\",\"prerelease\":false,\"body\":\"one\",\"assets\":[{\"name\":\"Chronophone-0.9.1.zip\",\"browser_download_url\":\"https://x/1\",\"size\":3}]},"
            "{\"tag_name\":\"v0.9.0\",\"prerelease\":false,\"body\":\"zero\",\"assets\":[{\"name\":\"source.zip\",\"browser_download_url\":\"https://x/s\",\"size\":3}]}]";
        std::vector<Release> list;
        bool parsed = parse_releases(json, list);
        rep.check(parsed && list.size() == 5, "the list parses (a tag that isn't a plain version is skipped)");
        const Release *latest = latest_of(list);
        rep.check(latest && latest->version == "0.9.6", "the latest is the highest version that is not a draft or pre-release and has a zip");
        rep.check(latest && latest->asset_sha256 == "efd6671e03bf3e665b75c39c126ee759d688ed7d1def208466721344a6db05e8", "the asset digest is read (sha256:, any case)");
        auto between = notes_between(list, "0.9.1", "0.9.6");
        rep.check(between.size() == 2 && between[0]->version == "0.9.5" && between[1]->version == "0.9.6", "notes between 0.9.1 and 0.9.6: 0.9.5 then 0.9.6");
        auto only = notes_between(list, "", "0.9.6");
        rep.check(only.size() == 1 && only[0]->version == "0.9.6", "with no installed version, only the latest notes");
        std::wstring text = notes_text(only);
        rep.check(text.find(L"**") == std::wstring::npos && text.find(L"`") == std::wstring::npos && has_text(text, L"Skills\r\n- Entering a skill\u2019s box reads levels.") &&
                  has_text(text, L"Version 0.9.6, released 2026-12-05"), "notes become plain lines (no ** or backticks, \\u escapes decoded, CRLF)");
        Json j;
        rep.check(!json_parse("[1,2", j) && !json_parse("{\"a\":}", j) && json_parse(" {\"a\":[true,null,-1.5e2,\"\\\"\"]} ", j), "the JSON reader rejects broken text and reads good text");
    }

    rep.line("");
    rep.line("Plain words for network trouble");
    {
        HttpReply offline = http_get(L"https://chronophone-selftest.invalid/releases", true, 1024);
        Outcome c = classify_reply(offline);
        rep.check(c.err == Err::Offline && has_text(c.message, L"Could not reach GitHub. Check that you are connected to the internet"),
                  "an address that can't be reached: \"" + narrow(c.message) + "\"");
        HttpReply limited;
        limited.status = 403;
        limited.remaining = "0";
        limited.reset = "1796465023";
        c = classify_reply(limited);
        rep.check(c.err == Err::RateLimit && has_text(c.message, L"Try again after "), "the hourly limit: \"" + narrow(c.message) + "\"");
        HttpReply busy;
        busy.status = 429;
        busy.retry_after = "60";
        c = classify_reply(busy);
        rep.check(c.err == Err::RateLimit && has_text(c.message, L"Try again after "), "too many requests (429, Retry-After)");
        HttpReply plain403;
        plain403.status = 403;
        plain403.remaining = "41";
        rep.check(classify_reply(plain403).err == Err::Http, "a 403 that is not the limit is not called the limit");
        HttpReply broken;
        broken.status = 500;
        c = classify_reply(broken);
        rep.check(c.err == Err::Http && has_text(c.message, L"HTTP 500"), "a server error: \"" + narrow(c.message) + "\"");
        HttpReply tls;
        tls.winerr = ERROR_WINHTTP_SECURE_FAILURE;
        c = classify_reply(tls);
        rep.check(c.err == Err::Offline && has_text(c.message, L"secure connection"), "a failed secure connection: \"" + narrow(c.message) + "\"");
    }

    // ---------------------------------------------------------------- installs
    rep.line("");
    rep.line("Fresh install");
    std::wstring g = make_game(base, L"fresh");
    o = install_package(g, p1, log);
    rep.check(o.ok(), "installs: " + narrow(o.message));
    rep.check(files_match(g, v1), "every file in the zip is in the game folder, byte for byte");
    rep.check(record_read(g, rec, &problem) && rec.version == "1.0.0" && rec.files.size() == v1.size() && rec.asset_sha256 == sha256_hex(z1),
              "the install record lists the version, the zip's hash and every file");
    {
        bool hashes = true;
        for (auto &f : rec.files) if (f.sha256 != sha256_hex(slurp(join(g, f.path)))) hashes = false;
        rep.check(hashes, "each recorded hash matches the file on disk");
    }
    rep.check(!is_dir(join(g, BACKUPS_REL)), "nothing was there before, so nothing was backed up");
    {
        State st = read_state(g);
        rep.check(st.kind == Kind::Managed && st.version == "1.0.0" && st.missing.empty() && st.changed.empty(), "it reads back as installed by this installer, version 1.0.0");
    }
    rep.check(game_untouched(g), "TimeBreak.exe and lime.ndll are untouched");

    rep.line("");
    rep.line("Update: one file changes, one is dropped; settings, marks and logs untouched; read-only files");
    g = make_game(base, L"update");
    install_package(g, p1, log);
    user_data(g);
    std::string data_before = user_data_snapshot(g);
    SetFileAttributesW(long_path(join(g, "prism.dll")).c_str(), FILE_ATTRIBUTE_READONLY);
    SetFileAttributesW(long_path(join(g, "Chronophone/LICENSE")).c_str(), FILE_ATTRIBUTE_READONLY);
    o = install_package(g, p2, log);
    rep.check(o.ok(), "updates: " + narrow(o.message));
    rep.check(files_match(g, v2), "lime.dll is the new one; the unchanged files are in place");
    rep.check(!is_file(join(g, "Chronophone/old-notes.txt")), "the file 1.1.0 no longer ships is removed");
    rep.check(record_read(g, rec, &problem) && rec.version == "1.1.0" && rec.files.size() == v2.size(), "the record says 1.1.0 and lists the new set of files");
    rep.check(user_data_snapshot(g) == data_before, "Chronophone.ini, Chronophone_marks.txt and the logs (up to .4.log) are byte for byte the same");
    rep.check(!is_dir(join(g, BACKUPS_REL)), "the copies made before replacing are gone after the update succeeded");
    rep.check(!(GetFileAttributesW(long_path(join(g, "prism.dll")).c_str()) & FILE_ATTRIBUTE_READONLY), "a read-only file was replaced (its flag cleared first)");
    rep.check(game_untouched(g), "TimeBreak.exe and lime.ndll are untouched");

    rep.line("");
    rep.line("Reinstall of the same version");
    o = install_package(g, p2, log);
    rep.check(o.ok() && files_match(g, v2) && !is_dir(join(g, BACKUPS_REL)) && user_data_snapshot(g) == data_before, "reinstalls cleanly: " + narrow(o.message));

    rep.line("");
    rep.line("Uninstall, keeping the settings");
    o = uninstall_mod(g, false, log);
    rep.check(o.ok(), "uninstalls: " + narrow(o.message));
    rep.check(!is_file(join(g, "lime.dll")) && !is_file(join(g, "prism.dll")) && !is_dir(join(g, MOD_DIR)), "lime.dll, prism.dll and the Chronophone folder are gone");
    rep.check(user_data_snapshot(g) == data_before, "the settings, marks and logs are kept, unchanged");
    rep.check(game_untouched(g) && read_state(g).kind == Kind::None, "the game files are untouched; Chronophone reads as not installed");

    rep.line("");
    rep.line("Uninstall, removing the settings");
    g = make_game(base, L"uninstall-all");
    std::string clean = tree(g);
    put(g, "ChronophoneFanArt.txt", "a file the player made, whose name starts with Chronophone");
    install_package(g, p1, log);
    user_data(g);
    o = uninstall_mod(g, true, log);
    rep.check(o.ok(), "uninstalls: " + narrow(o.message));
    {
        std::string all_missing;
        for (auto n : { "Chronophone.ini", "Chronophone_marks.txt", "Chronophone.log", "Chronophone.1.log", "Chronophone.4.log" })
            all_missing += std::string(n) + "=missing\n";
        rep.check(user_data_snapshot(g) == all_missing, "the settings, marks and every log (up to .4.log) are removed");
    }
    rep.check(is_file(join(g, "ChronophoneFanArt.txt")), "a player's file that merely starts with \"Chronophone\" is left alone");
    remove_file(join(g, "ChronophoneFanArt.txt"));
    rep.check(tree(g) == clean, "the game folder is otherwise exactly as it was before the install");

    rep.line("");
    rep.line("Copies put in by hand");
    g = make_game(base, L"manual-known");
    put(g, "lime.dll", fake_lime("0.9.5", "by hand"));
    put(g, "prism.dll", "prism.dll bytes, by hand");
    put(g, "Chronophone/README.md", "old readme");
    {
        State st = read_state(g);
        rep.check(st.kind == Kind::Manual && st.version == "0.9.5" && st.lime_chronophone, "lime.dll and prism.dll with no record: installed by hand, version 0.9.5 read from lime.dll");
    }
    g = make_game(base, L"manual-unknown");
    put(g, "lime.dll", fake_lime("", "by hand, no version"));
    put(g, "prism.dll", "prism");
    {
        State st = read_state(g);
        rep.check(st.kind == Kind::Manual && st.version.empty(), "a lime.dll whose version can't be read: installed by hand, version unknown");
    }
    g = make_game(base, L"manual-foreign");
    put(g, "lime.dll", "another program's lime.dll");
    {
        State st = read_state(g);
        rep.check(st.kind == Kind::None && st.foreign_lime, "a lime.dll that isn't Chronophone is not taken for Chronophone");
    }
    if (!real_zip.empty()) {
        Package real;
        std::wstring why;
        if (rep.check(package_from_file(real_zip, real, &why), "the real release zip is readable: " + narrow(real_zip) + " " + narrow(why))) {
            g = make_game(base, L"manual-real");
            mz_zip_archive z;
            memset(&z, 0, sizeof z);
            if (mz_zip_reader_init_mem(&z, real.data.data(), real.data.size(), 0)) {
                for (mz_uint i = 0; i < mz_zip_reader_get_num_files(&z); i++) {
                    mz_zip_archive_file_stat st;
                    if (!mz_zip_reader_file_stat(&z, i, &st) || st.m_is_directory) continue;
                    size_t n = 0;
                    void *p = mz_zip_reader_extract_to_heap(&z, i, &n, 0);
                    if (p) { put(g, st.m_filename, std::string((const char *)p, n)); mz_free(p); }
                }
                mz_zip_reader_end(&z);
            }
            std::string from_name = narrow(file_name_of(real_zip));
            from_name = from_name.size() > 16 ? from_name.substr(12, from_name.size() - 16) : "";
            State st = read_state(g);
            rep.check(st.kind == Kind::Manual && st.version == from_name && real.version == from_name,
                      "the real release extracted by hand reads as installed by hand, version " + st.version + " (the zip's name says " + from_name + ")");
        }
    }

    rep.line("");
    rep.line("Update over a copy put in by hand");
    g = make_game(base, L"manual-update");
    put(g, "lime.dll", fake_lime("0.9.5", "by hand"));
    put(g, "prism.dll", "prism.dll bytes, by hand");
    put(g, "Chronophone/README.md", "old readme");
    put(g, "Chronophone/stale.txt", "shipped by an older zip, not by this one");
    user_data(g);
    data_before = user_data_snapshot(g);
    o = install_package(g, p2, log);
    rep.check(o.ok(), "updates: " + narrow(o.message));
    rep.check(files_match(g, v2) && !is_file(join(g, "Chronophone/stale.txt")), "the new files are in place; a file the new release doesn't ship is gone");
    rep.check(record_read(g, rec, &problem) && rec.version == "1.1.0" && rec.originals.empty(),
              "a record is written; the old Chronophone files are not kept as originals to restore");
    rep.check(user_data_snapshot(g) == data_before, "the settings, marks and logs are byte for byte the same");
    rep.check(!is_dir(join(g, BACKUPS_REL)), "the copies of the old files are gone after the update succeeded");

    rep.line("");
    rep.line("A file that isn't Chronophone's is backed up and restored on uninstall");
    g = make_game(base, L"foreign");
    put(g, "lime.dll", "another program's lime.dll");
    o = install_package(g, p1, log);
    rep.check(o.ok(), "installs over it: " + narrow(o.message));
    rep.check(record_read(g, rec, &problem) && rec.originals.size() == 1 && rec.originals[0].path == "lime.dll" &&
              slurp(join(g, rec.originals[0].backup)) == "another program's lime.dll", "the original is kept in the Chronophone folder and listed in the record");
    o = install_package(g, p2, log);
    rep.check(o.ok() && record_read(g, rec, &problem) && rec.originals.size() == 1 && slurp(join(g, rec.originals[0].backup)) == "another program's lime.dll",
              "an update keeps the same original (not the Chronophone file it replaced)");
    o = uninstall_mod(g, false, log);
    rep.check(o.ok() && slurp(join(g, "lime.dll")) == "another program's lime.dll" && !is_dir(join(g, MOD_DIR)) && !is_file(join(g, "prism.dll")),
              "uninstall puts the original back and removes the rest");

    rep.line("");
    rep.line("A failure part way undoes everything");
    g = make_game(base, L"rollback");
    put(g, "lime.dll", fake_lime("0.9.5", "by hand"));
    put(g, "prism.dll", "prism.dll bytes, by hand");
    put(g, "Chronophone/README.md", "old readme");
    make_dirs(join(g, "Chronophone/LICENSE"));   // a folder where the release has a file: writing it fails
    user_data(g);
    std::string before = tree(g);
    o = install_package(g, p2, log);
    rep.check(o.err == Err::WriteFailed && has_text(o.message, L"Nothing was changed"), "the install fails and says nothing was changed: \"" + narrow(o.message) + "\"");
    rep.check(tree(g) == before, "every file is back as it was, the old lime.dll included; no copies or new folders are left");

    rep.line("");
    rep.line("Long paths (past Windows' 260-character limit)");
    g = make_game(base, L"long-" + std::wstring(120, L'x'));
    {
        const std::string deep = "Chronophone/licenses/prism/concurrentqueue/LICENSE.md";
        Entries d1 = v1, d2 = v2;
        d1.push_back({ deep, "deep licence" });
        d2.push_back({ deep, "deep licence, changed" });
        rep.line("        the game folder is " + std::to_string(g.size()) + " characters; a backup of the deepest file is " +
                 std::to_string(join(g, std::string(BACKUPS_REL) + "/20261206-000000/" + deep).size()));
        o = install_package(g, pkg_of(make_zip(d1), "1.0.0"), log);
        rep.check(o.ok() && files_match(g, d1), "installs: " + narrow(o.message));
        o = install_package(g, pkg_of(make_zip(d2), "1.1.0"), log);
        rep.check(o.ok() && files_match(g, d2) && !is_dir(join(g, BACKUPS_REL)), "updates, backing up and replacing the deep files: " + narrow(o.message));
        o = uninstall_mod(g, true, log);
        rep.check(o.ok() && !is_dir(join(g, MOD_DIR)) && !is_file(join(g, "lime.dll")) && game_untouched(g), "uninstalls: " + narrow(o.message));
    }

    rep.line("");
    rep.line("Windows refusing writes to the game folder (the window then offers to restart as administrator)");
    g = make_game(base, L"denied");
    install_package(g, p1, log);
    user_data(g);
    if (rep.check(deny_writes(g, true), "writes in the fake game folder are denied to this user")) {
        before = tree(g);
        o = check_writable(g);
        rep.check(o.err == Err::AccessDenied, "the check before an install says so: \"" + narrow(o.message) + "\"");
        o = install_package(g, p2, log);
        rep.check(o.err == Err::AccessDenied, "an install that tries anyway is refused as access denied: \"" + narrow(o.message) + "\"");
        o = uninstall_mod(g, false, log);
        rep.check(o.err == Err::AccessDenied, "an uninstall that tries anyway is refused as access denied too: \"" + narrow(o.message) + "\"");
        rep.check(deny_writes(g, false), "writes are allowed again");
        rep.check(tree(g) == before, "nothing in the folder changed");
        rep.check(check_writable(g).ok() && install_package(g, p2, log).ok(), "with writes allowed again, the update goes ahead");
    }

    rep.line("");
    rep.line("Zip entries that would land outside the game folder");
    {
        const char *bad[] = { "../evil.dll", "..\\evil.dll", "Chronophone/../../evil.dll", "C:/evil.dll", "/evil.dll", "\\evil.dll",
                              "lime.dll:evil", "Chronophone/CON", "evil.dll." };
        Entries good = { { "lime.dll", fake_lime("1.0.0", "slip") }, { "prism.dll", "prism" } };
        int n = 0;
        for (auto b : bad) {
            g = make_game(base, L"slip-" + std::to_wstring(++n));
            std::wstring around = parent_of(g);
            before = tree(around);
            std::string z = make_bad_zip(good, b);
            if (!rep.check(!z.empty(), std::string("a zip holding \"") + b + "\" was built")) continue;
            o = install_package(g, pkg_of(z, "1.0.0"), log);
            rep.check(o.err == Err::UnsafeZip && tree(around) == before,
                      std::string("\"") + b + "\" is refused before anything is written: \"" + narrow(o.message) + "\"");
        }
        rep.check(!is_file(L"C:\\evil.dll") && !is_file(join_w(base, L"evil.dll")), "no evil.dll anywhere it could have landed");
    }

    rep.line("");
    rep.line("A download that doesn't match its checksum");
    g = make_game(base, L"hash");
    before = tree(g);
    {
        Package bad = p1;
        bad.expected_sha256 = std::string(64, '0');
        o = install_package(g, bad, log);
        rep.check(o.err == Err::HashMismatch && tree(g) == before, "refused, nothing written: \"" + narrow(o.message) + "\"");
        std::string damaged = z1;
        // inside lime.dll's compressed data: the first entry, after its 30-byte header, name and extra field
        size_t data_at = 30 + (unsigned char)damaged[26] + ((unsigned char)damaged[27] << 8) + (unsigned char)damaged[28] + ((unsigned char)damaged[29] << 8);
        damaged[data_at + 5] ^= 0x5A;
        Package dmg = pkg_of(damaged, "1.0.0");
        o = install_package(g, dmg, log);
        rep.check(!o.ok() && tree(g) == before, "a damaged zip (checksum matching, contents broken) is refused, nothing written: \"" + narrow(o.message) + "\"");
    }

    rep.line("");
    rep.line("The game running");
    g = make_game(base, L"running");
    install_package(g, p1, log);
    before = tree(g);
    game_running = always_running;
    o = install_package(g, p2, log);
    rep.check(o.err == Err::GameRunning && tree(g) == before, "install is refused: \"" + narrow(o.message) + "\"");
    o = uninstall_mod(g, true, log);
    rep.check(o.err == Err::GameRunning && tree(g) == before, "uninstall is refused: \"" + narrow(o.message) + "\"");
    game_running = never_running;
    o = install_package(g, p2, log);
    rep.check(o.ok(), "once the game is closed, the update goes ahead");

    rep.line("");
    rep.line("Other refusals and protections");
    g = make_game(base, L"protect");
    put(g, "Chronophone.ini", "mine");
    {
        Entries e = v1;
        e.push_back({ "Chronophone.ini", "a release must never replace this" });
        e.push_back({ "Chronophone/install.json", "{}" });
        o = install_package(g, pkg_of(make_zip(e), "1.0.0"), log);
        rep.check(o.ok() && slurp(join(g, "Chronophone.ini")) == "mine" && record_read(g, rec, &problem) && rec.version == "1.0.0",
                  "a zip holding Chronophone.ini or the record's name: both skipped, the player's file kept");
    }
    g = make_game(base, L"not-chronophone");
    before = tree(g);
    o = install_package(g, pkg_of(make_zip({ { "prism.dll", "p" }, { "readme.txt", "r" } }), "1.0.0"), log);
    rep.check(o.err == Err::NotChronophone && tree(g) == before, "a zip with no lime.dll is refused: \"" + narrow(o.message) + "\"");
    o = install_package(g, pkg_of(make_zip({ { "lime.dll", "another lime.dll" } }), "1.0.0"), log);
    rep.check(o.err == Err::NotChronophone && tree(g) == before, "a zip whose lime.dll isn't Chronophone is refused");
    o = install_package(join_w(base, L"not-a-game"), p1, log);
    rep.check(o.err == Err::NotGameFolder, "a folder without TimeBreak.exe is refused: \"" + narrow(o.message) + "\"");
    o = uninstall_mod(g, false, log);
    rep.check(o.err == Err::NotInstalled, "uninstall where nothing is installed says so: \"" + narrow(o.message) + "\"");
    g = make_game(base, L"damaged-record");
    install_package(g, p1, log);
    put(g, RECORD_REL, "{ this is not json");
    {
        State st = read_state(g);
        rep.check(st.kind == Kind::Manual && !st.record_problem.empty() && st.version == "1.0.0", "a damaged record: treated as a copy put in by hand, version read from lime.dll");
    }
    o = install_package(g, p2, log);
    rep.check(o.ok() && record_read(g, rec, &problem) && rec.version == "1.1.0", "installing over it writes a good record");

    if (!real_zip.empty()) {
        rep.line("");
        rep.line("The real release zip, offline");
        Package real;
        std::wstring why;
        if (package_from_file(real_zip, real, &why)) {
            g = make_game(base, L"real-zip");
            clean = tree(g);
            o = install_package(g, real, log);
            rep.check(o.ok(), "installs " + narrow(file_name_of(real_zip)) + ": " + narrow(o.message));
            State st = read_state(g);
            rep.check(st.kind == Kind::Managed && st.version == real.version && st.lime_version == real.version && st.changed.empty() && st.missing.empty(),
                      "reads back as " + st.version + ", lime.dll says " + st.lime_version);
            bool have = record_read(g, rec, &problem);
            rep.check(have && rec.asset_sha256 == sha256_hex(real.data) && rec.files.size() >= 3,
                      "the record lists " + std::to_string(rec.files.size()) + " files and the zip's hash");
            o = uninstall_mod(g, false, log);
            rep.check(o.ok() && tree(g) == clean, "uninstall leaves the folder exactly as before");
        }
    }
    return rep.finish();
}

int run_livetest(const std::wstring &dir_in)
{
    if (inside_real_game(normalize_dir(dir_in))) return refuse(normalize_dir(dir_in), L"live test");
    std::wstring base = join_w(normalize_dir(dir_in), L"livetest");
    make_dirs(base);
    rep.open(join_w(normalize_dir(dir_in), L"livetest-report.txt"));
    rep.line("Chronophone Installer " INSTALLER_VERSION " live test, in " + narrow(base));
    LogFn log = logger();

    std::vector<std::wstring> checked;
    std::wstring found = detect_game(&checked);
    rep.line("Steam detection (read only, nothing is written there): " + (found.empty() ? std::string("not found") : narrow(found)));
    for (auto &c : checked) rep.line("    looked in " + narrow(c));
    rep.line(std::string("The real game running right now: ") + (real_game_running() ? "yes (installs below will be refused)" : "no"));

    rep.line("");
    rep.line("The release list from GitHub");
    ReleaseList list = fetch_releases();
    if (!rep.check(list.result.ok(), "GitHub answered: " + narrow(list.result.message))) return rep.finish();
    const Release *latest = latest_of(list.releases);
    if (!rep.check(latest != nullptr, "a latest release with a zip exists")) return rep.finish();
    rep.line("    latest: " + latest->tag + ", " + latest->asset_name + ", " + std::to_string(latest->asset_size) + " bytes, sha256 " + latest->asset_sha256);
    const Release *previous = nullptr;
    for (auto &r : list.releases)
        if (!r.draft && !r.prerelease && !r.asset_url.empty() && compare_versions(r.version, latest->version) < 0 &&
            (!previous || compare_versions(r.version, previous->version) > 0)) previous = &r;
    rep.check(!latest->asset_sha256.empty(), "GitHub lists a SHA-256 digest for it");

    rep.line("");
    rep.line("Download and install the latest release into a fake game folder");
    Package pkg;
    Outcome o = download_release(*latest, pkg.data);
    if (!rep.check(o.ok(), "downloaded " + std::to_string(pkg.data.size()) + " bytes: " + narrow(o.message))) return rep.finish();
    rep.check(sha256_hex(pkg.data) == latest->asset_sha256, "its SHA-256 matches the digest GitHub lists");
    pkg.version = latest->version;
    pkg.name = latest->asset_name;
    pkg.source = latest->asset_url;
    pkg.expected_sha256 = latest->asset_sha256;
    pkg.from_github = true;
    std::wstring g = make_game(base, L"fresh");
    std::string clean = tree(g);
    o = install_package(g, pkg, log);
    rep.check(o.ok(), "installed: " + narrow(o.message));
    State st = read_state(g);
    rep.check(st.kind == Kind::Managed && st.version == latest->version && st.lime_version == latest->version,
              "reads back as " + st.version + "; the installed lime.dll says " + st.lime_version);
    Record rec;
    std::wstring problem;
    if (record_read(g, rec, &problem)) {
        bool same = true;
        for (auto &f : rec.files) if (sha256_hex(slurp(join(g, f.path))) != f.sha256) same = false;
        rep.check(same && rec.asset_sha256 == latest->asset_sha256, "the record lists " + std::to_string(rec.files.size()) + " files, each matching its hash");
        for (auto &f : rec.files) rep.line("    " + f.path);
    }
    rep.check(is_file(join(g, "lime.dll")) && is_file(join(g, "prism.dll")) && is_file(join(g, "Chronophone/README.md")), "lime.dll, prism.dll and Chronophone\\README.md are beside TimeBreak.exe");
    o = uninstall_mod(g, false, log);
    rep.check(o.ok() && tree(g) == clean, "uninstall leaves the fake game folder exactly as before");

    if (previous) {
        rep.line("");
        rep.line("Update from " + previous->version + ", put in by hand, to " + latest->version);
        std::string old;
        o = download_release(*previous, old);
        if (rep.check(o.ok() && sha256_hex(old) == previous->asset_sha256, "downloaded " + previous->asset_name + "; its SHA-256 matches GitHub's digest")) {
            g = make_game(base, L"manual-update");
            mz_zip_archive z;
            memset(&z, 0, sizeof z);
            if (mz_zip_reader_init_mem(&z, old.data(), old.size(), 0)) {
                for (mz_uint i = 0; i < mz_zip_reader_get_num_files(&z); i++) {
                    mz_zip_archive_file_stat s;
                    if (!mz_zip_reader_file_stat(&z, i, &s) || s.m_is_directory) continue;
                    size_t n = 0;
                    void *p = mz_zip_reader_extract_to_heap(&z, i, &n, 0);
                    if (p) { put(g, s.m_filename, std::string((const char *)p, n)); mz_free(p); }
                }
                mz_zip_reader_end(&z);
            }
            user_data(g);
            std::string data_before = user_data_snapshot(g);
            st = read_state(g);
            rep.check(st.kind == Kind::Manual && st.version == previous->version, "the copy put in by hand reads as " + previous->version + ", from lime.dll");
            o = install_package(g, pkg, log);
            rep.check(o.ok(), "updated: " + narrow(o.message));
            st = read_state(g);
            rep.check(st.kind == Kind::Managed && st.version == latest->version && st.lime_version == latest->version, "now " + st.version);
            rep.check(user_data_snapshot(g) == data_before, "settings, marks and logs are byte for byte the same");
            rep.check(!is_dir(join(g, BACKUPS_REL)), "no copies are left behind");
            o = uninstall_mod(g, false, log);
            rep.check(o.ok() && !is_file(join(g, "lime.dll")) && !is_dir(join(g, MOD_DIR)) && user_data_snapshot(g) == data_before,
                      "uninstall removes the mod and keeps the settings");
        }
    }
    return rep.finish();
}
