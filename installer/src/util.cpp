// Strings, files, hashes and times.
#include "app.h"
#include <bcrypt.h>
#include <algorithm>
#include <cstdio>

std::wstring widen(const std::string &s)
{
    if (s.empty()) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring w(n, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &w[0], n);
    return w;
}

std::string narrow(const std::wstring &w)
{
    if (w.empty()) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), nullptr, 0, nullptr, nullptr);
    std::string s(n, '\0');
    WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), &s[0], n, nullptr, nullptr);
    return s;
}

std::wstring lower_w(std::wstring s)
{
    if (!s.empty()) CharLowerBuffW(&s[0], (DWORD)s.size());
    return s;
}

std::string lower_a(std::string s)
{
    for (auto &c : s) if (c >= 'A' && c <= 'Z') c = (char)(c + 32);
    return s;
}

std::wstring native(const std::string &rel)
{
    std::wstring w = widen(rel);
    std::replace(w.begin(), w.end(), L'/', L'\\');
    return w;
}

std::wstring join(const std::wstring &dir, const std::string &rel) { return join_w(dir, native(rel)); }

std::wstring join_w(const std::wstring &dir, const std::wstring &name)
{
    if (dir.empty()) return name;
    if (dir.back() == L'\\' || dir.back() == L'/') return dir + name;
    return dir + L"\\" + name;
}

std::wstring parent_of(const std::wstring &path)
{
    size_t k = path.find_last_of(L"\\/");
    return k == std::wstring::npos ? std::wstring() : path.substr(0, k);
}

std::wstring file_name_of(const std::wstring &path)
{
    size_t k = path.find_last_of(L"\\/");
    return k == std::wstring::npos ? path : path.substr(k + 1);
}

std::wstring normalize_dir(const std::wstring &dir_in)
{
    std::wstring d = dir_in;
    while (!d.empty() && (d.back() == L' ' || d.back() == L'\t' || d.back() == L'"' || d.back() == L'\r' || d.back() == L'\n')) d.pop_back();
    size_t a = 0;
    while (a < d.size() && (d[a] == L' ' || d[a] == L'\t' || d[a] == L'"')) a++;
    d = d.substr(a);
    if (d.empty()) return d;
    std::replace(d.begin(), d.end(), L'/', L'\\');
    wchar_t buf[MAX_PATH * 4];
    DWORD n = GetFullPathNameW(d.c_str(), (DWORD)(sizeof buf / sizeof buf[0]), buf, nullptr);
    if (n > 0 && n < sizeof buf / sizeof buf[0]) d = buf;
    while (d.size() > 3 && d.back() == L'\\') d.pop_back();
    return d;
}

// Paths past MAX_PATH work with the \\?\ prefix on every Windows version; the game folder and everything
// below it are full paths with backslashes, which is what the prefix needs.
std::wstring long_path(const std::wstring &p)
{
    if (p.size() < 240 || p.compare(0, 4, L"\\\\?\\") == 0) return p;
    if (p.compare(0, 2, L"\\\\") == 0) return L"\\\\?\\UNC\\" + p.substr(2);
    if (p.size() > 2 && p[1] == L':' && p[2] == L'\\') return L"\\\\?\\" + p;
    return p;
}

std::wstring canonical_case(const std::wstring &dir)
{
    HANDLE h = CreateFileW(long_path(dir).c_str(), 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING,
                           FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (h == INVALID_HANDLE_VALUE) return dir;
    wchar_t buf[MAX_PATH * 4];
    DWORD n = GetFinalPathNameByHandleW(h, buf, (DWORD)(sizeof buf / sizeof buf[0]), FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
    CloseHandle(h);
    if (n == 0 || n >= sizeof buf / sizeof buf[0]) return dir;
    std::wstring s(buf, n);
    if (s.compare(0, 8, L"\\\\?\\UNC\\") == 0) s = L"\\\\" + s.substr(8);
    else if (s.compare(0, 4, L"\\\\?\\") == 0) s = s.substr(4);
    return same_path(s, dir) ? s : dir;
}

bool same_path(const std::wstring &a, const std::wstring &b)
{
    return CompareStringOrdinal(a.c_str(), (int)a.size(), b.c_str(), (int)b.size(), TRUE) == CSTR_EQUAL;
}

bool is_file(const std::wstring &p)
{
    DWORD a = GetFileAttributesW(long_path(p).c_str());
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}

bool is_dir(const std::wstring &p)
{
    DWORD a = GetFileAttributesW(long_path(p).c_str());
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}

bool read_whole(const std::wstring &p, std::string &out, DWORD *err)
{
    out.clear();
    HANDLE h = CreateFileW(long_path(p).c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) { if (err) *err = GetLastError(); return false; }
    LARGE_INTEGER size;
    if (!GetFileSizeEx(h, &size) || size.QuadPart > (512LL << 20)) { if (err) *err = ERROR_FILE_TOO_LARGE; CloseHandle(h); return false; }
    out.resize((size_t)size.QuadPart);
    size_t done = 0;
    while (done < out.size()) {
        DWORD got = 0;
        DWORD want = (DWORD)std::min<size_t>(out.size() - done, 1 << 20);
        if (!ReadFile(h, &out[done], want, &got, nullptr) || got == 0) { if (err) *err = GetLastError(); CloseHandle(h); out.clear(); return false; }
        done += got;
    }
    CloseHandle(h);
    return true;
}

bool clear_readonly(const std::wstring &p)
{
    DWORD a = GetFileAttributesW(long_path(p).c_str());
    if (a == INVALID_FILE_ATTRIBUTES || (a & FILE_ATTRIBUTE_DIRECTORY)) return true;
    // read-only, hidden and system all stop an overwrite or a delete; the files written here carry none of them
    if (a & (FILE_ATTRIBUTE_READONLY | FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM))
        return SetFileAttributesW(long_path(p).c_str(), a & ~(FILE_ATTRIBUTE_READONLY | FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM)) != 0;
    return true;
}

bool write_whole(const std::wstring &p, const std::string &data, DWORD *err)
{
    clear_readonly(p);
    HANDLE h = CreateFileW(long_path(p).c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) { if (err) *err = GetLastError(); return false; }
    size_t done = 0;
    while (done < data.size()) {
        DWORD put = 0;
        DWORD want = (DWORD)std::min<size_t>(data.size() - done, 1 << 20);
        if (!WriteFile(h, data.data() + done, want, &put, nullptr) || put == 0) { if (err) *err = GetLastError(); CloseHandle(h); return false; }
        done += put;
    }
    if (!CloseHandle(h)) { if (err) *err = GetLastError(); return false; }
    return true;
}

bool make_dirs(const std::wstring &dir, std::vector<std::wstring> *created, DWORD *err)
{
    if (dir.empty() || is_dir(dir)) return true;
    std::wstring up = parent_of(dir);
    if (!up.empty() && up != dir && !is_dir(up) && !make_dirs(up, created, err)) return false;
    if (CreateDirectoryW(long_path(dir).c_str(), nullptr)) {
        if (created) created->push_back(dir);
        return true;
    }
    DWORD e = GetLastError();
    if (e == ERROR_ALREADY_EXISTS && is_dir(dir)) return true;
    if (err) *err = e;
    return false;
}

bool remove_file(const std::wstring &p, DWORD *err)
{
    if (!is_file(p)) return true;
    clear_readonly(p);
    if (DeleteFileW(long_path(p).c_str())) return true;
    DWORD e = GetLastError();
    if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND) return true;
    if (err) *err = e;
    return false;
}

bool copy_over(const std::wstring &from, const std::wstring &to, DWORD *err)
{
    clear_readonly(to);
    if (!CopyFileW(long_path(from).c_str(), long_path(to).c_str(), FALSE)) { if (err) *err = GetLastError(); return false; }
    clear_readonly(to);   // a copy carries the read-only flag over, which would block removing it later
    return true;
}

bool remove_tree(const std::wstring &dir, DWORD *err)
{
    DWORD a = GetFileAttributesW(long_path(dir).c_str());
    if (a == INVALID_FILE_ATTRIBUTES) return true;
    if (!(a & FILE_ATTRIBUTE_DIRECTORY)) return remove_file(dir, err);
    bool ok = true;
    if (!(a & FILE_ATTRIBUTE_REPARSE_POINT)) {   // never walk into a link: only the link itself is removed
        WIN32_FIND_DATAW fd;
        HANDLE h = FindFirstFileW(long_path(join_w(dir, L"*")).c_str(), &fd);
        if (h != INVALID_HANDLE_VALUE) {
            do {
                std::wstring n = fd.cFileName;
                if (n == L"." || n == L"..") continue;
                std::wstring p = join_w(dir, n);
                if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) { if (!remove_tree(p, err)) ok = false; }
                else if (!remove_file(p, err)) ok = false;
            } while (FindNextFileW(h, &fd));
            FindClose(h);
        }
    }
    SetFileAttributesW(long_path(dir).c_str(), FILE_ATTRIBUTE_DIRECTORY);
    if (!RemoveDirectoryW(long_path(dir).c_str())) {
        if (err) *err = GetLastError();
        return false;
    }
    return ok;
}

void remove_empty_dirs(const std::wstring &dir)
{
    DWORD a = GetFileAttributesW(long_path(dir).c_str());
    if (a == INVALID_FILE_ATTRIBUTES || !(a & FILE_ATTRIBUTE_DIRECTORY) || (a & FILE_ATTRIBUTE_REPARSE_POINT)) return;
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(long_path(join_w(dir, L"*")).c_str(), &fd);
    if (h != INVALID_HANDLE_VALUE) {
        do {
            std::wstring n = fd.cFileName;
            if (n == L"." || n == L"..") continue;
            if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) remove_empty_dirs(join_w(dir, n));
        } while (FindNextFileW(h, &fd));
        FindClose(h);
    }
    RemoveDirectoryW(long_path(dir).c_str());   // fails, harmlessly, when something is still in it
}

void remove_empty_parents(const std::wstring &stop, std::wstring dir)
{
    // removes dir and then each parent while they are empty, never stop itself or anything above it
    while (!dir.empty() && dir.size() > stop.size() && same_path(dir.substr(0, stop.size()), stop)) {
        if (!RemoveDirectoryW(long_path(dir).c_str())) break;
        dir = parent_of(dir);
    }
}

static void list_walk(const std::wstring &abs, const std::string &rel, std::vector<std::string> &out)
{
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(long_path(join_w(abs, L"*")).c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return;
    do {
        std::wstring n = fd.cFileName;
        if (n == L"." || n == L"..") continue;
        std::string r = rel + "/" + narrow(n);
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) list_walk(join_w(abs, n), r, out);
        } else {
            out.push_back(r);
        }
    } while (FindNextFileW(h, &fd));
    FindClose(h);
}

std::vector<std::string> list_files_rel(const std::wstring &root, const std::string &sub)
{
    std::vector<std::string> out;
    std::wstring abs = join(root, sub);
    if (is_dir(abs)) list_walk(abs, sub, out);
    return out;
}

std::string sha256_hex(const std::string &data)
{
    BCRYPT_ALG_HANDLE alg = nullptr;
    unsigned char digest[32] = {0};
    if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr, 0) != 0) return std::string();
    BCRYPT_HASH_HANDLE h = nullptr;
    bool ok = BCryptCreateHash(alg, &h, nullptr, 0, nullptr, 0, 0) == 0;
    size_t done = 0;
    while (ok && done < data.size()) {
        ULONG part = (ULONG)std::min<size_t>(data.size() - done, 1 << 24);
        ok = BCryptHashData(h, (PUCHAR)data.data() + done, part, 0) == 0;
        done += part;
    }
    if (ok) ok = BCryptFinishHash(h, digest, sizeof digest, 0) == 0;
    if (h) BCryptDestroyHash(h);
    BCryptCloseAlgorithmProvider(alg, 0);
    if (!ok) return std::string();
    static const char hex[] = "0123456789abcdef";
    std::string s;
    for (unsigned char c : digest) { s += hex[c >> 4]; s += hex[c & 15]; }
    return s;
}

std::string utc_iso_now()
{
    SYSTEMTIME t;
    GetSystemTime(&t);
    char b[40];
    snprintf(b, sizeof b, "%04d-%02d-%02dT%02d:%02d:%02dZ", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    return b;
}

std::wstring utc_stamp_now()
{
    SYSTEMTIME t;
    GetSystemTime(&t);
    wchar_t b[40];
    swprintf(b, 40, L"%04d%02d%02d-%02d%02d%02d", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    return b;
}

std::wstring local_time_of_unix(long long secs)
{
    ULARGE_INTEGER u;
    u.QuadPart = (unsigned long long)(secs + 11644473600LL) * 10000000ULL;
    FILETIME ft = { u.LowPart, u.HighPart };
    SYSTEMTIME utc, loc;
    if (!FileTimeToSystemTime(&ft, &utc) || !SystemTimeToTzSpecificLocalTime(nullptr, &utc, &loc)) return std::wstring();
    wchar_t b[16];
    swprintf(b, 16, L"%02d:%02d", loc.wHour, loc.wMinute);
    return b;
}

bool parse_version(const std::string &s_in, int v[3])
{
    std::string s = s_in;
    if (!s.empty() && (s[0] == 'v' || s[0] == 'V')) s = s.substr(1);
    int part = 0;
    size_t i = 0;
    for (; part < 3; part++) {
        if (i >= s.size() || s[i] < '0' || s[i] > '9') return false;
        long long x = 0;
        while (i < s.size() && s[i] >= '0' && s[i] <= '9') { x = x * 10 + (s[i] - '0'); if (x > 1000000) return false; i++; }
        v[part] = (int)x;
        if (part < 2) { if (i >= s.size() || s[i] != '.') return false; i++; }
    }
    return i == s.size();
}

int compare_versions(const std::string &a, const std::string &b)
{
    int x[3] = {0}, y[3] = {0};
    parse_version(a, x);
    parse_version(b, y);
    for (int i = 0; i < 3; i++) if (x[i] != y[i]) return x[i] < y[i] ? -1 : 1;
    return 0;
}

std::wstring sys_error_text(DWORD e)
{
    wchar_t *buf = nullptr;
    DWORD n = FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
                             nullptr, e, MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT), (LPWSTR)&buf, 0, nullptr);
    std::wstring s;
    if (n && buf) s.assign(buf, n);
    if (buf) LocalFree(buf);
    while (!s.empty() && (s.back() == L'\r' || s.back() == L'\n' || s.back() == L' ' || s.back() == L'.')) s.pop_back();
    if (s.empty()) s = L"error " + std::to_wstring(e);
    return s;
}

std::wstring size_text(long long bytes)
{
    if (bytes < 1024) return std::to_wstring(bytes) + L" bytes";
    if (bytes < 10LL * 1024 * 1024) return std::to_wstring((bytes + 512) / 1024) + L" KB";
    return std::to_wstring((bytes + (1 << 19)) >> 20) + L" MB";
}
