-- Co-op spectate: while the hero is down (waiting for a revive, or out for the rest of the run
-- under One Life) and friends still stand, the camera follows a living friend (benilla's
-- AZS_SetCameraFollow, survivors_spectate.rs) and a bar at the bottom centre says whom:
-- "SPECTATING <name>" in their class colour, their level and health, the revive's state from the
-- server's AZSREVIVE line (Revive.lua's AZS_REVIVE: out, need, left) and the hint to switch.
-- The left and right arrow keys switch friend while it lasts (bound for the time being, the keys'
-- own actions given back after), as do the arrows on the bar and the AZS_SPECTATE_PREV / _NEXT
-- bindings (none by default). The nearest living friend is the first one watched. A revive, the
-- run's end (AZSEND) or a new world bring the camera home. Solo runs never hear AZSREVIVE, so
-- nothing here wakes. Bots (AZS_COOP_BOTS) are party members like any friend.

local L = AZS_L;
BINDING_NAME_AZS_SPECTATE_PREV = L["Spectate: previous friend"];
BINDING_NAME_AZS_SPECTATE_NEXT = L["Spectate: next friend"];

AZS_SPECTATE = { active = false };

-- Drawn as AzerothSurvivorsUI draws its cards (Cards.lua's CARD_BACKDROP): its tooltip
-- border round a near-black card, its fonts, its nameplate bar on its own backdrop. Without it the
-- stock border, fonts and bar stand in.
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded("AzerothSurvivorsUI");
-- Its progress bar, the same height end to end (the nameplate bar narrows to points).
local BAR_TEXTURE = HAS_AZERITE and (AZERITE .. "bar-progress") or "Interface\\TargetingFrame\\UI-StatusBar";
local BACKDROP = HAS_AZERITE and {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = AZERITE .. "border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
-- AzerothSurvivorsUI's colours: its gold, its title cream, its grey.
local GOLD, CREAM, GREY = { 229 / 255, 178 / 255, 38 / 255 }, { 1, 234 / 255, 137 / 255 }, { 0.5, 0.5, 0.5 };
local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end
local WIDTH, HEIGHT = 460, 132;
-- The arrow keys while spectating, and what they did before.
local KEYS = { LEFT = "AZS_SPECTATE_PREV", RIGHT = "AZS_SPECTATE_NEXT" };
local HOME = { LEFT = "TURNLEFT", RIGHT = "TURNRIGHT" };

local state = {
	-- the guid followed now
	guid = nil,
	-- the arrow keys' own actions, while ours sit on them
	saved = nil,
	-- AZSEND came: nothing more until the next run
	ended = false,
};

-- The card.
local frame = CreateFrame("Frame", "AZSSpectateBar", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(HEIGHT);
frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180);
frame:SetFrameStrata("MEDIUM");
frame:EnableMouse(false);
frame:SetBackdrop(BACKDROP);
frame:SetBackdropColor(0.04, 0.04, 0.04, 0.9);
frame:SetBackdropBorderColor(0.75, 0.75, 0.75, 1);
frame:Hide();

-- "SPECTATING <name>": the word in AzerothSurvivorsUI's gold, the name in its class colour.
local title = frame:CreateFontString(nil, "OVERLAY");
Font(title, 16, GameFontNormalLarge);
title:SetPoint("TOP", frame, "TOP", 0, -18);
title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);

local level = frame:CreateFontString(nil, "OVERLAY");
Font(level, 12, GameFontHighlightSmall);
level:SetPoint("TOP", title, "BOTTOM", 0, -2);
level:SetTextColor(0.85, 0.85, 0.85);

local health = CreateFrame("StatusBar", "AZSSpectateHealth", frame);
health:SetWidth(310);
health:SetHeight(16);
health:SetPoint("TOP", level, "BOTTOM", 0, -5);
health:SetStatusBarTexture(BAR_TEXTURE);
health:SetStatusBarColor(0.25, 0.75, 0.2);
health:SetMinMaxValues(0, 1);
-- A thin dark edge round the bar, then its empty part darker still.
local healthEdge = health:CreateTexture(nil, "BACKGROUND");
healthEdge:SetPoint("TOPLEFT", health, "TOPLEFT", -2, 2);
healthEdge:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 2, -2);
healthEdge:SetTexture(0.32, 0.32, 0.32, 0.9);
local healthBg = health:CreateTexture(nil, "BORDER");
healthBg:SetPoint("TOPLEFT", health, "TOPLEFT", -1, 1);
healthBg:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 1, -1);
healthBg:SetTexture(0.03, 0.03, 0.03, 0.95);
local healthText = health:CreateFontString(nil, "OVERLAY");
Font(healthText, 12, GameFontHighlightSmall);
healthText:SetPoint("CENTER", health, "CENTER", 0, 0);
healthText:SetTextColor(0.95, 0.95, 0.95);

local revive = frame:CreateFontString(nil, "OVERLAY");
Font(revive, 13, GameFontNormal);
revive:SetPoint("TOP", health, "BOTTOM", 0, -6);

local hint = frame:CreateFontString(nil, "OVERLAY");
Font(hint, 10, GameFontHighlightSmall);
hint:SetPoint("TOP", revive, "BOTTOM", 0, -3);
hint:SetTextColor(GREY[1], GREY[2], GREY[3]);

-- The arrows either side of the health bar, cream as AzerothSurvivorsUI's titles, lit under the
-- mouse.
local function Arrow(dir)
	local b = CreateFrame("Button", nil, frame);
	b:SetWidth(28);
	b:SetHeight(28);
	if dir < 0 then
		b:SetPoint("RIGHT", health, "LEFT", -12, 0);
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up");
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down");
	else
		b:SetPoint("LEFT", health, "RIGHT", 12, 0);
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up");
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down");
	end
	local normal = b:GetNormalTexture();
	if normal then
		normal:SetVertexColor(CREAM[1], CREAM[2], CREAM[3]);
	end
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD");
	b:SetScript("OnClick", function()
		AZS_SpectateSwitch(dir);
	end);
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP");
		GameTooltip:SetText(dir < 0 and L["Previous friend"] or L["Next friend"]);
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	return b;
end
local prevButton = Arrow(-1);
local nextButton = Arrow(1);

-- The friends of the run as unit tokens, the raid's or the party's, ourselves left out.
local function Units()
	local units = {};
	local raid = GetNumRaidMembers and GetNumRaidMembers() or 0;
	if raid > 0 then
		for i = 1, raid do
			local u = "raid" .. i;
			if UnitExists(u) and not UnitIsUnit(u, "player") then
				table.insert(units, u);
			end
		end
	else
		for i = 1, (GetNumPartyMembers and GetNumPartyMembers() or 0) do
			local u = "party" .. i;
			if UnitExists(u) then
				table.insert(units, u);
			end
		end
	end
	return units;
end

-- The names of the friends lying downed, from the server's revive line.
local function DownedNames()
	local down = {};
	for _, f in ipairs(AZS_REVIVE and AZS_REVIVE.friends or {}) do
		if f.name then
			down[tostring(f.name)] = true;
		end
	end
	return down;
end

-- The friends standing: unit, guid, name, in the group's order.
local function Living()
	local down = DownedNames();
	local list = {};
	for _, u in ipairs(Units()) do
		local guid, name = UnitGUID(u), UnitName(u);
		if guid and name and (UnitHealth(u) or 0) > 0 and not down[name] then
			table.insert(list, { unit = u, guid = guid, name = name });
		end
	end
	return list;
end

-- How far a friend stands from our body, in yards (both on the zone map); a large number when a
-- map position is missing, so such a friend comes last.
local function Distance(unit)
	local px, py = GetPlayerMapPosition("player");
	local ux, uy = GetPlayerMapPosition(unit);
	if not (px and ux) or (px == 0 and py == 0) or (ux == 0 and uy == 0) then
		return 1e9;
	end
	local mw = tonumber(AZS_ZONE and AZS_ZONE.mw) or 1000;
	local mh = tonumber(AZS_ZONE and AZS_ZONE.mh) or 1000;
	local dx, dy = (ux - px) * mw, (uy - py) * mh;
	return math.sqrt(dx * dx + dy * dy);
end

local function Nearest(list)
	local best, bestD;
	for _, f in ipairs(list) do
		local d = Distance(f.unit);
		if not bestD or d < bestD then
			best, bestD = f, d;
		end
	end
	return best;
end

local function Find(list, guid)
	for i, f in ipairs(list) do
		if f.guid == guid then
			return i, f;
		end
	end
end

local function Follow(guid)
	state.guid = guid;
	AZS_SPECTATE.guid = guid;
	if AZS_SetCameraFollow then
		AZS_SetCameraFollow(guid);
	end
end

-- The arrow keys switch friend for the time being; their own actions come back after.
local function TakeKeys()
	if state.saved or not SetBinding then
		return;
	end
	state.saved = {};
	for key, action in pairs(KEYS) do
		state.saved[key] = GetBindingAction(key) or "";
		SetBinding(key, action);
	end
end

local function GiveKeysBack()
	if not state.saved then
		return;
	end
	for key, action in pairs(KEYS) do
		-- a key the hero rebound meanwhile stays theirs
		if GetBindingAction(key) == action then
			local was = state.saved[key];
			if was and was ~= "" and was ~= action then
				SetBinding(key, was);
			else
				SetBinding(key, nil);
			end
		end
	end
	state.saved = nil;
end

-- A key left on ours by a session that ended mid-spectate (bindings saved meanwhile) goes home.
local function RepairKeys()
	if state.saved or not SetBinding then
		return;
	end
	for key, action in pairs(KEYS) do
		if GetBindingAction(key) == action then
			SetBinding(key, HOME[key]);
		end
	end
end

local function ClassColor(unit)
	local _, class = UnitClass(unit);
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class];
	if c then
		return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255);
	end
	return "|cffffffff";
end

-- The revive's state for the bar, from AZS_REVIVE.
local function ReviveText()
	local r = AZS_REVIVE or {};
	if tonumber(r.out) == 1 then
		return L["Out for the rest of the run"], 0.7, 0.7, 0.7;
	end
	local left = tonumber(r.left);
	if left and r.by and r.by ~= "" then
		return string.format(L["Revive in %.1f sec · %s"], left, r.by), 0.35, 0.9, 0.35;
	end
	local need = tonumber(r.need);
	if need then
		return string.format(L["A friend beside you brings you back in %d sec"], need), 1, 0.82, 0.2;
	end
	return L["A friend standing beside you brings you back."], 1, 0.82, 0.2;
end

local function HintText()
	local prev = GetBindingKey and GetBindingKey("AZS_SPECTATE_PREV");
	local nxt = GetBindingKey and GetBindingKey("AZS_SPECTATE_NEXT");
	if (prev == "LEFT" or not prev) and (nxt == "RIGHT" or not nxt) then
		return L["Left / Right arrow or the arrows: switch friend"];
	end
	return string.format(L["%s / %s or the arrows: switch friend"], prev or "-", nxt or "-");
end

local function Paint(list)
	local _, f = Find(list, state.guid);
	if not f then
		title:SetText(L["No friend is standing"]);
		level:SetText("");
		health:Hide();
	else
		title:SetText(string.format(L["SPECTATING %s"], ClassColor(f.unit) .. f.name .. "|r"));
		local lv = UnitLevel(f.unit) or 0;
		level:SetText(lv > 0 and string.format(L["Level %d"], lv) or "");
		local hp, max = UnitHealth(f.unit) or 0, UnitHealthMax(f.unit) or 0;
		local share = max > 0 and hp / max or 0;
		health:SetValue(share);
		-- AzerothSurvivorsUI's health green, warming to red as it falls.
		health:SetStatusBarColor(0.25 + (1 - share) * 0.7, 0.15 + share * 0.6, 0.2);
		healthText:SetText(AZS_FormatUnitCombatHealth and AZS_FormatUnitCombatHealth(f.unit, true) or AZS.CombatPair(hp, max));
		health:Show();
	end
	local text, r, g, b = ReviveText();
	revive:SetText(text);
	revive:SetTextColor(r, g, b);
	hint:SetText(HintText());
	if #list > 1 then
		prevButton:Show();
		nextButton:Show();
	else
		prevButton:Hide();
		nextButton:Hide();
	end
end

local function Start()
	AZS_SPECTATE.active = true;
	TakeKeys();
	local list = Living();
	local first = Nearest(list);
	Follow(first and first.guid or nil);
	Paint(list);
	frame:Show();
end

local function Stop()
	AZS_SPECTATE.active = false;
	Follow(nil);
	GiveKeysBack();
	frame:Hide();
end

-- Whether the hero should watch a friend now: down in a co-op run that goes on.
local function Wanted()
	if state.ended or not AZS_REVIVE or AZS_REVIVE.down ~= 1 then
		return false;
	end
	local ph = AZS_RUN and AZS_RUN.ph;
	if ph == "dead" or ph == "victory" then
		return false;
	end
	return #Units() > 0;
end

local function Refresh()
	local want = Wanted();
	if want and not AZS_SPECTATE.active then
		Start();
		return;
	elseif not want then
		if AZS_SPECTATE.active then
			Stop();
		end
		return;
	end
	local list = Living();
	-- The friend watched fell or left: the nearest one standing.
	if not Find(list, state.guid) then
		local f = Nearest(list);
		Follow(f and f.guid or nil);
	end
	Paint(list);
end

-- The next (dir 1) or previous (dir -1) friend standing, round the group.
function AZS_SpectateSwitch(dir)
	if not AZS_SPECTATE.active then
		return;
	end
	local list = Living();
	if #list == 0 then
		return;
	end
	local i = Find(list, state.guid) or 0;
	i = (i - 1 + dir) % #list + 1;
	Follow(list[i].guid);
	Paint(list);
end

function AZS_SpectateNext()
	AZS_SpectateSwitch(1);
end

function AZS_SpectatePrev()
	AZS_SpectateSwitch(-1);
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("PLAYER_LEAVING_WORLD");
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		-- A new run: the camera on our own hero.
		state.ended = false;
		if AZS_SPECTATE.active then
			Stop();
		end
		RepairKeys();
		return;
	elseif event == "PLAYER_LEAVING_WORLD" then
		if AZS_SPECTATE.active then
			Stop();
		end
	end
end);

AZS.On("AZSEND", function()
	-- The end screen: home, and nothing more this run.
	state.ended = true;
	if AZS_SPECTATE.active then
		Stop();
	end
end);

AZS.On("AZSREVIVE", function(msg)
	-- A new line (Revive.lua read it first): up at once, or still down.
	local r = AZS_Fields(msg);
	if r.down ~= 1 then
		state.ended = false;
	end
	Refresh();
end);

local wait = 0;
events:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.1;
	if AZS_SPECTATE.active or (AZS_REVIVE and AZS_REVIVE.down == 1) then
		Refresh();
	end
end);
