@echo off
rem Builds Chronophone: build\release\lime.dll (MSVC x64, static runtime), with prism.dll copied beside it.
rem Needs Python 3 and Visual Studio 2022 or its Build Tools, with the C++ desktop workload.
setlocal
where cl >nul 2>nul || call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
where cl >nul 2>nul || call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>nul
where cl >nul 2>nul || (echo The Visual Studio C++ compiler was not found. & exit /b 1)
cd /d "%~dp0"
python -I tools\gen_exports.py || exit /b 1
python -I tools\embed_readers.py || exit /b 1
if not exist build\release\obj mkdir build\release\obj
cl /nologo /O1 /EHa /MT /LD /W3 /D_CRT_SECURE_NO_WARNINGS /Ithird_party\prism\include /Ithird_party\minhook\include ^
  src\main.cpp src\log.cpp src\settings.cpp src\speech.cpp src\hx.cpp src\names.cpp src\hooks.cpp src\keys.cpp src\compose.cpp src\pump.cpp src\jstore.cpp src\jattach.cpp src\jinputs.cpp src\jcapture.cpp src\jreads.cpp src\jstrikes.cpp src\jskip.cpp src\jsync.cpp src\jstates.cpp src\jwords.cpp src\jdeliver.cpp src\jdeliver_game.cpp src\jcompose.cpp src\jcompose_game.cpp src\update.cpp src\settings_menu.cpp src\describe.cpp build\readers_inc.cpp ^
  third_party\minhook\src\buffer.c third_party\minhook\src\hook.c third_party\minhook\src\trampoline.c third_party\minhook\src\hde\hde64.c ^
  /Fo:build\release\obj\ /Fe:build\release\lime.dll /link kernel32.lib || exit /b 1
copy /y third_party\prism\windows-x64\prism.dll build\release\prism.dll >nul
copy /y data\Chronophone_descriptions.txt build\release\Chronophone_descriptions.txt >nul || exit /b 1
echo built build\release\lime.dll
