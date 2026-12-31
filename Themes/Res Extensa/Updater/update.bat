@echo off
rem res extensa updater for Windows, started by the game
rem (DLMAN:BMSUpdateLaunch) right before it quits.
rem   update.bat <game pid> <installer .exe or -> <game folder>
rem Waits for the game to close, opens the new installer for the same
rem folder ("-": nothing, only a restart) and starts the game again.
rem Save, Songs and your other files stay: the installer only writes its own.
rem What happened goes to Logs\update.log.
setlocal EnableExtensions
set "PID=%~1"
set "PKG=%~2"
set "ROOT=%~3"

rem The game starts this script without a window, from inside the game
rem folder. Run a copy from TEMP in a window you can see instead: the
rem installer may replace or remove this file while it runs.
if /i "%~4"=="visible" goto main
set "COPY=%TEMP%\res-extensa-update.bat"
copy /y "%~f0" "%COPY%" >nul 2>&1
if errorlevel 1 set "COPY=%~f0"
rem (through "cmd /c call": with "start" alone cmd drops the outer quotes,
rem which breaks a TEMP or game folder with a space in its name)
start "res extensa update" cmd.exe /d /c call "%COPY%" "%PID%" "%PKG%" "%ROOT%" visible
exit /b 0

:main
title res extensa update
if not exist "%ROOT%\Logs" mkdir "%ROOT%\Logs"
set "LOG=%ROOT%\Logs\update.log"
call :say === %DATE% %TIME% update: "%PKG%" into "%ROOT%"

call :say Waiting for the game to close...
ping -n 3 127.0.0.1 >nul
set /a N=0
:wait
tasklist /FI "PID eq %PID%" /NH 2>nul | find " %PID% " >nul
if errorlevel 1 goto closed
ping -n 2 127.0.0.1 >nul
set /a N+=1
rem a game window that's gone but a process that stays (a stuck thread on
rem exit) would block the update forever: end it after 20 seconds
if %N%==20 call :say The game is still running after closing, ending it.
if %N%==20 taskkill /PID %PID% /F >nul 2>&1
if %N% LSS 60 goto wait
call :say The game did not close, update stopped. Close it in Task Manager and run the installer from the release page.
pause
exit /b 1

:closed
if "%PKG%"=="-" goto run
if exist "%ROOT%\.git" goto checkout
if not exist "%PKG%" goto nopkg
if /i "%PKG:~-4%"==".zip" goto unzip
call :say Opening the installer: "%PKG%"
call :say The folder is already filled in, click Install. Save and Songs stay.
rem The installer needs admin rights: "start" can't ask for them (the
rem installer then fails to open), so PowerShell's RunAs shows the Windows
rem admin prompt. /D: install into this game folder (must be last, without
rem quotes). Saying No to the prompt counts as a failed install.
call :say Windows will ask for admin rights for the installer: click Yes.
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { $p = Start-Process -FilePath $env:PKG -ArgumentList ('/D=' + $env:ROOT) -Verb RunAs -Wait -PassThru; exit $p.ExitCode } catch { Write-Host $_.Exception.Message; exit 1223 }"
set "RC=%ERRORLEVEL%"
if "%RC%"=="1223" call :say The admin prompt was cancelled or the installer couldn't start.
call :say Installer finished with code %RC%.
if not "%RC%"=="0" goto failed
del "%PKG%" >nul 2>&1
call :say Updated.
goto run

:unzip
rem the game zip (res-extensa-<ver>-win64.zip, one folder with the whole
rem game): unpacked in TEMP, then copied over the game folder. Only the
rem game's own files are replaced, no installer and no admin rights.
set "UNZ=%TEMP%\res-extensa-unzip"
call :say Unpacking "%PKG%"...
if exist "%UNZ%" rmdir /s /q "%UNZ%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Expand-Archive -LiteralPath $env:PKG -DestinationPath $env:UNZ -Force; exit 0 } catch { Write-Host $_.Exception.Message; exit 1 }"
if errorlevel 1 goto unzipfailed
set "SRC=%UNZ%"
for /d %%D in ("%UNZ%\*") do if exist "%%D\Program\Etterna.exe" set "SRC=%%D"
if not exist "%SRC%\Program\Etterna.exe" goto unzipfailed
call :say Copying the new files into "%ROOT%"...
robocopy "%SRC%" "%ROOT%" /E /IS /IT /R:3 /W:1 /NFL /NDL /NJH /NJS /NP >nul
rem robocopy: 0-7 is success, 8 and up means files couldn't be copied
if errorlevel 8 goto copyfailed
rmdir /s /q "%UNZ%" >nul 2>&1
del "%PKG%" >nul 2>&1
call :say Updated.
goto run

:unzipfailed
call :say The downloaded update couldn't be unpacked, starting the old version.
pause
goto run

:copyfailed
call :say Some files couldn't be replaced (is the game folder writable?), starting the old version.
call :say Run the installer from the release page if the game doesn't start.
pause
goto run

:checkout
call :say "%ROOT%" is a git checkout, not updating it.
goto run

:nopkg
call :say The downloaded installer is missing: "%PKG%"
pause
goto run

:failed
call :say The installer did not finish, starting the old version.
pause

:run
call :say Starting the game.
start "" /D "%ROOT%\Program" "%ROOT%\Program\Etterna.exe"
exit /b 0

:say
echo %*
>>"%LOG%" echo %*
exit /b 0
