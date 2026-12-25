@echo off
rem Starts Klangrausch in the headset. Offers to fetch ffmpeg, which radio and Audius need.
chcp 65001 >nul
cd /d "%~dp0"
if not exist klangrausch.exe (
  echo Bitte erst die ganze ZIP-Datei entpacken, dann START.bat im entpackten Ordner öffnen.
  pause
  exit /b 1
)
where ffmpeg >nul 2>&1 && goto steamvr
if exist ffmpeg.exe goto steamvr
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe" goto steamvr
echo Radio und Audius brauchen das kostenlose Programm ffmpeg. Es fehlt auf diesem PC.
choice /c JN /m "Jetzt über winget installieren"
if errorlevel 2 goto steamvr
winget install --id Gyan.FFmpeg --exact --source winget
rem This window still has the old search path.
for /f "delims=" %%p in ('powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('Path','User')"') do set "PATH=%PATH%;%%p"

:steamvr
rem Another OpenXR runtime, such as Meta's, may be the default on this PC.
for /f "delims=" %%r in ('powershell -NoProfile -Command "(Get-Content -Raw (Join-Path $env:LOCALAPPDATA 'openvr\openvrpaths.vrpath') | ConvertFrom-Json).runtime[0]" 2^>nul') do if exist "%%r\steamxr_win64.json" set "XR_RUNTIME_JSON=%%r\steamxr_win64.json"
if not defined XR_RUNTIME_JSON echo SteamVR nicht gefunden, nutze die Einstellung von Windows.
if defined KR_CHECK exit /b 0
tasklist /fi "imagename eq vrserver.exe" | find /i "vrserver.exe" >nul && goto go
echo SteamVR läuft noch nicht. Bitte die Quest mit Steam Link verbinden, bis du die SteamVR-Umgebung siehst.
pause
:go
start "" klangrausch.exe %*
