// The installer window: one page, in the shape of Loadstone's single-mod installer page.
//
//   status line            what is installed here and what can be done ("Update available: 0.9.5 to 0.9.6.")
//   Game folder [Browse]   found through Steam, or typed, or browsed to
//   What's new             the release notes between the installed version and the latest, read-only
//   Activity               everything the installer did, read-only, reviewable with the arrow keys
//   Install | Uninstall | Close
//   status bar             the status line again (NVDA+End, JAWS Insert+Page Down)
//
// Native controls only. The primary button's name follows the state (Install, Update, Reinstall, Try again) and
// its accessible description carries the status line, so a screen reader that lands on it, or is resting on it
// when the state changes, says what is going on. Confirmations and results are standard message boxes.
// Network and file work run on a worker thread so the window stays responsive.
#include "app.h"
#include "resource.h"
#include <commctrl.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <initguid.h>
#include <oleacc.h>
#include <process.h>

#define WM_APP_LOG (WM_APP + 1)
#define WM_APP_CHECKED (WM_APP + 2)
#define WM_APP_DONE (WM_APP + 3)

static const wchar_t TITLE[] = L"Chronophone Installer";

enum class Primary { Install, Update, Reinstall, TryAgain };

namespace {

struct Ui {
    HINSTANCE inst = nullptr;
    HWND dlg = nullptr, bar = nullptr;
    IAccPropServices *acc = nullptr;
    std::wstring game_arg, zip_arg, then_arg;
    bool local_mode = false;
    Package local;
    std::wstring local_problem;
    bool checking = false, busy = false;
    Outcome fetch;
    std::vector<Release> releases;
    const Release *latest = nullptr;
    State state;
    Primary primary = Primary::Install;
    bool downgrade = false;
    std::wstring status, last_logged, last_folder, notes;
    bool primary_set = false;
};
Ui ui;

struct Job {
    bool install = true;
    bool remove_data = false;
    bool data_only = false;      // the mod wasn't installed; only its leftover settings, marks and logs go
    std::wstring game;
    bool from_github = false;
    Release rel;
    Package pkg;
};

} // namespace

// ---------------------------------------------------------------- small helpers

static std::wstring crlf(const std::wstring &s)
{
    std::wstring o;
    for (size_t i = 0; i < s.size(); i++) {
        if (s[i] == L'\n' && (i == 0 || s[i - 1] != L'\r')) o += L'\r';
        o += s[i];
    }
    return o;
}

static int ask(const std::wstring &text, UINT flags) { return MessageBoxW(ui.dlg, text.c_str(), TITLE, flags); }

static void log_line(const std::wstring &line)
{
    HWND e = GetDlgItem(ui.dlg, IDC_LOG);
    int len = GetWindowTextLengthW(e);
    DWORD s0 = 0, s1 = 0;
    SendMessageW(e, EM_GETSEL, (WPARAM)&s0, (LPARAM)&s1);
    bool focused = GetFocus() == e;
    std::wstring text = (len ? L"\r\n" : L"") + crlf(line);
    SendMessageW(e, EM_SETSEL, len, len);
    SendMessageW(e, EM_REPLACESEL, FALSE, (LPARAM)text.c_str());
    if (focused) SendMessageW(e, EM_SETSEL, s0, s1);   // don't move the caret of someone reading the log
}

static void post_log(const std::wstring &line)
{
    auto *p = new std::wstring(line);
    if (!PostMessageW(ui.dlg, WM_APP_LOG, 0, (LPARAM)p)) delete p;
}

static void describe(int id, const std::wstring &text)
{
    if (!ui.acc) return;
    HWND h = GetDlgItem(ui.dlg, id);
    ui.acc->SetHwndPropStr(h, OBJID_CLIENT, CHILDID_SELF, PROPID_ACC_DESCRIPTION, text.c_str());
    NotifyWinEvent(EVENT_OBJECT_DESCRIPTIONCHANGE, h, OBJID_CLIENT, CHILDID_SELF);
}

static void set_status(const std::wstring &s, bool log)
{
    if (s != ui.status) {
        ui.status = s;
        SetDlgItemTextW(ui.dlg, IDC_STATUS, s.c_str());
        SendMessageW(ui.bar, SB_SETTEXTW, 0, (LPARAM)s.c_str());
        describe(IDOK, s);
    }
    if (log && s != ui.last_logged) {
        log_line(s);
        ui.last_logged = s;
    }
}

static const wchar_t *primary_label(Primary p)
{
    switch (p) {
    case Primary::Update: return L"&Update";
    case Primary::Reinstall: return L"&Reinstall";
    case Primary::TryAgain: return L"&Try again";
    default: return L"&Install";
    }
}

static std::wstring primary_verb(Primary p)
{
    std::wstring s = primary_label(p);
    s.erase(0, 1);
    return s;
}

static void set_primary(Primary p)
{
    if (ui.primary_set && p == ui.primary) return;
    ui.primary = p;
    ui.primary_set = true;
    SetDlgItemTextW(ui.dlg, IDOK, primary_label(p));
}

static std::wstring folder_text()
{
    wchar_t buf[4096];
    GetDlgItemTextW(ui.dlg, IDC_FOLDER, buf, 4096);
    return normalize_dir(buf);
}

static std::string latest_version()
{
    if (ui.local_mode) return ui.local_problem.empty() ? ui.local.version : std::string();
    return ui.latest ? ui.latest->version : std::string();
}

static void lock_controls(bool lock)
{
    // The control holding focus stays enabled: disabling it would throw focus somewhere else and the screen
    // reader would follow it around. Its handler does nothing while busy.
    HWND f = GetFocus();
    static const int ids[] = { IDC_FOLDER, IDC_BROWSE, IDOK, IDC_UNINSTALL };
    for (int id : ids) {
        HWND h = GetDlgItem(ui.dlg, id);
        if (lock && h == f) continue;
        EnableWindow(h, !lock);
    }
}

static void focus_control(int id) { SendMessageW(ui.dlg, WM_NEXTDLGCTL, (WPARAM)GetDlgItem(ui.dlg, id), TRUE); }

// ---------------------------------------------------------------- the state on screen

static void refresh_notes()
{
    std::wstring text;
    std::string latest = latest_version();
    if (ui.local_mode) {
        if (!latest.empty())
            text = L"Installing Chronophone " + widen(latest) + L" from " + widen(ui.local.name) +
                   L", a file on this computer. Its release notes are on GitHub, on the Chronophone releases page.";
    } else if (!latest.empty()) {
        const State &st = ui.state;
        std::string from;
        if (st.kind != Kind::None && !st.version.empty() && compare_versions(st.version, latest) < 0) from = st.version;
        auto list = notes_between(ui.releases, from, latest);
        text = (from.empty() ? L"Release notes for Chronophone " + widen(latest)
                             : L"Changes from " + widen(from) + L" to " + widen(latest) + (list.size() > 1 ? L", oldest first" : L"")) +
               L":\r\n\r\n" + notes_text(list);
    }
    if (text == ui.notes) return;
    ui.notes = text;
    HWND e = GetDlgItem(ui.dlg, IDC_NOTES);
    SetWindowTextW(e, text.c_str());
    SendMessageW(e, EM_SETSEL, 0, 0);
}

static void refresh(bool log)
{
    std::wstring folder = folder_text();
    ui.last_folder = folder;
    ui.state = read_state(folder);
    const State &st = ui.state;
    std::string latest = latest_version();
    std::wstring L = widen(latest), V = widen(st.version);
    bool folder_ok = !folder.empty() && st.game_ok;
    Primary p = Primary::Install;
    ui.downgrade = false;

    std::wstring where, what;
    if (folder.empty())
        where = GAME_TITLE L" was not found in your Steam libraries. Use Browse to select its folder, the one that holds " GAME_EXE L".";
    else if (!st.game_ok)
        where = L"This folder doesn't hold " GAME_EXE L". Use Browse to select the " GAME_TITLE L" folder.";
    else if (st.kind == Kind::None)
        where = L"Chronophone is not installed.";
    else if (st.kind == Kind::Managed) {
        where = L"Chronophone " + V + L" is installed";
        if (!st.missing.empty()) where += L", but some of its files are missing.";
        else if (!st.changed.empty()) where += L", but some of its files were changed after this installer placed them.";
        else where += L".";
    } else {
        where = V.empty() ? L"Chronophone is installed, copied in by hand; its version can't be read."
                          : L"Chronophone " + V + L" is installed, copied in by hand.";
        if (!st.record_problem.empty()) where += L" Its install record can't be read (" + st.record_problem + L"), so installing again replaces it.";
    }
    if (folder_ok && st.foreign_lime)
        where += L" The game folder holds a lime.dll that isn't Chronophone; installing keeps a copy of it and puts it back on uninstall.";

    if (ui.checking) what = L"Looking for the latest Chronophone release on GitHub...";
    else if (latest.empty()) {
        p = Primary::TryAgain;
        what = ui.local_mode ? ui.local_problem : ui.fetch.message;
    } else if (!folder_ok) {
        what.clear();
    } else if (st.kind == Kind::None) {
        what = L"Ready to install version " + L + L".";
    } else if (st.version.empty()) {
        p = Primary::Update;
        what = L"Version " + L + L" is available.";
    } else {
        int c = compare_versions(st.version, latest);
        if (c < 0) { p = Primary::Update; what = L"Update available: " + V + L" to " + L + L"."; }
        else if (c == 0) { p = Primary::Reinstall; what = (st.missing.empty() && st.changed.empty()) ? L"It is up to date." : L"Reinstall it to repair it."; }
        else { ui.downgrade = true; what = L"That is newer than the latest release, " + L + L"."; }
    }
    set_primary(p);
    set_status(what.empty() ? where : where + L" " + what, log);
    refresh_notes();
}

// ---------------------------------------------------------------- the release check

static unsigned __stdcall check_thread(void *)
{
    auto *r = new ReleaseList(fetch_releases());
    if (!PostMessageW(ui.dlg, WM_APP_CHECKED, 0, (LPARAM)r)) delete r;
    return 0;
}

static void run_then()
{
    std::wstring then = ui.then_arg;
    ui.then_arg.clear();
    if (then == L"install") PostMessageW(ui.dlg, WM_COMMAND, IDOK, 0);
    else if (then == L"uninstall") PostMessageW(ui.dlg, WM_COMMAND, IDC_UNINSTALL, 0);
}

static void start_check()
{
    if (ui.local_mode) {
        ui.local_problem.clear();
        if (package_from_file(ui.zip_arg, ui.local, &ui.local_problem))
            log_line(L"Using " + widen(ui.local.name) + L", Chronophone " + widen(ui.local.version) + L", from this computer instead of GitHub.");
        else
            log_line(ui.local_problem);
        refresh(true);
        run_then();
        return;
    }
    ui.checking = true;
    refresh(true);
    HANDLE t = (HANDLE)_beginthreadex(nullptr, 0, check_thread, nullptr, 0, nullptr);
    if (t) { CloseHandle(t); return; }
    ui.checking = false;
    ui.fetch.err = Err::Other;
    ui.fetch.message = L"Could not start looking for releases. Try again.";
    refresh(true);
}

static void on_checked(ReleaseList *r)
{
    ui.checking = false;
    ui.fetch = r->result;
    ui.releases = std::move(r->releases);
    delete r;
    ui.latest = latest_of(ui.releases);
    if (ui.fetch.ok() && !ui.latest) {
        ui.fetch.err = Err::NoRelease;
        ui.fetch.message = L"No Chronophone release with a zip file was found on GitHub. Try again later.";
    }
    if (ui.latest)
        log_line(L"Latest release on GitHub: Chronophone " + widen(ui.latest->version) + L" (" + widen(ui.latest->asset_name) + L", " +
                 size_text(ui.latest->asset_size) + L"), released " + widen(ui.latest->published) + L".");
    else
        log_line(ui.fetch.message);
    refresh(true);
    run_then();
}

// ---------------------------------------------------------------- operations

static bool is_elevated()
{
    HANDLE tok = nullptr;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &tok)) return false;
    TOKEN_ELEVATION e = {};
    DWORD n = 0;
    bool yes = GetTokenInformation(tok, TokenElevation, &e, sizeof e, &n) && e.TokenIsElevated;
    CloseHandle(tok);
    return yes;
}

static std::wstring quoted(std::wstring s)
{
    if (!s.empty() && s.back() == L'\\') s += L'\\';
    return L"\"" + s + L"\"";
}

static void offer_elevation(const std::wstring &why, const wchar_t *then)
{
    if (is_elevated()) {
        ask(why + L"\n\nThis installer is already running as administrator, so something else is in the way, perhaps an antivirus program.",
            MB_OK | MB_ICONERROR);
        return;
    }
    if (ask(why + L"\n\nRestart the installer as administrator and try again? Windows will ask you to confirm.", MB_YESNO | MB_ICONWARNING) != IDYES) {
        log_line(L"Not restarted as administrator.");
        return;
    }
    wchar_t exe[MAX_PATH * 2];
    GetModuleFileNameW(nullptr, exe, MAX_PATH * 2);
    std::wstring params = L"--game " + quoted(folder_text()) + L" --then " + then;
    if (ui.local_mode) params += L" --zip " + quoted(ui.zip_arg);
    SHELLEXECUTEINFOW sei = { sizeof sei };
    sei.fMask = SEE_MASK_NOASYNC;
    sei.hwnd = ui.dlg;
    sei.lpVerb = L"runas";
    sei.lpFile = exe;
    sei.lpParameters = params.c_str();
    sei.nShow = SW_SHOWNORMAL;
    if (ShellExecuteExW(&sei)) {
        EndDialog(ui.dlg, 0);
        return;
    }
    DWORD e = GetLastError();
    log_line(e == ERROR_CANCELLED ? L"Restarting as administrator was cancelled." : L"Could not restart as administrator: " + sys_error_text(e) + L".");
}

static unsigned __stdcall op_thread(void *p)
{
    Job *job = (Job *)p;
    auto *o = new Outcome;
    if (job->install) {
        Package pkg;
        if (job->from_github) {
            post_log(L"Downloading " + widen(job->rel.asset_name) + L" (" + size_text(job->rel.asset_size) + L")...");
            *o = download_release(job->rel, pkg.data);
            if (o->ok()) {
                pkg.version = job->rel.version;
                pkg.name = job->rel.asset_name;
                pkg.source = job->rel.asset_url;
                pkg.expected_sha256 = job->rel.asset_sha256;
                pkg.from_github = true;
            }
        } else {
            pkg = job->pkg;
        }
        if (o->ok()) *o = install_package(job->game, pkg, post_log);
    } else {
        *o = uninstall_mod(job->game, job->remove_data, post_log);
    }
    WPARAM w = (job->install ? 1 : 0) | (job->remove_data ? 2 : 0) | (job->data_only ? 4 : 0);
    delete job;
    if (!PostMessageW(ui.dlg, WM_APP_DONE, w, (LPARAM)o)) delete o;
    return 0;
}

static void start_job(Job *job, const std::wstring &doing)
{
    ui.busy = true;
    lock_controls(true);
    set_status(doing, true);
    HANDLE t = (HANDLE)_beginthreadex(nullptr, 0, op_thread, job, 0, nullptr);
    if (t) { CloseHandle(t); return; }
    delete job;
    ui.busy = false;
    lock_controls(false);
    refresh(true);
    ask(L"Could not start the work. Try again.", MB_OK | MB_ICONERROR);
}

static bool folder_ready(std::wstring &game)
{
    game = folder_text();
    if (!game.empty() && is_game_folder(game)) return true;
    ask(L"Select the " GAME_TITLE L" folder first: the folder that holds " GAME_EXE L". Type it in Game folder, or use Browse.",
        MB_OK | MB_ICONINFORMATION);
    focus_control(IDC_FOLDER);
    return false;
}

static void on_primary()
{
    if (ui.busy) return;
    if (ui.checking) {
        ask(L"Still looking for the latest release on GitHub. Try again in a moment.", MB_OK | MB_ICONINFORMATION);
        return;
    }
    refresh(false);
    if (ui.primary == Primary::TryAgain) {
        start_check();
        return;
    }
    std::wstring game;
    if (!folder_ready(game)) return;
    std::string latest = latest_version();
    if (latest.empty()) return;
    std::wstring verb = primary_verb(ui.primary), L = widen(latest), V = widen(ui.state.version);
    if (game_running()) {
        std::wstring m = game_running_message(verb);
        log_line(m);
        ask(m, MB_OK | MB_ICONWARNING);
        return;
    }
    Outcome w = check_writable(game);
    if (w.err == Err::AccessDenied) {
        log_line(w.message);
        offer_elevation(w.message, L"install");
        return;
    }
    std::wstring q;
    UINT flags = MB_YESNO | MB_ICONQUESTION;
    const State &st = ui.state;
    if (ui.downgrade) {
        q = L"The installed Chronophone " + V + L" is newer than the latest release, " + L + L". Replace it with " + L +
            L"?\n\nYour settings, marks and logs are kept.";
        flags = MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2;
    } else if (st.kind == Kind::None) {
        q = L"Install Chronophone " + L + L" into this folder?\n\n" + game +
            L"\n\nThis adds lime.dll, prism.dll and a Chronophone folder beside " GAME_EXE L". No game files are changed.";
    } else if (ui.primary == Primary::Update) {
        q = (V.empty() ? L"Update Chronophone to " + L : L"Update Chronophone from " + V + L" to " + L) +
            L"?\n\nThe changes are listed under What's new. Your settings, marks and logs are kept.";
    } else {
        q = L"Reinstall Chronophone " + L + L"? Its files are replaced with fresh copies from the release.\n\nYour settings, marks and logs are kept.";
    }
    if (ask(q, flags) != IDYES) {
        log_line(L"Cancelled.");
        return;
    }
    Job *job = new Job;
    job->install = true;
    job->game = game;
    if (ui.local_mode) job->pkg = ui.local;
    else { job->from_github = true; job->rel = *ui.latest; }
    std::wstring doing = (ui.primary == Primary::Update ? L"Updating Chronophone to " : L"Installing Chronophone ") + L + L"...";
    start_job(job, doing);
}

static void on_uninstall()
{
    if (ui.busy) return;
    std::wstring game;
    if (!folder_ready(game)) return;
    refresh(false);
    State st = ui.state;
    if (st.kind == Kind::None && st.user_data.empty()) {
        std::wstring m = L"Chronophone is not installed in this folder, so there is nothing to remove.";
        log_line(m);
        ask(m + L"\n\n" + game, MB_OK | MB_ICONINFORMATION);
        return;
    }
    if (game_running()) {
        std::wstring m = game_running_message(L"Uninstall");
        log_line(m);
        ask(m, MB_OK | MB_ICONWARNING);
        return;
    }
    Outcome w = check_writable(game);
    if (w.err == Err::AccessDenied) {
        log_line(w.message);
        offer_elevation(w.message, L"uninstall");
        return;
    }
    bool remove_data = false;
    if (st.kind == Kind::None) {
        if (ask(L"Chronophone is not installed in this folder, but its settings, marks or logs are still there. Remove them?",
                MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2) != IDYES) {
            log_line(L"Cancelled.");
            return;
        }
        remove_data = true;
    } else {
        if (ask(L"Remove Chronophone from this folder?\n\n" + game + L"\n\nThis deletes lime.dll, prism.dll and the Chronophone folder.",
                MB_YESNO | MB_ICONQUESTION) != IDYES) {
            log_line(L"Cancelled.");
            return;
        }
        if (!st.user_data.empty())
            remove_data = ask(L"Also remove your Chronophone settings, map marks and logs?\n\n"
                              L"They are Chronophone.ini, Chronophone_marks.txt and the Chronophone log files. "
                              L"Choose No to keep them for a later install.",
                              MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2) == IDYES;
    }
    Job *job = new Job;
    job->install = false;
    job->remove_data = remove_data;
    job->data_only = st.kind == Kind::None;
    job->game = game;
    start_job(job, job->data_only ? L"Removing the Chronophone settings, marks and logs..." : L"Removing Chronophone...");
}

static void on_done(WPARAM w, Outcome *o)
{
    bool install = (w & 1) != 0, removed_data = (w & 2) != 0, data_only = (w & 4) != 0;
    Outcome r = *o;
    delete o;
    ui.busy = false;
    lock_controls(false);
    refresh(false);
    if (r.ok()) {
        std::wstring m;
        if (install) {
            std::wstring V = widen(ui.state.version);
            m = L"Chronophone " + V + L" is installed.\n\nStart your screen reader, then start the game from Steam as usual. "
                L"You will hear \"Chronophone " + V + L"\" when the game starts.";
        } else if (data_only) {
            m = L"The Chronophone settings, marks and logs are removed.";
        } else if (removed_data) {
            m = L"Chronophone is removed, with its settings, marks and logs.";
        } else {
            m = L"Chronophone is removed.";
            if (!ui.state.user_data.empty()) m += L" Your settings, marks and logs are still in the game folder, for a later install.";
        }
        log_line(m.substr(0, m.find(L'\n')));
        set_status(ui.status, true);
        ask(m, MB_OK | MB_ICONINFORMATION);
    } else {
        log_line(r.message);
        set_status(ui.status, true);
        if (r.err == Err::AccessDenied) offer_elevation(r.message, install ? L"install" : L"uninstall");
        else ask(r.message, MB_OK | (r.err == Err::GameRunning ? MB_ICONWARNING : MB_ICONERROR));
    }
}

static void on_browse()
{
    if (ui.busy) return;
    IFileOpenDialog *fd = nullptr;
    if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&fd)))) return;
    DWORD opts = 0;
    fd->GetOptions(&opts);
    fd->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR);
    fd->SetTitle(L"Select the " GAME_TITLE L" folder, the one that holds " GAME_EXE);
    std::wstring cur = folder_text();
    if (!cur.empty() && is_dir(cur)) {
        IShellItem *it = nullptr;
        if (SUCCEEDED(SHCreateItemFromParsingName(cur.c_str(), nullptr, IID_PPV_ARGS(&it)))) { fd->SetFolder(it); it->Release(); }
    }
    std::wstring path;
    if (SUCCEEDED(fd->Show(ui.dlg))) {
        IShellItem *it = nullptr;
        if (SUCCEEDED(fd->GetResult(&it))) {
            PWSTR p = nullptr;
            if (SUCCEEDED(it->GetDisplayName(SIGDN_FILESYSPATH, &p))) { path = p; CoTaskMemFree(p); }
            it->Release();
        }
    }
    fd->Release();
    if (path.empty()) return;
    if (!is_game_folder(path) && is_game_folder(join_w(path, GAME_DIR_DEFAULT))) path = join_w(path, GAME_DIR_DEFAULT);
    SetDlgItemTextW(ui.dlg, IDC_FOLDER, path.c_str());
    log_line(L"Game folder: " + path);
    refresh(true);
    if (!is_game_folder(path)) {
        ask(L"That folder doesn't hold " GAME_EXE L". Select the " GAME_TITLE L" folder, the one that holds " GAME_EXE L".", MB_OK | MB_ICONWARNING);
        return;
    }
    focus_control(IDOK);   // the primary button says what can be done here
}

static void on_close()
{
    if (ui.busy) {
        ask(L"Please wait until the installer has finished.", MB_OK | MB_ICONINFORMATION);
        return;
    }
    EndDialog(ui.dlg, 0);
}

// ---------------------------------------------------------------- the dialog

// The read-only boxes don't select all their text when tabbed into: a screen reader would read it all out.
static LRESULT CALLBACK no_select_all(HWND h, UINT m, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR)
{
    if (m == WM_GETDLGCODE) return DefSubclassProc(h, m, w, l) & ~DLGC_HASSETSEL;
    return DefSubclassProc(h, m, w, l);
}

static void on_init(HWND dlg)
{
    ui.dlg = dlg;
    if (FAILED(CoCreateInstance(CLSID_AccPropServices, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&ui.acc)))) ui.acc = nullptr;
    ui.bar = CreateWindowExW(0, STATUSCLASSNAMEW, L"", WS_CHILD | WS_VISIBLE, 0, 0, 0, 0, dlg, (HMENU)(INT_PTR)IDC_STATUSBAR, ui.inst, nullptr);
    for (int id : { IDC_NOTES, IDC_LOG }) {
        HWND e = GetDlgItem(dlg, id);
        SetWindowSubclass(e, no_select_all, 1, 0);
        SendMessageW(e, EM_SETLIMITTEXT, 0, 0);
    }
    describe(IDC_UNINSTALL, L"Removes lime.dll, prism.dll and the Chronophone folder. You will be asked whether to keep your settings, marks and logs.");
    HICON icon = LoadIconW(nullptr, IDI_APPLICATION);
    SendMessageW(dlg, WM_SETICON, ICON_BIG, (LPARAM)icon);
    SendMessageW(dlg, WM_SETICON, ICON_SMALL, (LPARAM)icon);

    log_line(L"Chronophone Installer " INSTALLER_VERSION ".");
    std::wstring folder;
    if (!ui.game_arg.empty()) {
        folder = normalize_dir(ui.game_arg);
        log_line(L"Game folder, from the command line: " + folder);
    } else {
        std::vector<std::wstring> checked;
        folder = detect_game(&checked);
        if (!folder.empty()) log_line(L"Found " GAME_TITLE L" at " + folder);
        else {
            log_line(GAME_TITLE L" was not found. Looked in:");
            for (auto &c : checked) log_line(L"  " + c);
        }
    }
    SetDlgItemTextW(dlg, IDC_FOLDER, folder.c_str());
    ui.last_folder = folder;
    ui.local_mode = !ui.zip_arg.empty();
    start_check();
    focus_control(!folder.empty() && is_game_folder(folder) ? IDOK : IDC_FOLDER);
}

static INT_PTR CALLBACK dlg_proc(HWND dlg, UINT msg, WPARAM w, LPARAM l)
{
    switch (msg) {
    case WM_INITDIALOG:
        on_init(dlg);
        return FALSE;   // focus is set
    case WM_COMMAND:
        switch (LOWORD(w)) {
        case IDOK: on_primary(); return TRUE;
        case IDC_UNINSTALL: on_uninstall(); return TRUE;
        case IDC_BROWSE: on_browse(); return TRUE;
        case IDCANCEL: on_close(); return TRUE;
        case IDC_FOLDER:
            if (HIWORD(w) == EN_KILLFOCUS && !ui.busy && folder_text() != ui.last_folder) {
                log_line(L"Game folder: " + folder_text());
                refresh(true);
            }
            return TRUE;
        }
        break;
    case WM_SIZE:
        if (ui.bar) SendMessageW(ui.bar, WM_SIZE, 0, 0);
        break;
    case WM_APP_LOG: {
        auto *s = (std::wstring *)l;
        log_line(*s);
        delete s;
        return TRUE;
    }
    case WM_APP_CHECKED:
        on_checked((ReleaseList *)l);
        return TRUE;
    case WM_APP_DONE:
        on_done(w, (Outcome *)l);
        return TRUE;
    }
    return FALSE;
}

int run_gui(HINSTANCE inst, const std::wstring &game_arg, const std::wstring &zip_arg, const std::wstring &then_arg)
{
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    INITCOMMONCONTROLSEX icc = { sizeof icc, ICC_BAR_CLASSES | ICC_STANDARD_CLASSES };
    InitCommonControlsEx(&icc);
    ui.inst = inst;
    ui.game_arg = game_arg;
    ui.zip_arg = zip_arg;
    ui.then_arg = then_arg;
    DialogBoxParamW(inst, MAKEINTRESOURCEW(IDD_MAIN), nullptr, dlg_proc, 0);
    if (ui.acc) ui.acc->Release();
    CoUninitialize();
    return 0;
}
