# Features

## Bars
- **Main and side bar:** workspaces, layout, active app, media, AI usage, island, weather and notifications in the middle; status items on the right.
- **Dock:** appears when you touch its screen edge. **Pin the dock** under Settings, Switches keeps it visible.
- **Flip top and bottom:** under Settings, Switches.
- **Ctrl+drag** a bar item to move it; the change is written to `config.yaml`.
- **Tray:** slides sideways and can be pinned open.
- **Layouts:** click the layout icon for a grid; the highlight flows to the one you point at. Right click or scroll steps through them.
- **Hover labels:** every tooltip on the bar, YASB’s own widgets included, drips from the bar in your theme colors.
- **System panel:** click the temperature dial. Cards rise in, memory, video memory and liquid fill like vessels, and clicking a card lists what is using it.
- **Logo menu:** pours from the corner, with your own shortcuts, Settings and the menu editor.

## Over a full-screen game
- **Start key:** the bar comes up in front of the game along with the Start menu. Click what you need; Start closes, and the bar and its drop-down stay. Click back into the game to put the bar away.
- **Ctrl+Alt+B:** brings the bar under the pointer forward without Start. A second press opens the island, for a game that keeps itself on top.
- The game loses focus while you use the bar, so some games pause or minimize. Borderless windowed mode behaves better than exclusive full screen.

## Island
Click the date. Under **Settings, Island** you choose which pages get a tab and drag them into your order; the island opens on the top one, and Settings is always last. AI usage, weather, notifications, phone and other pages that already open from their own bar items can be given a tab too.

- **Media:** transport controls, a volume slider for just the app that is playing, your media apps, headset and microphone.
- **Calendar:** events from your iCal links.
- **Clocks:** a Pomodoro (25 minutes focus, 5 short break, 15 long), world clocks, alarms, timers and a stopwatch.
- **System:** processor, graphics, memory and disk readings, with shortcuts to Task Manager, Nexus and other tools.

## Settings page
Open it with **Settings** on the dashboard or **Settings…** in the logo menu. The search box at the top finds settings and installed apps.

| Page | Does |
|---|---|
| Launcher | the search on your bar: shortcut key, which screen it opens on, its look, and what it searches. Sources marked with a dot go online |
| Switches | Wi-Fi, Bluetooth, do not disturb, pin the dock, the second screen’s bar, flip, and the color options |
| Island | which pages the island shows as tabs, and their order |
| Screens | your monitors drawn where they sit; name each one, or leave it to go by its position. **Show names on screens** tells them apart |
| Bars | drag widgets between left, middle and right; add or remove them; edge, height, on or off; Undo |
| Backup | zips your settings to `Documents\YASB backups` and restores them, saving the current ones first |
| Icons, Look | jump to the icon editor and the wallpaper page |

**Save.** Changes on the Launcher, Switches and Bars pages wait for the **Save** bar at the bottom, so the page does not reload after each one. Leaving with changes unsaved asks first. If a save stops the bar or breaks a widget, `guard.ps1` puts the previous settings back, restarts the bar and tells you.

A screen without a bar has **+ Add a bar**. It starts as a copy of the second screen’s bar, then keeps its own widgets, colors and workspace looks, tied to the monitor’s name so they return when you plug it in again. From a third screen on, the bar has no layout button. Two identical monitors report one name, so they share a bar and colors.

## Shortcut icons
The media apps, system tools, bar shortcuts and logo menu can all be edited. Open the editor with the pencil on the Media or System page, by right-clicking a bar shortcut, or with **Edit shortcuts** in the logo menu.

- Drag to reorder, **×** to remove, click a name to rename.
- Add from your installed apps, or paste a website, folder or program and press Enter.
- **Matching icons** draws app logos in your theme color; turn it off for their own colors.
- **Back to defaults** (or **Back to automatic**, for media apps) resets one set.

## A look per workspace

Turn on **Workspace looks** in the wallpaper page. On the workspace you want to dress up, choose colors and a picture, then press **Keep**. Other workspaces keep your everyday look, and **Forget** puts a workspace back to it. Workspaces are remembered by their number on each screen.

## Wallpaper page
| Control | Does |
|---|---|
| All screens / your screen names | which monitor a pick changes |
| Colors follow | choosing a picture recolors the bar |
| Picture follows | choosing colors changes the picture |
| Separate | neither touches the other |
| Themes / Two tone | presets, or your own two colors (saved by name; right-click removes) |
| Dark / Light | both colors are adjusted to stay readable |
| Main color | spectrum; the second color is picked to match |
| Opacity, Contrast, Saturation | fine tuning; Reset appears after a change |
| Windows follows | Windows accent and dark or light mode track the main bar |
| Fan view | wallpapers as a fan that follows the pointer; scroll to turn, click to apply |
| LIVE tile | brings the live wallpaper back |
| Open Frame / Pause / Next | live wallpaper controls |

The eyedropper takes a theme color from anywhere on screen (Esc cancels).
