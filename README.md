# inktide

A Windows 11 desktop built on [YASB 3](https://github.com/amnweb/yasb): floating bars, an island that opens into a dashboard, live and still wallpapers, and colors that follow the picture. The look is inspired by [Ambxst](https://github.com/Axenide/Ambxst) and Ax-Shell from the Linux world.

> A personal setup, shared as is. It was built on one desktop PC with two monitors and tried briefly with a third. Expect to adjust sizes on other screens.

## Showcase

[![A moving preview: the title, the logo menu, the island's tabs, the wallpaper wheel, colors following the wallpaper and scrolling windows](docs/showcase.gif)](https://github.com/artificialmusik/inktide/raw/main/docs/showcase.mp4)

**[Watch with sound](https://github.com/artificialmusik/inktide/raw/main/docs/showcase.mp4)** (45 seconds, 22 MB)

<details>
<summary><b>Vertical cut</b>, for phones (29 seconds)</summary>
<br>
<p align="center">
<a href="https://github.com/artificialmusik/inktide/raw/main/docs/showcase-vertical.mp4"><img src="docs/showcase-vertical.gif" width="270" alt="The same tour in a tall frame"></a>
<br>
<a href="https://github.com/artificialmusik/inktide/raw/main/docs/showcase-vertical.mp4"><b>Watch with sound</b></a> (10 MB)
</p>
</details>

Private details are blurred. The wallpapers carrying the Ambxst logo are by [Axenide](https://github.com/Axenide/Ambxst), and the moving waves are a Steam Workshop live wallpaper. Neither is included in this repository. The music was generated for these videos.

## What you get

- **Bars:** top bars for each monitor and an auto-hiding dock. One click swaps top and bottom.
- **Settings page:** a search box that launches apps and jumps to settings, plus pages for the launcher, switches, screens, island, bars and backups. Changes save together, and a save that breaks the bar is undone.
- **Any number of screens:** name each one, and give it its own bar, colors and wallpaper.
- **Island:** dashboard, media, calendar, clocks with a Pomodoro, system, AI usage, weather, notifications and wallpapers in one large drop-down. Pick its tabs and their order.
- **Ink:** drop-downs pour and wobble, highlights flow like drops, hover labels drip from the bar, and the system panel fills like liquid.
- **Wallpapers:** still pictures or live ones (through [Frame](https://github.com/aliumutidiz/frame-rust)), different on each monitor.
- **Colors:** presets, colors matched to the picture, your own two tones, dark or light, opacity, contrast and saturation, and optionally Windows itself following along.
- **Your own icons:** add, remove, rename and drag the media apps, system tools, bar shortcuts and logo menu, with app logos drawn in your theme color.
- **Over games:** press Start during a full-screen game and the bar comes up with it, drop-downs and all.
- **Extras:** per-app volume, screen color picker, sliding tray, Ctrl+drag to reorder bar items.

Full tour: [docs/FEATURES.md](docs/FEATURES.md).

## Use it

**Let an AI set it up your way.** Give an assistant that can run commands on your PC (Claude Code, for example) this, with your own wishes on the last line:

```text
Set up https://github.com/artificialmusik/inktide on this PC.
Read README.md and docs/INSTALL.md first. Run the installer in preview mode,
tell me what it would change, and ask before installing or overwriting anything.
What I want different: <my colors, one monitor, no live wallpapers... or "nothing, stock">
```

**Or take the stock setup.** With [what it needs](docs/INSTALL.md#you-need) in place (YASB 3 above all), run this in PowerShell 7:

```powershell
git clone https://github.com/artificialmusik/inktide
cd inktide
pwsh -File .\install.ps1 -Preview .\preview   # look first; your settings are not touched
pwsh -File .\install.ps1                      # install, then restart YASB
```

Your current YASB settings are copied to a `before-kit` folder first. Add `-Astur` for the tiling settings. For a second monitor, extras and undo, see [docs/INSTALL.md](docs/INSTALL.md). The installer has so far been tried in preview mode only, so read the preview before installing.

> **Antivirus warning:** the installer downloads a small ready-built helper program. It is **not code-signed**, so your antivirus or Windows may flag, block or remove it. If you would rather not run it, build it from the source in `helper/` with `-BuildHelper` (see [the helper program](docs/INSTALL.md#the-helper-program)).

## Documentation

| Page | What is in it |
|---|---|
| [Install](docs/INSTALL.md) | Requirements, steps, what to do afterwards, undo |
| [Features](docs/FEATURES.md) | What each part does and how to use it |
| [Customize](docs/CUSTOMIZE.md) | Bars, screens, colors, your own widgets |
| [Scripts](docs/SCRIPTS.md) | What every script and helper command does |
| [Privacy and security](docs/PRIVACY.md) | What is read, what goes over the network, what changes Windows |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Problems met while building it, and their fixes |

## What is not included

No installers, no third-party programs, no Workshop or Ambxst artwork. The nine pictures in `yasb/wallpapers` were generated for this setup.

## Credits and licences

Inspired by [Ambxst](https://github.com/Axenide/Ambxst), [Ax-Shell](https://github.com/Axenide/Ax-Shell), [Caelestia](https://github.com/caelestia-dots/shell), [Elegante](https://github.com/Tanishquasar/elegante) and [skwd-wall](https://github.com/liixini/skwd-wall). Who inspired what, and every project this relies on: [docs/CREDITS.md](docs/CREDITS.md).

Built on [YASB](https://github.com/amnweb/yasb) by amnweb (MIT, see [LICENSES/YASB-MIT.txt](LICENSES/YASB-MIT.txt)). Several widgets (`Cpu`, `Disk`, `Gpu`, `Memory`, `Media`, `GlazewmWorkspaces`) are YASB's own with small changes, and the Claude usage widget began as `amnweb.claudeusage`. Tiling is [Astur](https://github.com/Page011/Astur). The rest of this repository is under the [MIT licence](LICENSE). That does not cover the parts that belong to others: the YASB-derived widgets keep YASB's licence, and the artwork and software seen in the showcase belong to their authors.
