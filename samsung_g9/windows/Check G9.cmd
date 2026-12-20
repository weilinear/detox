@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Optional for multiple screens. Set the number from winddcutil detect.
rem Leave blank for a PC with just one monitor.
set "monitorID="

pushd "%~dp0" || exit /b 1
if not exist ".\winddcutil.exe" goto missing
set "action=%~1"
if not defined action set "action=check"

echo Displays seen by Windows through winddcutil
set "found="
set "multiple="
set "matched="
for /f "tokens=1,*" %%A in ('.\winddcutil.exe detect') do (
    echo   %%A  %%B
    if defined found set "multiple=yes"
    set "found=%%A"
    if "%%A"=="%monitorID%" set "matched=yes"
)
if not defined found goto absent
if defined monitorID if not defined matched goto absent
if not defined monitorID if defined multiple goto choose
if not defined monitorID set "monitorID=%found%"
echo Using display %monitorID%.
if /i "%action%"=="dp" goto dp
if /i "%action%"=="check" (
    echo Reading input source. DisplayPort normally returns 15.
    .\winddcutil.exe getvcp %monitorID% 0x60
    echo Reading Samsung PBP status.
)
call :probe
if not errorlevel 1 goto hasLayout
"%SystemRoot%\System32\timeout.exe" /t 1 /nobreak >nul
call :probe
if errorlevel 1 goto unavailable
:hasLayout
if /i "%action%"=="game" goto game
if /i "%action%"=="work" goto work
set /a "layout=status & 15" >nul
if "%layout%"=="1" call :panes
echo This display returned a G95NC-style PBP status. No settings changed.
echo Check that the selected display really is your G9 before using a shortcut.
pause
goto success

:probe
set "status="
for /f "tokens=1,2,3" %%A in ('.\winddcutil.exe getvcp %monitorID% 0xE2') do (
    if /i "%%A %%B"=="VCP 0xe2" set "status=%%C"
)
if not defined status exit /b 1
echo PBP status returned %status%.
rem 0x3900 through 0x39FF. Do not replay a status as a command.
if %status% LSS 14592 exit /b 1
if %status% GTR 14847 exit /b 1
exit /b 0

:game
echo Disabling PBP...
.\winddcutil.exe setvcp %monitorID% 0xE2 0
if errorlevel 1 goto failed
rem Let the video link settle. Avoid addressing a stale display index.
"%SystemRoot%\System32\timeout.exe" /t 3 /nobreak >nul
call :single
if not errorlevel 1 goto dp
"%SystemRoot%\System32\timeout.exe" /t 3 /nobreak >nul
call :single
if errorlevel 1 goto partial
goto dp

:single
call :probe
if errorlevel 1 exit /b 1
rem With these layouts the low bit is set while PBP is on.
set /a "split=status & 1" >nul
if "%split%"=="1" exit /b 1
exit /b 0

:dp
echo Selecting DisplayPort...
.\winddcutil.exe setvcp %monitorID% 0x60 15
if errorlevel 1 goto failed
goto success

:work
rem The readback for 50/50 is 0x39x1 (on) or 0x39x0 (off).
set /a "layout=status & 15" >nul
if "%layout%"=="1" goto workPanes
if not "%layout%"=="0" goto wrongLayout
echo Turning on 50/50 PBP...
.\winddcutil.exe setvcp %monitorID% 0xE2 1
if errorlevel 1 goto failed
"%SystemRoot%\System32\timeout.exe" /t 4 /nobreak >nul

:workPanes
set "leftAttempts=0"
set "rightAttempts=0"

:readPair
rem The monitor may briefly stop responding while the display is detected.
set "prior="
set "tries=0"
:retryPair
set /a "tries+=1" >nul
if %tries% GTR 8 goto noPair
"%SystemRoot%\System32\timeout.exe" /t 1 /nobreak >nul
call :probe
if errorlevel 1 goto retryPair
set /a "layout=status & 15" >nul
if not "%layout%"=="1" goto retryPair
call :panes
if errorlevel 1 goto retryPair
if "%pair%"=="%prior%" goto decide
set "prior=%pair%"
goto retryPair

:panes
set "pair="
for /f "tokens=1,2,3" %%A in ('.\winddcutil.exe getvcp %monitorID% 0xE3') do (
    if /i "%%A %%B"=="VCP 0xe3" set "pair=%%C"
)
if not defined pair exit /b 1
if %pair% LSS 1 exit /b 1
if %pair% GTR 4112 exit /b 1
set /a "lhs=pair >> 8, rhs=pair & 255" >nul
if "%lhs%"=="%rhs%" exit /b 1
if %lhs% GTR 2 if not "%lhs%"=="16" exit /b 1
if %rhs% GTR 2 if not "%rhs%"=="16" exit /b 1
echo E3 returned %pair%. Left %lhs%, right %rhs%. HDMI 1/2/3 are 0/1/2, DP is 16.
exit /b 0

:decide
rem 0x0102 is HDMI 2 left and HDMI 3 right. 0x0201 is the reverse.
if "%pair%"=="258" goto success
if "%pair%"=="513" goto reversed
rem Keep the PC visible until the last change. Never duplicate an input.
if "%lhs%"=="2" goto setLeft
if "%rhs%"=="16" if not "%lhs%"=="1" goto setLeft
if "%rhs%"=="2" goto setLeft
goto setRight

:setRight
set /a "rightAttempts+=1" >nul
if %rightAttempts% GTR 2 goto noPair
echo Selecting HDMI 3 on the right...
.\winddcutil.exe setvcp %monitorID% 0xE3 0x0102
if errorlevel 1 goto failed
if "%lhs%"=="1" goto finalSent
goto readPair

:setLeft
set /a "leftAttempts+=1" >nul
if %leftAttempts% GTR 2 goto noPair
echo Selecting HDMI 2 on the left...
.\winddcutil.exe setvcp %monitorID% 0xE3 0x0001
if errorlevel 1 goto failed
if "%rhs%"=="2" goto finalSent
goto readPair

:finalSent
rem Removing DisplayPort can disconnect Windows. Its next read may fail.
echo Final source requested. Check that the Mac fills both halves.
goto success

:wrongLayout
echo Select the two-way 50/50 split once, then try Work again.
goto stop
:reversed
echo Both Mac inputs are visible in reverse order. Swap them in the G9 menu once.
goto stop
:noPair
echo Could not confirm the split or pane sources. Check that the Mac is awake.
echo Try Work again after the monitor settles. It can resume from a partial split.
goto stop

:success
popd
exit /b 0

:missing
echo Put winddcutil.exe beside the CMD files. See README.md.
goto stop
:absent
echo No matching display. Check the cable, wake both computers and try again.
goto stop
:choose
echo Multiple displays. Identify the G9, then set monitorID in Check G9.cmd.
goto stop
:unavailable
echo No recognized PBP status. Check firmware, DisplayPort and refresh rate.
echo No settings changed. See README.md.
goto stop
:partial
echo Could not confirm that PBP is off. No input switch was sent.
echo If DP isn't showing, select it manually. Recheck the display ID.
goto stop
:failed
echo Command failed. Check the screen and run Check G9.cmd again.
:stop
pause
popd
exit /b 1
