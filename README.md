# Bananas

Bananas is a personal project I built to recreate the joy of using my computer in 1998. It's a nonsensical macOS-ish environment with several apps inspired by old software (Reason, Battlezone, AIM, Kai's Power Tools, etc.), plus a half-baked social network, web browser, clock and MP3 player with visualizer. It's under active development whenever I think of something else I want to include.

It's 1998 again. Enjoy yourself.

Bananas is an independent creative project inspired by late-1990s computing culture. It is not affiliated with or endorsed by the developers of the software that inspired it.

Friends install a notarized zip. This repository is the source.

**Download:** [Bananas.zip](https://github.com/tomgibb/bananas-releases/releases/latest/download/Bananas.zip) · macOS 14.6 or later, Apple Silicon

Source is available under the [PolyForm Strict License 1.0.0](LICENSE).

## Requirements

- macOS 14.6 or later
- Apple Silicon
- Xcode with the macOS 14 SDK (Swift tools 6.0)
- Network access to `buttle.me` to sign in

Local Prosody is optional and only needed when you are working on the server. See [Infrastructure/Prosody/README.md](Infrastructure/Prosody/README.md).

## Open in Xcode

1. Clone this repo.
2. Open `Banana.xcworkspace`.
3. Run the **Bananas** scheme.

| Scheme | What it is |
|---|---|
| **Bananas** | The app |
| **ClassicUIShowcase** | Chrome lab for the ClassicUI package |

Xcode resolves Sparkle, GRDB, and XMPPFramework on first open. BananaScope links vendored libprojectM dylibs from `Packages/ProjectM`.

## Using the app

- Check the **BananaApps** menu. That is where the apps live.
- Sign in with an invite. **Bananas → Invite a friend…** creates a token for a new account.
- Credentials stay in the macOS Keychain.
- **Bananas → Check for Updates…** uses Sparkle against the public releases feed.

## BananaApps

Each BananaApp is a plugin. The host owns window chrome; plugins fill the content. Details and the host API are in [Docs/plugins.md](Docs/plugins.md).

| App | Shortcut | Inspired by / what it is |
|---|---|---|
| BananaChat | ⇧⌘C | AIM-ish friends list, conversations, pictures, status, profile pages |
| BananaPlayer | ⇧⌘M | MP3 player that shuffles audio from a folder |
| BananaPublic | ⇧⌘P | Edit and publish your profile page |
| BananaTime | ⇧⌘T | Desk clock, analog or LED |
| BananaSky | ⇧⌘W | US zip-code forecast |
| BananaScope | ⇧⌘S | Visualizer: Metal demoscene effects and MilkDrop |
| BananaDark | ⇧⌘D | After Dark–style screensavers |
| Banana Blaster | ⇧⌘B | Battlezone 98–style banana tank assault |
| BananaVista | ⇧⌘V | Kai's Power Tools–ish floor, shapes, and a PNG postcard |
| BananaWars | ⇧⌘R | Produce trading across a 31-day run |
| BananaJam | ⇧⌘J | Reason-ish groovebox and monophonic synth |
| BananaBrowse | ⇧⌘N | Web browser |
| BananaPeel | ⇧⌘E | Launcher palette or Control Strip |

Viewing a profile page is part of BananaChat. Editing yours is BananaPublic.

Banana Blaster downloads its 3D model pack on first launch. For local model work, set `BANANABLASTER_MODELS_DIR` to `Packages/BananaBlaster/ModelPack` in the scheme environment. See [Docs/distribution.md](Docs/distribution.md).

The half-baked social network talks to one Prosody host (`buttle.me`). Conversation history stays on the Mac in `~/Library/Application Support/Banana/chat.sqlite`.

## Repository layout

```
App/Bananas/          Mac app target, menus, BananaChat UI, plugin host
Packages/             Local Swift packages
Examples/             ClassicUIShowcase
Infrastructure/       Prosody config and modules
Docs/                 Architecture, protocol, plugins, shipping
Scripts/              Release upload helpers
Vendor/               libprojectM sources used to rebuild ProjectM
```

Host packages keep internal names (`ChatCore`, `ChatXMPP`, `ClassicUI`). Plugin packages use the Banana names that appear in the app.

## Packages

**Host**

| Package | Role |
|---|---|
| `ClassicUI` | Platinum AppKit chrome: pinstripe title bars, Chicago type, square widgets |
| `ChatCore` | Domain types. No AppKit, no XMPP |
| `ChatMessaging` | Messaging protocol and mock client |
| `ChatPersistence` | GRDB/SQLite message store |
| `ChatXMPP` | XMPPFramework adapter; the live client talks to `buttle.me` |
| `AppPlugins` | Plugin host API: menus, Friends panels, windows, prefs, audio bus |
| `ProfilePages` | BananaPublic profile editor |

**BananaApps**

| Package | Plugin |
|---|---|
| `FolderMusicPlayer` | BananaPlayer |
| `BananaTime` | BananaTime |
| `BananaSky` | BananaSky |
| `BananaScope` | BananaScope |
| `ProjectM` | Vendored libprojectM 4.1.7 for MilkDrop |
| `BananaDark` | BananaDark |
| `BananaBlaster` | Banana Blaster |
| `BananaVista` | BananaVista |
| `BananaWars` | BananaWars |
| `BananaJam` | BananaJam |
| `BananaBoat` | BananaBrowse |
| `BananaPeel` | BananaPeel |

`BeOSUI` is a placeholder package so older project references still resolve.

Dependency flow is in [Docs/architecture.md](Docs/architecture.md). Classic chrome rules are in [Docs/classic-ui.md](Docs/classic-ui.md).

## Tests

```sh
for pkg in ChatCore ChatPersistence ClassicUI BananaWars BananaVista BananaBoat BananaSky BananaTime; do
  swift test --package-path "Packages/$pkg"
done
```

## Accounts and XMPP

- Usernames are lowercase ASCII, immutable, unique on the server.
- Signup uses invite tokens (XEP-0445). A signed-in user creates one from the app.
- The client binds with resource `whatevski`. Other XMPP apps are rejected unless they spoof that resource.
- Profile pages live on PEP + vCard so a later HTTP view can reuse the same document.

See [Docs/accounts.md](Docs/accounts.md) and [Docs/xmpp.md](Docs/xmpp.md).

## Shipping

Direct download for friends, with Sparkle updates. Bundle ID `com.redhooktech.bananas`.

Public artifacts live on [tomgibb/bananas-releases](https://github.com/tomgibb/bananas-releases):

- App: `https://github.com/tomgibb/bananas-releases/releases/latest/download/Bananas.zip`
- Feed: `https://github.com/tomgibb/bananas-releases/releases/latest/download/appcast.xml`

Archive, notarize, zip, then run `Scripts/ship-bananas.sh`. Full steps are in [Docs/distribution.md](Docs/distribution.md).

## Docs

| Doc | Contents |
|---|---|
| [Docs/architecture.md](Docs/architecture.md) | App, packages, Prosody |
| [Docs/plugins.md](Docs/plugins.md) | Built-in plugins and how to add one |
| [Docs/classic-ui.md](Docs/classic-ui.md) | ClassicUI chrome |
| [Docs/accounts.md](Docs/accounts.md) | Usernames, invites, Keychain |
| [Docs/xmpp.md](Docs/xmpp.md) | Protocol map and profile pages |
| [Docs/distribution.md](Docs/distribution.md) | Notarize, Sparkle, model pack |
| [Infrastructure/Prosody/README.md](Infrastructure/Prosody/README.md) | Local and production Prosody |

## License

Bananas is an independent creative project inspired by late-1990s computing culture. It is not affiliated with or endorsed by the developers of the software that inspired it.

Original Bananas source is licensed under the [PolyForm Strict License 1.0.0](LICENSE). The source is available for inspection and security review. Redistribution and independent releases require the licensor's approval.

PolyForm Strict also permits use for noncommercial purposes, personal study and hobby projects, and use by noncommercial organizations, as those terms define. It does not allow distributing the software or making changes or new works based on it.

Third-party components keep their own licenses. See [NOTICE](NOTICE).

## Third-party

- [XMPPFramework](https://github.com/robbiehanson/XMPPFramework)
- [GRDB.swift](https://github.com/groue/GRDB.swift)
- [Sparkle](https://github.com/sparkle-project/Sparkle)
- [libprojectM](https://github.com/projectM-visualizer/projectm) 4.1.7 (LGPL-2.1) for BananaScope MilkDrop
- [after-dark-css](https://github.com/bryanbraun/after-dark-css) by Bryan Braun, vendored in BananaDark
- ChicagoFLF, public domain, used by ClassicUI
