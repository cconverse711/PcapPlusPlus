@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem Files whose path matches any of these are skipped. "+" is literal here.
set IGNORE_LIST=/c:"dirent"

for %%I in ("%~dp0..") do set "ROOTPATH=%%~fI"

where clang-tidy
if errorlevel 1 (
    echo clang-tidy is not found!
    exit /b 1
)

rem Determine the mode (all files or changed files)
set "MODE=%~1"
if not defined MODE set "MODE=all"
set "BUILD_DIR=%~2"
if not defined BUILD_DIR set "BUILD_DIR=build"

set "LIST=%TEMP%\clang-tidy-files-%RANDOM%%RANDOM%.txt"

if "%MODE%"=="changed" goto :changed

rem Find all relevant files
dir /s /b /a-d "%ROOTPATH%\*.cpp" "%ROOTPATH%\*.h" 2>nul | findstr /v /l /c:"\\3rdParty\\" > "%LIST%"
goto :process

:changed
git fetch origin dev
if errorlevel 1 exit /b 1
rem --diff-filter=d excludes deleted files
git diff --name-only --diff-filter=d origin/dev -- "*.cpp" "*.h" | findstr /v /l /c:"3rdParty/" > "%LIST%"

:process
for %%A in ("%LIST%") do if %%~zA==0 (
    echo No files to process.
    del "%LIST%"
    exit /b 0
)

set "RC=0"
for /f "usebackq delims=" %%F in ("%LIST%") do (
    set "CURFILE=%%F"
    rem dir's *.h can also match .hpp through short names, so check the extension
    if "%%~xF"==".cpp" call :check || goto :fail
    if "%%~xF"==".h" call :check || goto :fail
)
goto :done

:fail
set "RC=1"

:done
del "%LIST%"
exit /b %RC%

:check
rem /r avoids a findstr bug with multiple literal strings.
set CURFILE| findstr /r %IGNORE_LIST% >nul
if not errorlevel 1 (
    setlocal EnableDelayedExpansion
    echo Ignoring: !CURFILE!
    endlocal
    exit /b 0
)
setlocal EnableDelayedExpansion
echo Checking: !CURFILE!
endlocal
clang-tidy "%CURFILE%" -p "%BUILD_DIR%" --fix "--checks=modernize-use-nullptr,modernize-use-override,performance-unnecessary-value-param"
exit /b %errorlevel%
