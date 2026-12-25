# Liquid Glass System v3.1 — Standalone All-in-One for Windhawk (Windows 11)

A **100% self-contained, zero-dependency** Windhawk mod that applies a **neutral crystal Liquid Glass** aesthetic (**70% transparent / 30% blur, zero blue/cyan tint**) across the Windows 11 (24H2+) shell — **with NO other Windhawk mods or PDB symbol downloads required**.

![Windows 11 Search with Neutral Liquid Glass](screenshots/search-glass.png)

![Search Options Frosted Glass Menu](screenshots/search-options-menu.png)

## One-Click Install

1. Download the repository ZIP: **[liquid-glass-windhawk-main.zip](https://github.com/abderosa7-blip/liquid-glass-windhawk/archive/refs/heads/main.zip)**
2. Extract the folder and double-click **`Install-LiquidGlass.cmd`**.
3. Approve the standard Windows Administrator (UAC) prompt.

The installer automatically:
- Downloads and installs **Windhawk** silently if it isn't installed yet.
- Compiles and activates **only** `local@liquid-glass-system.wh.cpp` (`v3.1.0`) with **zero external mod downloads**.
- Disables conflicting official styler mods *only if already present* (so they don't compete for XAML Diagnostics). Other mods such as `windows-animations` are left untouched.
- Restarts shell hosts cleanly (`explorer.exe`, `StartMenuExperienceHost.exe`, `SearchHost.exe`, `ShellExperienceHost.exe`, `ShellHost.exe`).

## What's Styled in This Single Mod

| Shell Surface | Process | Highlights |
| --- | --- | --- |
| **Taskbar, Tooltips & Volume OSD** | `explorer.exe` | Floating rounded neutral glass bar, tooltips, hover flyouts, overflow panel, Alt+Tab, Snap picker, discrete hover bounce |
| **Start Menu** | `StartMenuExperienceHost.exe` | Unified neutral glass shell, clean borders, subtle taskbar-matched tile hover & spring bounce |
| **Windows Search (+ WebView2)** | `SearchHost.exe` | Outer glass frame, frosted readable `•••` `#menuContainer` dropdown, single rounded `Options` tooltip, zero corner spotlight |
| **Notification Center, Calendar, Quick Settings & Media** | `ShellExperienceHost.exe`, `ShellHost.exe` | Real neutral glass blur (even with Energy Saver ON), transparent inner layers, 18px corners, diagonal specular rim, bouncy controls |
| **File Explorer & Desktop Context Menus** | `explorer.exe` | WinUI 3 rounded glass tabs/address bar/toolbar/menu flyouts, neutral acrylic backdrop (`CabinetWClass`, skips Control Panel), alpha-aware GDI text |
| **Native Menus & Top-Level Dialogs** | `explorer.exe`, `rundll32.exe` | Rounded glass `#32768` / `PopupWindowSiteBridge` menus and top-level `#32770` dialogs with **under-damped spring border animation** (`#FFFFFF` → `#888888`) |

## Defaults & Customization

All settings are editable inside Windhawk (**Mods → Liquid Glass System → Settings**):
- **Transparency:** `tintOpacityPercent = 30` (**70% transparent**)
- **Blur:** `blurAmount = 9` (**~30% blur**)
- **Dynamic Inter-Window Light & Caustic Borders:** `enableDynamicLightRefraction = true`, `ambientLightStrength = 45`, `refractionStrength = 50` (100% GPU `Windows.UI.Composition` D2D1 effect graph; live ambient bloom and dual-radius light-gathering borders react to windows behind the glass while staying neutral over pure black/white).
- **Neutral Rim Colors:** `causticColorHex = "FFFFFF"`, `settledRimColorHex = "888888"` (zero blue tint)
- **Spring Physics:** `springStiffness = 520`, `springDamping = 12`, `animationDurationMs = 520`
- **Full Restore:** Disabling the mod or toggling any section cleanly restores original DWM attributes and XAML properties.

## Notes & Boundaries

- **Security:** Never hooks or modifies `consent.exe` (UAC / Secure Desktop).
- **Compatibility / Conflicts (XAML Diagnostics):** Cannot run simultaneously with other XAML Diagnostics consumers in the same shell processes (*Windows 11 Taskbar Styler*, *Windows 11 Start Menu Styler*, *Windows 11 Notification Center Styler*, *Windows 11 File Explorer Styler*, *UWPSpy*, and *TranslucentTB*). Disable those mods/tools when enabling this mod.
- **Third-party apps:** Chrome and other user apps remain solid.
- **Energy Saver:** UWP/WinUI shell surfaces (Taskbar, Start Menu, Search, Notification Center, Calendar, Quick Settings, Media) blur even when Energy Saver is ON; Windows DWM disables Win32 acrylic blur on classic File Explorer client areas while Energy Saver is ON.
- **Acknowledgements:** XAML Diagnostics TAP injection, D2D1 `CompositionEffect` blur brush, and GDI alpha text patterns follow established MIT-licensed Windhawk community techniques (notably by `m417z`).

## Support / Donaciones

Liquid Glass System is free and open source. If you'd like to support future updates, voluntary donations are welcome via PayPal:

- [Donate via PayPal](https://www.paypal.com/donate/?business=6KK84LKXZEK24&no_recurring=0&item_name=Liquid+Glass+System+for+Windhawk&currency_code=USD)

*Liquid Glass System es gratuito y de código abierto. Si te resulta útil, puedes apoyar su desarrollo de forma voluntaria mediante PayPal.*

## License

MIT — see [LICENSE](LICENSE).
