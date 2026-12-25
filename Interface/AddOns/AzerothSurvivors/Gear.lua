-- The jewelry worn, as a row of round icons over the health bar: rings, trinkets and the amulet
-- from AZSGEAR, each in the cards' grey ring (AZS_IconRim), the amulet's rank on it, and what it
-- gives on hover, its name in its rarity's colour. It sits where AzerothSurvivorsUI's player auras
-- start, which move up a row for it.

-- the ring reaches a little past the icon, so the gap keeps it clear of its neighbours
local SIZE, GAP = 30, 10;
local RARITY_COLOR = AZS_GEN.rarityColor;
local L = AZS_L;
local SLOT_LABEL = { ring = L["Ring"], trinket = L["Trinket"], amulet = L["Amulet"] };

local row = CreateFrame("Frame", "AZSGearRow", UIParent);
row:SetWidth(SIZE);
row:SetHeight(SIZE);
row:Hide();

local icons = {};

local function Icon(i)
	if icons[i] then
		return icons[i];
	end
	local f = CreateFrame("Frame", nil, row);
	f:SetWidth(SIZE);
	f:SetHeight(SIZE);
	f:SetPoint("LEFT", row, "LEFT", (i - 1) * (SIZE + GAP), 0);
	f:EnableMouse(true);
	-- round (SetPortraitToTexture takes the texture's name) over the ring, which shows round it
	f.icon = f:CreateTexture("AZSGearIcon" .. i, "ARTWORK");
	f.icon:SetWidth(SIZE);
	f.icon:SetHeight(SIZE);
	f.icon:SetPoint("CENTER", f, "CENTER", 0, 0);
	f.ring = AZS_IconRim(f, f.icon, SIZE);
	f.rank = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal");
	f.rank:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -2);
	f:SetScript("OnEnter", function(self)
		local g = self.gear;
		if not g then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT");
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

-- Over AzerothSurvivorsUI's health bar where its player frame is, else at the screen's lower left.
local function Anchor()
	row:ClearAllPoints();
	-- the player frame as AzerothSurvivorsUI names it, or as AzeriteUI did before the rename
	local player = _G["AzerothSurvivorsUnitFramePlayer"] or _G["AzeriteUnitFramePlayer"];
	if player then
		row:SetPoint("BOTTOMLEFT", player, "BOTTOMLEFT", 138, 80);
	else
		row:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 178, 156);
	end
end

function AZS_UpdateGearRow()
	local gear = AZS_GEAR or {};
	local n = table.getn(gear);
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
		f.rank:SetText(g.slot == "amulet" and (g.amount or "") or "");
		f:Show();
	end
	for i = n + 1, table.getn(icons) do
		icons[i].gear = nil;
		icons[i]:Hide();
	end
	-- away while another addon draws the build (AzerothSurvivorsAPI's AZS_IsHudShown)
	if n > 0 and (not AZS_IsHudShown or AZS_IsHudShown("build") ~= false) then
		Anchor();
		row:Show();
	else
		row:Hide();
	end
end
