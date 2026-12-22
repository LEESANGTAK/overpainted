@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT set "GODOT=%LOCALAPPDATA%\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Set GODOT to your Godot 4.7 executable.
  pause
  exit /b 1
)
"%GODOT%" --path godot
if errorlevel 1 pause
