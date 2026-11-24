@echo off
rem Starts the game. Uses a Godot exe in this folder if there is one, otherwise "godot" on PATH.
cd /d "%~dp0"
set "GODOT="
for %%f in (Godot_v*_win64.exe) do set "GODOT=%%f"
if not defined GODOT (set "GODOT=godot" & set "GODOTC=godot_console") else set "GODOTC=%GODOT:.exe=_console.exe%"
where "%GODOT%" >nul 2>&1 || (echo Godot not found. Install it with:  winget install GodotEngine.GodotEngine & pause & exit /b 1)
where "%GODOTC%" >nul 2>&1 || set "GODOTC=%GODOT%"
echo Preparing the game (new scripts, characters and images)...
"%GODOTC%" --headless --path . --import >nul 2>&1
start "" "%GODOT%" --path .
