@echo off
rem Starts the game. Looks for a Godot 4.7 exe in this folder, then in ..\Godot, then "godot" on PATH.
cd /d "%~dp0"
set "GODOT="
for %%f in ("%~dp0Godot_v*_win64.exe") do set "GODOT=%%~ff"
if not defined GODOT for %%f in ("%~dp0..\Godot\Godot_v*_win64.exe") do set "GODOT=%%~ff"
if not defined GODOT (set "GODOT=godot" & set "GODOTC=godot_console") else set "GODOTC=%GODOT:.exe=_console.exe%"
where "%GODOT%" >nul 2>&1 || if not exist "%GODOT%" (echo Godot 4.7 not found. Put it in ..\Godot or install it with:  winget install GodotEngine.GodotEngine & pause & exit /b 1)
if not exist "%GODOTC%" set "GODOTC=%GODOT%"
echo Preparing the game (new scripts, characters and images)...
"%GODOTC%" --headless --path "%~dp0." --import >nul 2>&1
start "" "%GODOT%" --path "%~dp0."
