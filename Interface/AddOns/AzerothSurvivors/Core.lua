-- Azeroth Survivors' in-game core, loaded first: the AZS namespace, the one CHAT_MSG_ADDON frame
-- that routes the server's addon lines to the handlers each feature file registers, the field
-- parsers of the server's grammar ("k=v;k=v", lists "a,b;a,b") and the command line (AZSCMD).
--
-- AZS.On(prefix, fn): fn(msg, prefix, channel, sender) runs for every line of that prefix. A
-- prefix may have several handlers (AZSEND closes the cards, the end screen, the dash button…);
-- they run in the order they were registered, which is the .toc's load order, as the frames of
-- each file got the event before. One handler's error goes to the error handler and the others
-- still run, as each file's own frame did.
-- AZS.OnAcct(kind, fn): fn(msg) for the AZSACCT lines of one kind, the text before the first ";"
-- ("friends;…", "voice;…").

AZS = AZS or {};

-- The same tooltip-style frame around loot and the killing blow. `solid` grounds it in an opaque
-- fill instead of the tooltip's see-through one, for a window over the busy world (AddonList.lua).
function AZS.CardBackdrop(t, solid)
	local hasAzerite = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
	local border = hasAzerite and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip"
		or "Interface\\Tooltips\\UI-Tooltip-Border";
	local ground = solid and "Interface\\Buttons\\WHITE8X8" or "Interface\\Tooltips\\UI-Tooltip-Background";
	local backdrop = CreateFrame("Frame", nil, t);
	backdrop:SetFrameLevel(t:GetFrameLevel());
	if hasAzerite then
		backdrop:SetPoint("TOPLEFT", t, "TOPLEFT", -10, 18);
		backdrop:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 10, -18);
		backdrop:SetBackdrop({
			bgFile = ground,
			edgeFile = border, edgeSize = 32, tile = true,
			insets = { left = 8, right = 8, top = 16, bottom = 16 },
		});
		backdrop:SetBackdropBorderColor(0.47, 0.47, 0.47, 1);
	else
		backdrop:SetPoint("TOPLEFT", t, "TOPLEFT", -6, 6);
		backdrop:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 6, -6);
		backdrop:SetBackdrop({
			bgFile = ground,
			edgeFile = border, edgeSize = 16, tile = true,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		});
		backdrop:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
	end
	backdrop:SetBackdropColor(0.05, 0.05, 0.05, 0.95);

	return backdrop;
end

local handlers = {};
local acct = {};

-- The line being routed, for Call: xpcall in Lua 5.1 passes no arguments.
local cFn, cMsg, cPrefix, cChannel, cSender;

local function Call()
	return cFn(cMsg, cPrefix, cChannel, cSender);
end

-- geterrorhandler is asked each time: an error addon may set its own after this file loaded.
local function OnError(err)
	return geterrorhandler()(err);
end

local function Route(prefix, msg, channel, sender)
	local list = handlers[prefix];
	if not list then
		return;
	end
	-- kept and put back, so a handler that makes another line route at once does not lose this one
	local fn, m, p, c, s = cFn, cMsg, cPrefix, cChannel, cSender;
	cMsg, cPrefix, cChannel, cSender = msg, prefix, channel, sender;
	for i = 1, table.getn(list) do
		cFn = list[i];
		xpcall(Call, OnError);
	end
	cFn, cMsg, cPrefix, cChannel, cSender = fn, m, p, c, s;
end

function AZS.On(prefix, fn)
	local list = handlers[prefix];
	if not list then
		list = {};
		handlers[prefix] = list;
	end
	table.insert(list, fn);
end

local function RouteAcct(msg)
	local kind = msg and string.match(msg, "^([^;]+);");
	local list = kind and acct[kind];
	if not list then
		return;
	end
	for i = 1, table.getn(list) do
		list[i](msg);
	end
end

function AZS.OnAcct(kind, fn)
	local list = acct[kind];
	if not list then
		list = {};
		acct[kind] = list;
	end
	table.insert(list, fn);
	if not acct.routed then
		acct.routed = true;
		AZS.On("AZSACCT", RouteAcct);
	end
end

-- The line protocol this interface reads: survivors-server's proto/lines.rs PROTO, the glue's
-- AZS_GLUE_PROTO (SurvivorsWings.lua). The handshake: "hello proto=<n> world" as the hero enters
-- the world, answered with AZSHELLO "proto=<n>;build=<version>". Another protocol shows one line
-- and the run plays on; a server that does not answer (an older one) counts as proto 0.
AZS.PROTO = 1;

-- string.format("%d", n) casts to a C long, 32 bits on Windows: an amount past 2^31 wraps. Hit
-- points run past it in endless play (the server keeps them to 2^53 and beyond), so a format that
-- takes health or damage goes through here: every %d becomes %.0f, which a double holds whole.
function AZS.Fmt(fmt, ...)
	return string.format((fmt:gsub("%%d", "%%.0f")), ...);
end

-- A figure in at most six characters, three significant digits: 8.57B, 32.1T, 124M, 9999 as it is.
-- The tiers run to decillions: a hit point stops at quintillions (64 bits), but the meter's rows add
-- hits up and are 128 bits on the server, so a long endless run can go past 2^64 (18.4 Qi). Windows
-- that want the exact amount show it in a tooltip.
local SHORT_TIERS = { { 1e33, "Dc" }, { 1e30, "No" }, { 1e27, "Oc" }, { 1e24, "Sp" }, { 1e21, "Sx" },
	{ 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } };
function AZS.Short(n)
	n = tonumber(n) or 0;
	if n < 10000 then
		return string.format("%d", n);
	end
	for i = 1, table.getn(SHORT_TIERS) do
		-- A hair under the tier counts as in it, so 999.7k reads 1.00M and not 1000k.
		if n >= SHORT_TIERS[i][1] * 0.9995 then
			local v = n / SHORT_TIERS[i][1];
			return string.format(v < 9.995 and "%.2f%s" or v < 99.95 and "%.1f%s" or "%.0f%s", v, SHORT_TIERS[i][2]);
		end
	end
end

-- The native formatter also checks the exact decimal string. Keep the same cap on older clients.
local function combatDigits(amount)
	if type(amount) == "string" then
		return string.match(amount, "^%s*([+-]?)0*(%d+)%s*$");
	end
end

local function combatInteger(amount)
	local sign, digits = combatDigits(amount);
	if digits then
		return (sign == "-" and digits ~= "0" and "-" or "") .. digits;
	end
	local value = tonumber(amount) or 0;
	return AZS.Fmt("%.0f", value < 0 and math.ceil(value) or math.floor(value));
end

function AZS.CombatAmount(amount, exact)
	if AZS_FormatCombatAmount then
		return AZS_FormatCombatAmount(amount, AZS_LOCALE or GetLocale(), exact) or "–";
	end
	if type(amount) == "number" and amount % 1 ~= 0 then
		return tostring(amount);
	end
	return AZS.Short(amount);
end

function AZS.CombatPair(left, right)
	if AZS_FormatCombatPair then
		local first, second = AZS_FormatCombatPair(left, right, AZS_LOCALE or GetLocale());
		if first and second then
			return first .. " / " .. second;
		end
		return "–";
	end
	return combatInteger(left) .. " / " .. combatInteger(right);
end

local incomingDamageText = {
	DAMAGE = true, DAMAGE_CRIT = true, SPELL_DAMAGE = true, SPELL_DAMAGE_CRIT = true,
	BLOCK = true, SPELL_BLOCK = true, ABSORB = true, SPELL_ABSORB = true,
	RESIST = true, SPELL_RESIST = true, DAMAGE_SHIELD = true, SPLIT_DAMAGE = true,
};

-- Format the stock scrolling text after it chooses the message and its animation.
-- Other listeners still receive the original numeric COMBAT_TEXT_UPDATE arguments.
local function FormatIncomingCombatText()
	local onEvent = CombatText and CombatText:GetScript("OnEvent");
	local addMessage = CombatText_AddMessage;
	if not onEvent or not addMessage then return false; end
	local rawDamage;
	CombatText_AddMessage = function(message, ...)
		if rawDamage and type(message) == "string" then
			local prefix = "-" .. rawDamage;
			if message:sub(1, #prefix) == prefix then
				local trailer = message:sub(#prefix + 1):gsub("%d+", AZS.CombatAmount);
				message = "-" .. AZS.CombatAmount(rawDamage) .. trailer;
			end
		end
		return addMessage(message, ...);
	end
	CombatText:SetScript("OnEvent", function(self, event, ...)
		local kind, amount = ...;
		if event ~= "COMBAT_TEXT_UPDATE" or not incomingDamageText[kind] or amount == nil then
			return onEvent(self, event, ...);
		end
		local previous = rawDamage;
		rawDamage = amount;
		local ok, err = pcall(onEvent, self, event, ...);
		rawDamage = previous;
		if not ok then error(err, 0); end
	end);
	return true;
end

local helloWarned = false;

local function OnHello(msg)
	local proto = tonumber(string.match(msg or "", "proto=(%d+)")) or 0;
	local build = string.match(msg or "", "build=([^;]*)") or "?";
	AZS.ServerProto, AZS.ServerBuild = proto, build;
	if proto == AZS.PROTO or helloWarned then
		return;
	end
	helloWarned = true;
	local L = AZS_L or {};
	local text = L["Your interface (protocol %d) does not match the server (protocol %d, build %s). Update the game."]
		or "Your interface (protocol %d) does not match the server (protocol %d, build %s). Update the game.";
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("|cffff5040" .. string.format(text, AZS.PROTO, proto, build) .. "|r");
	end
end

local router = CreateFrame("Frame", "AZSAddonRouter");
router:RegisterEvent("CHAT_MSG_ADDON");
router:RegisterEvent("PLAYER_ENTERING_WORLD");
if AZS_FormatCombatAmount and not FormatIncomingCombatText() then
	router:RegisterEvent("ADDON_LOADED");
end
router:SetScript("OnEvent", function(self, event, prefix, msg, channel, sender)
	if event == "ADDON_LOADED" then
		if prefix == "Blizzard_CombatText" and FormatIncomingCombatText() then
			self:UnregisterEvent("ADDON_LOADED");
		end
		return;
	end
	if event == "PLAYER_ENTERING_WORLD" then
		SendAddonMessage("AZSCMD", "hello proto=" .. AZS.PROTO .. " world", "PARTY");
		return;
	end
	Route(prefix, msg, channel, sender);
end);
AZS.On("AZSHELLO", OnHello);

-- A line's fields: "k=v;k=v" to { k = v }, a number where the value reads as one.
function AZS.ParseKV(msg, rawFields)
	local t = {};
	for k, v in string.gmatch(msg, "(%w+)=([^;]*)") do
		t[k] = tonumber(v) or v;
		if rawFields and rawFields[k] then
			t[rawFields[k]] = v;
		end
	end
	return t;
end

-- A list line: rows split by ";", each row's values split by "," and named by `names` in order.
function AZS.ParseList(msg, names, rawFields)
	local list = {};
	for entry in string.gmatch(msg, "[^;]+") do
		local row, i = {}, 1;
		for v in string.gmatch(entry .. ",", "([^,]*),") do
			if not names[i] then
				break;
			end
			row[names[i]] = tonumber(v) or v;
			if rawFields and rawFields[names[i]] then
				row[rawFields[names[i]]] = v;
			end
			i = i + 1;
		end
		table.insert(list, row);
	end
	return list;
end

-- A command to the server: the AZSCMD line it reads (server.rs `handle`).
function AZS.SendCommand(command)
	SendAddonMessage("AZSCMD", command, "PARTY");
end

-- m:ss of a number of seconds, never below 0:00.
function AZS.Clock(seconds)
	seconds = math.max(0, math.floor(seconds or 0));
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60);
end

-- The motion curves of the cards and the end screen, on u in 0..1.
function AZS.Clamp(u)
	if u < 0 then
		return 0;
	elseif u > 1 then
		return 1;
	end
	return u;
end

function AZS.OutCubic(u)
	u = 1 - u;
	return 1 - u * u * u;
end

-- overshoots a little past 1 before it settles
function AZS.OutBack(u)
	local c = 1.70158;
	u = u - 1;
	return 1 + (c + 1) * u * u * u + c * u * u;
end

-- The names the other files and AzerothSurvivorsUI read.
AZS_Fields = AZS.ParseKV;
AZS_List = AZS.ParseList;
AZS_SendCommand = AZS.SendCommand;
