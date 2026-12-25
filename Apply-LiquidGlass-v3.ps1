$ErrorActionPreference = 'Stop'

# Self-elevate if not running as Administrator (prefer PowerShell 7 if installed)
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $psExe = Join-Path $env:ProgramFiles "PowerShell\7\pwsh.exe"
    if (-not (Test-Path $psExe)) { $psExe = (Get-Command powershell.exe).Source }
    Start-Process -FilePath $psExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs -Wait
    exit $LASTEXITCODE
}

Write-Host "=====================================================" -ForegroundColor White
Write-Host "  Liquid Glass System v3.1.0 (All-in-One Standalone)" -ForegroundColor Cyan
Write-Host "  Zero external mods | Zero PDB downloads | Neutral" -ForegroundColor Gray
Write-Host "=====================================================" -ForegroundColor White

$scriptDir = $PSScriptRoot
$srcCpp = Join-Path $scriptDir "local@liquid-glass-system.wh.cpp"
if (-not (Test-Path $srcCpp)) {
    throw "Source file not found: $srcCpp"
}

# 1. Auto-install Windhawk if missing
$whRoot = Join-Path $env:ProgramFiles "Windhawk"
$whExe = Join-Path $whRoot "windhawk.exe"
if (-not (Test-Path $whExe)) {
    Write-Host "[1/4] Windhawk not found. Downloading latest Windhawk installer..." -ForegroundColor Yellow
    $setupUrl = "https://ramensoftware.com/downloads/windhawk_setup.exe"
    $setupPath = Join-Path $env:TEMP "windhawk_setup.exe"
    Invoke-WebRequest -Uri $setupUrl -OutFile $setupPath -UseBasicParsing
    Write-Host "[1/4] Installing Windhawk silently..." -ForegroundColor Yellow
    Start-Process -FilePath $setupPath -ArgumentList "/S" -Wait
    Remove-Item $setupPath -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
    if (-not (Test-Path $whExe)) {
        throw "Windhawk installation failed. Please install Windhawk manually from https://windhawk.net and re-run."
    }
} else {
    Write-Host "[1/4] Windhawk already installed." -ForegroundColor Green
}

# 2. Copy mod source into Windhawk ModsSource
$modsSourceDir = Join-Path $env:ProgramData "Windhawk\ModsSource"
$modsBinDir = Join-Path $env:ProgramData "Windhawk\Engine\Mods\64"
New-Item -ItemType Directory -Path $modsSourceDir -Force | Out-Null
New-Item -ItemType Directory -Path $modsBinDir -Force | Out-Null

$dstCpp = Join-Path $modsSourceDir "local@liquid-glass-system.wh.cpp"
Copy-Item -Path $srcCpp -Destination $dstCpp -Force

# 3. Compile standalone v3.0.0 mod locally (no external mod downloads, no PDBs)
$modVersion = "3.1.0"
$buildNum = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() % 1000000)
$dllName = "local@liquid-glass-system_${modVersion}_${buildNum}.dll"
$dstDll = Join-Path $modsBinDir $dllName

$clang = Join-Path $whRoot "Compiler\bin\clang++.exe"
$inc = Join-Path $whRoot "Compiler\include"
$engineDir = Get-ChildItem (Join-Path $whRoot "Engine") -Directory -ErrorAction SilentlyContinue |
    Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
$lib64 = if ($engineDir) { Join-Path $engineDir "64\windhawk.lib" } else { $null }

$compiled = $false
if ((Test-Path $clang) -and $lib64 -and (Test-Path $lib64)) {
    Write-Host "[2/4] Compiling local@liquid-glass-system v$modVersion ($dllName)..." -ForegroundColor Cyan
    $compileArgs = @(
        "-std=c++23", "-O2", "-shared", "-s",
        "-DUNICODE", "-D_UNICODE",
        "-DWINVER=0x0A00", "-D_WIN32_WINNT=0x0A00", "-D_WIN32_IE=0x0A00", "-DNTDDI_VERSION=0x0A000008",
        "-D__USE_MINGW_ANSI_STDIO=0",
        "-DWH_MOD",
        "-DWH_MOD_ID=L`"local@liquid-glass-system`"",
        "-DWH_MOD_VERSION=L`"$modVersion`"",
        $lib64,
        "-x", "c++", $dstCpp,
        "-I", $inc,
        "-include", "windhawk_api.h",
        "-target", "x86_64-w64-mingw32",
        "-Wl,--export-all-symbols",
        "-o", $dstDll,
        "-ldwmapi", "-lole32", "-loleaut32", "-lruntimeobject", "-luxtheme", "-lgdi32", "-lmsimg32", "-lcomctl32"
    )
    & $clang @compileArgs
    if ($LASTEXITCODE -eq 0 -and (Test-Path $dstDll)) {
        $compiled = $true
        Write-Host "[2/4] Compiled cleanly." -ForegroundColor Green
    } else {
        Write-Host "[2/4] clang++ exited with code $LASTEXITCODE" -ForegroundColor Red
    }
}

$whCli = Join-Path $whRoot "windhawk-cli.exe"
if (-not $compiled -and (Test-Path $whCli)) {
    Write-Host "[2/4] Compiling via windhawk-cli..." -ForegroundColor Cyan
    & $whCli mod install $dstCpp
    if ($LASTEXITCODE -eq 0) { $compiled = $true }
}

if (-not $compiled) {
    Write-Host "[2/4] Automatic compilation unavailable in this Windhawk version." -ForegroundColor Yellow
    Write-Host "      Source copied to: $dstCpp" -ForegroundColor Yellow
    Write-Host "      Open Windhawk -> Create a new mod -> paste local@liquid-glass-system.wh.cpp -> Compile." -ForegroundColor Yellow
    exit 1
}

# 4. Register mod, disable conflicting official stylers (if already installed), keep windows-animations untouched
$unixNow = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
foreach ($conflict in @(
    "windows-11-taskbar-styler",
    "windows-11-start-menu-styler",
    "windows-11-notification-center-styler",
    "windows-11-file-explorer-styler"
)) {
    $ck = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$conflict"
    if (Test-Path $ck) {
        Set-ItemProperty -Path $ck -Name "Disabled" -Value 1 -Type DWord
        Set-ItemProperty -Path $ck -Name "SettingsChangeTime" -Value $unixNow -Type DWord
        Write-Host "[3/4] Disabled conflicting styler: $conflict" -ForegroundColor Gray
    }
}

$modKey = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\local@liquid-glass-system"
if (-not (Test-Path $modKey)) { New-Item -Path $modKey -Force | Out-Null }
Set-ItemProperty -Path $modKey -Name "LibraryFileName" -Value $dllName -Type String
Set-ItemProperty -Path $modKey -Name "Version" -Value $modVersion -Type String
Set-ItemProperty -Path $modKey -Name "Disabled" -Value 0 -Type DWord
Set-ItemProperty -Path $modKey -Name "Architecture" -Value "x86-64" -Type String
Set-ItemProperty -Path $modKey -Name "Include" -Value "explorer.exe|StartMenuExperienceHost.exe|SearchHost.exe|ShellExperienceHost.exe|ShellHost.exe|rundll32.exe" -Type String
Set-ItemProperty -Path $modKey -Name "Exclude" -Value "" -Type String
Set-ItemProperty -Path $modKey -Name "SettingsChangeTime" -Value $unixNow -Type DWord

$modSet = Join-Path $modKey "Settings"
if (-not (Test-Path $modSet)) { New-Item -Path $modSet -Force | Out-Null }
foreach ($k in @(
    "enableTaskbar",
    "enableStartMenu",
    "enableSearch",
    "enableNotificationCenter",
    "enableFileExplorer",
    "enableMenusAndDialogs",
    "enableSpecularPulse",
    "enableDynamicLightRefraction"
)) {
    Set-ItemProperty -Path $modSet -Name $k -Value 1 -Type DWord
}
Set-ItemProperty -Path $modSet -Name "ambientLightStrength" -Value 45 -Type DWord
Set-ItemProperty -Path $modSet -Name "refractionStrength" -Value 50 -Type DWord
Set-ItemProperty -Path $modSet -Name "blurAmount" -Value 9 -Type DWord
Set-ItemProperty -Path $modSet -Name "tintOpacityPercent" -Value 30 -Type DWord
Set-ItemProperty -Path $modSet -Name "springStiffness" -Value 520 -Type DWord
Set-ItemProperty -Path $modSet -Name "springDamping" -Value 12 -Type DWord
Set-ItemProperty -Path $modSet -Name "animationDurationMs" -Value 520 -Type DWord
Set-ItemProperty -Path $modSet -Name "causticColorHex" -Value "FFFFFF" -Type String
Set-ItemProperty -Path $modSet -Name "settledRimColorHex" -Value "888888" -Type String
Write-Host "[3/4] Enabled local@liquid-glass-system v$modVersion (70% transparent / 30% blur, neutral)." -ForegroundColor Green

# Restart shell processes cleanly so every host loads v3.1.0 fresh
Write-Host "[4/4] Restarting Windows shell processes..." -ForegroundColor Cyan
foreach ($p in @("StartMenuExperienceHost", "SearchHost", "ShellExperienceHost", "ShellHost", "explorer")) {
    Stop-Process -Name $p -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Milliseconds 1200
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
    Start-Process explorer.exe
}

Write-Host ""
Write-Host "Done! Liquid Glass System v$modVersion is active." -ForegroundColor Green
Write-Host "Note: UWP/WinUI shell glass blurs even with Energy Saver ON." -ForegroundColor Gray
Write-Host "      Win32 File Explorer acrylic requires Windows Energy Saver OFF." -ForegroundColor Gray
