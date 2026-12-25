@echo off
setlocal
set "XEMU=C:\Program Files\xemu\xmega65.exe"
if not exist "%XEMU%" (
  echo Xemu was not found at "%XEMU%".
  echo Edit the XEMU line near the top of this file to point to xmega65.exe.
  pause
  exit /b 1
)
start "" "%XEMU%" -hdosvirt -hdosdir "%~dp0sdcard" -prg "%~dp0sdcard\DLGAME.PRG"
