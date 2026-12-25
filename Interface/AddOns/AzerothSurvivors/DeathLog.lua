-- The death log on the end screen. Under its buttons stands the blow that felled the hero as a
-- card (the ability's icon and name, who struck, what the blow was in all and how far past the
-- health left it went), and under the card a button that opens a window: the same card over the
-- last blows the hero took before the end (a felling one in red) and who hurt them most over the run.
-- Off the server's AZSDEATH lines (game/ending.rs `Tally::death_lines`), which come before AZSEND:
-- `clear`, then `hit=<clock>~<name>~<spell>~<amount>~<absorbed>~<health>~<max>~<over>` oldest first,
-- then `src=<name>~<damage>~<hits>~<biggest>` most damage first. A spell of 0 is a swing; an empty
-- name an enemy no longer there; `over` what a felling blow had left past the health it took.

local L = AZS_L;
local CombatAmount, Clamp, OutCubic = AZS.CombatAmount, AZS.Clamp, AZS.OutCubic;

AZS_DEATH = { hits = {}, sources = {} };

local WIDTH, EDGE = 780, 16;
local LEFT_W = 470;
local BLOW_ROWS, ROW_H = 20, 18;
local SOURCE_ROWS, SOURCE_GAP = 8, 38;
-- a list's rows start this far under its heading
local HEAD_H = 20;
local CARD_H, CARD_ICON = 64, 48;
-- the room at the card's right for the blow's size and what it had left over
local CARD_FIGURES = 170;
-- down from the window's top: the card, the lists under it, and the lists where no blow felled the hero
local CARD_Y, LISTS_Y, BARE_LISTS_Y = -44, -120, -48;

local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BORDER = HAS_AZERITE and (AZERITE .. "border-tooltip") or "Interface\\Tooltips\\UI-Tooltip-Border";
local BAR = HAS_AZERITE and (AZERITE .. "nameplate_bar") or "Interface\\TargetingFrame\\UI-StatusBar";
local WHITE = "Interface\\Buttons\\WHITE8X8";
local MELEE_ICON = "Interface\\Icons\\Ability_MeleeDamage";
-- AzerothSurvivorsUI's colours (Core\Common\Colors.lua), as the damage meter and the run stats wear
-- them: its title gold and its normal gold, off-white, gray, and the health red.
local GOLD = { 255 / 255, 234 / 255, 137 / 255 };
local NORMAL = { 229 / 255, 178 / 255, 38 / 255 };
local OFFWHITE = { 196 / 255, 196 / 255, 196 / 255 };
local GRAY = { 128 / 255, 128 / 255, 128 / 255 };
local RED = { 245 / 255, 0, 45 / 255 };

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

local function Text(parent, size, fallback, r, g, b)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	Font(fs, size, fallback);
	fs:SetTextColor(r or 1, g or 1, b or 1);
	return fs;
end

-- A text of one line, cut at `width`.
local function Line(parent, width, size, fallback, r, g, b)
	local fs = Text(parent, size, fallback, r, g, b);
	fs:SetWidth(width);
	fs:SetJustifyH("LEFT");
	fs:SetWordWrap(false);
	return fs;
end

local function Clock(secs)
	secs = math.max(0, secs or 0);
	return string.format("%d:%04.1f", math.floor(secs / 60), secs - math.floor(secs / 60) * 60);
end

local function Who(name)
	return (name and name ~= "") and name or L["Unknown"];
end

-- A blow's ability: its name and icon, a swing's "Melee".
local function Ability(spell)
	if spell and spell > 0 then
		local name, _, icon = GetSpellInfo(spell);
		if name then
			return name, icon or MELEE_ICON;
		end
		return L["Spell"], "Interface\\Icons\\INV_Misc_QuestionMark";
	end
	return L["Melee"], MELEE_ICON;
end

-- What a blow was in all: the health it took and what a felling one had left over.
local function Size(h)
	return h.amount + h.over;
end

-- The blow that felled the hero: the last one, where it left no health.
local function Killer()
	local h = AZS_DEATH.hits[table.getn(AZS_DEATH.hits)];
	if h and h.health == 0 then
		return h;
	end
end

---------------------------------------------------------------------------------------------------
-- The killing blow's card: the ability's icon in a red edge, "Killing blow" and the clock over the
-- ability's name over who struck, and at the right the blow's size over what it had left. A red
-- accent marks the fatal hit; the icon catches the light once as the card comes.

local function Card(parent, width)
	local c = CreateFrame("Frame", nil, parent);
	c:SetWidth(width);
	c:SetHeight(CARD_H);
	local backdrop = AZS.CardBackdrop(c);
	local art = CreateFrame("Frame", nil, c);
	art:SetAllPoints(c);
	art:SetFrameLevel(backdrop:GetFrameLevel() + 2);

	c.icon = art:CreateTexture(nil, "ARTWORK");
	c.icon:SetWidth(CARD_ICON);
	c.icon:SetHeight(CARD_ICON);
	c.icon:SetPoint("LEFT", c, "LEFT", 10, 0);
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	c.flash = art:CreateTexture(nil, "BORDER");
	c.flash:SetTexture("Interface\\Cooldown\\star4");
	c.flash:SetBlendMode("ADD");
	c.flash:SetVertexColor(RED[1], RED[2], RED[3]);
	c.flash:SetPoint("CENTER", c.icon, "CENTER", 0, 0);
	c.flash:Hide();
	-- a 2-pixel edge round the icon, as the loot toast's (Loot.lua)
	local ring = CreateFrame("Frame", nil, art);
	ring:SetPoint("TOPLEFT", c.icon, "TOPLEFT", -2, 2);
	ring:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", 2, -2);
	ring:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 });
	ring:SetBackdropBorderColor(RED[1], RED[2], RED[3], 1);

	local room = width - CARD_ICON - 34 - CARD_FIGURES;
	c.label = Line(art, room, 11, GameFontNormalSmall, RED[1], RED[2], RED[3]);
	c.label:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, 1);
	c.name = Line(art, room, 20, GameFontNormalLarge);
	c.name:SetPoint("LEFT", c.icon, "RIGHT", 12, 0);
	c.from = Line(art, room, 13, GameFontHighlightSmall, OFFWHITE[1], OFFWHITE[2], OFFWHITE[3]);
	c.from:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 12, -1);
	c.amount = Text(art, 26, GameFontNormalHuge, RED[1], RED[2], RED[3]);
	c.amount:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -9);
	c.over = Text(art, 12, GameFontHighlightSmall, GRAY[1], GRAY[2], GRAY[3]);
	c.over:SetPoint("TOPRIGHT", c.amount, "BOTTOMRIGHT", 0, -3);

	c.flashAt = 0;
	c:SetScript("OnUpdate", function(self)
		local f = (GetTime() - self.flashAt) / 0.5;
		if f > 0 and f < 1 then
			local size = CARD_ICON * (1 + 2.2 * OutCubic(f));
			self.flash:SetWidth(size);
			self.flash:SetHeight(size);
			self.flash:SetAlpha(1 - f);
			self.flash:Show();
		else
			self.flash:Hide();
		end
	end);
	return c;
end

-- The card tells the blow `h`; its icon catches the light `wait` seconds from now.
local function PaintCard(c, h, wait)
	local name, icon = Ability(h.spell);
	c.icon:SetTexture(icon);
	c.label:SetText(L["KILLING BLOW"] .. "  |cff808080" .. Clock(h.at) .. "|r");
	c.name:SetText(name);
	c.from:SetText(h.from);
	c.amount:SetText(CombatAmount(Size(h)));
	c.over:SetText(h.over > 0 and string.format(L["%s overkill"], CombatAmount(h.over)) or "");
	c.flashAt = GetTime() + wait;
end

---------------------------------------------------------------------------------------------------
-- The window.

local win = CreateFrame("Frame", "AZSDeathLog", UIParent);
win:SetWidth(WIDTH);
win:SetHeight(-LISTS_Y + HEAD_H + BLOW_ROWS * ROW_H + 14);
win:SetPoint("CENTER", UIParent, "CENTER", 0, 20);
win:SetFrameStrata("FULLSCREEN_DIALOG");
win:EnableMouse(true);
win:SetMovable(true);
win:RegisterForDrag("LeftButton");
win:SetScript("OnDragStart", function(self) self:StartMoving(); end);
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
win:Hide();
table.insert(UISpecialFrames, "AZSDeathLog");

-- AzerothSurvivorsUI's tooltip frame in the damage meter's colours, over a solid ground: the
-- tooltip's own lets the end screen's spoils and numbers under the window show through. The
-- window's content on a frame over it.
local backdrop = CreateFrame("Frame", nil, win);
backdrop:SetFrameLevel(win:GetFrameLevel());
if HAS_AZERITE then
	backdrop:SetPoint("TOPLEFT", win, "TOPLEFT", -10, 18);
	backdrop:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 10, -18);
	backdrop:SetBackdrop({
		bgFile = WHITE,
		edgeFile = BORDER, edgeSize = 32, tile = true,
		insets = { left = 8, right = 8, top = 16, bottom = 16 },
	});
	backdrop:SetBackdropBorderColor(192 / 255, 192 / 255, 192 / 255, 1);
else
	backdrop:SetPoint("TOPLEFT", win, "TOPLEFT", -6, 6);
	backdrop:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 6, -6);
	backdrop:SetBackdrop({
		bgFile = WHITE,
		edgeFile = BORDER, edgeSize = 16, tile = true,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	});
	backdrop:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
end
backdrop:SetBackdropColor(0.09, 0.09, 0.1, 0.96);
local body = CreateFrame("Frame", nil, win);
body:SetAllPoints(win);
body:SetFrameLevel(backdrop:GetFrameLevel() + 2);

local title = Text(body, 18, GameFontNormalLarge, GOLD[1], GOLD[2], GOLD[3]);
title:SetPoint("TOP", body, "TOP", 0, -14);

local close = CreateFrame("Button", nil, body, "UIPanelCloseButton");
close:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2);
close:SetScript("OnClick", function() win:Hide(); end);

local card = Card(body, WIDTH - 2 * EDGE);
card:SetPoint("TOP", body, "TOP", 0, CARD_Y);

-- The two lists side by side, on a frame that sits under the card or, without one, in its place.
local lists = CreateFrame("Frame", nil, body);
lists:SetWidth(WIDTH);
lists:SetHeight(HEAD_H + BLOW_ROWS * ROW_H);

local function Heading(text, x, w)
	local h = Text(lists, 12, GameFontNormal, GOLD[1], GOLD[2], GOLD[3]);
	h:SetPoint("TOPLEFT", lists, "TOPLEFT", x, 0);
	h:SetText(text);
	local rule = lists:CreateTexture(nil, "ARTWORK");
	rule:SetTexture(WHITE);
	rule:SetHeight(1);
	rule:SetWidth(w);
	rule:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -3);
	rule:SetGradientAlpha("HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.7, GOLD[1], GOLD[2], GOLD[3], 0);
	return h;
end

local BLOW_W = LEFT_W - EDGE;
local SOURCE_X, SOURCE_W = LEFT_W + EDGE, WIDTH - LEFT_W - 2 * EDGE;
Heading(L["LAST BLOWS"], EDGE, BLOW_W);
Heading(L["DAMAGE TAKEN BY SOURCE"], SOURCE_X, SOURCE_W);
-- all the damage the sources named did, at the end of their heading
local total = Text(lists, 12, GameFontHighlightSmall, RED[1], RED[2], RED[3]);
total:SetPoint("TOPRIGHT", lists, "TOPLEFT", SOURCE_X + SOURCE_W, 0);

-- A blow: the clock, the ability's icon and name and who struck, its size, the health left after it.
local blowRows = {};
for i = 1, BLOW_ROWS do
	local row = CreateFrame("Frame", nil, lists);
	row:SetWidth(BLOW_W);
	row:SetHeight(ROW_H);
	row:SetPoint("TOPLEFT", lists, "TOPLEFT", EDGE, -HEAD_H - (i - 1) * ROW_H);
	row:EnableMouse(true);
	row.shade = row:CreateTexture(nil, "BACKGROUND");
	row.shade:SetAllPoints(row);
	row.hover = row:CreateTexture(nil, "BORDER");
	row.hover:SetAllPoints(row);
	row.hover:SetTexture(1, 1, 1, 0.07);
	row.hover:Hide();
	row.time = Text(row, 11, GameFontHighlightSmall, GRAY[1], GRAY[2], GRAY[3]);
	row.time:SetPoint("LEFT", row, "LEFT", 2, 0);
	row.icon = row:CreateTexture(nil, "ARTWORK");
	row.icon:SetWidth(ROW_H - 2);
	row.icon:SetHeight(ROW_H - 2);
	row.icon:SetPoint("LEFT", row, "LEFT", 54, 0);
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	row.what = Line(row, BLOW_W - 54 - ROW_H - 6 - 80 - 72, 12, GameFontHighlightSmall);
	row.what:SetPoint("LEFT", row.icon, "RIGHT", 6, 0);
	row.amount = Text(row, 12, GameFontHighlightSmall, RED[1], RED[2], RED[3]);
	row.amount:SetPoint("RIGHT", row, "RIGHT", -74, 0);
	row.amount:SetJustifyH("RIGHT");
	-- the health left, as a thin bar with its share over it
	row.health = CreateFrame("StatusBar", nil, row);
	row.health:SetStatusBarTexture(BAR);
	row.health:SetMinMaxValues(0, 1);
	row.health:SetWidth(66);
	row.health:SetHeight(ROW_H - 7);
	row.health:SetPoint("RIGHT", row, "RIGHT", -2, 0);
	row.health.bg = row.health:CreateTexture(nil, "BACKGROUND");
	row.health.bg:SetAllPoints(row.health);
	row.health.bg:SetTexture(0.15, 0.15, 0.15, 0.8);
	row.health.text = Text(row.health, 9, GameFontHighlightSmall);
	row.health.text:SetPoint("CENTER", row.health, "CENTER", 0, 0);
	row:SetScript("OnEnter", function(self)
		local h = self.hit;
		if not h then
			return;
		end
		self.hover:Show();
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetText((Ability(h.spell)), GOLD[1], GOLD[2], GOLD[3]);
		GameTooltip:AddLine(Who(h.from), 1, 1, 1);
		GameTooltip:AddLine(string.format((L["%d damage"]:gsub("%%d", "%%s")), CombatAmount(Size(h))), RED[1], RED[2], RED[3]);
		if h.over > 0 then
			GameTooltip:AddLine(string.format(L["%s overkill"], CombatAmount(h.over)), RED[1], RED[2], RED[3]);
		end
		if h.absorbed > 0 then
			GameTooltip:AddLine(string.format((L["%d absorbed"]:gsub("%%d", "%%s")), CombatAmount(h.absorbed)), 0.6, 0.8, 1);
		end
		GameTooltip:AddLine(string.format((L["Health after: %d / %d"]:gsub("%%d / %%d", "%%s")), AZS.CombatPair(h.health, h.max)), GRAY[1], GRAY[2], GRAY[3]);
		GameTooltip:Show();
	end);
	row:SetScript("OnLeave", function(self)
		self.hover:Hide();
		GameTooltip:Hide();
	end);
	blowRows[i] = row;
end

-- A source: its name and bar of the share of all damage taken, the damage, blows and biggest.
local sourceRows = {};
for i = 1, SOURCE_ROWS do
	local row = CreateFrame("StatusBar", nil, lists);
	row:SetStatusBarTexture(BAR);
	row:SetStatusBarColor(0.6, 0.1, 0.07, 0.85);
	row:SetMinMaxValues(0, 1);
	row:SetWidth(SOURCE_W);
	row:SetHeight(20);
	row:SetPoint("TOPLEFT", lists, "TOPLEFT", SOURCE_X, -HEAD_H - (i - 1) * SOURCE_GAP);
	row.bg = row:CreateTexture(nil, "BACKGROUND");
	row.bg:SetAllPoints(row);
	row.bg:SetTexture(0.12, 0.08, 0.08, 0.8);
	row.name = Line(row, SOURCE_W - 70, 12, GameFontHighlightSmall);
	row.name:SetPoint("LEFT", row, "LEFT", 5, 0);
	row.damage = Text(row, 12, GameFontHighlightSmall);
	row.damage:SetPoint("RIGHT", row, "RIGHT", -5, 0);
	row.info = Text(row, 9, GameFontHighlightSmall, GRAY[1], GRAY[2], GRAY[3]);
	row.info:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 2, -2);
	sourceRows[i] = row;
end

local empty = Text(body, 12, GameFontHighlight, GRAY[1], GRAY[2], GRAY[3]);
empty:SetPoint("CENTER", body, "CENTER", 0, -10);
empty:SetText(L["No damage taken."]);

local function Fill()
	local dead = AZS_RUN and AZS_RUN.ph == "dead";
	title:SetText(dead and L["DEATH LOG"] or L["DAMAGE TAKEN"]);
	local hits, sources = AZS_DEATH.hits, AZS_DEATH.sources;
	local n = table.getn(hits);
	-- the card over the lists, which move up into its place where no blow felled the hero
	local killer = Killer();
	local top = killer and LISTS_Y or BARE_LISTS_Y;
	if killer then
		PaintCard(card, killer, 0.15);
		card:Show();
	else
		card:Hide();
	end
	lists:ClearAllPoints();
	lists:SetPoint("TOP", body, "TOP", 0, top);
	win:SetHeight(-top + HEAD_H + BLOW_ROWS * ROW_H + 14);
	-- the last of them, the newest at the bottom
	local first = math.max(1, n - BLOW_ROWS + 1);
	for i = 1, BLOW_ROWS do
		local row = blowRows[i];
		local h = hits[first + i - 1];
		row.hit = h;
		if h then
			local name, icon = Ability(h.spell);
			row.time:SetText(Clock(h.at));
			row.icon:SetTexture(icon);
			-- the ability first, a spell's in gold; then who struck
			row.what:SetText(name .. "  |cff808080" .. Who(h.from) .. "|r");
			local text = "-" .. CombatAmount(Size(h));
			if h.absorbed > 0 then
				text = text .. " |cff99ccff(" .. CombatAmount(h.absorbed) .. ")|r";
			end
			row.amount:SetText(text);
			local share = h.max > 0 and h.health / h.max or 0;
			row.health:SetValue(share);
			row.health:SetStatusBarColor(1 - share, 0.2 + 0.6 * share, 0.1);
			row.health.text:SetText(string.format("%d%%", math.floor(share * 100 + 0.5)));
			-- a fall (the killing blow, or a downing in co-op) stands out
			if h.health == 0 then
				row.shade:SetTexture(RED[1], RED[2], RED[3], 0.22);
				row.what:SetTextColor(1, 0.55, 0.5);
			else
				row.shade:SetTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0);
				if h.spell > 0 then
					row.what:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
				else
					row.what:SetTextColor(OFFWHITE[1], OFFWHITE[2], OFFWHITE[3]);
				end
			end
			row:Show();
		else
			row:Hide();
		end
	end
	local sum = 0;
	for _, s in ipairs(sources) do
		sum = sum + s.damage;
	end
	total:SetText(CombatAmount(sum));
	for i = 1, SOURCE_ROWS do
		local row = sourceRows[i];
		local s = sources[i];
		if s then
			row.name:SetText(Who(s.from));
			row.damage:SetText(CombatAmount(s.damage));
			row:SetValue(sum > 0 and s.damage / sum or 0);
			row.info:SetText(string.format(L["%d blows · biggest %s · %d%%"], s.hits, CombatAmount(s.biggest),
				sum > 0 and math.floor(s.damage / sum * 100 + 0.5) or 0));
			row:Show();
		else
			row:Hide();
		end
	end
	if n == 0 then
		empty:Show();
		lists:Hide();
	else
		empty:Hide();
		lists:Show();
	end
end

win:SetScript("OnShow", Fill);

local function Toggle()
	if win:IsShown() then
		win:Hide();
	else
		win:Show();
	end
end

---------------------------------------------------------------------------------------------------
-- On the end screen, under its buttons and fading in after them: the killing blow's card, where a
-- blow felled the hero, and the button that opens the window.

local finish = AZSEndFrame;
if finish then
	local endCard = Card(finish, 520);
	endCard:SetPoint("TOP", finish, "BOTTOM", 0, -14);
	endCard:Hide();
	local FL = ForeverLogin;
	local button;
	if FL and FL.ThreeSliceButton then
		button = CreateFrame("Button", nil, finish);
		button:SetWidth(180);
		button:SetHeight(34);
		FL.ThreeSliceButton(button, "128-redbutton",
			{ "GameFontHighlight", "GameFontHighlight", "GameFontDisable" });
	else
		button = CreateFrame("Button", nil, finish, "UIPanelButtonTemplate");
		button:SetWidth(180);
		button:SetHeight(24);
	end
	button:SetScript("OnClick", Toggle);
	button:Hide();
	local shownAt = 0;
	button:SetScript("OnUpdate", function(self)
		local u = Clamp((GetTime() - shownAt - 2.0) / 0.35);
		self:SetAlpha(u);
		endCard:SetAlpha(u);
	end);
	finish:HookScript("OnShow", function()
		shownAt = GetTime();
		button:SetAlpha(0);
		endCard:SetAlpha(0);
		local dead = AZS_RUN and AZS_RUN.ph == "dead";
		button:SetText(dead and L["Death log"] or L["Damage taken"]);
		local killer = Killer();
		button:ClearAllPoints();
		if killer then
			PaintCard(endCard, killer, 2.2);
			endCard:Show();
			button:SetPoint("TOP", endCard, "BOTTOM", 0, -10);
		else
			endCard:Hide();
			button:SetPoint("TOP", finish, "BOTTOM", 0, -10);
		end
		if table.getn(AZS_DEATH.hits) > 0 then
			button:Show();
		else
			button:Hide();
		end
	end);
	finish:HookScript("OnHide", function()
		win:Hide();
		button:Hide();
	end);
end

-- /azsdeathlog opens the window on its own, at any time.
SLASH_AZSDEATHLOG1 = "/azsdeathlog";
SlashCmdList["AZSDEATHLOG"] = Toggle;

-- /azsend (Spoils.lua's sample end screen) brings a sample log along: the last blow a spell that
-- fells the hero with some left over.
local sampleEnd = SlashCmdList["AZSEND"];
if sampleEnd then
	SlashCmdList["AZSEND"] = function(...)
		AZS_DEATH = { hits = {}, sources = {} };
		local names = { "Murloc Forager", "Kobold Tunneler", "Hogger", "Defias Bandit" };
		local health, max = 2400, 3000;
		for i = 1, 14 do
			local amount, over = 90 + (i * 37) % 160, 0;
			if i == 14 then
				amount, over = health, 1406;
			end
			health = math.max(0, health - amount);
			table.insert(AZS_DEATH.hits, { at = 740 + i * 0.9, from = names[(i % 4) + 1],
				spell = (i % 3 == 0 or i == 14) and 6253 or 0, amount = amount, absorbed = (i == 5) and 120 or 0,
				health = health, max = max, over = over });
		end
		AZS_DEATH.sources = {
			{ from = "Hogger", damage = 18450, hits = 41, biggest = 980 },
			{ from = "Murloc Forager", damage = 9120, hits = 212, biggest = 160 },
			{ from = "Kobold Tunneler", damage = 4400, hits = 98, biggest = 140 },
			{ from = "", damage = 1200, hits = 2, biggest = 900 },
		};
		sampleEnd(...);
	end
end

---------------------------------------------------------------------------------------------------
-- The server's lines.

AZS.On("AZSDEATH", function(msg)
	if msg == "clear" then
		AZS_DEATH = { hits = {}, sources = {} };
		return;
	end
	-- a server before the death log told what a blow had left over ends the line at the health
	local at, from, spell, amount, absorbed, health, max, over =
		string.match(msg, "^hit=([%d%.]+)~([^~]*)~(%d+)~(%d+)~(%d+)~(%d+)~(%d+)~?(%d*)$");
	if at then
		table.insert(AZS_DEATH.hits, { at = tonumber(at), from = from, spell = tonumber(spell),
			amount = tonumber(amount), absorbed = tonumber(absorbed), health = tonumber(health),
			max = tonumber(max), over = tonumber(over) or 0 });
		return;
	end
	local sfrom, damage, hits, biggest = string.match(msg, "^src=([^~]*)~(%d+)~(%d+)~(%d+)$");
	if sfrom then
		table.insert(AZS_DEATH.sources, { from = sfrom, damage = tonumber(damage), hits = tonumber(hits),
			biggest = tonumber(biggest) });
	end
end);
