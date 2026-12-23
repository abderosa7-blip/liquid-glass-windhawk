@echo off
setlocal
set "SCRIPT=%~dp0Apply-LiquidGlass-v3.ps1"
where pwsh.exe >nul 2>&1
if %ERRORLEVEL%==0 (
    set "SHELL_EXE=pwsh.exe"
) else (
    set "SHELL_EXE=powershell.exe"
)
echo Launching Liquid Glass installer as Administrator (%SHELL_EXE%)...
"%SHELL_EXE%" -NoProfile -Command "Start-Process '%SHELL_EXE%' -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"%SCRIPT%\"' -Verb RunAs"
