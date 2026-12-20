-- Production VirtualHost for buttle.me.
-- Invite-only in-app registration.
-- Banana-only c2s: mod_require_whatevski rejects other client resources.
-- Put certificates in /etc/prosody/certs/ (certbot / prosodyctl cert import).
--
-- Install this file under /etc/prosody/conf.d/ (or merge into prosody.cfg.lua).
-- Put mod_require_whatevski.lua and mod_welcome_buddy.lua in /etc/prosody/modules/.

admins = { "tom@buttle.me" }

plugin_paths = { "/etc/prosody/modules" }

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
c2s_require_encryption = true
required_client_resource = "whatevski"
unrestricted_c2s_users = { "tom", "clyde" }

VirtualHost "buttle.me"
    authentication = "internal_hashed"
    -- Required so Friends → Get Invite creates account invites (ibr=y), not contact-only.
    allow_user_invites = true
    ssl = {
        certificate = "/etc/prosody/certs/buttle.me.crt";
        key = "/etc/prosody/certs/buttle.me.key";
    }
