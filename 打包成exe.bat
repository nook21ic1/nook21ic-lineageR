@echo off
cd /d "%~dp0"
set "AHK2EXE="
set "BASE="

if exist "%USERPROFILE%\Documents\hotkey\Compiler\Ahk2Exe.exe" set "AHK2EXE=%USERPROFILE%\Documents\hotkey\Compiler\Ahk2Exe.exe"
if exist "%USERPROFILE%\Documents\hotkey\v2\AutoHotkey64.exe" set "BASE=%USERPROFILE%\Documents\hotkey\v2\AutoHotkey64.exe"
if not defined AHK2EXE if exist "%ProgramFiles%\AutoHotkey\Compiler\Ahk2Exe.exe" set "AHK2EXE=%ProgramFiles%\AutoHotkey\Compiler\Ahk2Exe.exe"
if not defined BASE if exist "%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe" set "BASE=%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe"
if not defined AHK2EXE if exist "%LocalAppData%\Programs\AutoHotkey\Compiler\Ahk2Exe.exe" set "AHK2EXE=%LocalAppData%\Programs\AutoHotkey\Compiler\Ahk2Exe.exe"
if not defined BASE if exist "%LocalAppData%\Programs\AutoHotkey\v2\AutoHotkey64.exe" set "BASE=%LocalAppData%\Programs\AutoHotkey\v2\AutoHotkey64.exe"

if not defined BASE goto nobase
if not defined AHK2EXE goto nocomp

echo Ahk2Exe : %AHK2EXE%
echo Base    : %BASE%
for %%F in (*.ahk) do "%AHK2EXE%" /in "%%F" /out "%%~nF.exe" /base "%BASE%" /silent
for %%F in (*.ahk) do if exist "%%~nF.exe" echo [OK] %%~nF.exe
for %%F in (*.ahk) do if not exist "%%~nF.exe" echo [FAIL] %%F
goto end

:nobase
echo [X] AutoHotkey v2 not found (AutoHotkey64.exe).
goto end
:nocomp
echo [X] Ahk2Exe not found. Open hotkey\UX\install-ahk2exe.ahk first.
:end
echo.
pause
