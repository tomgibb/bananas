# Architecture

Banana is a native AppKit messenger. The complete V1 backend is Prosody.

```
ClassicUI → Whatevski presentation → ChatCore
                                      ↙        ↘
                         ChatPersistence    ChatMessaging
                                                   ↓
                                               ChatXMPP
                                                   ↓
                                               Prosody

AppPlugins ← Whatevski host → FolderMusicPlayer, ProfilePages, BananaTime, BananaSplit, BananaBlaster, BananaWars, BananaJam (and other plugins)
```

- ClassicUI knows nothing about buddies, messages, or XMPP.
- ChatCore knows nothing about Classic vs Current.
- ChatXMPP is the only place that will construct XMPP stanzas (M5).
- ChatPersistence stores messages in SQLite via GRDB (`~/Library/Application Support/Banana/chat.sqlite`). Appearance, View menu flags, and window frames use UserDefaults / `NSWindow` autosave.
- Optional features live in plugins (`Docs/plugins.md`). Plugins may stack Friends panels or request host-presented windows; the host owns chrome. Profile **viewing** is core; profile **editing** is the BananaPublic plugin (`ProfilePages`).
