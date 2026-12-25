-- Edit mode: the run's own displays (run bar, spell bar, damage meter, loot toasts, and the boss bar and
-- gold display AzerothSurvivorsUI draws for it) and AzerothSurvivorsUI's unit frames, action bar and minimap get a gold mover each; drag one where it should stand (the display
-- follows as it goes), right-click it to put it back. The run's places are kept in AZS_SETTINGS.places (the meter in AZS_SETTINGS.meterPoint, as its own
-- drag has always done); AzerothSurvivorsUI's frames keep theirs in that addon's own saved position.
-- Opened from the Game Menu's "Edit Interface", the /azsedit command or the AZS_EDITMODE key.

-- Where each display stands without a saved place; the meter's lives in Meter.lua.
local L = AZS_L;
local TARGETS = {
	{
		key = "hud", label = L["Run Bar"], frame = "AZSHudFrame",
		point = { "TOP", "TOP", 0, -12 }, minW = 200, minH = 46,
	},
	{
		key = "spellbar", label = L["Spell Bar"], frame = "AZSSpellBar",
		point = { "BOTTOM", "BOTTOM", 0, 130 }, minW = 120, minH = 40,
	},
	{
		key = "touchstick", label = BINDING_HEADER_MOVEMENT or "Movement", frame = "AZSTouchStick",
		minW = 60, minH = 60,
		available = function()
			if AZS_TouchInfo then
				local touch, scale = AZS_TouchInfo();
				return touch and scale > 0;
			end
		end,
		near = function()
			local _, scale = AZS_TouchInfo();
			if scale > 0 then
				return { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 18 / scale, 42 / scale };
			end
		end,
	},
	{
		-- the dash's button (Dash.lua), by the action bar
		key = "dash", label = L["Dash"], frame = "AZSDashButton",
		point = { "BOTTOMLEFT", "BOTTOMLEFT", 440, 48 }, minW = 60, minH = 60,
	},
	{
		key = "meter", label = L["Damage Meter"], frame = "AZSMeterFrame",
		minW = 120, minH = 60,
	},
	{
		key = "runstats", label = L["Run Stats"], frame = "AZSRunStatsFrame",
		point = { "LEFT", "LEFT", 34, 40 }, minW = 120, minH = 60,
	},
	{
		-- over the meter until it is moved on its own (Tracker.lua places it, saved or not)
		key = "tracker", label = L["Run Tracker"], frame = "AZSTrackerFrame",
		minW = 200, minH = 40,
	},
	{
		key = "loot", label = L["Loot Toasts"], frame = "AZSLootAnchor",
		point = { "RIGHT", "RIGHT", -80, 150 }, minW = 200, minH = 60,
	},
	-- AzerothSurvivorsUI's run displays: they stand where they are put once and ask for their
	-- saved place (AZS_ApplyPlace) when they do, so these points are theirs.
	{
		key = "bossbar", label = L["Boss Bar"], frame = "AzerothSurvivorsSurvivorsBossBar",
		point = { "TOP", "TOP", 0, -58 }, minW = 200, minH = 40,
	},
	{
		-- one pixel wide, its rings hung to the left of its right edge: kept by that edge
		key = "resources", label = L["Gold"], frame = "AzerothSurvivorsSurvivorsResources", edge = "RIGHT",
		point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -284, 36 }, minW = 200, minH = 40,
	},
	-- AzerothSurvivorsUI's modules: their movable-frame anchor is the box, their profile's
	-- savedPosition the place (that addon puts the frame there on every login and reload).
	{ key = "player", label = L["Player Frame"], module = "PlayerFrame", minW = 60, minH = 40 },
	{ key = "target", label = L["Target Frame"], module = "TargetFrame", minW = 60, minH = 40 },
	{ key = "minimap", label = L["Minimap"], module = "Minimap", minW = 60, minH = 60 },
	-- the action bar module keeps one anchor and place per bar (only the first is on by default)
	{ key = "actionbar1", label = L["Action Bar"], module = "ActionBars", bar = 1, minW = 60, minH = 40 },
};

local editing = false;
local movers = {};

-- AzerothSurvivorsUI's look (the same as the level-up cards): its tooltip border round a near black
-- ground, its fonts, gold titles and grey borders. Without it the stock tooltip border stands in.
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local PANEL = HAS_AZERITE and {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
local FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 };
local GOLD = { 229 / 255, 178 / 255, 38 / 255 };
local LIGHT = { 255 / 255, 234 / 255, 137 / 255 };
local GREY = { 192 / 255, 192 / 255, 192 / 255 };

local function AzFont(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

-- The AzerothSurvivorsUI anchor behind a target, when that addon is loaded and the frame is on, and
-- what brings that anchor up to the frame's current size and place.
local function UIAnchor(t)
	local ui = t.module and _G["AzerothSurvivorsUI"];
	local mod = ui and ui.GetModule and ui:GetModule(t.module, true);
	if not mod then
		return nil;
	end
	if t.bar then
		local bar = mod.bars and mod.bars[t.bar];
		local a = bar and bar.config and bar.config.enabled and bar.anchor;
		if a then
			return a, function()
				if a.PreUpdate then
					a:PreUpdate();
				end
			end;
		end
		return nil;
	end
	if mod.anchor and mod.anchor:IsEnabled() and mod.db and mod.db.profile.savedPosition then
		return mod.anchor, function()
			mod:UpdateAnchor();
		end;
	end
	return nil;
end

local function Available(t)
	if t.module then
		return UIAnchor(t) ~= nil;
	end
	return _G[t.frame] ~= nil and (not t.available or t.available());
end

local function Places()
	AZS_SETTINGS = AZS_SETTINGS or {};
	AZS_SETTINGS.places = AZS_SETTINGS.places or {};
	return AZS_SETTINGS.places;
end

local function ApplyPlace(t)
	local saved = AZS_SETTINGS and AZS_SETTINGS.places;
	local frame = t.frame and _G[t.frame];
	if frame and (t.point or t.near) then
		local p = saved and saved[t.key];
		local near = not p and t.near and t.near();
		if near then
			frame:ClearAllPoints();
			frame:SetPoint(near[1], near[2], near[3], near[4], near[5]);
			return;
		end
		p = p or t.point;
		if p then
			frame:ClearAllPoints();
			frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]);
		end
	end
end

-- Called by Settings.lua's ApplySettings (and when a mover lets go): every display to its place.
function AZS_ApplyPlaces()
	for i = 1, table.getn(TARGETS) do
		ApplyPlace(TARGETS[i]);
	end
	if AZS_ApplyMeterSettings then
		AZS_ApplyMeterSettings();
	end
	if AZS_PlaceTracker then
		AZS_PlaceTracker();
	end
end

-- Called by a display AzerothSurvivorsUI makes (after Settings.lua ran) when it places itself.
function AZS_ApplyPlace(key)
	for i = 1, table.getn(TARGETS) do
		if TARGETS[i].key == key then
			ApplyPlace(TARGETS[i]);
		end
	end
end

-- Config CVars survive between the hero menu and world VMs. Encode positions in ten-thousandths
-- of the UI root so a smaller browser window does not inherit desktop pixel offsets. Touch
-- movement remains a local choice. The layout describes positions, never SavedVariables code.
local PROFILE_LAYOUT = "azsHudLayout";
local PENDING_PROFILE_LAYOUT = "azsHudLayoutPending";
local PROFILE_POINTS = {
	TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
	BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
};
local profileTargets = {};
for _, target in ipairs(TARGETS) do
	if not target.available then
		profileTargets[target.key] = target;
	end
end
if RegisterCVar then
	RegisterCVar(PROFILE_LAYOUT, "");
	RegisterCVar(PENDING_PROFILE_LAYOUT, "");
end

local function ReadProfileLayout(value, allowDeferred)
	if type(value) ~= "string" or #value > 2047 then
		return nil;
	end
	local version = value:sub(1, 2);
	local deferred = allowDeferred and version == "2|";
	if version ~= "1|" and not deferred then
		return nil;
	end
	local rows = {};
	local body = value:sub(3);
	if body:sub(1, 1) == "|" or body:sub(-1) == "|" or body:find("||", 1, true) then
		return nil;
	end
	for row in body:gmatch("[^|]+") do
		-- A bare module key is a deferred reset. Cloud layouts always use version 1.
		local reset = deferred and profileTargets[row];
		if reset and reset.module and rows[row] == nil then
			rows[row] = false;
		else
			local key, point, relative, x, y, extra = row:match("^([a-z0-9]+):([A-Z]+),([A-Z]+),(-?%d+),(-?%d+)(.*)$");
			local target = profileTargets[key];
			x, y = tonumber(x), tonumber(y);
			if not target or rows[key] ~= nil or (deferred and not target.module)
				or not PROFILE_POINTS[point] or not PROFILE_POINTS[relative]
				or math.abs(x) > 10000 or math.abs(y) > 10000 then
				return nil;
			end
			local scale;
			if target.module then
				scale = tonumber(extra:match("^,(%d+)$"));
				if relative ~= point or not scale or scale < 250 or scale > 2500 then
					return nil;
				end
			elseif extra ~= "" then
				return nil;
			end
			rows[key] = {point, relative, x, y, scale};
		end
	end
	return rows, deferred;
end

local function FormatProfileRow(key, row)
	return key .. ":" .. table.concat(row, ",");
end

local function ApplyProfileLayout(rows, width, height, deferred)
	local waiting = {};
	for _, target in ipairs(TARGETS) do
		local key = target.key;
		local row = rows[key];
		if target.module and (not deferred or row ~= nil) then
			local anchor = UIAnchor(target);
			if not anchor then
				waiting[#waiting + 1] = row and FormatProfileRow(key, row) or key;
			elseif row then
				anchor:UpdateScale(row[5] / 1000);
				anchor:UpdatePosition(row[1], row[3] * width / 10000, row[4] * height / 10000);
			else
				anchor:ResetToDefault();
			end
		elseif not target.module and not deferred and profileTargets[key] then
			local place = row and {row[1], row[2], row[3] * width / 10000, row[4] * height / 10000};
			if key == "meter" then
				AZS_SETTINGS.meterPoint = place;
			else
				Places()[key] = place;
			end
		end
	end
	if not deferred then
		AZS_ApplyPlaces();
	end
	return #waiting > 0 and "2|" .. table.concat(waiting, "|") or "";
end

local function FormatPosition(place, width, height)
	if not place or not PROFILE_POINTS[place[1]] or not PROFILE_POINTS[place[2]]
		or type(place[3]) ~= "number" or type(place[4]) ~= "number" then
		return nil;
	end
	local function normalized(offset, size)
		return math.floor(math.max(-10000, math.min(10000, offset * 10000 / size)) + .5);
	end
	return {place[1], place[2], normalized(place[3], width), normalized(place[4], height), place[5]};
end

local function CaptureProfileLayout()
	local width, height = UIParent:GetWidth(), UIParent:GetHeight();
	if not AZS_SETTINGS or width <= 0 or height <= 0 then
		return;
	end
	local previous = ReadProfileLayout(GetCVar(PROFILE_LAYOUT)) or {};
	local segments = {};
	for _, target in ipairs(TARGETS) do
		local key = target.key;
		local row;
		if target.module then
			local anchor = UIAnchor(target);
			if not anchor then
				-- A different UI addon may be active here. Keep this anchor for the next client.
				row = previous[key];
			elseif not anchor:IsInDefaultPosition() then
				local point, x, y = anchor:GetPosition();
				local scale = math.floor(anchor:GetScale() * 1000 + .5);
				row = FormatPosition({point, point, x, y, scale}, width, height);
			end
		elseif profileTargets[key] then
			local place = key == "meter" and AZS_SETTINGS.meterPoint or Places()[key];
			row = FormatPosition(place, width, height);
		end
		if row then
			segments[#segments + 1] = FormatProfileRow(key, row);
		end
	end
	local value = "1|" .. table.concat(segments, "|");
	if GetCVar(PROFILE_LAYOUT) ~= value then
		SetCVar(PROFILE_LAYOUT, value);
	end
end

local layoutEvents = CreateFrame("Frame");
layoutEvents:RegisterEvent("PLAYER_ENTERING_WORLD");
layoutEvents:RegisterEvent("PLAYER_LOGOUT");
layoutEvents:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGOUT" then
		CaptureProfileLayout();
		return;
	end
	local width, height = UIParent:GetWidth(), UIParent:GetHeight();
	if width <= 0 or height <= 0 then
		return;
	end
	self:UnregisterEvent(event);
	-- A captured snapshot supplies the hero menu. Only a staged cloud import can move frames.
	local pending = GetCVar(PENDING_PROFILE_LAYOUT);
	local rows, deferred = ReadProfileLayout(pending, true);
	local waiting = "";
	if rows then
		Places();
		waiting = ApplyProfileLayout(rows, width, height, deferred);
		if not deferred then
			SetCVar(PROFILE_LAYOUT, pending);
		end
	end
	if pending ~= waiting then
		SetCVar(PENDING_PROFILE_LAYOUT, waiting);
	end
	CaptureProfileLayout();
end);

-- ─── The movers ──────────────────────────────────────────────────────────────────────────────────

-- Where the mover puts its display: its centre, or the middle of the edge it is kept by. The mover
-- shares the display's scale, so these are the display's offsets.
local function MoverPlace(t, mover)
	local x, y = mover:GetCenter();
	if not x then
		return nil;
	end
	if t.edge == "RIGHT" then
		return { "RIGHT", "BOTTOMLEFT", mover:GetRight(), y };
	end
	return { "CENTER", "BOTTOMLEFT", x, y };
end

local function Follow(t, mover)
	local place = MoverPlace(t, mover);
	local frame = _G[t.frame];
	if place and frame then
		frame:ClearAllPoints();
		frame:SetPoint(place[1], UIParent, place[2], place[3], place[4]);
	end
	return place;
end

local function Save(t, mover)
	local x, y = mover:GetCenter();
	if not x then
		return;
	end
	if t.module then
		-- move the anchor by as much as the mover went since the drag began: its offsets are
		-- UIParent units, as the mover's are, and its MFM_PositionUpdated has the module save the
		-- place and move the frame
		local a = UIAnchor(t);
		local start = mover.start;
		if a and start then
			a:UpdatePosition(start[1], start[2] + x - start[4], start[3] + y - start[5]);
		end
		return;
	end
	local place = Follow(t, mover);
	if t.key == "meter" then
		AZS_SETTINGS = AZS_SETTINGS or {};
		AZS_SETTINGS.meterPoint = place;
	else
		Places()[t.key] = place;
	end
	if t.key == "meter" and AZS_ApplyMeterSettings then
		AZS_ApplyMeterSettings();
	end
end

local function Reset(t)
	if t.module then
		local a = UIAnchor(t);
		if a then
			a:ResetToDefault();
		end
		return;
	end
	if t.key == "meter" then
		if AZS_SETTINGS then
			AZS_SETTINGS.meterPoint = nil;
		end
	elseif AZS_SETTINGS and AZS_SETTINGS.places then
		AZS_SETTINGS.places[t.key] = nil;
	end
	AZS_ApplyPlaces();
end

-- The mover stands where the display does, as big as it is (at least a grabbable patch).
local function Place(t, mover)
	if t.module then
		-- the anchor's own box: sized to the frame, standing at its saved place on UIParent
		local a, refresh = UIAnchor(t);
		if not a then
			return;
		end
		refresh();
		local point, x, y = a:GetPosition();
		mover:SetScale(1);
		mover:SetWidth(math.max(a:GetWidth() or 0, t.minW));
		mover:SetHeight(math.max(a:GetHeight() or 0, t.minH));
		mover:ClearAllPoints();
		mover:SetPoint(point or "CENTER", UIParent, point or "CENTER", x or 0, y or 0);
		return;
	end
	local frame = _G[t.frame];
	mover:SetScale(frame:GetScale());
	mover:SetWidth(math.max(frame:GetWidth() or 0, t.minW));
	mover:SetHeight(math.max(frame:GetHeight() or 0, t.minH));
	mover:ClearAllPoints();
	local point, rel, relPoint, x, y = frame:GetPoint(1);
	if point then
		mover:SetPoint(point, rel or UIParent, relPoint, x, y);
	else
		mover:SetPoint("CENTER", UIParent, "CENTER", 0, 0);
	end
end

local function Mover(t)
	local m = movers[t.key];
	if m then
		return m;
	end
	m = CreateFrame("Button", "AZSMover_" .. t.key, UIParent);
	m:SetFrameStrata("FULLSCREEN_DIALOG");
	m:SetMovable(true);
	m:SetClampedToScreen(true);
	m:EnableMouse(true);
	m:RegisterForDrag("LeftButton");
	m:RegisterForClicks("RightButtonUp");
	m:Hide();

	-- a flat gold-tinted box with a grey one-pixel frame, as AzerothSurvivorsUI draws its own movers
	m:SetBackdrop(FLAT);
	m:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 0.3);
	m:SetBackdropBorderColor(GREY[1], GREY[2], GREY[3], 0.9);

	local text = m:CreateFontString(nil, "OVERLAY");
	AzFont(text, 13, GameFontHighlight);
	text:SetTextColor(LIGHT[1], LIGHT[2], LIGHT[3]);
	text:SetPoint("CENTER", m, "CENTER", 0, 0);
	text:SetText(t.label);

	m:SetScript("OnEnter", function(self)
		self:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 0.55);
		self:SetBackdropBorderColor(1, 1, 1, 1);
		GameTooltip:SetOwner(self, "ANCHOR_TOP");
		GameTooltip:SetText(t.label, GOLD[1], GOLD[2], GOLD[3]);
		GameTooltip:AddLine(AZS_L["Drag to move."], 1, 1, 1);
		GameTooltip:AddLine(AZS_L["Right-click to reset."], 0.7, 0.7, 0.7);
		GameTooltip:Show();
	end);
	m:SetScript("OnLeave", function(self)
		self:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 0.3);
		self:SetBackdropBorderColor(GREY[1], GREY[2], GREY[3], 0.9);
		GameTooltip:Hide();
	end);
	m:SetScript("OnDragStart", function(self)
		local a = t.module and UIAnchor(t);
		if a then
			local point, ax, ay = a:GetPosition();
			local x, y = self:GetCenter();
			self.start = point and x and { point, ax, ay, x, y } or nil;
		end
		self:StartMoving();
		-- the display follows the box while it is dragged (its place is only saved on letting go)
		self:SetScript("OnUpdate", function(mover)
			if t.module then
				Save(t, mover);
				return;
			end
			Follow(t, mover);
		end);
	end);
	m:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil);
		self:StopMovingOrSizing();
		Save(t, self);
		if t.module then
			Place(t, self);
		end
	end);
	m:SetScript("OnClick", function()
		Reset(t);
		Place(t, m);
	end);
	movers[t.key] = m;
	return m;
end

-- ─── The bar ─────────────────────────────────────────────────────────────────────────────────────

local bar = CreateFrame("Frame", "AZSEditBar", UIParent);
bar:SetWidth(320);
bar:SetHeight(100);
bar:SetPoint("TOP", UIParent, "TOP", 0, -150);
bar:SetFrameStrata("FULLSCREEN_DIALOG");
bar:SetFrameLevel(50);
bar:SetBackdrop(PANEL);
bar:SetBackdropColor(0.02, 0.02, 0.02, 1);
bar:SetBackdropBorderColor(1, 1, 1, 1);
bar:SetMovable(true);
bar:EnableMouse(true);
bar:RegisterForDrag("LeftButton");
bar:SetScript("OnDragStart", bar.StartMoving);
bar:SetScript("OnDragStop", bar.StopMovingOrSizing);
bar:SetClampedToScreen(true);
bar:Hide();
-- Escape closes it, which ends the mode (OnHide).
table.insert(UISpecialFrames, "AZSEditBar");

local title = bar:CreateFontString(nil, "OVERLAY");
AzFont(title, 16, GameFontNormalLarge);
title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
title:SetPoint("TOP", bar, "TOP", 0, -20);
title:SetText(AZS_L["Edit Interface"]);
local hint = bar:CreateFontString(nil, "OVERLAY");
AzFont(hint, 11, GameFontHighlightSmall);
hint:SetTextColor(GREY[1], GREY[2], GREY[3]);
hint:SetPoint("TOP", title, "BOTTOM", 0, -4);
hint:SetText(AZS_L["Drag the boxes. Right-click one to reset it. The run is paused."]);

-- The level-up tray's buttons: the tooltip border round a near black ground, gold text that lights
-- up with the border under the mouse.
local function BarButton(label, width, x, onClick)
	local b = CreateFrame("Button", nil, bar);
	b:SetWidth(width);
	b:SetHeight(HAS_AZERITE and 50 or 30);
	b:SetPoint("BOTTOM", bar, "BOTTOM", x, HAS_AZERITE and 14 or 18);
	b:SetBackdrop(PANEL);
	b:SetBackdropColor(0.02, 0.02, 0.02, 1);
	b:SetBackdropBorderColor(GREY[1], GREY[2], GREY[3], 1);
	local text = b:CreateFontString(nil, "OVERLAY");
	AzFont(text, 14, GameFontNormal);
	text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
	text:SetPoint("CENTER", b, "CENTER", 0, 0);
	text:SetText(label);
	b:RegisterForClicks("LeftButtonUp");
	b:SetScript("OnClick", onClick);
	b:SetScript("OnEnter", function(self)
		text:SetTextColor(LIGHT[1], LIGHT[2], LIGHT[3]);
		self:SetBackdropBorderColor(1, 1, 1, 1);
	end);
	b:SetScript("OnLeave", function(self)
		text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
		self:SetBackdropBorderColor(GREY[1], GREY[2], GREY[3], 1);
	end);
	return b;
end

-- AzerothSurvivorsUI's own frames (unit frames, minimap, action bars, buffs, chat, tooltips ...) have
-- their movers behind /lock. They open and close with this mode; the panel that comes up with them
-- fine-tunes position and scale. That addon loads after this one, so it is looked up when needed.
local function MoverPanelOpen()
	local ACD = LibStub and LibStub("AceConfigDialog-3.0", true);
	local AL = LibStub and LibStub("AceLocale-3.0", true);
	local L = AL and AL:GetLocale("AzerothSurvivorsUI", true);
	local name = L and L["Movable Frames Manager"];
	return (ACD and name and ACD.OpenFrames and ACD.OpenFrames[name]) and true or false;
end

local function SetInterfaceMovers(on)
	local run = SlashCmdList and SlashCmdList["ACECONSOLE_LOCK"];
	if run and MoverPanelOpen() ~= on then
		run("");
	end
end

local function SetEditing(on)
	on = on and true or false;
	if on == editing then
		return;
	end
	editing = on;
	if on then
		for i = 1, table.getn(TARGETS) do
			local t = TARGETS[i];
			if Available(t) then
				local m = Mover(t);
				Place(t, m);
				m:Show();
			end
		end
		bar:Show();
		SetInterfaceMovers(true);
	else
		for _, m in pairs(movers) do
			m:Hide();
		end
		bar:Hide();
		SetInterfaceMovers(false);
		CaptureProfileLayout();
	end
end

bar:SetScript("OnHide", function()
	SetEditing(false);
end);

BarButton(AZS_L["Reset All"], 150, -82, function()
	for i = 1, table.getn(TARGETS) do
		Reset(TARGETS[i]);
		if movers[TARGETS[i].key] then
			Place(TARGETS[i], movers[TARGETS[i].key]);
		end
	end
end);

BarButton(AZS_L["Done"], 150, 82, function()
	SetEditing(false);
end);
bar:SetWidth(400);
bar:SetHeight(HAS_AZERITE and 124 or 100);

-- The run holds while this is true (Run.lua's MenuOpen asks).
function AZS_IsEditing()
	return editing;
end

function AZS_ToggleEditMode()
	SetEditing(not editing);
end

SLASH_AZSEDIT1 = "/azsedit";
SLASH_AZSEDIT2 = "/editmode";
SlashCmdList["AZSEDIT"] = AZS_ToggleEditMode;

-- ─── The Game Menu's button ──────────────────────────────────────────────────────────────────────

-- After Settings.lua has trimmed the menu: one more row between Interface and Leave Run.
local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, event, name)
	if name ~= "AzerothSurvivors" then
		return;
	end
	self:UnregisterEvent(event);
	if not (GameMenuFrame and GameMenuButtonUIOptions and GameMenuButtonLogout) then
		return;
	end
	local b = CreateFrame("Button", "AZSGameMenuEditButton", GameMenuFrame, "GameMenuButtonTemplate");
	b:SetText(AZS_L["Edit Interface"]);
	-- Under Key Bindings, which keeps its stock place under UI Options.
	b:SetPoint("TOP", GameMenuButtonKeybindings or GameMenuButtonUIOptions, "BOTTOM", 0, -1);
	b:SetScript("OnClick", function()
		PlaySound("igMainMenuOption");
		HideUIPanel(GameMenuFrame);
		SetEditing(true);
	end);
	GameMenuButtonLogout:ClearAllPoints();
	GameMenuButtonLogout:SetPoint("TOP", b, "BOTTOM", 0, -16);
end);
