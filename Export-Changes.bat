@echo off
rem Builds export\LeagueAether-changes.zip (all our characters and engine changes, with notes) for the repo maintainer.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\export_changes.ps1"
pause
