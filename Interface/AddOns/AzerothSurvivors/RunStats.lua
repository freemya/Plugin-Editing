-- Azeroth Survivors' "Run Stats" window, optional (the "runstats" setting, off by default): what
-- the run has counted so far (time, level, kills and their pace, elites, guardians and bosses,
-- damage dealt and taken, gold, caches, jumps) and each spell's biggest critical hit. It reads the
-- AZSRUN fields the run bar already hears (gu, bo, dealt, taken, gt, ca) and the AZSCRITS line, and
-- it looks like the damage meter: AzerothSurvivorsUI's tooltip border, Friz fonts and colours.

local WIDTH = 250;
local ROW_H = 17;
local CRIT_ROWS = 5;
-- How far back the kills a minute look, in run seconds.
local RECENT = 20;

local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BORDER = HAS_AZERITE and (AZERITE .. "border-tooltip") or "Interface\\Tooltips\\UI-Tooltip-Border";
local COLOR = {
	normal = { 229 / 255, 178 / 255, 38 / 255 },
	title = { 255 / 255, 234 / 255, 137 / 255 },
	offwhite = { 196 / 255, 196 / 255, 196 / 255 },
	gray = { 128 / 255, 128 / 255, 128 / 255 },
	health = { 245 / 255, 0 / 255, 45 / 255 },
	cast = { 70 / 255, 255 / 255, 131 / 255 },
	boss = { 190 / 255, 100 / 255, 255 / 255 },
	guardian = { 80 / 255, 160 / 255, 255 / 255 },
};
local L = AZS_L;

local function Font(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

local CombatAmount = AZS.CombatAmount;

local function Num(v)
	return tonumber(v) or 0;
end

-- ─── What the run has counted ────────────────────────────────────────────────────────────────────

local counted = { gu = 0, bo = 0, dealt = 0, taken = 0, gt = 0, ca = 0 };
local crits = {};
-- { t, kills } as the run bar tells them, for the kills a minute over the last seconds.
local samples = {};
local jumps = 0;

local function Reset()
	samples = {};
	jumps = 0;
	crits = {};
	for k in pairs(counted) do
		counted[k] = 0;
	end
end

-- Jumps are the client's own: the server never hears them. (Counted always, shown on demand.)
if hooksecurefunc and JumpOrAscendStart then
	hooksecurefunc("JumpOrAscendStart", function()
		jumps = jumps + 1;
	end);
end

-- ─── The window ──────────────────────────────────────────────────────────────────────────────────

local win = CreateFrame("Frame", "AZSRunStatsFrame", UIParent);
win:SetWidth(WIDTH);
win:SetFrameStrata("MEDIUM");
win:SetClampedToScreen(true);
win:Hide();

local backdrop = CreateFrame("Frame", nil, win);
backdrop:SetPoint("TOPLEFT", win, "TOPLEFT", -10, 18);
backdrop:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 10, -18);
backdrop:SetFrameLevel(win:GetFrameLevel());
if HAS_AZERITE then
	backdrop:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = BORDER, edgeSize = 32, tile = true,
		insets = { left = 8, right = 8, top = 16, bottom = 16 },
	});
	backdrop:SetBackdropBorderColor(192 / 255, 192 / 255, 192 / 255, 1);
else
	backdrop:SetPoint("TOPLEFT", win, "TOPLEFT", -6, 6);
	backdrop:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 6, -6);
	backdrop:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = BORDER, edgeSize = 16, tile = true,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	});
	backdrop:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
end
backdrop:SetBackdropColor(0.09, 0.09, 0.1, 0.9);

local function Label(parent, size, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	Font(fs, size, GameFontHighlightSmall);
	fs:SetJustifyH(justify or "LEFT");
	fs:SetWordWrap(false);
	return fs;
end

-- A heading: gold text, an underline of the same.
local function Heading(text, y)
	local fs = Label(win, 13);
	fs:SetPoint("TOPLEFT", win, "TOPLEFT", 4, y);
	fs:SetTextColor(unpack(COLOR.title));
	fs:SetText(text);
	return fs;
end

-- The stat lines: label left in its colour, value right; every other line shaded.
local LINES = {
	{ key = "time", label = L["Survived"], color = COLOR.normal },
	{ key = "level", label = L["Level"], color = COLOR.cast },
	{ key = "kills", label = L["Kills"], color = { 1, 1, 1 } },
	{ key = "kpm", label = L["Kills / min"], color = { 1, 1, 1 } },
	{ key = "elites", label = L["Elites slain"], color = COLOR.cast },
	{ key = "guardians", label = L["Guardians slain"], color = COLOR.guardian },
	{ key = "bosses", label = L["Bosses slain"], color = COLOR.boss },
	{ key = "dealt", label = L["Damage dealt"], color = COLOR.normal },
	{ key = "dps", label = L["Damage / sec"], color = COLOR.normal },
	{ key = "taken", label = L["Damage taken"], color = COLOR.health },
	{ key = "gold", label = L["Gold earned"], color = COLOR.normal },
	{ key = "caches", label = L["Caches opened"], color = COLOR.normal },
	{ key = "jumps", label = L["Jumps"], color = COLOR.normal },
};
local TOP = -22;
local lineRows = {};
for i, def in ipairs(LINES) do
	local row = CreateFrame("Frame", nil, win);
	row:SetHeight(ROW_H);
	row:SetPoint("TOPLEFT", win, "TOPLEFT", 0, TOP - (i - 1) * (ROW_H + 1));
	row:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, TOP - (i - 1) * (ROW_H + 1));
	row.bg = row:CreateTexture(nil, "BACKGROUND");
	row.bg:SetAllPoints(row);
	row.bg:SetTexture(1, 1, 1, i % 2 == 0 and 0.05 or 0.02);
	row.name = Label(row, 12);
	row.name:SetPoint("LEFT", row, "LEFT", 4, 0);
	row.name:SetTextColor(unpack(def.color));
	row.name:SetText(def.label);
	row.value = Label(row, 12, "RIGHT");
	row.value:SetPoint("RIGHT", row, "RIGHT", -4, 0);
	row.value:SetTextColor(unpack(def.color));
	lineRows[def.key] = row;
end

local critTop = TOP - table.getn(LINES) * (ROW_H + 1) - 24;
local critHead = Heading(L["Biggest Crits"], critTop + 18);
-- The hero's damage, crit chance and crit damage, as the stats window tells them.
local statLine = CreateFrame("Frame", nil, win);
statLine:SetHeight(ROW_H);
statLine:SetPoint("TOPLEFT", win, "TOPLEFT", 0, critTop);
statLine:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, critTop);
statLine.bg = statLine:CreateTexture(nil, "BACKGROUND");
statLine.bg:SetAllPoints(statLine);
statLine.bg:SetTexture(COLOR.normal[1], COLOR.normal[2], COLOR.normal[3], 0.18);
statLine.text = Label(statLine, 12);
statLine.text:SetPoint("LEFT", statLine, "LEFT", 4, 0);
statLine.text:SetPoint("RIGHT", statLine, "RIGHT", -4, 0);
statLine.text:SetTextColor(unpack(COLOR.title));

local critRows = {};
for i = 1, CRIT_ROWS do
	local row = CreateFrame("Frame", nil, win);
	row:SetHeight(ROW_H + 2);
	row:SetPoint("TOPLEFT", win, "TOPLEFT", 0, critTop - ROW_H - 2 - (i - 1) * (ROW_H + 3));
	row:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, critTop - ROW_H - 2 - (i - 1) * (ROW_H + 3));
	-- Named: this client's SetPortraitToTexture takes the texture by its name.
	row.icon = row:CreateTexture("AZSRunStatsIcon" .. i, "ARTWORK");
	row.icon:SetWidth(ROW_H);
	row.icon:SetHeight(ROW_H);
	row.icon:SetPoint("LEFT", row, "LEFT", 4, 0);
	row.bg = row:CreateTexture(nil, "BACKGROUND");
	row.bg:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 4, 0);
	row.bg:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 0);
	row.bg:SetTexture(COLOR.normal[1], COLOR.normal[2], COLOR.normal[3], i == 1 and 0.35 or 0.12);
	row.name = Label(row, 12);
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0);
	row.name:SetPoint("RIGHT", row, "RIGHT", -50, 0);
	row.name:SetTextColor(1, 1, 1);
	row.value = Label(row, 12, "RIGHT");
	row.value:SetPoint("RIGHT", row, "RIGHT", -6, 0);
	row.value:SetTextColor(1, 1, 1);
	row:Hide();
	critRows[i] = row;
end

win:SetHeight(-critTop + ROW_H + 2 + CRIT_ROWS * (ROW_H + 3));

local function Pct(v, sign)
	return (sign or "") .. tostring(Num(v)) .. "%";
end

local function Refresh()
	local r = AZS_RUN or {};
	local s = AZS_RUNSTATS or {};
	local t = AZS_GetRunTime and AZS_GetRunTime() or Num(r.t);
	local kills = Num(r.kills);
	local first, last = samples[1], samples[table.getn(samples)];
	local kpmNow = 0;
	if first and last and last.t - first.t >= 1 then
		kpmNow = (last.kills - first.kills) / (last.t - first.t) * 60;
	end
	local kpmRun = t >= 1 and kills / t * 60 or 0;
	local v = {
		time = string.format("%d:%02d", math.floor(t / 60), math.floor(t) % 60),
		level = tostring(Num(r.lvl)),
		kills = tostring(kills),
		kpm = string.format(L["%d |cff999999last %ds|r   |cff999999run|r %d"], math.floor(kpmNow + 0.5), RECENT, math.floor(kpmRun + 0.5)),
		elites = tostring(Num(r.el)),
		guardians = tostring(counted.gu),
		bosses = tostring(counted.bo),
		dealt = CombatAmount(counted.dealt),
		dps = CombatAmount(t >= 1 and math.floor(counted.dealt / t + 0.5) or 0),
		taken = CombatAmount(counted.taken),
		gold = tostring(counted.gt),
		caches = tostring(counted.ca),
		jumps = tostring(jumps),
	};
	for key, row in pairs(lineRows) do
		row.value:SetText(v[key]);
	end
	local caps = AZS_GetStatCaps and AZS_GetStatCaps() or {};
	local crit = AZS_Capped(Pct(s.crit), s.crit, caps.crit);
	-- The mark takes room on the one line: the text steps down to fit it.
	local font, _, flags = statLine.text:GetFont();
	if font then
		statLine.text:SetFont(font, crit == Pct(s.crit) and 12 or 10, flags);
	end
	statLine.text:SetText(string.format("%s %s   %s %s   %s %s", L["DMG"], Pct(s.dmg, "+"), L["CRIT"], crit, L["CRIT DMG"], Pct(s.critd, "+")));
	for i = 1, CRIT_ROWS do
		local row, e = critRows[i], crits[i];
		if e then
			local _, _, icon = GetSpellInfo(e.spell or 0);
			SetPortraitToTexture(row.icon:GetName(), icon or "Interface\\Icons\\INV_Misc_QuestionMark");
			row.name:SetText(e.name ~= "" and e.name or (AZS_SpellName and AZS_SpellName(e.spell or 0)) or L["Unknown"]);
			row.value:SetText(CombatAmount(e.best));
			row:Show();
		else
			row:Hide();
		end
	end
end

local function UpdateShown()
	if AZS_Setting and AZS_Setting("runstats") and AZS_RUN and AZS_RUN.ph then
		win:Show();
		Refresh();
	else
		win:Hide();
	end
end

-- A slow tick keeps the clock and the pace moving between the server's lines.
local acc = 0;
win:SetScript("OnUpdate", function(_, dt)
	acc = acc + dt;
	if acc >= 0.5 then
		acc = 0;
		Refresh();
	end
end);

-- Called by Settings.lua's ApplySettings (via EditMode's AZS_ApplyPlaces): shown or not.
function AZS_ApplyRunStatsSettings()
	win:SetScale(0.85);
	UpdateShown();
end

-- ─── The server's lines ──────────────────────────────────────────────────────────────────────────

AZS.On("AZSRUN", function(msg)
	local f = AZS_Fields(msg or "");
	local t = Num(f.t);
	local last = samples[table.getn(samples)];
	-- A fresh run starts from nothing: its clock is behind the last one's.
	if last and t < last.t then
		Reset();
	end
	for k in pairs(counted) do
		counted[k] = Num(f[k]);
	end
	table.insert(samples, { t = t, kills = Num(f.kills) });
	while samples[2] and t - samples[2].t >= RECENT do
		table.remove(samples, 1);
	end
	UpdateShown();
end);

AZS.On("AZSCRITS", function(msg)
	crits = AZS_List(msg or "", { "name", "best", "spell" });
	for i = 1, table.getn(crits) do
		crits[i].best = Num(crits[i].best);
	end
	if win:IsShown() then
		Refresh();
	end
end);
