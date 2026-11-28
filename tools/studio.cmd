@echo off
setlocal
set "QT_ROOT=C:\Qt\6.10.3\msvc2022_64"
if not "%DINGSCARE_QT%"=="" set "QT_ROOT=%DINGSCARE_QT%"
if exist "%QT_ROOT%\bin" set "PATH=%QT_ROOT%\bin;%PATH%"
set "EXE=%~dp0dingscare-studio\target\release\dingscare_studio.exe"
if not exist "%EXE%" set "EXE=%~dp0dingscare-studio\target\debug\dingscare_studio.exe"
if not exist "%EXE%" (
    echo Studio is not built. Run: powershell -File "%~dp0build-studio.ps1"
    exit /b 1
)
start "" "%EXE%" %*
