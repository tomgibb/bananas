# Accounts

- Usernames are lowercase ASCII `^[a-z][a-z0-9_]{2,19}$`, immutable, unique in Prosody.
- Display names are required, changeable, not unique.
- V1 registration is **invite-only** via Prosody `mod_invites` + `mod_invites_register`.
- A signed-in user opens **BananaApps → BananaChat → Friends → Get Invite…**, copies the token, and shares it however they like. The app calls Prosody `urn:xmpp:invite#create-account` (same as `prosodyctl shell invite create_account`), then falls back to `urn:xmpp:invite#invite` when that isn’t allowed. Account invites need either `admins` membership (create-account) or `allow_user_invites = true` (invite with `ibr=y`).
- Registration uses XEP-0445: client sends a preauth IQ, then IBR.
- Every new account is mutual-subscribed with `tom` via Prosody `mod_welcome_buddy` (contact+account invites also seed the inviter; admin account-only invites do not). The Mac client also ensures `tom` is on the roster after sign-in.
- No email. Password reset is an operator `prosodyctl` task.
- Credentials live in the macOS Keychain (M6).
