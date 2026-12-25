-- The run's end screen (AZSEND): Victory! or You have fallen, the run's numbers, its spoils
-- (AZSENDLOOT and the jewelry worn) and its heroes (AZSENDHEROES) behind it, and the way on.

local L = AZS_L;
local Send = AZS.SendCommand;
local Clock = AZS.Clock;
local Clamp, OutCubic, OutBack = AZS.Clamp, AZS.OutCubic, AZS.OutBack;

local GLUES = "Interface\\ForeverLogin\\glues\\glues-realmlist-";
-- ForeverLoginAtlas.lua: texture, left, right, top, bottom. The ring holds the end screen's numbers.
local ATLAS = {
	ring = { GLUES .. "ring", 0, 0.625, 0, 0.625 },
};

local function Place(texture, name)
	local e = ATLAS[name];
	texture:SetTexture(e[1]);
	texture:SetTexCoord(e[2], e[3], e[4], e[5]);
end

-- The run's end: Victory! or You have fallen, with "Keep fighting (endless)" and "Try again".
-- A screen of its own over the darkened world: a band across the middle in the outcome's colour,
-- the title large over it, the run's numbers on five of the cards' rings counting up, and
-- ForeverLogin's buttons, as its Esc menu, under them. It all comes in one piece after another.
local FL = ForeverLogin;
local END_W, END_H = 900, 340;
local finish = CreateFrame("Frame", "AZSEndFrame", UIParent);
finish:SetWidth(END_W);
finish:SetHeight(END_H);
finish:SetPoint("CENTER", UIParent, "CENTER", 0, 60);
finish:SetFrameStrata("DIALOG");
finish:EnableMouse(true);
finish:Hide();
-- Under the screen, the dark and the outcome's light (`finish.back`), and between the two the run's
-- heroes, large, in the background (finish.heroes below); both show and hide with the screen.
finish.back = CreateFrame("Frame", nil, UIParent);
finish.back:SetAllPoints(UIParent);
finish.back:SetFrameStrata("DIALOG");
finish.back:SetFrameLevel(1);
finish.back:Hide();
finish:SetFrameLevel(10);

local endDim = finish.back:CreateTexture(nil, "BACKGROUND");
endDim:SetTexture(0, 0, 0, 0.72);
endDim:SetAllPoints(UIParent);
-- the outcome's colour rising from the bottom and the top of the screen
local endGlowLow = finish.back:CreateTexture(nil, "BACKGROUND");
endGlowLow:SetTexture(1, 1, 1, 1);
endGlowLow:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT");
endGlowLow:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT");
endGlowLow:SetHeight(320);
local endGlowHigh = finish.back:CreateTexture(nil, "BACKGROUND");
endGlowHigh:SetTexture(1, 1, 1, 1);
endGlowHigh:SetPoint("TOPLEFT", UIParent, "TOPLEFT");
endGlowHigh:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT");
endGlowHigh:SetHeight(220);

-- The band: black, fading out to both sides, with a thin line of the outcome's colour on each edge.
local band = {};
local function BandStrip(y, h, layer)
	local left = finish:CreateTexture(nil, layer);
	left:SetTexture(1, 1, 1, 1);
	left:SetPoint("TOPRIGHT", finish, "TOP", 0, y);
	left:SetWidth(END_W / 2 + 160);
	left:SetHeight(h);
	local right = finish:CreateTexture(nil, layer);
	right:SetTexture(1, 1, 1, 1);
	right:SetPoint("TOPLEFT", finish, "TOP", 0, y);
	right:SetWidth(END_W / 2 + 160);
	right:SetHeight(h);
	return { left, right, y = y };
end
band.body = BandStrip(-96, 186, "BORDER");
band.top = BandStrip(-94, 2, "ARTWORK");
band.bottom = BandStrip(-282, 2, "ARTWORK");

local function PaintStrip(strip, r, g, b, a)
	strip[1]:SetGradientAlpha("HORIZONTAL", r, g, b, 0, r, g, b, a);
	strip[2]:SetGradientAlpha("HORIZONTAL", r, g, b, a, r, g, b, 0);
end

local fontFile = GameFontNormalHuge:GetFont();
local endTitle = finish:CreateFontString(nil, "OVERLAY");
endTitle:SetFont(fontFile, 46, "THICKOUTLINE");
endTitle:SetPoint("TOP", finish, "TOP", 0, -14);
endTitle:SetShadowOffset(2, -2);
endTitle:SetShadowColor(0, 0, 0, 1);
-- a soft light of the outcome's colour behind the title, fading out to both sides
local halo = BandStrip(-4, 74, "BORDER");
for _, t in ipairs(halo) do
	t:SetWidth(320);
end
local endSub = finish:CreateFontString(nil, "OVERLAY");
endSub:SetFont(fontFile, 15, "OUTLINE");
endSub:SetPoint("TOP", endTitle, "BOTTOM", 0, -6);
endSub:SetTextColor(0.85, 0.85, 0.85);

-- The five numbers: an icon in a ring, the number counting up under it and its name.
local STAT = {
	{ key = "t", label = L["SURVIVED"], icon = "INV_Misc_PocketWatch_01" },
	{ key = "lvl", label = L["LEVEL"], icon = "Spell_Holy_SurgeOfLight" },
	{ key = "kills", label = L["KILLS"], icon = "INV_Misc_Bone_HumanSkull_01" },
	{ key = "bosses", label = L["BOSSES SLAIN"], icon = "Ability_Warrior_Rampage" },
	{ key = "gold", label = L["GOLD"], icon = "INV_Misc_Coin_02" },
	-- Only on an endless climb's end line (`floor`): the row is hidden and the others centre without it.
	{ key = "floor", label = L["FLOOR REACHED"], icon = "Spell_Shadow_Teleport" },
};
local STAT_GAP = 150;
-- The ring's hole is round and 50 across with a soft shadow out to 59: the icon is cut to a circle
-- (SetPortraitToTexture takes the texture's name) of 60, so it fills the hole and the shadow lies on
-- its edge. A square 46 left the hole's edges bare.
local STAT_ICON = SetPortraitToTexture and 60 or 46;
local tiles = {};
for i, s in ipairs(STAT) do
	local t = CreateFrame("Frame", nil, finish);
	t:SetWidth(140);
	t:SetHeight(150);
	t.hx = (i - 3) * STAT_GAP;
	t:SetPoint("TOP", finish, "TOP", t.hx, -112);
	t.icon = t:CreateTexture("AZSEndStat" .. i, "ARTWORK");
	t.icon:SetWidth(STAT_ICON);
	t.icon:SetHeight(STAT_ICON);
	t.icon:SetPoint("CENTER", t, "TOP", 0, -36);
	if SetPortraitToTexture then
		SetPortraitToTexture(t.icon:GetName(), "Interface\\Icons\\" .. s.icon);
	else
		t.icon:SetTexture("Interface\\Icons\\" .. s.icon);
		t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	end
	t.ring = t:CreateTexture(nil, "OVERLAY");
	Place(t.ring, "ring");
	t.ring:SetWidth(76);
	t.ring:SetHeight(76);
	t.ring:SetPoint("CENTER", t.icon, "CENTER", 0, 0);
	t.value = t:CreateFontString(nil, "OVERLAY");
	t.value:SetFont(fontFile, 30, "OUTLINE");
	t.value:SetPoint("TOP", t, "TOP", 0, -80);
	t.value:SetTextColor(1, 1, 1);
	t.label = t:CreateFontString(nil, "OVERLAY");
	t.label:SetFont(fontFile, 11, "OUTLINE");
	t.label:SetPoint("TOP", t.value, "BOTTOM", 0, -4);
	t.label:SetText(s.label);
	t.stat = s;
	tiles[i] = t;
end

-- The first page reveals the best gear this run added to the collection (AZSENDLOOT).
-- A block of its own: only `Spoils` stays outside it.
AZS_END_LOOT = {};
local Spoils = {};
do
local SPOIL_WIDTH, SPOIL_HEIGHT, SPOIL_GAP, SPOIL_MAX = 240, 52, 10, 3;
-- the room the spoils take over the band, which moves down by it
local SPOILS_H = 116;
-- gear.rs's rarities, Common to Legendary, then the PvP set.
local SPOIL_RARITY = {
	[0] = { L["Common"], 1, 1, 1 },
	{ L["Uncommon"], 0.12, 1, 0 },
	{ L["Rare"], 0, 0.44, 0.87 },
	{ L["Epic"], 0.64, 0.21, 0.93 },
	{ L["Legendary"], 1, 0.5, 0 },
	{ L["PvP"], 0.9, 0.75, 0.45 },
};
-- the packs' gear tiers (AZS_GEN.gearTiers) from rarity 6: each in its own colour, its rarity word
-- as the hero menu's rarity strings give it (`rarity|<name>`), the English name where they lack it
for k, t in ipairs(AZS_GEN.gearTiers or {}) do
	local word = L["rarity|" .. t.name];
	SPOIL_RARITY[5 + k] = { word ~= "rarity|" .. t.name and word or t.name, tonumber(string.sub(t.color, 1, 2), 16) / 255,
		tonumber(string.sub(t.color, 3, 4), 16) / 255, tonumber(string.sub(t.color, 5, 6), 16) / 255 };
end
local spoils = CreateFrame("Frame", nil, finish);
spoils:SetWidth(END_W);
spoils:SetHeight(SPOILS_H);
spoils:SetPoint("TOP", finish, "TOP", 0, -92);
spoils:Hide();

local spoilsHead = spoils:CreateFontString(nil, "OVERLAY");
spoilsHead:SetFont(fontFile, 13, "OUTLINE");
spoilsHead:SetPoint("TOP", spoils, "TOP", 0, 0);
spoilsHead:SetTextColor(1, 0.82, 0.2);
spoilsHead:SetText(L["SPOILS OF THE RUN"]);
-- the rules either side of the heading, bright at it and fading outward
local spoilsRules = {};
for side = 1, 2 do
	local rule = spoils:CreateTexture(nil, "ARTWORK");
	rule:SetTexture("Interface\\Buttons\\WHITE8X8");
	rule:SetWidth(220);
	rule:SetHeight(1);
	if side == 1 then
		rule:SetPoint("RIGHT", spoilsHead, "LEFT", -14, 0);
		rule:SetGradientAlpha("HORIZONTAL", 1, 0.82, 0.2, 0, 1, 0.82, 0.2, 0.8);
	else
		rule:SetPoint("LEFT", spoilsHead, "RIGHT", 14, 0);
		rule:SetGradientAlpha("HORIZONTAL", 1, 0.82, 0.2, 0.8, 1, 0.82, 0.2, 0);
	end
	spoilsRules[side] = rule;
end
local spoilsCount = spoils:CreateFontString(nil, "OVERLAY");
spoilsCount:SetFont(fontFile, 11, "OUTLINE");
spoilsCount:SetPoint("BOTTOM", spoils, "BOTTOM", 0, 2);
spoilsCount:SetTextColor(0.7, 0.7, 0.7);
local pageNumber = spoils:CreateFontString(nil, "OVERLAY");
pageNumber:SetFont(fontFile, 12, "OUTLINE");
pageNumber:SetPoint("TOP", spoils, "TOP", 0, -82);
pageNumber:SetTextColor(0.9, 0.82, 0.66);

local spoilSlots, spoilList = {}, {};
local page, pageSize, visibleSlots = 1, SPOIL_MAX, 0;
local revealed = false;

local function SpoilSlot(i)
	local s = spoilSlots[i];
	if s then
		return s;
	end
	s = CreateFrame("Frame", nil, spoils);
	s:SetWidth(SPOIL_WIDTH);
	s:SetHeight(SPOIL_HEIGHT);
	s:EnableMouse(true);
	-- the face of the drop toast at the right (Loot.lua)
	AZS.ToastFace(s);
	s:SetScript("OnEnter", function(self)
		local e = self.entry;
		if not e then
			return;
		end
		local r = SPOIL_RARITY[e.rarity] or SPOIL_RARITY[0];
		local detail = e.detail;
		GameTooltip:SetOwner(self, "ANCHOR_TOP");
		if detail then
			GameTooltip:SetText(e.name, AZS_ItemRgb(e.rarity, detail.set));
			GameTooltip:AddTexture("Interface\\Icons\\" .. e.icon);
			local kind = AZS_ItemWhat(e.rarity, detail.set);
			if detail.kind and detail.kind ~= "" then kind = kind .. " " .. detail.kind; end
			local meta = { kind };
			if detail.slot and detail.slot ~= "" then table.insert(meta, detail.slot); end
			table.insert(meta, string.format(L["Item Level %d"], detail.ilvl) .. AZS_ItemMythic(detail.ilvl));
			table.insert(meta, string.format(L["Power %.1f"], detail.power));
			GameTooltip:AddLine(table.concat(meta, " · "), 0.7, 0.7, 0.7, true);
			for stat in string.gmatch(detail.implicit or "", "[^^]+") do
				GameTooltip:AddLine(AZS_TranslateItemStat(stat), 1, 1, 1, true);
			end
			local stats = AZS_AffixText(detail.stats, "\n", "|cff33ff33");
			if stats ~= "" then GameTooltip:AddLine(stats, 1, 1, 1, true); end
			if detail.use == 0 then
				GameTooltip:AddLine(L["Not for your class"], 1, 0.35, 0.3);
			elseif detail.worn and detail.worn ~= "" then
				local delta = detail.power - detail.wornpower;
				local change = delta == 0 and "" or
					string.format("  %s(%+.1f)|r", delta > 0 and "|cff33ff33" or "|cffff5950", delta);
				GameTooltip:AddLine(L["WORN"] .. ": " .. detail.worn, 0.7, 0.7, 0.7, true);
				GameTooltip:AddLine(string.format(L["Power %.1f"], detail.wornpower) .. change, 0.7, 0.7, 0.7);
			else
				GameTooltip:AddLine(L["Upgrade"], 0.2, 1, 0.2);
			end
		else
			GameTooltip:SetText(e.name, r[2], r[3], r[4]);
			GameTooltip:AddLine(string.format(L["%s gear · new to your collection"], r[1]), 0.6, 0.6, 0.6);
		end
		GameTooltip:Show();
	end);
	local function HideTooltip(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide(); end
	end
	s:SetScript("OnLeave", HideTooltip);
	s:SetScript("OnHide", HideTooltip);
	spoilSlots[i] = s;
	return s;
end

local function PageButton(direction, x)
	local b = CreateFrame("Button", nil, spoils);
	b:SetWidth(20);
	b:SetHeight(20);
	b:SetPoint("CENTER", pageNumber, "CENTER", x, 0);
	local art = "Interface\\Buttons\\UI-SpellbookIcon-" .. direction .. "Page-";
	b:SetNormalTexture(art .. "Up");
	b:SetPushedTexture(art .. "Down");
	b:SetDisabledTexture(art .. "Disabled");
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD");
	return b;
end

local previous = PageButton("Prev", -42);
local nextPage = PageButton("Next", 42);

local function ShowPage()
	local n = table.getn(spoilList);
	local offset = (page - 1) * pageSize;
	visibleSlots = math.min(n - offset, pageSize);
	for i = 1, visibleSlots do
		local e = spoilList[offset + i];
		local s = SpoilSlot(i);
		s.entry = e;
		s.hx = (i - (visibleSlots + 1) / 2) * (SPOIL_WIDTH + SPOIL_GAP);
		s:ClearAllPoints();
		s:SetPoint("CENTER", spoils, "TOP", s.hx, -47);
		local r = SPOIL_RARITY[e.rarity] or SPOIL_RARITY[0];
		AZS.ToastPaint(s, string.format(L["%s gear"], r[1]), e.icon, e.name, { r[2], r[3], r[4] });
		s.flash:Hide();
		s:SetAlpha(1);
		s:Show();
	end
	for i = visibleSlots + 1, table.getn(spoilSlots) do
		spoilSlots[i].entry = nil;
		spoilSlots[i]:Hide();
	end
	local pages = math.ceil(n / pageSize);
	if pages > 1 then
		pageNumber:SetText(string.format("%d / %d", page, pages));
		pageNumber:Show();
		previous:Show();
		nextPage:Show();
		if page > 1 then previous:Enable(); else previous:Disable(); end
		if page < pages then nextPage:Enable(); else nextPage:Disable(); end
	else
		pageNumber:Hide();
		previous:Hide();
		nextPage:Hide();
	end
end

local function TurnPage(delta)
	page = page + delta;
	GameTooltip:Hide();
	ShowPage();
end
previous:SetScript("OnClick", function() TurnPage(-1); end);
nextPage:SetScript("OnClick", function() TurnPage(1); end);

local function FillSpoils()
	spoilList = AZS_END_LOOT;
	table.sort(spoilList, function(a, b) return a.rarity > b.rarity; end);
	page = 1;
	revealed = false;
	pageSize = math.max(1, math.min(SPOIL_MAX, math.floor((UIParent:GetWidth() - 32) / (SPOIL_WIDTH + SPOIL_GAP))));
	ShowPage();
	local count = #spoilList;
	spoilsCount:SetText(count == 1 and L["1 new piece of gear"] or string.format(L["%d new pieces of gear"], count));
	return visibleSlots;
end

-- Each drop settles into place. Epic and better catch the light once at the end of the slide.
local function AnimateSpoils(t)
	if revealed then
		return;
	end
	revealed = t >= 1.6;
	local headU = OutCubic(Clamp((t - 0.55) / 0.3));
	spoilsHead:SetAlpha(headU);
	for _, rule in ipairs(spoilsRules) do
		rule:SetAlpha(headU);
		rule:SetWidth(math.max(1, 220 * headU));
	end
	local footU = Clamp((t - 1.1) / 0.2);
	spoilsCount:SetAlpha(footU);
	pageNumber:SetAlpha(footU);
	previous:SetAlpha(footU);
	nextPage:SetAlpha(footU);
	for i = 1, visibleSlots do
		local s = spoilSlots[i];
		local at = t - 0.72 - (i - 1) * 0.12;
		local u = page == 1 and Clamp(at / 0.32) or 1;
		s:ClearAllPoints();
		s:SetPoint("CENTER", spoils, "TOP", s.hx, -47 - 10 * (1 - OutCubic(u)));
		s:SetAlpha(Clamp(u * 2));
		local f = Clamp((at - 0.16) / 0.4);
		if page == 1 and s.entry.rarity >= 3 and f > 0 and f < 1 then
			local size = s.icon:GetWidth() * (1 + 2.2 * OutCubic(f));
			s.flash:SetWidth(size);
			s.flash:SetHeight(size);
			s.flash:SetAlpha(1 - f);
			s.flash:Show();
		else
			s.flash:Hide();
		end
	end
end

Spoils.Fill = FillSpoils;
Spoils.Animate = AnimateSpoils;
Spoils.frame = spoils;
Spoils.height = SPOILS_H;
end

local END_FONTS = { "GameFontHighlightLarge", "GameFontHighlightLarge", "GameFontDisableLarge" };

local function EndButton(label, command, parent, width, height)
	local skinned = FL and FL.ThreeSliceButton;
	local b = CreateFrame("Button", nil, parent or finish, not skinned and "UIPanelButtonTemplate" or nil);
	b:SetSize(width or 220, height or (skinned and 40 or 28));
	b:SetText(label);
	if skinned then
		FL.ThreeSliceButton(b, "128-redbutton", END_FONTS);
	end
	b:SetScript("OnClick", function() Send(command); end);
	return b;
end
local endlessButton = EndButton(L["Keep fighting (endless)"], "endless");
local againButton = EndButton(L["Try again"], "again");
local restartBossButton = EndButton(L["Restart Boss"], "restartboss");
-- Back to the picker: a logout, which the glue turns into the hero picker again.
local menuButton = EndButton(L["Return to menu"]);
menuButton:SetScript("OnClick", function() Logout(); end);
local endButtons = { endlessButton, againButton, restartBossButton, menuButton };

-- The shown buttons side by side, centred.
local function PlaceEndButtons(list)
	for i, b in ipairs(list) do
		b:ClearAllPoints();
		b:SetPoint("BOTTOM", finish, "BOTTOM", (i - (table.getn(list) + 1) / 2) * 236, 0);
		b.hx = (i - (table.getn(list) + 1) / 2) * 236;
	end
end

-- The outcome's colours: title, its glow, the band's lines and the light from the screen's edges.
local OUTCOME = {
	dead = { title = L["YOU HAVE FALLEN"], text = { 0.95, 0.18, 0.12 }, line = { 0.75, 0.08, 0.05 } },
	victory = { title = L["VICTORY"], text = { 1, 0.82, 0.2 }, line = { 0.95, 0.7, 0.15 } },
};

-- The timeline, in seconds from the run's end: the dark first, the title, the numbers one by one
-- counting up, and the buttons. With spoils, the band and the numbers sit lower and start later.
local endAnim = { t = 0, off = 0, lag = 0, spoils = 0 };
local function Stat(key)
	return tonumber(AZS_END[key]) or 0;
end
-- A compact panel leaves the arena and its loot clear during the claim window.
local rewards = CreateFrame("Frame", nil, UIParent);
local REWARD_MARGIN = 24;
local CHEST_REVEAL_INTERVAL = 0.42;
rewards:SetSize(368, 42);
rewards:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, REWARD_MARGIN);
rewards:Hide();
local rewardBack = AZS.CardBackdrop(rewards);
local rewardClock = rewardBack:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
rewardClock:SetPoint("LEFT", rewards, "LEFT", 8, 0);
rewardClock:SetWidth(160);
local rewardFinish = EndButton(L["Show results"], "rewardchest 0", rewards, 182, 26);
rewardFinish:SetPoint("RIGHT", rewards, "RIGHT", -8, 0);
function AZS.VictoryRewardInset()
	return (REWARD_MARGIN * 2 + rewards:GetHeight()) * rewards:GetScale();
end

local function NextRewardChest(earned, opened)
	for index = 1, 4 do
		if earned % 2 == 1 and opened % 2 == 0 then
			return index;
		end
		earned, opened = math.floor(earned / 2), math.floor(opened / 2);
	end
end

local function UpdateRewardClock()
	local scale = math.max(0.05, math.min(1, (UIParent:GetWidth() - REWARD_MARGIN * 2) / rewards:GetWidth()));
	if rewards:GetScale() ~= scale then
		rewards:SetScale(scale);
	end
	local seconds = math.max(0, math.ceil((rewards.deadline or 0) - GetTime()));
	if seconds ~= rewards.seconds then
		rewards.seconds = seconds;
		rewardClock:SetText(string.format(L["Results in %s"], Clock(seconds)));
	end
end
rewards:SetScript("OnUpdate", UpdateRewardClock);
local reveal = CreateFrame("Frame", nil, UIParent);
reveal:Hide();
reveal:SetScript("OnUpdate", function(self)
	local now = GetTime();
	local chest = NextRewardChest(Stat("rewardchests"), Stat("opened"));
	if not chest then
		if now >= self.nextAt then
			UpdateRewardClock();
			rewards:Show();
			self:Hide();
		end
	elseif now >= self.nextAt then
		self.nextAt = now + CHEST_REVEAL_INTERVAL;
		Send("rewardchest " .. chest);
	end
end);

-- The heroes of the run in a row behind the screen, large, each a model playing their victory
-- emote (AZSENDHEROES: `<guid>~<emote key>~<Emotes.dbc id>` per hero, split by "/"). Each pane is
-- a PlayerModel named AZSEndHeroN, which the client draws from a body booth of its own; its
-- SetSequence takes the emote's AnimationData id (AZS_EmoteAnim). The own hero's emote music
-- plays once, or the first hero's that has one.
finish.heroes = {};
do
-- side by side, a little over one another
local HERO_W, HERO_H, HERO_GAP, HERO_MAX = 300, 560, -70, 5;
local HERO_RISE = 30;
local row = CreateFrame("Frame", nil, UIParent);
row:SetFrameStrata("DIALOG");
row:SetFrameLevel(2);
row:SetWidth(HERO_W);
row:SetHeight(HERO_H);
row:SetPoint("CENTER", finish, "CENTER", 0, 130);
row:SetClampedToScreen(true);
row:SetClampRectInsets(0, 0, 0, -HERO_RISE);
row:Hide();
finish:SetScript("OnShow", function()
	finish.back:Show();
end);
finish:SetScript("OnHide", function()
	finish.back:Hide();
	row:Hide();
end);
local panes = {};

local function FitHeroRow()
	local width, height = UIParent:GetWidth(), UIParent:GetHeight();
	if width > 0 and height > 0 then
		row:SetScale(math.min(1, width / row:GetWidth(true), height / (HERO_H + HERO_RISE)));
	end
end

row:RegisterEvent("DISPLAY_SIZE_CHANGED");
row:RegisterEvent("UI_SCALE_CHANGED");
row:SetScript("OnEvent", FitHeroRow);

local function Pane(i)
	local p = panes[i];
	if p then
		return p;
	end
	p = CreateFrame("Frame", nil, row);
	p:SetWidth(HERO_W);
	p:SetHeight(HERO_H);
	p.model = CreateFrame("PlayerModel", "AZSEndHero" .. i, p);
	p.model:SetAllPoints(p);
	-- the hero's name at their feet, and the emote's beside it
	p.name = p:CreateFontString(nil, "OVERLAY");
	p.name:SetFont(fontFile, 14, "OUTLINE");
	p.name:SetPoint("TOP", p, "BOTTOM", 0, 34);
	panes[i] = p;
	return p;
end

-- The unit a guid is on this client: the own hero or a party member.
local function UnitOf(guid)
	if UnitGUID("player") == guid then
		return "player";
	end
	for i = 1, 4 do
		local unit = "party" .. i;
		if UnitExists(unit) and UnitGUID(unit) == guid then
			return unit;
		end
	end
end

-- Stand the heroes of AZS_END_HEROES; how many stand.
function finish.heroes.Fill()
	local shown = {};
	for _, h in ipairs(AZS_END_HEROES or {}) do
		local unit = UnitOf(h.guid);
		if unit and table.getn(shown) < HERO_MAX then
			table.insert(shown, { unit = unit, key = h.key, id = h.id });
		end
	end
	local n = table.getn(shown);
	row:SetWidth(math.max(1, n * HERO_W + (n - 1) * HERO_GAP));
	FitHeroRow();
	local music;
	for i, h in ipairs(shown) do
		local p = Pane(i);
		p:ClearAllPoints();
		p.hx = (i - (n + 1) / 2) * (HERO_W + HERO_GAP);
		p:SetPoint("BOTTOM", row, "BOTTOM", p.hx, 0);
		p.model:SetUnit(h.unit);
		-- the ones beside the middle turn a little towards it
		p.model:SetFacing(-p.hx / 900);
		local anim = AZS_EmoteAnim and AZS_EmoteAnim(h.id);
		p.model:SetSequence(anim or 0);
		local _, class = UnitClass(h.unit);
		local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class];
		local e = AZS_EMOTES.Get and AZS_EMOTES.Get(h.key);
		p.name:SetText((UnitName(h.unit) or "") .. (e and ("  |cffbfbfbf" .. e.name .. "|r") or ""));
		if color then
			p.name:SetTextColor(color.r, color.g, color.b);
		else
			p.name:SetTextColor(1, 0.82, 0);
		end
		if e and e.music and (not music or h.unit == "player") then
			music = e.music;
		end
		p:Show();
	end
	for i = n + 1, table.getn(panes) do
		panes[i]:Hide();
	end
	-- after a victory scene its music already played (VictoryScene.lua)
	if music and not (AZS_RUN and AZS_RUN.ph == "victory" and AZS_VICTORY and AZS_VICTORY.played) then
		-- once: a sound, where PlayMusic would loop it; any emote's track playing stops first
		if AZS_EMOTES.StopMusic then
			AZS_EMOTES.StopMusic();
		end
		PlaySoundFile(music);
	end
	if n > 0 then
		row:Show();
	else
		row:Hide();
	end
	return n;
end

-- The heroes rise in one after another with the title.
function finish.heroes.Animate(t)
	for i, p in ipairs(panes) do
		if p:IsShown() then
			local u = Clamp((t - 0.35 - (i - 1) * 0.1) / 0.5);
			p:SetAlpha(u);
			p:ClearAllPoints();
			p:SetPoint("BOTTOM", row, "BOTTOM", p.hx or 0, -HERO_RISE * (1 - OutCubic(u)));
		end
	end
end
end

local function AnimateEnd(elapsed)
	endAnim.t = endAnim.t + elapsed;
	if endAnim.spoils > 0 then
		Spoils.Animate(endAnim.t);
	end
	finish.heroes.Animate(endAnim.t);
	-- Give the loot a head start on the tally while bringing in the buttons alongside it.
	local t0 = endAnim.t;
	local t = t0 - endAnim.lag;
	local dark = Clamp(t0 / 0.6);
	endDim:SetAlpha(dark);
	endGlowLow:SetAlpha(dark);
	endGlowHigh:SetAlpha(dark);
	local bandU = OutCubic(Clamp((t - 0.15) / 0.5));
	for _, strip in pairs(band) do
		strip[1]:SetAlpha(bandU);
		strip[2]:SetAlpha(bandU);
		strip[1]:SetWidth(math.max(1, (END_W / 2 + 160) * bandU));
		strip[2]:SetWidth(math.max(1, (END_W / 2 + 160) * bandU));
	end
	-- the title drops in large and settles; its glow breathes
	local titleU = Clamp((t0 - 0.3) / 0.45);
	local s = 1 + 0.6 * (1 - OutBack(titleU));
	endTitle:SetAlpha(Clamp(titleU * 2));
	endTitle:SetTextHeight(46 * math.max(0.5, s));
	local glow = Clamp(titleU * 2) * (0.75 + 0.25 * math.sin(GetTime() * 2.5));
	halo[1]:SetAlpha(glow);
	halo[2]:SetAlpha(glow);
	endSub:SetAlpha(Clamp((t0 - 0.7) / 0.3));
	for i, tile in ipairs(tiles) do
		local u = Clamp((t - 0.85 - (i - 1) * 0.12) / 0.35);
		tile:SetAlpha(Clamp(u * 2));
		tile:ClearAllPoints();
		tile:SetPoint("TOP", finish, "TOP", tile.hx, -112 - endAnim.off - 24 * (1 - OutCubic(u)));
		-- the numbers count up over a second once their tile is in
		local count = OutCubic(Clamp((t - 1.0 - (i - 1) * 0.12) / 1.1));
		local v = Stat(tile.stat.key) * count;
		if tile.stat.key == "t" then
			tile.value:SetText(Clock(v));
		else
			tile.value:SetText(string.format("%d", math.floor(v + 0.5)));
		end
	end
	local buttonU = Clamp((t0 - (endAnim.spoils > 0 and 0.85 or 1.8)) / 0.25);
	for _, b in ipairs(endButtons) do
		b:SetAlpha(buttonU);
	end
end

finish:SetScript("OnUpdate", function(self, elapsed)
	AnimateEnd(elapsed);
end);

local function PaintEnd(ph)
	local o = OUTCOME[ph];
	-- A run ended from the Game Menu (End Run) is a loss under its own title.
	local quit = ph == "dead" and Stat("quit") == 1;
	endTitle:SetText(quit and L["RUN ENDED"] or o.title);
	endTitle:SetTextColor(o.text[1], o.text[2], o.text[3]);
	PaintStrip(halo, o.line[1], o.line[2], o.line[3], 0.35);
	-- see-through enough for the heroes behind it
	PaintStrip(band.body, 0, 0, 0, 0.6);
	PaintStrip(band.top, o.line[1], o.line[2], o.line[3], 1);
	PaintStrip(band.bottom, o.line[1], o.line[2], o.line[3], 1);
	endGlowLow:SetGradientAlpha("VERTICAL", o.line[1], o.line[2], o.line[3], 0.35, o.line[1], o.line[2], o.line[3], 0);
	endGlowHigh:SetGradientAlpha("VERTICAL", o.line[1], o.line[2], o.line[3], 0, o.line[1], o.line[2], o.line[3], 0.18);
	local zone = AZS_ZoneTitle();
	if ph == "victory" then
		endSub:SetText(zone ~= "" and string.format(L["%s is saved."], zone) or L["The zone is saved."]);
	elseif Stat("update") == 1 then
		-- The game is out of date: it ended the run, or may start no new one; not the hero's doing.
		endSub:SetText(L["A game update is out. Close the game and start it again to install it before starting a new game."]);
	elseif quit then
		endSub:SetText(zone ~= "" and string.format(L["You ended the run in %s"], zone) or L["You ended the run"]);
	elseif Stat("bosswipe") == 1 and Stat("restartboss") == 0 then
		endSub:SetText(L["Waiting for the host to restart the boss."]);
	else
		endSub:SetText(zone ~= "" and string.format(L["Overrun in %s"], zone) or L["Overrun"]);
	end
	-- The floor's row only when the line carries it; the shown rows stand centred.
	local shown, at = 0, 0;
	for _, tile in ipairs(tiles) do
		if tile.stat.key ~= "floor" or AZS_END.floor ~= nil then
			shown = shown + 1;
		end
	end
	for _, tile in ipairs(tiles) do
		if tile.stat.key ~= "floor" or AZS_END.floor ~= nil then
			at = at + 1;
			tile.hx = (at - (shown + 1) / 2) * STAT_GAP;
			tile:Show();
		else
			tile:Hide();
		end
	end
	tiles[4].label:SetText(Stat("bosses") == 1 and L["BOSS SLAIN"] or L["BOSSES SLAIN"]);
	-- A rift won tells how fast it was cleared.
	tiles[1].label:SetText((ph == "victory" and Stat("rift") == 1) and L["RIFT CLEARED"] or L["SURVIVED"]);
end

local function UpdateEnd()
	local ph = AZS_RUN.ph;
	local wipe = AZS_RUN.bosswipe == 1 and Stat("bosswipe") == 1;
	if wipe then
		ph = "dead";
	end
	if ph ~= "victory" and ph ~= "dead" then
		finish:Hide();
		rewards:Hide();
		reveal:Hide();
		return;
	end
	-- A win's victory scene (VictoryScene.lua) plays first; it opens the screen when it ends.
	if ph == "victory" and AZS_VICTORY and AZS_VICTORY.Holding() then
		finish:Hide();
		rewards:Hide();
		reveal:Hide();
		return;
	end
	if ph == "victory" and Stat("rewardchests") > 0 and Stat("claimleft") > 0 then
		finish:Hide();
		if not rewards:IsShown() and not reveal:IsShown() then
			if AZS_CameraFlightStop then
				AZS_CameraFlightStop();
			end
			reveal.nextAt = GetTime() + CHEST_REVEAL_INTERVAL;
			reveal:Show();
		end
		return;
	end
	rewards:Hide();
	reveal:Hide();
	-- An out-of-date game starts no new run (the server refuses "Try again" too), and tells an
	-- end screen already up so with a second AZSEND: it is painted again.
	local update = Stat("update") == 1;
	local screen = (wipe and "bosswipe" or ph) .. (update and "+update" or "");
	if finish:IsShown() and finish.ph == screen then
		return;
	end
	finish.ph = screen;
	PaintEnd(ph);
	againButton:Hide();
	endlessButton:Hide();
	restartBossButton:Hide();
	if wipe and Stat("restartboss") == 1 then
		restartBossButton:Show();
		PlaceEndButtons({ restartBossButton, menuButton });
	elseif wipe or update then
		PlaceEndButtons({ menuButton });
	elseif ph == "victory" and tonumber(AZS_END["continue"]) ~= 0 then
		endlessButton:Show();
		againButton:Show();
		PlaceEndButtons({ endlessButton, againButton, menuButton });
	else
		againButton:Show();
		PlaceEndButtons({ againButton, menuButton });
	end
	-- the spoils over the band, which moves down to make room for them
	local n = Spoils.Fill();
	endAnim.spoils = n;
	endAnim.off = n > 0 and Spoils.height or 0;
	endAnim.lag = n > 0 and 0.35 or 0;
	finish:SetHeight(END_H + endAnim.off);
	for _, strip in pairs(band) do
		strip[1]:ClearAllPoints();
		strip[1]:SetPoint("TOPRIGHT", finish, "TOP", 0, strip.y - endAnim.off);
		strip[2]:ClearAllPoints();
		strip[2]:SetPoint("TOPLEFT", finish, "TOP", 0, strip.y - endAnim.off);
	end
	if n > 0 then
		Spoils.frame:Show();
	else
		Spoils.frame:Hide();
	end
	-- the heroes behind it all, after a victory scene too (they stand on foot there, no mounts)
	finish.heroes.Fill();
	endAnim.t = 0;
	AnimateEnd(0);
	finish:Show();
end

-- The end screen for the run bar (Run.lua) and for the victory scene to open once it is over.
AZS.UpdateEnd = UpdateEnd;
function AZS_UpdateEnd()
	UpdateEnd();
end

-- /azsdie: the hero falls at once and the run ends, for its real end screen; a dev build's server
-- alone takes it, a player's answers that it is not for them.
SLASH_AZSDIE1 = "/azsdie";
SlashCmdList["AZSDIE"] = function()
	Send("die");
end

-- /azsend shows the end screen with sample spoils, to look at it; the run's next line ends it.
SLASH_AZSEND1 = "/azsend";
SlashCmdList["AZSEND"] = function()
	AZS_END = { result = "dead", t = 754, lvl = 23, kills = 1874, bosses = 2, gold = 412 };
	AZS_END_LOOT = {
		{ rarity = 4, icon = "INV_Staff_Medivh", name = "Atiesh, Greatstaff of the Guardian" },
		{ rarity = 3, icon = "INV_Chest_Plate02", name = "Valor Breastplate" },
		{ rarity = 1, icon = "INV_Boots_Plate_08", name = "Valor Sabatons" },
		{ rarity = 2, icon = "INV_Gauntlets_26", name = "Valor Gauntlets" },
	};
	-- the own hero and the party, all dancing
	AZS_END_HEROES = {};
	for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
		local guid = UnitExists(unit) and UnitGUID(unit);
		if guid then
			table.insert(AZS_END_HEROES, { guid = guid, key = "dance", id = 10 });
		end
	end
	AZS_RUN.ph = "dead";
	finish.ph = nil;
	UpdateEnd();
end

-- ------------------------------------------------------------ The server's lines

AZS.On("AZSENDLOOT", function(msg)
	-- the gear this try added, each `rarity~icon~name`, split by "/"; before AZSEND
	AZS_END_LOOT = {};
	for entry in string.gmatch(msg, "[^/]+") do
		local rarity, icon, name = string.match(entry, "^(%d+)~([^~]*)~(.*)$");
		if rarity then
			table.insert(AZS_END_LOOT, { rarity = tonumber(rarity), icon = icon, name = name });
		end
	end
end);

AZS.On("AZSENDITEM", function(msg)
	local detail = AZS_Fields(msg);
	local entry = AZS_END_LOOT[detail.i];
	if entry and type(detail.ilvl) == "number" and type(detail.power) == "number" and type(detail.wornpower) == "number" then
		entry.detail = detail;
	end
end);
AZS.On("AZSENDHEROES", function(msg)
	-- every hero of the run, `guid~emote key~Emotes.dbc id`, split by "/"; before AZSEND
	AZS_END_HEROES = {};
	for entry in string.gmatch(msg, "[^/]+") do
		local guid, key, id = string.match(entry, "^([^~]+)~([^~]*)~(%d+)$");
		if guid then
			table.insert(AZS_END_HEROES, { guid = guid, key = key, id = tonumber(id) });
		end
	end
end);

-- the cards are gone by now (Cards.lua reads the line first)
AZS.On("AZSEND", function(msg)
	AZS_END = AZS_Fields(msg);
	rewards.deadline = GetTime() + Stat("claimleft");
	UpdateEnd();
end);
