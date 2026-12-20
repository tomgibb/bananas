# Local and production Prosody

Do not deploy production from this stub yet. Milestone 9.

## Local (Milestone 5)

Install Prosody from https://prosody.im/download/package_repository or Homebrew (`brew install prosody`). Then:

1. Copy `prosody.cfg.lua`, `mod_require_whatevski.lua`, and `mod_welcome_buddy.lua` into the Prosody config directory (`/opt/homebrew/etc/prosody/` on Apple Silicon Homebrew). Adjust `plugin_paths` if your config dir differs.
2. Restart Prosody.
3. Create two accounts, for example:
   `prosodyctl register tom localhost 'a-local-password'`
   `prosodyctl register adam localhost 'a-local-password'`
4. Keep the Bananas scheme on `MockMessagingClient` until those accounts answer. Then swap the app onto `XMPPMessagingClient` (localhost:5222, domain `localhost`).

The local config leaves `c2s` encryption optional so a first loop can run without certificates. Production (M9) requires TLS.

Federation is toggled with `federation_enabled` in the Prosody config (`false` by default; set `true` and restart Prosody to allow s2s for testing — open 5269 if needed). Open in-band registration is off. Invites are required for signup: a signed-in user gets a token via **BananaApps → BananaChat → Friends → Get Invite…** and shares it however they like. That needs `allow_user_invites = true` **on the VirtualHost** (and a Prosody reload) so invites include registration (`ibr=y`). Without it, Prosody only issues contact invites. Operator `prosodyctl register` is still enough for the Tom ↔ Adam loop.

`mod_require_whatevski` rejects c2s binds whose resource is not `whatevski` (Banana’s client resource). That blocks other XMPP apps casually; it is spoofable if someone sets that resource on purpose. `unrestricted_c2s_users` (`tom`, `clyde`) may bind any resource.

## Production sketch

One Ubuntu LTS Droplet, packages.prosody.im, certbot + `prosodyctl --root cert import`, UFW 22/80/443/5222, snapshots. Deploy `buttle.me.cfg.lua` into `/etc/prosody/conf.d/` and both `mod_require_whatevski.lua` and `mod_welcome_buddy.lua` into `/etc/prosody/modules/` (`plugin_paths = { "/etc/prosody/modules" }`). Recreate from this directory; do not rely on undocumented server state. `welcome_buddy = "tom"` mutual-subscribes every new account with Tom (account-only invites do not do this on their own).
