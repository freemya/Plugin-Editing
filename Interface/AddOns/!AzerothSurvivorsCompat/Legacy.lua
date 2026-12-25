-- The 1.12 leftovers that 1.12 addons (Survivor UI, Survivor Plates: `## Interface: 11200`) still
-- speak, for this 3.3.5a client. They live in the addon that loads first ("!" sorts ahead of every
-- folder, and it waits on no other addon), so a 1.12 addon finds them in place whatever order the
-- client loads it in. When they came with AzerothSurvivorsAPI, a 1.12 addon loaded before it kept
-- the stock verbs: none of its handlers saw `arg1`, and each threw every frame.
--
-- Everything here is per addon: a 1.12 addon is one whose `## Interface` is below 20000, and only
-- code in such an addon's files gets the 1.12 shapes. Every other addon (ours, AzerothSurvivorsUI,
-- Ace3, the stock interface) sees the 3.3.5a API unchanged. With no 1.12 addon enabled for the
-- character they still pass through the wrappers: SetScript, HookScript and GetScript look at the
-- caller's stack once a call (each folder is asked by name when it first comes up), and UnitBuff
-- and UnitDebuff cost nothing until a 1.12 addon's code has run.
--
-- What a 1.12 addon gets:
-- - Script handlers with the 1.12 calling convention: 3.3.5a sets `this` and `event` around a
--   handler but no `arg1..arg9`; a handler a 1.12 addon sets (SetScript, HookScript) sees them.
--   A script a 1.12 addon reads back (GetScript) may be called with no arguments, as 1.12 did.
-- - The stock functions 3.3.5a gave a `self` (ChatFrame_OnEvent, FCF_FlashTab,
--   ActionButton_Update) called the 1.12 way, with none, and replaced by a 1.12 function.
-- - UnitBuff and UnitDebuff in their 1.12 shape (texture, count, debuffType).
-- - GetPlayerBuff and its siblings, CancelPlayerBuff and GameTooltip:SetPlayerBuff, over UnitAura.
-- - The frames that register 1.12's combat chat events (CHAT_MSG_SPELL_*, CHAT_MSG_COMBAT_*), kept
--   in AZS_API.CombatListeners for AzerothSurvivorsAPI's Shims.lua, which writes those events from
--   the combat log.
-- - ShowNameplates and its three siblings, over the nameplate CVars.
--
-- After Compat.lua in the .toc: its own SetScript and GetScript wrappers (OnCooldownDone) sit
-- under these, so a 1.12 addon's call meets these first and the stack still shows its file.

AZS_API = AZS_API or {};

local strfind, strlower, strmatch, gmatch = string.find, string.lower, string.match, string.gmatch;
local select, type, pcall = select, type, pcall;

-- ─── The nameplate verbs ─────────────────────────────────────────────────────────────────────────
-- 12340 has none: its plates are the CVars nameplateShowEnemies and nameplateShowFriends.

if not ShowNameplates then
	function ShowNameplates()
		SetCVar("nameplateShowEnemies", "1");
	end
end
if not HideNameplates then
	function HideNameplates()
		SetCVar("nameplateShowEnemies", "0");
	end
end
if not ShowFriendNameplates then
	function ShowFriendNameplates()
		SetCVar("nameplateShowFriends", "1");
	end
end
if not HideFriendNameplates then
	function HideFriendNameplates()
		SetCVar("nameplateShowFriends", "0");
	end
end

-- ─── Which addons are 1.12 ones ──────────────────────────────────────────────────────────────────

local LEGACY_BELOW = 20000;

-- Lower-cased folder name -> whether its `## Interface` is below 20000, asked by name the first
-- time a folder comes up.
local legacy = {};

local function IsLegacyFolder(folder)
	local key = strlower(folder);
	local known = legacy[key];
	if known == nil then
		local interface = tonumber(GetAddOnMetadata(folder, "Interface"));
		known = interface ~= nil and interface < LEGACY_BELOW;
		legacy[key] = known;
	end
	return known;
end

-- Whether `folder` (an addon's folder name) is a 1.12 addon.
function AZS_API.IsLegacyAddOn(folder)
	return type(folder) == "string" and folder ~= "" and IsLegacyFolder(folder);
end

-- Set once a 1.12 addon's code has run (a handler set from its file, or its ADDON_LOADED): until
-- then the per-call checks of the hot verbs (UnitBuff, UnitDebuff) cost nothing.
local legacySeen = false;

-- Whether the code that called the function this is asked from lives in a 1.12 addon's file: the
-- first stack frame that is neither the C side nor this file.
local function LegacyCaller()
	local stack = debugstack(2, 4, 0);
	if not stack then
		return false;
	end
	for line in gmatch(stack, "[^\n]+") do
		if not strfind(line, "^%[C%]") and not strfind(line, "^%(tail call%)")
			and not strfind(line, "AzerothSurvivorsCompat\\Legacy%.lua") then
			local folder = strmatch(line, "AddOns\\([^\\]+)\\");
			if folder ~= nil and IsLegacyFolder(folder) then
				legacySeen = true;
				return true;
			end
			return false;
		end
	end
	return false;
end
AZS_API.LegacyCaller = LegacyCaller;

-- LegacyCaller for the verbs every addon calls many times a frame.
local function HotLegacyCaller()
	return legacySeen and LegacyCaller();
end
AZS_API.HotLegacyCaller = HotLegacyCaller;

-- ─── Script handlers: the 1.12 convention ────────────────────────────────────────────────────────

-- A 1.12 handler -> its 3.3.5a wrapper, and back; weak, so a dropped handler goes.
local adapted = setmetatable({}, { __mode = "k" });
local original = setmetatable({}, { __mode = "k" });
-- A 3.3.5a script -> the function a 1.12 caller of GetScript gets.
local callable = setmetatable({}, { __mode = "k" });

-- `func` run with `arg1..arg9` set to the handler's arguments past `self` (past `event` for
-- OnEvent), each put back after, as the 1.12 client did around every handler.
local function Adapt(script, func)
	if type(func) ~= "function" or original[func] then
		return func;
	end
	local w = adapted[func];
	if w then
		return w;
	end
	if script == "OnEvent" then
		w = function(self, ev, ...)
			local s1, s2, s3, s4, s5, s6, s7, s8, s9 = arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9;
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = ...;
			local r1, r2 = func(self, ev, ...);
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = s1, s2, s3, s4, s5, s6, s7, s8, s9;
			return r1, r2;
		end;
	else
		w = function(self, ...)
			local s1, s2, s3, s4, s5, s6, s7, s8, s9 = arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9;
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = ...;
			local r1, r2 = func(self, ...);
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = s1, s2, s3, s4, s5, s6, s7, s8, s9;
			return r1, r2;
		end;
	end
	adapted[func] = w;
	original[w] = func;
	return w;
end

-- A script as a 1.12 caller wants it back: its own 1.12 function as it gave it, else the 3.3.5a
-- function made callable with no arguments (`this`, `event` and `arg1..arg9` stand in for them).
local function Callable(script, func)
	if type(func) ~= "function" then
		return func;
	end
	if original[func] then
		return original[func];
	end
	local c = callable[func];
	if c then
		return c;
	end
	if script == "OnEvent" then
		c = function(...)
			if select("#", ...) > 0 then
				return func(...);
			end
			return func(this, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9);
		end;
	else
		c = function(...)
			if select("#", ...) > 0 then
				return func(...);
			end
			return func(this, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9);
		end;
	end
	callable[func] = c;
	original[c] = func;
	return c;
end

-- The frame method tables: each kind's chain ends in the Frame table, which holds the script verbs.
-- Minimap too: Compat.lua gives its table a SetScript of its own, which a 1.12 addon's wheel
-- handler on the minimap reaches first.
local KINDS = { "Frame", "Button", "CheckButton", "StatusBar", "Slider", "EditBox", "ScrollFrame",
	"MessageFrame", "ScrollingMessageFrame", "SimpleHTML", "Model", "PlayerModel", "Cooldown",
	"GameTooltip", "ColorSelect", "Minimap" };

local function MethodTables()
	local seen, out = {}, {};
	for _, kind in ipairs(KINDS) do
		local ok, probe = pcall(CreateFrame, kind);
		local meta = ok and type(probe) == "table" and getmetatable(probe);
		-- A new frame is shown and an EditBox autoFocus: a probe left standing took every key.
		if meta then
			if probe.SetAutoFocus then probe:SetAutoFocus(false); end
			probe:Hide();
		end
		local t = meta and meta.__index;
		while type(t) == "table" and not seen[t] do
			seen[t] = true;
			if rawget(t, "SetScript") or rawget(t, "RegisterEvent") then
				table.insert(out, t);
			end
			local up = getmetatable(t);
			t = up and up.__index;
		end
	end
	return out;
end

-- ─── The frames that hear 1.12's combat chat events ──────────────────────────────────────────────
-- 3.3.5a writes the combat log as COMBAT_LOG_EVENT_UNFILTERED; a frame registering one of 1.12's
-- combat chat events registers nothing the client fires. The frames that do are kept here, from
-- the first addon on, and AzerothSurvivorsAPI's Shims.lua fires each such event to them from the
-- combat log, after its CombatText.lua has seen the hit.

local COMBAT_EVENTS = {
	CHAT_MSG_COMBAT_SELF_HITS = true, CHAT_MSG_COMBAT_SELF_MISSES = true,
	CHAT_MSG_COMBAT_PET_HITS = true, CHAT_MSG_COMBAT_PET_MISSES = true,
	CHAT_MSG_COMBAT_CREATURE_VS_SELF_HITS = true, CHAT_MSG_COMBAT_CREATURE_VS_SELF_MISSES = true,
	CHAT_MSG_COMBAT_HOSTILE_DEATH = true,
	CHAT_MSG_SPELL_SELF_DAMAGE = true, CHAT_MSG_SPELL_PET_DAMAGE = true,
	CHAT_MSG_SPELL_CREATURE_VS_SELF_DAMAGE = true, CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE = true,
	CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE = true, CHAT_MSG_SPELL_DAMAGESHIELDS_ON_SELF = true,
};

-- event -> list of frames, in registration order.
local listeners = {};
AZS_API.CombatListeners = listeners;

local function Listen(frame, ev, on)
	local list = listeners[ev];
	if not list then
		list = {};
		listeners[ev] = list;
	end
	for i = table.getn(list), 1, -1 do
		if list[i] == frame then
			if on then
				return;
			end
			table.remove(list, i);
		end
	end
	if on then
		table.insert(list, frame);
	end
end

-- ─── The verbs, wrapped ──────────────────────────────────────────────────────────────────────────

-- The GetScript before the wrap, for Shims.lua's firing: a frame's own handler as set, with no
-- look at the stack on every combat log line.
AZS_API.RawGetScript = CreateFrame("Frame").GetScript;

for _, t in ipairs(MethodTables()) do
	local stockSet, stockHook, stockGet = rawget(t, "SetScript"), rawget(t, "HookScript"), rawget(t, "GetScript");
	if stockSet then
		t.SetScript = function(self, script, func, ...)
			if func and LegacyCaller() then
				func = Adapt(script, func);
			end
			return stockSet(self, script, func, ...);
		end;
	end
	if stockHook then
		t.HookScript = function(self, script, func, ...)
			if func and LegacyCaller() then
				func = Adapt(script, func);
			end
			return stockHook(self, script, func, ...);
		end;
	end
	if stockGet then
		t.GetScript = function(self, script, ...)
			local func = stockGet(self, script, ...);
			if func and LegacyCaller() then
				return Callable(script, func);
			end
			return func;
		end;
	end
	local stockRegister, stockUnregister, stockUnregisterAll =
		rawget(t, "RegisterEvent"), rawget(t, "UnregisterEvent"), rawget(t, "UnregisterAllEvents");
	if stockRegister then
		t.RegisterEvent = function(self, ev, ...)
			if COMBAT_EVENTS[ev] then
				Listen(self, ev, true);
			end
			return stockRegister(self, ev, ...);
		end;
	end
	if stockUnregister then
		t.UnregisterEvent = function(self, ev, ...)
			if COMBAT_EVENTS[ev] then
				Listen(self, ev, false);
			end
			return stockUnregister(self, ev, ...);
		end;
	end
	if stockUnregisterAll then
		t.UnregisterAllEvents = function(self, ...)
			for ev in pairs(listeners) do
				Listen(self, ev, false);
			end
			return stockUnregisterAll(self, ...);
		end;
	end
end

-- ─── UnitBuff and UnitDebuff in their 1.12 shape ─────────────────────────────────────────────────
-- 1.12: UnitBuff(unit, index) -> texture, count; UnitDebuff(unit, index) -> texture, count,
-- debuffType. 3.3.5a leads with the name and rank.

local stockUnitBuff, stockUnitDebuff = UnitBuff, UnitDebuff;

if stockUnitBuff then
	UnitBuff = function(unit, index, ...)
		if HotLegacyCaller() then
			local _, _, icon, count = stockUnitBuff(unit, index);
			return icon, count;
		end
		return stockUnitBuff(unit, index, ...);
	end;
end
if stockUnitDebuff then
	UnitDebuff = function(unit, index, ...)
		if HotLegacyCaller() then
			local _, _, icon, count, debuffType = stockUnitDebuff(unit, index);
			return icon, count, debuffType;
		end
		return stockUnitDebuff(unit, index, ...);
	end;
end

-- ─── The 1.12 player aura verbs ──────────────────────────────────────────────────────────────────
-- 1.12 named the player's auras by an index of its own: GetPlayerBuff(slot, filter), slot from 0,
-- answers that index (-1 past the last aura) and whether the aura lasts until cancelled, and the
-- other verbs take the index. Here it is UnitAura's place under HELPFUL, from 0, or HARMFUL_FROM
-- plus the place under HARMFUL; a 3.3.5a unit carries far fewer of either.
-- shortcut: only HELPFUL and HARMFUL count in a filter (PASSIVE, CANCELABLE narrow nothing); add
-- them if a 1.12 addon needs them.

local UnitAura = UnitAura;
local HARMFUL_FROM = 1000;

-- The player's aura behind a 1.12 index: UnitAura's ten values.
local function PlayerAura(index)
	index = tonumber(index);
	if not index or index < 0 then
		return;
	end
	if index >= HARMFUL_FROM then
		return UnitAura("player", index - HARMFUL_FROM + 1, "HARMFUL");
	end
	return UnitAura("player", index + 1, "HELPFUL");
end

if UnitAura and not GetPlayerBuff then
	function GetPlayerBuff(slot, filter)
		slot = tonumber(slot);
		if not slot or slot < 0 then
			return -1, nil;
		end
		local harmful = type(filter) == "string" and strfind(filter, "HARMFUL") ~= nil;
		local name, _, _, _, _, duration = UnitAura("player", slot + 1, harmful and "HARMFUL" or "HELPFUL");
		if not name then
			return -1, nil;
		end
		return (harmful and HARMFUL_FROM or 0) + slot, (not duration or duration == 0) and 1 or nil;
	end
	function GetPlayerBuffTexture(index)
		local name, _, icon = PlayerAura(index);
		return name and icon or nil;
	end
	function GetPlayerBuffApplications(index)
		local name, _, _, count = PlayerAura(index);
		return name and (count or 0) or 0;
	end
	function GetPlayerBuffDispelType(index)
		local name, _, _, _, debuffType = PlayerAura(index);
		return name and debuffType or nil;
	end
	-- Seconds left, 0 for an aura that lasts until cancelled.
	function GetPlayerBuffTimeLeft(index)
		local name, _, _, _, _, _, expires = PlayerAura(index);
		if not name or not expires or expires == 0 then
			return 0;
		end
		return math.max(0, expires - GetTime());
	end
end
if CancelUnitBuff and not CancelPlayerBuff then
	-- A buff only: 1.12 cancelled no debuff either.
	function CancelPlayerBuff(index)
		index = tonumber(index);
		if index and index >= 0 and index < HARMFUL_FROM then
			CancelUnitBuff("player", index + 1, "HELPFUL");
		end
	end
end
do
	local meta = GameTooltip and getmetatable(GameTooltip);
	local tip = meta and meta.__index;
	if type(tip) == "table" and tip.SetUnitAura and not tip.SetPlayerBuff then
		tip.SetPlayerBuff = function(self, index)
			index = tonumber(index);
			if not index or index < 0 then
				return;
			end
			if index >= HARMFUL_FROM then
				return self:SetUnitAura("player", index - HARMFUL_FROM + 1, "HARMFUL");
			end
			return self:SetUnitAura("player", index + 1, "HELPFUL");
		end;
	end
end

-- ─── Stock functions 3.3.5a gave a `self` ────────────────────────────────────────────────────────
-- 1.12's took none and read `this` (and `event`, `arg1..` for an event handler). Each is replaced
-- by one that takes either call, so a 1.12 addon's wrapper calling the stock one bare still works;
-- once a 1.12 addon has put its own 1.12 function in the name, the stock callers' (self, ...) call
-- reaches it with `this` (and the event's globals) set.

local SELF_FUNCTIONS = {
	ChatFrame_OnEvent = "event",
	FCF_FlashTab = "self",
	ActionButton_Update = "self",
};

local dual = {};

-- `fn`, a 3.3.5a function in the name, made to take either call: the stock callers' (self, ...)
-- as it is, a 1.12 caller's bare one with `this` (and the event's globals) as the self.
local function Dual(name, shape, fn)
	local d;
	if shape == "event" then
		d = function(a, ...)
			if type(a) == "table" then
				return fn(a, ...);
			end
			-- 1.12: ChatFrame_OnEvent(event), the frame in `this`, the event's values in arg1..
			-- A 3.3.5a chat line reaches past arg9: arg11 is its line id, which the stock handler
			-- joins into the sender's link, so without it a player's line errors and never shows.
			return fn(this, a or event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12);
		end;
	else
		d = function(a, ...)
			if type(a) == "table" then
				return fn(a, ...);
			end
			return fn(this, ...);
		end;
	end
	dual[name] = d;
	_G[name] = d;
end

for name, shape in pairs(SELF_FUNCTIONS) do
	if type(_G[name]) == "function" then
		Dual(name, shape, _G[name]);
	end
end

-- `theirs`, a 1.12 addon's function in the name, reached by the stock callers' (self, ...) call
-- with `this` (and the event's globals) set.
local function Adopt(name, shape, theirs)
	local w;
	if shape == "event" then
		w = function(a, ev, ...)
			if type(a) ~= "table" then
				return theirs(a, ev, ...);
			end
			-- arg10..arg12 too: a chat line's line id (arg11) has to reach the stock handler the
			-- 1.12 function calls on (Dual above).
			local t, e = this, event;
			local s1, s2, s3, s4, s5, s6, s7, s8, s9 = arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9;
			local s10, s11, s12 = arg10, arg11, arg12;
			this, event = a, ev;
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12 = ...;
			local r1, r2 = theirs(ev);
			this, event = t, e;
			arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9 = s1, s2, s3, s4, s5, s6, s7, s8, s9;
			arg10, arg11, arg12 = s10, s11, s12;
			return r1, r2;
		end;
	else
		w = function(a, ...)
			if type(a) ~= "table" then
				return theirs(a, ...);
			end
			local t = this;
			this = a;
			local r1, r2 = theirs(a, ...);
			this = t;
			return r1, r2;
		end;
	end
	original[w] = theirs;
	dual[name] = w;
	_G[name] = w;
end

-- A name an addon replaced since the last look takes both calls again: as a 1.12 function once a
-- 1.12 addon has loaded (`legacyHand`), else as a 3.3.5a one. Every addon loads after this one, so
-- a 3.3.5a addon's replacement (a chat addon's ChatFrame_OnEvent) comes through here too; which
-- hand made one is not told, so after the first 1.12 addon a replacement counts as 1.12, which
-- is what only those make of these names.
local function AdoptReplaced(legacyHand)
	for name, shape in pairs(SELF_FUNCTIONS) do
		local now = _G[name];
		if dual[name] and type(now) == "function" and now ~= dual[name] and not original[now] then
			if legacyHand then
				Adopt(name, shape, now);
			else
				Dual(name, shape, now);
			end
		end
	end
end

-- After each addon loads, and as the world is entered (a replacement made in a setup function).
local loads = CreateFrame("Frame");
loads:RegisterEvent("ADDON_LOADED");
loads:RegisterEvent("PLAYER_LOGIN");
loads:RegisterEvent("PLAYER_ENTERING_WORLD");
loads:SetScript("OnEvent", function(self, ev, name)
	if ev == "ADDON_LOADED" and AZS_API.IsLegacyAddOn(name) then
		legacySeen = true;
	end
	AdoptReplaced(legacySeen);
	-- and once more a moment later: the world's other handlers run after this one
	if ev == "PLAYER_ENTERING_WORLD" then
		self.wait = 1;
	end
end);
loads:SetScript("OnUpdate", function(self, elapsed)
	if self.wait then
		self.wait = self.wait - elapsed;
		if self.wait <= 0 then
			self.wait = nil;
			AdoptReplaced(legacySeen);
		end
	end
end);
