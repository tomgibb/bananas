# Local and production Prosody

Do not deploy production from this stub yet. Milestone 9.

## Local (Milestone 5)

Install Prosody from https://prosody.im/download/package_repository or Homebrew.

1. Copy `prosody.cfg.lua` toward `/usr/local/etc/prosody/` or `/etc/prosody/` (path depends on install).
2. Create an invite: `prosodyctl mod_invites generate localhost`
3. Point a Debug build of the app at localhost (M6).

Federation (`s2s`) is disabled. Open in-band registration is off. Invites are required.

## Production sketch

One Ubuntu LTS Droplet, packages.prosody.im, certbot + `prosodyctl --root cert import`, UFW 22/80/443/5222, snapshots. Recreate from this directory; do not rely on undocumented server state.
