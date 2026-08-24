# Accounts

- Usernames are lowercase ASCII `^[a-z][a-z0-9_]{2,19}$`, immutable, unique in Prosody.
- Display names are required, changeable, not unique.
- V1 registration is **invite-only** via Prosody `mod_invites` + `mod_invites_register`.
- No email. Password reset is an operator `prosodyctl` task.
- Credentials live in the macOS Keychain (M6).
