// Install, update and uninstall, with the install record and backups.
//
// What is Chronophone's: the files the install record lists; for a copy put in by hand (no record), a lime.dll that
// carries the Chronophone name and the prism.dll beside it; and everything in the Chronophone folder (except the
// record and backups). Anything else a release would overwrite is an original: it is backed up first, listed in
// the record, and put back on uninstall.
//
// Every file an install replaces or removes is copied aside first, into Chronophone\backups\<time>. If any step
// fails, everything goes back as it was and the copies are removed. If the install succeeds, the copies of
// Chronophone's earlier files are removed (uninstall means no Chronophone, so they are never put back) and the
// copies of originals stay until uninstall.
//
// The settings, marks and logs (Chronophone.ini, Chronophone_marks.txt, Chronophone.log, Chronophone.N.log) are
// never written or removed by an install, even if a zip held one; only an uninstall that the player asked to
// remove them does.
#include "app.h"
#include "../third_party/miniz/miniz.h"
#include <algorithm>
#include <cstring>
#include <map>
#include <set>

// ---------------------------------------------------------------- names

bool is_user_data_name(const std::string &rel)
{
    std::string l = lower_a(rel);
    if (l.find('/') != std::string::npos) return false;
    if (l == "chronophone.ini" || l == "chronophone_marks.txt" || l == "chronophone.log") return true;
    if (l.size() > 16 && l.compare(0, 12, "chronophone.") == 0 && l.compare(l.size() - 4, 4, ".log") == 0) {
        std::string mid = l.substr(12, l.size() - 16);
        return !mid.empty() && mid.find_first_not_of("0123456789") == std::string::npos;
    }
    return false;
}

std::vector<std::wstring> user_data_files(const std::wstring &game)
{
    std::vector<std::wstring> out;
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW(long_path(join_w(game, L"Chronophone*")).c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return out;
    do {
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) continue;
        if (is_user_data_name(narrow(fd.cFileName))) out.push_back(join_w(game, fd.cFileName));
    } while (FindNextFileW(h, &fd));
    FindClose(h);
    std::sort(out.begin(), out.end());
    return out;
}

static bool reserved_device(const std::string &part)
{
    std::string base = lower_a(part.substr(0, part.find('.')));
    static const char *names[] = { "con", "prn", "aux", "nul", "conin$", "conout$" };
    for (auto n : names) if (base == n) return true;
    if (base.size() == 4 && (base.compare(0, 3, "com") == 0 || base.compare(0, 3, "lpt") == 0) && base[3] >= '0' && base[3] <= '9') return true;
    return false;
}

// A zip entry name made safe to place below the game folder, or false. Rejects absolute paths, drive letters,
// streams, "..", empty parts, device names, and names Windows would quietly change (trailing dots or spaces).
bool safe_rel_path(const std::string &raw, std::string &out)
{
    out.clear();
    if (raw.empty() || raw.size() > 400) return false;
    std::string n = raw;
    for (auto &c : n) if (c == '\\') c = '/';
    if (n[0] == '/') return false;
    if (n.find(':') != std::string::npos) return false;
    bool dir = n.back() == '/';
    if (dir) n.pop_back();
    if (n.empty()) return false;
    size_t i = 0;
    while (true) {
        size_t j = n.find('/', i);
        std::string part = n.substr(i, j == std::string::npos ? std::string::npos : j - i);
        if (part.empty() || part == "." || part == "..") return false;
        if (part.back() == '.' || part.back() == ' ') return false;
        for (unsigned char c : part) if (c < 0x20 || c == '<' || c == '>' || c == '"' || c == '|' || c == '?' || c == '*') return false;
        if (reserved_device(part)) return false;
        if (!out.empty()) out += '/';
        out += part;
        if (j == std::string::npos) break;
        i = j + 1;
    }
    if (dir) out += '/';
    return true;
}

static bool inside(const std::wstring &game, const std::wstring &path)
{
    std::wstring full = normalize_dir(path);
    return full.size() > game.size() + 1 && same_path(full.substr(0, game.size()), game) && full[game.size()] == L'\\';
}

static bool reserved_in_zip(const std::string &rel)
{
    std::string l = lower_a(rel);
    return l == lower_a(RECORD_REL) || l.compare(0, strlen(BACKUPS_REL) + 1, lower_a(BACKUPS_REL) + "/") == 0 || l == lower_a(BACKUPS_REL);
}

// ---------------------------------------------------------------- the zip

struct ZipEntry { std::string rel; std::string data; };

static Outcome read_zip(const std::string &zipdata, std::vector<ZipEntry> &files)
{
    Outcome o;
    files.clear();
    mz_zip_archive z;
    memset(&z, 0, sizeof z);
    if (!mz_zip_reader_init_mem(&z, zipdata.data(), zipdata.size(), 0)) {
        o.err = Err::BadZip;
        o.message = L"The release file is not a zip file that can be read, so nothing was installed.";
        return o;
    }
    mz_uint count = mz_zip_reader_get_num_files(&z);
    std::vector<std::pair<mz_uint, std::string>> plan;
    std::set<std::string> seen;
    unsigned long long total = 0;
    // every name is checked before anything is unpacked or written
    for (mz_uint i = 0; i < count && o.ok(); i++) {
        mz_uint need = mz_zip_reader_get_filename(&z, i, nullptr, 0);
        mz_zip_archive_file_stat st;
        if (need == 0 || need >= MZ_ZIP_MAX_ARCHIVE_FILENAME_SIZE || !mz_zip_reader_file_stat(&z, i, &st)) {
            o.err = Err::UnsafeZip;
            o.message = L"The release file holds an entry with a name that can't be read, so nothing was installed.";
            break;
        }
        std::string name = st.m_filename, rel;
        if (!safe_rel_path(name, rel)) {
            o.err = Err::UnsafeZip;
            o.message = L"The release file holds an entry that would land outside the game folder (" + widen(name) + L"), so nothing was installed.";
            break;
        }
        unsigned made_by = (st.m_version_made_by >> 8) & 0xFF;
        unsigned mode = (st.m_external_attr >> 16) & 0170000;
        if (made_by == 3 && mode == 0120000) {
            o.err = Err::UnsafeZip;
            o.message = L"The release file holds a link (" + widen(name) + L"), which this installer does not place, so nothing was installed.";
            break;
        }
        if (st.m_is_directory || rel.back() == '/') continue;
        if (st.m_is_encrypted || !st.m_is_supported) {
            o.err = Err::BadZip;
            o.message = L"The release file uses a kind of zip compression this installer can't unpack, so nothing was installed.";
            break;
        }
        if (!seen.insert(lower_a(rel)).second) {
            o.err = Err::BadZip;
            o.message = L"The release file holds " + widen(rel) + L" twice, so nothing was installed.";
            break;
        }
        total += st.m_uncomp_size;
        if (total > (256ULL << 20)) {
            o.err = Err::BadZip;
            o.message = L"The release file unpacks to far more than a Chronophone release should, so nothing was installed.";
            break;
        }
        plan.emplace_back(i, rel);
    }
    for (size_t k = 0; k < plan.size() && o.ok(); k++) {
        size_t size = 0;
        void *p = mz_zip_reader_extract_to_heap(&z, plan[k].first, &size, 0);
        if (!p) {
            o.err = Err::BadZip;
            o.message = L"The release file is damaged (" + widen(plan[k].second) + L" could not be unpacked), so nothing was installed.";
            break;
        }
        files.push_back({ plan[k].second, std::string((const char *)p, size) });
        mz_free(p);
    }
    mz_zip_reader_end(&z);
    if (!o.ok()) files.clear();
    return o;
}

std::string zip_lime_version(const std::string &zipdata)
{
    mz_zip_archive z;
    memset(&z, 0, sizeof z);
    if (!mz_zip_reader_init_mem(&z, zipdata.data(), zipdata.size(), 0)) return std::string();
    std::string v;
    int i = mz_zip_reader_locate_file(&z, "lime.dll", nullptr, 0);
    if (i >= 0) {
        size_t size = 0;
        void *p = mz_zip_reader_extract_to_heap(&z, (mz_uint)i, &size, 0);
        if (p) { v = lime_version_from_bytes(std::string((const char *)p, size)); mz_free(p); }
    }
    mz_zip_reader_end(&z);
    return v;
}

bool package_from_file(const std::wstring &zip, Package &pkg, std::wstring *problem)
{
    pkg = Package();
    DWORD e = 0;
    if (!read_whole(zip, pkg.data, &e)) {
        if (problem) *problem = L"Could not read " + zip + L": " + sys_error_text(e) + L".";
        return false;
    }
    pkg.name = narrow(file_name_of(zip));
    pkg.source = "file " + narrow(zip);
    pkg.version = zip_lime_version(pkg.data);
    if (pkg.version.empty()) {
        // fall back on the file name, Chronophone-X.Y.Z.zip
        std::string n = lower_a(pkg.name);
        if (n.compare(0, 12, "chronophone-") == 0 && n.size() > 16 && n.compare(n.size() - 4, 4, ".zip") == 0) {
            std::string v = pkg.name.substr(12, pkg.name.size() - 16);
            int parts[3];
            if (parse_version(v, parts)) pkg.version = v;
        }
    }
    if (pkg.version.empty()) {
        if (problem) *problem = L"Could not tell which Chronophone version " + file_name_of(zip) + L" holds.";
        return false;
    }
    return true;
}

// ---------------------------------------------------------------- the install record

std::string record_json(const Record &r)
{
    std::string s = "{\n";
    s += "  \"schema\": " + std::to_string(r.schema) + ",\n";
    s += "  \"mod\": \"Chronophone\",\n";
    s += "  \"version\": " + json_quote(r.version) + ",\n";
    s += "  \"installed_at\": " + json_quote(r.installed_at) + ",\n";
    s += "  \"installer\": " + json_quote(r.installer) + ",\n";
    s += "  \"source\": " + json_quote(r.source) + ",\n";
    s += "  \"asset\": " + json_quote(r.asset) + ",\n";
    s += "  \"asset_sha256\": " + json_quote(r.asset_sha256) + ",\n";
    s += "  \"files\": [";
    for (size_t i = 0; i < r.files.size(); i++)
        s += std::string(i ? ",\n" : "\n") + "    {\"path\": " + json_quote(r.files[i].path) + ", \"sha256\": " + json_quote(r.files[i].sha256) + "}";
    s += r.files.empty() ? "],\n" : "\n  ],\n";
    s += "  \"originals\": [";
    for (size_t i = 0; i < r.originals.size(); i++)
        s += std::string(i ? ",\n" : "\n") + "    {\"path\": " + json_quote(r.originals[i].path) + ", \"backup\": " + json_quote(r.originals[i].backup) + "}";
    s += r.originals.empty() ? "]\n" : "\n  ]\n";
    s += "}\n";
    return s;
}

bool record_read(const std::wstring &game, Record &r, std::wstring *problem)
{
    r = Record();
    if (problem) problem->clear();
    std::wstring path = join(game, RECORD_REL);
    if (!is_file(path)) return false;
    std::string text, err;
    Json j;
    auto damaged = [&](const std::wstring &why) { if (problem) *problem = why; return false; };
    if (!read_whole(path, text)) return damaged(L"it can't be opened");
    if (!json_parse(text, j, &err) || j.type != Json::Obj) return damaged(L"it is not valid JSON");
    if (j.num("schema") != 1) return damaged(L"it was written by a newer installer");
    r.version = j.str("version");
    int v[3];
    if (!parse_version(r.version, v)) return damaged(L"it has no version");
    r.installed_at = j.str("installed_at");
    r.installer = j.str("installer");
    r.source = j.str("source");
    r.asset = j.str("asset");
    r.asset_sha256 = j.str("asset_sha256");
    const Json *files = j.get("files");
    if (!files || files->type != Json::Arr || files->a.empty()) return damaged(L"it lists no files");
    for (auto &f : files->a) {
        std::string rel;
        if (f.type != Json::Obj || !safe_rel_path(f.str("path"), rel) || rel.back() == '/' || reserved_in_zip(rel))
            return damaged(L"it lists a file outside the game folder");
        r.files.push_back({ rel, lower_a(f.str("sha256")) });
    }
    const Json *originals = j.get("originals");
    if (originals && originals->type == Json::Arr) {
        for (auto &f : originals->a) {
            std::string rel, backup;
            if (f.type != Json::Obj || !safe_rel_path(f.str("path"), rel) || !safe_rel_path(f.str("backup"), backup) ||
                lower_a(backup).compare(0, strlen(BACKUPS_REL) + 1, lower_a(BACKUPS_REL) + "/") != 0)
                return damaged(L"it lists a backup outside the Chronophone folder");
            r.originals.push_back({ rel, backup });
        }
    }
    return true;
}

// ---------------------------------------------------------------- state

State read_state(const std::wstring &game_in)
{
    State st;
    st.game = normalize_dir(game_in);
    st.game_ok = is_game_folder(st.game);
    if (!st.game_ok) return st;
    std::wstring lime = join(st.game, "lime.dll");
    st.has_lime = is_file(lime);
    st.has_prism = is_file(join(st.game, "prism.dll"));
    st.has_moddir = is_dir(join(st.game, MOD_DIR));
    if (st.has_lime) st.lime_version = lime_version_from_file(lime, &st.lime_chronophone);
    st.user_data = user_data_files(st.game);
    if (record_read(st.game, st.record, &st.record_problem)) {
        st.kind = Kind::Managed;
        st.version = st.record.version;
        for (auto &f : st.record.files) {
            std::string data;
            std::wstring p = join(st.game, f.path);
            if (!is_file(p)) st.missing.push_back(f.path);
            else if (read_whole(p, data) && sha256_hex(data) != f.sha256) st.changed.push_back(f.path);
        }
        // lime.dll replaced by hand since: believe the file, not the record
        for (auto &c : st.changed) if (lower_a(c) == "lime.dll" && st.lime_chronophone) st.version = st.lime_version;
        return st;
    }
    if (st.has_lime && st.lime_chronophone) {
        st.kind = Kind::Manual;
        st.version = st.lime_version;
    } else {
        st.foreign_lime = st.has_lime;
        if (st.has_moddir || (st.has_prism && !st.has_lime)) st.kind = Kind::Manual;   // leftovers; version unknown
    }
    return st;
}

// ---------------------------------------------------------------- writing

Outcome check_writable(const std::wstring &game)
{
    Outcome o;
    std::wstring probe = join_w(game, L"Chronophone-installer-check.tmp");
    HANDLE h = CreateFileW(long_path(probe).c_str(), GENERIC_WRITE | DELETE, 0, nullptr, CREATE_ALWAYS,
                           FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE, nullptr);
    if (h != INVALID_HANDLE_VALUE) { CloseHandle(h); return o; }
    DWORD e = GetLastError();
    if (e == ERROR_ACCESS_DENIED) {
        o.err = Err::AccessDenied;
        o.message = L"Windows did not allow this installer to write to the game folder:\n" + game;
    }
    return o;   // any other trouble shows up, in plain words, when the real files are written
}

static Outcome write_error(const std::string &rel, DWORD e, const wchar_t *what)
{
    Outcome o;
    std::wstring f = native(rel);
    if (e == ERROR_ACCESS_DENIED) {
        o.err = Err::AccessDenied;
        o.message = L"Windows did not allow this installer to " + std::wstring(what) + L" " + f + L" in the game folder.";
    } else if (e == ERROR_SHARING_VIOLATION || e == ERROR_LOCK_VIOLATION || e == ERROR_USER_MAPPED_FILE) {
        o.err = Err::InUse;
        o.message = f + L" is in use by another program. Close the game, and anything else that may be using it, then try again.";
    } else if (e == ERROR_DISK_FULL || e == ERROR_HANDLE_DISK_FULL) {
        o.err = Err::WriteFailed;
        o.message = L"The disk is full, so " + f + L" could not be written.";
    } else {
        o.err = Err::WriteFailed;
        o.message = L"Could not " + std::wstring(what) + L" " + f + L": " + sys_error_text(e) + L".";
    }
    return o;
}

namespace {

// Everything an install changes, in order, so it can all be put back.
struct Journal {
    std::wstring game;
    std::string bdir;                       // Chronophone/backups/<time>
    struct Step { bool created; std::wstring target, backup; };
    std::vector<Step> steps;
    std::vector<std::wstring> made_dirs;
    std::set<std::wstring> keep;            // backups of originals: they stay after success

    bool save(const std::string &rel, std::string &backup_rel, DWORD &e)
    {
        backup_rel = bdir + "/" + rel;
        std::wstring b = join(game, backup_rel);
        if (!make_dirs(parent_of(b), &made_dirs, &e)) return false;
        if (!copy_over(join(game, rel), b, &e)) return false;
        steps.push_back({ false, join(game, rel), b });
        return true;
    }
    void created(const std::wstring &target) { steps.push_back({ true, target, std::wstring() }); }
    bool dirs(const std::wstring &dir, DWORD &e) { return make_dirs(dir, &made_dirs, &e); }

    // false when something could not be put back; the copies then stay where they are
    bool rollback(std::wstring &trouble)
    {
        bool all = true;
        for (auto it = steps.rbegin(); it != steps.rend(); ++it) {
            if (it->created) {
                if (!remove_file(it->target)) { all = false; trouble += L"\n" + it->target; }
            } else if (!copy_over(it->backup, it->target)) {
                all = false;
                trouble += L"\n" + it->target + L" (its copy is at " + it->backup + L")";
            }
        }
        if (all) remove_tree(join(game, bdir));
        for (auto it = made_dirs.rbegin(); it != made_dirs.rend(); ++it) RemoveDirectoryW(long_path(*it).c_str());
        remove_empty_parents(game, join(game, BACKUPS_REL));
        return all;
    }

    void commit()
    {
        for (auto &s : steps) if (!s.created && !keep.count(lower_w(s.backup))) remove_file(s.backup);
        remove_empty_dirs(join(game, bdir));
        remove_empty_parents(join(game, MOD_DIR), join(game, BACKUPS_REL));
    }
};

} // namespace

Outcome install_package(const std::wstring &game_in, const Package &pkg, LogFn log)
{
    Outcome o;
    std::wstring game = normalize_dir(game_in);
    if (!is_game_folder(game)) {
        o.err = Err::NotGameFolder;
        o.message = L"This folder doesn't hold " GAME_EXE L", so it isn't the " GAME_TITLE L" folder:\n" + game;
        return o;
    }
    if (game_running()) {
        o.err = Err::GameRunning;
        o.message = game_running_message(L"Install");
        return o;
    }

    // 1. the checksum, before the zip is even opened
    std::string actual = sha256_hex(pkg.data);
    if (!pkg.expected_sha256.empty()) {
        if (lower_a(pkg.expected_sha256) != actual) {
            o.err = Err::HashMismatch;
            o.message = L"The downloaded file does not match the checksum GitHub lists for it, so nothing was installed. "
                        L"It may have been damaged on the way. Try again; if it happens again, please tell the author.";
            log(L"Checksum expected " + widen(pkg.expected_sha256) + L", got " + widen(actual) + L".");
            return o;
        }
        log(L"The download matches the checksum GitHub lists for it.");
    } else if (pkg.from_github) {
        log(L"GitHub lists no checksum for this file, so it could not be compared. It came from GitHub over a secure connection.");
    } else {
        log(L"Installing from a file on this computer, so there is no GitHub checksum to compare.");
    }

    // 2. the zip: every name checked, every file unpacked into memory, before anything is written
    std::vector<ZipEntry> all;
    o = read_zip(pkg.data, all);
    if (!o.ok()) return o;
    std::vector<ZipEntry> files;
    bool has_lime = false;
    for (auto &f : all) {
        if (!inside(game, join(game, f.rel))) {
            o.err = Err::UnsafeZip;
            o.message = L"The release file holds an entry that would land outside the game folder (" + widen(f.rel) + L"), so nothing was installed.";
            return o;
        }
        if (is_user_data_name(f.rel)) { log(L"Skipped " + widen(f.rel) + L" in the zip: your settings, marks and logs are never replaced."); continue; }
        if (reserved_in_zip(f.rel)) { log(L"Skipped " + widen(f.rel) + L" in the zip: that name belongs to the installer."); continue; }
        if (lower_a(f.rel) == "lime.dll") {
            has_lime = true;
            if (!lime_is_chronophone(f.data)) {
                o.err = Err::NotChronophone;
                o.message = L"The lime.dll in this zip is not Chronophone, so nothing was installed.";
                return o;
            }
        }
        files.push_back(std::move(f));
    }
    if (!has_lime) {
        o.err = Err::NotChronophone;
        o.message = L"This zip has no lime.dll at its top level, so it is not a Chronophone release. Nothing was installed.";
        return o;
    }

    // 3. what is there now
    State st = read_state(game);
    std::set<std::string> owned;                       // lower-case paths that hold Chronophone's files now
    std::map<std::string, RecordOriginal> originals;   // kept originals, by lower-case path
    if (st.kind == Kind::Managed) {
        for (auto &f : st.record.files) owned.insert(lower_a(f.path));
        for (auto &k : st.record.originals) originals[lower_a(k.path)] = k;
    } else if (st.lime_chronophone) {
        owned.insert("lime.dll");
        owned.insert("prism.dll");
    }
    std::vector<std::string> modtree;
    for (auto &p : list_files_rel(game, MOD_DIR)) if (!reserved_in_zip(p)) modtree.push_back(p);
    for (auto &p : modtree) owned.insert(lower_a(p));

    std::set<std::string> incoming;
    for (auto &f : files) incoming.insert(lower_a(f.rel));
    std::vector<std::string> drops;
    std::set<std::string> dropset;
    auto drop = [&](const std::string &p) { if (!incoming.count(lower_a(p)) && dropset.insert(lower_a(p)).second) drops.push_back(p); };
    if (st.kind == Kind::Managed) for (auto &f : st.record.files) drop(f.path);
    for (auto &p : modtree) drop(p);

    // 4. the changes, each one journalled first
    Journal j;
    j.game = game;
    std::string stamp = narrow(utc_stamp_now());
    j.bdir = std::string(BACKUPS_REL) + "/" + stamp;
    for (int n = 2; is_dir(join(game, j.bdir)); n++) j.bdir = std::string(BACKUPS_REL) + "/" + stamp + "-" + std::to_string(n);

    auto fail = [&](Outcome bad) {
        std::wstring trouble;
        if (j.rollback(trouble)) bad.message += L"\n\nNothing was changed: every file is as it was before.";
        else bad.message += L"\n\nSome files could not be put back as they were:" + trouble;
        log(L"Install stopped; changes undone.");
        return bad;
    };

    Record rec;
    int replaced = 0, added = 0, removed = 0, kept = 0;
    std::vector<std::string> restored_backups;
    for (auto &f : files) {
        std::wstring target = join(game, f.rel);
        DWORD e = 0;
        if (is_dir(target)) {
            Outcome bad;
            bad.err = Err::WriteFailed;
            bad.message = L"Could not place " + native(f.rel) + L": a folder of that name is in the way.";
            return fail(bad);
        }
        if (is_file(target)) {
            std::string key = lower_a(f.rel), backup;
            if (!j.save(f.rel, backup, e)) return fail(write_error(f.rel, e, L"back up"));
            if (!owned.count(key) && !originals.count(key)) {
                originals[key] = { f.rel, backup };
                j.keep.insert(lower_w(join(game, backup)));
                kept++;
                log(L"Kept a copy of " + native(f.rel) + L", which isn't Chronophone's, to put back on uninstall.");
            }
            replaced++;
        } else {
            if (!j.dirs(parent_of(target), e)) return fail(write_error(f.rel, e, L"make a folder for"));
            j.created(target);
            added++;
        }
        if (!write_whole(target, f.data, &e)) return fail(write_error(f.rel, e, L"write"));
        rec.files.push_back({ f.rel, sha256_hex(f.data) });
    }
    for (auto &p : drops) {
        std::wstring target = join(game, p);
        if (!is_file(target)) continue;
        DWORD e = 0;
        std::string backup;
        if (!j.save(p, backup, e)) return fail(write_error(p, e, L"back up"));
        auto it = originals.find(lower_a(p));
        if (it != originals.end() && is_file(join(game, it->second.backup))) {
            if (!copy_over(join(game, it->second.backup), target, &e)) return fail(write_error(p, e, L"put back"));
            restored_backups.push_back(it->second.backup);
            originals.erase(it);
            log(L"Put back the original " + native(p) + L", which this version no longer replaces.");
        } else {
            if (!remove_file(target, &e)) return fail(write_error(p, e, L"remove"));
            log(L"Removed " + native(p) + L", which this version no longer ships.");
        }
        removed++;
    }

    // 5. the record, last
    rec.version = pkg.version;
    rec.installed_at = utc_iso_now();
    rec.installer = "ChronophoneInstaller " INSTALLER_VERSION;
    rec.source = pkg.source;
    rec.asset = pkg.name;
    rec.asset_sha256 = actual;
    for (auto &kv : originals) rec.originals.push_back(kv.second);
    {
        std::wstring rp = join(game, RECORD_REL);
        DWORD e = 0;
        std::string backup;
        if (is_file(rp)) { if (!j.save(RECORD_REL, backup, e)) return fail(write_error(RECORD_REL, e, L"back up")); }
        else { if (!j.dirs(parent_of(rp), e)) return fail(write_error(RECORD_REL, e, L"make a folder for")); j.created(rp); }
        if (!write_whole(rp, record_json(rec), &e)) return fail(write_error(RECORD_REL, e, L"write"));
    }

    // 6. done: drop the copies that are no longer needed
    j.commit();
    for (auto &b : restored_backups) {
        remove_file(join(game, b));
        remove_empty_parents(join(game, MOD_DIR), parent_of(join(game, b)));
    }
    std::wstring summary = L"Placed " + std::to_wstring(rec.files.size()) + L" files (" + std::to_wstring(added) + L" new, " +
                           std::to_wstring(replaced) + L" replaced)";
    if (removed) summary += L", removed " + std::to_wstring(removed);
    summary += L".";
    log(summary);
    if (replaced > kept) log(L"The replaced Chronophone files were copied aside first, to put back if anything failed; those copies are removed now.");
    if (!st.user_data.empty()) log(L"Your settings, marks and logs were left as they are.");
    return o;
}

Outcome uninstall_mod(const std::wstring &game_in, bool remove_user_data, LogFn log)
{
    Outcome o;
    std::wstring game = normalize_dir(game_in);
    if (!is_game_folder(game)) {
        o.err = Err::NotGameFolder;
        o.message = L"This folder doesn't hold " GAME_EXE L", so it isn't the " GAME_TITLE L" folder:\n" + game;
        return o;
    }
    if (game_running()) {
        o.err = Err::GameRunning;
        o.message = game_running_message(L"Uninstall");
        return o;
    }
    State st = read_state(game);
    if (st.kind == Kind::None && !(remove_user_data && !st.user_data.empty())) {
        o.err = Err::NotInstalled;
        o.message = L"Chronophone is not installed in this folder, so there is nothing to remove.";
        return o;
    }
    std::vector<std::wstring> failed;
    bool originals_ok = true, denied = false;
    auto failure = [&](DWORD e, const std::wstring &what) {
        if (e == ERROR_ACCESS_DENIED) denied = true;
        failed.push_back(what);
    };
    DWORD e = 0;
    if (st.kind == Kind::Managed) {
        for (auto it = st.record.files.rbegin(); it != st.record.files.rend(); ++it) {
            std::wstring p = join(game, it->path);
            if (!is_file(p)) continue;
            if (remove_file(p, &e)) remove_empty_parents(game, parent_of(p));
            else failure(e, native(it->path));
        }
        for (auto &k : st.record.originals) {
            std::wstring b = join(game, k.backup), t = join(game, k.path);
            if (!is_file(b)) { log(L"The kept original of " + native(k.path) + L" is missing, so it could not be put back."); continue; }
            make_dirs(parent_of(t));
            if (copy_over(b, t, &e)) log(L"Put back the original " + native(k.path) + L".");
            else { failure(e, native(k.path) + L" (the original, kept at " + native(k.backup) + L")"); originals_ok = false; }
        }
    } else if (st.kind == Kind::Manual) {
        if (st.has_lime && st.lime_chronophone) { if (!remove_file(join(game, "lime.dll"), &e)) failure(e, L"lime.dll"); }
        else if (st.has_lime) log(L"Left lime.dll in place: it isn't Chronophone.");
        if (st.has_prism && !remove_file(join(game, "prism.dll"), &e)) failure(e, L"prism.dll");
    }
    std::wstring moddir = join(game, MOD_DIR);
    if (is_dir(moddir)) {
        if (!originals_ok) log(L"Kept the Chronophone folder, because it holds an original that could not be put back.");
        else if (!remove_tree(moddir, &e)) failure(e, L"the Chronophone folder");
    }
    int data_removed = 0;
    if (remove_user_data) {
        for (auto &p : user_data_files(game)) {
            if (remove_file(p, &e)) data_removed++;
            else failure(e, file_name_of(p));
        }
    }
    if (!failed.empty()) {
        o.err = denied ? Err::AccessDenied : Err::Partial;
        o.message = denied ? L"Windows did not allow this installer to remove some files:" : L"Some files could not be removed:";
        for (auto &f : failed) o.message += L"\n" + f;
        if (!denied) o.message += L"\n\nClose the game, and anything else that may be using them, then choose Uninstall again.";
        return o;
    }
    if (st.kind != Kind::None) log(L"Removed lime.dll, prism.dll and the Chronophone folder.");
    if (remove_user_data && data_removed) log(L"Removed your settings, marks and logs (" + std::to_wstring(data_removed) + L" files).");
    else if (!st.user_data.empty()) log(L"Kept your settings, marks and logs.");
    return o;
}
