# Customize

## Files
| Path under `%USERPROFILE%\.config\yasb` | Holds |
|---|---|
| `config.yaml` | which bars exist, on which screens, and what is on them |
| `layouts\islands.qml` | how a bar is drawn |
| `shortcuts.json` | your icon sets, written by the editor. Delete it to get the defaults back |
| `themes\blackgold.qml`, `themes\side.qml` | colors. Written by `theme.ps1`; do not edit by hand |
| `widgets\<Name>\<Name>.qml` | one folder per bar item or page |

## Bars and screens
Each entry under `bars:` has `screens`, `edge` (`top` or `bottom`) and `widgets` in `left`, `center`, `right`. Remove a name to remove the item. `theme: side` gives a bar its own colors.

## Colors from a terminal
```powershell
pwsh -File theme.ps1 -Scheme ocean -Target main
```
```powershell
pwsh -File theme.ps1 -Scheme custom -Accent '#FF5C05' -Second '#FFBD0D' -Mode light -Opacity 70
```
To add a preset, add a line to `$made` or `$fixed` in `theme.ps1`.

## Editing widgets
YASB reloads a widget listed in `config.yaml` as soon as you save it. A file that another widget imports (`import "../Name"`) stays cached: rename both the folder and the file, and update the import, or restart YASB. Errors are written to `yasb.log`.
