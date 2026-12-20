@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT set "GODOT=%LOCALAPPDATA%\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Set GODOT to your Godot 4.7 executable.
  pause
  exit /b 1
)
echo Where Lights Meet - 67-v1
echo   1   Region 3   A   1-2-3-4
echo   2   Region 3   B   1-3-2-4
echo   3   Region 6   A   1-2-3-4-5-6
echo   4   Region 6   B   1-2-4-3-5-6
echo Trial logs are saved locally in playtests.
choice /c 1234 /n /m "Select 1-4: "
set "pick=%errorlevel%"
set "trial="
if "%pick%"=="1" set "trial=coat A"
if "%pick%"=="2" set "trial=coat B"
if "%pick%"=="3" set "trial=palette A"
if "%pick%"=="4" set "trial=palette B"
if not defined trial exit /b 1
"%GODOT%" --path godot --script res://tests/flow_trial.gd -- %trial%
if errorlevel 1 pause
