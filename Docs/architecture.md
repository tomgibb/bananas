# Architecture

Split is a native AppKit messenger. The complete V1 backend is Prosody.

```
ClassicUI → Whatevski presentation → ChatCore
                                      ↙        ↘
                         ChatPersistence    ChatMessaging
                                                   ↓
                                               ChatXMPP
                                                   ↓
                                               Prosody
```

- ClassicUI knows nothing about buddies, messages, or XMPP.
- ChatCore knows nothing about Classic vs Current.
- ChatXMPP is the only place that will construct XMPP stanzas (M5).

See the planning canvas and chat transcript for the full plan.
