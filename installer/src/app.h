// Chronophone Installer: shared declarations.
// The core (util, json, detect, github, install) has no window code, so the GUI and the test modes run the same
// functions. Every path a player sees is wide (UTF-16); paths inside a zip and the install record are UTF-8 with
// forward slashes, relative to the game folder.
#pragma once
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <string>
#include <vector>
#include <functional>

#define INSTALLER_VERSION "0.9.81"

// ---- the mod and the game, in one place
#define GAME_TITLE L"Time Break Chronicles"
#define GAME_EXE L"TimeBreak.exe"
#define GAME_DIR_DEFAULT L"Time Break Chronicles"
#define STEAM_APPID L"1393500"
#define RELEASES_URL L"https://api.github.com/repos/EarthboundPromoter/Chronophone/releases?per_page=100"
#define MOD_DIR "Chronophone"
#define RECORD_REL "Chronophone/install.json"
#define BACKUPS_REL "Chronophone/backups"

// ---- util.cpp
std::wstring widen(const std::string &s);
std::string narrow(const std::wstring &s);
std::wstring lower_w(std::wstring s);
std::string lower_a(std::string s);
std::wstring native(const std::string &rel);                 // forward slashes to backslashes, widened
std::wstring join(const std::wstring &dir, const std::string &rel);
std::wstring join_w(const std::wstring &dir, const std::wstring &name);
std::wstring parent_of(const std::wstring &path);
std::wstring file_name_of(const std::wstring &path);
std::wstring normalize_dir(const std::wstring &dir);           // trims quotes and spaces, full path, no trailing slash
bool same_path(const std::wstring &a, const std::wstring &b);
std::wstring long_path(const std::wstring &p);                 // adds \\?\ when a path is near MAX_PATH
std::wstring canonical_case(const std::wstring &dir);          // the folder as the disk spells it
bool is_file(const std::wstring &p);
bool is_dir(const std::wstring &p);
bool read_whole(const std::wstring &p, std::string &out, DWORD *err = nullptr);
bool write_whole(const std::wstring &p, const std::string &data, DWORD *err = nullptr);
bool make_dirs(const std::wstring &dir, std::vector<std::wstring> *created = nullptr, DWORD *err = nullptr);
bool clear_readonly(const std::wstring &p);
bool remove_file(const std::wstring &p, DWORD *err = nullptr);
bool copy_over(const std::wstring &from, const std::wstring &to, DWORD *err = nullptr);
bool remove_tree(const std::wstring &dir, DWORD *err = nullptr);
void remove_empty_dirs(const std::wstring &dir);               // empty folders below dir, and dir itself if empty
void remove_empty_parents(const std::wstring &stop, std::wstring dir);
std::vector<std::string> list_files_rel(const std::wstring &root, const std::string &sub);   // files below root\sub, as rel paths
std::string sha256_hex(const std::string &data);
std::string utc_iso_now();
std::wstring utc_stamp_now();
std::wstring local_time_of_unix(long long secs);               // "14:05" in the player's time zone
bool parse_version(const std::string &s, int v[3]);
int compare_versions(const std::string &a, const std::string &b);   // both must parse
std::wstring sys_error_text(DWORD e);
std::wstring size_text(long long bytes);

// ---- json.cpp: a small reader for the GitHub answer and the install record
struct Json {
    enum Type { Null, Bool, Num, Str, Arr, Obj };
    Type type = Null;
    bool b = false;
    double n = 0;
    std::string s;
    std::vector<Json> a;
    std::vector<std::pair<std::string, Json>> o;
    const Json *get(const char *key) const;
    std::string str(const char *key) const;
    bool flag(const char *key) const;
    double num(const char *key, double def = 0) const;
};
bool json_parse(const std::string &text, Json &out, std::string *error = nullptr);
std::string json_quote(const std::string &s);

// ---- outcomes, shared by every operation
enum class Err { None, GameRunning, NotGameFolder, AccessDenied, InUse, UnsafeZip, BadZip, NotChronophone, HashMismatch,
                 Offline, RateLimit, Http, NoRelease, WriteFailed, NotInstalled, Partial, Other };
struct Outcome {
    Err err = Err::None;
    std::wstring message;
    bool ok() const { return err == Err::None; }
};
typedef std::function<void(const std::wstring &)> LogFn;

// ---- detect.cpp
bool is_game_folder(const std::wstring &dir);
std::vector<std::wstring> vdf_library_paths(const std::string &vdf);   // the "path" of each library in libraryfolders.vdf
std::vector<std::wstring> game_candidates();
std::wstring detect_game(std::vector<std::wstring> *checked = nullptr);
bool lime_is_chronophone(const std::string &bytes);
std::string lime_version_from_bytes(const std::string &bytes);  // "" when it can't be read
std::string lime_version_from_file(const std::wstring &path, bool *is_chronophone);
bool real_game_running();
extern bool (*game_running)();       // the check every operation makes; tests replace it
std::wstring game_running_message(const std::wstring &verb);

// ---- github.cpp
struct HttpReply {
    DWORD winerr = 0;
    int status = 0;
    std::string body;
    std::string remaining, reset, retry_after;
    bool too_large = false;
};
HttpReply http_get(const std::wstring &url, bool api, size_t max_bytes);
Outcome classify_reply(const HttpReply &r);
struct Release {
    std::string tag, name, body, version, published;
    bool draft = false, prerelease = false;
    std::string asset_name, asset_url, asset_sha256;
    long long asset_size = 0;
};
struct ReleaseList {
    Outcome result;
    std::vector<Release> releases;
};
ReleaseList fetch_releases(const std::wstring &url = RELEASES_URL);
bool parse_releases(const std::string &json_text, std::vector<Release> &out);
const Release *latest_of(const std::vector<Release> &list);
std::vector<const Release *> notes_between(const std::vector<Release> &list, const std::string &from, const std::string &to);
std::wstring notes_text(const std::vector<const Release *> &list);
Outcome download_release(const Release &r, std::string &data);

// ---- install.cpp
struct RecordFile { std::string path, sha256; };
struct RecordOriginal { std::string path, backup; };
struct Record {
    int schema = 1;
    std::string version, installed_at, installer, source, asset, asset_sha256;
    std::vector<RecordFile> files;
    std::vector<RecordOriginal> originals;
};
bool record_read(const std::wstring &game, Record &r, std::wstring *problem);   // false: missing (problem empty) or damaged
std::string record_json(const Record &r);

enum class Kind { None, Managed, Manual };
struct State {
    std::wstring game;
    bool game_ok = false;
    Kind kind = Kind::None;
    std::string version;                 // "" when unknown
    bool has_lime = false, lime_chronophone = false, has_prism = false, has_moddir = false;
    std::string lime_version;
    bool foreign_lime = false;           // a lime.dll that isn't Chronophone
    std::wstring record_problem;         // the record is there but can't be read
    Record record;
    std::vector<std::string> missing, changed;   // recorded files gone, or different from the record
    std::vector<std::wstring> user_data;         // settings, marks and logs present
};
State read_state(const std::wstring &game);

struct Package {
    std::string data;
    std::string version;
    std::string name;            // the zip's file name
    std::string source;          // where it came from, for the record
    std::string expected_sha256; // from GitHub; empty for a file on this computer
    bool from_github = false;
};
bool is_user_data_name(const std::string &rel);
std::vector<std::wstring> user_data_files(const std::wstring &game);
bool safe_rel_path(const std::string &name, std::string &out);
bool package_from_file(const std::wstring &zip, Package &pkg, std::wstring *problem);
std::string zip_lime_version(const std::string &zipdata);
Outcome check_writable(const std::wstring &game);
Outcome install_package(const std::wstring &game, const Package &pkg, LogFn log);
Outcome uninstall_mod(const std::wstring &game, bool remove_user_data, LogFn log);

// ---- tests.cpp
int run_selftest(const std::wstring &dir, const std::wstring &real_zip);
int run_livetest(const std::wstring &dir);

// ---- gui.cpp
int run_gui(HINSTANCE inst, const std::wstring &game_arg, const std::wstring &zip_arg, const std::wstring &then_arg);
