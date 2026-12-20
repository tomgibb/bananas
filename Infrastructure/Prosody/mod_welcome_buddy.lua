-- Always mutual-subscribe new accounts with a welcome buddy (default: tom).
-- Account-only invites (urn:xmpp:invite#create-account) do not seed a roster
-- contact; contact+account invites only seed the inviter. This covers both.

local rostermanager = require "core.rostermanager";

local welcome = module:get_option_string("welcome_buddy", "tom");

-- One-way subscribe: user will see contact; contact will see user after the reverse call.
local function subscribe(host, user_username, contact_username)
	local user_jid = user_username .. "@" .. host;
	local contact_jid = contact_username .. "@" .. host;
	rostermanager.set_contact_pending_out(user_username, host, contact_jid);
	rostermanager.set_contact_pending_in(contact_username, host, user_jid);
	rostermanager.subscribed(contact_username, host, user_jid);
	rostermanager.process_inbound_subscription_approval(user_username, host, contact_jid);
end

local function subscribe_both(host, user1, user2)
	subscribe(host, user1, user2);
	subscribe(host, user2, user1);
end

module:hook("user-registered", function (event)
	local username = event.username;
	if not username or username == welcome then
		return;
	end
	local host = module.host;
	module:log("info", "Welcome buddy: mutual subscribe %s <-> %s", welcome, username);
	subscribe_both(host, welcome, username);
	rostermanager.roster_push(welcome, host, username .. "@" .. host);
	rostermanager.roster_push(username, host, welcome .. "@" .. host);
end);
