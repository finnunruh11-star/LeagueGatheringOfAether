@echo off
rem Keep CRLF line endings for reliable cmd.exe label jumps.
rem Starts the game. Looks for Godot 4.7 in this folder, then in ..\Godot, then on PATH.
cd /d "%~dp0"
set "GODOT="
for %%f in ("%~dp0Godot_v*_win64.exe") do set "GODOT=%%~ff"
if not defined GODOT for %%f in ("%~dp0..\Godot\Godot_v*_win64.exe") do set "GODOT=%%~ff"
if not defined GODOT for /f "delims=" %%f in ('where Godot_v*_win64.exe 2^>nul') do set "GODOT=%%f"
if not defined GODOT (set "GODOT=godot" & set "GODOTC=godot_console") else set "GODOTC=%GODOT:.exe=_console.exe%"
where "%GODOT%" >nul 2>&1 || if not exist "%GODOT%" (echo Godot 4.7 not found. Put it in ..\Godot or install it with:  winget install GodotEngine.GodotEngine & pause & exit /b 1)
if not exist "%GODOTC%" (
    where "%GODOTC%" >nul 2>&1 || set "GODOTC=%GODOT%"
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\sync_characters.ps1" -Root "%~dp0."
if errorlevel 1 (echo Character preparation failed. Check your internet connection and the errors above. & pause & exit /b 1)
rem The preparation pass is only needed after scripts, images or the Godot build changed. A fingerprint of them
rem (tools\import_stamp.ps1) is compared with the one saved after the last pass; without it the pass always runs.
set "STAMPTOOL=%~dp0tools\import_stamp.ps1"
set "STAMP=%~dp0.godot\import_stamp.txt"
set "NOW="
set "OLD="
if exist "%STAMPTOOL%" for /f "usebackq delims=" %%h in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%STAMPTOOL%" "%~dp0." "%GODOT%" 2^>nul`) do set "NOW=%%h"
if exist "%STAMP%" set /p OLD=<"%STAMP%"
if defined NOW if "%NOW%"=="%OLD%" goto run
echo Preparing the game (new scripts, characters and images)...
"%GODOTC%" --headless --path "%~dp0." --import
if errorlevel 1 (echo Game preparation failed. See the errors above. & pause & exit /b 1)
rem The pass writes files of its own, so the fingerprint is taken again once it is done.
set "NOW="
if exist "%STAMPTOOL%" for /f "usebackq delims=" %%h in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%STAMPTOOL%" "%~dp0." "%GODOT%" 2^>nul`) do set "NOW=%%h"
if defined NOW (>"%STAMP%" echo %NOW%)
:run
rem Anything written after Play.bat goes to the game, e.g.  Play.bat --models  or  Play.bat --perf
if "%~1"=="" (start "" "%GODOT%" --path "%~dp0.") else (start "" "%GODOT%" --path "%~dp0." -- %*)
