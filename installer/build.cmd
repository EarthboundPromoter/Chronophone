@echo off
rem Builds the Chronophone installer: installer\build\ChronophoneInstaller.exe, one x64 program with the static
rem runtime and nothing beside it. Needs Visual Studio 2022 or its Build Tools, with the C++ desktop workload.
rem   build.cmd          builds it
rem   build.cmd test     builds it, then runs the offline self-test in build\selftest (tests\run_tests.cmd)
rem It also builds build\a11y_check.exe, the screen-reader check of the window (tests\a11y_check.cpp; not shipped).
setlocal
where cl >nul 2>nul || call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
where cl >nul 2>nul || call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
where cl >nul 2>nul || (echo The Visual Studio C++ compiler was not found. & exit /b 1)
cd /d "%~dp0"
if not exist build\obj mkdir build\obj
set DEFS=/D_CRT_SECURE_NO_WARNINGS /DMINIZ_NO_STDIO /DMINIZ_NO_ZLIB_COMPATIBLE_NAMES
pushd src
rc /nologo /fo ..\build\obj\app.res app.rc || (popd & exit /b 1)
popd
cl /nologo /O1 /MT /W3 /c %DEFS% third_party\miniz\miniz.c /Fo:build\obj\miniz.obj || exit /b 1
cl /nologo /O1 /MT /W3 /EHsc /std:c++17 /DUNICODE /D_UNICODE %DEFS% ^
  src\main.cpp src\gui.cpp src\util.cpp src\json.cpp src\detect.cpp src\github.cpp src\install.cpp src\tests.cpp ^
  build\obj\miniz.obj build\obj\app.res /Fo:build\obj\ /Fe:build\ChronophoneInstaller.exe ^
  /link /SUBSYSTEM:WINDOWS /MANIFEST:NO kernel32.lib user32.lib gdi32.lib comctl32.lib shell32.lib ole32.lib oleacc.lib ^
  advapi32.lib winhttp.lib bcrypt.lib version.lib uuid.lib || exit /b 1
echo built build\ChronophoneInstaller.exe
rem The screen-reader check of the window (tests\a11y_check.cpp): a console program for testing, never shipped.
cl /nologo /O1 /MT /W3 /EHsc /DUNICODE /D_UNICODE tests\a11y_check.cpp /Fo:build\obj\ /Fe:build\a11y_check.exe ^
  /link /SUBSYSTEM:CONSOLE ole32.lib oleaut32.lib oleacc.lib user32.lib advapi32.lib uuid.lib || exit /b 1
if /i "%~1"=="test" call tests\run_tests.cmd "%~dp0build\selftest"
