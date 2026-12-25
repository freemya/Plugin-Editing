-- Azeroth Survivors for 3.3.5a: the run on screen, off the server's addon lines (Core.lua routes
-- them). The server speaks AZSZONE, AZSRUN, AZSBOSSES, AZSUNITS, AZSSPELLS, AZSCARDS, AZSCHESTS,
-- AZSBANNER and AZSEND in Azeroth Survivors' field grammar ("k=v;k=v", lists "a,b;a,b") with its
-- field lists; this addon answers with AZSCMD lines.
-- This file: the run's state (AZSRUN, AZSZONE, AZSBOSSES), the run bar, the pause behind the menus
-- and what every world entry sets. Units.lua, Spells.lua, Banner.lua, Cards.lua and Spoils.lua
-- carry the rest of the run's screen.

AZS_ZONE = {};
AZS_RUN = {};
AZS_POWER = {};
AZS_SCHEDULE = {};
AZS_UNITS = {};
AZS_SPELLS = {};
AZS_CARDS = {};
AZS_END = {};
-- The hero's buffs (AZSBUFFS: `spell,left[,stacks]`), `left` counting from AZS_BUFFS_UPDATED.
AZS_BUFFS = {};
AZS_PLAYER_BUFFS = {};
-- The hero's stats as they act now (AZSSTATS), for the character window.
AZS_RUNSTATS = {};
-- The cursed chest's hexes holding now (AZSHEX: `key,until,secs,pct`, `until` on the run clock,
-- AZS_GetRunTime), the run tracker's round icons.
AZS_HEXES = {};

BINDING_HEADER_AZS = "Azeroth Survivors";
BINDING_NAME_AZS_OPENLEVELS = AZS_L["Open Level-Ups"];
BINDING_NAME_AZS_INSPECT = AZS_L["Character"];
BINDING_NAME_AZS_FRIENDS = AZS_L["Friends"];
BINDING_NAME_AZS_EDITMODE = AZS_L["Edit Interface"];
BINDING_NAME_AZS_EMOTEWHEEL = AZS_L["Emote Wheel"];

-- The default key for the stored level-ups, set only when the player has bound none.
local DEFAULT_OPEN_KEY = "T";
local L = AZS_L;
local Send = AZS.SendCommand;
local Clock = AZS.Clock;

-- The run's zone as AZSZONE names it, with its Heroic tier past Normal: "Elwynn — Heroic II".
function AZS_ZoneTitle()
	if not AZS_ZONE.zone then
		return "";
	end
	local title = string.upper(string.sub(AZS_ZONE.zone, 1, 1)) .. string.sub(AZS_ZONE.zone, 2);
	if (AZS_ZONE.dt or 0) > 0 and AZS_ZONE.diff then
		title = title .. " — " .. AZS_ZONE.diff;
	end
	return title;
end

-- The run's clock, carried on between the server's lines while it runs.
function AZS_GetRunTime()
	local t = AZS_RUN.t;
	if not t then
		return nil;
	end
	if AZS_RUN.ph == "playing" and AZS_RUN_UPDATED then
		t = t + (GetTime() - AZS_RUN_UPDATED);
	end
	return t;
end

-- The run bar: zone, clock, level, kills, next boss, stored level-ups.
local hud = CreateFrame("Frame", "AZSHudFrame", UIParent);
hud:SetWidth(520);
hud:SetHeight(46);
hud:SetPoint("TOP", UIParent, "TOP", 0, -12);
hud:Hide();

local line1 = hud:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
line1:SetPoint("TOP", hud, "TOP", 0, 0);
local line2 = hud:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
line2:SetPoint("TOP", line1, "BOTTOM", 0, -4);
local line3 = hud:CreateFontString(nil, "OVERLAY", "GameFontGreen");
line3:SetPoint("TOP", line2, "BOTTOM", 0, -4);

-- The rift bar (AZS_RIFT): the kills fill it toward the next boss, which comes when it is full.
local RIFT_BAR = IsAddOnLoaded("AzerothSurvivorsUI") and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\nameplate_bar"
	or "Interface\\TargetingFrame\\UI-StatusBar";
local rift = CreateFrame("StatusBar", "AZSRiftBar", hud);
rift:SetWidth(320);
rift:SetHeight(14);
rift:SetPoint("TOP", line3, "BOTTOM", 0, -6);
rift:SetStatusBarTexture(RIFT_BAR);
rift:SetStatusBarColor(0.93, 0.47, 0.12);
rift:SetMinMaxValues(0, 100);
rift:Hide();
local riftBg = rift:CreateTexture(nil, "BACKGROUND");
riftBg:SetPoint("TOPLEFT", rift, "TOPLEFT", -1, 1);
riftBg:SetPoint("BOTTOMRIGHT", rift, "BOTTOMRIGHT", 1, -1);
riftBg:SetTexture(0, 0, 0, 0.75);
local riftText = rift:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
riftText:SetPoint("CENTER", rift, "CENTER", 0, 0);

-- With AzerothSurvivorsUI the zone sits over the minimap and the kills in its ring's button (AzerothSurvivorsUI's
-- StatusBars), and its SurvivorsBossBar is the boss's health or the progress to the next boss.
local AZERITE = IsAddOnLoaded("AzerothSurvivorsUI");
local mapInfo = CreateFrame("Frame", "AZSMapInfo", UIParent);
mapInfo:SetWidth(200);
mapInfo:SetHeight(20);
mapInfo:SetPoint("BOTTOM", Minimap, "TOP", 0, 18);
mapInfo:Hide();
local mapZone = mapInfo:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
mapZone:SetPoint("BOTTOM", mapInfo, "BOTTOM", 0, 0);

-- Keep real-world time separate from the run timer and the minimap's kill counter.
local mapClock = CreateFrame("Frame", "AZSMapClock", Minimap);
mapClock:SetWidth(52);
mapClock:SetHeight(18);
mapClock:SetPoint("TOP", Minimap, "BOTTOM", 0, -4);
local mapTime = mapClock:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
mapTime:SetAllPoints(mapClock);
local clockAnchor;
local function UpdateMapClock()
	if not clockAnchor and AzerothSurvivorsMinimapStatusButton then
		clockAnchor = AzerothSurvivorsMinimapStatusButton;
		mapClock:ClearAllPoints();
		mapClock:SetPoint("TOP", clockAnchor, "BOTTOM", 0, 6);
	end
	if AZS_LocalTime then
		local hour, minute = AZS_LocalTime();
		mapTime:SetText(string.format("%02d:%02d", hour, minute));
	else
		-- The original WoW client supplies local time through date().
		mapTime:SetText(date("%H:%M"));
	end
end
mapClock:SetScript("OnShow", UpdateMapClock);
mapClock:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + elapsed;
	if self.acc >= 1 then
		self.acc = 0;
		UpdateMapClock();
	end
end);
UpdateMapClock();

local function NextBoss(now)
	for i = 1, table.getn(AZS_SCHEDULE) do
		local b = AZS_SCHEDULE[i];
		if b.state == "due" and b.at and b.at > now then
			return b;
		end
	end
	return nil;
end

-- Endless play brings its bosses on a timer and holds their names back (`nbs` "unknown"): the
-- seconds to the next one as of `now`, or nil. It counts down to the boss's run second (`nbat`),
-- as a schedule's `at`; `t + nbin` (whole seconds) moved from line to line and the count went up.
-- An older server sends no `nbat`: then `t + nbin` it is.
local function EncoreIn(now)
	local wait = tonumber(AZS_RUN.nbin);
	local at = tonumber(AZS_RUN.nbat) or (wait and wait >= 0 and (tonumber(AZS_RUN.t) or 0) + wait);
	if AZS_RUN.endless == 1 and AZS_RUN.nbs == "unknown" and at then
		return math.max(0, at - now);
	end
	return nil;
end

-- A HUD part another addon may put away (AzerothSurvivorsAPI's AZS_IsHudShown): clock, tally,
-- bosses, levels.
local function HudOn(part)
	return not AZS_IsHudShown or AZS_IsHudShown(part) ~= false;
end

local parkour;
-- The kart time trial (AZSKART): the lap, the times, and what just happened for a moment.
local kart, kartNote, kartNoteUntil;

-- A lap time in seconds as "m:ss.t"; none (0) as dashes.
local function LapTime(seconds)
	seconds = tonumber(seconds) or 0;
	if seconds <= 0 then
		return "-:--.-";
	end
	return string.format("%d:%04.1f", math.floor(seconds / 60), seconds % 60);
end

-- The HUD parts a kart run puts away (AZS_SetModeHud): no horde to track, no damage to meter.
local KART_AWAY = { "clock", "meter", "banners", "loot" };

local KART_NOTES = {
	line = "Go!", lap = "Lap done", finish = "Finish!", box = "Item!", full = "Bar full: the box is lost",
	rescue = "Back on the road", trip = "Spun out!", pad = "Boost!", hit = "Hit by a rocket!", blocked = "Blocked!",
};

-- The count to Go in the middle of the screen: 3, 2, 1 (cd 3 to 1), "Get ready!" before them (-2), the wait for the
-- other racers (-1), and "GO!" for a moment when it falls.
local kartCount = CreateFrame("Frame", "AZSKartCount", UIParent);
kartCount:SetWidth(520);
kartCount:SetHeight(140);
kartCount:SetPoint("CENTER", UIParent, "CENTER", 0, 150);
kartCount:Hide();
local kartCountText = kartCount:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
kartCountText:SetPoint("CENTER", kartCount, "CENTER", 0, 0);
local kartCountSize, kartGoUntil;
local KART_COUNT_COLOR = { [3] = "|cffff4040", [2] = "|cffffd040", [1] = "|cff60ff60" };

local function KartCount(cd)
	local text, size = nil, 110;
	if cd and cd >= 1 then
		text = (KART_COUNT_COLOR[cd] or "|cffffffff") .. cd .. "|r";
	elseif cd == -2 then
		text, size = "|cffffffff" .. L["Get ready!"] .. "|r", 54;
	elseif cd == -1 then
		text, size = "|cffcccccc" .. L["Waiting for the other racers..."] .. "|r", 30;
	elseif kartGoUntil and GetTime() < kartGoUntil then
		text = "|cff60ff60" .. L["GO!"] .. "|r";
	end
	if not text then
		kartCount:Hide();
		return;
	end
	if size ~= kartCountSize then
		kartCountText:SetFont("Fonts\\FRIZQT__.TTF", size, "OUTLINE");
		kartCountSize = size;
	end
	kartCountText:SetText(text);
	kartCount:Show();
end

-- The number keys press the bar's slots in a kart run (elsewhere they are the hero's own keys, 1 is the rogue's Darkness):
-- an override binding the run's end clears.
local kartKeys;
local function KartKeys(on)
	if on and not kartKeys then
		kartKeys = CreateFrame("Frame");
		for i = 1, 6 do
			SetOverrideBindingClick(kartKeys, true, tostring(i), "AzerothSurvivorsActionBar1Button" .. i);
		end
	elseif not on and kartKeys then
		ClearOverrideBindings(kartKeys);
		kartKeys = nil;
	end
end

-- A press of a bar button in a kart run uses the item in that slot: the server's bar holds the items alone, the first
-- slots first (a kart mode with no items has no use for it: the server ignores the command). It is no cast: the stand-in
-- spell is the server's picture of the item, and the client casting it itself would hold the hero where they stand.
local useAction = UseAction;
function UseAction(slot, ...)
	if kart and tonumber(slot) and slot >= 1 and slot <= 6 then
		SendAddonMessage("AZSCMD", "kartitem " .. slot, "PARTY");
		return;
	end
	return useAction(slot, ...);
end

local function UpdateHud()
	if kart then
		hud:Show();
		mapInfo:Hide();
		rift:Hide();
		if kart.cd ~= 0 then
			line1:SetText(string.format(L["Lap %d/%d"], 1, kart.laps));
		elseif kart.go ~= 1 then
			line1:SetText(string.format(L["Lap 1/%d   ·   cross the start line to begin"], kart.laps));
		elseif kart.total > 0 then
			line1:SetText(L["Finished"] .. "   " .. LapTime(kart.total));
		else
			line1:SetText(string.format(L["Lap %d/%d"], kart.lap, kart.laps) .. "   " .. LapTime(kart.time));
		end
		if kart.field > 1 then
			line1:SetText(line1:GetText() .. "   ·   " .. string.format(L["Place %d of %d"], kart.place, kart.field));
		end
		line2:SetText(L["Last"] .. "  " .. LapTime(kart.last) .. "   ·   " .. L["Best"] .. "  " .. LapTime(kart.best)
			.. "   ·   " .. L["Personal best"] .. "  " .. LapTime(AZS_SETTINGS and AZS_SETTINGS.kartBest));
		if kartNote and GetTime() < kartNoteUntil then
			line3:SetText(kartNote);
		elseif kart.sh > 0 then
			line3:SetText(string.format(L["Shield %.0f s"], kart.sh));
		else
			line3:SetText(kart.road == 0 and L["Off the road!"] or "");
		end
		KartCount(kart.cd);
		return;
	end
	if parkour then
		hud:Show();
		mapInfo:Hide();
		rift:Hide();
		line1:SetText(string.format("Height  %.1f yd", parkour.height));
		line2:SetText(string.format("Run best  %.1f yd   ·   Personal best  %.1f yd", parkour.best, AZS_SETTINGS.parkourBest));
		line3:SetText("");
		return;
	end
	if not AZS_RUN.ph then
		hud:Hide();
		mapInfo:Hide();
		return;
	end
	hud:Show();
	local now = AZS_GetRunTime() or 0;
	local title = AZS_ZoneTitle();
	-- A hub has no clock and brings no boss: neither shows (a user map's hub would count down
	-- to the bosses of the zone it borrows its monsters from).
	local clockOn = HudOn("clock") and AZS_ZONE.hub ~= "1";
	if AZS_RUN.ph == "ready" then
		line1:SetText(L["Move to begin."]);
	elseif not clockOn then
		line1:SetText("");
	elseif AZS_RUN.ph == "paused" then
		line1:SetText(Clock(now) .. "   " .. L["paused"]);
	elseif AZS_RUN.endless == 1 then
		line1:SetText(Clock(now) .. "   " .. L["endless"]);
	else
		line1:SetText(Clock(now));
	end
	if clockOn and (AZS_RUN.ph == "playing" or AZS_RUN.ph == "paused") then
		local objectives = {};
		local target = tonumber(AZS_RUN.target) or 0;
		if target > 0 then
			local label = string.format(L["Target time %s"], Clock(target));
			table.insert(objectives, now >= target and "|cffff7777" .. label .. "|r" or label);
		end
		local hunted, goal = string.match(tostring(AZS_RUN.hunt), "^(%d+),(%d+)$");
		if hunted and tonumber(goal) > 0 then
			local label = string.format(L["Minibosses %d/%d"], tonumber(hunted), tonumber(goal));
			table.insert(objectives, tonumber(hunted) >= tonumber(goal) and "|cff80df80" .. label .. "|r" or label);
		end
		if #objectives > 0 then
			line1:SetText(line1:GetText() .. "   ·   " .. table.concat(objectives, "   ·   "));
		end
	end
	local boss = NextBoss(now);
	-- No schedule is left in endless play: the time to the next boss shows, its name does not.
	local soon = (not boss) and EncoreIn(now) or nil;
	local showBoss = boss or soon;
	local bossName = boss and boss.name or L["Boss"];
	local bossIn = boss and (boss.at - now) or soon;
	local bossText = (showBoss and clockOn) and string.format(L["   ·   %s in %s"], bossName, Clock(bossIn)) or "";
	-- On the rift bar the kills bring the boss: no time shows, the bar does.
	if boss and AZS_RUN.rift then
		bossText = "";
		rift:SetValue(AZS_RUN.rift);
		riftText:SetText(string.format("%s   %d%%", boss.name, AZS_RUN.rift));
		if AZERITE or not clockOn then
			rift:Hide();
		else
			rift:Show();
		end
	else
		rift:Hide();
	end
	-- With AzerothSurvivorsUI the level sits in its crystal, the gold and cache under the health bar and
	-- the zone and kills over the minimap.
	if AZERITE then
		line2:SetText((showBoss and not AZS_RUN.rift) and string.format(L["%s in %s"], bossName,
			Clock(bossIn)) or "");
		mapZone:SetText(title);
		mapInfo:Show();
	elseif HudOn("tally") then
		line2:SetText(string.format(L["%s   ·   Level %d   ·   %d kills   ·   %d gold   cache %d%s"], title,
			AZS_RUN.lvl or 1, AZS_RUN.kills or 0, AZS_RUN.gold or 0, AZS_RUN.cache or 0, bossText));
	else
		line2:SetText((showBoss and clockOn and not AZS_RUN.rift) and string.format(L["%s in %s"], bossName,
			Clock(bossIn)) or "");
	end
	-- The boss's health: AzerothSurvivorsUI's SurvivorsBossBar shows it.
	local up = AZS_UNITS[1];
	local pending = AZS_RUN.sl or 0;
	if up and up.hpm and up.hpm > 0 and not AZERITE and HudOn("bosses") then
		line3:SetText("|cffff4040" .. up.name .. "|r   " .. AZS.CombatPair(up.rawHp or up.hp, up.rawHpm or up.hpm));
	elseif pending > 0 and AZS_RUN.ph == "playing" and HudOn("levels") then
		local key = GetBindingKey("AZS_OPENLEVELS") or DEFAULT_OPEN_KEY;
		line3:SetText(string.format(pending == 1 and L["%d level-up stored · press %s"]
			or L["%d level-ups stored · press %s"], pending, key));
	else
		line3:SetText("");
	end
	-- the end screen (Spoils.lua) follows the phase
	AZS.UpdateEnd();
end

-- The Game Menu, the windows it opens (the three settings windows, the key bindings, the
-- Controller window, our AddOns window, macros, help and addon lists, loaded on demand so some names
-- stay nil) and the edit mode pause the run.
local MENU_FRAMES = {
	"GameMenuFrame", "InterfaceOptionsFrame", "VideoOptionsFrame", "AudioOptionsFrame",
	"KeyBindingFrame", "AZSPadOptions", "AZSAddonsWindow", "MacroFrame", "HelpFrame", "AddonList",
};

local function MenuOpen()
	if AZS_IsEditing and AZS_IsEditing() then
		return true;
	end
	for i = 1, table.getn(MENU_FRAMES) do
		local frame = _G[MENU_FRAMES[i]];
		if frame and frame:IsShown() then
			return true;
		end
	end
	return false;
end
-- The level-up and treasure cards (Cards.lua) ask too.
AZS.MenuOpen = MenuOpen;

-- Compared with the server's phase, so a reload or a lost line still resumes the run.
local function UpdatePause()
	local open = MenuOpen();
	if open and AZS_RUN.ph == "playing" then
		Send("pause on");
	elseif not open and AZS_RUN.ph == "paused" then
		Send("pause off");
	end
end

hud:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + elapsed;
	if self.acc >= 0.2 then
		self.acc = 0;
		UpdatePause();
		UpdateHud();
	end
end);

function AZS_OpenLevels()
	if (AZS_RUN.sl or 0) > 0 and AZS_RUN.ph == "playing" then
		Send("open");
	end
end

-- The blood mod in the HD patch needs these: projected splats, full particle density, and 16x
-- anisotropic filtering against flicker on the splats. Set on every world entry. `violenceLevel`
-- is the player's (the Show Blood box, Settings.lua) and stays out of this list.
local BLOOD_CVARS = {
	projectedTextures = "1",
	particleDensity = "1.0",
	textureFilteringMode = "5",
};

function AZS_ApplyForcedCVars()
	-- A phone or a weak computer in the browser (AZS_DeviceTier, web/boot.js deviceTier) keeps its
	-- device profile: full particles, projected splats and 16x filtering are what it can least afford.
	if AZS_DeviceTier and AZS_DeviceTier() ~= "normal" then
		return;
	end
	for name, value in pairs(BLOOD_CVARS) do
		if GetCVar(name) ~= value then
			SetCVar(name, value);
		end
	end
end

-- A run has no runes to spend: the stock death knight rune bar stays off.
local hiddenParent = CreateFrame("Frame");
hiddenParent:Hide();
local function HideRuneFrame()
	if RuneFrame then
		RuneFrame:UnregisterAllEvents();
		RuneFrame:SetParent(hiddenParent);
		RuneFrame:Hide();
	end
end

-- A run ends on death with its own screen and its own way out: the stock "Release Spirit" popup
-- never comes up.
local StockStaticPopupShow = StaticPopup_Show;
StaticPopup_Show = function(which, ...)
	if which == "DEATH" then
		return nil;
	end
	return StockStaticPopupShow(which, ...);
end

-- Escape opens the Game Menu even with a target: the stock ToggleGameMenu spends the press on
-- ClearTarget first, and a run always has a target. Popups, menus and windows still close first.
local StockToggleGameMenu = ToggleGameMenu;
local function KeepTarget()
	return nil;
end
ToggleGameMenu = function(...)
	local clear = ClearTarget;
	ClearTarget = KeepTarget;
	local ok, err = pcall(StockToggleGameMenu, ...);
	ClearTarget = clear;
	if not ok then
		error(err);
	end
end

local events = CreateFrame("Frame", "AZSEventFrame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("PLAYER_DEAD");
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_DEAD" then
		StaticPopup_Hide("DEATH");
		return;
	end
	if event == "PLAYER_ENTERING_WORLD" then
		AZS_ApplyForcedCVars();
		-- No boss is up until the schedule says so; a quit mid-fight must not keep the red world.
		SetCVar("azsBossActive", "0");
		HideRuneFrame();
		StaticPopup_Hide("DEATH");
		-- After a /reload the tables start empty, and the jewelry worn or the cards up come only on
		-- a change: the run sends them all again.
		Send("sync");
		if AZS_ApplyUpgradeSettings then
			AZS_ApplyUpgradeSettings();
		end
		-- The stored level-ups sit on T. They used to sit on G, which the ping (Ping.lua) takes: a
		-- hero who still has them there is moved once (azsLevelsOnT), later choices stay theirs.
		RegisterCVar("azsLevelsOnT", "0");
		if GetCVar("azsLevelsOnT") ~= "1" then
			SetCVar("azsLevelsOnT", "1");
			if GetBindingKey("AZS_OPENLEVELS") == "G" then
				SetBinding("G", nil);
				SetBinding(DEFAULT_OPEN_KEY, "AZS_OPENLEVELS");
				if (GetBindingAction("G") or "") == "" then
					SetBinding("G", "AZS_PING");
				end
				-- Kept: the client stores bindings only on SaveBindings.
				SaveBindings(GetCurrentBindingSet());
			end
		end
		if not GetBindingKey("AZS_OPENLEVELS") then
			SetBinding(DEFAULT_OPEN_KEY, "AZS_OPENLEVELS");
		end
		-- The character sheet sits on C. It used to sit on I: a hero who still has it there is
		-- moved once (azsInspectOnC), later choices stay theirs.
		RegisterCVar("azsInspectOnC", "0");
		if GetCVar("azsInspectOnC") ~= "1" then
			SetCVar("azsInspectOnC", "1");
			if GetBindingKey("AZS_INSPECT") == "I" and (GetBindingAction("C") or "") == "" then
				SetBinding("I", nil);
				SetBinding("C", "AZS_INSPECT");
				-- Kept: the client stores bindings only on SaveBindings.
				SaveBindings(GetCurrentBindingSet());
			end
		end
		if not GetBindingKey("AZS_INSPECT") and (GetBindingAction("C") or "") == "" then
			SetBinding("C", "AZS_INSPECT");
		end
		-- The friends window takes O from the stock social window, which has nothing to show here;
		-- once (azsFriendsOnO), so a key chosen later stays.
		RegisterCVar("azsFriendsOnO", "0");
		if GetCVar("azsFriendsOnO") ~= "1" then
			SetCVar("azsFriendsOnO", "1");
			local onO = GetBindingAction("O") or "";
			if not GetBindingKey("AZS_FRIENDS") and (onO == "" or onO == "TOGGLESOCIAL") then
				SetBinding("O", "AZS_FRIENDS");
				SaveBindings(GetCurrentBindingSet());
			end
		end
		-- The latch alone loses O after the first session (no SaveBindings), so a free O is
		-- taken again each session, like C above.
		if not GetBindingKey("AZS_FRIENDS") then
			local onO = GetBindingAction("O") or "";
			if onO == "" or onO == "TOGGLESOCIAL" then
				SetBinding("O", "AZS_FRIENDS");
			end
		end
		-- The talents the hero menu spent for this class (azsTalents<CLASS>); the run takes them
		-- before the hero's first step. A hero with none sends the empty build "-" all the same:
		-- the run folds the gear sets in when it takes the build, whatever it holds.
		local _, class = UnitClass("player");
		if class then
			RegisterCVar("azsTalents" .. class, "");
			local build = GetCVar("azsTalents" .. class) or "";
			if AZS_SendTalentBuild then
				AZS_SendTalentBuild(build ~= "" and build or "-", false);
			else
				local codec = AZS_TALENT_BUILD;
				if codec and string.sub(build, 1, 3) == "v1." then
					build = codec.legacy(codec.parse(class, build));
				end
				Send("talents " .. (build ~= "" and build or "-"));
			end
		end
		return;
	end
end);

-- ------------------------------------------------------------ The server's lines

AZS.On("AZSPARKOUR", function(msg)
	local fields = AZS_Fields(msg);
	local height, best = tonumber(fields.height), tonumber(fields.best);
	if not height or not best then
		return;
	end
	parkour = { height = height, best = best };
	AZS_SETTINGS = AZS_SETTINGS or {};
	AZS_SETTINGS.parkourBest = math.max(tonumber(AZS_SETTINGS.parkourBest) or 0, best);
	UpdateHud();
end);

AZS.On("AZSKART", function(msg)
	local fields = AZS_Fields(msg);
	local lap, laps = tonumber(fields.lap), tonumber(fields.laps);
	if not lap or not laps then
		return;
	end
	if not kart and AZS_SetModeHud then
		AZS_SetModeHud(KART_AWAY);
		if AZS_SetModeActionBar then
			AZS_SetModeActionBar("BOTTOM");
		end
		KartKeys(true);
	end
	kart = {
		lap = lap, laps = laps, time = tonumber(fields.time) or 0, last = tonumber(fields.last) or 0,
		best = tonumber(fields.best) or 0, total = tonumber(fields.total) or 0, road = tonumber(fields.road) or 1,
		go = tonumber(fields.go) or 0, place = tonumber(fields.place) or 1, field = tonumber(fields.field) or 1,
		cd = tonumber(fields.cd) or 0, sh = tonumber(fields.sh) or 0,
	};
	if fields.ev and KART_NOTES[fields.ev] then
		kartNote, kartNoteUntil = L[KART_NOTES[fields.ev]], GetTime() + 2.5;
		-- A race with other racers ends on the place it was won at, for longer.
		if fields.ev == "finish" and kart.field > 1 then
			kartNote = kartNote .. "   " .. string.format(L["Place %d of %d"], kart.place, kart.field);
			kartNoteUntil = GetTime() + 8;
		end
	end
	if fields.ev == "line" and kart.go == 1 then
		kartGoUntil = GetTime() + 1.4;
	end
	if kart.best > 0 then
		AZS_SETTINGS = AZS_SETTINGS or {};
		local saved = tonumber(AZS_SETTINGS.kartBest) or 0;
		AZS_SETTINGS.kartBest = (saved > 0 and saved < kart.best) and saved or kart.best;
	end
	UpdateHud();
end);

AZS.On("AZSRUN", function(msg)
	AZS_RUN = AZS_Fields(msg);
	AZS_RUN_UPDATED = GetTime();
	UpdateHud();
	if AZSInspect and AZSInspect:IsShown() then
		AZSInspect:RefreshStats();
	end
end);

AZS.On("AZSZONE", function(msg)
	parkour = nil;
	if kart and AZS_SetModeHud then
		AZS_SetModeHud(nil);
		if AZS_SetModeActionBar then
			AZS_SetModeActionBar(nil);
		end
		KartKeys(false);
	end
	kart, kartNote = nil, nil;
	kartCount:Hide();
	-- The vehicle picked in the hero menu rides with the run (a mode with no vehicles to pick ignores it).
	pcall(RegisterCVar, "azsKartVehicle", "");
	local pick = tonumber(GetCVar("azsKartVehicle"));
	if pick and pick > 0 then
		SendAddonMessage("AZSCMD", "kartpick " .. pick, "PARTY");
	end
	-- The rival karts switched off in the hero menu race without them (a mode with none ignores it).
	pcall(RegisterCVar, "azsKartRivals", "");
	if GetCVar("azsKartRivals") == "0" then
		SendAddonMessage("AZSCMD", "kartrivals 0", "PARTY");
	end
	local zone = AZS_Fields(msg);
	if AZS_ZONE.run ~= zone.run then
		AZS_PLAYER_BUFFS = {};
		if AZS_RefreshPlayerBuffs then AZS_RefreshPlayerBuffs(); end
	end
	AZS_ZONE = zone;
	-- A zone without the boss mood clears it at once, a boss up or not.
	if zone.mood == "0" and GetCVar("azsBossActive") ~= "0" then
		SetCVar("azsBossActive", "0");
	end
end);

AZS.On("AZSBOSSES", function(msg)
	AZS_SCHEDULE = AZS_List(msg, { "index", "at", "name", "final", "state" });
	-- The boss mood: the client darkens and reddens the world while any boss is up, unless the
	-- zone is dark already (AZSZONE mood=0).
	local up = "0";
	for i = 1, table.getn(AZS_SCHEDULE) do
		if AZS_SCHEDULE[i].state == "up" and AZS_ZONE.mood ~= "0" then
			up = "1";
		end
	end
	if GetCVar("azsBossActive") ~= up then
		SetCVar("azsBossActive", up);
	end
end);
