// Finding the game, reading the version of an installed lime.dll, and whether the game is running.
#include "app.h"
#include <tlhelp32.h>
#include <cstring>
#include <algorithm>

bool is_game_folder(const std::wstring &dir)
{
    return !dir.empty() && is_file(join_w(dir, GAME_EXE));
}

static void add_unique(std::vector<std::wstring> &v, const std::wstring &p_in)
{
    std::wstring p = normalize_dir(p_in);
    if (p.empty()) return;
    for (auto &x : v) if (same_path(x, p)) return;
    v.push_back(p);
}

static std::wstring reg_string(HKEY root, const wchar_t *sub, const wchar_t *name)
{
    wchar_t buf[2048];
    DWORD size = sizeof buf;
    if (RegGetValueW(root, sub, name, RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ, nullptr, buf, &size) != ERROR_SUCCESS) return std::wstring();
    std::wstring s = buf;
    for (auto &c : s) if (c == L'/') c = L'\\';
    return s;
}

static std::vector<std::wstring> steam_roots()
{
    std::vector<std::wstring> roots;
    add_unique(roots, reg_string(HKEY_CURRENT_USER, L"Software\\Valve\\Steam", L"SteamPath"));
    add_unique(roots, reg_string(HKEY_LOCAL_MACHINE, L"SOFTWARE\\WOW6432Node\\Valve\\Steam", L"InstallPath"));
    add_unique(roots, reg_string(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Valve\\Steam", L"InstallPath"));
    add_unique(roots, L"C:\\Program Files (x86)\\Steam");
    add_unique(roots, L"C:\\Program Files\\Steam");
    return roots;
}

// The quoted value after each "key" in a Valve key-values file (libraryfolders.vdf, appmanifest_*.acf).
static std::vector<std::string> vdf_values(const std::string &text, const char *key)
{
    std::vector<std::string> out;
    std::string needle = std::string("\"") + key + "\"";
    size_t pos = 0;
    while ((pos = text.find(needle, pos)) != std::string::npos) {
        pos += needle.size();
        size_t q = pos;
        while (q < text.size() && (text[q] == ' ' || text[q] == '\t')) q++;
        if (q >= text.size() || text[q] != '"') continue;
        q++;
        std::string v;
        while (q < text.size() && text[q] != '"') {
            if (text[q] == '\\' && q + 1 < text.size()) { v += text[q + 1]; q += 2; continue; }
            v += text[q++];
        }
        out.push_back(v);
        pos = q;
    }
    return out;
}

std::vector<std::wstring> vdf_library_paths(const std::string &vdf)
{
    std::vector<std::wstring> out;
    for (auto &p : vdf_values(vdf, "path")) out.push_back(widen(p));
    return out;
}

std::vector<std::wstring> game_candidates()
{
    std::vector<std::wstring> out;
    for (auto &root : steam_roots()) {
        std::vector<std::wstring> libs;
        add_unique(libs, root);
        std::string vdf;
        if (read_whole(join_w(root, L"steamapps\\libraryfolders.vdf"), vdf))
            for (auto &p : vdf_library_paths(vdf)) add_unique(libs, p);
        for (auto &lib : libs) {
            std::wstring folder = GAME_DIR_DEFAULT;
            std::string acf;
            if (read_whole(join_w(lib, L"steamapps\\appmanifest_" STEAM_APPID L".acf"), acf)) {
                auto v = vdf_values(acf, "installdir");
                if (!v.empty() && !v[0].empty() && v[0].find_first_of("\\/:") == std::string::npos && v[0] != ".." && v[0] != ".") folder = widen(v[0]);
            }
            add_unique(out, join_w(join_w(lib, L"steamapps\\common"), folder));
        }
    }
    return out;
}

std::wstring detect_game(std::vector<std::wstring> *checked)
{
    for (auto &c : game_candidates()) {
        if (checked) checked->push_back(c);
        if (is_game_folder(c)) return canonical_case(c);
    }
    return std::wstring();
}

// The release lime.dll carries TBA_NAME and TBA_VERSION from src\mod.h as two NUL-terminated strings a few bytes
// apart ("0.9.6\0\0\0Chronophone\0" in every release from 0.9.0 to 0.9.6). The name stands alone exactly once;
// the version is the one standalone X.Y.Z string near it.
static const char NAME_Z[] = "\0Chronophone\0";
static const size_t NAME_Z_LEN = sizeof NAME_Z - 1;

static size_t find_name(const std::string &bytes)
{
    return bytes.find(std::string(NAME_Z, NAME_Z_LEN));
}

bool lime_is_chronophone(const std::string &bytes)
{
    return find_name(bytes) != std::string::npos;
}

std::string lime_version_from_bytes(const std::string &bytes)
{
    size_t pos = find_name(bytes);
    if (pos == std::string::npos) return std::string();
    size_t lo = pos > 64 ? pos - 64 : 0;
    size_t hi = std::min(bytes.size(), pos + NAME_Z_LEN + 64);
    std::string found;
    int count = 0;
    for (size_t i = lo; i < hi; i++) {
        if (bytes[i] != '\0') continue;
        size_t k = i + 1;
        while (k < hi && bytes[k] != '\0') k++;
        if (k >= hi) break;
        if (k > i + 1) {
            std::string s = bytes.substr(i + 1, k - i - 1);
            int v[3];
            if (parse_version(s, v) && s[0] >= '0' && s[0] <= '9') {
                if (count == 0 || s != found) count++;
                found = s;
            }
        }
        i = k - 1;
    }
    return count == 1 ? found : std::string();
}

// A VERSIONINFO resource naming Chronophone, if a release ever carries one; otherwise the byte search.
std::string lime_version_from_file(const std::wstring &path, bool *is_chronophone)
{
    if (is_chronophone) *is_chronophone = false;
    DWORD handle = 0;
    DWORD size = GetFileVersionInfoSizeW(path.c_str(), &handle);
    if (size) {
        std::string buf(size, '\0');
        if (GetFileVersionInfoW(path.c_str(), 0, size, &buf[0])) {
            struct LangCp { WORD lang, cp; } *tr = nullptr;
            UINT len = 0;
            if (VerQueryValueW(&buf[0], L"\\VarFileInfo\\Translation", (void **)&tr, &len) && len >= sizeof(LangCp)) {
                wchar_t q[128];
                swprintf(q, 128, L"\\StringFileInfo\\%04x%04x\\ProductName", tr->lang, tr->cp);
                wchar_t *name = nullptr;
                UINT nlen = 0;
                if (VerQueryValueW(&buf[0], q, (void **)&name, &nlen) && name && _wcsicmp(name, L"Chronophone") == 0) {
                    swprintf(q, 128, L"\\StringFileInfo\\%04x%04x\\ProductVersion", tr->lang, tr->cp);
                    wchar_t *ver = nullptr;
                    if (VerQueryValueW(&buf[0], q, (void **)&ver, &nlen) && ver) {
                        std::string v = narrow(ver);
                        // "0.9.7" or "0.9.7.0": keep the first three numbers
                        int dots = 0;
                        size_t k = 0;
                        for (; k < v.size(); k++) if (v[k] == '.' && ++dots == 3) break;
                        v = v.substr(0, k);
                        int parts[3];
                        if (parse_version(v, parts)) {
                            if (is_chronophone) *is_chronophone = true;
                            return v;
                        }
                    }
                }
            }
        }
    }
    std::string bytes;
    if (!read_whole(path, bytes)) return std::string();
    if (is_chronophone) *is_chronophone = lime_is_chronophone(bytes);
    return lime_version_from_bytes(bytes);
}

bool real_game_running()
{
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return false;
    PROCESSENTRY32W pe;
    pe.dwSize = sizeof pe;
    bool found = false;
    if (Process32FirstW(snap, &pe)) {
        do {
            if (_wcsicmp(pe.szExeFile, GAME_EXE) == 0) { found = true; break; }
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return found;
}

bool (*game_running)() = real_game_running;

std::wstring game_running_message(const std::wstring &verb)
{
    return GAME_TITLE L" is running. Close the game, then choose " + verb + L" again.";
}
