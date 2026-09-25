-- Reject non-Banana clients by requiring the Whatevski resource name.
-- Spoofable by anyone who knows the resource; still blocks casual clients.
-- unrestricted_c2s_users may bind any resource (other clients).
-- Federation is already off via modules_disabled = { "s2s" }.

local required = module:get_option_string("required_client_resource", "whatevski");
local unrestricted = module:get_option_set("unrestricted_c2s_users", {});

module:hook("pre-resource-bind", function (event)
	local username = event.session and event.session.username;
	if username and unrestricted:contains(username) then
		return;
	end
	local resource = event.resource;
	if resource ~= required then
		module:log("info", "Rejecting resource %q for %s (required %q)", tostring(resource), tostring(username), required);
		return false, "not-authorized", "Only the Banana client may connect";
	end
end);
