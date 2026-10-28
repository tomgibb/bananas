# BananaPeel faceplate art

Nothing appears until you drop a plate in:

| File | Role |
|---|---|
| `strip.png` | Full expanded strip (required) |
| `strip-collapsed.png` | Optional collapsed tab |
| `Icons/<id>.png` | Palette tile icon (64×64 or 128×128). Letter tiles show until you drop a file. |

The strip window is sized to the **exact pixel dimensions** of `strip.png` (1 point per pixel).

## Calibrator (full screen)

1. Drop `strip.png` into this folder.
2. **BananaApps → Calibrate BananaPeel**.
3. Full-screen view: plate scaled to fit, cyan/yellow hotspot overlays.
4. Click a hotspot · **Tab** cycle · **Arrows** nudge · **⇧Arrows** ×10 · **⌥Arrows** resize.
   **+** / **−** or pinch zooms the plate (starts fit to the window) · **0** fits again · scroll or drag the background pans.
5. **P** copies Swift (`designSize` + `hotspots`) to the pasteboard — send that to the agent / paste into `ControlStripLayout.swift`.
6. `` ` `` or **Esc** closes the calibrator (only while it is the key window).

## Palette icons

Drop a PNG in `Icons/` named after the plugin id. BananaChat uses `friends.png` (otherwise the app icon).

| File | App |
|---|---|
| `friends.png` | BananaChat |
| `foldermusic.png` | BananaPlayer |
| `bananapublic.png` | BananaPublic |
| `bananatime.png` | BananaTime |
| `bananascope.png` | BananaScope |
| `bananadark.png` | BananaDark |
| `bananablaster.png` | Banana Blaster |
| `bananavista.png` | BananaVista |
| `bananawars.png` | BananaWars |
| `bananajam.png` | BananaJam |
| `bananaboat.png` | BananaBrowse |
| `bananasky.png` | BananaSky |
