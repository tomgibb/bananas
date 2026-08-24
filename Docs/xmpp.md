# XMPP

Closed service: one Prosody host, `s2s` disabled, no federation UI.

| V1 | Mechanism |
|---|---|
| Accounts | Invite-only IBR (XEP-0445 preauth + XEP-0077) |
| Roster / presence | RFC 6121 |
| Messages | `type="chat"` |
| Offline | `mod_offline` (not MAM) |
| Reconnect | `mod_smacks` / XEP-0198 |
| Block | XEP-0191 |

The Mac client talks only to the compiled-in host. Library: XMPPFramework behind `ChatXMPP` (M5).
