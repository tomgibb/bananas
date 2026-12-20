# XMPP

One Prosody host. Federation (`s2s`) is controlled by `federation_enabled` in the Prosody config (default off). c2s requires resource `whatevski` (`mod_require_whatevski`) so other XMPP clients are rejected unless they spoof that resource. `tom` and `clyde` are exempt.

| V1 | Mechanism |
|---|---|
| Accounts | Invite-only IBR (XEP-0445 preauth + XEP-0077); create via XEP-0050 `urn:xmpp:invite#invite`; `mod_welcome_buddy` mutual-subscribes new users with `tom` |
| Roster / presence | RFC 6121 |
| Messages | `type="chat"` |
| Offline | `mod_offline` (not MAM) |
| Reconnect | `mod_smacks` / XEP-0198 |
| Block | XEP-0191 |
| Avatar + display name | vCard-temp (`PHOTO`, `FN` / `NICKNAME`) |
| Profile page document | PEP node `urn:split:profile:0` (JSON), open + persistent |

The Mac client talks only to the compiled-in host. Library: XMPPFramework 4.1.0 behind `ChatXMPP`.

## Profile pages

Profiles are a quiet home page next to chat — not a feed. **Viewing is core**; **editing is the ProfilePages plugin**.

### Payload (`urn:split:profile:0`)

Published as a single PEP item `id=current` with a JSON body (element name `profile`, same xmlns):

```json
{
  "v": 1,
  "about": "short plain text",
  "mood": "optional blurb",
  "location": "optional place",
  "topFriends": ["alice", "bob"],
  "css": "/* optional user stylesheet */",
  "bodyHtml": "<!-- optional markup in #extra -->"
}
```

Publish options: `pubsub#persist_items=true`, `pubsub#access_model=open`, `pubsub#max_items=1` so friends (and a future HTTP gateway) can read without impersonating the owner.

Picture and display name stay on **vCard**. `topFriends` stores usernames only.

### Portability (public web later)

- Document is self-contained in PEP + vCard (no app-only prefs as source of truth).
- Stock HTML shell is plain HTML/CSS with Pixelta / Geneva, themeable `:root` variables (`--text`, `--link`, `--vlink`, `--muted`, `--border`, `--action-*`, …), and stable classes (`.page`, `.display-name`, `.avatar`, `.meta`, `.about-body`, `.friends-grid`, `#extra`, …). Page-source CSS is override prefill (body / headline / body font); unmodified starter is not stored. Background images may use `https://…` / `http://…` (fetched by the viewer) or `data:image/…`. Same renderer fills the in-app WKWebView; a future host can reuse it.
- Identity is the account **username**.
- Sanitizer rules live in `ProfileSanitizer` (strip dangerous CSS/HTML). A future server should apply the same contract.
- In-app view uses `data:` avatars; published profile JSON never embeds local file paths.
