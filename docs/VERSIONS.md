# Versions this was built with

Checked 2026-12-30. `get-apps.ps1` fetches whatever is latest when you run it.

| Program | Version |
|---|---|
| YASB | 3.0.0, development build released 2026-12-28 |
| Astur | 3.1.0 |
| Frame | 3.8.0 |
| Argus | 0.10.1 |
| rustyfiles | 1.3.5 |
| Windhawk | 1.7.3 |
| Windows | 11 Pro, build 26300 |

# What it costs to run

Measured over two minutes on a Ryzen 7 9800X3D with two monitors. Percentages are of one processor thread.

| Part | Load |
|---|---|
| YASB with every widget | about 5.5%, 150 to 180 MB |
| All the background checks together | about 3% |
| Tiling and the click panel | under 1% |
| **Live wallpaper on two screens at 60 fps** | **about 190%, and nearly all of the integrated graphics** |

The live wallpaper is by far the biggest cost. For a light setup use still pictures, animate one screen only, or lower Frame's frame rate and render scale. It already pauses behind fullscreen and maximized windows.
