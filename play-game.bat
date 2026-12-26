@echo off
setlocal
set "XEMU=C:\Program Files\xemu\xmega65.exe"
if not exist "%XEMU%" (
  echo Xemu was not found at "%XEMU%".
  echo Edit the XEMU line near the top of this file to point to xmega65.exe.
  pause
  exit /b 1
)
if not exist "%~dp0sdcard\DLAIR\C00319.DLV" (
  echo The video clips are missing. Run make-clips.bat first: see README.md
  pause
  exit /b 1
)
start "" "%XEMU%" -hdosvirt -hdosdir "%~dp0sdcard" -8 "%~dp0sdcard\DLAIR.D81"
