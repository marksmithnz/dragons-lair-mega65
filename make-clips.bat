@echo off
rem Drag the Dragon's Lair zip file onto this, or put the zip in this folder and double-click this. See README.md
setlocal
set "HERE=%~dp0"
set "PY="
for /f %%i in ('py -3 -c "print(42)" 2^>nul') do if "%%i"=="42" set "PY=py -3"
if not defined PY for /f %%i in ('python -c "print(42)" 2^>nul') do if "%%i"=="42" set "PY=python"
if not defined PY goto nopython
set "VPY=%HERE%work\python\Scripts\python.exe"
if exist "%HERE%work\python\ready.txt" goto go
echo Getting ready. This only happens once, and needs the internet...
%PY% -m venv "%HERE%work\python"
if errorlevel 1 goto failed
"%VPY%" -m pip install --quiet --disable-pip-version-check numpy opencv-python-headless imageio-ffmpeg
if errorlevel 1 goto failed
echo ready> "%HERE%work\python\ready.txt"
:go
"%VPY%" "%HERE%tools\make_clips.py" %*
goto end
:nopython
echo Python is needed. Get it from https://www.python.org/downloads/ and tick
echo "Add python.exe to PATH" in its installer. Then run this again.
goto end
:failed
echo.
echo Couldn't get ready. The lines above should say why.
:end
echo.
pause
