# Bananas

A small native macOS instant messenger. Packages and APIs do not use the product name.

V1 system: **Mac app + one Prosody server.** Friends talk over a closed XMPP domain.

## Open in Xcode

Open `Banana.xcworkspace` and run the **Bananas** scheme.

Double-click a buddy to chat. Platinum Classic chrome throughout.

| Scheme | What it is |
|---|---|
| **Bananas** | The app. Friends list, conversation windows, Classic chrome |
| **ClassicUIShowcase** | Chrome lab for ClassicUI only |
| **BeOSUIShowcase** | Chrome lab for BeOSUI only (not wired into the app) |

Deployment target: macOS 14, Apple Silicon.

## Packages

- `ClassicUI` — reusable Classic Mac–inspired AppKit primitives
- `BeOSUI` — reusable BeOS-inspired AppKit primitives (lab only; app does not link it)
- `ChatCore` — domain types (no AppKit, no XMPP)
- `ChatMessaging` — messaging protocol + mock client (still the runtime client)
- `ChatPersistence` — GRDB/SQLite message store (falls back to in-memory if the file cannot be opened)
- `ChatXMPP` — XMPPFramework adapter for localhost; mock stays until local Prosody is up
- `AppPlugins` — plugin host API (menu, stacked Friends panels, namespaced prefs, audio bus)
- `FolderMusicPlayer` — built-in MP3-from-folder plugin (Plugins → BananaPlayer)
- `BananaTime` — desk clock plugin (Plugins → BananaTime)
- `BananaScope` — Metal demoscene visualizer (Plugins → BananaScope)
- `BananaBlaster` — Battlezone-98 Instant Action banana-tank assault (Plugins → BananaBlaster)
- `BananaVista` — floor generator + shapes → trippy PNG (Plugins → BananaVista, ⇧⌘V)
- `BananaWars` — Dopewars-style produce trading; Banana Stand is a random hijack destination (Plugins → BananaWars, ⇧⌘R)
- `BananaSky` — US zip-code forecast with a GIF per sky (Plugins → BananaSky, ⇧⌘W)

See `Docs/plugins.md` for how to add another plugin.

## Local Prosody

See `Infrastructure/Prosody/README.md`. Not required until Milestone 5.

## Tests

```sh
swift test --package-path Packages/ChatCore
swift test --package-path Packages/ChatPersistence
swift test --package-path Packages/BananaWars
```
