-- Any number of classes in the run addon: the colour, icon-coordinate and name tables the stock UI
-- reads by class token, filled for every class the packs generate (AZS_GEN.classes) that lacks an
-- entry (a mod's class on a free id), and the crest helper the hero menu has too. Existing entries
-- are never touched: Compat.lua keeps its own Monk and Demon Hunter ones.

local CREST = "Interface\\ForeverLogin\\charactercreate\\button-classicon-";
local ICONS = "Interface\\Icons\\";
local UNKNOWN = ICONS .. "INV_Misc_QuestionMark";
local gen = AZS_GEN or {};
local L = AZS_L or setmetatable({}, { __index = function(_, k) return k end });

-- Paints `texture` with the class's crest; with no token it clears the texture. SetTexture answers
-- nil when the crest is not in the archives: the class's spell icon (the full square) stands in.
-- The client itself answers the crest path of a class it added from content with that class's
-- icon (benilla-app chr_classes.rs, an alias), so the fallback below serves a client without
-- that alias (an older build, the Lua stand-in tests); the call sites keep this one helper.
function AZS_SetClassIcon(texture, token)
	if not token then
		texture:SetTexture("");
		return;
	end
	if texture:SetTexture(CREST .. string.lower(token)) then
		return;
	end
	local c = gen.classByToken and gen.classByToken[token];
	texture:SetTexture(c and c.classIcon and (ICONS .. c.classIcon) or UNKNOWN);
	texture:SetTexCoord(0, 1, 0, 1);
end

RAID_CLASS_COLORS = RAID_CLASS_COLORS or {};
CLASS_ICON_TCOORDS = CLASS_ICON_TCOORDS or {};
LOCALIZED_CLASS_NAMES_MALE = LOCALIZED_CLASS_NAMES_MALE or {};
LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_FEMALE or {};
for _, c in ipairs(gen.classes or {}) do
	local token = c.token;
	if not RAID_CLASS_COLORS[token] then
		RAID_CLASS_COLORS[token] = { r = c.color[1], g = c.color[2], b = c.color[3], colorStr = "ff" .. c.hex };
	end
	if not CLASS_ICON_TCOORDS[token] then
		CLASS_ICON_TCOORDS[token] = { 0, 1, 0, 1 };
	end
	if not LOCALIZED_CLASS_NAMES_MALE[token] then
		LOCALIZED_CLASS_NAMES_MALE[token] = L[c.name];
	end
	if not LOCALIZED_CLASS_NAMES_FEMALE[token] then
		LOCALIZED_CLASS_NAMES_FEMALE[token] = L[c.name];
	end
end
