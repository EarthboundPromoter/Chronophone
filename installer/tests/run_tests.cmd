@echo off
rem Runs the installer's offline self-test. It works only in fake game folders it makes under the work folder:
rem <work folder>\selftest\<case>\Time Break Chronicles, each with a dummy TimeBreak.exe. Never a real game folder.
rem   tests\run_tests.cmd <work folder> [<a real release zip, for example Chronophone-0.9.6.zip>]
rem The report is <work folder>\selftest-report.txt; it is also printed here. Exit code 0 means everything passed.
setlocal
cd /d "%~dp0.."
if "%~1"=="" (echo Usage: tests\run_tests.cmd ^<work folder^> [^<release zip^>] & exit /b 2)
if not exist "%~1" mkdir "%~1"
if "%~2"=="" (
  start "" /wait build\ChronophoneInstaller.exe --selftest "%~1"
) else (
  start "" /wait build\ChronophoneInstaller.exe --selftest "%~1" --zip "%~2"
)
set RC=%errorlevel%
if "%RC%"=="0" (echo Self-test passed. Report: %~1\selftest-report.txt) else (echo Self-test FAILED. Report: %~1\selftest-report.txt)
exit /b %RC%
