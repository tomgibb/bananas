# Split

A small native macOS instant messenger. The product name is Split. The app target and internals are Whatevski. Packages and APIs do not use the product name.

V1 system: **Mac app + one Prosody server.** Friends talk over a closed XMPP domain.

## Open in Xcode

Open `Split.xcworkspace` and run the **Whatevski** scheme (product name Split).

Double-click a buddy to chat. View → Appearance switches Current and Classic on the same windows.

| Scheme | What it is |
|---|---|
| **Whatevski** | The app. Mock friends list, conversation windows, appearance switching |
| **ClassicUIShowcase** | Chrome lab for ClassicUI only |

Deployment target: macOS 14, Apple Silicon.

## Packages

- `ClassicUI` — reusable Classic Mac–inspired AppKit primitives
- `ChatCore` — domain types (no AppKit, no XMPP)
- `ChatMessaging` — messaging protocol + mock client
- `ChatPersistence` — local store interface (ephemeral until M4)
- `ChatXMPP` — XMPP adapter shell (wired in M5)

## Local Prosody

See `Infrastructure/Prosody/README.md`. Not required until Milestone 5.

## Tests

```sh
swift test --package-path Packages/ChatCore
```
