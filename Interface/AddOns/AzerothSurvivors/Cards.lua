-- The level-up and jewelry cards (AZSCARDS, AZSCARDTIP): a hand pops in, a pick lifts the chosen
-- card, the replace confirm asks before something goes for good, and the spells row under the
-- cards carries Skip and Reroll, and each card wears its own Banish under it.

local Send = AZS.SendCommand;
local Clamp, OutCubic, OutBack = AZS.Clamp, AZS.OutCubic, AZS.OutBack;

-- A spell card's lines, by the letter the server sends: "+{p}% damage", "-{p}% cooldown",
-- "+{n} targets", "+{p}% area", "+{p}% duration" are the packs' card lines (cards.toml, through
-- Generated/Content.lua); the boosts' letters past them are the server's (upgrades.rs Boost).
local L = AZS_L;
local BOOST_TEXT = {
	k = L["+%d%% critical strike"],
	m = L["+%d%% damage"],
	h = L["+%d%% healing"],
	b = L["+%d%% absorb"],
};
for letter, text in pairs(AZS_GEN.cardLines) do
	BOOST_TEXT[letter] = L[text];
end

-- One stat's line, its name then "before » after", the new value green when it is better, red when
-- worse, grey with "(max)" when the pick cannot move it.
local function ChangeLines(name, from, to, way)
	if way == "=" then
		return string.format("|cff999999%s  %s " .. L["(max)"] .. "|r", name, from);
	end
	local color = way == "-" and "ffff4040" or "ff1eff00";
	return string.format("|cff999999%s|r  %s » |c%s%s|r", name, from, color, to);
end

-- rarity.0-4: Common, Uncommon, Rare, Epic, Legendary, in the item quality colours (the packs'
-- cards.toml).
local RARITY = {};
for i, r in pairs(AZS_GEN.rarities) do
	RARITY[i] = L[r.name];
end
local RARITY_COLOR = AZS_GEN.rarityColor;

-- Painted card art, square spell icons and a warm focus highlight. 1 2 3 picks, Left/Right and Enter pick
-- by focus, R rerolls, Escape puts them back for later.
-- Without AzerothSurvivorsUI the stock tooltip border and fonts stand in.
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local AZ = {
	normal = { 229 / 255, 178 / 255, 38 / 255 },
	title = { 255 / 255, 234 / 255, 137 / 255 },
	offwhite = { 196 / 255, 196 / 255, 196 / 255 },
	gray = { 128 / 255, 128 / 255, 128 / 255 },
	-- Colors.ui, the grey of its rings and borders
	ui = { 192 / 255, 192 / 255, 192 / 255 },
};
-- The background a plain white tinted near black: the tooltip's own background art is see-through
-- in itself, so the world showed through it at any alpha.
local CARD_BACKDROP = HAS_AZERITE and {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = AZERITE .. "border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
local CARD_MEDIA = "Interface\\AddOns\\AzerothSurvivors\\Media\\";
local CARD_ART_TINT = 0.55;
-- Two bevel passes and a broader halo. Their inner edges fade into the slate.
local RIM_WIDTHS = { 60 / 512, 60 / 512, 90 / 512 };
local RIM_RGB = {
	[0] = { 0.74, 0.82, 0.93 },
	{ 0.08, 0.90, 0.22 },
	{ 0.19, 0.47, 0.98 },
	{ 0.64, 0.22, 0.94 },
	{ 0.98, 0.56, 0.12 },
};
-- Each pennant tint is sampled from a facet of its card's lower-right crystal.
local CARD_STYLE = {
	[0] = { "common", 181, 189, 201 },
	{ "uncommon", 4, 192, 65 },
	{ "rare", 1, 68, 191 },
	{ "epic", 148, 26, 234 },
	{ "legendary", 223, 130, 0 },
};
local CARD_TITLE = "fff2d79d";

local function AzFont(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

-- An icon round in AzerothSurvivorsUI's action button ring, its backdrop behind. The ring's art is
-- 134.3 across round a 44 icon, its band from 0.45 to 0.7 of the size: sized at 0.8 of that and
-- drawn under the icon (ring on BORDER, icon on ARTWORK), only its outer edge shows round the icon.
-- ICON_GROW makes that edge slimmer without a smaller ring: the ring keeps its size and the icon grows
-- inside it by this factor (1.08 leaves about two thirds of the band that 1.0 showed; the band is 0.12
-- of the icon at 1.0, 0.08 at 1.08). Callers that set the icon's size again (Emotes.lua Grow) read it
-- from AZS_ICON_GROW.
local RING_ART = 134.295081967 / 44;
local RING_FIT = 0.8;
local ICON_GROW = 1.08;
AZS_ICON_GROW = ICON_GROW;
-- The client masks the whole icon to its circle before any crop, so no texcoord can zoom it and
-- the icon's own frame shows as arcs at its edge: a thin rim (Media\icon-rim.tga, the outer 14% of
-- the radius) lies on just that band, dark as the ring, so ring and rim read as one.
local RIM = "Interface\\AddOns\\AzerothSurvivors\\Media\\icon-rim";
local function IconRim(owner, icon, size)
	local art = size * RING_FIT * RING_ART;
	-- the icon grows inside the ring; its rim and glow follow it
	local inner = size * ICON_GROW;
	icon:SetWidth(inner);
	icon:SetHeight(inner);
	local back = owner:CreateTexture(nil, "BACKGROUND");
	back:SetTexture(AZERITE .. "actionbutton-backdrop");
	back:SetVertexColor(0.67, 0.67, 0.67);
	back:SetWidth(art);
	back:SetHeight(art);
	back:SetPoint("CENTER", icon, "CENTER", 0, 0);
	local ring = owner:CreateTexture(nil, "BORDER");
	ring:SetTexture(AZERITE .. "actionbutton-border");
	ring:SetVertexColor(AZ.ui[1], AZ.ui[2], AZ.ui[3]);
	ring:SetWidth(art);
	ring:SetHeight(art);
	ring:SetPoint("CENTER", icon, "CENTER", 0, 0);
	local rim = owner:CreateTexture(nil, "OVERLAY");
	rim:SetTexture(RIM);
	rim:SetVertexColor(0.22, 0.22, 0.22);
	rim:SetWidth(inner);
	rim:SetHeight(inner);
	rim:SetPoint("CENTER", icon, "CENTER", 0, 0);
	-- a light round the icon for a caller to tint and show: the rim again, added, just outside the
	-- icon's edge (its band 0.86 to 1 of 1.2 times the icon), so no colour falls on the icon
	local glow = owner:CreateTexture(nil, "OVERLAY");
	glow:SetTexture(RIM);
	glow:SetBlendMode("ADD");
	glow:SetWidth(inner * 1.2);
	glow:SetHeight(inner * 1.2);
	glow:SetPoint("CENTER", icon, "CENTER", 0, 0);
	glow:Hide();
	return ring, glow;
end
-- Gear.lua's row of jewelry and the end screen's spoils (Spoils.lua) wear the same ring.
AZS.IconRim = IconRim;
AZS_IconRim = IconRim;

local CARD_W, CARD_H, CARD_GAP = 238, 328, 26;
local NOTE_INSET, FOOT_RULE_GAP = 32, 5;
local ICON_SIZE, ICON_TOP = 54, 65;
-- the card's text stack from the icon down: the gaps under the icon and under the rarity, the room
-- above and under the rule below the name, the name's size. Fit reads the same numbers.
local RARITY_GAP, NAME_GAP, RULE_GAP, NAME_SIZE = 9, 3, 6, 18;
-- a hand is three cards; Opening Hand deals four at a run's first level-up
local MAX_CARDS = 4;
-- the heading over the cards (the level's pill, "Level Up!", what to do), then the cards, under each
-- its Banish on a level-up hand, the spells row with its buttons, the keys
local HEADER_H = 118;
-- a card's Banish button: its gap under the card, its height (the tray buttons', as the tooltip border
-- is 32 px of edge and squashes on anything lower). Both frames carry transparent edge padding, so
-- a negative gap still leaves a small visible one. BANISH_TRAY: the spells row's gap under the Banish.
local BANISH_GAP, BANISH_H, BANISH_TRAY = -10, 52, 8;
local FRAME_H = HEADER_H + CARD_H + 90 + BANISH_GAP + BANISH_H + BANISH_TRAY;

local cards = CreateFrame("Frame", "AZSCardsFrame", UIParent);
cards:SetWidth(3 * CARD_W + 2 * CARD_GAP);
cards:SetHeight(FRAME_H);
cards:SetPoint("CENTER", UIParent, "CENTER", 0, 0);
cards:SetFrameStrata("DIALOG");
cards:Hide();

if AZS_TouchInfo then
	local lastFit;
	cards:HookScript("OnUpdate", function()
		local touch, scale = AZS_TouchInfo();
		if not touch or scale <= 0 then return end
		local fit = math.min(1, (GetScreenWidth() - 24 / scale) / (3 * CARD_W + 2 * CARD_GAP),
			(GetScreenHeight() - 24 / scale) / FRAME_H);
		if fit > 0 and fit ~= lastFit then
			lastFit = fit;
			cards:SetScale(fit);
		end
	end);
end

-- the world and the HUD darken behind the cards, as behind a modal; the cards are child frames
-- and the texts OVERLAY, so both draw over it
local dim = cards:CreateTexture(nil, "BACKGROUND");
dim:SetTexture(0, 0, 0, 0.6);
dim:SetAllPoints(UIParent);

-- A line in two halves that meet in the middle, each fading out to its far end (a texture takes
-- one gradient): the cards' rules, the heading's and the tags' bands. SetFade paints it.
local function FadeLine(owner, layer, width, height)
	local left = owner:CreateTexture(nil, layer);
	left:SetTexture("Interface\\Buttons\\WHITE8X8");
	left:SetWidth(width / 2);
	left:SetHeight(height);
	local right = owner:CreateTexture(nil, layer);
	right:SetTexture("Interface\\Buttons\\WHITE8X8");
	right:SetWidth(width / 2);
	right:SetHeight(height);
	return left, right;
end
local function SetFade(left, right, rgb, alpha)
	left:SetGradientAlpha("HORIZONTAL", rgb[1], rgb[2], rgb[3], 0, rgb[1], rgb[2], rgb[3], alpha);
	right:SetGradientAlpha("HORIZONTAL", rgb[1], rgb[2], rgb[3], alpha, rgb[1], rgb[2], rgb[3], 0);
end

-- The heading: the level (or where the jewelry comes from) in spaced gold capitals between two
-- gold rules fading outward, as the cards' rules do, the title large under it, and what to do in
-- a line below.
local head = CreateFrame("Frame", nil, cards);
head:SetAllPoints(cards);
local pill = CreateFrame("Frame", nil, head);
pill:SetHeight(22);
pill:SetPoint("TOP", head, "TOP", 0, 0);
local pillText = pill:CreateFontString(nil, "OVERLAY");
AzFont(pillText, 14, GameFontNormalSmall);
pillText:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
pillText:SetPoint("CENTER", pill, "CENTER", 0, 0);
-- the rules run out from the text, bright at it
local pillRuleL, pillRuleR = FadeLine(pill, "ARTWORK", 2 * 120, 1);
pillRuleL:SetPoint("RIGHT", pill, "LEFT", 0, 0);
pillRuleR:SetPoint("LEFT", pill, "RIGHT", 0, 0);
SetFade(pillRuleL, pillRuleR, AZ.normal, 0.9);
local header = head:CreateFontString(nil, "OVERLAY");
AzFont(header, 34, GameFontNormalHuge);
header:SetTextColor(AZ.title[1], AZ.title[2], AZ.title[3]);
header:SetPoint("TOP", pill, "BOTTOM", 0, -12);
local subheader = head:CreateFontString(nil, "OVERLAY");
AzFont(subheader, 16, GameFontHighlight);
subheader:SetTextColor(AZ.offwhite[1], AZ.offwhite[2], AZ.offwhite[3]);
subheader:SetPoint("TOP", header, "BOTTOM", 0, -8);

-- "RARE": capitals, a space between each.
-- Capitals with a space between letters. UTF-8 aware: a letter of several bytes (ä, ö, ü) stays
-- whole, and string.upper, which knows bytes alone, gets help with the German ones.
local UMLAUT_UPPER = { ["\195\164"] = "\195\132", ["\195\182"] = "\195\150", ["\195\188"] = "\195\156" };
local function Spaced(s)
	s = string.gsub(string.upper(s or ""), "\195[\164\182\188]", UMLAUT_UPPER);
	return (string.gsub(s, "([%z\1-\127\194-\244][\128-\191]*)", "%1 ")):sub(1, -2);
end

local function SetPill(text)
	pillText:SetText(Spaced(text));
	pill:SetWidth(pillText:GetStringWidth() + 24);
end
local footer = cards:CreateFontString(nil, "OVERLAY");
AzFont(footer, 14, GameFontHighlight);
footer:SetTextColor(AZ.offwhite[1], AZ.offwhite[2], AZ.offwhite[3]);
-- under the spells row, which moves down when the cards wear their Banish buttons

-- Under the cards: the spells known, each round in an action button's ring with its
-- rank, an empty ring for each free slot, and the reroll as a small tooltip-framed button.
local TRAY_SLOT, TRAY_GAP = 30, 16;
local Reroll;
local tray = CreateFrame("Frame", nil, cards);
tray:SetHeight(60);
tray:SetPoint("TOP", cards, "TOP", 0, -(HEADER_H + CARD_H + 18));
footer:SetPoint("TOP", tray, "BOTTOM", 0, -16);
local trayLabel = tray:CreateFontString(nil, "OVERLAY");
AzFont(trayLabel, 13, GameFontNormalSmall);
trayLabel:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
trayLabel:SetPoint("LEFT", tray, "LEFT", 0, 0);
trayLabel:SetText(L["Spells"]);
local traySlots = {};

-- A left click on the hand up now runs `act`, on the release over the frame it pressed. A release
-- from mouse movement may reach a frame that opened after the press, and both buttons are the
-- both-button run, never a click: a press with the right button held arms nothing, and another
-- button pressed during it (the chord reaches the pressed frame) disarms it.
local function BindHandClick(frame, act)
	local pressedOffer;
	local function CancelPress()
		pressedOffer = nil;
	end
	frame:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" and not IsMouseButtonDown("RightButton") then
			pressedOffer = AZS_CARDS;
		else
			CancelPress();
		end
	end);
	frame:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			local clicked = pressedOffer and pressedOffer == AZS_CARDS;
			CancelPress();
			if clicked then
				act();
			end
		end
	end);
	frame:HookScript("OnLeave", CancelPress);
	frame:HookScript("OnHide", CancelPress);
end

-- AzerothSurvivorsUI's buttons are text that lights up under the mouse; these wear the tooltip
-- border too, so they read as buttons beside the cards. `act` runs on a click. A button set off
-- (`button.off`, a reason for its tooltip) greys out, does not light up and takes no click.
local Skip;
local function PaintTrayButton(button, hover)
	local c = button.off and AZ.gray or hover and AZ.title or AZ.normal;
	button.text:SetTextColor(c[1], c[2], c[3]);
	if button.off then
		button:SetBackdropBorderColor(0.3, 0.3, 0.3, 1);
	elseif hover then
		button:SetBackdropBorderColor(1, 1, 1, 1);
	else
		button:SetBackdropBorderColor(AZ.ui[1], AZ.ui[2], AZ.ui[3], 1);
	end
end
local function TrayButton(name, act, parent, height)
	local button = CreateFrame("Button", name, parent or tray);
	-- Skip and Reroll: compact under the cards; a card's Banish lower still, under its card.
	button:SetHeight(height or 52);
	button:SetBackdrop(CARD_BACKDROP);
	button:SetBackdropColor(0.02, 0.02, 0.02, 1);
	local text = button:CreateFontString(nil, "OVERLAY");
	AzFont(text, 15, GameFontNormal);
	text:SetPoint("CENTER", button, "CENTER", 0, 0);
	button.text = text;
	PaintTrayButton(button, false);
	button:SetScript("OnEnter", function(self)
		self.hover = true;
		PaintTrayButton(self, true);
		if self.off then
			GameTooltip:SetOwner(self, "ANCHOR_TOP");
			GameTooltip:SetText(self.off, 1, 0.3, 0.3);
			GameTooltip:Show();
		end
	end);
	button:SetScript("OnLeave", function(self)
		self.hover = nil;
		PaintTrayButton(self, false);
		GameTooltip:Hide();
	end);
	-- after OnLeave, whose SetScript would drop the hook
	BindHandClick(button, function()
		if not button.off then
			act();
		end
	end);
	return button, text;
end

-- Set a tray button off with a reason, or on again (nil).
local function SetTrayButtonOff(button, reason)
	button.off = reason;
	PaintTrayButton(button, button.hover);
end
-- Skip a hand for gold (X), then Reroll (R), beside the spells.
local skipButton, skipText = TrayButton("AZSCardsSkip", function() Skip(); end);
local rerollButton, rerollText = TrayButton("AZSCardsReroll", function() Reroll(); end);
-- Banish (a perk): a card's spell, ring, trinket or amulet never comes again this run, and the hand is dealt anew. Each card
-- wears its own button under it (built with the cards); B banishes the focused card.
local Banish;

local function TraySlot(i)
	local slot = traySlots[i];
	if slot then
		return slot;
	end
	slot = CreateFrame("Frame", nil, tray);
	slot:SetWidth(TRAY_SLOT);
	slot:SetHeight(TRAY_SLOT);
	-- round as the cards' icons: SetPortraitToTexture takes the texture's name
	slot.icon = slot:CreateTexture("AZSCardsTraySlot" .. i, "ARTWORK");
	slot.icon:SetWidth(TRAY_SLOT);
	slot.icon:SetHeight(TRAY_SLOT);
	slot.icon:SetPoint("CENTER", slot, "CENTER", 0, 0);
	slot.ring, slot.mark = IconRim(slot, slot.icon, TRAY_SLOT);
	slot.rank = slot:CreateFontString(nil, "OVERLAY");
	AzFont(slot.rank, 13, NumberFontNormal);
	slot.rank:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
	slot.rank:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 6, -4);
	-- the light round the spell the focused card ranks up: the ring's glow in gold
	slot.mark:SetVertexColor(AZ.title[1], AZ.title[2], AZ.title[3]);
	traySlots[i] = slot;
	return slot;
end

local function SetRoundIcon(texture, path)
	if texture.azsCardIcon == path then return; end
	texture.azsCardIcon = path;
	if SetPortraitToTexture then
		SetPortraitToTexture(texture:GetName(), path);
	else
		texture:SetTexture(path);
		texture:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	end
end

-- A reroll is free while some are left, then costs gold (`rc`), which the hero must have.
local function CanReroll()
	return (AZS_CARDS.rr or 0) > 0 or (AZS_RUN.gold or 0) >= (AZS_CARDS.rc or 0);
end

-- A keyboard key's tag behind a button's words; none while the gamepad is in use, whose buttons the
-- hint bar shows (its B puts the cards away, so "[B]" on a Banish button would mislead).
function AZS.CardKeyTag(key, color)
	if AZS_PAD and AZS_PAD.active then
		return "";
	end
	return "   |cff" .. (color or "808080") .. "[" .. key .. "]|r";
end

-- The reroll button's words and state: free ones left, or the price, red and the button greyed
-- while the gold falls short. Runs as the cards fill and as the run's gold changes.
local function UpdateReroll()
	local cost = AZS_CARDS.rc or 0;
	if (AZS_CARDS.rr or 0) > 0 then
		rerollText:SetText(string.format(L["Reroll %d"], AZS_CARDS.rr) .. AZS.CardKeyTag("R"));
	elseif CanReroll() then
		rerollText:SetText(string.format(L["Reroll · %d gold"], cost) .. AZS.CardKeyTag("R"));
	else
		rerollText:SetText(string.format(L["Reroll · |cffff4040%d gold|r"], cost) .. AZS.CardKeyTag("R", "606060"));
	end
	SetTrayButtonOff(rerollButton, not CanReroll()
		and string.format(L["Not enough gold: %d of %d"], AZS_RUN.gold or 0, cost) or nil);
end

local function FillTray()
	local spells = AZS_CARDS.kind ~= "jewel";
	local known = spells and AZS_SPELLS or {};
	local n = spells and math.max(AZS_CARDS.slm or 0, table.getn(known)) or 0;
	local x = 0;
	if n > 0 then
		trayLabel:Show();
		-- the ring reaches past the icon, so each slot keeps it clear of its neighbours
		x = trayLabel:GetStringWidth() + 20;
	else
		trayLabel:Hide();
	end
	for i = 1, math.max(n, table.getn(traySlots)) do
		local slot = i <= n and TraySlot(i) or traySlots[i];
		local s = i <= n and known[i];
		if i > n then
			slot:Hide();
		else
			if slot.x ~= x then
				slot:ClearAllPoints();
				slot:SetPoint("LEFT", tray, "LEFT", x, 0);
				slot.x = x;
			end
			x = x + TRAY_SLOT + TRAY_GAP;
			local spell, rank, key = s and (s.spell or 0), s and s.rank, s and s.key;
			if not slot.painted or spell ~= slot.spell or rank ~= slot.spellRank or key ~= slot.key then
				slot.spell, slot.spellRank, slot.key = spell, rank, key;
				if s then
					local _, _, icon = GetSpellInfo(spell);
					slot.painted = icon ~= nil;
					SetRoundIcon(slot.icon, icon or "Interface\\Icons\\INV_Misc_QuestionMark");
					slot.icon:SetVertexColor(1, 1, 1, 1);
					slot.ring:SetVertexColor(AZ.ui[1], AZ.ui[2], AZ.ui[3]);
					slot.rank:SetText(rank);
				else
					slot.painted = true;
					SetRoundIcon(slot.icon, "Interface\\Buttons\\WHITE8X8");
					slot.icon:SetVertexColor(0, 0, 0, 0.6);
					slot.ring:SetVertexColor(0.4, 0.4, 0.4);
					slot.rank:SetText("");
				end
			end
			slot:Show();
		end
	end
	if n > 0 then
		x = x + 14;
	end
	-- a spell hand and a jewelry hand alike may be skipped for gold
	if AZS_CARDS.kind == "spell" or AZS_CARDS.kind == "jewel" then
		skipText:SetText(string.format(L["Skip |cffffffff+%d gold|r"], AZS_CARDS.sk or 0) .. AZS.CardKeyTag("X"));
		skipButton:SetWidth(math.max(136, skipText:GetStringWidth() + 42));
		skipButton:ClearAllPoints();
		skipButton:SetPoint("LEFT", tray, "LEFT", x, 0);
		skipButton:Show();
		x = x + skipButton:GetWidth() + 8;
	else
		skipButton:Hide();
	end
	UpdateReroll();
	rerollButton:SetWidth(math.max(136, rerollText:GetStringWidth() + 42));
	rerollButton:ClearAllPoints();
	rerollButton:SetPoint("LEFT", tray, "LEFT", x, 0);
	x = x + rerollButton:GetWidth();
	tray:SetWidth(x);
	-- the banishes left (`bn`), on a level-up or a jewelry hand: a button under each card, and the
	-- spells row moves down to make room for them
	local banishing = (AZS_CARDS.kind == "spell" or AZS_CARDS.kind == "jewel") and (AZS_CARDS.bn or 0) > 0;
	tray:ClearAllPoints();
	tray:SetPoint("TOP", cards, "TOP", 0, -(HEADER_H + CARD_H + (banishing and (BANISH_GAP + BANISH_H + BANISH_TRAY) or 18)));
end

local buttons = {};
local focus = 1;

-- The motion: a hand pops in card by card, a pick lifts the chosen card while the others fall
-- away, and the next stored level-up pops in only once the last hand has gone.
local STAGGER, IN_TIME, OUT_TIME, TEXT_TIME = 0.07, 0.32, 0.26, 0.15;
-- a new hand takes no pick pressed in its first this long, so a doubled key press does not pick
-- blind: the whole pop-in of a four-card hand (3 * STAGGER + IN_TIME), long enough that the pad's
-- A, pressed to jump as the level-up came, finds the cards still coming in
local PICK_GUARD = 0.55;
-- pickFrom: a pick key pressed before this moment is dropped (StartIntro sets it)
local anim = { mode = "idle", t = 0, fresh = false, picked = nil, pickFrom = 0 };
local lockUntil = 0;
local offerPending, trayPending = false, false;
local tipsPending = {};
local Animate, StartIntro, TapCheck;

-- A frame's offsets are in its own scale, so the centre is divided back out to scale in place.
local function Pose(b, scale, alpha, dy)
	if b.poseAlpha ~= alpha then
		b:SetAlpha(alpha);
		b.poseAlpha = alpha;
	end
	if b.poseScale ~= scale or b.poseX ~= b.hx or b.poseY ~= b.hy + dy then
		b:SetScale(scale);
		b:ClearAllPoints();
		b:SetPoint("CENTER", cards, "CENTER", b.hx / scale, (b.hy + dy) / scale);
		b.poseScale, b.poseX, b.poseY = scale, b.hx, b.hy + dy;
	end
end

-- keyed explicitly: after `[1] = …` the positional entries would start at 1 again and overwrite it
local RARITY_RGB = { [1] = { 0.28, 0.66, 0.41 }, [2] = { 0.34, 0.57, 0.83 }, [3] = { 0.66, 0.40, 0.79 }, [4] = { 0.88, 0.60, 0.26 } };

local function PaintCards()
	-- each card's Banish names the banishes left; the focused card's carries the key
	for i = 1, MAX_CARDS do
		buttons[i].banishText:SetText(string.format(L["Banish %d"], AZS_CARDS.bn or 0)
			.. (i == focus and AZS.CardKeyTag("B") or ""));
	end
	-- the known spell the focused card ranks up lights in the spells row
	local c = (AZS_CARDS.cards or {})[focus];
	for _, slot in ipairs(traySlots) do
		local on = c and AZS_CARDS.kind ~= "jewel" and slot.key and slot.key == c.key;
		if on then
			slot.mark:Show();
		else
			slot.mark:Hide();
		end
	end
end

local function Focus(i)
	if not offerPending and anim.mode ~= "out" and focus ~= i and buttons[i] and buttons[i]:IsShown() then
		focus = i;
		PaintCards();
	end
end

-- The focus light: while a card has the focus its frame breathes as a light in the card's colour
-- and sheds sparks. The light is the frame band's own shape (Media\card-rim-light, cut by
-- tools/art/card-light-art.py) stretched over the card and AURA_ROOM round it; its strength swings from
-- AURA_LOW by AURA_SWING once every AURA_PERIOD seconds. A spark lives SPARK_LIFE seconds on the
-- middle of the band (SPARK_BAND wide), within SPARK_STRAY of it, and rises SPARK_RISE on the way.
local AURA_ROOM, AURA_LOW, AURA_SWING, AURA_PERIOD = 28, 0.20, 0.30, 2.2;
local SPARKS, SPARK_LIFE, SPARK_RISE, SPARK_BAND, SPARK_STRAY = 10, 1.3, 22, 17, 8;
-- how far the light and the sparks lean from the rim's colour to white
local AURA_WHITE, SPARK_WHITE = 0.12, 0.7;

local function Lighten(rgb, k)
	return rgb[1] + (1 - rgb[1]) * k, rgb[2] + (1 - rgb[2]) * k, rgb[3] + (1 - rgb[3]) * k;
end

-- A point on the middle of the frame band, `u` (0..1) of the way round from the top left corner:
-- its place from the card's top left, y down.
local function RimPoint(u)
	local inset = SPARK_BAND / 2;
	local w, h = CARD_W - 2 * inset, CARD_H - 2 * inset;
	local s = u * 2 * (w + h);
	if s < w then
		return inset + s, inset;
	elseif s < w + h then
		return CARD_W - inset, inset + s - w;
	elseif s < 2 * w + h then
		return CARD_W - inset - (s - w - h), CARD_H - inset;
	end
	return inset, CARD_H - inset - (s - 2 * w - h);
end

-- 0..1, the same for the same pair: a spark keeps one place and size for a life.
local function Scatter(a, b)
	local v = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
	return v - math.floor(v);
end

-- A card's focus light at `strength` (the focus as the rim eases it, 0..1) and the clock `now`.
local function FocusLight(b, strength, now)
	if strength <= 0 then
		if b.aura:IsShown() then
			b.aura:Hide();
			for _, spark in ipairs(b.sparks) do
				spark:Hide();
			end
		end
		return;
	end
	b.aura:SetAlpha((AURA_LOW + AURA_SWING * (0.5 - 0.5 * math.cos(now * 2 * math.pi / AURA_PERIOD))) * strength);
	b.aura:Show();
	for n, spark in ipairs(b.sparks) do
		local cycle = now / SPARK_LIFE + n / SPARKS;
		local life = math.floor(cycle);
		local age = cycle - life;
		local swell = math.sin(math.pi * age);
		local size = (12 + 16 * Scatter(n + 31, life)) * swell ^ 0.7;
		if size < 1 then
			spark:Hide();
		else
			local x, y = RimPoint(Scatter(n, life));
			x = x + (Scatter(n + 7, life) - 0.5) * 2 * SPARK_STRAY;
			y = y + (Scatter(n + 13, life) - 0.5) * 2 * SPARK_STRAY - SPARK_RISE * age;
			spark:SetWidth(size);
			spark:SetHeight(size);
			spark:SetPoint("CENTER", b, "TOPLEFT", x, -y);
			spark:SetAlpha(math.min(1, 1.2 * swell) * strength);
			spark:Show();
		end
	end
end

for i = 1, MAX_CARDS do
	local b = CreateFrame("Button", "AZSCard" .. i, cards);
	b:SetWidth(CARD_W);
	b:SetHeight(CARD_H);
	-- the card's centre against the frame's: its top HEADER_H below the frame's top
	b.hx = (i - 2) * (CARD_W + CARD_GAP);
	b.hy = FRAME_H / 2 - HEADER_H - CARD_H / 2;
	b:SetPoint("CENTER", cards, "CENTER", b.hx, b.hy);
	b:SetID(i);
	BindHandClick(b, function()
		AZS_PickCard(i);
	end);
	b:SetScript("OnEnter", function(self)
		Focus(self:GetID());
	end);
	-- its Banish under the card, in the tray buttons' look; it moves and fades with the card. The
	-- mouse over it focuses the card, as over the card itself.
	b.banish, b.banishText = TrayButton("AZSCard" .. i .. "Banish", function() Banish(i); end, b, BANISH_H);
	b.banish:SetWidth(CARD_W - 60);
	b.banish:SetPoint("TOP", b, "BOTTOM", 0, -BANISH_GAP);
	b.banish:HookScript("OnEnter", function() Focus(i); end);
	b.banish:Hide();
	b.art = b:CreateTexture(nil, "BACKGROUND");
	b.art:SetAllPoints(b);
	b.art:SetVertexColor(CARD_ART_TINT, CARD_ART_TINT, CARD_ART_TINT);
	b.rim = {};
	b.rimGlow = {};
	for pass, inset in ipairs(RIM_WIDTHS) do
		local edges = pass == #RIM_WIDTHS and b.rimGlow or b.rim;
		-- Full-length strips overlap softly around the bevel, including the chamfered corners.
		local regions = {
			{ 0, 1, 0, inset, "VERTICAL", 0, 1 },
			{ 0, 1, 1 - inset, 1, "VERTICAL", 1, 0 },
			{ 0, inset, 0, 1, "HORIZONTAL", 1, 0 },
			{ 1 - inset, 1, 0, 1, "HORIZONTAL", 0, 1 },
		};
		for _, region in ipairs(regions) do
			local left, right, top, bottom, direction, start, finish = unpack(region);
			local edge = b:CreateTexture(nil, "BORDER");
			edge:SetPoint("TOPLEFT", b, "TOPLEFT", left * CARD_W, -top * CARD_H);
			edge:SetPoint("BOTTOMRIGHT", b, "TOPLEFT", right * CARD_W, -bottom * CARD_H);
			edge:SetTexCoord(left, right, top, bottom);
			edge:SetBlendMode("ADD");
			edge:SetGradientAlpha(direction, 1, 1, 1, start, 1, 1, 1, finish);
			table.insert(edges, edge);
		end
	end
	-- A slight neutral reflection follows focus without washing out the slate.
	b.glow = b:CreateTexture(nil, "BORDER");
	b.glow:SetAllPoints(b);
	b.glow:SetVertexColor(CARD_ART_TINT, CARD_ART_TINT, CARD_ART_TINT);
	b.glow:SetBlendMode("ADD");
	b.glow:SetAlpha(0);
	-- The halo is aligned to the three inset gems in the lower-right corner of the card art.
	b.crystalGlow = b:CreateTexture(nil, "BORDER", nil, 1);
	b.crystalGlow:SetTexture(CARD_MEDIA .. "card-crystal-glow");
	b.crystalGlow:SetWidth(100);
	b.crystalGlow:SetHeight(104);
	b.crystalGlow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0);
	b.crystalGlow:SetBlendMode("ADD");
	b.crystalGlow:Hide();
	-- The focus light and its sparks: added on the rim's layer, so under the pennant and the card's
	-- contents.
	b.aura = b:CreateTexture(nil, "BORDER");
	b.aura:SetTexture(CARD_MEDIA .. "card-rim-light");
	b.aura:SetPoint("TOPLEFT", b, "TOPLEFT", -AURA_ROOM, AURA_ROOM);
	b.aura:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", AURA_ROOM, -AURA_ROOM);
	b.aura:SetBlendMode("ADD");
	b.aura:Hide();
	b.sparks = {};
	for n = 1, SPARKS do
		local spark = b:CreateTexture(nil, "BORDER");
		spark:SetTexture(CARD_MEDIA .. "card-spark");
		spark:SetBlendMode("ADD");
		spark:Hide();
		b.sparks[n] = spark;
	end
	b.pennant = b:CreateTexture(nil, "ARTWORK");
	b.pennant:SetTexture(CARD_MEDIA .. "card-pennant");
	b.pennant:SetWidth(46);
	b.pennant:SetHeight(60);
	b.pennant:SetPoint("TOPLEFT", b, "TOPLEFT", 19, 0);
	-- Draw the card contents above the focus light.
	local face = CreateFrame("Frame", nil, b);
	face:SetWidth(CARD_W);
	face:SetHeight(CARD_H);
	face:SetPoint("CENTER", b, "CENTER", 0, 0);
	face:SetFrameLevel(b:GetFrameLevel() + 1);
	-- The shortcut sits on the upper-left pennant.
	-- Below the icon come the rarity in spaced capitals, the name, a grey line under
	-- it, a rule, what it does and gives, and at the foot under a rule what it takes.
	local number = b:CreateFontString(nil, "OVERLAY");
	AzFont(number, 13, GameFontHighlightSmall);
	number:SetTextColor(AZ.offwhite[1], AZ.offwhite[2], AZ.offwhite[3]);
	number:SetPoint("CENTER", b.pennant, "CENTER", 0, 5);
	number:SetText(i);
	-- The bevel under the square icon takes its gold from the card's focus edge.
	b.icon = face:CreateTexture("AZSCard" .. i .. "Icon", "ARTWORK");
	b.icon:SetWidth(ICON_SIZE);
	b.icon:SetHeight(ICON_SIZE);
	b.icon:SetPoint("CENTER", face, "TOP", 0, -ICON_TOP);
	local socket = face:CreateTexture(nil, "BORDER");
	socket:SetTexture("Interface\\Buttons\\WHITE8X8");
	socket:SetGradientAlpha("VERTICAL", 0.17, 0.14, 0.12, 1, 0.42, 0.36, 0.28, 1);
	socket:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -3, 3);
	socket:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 3, -3);
	local rarity = face:CreateFontString(nil, "OVERLAY");
	AzFont(rarity, 11, GameFontNormalSmall);
	rarity:SetPoint("TOP", b.icon, "BOTTOM", 0, -RARITY_GAP);
	b.rarityText = rarity;
	local title = face:CreateFontString(nil, "OVERLAY");
	AzFont(title, NAME_SIZE, GameFontNormalLarge);
	title:SetPoint("TOP", rarity, "BOTTOM", 0, -NAME_GAP);
	title:SetWidth(CARD_W - 32);
	b.title = title;
	local sub = face:CreateFontString(nil, "OVERLAY");
	AzFont(sub, 13, GameFontHighlightSmall);
	sub:SetTextColor(AZ.gray[1], AZ.gray[2], AZ.gray[3]);
	sub:SetPoint("TOP", title, "BOTTOM", 0, -4);
	b.sub = sub;
	-- the rule between the name and the text: bright in the middle, fading out to both ends; two
	-- halves meeting under the name, as a texture takes one gradient (SetRule paints them)
	local rule = face:CreateTexture(nil, "ARTWORK");
	rule:SetTexture("Interface\\Buttons\\WHITE8X8");
	rule:SetHeight(1);
	rule:SetWidth((CARD_W - 50) / 2);
	rule:SetPoint("TOPRIGHT", sub, "BOTTOM", 0, -RULE_GAP);
	local ruleRight = face:CreateTexture(nil, "ARTWORK");
	ruleRight:SetTexture("Interface\\Buttons\\WHITE8X8");
	ruleRight:SetHeight(1);
	ruleRight:SetWidth((CARD_W - 50) / 2);
	ruleRight:SetPoint("TOPLEFT", sub, "BOTTOM", 0, -RULE_GAP);
	b.rule, b.ruleRight = rule, ruleRight;
	-- Over the icon, what the spell does once taken (the server's AZSCARDTIP), in a tooltip. Its
	-- own frame takes the mouse there, so it focuses and picks the card as the card does.
	local tipArea = CreateFrame("Frame", nil, face);
	tipArea:SetWidth(ICON_SIZE + 12);
	tipArea:SetHeight(ICON_SIZE + 12);
	tipArea:SetPoint("CENTER", b.icon, "CENTER", 0, 0);
	tipArea:EnableMouse(true);
	tipArea:SetScript("OnEnter", function(self)
		if offerPending or anim.mode == "out" then return; end
		Focus(i);
		local tip = AZS_CARDS.tips and AZS_CARDS.tips[i];
		if not tip or tip == "" then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetText(b.title:GetText() or "", 1, 1, 1);
		GameTooltip:AddLine(tip, AZ.offwhite[1], AZ.offwhite[2], AZ.offwhite[3], true);
		GameTooltip:Show();
	end);
	tipArea:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	BindHandClick(tipArea, function()
		GameTooltip:Hide();
		AZS_PickCard(i);
	end);
	-- what it does (a new spell's description) or what the pick moves (the stat's name, its value
	-- before and after), under the rule
	local detail = face:CreateFontString(nil, "OVERLAY");
	AzFont(detail, 13, GameFontHighlight);
	detail:SetTextColor(AZ.offwhite[1], AZ.offwhite[2], AZ.offwhite[3]);
	-- the same room under the 1 px rule as over it
	detail:SetPoint("TOP", sub, "BOTTOM", 0, -(2 * RULE_GAP + 1));
	detail:SetWidth(CARD_W - 58);
	detail:SetSpacing(3);
	b.detail = detail;
	-- the card's own bonus, "+8% area", the number green
	local text = face:CreateFontString(nil, "OVERLAY");
	AzFont(text, 15, GameFontHighlight);
	text:SetTextColor(1, 1, 1);
	text:SetPoint("TOP", detail, "BOTTOM", 0, -8);
	text:SetWidth(CARD_W - 58);
	text:SetSpacing(2);
	b.label = text;
	-- at the foot, under a rule: the slot the pick takes, or what it grows
	local note = face:CreateFontString(nil, "OVERLAY");
	AzFont(note, 12, GameFontDisableSmall);
	note:SetTextColor(AZ.gray[1], AZ.gray[2], AZ.gray[3]);
	note:SetPoint("BOTTOM", face, "BOTTOM", -26, NOTE_INSET);
	note:SetWidth(CARD_W - 104);
	b.note = note;
	local footRule = face:CreateTexture(nil, "ARTWORK");
	footRule:SetTexture("Interface\\Buttons\\WHITE8X8");
	footRule:SetVertexColor(1, 1, 1, 0.12);
	footRule:SetHeight(1);
	footRule:SetPoint("BOTTOMLEFT", note, "TOPLEFT", 0, FOOT_RULE_GAP);
	footRule:SetPoint("BOTTOMRIGHT", note, "TOPRIGHT", 0, FOOT_RULE_GAP);
	-- A long name or bonus (a reworked spell's "dying foes explode ...", an amulet that remakes a
	-- spell) ran over the foot's rule and its note. Fit shrinks the texts between the rule under the
	-- name and the foot, then the name, a point at a time (11 is the smallest font there is), then
	-- packs the lines and gaps, then shrinks the name on, until they end above the note; short
	-- cards keep the full sizes. shortcut: past the last step the text still runs on, as no font
	-- is smaller; shorten that card's lines then.
	b.Fit = function()
		local tight = false;
		local function H(fs)
			return fs.GetStringHeight and fs:GetStringHeight() or fs:GetHeight() or 0;
		end
		local function Set(nameSize, detailSize, labelSize)
			AzFont(title, nameSize, GameFontNormalLarge);
			AzFont(detail, detailSize, GameFontHighlight);
			AzFont(text, labelSize, GameFontHighlight);
			detail:SetSpacing(tight and 0 or detailSize >= 12 and 3 or 2);
			text:SetSpacing(tight and 0 or labelSize >= 13 and 2 or 1);
			text:ClearAllPoints();
			text:SetPoint("TOP", detail, "BOTTOM", 0, tight and -4 or -8);
		end
		local function Fits()
			-- the name's top from the face's top (icon, its gap, the rarity, its gap), the stack under
			-- it, and the room left above the note at the foot, which may wrap to two lines
			local top = ICON_TOP + ICON_SIZE / 2 + RARITY_GAP + H(rarity) + NAME_GAP;
			local used = H(title) + 4 + H(sub) + 2 * RULE_GAP + 1 + H(detail) + (tight and 4 or 8) + H(text);
			local foot = NOTE_INSET + H(note) + FOOT_RULE_GAP + (tight and 2 or 6);
			return top + used <= CARD_H - foot;
		end
		local nameSize, detailSize, labelSize = NAME_SIZE, 13, 15;
		Set(nameSize, detailSize, labelSize);
		while not Fits() do
			if labelSize > 11 or detailSize > 11 then
				labelSize = math.max(11, labelSize - 1);
				detailSize = math.max(11, detailSize - 1);
			elseif nameSize > 16 then
				nameSize = nameSize - 1;
			elseif not tight then
				tight = true;
			elseif nameSize > 14 then
				nameSize = nameSize - 1;
			else
				break;
			end
			Set(nameSize, detailSize, labelSize);
		end
	end
	-- faded apart from the card, so no text is seen while a scale re-lays it out
	b.texts = { number, rarity, title, sub, rule, ruleRight, detail, text, note, footRule };
	buttons[i] = b;
end

-- Commands that the server answers with the next AZSCARDS line wait while a hand moves.
local function Busy()
	return offerPending or anim.mode == "out" or GetTime() < lockUntil;
end

local function Pick(i)
	Focus(i);
	anim.picked = i;
	-- held until the next hand pops in; a second at most should the answer be lost
	lockUntil = GetTime() + 1;
	Send("pick " .. i);
end

-- Picking a new amulet while one is worn asks first. The panel shows the worn piece at the
-- left and the new one at the right, with Replace (Enter) and Keep (Esc) underneath.
local CONFIRM_W, CONFIRM_H, CONFIRM_ICON = 440, 290, 56;
local confirm = CreateFrame("Frame", "AZSReplaceConfirm", cards);
confirm:SetAllPoints(UIParent);
confirm:SetFrameLevel(cards:GetFrameLevel() + 40);
confirm:EnableMouse(true);
confirm:Hide();
local confirmDim = confirm:CreateTexture(nil, "BACKGROUND");
confirmDim:SetTexture(0, 0, 0, 0.55);
confirmDim:SetAllPoints(confirm);
local panel = CreateFrame("Frame", nil, confirm);
panel:SetWidth(CONFIRM_W);
panel:SetHeight(CONFIRM_H);
panel:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
panel:SetBackdrop(CARD_BACKDROP);
panel:SetBackdropColor(0.02, 0.02, 0.02, 1);
-- the border in its own colours, as AzerothSurvivorsUI's tooltips wear it: no rarity on it
panel:SetBackdropBorderColor(1, 1, 1, 1);
local confirmPill = CreateFrame("Frame", nil, panel);
confirmPill:SetHeight(20);
confirmPill:SetPoint("TOP", panel, "TOP", 0, -24);
confirmPill:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 });
confirmPill:SetBackdropColor(0.55, 0.08, 0.04, 1);
confirmPill:SetBackdropBorderColor(1, 0.35, 0.2, 1);
local confirmPillText = confirmPill:CreateFontString(nil, "OVERLAY");
AzFont(confirmPillText, 11, GameFontNormalSmall);
confirmPillText:SetTextColor(1, 0.9, 0.85);
confirmPillText:SetPoint("CENTER", confirmPill, "CENTER", 0, 0);
confirmPillText:SetText(Spaced(L["For good"]));
confirmPill:SetWidth(confirmPillText:GetStringWidth() + 24);
local confirmTitle = panel:CreateFontString(nil, "OVERLAY");
AzFont(confirmTitle, 24, GameFontNormalHuge);
confirmTitle:SetTextColor(AZ.title[1], AZ.title[2], AZ.title[3]);
confirmTitle:SetPoint("TOP", confirmPill, "BOTTOM", 0, -10);
confirmTitle:SetText(L["Replace your amulet?"]);

-- One side of the swap: the piece round in its ring, its name in its rarity's colour, a line under.
local function ConfirmSide(x, name)
	local icon = panel:CreateTexture(name, "ARTWORK");
	icon:SetWidth(CONFIRM_ICON);
	icon:SetHeight(CONFIRM_ICON);
	icon:SetPoint("CENTER", panel, "TOP", x, -138);
	local ring = IconRim(panel, icon, CONFIRM_ICON);
	local label = panel:CreateFontString(nil, "OVERLAY");
	AzFont(label, 14, GameFontNormal);
	label:SetPoint("TOP", icon, "BOTTOM", 0, -18);
	label:SetWidth(170);
	local note = panel:CreateFontString(nil, "OVERLAY");
	AzFont(note, 12, GameFontHighlightSmall);
	note:SetPoint("TOP", label, "BOTTOM", 0, -3);
	note:SetWidth(170);
	return { icon = icon, ring = ring, label = label, note = note };
end
local worn = ConfirmSide(-105, "AZSReplaceConfirmWorn");
local taken = ConfirmSide(105, "AZSReplaceConfirmNew");
-- the worn piece's line red, as it is the one that goes; the new one's green
worn.note:SetTextColor(1, 0.35, 0.2);
taken.note:SetTextColor(0.12, 1, 0);
local arrow = panel:CreateFontString(nil, "OVERLAY");
AzFont(arrow, 30, GameFontNormalHuge);
arrow:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
arrow:SetPoint("CENTER", panel, "TOP", 0, -138);
arrow:SetText("»");

local confirmAt = nil;
local confirmT = 0;
local ConfirmKeep, ConfirmReplace;

-- `name`: the engine sends the pick Replace confirms only for a click on the frame of that name
-- (survivors-sim `game/playcheck.rs` `answers`).
local function ConfirmButton(name, text, key, x, act)
	local button = CreateFrame("Button", name, panel);
	button:SetWidth(170);
	button:SetHeight(54);
	button:SetPoint("BOTTOM", panel, "BOTTOM", x, 18);
	button:SetBackdrop(CARD_BACKDROP);
	button:SetBackdropColor(0.02, 0.02, 0.02, 1);
	button:SetBackdropBorderColor(AZ.ui[1], AZ.ui[2], AZ.ui[3], 1);
	local label = button:CreateFontString(nil, "OVERLAY");
	AzFont(label, 16, GameFontNormalLarge);
	label:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
	label:SetPoint("CENTER", button, "CENTER", 0, 0);
	button.PaintKey = function()
		label:SetText(text .. AZS.CardKeyTag(key));
	end;
	button.PaintKey();
	button:SetScript("OnEnter", function(self)
		label:SetTextColor(AZ.title[1], AZ.title[2], AZ.title[3]);
		self:SetBackdropBorderColor(1, 1, 1, 1);
	end);
	button:SetScript("OnLeave", function(self)
		label:SetTextColor(AZ.normal[1], AZ.normal[2], AZ.normal[3]);
		self:SetBackdropBorderColor(AZ.ui[1], AZ.ui[2], AZ.ui[3], 1);
	end);
	BindHandClick(button, act);
	return button;
end
ConfirmButton("AZSReplaceConfirmKeep", L["Keep"], "Esc", -95, function() ConfirmKeep(); end);
ConfirmButton("AZSReplaceConfirmReplace", "|cffff6a40" .. L["Replace"] .. "|r", "Enter", 95, function() ConfirmReplace(); end);

local function ReplacedAmulet(i)
	local c = (AZS_CARDS.cards or {})[i];
	if AZS_CARDS.kind ~= "jewel" or not c or c.mode ~= "amulet" then
		return nil;
	end
	for _, g in ipairs(AZS_GEAR or {}) do
		if g.slot == "amulet" then
			return g;
		end
	end
	return nil;
end

local function ConfirmIcon(side, icon)
	SetRoundIcon(side.icon, "Interface\\Icons\\" .. ((icon and icon ~= "") and icon or "INV_Misc_QuestionMark"));
end

local function OpenConfirm(i, g)
	local c = AZS_CARDS.cards[i];
	ConfirmIcon(worn, g.icon);
	worn.label:SetText(string.format("|c%s%s|r", RARITY_COLOR[g.rarity] or "ffffffff", g.name or ""));
	worn.note:SetText(L["Lost for good"]);
	ConfirmIcon(taken, c.icon);
	taken.label:SetText(string.format("|c%s%s|r", RARITY_COLOR[c.rarity] or "ffffffff", c.name or ""));
	taken.note:SetText(L["Worn from now on"]);
	confirmAt = i;
	confirmT = 0;
	confirm:SetAlpha(0);
	confirm:Show();
end

local function CloseConfirm()
	confirmAt = nil;
	confirm:Hide();
end

ConfirmKeep = function()
	CloseConfirm();
end

ConfirmReplace = function()
	local i = confirmAt;
	CloseConfirm();
	if i and not Busy() and buttons[i]:IsShown() then
		Pick(i);
	end
end

-- it comes up quickly, from a little smaller
confirm:SetScript("OnUpdate", function(self, elapsed)
	confirmT = math.min(1, confirmT + elapsed / 0.16);
	local u = 1 - (1 - confirmT) * (1 - confirmT);
	self:SetAlpha(u);
	panel:SetScale(0.94 + 0.06 * u);
end);

function AZS_PickCard(i)
	if Busy() or confirmAt or not (buttons[i] and buttons[i]:IsShown()) then
		return;
	end
	local replaced = ReplacedAmulet(i);
	if replaced then
		Focus(i);
		OpenConfirm(i, replaced);
		return;
	end
	Pick(i);
end

-- The artwork fills the square, with the stock icon's baked-in outer edge cropped off.
local function SetCardIcon(b, icon)
	local path = string.find(icon, "\\", 1, true) and icon or ("Interface\\Icons\\" .. icon);
	if b.iconPath == path then return; end
	b.iconPath = path;
	b.icon:SetTexture(path);
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
end

-- by slot: the compare's line with none worn, and its head over a new piece's slot (whole
-- sentences for the translation)
local SLOT_NAME = {
	ring = { L["You wear no ring yet."], L["Your rings now:"] },
	trinket = { L["You wear no trinket yet."], L["Your trinkets now:"] },
	amulet = { L["You wear no amulet yet."], L["Your amulets now:"] },
};

-- A worn piece for the compare: its name in its rarity's colour over what it gives now.
local function WornLines(g)
	local name = string.format("|c%s%s|r", RARITY_COLOR[g.rarity] or "ffffffff", g.name or g.bonus or "");
	if g.slot == "amulet" then
		name = name .. "\n|cff999999" .. string.format(L["Rank %d"], tonumber(g.amount) or 1) .. "|r";
	end
	return name .. "\n" .. (string.gsub(g.text or "", " · ", "\n"));
end

-- What a jewelry card is held against while Shift is down: the piece it grows, the amulet it
-- replaces or empowers, or the pieces now in the slot it takes.
local function CompareText(c)
	local slot = c.slot;
	if not SLOT_NAME[slot] then
		return nil;
	end
	local gear = AZS_GEAR or {};
	local lines = {};
	for i = 1, table.getn(gear) do
		local g = gear[i];
		if g.slot == slot and (c.mode ~= "grow" or g.name == c.name) then
			table.insert(lines, WornLines(g));
		end
	end
	if table.getn(lines) == 0 then
		return "|cff999999" .. SLOT_NAME[slot][1] .. "|r";
	end
	local head = c.mode == "new" and SLOT_NAME[slot][2] or L["You wear now:"];
	return "|cffffd100" .. head .. "|r\n" .. table.concat(lines, "\n\n");
end

-- Shift held (the gamepad's LT, `AZS.padCompare`, Controller.lua) swaps each jewelry card's detail and note for the worn piece it is held against.
local comparing = false;
local function ShowCompare(on)
	comparing = on;
	for i = 1, MAX_CARDS do
		local b = buttons[i];
		if b.compare and on then
			b.saved = b.saved or { b.detail:GetText(), b.note:GetText() };
			b.detail:SetText(b.compare);
			b.note:SetText("");
		elseif b.saved then
			b.detail:SetText(b.saved[1]);
			b.note:SetText(b.saved[2]);
			b.saved = nil;
		end
		if b:IsShown() then
			b.Fit();
		end
	end
end

-- A spell new to the hero says on its card what it does: its description
-- (AZSCARDTIP) in the detail, where a known spell shows its totals. The description comes just
-- after the cards, so this runs both as they fill and as it comes in.
local function ShowNewSpellTip(i)
	local c = (AZS_CARDS.cards or {})[i];
	local tip = AZS_CARDS.tips and AZS_CARDS.tips[i];
	if AZS_CARDS.kind ~= "jewel" and c and c.new == 1 and tip and tip ~= "" then
		local detail = buttons[i].detail;
		if detail:GetText() ~= tip then
			detail:SetText(tip);
			return true;
		end
	end
end

-- The rule under the name in the rarity's colour, full in the middle and gone at both ends.
local RULE_ALPHA = 0.42;
local function SetRule(b, rgb)
	SetFade(b.rule, b.ruleRight, rgb, RULE_ALPHA);
end

-- A card's own bonus: the number green, the words white ("+8%" "area").
local function BonusLine(text)
	local amount, words = string.match(text, "^(%S+)%s+(.+)$");
	if not amount then
		return text;
	end
	return string.format("|cff1eff00%s|r %s", amount, words);
end

-- The rarity's colour for the label and accents.
local function RarityRGB(rarity)
	return RARITY_RGB[rarity or 0] or AZ.ui;
end

-- The line of keys under the cards; blank while the gamepad is in use.
local function PaintFooter()
	local list = AZS_CARDS.cards or {};
	local keys = table.getn(list) > 3 and "1 2 3 4" or "1 2 3";
	if AZS_CARDS.kind == "jewel" then
		footer:SetText(AZS_PadCardKeys and AZS_PadCardKeys(true) or keys .. L[" picks   ·   hold Shift to compare with what you wear"]);
	elseif list[1] then
		footer:SetText(AZS_PadCardKeys and AZS_PadCardKeys(false) or keys .. L[" picks   ·   Esc later"]);
	else
		footer:SetText("");
	end
end

-- The player took up the gamepad or put it down: the cards up change their key tags with it.
if AZS_PAD and AZS_PAD.OnDevice then
	AZS_PAD.OnDevice(function()
		AZS.padCompare = nil;
		AZSReplaceConfirmKeep.PaintKey();
		AZSReplaceConfirmReplace.PaintKey();
		if cards:IsShown() then
			FillTray();
			PaintCards();
			PaintFooter();
		end
	end);
end

local function FillCards()
	comparing = false;
	AZS.padCompare = nil;
	for i = 1, MAX_CARDS do
		buttons[i].saved = nil;
	end
	local list = AZS_CARDS.cards or {};
	local jewel = AZS_CARDS.kind == "jewel";
	-- the hand's cards side by side round the middle, three or Opening Hand's four
	local count = math.max(1, math.min(MAX_CARDS, table.getn(list)));
	local width = count * CARD_W + (count - 1) * CARD_GAP;
	if cards:GetWidth() ~= width then cards:SetWidth(width); end
	for i = 1, MAX_CARDS do
		buttons[i].hx = (i - (count + 1) / 2) * (CARD_W + CARD_GAP);
	end
	if jewel then
		SetPill(AZS_CARDS.src == "cache" and L["Cache"] or AZS_CARDS.src == "guardian" and L["Guardian"]
			or AZS_CARDS.src == "cursed" and L["Cursed"] or L["Treasure"]);
		header:SetText(AZS_CARDS.src == "cache" and L["A Battleground Cache!"]
			or AZS_CARDS.src == "guardian" and L["A Guardian Falls!"]
			or AZS_CARDS.src == "cursed" and L["A Cursed Chest!"] or L["Treasure!"]);
		subheader:SetText(L["Choose a ring, a trinket or an amulet."]);
	else
		SetPill(string.format(L["Level %d"], AZS_CARDS.lvl or AZS_RUN.lvl or 1));
		header:SetText(L["Level Up!"]);
		-- a late joiner's catch-up hand counts several level-ups (`x`): the spell picked rises as
		-- many ranks, a skip pays for them all
		local bundle = AZS_CARDS.x or 1;
		if not list[1] then
			subheader:SetText("");
		elseif bundle > 1 then
			subheader:SetText(string.format(L["Catching up: each pick counts as %d level-ups."], bundle));
		else
			subheader:SetText(L["Choose a spell. Its rarity decides how strong it is."]);
		end
	end
	FillTray();
	-- the cards' Banish buttons, with banishes left: on every card of a level-up hand, on the
	-- pieces and amulets of a jewelry hand (Gold and Empower hold nothing to banish)
	local banishing = (AZS_CARDS.bn or 0) > 0;
	for i = 1, MAX_CARDS do
		local card = list[i];
		if banishing and (not jewel or (card and card.mode ~= "gold" and card.mode ~= "empower")) then
			buttons[i].banish:Show();
		else
			buttons[i].banish:Hide();
		end
	end
	PaintFooter();
	for i = 1, MAX_CARDS do
		local c = list[i];
		local b = buttons[i];
		b.hasOffer = c ~= nil;
		b.fitPending = b.hasOffer;
		local rarity = c and c.rarity;
		local style = CARD_STYLE[rarity] or CARD_STYLE[0];
		b.rimFocus = nil;
		local rgb = RarityRGB(rarity);
		if b.cardStyle ~= style then
			b.cardStyle = style;
			local art = CARD_MEDIA .. "card-frame-" .. style[1];
			local rim = RIM_RGB[rarity] or RIM_RGB[0];
			b.art:SetTexture(art);
			b.glow:SetTexture(art);
			for _, edge in ipairs(b.rim) do
				edge:SetTexture(art);
				edge:SetVertexColor(rim[1], rim[2], rim[3]);
			end
			for _, edge in ipairs(b.rimGlow) do
				edge:SetTexture(art);
				edge:SetVertexColor(rim[1], rim[2], rim[3]);
			end
			b.pennant:SetVertexColor(style[2] / 255, style[3] / 255, style[4] / 255);
			b.aura:SetVertexColor(Lighten(rim, AURA_WHITE));
			for _, spark in ipairs(b.sparks) do
				spark:SetVertexColor(Lighten(rim, SPARK_WHITE));
			end
		end
		if c and not jewel then
			-- Leave a little headroom in the glow so the facets stay visible.
			b.crystalGlow:SetVertexColor(
				0.06 + 0.94 * math.sqrt(style[2] / 255),
				0.06 + 0.94 * math.sqrt(style[3] / 255),
				0.06 + 0.94 * math.sqrt(style[4] / 255));
			b.crystalGlow:Show();
		else
			b.crystalGlow:Hide();
		end
		b.rarityText:SetTextColor(rgb[1], rgb[2], rgb[3]);
		if c and jewel then
			-- The server words the card: the piece's name, what it gives, for
			-- a worn piece or amulet what it grows from and to, and which slot it takes.
			local kind = c.mode == "amulet" and L["New amulet"] or c.mode == "empower" and L["Empower"]
				or c.mode == "grow" and L["Upgrade"] or c.mode == "gold" and "" or L["New piece"];
			b.rarityText:SetText(c.mode == "gold" and "" or Spaced(RARITY[c.rarity] or ""));
			b.title:SetText(string.format("|c%s%s|r", CARD_TITLE, c.name or ""));
			b.sub:SetText(kind);
			local new = c.mode ~= "grow" and c.mode ~= "empower" and c.mode ~= "gold";
			local shade = new and AZ.title or AZ.gray;
			b.sub:SetTextColor(shade[1], shade[2], shade[3]);
			SetRule(b, rgb);
			SetCardIcon(b, (c.icon and c.icon ~= "" and c.icon) or "INV_Misc_QuestionMark");
			-- an upgrade shows what it grows from and to above, not the step between; a proc
			-- piece moves no stat, so its upgrade shows what it does at the worth it grows to
			local lines = {};
			if c.mode ~= "grow" or (c.detail or "") == "" then
				for part in string.gmatch(c.effect or "", "[^,]+") do
					table.insert(lines, BonusLine((string.gsub(part, "^%s+", ""))));
				end
			end
			b.label:SetText(table.concat(lines, "\n"));
			-- the detail: each stat the pick moves, `name=before=after=way` joined by "^"
			local changes = {};
			for entry in string.gmatch(c.detail or "", "[^%^]+") do
				local name, from, to, way = string.match(entry, "^(.-)=(.-)=(.-)=(.)$");
				if name then
					table.insert(changes, ChangeLines(name, from, to, way));
				end
			end
			b.detail:SetText(table.concat(changes, "\n"));
			-- what the pick throws away stands out from the grey note
			local note = string.gsub(c.note or "", "^Replaces (.-) for good$",
				"|cffff6020Replaces|r |cffffffff%1|r |cffff6020for good|r");
			note = string.gsub(note, "^Ersetzt (.-) endgültig$", "|cffff6020Ersetzt|r |cffffffff%1|r |cffff6020endgültig|r");
			b.note:SetText(note);
			b.compare = CompareText(c);
			b:Show();
		elseif c then
			local _, _, icon = GetSpellInfo(c.spell or 0);
			local name = AZS_SpellName(c.spell or 0);
			local rank = tonumber(c.rank) or 1;
			b.rarityText:SetText(Spaced(RARITY[c.rarity] or ""));
			b.title:SetText(string.format("|c%s%s|r", CARD_TITLE, name or c.key));
			-- a new spell's line says so; a known one's the rank it climbs from and to
			b.sub:SetText(c.new == 1 and L["New spell"] or string.format(L["Rank %d  »  %d"], rank - 1, rank));
			local shade = c.new == 1 and AZ.title or AZ.gray;
			b.sub:SetTextColor(shade[1], shade[2], shade[3]);
			SetRule(b, rgb);
			SetCardIcon(b, icon or "INV_Misc_QuestionMark");
			-- a line is "d12:30:42": the amount, then the spell's total before and after. The card
			-- shows only what it adds ("+65% damage"): ranks compound, so the totals run into the
			-- thousands and read like a bug.
			local lines = {};
			-- a set that converts card lines says, on each line, where it goes and what it actually
			-- gains (c.conv: one entry per line in the lines' order, `~` between them, an empty one for
			-- a line that converts nothing; entries past the lines are the card's joint effect)
			local conv = {};
			for entry in string.gmatch(tostring(c.conv or "") .. "~", "([^~]*)~") do
				table.insert(conv, entry);
			end
			local n_lines = 0;
			for code, n in string.gmatch(tostring(c.lines or ""), "(%a)(%d+):?%d*:?%d*") do
				n_lines = n_lines + 1;
				local text = string.format(BOOST_TEXT[code] or (code .. " %d"), tonumber(n));
				if conv[n_lines] and conv[n_lines] ~= "" then
					text = text .. " " .. conv[n_lines];
				end
				table.insert(lines, BonusLine(text));
			end
			for at = n_lines + 1, table.getn(conv) do
				if conv[at] ~= "" then
					table.insert(lines, BonusLine(conv[at]));
				end
			end
			b.label:SetText(table.concat(lines, "\n"));
			b.detail:SetText("");
			ShowNewSpellTip(i);
			b.compare = nil;
			b.note:SetText(c.new == 1 and string.format(L["Takes a spell slot · %d/%d"], (AZS_CARDS.sl or 0) + 1, AZS_CARDS.slm or 0)
				or L["Improves a spell you know"]);
			-- a dash card (Dash.lua) names itself and takes no slot
			if AZS_DashCard then AZS_DashCard(b, c); end
			b:Show();
		else
			b.compare = nil;
			b:Hide();
		end
	end
	if not buttons[focus]:IsShown() then
		focus = 1;
	end
	PaintCards();
end

local function FadeCardText(b, alpha)
	local visible = alpha > 0;
	if visible ~= b.textVisible then
		b.textVisible = visible;
		for _, region in ipairs(b.texts) do
			if visible then region:Show(); else region:Hide(); end
		end
	end
	if visible and b.fitPending then
		b.Fit();
		b.fitPending = false;
	end
	if alpha ~= b.textAlpha then
		b.textAlpha = alpha;
		for _, region in ipairs(b.texts) do
			region:SetAlpha(alpha);
		end
		b.banish:SetAlpha(alpha);
	end
end

local function HasOffer()
	-- An empty level-up still holds the hero and can be skipped for gold.
	return AZS_CARDS.kind == "spell" or AZS_CARDS.kind == "jewel";
end

-- fresh: the cards were not up, so the dimming fades in with them
StartIntro = function(fresh)
	anim.mode = "in";
	anim.t = 0;
	anim.fresh = fresh;
	anim.picked = nil;
	lockUntil = GetTime() + PICK_GUARD;
	anim.pickFrom = lockUntil;
	FillCards();
	-- the cards take the keyboard, so an open character window (C) could not be closed under them
	if AZSInspect and AZSInspect:IsShown() then
		AZSInspect:Hide();
	end
	cards:Show();
	Animate(0);
end

Animate = function(elapsed)
	anim.t = anim.t + elapsed;
	local t = anim.t;
	local closing = not HasOffer();
	local textAlpha, dimAlpha = 1, 1;
	if anim.mode == "in" then
		textAlpha = Clamp(t / 0.2);
		if anim.fresh then
			dimAlpha = textAlpha;
		end
	elseif anim.mode == "out" then
		textAlpha = 1 - Clamp(t / OUT_TIME);
		if closing then
			dimAlpha = textAlpha;
		end
	end
	dim:SetAlpha(dimAlpha);
	head:SetAlpha(textAlpha);
	footer:SetAlpha(textAlpha);
	tray:SetAlpha(textAlpha);
	for i = 1, MAX_CARDS do
		local b = buttons[i];
		if b.hasOffer then
			local scale, alpha, dy, cardText = 1, 1, 0, 1;
			if anim.mode == "in" then
				local u = Clamp((t - (i - 1) * STAGGER) / IN_TIME);
				scale = 0.6 + 0.4 * OutBack(u);
				alpha = Clamp(u * 2);
				dy = -50 * (1 - OutCubic(u));
				-- the text fades in once the card has settled at full scale
				cardText = Clamp((t - (i - 1) * STAGGER - IN_TIME) / TEXT_TIME);
			elseif anim.mode == "out" then
				local u = Clamp(t / OUT_TIME);
				cardText = 1 - Clamp(u / 0.3);
				if i == anim.picked then
					scale = 1 + 0.18 * OutCubic(u);
					alpha = 1 - Clamp((u - 0.4) / 0.6);
					dy = 20 * OutCubic(u);
				else
					scale = 1 - 0.2 * u;
					alpha = 1 - OutCubic(u);
					dy = -40 * u * u;
				end
			end
			-- A card joins the paint stream only when its staggered fade starts.
			if alpha == 0 then
				b:Hide();
			elseif not b:IsShown() then
				b:Show();
			end
			Pose(b, scale, alpha, dy);
			local pulse = math.sin(t * 2 + (i - 1) * 0.7);
			local target = i == focus and 1 or 0;
			local previous = b.rimFocus or target;
			local highlight = previous + (target - previous) * math.min(1, elapsed * 14);
			if math.abs(target - highlight) < 0.01 then highlight = target; end
			if highlight ~= b.rimFocus then
				b.rimFocus = highlight;
				for _, edge in ipairs(b.rim) do
					edge:SetAlpha(0.85 + 0.15 * highlight);
				end
			end
			for _, edge in ipairs(b.rimGlow) do
				edge:SetAlpha(0.54 + 0.07 * pulse + 0.38 * highlight);
			end
			-- on the game's clock, not the hand's: a pick restarts the hand's and the light must not jump
			FocusLight(b, highlight, GetTime());
			if b.crystalGlow:IsShown() then
				b.crystalGlow:SetAlpha(0.26 + 0.06 * pulse);
			end
			FadeCardText(b, cardText);
			-- Only the pick flashes across the whole card. Focus lights the rim.
			b.glow:SetAlpha(i == anim.picked and 0.18 * alpha or 0);
		end
	end
	if anim.mode == "in" and t >= (MAX_CARDS - 1) * STAGGER + IN_TIME + TEXT_TIME then
		anim.mode = "idle";
	elseif anim.mode == "out" and t >= OUT_TIME then
		if closing then
			anim.mode = "idle";
			anim.picked = nil;
			cards:Hide();
		else
			StartIntro(false);
		end
	end
end

-- Draw order is the stratum, then the level, so two windows in one stratum draw their parts mixed
-- (the cards' heading and texts through the character window's panels). A menu window opened over
-- the cards (or the cards dealt under an open one), and the character window (C), draw over them
-- whole: the cards stand a stratum under what is open over them. Inspect.lua keeps its window under
-- a menu in HIGH, so with both open the cards drop to MEDIUM.
local function CardsStrata()
	local window = AZSInspect and AZSInspect:IsShown();
	if AZS.MenuOpen() then
		return window and "MEDIUM" or "HIGH";
	end
	return window and "HIGH" or "DIALOG";
end

cards:SetScript("OnUpdate", function(self, elapsed)
	local strata = CardsStrata();
	if self:GetFrameStrata() ~= strata then
		self:SetFrameStrata(strata);
	end
	Animate(elapsed);
	TapCheck();
	local shift = (IsShiftKeyDown() or AZS.padCompare) and true or false;
	if shift ~= comparing then
		ShowCompare(shift);
	end
end);

-- A new AZSCARDS line: the hand up goes first, then the next pops in (or the cards close).
local function ShowCards()
	-- a new hand (or none) answers what the confirm asked about
	CloseConfirm();
	if not cards:IsShown() then
		if HasOffer() then
			StartIntro(true);
		end
		return;
	end
	if anim.mode ~= "out" then
		anim.mode = "out";
		anim.t = 0;
	end
end

Reroll = function()
	if not Busy() and CanReroll() then
		AZS_CARDS.rerolled = true;
		Send("reroll");
	end
end

Skip = function()
	if not Busy() and (AZS_CARDS.kind == "spell" or AZS_CARDS.kind == "jewel") then
		lockUntil = GetTime() + 1;
		Send("skip");
	end
end

-- Banish card `i`, the focused one without an index (the B key, the pad's RB).
Banish = function(i)
	i = i or focus;
	if not Busy() and not confirmAt and (AZS_CARDS.kind == "spell" or AZS_CARDS.kind == "jewel") and (AZS_CARDS.bn or 0) > 0
		and buttons[i] and buttons[i]:IsShown() then
		focus = i;
		lockUntil = GetTime() + 1;
		Send("banish " .. i);
	end
end

local function CardKey(key)
	-- a menu window is up over the cards (the Game Menu, the settings): only Escape acts, and it
	-- closes the window, as the cards hold the keyboard the stock Escape binding never comes
	if AZS.MenuOpen() then
		if key == "ESCAPE" then
			ToggleGameMenu();
		end
		return;
	end
	-- while the replace confirm is up, Enter replaces and Escape keeps; nothing else acts
	if confirmAt then
		if key == "ENTER" then
			ConfirmReplace();
		elseif key == "ESCAPE" then
			ConfirmKeep();
		end
		return;
	end
	if key == "1" or key == "2" or key == "3" or key == "4" then
		AZS_PickCard(tonumber(key));
	elseif key == "ENTER" then
		AZS_PickCard(focus);
	elseif key == "ESCAPE" and AZS_CARDS.kind ~= "spell" then
		-- a treasure hand has no "later" to put it away to: Escape is the Game Menu's
		ToggleGameMenu();
	elseif Busy() then
		return;
	elseif key == "R" then
		Reroll();
	elseif key == "X" then
		Skip();
	elseif key == "B" then
		Banish();
	elseif key == "ESCAPE" then
		lockUntil = GetTime() + 1;
		Send("close");
	end
end

-- A held key repeats as fresh presses (no OnKeyUp arrives), so a key held to walk, X or a digit,
-- would act the moment the cards come up. A press acts only once no repeat of it follows within
-- TAP_GAP; a held key's repeats, some 30 a second, keep cancelling it until it is let go.
local TAP_GAP = 0.1;
local lastDown = {};
local tap = nil;

TapCheck = function()
	if tap and GetTime() - tap.at >= TAP_GAP then
		local key, at, offer = tap.key, tap.at, tap.offer;
		tap = nil;
		-- one left over from before the cards were last hidden is dropped, and so is a pick pressed
		-- while a new hand came in: the guard goes by when the key went down, not by when this
		-- check runs TAP_GAP later, which once let a press in the guard's last tenth pick
		local pick = key == "ENTER" or key == "1" or key == "2" or key == "3" or key == "4";
		if offer == AZS_CARDS and not offerPending and GetTime() - at < 0.5
			and not (pick and at < anim.pickFrom) then
			CardKey(key);
		end
	end
end

cards:EnableKeyboard(true);
cards:SetScript("OnKeyDown", function(self, key)
	if confirmAt and (key == "LEFT" or key == "RIGHT") then
		return;
	elseif key == "LEFT" then
		Focus(focus - 1);
		return;
	elseif key == "RIGHT" then
		Focus(focus + 1);
		return;
	end
	local now = GetTime();
	local held = lastDown[key] and now - lastDown[key] < TAP_GAP;
	lastDown[key] = now;
	if held then
		if tap and tap.key == key then
			tap = nil;
		end
	else
		tap = { key = key, at = now, offer = AZS_CARDS };
	end
end);


-- ------------------------------------------------------------ The server's lines

-- Send one transparent sprite through the regular UI texture cache per entry frame.
local warmArt = CreateFrame("Frame", nil, UIParent);
local warmTexture = warmArt:CreateTexture(nil, "BACKGROUND");
warmArt:SetWidth(1);
warmArt:SetHeight(1);
warmArt:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0);
warmTexture:SetAllPoints(warmArt);
warmTexture:SetAlpha(0);
warmArt:Hide();
local warmIndex = 0;
warmArt:RegisterEvent("PLAYER_ENTERING_WORLD");
warmArt:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD");
	self:Show();
end);
warmArt:SetScript("OnUpdate", function(self)
	local style = CARD_STYLE[warmIndex];
	if style then
		warmTexture:SetTexture(CARD_MEDIA .. "card-frame-" .. style[1]);
		warmIndex = warmIndex + 1;
	else
		self:Hide();
	end
end);

-- Process the latest hand once when the UI ticks, after the network's offers and tips.
local updates = CreateFrame("Frame", nil, UIParent);
updates:Hide();
updates:SetScript("OnUpdate", function(self)
	self:Hide();
	if offerPending then
		offerPending = false;
		ShowCards();
	elseif trayPending and cards:IsShown() and anim.mode ~= "out" then
		FillTray();
		PaintCards();
	end
	trayPending = false;
	for i in pairs(tipsPending) do
		if cards:IsShown() and anim.mode ~= "out" and ShowNewSpellTip(i) then
			buttons[i].fitPending = true;
		end
		tipsPending[i] = nil;
	end
end);

-- the gold can make a reroll affordable, or no longer
AZS.On("AZSRUN", function()
	if cards:IsShown() then
		UpdateReroll();
	end
end);

-- the spells row under the cards (Spells.lua reads the line first)
AZS.On("AZSSPELLS", function()
	if cards:IsShown() then
		trayPending = true;
		updates:Show();
	end
end);

AZS.On("AZSCARDS", function(msg)
	local f = AZS_Fields(msg);
	local c = string.match(msg, ";c=(.*)$") or "";
	if f.kind == "jewel" then
		-- each card `mode~rarity~icon~name~effect~detail~note~slot`, the cards split by "/"
		f.cards = {};
		local names = { "mode", "rarity", "icon", "name", "effect", "detail", "note", "slot" };
		for entry in string.gmatch(c, "[^/]+") do
			local row, i = {}, 1;
			for v in string.gmatch(entry .. "~", "([^~]*)~") do
				if names[i] then
					row[names[i]] = (names[i] == "rarity") and (tonumber(v) or 0) or v;
				end
				i = i + 1;
			end
			table.insert(f.cards, row);
		end
	else
		f.cards = AZS_List((string.gsub(c, "/", ";")), { "key", "spell", "rank", "rarity", "new", "lines", "conv" });
		-- The client loads the offered spells' effect models while the run waits on the pick, so
		-- the first cast after it does not stall on them (a Survivors client call; absent elsewhere).
		if AZS_WarmSpell then
			for _, card in ipairs(f.cards) do
				local id = tonumber(card.spell);
				if id and id > 0 then AZS_WarmSpell(id); end
			end
		end
	end
	-- A chest's hand creaks its lid open; a reroll's new hand is the same chest.
	if f.kind == "jewel" and not (AZS_CARDS.rerolled and AZS_CARDS.kind == "jewel") and AZS_PlayChestOpen then
		AZS_PlayChestOpen(f.src);
	end
	AZS_CARDS = f;
	offerPending = true;
	tap = nil;
	updates:Show();
end);

AZS.On("AZSCARDTIP", function(msg)
	-- a spell card's description, `i` the card, after the AZSCARDS line it belongs to
	local i = tonumber(string.match(msg, "^i=(%d+)"));
	if i then
		AZS_CARDS.tips = AZS_CARDS.tips or {};
		AZS_CARDS.tips[i] = string.match(msg, ";text=(.*)$") or "";
		-- on the hand up now; a hand still leaving fills its successor's cards later
		if i >= 1 and i <= MAX_CARDS then
			tipsPending[i] = true;
			updates:Show();
		end
	end
end);

-- the run's end: the cards go at once (Spoils.lua opens the end screen)
AZS.On("AZSEND", function()
	offerPending, trayPending = false, false;
	tipsPending = {};
	tap = nil;
	updates:Hide();
	CloseConfirm();
	anim.mode = "idle";
	anim.picked = nil;
	cards:Hide();
end);
