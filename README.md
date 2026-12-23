# Liquid Glass System for Windows 11 (Windhawk Pack)

Cristal líquido **neutro** (sin tonos azulados) con **70% de transparencia**, **30% de desenfoque (`BlurAmount="9"`)** y **animaciones con física de rebote tipo agua** para Windows 11 (24H2+), usando únicamente **Windhawk** (sin apps externas en segundo plano).

*Neutral Liquid Glass pack for Windows 11 (24H2+): 70% transparent, 30% blur, zero blue tint, water-bounce spring physics, built strictly for Windhawk.*

![Windows 11 Search with Neutral Liquid Glass](screenshots/search-glass.png)

![Search Options Frosted Glass Menu](screenshots/search-options-menu.png)

---

## Qué incluye / What's included

- **`local@liquid-glass-system.wh.cpp` (v2.0.0)** — Mod de Windhawk:
  - Física de rebote amortiguado (`stiffness=520`, `damping=12`) en bordes especulares neutros (`#FFFFFF` → `#888888`).
  - Desenfoque acrílico real neutro (`ACCENT_ENABLE_ACRYLICBLURBEHIND`, `0x4D1E1E1E`) en menús modernos de escritorio (`PopupWindowSiteBridge`) y menús/sub-submenús clásicos (`#32768`).
  - Cuadros de diálogo estándar del sistema (`#32770`: Ejecutar, Propiedades, confirmaciones) con `DWMSBT_TRANSIENTWINDOW` oscuro y texto legible.
  - Mantiene intactos los hosts WinUI transparentes (`CoreWindow`, `IslandWindow`) y **no modifica apps de terceros** (Chrome, etc.) ni el escritorio seguro de UAC (`consent.exe`).
- **`Apply-LiquidGlass-v3.ps1`** — Instalador todo-en-uno para los estilos de Windhawk:
  - **Centro de notificaciones, Calendario, Configuración rápida y Multimedia (`windows-11-notification-center-styler`)**
  - **Barra de tareas, tooltip flotante, vista previa y OSD de volumen (`windows-11-taskbar-styler`)**
  - **Menú Inicio (con hover discreto igualado a la barra) y Búsqueda WebView2 limpia (`windows-11-start-menu-styler`, `#menuContainer` esmerilado legible, tooltip único sin duplicado de `.MouseHoverTooltip::before` y sin luz residual en esquinas)**
  - **Explorador de archivos, menú contextual y submenús (`windows-11-file-explorer-styler`)**
  - **Animaciones de ventanas fluidas (`windows-animations`: `swell` + `perlin`)**

## Requisitos / Requirements

- Windows 11 (probado en 24H2 Build 26100, Modo oscuro y Efectos de transparencia activados).
- PowerShell 7 (`pwsh.exe`).
- [Windhawk](https://windhawk.net/) instalado con los 5 mods oficiales:
  - `windows-11-start-menu-styler`
  - `windows-11-notification-center-styler`
  - `windows-11-taskbar-styler`
  - `windows-11-file-explorer-styler`
  - `windows-animations`

## Instalación / Installation

1. Instala Windhawk y los 5 mods oficiales listados arriba.
2. En Windhawk, crea un mod local con el contenido de `local@liquid-glass-system.wh.cpp` y compílalo (**Compile**). *(También enviado al catálogo oficial `ramensoftware/windhawk-mods`.)*
3. Ejecuta `Apply-LiquidGlass-v3.ps1` como **Administrador** desde PowerShell 7:
   ```powershell
   pwsh -NoProfile -ExecutionPolicy Bypass -File .\Apply-LiquidGlass-v3.ps1
   ```

## Nota de seguridad / Security Note

Windows aísla `consent.exe` (Control de Cuentas de Usuario / UAC) en el *Secure Desktop* por seguridad. Este paquete nunca inyecta ni desactiva el *Secure Desktop*, y deja todas las aplicaciones de terceros (como Google Chrome) sólidas.

## Licencia / License

[MIT](LICENSE)
