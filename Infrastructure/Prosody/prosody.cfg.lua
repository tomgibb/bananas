-- Milestone 5 local loop. Not a production config.
-- Invite-only in-app registration (M6).
-- c2s encryption is off here so localhost can run without certificates.
-- Milestone 9 turns encryption back on with a real cert.
--
-- Copy this file, mod_require_whatevski.lua, and mod_welcome_buddy.lua into
-- the Prosody config directory (e.g. /opt/homebrew/etc/prosody/) so plugins load.

admins = { }

plugin_paths = { "/opt/homebrew/etc/prosody" }

-- Federation (s2s). false = closed service; true = allow other XMPP servers (for testing).
federation_enabled = false

modules_enabled = {
    "roster";
    "saslauth";
    "tls";
    "disco";
    "pep";
    "vcard_legacy";
    "blocklist";
    "offline";
    "smacks";
    "ping";
    "limits";
    "register";
    "invites";
    "invites_adhoc";
    "invites_register";
    "require_whatevski";
    "welcome_buddy";
}

-- New accounts always get a mutual roster subscription with this local user.
welcome_buddy = "tom"

modules_disabled = {}
if not federation_enabled then
    table.insert(modules_disabled, "s2s")
end

allow_registration = true
registration_invite_only = true
c2s_require_encryption = false
required_client_resource = "whatevski"
unrestricted_c2s_users = { "tom", "clyde" }

VirtualHost "localhost"
    authentication = "internal_hashed"
    -- Required so Friends → Get Invite creates account invites (ibr=y), not contact-only.
    allow_user_invites = true
