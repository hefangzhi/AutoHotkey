@echo off
set "compiler=%~dp0Installer\AutoHotkey_2.0.34\Compiler"
if not exist "%compiler%\Ahk2Exe.exe" (
    echo Cannot find "%compiler%\Ahk2Exe.exe"
    pause
    exit /b 1
)
start "" /D "%compiler%" "%compiler%\Ahk2Exe.exe"
