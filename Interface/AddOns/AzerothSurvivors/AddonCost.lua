-- How much of every frame the player's addons use, measured while the game runs. The engine adds up
-- the time each addon's scripts take (OnUpdate, OnEvent, clicks: ResetCPUUsage, UpdateAddOnCPUUsage
-- and GetAddOnCPUUsage); this file turns it into milliseconds per frame, keeps the numbers in the
-- azsAddonCost CVar for the hero menu's AddOns window (SurvivorsAddons.lua), and tells the player in
-- the chat, once per addon, when one takes much. The addons that ship with the game are left out.
--
-- The CVar: "<folder, lower case>=<ms per frame>,<level>;..." with level 1 (uses some) or 2 (slows
-- the game), for every addon of 0.05 ms or more, as of the last run that lasted a while.
--
-- An addon is charged for the scripts it wrote. Time the game's shared libraries spend running an
-- addon's callback (an Ace3 event, a C_Timer) is theirs: such an addon can read lighter than it is.

-- The folders that ship with the game, as SurvivorsAddons.lua's OWN names them (a test holds both
-- lists against ui/AddOns). AddonList.lua's window marks them too, so they are set before the gate.
local OWN = {};
for _, folder in ipairs({ "!AzerothSurvivorsCompat", "Ace3", "AzerothSurvivors", "AzerothSurvivorsAPI",
	"AzerothSurvivorsUI", "LibActionButton-1.0" }) do
	OWN[string.lower(folder)] = true;
end
AZS.OWN_ADDONS = OWN;

if not GetAddOnCPUUsage or not GetNumAddOns then
	return;
end

local CVAR = "azsAddonCost";
-- Milliseconds per frame. A frame at 60 FPS is 16.7 ms; the game's own rule is that a handler over
-- 0.1 ms that does not need every frame runs less often (docs/operations/PERF-BASELINE.md).
-- shortcut: judged by one threshold pair for every machine; scale it by the frame time when slow
-- machines get warned for addons that are fine on theirs.
local SOME, MUCH = 0.3, 1.0;
-- Seconds measured between two readings, before the first number is kept or told, and between two
-- writes of the CVar (it is a file write).
local WINDOW, WAIT, KEEP = 5, 20, 30;
-- Per addon (its folder's key): the milliseconds measured, and its title for the chat line.
local used, titles, told = {}, {}, {};
-- The frames and seconds those milliseconds were measured over.
local frames, seconds = 0, 0;
local kept, writeAt = nil, 0;

-- A folder as the CVar names it: lower case, without what frames its entries.
local function Key(folder)
	return (string.gsub(string.lower(folder), '[;=,"%c]', "_"));
end

local function Level(perFrame)
	if perFrame >= MUCH then
		return 2;
	elseif perFrame >= SOME then
		return 1;
	end
	return 0;
end

-- A title without its colour codes.
local function Plain(text)
	text = string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", "");
	return (string.gsub(text, "|r", ""));
end

-- What the engine counted since the last reading, added to the totals, and counting again.
local function Read()
	UpdateAddOnCPUUsage();
	for i = 1, GetNumAddOns() do
		local name, title = GetAddOnInfo(i);
		if name and not OWN[string.lower(name)] and IsAddOnLoaded(i) then
			local ms = GetAddOnCPUUsage(i);
			if ms and ms > 0 then
				local key = Key(name);
				used[key] = (used[key] or 0) + ms;
				titles[key] = Plain(title or name);
			end
		end
	end
	ResetCPUUsage();
end

-- The CVar's value for the totals so far.
local function Pack()
	local list = {};
	for key, ms in pairs(used) do
		local perFrame = ms / frames;
		if perFrame >= 0.05 then
			list[#list + 1] = string.format("%s=%.2f,%d", key, perFrame, Level(perFrame));
		end
	end
	table.sort(list);
	return table.concat(list, ";");
end

-- An addon that takes much is told once, with how to switch it off. The window is in the hero
-- menu, which the game menu's way back to the menu leads to.
local function Tell()
	for key, ms in pairs(used) do
		local perFrame = ms / frames;
		if not told[key] and Level(perFrame) == 2 then
			told[key] = true;
			DEFAULT_CHAT_FRAME:AddMessage("|cffff8040" .. string.format(
				AZS_L["%s slows the game: its scripts take %.1f ms of every frame. Switch it off in the AddOns window of the main menu if the game stutters."],
				titles[key], perFrame) .. "|r");
		end
	end
end

local frame, counted, elapsed = CreateFrame("Frame"), 0, 0;
frame:SetScript("OnUpdate", function(_, dt)
	counted = counted + 1;
	elapsed = elapsed + dt;
	if elapsed < WINDOW then
		return;
	end
	Read();
	frames, seconds = frames + counted, seconds + elapsed;
	counted, elapsed = 0, 0;
	if seconds < WAIT or frames == 0 then
		return;
	end
	Tell();
	local now = GetTime();
	if now >= writeAt then
		writeAt = now + KEEP;
		local packed = Pack();
		if packed ~= kept then
			kept = packed;
			pcall(SetCVar, CVAR, packed);
		end
	end
end);

-- The engine records from the first reset: what the addons did before is not counted.
ResetCPUUsage();
