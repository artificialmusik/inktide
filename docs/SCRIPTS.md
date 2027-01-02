# Scripts and helper

| Script | Does |
|---|---|
| `theme.ps1` | writes the color themes |
| `windows_colors.ps1` | `-Do on/off/sync/info`: Windows follows the bar |
| `live_wallpaper.ps1` | opens Frame; pauses, shows, hides it per screen; sets a still picture per screen |
| `pick_color.ps1` | screen eyedropper |
| `calendar.ps1` | reads your iCal links into a local cache |
| `ai_usage.ps1`, `codex_usage.ps1`, `claude_renew.ps1` | AI limits; see Privacy |
| `clock_zones.ps1` | time zone offsets |
| `dock_pin.ps1`, `flip_bars.ps1`, `reorder.ps1` | edit `config.yaml` for you |
| `shortcuts.ps1` | reads and saves your icon sets, lists your apps and draws their logos |
| `phone_bt.ps1` | battery of a Bluetooth phone |
| `share_check.ps1` | whether a file server answers |
| `sys_panel.ps1`, `sys_stats.ps1` | local system readings and panel |

## Added later

| Script | Does |
|---|---|
| `looks.ps1` | Keeps and applies a look per workspace |
| `prefs.ps1` | Does the Settings page's work: reads and writes the launcher and bar settings, names screens, adds bars, backs up and restores |
| `guard.ps1` | Watches the bar for half a minute after a save; if it stops or a widget fails to load, restores the previous settings and restarts it |
| `second_bar.ps1` | Turns the second screen's bar on or off (Settings, Switches) |
| `windows_colors.ps1` | Makes Windows follow the bar's colors; backs yours up first |
| `get-apps.ps1` (top folder) | Downloads the latest releases and checks them |

## The helper (`helper/`, Rust)
`yasb-panel.exe` draws a few instant drop-downs and answers the bar's frequent questions (processor, audio, layout, a phone over adb) as JSON. `yasb-query.exe` is the same program marked as a console program, so starting it does not flash the busy pointer. `install.ps1` downloads both from the releases page; `-BuildHelper` builds them from this source instead.

`yasb-query over-game` starts a small watcher that brings the bar up over a full-screen game while the Start menu is open. The island asks for it; one copy runs, and it leaves when the bar does. `yasb-panel over-game --watch <file>` records which programs come to the front, for troubleshooting.
