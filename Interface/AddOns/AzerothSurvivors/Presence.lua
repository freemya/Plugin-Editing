-- Discord's status while a run or a hub is on screen (AZS_SetPresence, benilla-app presence.rs):
-- the hero and the zone, solo or co-op, and in a lobby the party, with an Ask to Join on the
-- host's lobby (the lobby's code is the join secret). The hero menu says its own lines
-- (SurvivorsCoop.lua PublishPresence).
--
-- English, whatever the player's language: the people who read it do not share it. The class and
-- the zone are named as this client names them. The Network page's "Show My Game in Discord" box
-- (the CVar azsDiscordPresence, on unless it says "0") takes the status away.

local lastSetting;

local function Enabled()
	return GetCVar("azsDiscordPresence") ~= "0";
end

local function Publish()
	if not AZS_SetPresence then
		return;
	end
	lastSetting = Enabled();
	if not lastSetting then
		AZS_SetPresence(nil);
		return;
	end
	local zone, coop = AZS_ZONE or {}, AZS_COOP_STATE or {};
	-- Before the server has told the zone there is nothing to say: the hero menu's line stands.
	if not zone.zname or zone.zname == "" then
		return;
	end
	local hub = zone.hub == "1";
	local details = zone.zname;
	if not hub and zone.cname and zone.cname ~= "" then
		details = zone.cname .. " · " .. zone.zname;
	end
	local state = "Solo run";
	if hub then
		state = "In the hub";
	elseif coop.side == "host" or coop.side == "guest" then
		state = "Co-op run";
	end
	local activity = { details = details, state = state };
	-- A hub's lobby has no code: it is no party.
	if coop.code and coop.code ~= "" and (coop.size or 0) > 0 then
		local most = (coop.most or 0) > 0 and coop.most or 5;
		activity.code = coop.code;
		activity.size = coop.size;
		activity.max = most;
		activity.public = coop.open == true;
		activity.joinable = coop.side == "host" and coop.size < most;
	end
	AZS_SetPresence(activity);
end

-- The lobby changed (Friends.lua OnCoop).
function AZS_PresenceChanged()
	Publish();
end

AZS.On("AZSZONE", function()
	Publish();
end);

-- The box is the player's: a change of it is heard within a few seconds, and the world entry says
-- the status first.
local frame = CreateFrame("Frame");
local waited = 0;
frame:RegisterEvent("PLAYER_ENTERING_WORLD");
frame:SetScript("OnEvent", function()
	Publish();
end);
frame:SetScript("OnUpdate", function(_, elapsed)
	waited = waited + elapsed;
	if waited < 2 then
		return;
	end
	waited = 0;
	if lastSetting ~= nil and Enabled() ~= lastSetting then
		Publish();
	end
end);
