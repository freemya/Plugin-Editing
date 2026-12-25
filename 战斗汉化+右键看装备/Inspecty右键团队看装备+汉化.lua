-- The character window, in AzerothSurvivorsUI's look: the hero in 3D over the jewelry worn, in the
-- cards' round rings. A click on a friend's party frame opens theirs (the jewelry AZSPEER says of
-- them), the AZS_INSPECT key one's own (AZSGEAR), and a second click or key press closes it.
-- The hero is the stock panes' own model: benilla draws a PlayerModel only for the panes the
-- stock files name, so the window borrows CharacterModelFrame (oneself) or InspectModelFrame (a
-- friend, after NotifyInspect) and hands it back when it closes. Beside one's own stands the
-- stats panel: AZSSTATS as the run acts on them, and AZSRUN's tally. One's own hero also wears
-- the paper doll (AZSARMOR: the armor and weapons in a column each side of the hero) and has the
-- gear panel on the left: what the pieces add together and the sets they build toward.

local WIDTH, HEIGHT = 330, 576;
-- the panels beside the window (stats right, gear left), and the head all three share
local STATS_WIDTH, GEAR_WIDTH = 270, 280;
local HEAD_H = 58;
local STAGE_HEIGHT = 250;
local SPELL_SLOTS = 6;
local SIZE, GAP, SPELL_GAP = 36, 22, 12;
local PER_ROW = 5;
local RARITY_RGB = { [1] = { 0.12, 1, 0 }, [2] = { 0.1, 0.5, 1 }, [3] = { 0.7, 0.3, 1 }, [4] = { 1, 0.5, 0 } };
local RARITY_COLOR = AZS_GEN.rarityColor;
local L = AZS_L;
local SLOT_LABEL = { ring = L["Ring"], trinket = L["Trinket"], amulet = L["Amulet"] };
local PARTY_FRAMES = { "AzerothSurvivorsPartyUnitButton", "AzeritePartyUnitButton" };
local NORMAL = { 229 / 255, 178 / 255, 38 / 255 };
local TITLE = { 255 / 255, 234 / 255, 137 / 255 };
local OFFWHITE = { 196 / 255, 196 / 255, 196 / 255 };
local GRAY = { 128 / 255, 128 / 255, 128 / 255 };
local GREEN = { 0.42, 0.89, 0.43 };

-- The armor and weapons beside the hero (AZSARMOR, gear.rs's slots): where each stands, a column
-- each side top to bottom, the weapons last; the ranged slot stands where the off hand does (no
-- class fills both). Each slot's name and its empty look, the stock paper doll's.
local DOLL = {
	[0] = { -1, 1 }, [1] = { -1, 2 }, [2] = { -1, 3 }, [6] = { -1, 4 }, [8] = { -1, 5 },
	[7] = { 1, 1 }, [3] = { 1, 2 }, [4] = { 1, 3 }, [5] = { 1, 4 }, [9] = { 1, 5 }, [10] = { 1, 5 },
};
local DOLL_ROWS, DOLL_GAP, DOLL_EDGE = 5, 12, 6;
local SLOT_INFO = {
	[0] = { L["Head"], "Head" }, [1] = { L["Shoulders"], "Shoulder" }, [2] = { L["Chest"], "Chest" },
	[3] = { L["Waist"], "Waist" }, [4] = { L["Legs"], "Legs" }, [5] = { L["Feet"], "Feet" },
	[6] = { L["Wrists"], "Wrists" }, [7] = { L["Hands"], "Hands" }, [8] = { L["Main Hand"], "MainHand" },
	[9] = { L["Off Hand"], "SecondaryHand" }, [10] = { L["Ranged"], "Ranged" },
};
-- A piece's stats by their word (survivors-content pieces.rs `PieceStat::kind`) in the stats
-- panel's names and in this order; the third field marks a flat number, not a share.
local PIECE_STATS = {
	{ "damage", L["Damage"] }, { "crit", L["Critical strike"] }, { "crit_damage", L["Critical damage"] },
	{ "cooldown", L["Cooldown reduction"] }, { "area", L["Area of effect"] }, { "hp", L["Health"], true },
	{ "armor", L["Damage reduction"] }, { "regen", L["Health per second"], true },
	{ "speed", L["Movement speed"] }, { "pickup", L["Pickup range"] }, { "gold", L["Gold find"] },
	{ "luck", L["Luck"] }, { "targets", L["Extra targets"], true },
};

local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
-- the cards' own backdrop: a plain white tinted near black under the tooltip border's stone
local BACKDROP = HAS_AZERITE and {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
local INSET_X, INSET_Y = BACKDROP.insets.left, BACKDROP.insets.top;

local function AzFont(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

-- A number to one decimal, none when whole.
local function Dec(n)
	n = math.floor(n * 10 + 0.5) / 10;
	return n == math.floor(n) and string.format("%d", n) or string.format("%.1f", n);
end

-- `{key}` in a text becomes vals[key]; an unknown key stays.
local function Fill(text, vals)
	return (string.gsub(text, "{(%w+)}", function(k)
		if vals[k] ~= nil then
			return tostring(vals[k]);
		end
	end));
end

-- A piece's stats from its AZSARMOR field `kind:value/…` as { kind = value }.
local function PieceStats(text)
	local t = {};
	for kind, v in string.gmatch(tostring(text or ""), "([%w_]+):([%d%.]+)") do
		t[kind] = (t[kind] or 0) + (tonumber(v) or 0);
	end
	return t;
end

-- `text`, marked when the stat's value stands at its cap (no cap known: never).
function AZS_Capped(text, value, cap)
	value, cap = tonumber(value) or 0, tonumber(cap) or 0;
	if cap > 0 and value >= cap then
		return text .. " |cffffd100" .. L["(MAX)"] .. "|r";
	end
	return text;
end
local Capped = AZS_Capped;

-- Stats ({ kind = value }) as { name, "+12%", kind } in PIECE_STATS's order; a kind it does not know
-- comes after, under its own word.
local function StatTexts(stats)
	local out, known = {}, {};
	for _, s in ipairs(PIECE_STATS) do
		known[s[1]] = true;
		if stats[s[1]] then
			local value = stats[s[1]];
			local shown = (s[1] == "hp" or s[1] == "regen") and AZS.CombatAmount(value)
				or Dec(value) .. (s[3] and "" or "%");
			table.insert(out, { s[2], "+" .. shown, s[1] });
		end
	end
	for kind, v in pairs(stats) do
		if not known[kind] then
			table.insert(out, { kind, "+" .. Dec(v), kind });
		end
	end
	return out;
end

-- A gear rarity's word and colour as the loot toast shows them (Loot.lua's AZS_GEAR_RARITY).
local function Rarity(rarity)
	local t = AZS_GEAR_RARITY and AZS_GEAR_RARITY[tonumber(rarity) or 0];
	if t then
		return t[1], t[2], t[3], t[4];
	end
	return "", 1, 1, 1;
end

local function PieceQuality(a)
	if a.ilvl or (a.set and a.set ~= "") then
		local r, g, b = AZS_ItemRgb(a.rarity, a.set);
		return AZS_ItemWhat(a.rarity, a.set), r, g, b;
	end
	return Rarity(a.rarity);
end

-- The sets the worn armor builds toward, the most pieces first: each { rarity, name, n, of,
-- bonuses }, a bonus { pieces, stars, have, awake, empowered, text } by the packs' rules
-- (AZS_GEN.setRules, setBonuses), as sets.rs `awake` wakes them and the hero menu words them. A
-- weapon (no `set`) belongs to none.
local function Sets(armor, classKey)
	local R, sets, by = AZS_GEN.setRules, {}, {};
	if not R then
		return sets;
	end
	for _, a in ipairs(armor) do
		local rarity = tonumber(a.setTier or (not a.ilvl and a.rarity));
		if rarity and a.set and a.set ~= "" then
			local s = by[rarity];
			if not s then
				s = { rarity = rarity, name = a.set, stars = {} };
				by[rarity] = s;
				table.insert(sets, s);
			end
			table.insert(s.stars, tonumber(a.stars) or 0);
		end
	end
	local last = table.getn(R.pieces);
	for _, s in ipairs(sets) do
		local function at(stars)
			local n = 0;
			for _, st in ipairs(s.stars) do
				if st >= stars then
					n = n + 1;
				end
			end
			return n;
		end
		s.n, s.of, s.bonuses = table.getn(s.stars), R.pieces[last], {};
		-- The stars the set's tier needs: its row in the packs' `tiers` of the set rules, else the rule's own.
		local wake = (R.tiers and R.tiers[s.rarity] or R).stars;
		for i, need in ipairs(R.pieces) do
			local bonus;
			for _, b in ipairs(AZS_GEN.setBonuses or {}) do
				if b.rarity == s.rarity and b.pieces == need and (b.class == "" or b.class == classKey) then
					bonus = b;
					if b.class == classKey then
						break;
					end
				end
			end
			if bonus then
				local have = at(wake[i]);
				local awake = have >= need;
				local empowered = awake and i == last and at(R.empowerStars) >= need;
				-- A small bonus that `follows` its set shows the empowered numbers with it (no "Empowered" tag).
				local v = (empowered or (bonus.follows and awake and at(R.empowerStars) >= R.pieces[last])) and 2 or 1;
				table.insert(s.bonuses, {
					pieces = need, stars = wake[i], have = math.min(have, need), awake = awake, empowered = empowered,
					text = Fill(L[bonus.text], { v = bonus.v and L[bonus.v[v]], v2 = bonus.v2 and L[bonus.v2[v]], v3 = bonus.v3 and L[bonus.v3[v]] }),
				});
			end
		end
	end
	table.sort(sets, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n;
		end
		return a.rarity > b.rarity;
	end);
	return sets;
end

-- A text's coloured parts go back to the colour of the state it is drawn in (`|r` returns to the line's white) and an asleep
-- bonus's are dimmed halfway to its grey, as the hero menu's GB.tint (the balance team's order of 2026-12-17). `state` is rrggbb.
local function Tint(text, state, asleep)
	if asleep then
		local sr, sg, sb = tonumber(state:sub(1, 2), 16), tonumber(state:sub(3, 4), 16), tonumber(state:sub(5, 6), 16);
		text = (text:gsub("|c%x%x(%x%x)(%x%x)(%x%x)", function(r, g, b)
			return string.format("|cff%02x%02x%02x", math.floor((tonumber(r, 16) + sr) / 2), math.floor((tonumber(g, 16) + sg) / 2),
				math.floor((tonumber(b, 16) + sb) / 2));
		end));
	end
	return (text:gsub("|r", "|cff" .. state));
end

-- A set bonus as the hero menu shows it: "[4]  its text", green awake and grey asleep, then its
-- progress, "Empowered" when it is.
local function BonusText(b)
	-- A bonus that needs no star (a starter set's small one) names none.
	local prog = Fill(b.stars > 0 and L["{n}/{of} pieces at {stars}+ stars"] or L["{n}/{of} pieces"], { n = b.have, of = b.pieces, stars = b.stars });
	if b.empowered then
		prog = prog .. "  ·  |cffffd100" .. L["Empowered"];
	end
	local state = b.awake and "40ff40" or "808080";
	return "|cff" .. state .. "[" .. b.pieces .. "]  " .. Tint(b.text, state, not b.awake) .. "|r\n" ..
		(b.awake and "|cff90d890" or "|cff6a6a6a") .. prog .. "|r";
end

-- The friends' jewelry by name, as the last AZSPEER line for each gave it.
AZS_PEERS = {};

function AZS_SetPeer(msg)
	local f = AZS_Fields(msg);
	if not f.name then
		return;
	end
	local g = string.match(msg, ";g=(.*)$") or "";
	local spells = {};
	for entry in string.gmatch(string.match(msg, ";s=([^;]*)") or "", "[^/]+") do
		local key, id, rank = string.match(entry, "([^,]*),([^,]*),([^,]*)");
		if id then
			table.insert(spells, { key = key, spell = tonumber(id), rank = tonumber(rank) or 1 });
		end
	end
	AZS_PEERS[f.name] = {
		class = f.class and string.upper(f.class) or nil,
		spells = spells,
		gear = AZS.ParseJewelry(g),
	};
	if AZSInspect and AZSInspect:IsShown() and AZSInspect.name == f.name then
		AZSInspect:Refresh();
	end
end

local frame = CreateFrame("Frame", "AZSInspect", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(HEIGHT);
-- the window between the gear panel (left) and the stats (right), the three centred together
frame:SetPoint("CENTER", UIParent, "CENTER", (GEAR_WIDTH - STATS_WIDTH) / 2, 20);
frame:SetFrameStrata("DIALOG");
frame:SetMovable(true);
frame:SetClampedToScreen(true);
frame:EnableMouse(true);
frame:SetBackdrop(BACKDROP);
frame:SetBackdropColor(0.03, 0.03, 0.04, 0.96);
frame:Hide();
table.insert(UISpecialFrames, "AZSInspect");

-- the head of the window carries it
local head = CreateFrame("Frame", nil, frame);
head:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET_X, -INSET_Y);
head:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET_X, -INSET_Y);
head:SetHeight(HEAD_H);
head:EnableMouse(true);
head:RegisterForDrag("LeftButton");
head:SetScript("OnDragStart", function()
	frame:StartMoving();
end);
head:SetScript("OnDragStop", function()
	frame:StopMovingOrSizing();
end);

local title = head:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
title:SetPoint("TOP", head, "TOP", 0, -8);
AzFont(title, 22, "GameFontNormalLarge");
local sub = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
sub:SetPoint("TOP", title, "BOTTOM", 0, -4);
AzFont(sub, 14, "GameFontHighlight");
sub:SetTextColor(OFFWHITE[1], OFFWHITE[2], OFFWHITE[3]);

-- a line under the head in the class's colour
local rule = frame:CreateTexture(nil, "ARTWORK");
rule:SetTexture("Interface\\Buttons\\WHITE8X8");
rule:SetHeight(1);
rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 16, 0);
rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -16, 0);

-- A child of the head, above it: the head takes the mouse for dragging and would cover the button.
local close = CreateFrame("Button", nil, head);
close:SetFrameLevel(head:GetFrameLevel() + 5);
close:EnableMouse(true);
close:RegisterForClicks("LeftButtonUp");
close:SetWidth(24);
close:SetHeight(24);
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET_X - 6, -INSET_Y - 4);
close.label = close:CreateFontString(nil, "OVERLAY", "GameFontNormal");
close.label:SetPoint("CENTER", close, "CENTER", 0, 0);
AzFont(close.label, 18, "GameFontNormal");
close.label:SetText("x");
close.label:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
close:SetScript("OnEnter", function(self)
	self.label:SetTextColor(TITLE[1], TITLE[2], TITLE[3]);
end);
close:SetScript("OnLeave", function(self)
	self.label:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
end);
close:SetScript("OnClick", function()
	frame:Hide();
end);

-- the stage the hero stands on
local stage = CreateFrame("Frame", nil, frame);
stage:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 16, -8);
stage:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -16, -8);
stage:SetHeight(STAGE_HEIGHT);
stage:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" });
stage:SetBackdropColor(0, 0, 0, 0.45);
local floor = stage:CreateTexture(nil, "BORDER");
floor:SetTexture("Interface\\Buttons\\WHITE8X8");
floor:SetHeight(1);
floor:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 0, 0);
floor:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, 0);
floor:SetVertexColor(1, 1, 1, 0.08);
local turn = stage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
turn:SetPoint("BOTTOM", stage, "BOTTOM", 0, 6);
AzFont(turn, 12, "GameFontDisableSmall");
turn:SetText(L["Drag to turn"]);
turn:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);

-- The stock pane taken from where it lives, and the place it goes back to.
local borrowed;

-- The hero between the doll's columns while they show (frame.doll), over the whole stage while not.
local function FitPane()
	local pane = borrowed;
	if not pane then
		return;
	end
	local side = frame.doll and SIZE + 2 * DOLL_EDGE or 4;
	pane:ClearAllPoints();
	pane:SetPoint("TOPLEFT", stage, "TOPLEFT", side, -4);
	pane:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -side, 4);
end

local function Borrow(name)
	local pane = _G[name];
	if not pane then
		return nil;
	end
	if borrowed and borrowed ~= pane then
		AZSInspect_Return();
	end
	if not pane.azsHome then
		local point, relative, relativePoint, x, y = pane:GetPoint(1);
		pane.azsHome = {
			parent = pane:GetParent(), point = point, relative = relative,
			relativePoint = relativePoint, x = x, y = y,
			width = pane:GetWidth(), height = pane:GetHeight(),
		};
	end
	pane:SetParent(stage);
	pane:SetFrameLevel(stage:GetFrameLevel() + 1);
	pane:Show();
	borrowed = pane;
	FitPane();
	return pane;
end

function AZSInspect_Return()
	local pane = borrowed;
	borrowed = nil;
	local home = pane and pane.azsHome;
	if not home then
		return;
	end
	pane:SetParent(home.parent);
	pane:ClearAllPoints();
	if home.point then
		pane:SetPoint(home.point, home.relative, home.relativePoint, home.x, home.y);
	end
	pane:SetWidth(home.width);
	pane:SetHeight(home.height);
end

-- A doll slot's tooltip: the piece's name in its rarity's colour, its rarity and slot, its stars,
-- what it adds, then its set's bonuses; an empty slot says so.
local function TranslateArmorName(a)
    local name = tostring(a.name or "");
    local stars = tonumber(a.stars);
    local starNames = {
        [1] = "已强化",
        [2] = "飞升",
        [3] = "原始",
        [4] = "卓越",
        [5] = "至尊",
    };

    local originalStars = AZS_GEN.itemStars
        and AZS_GEN.itemStars[stars]
        and AZS_GEN.itemStars[stars].name;

    local translatedStars = starNames[stars];

    if originalStars and translatedStars then
        local prefix = "^" .. originalStars .. "%s+";
        name = string.gsub(name, prefix, translatedStars .. " ", 1);
    end

    return name;
end

local function TranslateArmorKind(kind)
    kind = tostring(kind or "");

    if kind == "Cloth" then
        return L["armor|Cloth"];
    end

    kind = string.gsub(kind, "Staff", "法杖");

    return kind;
end

local function TranslateArmorStat(text)
    text = tostring(text or "");

    local marker = "";
    local first = string.sub(text, 1, 1);

    if first == "!" or first == "#" then
        marker = first;
        text = string.sub(text, 2);
    end

    text = string.gsub(text, "critical strike chance", "暴击几率");
    text = string.gsub(text, "critical strike damage", "暴击伤害");
    text = string.gsub(text, "maximum health", "最大生命值");
    text = string.gsub(text, "Cooldown Reduction", "冷却缩减");
    text = string.gsub(text, "cooldown reduction", "冷却缩减");
    text = string.gsub(text, "pickup radius", "拾取范围");
    text = string.gsub(text, "pickup range", "拾取范围");
    text = string.gsub(text, "damage reduction", "伤害减免");
    text = string.gsub(text, "health per second", "每秒生命值");
    text = string.gsub(text, "movement speed", "移动速度");
    text = string.gsub(text, "critical damage", "暴击伤害");
    text = string.gsub(text, "area of effect", "效果范围");
    text = string.gsub(text, "damage", "伤害");
    text = string.gsub(text, "gold", "金币");
    text = string.gsub(text, "area$", "效果范围");

    return marker .. text;
end
local function SlotTip(self)
	local info = SLOT_INFO[self.slot] or { "" };
	local a = self.piece;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	if not a then
		GameTooltip:SetText(info[1], TITLE[1], TITLE[2], TITLE[3]);
		GameTooltip:AddLine(L["Nothing worn yet."], GRAY[1], GRAY[2], GRAY[3]);
		GameTooltip:Show();
		return;
	end
	local word, r, g, b = PieceQuality(a);
	GameTooltip:SetText(TranslateArmorName(a), r, g, b);
	local label = word;
	if a.kind and a.kind ~= "" then
		label = label .. " " .. TranslateArmorKind(a.kind);
	end
	label = label ~= "" and label .. "  ·  " .. info[1] or info[1];
	if a.ilvl then
		label = label .. "  ·  " .. string.format(L["Item Level %d"], a.ilvl) .. AZS_ItemMythic(a.ilvl);
	end
	GameTooltip:AddLine(label, 0.6, 0.6, 0.6);
	local scale = AZS_GEN.pieces and AZS_GEN.pieces.scale;
	local maxStars = a.ilvl and AZS_GEN.itemStars and table.getn(AZS_GEN.itemStars) or (scale and scale.top);
	if maxStars then
		GameTooltip:AddLine(string.format(L["Stars: %d / %d"], tonumber(a.stars) or 0, maxStars), 1, 0.82, 0);
	end
	if a.ilvl then
		for line in string.gmatch(tostring(a.implicit or ""), "[^%^]+") do
			GameTooltip:AddLine(TranslateArmorStat(line), 1, 1, 1);
		end
		for line in string.gmatch(tostring(a.affixes or ""), "[^%^]+") do
			GameTooltip:AddLine(AZS_AffixText(TranslateArmorStat(line), "", "|cff33ff33", true), 1, 1, 1, true);
		end
	else
		for _, line in ipairs(StatTexts(PieceStats(a.stats))) do
			GameTooltip:AddLine(line[2] .. " " .. line[1], GREEN[1], GREEN[2], GREEN[3]);
		end
	end
	if a.setCount then
		local pieces = AZS_GEN.itemRules.setPieces;
		GameTooltip:AddLine(" ");
		GameTooltip:AddLine(string.format("%s  (%d/%d)", a.set, math.min(a.setCount, pieces[2]), pieces[2]), r, g, b);
		for i, text in ipairs({ a.setTwo, a.setFour }) do
			if text ~= "" then
				local color = a.setCount >= pieces[i] and "|cff" .. AZS_ItemHex(a.rarity, a.set) or "|cff777777";
				GameTooltip:AddLine(string.format("%s(%d) %s|r", color, pieces[i], text), 1, 1, 1, true);
			end
		end
	end
	for _, s in ipairs(frame.sets or {}) do
		if a.set == s.name and s.rarity == tonumber(a.setTier or (not a.ilvl and a.rarity)) then
			GameTooltip:AddLine(" ");
			GameTooltip:AddLine(string.format("%s  (%d/%d)", s.name, math.min(s.n, s.of), s.of), r, g, b);
			for _, bonus in ipairs(s.bonuses) do
				GameTooltip:AddLine(BonusText(bonus), 1, 1, 1, 1);
			end
		end
	end
	GameTooltip:Show();
end

-- the paper doll's slots, made as a piece or an empty slot first shows in them
local slots = {};

local function Slot(slot)
	if slots[slot] then
		return slots[slot];
	end
	local place = DOLL[slot];
	local f = CreateFrame("Frame", nil, stage);
	f:SetWidth(SIZE);
	f:SetHeight(SIZE);
	f:SetFrameLevel(stage:GetFrameLevel() + 5);
	f:EnableMouse(true);
	local corner = place[1] < 0 and "TOPLEFT" or "TOPRIGHT";
	local top = math.floor((STAGE_HEIGHT - DOLL_ROWS * SIZE - (DOLL_ROWS - 1) * DOLL_GAP) / 2);
	f:SetPoint(corner, stage, corner, -place[1] * DOLL_EDGE, -top - (place[2] - 1) * (SIZE + DOLL_GAP));
	f.slot = slot;
	f.icon = f:CreateTexture("AZSInspectSlot" .. slot, "ARTWORK");
	f.icon:SetWidth(SIZE);
	f.icon:SetHeight(SIZE);
	f.icon:SetPoint("CENTER", f, "CENTER", 0, 0);
	f.ring, f.glow = AZS_IconRim(f, f.icon, SIZE);
	f.rank = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal");
	f.rank:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -2);
	AzFont(f.rank, 13, "NumberFontNormal");
	f.rank:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
	local left = place[1] < 0;
	f.itemName = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	f.itemName:SetPoint(left and "LEFT" or "RIGHT", f, left and "RIGHT" or "LEFT", left and 6 or -6, 0);
	f.itemName:SetWidth((WIDTH - 32) / 2 - SIZE - 2 * DOLL_EDGE);
	f.itemName:SetJustifyH(left and "LEFT" or "RIGHT");
	f.itemName:SetMaxLines(2);
	f.itemName:Hide();
	f:SetScript("OnEnter", SlotTip);
	f:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	slots[slot] = f;
	return f;
end

-- the spells known, in a row under the stage
local spellLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
spellLabel:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -12);
AzFont(spellLabel, 13, "GameFontNormal");
spellLabel:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
spellLabel:SetText(L["SPELLS"]);

local spellIcons = {};

local function SpellIcon(i)
	if spellIcons[i] then
		return spellIcons[i];
	end
	local f = CreateFrame("Frame", nil, frame);
	f:SetWidth(SIZE);
	f:SetHeight(SIZE);
	f:EnableMouse(true);
	local span = SPELL_SLOTS * SIZE + (SPELL_SLOTS - 1) * SPELL_GAP;
	local stageWidth = WIDTH - 2 * (INSET_X + 16);
	f:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", (stageWidth - span) / 2 + (i - 1) * (SIZE + SPELL_GAP), -34);
	f.icon = f:CreateTexture("AZSInspectSpell" .. i, "ARTWORK");
	f.icon:SetWidth(SIZE);
	f.icon:SetHeight(SIZE);
	f.icon:SetPoint("CENTER", f, "CENTER", 0, 0);
	f.ring = AZS_IconRim(f, f.icon, SIZE);
	f.rank = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal");
	f.rank:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -2);
	AzFont(f.rank, 13, "NumberFontNormal");
	f.rank:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
	f:SetScript("OnEnter", function(self)
		if not self.spellID then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetHyperlink("spell:" .. self.spellID);
		-- the hero's own spells, and a friend's once the server told theirs (AZSPEERTIP), carry their
		-- rank in the tooltip already (Spells.lua)
		local told = frame.unit == "player" and AZS_SPELLTIPS or AZS_PeerTip(frame.name, self.spellKey);
		if (self.level or 0) > 0 and not told then
			GameTooltip:AddLine(string.format(L["Rank %d"], tonumber(self.level) or 0), 0.6, 0.6, 0.6);
		end
		GameTooltip:Show();
	end);
	f:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	spellIcons[i] = f;
	return f;
end

-- the jewelry worn
local gearLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
gearLabel:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -82);
AzFont(gearLabel, 13, "GameFontNormal");
gearLabel:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
gearLabel:SetText(L["JEWELRY"]);
local empty = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable");
empty:SetPoint("TOP", stage, "BOTTOM", 0, -116);
AzFont(empty, 14, "GameFontDisable");
empty:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
empty:SetText(L["Nothing worn yet."]);

local icons = {};

local function Icon(i)
	if icons[i] then
		return icons[i];
	end
	local f = CreateFrame("Frame", nil, frame);
	f:SetWidth(SIZE);
	f:SetHeight(SIZE);
	f:EnableMouse(true);
	f.icon = f:CreateTexture("AZSInspectIcon" .. i, "ARTWORK");
	f.icon:SetWidth(SIZE);
	f.icon:SetHeight(SIZE);
	f.icon:SetPoint("CENTER", f, "CENTER", 0, 0);
	f.ring, f.glow = AZS_IconRim(f, f.icon, SIZE);
	f.rank = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal");
	f.rank:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -2);
	AzFont(f.rank, 13, "NumberFontNormal");
	f.rank:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
	f:SetScript("OnEnter", function(self)
		local g = self.gear;
		if not g then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetText(string.format("|c%s%s|r", RARITY_COLOR[g.rarity] or "ffffffff", g.name or g.bonus or ""));
		local kind = SLOT_LABEL[g.slot] or "";
		if g.slot == "amulet" then
			kind = kind .. " · " .. string.format(L["rank %d"], tonumber(g.amount) or 1);
		end
		GameTooltip:AddLine(kind, 0.6, 0.6, 0.6);
		GameTooltip:AddLine(string.gsub(g.text or "", " · ", "\n"), 1, 1, 1, 1);
		GameTooltip:Show();
	end);
	f:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	icons[i] = f;
	return f;
end

-- the row of icons, centred under the stage
local function PlaceIcons(n)
	local stageWidth = WIDTH - 2 * (INSET_X + 16);
	for i = 1, n do
		local row = math.floor((i - 1) / PER_ROW);
		local inRow = math.min(PER_ROW, n - row * PER_ROW);
		local col = (i - 1) % PER_ROW;
		local span = inRow * SIZE + (inRow - 1) * GAP;
		local f = Icon(i);
		f:ClearAllPoints();
		f:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", (stageWidth - span) / 2 + col * (SIZE + GAP),
			-106 - row * (SIZE + 14));
	end
end

-- the key that opens and closes the window, at its foot
local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
hint:SetPoint("BOTTOM", frame, "BOTTOM", 0, INSET_Y + 4);
AzFont(hint, 12, "GameFontDisableSmall");
hint:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);

local function UpdateHint()
	local key = GetBindingKey and GetBindingKey("AZS_INSPECT");
	if key then
		hint:SetText(string.format(L["|cffffea89%s|r  Character  ·  |cffffea89Esc|r  Close"], key));
	else
		hint:SetText(L["Bind a key: Key Bindings, Azeroth Survivors, Character"]);
	end
end

-- The panels beside the window, one's own alone, full height: the stats on the right (AZSSTATS
-- as the run acts on them, AZSRUN's tally), the gear on the left (AZSARMOR: what the worn armor
-- and weapons add together, and the sets they build toward). Each has its title, a line under it
-- and a rule, then its rows.
local ROW_HEIGHT, HEAD_HEIGHT = 14, 22;
-- where a panel's rows start below its top: its rule is the window's (HEAD_H under the border)
local ROWS_TOP = INSET_Y + HEAD_H + 6;

local function Panel(name, width, text, left)
	local p = CreateFrame("Frame", name, frame);
	p:SetWidth(width);
	if left then
		p:SetPoint("TOPRIGHT", frame, "TOPLEFT", 4, 0);
		p:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 4, 0);
	else
		p:SetPoint("TOPLEFT", frame, "TOPRIGHT", -4, 0);
		p:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -4, 0);
	end
	p:EnableMouse(true);
	p:SetBackdrop(BACKDROP);
	p:SetBackdropColor(0.03, 0.03, 0.04, 0.96);
	local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
	title:SetPoint("TOP", p, "TOP", 0, -INSET_Y - 8);
	AzFont(title, 22, "GameFontNormalLarge");
	title:SetTextColor(TITLE[1], TITLE[2], TITLE[3]);
	title:SetText(text);
	p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
	p.sub:SetPoint("TOP", title, "BOTTOM", 0, -4);
	AzFont(p.sub, 14, "GameFontHighlight");
	p.sub:SetTextColor(OFFWHITE[1], OFFWHITE[2], OFFWHITE[3]);
	local rule = p:CreateTexture(nil, "ARTWORK");
	rule:SetTexture("Interface\\Buttons\\WHITE8X8");
	rule:SetHeight(1);
	rule:SetPoint("TOPLEFT", p, "TOPLEFT", INSET_X + 16, -INSET_Y - HEAD_H);
	rule:SetPoint("TOPRIGHT", p, "TOPRIGHT", -INSET_X - 16, -INSET_Y - HEAD_H);
	p.rows = {};
	return p;
end

local stats = Panel("AZSInspectStats", STATS_WIDTH, L["Stats"]);
local gearPanel = Panel("AZSInspectGear", GEAR_WIDTH, L["Equipment"], true);
local gearScroll = CreateFrame("ScrollFrame", "AZSInspectGearScroll", gearPanel, "UIPanelScrollFrameTemplate");
gearScroll:SetPoint("TOPLEFT", gearPanel, "TOPLEFT", 0, -ROWS_TOP);
gearScroll:SetPoint("BOTTOMRIGHT", gearPanel, "BOTTOMRIGHT", -INSET_X - 14, INSET_Y + 8);
local gearRows = CreateFrame("Frame", nil, gearScroll);
gearRows:SetWidth(GEAR_WIDTH - 18);
gearRows:SetHeight(1);
gearRows.rows = {};
gearScroll:SetScrollChild(gearRows);

local function Row(panel, i)
	if panel.rows[i] then
		return panel.rows[i];
	end
	local f = CreateFrame("Frame", nil, panel);
	f:SetHeight(ROW_HEIGHT);
	f:SetPoint("LEFT", panel, "LEFT", INSET_X + 16, 0);
	f:SetPoint("RIGHT", panel, "RIGHT", -INSET_X - 16, 0);
	f:EnableMouse(true);
	f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	f.name:SetPoint("LEFT", f, "LEFT", 0, 0);
	f.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	f.value:SetPoint("RIGHT", f, "RIGHT", 0, 0);
	f.bar = f:CreateTexture(nil, "BACKGROUND");
	f.bar:SetTexture("Interface\\Buttons\\WHITE8X8");
	f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0);
	f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0);
	f.bar:SetHeight(1);
	f:SetScript("OnEnter", function(self)
		if not self.tip then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetText(self.label or "", TITLE[1], TITLE[2], TITLE[3]);
		GameTooltip:AddLine(self.tip, 1, 1, 1, 1);
		GameTooltip:Show();
	end);
	f:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	panel.rows[i] = f;
	return f;
end

-- One line of a panel at `y` below its top: a head ({ head = text, tip = text }), a row ({ name,
-- value, tip, color = { r, g, b } for the name }) or a wrapped text ({ text = text, gap = room
-- under it }). Returns the `y` under it.
local function PaintLine(f, panel, line, y)
	f:ClearAllPoints();
	f:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET_X + 16, y);
	f:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -INSET_X - 16, y);
	f.label, f.tip = line.head or line[1], line.tip or line[3];
	f:Show();
	if f.text then
		f.text:Hide();
	end
	if line.text then
		if not f.text then
			f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
			f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0);
			f.text:SetJustifyH("LEFT");
			AzFont(f.text, 12, "GameFontHighlightSmall");
		end
		-- the panel's width is its own (SetWidth), so GetWidth answers it
		f.text:SetWidth(panel:GetWidth() - 2 * (INSET_X + 16));
		f.text:SetText(line.text);
		f.text:Show();
		f.name:SetText("");
		f.value:SetText("");
		f.bar:Hide();
		local h = math.ceil(f.text.GetStringHeight and f.text:GetStringHeight() or 12) + (line.gap or 2);
		f:SetHeight(h);
		return y - h;
	end
	if line.head then
		f:SetHeight(HEAD_HEIGHT);
		AzFont(f.name, 13, "GameFontNormal");
		f.name:SetPoint("LEFT", f, "BOTTOMLEFT", 0, 9);
		f.name:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
		f.name:SetText(line.head);
		f.value:SetText("");
		f.bar:SetVertexColor(NORMAL[1], NORMAL[2], NORMAL[3], 0.25);
		f.bar:Show();
		return y - HEAD_HEIGHT - 2;
	end
	local c = line.color or OFFWHITE;
	f:SetHeight(ROW_HEIGHT);
	AzFont(f.name, 13, "GameFontHighlightSmall");
	AzFont(f.value, 13, "GameFontHighlightSmall");
	f.name:SetPoint("LEFT", f, "LEFT", 0, 0);
	f.name:SetTextColor(c[1], c[2], c[3]);
	f.name:SetText(line[1]);
	f.value:SetTextColor(1, 1, 1);
	f.value:SetText(line[2]);
	f.bar:Hide();
	return y - ROW_HEIGHT;
end

local function Num(v)
	return tonumber(v) or 0;
end

local function Pct(v, sign)
	return (sign or "") .. tostring(Num(v)) .. "%";
end

-- Each section's rows as { name, value, tip, shown }; a row whose `shown` is false is left out.
local function StatLines()
	local s, r = AZS_RUNSTATS, AZS_RUN;
	local t = AZS_GetRunTime and AZS_GetRunTime();
	local kills = tostring(Num(r.kills));
	-- the elites slain: `ek` (AzerothSurvivorsAPI gives `el` the elites alive)
	local elites = Num(r.ek or r.el);
	if elites > 0 then
		kills = string.format(L["%s  |cff999999(%d elites)|r"], kills, elites);
	end
	local reduction = Pct(s.red);
	if Num(s.cap) > 0 and Num(s.red) >= Num(s.cap) then
		reduction = Capped(reduction, s.red, s.cap);
	elseif Num(s.cap) > 0 then
		reduction = string.format("%s  |cff999999/ %s|r", reduction, Pct(s.cap));
	end
	local speed = Pct(s.spd, "+");
	if Num(s.run) > 0 then
		speed = string.format(L["%s  |cff999999%.1f yd/s|r"], speed, Num(s.run));
	end
	local lifesteal = Num(s.ls);
	local lifestealHealed = AZS.GetLifestealHealing and AZS.GetLifestealHealing() or 0;
	local lifestealTip = L["Share of damage dealt that heals you."] .. "\n" ..
		L["Healing Done"] .. ": " .. AZS.CombatAmount(lifestealHealed);
	-- Multi-Strike may pass 100%; its cap is the run's own (`AZSCAPS`), so the tip says it as the run has it.
	local caps = AZS_GetStatCaps and AZS_GetStatCaps() or {};
	local multiCap = Num(caps.multi);
	return {
		{ head = L["RUN"] },
		{ L["Time"], t and string.format("%d:%02d", math.floor(t / 60), math.floor(t) % 60) or "-",
			L["How long the run has lasted."] },
		{ L["Experience"], string.format("%d / %d", Num(r.xp), Num(r.xpn)), L["Experience to the next level."] },
		{ L["Kills"], kills, L["Enemies slain this run, elites among them."] },
		{ L["Gold"], tostring(Num(r.gold)), L["Gold to spend on caches and rerolls."] },
		{ L["Rerolls"], tostring(Num(r.rr)), L["Free rerolls of a hand of cards."] },
		{ L["Extra lives"], tostring(Num(s.lives)), L["Times you rise again at half health."], Num(s.lives) > 0 },
		{ head = L["OFFENSE"] },
		{ L["Damage"], Pct(s.dmg, "+"), L["More damage for every spell, from jewelry and passives."] },
		{ L["Critical strike"], Capped(Pct(s.crit), s.crit, caps.crit), L["Chance for a hit to strike critically."] },
		{ L["Critical damage"], Pct(s.critd, "+"), L["How much more a critical strike deals."] },
		{ L["Cooldown reduction"], Capped(Pct(s.cdr), s.cdr, caps.cdr), L["Every spell casts this much sooner, at most 80%."] },
		{ L["Area of effect"], Pct(s.area, "+"), L["Larger areas for every spell that has one."] },
		{ L["Extra targets"], tostring(Num(s.tgt)), L["More targets for every spell that picks them."] },
		{ L["Double strike"], Capped(Pct(s.double), s.double, 100), L["Chance for a hit to strike twice, at most 100%."], Num(s.double) > 0 },
		{ L["Echo"], Capped(Pct(s.echo), s.echo, caps.echo), L["Chance for a spell to cast twice, at most 100%."], Num(s.echo) > 0 },
		{ L["Multi-Strike"], Capped(Pct(s.multi), s.multi, caps.multi), string.format(L["Every 100%% is one extra hit on the enemy a hit strikes, the rest the chance of one more. At most %d%%."], multiCap), Num(s.multi) > 0 },
		{ head = L["DEFENSE"] },
		{ L["Health"], AZS.CombatPair(r.hp or 0, r.hpm or 0), L["Your health now and at most."] },
		{ L["Shield"], AZS.CombatAmount(r.sh or 0), L["Damage your shield still absorbs."], Num(r.sh) > 0 },
		{ L["Damage reduction"], reduction, L["Less damage taken from every hit, up to the cap."] },
		{ L["Health per second"], AZS.CombatAmount(s.regen or 0), L["Health you regain every second."] },
		{ L["Lifesteal"], tostring(lifesteal) .. "%", lifestealTip, lifesteal > 0 or lifestealHealed > 0 },
		{ L["Health per kill"], AZS.CombatAmount(s.kh or 0), L["Health you regain for every kill."], Num(s.kh) > 0 },
		{ L["Thorns"], Pct(s.thorns), L["Share of a melee hit the attacker takes back."], Num(s.thorns) > 0 },
		{ head = L["UTILITY"] },
		{ L["Movement speed"], speed, L["How much faster you run."] },
		{ L["Pickup range"], Pct(s.pick, "+"), L["How far away you collect experience and gold."] },
		{ L["Gold find"], Pct(s.gold, "+"), L["More gold from every coin."] },
		{ L["Experience gain"], Pct(s.xp, "+"), L["More experience from every orb."], Num(s.xp) > 0 },
		{ L["Luck"], Pct(s.luck, "+"), L["Better odds of rarer cards and jewelry."], Num(s.luck) > 0 },
		{ L["Buff strength"], Pct(s.buff, "+"), L["Shields, thorns and buffs are this much stronger."], Num(s.buff) > 0 },
		{ L["Damage over time"], Pct(s.dot, "+"), L["Damage over time ticks this much faster."], Num(s.dot) > 0 },
	};
end

function frame:RefreshStats()
	if not stats:IsShown() then
		return;
	end
	stats.sub:SetText(AZS_ZoneTitle and AZS_ZoneTitle() or "");
	local y = -ROWS_TOP;
	local n = 0;
	for _, line in ipairs(StatLines()) do
		if line.head or line[4] ~= false then
			n = n + 1;
			y = PaintLine(Row(stats, n), stats, line, y);
		end
	end
	for i = n + 1, table.getn(stats.rows) do
		stats.rows[i]:Hide();
	end
end

-- The gear panel's lines: the worn stats, active powers and set bonuses.
function frame:RefreshGear(armor, sets, powers)
	local worn, total = 0, {};
	for _, a in ipairs(armor) do
		if tonumber(a.rarity) then
			worn = worn + 1;
			for kind, v in pairs(PieceStats(a.stats)) do
				total[kind] = (total[kind] or 0) + v;
			end
		end
	end
	gearPanel.sub:SetText(string.format(L["%d of %d slots filled"], worn, table.getn(armor)));
	local lines = { {
		head = L["GEAR BONUSES"], tip = self.watch and "Equipment worn for this run."
			or L["What your worn gear adds to every run. Gear that drops in this run is worn from the next run on."],
	} };
	-- What is worn adds a capped stat only up to its cap, however much the pieces roll.
	local caps = AZS_GEN.itemRules.gearCaps or {};
	for kind, cap in pairs(caps) do
		if total[kind] then
			total[kind] = math.min(total[kind], cap);
		end
	end
	for _, t in ipairs(StatTexts(total)) do
		table.insert(lines, { t[1], Capped("|cff6be36d" .. t[2] .. "|r", total[t[3]], caps[t[3]]) });
	end
	if worn == 0 then
		table.insert(lines, { text = "|cff808080" .. L["Nothing worn yet."] .. "|r" });
	end
	if table.getn(powers) > 0 then
		table.insert(lines, { head = L["Legendary"] });
		for _, power in ipairs(powers) do
			table.insert(lines, { text = "|cffff8000" .. power.name .. "|r\n" .. power.text, gap = 8 });
		end
	end
	if table.getn(sets) > 0 then
		table.insert(lines, { head = L["SET BONUSES"] });
	end
	for _, s in ipairs(sets) do
		local word, r, g, b = Rarity(s.rarity);
		local name = s.name;
		if word ~= "" and string.lower(word) ~= string.lower(name) then
			name = name .. "  |cff999999" .. word .. "|r";
		end
		table.insert(lines, { name, string.format("%d/%d", math.min(s.n, s.of), s.of), color = { r, g, b } });
		for _, bonus in ipairs(s.bonuses) do
			table.insert(lines, { text = BonusText(bonus), gap = 8 });
		end
	end
	local y = 0;
	for i, line in ipairs(lines) do
		y = PaintLine(Row(gearRows, i), gearRows, line, y);
	end
	for i = table.getn(lines) + 1, table.getn(gearRows.rows) do
		gearRows.rows[i]:Hide();
	end
	gearRows:SetHeight(math.max(1, -y));
	gearScroll:UpdateScrollChildRect();
end

-- The paper doll and the gear panel for `armor` (AZSARMOR's rows). Before any piece is worn,
-- the armor slots stand empty: AZS_GEN.pieces
-- names them (`profile` marks armor, the weapons have none).
function frame:RefreshDoll(armor, token, powers)
	for _, f in pairs(slots) do
		f.piece = nil;
		f:Hide();
	end
	if not armor then
		self.sets = nil;
		gearPanel:Hide();
		return;
	end
	if table.getn(armor) == 0 and AZS_GEN.pieces then
		armor = {};
		for slot, def in pairs(AZS_GEN.pieces.slots) do
			if def.profile then
				table.insert(armor, { slot = slot });
			end
		end
	end
	local class = token and AZS_GEN.classByToken[token];
	self.sets = Sets(armor, class and class.key or "");
	for _, a in ipairs(armor) do
		local slot = tonumber(a.slot);
		if slot and DOLL[slot] then
			local f = Slot(slot);
			local worn = tonumber(a.rarity) ~= nil;
			f.piece = worn and a or nil;
			local path = worn and "Interface\\Icons\\" .. ((a.icon and a.icon ~= "") and a.icon or "INV_Misc_QuestionMark")
				or "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. ((SLOT_INFO[slot] or {})[2] or "Chest");
			if SetPortraitToTexture then
				SetPortraitToTexture(f.icon:GetName(), path);
			else
				f.icon:SetTexture(path);
				f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
			end
			f.icon:SetVertexColor(worn and 1 or 0.55, worn and 1 or 0.55, worn and 1 or 0.55);
			if worn then
				local _, r, g, b = PieceQuality(a);
				f.glow:SetVertexColor(r, g, b);
				f.glow:Show();
				f.itemName:SetTextColor(r, g, b);
			else
				f.glow:Hide();
				f.itemName:SetTextColor(unpack(GRAY));
			end
			if self.watch then
				f.itemName:SetText(worn and TranslateArmorName(a) or SLOT_INFO[slot][1]);
				f.itemName:Show();
			else
				f.itemName:Hide();
			end
			local stars = tonumber(a.stars) or 0;
			f.rank:SetText(stars > 0 and stars or "");
			f:Show();
		end
	end
	gearPanel:Show();
	self:RefreshGear(armor, self.sets, powers);
end

-- the clock runs on between the run's lines
local tick = 0;
stats:SetScript("OnUpdate", function(_, dt)
	tick = tick + dt;
	if tick > 0.5 then
		tick = 0;
		frame:RefreshStats();
	end
end);

function frame:Refresh()
	local unit, watch = self.unit, self.watch;
	if not watch and (not unit or not UnitExists(unit)) then
		self:Hide();
		return;
	end
	local name, localized, token, level, gear, spells, armor, me;
	if watch then
		local class = AZS_GEN.classById[watch.class];
		name, level = watch.name, watch.lvl;
		token = class and class.token;
		localized = token and LOCALIZED_CLASS_NAMES_MALE[token];
		gear, armor = watch.jewelry, watch.armor;
		spells = AZS_List(watch.spells or "", { "key", "spell", "rank" });
	else
		name, level = UnitName(unit), UnitLevel(unit);
		localized, token = UnitClass(unit);
		me = UnitIsUnit(unit, "player");
		if me then
			gear, spells, armor = AZS_GEAR, AZS_SPELLS, AZS_ARMOR or {};
		else
			local peer = AZS_PEERS[name];
			gear = peer and peer.gear;
			spells = peer and peer.spells;
			token = token or (peer and peer.class);
		end
	end
	gear = gear or {};
	spells = spells or {};
	self.name = name;
	local color = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token];
	local r, g, b = TITLE[1], TITLE[2], TITLE[3];
	if color then
		r, g, b = color.r, color.g, color.b;
	end
	title:SetTextColor(r, g, b);
	rule:SetVertexColor(r, g, b, 0.5);
	title:SetText(name or "");
	sub:SetText(string.format(L["Level %d %s"], tonumber(level) or 1, localized and L[localized] or ""));
	if watch then
		hint:SetText("|cffffea89Esc|r  Close");
		turn:Hide();
	else
		UpdateHint();
		turn:Show();
	end
	if me then
		stats:Show();
		self:RefreshStats();
	else
		stats:Hide();
	end
	self.doll = armor ~= nil;
	FitPane();
	self:RefreshDoll(armor, token, me and AZS_POWERS or {});

	-- the hero, put on the stage once: the lists below refresh on every line the run sends
	if watch then
		AZSInspect_Return();
		self.modelUnit = nil;
	elseif self.modelUnit == unit then
		-- already standing there
	elseif me then
		self.modelUnit = unit;
		local pane = Borrow("CharacterModelFrame");
		if pane and pane.SetUnit then
			pane:SetUnit("player");
		end
	else
		self.modelUnit = unit;
		if not InspectModelFrame and LoadAddOn then
			LoadAddOn("Blizzard_InspectUI");
		end
		if InspectFrame then
			InspectFrame.unit = unit;
		end
		if NotifyInspect then
			NotifyInspect(unit);
		end
		local pane = Borrow("InspectModelFrame");
		if pane and pane.SetUnit then
			pane:SetUnit(unit);
		end
	end

	-- the spells: AZSSPELLS rows for oneself, AZSPEER's for a friend, both `spell` and `rank`
	local shownSpells = math.min(table.getn(spells), SPELL_SLOTS);
	for i = 1, shownSpells do
		local f = SpellIcon(i);
		local s = spells[i];
		local _, _, icon = GetSpellInfo(s.spell or 0);
		f.spellID = s.spell;
		f.spellKey = s.key;
		f.level = tonumber(s.rank) or 1;
		local path = icon or "Interface\\Icons\\INV_Misc_QuestionMark";
		if SetPortraitToTexture then
			SetPortraitToTexture(f.icon:GetName(), path);
		else
			f.icon:SetTexture(path);
			f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		end
		f.rank:SetText(f.level > 1 and f.level or "");
		f:Show();
	end
	for i = shownSpells + 1, table.getn(spellIcons) do
		spellIcons[i].spellID = nil;
		spellIcons[i]:Hide();
	end

	local n = table.getn(gear);
	PlaceIcons(n);
	for i = 1, n do
		local g = gear[i];
		local f = Icon(i);
		f.gear = g;
		local path = "Interface\\Icons\\" .. ((g.icon and g.icon ~= "") and g.icon or "INV_Misc_QuestionMark");
		if SetPortraitToTexture then
			SetPortraitToTexture(f.icon:GetName(), path);
		else
			f.icon:SetTexture(path);
			f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		end
		local rgb = RARITY_RGB[g.rarity or 0];
		if rgb then
			f.glow:SetVertexColor(rgb[1], rgb[2], rgb[3]);
			f.glow:Show();
		else
			f.glow:Hide();
		end
		f.rank:SetText(g.slot == "amulet" and (g.amount or "") or "");
		f:Show();
	end
	for i = n + 1, table.getn(icons) do
		icons[i].gear = nil;
		icons[i]:Hide();
	end
	if n > 0 then
		empty:Hide();
	else
		empty:Show();
	end
end

frame:SetScript("OnHide", function(self)
	self.watch = nil;
	self.modelUnit = nil;
	AZSInspect_Return();
	if ClearInspectPlayer then
		ClearInspectPlayer();
	end
end);

-- Under the Game Menu and the windows it opens. All are DIALOG, and the C key works while the menu
-- is up, so a window opened after it drew over the menu's buttons, the hero and the jewelry on top.
-- It stands in HIGH while one is open (SetFrameStrata takes the panels and every part along).
local function PlaceStrata()
	local strata = AZS.MenuOpen and AZS.MenuOpen() and "HIGH" or "DIALOG";
	if frame:GetFrameStrata() ~= strata then
		frame:SetFrameStrata(strata);
	end
end
frame:HookScript("OnShow", PlaceStrata);
frame:SetScript("OnUpdate", PlaceStrata);

-- Opens the window on `unit` ("player" or "partyN"); the same unit again closes it.
function AZS_InspectUnit(unit)
	if frame:IsShown() and frame.unit and UnitIsUnit(frame.unit, unit) then
		frame:Hide();
		return;
	end
	if not UnitExists(unit) then
		return;
	end
	frame.unit = unit;
	frame.watch = nil;
	frame.name = nil;
	frame:Show();
	frame:Refresh();
end

function AZS_InspectWatchedHero(hero)
	if frame:IsShown() and frame.watch and frame.watch.guid == hero.guid then
		frame:Hide();
		return;
	end
	frame.unit, frame.watch = nil, hero;
	frame:Show();
	frame:Refresh();
end

function AZS_ToggleInspect()
	AZS_InspectUnit("player");
end

-- A click on a friend's party frame opens theirs. The frames are the party header's children,
-- made once the group exists, so they are looked for as it changes.
local hooked = {};
local function HookInspectButton(button)
	if not button or hooked[button] or not button.HookScript then
		return;
	end
	hooked[button] = true;
	button:HookScript("OnClick", function(self, mouseButton)
		local clickedButton = mouseButton or arg1;
		if clickedButton ~= "RightButton" then
			return;
		end
		local unit = self.unit;
		if (not unit or unit == "") and self.GetAttribute then
			local ok, value = pcall(self.GetAttribute, self, "unit");
			if ok then
				unit = value;
			end
		end
		if unit and unit ~= "" and not UnitIsUnit(unit, "player") then
			AZS_InspectUnit(unit);
		end
	end);
end

local function HookParty()
	for _, prefix in ipairs(PARTY_FRAMES) do
		for i = 1, 4 do
			HookInspectButton(_G[prefix .. i]);
		end
	end
end

-- The game's actual 25-player raid frame buttons (verified in-game):
-- AzerothSurvivorsRaid25UnitButton8 -> raid8.
local function HookRaid()
	for i = 1, 40 do
		HookInspectButton(_G["AzerothSurvivorsRaid25UnitButton" .. i]);
	end
end

local watcher = CreateFrame("Frame");
watcher:RegisterEvent("PLAYER_ENTERING_WORLD");
watcher:RegisterEvent("PLAYER_LEAVING_WORLD");
watcher:RegisterEvent("PARTY_MEMBERS_CHANGED");
watcher:RegisterEvent("RAID_ROSTER_UPDATE");
watcher:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LEAVING_WORLD" then
		AZS_POWERS = nil;
		return;
	end
	HookParty();
	HookRaid();
	if frame:IsShown() then
		frame:Refresh();
	end
end);
-- the header builds its buttons a moment after the roster changes
local since = 0;
watcher:SetScript("OnUpdate", function(self, dt)
	since = since + dt;
	if since > 2 then
		since = 0;
		HookParty();
		HookRaid();
	end
end);