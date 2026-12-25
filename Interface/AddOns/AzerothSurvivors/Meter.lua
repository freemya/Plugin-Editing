-- Azeroth Survivors' "Damage Meter" window, off the server's AZSMETER (the run's damage), AZSBOSSDMG
-- (the last boss fight's), AZSHEAL (the run's healing) and AZSMETERAMP (what each "takes more damage"
-- effect and hit buff added to the hits, part of the damage rows) lines: name,dmg,dps,share,proc with
-- the 3.3.5a spell id and an optional icon spell id after them. One bar per source with its icon,
-- amount, rate and share; tabs for
-- damage, boss, healing and amplifiers; "Reset" counts from now; the window is dragged by its title.

-- The rows in view; the mouse wheel scrolls through the rest.
local ROWS = 6;
local ROW_H = 18;
local WIDTH = 300;
-- The whole window a little smaller than the rest of the HUD, on top of the HUD scale.
local SIZE = 0.85;

-- AzerothSurvivorsUI's look, beside its unit frames and minimap: its tooltip border and progress bar
-- (Assets\), its outlined Friz fonts (FontStyles.xml) and its colours (Core\Common\Colors.lua).
-- Without AzerothSurvivorsUI the stock textures and fonts stand in.
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BORDER = HAS_AZERITE and (AZERITE .. "border-tooltip") or "Interface\\Tooltips\\UI-Tooltip-Border";
-- The spell bars: a flat fill that starts flush at the left edge. AzerothSurvivorsUI's nameplate
-- bar fades in at its ends, so a stretched fill looked as if it started later than its row.
local BAR = "Interface\\TargetingFrame\\UI-StatusBar";
-- The row fill is the boss bar's (AzerothSurvivorsUI's hp_boss_bar) where that addon is there;
-- the fill shows the left share of it, as a status bar would.
local FILL = HAS_AZERITE and (AZERITE .. "hp_boss_bar") or BAR;
-- Where the rows start: a little in from the frame's edge.
local ROW_X = 10;
-- A row's bar width: the meter less the scroll bar room (7), the icon inset, the icon and its gap (6).
local BAR_W = WIDTH - 7 - ROW_X - ROW_H - 6;
-- The figure columns' right edges, in from the bar's right edge, and where the name stops:
-- share (4 chars), rate and amount (6), each with a gap.
local COL_SHARE, COL_RATE, COL_AMOUNT, COL_NAME = 4, 38, 94, 144;
local COLOR = {
	normal = { 229 / 255, 178 / 255, 38 / 255 },
	title = { 255 / 255, 234 / 255, 137 / 255 },
	offwhite = { 196 / 255, 196 / 255, 196 / 255 },
	gray = { 128 / 255, 128 / 255, 128 / 255 },
	health = { 245 / 255, 0 / 255, 45 / 255 },
	cast = { 70 / 255, 255 / 255, 131 / 255 },
};

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end
local L = AZS_L;
local FIELDS = { "name", "dmg", "dps", "share", "proc", "spell", "iconSpell" };
local GROUP_FIELDS = { "name", "dmg", "dps", "share", "proc", "spell", "class", "iconSpell" };
-- How far back "now" looks, in run seconds.
local RECENT = 5;

local TABS = {
	{ key = "damage", label = L["Damage"], title = L["Damage Done"], empty = L["No damage yet."], rate = L["dps"] },
	{ key = "boss", label = L["Boss"], title = L["Boss Damage"], empty = L["No boss fought yet."], rate = L["dps"] },
	{ key = "heal", label = L["Healing"], title = L["Healing Done"], empty = L["No healing yet."], rate = L["hps"] },
	-- Each row's share is of the whole damage: its amount is inside the Damage tab's rows already.
	{ key = "amp", label = L["Amplified"], title = L["Damage Amplified"], empty = L["No amplifier yet."], rate = L["dps"],
		tip = { L["Amplified"], L["What your effects that make enemies take more damage, and your hit buffs, added to your hits. It is part of the Damage tab's rows, not added to them."] } },
};
local TAB_BY_KEY = {};
for i = 1, table.getn(TABS) do
	TAB_BY_KEY[TABS[i].key] = TABS[i];
end
-- The group meters are the same three, keyed with a leading "g".
local PREFIX = { AZSMETER = "damage", AZSBOSSDMG = "boss", AZSHEAL = "heal", AZSMETERAMP = "amp",
	AZSGROUP = "gdamage", AZSGROUPBOSS = "gboss", AZSGROUPHEAL = "gheal" };

-- The rows the server sent, the amounts at the last Reset by name, and when it was pressed.
local data = { damage = {}, boss = {}, heal = {}, amp = {}, gdamage = {}, gboss = {}, gheal = {} };
local watchGuid, watchTime, watchMessage;

local function IsLifesteal(entry)
	return entry.spell == 0 and entry.name == "Lifesteal";
end

local function RowIcon(entry, tab)
	local source = entry.spells and entry.spells[1] or entry;
	if IsLifesteal(source) then
		return "Interface\\Icons\\Spell_Shadow_LifeDrain02";
	end
	local _, _, icon = GetSpellInfo(source.iconSpell or source.spell or 0);
	if icon and icon ~= "" and string.lower(icon) ~= "interface\\icons\\inv_misc_questionmark" then
		return icon;
	end
	return tab == "heal" and "Interface\\Icons\\Spell_Holy_Heal" or "Interface\\Icons\\Ability_Warrior_Cleave";
end

function AZS.GetLifestealHealing()
	for _, entry in ipairs(data.heal) do
		if IsLifesteal(entry) then
			return entry.amount;
		end
	end
	return 0;
end
local base = { damage = {}, heal = {}, amp = {}, gdamage = {}, gheal = {} };
local baseTime = 0;
-- The run's damage total over the last seconds, { t, total } each, for "now".
local samples = {};

local CombatAmount = AZS.CombatAmount;
local AbbreviateNumber = AzerothSurvivorsUI and AzerothSurvivorsUI.API.AbbreviateNumber or AZS.Short;

local function CompactAmount(amount)
	local text = AbbreviateNumber(amount);
	-- The UI abbreviation can still be long at high values, such as 10000000t.
	if #text > 7 then
		return AZS.Short(amount);
	end
	return text ~= "" and text or CombatAmount(amount);
end

local function CombatRate(rate, raw, format)
	-- Keep exact integer rates from the server for the tooltip.
	if not raw or not raw:match("^%d+$") then
		local whole = math.floor(rate);
		raw = rate - whole >= 0.5 and whole + 1 or whole;
	end
	return (format or CombatAmount)(raw);
end

local function Total(list)
	local sum = 0;
	for i = 1, table.getn(list) do
		sum = sum + (list[i].dmg or 0);
	end
	return sum;
end

-- The group meters' rows come as "Hero: Spell"; one bar a hero instead, the spells kept for the
-- tooltip and the hero's biggest spell for the icon.
local function PerHero(list)
	local by, out = {}, {};
	for i = 1, table.getn(list) do
		local r = list[i];
		local at = string.find(r.name, ": ", 1, true);
		local who = at and string.sub(r.name, 1, at - 1) or r.name;
		local spellName = at and string.sub(r.name, at + 2) or "";
		local e = by[who];
		if not e then
			e = { name = who, amount = 0, rate = 0, class = r.class, spells = {} };
			by[who] = e;
			table.insert(out, e);
		end
		e.amount = e.amount + r.amount;
		e.rate = e.rate + r.rate;
		table.insert(e.spells, { name = spellName, spell = r.spell, iconSpell = r.iconSpell, amount = r.amount, rawAmount = r.rawAmount });
	end
	for i = 1, table.getn(out) do
		local e = out[i];
		table.sort(e.spells, function(a, b) return a.amount > b.amount; end);
		e.spell = e.spells[1].spell;
	end
	return out;
end

-- The bars to show for `key`: since Reset for the run's tabs, the server's own for the boss.
local function Rows(key)
	local now = key == "watch" and watchTime or AZS_GetRunTime() or 0;
	local list = data[key];
	local out = {};
	local seconds = math.max(1, now - (key == "watch" and 0 or baseTime));
	for i = 1, table.getn(list) do
		local r = list[i];
		local amount, rate = r.dmg or 0, r.dps or 0;
		local rawAmount, rawRate = r.rawAmount, r.rawRate;
		if base[key] then
			amount = amount - (base[key][r.name] or 0);
			rate = amount / seconds;
			rawAmount, rawRate = nil, nil;
		end
		if amount > 0 then
			table.insert(out, { name = r.name, spell = r.spell, iconSpell = r.iconSpell, amount = amount, rate = rate, rawAmount = rawAmount, rawRate = rawRate, class = r.class });
		end
	end
	if string.sub(key, 1, 1) == "g" then
		out = PerHero(out);
	end
	table.sort(out, function(a, b)
		if a.amount ~= b.amount then
			return a.amount > b.amount;
		end
		return tostring(a.name) < tostring(b.name);
	end);
	local sum = 0;
	for i = 1, table.getn(out) do
		sum = sum + out[i].amount;
	end
	return out, sum, seconds;
end

-- The boss of the last boss fight: one up, else the last one slain.
local function BossName()
	local last;
	for i = 1, table.getn(AZS_SCHEDULE) do
		local b = AZS_SCHEDULE[i];
		if b.state == "up" then
			return b.name;
		elseif b.state == "dead" then
			last = b.name;
		end
	end
	return last;
end

local function RecentRate()
	local n = table.getn(samples);
	if n < 2 then
		return nil;
	end
	local last, first = samples[n], samples[1];
	if last.t - first.t < 1 then
		return nil;
	end
	return (last.total - first.total) / (last.t - first.t);
end

-- ─── The window ──────────────────────────────────────────────────────────────────────────────────

local meter = CreateFrame("Frame", "AZSMeterFrame", UIParent);
-- Under the level-up cards (Cards.lua, DIALOG): they stand whole over the meter.
meter:SetFrameStrata("MEDIUM");
-- The header above the rows and the footer below them.
local HEAD, FOOT = 24, 16;
-- How far the list is scrolled, in rows.
local offset = 0;
-- How far the tracker over the meter asked it down, so the two stay under the unit frames up top
-- (Tracker.lua, AZS_LowerMeter); in the meter's own units.
local drop = 0;

-- Right above AzerothSurvivorsUI's minimap (bottom right), clear of its zone name, else at the right edge.
local function DefaultPoint()
	meter:ClearAllPoints();
	if HAS_AZERITE and Minimap then
		meter:SetPoint("BOTTOMRIGHT", Minimap, "TOPRIGHT", -10, math.max(20, 70 - drop));
	else
		meter:SetPoint("RIGHT", UIParent, "RIGHT", -34, 40);
	end
end

meter:SetWidth(WIDTH);
meter:SetHeight(HEAD + ROWS * (ROW_H + 3) + FOOT);
DefaultPoint();
meter:SetMovable(true);
meter:SetClampedToScreen(true);

-- AzerothSurvivorsUI's tooltip backdrop (Layouts\Data\Tooltips.lua): its border art sits outside the
-- content by 10 a side and 18 above and below.
local backdrop = CreateFrame("Frame", nil, meter);
-- The window holds the tabs and rows: the title, Solo/Group and Reset stand above it.
backdrop:SetPoint("TOPLEFT", meter, "TOPLEFT", -10, 18);
backdrop:SetPoint("BOTTOMRIGHT", meter, "BOTTOMRIGHT", 10, -18);
backdrop:SetFrameLevel(meter:GetFrameLevel());
if HAS_AZERITE then
	backdrop:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = BORDER, edgeSize = 32, tile = true,
		insets = { left = 8, right = 8, top = 16, bottom = 16 },
	});
	-- The minimap's ring colour (AzerothSurvivorsUI's Colors.ui), not darker.
	backdrop:SetBackdropBorderColor(192 / 255, 192 / 255, 192 / 255, 1);
else
	backdrop:SetPoint("TOPLEFT", meter, "TOPLEFT", -6, 6);
	backdrop:SetPoint("BOTTOMRIGHT", meter, "BOTTOMRIGHT", 6, -6);
	backdrop:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = BORDER, edgeSize = 16, tile = true,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	});
	backdrop:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
end
-- A dark stone grey under the rows, a shade lighter than a tooltip's black.
backdrop:SetBackdropColor(0.09, 0.09, 0.1, 0.9);
meter:SetClampRectInsets(-10, 10, 35, -18);
meter:EnableMouse(true);
meter:RegisterForDrag("LeftButton");
meter:Hide();

meter:SetScript("OnDragStart", function(self)
	self:StartMoving();
end);
meter:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing();
	local point, _, relPoint, x, y = self:GetPoint(1);
	AZS_SETTINGS = AZS_SETTINGS or {};
	AZS_SETTINGS.meterPoint = { point, relPoint, x, y };
end);

local title = meter:CreateFontString(nil, "OVERLAY");
Font(title, 13, GameFontNormal);
title:SetPoint("BOTTOMLEFT", meter, "TOPLEFT", 2, 13);
title:SetPoint("RIGHT", meter, "RIGHT", -50, 0);
title:SetWordWrap(false);
title:SetJustifyH("LEFT");
title:SetTextColor(unpack(COLOR.title));

-- A text button the AzerothSurvivorsUI way: no art, the text lights up under the mouse.
local function TextButton(name, size)
	local b = CreateFrame("Button", name, meter);
	b.text = b:CreateFontString(nil, "OVERLAY");
	Font(b.text, size, GameFontHighlightSmall);
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0);
	b:SetScript("OnEnter", function(self)
		self.hover = true;
		self.text:SetTextColor(unpack(COLOR.title));
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP");
			GameTooltip:SetText(self.tip[1], unpack(COLOR.title));
			GameTooltip:AddLine(self.tip[2], COLOR.offwhite[1], COLOR.offwhite[2], COLOR.offwhite[3], 1);
			GameTooltip:Show();
		end
	end);
	b:SetScript("OnLeave", function(self)
		self.hover = nil;
		self.text:SetTextColor(unpack(self.color or COLOR.offwhite));
		GameTooltip:Hide();
	end);
	return b;
end

local reset = TextButton("AZSMeterReset", 11);
reset:SetWidth(44);
reset:SetHeight(16);
reset:SetPoint("BOTTOMRIGHT", meter, "TOPRIGHT", 0, 13);
reset.text:SetText(L["Reset"]);
reset.text:SetTextColor(unpack(COLOR.gray));
reset.color = COLOR.gray;
reset.tip = { L["Reset"], L["Counts damage and healing from now on."] };

local Refresh;

-- Solo / Group, left of Reset, in a co-op run: the hero's own spells, or every hero's.
local scopeButtons = {};
for i, scope in ipairs({ { key = "group", label = "Group" }, { key = "solo", label = "Solo" } }) do
	local b = TextButton("AZSMeterScope" .. scope.label, 11);
	b:SetWidth(44);
	b:SetHeight(16);
	b:SetPoint("BOTTOMRIGHT", meter, "TOPRIGHT", -48 - (i - 1) * 46, 13);
	b.text:SetText(L[scope.label]);
	b.key = scope.key;
	b.tip = scope.key == "group" and { L["Group"], L["Every hero's spells, in their class colours."] }
		or { L["Solo"], L["Your own spells."] };
	b:SetScript("OnClick", function()
		AZS_SETTINGS = AZS_SETTINGS or {};
		AZS_SETTINGS.meterScope = b.key;
		offset = 0;
		Refresh();
	end);
	scopeButtons[i] = b;
end

-- Lays the shown header buttons out right to left, each as wide as its text,
-- and ends the title left of them, so long translations never overlap.
local function LayoutHeader()
	local x = 0;
	local function Place(b)
		if not b:IsShown() then
			return;
		end
		local w = math.ceil(b.text:GetStringWidth()) + 4;
		b:SetWidth(w);
		b:ClearAllPoints();
		b:SetPoint("BOTTOMRIGHT", meter, "TOPRIGHT", -x, 13);
		x = x + w + 6;
	end
	Place(reset);
	for i = 1, table.getn(scopeButtons) do
		Place(scopeButtons[i]);
	end
	title:SetPoint("RIGHT", meter, "RIGHT", -x, 0);
end

local tabButtons = {};
local rows = {};
local footer = meter:CreateFontString(nil, "OVERLAY");
Font(footer, 12, GameFontHighlightSmall);
footer:SetPoint("BOTTOMLEFT", meter, "BOTTOMLEFT", 2, 0);
footer:SetPoint("BOTTOMRIGHT", meter, "BOTTOMRIGHT", -2, 0);
footer:SetJustifyH("LEFT");
footer:SetTextColor(unpack(COLOR.offwhite));
local emptyText = meter:CreateFontString(nil, "OVERLAY");
Font(emptyText, 13, GameFontDisable);
emptyText:SetPoint("TOP", meter, "TOP", 0, -HEAD - 3);
emptyText:SetTextColor(unpack(COLOR.gray));

local function CurrentTab()
	if watchGuid then return TABS[1]; end
	local key = AZS_SETTINGS and AZS_SETTINGS.meterTab;
	return TAB_BY_KEY[key] or TABS[1];
end

-- Whether the run has a group (co-op): the Solo/Group switch shows only then.
local function HasGroup()
	return not watchGuid and (table.getn(data.gdamage) > 0 or table.getn(data.gheal) > 0);
end

-- "group" when chosen and the run has one, else "solo".
local function CurrentScope()
	if AZS_SETTINGS and AZS_SETTINGS.meterScope == "group" and HasGroup() then
		return "group";
	end
	return "solo";
end

-- The data the tab shows in the scope: the hero's own, or the group's.
local function DataKey(tab)
	if watchGuid then return "watch"; end
	-- The amplifiers are the hero's own alone: no group list.
	if tab.key == "amp" then return "amp"; end
	return CurrentScope() == "group" and ("g" .. tab.key) or tab.key;
end

-- AzerothSurvivorsUI's class colours (Colors.class), its health red for the boss and cast green for heals.
local CLASS_COLOR = {
	DEATHKNIGHT = { 176 / 255, 31 / 255, 79 / 255 },
	MONK = { 0 / 255, 255 / 255, 150 / 255 },
	DEMONHUNTER = { 163 / 255, 48 / 255, 201 / 255 },
	DRUID = { 245 / 255, 125 / 255, 35 / 255 },
	HUNTER = { 191 / 255, 232 / 255, 115 / 255 },
	MAGE = { 105 / 255, 204 / 255, 240 / 255 },
	PALADIN = { 245 / 255, 185 / 255, 226 / 255 },
	PRIEST = { 176 / 255, 200 / 255, 225 / 255 },
	ROGUE = { 255 / 255, 225 / 255, 95 / 255 },
	SHAMAN = { 32 / 255, 122 / 255, 222 / 255 },
	WARLOCK = { 128 / 255, 110 / 255, 181 / 255 },
	WARRIOR = { 229 / 255, 156 / 255, 110 / 255 },
};

-- `ChrClasses` ids to the colour table's tokens, for the Group tab's rows; a class the colour
-- table lacks (a mod's) takes its generated colour.
local CLASS_TOKEN = {};
for _, c in ipairs(AZS_GEN.classes) do
	CLASS_TOKEN[c.id] = c.token;
	CLASS_COLOR[c.token] = CLASS_COLOR[c.token] or c.color;
end

local function BarColor(key)
	if key == "heal" then
		return unpack(COLOR.cast);
	elseif key == "boss" then
		return unpack(COLOR.health);
	elseif key == "amp" then
		return unpack(COLOR.title);
	end
	local _, class = UnitClass("player");
	return unpack(CLASS_COLOR[class or ""] or COLOR.normal);
end

for i = 1, table.getn(TABS) do
	local tab = TABS[i];
	local b = TextButton("AZSMeterTab" .. i, 13);
	b:SetWidth(64);
	b:SetHeight(16);
	b:SetPoint("TOPLEFT", meter, "TOPLEFT", (i - 1) * 68, -2);
	b.text:SetText(tab.label);
	b.tip = tab.tip;
	-- The tab shown carries AzerothSurvivorsUI's gold underline.
	b.line = b:CreateTexture(nil, "ARTWORK");
	b.line:SetHeight(2);
	b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 6, -1);
	b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, -1);
	b.line:SetTexture(COLOR.normal[1], COLOR.normal[2], COLOR.normal[3], 0.9);
	b:SetScript("OnClick", function()
		AZS_SETTINGS = AZS_SETTINGS or {};
		AZS_SETTINGS.meterTab = tab.key;
		offset = 0;
		Refresh();
	end);
	b.key = tab.key;
	tabButtons[i] = b;
end

local function RowTooltip(self)
	local r = self.row;
	if not r then
		return;
	end
	local tab = CurrentTab();
	local o, w = COLOR.offwhite, { 1, 1, 1 };
	GameTooltip:SetOwner(self, "ANCHOR_LEFT");
	GameTooltip:SetText(r.label, unpack(COLOR.title));
	GameTooltip:AddDoubleLine(tab.key == "heal" and L["Healed"] or L["Damage"], CombatAmount(r.rawAmount or r.amount, r.rawAmount ~= nil), o[1], o[2], o[3], w[1], w[2], w[3]);
	GameTooltip:AddDoubleLine(L["Per second"], CombatRate(r.rate, r.rawRate), o[1], o[2], o[3], w[1], w[2], w[3]);
	GameTooltip:AddDoubleLine(L["Share"], string.format("%.1f%%", r.share * 100), o[1], o[2], o[3], w[1], w[2], w[3]);
	if r.spells then
		GameTooltip:AddLine(" ");
		local shown = math.min(table.getn(r.spells), 10);
		for i = 1, shown do
			local s = r.spells[i];
			local label = s.name;
			if label == "" then
				label = AZS_SpellName(s.spell or 0) or L["Unknown"];
			end
			GameTooltip:AddDoubleLine(label, string.format("%s  |cffbbbbbb%d%%|r", CombatAmount(s.rawAmount or s.amount),
				math.floor(s.amount / r.amount * 100 + 0.5)), w[1], w[2], w[3], w[1], w[2], w[3]);
		end
		if table.getn(r.spells) > shown then
			GameTooltip:AddLine(string.format(L["… and %d more"], table.getn(r.spells) - shown), o[1], o[2], o[3]);
		end
	end
	GameTooltip:Show();
end

for i = 1, ROWS do
	local row = CreateFrame("Frame", nil, meter);
	row:SetHeight(ROW_H);
	row:SetPoint("TOPLEFT", meter, "TOPLEFT", 0, -HEAD - (i - 1) * (ROW_H + 3));
	-- Room on the right for the scroll bar.
	row:SetPoint("RIGHT", meter, "RIGHT", -7, 0);
	row:EnableMouse(true);
	row:SetScript("OnEnter", RowTooltip);
	row:SetScript("OnLeave", function() GameTooltip:Hide(); end);
	-- Named: this client's SetPortraitToTexture takes the texture by its name.
	row.icon = row:CreateTexture("AZSMeterIcon" .. i, "ARTWORK");
	row.icon:SetWidth(ROW_H);
	row.icon:SetHeight(ROW_H);
	row.icon:SetPoint("LEFT", row, "LEFT", ROW_X, 0);
	-- Round, as AzerothSurvivorsUI's portraits are: SetPortraitToTexture cuts the icon to a circle, a
	-- dark shade a little wider rings it.
	row.iconBg = row:CreateTexture(nil, "BACKGROUND");
	row.iconBg:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -3, 3);
	row.iconBg:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 3, -3);
	row.iconBg:SetTexture(HAS_AZERITE and (AZERITE .. "shade-circle") or "Interface\\CharacterFrame\\TempPortraitAlphaMask");
	row.iconBg:SetVertexColor(0, 0, 0, 1);
	row.bg = row:CreateTexture(nil, "BACKGROUND");
	row.bg:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0);
	row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0);
	row.bg:SetTexture(FILL);
	row.bg:SetVertexColor(0.18, 0.18, 0.2, 0.75);
	-- The fill is a texture sized to the share; a frame over it carries the texts.
	row.fill = row:CreateTexture(nil, "ARTWORK");
	row.fill:SetPoint("TOPLEFT", row.bg, "TOPLEFT", 0, 0);
	row.fill:SetPoint("BOTTOMLEFT", row.bg, "BOTTOMLEFT", 0, 0);
	row.fill:SetTexture(FILL);
	row.bar = CreateFrame("Frame", nil, row);
	row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, 0);
	row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0);
	row.name = row.bar:CreateFontString(nil, "OVERLAY");
	Font(row.name, 12, GameFontHighlightSmall);
	row.name:SetPoint("LEFT", row.bar, "LEFT", 4, 0);
	row.name:SetPoint("RIGHT", row.bar, "RIGHT", -COL_NAME, 0);
	row.name:SetJustifyH("LEFT");
	row.name:SetTextColor(1, 1, 1);
	-- Amount, rate and share are right-aligned at fixed offsets so the figures line up.
	row.value = row.bar:CreateFontString(nil, "OVERLAY");
	row.rate = row.bar:CreateFontString(nil, "OVERLAY");
	row.share = row.bar:CreateFontString(nil, "OVERLAY");
	for _, c in ipairs({ { row.value, COL_AMOUNT, 1 }, { row.rate, COL_RATE, 0.73 }, { row.share, COL_SHARE, 0.73 } }) do
		Font(c[1], 12, GameFontHighlightSmall);
		c[1]:SetPoint("RIGHT", row.bar, "RIGHT", -c[2], 0);
		c[1]:SetJustifyH("RIGHT");
		c[1]:SetTextColor(c[3], c[3], c[3]);
	end
	row:Hide();
	rows[i] = row;
end

-- A thin scroll bar beside the rows, its thumb as long as the share of the list in view.
local track = meter:CreateTexture(nil, "BACKGROUND");
track:SetWidth(3);
track:SetPoint("TOPRIGHT", meter, "TOPRIGHT", 0, -HEAD);
track:SetHeight(ROWS * (ROW_H + 3) - 3);
track:SetTexture(1, 1, 1, 0.08);
local thumb = meter:CreateTexture(nil, "ARTWORK");
thumb:SetWidth(3);
thumb:SetTexture(COLOR.normal[1], COLOR.normal[2], COLOR.normal[3], 0.8);

local function PlaceThumb(n, offset)
	if n <= ROWS then
		track:Hide();
		thumb:Hide();
		return;
	end
	local h = track:GetHeight();
	thumb:SetHeight(math.max(8, h * ROWS / n));
	thumb:ClearAllPoints();
	thumb:SetPoint("TOP", track, "TOP", 0, -(h - thumb:GetHeight()) * offset / (n - ROWS));
	track:Show();
	thumb:Show();
end

meter:EnableMouseWheel(true);
-- The rows the tab shows now, which the wheel stops at.
local shownRows = 0;
meter:SetScript("OnMouseWheel", function(self, delta)
	offset = math.max(0, math.min(offset - delta, shownRows - ROWS));
	Refresh();
end);

Refresh = function()
	local tab = CurrentTab();
	for i = 1, table.getn(tabButtons) do
		local b = tabButtons[i];
		if watchGuid then b:Hide(); else b:Show(); end
		if b.key == tab.key then
			b.color = COLOR.normal;
			b.line:Show();
		else
			b.color = COLOR.gray;
			b.line:Hide();
		end
		if not b.hover then
			b.text:SetTextColor(unpack(b.color));
		end
	end
	local scope = CurrentScope();
	for i = 1, table.getn(scopeButtons) do
		local b = scopeButtons[i];
		if HasGroup() then
			b:Show();
		else
			b:Hide();
		end
		b.color = (b.key == scope) and COLOR.normal or COLOR.gray;
		if not b.hover then
			b.text:SetTextColor(unpack(b.color));
		end
	end
	local key = DataKey(tab);
	if base[key] then
		reset:Show();
	else
		reset:Hide();
	end
	LayoutHeader();
	local list, sum, seconds = Rows(key);
	if tab.key == "boss" then
		local boss = BossName();
		title:SetText(boss and string.format(L["Boss: %s"], boss) or tab.title);
	else
		title:SetText(tab.title);
	end
	local n = table.getn(list);
	shownRows = n;
	-- An amplifier's share is of the whole damage (it is part of it), every other row's of its own tab.
	local shareOf = sum;
	if tab.key == "amp" then
		local _, damage = Rows("damage");
		shareOf = damage;
	end
	-- Clamped for the view only: a list that shrinks for a moment keeps the place scrolled to.
	local offset = math.max(0, math.min(offset, n - ROWS));
	PlaceThumb(n, offset);
	local r, g, b = BarColor(tab.key);
	local top = list[1] and list[1].amount or 1;
	for i = 1, ROWS do
		local row = rows[i];
		local e = list[offset + i];
		if e then
			local name = AZS_SpellName(e.spell or 0);
			e.label = (e.name ~= "" and e.name) or name or L["Unknown"];
			if IsLifesteal(e) then
				e.label = L["Lifesteal"];
			end
			e.share = shareOf > 0 and e.amount / shareOf or 0;
			row.row = e;
			SetPortraitToTexture(row.icon:GetName(), RowIcon(e, tab.key));
			if e.class then
				local c = CLASS_COLOR[CLASS_TOKEN[tonumber(e.class) or 0] or ""] or COLOR.normal;
				row.fill:SetVertexColor(c[1], c[2], c[3], 0.85);
			else
				row.fill:SetVertexColor(r, g, b, 0.85);
			end
			local share = math.max(0.01, math.min(1, e.amount / top));
			row.fill:SetTexCoord(0, share, 0, 1);
			-- From the layout, not row.bg:GetWidth(): benilla's GetWidth gives the set size and
			-- ignores two-point anchors, so the anchored background had no real width to read.
			row.fill:SetWidth(math.max(2, BAR_W * share));
			row.name:SetText((offset + i) .. ". " .. e.label);
			row.value:SetText(AZS.Short(e.amount));
			row.rate:SetText(CombatRate(e.rate, e.rawRate, CompactAmount));
			row.share:SetText(math.floor(e.share * 100 + 0.5) .. "%");
			row:Show();
		else
			row.row = nil;
			row:Hide();
		end
	end
	if table.getn(list) == 0 then
		emptyText:SetText(tab.empty);
		emptyText:Show();
		footer:SetText("");
		return;
	end
	emptyText:Hide();
	local rate = sum / seconds;
	-- The boss's rate is over the fight's own length, which the server alone knows.
	if tab.key == "boss" then
		rate = 0;
		for i = 1, table.getn(list) do
			rate = rate + list[i].rate;
		end
	end
	local text = string.format(L["Total %s  ·  %s %s"], AZS.Short(sum), CombatRate(rate, nil, CompactAmount), tab.rate);
	if key == "damage" then
		local now = RecentRate();
		if now then
			text = text .. string.format(L["  ·  now %s"], CombatRate(now, nil, CompactAmount));
		end
	end
	if n > ROWS then
		text = text .. string.format(L["  ·  %d–%d of %d"], offset + 1, offset + ROWS, n);
	end
	footer:SetText(text);
end

reset:SetScript("OnClick", function()
	for key in pairs(base) do
		base[key] = {};
		for i = 1, table.getn(data[key]) do
			local r = data[key][i];
			base[key][r.name] = r.dmg or 0;
		end
	end
	baseTime = AZS_GetRunTime() or 0;
	Refresh();
end);

local function ClearBase()
	for key in pairs(base) do
		base[key] = {};
	end
	baseTime = 0;
	samples = {};
end

-- ─── Visibility and settings ─────────────────────────────────────────────────────────────────────

local function UpdateShown()
	if watchGuid or (AZS_Setting and AZS_Setting("meter") and AZS_RUN.ph
		and (not AZS_IsHudShown or AZS_IsHudShown("meter"))) then
		meter:Show();
		Refresh();
	else
		meter:Hide();
	end
end

function AZS_SetWatchMeter(guid, msg, seconds)
	if watchGuid == guid and (not guid or (watchMessage == msg and watchTime == seconds)) then return; end
	if watchGuid ~= guid then offset = 0; end
	if watchMessage ~= msg then
		data.watch = msg and AZS_List(msg, FIELDS, { dmg = "rawAmount", dps = "rawRate" }) or nil;
	end
	watchGuid, watchTime = guid, seconds;
	watchMessage = guid and msg or nil;
	UpdateShown();
end

-- Called by the tracker (Tracker.lua): lower the meter by `pixels` (screen pixels; 0 puts it back)
-- while it stands at its default place, down to just over the minimap's zone name.
function AZS_LowerMeter(pixels)
	drop = (pixels or 0) / (meter:GetEffectiveScale() or 1);
	if not (AZS_SETTINGS and AZS_SETTINGS.meterPoint) then
		DefaultPoint();
	end
end

-- Called by Settings.lua's ApplySettings: shown, the HUD's scale, the place.
function AZS_ApplyMeterSettings()
	meter:SetScale(SIZE);
	local p = AZS_SETTINGS and AZS_SETTINGS.meterPoint;
	if p then
		meter:ClearAllPoints();
		meter:SetPoint(p[1], UIParent, p[2], p[3], p[4]);
	else
		DefaultPoint();
	end
	UpdateShown();
end

-- ─── The server's lines ──────────────────────────────────────────────────────────────────────────

local events = CreateFrame("Frame", "AZSMeterEvents");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	-- A reloaded interface has missed the last lines: the meter request.
	SendAddonMessage("AZSMREQ", "full", "PARTY");
end);

local function FlushRefresh(self)
	self:SetScript("OnUpdate", nil);
	UpdateShown();
end

-- The server sends the run and meter lines together. Paint the latest state once before drawing.
local function QueueRefresh()
	if not events:GetScript("OnUpdate") then
		events:SetScript("OnUpdate", FlushRefresh);
	end
end

local function OnMeter(msg, prefix)
	local key = PREFIX[prefix];
	local list = AZS_List(msg or "", string.sub(key, 1, 1) == "g" and GROUP_FIELDS or FIELDS, { dmg = "rawAmount", dps = "rawRate" });
	-- A fresh run starts from nothing: what Reset kept belongs to the last one.
	if key == "damage" and Total(list) < Total(data.damage) then
		ClearBase();
	end
	data[key] = list;
	if key == "damage" then
		local now = AZS_GetRunTime() or 0;
		table.insert(samples, { t = now, total = Total(list) });
		while samples[2] and now - samples[2].t >= RECENT do
			table.remove(samples, 1);
		end
	end
	QueueRefresh();
end
for prefix in pairs(PREFIX) do
	AZS.On(prefix, OnMeter);
end

AZS.On("AZSRUN", QueueRefresh);
