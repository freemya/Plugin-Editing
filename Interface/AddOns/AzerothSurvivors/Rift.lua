-- The rift (AZSRIFT: st, got, need, m): the portal on the minimap (the crystals are to be found,
-- the server marks none; the banners count them). A mark within the minimap's reach
-- shows its icon where it lies, one beyond it an arrow on the rim pointing the way. `m` holds the
-- marks as `kind:mx:my` split by "/": `p` the sealed portal, `o` the open one (`c`, a crystal,
-- drawn violet should the server send one), `v` the goblin treasury's portal, gold and pulsing,
-- `w` a portal on the way on to the next boss, red and pulsing.

AZS_RIFT = {};

local CRYSTAL_ICON = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02";
local PORTAL_ICON = "Interface\\Icons\\Spell_Arcane_PortalIronForge";
local RIM_TEXTURE = "Interface\\Buttons\\WHITE8X8";
local ARROW_TEXTURE = "Interface\\Minimap\\Rotating-MinimapArrow";
-- With AzerothSurvivorsUI a mark is our own sign in the role icons' stone ring (tools/art/minimap-icons.py),
-- 4 px larger for the ring; without it the stock icon on a coloured disc.
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local MENU = "Interface\\AddOns\\AzerothSurvivors\\Menu\\";
local OWN_ICONS = HAS_AZERITE and { c = MENU .. "minimap-rift-crystal", p = MENU .. "minimap-portal-sealed",
	o = MENU .. "minimap-portal-open", v = MENU .. "minimap-vault", w = MENU .. "minimap-boss-portal" };
local PIN_SIZE = OWN_ICONS and 20 or 16;
local PORTAL_SIZE = OWN_ICONS and 24 or 20;
local ARROW_SIZE = 24;
local RIM = 2;
local VAULT_ICON = "Interface\\Icons\\INV_Misc_Coin_02";
local CRYSTAL_COLOR = { 0.7, 0.5, 1 };
local PORTAL_COLOR = { 1, 0.3, 0.95 };
local VAULT_COLOR = { 1, 0.82, 0.2 };
local BOSS_PORTAL_COLOR = { 1, 0.3, 0.25 };

local marks = {};
local list = {};

-- A round pin (the icon cut to a circle on a coloured disc) with an arrow for the rim.
local function Mark(i)
	local mark = marks[i];
	if not mark then
		mark = CreateFrame("Frame", nil, Minimap);
		mark:SetWidth(ARROW_SIZE);
		mark:SetHeight(ARROW_SIZE);
		mark:SetFrameLevel(Minimap:GetFrameLevel() + 6);
		local name = "AZSRiftPin" .. i;
		mark.icon = mark:CreateTexture(name .. "Icon", "ARTWORK");
		if OWN_ICONS then
			mark.icon:SetPoint("CENTER", mark, "CENTER", 0, 0);
		else
			mark.rim = mark:CreateTexture(name .. "Rim", "BORDER");
			mark.rim:SetPoint("CENTER", mark, "CENTER", 0, 0);
			SetPortraitToTexture(name .. "Rim", RIM_TEXTURE);
			mark.icon:SetPoint("TOPLEFT", mark.rim, "TOPLEFT", RIM, -RIM);
			mark.icon:SetPoint("BOTTOMRIGHT", mark.rim, "BOTTOMRIGHT", -RIM, RIM);
		end
		mark.iconName = name .. "Icon";
		mark.arrow = mark:CreateTexture(nil, "OVERLAY");
		mark.arrow:SetAllPoints(mark);
		mark.arrow:SetTexture(ARROW_TEXTURE);
		marks[i] = mark;
	end
	return mark;
end

local function SetKind(mark, kind)
	if mark.kind == kind then
		return;
	end
	mark.kind = kind;
	local portal = kind ~= "c";
	local size = portal and PORTAL_SIZE or PIN_SIZE;
	local color = portal and PORTAL_COLOR or CRYSTAL_COLOR;
	local icon = portal and PORTAL_ICON or CRYSTAL_ICON;
	if kind == "v" then
		color, icon = VAULT_COLOR, VAULT_ICON;
	elseif kind == "w" then
		color = BOSS_PORTAL_COLOR;
	end
	mark.arrow:SetVertexColor(color[1], color[2], color[3]);
	if OWN_ICONS then
		mark.icon:SetWidth(size);
		mark.icon:SetHeight(size);
		-- any other letter is drawn as a portal, as the stock pin does
		mark.icon:SetTexture(OWN_ICONS[kind] or OWN_ICONS.p);
		return;
	end
	mark.rim:SetWidth(size);
	mark.rim:SetHeight(size);
	mark.rim:SetVertexColor(color[1], color[2], color[3]);
	SetPortraitToTexture(mark.iconName, icon);
end

function AZS_UpdateRiftMarks()
	local shown = 0;
	local view = AZS_MinimapView and AZS_MinimapView();
	for _, m in ipairs(list) do
		local x, y, radius = AZS_MinimapOffset(m.mx, m.my, view);
		if x then
			shown = shown + 1;
			local mark = Mark(shown);
			SetKind(mark, m.kind);
			local d = math.sqrt(x * x + y * y);
			local edge = radius - ARROW_SIZE / 2;
			if d > edge then
				x, y = x * edge / d, y * edge / d;
				AZS_TurnArrow(mark.arrow, math.atan2(x, y));
				mark.arrow:Show();
				mark.icon:Hide();
				if mark.rim then mark.rim:Hide(); end
			else
				mark.arrow:Hide();
				mark.icon:Show();
				if mark.rim then mark.rim:Show(); end
			end
			-- The open portals pulse.
			if m.kind == "o" or m.kind == "v" or m.kind == "w" then
				mark:SetAlpha(0.65 + 0.35 * math.sin(GetTime() * 5));
			else
				mark:SetAlpha(m.kind == "p" and 1 or 0.85);
			end
			mark:ClearAllPoints();
			mark:SetPoint("CENTER", Minimap, "CENTER", x, y);
			mark:Show();
		end
	end
	for i = shown + 1, #marks do
		marks[i]:Hide();
	end
end

local events = CreateFrame("Frame");

AZS.On("AZSRIFT", function(msg)
	AZS_RIFT = AZS_Fields(msg);
	list = {};
	for entry in string.gmatch(tostring(AZS_RIFT.m or ""), "[^/]+") do
		local kind, mx, my = string.match(entry, "^(%a):([%d%.%-]+):([%d%.%-]+)$");
		if kind then
			table.insert(list, { kind = kind, mx = tonumber(mx), my = tonumber(my) });
		end
	end
	-- the run map's (RunMap.lua)
	AZS_RIFT.marks = list;
	AZS_UpdateRiftMarks();
end);

local wait = 0;
events:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.05;
	AZS_UpdateRiftMarks();
end);
