-- Milestone 1 stub. Not a production config.
-- Closed service: no s2s. Invite-only registration. No MAM.

admins = { }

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
}

modules_disabled = {
    "s2s";
}

allow_registration = true
registration_invite_only = true
c2s_require_encryption = true

VirtualHost "localhost"
    authentication = "internal_hashed"
