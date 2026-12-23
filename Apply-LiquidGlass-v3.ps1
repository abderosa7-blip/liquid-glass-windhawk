$ErrorActionPreference = 'Continue'
$logPath = Join-Path $PSScriptRoot "liquid-glass-v3.log"
"" | Set-Content -Path $logPath -Encoding UTF8

function Log($msg) {
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $entry = "[$ts] $msg"
    Add-Content -Path $logPath -Value $entry -Encoding UTF8
    Write-Output $entry
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Log "ERROR: Must run as Administrator"
    exit 1
}

function Reset-SettingsKey($settingsPath) {
    if (Test-Path $settingsPath) {
        $item = Get-Item $settingsPath
        foreach ($name in $item.GetValueNames()) {
            Remove-ItemProperty -Path $settingsPath -Name $name -ErrorAction SilentlyContinue
        }
    } else {
        New-Item -Path $settingsPath -Force | Out-Null
    }
}

$unixNow = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())

# Unified Neutral Liquid Glass Tokens (ZERO BLUE TONES!)
# 70% Transparent (30% alpha #4D) + ~30% Blur (BlurAmount="9") — discrete taskbar-matched hover & aura
$glassBg      = '<WindhawkBlur BlurAmount="9" TintColor="#4D1E1E1E"/>'
$pillGlass    = '<WindhawkBlur BlurAmount="9" TintColor="#14FFFFFF"/>'
$menuGlass    = '<SolidColorBrush Color="#241E1E1E"/>'
$neutralHover = '<SolidColorBrush Color="#16FFFFFF"/>'
$liquidRim    = '<LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#6EFFFFFF" Offset="0.0"/><GradientStop Color="#1CFFFFFF" Offset="0.30"/><GradientStop Color="#10FFFFFF" Offset="0.55"/><GradientStop Color="#20FFFFFF" Offset="0.82"/><GradientStop Color="#58FFFFFF" Offset="1.0"/></LinearGradientBrush>'
$revealAura   = '<RevealBorderBrush Color="Transparent" TargetTheme="1" Opacity="0.45" FallbackColor="Transparent"/>'
$revealBg     = '<SolidColorBrush Color="#14FFFFFF"/>'
$revealBorder = '<RevealBorderBrush Color="#3AFFFFFF" TargetTheme="1" Opacity="0.65" FallbackColor="#3AFFFFFF"/>'
$tileHoverBg  = '<SolidColorBrush Color="#14FFFFFF"/>'

# 0. Auto-install Windhawk & the 5 required official mods if missing
try {
    $whExe = "C:\Program Files\Windhawk\windhawk.exe"
    $clang = "C:\Program Files\Windhawk\Compiler\bin\clang++.exe"
    $inc   = "C:\Program Files\Windhawk\Compiler\include"
    $modsSrcDir = "C:\ProgramData\Windhawk\ModsSource"
    $modsDll64  = "C:\ProgramData\Windhawk\Engine\Mods\64"
    $modsDll32  = "C:\ProgramData\Windhawk\Engine\Mods\32"

    if (-not (Test-Path $whExe)) {
        Log "Windhawk not found. Downloading official installer..."
        $whSetup = Join-Path $env:TEMP "windhawk_setup.exe"
        Invoke-WebRequest -Uri "https://ramensoftware.com/downloads/windhawk_setup.exe" -OutFile $whSetup -UseBasicParsing
        Log "Installing Windhawk silently..."
        Start-Process -FilePath $whSetup -ArgumentList '/S' -Wait
        Remove-Item $whSetup -Force -ErrorAction SilentlyContinue
        for ($i = 0; $i -lt 30 -and -not (Test-Path $clang); $i++) {
            Start-Sleep -Seconds 1
        }
        if (-not (Test-Path $whExe)) {
            Log "ERROR: Windhawk failed to install. Please install from https://windhawk.net/ and re-run."
        } else {
            Log "Windhawk installed successfully."
        }
    }

    if (-not (Test-Path $modsSrcDir)) { New-Item -ItemType Directory -Path $modsSrcDir -Force | Out-Null }
    if (-not (Test-Path $modsDll64))  { New-Item -ItemType Directory -Path $modsDll64  -Force | Out-Null }
    if (-not (Test-Path $modsDll32))  { New-Item -ItemType Directory -Path $modsDll32  -Force | Out-Null }

    $lib64 = Get-ChildItem "C:\Program Files\Windhawk\Engine" -Recurse -Filter "windhawk.lib" -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq '64' } | Select-Object -First 1 -ExpandProperty FullName
    $lib32 = Get-ChildItem "C:\Program Files\Windhawk\Engine" -Recurse -Filter "windhawk.lib" -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq '32' } | Select-Object -First 1 -ExpandProperty FullName

    function Ensure-WindhawkMod([string]$ModId) {
        $modKey = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$ModId"
        $srcPath = Join-Path $modsSrcDir "$ModId.wh.cpp"
        $existing = Get-ItemProperty -Path $modKey -ErrorAction SilentlyContinue
        if ($existing -and $existing.LibraryFileName -and (Test-Path (Join-Path $modsDll64 $existing.LibraryFileName)) -and (Test-Path $srcPath)) {
            Log "Dependency already installed: $ModId ($($existing.LibraryFileName))"
            return
        }

        $url = "https://raw.githubusercontent.com/ramensoftware/windhawk-mods/main/mods/$ModId.wh.cpp"
        Log "Downloading official mod: $ModId..."
        Invoke-WebRequest -Uri $url -OutFile $srcPath -UseBasicParsing

        $headerLines = Get-Content -Path $srcPath -Encoding UTF8 -TotalCount 100
        $inMeta = $false
        $ver = "1.0"
        $arch = ""
        $includes = @()
        $excludes = @()
        $extraOpts = @()
        foreach ($line in $headerLines) {
            if ($line -match '^//\s*==WindhawkMod==\s*$') { $inMeta = $true; continue }
            if ($line -match '^//\s*==/WindhawkMod==\s*$') { break }
            if (-not $inMeta) { continue }
            if ($line -match '^//\s*@version\s+(.+)$') { $ver = $Matches[1].Trim() }
            elseif ($line -match '^//\s*@architecture\s+(.+)$') { $arch = $Matches[1].Trim() }
            elseif ($line -match '^//\s*@include\s+(.+)$') { $includes += $Matches[1].Trim() }
            elseif ($line -match '^//\s*@exclude\s+(.+)$') { $excludes += $Matches[1].Trim() }
            elseif ($line -match '^//\s*@compilerOptions\s+(.+)$') { $extraOpts = ($Matches[1].Trim() -split '\s+') | Where-Object { $_ } }
        }

        if (-not (Test-Path $clang) -or -not (Test-Path $inc) -or -not $lib64) {
            Log "WARNING: Windhawk compiler not available yet; downloaded $ModId to ModsSource. Compile it in Windhawk UI."
            return
        }

        $dllName = "${ModId}_${ver}_auto.dll"
        $out64 = Join-Path $modsDll64 $dllName
        Log "Compiling $ModId (x86-64, v$ver)..."
        & $clang -target x86_64-w64-mingw32 -std=c++23 -O2 -shared -DUNICODE -D_UNICODE -DWH_MOD "-DWH_MOD_ID=L`"$ModId`"" "-DWH_MOD_VERSION=L`"$ver`"" -I "$inc" -include windhawk_api.h "$srcPath" "$lib64" -o "$out64" @extraOpts "-Wl,--export-all-symbols" 2>&1 | ForEach-Object { Log "clang64[$ModId]: $_" }
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $out64)) {
            Log "WARNING: Failed compiling $ModId (x86-64, exit=$LASTEXITCODE). Install it from Windhawk catalog."
            return
        }

        if (-not $arch -and $lib32) {
            $out32 = Join-Path $modsDll32 $dllName
            Log "Compiling $ModId (x86, v$ver)..."
            & $clang -target i686-w64-mingw32 -std=c++23 -O2 -shared -DUNICODE -D_UNICODE -DWH_MOD "-DWH_MOD_ID=L`"$ModId`"" "-DWH_MOD_VERSION=L`"$ver`"" -I "$inc" -include windhawk_api.h "$srcPath" "$lib32" -o "$out32" @extraOpts "-Wl,--export-all-symbols" 2>&1 | ForEach-Object { Log "clang32[$ModId]: $_" }
            if ($LASTEXITCODE -ne 0) {
                Log "WARNING: Failed compiling 32-bit DLL for $ModId (exit=$LASTEXITCODE); continuing with 64-bit."
            }
        }

        if (-not (Test-Path $modKey)) { New-Item -Path $modKey -Force | Out-Null }
        Set-ItemProperty -Path $modKey -Name "LibraryFileName" -Value $dllName -Type String
        Set-ItemProperty -Path $modKey -Name "Version" -Value $ver -Type String
        Set-ItemProperty -Path $modKey -Name "Architecture" -Value $arch -Type String
        Set-ItemProperty -Path $modKey -Name "Include" -Value ($includes -join '|') -Type String
        if ($excludes.Count -gt 0) {
            Set-ItemProperty -Path $modKey -Name "Exclude" -Value ($excludes -join '|') -Type String
        }
        Set-ItemProperty -Path $modKey -Name "Disabled" -Value 0 -Type DWord
        Set-ItemProperty -Path $modKey -Name "SettingsChangeTime" -Value $unixNow -Type DWord
        Log "Registered official mod: $ModId ($dllName)"
    }

    $requiredMods = @(
        "windows-11-start-menu-styler",
        "windows-11-notification-center-styler",
        "windows-11-taskbar-styler",
        "windows-11-file-explorer-styler",
        "windows-animations"
    )
    foreach ($m in $requiredMods) {
        try {
            Ensure-WindhawkMod $m
        } catch {
            Log "ERROR ensuring mod ${m}: $_"
        }
    }
} catch {
    Log "ERROR dependency bootstrap: $_"
}

# 1. Install local@liquid-glass-system v2.0.0
try {
    $srcCpp = Join-Path $PSScriptRoot "local@liquid-glass-system.wh.cpp"
    $srcDll = Join-Path $PSScriptRoot "local@liquid-glass-system_2.0.0_720001.dll"
    $modsSrcDir = "C:\ProgramData\Windhawk\ModsSource"
    $modsDllDir = "C:\ProgramData\Windhawk\Engine\Mods\64"
    $dstCpp = Join-Path $modsSrcDir "local@liquid-glass-system.wh.cpp"
    $dstDll = Join-Path $modsDllDir "local@liquid-glass-system_2.0.0_720001.dll"

    if (-not (Test-Path $modsSrcDir)) { New-Item -ItemType Directory -Path $modsSrcDir -Force | Out-Null }
    if (-not (Test-Path $modsDllDir)) { New-Item -ItemType Directory -Path $modsDllDir -Force | Out-Null }

    if (Test-Path $srcCpp) {
        Copy-Item $srcCpp $dstCpp -Force
    }

    if (-not (Test-Path $dstDll)) {
        if (Test-Path $srcDll) {
            Copy-Item $srcDll $dstDll -Force
        } elseif (Test-Path $srcCpp) {
            $clang = "C:\Program Files\Windhawk\Compiler\bin\clang++.exe"
            $inc   = "C:\Program Files\Windhawk\Compiler\include"
            $lib64 = Get-ChildItem "C:\Program Files\Windhawk\Engine" -Recurse -Filter "windhawk.lib" -ErrorAction SilentlyContinue |
                Where-Object { $_.Directory.Name -eq '64' } |
                Select-Object -First 1 -ExpandProperty FullName
            if ((Test-Path $clang) -and (Test-Path $inc) -and $lib64) {
                Log "Compiling local@liquid-glass-system.wh.cpp with Windhawk compiler..."
                & $clang -target x86_64-w64-mingw32 -std=c++23 -O2 -shared -DUNICODE -D_UNICODE -DWH_MOD '-DWH_MOD_ID=L"local@liquid-glass-system"' '-DWH_MOD_VERSION=L"2.0.0"' -I "$inc" -include windhawk_api.h "$srcCpp" "$lib64" -o "$dstDll" -ldwmapi -luser32 -lgdi32 -lkernel32 -lole32 "-Wl,--export-all-symbols" 2>&1 | ForEach-Object { Log "clang++: $_" }
                if ($LASTEXITCODE -ne 0) {
                    Log "WARNING: Compilation returned exit code $LASTEXITCODE. Compile local@liquid-glass-system.wh.cpp in Windhawk UI."
                }
            } else {
                Log "NOTE: Windhawk compiler/lib not found; compile local@liquid-glass-system.wh.cpp manually in Windhawk UI."
            }
        }
    }

    $modKey = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\local@liquid-glass-system"
    if (-not (Test-Path $modKey)) { New-Item -Path $modKey -Force | Out-Null }
    if (Test-Path $dstDll) {
        Set-ItemProperty -Path $modKey -Name "LibraryFileName" -Value "local@liquid-glass-system_2.0.0_720001.dll" -Type String
    } else {
        $existingLib = (Get-ItemProperty -Path $modKey -Name "LibraryFileName" -ErrorAction SilentlyContinue).LibraryFileName
        if (-not $existingLib) {
            Log "NOTE: No DLL yet for local@liquid-glass-system; settings staged. Compile the mod in Windhawk UI to activate."
        }
    }
    Set-ItemProperty -Path $modKey -Name "Version" -Value "2.0.0" -Type String
    Set-ItemProperty -Path $modKey -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $modKey -Name "Architecture" -Value "x86-64" -Type String
    Set-ItemProperty -Path $modKey -Name "Include" -Value "StartMenuExperienceHost.exe|SearchHost.exe|ShellHost.exe|ShellExperienceHost.exe|explorer.exe|rundll32.exe" -Type String
    Set-ItemProperty -Path $modKey -Name "SettingsChangeTime" -Value $unixNow -Type DWord

    $modSet = Join-Path $modKey "Settings"
    Reset-SettingsKey $modSet
    Set-ItemProperty -Path $modSet -Name "enableSpecularPulse" -Value 1 -Type DWord
    Set-ItemProperty -Path $modSet -Name "enableExplorerRoundDark" -Value 1 -Type DWord
    Set-ItemProperty -Path $modSet -Name "enablePopupBlur" -Value 1 -Type DWord
    Set-ItemProperty -Path $modSet -Name "enableDialogGlass" -Value 1 -Type DWord
    Set-ItemProperty -Path $modSet -Name "springStiffness" -Value 520 -Type DWord
    Set-ItemProperty -Path $modSet -Name "springDamping" -Value 12 -Type DWord
    Set-ItemProperty -Path $modSet -Name "animationDurationMs" -Value 520 -Type DWord
    Set-ItemProperty -Path $modSet -Name "causticColorHex" -Value "FFFFFF" -Type String
    Set-ItemProperty -Path $modSet -Name "settledRimColorHex" -Value "888888" -Type String
    Log "Installed local@liquid-glass-system v2.0.0"
} catch {
    Log "ERROR local@liquid-glass-system v2.0.0: $_"
}

# 2. Update windows-11-notification-center-styler (Sonora Media card + Quick Settings + Notification Center, ZERO blue)
try {
    $ncMod = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\windows-11-notification-center-styler"
    $ncSet = Join-Path $ncMod "Settings"
    Set-ItemProperty -Path $ncMod -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $ncMod -Name "SettingsChangeTime" -Value $unixNow -Type DWord
    Reset-SettingsKey $ncSet

    $ncProps = [ordered]@{
        "theme"                        = "TranslucentShell"
        "themeResourceVariables[0]"    = ""
        "styleConstants[0]"            = "CommonBgBrush=$glassBg"
        "styleConstants[1]"            = "BorderBrush=$liquidRim"
        "styleConstants[2]"            = "thumbnailImageSize=240"
        "styleConstants[3]"            = "RevealBg=$revealBg"
        "styleConstants[4]"            = "RevealBorder=$revealBorder"
        "styleConstants[5]"            = "RevealAura=$revealAura"
        "controlStyles[0].target"      = "Grid#NotificationCenterGrid"
        "controlStyles[0].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[0].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[0].styles[2]"   = "BorderThickness=1.2"
        "controlStyles[0].styles[3]"   = "CornerRadius=18"
        "controlStyles[1].target"      = "Grid#CalendarCenterGrid"
        "controlStyles[1].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[1].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[1].styles[2]"   = "BorderThickness=1.2"
        "controlStyles[1].styles[3]"   = "CornerRadius=18"
        "controlStyles[2].target"      = "Grid#ControlCenterRegion"
        "controlStyles[2].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[2].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[2].styles[2]"   = "BorderThickness=1.2"
        "controlStyles[2].styles[3]"   = "CornerRadius=18"
        "controlStyles[3].target"      = "Windows.UI.Xaml.Controls.Grid#MediaTransportControlsRegion"
        "controlStyles[3].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[3].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[3].styles[2]"   = "BorderThickness=1.2"
        "controlStyles[3].styles[3]"   = "CornerRadius=18"
        "controlStyles[4].target"      = "ControlCenter.MediaTransportControls#MediaTransportControls > Windows.UI.Xaml.Controls.Grid#MediaTransportControlsRegion"
        "controlStyles[4].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[4].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[4].styles[2]"   = "BorderThickness=1.2"
        "controlStyles[4].styles[3]"   = "CornerRadius=18"
        "controlStyles[5].target"      = "Border#ItemOpaquePlating"
        "controlStyles[5].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[5].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[5].styles[2]"   = "BorderThickness=1"
        "controlStyles[5].styles[3]"   = "CornerRadius=14"
        "controlStyles[5].styles[4]"   = 'Background@PointerOver:=$RevealBg'
        "controlStyles[5].styles[5]"   = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[6].target"      = "Border#ToastBackgroundBorder, Border#ToastBackgroundBorder2"
        "controlStyles[6].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[6].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[6].styles[2]"   = "BorderThickness=1"
        "controlStyles[6].styles[3]"   = "CornerRadius=16"
        "controlStyles[7].target"      = "Border#JumpListRestyledAcrylic, MenuFlyoutPresenter > Border"
        "controlStyles[7].styles[0]"   = 'Background:=$CommonBgBrush'
        "controlStyles[7].styles[1]"   = 'BorderBrush:=$BorderBrush'
        "controlStyles[7].styles[2]"   = "BorderThickness=1"
        "controlStyles[7].styles[3]"   = "CornerRadius=16"
        "controlStyles[8].target"      = "Grid#MediaTransportControlsRoot, Windows.UI.Xaml.Controls.Grid#L1Grid > Border, ContentPresenter#PageContent, ContentPresenter#PageContent > Grid > Border"
        "controlStyles[8].styles[0]"   = "Background=Transparent"
        "controlStyles[9].target"      = "QuickActions.ControlCenter.AccessibleWindow#PageWindow > ContentPresenter > Grid#FullScreenPageRoot, QuickActions.ControlCenter.AccessibleWindow#PageWindow > ContentPresenter > Grid#FullScreenPageRoot > ContentPresenter#PageHeader"
        "controlStyles[9].styles[0]"   = "Background=Transparent"
        "controlStyles[10].target"     = "ScrollViewer#CalendarControlScrollViewer, Border#CalendarHeaderMinimizedOverlay, ActionCenter.FocusSessionControl#FocusSessionControl > Grid#FocusGrid, ScrollViewer#ListContent, ActionCenter.FlexibleToastView#FlexibleNormalToastView"
        "controlStyles[10].styles[0]"  = "Background=Transparent"
        "controlStyles[11].target"     = "GridViewItem > Windows.UI.Xaml.Controls.Primitives.ListViewItemPresenter#Root > ContentControl > ContentPresenter > Grid > Grid > ControlCenter.PaginatedToggleButton#ToggleButton"
        "controlStyles[11].styles[0]"  = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[11].styles[1]"  = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.04" ScaleY="1.04"/>'
        "controlStyles[11].styles[2]"  = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.93" ScaleY="0.93"/>'
        "controlStyles[11].styles[3]"  = 'BorderBrush@Normal:=$RevealAura'
        "controlStyles[11].styles[4]"  = 'Background@PointerOver:=$RevealBg'
        "controlStyles[11].styles[5]"  = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[12].target"     = "ControlCenter.MediaTransportControls#MediaTransportControls Button > ContentPresenter@CommonStates"
        "controlStyles[12].styles[0]"  = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[12].styles[1]"  = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.08" ScaleY="1.08"/>'
        "controlStyles[12].styles[2]"  = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.91" ScaleY="0.91"/>'
        "controlStyles[12].styles[3]"  = 'Background@PointerOver:=$RevealBg'
        "controlStyles[12].styles[4]"  = 'BorderBrush@PointerOver:=$RevealBorder'
    }
    foreach ($k in $ncProps.Keys) {
        Set-ItemProperty -Path $ncSet -Name $k -Value $ncProps[$k] -Type String
    }
    Log "Updated windows-11-notification-center-styler (TranslucentShell neutral + inner opaque killers)"
} catch {
    Log "ERROR notification-center-styler: $_"
}

# 3. Update windows-11-taskbar-styler (Sonora tooltip + hover flyouts + Volume OSD + water bounce, ZERO blue)
try {
    $tbMod = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\windows-11-taskbar-styler"
    $tbSet = Join-Path $tbMod "Settings"
    Set-ItemProperty -Path $tbMod -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $tbMod -Name "SettingsChangeTime" -Value $unixNow -Type DWord
    Reset-SettingsKey $tbSet

    Set-ItemProperty -Path $tbSet -Name "theme" -Value "WindowGlass_variant_FullLength" -Type String
    Set-ItemProperty -Path $tbSet -Name "clickThroughTaskbar" -Value 0 -Type DWord
    Set-ItemProperty -Path $tbSet -Name "xamlDiagnosticsHandling" -Value "alert" -Type String
    Set-ItemProperty -Path $tbSet -Name "themeResourceVariables[0]" -Value "" -Type String

    $tbProps = [ordered]@{
        "styleConstants[0]"          = "Background=$glassBg"
        "styleConstants[1]"          = "BorderBrush=$liquidRim"
        "styleConstants[2]"          = "RevealBg=$revealBg"
        "styleConstants[3]"          = "RevealBorder=$revealBorder"
        "styleConstants[4]"          = "RevealAura=$revealAura"
        "controlStyles[0].target"    = "Windows.UI.Xaml.Controls.Grid#ConfirmatorMainGrid"
        "controlStyles[0].styles[0]" = 'Background:=$Background'
        "controlStyles[0].styles[1]" = 'BorderBrush:=$BorderBrush'
        "controlStyles[0].styles[2]" = "BorderThickness=1.2"
        "controlStyles[0].styles[3]" = "CornerRadius=20"
        "controlStyles[1].target"    = "Windows.UI.Xaml.Controls.ToolTip > Windows.UI.Xaml.Controls.ContentPresenter#LayoutRoot"
        "controlStyles[1].styles[0]" = 'Background:=$Background'
        "controlStyles[1].styles[1]" = 'BorderBrush:=$BorderBrush'
        "controlStyles[1].styles[2]" = "BorderThickness=1"
        "controlStyles[1].styles[3]" = "CornerRadius=14"
        "controlStyles[2].target"    = "Windows.UI.Xaml.Controls.Grid#HoverFlyoutGrid > Windows.UI.Xaml.Controls.Border#HoverFlyoutBackground"
        "controlStyles[2].styles[0]" = 'Background:=$Background'
        "controlStyles[2].styles[1]" = 'BorderBrush:=$BorderBrush'
        "controlStyles[2].styles[2]" = "BorderThickness=1"
        "controlStyles[2].styles[3]" = "CornerRadius=16"
        "controlStyles[3].target"    = "MenuFlyoutPresenter > Border"
        "controlStyles[3].styles[0]" = 'Background:=$Background'
        "controlStyles[3].styles[1]" = 'BorderBrush:=$BorderBrush'
        "controlStyles[3].styles[2]" = "BorderThickness=1"
        "controlStyles[3].styles[3]" = "CornerRadius=16"
        "controlStyles[4].target"    = "Taskbar.TaskListButtonPanel@CommonStates, Taskbar.TaskListLabeledButtonPanel@CommonStates"
        "controlStyles[4].styles[0]" = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[4].styles[1]" = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.08" ScaleY="1.08"/>'
        "controlStyles[4].styles[2]" = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.90" ScaleY="0.90"/>'
        "controlStyles[5].target"    = "Taskbar.TaskListButtonPanel@CommonStates > Border#BackgroundElement, Taskbar.TaskListLabeledButtonPanel@CommonStates > Border#BackgroundElement, Taskbar.TaskListButtonPanel@CommonStates > Grid > Border#BackgroundElement"
        "controlStyles[5].styles[0]" = 'BorderBrush@Normal:=$RevealAura'
        "controlStyles[5].styles[1]" = 'Background@PointerOver:=$RevealBg'
        "controlStyles[5].styles[2]" = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[5].styles[3]" = "BorderThickness=1"
        "controlStyles[5].styles[4]" = "CornerRadius=10"
    }
    foreach ($k in $tbProps.Keys) {
        Set-ItemProperty -Path $tbSet -Name $k -Value $tbProps[$k] -Type String
    }
    Log "Updated windows-11-taskbar-styler (neutral tooltip + hover flyout + bounce icons)"
} catch {
    Log "ERROR taskbar-styler: $_"
}

# 4. Update windows-11-start-menu-styler (Neutral 70%/30% + Start hover Reveal spotlight + Search water-ripple & bounce, ZERO blue)
try {
    $smMod = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\windows-11-start-menu-styler"
    $smSet = Join-Path $smMod "Settings"
    Set-ItemProperty -Path $smMod -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $smMod -Name "SettingsChangeTime" -Value $unixNow -Type DWord
    Reset-SettingsKey $smSet

    $searchJs = @'
(() => {
  if (window.__lgInit7) return;
  window.__lgInit7 = true;
  document.getElementById('lg-specular-overlay')?.remove();
  document.getElementById('lg-fx-style')?.remove();
  document.querySelectorAll('.lg-ripple').forEach(el => el.remove());

  const TIP_HIDE_SEL = '.MouseHoverTooltip::before, .MouseHoverTooltip::after, .scopes-list .itemTooltip .scope-tile.focusable::before, .scopes-list .itemTooltip .scope-tile.focusable::after, .scopes-list .singlePaneTooltip .scope-tile.focusable::before, .scopes-list .singlePaneTooltip .scope-tile.focusable::after, [role="tooltip"]:not(#lg-tooltip), .tooltip:not(#lg-tooltip), .b_tooltip:not(#lg-tooltip), .toolTipBubble:not(#lg-tooltip)';

  const st = document.createElement('style');
  st.id = 'lg-fx-style';
  st.textContent = `@keyframes lgSheen { 0% { transform: translateX(-120%) skewX(-18deg); opacity: 0; } 25% { opacity: 0.36; } 100% { transform: translateX(160%) skewX(-18deg); opacity: 0; } }
@keyframes lgEnter { 0% { opacity: 0; transform: translateY(10px) scale(0.975); } 65% { opacity: 1; transform: translateY(-2px) scale(1.008); } 100% { opacity: 1; transform: none; } }
#qfContainer, .mainContainer { animation: lgEnter 0.44s cubic-bezier(0.22, 1.4, 0.36, 1) 1; }
#lg-sheen-bar { position: fixed; top: 0; left: 0; width: 38%; height: 100%; pointer-events: none; z-index: 9998; background: linear-gradient(90deg, transparent, rgba(255,255,255,0.07), rgba(255,255,255,0.09), transparent); animation: lgSheen 0.85s cubic-bezier(0.22, 1, 0.36, 1) 1 forwards; }
#lg-tooltip { position: fixed; display: none; max-width: 280px; padding: 5px 10px; font-size: 12px; line-height: 1.35; color: rgba(255, 255, 255, 0.96); background: rgba(24, 24, 24, 0.76); backdrop-filter: blur(18px) saturate(1.3); -webkit-backdrop-filter: blur(18px) saturate(1.3); border: 1px solid rgba(255, 255, 255, 0.28); border-radius: 10px; box-shadow: 0 6px 20px rgba(0,0,0,0.34), inset 0 1px 0 rgba(255,255,255,0.36); pointer-events: none; z-index: 10001; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
${TIP_HIDE_SEL} { display: none !important; content: none !important; opacity: 0 !important; visibility: hidden !important; pointer-events: none !important; }
@media (prefers-reduced-motion: reduce) { #lg-sheen-bar, #qfContainer, .mainContainer { animation: none !important; opacity: 1 !important; transform: none !important; } }`;
  (document.head || document.documentElement).appendChild(st);

  const addLayers = () => {
    if (!document.body) return;
    document.getElementById('lg-specular-overlay')?.remove();
    if (!document.getElementById('lg-sheen-bar')) {
      const sh = document.createElement('div');
      sh.id = 'lg-sheen-bar';
      document.body.appendChild(sh);
    }
    if (!document.getElementById('lg-tooltip')) {
      const tt = document.createElement('div');
      tt.id = 'lg-tooltip';
      document.body.appendChild(tt);
    }
  };
  addLayers();

  const isMenuOpen = () => !!document.querySelector('#menuContainer.show');

  const stripTitleOnNode = (el) => {
    if (!el || el.nodeType !== 1 || el.id === 'lg-tooltip') return;
    for (const attr of ['title', 'data-tooltip']) {
      if (el.hasAttribute(attr)) {
        const val = el.getAttribute(attr);
        if (val && val.trim()) {
          if (!el.hasAttribute('data-lg-tip')) el.setAttribute('data-lg-tip', val);
          if (!el.hasAttribute('aria-label')) el.setAttribute('aria-label', val);
        }
        el.removeAttribute(attr);
      }
    }
  };

  const stripAllTitles = (root) => {
    if (!root || root.nodeType !== 1) return;
    stripTitleOnNode(root);
    root.querySelectorAll?.('[title], [data-tooltip]').forEach(stripTitleOnNode);
  };

  let tipTimer = null;
  let tipTarget = null;
  const hideTip = () => {
    if (tipTimer) { clearTimeout(tipTimer); tipTimer = null; }
    tipTarget = null;
    const tt = document.getElementById('lg-tooltip');
    if (tt) tt.style.display = 'none';
  };
  const positionTip = (tt, x, y) => {
    const pad = 10;
    const w = tt.offsetWidth || 120;
    const h = tt.offsetHeight || 28;
    let left = x + 12;
    let top = y + 18;
    if (left + w + pad > window.innerWidth) left = Math.max(pad, window.innerWidth - w - pad);
    if (top + h + pad > window.innerHeight) top = Math.max(pad, y - h - 10);
    tt.style.left = left + 'px';
    tt.style.top = top + 'px';
  };
  const resolveTipHolder = (el) => {
    let cur = el;
    while (cur && cur !== document.body && cur.nodeType === 1) {
      stripTitleOnNode(cur);
      if (cur.hasAttribute('data-lg-tip')) return cur;
      cur = cur.parentElement;
    }
    return null;
  };
  const isSafeTooltipNode = (node, activeTarget) => {
    if (!node || node.nodeType !== 1 || node.id === 'lg-tooltip') return false;
    if (activeTarget && (node === activeTarget || node.contains(activeTarget) || activeTarget.contains(node))) return false;
    if (node.closest('[role="menu"], .contextMenu')) return false;
    if (node.querySelector('button, a, input, [role="menuitem"]')) return false;
    const txt = (node.textContent || '').trim();
    return txt.length <= 80;
  };
  const suppressDuplicateTooltips = (activeTarget) => {
    if (activeTarget && activeTarget.getAttribute) {
      const desc = activeTarget.getAttribute('aria-describedby');
      if (desc) {
        desc.split(/\s+/).forEach(id => {
          if (!id) return;
          const node = document.getElementById(id);
          if (isSafeTooltipNode(node, activeTarget)) {
            node.style.setProperty('display', 'none', 'important');
            node.style.setProperty('visibility', 'hidden', 'important');
          }
        });
      }
    }
    document.querySelectorAll('[role="tooltip"], .toolTipBubble, [class*="tooltip" i], [id*="tooltip" i]').forEach(node => {
      if (isSafeTooltipNode(node, activeTarget)) {
        node.style.setProperty('display', 'none', 'important');
        node.style.setProperty('visibility', 'hidden', 'important');
      }
    });
  };

  stripAllTitles(document.documentElement);
  suppressDuplicateTooltips(null);

  const observer = new MutationObserver((mutations) => {
    for (const m of mutations) {
      if (m.type === 'attributes') {
        if (m.attributeName === 'title' || m.attributeName === 'data-tooltip') {
          stripTitleOnNode(m.target);
        } else if (m.attributeName === 'class' && m.target.id === 'menuContainer' && m.target.classList.contains('show')) {
          hideTip();
        }
      } else if (m.type === 'childList') {
        m.addedNodes.forEach(n => {
          if (n.nodeType === 1) {
            stripAllTitles(n);
            if (isSafeTooltipNode(n, tipTarget) && (n.getAttribute('role') === 'tooltip' || /tooltip/i.test(n.className?.toString?.() || '') || /tooltip/i.test(n.id || ''))) {
              n.style.setProperty('display', 'none', 'important');
              n.style.setProperty('visibility', 'hidden', 'important');
            }
          }
        });
      }
    }
    if (isMenuOpen()) { hideTip(); return; }
    if (tipTarget) suppressDuplicateTooltips(tipTarget);
  });
  const startObs = () => {
    addLayers();
    stripAllTitles(document.documentElement);
    if (document.body) {
      observer.observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['title', 'data-tooltip', 'class'] });
    }
  };
  if (document.body) startObs();
  else document.addEventListener('DOMContentLoaded', startObs, { once: true });

  document.addEventListener('pointermove', (e) => {
    if (isMenuOpen()) { hideTip(); return; }
    const tt = document.getElementById('lg-tooltip');
    if (tt && tt.style.display === 'block') positionTip(tt, e.clientX, e.clientY);
  }, { passive: true });

  document.addEventListener('pointerover', (e) => {
    if (isMenuOpen()) { hideTip(); return; }
    const holder = resolveTipHolder(e.target);
    if (!holder) { hideTip(); return; }
    if (holder === tipTarget) return;
    hideTip();
    tipTarget = holder;
    suppressDuplicateTooltips(holder);
    const text = holder.getAttribute('data-lg-tip');
    if (!text) return;
    const mx = e.clientX, my = e.clientY;
    tipTimer = setTimeout(() => {
      if (isMenuOpen()) { hideTip(); return; }
      const tt = document.getElementById('lg-tooltip');
      if (!tt || tipTarget !== holder) return;
      suppressDuplicateTooltips(holder);
      tt.textContent = text;
      tt.style.display = 'block';
      positionTip(tt, mx, my);
    }, 360);
  }, { passive: true });

  document.addEventListener('pointerout', (e) => {
    if (tipTarget && (!e.relatedTarget || !tipTarget.contains(e.relatedTarget))) {
      hideTip();
    }
  }, { passive: true });

  document.addEventListener('pointerdown', hideTip, { passive: true });
  document.addEventListener('click', hideTip, { passive: true });
  window.addEventListener('blur', hideTip, { passive: true });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) { hideTip(); return; }
    document.getElementById('lg-specular-overlay')?.remove();
    stripAllTitles(document.documentElement);
    suppressDuplicateTooltips(null);
    const sh = document.getElementById('lg-sheen-bar');
    if (sh) {
      sh.style.animation = 'none';
      void sh.offsetWidth;
      sh.style.animation = 'lgSheen 0.85s cubic-bezier(0.22, 1, 0.36, 1) 1 forwards';
    }
    const root = document.querySelector('#qfContainer, .mainContainer');
    if (root) {
      root.style.animation = 'none';
      void root.offsetWidth;
      root.style.animation = 'lgEnter 0.44s cubic-bezier(0.22, 1.4, 0.36, 1) 1';
    }
  });
})();
'@

    $smProps = [ordered]@{
        "theme"                       = "TranslucentStartMenu"
        "disableNewStartMenuLayout"   = ""
        "themeResourceVariables[0]"   = ""
        "styleConstants[0]"           = "CommonBgBrush=$glassBg"
        "styleConstants[1]"           = "LiquidRim=$liquidRim"
        "styleConstants[2]"           = "TileHoverBg=$tileHoverBg"
        "styleConstants[3]"           = "RevealBorder=$revealBorder"
        "styleConstants[4]"           = "RevealAura=$revealAura"
        "controlStyles[0].target"     = "Border#BorderElement"
        "controlStyles[0].styles[0]"  = 'Background:=$CommonBgBrush'
        "controlStyles[0].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[0].styles[2]"  = "BorderThickness=1"
        "controlStyles[0].styles[3]"  = "CornerRadius=14"
        "controlStyles[1].target"     = "Border#TaskbarSearchBackground"
        "controlStyles[1].styles[0]"  = 'Background:=$CommonBgBrush'
        "controlStyles[1].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[1].styles[2]"  = "BorderThickness=1"
        "controlStyles[1].styles[3]"  = "CornerRadius=18"
        "controlStyles[2].target"     = "MenuFlyoutPresenter > Border"
        "controlStyles[2].styles[0]"  = 'Background:=$CommonBgBrush'
        "controlStyles[2].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[2].styles[2]"  = "BorderThickness=1"
        "controlStyles[2].styles[3]"  = "CornerRadius=14"
        "controlStyles[3].target"     = "Button#ShowAllAppsButton > ContentPresenter@CommonStates"
        "controlStyles[3].styles[0]"  = 'Background@Normal:=$CommonBgBrush'
        "controlStyles[3].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[3].styles[2]"  = "BorderThickness=1"
        "controlStyles[3].styles[3]"  = 'Background@PointerOver:=$TileHoverBg'
        "controlStyles[3].styles[4]"  = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[3].styles[5]"  = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[3].styles[6]"  = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.03" ScaleY="1.03"/>'
        "controlStyles[3].styles[7]"  = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.95" ScaleY="0.95"/>'
        "controlStyles[4].target"     = "Border#AcrylicBorder, Border#AppBorder, Border#AccentAppBorder"
        "controlStyles[4].styles[0]"  = 'Background:=$CommonBgBrush'
        "controlStyles[4].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[4].styles[2]"  = "BorderThickness=1.2"
        "controlStyles[4].styles[3]"  = "CornerRadius=18"
        "controlStyles[5].target"     = "Cortana.UI.Views.TaskbarSearchPage > Grid#RootGrid, Grid#WebViewGrid"
        "controlStyles[5].styles[0]"  = "Background=Transparent"
        "controlStyles[6].target"     = "Border#ContentBorder@CommonStates > Grid#DroppedFlickerWorkaroundWrapper > Border#BackgroundBorder, Border#ContentBorder@CommonStates > Grid#DroppedFlickerWorkaroundWrapper > Border, Border#ContentBorder@CommonStates > Grid > Border#BackgroundBorder"
        "controlStyles[6].styles[0]"  = 'Background@Normal:=Transparent'
        "controlStyles[6].styles[1]"  = 'BorderBrush@Normal:=$RevealAura'
        "controlStyles[6].styles[2]"  = 'Background@PointerOver:=$TileHoverBg'
        "controlStyles[6].styles[3]"  = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[6].styles[4]"  = 'Background@Pressed:=$TileHoverBg'
        "controlStyles[6].styles[5]"  = 'BorderBrush@Pressed:=$RevealBorder'
        "controlStyles[6].styles[6]"  = "BorderThickness=1"
        "controlStyles[6].styles[7]"  = "CornerRadius=12"
        "controlStyles[7].target"     = "Border#BackgroundBorder"
        "controlStyles[7].styles[0]"  = 'BackgroundTransition:=<BrushTransition Duration="0:0:0.10" />'
        "controlStyles[8].target"     = "Button > Grid@CommonStates > Border#BackgroundBorder, StartDocked.NavigationPaneButton > Grid@CommonStates > Border#BackgroundBorder, StartDocked.AppListViewItem > Grid@CommonStates > Border#BackgroundBorder, ListViewItem > Grid@CommonStates > Border#BorderBackground"
        "controlStyles[8].styles[0]"  = 'BorderBrush@Normal:=$RevealAura'
        "controlStyles[8].styles[1]"  = 'Background@PointerOver:=$TileHoverBg'
        "controlStyles[8].styles[2]"  = 'BorderBrush@PointerOver:=$RevealBorder'
        "controlStyles[8].styles[3]"  = "BorderThickness=1"
        "controlStyles[8].styles[4]"  = "CornerRadius=12"
        "controlStyles[9].target"     = "Border#ContentBorder@CommonStates"
        "controlStyles[9].styles[0]"  = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[9].styles[1]"  = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.03" ScaleY="1.03"/>'
        "controlStyles[9].styles[2]"  = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.95" ScaleY="0.95"/>'
        "webContentStyles[0].target"    = "html, body, #root, .mainContainer, .mainPage, .rootGrid, #qfContainer, #qfTop, .zeroInput, .leftPane, .rightPane, .topResults, .groupContainer, #suggestionGroup, .leftPaneZIsuggestions, .previewPane, #qfPreviewPane, .suggDetailsContainer"
        "webContentStyles[0].styles[0]" = "background: transparent !important"
        "webContentStyles[0].styles[1]" = "background-color: transparent !important"
        "webContentStyles[0].styles[2]" = "box-shadow: none !important"
        "webContentStyles[1].target"    = "*"
        "webContentStyles[1].styles[0]" = "transition: transform 0.36s cubic-bezier(0.22, 1.4, 0.36, 1), background-color 0.20s ease, box-shadow 0.24s ease, border-color 0.22s ease !important"
        "webContentStyles[1].styles[1]" = "scrollbar-width: none !important"
        "webContentStyles[2].target"    = '.suggsList, .groupContainer:nth-of-type(2) .suggsList, div[data-region="QuickActionList"] .suggsList, div[data-region="TrendingWebSearches"] .suggsList'
        "webContentStyles[2].styles[0]" = "background: rgba(30, 30, 30, 0.30) !important"
        "webContentStyles[2].styles[1]" = "border: 1px solid rgba(255, 255, 255, 0.26) !important"
        "webContentStyles[2].styles[2]" = "border-radius: 20px !important"
        "webContentStyles[2].styles[3]" = "backdrop-filter: blur(9px) saturate(1.25) !important"
        "webContentStyles[2].styles[4]" = "box-shadow: inset 0 1px 0 rgba(255,255,255,0.48), inset 0 -10px 20px -14px rgba(255,255,255,0.16) !important"
        "webContentStyles[2].styles[5]" = "overflow: hidden !important"
        "webContentStyles[2].styles[6]" = "padding: 8px !important"
        "webContentStyles[2].styles[7]" = "box-sizing: border-box !important"
        "webContentStyles[3].target"    = 'div[data-region="TopApps"] .suggestion, .quickSearch, div[data-region="QuickActionList"] .suggestion, .scope-tile__button'
        "webContentStyles[3].styles[0]" = "background: rgba(30, 30, 30, 0.30) !important"
        "webContentStyles[3].styles[1]" = "border: 1px solid rgba(255, 255, 255, 0.24) !important"
        "webContentStyles[3].styles[2]" = "border-radius: 16px !important"
        "webContentStyles[3].styles[3]" = "backdrop-filter: blur(9px) saturate(1.25) !important"
        "webContentStyles[3].styles[4]" = "box-shadow: inset 0 1px 0 rgba(255,255,255,0.42) !important"
        "webContentStyles[3].styles[5]" = "box-sizing: border-box !important"
        "webContentStyles[3].styles[6]" = "width: auto !important"
        "webContentStyles[4].target"    = '.leftPane .suggestion, .leftPaneZIsuggestions .suggestion'
        "webContentStyles[4].styles[0]" = "background: transparent !important"
        "webContentStyles[4].styles[1]" = "border: 1px solid transparent !important"
        "webContentStyles[4].styles[2]" = "border-radius: 14px !important"
        "webContentStyles[4].styles[3]" = "box-sizing: border-box !important"
        "webContentStyles[4].styles[4]" = "margin: 2px 0 !important"
        "webContentStyles[4].styles[5]" = "width: 100% !important"
        "webContentStyles[4].styles[6]" = "max-width: 100% !important"
        "webContentStyles[5].target"    = '.leftPane .suggestion:hover, .leftPaneZIsuggestions .suggestion:hover'
        "webContentStyles[5].styles[0]" = "background: rgba(255, 255, 255, 0.09) !important"
        "webContentStyles[5].styles[1]" = "border: 1px solid rgba(255, 255, 255, 0.34) !important"
        "webContentStyles[5].styles[2]" = "transform: scale(1.008) !important"
        "webContentStyles[5].styles[3]" = "box-shadow: 0 4px 12px rgba(0,0,0,0.18), inset 0 1px 0 rgba(255,255,255,0.42) !important"
        "webContentStyles[6].target"    = 'div[data-region="TopApps"] .suggestion:hover, .quickSearch:hover, div[data-region="QuickActionList"] .suggestion:hover'
        "webContentStyles[6].styles[0]" = "background: rgba(255, 255, 255, 0.10) !important"
        "webContentStyles[6].styles[1]" = "border-color: rgba(255, 255, 255, 0.36) !important"
        "webContentStyles[6].styles[2]" = "transform: scale(1.02) !important"
        "webContentStyles[6].styles[3]" = "box-shadow: 0 4px 14px rgba(0,0,0,0.20), inset 0 1px 0 rgba(255,255,255,0.45) !important"
        "webContentStyles[7].target"    = '.suggestion:active, div[data-region="TopApps"] .suggestion:active'
        "webContentStyles[7].styles[0]" = "transform: scale(0.96) !important"
        "webContentStyles[8].target"    = ".groupTitle, .groupHeader"
        "webContentStyles[8].styles[0]" = "color: rgba(248, 248, 248, 0.94) !important"
        "webContentStyles[8].styles[1]" = "background: transparent !important"
        "webContentStyles[9].target"    = ".suggContainer"
        "webContentStyles[9].styles[0]" = "background: transparent !important"
        "webContentStyles[9].styles[1]" = "border: none !important"
        "webContentStyles[9].styles[2]" = "box-shadow: none !important"
        "webContentStyles[9].styles[3]" = "margin: 0 !important"
        "webContentStyles[9].styles[4]" = "padding: 0 !important"
        "webContentStyles[9].styles[5]" = "box-sizing: border-box !important"
        "webContentStyles[9].styles[6]" = "max-width: 100% !important"
        "webContentStyles[10].target"    = "#menuContainer, .darkTheme #menuContainer"
        "webContentStyles[10].styles[0]" = "background: rgba(24, 24, 24, 0.72) !important"
        "webContentStyles[10].styles[1]" = "background-color: rgba(24, 24, 24, 0.72) !important"
        "webContentStyles[10].styles[2]" = "backdrop-filter: blur(26px) saturate(1.35) !important"
        "webContentStyles[10].styles[3]" = "-webkit-backdrop-filter: blur(26px) saturate(1.35) !important"
        "webContentStyles[10].styles[4]" = "border: 1px solid rgba(255, 255, 255, 0.24) !important"
        "webContentStyles[10].styles[5]" = "border-radius: 16px !important"
        "webContentStyles[10].styles[6]" = "box-shadow: 0 14px 36px rgba(0,0,0,0.52), inset 0 1px 0 rgba(255,255,255,0.34) !important"
        "webContentStyles[10].styles[7]" = "overflow: hidden !important"
        "webContentStyles[11].target"    = '.contextMenu, ul.contextMenu, #root.darkTheme:not(.fileExplorer) .contextMenu, .darkTheme ul.contextMenu, [role="menu"]'
        "webContentStyles[11].styles[0]" = "background: transparent !important"
        "webContentStyles[11].styles[1]" = "background-color: transparent !important"
        "webContentStyles[11].styles[2]" = "backdrop-filter: none !important"
        "webContentStyles[11].styles[3]" = "-webkit-backdrop-filter: none !important"
        "webContentStyles[11].styles[4]" = "border: none !important"
        "webContentStyles[11].styles[5]" = "border-radius: 16px !important"
        "webContentStyles[11].styles[6]" = "box-shadow: none !important"
        "webContentStyles[11].styles[7]" = "animation: none !important"
        "webContentStyles[12].target"    = "ul.contextMenu::before, .contextMenu::before, .darkTheme .contextMenu::before, .contextMenu::after, .darkTheme .contextMenu::after"
        "webContentStyles[12].styles[0]" = "display: none !important"
        "webContentStyles[12].styles[1]" = "background: transparent !important"
        "webContentStyles[13].target"    = '.contextMenu .menuItem, ul.contextMenu li, [role="menuitem"]'
        "webContentStyles[13].styles[0]" = "background: transparent !important"
        "webContentStyles[13].styles[1]" = "border-radius: 10px !important"
        "webContentStyles[13].styles[2]" = "transition: transform 0.30s cubic-bezier(0.22, 1.4, 0.36, 1), background-color 0.18s ease !important"
        "webContentStyles[14].target"    = '.contextMenu .menuItem:hover, ul.contextMenu li:hover, [role="menuitem"]:hover'
        "webContentStyles[14].styles[0]" = "background: rgba(255, 255, 255, 0.10) !important"
        "webContentStyles[14].styles[1]" = "transform: scale(1.02) !important"
        "webContentStyles[14].styles[2]" = "box-shadow: inset 0 1px 0 rgba(255,255,255,0.38) !important"
        "webContentStyles[15].target"    = '.MouseHoverTooltip::before, .MouseHoverTooltip::after, .scopes-list .itemTooltip .scope-tile.focusable::before, .scopes-list .itemTooltip .scope-tile.focusable::after, .scopes-list .singlePaneTooltip .scope-tile.focusable::before, .scopes-list .singlePaneTooltip .scope-tile.focusable::after, [role="tooltip"]:not(#lg-tooltip), .tooltip:not(#lg-tooltip), .b_tooltip:not(#lg-tooltip), .toolTipBubble:not(#lg-tooltip)'
        "webContentStyles[15].styles[0]" = "display: none !important"
        "webContentStyles[15].styles[1]" = "content: none !important"
        "webContentStyles[15].styles[2]" = "opacity: 0 !important"
        "webContentStyles[15].styles[3]" = "visibility: hidden !important"
        "webContentStyles[15].styles[4]" = "pointer-events: none !important"
        "webContentCustomJs"          = $searchJs
    }
    foreach ($k in $smProps.Keys) {
        Set-ItemProperty -Path $smSet -Name $k -Value $smProps[$k] -Type String
    }
    Log "Updated windows-11-start-menu-styler (neutral 70/30 + Start TileHoverBg/Reveal + clean single-border Search + glass tooltip)"
} catch {
    Log "ERROR start-menu-styler: $_"
}

# 5. Update windows-11-file-explorer-styler (neutral ZERO blue + transparent container so PopupWindowSiteBridge acrylic blur shines through + bouncy pills)
try {
    $feMod = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\windows-11-file-explorer-styler"
    $feSet = Join-Path $feMod "Settings"
    Set-ItemProperty -Path $feMod -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $feMod -Name "SettingsChangeTime" -Value $unixNow -Type DWord
    Reset-SettingsKey $feSet

    Set-ItemProperty -Path $feSet -Name "theme" -Value "OS26 Liquid Glass" -Type String
    Set-ItemProperty -Path $feSet -Name "backgroundTranslucentEffect" -Value "acrylicblur" -Type String
    Set-ItemProperty -Path $feSet -Name "backgroundTranslucentEffectRegion" -Value "" -Type String
    Set-ItemProperty -Path $feSet -Name "explorerFrameContainerHeight" -Value 0 -Type DWord
    Set-ItemProperty -Path $feSet -Name "xamlDiagnosticsHandling" -Value "alert" -Type String

    $feProps = [ordered]@{
        "styleConstants[0]"           = "GlassBg=$glassBg"
        "styleConstants[1]"           = "LiquidRim=$liquidRim"
        "styleConstants[2]"           = "MenuGlass=$menuGlass"
        "styleConstants[3]"           = "PillGlass=$pillGlass"
        "themeResourceVariables[0]"   = 'AcrylicBackgroundFillColorDefaultBrush@Dark:=$MenuGlass'
        "themeResourceVariables[1]"   = 'AcrylicInAppFillColorDefaultBrush@Dark:=$MenuGlass'
        "themeResourceVariables[2]"   = 'MenuFlyoutPresenterBackground@Dark:=$MenuGlass'
        "themeResourceVariables[3]"   = 'CommandBarFlyoutCommandBarBackground@Dark:=$MenuGlass'
        "themeResourceVariables[4]"   = 'FlyoutPresenterBackground@Dark:=$MenuGlass'
        "themeResourceVariables[5]"   = 'AcrylicBackgroundFillColorBaseBrush@Dark:=$MenuGlass'
        "controlStyles[0].target"     = "Grid#HomeViewRootGrid"
        "controlStyles[0].styles[0]"  = 'Background:=$GlassBg'
        "controlStyles[0].styles[1]"  = "CornerRadius=15"
        "controlStyles[1].target"     = "FileExplorerExtensions.GalleryViewControl#GalleryViewControl > Grid"
        "controlStyles[1].styles[0]"  = 'Background:=$GlassBg'
        "controlStyles[1].styles[1]"  = "CornerRadius=15"
        "controlStyles[2].target"     = "MenuFlyoutPresenter"
        "controlStyles[2].styles[0]"  = "Background=Transparent"
        "controlStyles[2].styles[1]"  = "BorderBrush=Transparent"
        "controlStyles[2].styles[2]"  = "BorderThickness=0"
        "controlStyles[2].styles[3]"  = "CornerRadius=18"
        "controlStyles[3].target"     = "MenuFlyoutPresenter > Border"
        "controlStyles[3].styles[0]"  = 'Background:=$MenuGlass'
        "controlStyles[3].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[3].styles[2]"  = "BorderThickness=1"
        "controlStyles[3].styles[3]"  = "CornerRadius=18"
        "controlStyles[4].target"     = "Grid#OuterOverflowContentRootV2 > Grid#OverflowContentRoot > CommandBarOverflowPresenter#SecondaryItemsControl > Grid#LayoutRoot"
        "controlStyles[4].styles[0]"  = 'Background:=$MenuGlass'
        "controlStyles[4].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[4].styles[2]"  = "BorderThickness=1"
        "controlStyles[4].styles[3]"  = "CornerRadius=20"
        "controlStyles[5].target"     = "Microsoft.UI.Xaml.Controls.Primitives.CommandBarFlyoutCommandBar > Grid#LayoutRoot > Grid#OuterContentRoot > Grid#ContentRoot > Grid#PrimaryItemsRoot"
        "controlStyles[5].styles[0]"  = 'Background:=$MenuGlass'
        "controlStyles[5].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[5].styles[2]"  = "BorderThickness=1"
        "controlStyles[5].styles[3]"  = "CornerRadius=16"
        "controlStyles[6].target"     = "MenuFlyoutItem"
        "controlStyles[6].styles[0]"  = 'Background:=$PillGlass'
        "controlStyles[6].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[6].styles[2]"  = "BorderThickness=1"
        "controlStyles[6].styles[3]"  = "CornerRadius=12"
        "controlStyles[6].styles[4]"  = "Margin=4,2,4,2"
        "controlStyles[7].target"     = "ToggleMenuFlyoutItem"
        "controlStyles[7].styles[0]"  = 'Background:=$PillGlass'
        "controlStyles[7].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[7].styles[2]"  = "BorderThickness=1"
        "controlStyles[7].styles[3]"  = "CornerRadius=12"
        "controlStyles[7].styles[4]"  = "Margin=4,2,4,2"
        "controlStyles[8].target"     = "MenuFlyoutSubItem"
        "controlStyles[8].styles[0]"  = 'Background:=$PillGlass'
        "controlStyles[8].styles[1]"  = 'BorderBrush:=$LiquidRim'
        "controlStyles[8].styles[2]"  = "BorderThickness=1"
        "controlStyles[8].styles[3]"  = "CornerRadius=12"
        "controlStyles[8].styles[4]"  = "Margin=4,2,4,2"
        "controlStyles[9].target"     = "MenuFlyoutItem > Grid#LayoutRoot@CommonStates"
        "controlStyles[9].styles[0]"  = "CornerRadius=12"
        "controlStyles[9].styles[1]"  = "Background@PointerOver:=$neutralHover"
        "controlStyles[9].styles[2]"  = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[9].styles[3]"  = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.03" ScaleY="1.03"/>'
        "controlStyles[9].styles[4]"  = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.96" ScaleY="0.96"/>'
        "controlStyles[10].target"    = "CommandBarOverflowPresenter#SecondaryItemsControl"
        "controlStyles[10].styles[0]" = "Background=Transparent"
        "controlStyles[11].target"    = "Grid#OuterOverflowContentRootV2"
        "controlStyles[11].styles[0]" = "CornerRadius=20"
        "controlStyles[12].target"    = "Microsoft.UI.Xaml.Controls.AppBarButton > Grid@CommonStates"
        "controlStyles[12].styles[0]" = "RenderTransformOrigin=0.5,0.5"
        "controlStyles[12].styles[1]" = 'RenderTransform@PointerOver:=<ScaleTransform ScaleX="1.04" ScaleY="1.04"/>'
        "controlStyles[12].styles[2]" = 'RenderTransform@Pressed:=<ScaleTransform ScaleX="0.94" ScaleY="0.94"/>'
    }
    $feProps["controlStyles[9].styles[1]"] = "Background@PointerOver:=$neutralHover"
    foreach ($k in $feProps.Keys) {
        Set-ItemProperty -Path $feSet -Name $k -Value $feProps[$k] -Type String
    }
    Log "Updated windows-11-file-explorer-styler (neutral pills + bounce + PopupWindowSiteBridge backdrop compatibility)"
} catch {
    Log "ERROR file-explorer-styler: $_"
}

# 6. Update windows-animations (fluid water swell + perlin dissolve, consistent instead of random)
try {
    $waMod = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\windows-animations"
    $waSet = Join-Path $waMod "Settings"
    Set-ItemProperty -Path $waMod -Name "Disabled" -Value 0 -Type DWord
    Set-ItemProperty -Path $waMod -Name "SettingsChangeTime" -Value $unixNow -Type DWord
    Set-ItemProperty -Path $waSet -Name "minimize_restore.random_effect" -Value 0 -Type DWord
    Set-ItemProperty -Path $waSet -Name "minimize_restore.effect_style" -Value "swell" -Type String
    Set-ItemProperty -Path $waSet -Name "minimize_restore.duration_ms" -Value 340 -Type DWord
    Set-ItemProperty -Path $waSet -Name "close.random_effect" -Value 0 -Type DWord
    Set-ItemProperty -Path $waSet -Name "close.effect_style" -Value "perlin" -Type String
    Set-ItemProperty -Path $waSet -Name "close.duration_ms" -Value 420 -Type DWord
    Log "Updated windows-animations (swell 340ms + perlin 420ms)"
} catch {
    Log "ERROR windows-animations: $_"
}

# 7. Cleanly reload shell processes (do NOT kill Windhawk service unless needed; check DLL load after!)
Stop-Process -Name "SearchHost", "StartMenuExperienceHost", "ShellHost", "ShellExperienceHost" -Force -ErrorAction SilentlyContinue
Log "Stopped SearchHost, StartMenuExperienceHost, ShellHost, ShellExperienceHost"
Start-Sleep -Seconds 1
Stop-Process -Name "explorer" -Force -ErrorAction SilentlyContinue
Log "Stopped explorer"
Start-Sleep -Seconds 2
if (-not (Get-Process -Name "explorer" -ErrorAction SilentlyContinue)) {
    Start-Process "explorer.exe"
    Log "Started explorer.exe"
    Start-Sleep -Seconds 2
}

# Verify if explorer.exe loaded the v2.0.0 DLL
Start-Sleep -Seconds 2
$loaded = (Get-Process -Name explorer -ErrorAction SilentlyContinue | Select-Object -First 1).Modules | Where-Object { $_.ModuleName -like "*liquid-glass*" }
if ($loaded) {
    Log "Loaded module in explorer.exe: $($loaded.ModuleName)"
} else {
    Log "NOTE: liquid-glass DLL not yet listed in explorer.exe modules (Windhawk may need tray reload to swap v1.0.1 -> v2.0.0)."
}

Log "DONE"
exit 0
