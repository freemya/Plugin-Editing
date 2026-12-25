-- !AzerothSurvivorsCompat: the parts of the modern Classic API that AzeriteUI, Ace3 and LibActionButton
-- call, built on the 3.3.5a client's own. Loads first ("!" sorts ahead of every other folder).
-- Each shim is defined only where the client has no such name.

-- Our error log: every error the handler sees, kept for a probe to read (AZC_ERRORS).
AZC_ERRORS = {};
do
	local original = geterrorhandler();
	local seen = {};
	seterrorhandler(function(message, ...)
		local key = tostring(message);
		if not seen[key] and table.getn(AZC_ERRORS) < 60 then
			seen[key] = true;
			local stack = debugstack and debugstack(2, 12, 0) or "";
			table.insert(AZC_ERRORS, key .. " || " .. string.gsub(stack, "\n", " <- "));
		end
		return original(message, ...);
	end);
end

-- The load events in the order this client fires them (AZC_EVENTS), for our probes.
AZC_EVENTS = {};
do
	local watch = CreateFrame("Frame");
	for _, e in ipairs({ "ADDON_LOADED", "VARIABLES_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do
		watch:RegisterEvent(e);
	end
	watch:SetScript("OnEvent", function(_, event, arg1)
		table.insert(AZC_EVENTS, string.format("%.2f %s %s", GetTime(), event, tostring(arg1)));
	end);
end

local function define(name, value)
	if _G[name] == nil then
		_G[name] = value;
	end
end

-- SOUNDKIT: the modern sound ids by name; this client plays the 3.3.5a sound names instead.
-- An unknown key falls back to the plain option click, so PlaySound never gets nil.
if SOUNDKIT == nil then
	SOUNDKIT = setmetatable({
		IG_MAINMENU_OPEN = "igMainMenuOpen",
		IG_MAINMENU_CLOSE = "igMainMenuClose",
		IG_MAINMENU_QUIT = "igMainMenuQuit",
		IG_MAINMENU_OPTION = "igMainMenuOption",
		IG_MAINMENU_OPTION_CHECKBOX_ON = "igMainMenuOptionCheckBoxOn",
		IG_MAINMENU_OPTION_CHECKBOX_OFF = "igMainMenuOptionCheckBoxOff",
		GS_TITLE_OPTION_EXIT = "gsTitleOptionExit",
		U_CHAT_SCROLL_BUTTON = "uChatScrollButton",
		IG_CHARACTER_INFO_OPEN = "igCharacterInfoOpen",
		IG_CHARACTER_INFO_CLOSE = "igCharacterInfoClose",
	}, { __index = function() return "igMainMenuOption"; end });
end

-- The project ids: this client is Wrath, the closest branch AzeriteUI still carries.
define("WOW_PROJECT_MAINLINE", 1);
define("WOW_PROJECT_CLASSIC", 2);
define("WOW_PROJECT_BURNING_CRUSADE_CLASSIC", 5);
define("WOW_PROJECT_WRATH_CLASSIC", 11);
define("WOW_PROJECT_CATACLYSM_CLASSIC", 14);
define("WOW_PROJECT_MISTS_CLASSIC", 19);
define("WOW_PROJECT_ID", WOW_PROJECT_WRATH_CLASSIC);
define("LE_EXPANSION_LEVEL_CURRENT", 2);

-- xpcall with arguments: the modern client passes xpcall's extra arguments to the function;
-- 3.3.5a's Lua 5.1 drops them, which leaves every Ace3 `safecall(self.OnInitialize, self)` with
-- no `self`. The arguments wait in a table per depth of xpcalls inside xpcalls, kept from call to
-- call, and one function per depth hands them on: a new table and closure on every call were most
-- of the garbage an event made (LibMoreEvents and CallbackHandler run each handler through here).
-- Still xpcall, not pcall: the error handler runs where the error happened, so its stack shows it.
do
	local original, select, unpack = xpcall, select, unpack;
	local depth = 0;
	local funcs, counts, args, callers = {}, {}, {}, {};
	-- The xpcall at depth `d` came back (xpcall always does): its arguments go, its results pass on.
	local function done(d, ...)
		local t = args[d];
		for i = 1, counts[d] do
			t[i] = nil;
		end
		funcs[d] = nil;
		depth = d - 1;
		return ...;
	end
	xpcall = function(f, handler, ...)
		local n = select("#", ...);
		if n == 0 then
			return original(f, handler);
		end
		local d = depth + 1;
		depth = d;
		local t = args[d];
		if not t then
			t = {};
			args[d] = t;
			callers[d] = function()
				return funcs[d](unpack(args[d], 1, counts[d]));
			end;
		end
		for i = 1, n do
			t[i] = (select(i, ...));
		end
		funcs[d], counts[d] = f, n;
		return done(d, original(callers[d], handler));
	end;
end

-- The modern templates 3.3.5a has no node for. Frames here take SetBackdrop themselves, so
-- "BackdropTemplate" goes, and the dialog borders fall back to no template.
do
	local MODERN = {
		BackdropTemplate = true,
		DialogBorderOpaqueTemplate = true,
		DialogBorderDarkTemplate = true,
		TooltipBackdropTemplate = true,
		TooltipBorderedFrameTemplate = true,
	};
	local function strip(templates)
		if type(templates) ~= "string" then
			return templates;
		end
		local kept = {};
		for name in string.gmatch(templates, "[^,%s]+") do
			if not MODERN[name] then
				table.insert(kept, name);
			end
		end
		if table.getn(kept) == 0 then
			return nil;
		end
		return table.concat(kept, ",");
	end
	-- The modern button templates name their children by key (button.icon); 3.3.5a's by global
	-- name (<Name>Icon). After a button template, the keys a modern caller reads point at them.
	local CHILD_KEYS = {
		icon = "Icon", cooldown = "Cooldown", HotKey = "HotKey", Count = "Count", Name = "Name",
		Border = "Border", Flash = "Flash", AutoCastable = "AutoCastable", AutoCastShine = "Shine",
		NormalTexture = "NormalTexture", FlyoutArrow = "FlyoutArrow", FlyoutBorder = "FlyoutBorder",
		FlyoutBorderShadow = "FlyoutBorderShadow",
	};
	local function keyChildren(frame, name, templates)
		-- Action, pet and stance buttons only: not oUF's SecureUnitButtonTemplate.
		if not (frame and name and type(templates) == "string" and (string.find(templates, "ActionButtonTemplate")
			or string.find(templates, "ShapeshiftButtonTemplate") or string.find(templates, "StanceButtonTemplate"))) then
			return;
		end
		for key, suffix in pairs(CHILD_KEYS) do
			if frame[key] == nil and _G[name .. suffix] then
				frame[key] = _G[name .. suffix];
			end
		end
		-- The state textures by their 3.3.5a getters, and hidden stand-ins for the art the modern
		-- action button template adds (slot background, masks, highlights).
		for key, getter in pairs({ NormalTexture = "GetNormalTexture", PushedTexture = "GetPushedTexture",
			CheckedTexture = "GetCheckedTexture", HighlightTexture = "GetHighlightTexture" }) do
			if frame[key] == nil and frame[getter] then
				frame[key] = frame[getter](frame);
			end
		end
		for _, key in ipairs({ "SlotBackground", "SlotArt", "IconMask", "NewActionTexture",
			"SpellHighlightTexture", "LevelLinkLockIcon", "FlyoutBorder", "FlyoutBorderShadow", "FlyoutArrow" }) do
			if frame[key] == nil then
				local stand = frame:CreateTexture(nil, "BACKGROUND");
				stand:Hide();
				frame[key] = stand;
			end
		end
		-- The spell highlight animation: a do-nothing player, 3.3.5a has no spell highlights.
		if frame.SpellHighlightAnim == nil then
			frame.SpellHighlightAnim = {
				Play = function() end, Stop = function() end, IsPlaying = function() return false; end,
			};
		end
		-- The flyout arrow container with its three arrows, hidden: no flyouts in 3.3.5a.
		if frame.FlyoutArrowContainer == nil then
			local box = CreateFrame("Frame", nil, frame);
			box:Hide();
			for _, arrow in ipairs({ "FlyoutArrowNormal", "FlyoutArrowPushed", "FlyoutArrowHighlight" }) do
				local t = box:CreateTexture(nil, "OVERLAY");
				t:Hide();
				box[arrow] = t;
			end
			frame.FlyoutArrowContainer = box;
		end
	end
	local original = CreateFrame;
	CreateFrame = function(kind, name, parent, templates, id)
		local frame = original(kind, name, parent, strip(templates), id);
		keyChildren(frame, name, templates);
		return frame;
	end;
end

-- The modern enums AzeriteUI, Ace3 and LibActionButton read, at their modern values.
Enum = Enum or {};
Enum.PowerType = Enum.PowerType or {
	Mana = 0, Rage = 1, Focus = 2, Energy = 3, ComboPoints = 4, Runes = 5, RunicPower = 6,
	SoulShards = 7, LunarPower = 8, HolyPower = 9, Alternate = 10, Maelstrom = 11, Chi = 12,
	Insanity = 13, ArcaneCharges = 16, Fury = 17, Pain = 18, Essence = 19,
};
Enum.SpellBookSpellBank = Enum.SpellBookSpellBank or { Player = 0, Pet = 1, pet = 1 };
Enum.TooltipDataType = Enum.TooltipDataType or { Item = 0, Spell = 1, Unit = 2 };
Enum.SummonStatus = Enum.SummonStatus or { None = 0, Pending = 1, Accepted = 2, Declined = 3 };
Enum.GameRule = Enum.GameRule or { HardcoreRuleset = 1, PvPRuleset = 2, RPRuleset = 3 };
Enum.SendAddonMessageResult = Enum.SendAddonMessageResult or { Success = 0 };
Enum.PvPUnitClassification = Enum.PvPUnitClassification or {
	FlagCarrierHorde = 0, FlagCarrierAlliance = 1, FlagCarrierNeutral = 2, CartRunnerHorde = 3,
	CartRunnerAlliance = 4, AssassinHorde = 5, AssassinAlliance = 6, OrbCarrierBlue = 7,
	OrbCarrierGreen = 8, OrbCarrierOrange = 9, OrbCarrierPurple = 10,
};

-- Globals the modern client added over 3.3.5a's.
define("UnitNameUnmodified", UnitName);
define("IsLevelAtEffectiveMaxLevel", function(level)
	return level >= (MAX_PLAYER_LEVEL or 80);
end);
-- securecallfunction (8.x): 3.3.5a's securecall, which also takes the function and its arguments.
define("securecallfunction", function(f, ...)
	if securecall then
		return securecall(f, ...);
	end
	return f(...);
end);
define("Ambiguate", function(name)
	return name and (string.match(name, "^([^%-]+)") or name);
end);
define("IsPlayerInWorld", function()
	return UnitGUID("player") ~= nil;
end);
define("IsItemAction", function(action)
	return GetActionInfo(action) == "item";
end);
define("MarkNewActionHighlight", function() end);
define("ClearNewActionHighlight", function() end);
-- Hook targets LibActionButton and ChatThrottleLib wrap unconditionally; nothing calls them here.
define("UpdateOnBarHighlightMarksBySpell", function() end);
define("UpdateOnBarHighlightMarksByFlyout", function() end);
define("ClearOnBarHighlightMarks", function() end);
define("BNSendGameData", function() end);
define("GetCurrentRegion", function() return 3; end);
define("GetCurrentRegionName", function() return "EU"; end);

-- The game-error ids the modern client numbers; 3.3.5a's UI_ERROR_MESSAGE carries the text, so
-- these only need to be distinct keys.
for i, name in ipairs({ "ABILITY_COOLDOWN", "OUT_OF_COMBO_POINTS", "OUT_OF_ENERGY", "OUT_OF_FOCUS",
	"OUT_OF_HEALTH", "OUT_OF_RAGE", "OUT_OF_RANGE", "OUT_OF_SOUL_SHARDS", "SPELL_COOLDOWN",
	"SPELL_FAILED_ANOTHER_IN_PROGRESS" }) do
	define("LE_GAME_ERR_" .. name, -1000 - i);
end

C_ChatInfo = C_ChatInfo or {
	SendAddonMessage = function(...) return SendAddonMessage(...); end,
	RegisterAddonMessagePrefix = function() return true; end,
	IsAddonMessagePrefixRegistered = function() return true; end,
	SendAddonMessageLogged = function(...) return SendAddonMessage(...); end,
};

-- ColorMixin and CreateColor, as the modern SharedXML builds them.
if not ColorMixin then
	ColorMixin = {};
	function ColorMixin:OnLoad(r, g, b, a) self:SetRGBA(r, g, b, a); end
	function ColorMixin:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a; end
	function ColorMixin:SetRGB(r, g, b) self:SetRGBA(r, g, b, nil); end
	function ColorMixin:GetRGB() return self.r, self.g, self.b; end
	function ColorMixin:GetRGBA() return self.r, self.g, self.b, self.a or 1; end
	function ColorMixin:GetRGBAsBytes()
		return math.floor(self.r * 255 + 0.5), math.floor(self.g * 255 + 0.5), math.floor(self.b * 255 + 0.5);
	end
	function ColorMixin:GenerateHexColor()
		return string.format("ff%02x%02x%02x", self:GetRGBAsBytes());
	end
	function ColorMixin:GenerateHexColorMarkup() return "|c" .. self:GenerateHexColor(); end
	function ColorMixin:WrapTextInColorCode(text) return "|c" .. self:GenerateHexColor() .. text .. "|r"; end
	function ColorMixin:IsEqualTo(o) return self.r == o.r and self.g == o.g and self.b == o.b and self.a == o.a; end
end
define("CreateColor", function(r, g, b, a)
	local c = {};
	for k, v in pairs(ColorMixin) do c[k] = v; end
	c:OnLoad(r, g, b, a);
	return c;
end);
define("FPS_ABBR", "fps");
define("HOME", "Home");
define("WORLD", "World");
if not IsLoggedIn then
	-- PLAYER_LOGIN marks the session as in the world, as the reference's flag does.
	local loggedIn = false;
	local watch = CreateFrame("Frame");
	watch:RegisterEvent("PLAYER_LOGIN");
	watch:SetScript("OnEvent", function() loggedIn = true; end);
	IsLoggedIn = function() return loggedIn; end;
end

-- Mixins.
define("Mixin", function(object, ...)
	for i = 1, select("#", ...) do
		local mixin = select(i, ...);
		if mixin then
			for k, v in pairs(mixin) do
				object[k] = v;
			end
		end
	end
	return object;
end);
define("CreateFromMixins", function(...)
	return Mixin({}, ...);
end);

-- C_Timer on one OnUpdate frame, which walks the timers only once the earliest is due.
if not C_Timer then
	local timers = {};
	-- The earliest due time of the live timers, math.huge with none.
	local nextAt = math.huge;
	local driver = CreateFrame("Frame");
	driver:SetScript("OnUpdate", function()
		local now = GetTime();
		if now < nextAt then
			return;
		end
		for i = table.getn(timers), 1, -1 do
			local t = timers[i];
			if t.cancelled then
				table.remove(timers, i);
			elseif now >= t.at then
				if t.iterations then
					t.iterations = t.iterations - 1;
				end
				local ok, err = pcall(t.callback, t);
				if not ok then
					geterrorhandler()(err);
				end
				if t.repeating and not t.cancelled and (not t.iterations or t.iterations > 0) then
					t.at = now + t.duration;
				else
					table.remove(timers, i);
				end
			end
		end
		-- Timers the callbacks added count too; a cancelled one leaves at the next walk.
		nextAt = math.huge;
		for i = 1, table.getn(timers) do
			local t = timers[i];
			if not t.cancelled and t.at < nextAt then
				nextAt = t.at;
			end
		end
	end);
	local Timer = {};
	Timer.__index = Timer;
	function Timer:Cancel() self.cancelled = true; end
	function Timer:IsCancelled() return self.cancelled == true; end
	local function add(duration, callback, repeating, iterations)
		local t = setmetatable({ at = GetTime() + duration, duration = duration, callback = callback,
			repeating = repeating, iterations = iterations }, Timer);
		table.insert(timers, t);
		if t.at < nextAt then
			nextAt = t.at;
		end
		return t;
	end
	C_Timer = {
		After = function(duration, callback) add(duration, function() callback() end, false); end,
		NewTimer = function(duration, callback) return add(duration, callback, false); end,
		NewTicker = function(duration, callback, iterations) return add(duration, callback, true, iterations); end,
	};
end

-- Widget methods the modern client added, on the shared metatables.
local function methods(object)
	return getmetatable(object).__index;
end
local frame = CreateFrame("Frame");
local texture = frame:CreateTexture();
local fontString = frame:CreateFontString();
local statusBar = CreateFrame("StatusBar");

local T = methods(texture);
T.SetColorTexture = T.SetColorTexture or function(self, r, g, b, a)
	self:SetTexture(r, g, b, a or 1);
end;
T.SetAtlas = T.SetAtlas or function() end;
T.SetMask = T.SetMask or function() end;
T.AddMaskTexture = T.AddMaskTexture or function() end;
T.SetSnapToPixelGrid = T.SetSnapToPixelGrid or function() end;
T.SetHorizTile = T.SetHorizTile or function() end;
-- No mask textures here: none is ever attached.
T.GetMaskTexture = T.GetMaskTexture or function() return nil; end;
T.GetNumMaskTextures = T.GetNumMaskTextures or function() return 0; end;
T.RemoveMaskTexture = T.RemoveMaskTexture or function() end;
T.SetVertTile = T.SetVertTile or function() end;
T.SetTexelSnappingBias = T.SetTexelSnappingBias or function() end;

local F = methods(frame);
-- The frame type's own RegisterEvent, never self's: oUF puts its own (event, func) RegisterEvent
-- on its frames, which a bare event fails, so no unit event reached a unit frame.
F.RegisterUnitEvent = F.RegisterUnitEvent or function(self, event)
	F.RegisterEvent(self, event);
end;
F.SetShown = F.SetShown or function(self, shown)
	if shown then self:Show() else self:Hide() end
end;
F.SetFlattensRenderLayers = F.SetFlattensRenderLayers or function() end;
F.SetIgnoreParentAlpha = F.SetIgnoreParentAlpha or function() end;
F.SetIgnoreParentScale = F.SetIgnoreParentScale or function() end;
F.SetClipsChildren = F.SetClipsChildren or function() end;

for _, m in ipairs({ methods(texture), methods(fontString), methods(statusBar), F }) do
	m.SetShown = m.SetShown or function(self, shown)
		if shown then self:Show() else self:Hide() end
	end;
	m.SetSnapToPixelGrid = m.SetSnapToPixelGrid or function() end;
	m.SetTexelSnappingBias = m.SetTexelSnappingBias or function() end;
end
-- A font string takes no scripts; the modern UI's hover handlers on one stay inert.
local FS = methods(fontString);
FS.SetScript = FS.SetScript or function() end;
FS.HookScript = FS.HookScript or function() end;
for _, m in ipairs({ FS, methods(texture) }) do
	m.SetIgnoreParentScale = m.SetIgnoreParentScale or function() end;
	m.SetIgnoreParentAlpha = m.SetIgnoreParentAlpha or function() end;
	m.UnregisterAllEvents = m.UnregisterAllEvents or function() end;
	m.UnregisterEvent = m.UnregisterEvent or function() end;
	m.SetScale = m.SetScale or function() end;
end
define("AutoQuestWatch_Insert", function() end);
FS.GetUnboundedStringWidth = FS.GetUnboundedStringWidth or function(self) return self:GetStringWidth(); end;
FS.SetIndentedWordWrap = FS.SetIndentedWordWrap or function() end;
FS.SetWordWrap = FS.SetWordWrap or function() end;
FS.SetMaxLines = FS.SetMaxLines or function() end;

-- Blizzard functions and frames from after 3.3.5a, inert here.
define("CompactRaidFrameManager_SetSetting", function() end);
-- CastingBarFrame_SetUnit (4.x): oUF hands the stock bars no unit once it draws its own; here
-- that is the stock bar falling silent, or the player's cast showed twice.
define("CastingBarFrame_SetUnit", function(frame, unit)
	if frame and not unit then
		frame:UnregisterAllEvents();
		frame:Hide();
	end
end);
-- CooldownFrame_Set (5.x): 3.3.5a's CooldownFrame_SetTimer.
define("CooldownFrame_Set", function(cooldown, start, duration, enable)
	if CooldownFrame_SetTimer then
		CooldownFrame_SetTimer(cooldown, start, duration, enable and 1 or 0);
	elseif cooldown and cooldown.SetCooldown then
		cooldown:SetCooldown(start or 0, duration or 0);
	end
end);
define("CooldownFrame_Clear", function(cooldown) if cooldown then cooldown:Hide(); end end);
define("ShowBossFrameWhenUninteractable", function() return false; end);
-- Incoming heals (4.0): none are known here.
define("UnitGetIncomingHeals", function() return 0; end);
define("UnitGetTotalAbsorbs", function() return 0; end);
define("UnitGetTotalHealAbsorbs", function() return 0; end);
define("ActionBarController", CreateFrame("Frame"));

-- Macro conditions from after 3.3.5a: a clause on one can never hold here, so it goes before the
-- client's parser refuses the whole string ("Unknown macro option: petbattle").
local MODERN_CONDITIONS = { "petbattle", "overridebar", "possessbar", "extrabar" };
local function stripConditions(values)
	if type(values) ~= "string" then
		return values;
	end
	for _, cond in ipairs(MODERN_CONDITIONS) do
		values = string.gsub(values, "%[" .. cond .. "%][^;]*;?", "");
	end
	return values;
end
if RegisterStateDriver then
	local original = RegisterStateDriver;
	RegisterStateDriver = function(frame, state, values)
		return original(frame, state, stripConditions(values));
	end;
end
if SecureCmdOptionParse then
	local original = SecureCmdOptionParse;
	SecureCmdOptionParse = function(values, ...)
		return original(stripConditions(values), ...);
	end;
end

-- Attribute drivers over 3.3.5a's state drivers: a "state-<x>" attribute is the state driver
-- <x>; any other attribute is driven as state "<attribute>".
define("RegisterAttributeDriver", function(frame, attribute, values)
	if RegisterStateDriver then
		local state = string.match(attribute, "^state%-(.+)$") or attribute;
		RegisterStateDriver(frame, state, values);
	end
end);
define("UnregisterAttributeDriver", function(frame, attribute)
	if UnregisterStateDriver then
		local state = string.match(attribute, "^state%-(.+)$") or attribute;
		UnregisterStateDriver(frame, state);
	end
end);

-- Every frame type's method table: the modern methods 3.3.5a's frames lack, and event
-- bookkeeping for IsEventRegistered.
local FRAME_TYPES = { "Frame", "Button", "CheckButton", "StatusBar", "Slider", "EditBox", "ScrollFrame",
	"MessageFrame", "ScrollingMessageFrame", "SimpleHTML", "GameTooltip", "Model", "PlayerModel",
	"Cooldown", "ColorSelect", "Minimap" };
local registered = setmetatable({}, { __mode = "k" });
for _, kind in ipairs(FRAME_TYPES) do
	local ok, widget = pcall(CreateFrame, kind, nil, UIParent);
	if ok and widget then
		local m = methods(widget);
		if not m.__azcPatched then
			m.__azcPatched = true;
			for name, fn in pairs({
				SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
				SetIgnoreParentScale = function() end,
				GetIgnoreParentScale = function() return false; end,
				SetIgnoreParentAlpha = function() end,
				GetIgnoreParentAlpha = function() return false; end,
				SetDontSavePosition = function() end,
				SetFixedFrameStrata = function() end,
				SetFixedFrameLevel = function() end,
				SetFlattensRenderLayers = function() end,
				SetClipsChildren = function() end,
				SetIsFrameBuffer = function() end,
				SetSnapToPixelGrid = function() end,
				SetTexelSnappingBias = function() end,
				IsForbidden = function() return false; end,
				IsDragging = function() return false; end,
				-- Cooldown swipe options from after 3.3.5a, inert here.
				SetHideCountdownNumbers = function() end,
				SetDrawEdge = function() end,
				SetDrawSwipe = function() end,
				SetDrawBling = function() end,
				SetSwipeColor = function() end,
				SetSwipeTexture = function() end,
				SetEdgeTexture = function() end,
				SetBlingTexture = function() end,
				SetUseCircularEdge = function() end,
				Clear = function(self) if self.SetCooldown then self:SetCooldown(0, 0); end end,
				-- Model camera calls from after 3.3.5a.
				SetCamDistanceScale = function() end,
				SetPortraitZoom = function() end,
				SetViewTranslation = function() end,
				-- Secure headers insist on a protected frame; this client locks nothing down in combat.
				IsProtected = function() return true, true; end,
				SetHitRectInsets = function() end,
				RegisterUnitEvent = function(self, event) m.RegisterEvent(self, event); end,
				-- From the static scan (ui/scan): frame methods the addons call unguarded.
				GetEffectiveAlpha = function(self)
					local alpha, parent = self:GetAlpha(), self:GetParent();
					while parent do
						alpha = alpha * parent:GetAlpha();
						parent = parent:GetParent();
					end
					return alpha;
				end,
				SetMotionScriptsWhileDisabled = function() end,
				GetMotionScriptsWhileDisabled = function() return false; end,
				SetMouseClickEnabled = function(self, enabled) if self.EnableMouse then self:EnableMouse(enabled); end end,
				SetMouseMotionEnabled = function(self, enabled) if self.EnableMouse then self:EnableMouse(enabled); end end,
				GetDebugName = function(self) return self:GetName() or tostring(self); end,
				RotateTextures = function() end,
				SetSpellByID = function(self, id) if self.SetHyperlink then self:SetHyperlink("spell:" .. id); end end,
				SetUnitBuffByAuraInstanceID = function() end,
				SetUnitDebuffByAuraInstanceID = function() end,
				SetTotem = function() end,
			}) do
				if m[name] == nil then
					m[name] = fn;
				end
			end
			-- OnCooldownDone (7.x): this client raises on the unknown script, which aborts
			-- LibActionButton's button update before it sets the icon. Dropped here.
			if m.SetScript and not m.__azcSetScript then
				local setScript = m.SetScript;
				m.__azcSetScript = true;
				m.SetScript = function(self, script, ...)
					if script == "OnCooldownDone" then return end
					return setScript(self, script, ...);
				end;
			end
			-- IsEventRegistered (4.x) over the events this shim saw registered; the client has
			-- HookScript and UnregisterAllEvents of its own.
			local register, unregister, unregisterAll = m.RegisterEvent, m.UnregisterEvent, m.UnregisterAllEvents;
			if register and unregisterAll and not m.IsEventRegistered then
				m.RegisterEvent = function(self, event, ...)
					registered[self] = registered[self] or {};
					registered[self][event] = true;
					return register(self, event, ...);
				end;
				m.UnregisterEvent = function(self, event, ...)
					if registered[self] then registered[self][event] = nil; end
					return unregister(self, event, ...);
				end;
				m.UnregisterAllEvents = function(self, ...)
					registered[self] = nil;
					return unregisterAll(self, ...);
				end;
				m.IsEventRegistered = function(self, event)
					return registered[self] ~= nil and registered[self][event] == true;
				end;
			end
		end
		widget:Hide();
	end
end

-- Alpha animations: 3.3.5a's change by a delta (SetChange); the modern client's run from one alpha
-- to another, which is the same delta once both ends are known.
do
	local ok, alpha = pcall(function()
		return CreateFrame("Frame"):CreateAnimationGroup():CreateAnimation("Alpha");
	end);
	if ok and alpha then
		local A = methods(alpha);
		if not A.SetFromAlpha and A.SetChange then
			local ends = setmetatable({}, { __mode = "k" });
			local function apply(self)
				local e = ends[self];
				if e.from and e.to then
					self:SetChange(e.to - e.from);
				end
			end
			A.SetFromAlpha = function(self, from)
				ends[self] = ends[self] or {};
				ends[self].from = from;
				apply(self);
			end;
			A.SetToAlpha = function(self, to)
				ends[self] = ends[self] or {};
				ends[self].to = to;
				apply(self);
			end;
			A.GetFromAlpha = function(self) return ends[self] and ends[self].from or 0; end;
			A.GetToAlpha = function(self) return ends[self] and ends[self].to or 0; end;
		end
	end
end

-- Text set on a font string, button or edit box the client calls fontless ("Font not set") gets the
-- standard font and goes in again, where 3.3.5a refuses it; the modern client draws such text with
-- a default font. Each such object is noted (AZC_FONTLESS) so we can give it its own font.
AZC_FONTLESS = {};
do
	local FONT = STANDARD_TEXT_FONT or "Fonts\FRIZQT__.TTF";
	local function note(self, kind)
		if table.getn(AZC_FONTLESS) < 30 then
			local parent = self.GetParent and self:GetParent();
			local fo = self.GetFontObject and self:GetFontObject();
			table.insert(AZC_FONTLESS, kind .. " " .. (self:GetName() or "?") ..
				" fo=" .. tostring(fo and fo.GetName and fo:GetName()) ..
				" foFont=" .. tostring(fo and fo.GetFont and fo:GetFont()) ..
				" font=" .. tostring(self.GetFont and self:GetFont()) .. " in " ..
				tostring(parent and parent.GetName and parent:GetName()) .. " @ " ..
				string.gsub(debugstack and debugstack(3, 3, 0) or "", "\n", " <- "));
		end
	end
	local function fix(self, kind)
		if kind == "FontString" or kind == "EditBox" then
			self:SetFont(FONT, 12, "");
		else
			local fs = self.GetFontString and self:GetFontString();
			if fs then
				fs:SetFont(FONT, 12, "");
			elseif self.SetNormalFontObject then
				self:SetNormalFontObject(GameFontHighlight);
			end
		end
		note(self, kind);
	end
	local function wrap(M, kind)
		for _, method in ipairs({ "SetText", "SetFormattedText" }) do
			local original = M[method];
			if original then
				M[method] = function(self, ...)
					local ok, err = pcall(original, self, ...);
					if ok then
						return;
					end
					if string.find(tostring(err), "Font not set", 1, true) then
						fix(self, kind);
						return original(self, ...);
					end
					error(err, 2);
				end;
			end
		end
	end
	wrap(getmetatable(UIParent:CreateFontString()).__index, "FontString");
	for _, kind in ipairs({ "Button", "CheckButton", "EditBox" }) do
		local ok, widget = pcall(CreateFrame, kind, nil, UIParent);
		if ok and widget then
			wrap(getmetatable(widget).__index, kind);
			widget:Hide();
		end
	end
end

-- A new font object starts with the standard font, as the modern client's does; 3.3.5a's has none,
-- and a font string set from it refuses text ("Font not set").
do
	local original = CreateFont;
	CreateFont = function(name)
		local font = original(name);
		if font and font.GetFont and not font:GetFont() then
			font:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE");
		end
		return font;
	end;
end

-- Blizzard hook targets and frames from after 3.3.5a.
define("SharedTooltip_SetBackdropStyle", function() end);
define("MainMenuMicroButton_ShowAlert", function() end);
define("CompactRaidFrameContainer", CreateFrame("Frame"));
define("CompactRaidFrameManager", CreateFrame("Frame"));

-- Blizzard frames the modern client renamed.
define("QuestWatchFrame", WatchFrame);
define("LFGMinimapFrame", MiniMapLFGFrame or CreateFrame("Frame"));
define("LFGMinimapFrameBorder", MiniMapLFGFrameBorder or LFGMinimapFrame:CreateTexture());
define("LFGMinimapFrameIconTexture", MiniMapLFGFrameIconTexture or LFGMinimapFrame:CreateTexture());
define("MainActionBar", MainMenuBar);
if MainMenuBar and not MainMenuBar.ActionBarPageNumber then
	MainMenuBar.ActionBarPageNumber = MainMenuBarPageNumber;
end

-- Namespaces over the client's globals.
C_AddOns = C_AddOns or {
	GetAddOnMetadata = GetAddOnMetadata,
	IsAddOnLoaded = IsAddOnLoaded,
	GetAddOnInfo = GetAddOnInfo,
	GetNumAddOns = GetNumAddOns,
	EnableAddOn = EnableAddOn,
	DisableAddOn = DisableAddOn,
	LoadAddOn = LoadAddOn,
	GetAddOnEnableState = function(name, character)
		local _, _, _, enabled = GetAddOnInfo(name);
		return enabled and 2 or 0;
	end,
};

C_Container = C_Container or {
	GetContainerNumSlots = GetContainerNumSlots,
	GetContainerItemLink = GetContainerItemLink,
	GetContainerItemID = function(bag, slot)
		local link = GetContainerItemLink(bag, slot);
		return link and tonumber(string.match(link, "item:(%d+)"));
	end,
	GetContainerItemInfo = function(bag, slot)
		local icon, count, locked, quality, readable, lootable, link = GetContainerItemInfo(bag, slot);
		if not icon then
			return nil;
		end
		return { iconFileID = icon, stackCount = count, isLocked = locked, quality = quality,
			isReadable = readable, hasLoot = lootable, hyperlink = link };
	end,
};

C_UnitAuras = C_UnitAuras or {
	GetAuraDataByIndex = function(unit, index, filter)
		local name, rank, icon, count, dispelType, duration, expirationTime, source, isStealable,
			shouldConsolidate, spellId = UnitAura(unit, index, filter);
		if not name then
			return nil;
		end
		return { name = name, icon = icon, applications = count or 0, dispelName = dispelType,
			duration = duration or 0, expirationTime = expirationTime or 0, sourceUnit = source,
			isStealable = isStealable, spellId = spellId, isHelpful = filter and string.find(filter, "HELPFUL") ~= nil };
	end,
};

C_Spell = C_Spell or {
	GetSpellInfo = function(spell)
		local name, rank, icon, cost, isFunnel, powerType, castTime, minRange, maxRange = GetSpellInfo(spell);
		if not name then
			return nil;
		end
		return { name = name, iconID = icon, castTime = castTime, minRange = minRange, maxRange = maxRange,
			spellID = type(spell) == "number" and spell or nil };
	end,
	GetSpellName = function(spell)
		return (GetSpellInfo(spell));
	end,
	GetSpellTexture = function(spell)
		return GetSpellTexture and GetSpellTexture(spell) or select(3, GetSpellInfo(spell));
	end,
};

C_PaperDollInfo = C_PaperDollInfo or {
	GetInspectItemLevel = function() return 0; end,
	CanAutoEquipCursorItem = function() return false; end,
	GetMinItemLevel = function() return 0; end,
	OffhandHasWeapon = function()
		local link = GetInventoryItemLink("player", 17);
		if not link then return false; end
		local _, _, _, _, _, class = GetItemInfo(link);
		return class == "Weapon";
	end,
};
-- C_ActionBar over 3.3.5a's action globals; the newer action features (assisted combat, loss of
-- control, range-check registration) are inert.
C_ActionBar = C_ActionBar or {
	GetActionCooldown = function(action)
		local start, duration, enable = GetActionCooldown(action);
		return { startTime = start or 0, duration = duration or 0, isEnabled = enable == 1, modRate = 1 };
	end,
	GetActionCharges = function(action)
		local charges, max, start, duration = GetActionCharges and GetActionCharges(action);
		return { currentCharges = charges or 0, maxCharges = max or 0, cooldownStartTime = start or 0,
			cooldownDuration = duration or 0, chargeModRate = 1 };
	end,
	GetActionDisplayCount = function(action) return GetActionCount(action); end,
	GetActionCooldownDuration = function() return nil; end,
	GetActionChargeDuration = function() return nil; end,
	GetActionLossOfControlCooldownDuration = function() return nil; end,
	GetActionLossOfControlCooldownInfo = function() return 0, 0; end,
	IsAssistedCombatAction = function() return false; end,
	EnableActionRangeCheck = function() end,
	RegisterActionUIButton = function() end,
	UnregisterActionUIButton = function() end,
};
C_CVar = C_CVar or { GetCVar = GetCVar, SetCVar = SetCVar, GetCVarBool = GetCVarBool };
C_PartyInfo = C_PartyInfo or {};

define("GetPhysicalScreenSize", function()
	return GetScreenWidth(), GetScreenHeight();
end);
define("IsPlayerSpell", function(spell)
	return IsSpellKnown and IsSpellKnown(spell) or false;
end);

-- UnitIsTapDenied (7.x): tapped by someone else, as 3.3.5a's tap pair tells it.
define("UnitIsTapDenied", function(unit)
	return UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) or false;
end);

-- Client workaround: frames that turn visible during the world entry are left out of the client's
-- cached draw list until a strata change, a reparent or a show forces a rebuild; a strata flip and
-- back, a second after the entry, rebuilds it for every visible AzeriteUI frame. See docs/operations/CLIENT-BUGS.md.
do
	local watch = CreateFrame("Frame");
	watch:RegisterEvent("PLAYER_ENTERING_WORLD");
	local function rebuild()
		local frames = {};
		local f = EnumerateFrames();
		while f do
			local name = f:GetName();
			if f:IsVisible() and name and string.find(name, "^Azerite") then
				table.insert(frames, f);
			end
			f = EnumerateFrames(f);
		end
		for _, frame in ipairs(frames) do
			local strata = frame:GetFrameStrata();
			frame:SetFrameStrata(strata == "MEDIUM" and "LOW" or "MEDIUM");
			frame:SetFrameStrata(strata);
		end
	end
	watch:SetScript("OnEvent", function()
		for _, delay in ipairs({ 1, 3, 6, 10 }) do
			C_Timer.After(delay, function() pcall(rebuild); end);
		end
	end);
end

AZC_WRAP_SETATTRIBUTE = true;
-- Secure snippets: the modern client runs a frame handle's own snippet attribute with
-- `self:RunAttribute(name, ...)`; 3.3.5a's restricted handles have no such method, but the
-- controller does the same for its own frame (`control:RunAttribute`, SecureHandlers.lua). The
-- snippets AzeriteUI and LibActionButton store run on the frame they control, so the call is
-- rewritten as it is stored or run.
do
	-- The restricted calls 3.3.5a lacks, by what they come to here: the vehicle, override and
	-- temporary shapeshift bars came with 4.x (no vehicles in the survivors arena either), and the
	-- bonus bar is page 6 + offset.
	-- 3.3.5a's frame handles have neither RunAttribute nor CallMethod; the controller runs the
	-- frame's snippet for it (RunFor) and calls the frame's method through __azcCall by name.
	local CALLS = {
		{ "self:RunAttribute%(%s*([^,%)]+)", "control:RunFor(self, self:GetAttribute(%1)" },
		{ "self:CallMethod%(", "control:CallMethod(\"__azcCall\", self:GetName(), " },
		{ "HasVehicleActionBar%(%)", "false" },
		{ "HasOverrideActionBar%(%)", "false" },
		{ "HasTempShapeshiftActionBar%(%)", "false" },
		{ "HasBonusActionBar%(%)", "(GetBonusBarOffset() > 0)" },
		{ "GetBonusBarIndex%(%)", "(6 + GetBonusBarOffset())" },
	};
	local function rewrite(body)
		if type(body) ~= "string" then
			return body;
		end
		for _, call in ipairs(CALLS) do
			body = string.gsub(body, call[1], call[2]);
		end
		return body;
	end
	for _, kind in ipairs(FRAME_TYPES) do
		local ok, widget = pcall(CreateFrame, kind, nil, UIParent);
		if ok and widget then
			local M = getmetatable(widget).__index;
			if M.SetAttribute and not M.__azcSnippets and AZC_WRAP_SETATTRIBUTE then
				M.__azcSnippets = true;
				M.__azcCall = function(_, name, method, ...)
					local frame = name and _G[name];
					if frame and type(frame[method]) == "function" then
						frame[method](frame, ...);
					end
				end;
				local setAttribute = M.SetAttribute;
				M.SetAttribute = function(self, name, value, ...)
					return setAttribute(self, name, rewrite(value), ...);
				end;
				if M.Execute then
					local execute = M.Execute;
					M.Execute = function(self, body, ...) return execute(self, rewrite(body), ...); end;
				end
				-- An insecure caller's RunAttribute: the snippet run on the frame itself.
				if not M.RunAttribute and M.Execute then
					M.RunAttribute = function(self, name)
						local body = self:GetAttribute(name);
						if type(body) == "string" then
							return self:Execute(rewrite(body));
						end
					end;
				end
			end
			widget:Hide();
		end
	end
	if SecureHandlerWrapScript then
		local wrap = SecureHandlerWrapScript;
		SecureHandlerWrapScript = function(frame, script, header, pre, post)
			return wrap(frame, script, header, rewrite(pre), rewrite(post));
		end;
	end
end

-- Override bindings: this client has none yet (see docs/operations/CLIENT-BUGS.md); AzeriteUI's bars keep
-- the stock action-button bindings meanwhile.
define("ClearOverrideBindings", function() end);
define("SetOverrideBinding", function() end);
define("SetOverrideBindingClick", function() end);
define("SetOverrideBindingSpell", function() end);
define("SetOverrideBindingItem", function() end);
define("SetOverrideBindingMacro", function() end);

-- Button atlases (5.x+): no atlases here.
do
	local B = getmetatable(CreateFrame("Button")).__index;
	for _, method in ipairs({ "SetNormalAtlas", "SetPushedAtlas", "SetHighlightAtlas", "SetCheckedAtlas", "SetDisabledAtlas" }) do
		B[method] = B[method] or function() end;
	end
end
-- From the static scan (ui/scan): globals the addons call unguarded. Some came after 3.3.5a
-- and get their nearest 3.3.5a meaning; others 3.3.5a has but this client does not yet
-- (CLIENT-BUGS.md), which get a harmless default.
define("Clamp", function(value, low, high)
	return math.min(math.max(value, low), high);
end);
define("SetClampedTextureRotation", function(texture, degrees)
	if texture.SetRotation then
		texture:SetRotation(math.rad(degrees or 0));
	end
end);
define("ExecuteFrameScript", function(frame, script, ...)
	local handler = frame:GetScript(script);
	if handler then
		handler(frame, ...);
	end
end);
define("FindSpellBookSlotBySpellID", function(id)
	local name = GetSpellInfo(id);
	local i = 1;
	while name and GetSpellName(i, BOOKTYPE_SPELL or "spell") do
		if GetSpellName(i, BOOKTYPE_SPELL or "spell") == name then
			return i;
		end
		i = i + 1;
	end
end);
define("IsInRaid", function() return (GetNumRaidMembers and GetNumRaidMembers() or 0) > 0; end);
define("IsInGroup", function()
	return IsInRaid() or (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0;
end);
define("UnitIsGroupLeader", function(unit) return UnitIsPartyLeader ~= nil and UnitIsPartyLeader(unit) == 1; end);
define("UnitIsGroupAssistant", function(unit) return UnitIsRaidOfficer ~= nil and UnitIsRaidOfficer(unit) == 1; end);
define("UnitHasVehiclePlayerFrameUI", function(unit) return UnitHasVehicleUI ~= nil and UnitHasVehicleUI(unit); end);
define("IsModifierKeyDown", function()
	return (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
		or (IsAltKeyDown and IsAltKeyDown()) or false;
end);
define("GetItemIcon", function(item) return (select(10, GetItemInfo(item))); end);
-- 3.3.5a's click binding: the key runs "CLICK <button>:<mouse button>", the command this client's
-- key run already clicks (LibKeyBound and LibActionButton bind a bar button through it).
define("SetBindingClick", function(key, buttonName, mouseButton)
	if type(key) ~= "string" or type(buttonName) ~= "string" then
		error('Usage: SetBindingClick("KEY", "buttonName"[, "mouseButton"])', 2);
	end
	return SetBinding(key, "CLICK " .. buttonName .. ":" .. (mouseButton or "LeftButton"));
end);
define("GetScalingQuestGreenRange", function() return GetQuestGreenRange and GetQuestGreenRange() or 8; end);
define("GameTooltip_SetTitle", function(tooltip, text) tooltip:SetText(text); end);
define("GameTooltip_AddErrorLine", function(tooltip, text) tooltip:AddLine(text, 1, .125, .125, true); end);
define("GetTexCoordsForRoleSmallCircle", function() return 0, 1, 0, 1; end);
define("HasTempShapeshiftActionBar", function() return false; end);
-- Not in this client yet; harmless defaults until it has them.
define("UnitIsFeignDeath", function() return false; end);
define("GetItemCount", function() return 0; end);
define("GetPlayerFacing", function() return 0; end);
define("UpdateAddOnMemoryUsage", function() end);
define("GetAddOnMemoryUsage", function() return 0; end);
define("GetMacroSpell", function() return nil; end);
define("GetPlayerInfoByGUID", function() return nil; end);
define("TaxiRequestEarlyLanding", function() end);
-- Came after 3.3.5a: nothing to report.
for _, name in ipairs({ "GetSpecializationInfoByID", "GetArenaOpponentSpec", "GetFlyoutSlotInfo",
	"GetCallPetSpellInfo", "GetGameMessageInfo", "UnitRealmRelationship", "GetUnitPowerBarInfo",
	"GetUnitPowerBarInfoByID", "GetUnitPowerBarStringsByID", "UnitPhaseReason", "UnitPvpClassification" }) do
	define(name, function() return nil; end);
end
define("GetNumArenaOpponentSpecs", function() return 0; end);
define("UnitPowerBarID", function() return 0; end);
define("GetUnitEmpowerHoldAtMaxTime", function() return 0; end);
define("GetUnitEmpowerStageDuration", function() return 0; end);
define("FlyoutHasSpell", function() return false; end);
define("UnitIsQuestBoss", function() return false; end);
-- Battle pets (5.x), asked by oUF's [level] tag.
define("UnitIsWildBattlePet", function() return false; end);
define("UnitIsBattlePetCompanion", function() return false; end);
define("UnitBattlePetLevel", function() return 0; end);
define("UnitHasIncomingResurrection", function() return false; end);
define("PlayVocalErrorSoundID", function() end);
define("GarrisonLandingPage_Toggle", function() end);
define("ActionButton_HideOverlayGlow", function() end);
C_IncomingSummon = C_IncomingSummon or { IncomingSummonStatus = function() return 0; end, HasIncomingSummon = function() return false; end };
C_LevelLink = C_LevelLink or { IsActionLocked = function() return false; end, IsSpellLocked = function() return false; end };
C_EquipmentSet = C_EquipmentSet or { PickupEquipmentSet = function() end, GetEquipmentSetInfo = function() return nil; end };
PartyUtil = PartyUtil or { GetPhasedReasonString = function() return nil; end };
-- AZC_SLOW: wall time per Ace addon/module initialize and enable, the slow ones (over 50 ms) kept.
AZC_SLOW = {};
do
	local hooked = false;
	local watcher = CreateFrame("Frame");
	watcher:RegisterEvent("ADDON_LOADED");
	watcher:SetScript("OnEvent", function()
		local AceAddon = LibStub and LibStub("AceAddon-3.0", true);
		if hooked or not AceAddon then return end
		hooked = true;
		for _, verb in ipairs({ "EnableAddon", "InitializeAddon" }) do
			local original = AceAddon[verb];
			AceAddon[verb] = function(self, addon, ...)
				local t0 = debugprofilestop();
				local r = original(self, addon, ...);
				local ms = debugprofilestop() - t0;
				if ms > 50 then
					local name = type(addon) == "table" and (addon.moduleName or addon.name) or tostring(addon);
					table.insert(AZC_SLOW, verb .. " " .. tostring(name) .. " " .. math.floor(ms) .. "ms");
				end
				return r;
			end;
		end
	end);
end
-- Global strings from after 3.3.5a.
define("INFO", "Info");

-- OnCooldownDone (6.0): 3.3.5a's cooldown frames fire no end event. A handler set for it runs
-- when the cooldown last given to SetCooldown runs out; a newer SetCooldown or a clear cancels it.
-- One due time per frame, walked only once the earliest is due: LibActionButton sets a button's
-- cooldown again on every cooldown event, and a timer for each piled up until it ran out.
do
	local ok, cd = pcall(CreateFrame, "Cooldown", nil, UIParent);
	if ok and cd then
		local C = getmetatable(cd).__index;
		local done = setmetatable({}, { __mode = "k" });
		-- frame -> the GetTime() its cooldown runs out, while a handler waits for it.
		local due = setmetatable({}, { __mode = "k" });
		local nextDue = math.huge;
		local ready = {};
		local driver = CreateFrame("Frame");
		driver:SetScript("OnUpdate", function()
			local now = GetTime();
			if now < nextDue then
				return;
			end
			nextDue = math.huge;
			local n = 0;
			for frame, at in pairs(due) do
				if now >= at then
					n = n + 1;
					ready[n] = frame;
				elseif at < nextDue then
					nextDue = at;
				end
			end
			for i = 1, n do
				local frame = ready[i];
				ready[i] = nil;
				-- an earlier handler may have set this one's cooldown anew, or cleared it
				local at = due[frame];
				if at and now >= at then
					due[frame] = nil;
					if done[frame] then
						local fine, err = pcall(done[frame], frame);
						if not fine then
							geterrorhandler()(err);
						end
					end
				end
			end
		end);
		local setScript, getScript, setCooldown = C.SetScript, C.GetScript, C.SetCooldown;
		C.SetScript = function(self, script, handler)
			if script == "OnCooldownDone" then
				done[self] = handler;
				return;
			end
			return setScript(self, script, handler);
		end;
		C.GetScript = function(self, script)
			if script == "OnCooldownDone" then
				return done[self];
			end
			return getScript(self, script);
		end;
		C.HookScript = function(self, script, hook)
			if script == "OnCooldownDone" then
				local old = done[self];
				done[self] = old and function(...) old(...); return hook(...); end or hook;
				return;
			end
			local old = getScript(self, script);
			setScript(self, script, old and function(...) old(...); return hook(...); end or hook);
		end;
		C.SetCooldown = function(self, start, duration, ...)
			local at = done[self] and start and duration and duration > 0 and start + duration or nil;
			due[self] = at;
			if at and at < nextDue then
				nextDue = at;
			end
			return setCooldown(self, start, duration, ...);
		end;
		cd:Hide();
	end
end

-- 3.3.5a's GetNetStats answers down, up and one latency; the modern client splits the latency into
-- home and world, fourth. The latency again as a fourth value; the stock UI reads the first three.
do
	local netStats = GetNetStats;
	if netStats and not AZC_NET_STATS then
		AZC_NET_STATS = true;
		GetNetStats = function()
			local down, up, latency, world = netStats();
			return down, up, latency, world or latency;
		end;
	end
end

-- The monk (ChrClasses 12, patch-{): the class tables the stock FrameXML reads by class token.
if RAID_CLASS_COLORS and not RAID_CLASS_COLORS.MONK then
	RAID_CLASS_COLORS.MONK = { r = 0.0, g = 1.0, b = 0.59, colorStr = "ff00ff96" };
end
if CLASS_ICON_TCOORDS and not CLASS_ICON_TCOORDS.MONK then
	-- Its tile in UI-Classes-Circles, beside the death knight's.
	CLASS_ICON_TCOORDS.MONK = { 0.5, 0.75, 0.5, 0.75 };
end

-- The demon hunter (ChrClasses 13, patch-}): the same tables.
if RAID_CLASS_COLORS and not RAID_CLASS_COLORS.DEMONHUNTER then
	RAID_CLASS_COLORS.DEMONHUNTER = { r = 0.64, g = 0.19, b = 0.79, colorStr = "ffa330c9" };
end
if CLASS_ICON_TCOORDS and not CLASS_ICON_TCOORDS.DEMONHUNTER then
	-- Its tile in UI-Classes-Circles, beside the monk's.
	CLASS_ICON_TCOORDS.DEMONHUNTER = { 0.75, 1.0, 0.5, 0.75 };
end
