-- The loot toast: an item a boss, an elite or the rift dropped for the hero (AZSLOOT: rarity, icon,
-- name, then ilvl, slot, stats split by ^ (a greater one after a !, a Legendary's power after a #),
-- stars, set (a set item's set name), up=1 when it beats what the hero wears, use=0 when the class
-- cannot wear it) slides in at the right in AzerothSurvivorsUI's tooltip frame, the item's icon in a
-- ring of its colour (Items.lua) with a flash behind it, holds a few seconds and fades. Several stack upwards, the newest at the bottom.
-- An achievement as it is reached (AZSACHV: key, icon, name) comes the same way, in gold, and so does a
-- Trophy as the server credits it (AZSTROPHY: key, icon, name, n copies).

local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local L = AZS_L;

-- gear.rs's rarities, Common to Legendary, then the PvP set
local RARITY = {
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
	RARITY[5 + k] = { word ~= "rarity|" .. t.name and word or t.name, tonumber(string.sub(t.color, 1, 2), 16) / 255,
		tonumber(string.sub(t.color, 3, 4), 16) / 255, tonumber(string.sub(t.color, 5, 6), 16) / 255 };
end
-- the character window's paper doll wears the same words and colours
AZS_GEAR_RARITY = RARITY;

local WIDTH, HEIGHT, ICON = 300, 62, 44;
local GAP = 44;
-- seconds: sliding in, holding, fading out
local IN, HOLD, OUT = 0.35, 4.5, 0.8;
local SLIDE = 60;
local MAX = 4;

local anchor = CreateFrame("Frame", "AZSLootAnchor", UIParent);
anchor:SetWidth(WIDTH);
anchor:SetHeight(HEIGHT);
anchor:SetPoint("RIGHT", UIParent, "RIGHT", -80, 150);

-- The stack stands on the run tracker (level, clock, zone), never over it; without one it keeps its place.
local function Place()
	local tracker = AZSTrackerFrame;
	anchor:ClearAllPoints();
	if tracker and tracker:IsShown() then
		anchor:SetPoint("BOTTOMRIGHT", tracker, "TOPRIGHT", -16, HAS_AZERITE and 30 or 16);
	else
		anchor:SetPoint("RIGHT", UIParent, "RIGHT", -80, 150);
	end
end

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

local pool, shown = {}, {};

local function Compact(t)
	t.icon:ClearAllPoints();
	t.icon:SetPoint("LEFT", t, "LEFT", 4, 0);
	t.label:SetWidth(0);
	t.name:ClearAllPoints();
	t.name:SetPoint("LEFT", t.icon, "RIGHT", 12, 0);
	t.name:SetPoint("RIGHT", t, "RIGHT", -6, 0);
	t.name:SetWidth(0);
	t.stats:ClearAllPoints();
	t.stats:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 12, -2);
	t.stats:SetPoint("RIGHT", t, "RIGHT", -6, 0);
	t.stats:SetWidth(0);
end

-- The toast's face on a frame of the caller's: the tooltip backdrop, the icon in its edge, the flash
-- behind it, the label over the name. The end screen's spoils (Spoils.lua) wear it too.
local function Face(t)
	local backdrop = AZS.CardBackdrop(t);

	local art = CreateFrame("Frame", nil, t);
	art:SetAllPoints(t);
	art:SetFrameLevel(backdrop:GetFrameLevel() + 2);

	-- the flash behind the icon, a burst of its rarity's colour that grows and fades
	t.flash = art:CreateTexture(nil, "BACKGROUND");
	t.flash:SetTexture("Interface\\Cooldown\\star4");
	t.flash:SetBlendMode("ADD");
	t.flash:SetPoint("CENTER", art, "LEFT", 4 + ICON / 2, 0);

	t.icon = art:CreateTexture(nil, "ARTWORK");
	t.icon:SetWidth(ICON);
	t.icon:SetHeight(ICON);
	t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	-- a 2-pixel edge of the rarity's colour round the icon
	t.ring = CreateFrame("Frame", nil, art);
	t.ring:SetPoint("TOPLEFT", t.icon, "TOPLEFT", -2, 2);
	t.ring:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", 2, -2);
	t.ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 });
	t.stars = AZS_StarRow(art, t.icon, "TOPLEFT", 1, -1, 13);

	t.label = art:CreateFontString(nil, "OVERLAY");
	Font(t.label, 12, GameFontNormalSmall);
	t.label:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 12, -3);
	t.label:SetJustifyH("LEFT");
	t.name = art:CreateFontString(nil, "OVERLAY");
	Font(t.name, 16, GameFontNormalLarge);
	t.name:SetJustifyH("LEFT");
	-- an item's affixes under its name, green
	t.stats = art:CreateFontString(nil, "OVERLAY");
	Font(t.stats, 12, GameFontHighlightSmall);
	t.stats:SetJustifyH("LEFT");
	t.stats:SetTextColor(0.3, 1, 0.3);
	Compact(t);
end

-- The face's icon, colour and texts; `r` is the colour as { red, green, blue }.
local function Paint(t, label, icon, name, r)
	t.icon:SetTexture("Interface\\Icons\\" .. icon);
	t.flash:SetVertexColor(r[1], r[2], r[3]);
	t.ring:SetBackdropBorderColor(r[1], r[2], r[3], 1);
	t.label:SetText(label);
	-- A long label (a Mythic item's slot, level and verdict) shrinks to the card instead of running over its edge.
	for _, size in ipairs({ 12, 11, 10, 9 }) do
		Font(t.label, size, GameFontNormalSmall);
		if (t.label:GetStringWidth() or 0) <= WIDTH - ICON - 26 then
			break;
		end
	end
	t.label:SetTextColor(r[1], r[2], r[3], 0.8);
	t.name:SetText(name);
	t.name:SetTextColor(r[1], r[2], r[3]);
end
AZS.ToastFace, AZS.ToastPaint = Face, Paint;

-- Keep the inspected card under the pointer even if an older notification expires.
local hovered;
local function Restack()
	local y = 0;
	for _, card in ipairs(shown) do
		card.goal = y;
		y = y - card:GetHeight() - GAP;
	end
	if hovered then
		local offset = hovered.y - hovered.goal;
		for _, card in ipairs(shown) do
			card.goal = card.goal + offset;
		end
	end
end

local function Expand(t)
	hovered = t;
	t.icon:ClearAllPoints();
	t.icon:SetPoint("TOPLEFT", t, "TOPLEFT", 4, -(HEIGHT - ICON) / 2);
	local width = WIDTH - ICON - 22;
	t.label:SetWidth(width);
	t.name:ClearAllPoints();
	t.name:SetPoint("TOPLEFT", t.label, "BOTTOMLEFT", 0, -2);
	t.name:SetWidth(width);
	local head = math.max(HEIGHT, 18 + t.label:GetStringHeight() + t.name:GetStringHeight());
	t.stats:ClearAllPoints();
	t.stats:SetPoint("TOPLEFT", t, "TOPLEFT", 6, -head);
	t.stats:SetWidth(WIDTH - 12);
	t.stats:SetText(AZS_AffixText(t.affixes, "\n"));
	t:SetHeight(head + t.stats:GetStringHeight() + 8);
	t.age = math.max(IN, math.min(t.age, IN + HOLD));
	t:SetAlpha(1);
	Restack();
end

local function Collapse(t)
	if hovered ~= t then return; end
	hovered = nil;
	t:SetHeight(HEIGHT);
	Compact(t);
	t.stats:SetText(AZS_AffixText(t.affixes, ", "));
	Restack();
end

local function Toast()
	local t = table.remove(pool);
	if t then
		return t;
	end
	t = CreateFrame("Frame", nil, UIParent);
	t:SetWidth(WIDTH);
	t:SetHeight(HEIGHT);
	-- over the cards' dimming, as the worn jewelry row
	t:SetFrameStrata("FULLSCREEN");
	Face(t);
	t:SetScript("OnEnter", Expand);
	t:SetScript("OnLeave", Collapse);
	return t;
end

local function Release(t)
	t:Hide();
	t:SetScript("OnUpdate", nil);
	for i = 1, table.getn(shown) do
		if shown[i] == t then
			table.remove(shown, i);
			break;
		end
	end
	table.insert(pool, t);
	Restack();
end

local function Ease(x)
	x = math.max(0, math.min(1, x));
	return 1 - (1 - x) * (1 - x) * (1 - x);
end

local function Animate(t, elapsed)
	if hovered ~= t then t.age = t.age + elapsed; end
	local age = t.age;
	-- glide toward its place in the stack
	local goal = t.goal;
	t.y = t.y + (goal - t.y) * math.min(1, elapsed * 10);
	if hovered ~= t then t.x = SLIDE * (1 - Ease(age / IN)); end
	local alpha = Ease(age / IN);
	if age > IN + HOLD then
		alpha = 1 - (age - IN - HOLD) / OUT;
	end
	if alpha <= 0 and age > IN then
		Release(t);
		return;
	end
	t:ClearAllPoints();
	t:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", t.x, t.y);
	t:SetAlpha(alpha);
	-- the flash: grows out of the icon over the first 1.5 seconds and dies
	local f = age / 1.5;
	if f < 1 then
		local size = ICON * (1 + 2.2 * Ease(f));
		t.flash:SetWidth(size);
		t.flash:SetHeight(size);
		t.flash:SetAlpha(1 - f);
		t.flash:Show();
	else
		t.flash:Hide();
	end
	-- the ring breathes while it holds
	t.ring:SetAlpha(0.65 + 0.35 * math.sin(age * 4));
end

-- the achievements' gold, as the codex frames an earned one
local ACHIEVEMENT = { 1, 0.82, 0 };

-- `stats` and `stars` for an item, nil for an achievement.
local function Show(label, icon, name, r, stats, stars, fanfare)
	if table.getn(shown) >= MAX then
		Release(shown[1] == hovered and shown[2] or shown[1]);
	end
	Place();
	local t = Toast();
	Paint(t, label, icon, name, r);
	t.affixes = stats;
	t:EnableMouse(stats ~= nil);
	t.stats:SetText(AZS_AffixText(stats, ", "));
	t.stars:Paint(stars);
	t.age = 0;
	table.insert(shown, t);
	Restack();
	t.y = t.goal;
	t:SetScript("OnUpdate", Animate);
	Animate(t, 0);
	t:Show();
	pcall(PlaySound, "LEVELUPSOUND");
	if fanfare then
		pcall(PlaySound, "RaidWarning");
	end
end

-- An item's toast from its AZSLOOT fields: what it is, its slot and item level over its name,
-- "Upgrade" or "Not for your class" after them. A line without an item level names only what it is.
local function ShowItem(f)
	local r = { AZS_ItemRgb(f.rarity, f.set) };
	local what = AZS_ItemWhat(f.rarity, f.set);
	local label;
	if f.ilvl then
		label = what;
		local slot = AZS_SlotName(f.slot);
		if slot ~= "" then
			label = label .. " · " .. slot;
		end
		label = label .. " · " .. string.format(L["Item Level %d"], tonumber(f.ilvl) or 0) .. AZS_ItemMythic(f.ilvl);
		if tonumber(f.up) == 1 then
			label = label .. "  |cff33ff33" .. L["Upgrade"] .. "|r";
		elseif tonumber(f.use) == 0 then
			label = label .. "  |cffff5040" .. L["Not for your class"] .. "|r";
		end
	else
		label = string.format(L["%s gear"], what);
	end
	Show(label, f.icon or "INV_Misc_QuestionMark", tostring(f.name or ""), r, tostring(f.stats or ""), f.stars,
		AZS_ItemFanfare(f.stars));
end

AZS.On("AZSLOOT", function(msg)
	-- none while another addon lists the loot (AzerothSurvivorsAPI's AZS_IsHudShown)
	if AZS_IsHudShown and AZS_IsHudShown("loot") == false then
		return;
	end
	ShowItem(AZS_Fields(msg));
end);

AZS.On("AZSACHV", function(msg)
	local f = AZS_Fields(msg);
	Show(L["Achievement earned"], f.icon or "Achievement_Level_80", tostring(f.name or ""), ACHIEVEMENT);
end);

-- A Trophy a boss's fall paid into the account (AZSTROPHY: key, icon, name, n copies) as the server credits
-- it: the Trophy's own icon in the achievements' gold, its name and, past one, the copies after it.
local function ShowTrophy(f)
	local copies = math.floor(tonumber(f.n) or 1);
	local name = tostring(f.name or "");
	if copies > 1 then
		name = name .. " x" .. copies;
	end
	Show(L["Trophy"], f.icon or "INV_Misc_QuestionMark", name, ACHIEVEMENT);
end

AZS.On("AZSTROPHY", function(msg)
	ShowTrophy(AZS_Fields(msg));
end);

-- /azsloot shows a sample toast, to look at it; /azsloot achv an achievement's, /azsloot trophy a Trophy's, /azsloot mythic
-- an item of the highest level, which carries the Mythic label.
SLASH_AZSLOOT1 = "/azsloot";
SlashCmdList["AZSLOOT"] = function(arg)
	if arg == "achv" then
		Show(L["Achievement earned"], "Ability_Warrior_Rampage", L["First Blood"], ACHIEVEMENT);
		return;
	end
	if arg == "trophy" then
		ShowTrophy({ icon = "INV_Misc_MonsterFang_01", name = "Fang", n = 2 });
		return;
	end
	if arg == "mythic" then
		ShowItem({ rarity = 4, icon = "INV_Chest_Plate04", name = "Frostforged Breastplate of the Bear",
			ilvl = AZS_GEN.itemRules.ilvlCap, slot = 2, stats = "+21 maximum health^!+2% area", stars = 3, up = 1 });
		return;
	end
	ShowItem({ rarity = math.random(0, 4), icon = "INV_Chest_Plate04", name = "Frostforged Breastplate of the Bear",
		ilvl = 212, slot = 2, stats = "+21 maximum health^!+2% area", stars = math.random(0, 3), up = 1 });
end
