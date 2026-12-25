-- The addon API's HUD switches (AZS_SetHudShown, AZS_IsHudShown, AZS_HUD_CVARS) over our own
-- HUD, and the frames kept over the level-up cards (AZS_SetOnTopOfScreens). An addon that draws
-- its own clock, meter or boss bars puts ours away with these; ours read AZS_IsHudShown where they
-- show (each file's HudOn).
--
-- The parts and what each is of ours (AzerothSurvivors):
--   clock       the run tracker (AZSTrackerFrame) and the run bar's clock, next boss and rift bar
--   bosses      the run bar's boss health line
--   tally       the run bar's zone, level, kills, gold and cache line
--   build       the spell bar (AZSSpellBar) and the worn jewelry row (AZSGearRow)
--   banners     the banners mid-screen (our Show Banners setting)
--   loot        the boss gear toasts (AZSLOOT)
--   meter       the damage meter (AZSMeterFrame; our Show Damage Meter setting)
--   levels      the run bar's "level-ups stored, press T" line
--   flag        the guardians' lairs on the minimap
--   revive      the revive panel: "You are down" and the revive bar (AZSRevivePanel)
--   localClock  the stock clock on the minimap (TimeManagerClockButton)
--
-- Each part is a CVar of its own (hud<Part>, AZS_HUD_CVARS), "0" put away; banners and meter are
-- our own settings' boxes instead. A CVar an addon registers is never archived by this client, so
-- the parts put away are kept in AZS_API_HUD (this addon's saved variables) and set again as it
-- loads, each with the addon that put it away: once that addon is gone, the part shows again.

AZS_API = AZS_API or {};

local PARTS = {
	clock = "hudClock", bosses = "hudBosses", tally = "hudTally", build = "hudBuild",
	banners = "hudBanners", loot = "hudLoot", meter = "hudMeter", levels = "hudLevels",
	flag = "hudFlag", revive = "hudRevive", localClock = "hudLocalClock",
};

-- The parts that are our own Interface page's settings (AZS_Setting keys, AzerothSurvivors/Settings.lua).
local SETTING = { banners = "banners", meter = "meter" };

AZS_HUD_CVARS = {};
for part, cvar in pairs(PARTS) do
	AZS_HUD_CVARS[part] = cvar;
	if RegisterCVar then
		pcall(RegisterCVar, cvar, "1");
	end
end

-- Show or hide one of the run's screens, or all of them for `part` nil or "all".
local Apply;

-- Set while this file writes a part's CVar itself: the SetCVar hook below leaves those alone.
local writing = false;

local function WriteCVar(part, shown)
	writing = true;
	SetCVar(AZS_HUD_CVARS[part], shown and "1" or "0");
	writing = false;
end

-- The addon whose code asked (the first folder on the Lua stack past this one's), nil from a macro
-- or /script.
local function CallerAddOn()
	for line in string.gmatch(debugstack(2, 8, 0) or "", "[^\n]+") do
		local folder = string.match(line, "AddOns\\([^\\]+)\\");
		if folder and folder ~= "AzerothSurvivorsAPI" then
			return folder;
		end
	end
	return nil;
end

-- Whether addon `folder` is still there for this character (enabled and loadable).
local function Present(folder)
	local _, _, _, enabled, loadable = GetAddOnInfo(folder);
	return (enabled and loadable) and true or false;
end

-- AZS_API_HUD[part]: the folder of the addon that put the part away, so it shows again once that
-- addon is gone; false for a part put away by hand (a macro, a CVar), which stays away.
-- AZS_API_HUD.owned: 1 once the save's owners can be trusted (the load below).
local function SetPart(part, shown, owner)
	AZS_API_HUD = AZS_API_HUD or {};
	local key = SETTING[part];
	if key then
		AZS_SetSetting(key, shown and true or false);
		-- a box of our own put away by hand is the player's own choice: nothing to give back
		if shown or not owner then
			AZS_API_HUD[part] = nil;
		else
			AZS_API_HUD[part] = owner;
		end
	else
		WriteCVar(part, shown);
		if shown then
			AZS_API_HUD[part] = nil;
		else
			AZS_API_HUD[part] = owner or false;
		end
	end
	Apply(part);
end

function AZS_SetHudShown(part, shown)
	local owner = CallerAddOn();
	if not part or part == "all" then
		for each in pairs(AZS_HUD_CVARS) do
			SetPart(each, shown, owner);
		end
	elseif AZS_HUD_CVARS[part] then
		SetPart(part, shown, owner);
	end
end

-- An addon may write a part's CVar itself instead of asking AZS_SetHudShown. The part is that addon's
-- then too; without an owner it would count as put away by hand and stay away for good.
local PART_OF = {};
for part, cvar in pairs(PARTS) do
	if not SETTING[part] then
		PART_OF[string.lower(cvar)] = part;
	end
end
hooksecurefunc("SetCVar", function(cvar, value)
	local part = not writing and type(cvar) == "string" and PART_OF[string.lower(cvar)];
	if not part then
		return;
	end
	AZS_API_HUD = AZS_API_HUD or {};
	if tostring(value) == "0" then
		AZS_API_HUD[part] = CallerAddOn() or false;
	else
		AZS_API_HUD[part] = nil;
	end
end);

local editorHud = false;

-- The parts a mode puts away for its whole run (AZS_SetModeHud), part -> true: a time trial has no
-- horde to track, no damage to meter. Not an addon's choice, so AZS_API_HUD keeps none of them.
local modeAway = {};

function AZS_IsHudShown(part)
	if editorHud and part ~= "localClock" then return false; end
	local cvar = AZS_HUD_CVARS[part];
	if not cvar then
		return nil;
	end
	if modeAway[part] then
		return false;
	end
	local key = SETTING[part];
	if key then
		return not (AZS_Setting and AZS_Setting(key) == false);
	end
	return GetCVar(cvar) ~= "0";
end

-- ─── Putting a part away at once ─────────────────────────────────────────────────────────────────
-- Ours check the part where they show (their OnUpdate loops and line handlers); this brings the
-- change in now rather than at the next line.

local function ApplyLocalClock()
	local button = _G["TimeManagerClockButton"];
	if not button then
		return;
	end
	if not button.azsHudHooked then
		button.azsHudHooked = true;
		button:HookScript("OnShow", function(self)
			if not AZS_IsHudShown("localClock") then
				self:Hide();
			end
		end);
	end
	if AZS_IsHudShown("localClock") then
		button:Show();
	else
		button:Hide();
	end
end

Apply = function(part)
	local shown = AZS_IsHudShown(part);
	if part == "clock" then
		if not shown and AZSTrackerFrame then
			AZSTrackerFrame:Hide();
		end
	elseif part == "meter" then
		if AZS_ApplyMeterSettings then
			AZS_ApplyMeterSettings();
		end
	elseif part == "build" then
		if AZSSpellBar then
			if shown then
				AZSSpellBar:Show();
			else
				AZSSpellBar:Hide();
			end
		end
		if AZS_UpdateGearRow then
			AZS_UpdateGearRow();
		end
	elseif part == "flag" then
		if AZS_UpdateLairMarks then
			AZS_UpdateLairMarks();
		end
	elseif part == "revive" then
		if not shown and AZSRevivePanel then
			AZSRevivePanel:Hide();
		end
	elseif part == "localClock" then
		ApplyLocalClock();
	end
end

-- Put the parts of the list `parts` away for the run the mode plays; nil gives them all back.
function AZS_SetModeHud(parts)
	local before = modeAway;
	modeAway = {};
	for _, part in ipairs(parts or {}) do
		modeAway[part] = true;
	end
	for part in pairs(AZS_HUD_CVARS) do
		if (before[part] ~= nil) ~= (modeAway[part] ~= nil) then
			Apply(part);
		end
	end
end

-- A temporary editor view keeps the player's saved HUD settings intact.
local editorAlpha = {};
function AZS_SetEditorHud(active)
	if editorHud == active then return; end
	editorHud = active;
	if AZS_SetEditorActionBarsHidden then AZS_SetEditorActionBarsHidden(active); end
	if active then
		for _, name in ipairs({
            "AZSHudFrame", "PlayerFrame", "AzerothSurvivorsUnitFramePlayer", "RaidWarningFrame",
            "AzerothSurvivorsSurvivorsResources", "AzerothSurvivorsMicroMenu",
            "AzerothSurvivorsMicroMenuToggleButton", "AzerothSurvivorsMinimapStatusButton",
        }) do
			local frame = _G[name];
			if frame then
				editorAlpha[frame] = frame:GetAlpha();
				frame:SetAlpha(0);
			end
		end
	else
		for frame, alpha in pairs(editorAlpha) do frame:SetAlpha(alpha); end
		editorAlpha = {};
	end
	for part in pairs(AZS_HUD_CVARS) do Apply(part); end
end

local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:RegisterEvent("PLAYER_ENTERING_WORLD");
loader:RegisterEvent("PLAYER_LOGOUT");
loader:SetScript("OnEvent", function(self, ev, name)
	if ev == "ADDON_LOADED" then
		if name == "AzerothSurvivorsAPI" then
			-- the parts put away last session, before any other addon asks; one whose addon is gone
			-- (uninstalled, switched off) shows again, once
			AZS_API_HUD = AZS_API_HUD or {};
			-- Saves from before the SetCVar hook hold parts an addon put away as put away by hand, and
			-- nothing tells the two apart. They all show again, once: an addon still there puts its
			-- own away anew, with its name.
			local old = not AZS_API_HUD.owned;
			for part, value in pairs(AZS_API_HUD) do
				if not AZS_HUD_CVARS[part] or (old and value == false) then
					AZS_API_HUD[part] = nil;
				elseif type(value) == "string" and not Present(value) then
					AZS_API_HUD[part] = nil;
					if SETTING[part] then
						AZS_SetSetting(SETTING[part], true);
						Apply(part);
					end
				elseif not SETTING[part] then
					WriteCVar(part, false);
				end
			end
			AZS_API_HUD.owned = 1;
		elseif name == "Blizzard_TimeManager" then
			ApplyLocalClock();
		end
	elseif ev == "PLAYER_ENTERING_WORLD" then
		-- our settings' parts apply with our settings
		for part in pairs(AZS_HUD_CVARS) do
			if not SETTING[part] then
				Apply(part);
			end
		end
	elseif ev == "PLAYER_LOGOUT" then
		-- a CVar set by hand (/script SetCVar("hudFlag", "0")) is kept too, an addon's part keeps its
		-- owner
		AZS_API_HUD = AZS_API_HUD or {};
		for part, cvar in pairs(AZS_HUD_CVARS) do
			if not SETTING[part] then
				if GetCVar(cvar) ~= "0" then
					AZS_API_HUD[part] = nil;
				elseif AZS_API_HUD[part] == nil then
					AZS_API_HUD[part] = false;
				end
			end
		end
	end
end);

-- ─── Over the level-up cards ─────────────────────────────────────────────────────────────────────
-- The frames kept over the level-up and jewelry cards (AZSCardsFrame) and the treasury's screen
-- (AZSVaultVeil) while they are up, by their global names; AZS_ON_TOP_FRAMES is the names with ","
-- between. Such a frame is raised to FULLSCREEN_DIALOG while a screen is up (the cards are DIALOG,
-- the veil FULLSCREEN) and put back after, so it draws over them and takes its own clicks there.

AZS_ON_TOP = AZS_ON_TOP or {};
AZS_ON_TOP_FRAMES = AZS_ON_TOP_FRAMES or "";

local ON_TOP_STRATA = "FULLSCREEN_DIALOG";
local SCREENS = { "AZSCardsFrame", "AZSVaultVeil" };

-- name -> { strata, level } as it was before it was raised
local raised = {};

local function ScreenUp()
	for _, name in ipairs(SCREENS) do
		local f = _G[name];
		if f and f:IsShown() then
			return true;
		end
	end
	return false;
end

local function ApplyOnTop()
	local up = ScreenUp();
	for name, saved in pairs(raised) do
		if not up or not AZS_ON_TOP[name] then
			local f = _G[name];
			if f and f.SetFrameStrata then
				f:SetFrameStrata(saved[1]);
				f:SetFrameLevel(saved[2]);
			end
			raised[name] = nil;
		end
	end
	if not up then
		return;
	end
	for name in pairs(AZS_ON_TOP) do
		local f = _G[name];
		if not raised[name] and type(f) == "table" and f.SetFrameStrata then
			raised[name] = { f:GetFrameStrata(), f:GetFrameLevel() };
			f:SetFrameStrata(ON_TOP_STRATA);
			if f.Raise then
				f:Raise();
			end
		end
	end
end

-- A frame's global name, the frame given or its name.
function AZS_FrameName(frame)
	if type(frame) == "table" and frame.GetName then
		return frame:GetName();
	end
	return frame;
end

-- Keep `frame` (a frame or its global name) and every frame under it over the level-up and
-- jewelry cards while they are up, taking its own clicks there; `on` false puts it back under.
function AZS_SetOnTopOfScreens(frame, on)
	local name = AZS_FrameName(frame);
	if type(name) ~= "string" or name == "" then
		error("AZS_SetOnTopOfScreens(frame, on): the frame needs a global name", 2);
	end
	if on then
		AZS_ON_TOP[name] = 1;
	else
		AZS_ON_TOP[name] = nil;
	end
	local names = {};
	for n in pairs(AZS_ON_TOP) do
		table.insert(names, n);
	end
	table.sort(names);
	AZS_ON_TOP_FRAMES = table.concat(names, ",");
	ApplyOnTop();
end

function AZS_IsOnTopOfScreens(frame)
	local name = AZS_FrameName(frame);
	return name ~= nil and AZS_ON_TOP[name] ~= nil;
end

for _, name in ipairs(SCREENS) do
	local f = _G[name];
	if f then
		f:HookScript("OnShow", ApplyOnTop);
		f:HookScript("OnHide", ApplyOnTop);
	end
end

-- A frame named before it existed, or made later, is raised the next moment a screen is up.
local watch = CreateFrame("Frame");
local wait = 0;
watch:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.25;
	if next(AZS_ON_TOP) ~= nil or next(raised) ~= nil then
		ApplyOnTop();
	end
end);
