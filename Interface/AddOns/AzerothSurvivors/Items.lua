-- Random loot's shared words (survivors-content items packs, AZS_GEN.item* in Generated/Content.lua):
-- an item's colour, what it is called (its rarity or Set), the light over its sack, its fanfare,
-- the stars on its icon and its affix texts. The loot toast (Loot.lua), the sacks on the ground
-- (LootBags.lua) and the bag window (Bag.lua) read these, so no colour or name lives in them.

local L = AZS_L;

BINDING_NAME_AZS_PICKUP = L["Pick Up Loot"];

local RARITIES = AZS_GEN.itemRarities;
local STARS = AZS_GEN.itemStars;
local RULES = AZS_GEN.itemRules;

-- "rrggbb" to red, green, blue from 0 to 1.
function AZS_HexRgb(hex)
	return tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255,
		tonumber(string.sub(hex, 5, 6), 16) / 255;
end

local function IsSet(set)
	return set ~= nil and set ~= "" and set ~= 0;
end

-- An item's colour as "rrggbb": the sets' for a set item, else its rarity's.
function AZS_ItemHex(rarity, set)
	if IsSet(set) then
		return RULES.setColor;
	end
	local r = RARITIES[tonumber(rarity) or 0] or RARITIES[0];
	return r.color;
end

-- The same as red, green, blue.
function AZS_ItemRgb(rarity, set)
	return AZS_HexRgb(AZS_ItemHex(rarity, set));
end

-- An item above the level a Blood Forge raise reaches (`raiseCap`) only dropped on the highest difficulty or went
-- through the Forge's Mythic step: it carries the packs' label for that (`topLabel` in `topColor`) beside its item level,
-- as the hero menu's Gear window does. "  ·  Mythic" for a line that ends in the item level, the bare word for a list
-- (`bare`), nothing at or below the cap or where the packs name no label.
local MYTHIC_WORD, MYTHIC_COLOR = RULES.topLabel, RULES.topColor or "ffd100";
function AZS_ItemMythic(ilvl, bare)
	local cap = RULES.raiseCap;
	if not (MYTHIC_WORD and cap and cap < (RULES.ilvlCap or 0) and (tonumber(ilvl) or 0) > cap) then
		return "";
	end
	local word = L["rarity|" .. MYTHIC_WORD];
	return (bare and "" or "  ·  ") .. "|cff" .. MYTHIC_COLOR .. (word ~= "rarity|" .. MYTHIC_WORD and word or MYTHIC_WORD) .. "|r";
end

-- What an item is, in the player's language: "Set" for a set item, else its rarity's name.
function AZS_ItemWhat(rarity, set)
	if IsSet(set) then
		return L["Set"];
	end
	local r = RARITIES[tonumber(rarity) or 0];
	return r and L[r.name] or "";
end

-- The beam over an item's sack as "rrggbb", or nil for none: the sets' for a set item, else the
-- highest of its stars that has one, else its rarity's.
function AZS_ItemBeam(rarity, stars, set)
	if IsSet(set) then
		return RULES.setBeam ~= "" and RULES.setBeam or nil;
	end
	for k = math.min(tonumber(stars) or 0, table.getn(STARS)), 1, -1 do
		if STARS[k].beam ~= "" then
			return STARS[k].beam;
		end
	end
	local r = RARITIES[tonumber(rarity) or 0];
	return r and r.beam ~= "" and r.beam or nil;
end

-- Whether an item's drop plays a fanfare: one of its stars says so.
function AZS_ItemFanfare(stars)
	for k = 1, math.min(tonumber(stars) or 0, table.getn(STARS)) do
		if STARS[k].fanfare then
			return true;
		end
	end
	return false;
end

-- The colour of a Legendary's power text: the rarity that carries powers.
local POWER_HEX = "ffffff";
for i = 0, table.getn(RARITIES) do
	if RARITIES[i] and RARITIES[i].power then
		POWER_HEX = RARITIES[i].color;
	end
end

-- An item's stars: up to three raid stars in a row from `point` of `anchor`, tinted by the
-- highest star's beam where it has one. `row:Paint(n)` shows n.
function AZS_StarRow(parent, anchor, point, x, y, size)
	-- Their own frame over the parent's, so an icon's border frame never covers them.
	local holder = CreateFrame("Frame", nil, parent);
	holder:SetAllPoints(anchor);
	holder:SetFrameLevel(parent:GetFrameLevel() + 8);
	local count = table.getn(STARS);
	local row = { holder = holder };
	for k = 1, count do
		local t = holder:CreateTexture(nil, "OVERLAY");
		t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1");
		t:SetWidth(size);
		t:SetHeight(size);
		t:SetPoint(point, anchor, point, x + (k - 1) * (size - 4), y);
		t:Hide();
		row[k] = t;
	end
	row.Paint = function(self, n)
		n = math.min(tonumber(n) or 0, count);
		local beam = n > 0 and STARS[n].beam or "";
		local r, g, b = 1, 1, 1;
		if beam ~= "" then
			r, g, b = AZS_HexRgb(beam);
		end
		for k = 1, count do
			if k <= n then
				self[k]:SetVertexColor(r, g, b);
				self[k]:Show();
			else
				self[k]:Hide();
			end
		end
	end;
	return row;
end

-- Translate the English stat fragments shared by item affixes and implicit stats.
-- Keep the server's ! (greater) and # (Legendary power) markers intact.
function AZS_TranslateItemStat(text)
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

-- Affix texts split by `^` (a greater one's after a `!`, a Legendary's power after a `#`), joined
-- by `sep`: a greater one gold, a power in its rarity's colour, the rest in `color` (a |c escape).
function AZS_AffixText(stats, sep, color, markGreater)
	local out = {};
	for s in string.gmatch(stats or "", "[^%^]+") do
		s = AZS_TranslateItemStat(s);
		local mark = string.sub(s, 1, 1);
		if mark == "!" then
			local suffix = markGreater and ("  " .. L["(greater)"]) or "";
			table.insert(out, "|cffffc94d" .. string.sub(s, 2) .. suffix .. "|r");
		elseif mark == "#" then
			table.insert(out, "|cff" .. POWER_HEX .. string.sub(s, 2) .. "|r");
		else
			table.insert(out, (color or "") .. s .. (color and "|r" or ""));
		end
	end
	return table.concat(out, sep);
end

-- A slot as the server names it (its index or its English name) in the player's language.
function AZS_SlotName(slot)
	local s = AZS_GEN.itemSlots[tonumber(slot) or -1];
	if s then
		return L[s.name];
	end
	return (slot and slot ~= "") and L[tostring(slot)] or "";
end
