# Troubleshooting

Look in `%USERPROFILE%\.config\yasb\yasb.log` first.

| Problem | Cause and fix |
|---|---|
| A widget vanished after an edit | A QML error. The log names the file and line. |
| An edit does nothing | An imported file is cached; see Customize, "Editing widgets". |
| A terminal window flashes on click | Start scripts through `conhost.exe --headless`; `-WindowStyle Hidden` alone is ignored by Windows Terminal. |
| The mouse pointer keeps showing busy | A windowed program is started repeatedly. Use `yasb-query.exe` for checks. |
| A still picture does not show on one screen | A live wallpaper or a YASB transition layer is on top. Pick the picture again from the island with that screen chosen. |
| Temperatures are empty | Nexus is not running or there is no token file. |
| Bars overlap windows | Keep `reserve_space: true` for the bar. |
| Two copies of a tray program | It was started with administrator rights; start it normally. |
| Very high graphics load from live wallpapers | Choose a lower quality preset in Frame. |

## A change to a widget does nothing, or the island will not open after `yasbc reload`

Quit YASB and start it again. Imported widget files are cached until a full restart.

## A "Security Warning" appears when Frame starts

Windows asks this for programs run from a network share. Keep Frame in a folder on the PC itself.
