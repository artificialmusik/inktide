# Install

## You need

| | Why | Where |
|---|---|---|
| Windows 11 | | |
| YASB **3.x** (a development build) | the bar itself; 2.x cannot read this setup | [YASB releases](https://github.com/amnweb/yasb/releases) |
| PowerShell 7 | colors and some checks run `pwsh` | `winget install Microsoft.PowerShell` |
| JetBrainsMono Nerd Font | icons | `winget install DEVCOM.JetBrainsMonoNerdFont` |

Optional: [Astur](https://github.com/Page011/Astur) (tiling and workspaces), [Frame](https://github.com/aliumutidiz/frame-rust) (live wallpapers), [Nexus](https://nexus-app.ai) (temperatures and fans, read only), Windhawk (Start menu styling).

## Get the latest programs

```powershell
pwsh -File .\get-apps.ps1 -List   # what would be downloaded
pwsh -File .\get-apps.ps1         # download into Downloads\inktide-apps
```

Each file comes from the project's own GitHub releases and is checked against the checksum GitHub publishes. Nothing is installed. Versions this setup was built with: [VERSIONS.md](VERSIONS.md).

## Steps

1. Look first: `pwsh -File .\install.ps1 -Preview .\preview`
2. Install: `pwsh -File .\install.ps1`
   - `-SecondScreen <name>` gives your second monitor its own bar. Use the monitor's name as YASB shows it. You can leave this out and press **+ Add a bar** under Settings, Screens afterwards, which needs no names.
   - `-ShareServer <address>` watches a file server.
   - `-Astur` copies the tiling settings too.
3. Restart YASB.

Settings already in place are copied to `...before-kit-<date>` folders first.

## The helper program

The bar uses a small program of its own, `yasb-panel.exe` (and a copy of it, `yasb-query.exe`). The installer downloads both from this repository's [releases](https://github.com/artificialmusik/inktide/releases) and checks them against the checksums GitHub publishes.

> **Antivirus warning:** these programs are **not code-signed**, so your antivirus or Windows may flag, block or remove them. Do not switch your antivirus off for them. Build them yourself instead, as below, if it objects.

To build it yourself from `helper/` instead, install Rust (`winget install Rustlang.Rustup`) and Python (`winget install Python.Python.3.13`), then run `pwsh -File .\install.ps1 -BuildHelper`.

## After installing

- **Screens:** open Settings (on the dashboard, or in the logo menu), then **Screens**, to name your monitors and add bars.
- **Weather:** click it and choose your place (it starts at New York).
- **Calendar:** open the date view, choose **Edit links**, paste each calendar's secret iCal address on its own line. These are secrets; the file stays on your PC.
- **AI usage:** sign in with `claude` in a terminal, or remove `AiUsage` from `config.yaml`.
- **Temperatures and fans:** with Nexus, create a read-only token and save it as `%LOCALAPPDATA%\YASB\nexus-token.txt`.
- **Live wallpapers:** unzip Frame to `%USERPROFILE%\Downloads\frame-rust`, or one of the other folders listed in `live_wallpaper.ps1`.
- **Shortcuts:** right-click a shortcut in the bar's app drawer (click **+** if there is none yet), or use the pencil on the Media or System page.

## Undo

- Delete `%USERPROFILE%\.config\yasb` and rename the `before-kit` folder back.
- Turn **Windows follows** off first if you turned it on: that restores your Windows colors.
- Taskbar hidden? `& "$env:USERPROFILE\.config\yasb\yasb-panel.exe" taskbar show`
