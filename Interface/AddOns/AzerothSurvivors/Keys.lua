-- The two keys that start effects in a run. The Set Effect key (AZS_SET, Q at first) starts the rogue's Darkness (Path of Darkness
-- set) and every effect a set or a pack gives `trigger = { event = "set_key" }`; the Trinket key (AZS_TRINKET, E at first) starts the
-- effects a worn ring, trinket or amulet gives `trigger = { event = "trinket_key" }`. survivors-sim answers `AZSCMD set` and
-- `AZSCMD trinket` and tells each key in a line, AZSSET and AZSTRINKET:
-- has=<0|1>;ready=<0|1>;on=<0|1>;cd=<seconds left>;cdmax=<total>;left=<seconds of Darkness left>;auto=<0|1>.
-- Automatic bonuses need no manual controls. The pad's LT and X and the round touch buttons press the same keys.

local L = AZS_L;
BINDING_NAME_AZS_SET = L["Trigger Set Effect"];
BINDING_NAME_AZS_TRINKET = L["Use Trinket"];

local function Fresh()
	return { has = 0, ready = 0, on = 0, cd = 0, cdmax = 0, left = 0, at = 0, auto = 0 };
end
local STATE = { set = Fresh(), trinket = Fresh() };
local lastPress = { set = 0, trinket = 0 };

-- has (a button belongs on the screen: something wants a press), ready, on, seconds of cooldown left, cooldown total, seconds of
-- Darkness left (counted down from the line's arrival).
local function KeyState(slot)
	local s = STATE[slot];
	local gone = GetTime() - s.at;
	return s.has == 1 and s.auto ~= 1, s.ready == 1, s.on == 1, math.max(0, s.cd - gone), s.cdmax, math.max(0, s.left - gone);
end

function AZS_SetKeyState()
	return KeyState("set");
end

function AZS_TrinketKeyState()
	return KeyState("trinket");
end

local function Press(slot)
	local s = STATE[slot];
	if s.has ~= 1 or s.auto == 1 then
		return;
	end
	local now = GetTime();
	if now - lastPress[slot] < 0.15 then
		return;
	end
	lastPress[slot] = now;
	SendAddonMessage("AZSCMD", slot, "PARTY");
end

function AZS_SetKey()
	Press("set");
end

function AZS_TrinketKey()
	Press("trinket");
end

local function Listen(slot)
	return function(msg)
		local f = AZS.ParseKV(msg);
		local s = STATE[slot];
		s.has = tonumber(f.has) or 0;
		s.auto = tonumber(f.auto) or 0;
		s.ready = tonumber(f.ready) or 0;
		s.on = tonumber(f.on) or 0;
		s.cd = tonumber(f.cd) or 0;
		s.cdmax = tonumber(f.cdmax) or 0;
		s.left = tonumber(f.left) or 0;
		s.at = GetTime();
	end
end
AZS.On("AZSSET", Listen("set"));
AZS.On("AZSTRINKET", Listen("trinket"));

AZS.On("AZSEND", function()
	STATE.set.has = 0;
	STATE.trinket.has = 0;
end);

-- Q and E turn the hero in the game's own default key set (A and D strafe). Once per character a hero who has not bound the action
-- takes the key while it still turns or is free. A hero who bound Darkness before game 0.8.20 (AZS_DARKNESS, key 1 at first) keeps
-- that key for the Set Effect key; the 1 that Darkness took from the first action button goes back to it.
local TAKES = {
	{ "AZS_SET", "Q", "TURNLEFT", "setKeySet" },
	{ "AZS_TRINKET", "E", "TURNRIGHT", "trinketKeySet" },
};

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	AZS_SETTINGS = AZS_SETTINGS or {};
	local changed = false;
	if not AZS_SETTINGS.setKeySet and not GetBindingKey("AZS_SET") then
		for _, key in ipairs({ GetBindingKey("AZS_DARKNESS") }) do
			SetBinding(key, key == "1" and "ACTIONBUTTON1" or "AZS_SET");
			changed = true;
		end
	end
	for _, take in ipairs(TAKES) do
		local action, key, stock, flag = take[1], take[2], take[3], take[4];
		if not AZS_SETTINGS[flag] then
			AZS_SETTINGS[flag] = true;
			local held = GetBindingAction(key) or "";
			if not GetBindingKey(action) and (held == "" or held == stock) then
				SetBinding(key, action);
				changed = true;
			end
		end
	end
	if changed and SaveBindings and GetCurrentBindingSet then
		SaveBindings(GetCurrentBindingSet());
	end
end);

SLASH_AZSSET1 = "/azsset";
SLASH_AZSSET2 = "/azsdarkness";
SlashCmdList["AZSSET"] = function()
	AZS_SetKey();
end;

SLASH_AZSTRINKET1 = "/azstrinket";
SlashCmdList["AZSTRINKET"] = function()
	AZS_TrinketKey();
end;
