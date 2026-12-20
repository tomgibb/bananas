# Plugins

Banana loads optional feature packages through `AppPlugins`. The messenger stays lean; toys and side features live in plugins.

## Shape

1. Conform to `AppPlugin` (metadata, activate / deactivate, menu items).
2. Use `PluginHost` for Friends panels, **host-presented windows**, messaging bridges, and namespaced prefs (`plugin.<id>.*`).
3. Optionally implement `PluginContentControlling` so chrome rebuilds with the host.

Plugins never create their own window chrome. They may:

- Stack a panel in the Friends window under the self bar, and/or
- Ask the host to present a separate window (`presentWindow`)

**BananaPeel** is the exception: it owns a borderless floating Control Strip panel (no titled chrome) so it can sit on the screen edge like Mac OS 9.

## Built-ins

Register compile-time plugins in `BuiltInPlugins.make()` and link the package from the Bananas target.

| Plugin | Package | Menu |
|---|---|---|
| BananaChat | (app) | BananaApps → BananaChat → Show BananaChat (⇧⌘C); self actions (picture/status/page) live under BananaApps → BananaChat; Friends actions under BananaApps → BananaChat → Friends |
| BananaPlayer | `FolderMusicPlayer` | BananaApps → BananaPlayer (⇧⌘M) toggles its own window |
| BananaPublic | `ProfilePages` | BananaApps → BananaPublic… (⇧⌘P); open state restored after sign-in |
| BananaTime | `BananaTime` | BananaApps → BananaTime (⇧⌘T) toggles the square clock window (signed-in only; open state restored after sign-in) |
| BananaScope | `BananaScope` | BananaApps → BananaScope (⇧⌘S) toggles the visualizer window (signed-in only; open state restored after sign-in) |
| Banana Blaster | `BananaBlaster` | BananaApps → Banana Blaster (⇧⌘B) opens Battlezone-98 Instant Action (signed-in only; window restore is title-only — Meshy meshes load when Instant Action starts) |
| BananaVista | `BananaVista` | BananaApps → BananaVista (⇧⌘V) toggles a floor + shapes PNG toy (signed-in only; `plugin.bananavista.*`) |
| BananaWars | `BananaWars` | BananaApps → BananaWars (⇧⌘R) toggles the produce-trading window (signed-in only; open state restored after sign-in) |
| BananaSky | `BananaSky` | BananaApps → BananaSky (⇧⌘W) toggles a zip-code forecast window (signed-in only; open state restored after sign-in) |
| BananaDark | `BananaDark` | BananaApps → BananaDark (⇧⌘D) toggles After Dark-style CSS screensavers (signed-in only; Modules picks active savers; open state restored after sign-in; `plugin.bananadark.*`) |
| BananaJam | `BananaJam` | BananaApps → BananaJam (⇧⌘J) toggles the groovebox window (signed-in only; open state restored after sign-in) |
| BananaBrowse | `BananaBoat` | BananaApps → BananaBrowse 2.2 (⇧⌘N) toggles the HTML browser window |
| BananaPeel | `BananaPeel` | BananaApps → BananaPeel (⇧⌘E) toggles a centered list palette or Mac OS 9 Control Strip (Friends + other plugins; signed-in only; each account's first sign-in opens the palette; collapse docks to the strip; strip hides when the app is inactive; `plugin.bananapeel.*`) |

### BananaPublic (edit vs view)

- **Viewing** friend (or your own) profile pages is **core app** behavior — BananaApps → BananaChat → View My Page… / Friends → View Profile…, buddy context menu, self-bar. Always available when signed in; does not require the plugin.
- **Editing / previewing / saving** your page is the **BananaPublic** plugin. Deactivate it and the menu item disappears; pages remain readable because data lives on XMPP (open PEP + vCard).
- Editor layout matches the Figma: left two-thirds live page preview, right third Chicago form. ≡ opens **Page Source** with a small CSS prefill (body / headline font / body font) plus `#extra` HTML; unmodified starter is not published. Apply refreshes the preview; BananaPublic Save publishes.

The MP3 player shuffles audio from a chosen folder (mp3, m4a, aac, wav, aiff). Folder path and shuffle preference persist under `plugin.foldermusic.*`.

BananaTime is a square, scalable desk clock: Braun-inspired analog face or charcoal/red Digital-7 LED mode. Timezone and digital/analog mode persist under `plugin.bananatime.*`.

BananaScope is a dual-engine visualizer: **Metal** demoscene effects (plasma, fire, fractals, copper bars, …) plus **MilkDrop** via [libprojectM](https://github.com/projectM-visualizer/projectm) (LGPL-2.1). **Presets…** lists Metal effects plus a curated MilkDrop keeper set (`Resources/MilkDrop/keepers.json`). Set `BananaScopeController.presetsEditorEnabled = true` to open the full culled CotC editor (Keep checkboxes + Submit → Application Support). MilkDrop files download on demand into Application Support. Double-click cycles Metal palettes, or reopens the preset browser on MilkDrop. Optional **Sync to music** feeds BananaPlayer audio through `AudioSpectrumBus` (FFT bands + PCM ring for projectM). Classic (pixelated) applies to Metal only. Credits: `Resources/MilkDrop/CREDITS.md`. Keys: `plugin.bananascope.*` (older `plugin.bananasplit.*` keys are copied on launch).

Banana Blaster is a SceneKit Battlezone-98 Instant Action toy: drive the Meshy banana tank, assault the enemy recycler across foggy terrain, chase or cockpit camera (`plugin.bananablaster.*`).

BananaVista is a tiny postcard toy: ClassicUI shelf + left rail, floor popup (pool, checker, slab, sand, mirror, void), drop primitives + banana, drag to move, Look/Turn/Sun trackballs (special controls for later art), Size slider, 256-color CLUT picker, Matte/Shiny/Glass/Metal, Save PNG at 16:9 or square (`plugin.bananavista.*`).

BananaBrowse is the HTML browser window (BananaBoat package).

BananaPeel is a launcher with two presentations. It waits for sign-in. Each account's first signed-in session (no `plugin.bananapeel.presentation.<username>` / `stripVisible.<username>`) opens a centered **BananaPeel** list: icon and title for BananaChat plus every other plugin. Older machine-wide keys are copied onto `lastUsername` once, so an existing account keeps its last mode and a new account still gets the palette. The Platinum collapse widget docks that list to the existing left-edge Control Strip (`presentation=strip`); the strip handle returns to the list (Option-click keeps the OS 9 tab). BananaApps → BananaPeel (⇧⌘E) toggles whichever mode was last visible. The strip still shows only when `Resources/strip.png` is present (exact PNG pixel size, left-pinned) and hides when the app is inactive. **Calibrate BananaPeel** appears in that menu only while `tom` is signed in and opens a full-screen hotspot editor; **P** copies Swift layout for pasting into `ControlStripLayout`. See `FACEPLATE.md` (`plugin.bananapeel.*`).

BananaSky looks up a US zip (Zippopotam, no key) and Open-Meteo (no key): current temperature, feels-like, sun or night, clouds, precip, rain, showers, snow, humidity, wind, sunrise and sunset, plus a 7-day high/low, precip total, and chance. The window is a fixed 520×248: current sky beside the GIF, seven days in a row underneath. Replace the 4:3 placeholder GIFs (160×120) in `Packages/BananaSky/Sources/BananaSky/Resources` (`clear.gif`, `partly-cloudy.gif`, `cloudy.gif`, `fog.gif`, `rain.gif`, `snow.gif`, `storm.gif`, `unknown.gif`). The last zip and forecast are cached under `plugin.bananasky.*` and shown again the next time the window opens. While the window is open, that zip refreshes quietly every hour; opening it later also refreshes when the cache is older than an hour.

BananaDark vendors [Bryan Braun’s after-dark-css](https://github.com/bryanbraun/after-dark-css) (`all/`, `img/`, `fonts/`) and plays it full screen in a WKWebView. Opens on the first active module; ← / → cycle active scenes; Esc returns to a small BananaDark launcher (“Only you can save your screen.”). **Modules** toggles which savers are in the rotation (at least one must stay on; `plugin.bananadark.enabledScenes`). Credits name Bryan Braun and Berkeley Systems. Tree: `Packages/BananaDark/Sources/BananaDark/after-dark/`.

BananaWars is a Dopewars-style 31-day produce run: markets re-roll prices each Jet; classic events include bottomed-out / all-time-high / flooded / health-inspection busts, found crates/cash, street muggings, tip-offs, and Company callbacks. Heat is vegans (Listen / Run / Bribe — no guns). The Banana Stand is safe. Frozen bananas float in markets and lock at $9,999 only at the Banana Stand (~1/6 Jets). The Stand also puts Gob's suit on the buy/sell list ($3,000 coffee → $4,000 elevator → $5,000 bathroom → $6,300…; buy or sell at that visit's quote price) and slips ~$1,200 of random produce into your cooler. H>elp sits on the left (produce guide + rules). Copy: `Packages/BananaWars/Sources/BananaWars/Resources/Copy.json`. Keys: B/S/D/J/P/H/N. Save: `plugin.bananawars.*`.

## Audio bus

`AudioSpectrumBus.shared` is a lock-protected snapshot any plugin may poll. BananaPlayer publishes 16 FFT bands, a 256-sample waveform, loudness, `isPlaying`, and a mono PCM ring (`appendPCM` / `drainPCM`) from its pre-FX tap. Visualizers should fall back to free-running animation when `isPlaying` is false.

## Adding a plugin

1. Create `Packages/YourPlugin` depending on `AppPlugins` (and `ClassicUI` / `ChatCore` if needed).
2. Implement `AppPlugin`.
3. Add the local package to the Xcode project and Bananas target.
4. Append an instance in `BuiltInPlugins.make()`.

That is enough for in-repo / friend-contributed plugins. Runtime `.bundle` loading is intentionally out of scope for V1 (signing and ABI friction).

## Host API surface

| API | Purpose |
|---|---|
| `PluginRegistry` | Register, activate, menu sections, appearance fan-out |
| `PluginHost.presentMainPanel` | Stack a panel in Friends (creates/shows Friends) |
| `PluginHost.dismissMainPanel` | Remove that panel from the stack |
| `PluginHost.presentWindow` | Host-owned external window for plugin content |
| `PluginHost.dismissWindow` | Close that window |
| `PluginHost.signedInUsername` / `rosterBuddies` / avatar + display name | Session bridge for editor plugins |
| `PluginHost.fetchProfile` / `publishProfile` / `setMyAvatarJPEG` / `chooseMyAvatar` / `setMyDisplayName` | Profile publish path (stanzas stay in ChatXMPP) |
| `PluginHost.showFriends` | Bring Friends forward (create if needed) |
| `PluginHost.otherPluginLaunches(excluding:)` | Primary BananaApps-menu action for every other plugin |
| `PluginHost.defaults(forPluginID:)` | Isolated UserDefaults keys |
| `AudioSpectrumBus` | Cross-plugin playback snapshot (bands, waveform, level, `isPlaying`) |
| BananaApps menu | Built after activation by `PluginMenuDispatcher` |
