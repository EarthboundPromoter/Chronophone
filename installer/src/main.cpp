// Chronophone Installer: installs, updates and uninstalls Chronophone in the Time Break Chronicles folder.
//
//   ChronophoneInstaller.exe                        the window
//   ChronophoneInstaller.exe --game "<folder>"      the window, on that game folder instead of the one Steam lists
//   ChronophoneInstaller.exe --zip "<file>"         the window, installing that zip instead of the latest release
//   ChronophoneInstaller.exe --selftest "<dir>" [--zip "<release zip>"]
//                                                   offline tests in fake game folders under <dir>; report in <dir>
//   ChronophoneInstaller.exe --livetest "<dir>"     the latest GitHub release, installed into fake game folders under <dir>
//
// (--then install|uninstall is passed by the installer to itself when it restarts as administrator.)
#include "app.h"
#include <shellapi.h>

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE, PWSTR, int)
{
    int argc = 0;
    LPWSTR *argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    std::wstring game, zip, then, selftest, livetest;
    for (int i = 1; argv && i < argc; i++) {
        std::wstring a = argv[i];
        std::wstring next = i + 1 < argc ? argv[i + 1] : L"";
        if (a == L"--game") { game = next; i++; }
        else if (a == L"--zip") { zip = next; i++; }
        else if (a == L"--then") { then = next; i++; }
        else if (a == L"--selftest") { selftest = next.empty() ? L"." : next; i++; }
        else if (a == L"--livetest") { livetest = next.empty() ? L"." : next; i++; }
    }
    if (argv) LocalFree(argv);
    if (!selftest.empty()) return run_selftest(selftest, zip);
    if (!livetest.empty()) return run_livetest(livetest);
    return run_gui(inst, game, zip, then);
}
