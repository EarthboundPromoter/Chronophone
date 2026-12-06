// A screen-reader check of the installer window, without a screen reader. It starts the installer on a fake game
// folder it makes, reads every control the two ways screen readers do (MSAA, which NVDA and JAWS use for these
// controls, and UI Automation), walks the tab order, then drives an install and an uninstall through the window:
// keys are posted to the window, and each message box is read out and answered.
//
//   a11y_check.exe <ChronophoneInstaller.exe> <work folder> <release zip>
//
// The fake folder is <work folder>\Time Break Chronicles with a dummy TimeBreak.exe. The installer is started with
// --game and --zip, so it touches nothing else and doesn't go online. Exit code 0 when every check passed.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <oleacc.h>
#include <uiautomation.h>
#include <aclapi.h>
#include <cstdio>
#include <string>
#include <vector>

static int fails = 0;
static DWORD pid = 0;

static void out(const std::wstring &s)
{
    std::string u(WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0, nullptr, nullptr), '\0');
    WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), &u[0], (int)u.size(), nullptr, nullptr);
    printf("%s\n", u.c_str());
    fflush(stdout);
}

static void check(bool ok, const std::wstring &what)
{
    if (!ok) fails++;
    out(std::wstring(ok ? L"  pass  " : L"  FAIL  ") + what);
}

static std::wstring flat(std::wstring s)
{
    for (auto &c : s) if (c == L'\r' || c == L'\n') c = L' ';
    return s;
}

// WM_GETTEXT, not GetWindowText: across processes GetWindowText doesn't ask an edit box for its text.
static std::wstring text_of(HWND h)
{
    DWORD_PTR n = 0;
    if (!SendMessageTimeoutW(h, WM_GETTEXTLENGTH, 0, 0, SMTO_ABORTIFHUNG, 3000, &n)) return L"";
    std::wstring s(n + 1, L'\0');
    DWORD_PTR got = 0;
    SendMessageTimeoutW(h, WM_GETTEXT, n + 1, (LPARAM)&s[0], SMTO_ABORTIFHUNG, 3000, &got);
    s.resize(got);
    return s;
}

static void remove_tree(const std::wstring &dir)
{
    WIN32_FIND_DATAW fd;
    HANDLE h = FindFirstFileW((dir + L"\\*").c_str(), &fd);
    if (h != INVALID_HANDLE_VALUE) {
        do {
            std::wstring n = fd.cFileName;
            if (n == L"." || n == L"..") continue;
            std::wstring p = dir + L"\\" + n;
            if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) remove_tree(p);
            else { SetFileAttributesW(p.c_str(), FILE_ATTRIBUTE_NORMAL); DeleteFileW(p.c_str()); }
        } while (FindNextFileW(h, &fd));
        FindClose(h);
    }
    RemoveDirectoryW(dir.c_str());
}

struct Find { HWND owner, exclude, found; };
static BOOL CALLBACK find_proc(HWND h, LPARAM l)
{
    Find *f = (Find *)l;
    DWORD p = 0;
    GetWindowThreadProcessId(h, &p);
    if (p != pid || h == f->exclude || !IsWindowVisible(h)) return TRUE;
    wchar_t cls[32];
    GetClassNameW(h, cls, 32);
    if (wcscmp(cls, L"#32770") != 0) return TRUE;
    if (f->owner && GetWindow(h, GW_OWNER) != f->owner) return TRUE;
    f->found = h;
    return FALSE;
}

static HWND wait_window(HWND owner, HWND exclude, int ms)
{
    for (int t = 0; t < ms; t += 50) {
        Find f = { owner, exclude, nullptr };
        EnumWindows(find_proc, (LPARAM)&f);
        if (f.found) { Sleep(150); return f.found; }
        Sleep(50);
    }
    return nullptr;
}

struct Acc { std::wstring name, role, desc; long state = 0; };
static Acc msaa(HWND h)
{
    Acc a;
    IAccessible *acc = nullptr;
    if (FAILED(AccessibleObjectFromWindow(h, OBJID_CLIENT, IID_IAccessible, (void **)&acc)) || !acc) return a;
    VARIANT self;
    self.vt = VT_I4;
    self.lVal = CHILDID_SELF;
    BSTR b = nullptr;
    if (SUCCEEDED(acc->get_accName(self, &b)) && b) { a.name = b; SysFreeString(b); b = nullptr; }
    VARIANT v;
    VariantInit(&v);
    if (SUCCEEDED(acc->get_accRole(self, &v)) && v.vt == VT_I4) { wchar_t r[64]; GetRoleTextW(v.lVal, r, 64); a.role = r; }
    if (SUCCEEDED(acc->get_accDescription(self, &b)) && b) { a.desc = b; SysFreeString(b); b = nullptr; }
    VariantInit(&v);
    if (SUCCEEDED(acc->get_accState(self, &v)) && v.vt == VT_I4) a.state = v.lVal;
    acc->Release();
    return a;
}

static IUIAutomation *uia = nullptr;
struct Uia { std::wstring name, type, help; bool focusable = false; };
static Uia ui_of(HWND h)
{
    Uia u;
    IUIAutomationElement *e = nullptr;
    if (!uia || FAILED(uia->ElementFromHandle(h, &e)) || !e) return u;
    BSTR b = nullptr;
    if (SUCCEEDED(e->get_CurrentName(&b)) && b) { u.name = b; SysFreeString(b); b = nullptr; }
    if (SUCCEEDED(e->get_CurrentLocalizedControlType(&b)) && b) { u.type = b; SysFreeString(b); b = nullptr; }
    if (SUCCEEDED(e->get_CurrentHelpText(&b)) && b) { u.help = b; SysFreeString(b); b = nullptr; }
    VARIANT v;
    VariantInit(&v);
    if (u.help.empty() && SUCCEEDED(e->GetCurrentPropertyValue(UIA_FullDescriptionPropertyId, &v)) && v.vt == VT_BSTR && v.bstrVal) u.help = v.bstrVal;
    VariantClear(&v);
    BOOL f = FALSE;
    if (SUCCEEDED(e->get_CurrentIsKeyboardFocusable(&f))) u.focusable = f != 0;
    e->Release();
    return u;
}

static HWND focus_of(HWND dlg)
{
    GUITHREADINFO gti = { sizeof gti };
    GetGUIThreadInfo(GetWindowThreadProcessId(dlg, nullptr), &gti);
    return gti.hwndFocus;
}

static void press(HWND target, UINT vk)
{
    UINT scan = MapVirtualKeyW(vk, MAPVK_VK_TO_VSC);
    PostMessageW(target, WM_KEYDOWN, vk, 1 | (scan << 16));
    PostMessageW(target, WM_KEYUP, vk, 1 | (scan << 16) | (1u << 30) | (1u << 31));
}

// Waits for a message box, prints what a screen reader would read, answers it, waits for it to close.
static std::wstring answer(HWND dlg, int button, const wchar_t *expect)
{
    HWND box = wait_window(dlg, dlg, 20000);
    if (!box) { check(false, std::wstring(L"a message box appeared (expected: ") + expect + L")"); return L""; }
    std::wstring text = text_of(GetDlgItem(box, 0xFFFF));
    Acc a = msaa(box);
    out(L"    message box \"" + text_of(box) + L"\" (" + a.role + L"): " + flat(text));
    check(text.find(expect) != std::wstring::npos, std::wstring(L"it says \"") + expect + L"\"");
    HWND b = GetDlgItem(box, button);
    if (!b && button == IDOK) { button = IDCANCEL; b = GetDlgItem(box, IDCANCEL); }   // an OK-only box gives its button the id 2
    Acc ba = msaa(b);
    out(L"    answering with [" + std::to_wstring(button) + L"] \"" + ba.name + L"\" (" + ba.role + L")");
    PostMessageW(box, WM_COMMAND, MAKEWPARAM(button, BN_CLICKED), (LPARAM)b);
    for (int t = 0; t < 5000 && IsWindow(box); t += 50) Sleep(50);
    check(!IsWindow(box), L"the message box closed");
    Sleep(200);
    return text;
}

static bool exists(const std::wstring &p) { return GetFileAttributesW(p.c_str()) != INVALID_FILE_ATTRIBUTES; }

// Denies (or stops denying) this user writes in the fake game folder, to reach the offer to restart as administrator.
static bool deny_writes(const std::wstring &dir, bool on)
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
        ACL_SIZE_INFORMATION info = {};
        ok = old && GetAclInformation(old, &info, sizeof info, AclSizeInformation);
        for (int i = (int)info.AceCount - 1; ok && i >= 0; i--) {
            ACE_HEADER *h = nullptr;
            if (!GetAce(old, i, (void **)&h)) continue;
            if (h->AceType == ACCESS_DENIED_ACE_TYPE && !(h->AceFlags & INHERITED_ACE) && EqualSid(sid, &((ACCESS_DENIED_ACE *)h)->SidStart)) DeleteAce(old, i);
        }
        ok = ok && SetNamedSecurityInfoW((LPWSTR)dir.c_str(), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nullptr, nullptr, old, nullptr) == ERROR_SUCCESS;
    }
    if (sd) LocalFree(sd);
    return ok;
}

int wmain(int argc, wchar_t **argv)
{
    if (argc < 4) { out(L"usage: a11y_check.exe <ChronophoneInstaller.exe> <work folder> <release zip | online>"); return 2; }
    std::wstring exe = argv[1], work = argv[2], zip = argv[3];
    std::wstring game = work + L"\\Time Break Chronicles";
    CreateDirectoryW(work.c_str(), nullptr);
    bool online = zip == L"online";
    // the fake folder is emptied first, so refuse anything that looks like a real game: only the 5-byte dummy
    // TimeBreak.exe this check writes is accepted, and no engine or Steam files
    WIN32_FILE_ATTRIBUTE_DATA fa;
    bool real_exe = GetFileAttributesExW((game + L"\\TimeBreak.exe").c_str(), GetFileExInfoStandard, &fa) && (fa.nFileSizeHigh || fa.nFileSizeLow != 5);
    if (real_exe || exists(game + L"\\lime.ndll") || exists(game + L"\\steam_api64.dll") || exists(game + L"\\steam_api.dll")) {
        out(L"Refused: " + game + L" looks like a real game folder. Give the check an empty work folder.");
        return 2;
    }
    // online: the folder is used as it is (a copy put in by hand, say), the installer asks GitHub, nothing is pressed
    if (!online) remove_tree(game);
    CreateDirectoryW(game.c_str(), nullptr);
    HANDLE f = CreateFileW((game + L"\\TimeBreak.exe").c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr);
    DWORD n = 0;
    WriteFile(f, "dummy", 5, &n, nullptr);
    CloseHandle(f);
    f = CreateFileW((game + L"\\Chronophone.ini").c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr);
    WriteFile(f, "key_repeat = z\r\n", 16, &n, nullptr);
    CloseHandle(f);

    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    CoCreateInstance(CLSID_CUIAutomation, nullptr, CLSCTX_INPROC_SERVER, IID_IUIAutomation, (void **)&uia);

    std::wstring cmd = L"\"" + exe + L"\" --game \"" + game + L"\"" + (online ? L"" : L" --zip \"" + zip + L"\"");
    STARTUPINFOW si = { sizeof si };
    PROCESS_INFORMATION pi = {};
    if (!CreateProcessW(exe.c_str(), &cmd[0], nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi)) { out(L"could not start the installer"); return 2; }
    pid = pi.dwProcessId;
    WaitForInputIdle(pi.hProcess, 10000);
    HWND dlg = wait_window(nullptr, nullptr, 15000);
    if (!dlg) { out(L"the installer window did not appear"); TerminateProcess(pi.hProcess, 1); return 2; }
    Sleep(500);
    if (online) {
        HWND btn = GetDlgItem(dlg, IDOK);
        out(L"On opening: status \"" + text_of(GetDlgItem(dlg, 1001)) + L"\"; primary \"" + msaa(btn).name + L"\", description \"" + msaa(btn).desc + L"\"");
        int waited = 0;
        while (waited < 30000 && text_of(GetDlgItem(dlg, 1001)).find(L"Looking for") != std::wstring::npos) { Sleep(100); waited += 100; }
        Sleep(300);
        HWND fo = focus_of(dlg);
        out(L"After the GitHub check (" + std::to_wstring(waited) + L" ms): focus [" + std::to_wstring(GetDlgCtrlID(fo)) + L"] \"" + msaa(fo).name +
            L"\", description \"" + msaa(fo).desc + L"\"");
        out(L"Status bar: \"" + text_of(GetDlgItem(dlg, 1010)) + L"\"");
        out(L"Activity:");
        out(text_of(GetDlgItem(dlg, 1008)));
        out(L"What's new:");
        out(text_of(GetDlgItem(dlg, 1006)));
        check(text_of(GetDlgItem(dlg, 1001)).find(L"Looking for") == std::wstring::npos, L"the check finished");
        PostMessageW(dlg, WM_COMMAND, MAKEWPARAM(IDCANCEL, BN_CLICKED), 0);
        check(WaitForSingleObject(pi.hProcess, 5000) == WAIT_OBJECT_0, L"Close closes the window");
        if (WaitForSingleObject(pi.hProcess, 0) != WAIT_OBJECT_0) TerminateProcess(pi.hProcess, 1);
        return fails ? 1 : 0;
    }

    out(L"Window: \"" + text_of(dlg) + L"\", MSAA role " + msaa(dlg).role + L", UIA type " + ui_of(dlg).type);
    out(L"");
    out(L"Controls, in window order (MSAA name | role | description; UIA name | type | focusable):");
    std::vector<HWND> kids;
    for (HWND c = GetWindow(dlg, GW_CHILD); c; c = GetWindow(c, GW_HWNDNEXT)) kids.push_back(c);
    for (HWND c : kids) {
        Acc a = msaa(c);
        Uia u = ui_of(c);
        wchar_t cls[64];
        GetClassNameW(c, cls, 64);
        LONG st = GetWindowLongW(c, GWL_STYLE);
        out(L"  [" + std::to_wstring(GetDlgCtrlID(c)) + L"] " + cls + ((st & WS_TABSTOP) ? L", tab stop" : L"") + ((st & WS_DISABLED) ? L", disabled" : L""));
        out(L"      MSAA: \"" + flat(a.name) + L"\" | " + a.role + (a.desc.empty() ? L"" : L" | \"" + flat(a.desc) + L"\""));
        out(L"      UIA:  \"" + flat(u.name) + L"\" | " + u.type + (u.focusable ? L" | focusable" : L"") + (u.help.empty() ? L"" : L" | help \"" + flat(u.help) + L"\""));
        if ((st & WS_TABSTOP) && !(st & WS_DISABLED)) check(!a.name.empty() && !u.name.empty(), L"this tab stop has a name for screen readers");
    }
    struct Expect { int id; const wchar_t *name; const wchar_t *role; };
    const Expect expect[] = {
        { 1003, L"Game folder:", L"editable text" }, { 1004, L"Browse...", L"push button" }, { 1006, L"What's new:", L"editable text" },
        { 1008, L"Activity:", L"editable text" }, { 1009, L"Uninstall", L"push button" }, { 2, L"Close", L"push button" },
    };
    for (auto &e : expect) {
        Acc a = msaa(GetDlgItem(dlg, e.id));
        check(a.name == e.name && a.role == e.role, L"control " + std::to_wstring(e.id) + L" reads as \"" + e.name + L"\", " + e.role + L" (got \"" + a.name + L"\", " + a.role + L")");
    }
    Acc primary = msaa(GetDlgItem(dlg, IDOK));
    check(primary.role == L"push button" && !primary.name.empty(), L"the primary button reads as \"" + primary.name + L"\", push button");
    check(!primary.desc.empty(), L"its description carries the status: \"" + primary.desc + L"\"");
    Acc status = msaa(GetDlgItem(dlg, 1001));
    check(status.name == primary.desc, L"the status line says the same: \"" + status.name + L"\"");
    HWND bar = GetDlgItem(dlg, 1010);
    check(bar && msaa(bar).role == L"status bar", L"there is a status bar for NVDA+End: \"" + (bar ? text_of(bar) : L"") + L"\"");
    Acc notes = msaa(GetDlgItem(dlg, 1006)), log = msaa(GetDlgItem(dlg, 1008));
    check((notes.state & STATE_SYSTEM_READONLY) && (log.state & STATE_SYSTEM_READONLY), L"What's new and Activity are read-only");

    out(L"");
    HWND focus = focus_of(dlg);
    out(L"Focus on opening: [" + std::to_wstring(GetDlgCtrlID(focus)) + L"] \"" + msaa(focus).name + L"\"");
    check(GetDlgCtrlID(focus) == IDOK, L"focus starts on the primary button when the game folder is known");
    LRESULT def = SendMessageW(dlg, DM_GETDEFID, 0, 0);
    check(HIWORD(def) == DC_HASDEFID && LOWORD(def) == IDOK, L"the primary button is the default button (Enter)");
    out(L"Tab order from the first tab stop:");
    HWND first = GetNextDlgTabItem(dlg, nullptr, FALSE);
    std::wstring order;
    HWND h = first;
    for (int i = 0; i < 20 && h; i++) {
        order += L"[" + std::to_wstring(GetDlgCtrlID(h)) + L"] " + msaa(h).name + L"; ";
        h = GetNextDlgTabItem(dlg, h, FALSE);
        if (h == first) break;
    }
    out(L"    " + order);
    check(order == L"[1003] Game folder:; [1004] Browse...; [1006] What's new:; [1008] Activity:; [1] " + primary.name + L"; [1009] Uninstall; [2] Close; ",
          L"the tab order follows the page: folder, Browse, What's new, Activity, primary, Uninstall, Close");

    out(L"");
    out(L"Activity so far:");
    out(L"    " + flat(text_of(GetDlgItem(dlg, 1008))));
    out(L"What's new:");
    out(L"    " + flat(text_of(GetDlgItem(dlg, 1006))));

    out(L"");
    out(L"Enter in the read-only What's new box reaches the default button (answered No):");
    PostMessageW(dlg, WM_NEXTDLGCTL, (WPARAM)GetDlgItem(dlg, 1006), TRUE);
    Sleep(300);
    focus = focus_of(dlg);
    DWORD s0 = 0, s1 = 0;
    SendMessageW(GetDlgItem(dlg, 1006), EM_GETSEL, (WPARAM)&s0, (LPARAM)&s1);
    check(GetDlgCtrlID(focus) == 1006 && s0 == s1, L"tabbing into it doesn't select all its text (selection " + std::to_wstring(s0) + L" to " + std::to_wstring(s1) + L")");
    press(GetDlgItem(dlg, 1006), VK_RETURN);
    answer(dlg, IDNO, L"Install Chronophone");
    check(!exists(game + L"\\lime.dll"), L"answering No installs nothing");

    out(L"");
    out(L"Install, started with Enter in the Game folder box:");
    PostMessageW(dlg, WM_NEXTDLGCTL, (WPARAM)GetDlgItem(dlg, 1003), TRUE);
    Sleep(300);
    press(GetDlgItem(dlg, 1003), VK_RETURN);
    answer(dlg, IDYES, L"Install Chronophone");
    answer(dlg, IDOK, L"is installed");
    check(exists(game + L"\\lime.dll") && exists(game + L"\\prism.dll") && exists(game + L"\\Chronophone\\install.json"), L"lime.dll, prism.dll and the record are in the fake folder");
    focus = focus_of(dlg);
    primary = msaa(GetDlgItem(dlg, IDOK));
    out(L"    focus after: [" + std::to_wstring(GetDlgCtrlID(focus)) + L"] \"" + msaa(focus).name + L"\"; primary now \"" + primary.name + L"\": \"" + primary.desc + L"\"");
    check(primary.name == L"Reinstall" && primary.desc.find(L"up to date") != std::wstring::npos, L"the primary button now reads Reinstall, and its description says up to date");

    out(L"");
    out(L"Uninstall, keeping the settings:");
    PostMessageW(dlg, WM_COMMAND, MAKEWPARAM(1009, BN_CLICKED), (LPARAM)GetDlgItem(dlg, 1009));
    answer(dlg, IDYES, L"Remove Chronophone from this folder?");
    answer(dlg, IDNO, L"Also remove your Chronophone settings");
    answer(dlg, IDOK, L"Chronophone is removed.");
    check(!exists(game + L"\\lime.dll") && !exists(game + L"\\Chronophone") && exists(game + L"\\Chronophone.ini"), L"the mod is gone and Chronophone.ini is kept");
    out(L"    status now: \"" + text_of(GetDlgItem(dlg, 1001)) + L"\"");

    out(L"");
    out(L"Uninstall again, with nothing installed:");
    PostMessageW(dlg, WM_COMMAND, MAKEWPARAM(1009, BN_CLICKED), (LPARAM)GetDlgItem(dlg, 1009));
    answer(dlg, IDNO, L"its settings, marks or logs are still there");
    check(exists(game + L"\\Chronophone.ini"), L"answering No keeps Chronophone.ini");

    out(L"");
    out(L"Install when Windows refuses writes to the game folder:");
    if (deny_writes(game, true)) {
        PostMessageW(dlg, WM_COMMAND, MAKEWPARAM(IDOK, BN_CLICKED), (LPARAM)GetDlgItem(dlg, IDOK));
        HWND box = wait_window(dlg, dlg, 20000);
        std::wstring text = box ? text_of(GetDlgItem(box, 0xFFFF)) : L"";
        out(L"    message box: " + flat(text));
        bool offer = text.find(L"Restart the installer as administrator and try again?") != std::wstring::npos;
        bool already = text.find(L"already running as administrator") != std::wstring::npos;
        check(text.find(L"Windows did not allow this installer to write to the game folder") != std::wstring::npos && (offer || already),
              offer ? L"it offers to restart as administrator (answered No, so no UAC prompt)" : L"it says the installer is already running as administrator");
        if (box) {
            int b = offer ? IDNO : (GetDlgItem(box, IDOK) ? IDOK : IDCANCEL);
            PostMessageW(box, WM_COMMAND, MAKEWPARAM(b, BN_CLICKED), (LPARAM)GetDlgItem(box, b));
            for (int t = 0; t < 5000 && IsWindow(box); t += 50) Sleep(50);
        }
        check(deny_writes(game, false), L"writes allowed again");
        check(!exists(game + L"\\lime.dll"), L"nothing was installed");
    } else {
        check(false, L"could not deny writes on the fake folder");
    }

    out(L"");
    out(L"Activity at the end:");
    out(L"    " + flat(text_of(GetDlgItem(dlg, 1008))));

    PostMessageW(dlg, WM_COMMAND, MAKEWPARAM(IDCANCEL, BN_CLICKED), 0);
    check(WaitForSingleObject(pi.hProcess, 5000) == WAIT_OBJECT_0, L"Close closes the window");
    if (WaitForSingleObject(pi.hProcess, 0) != WAIT_OBJECT_0) TerminateProcess(pi.hProcess, 1);
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
    if (uia) uia->Release();
    out(L"");
    out(fails ? L"Some checks FAILED." : L"Every check passed.");
    return fails ? 1 : 0;
}
