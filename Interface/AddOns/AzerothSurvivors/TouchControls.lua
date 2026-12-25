-- The mobile client follows each finger. The addon sizes and positions the run controls.
if not AZS_TouchInfo or not AZS_TouchLayout then
	return;
end

local root = CreateFrame("Frame", "AZSTouchControls", UIParent);
root:SetAllPoints(UIParent);
root:SetFrameStrata("HIGH");
root:Hide();
root:SetScript("OnHide", function() AZS_TouchLayout(); end);

local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask";
local SHADE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\shade-circle";

local function Circle(frame, layer, texture, r, g, b, alpha)
	local circle = frame:CreateTexture(nil, layer);
	circle:SetTexture(texture);
	circle:SetVertexColor(r, g, b, alpha);
	circle:SetAllPoints(frame);
	return circle;
end

local function Disc(frame, opacity, fill)
	Circle(frame, "BACKGROUND", DISC, 0.56, 0.47, 0.32, opacity);
	local inset = Circle(frame, "BORDER", DISC, 0.045, 0.04, 0.035, fill);
	inset:ClearAllPoints();
	inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3);
	inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3);
end

local stick = CreateFrame("Frame", "AZSTouchStick", root);
Disc(stick, 0.24, 0.42);
local knob = CreateFrame("Frame", nil, stick);
Disc(knob, 0.82, 0.86);
Circle(knob, "ARTWORK", SHADE, 0.84, 0.76, 0.62, 0.65);

local function Action(name, label, click)
	local button = CreateFrame("Button", name, root);
	button:RegisterForClicks("LeftButtonUp");
	Disc(button, 0.62, 0.92);
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Round", "ADD");
	if label then
		button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
		button.label:SetPoint("CENTER", button, "CENTER");
		button.label:SetTextColor(1, 0.92, 0.72);
		button.label:SetText(label);
	end
	button:SetScript("OnClick", click);
	return button;
end

-- The client executes the gated JUMP binding when a finger taps this button.
local jump = Action("AZSTouchJump", BINDING_NAME_JUMP or "Jump");
local dash = Action("AZSTouchDash", AZS_L["Dash"], function() AZS_Dash(); end);
local dark = Action("AZSTouchSetEffect", "", function() AZS_SetKey(); end);
dark.icon = dark:CreateTexture(nil, "ARTWORK");
dark.icon:SetTexture("Interface\\Icons\\Spell_Shadow_NetherCloak");
dark.icon:SetPoint("TOPLEFT", dark, "TOPLEFT", 5, -5);
dark.icon:SetPoint("BOTTOMRIGHT", dark, "BOTTOMRIGHT", -5, 5);
local trinket = Action("AZSTouchTrinket", "", function() AZS_TrinketKey(); end);
trinket.icon = trinket:CreateTexture(nil, "ARTWORK");
trinket.icon:SetTexture("Interface\\Icons\\INV_Jewelry_Trinket_04");
trinket.icon:SetPoint("TOPLEFT", trinket, "TOPLEFT", 5, -5);
trinket.icon:SetPoint("BOTTOMRIGHT", trinket, "BOTTOMRIGHT", -5, 5);
local menu = Action("AZSTouchMenu", nil, function() ToggleGameMenu(); end);
local menuLines = {};
for i = 1, 3 do
	local line = menu:CreateTexture(nil, "OVERLAY");
	line:SetTexture(0.94, 0.85, 0.66, 0.95);
	menuLines[i] = line;
end

-- Window pixels (CSS pixels in a browser) per unit of this root: the client's seam scale times the
-- scale UIParent carries (Interface Scale), so a button keeps its size on the glass, and the stick's
-- circle is where it is drawn, whatever that slider says.
local function Unit(scale)
	return scale * (root:GetEffectiveScale() or 1);
end

local function Size(button, size, unit)
	button:SetSize(size / unit, size / unit);
	local extra = math.max(0, (44 - size) / (2 * unit));
	button:SetHitRectInsets(-extra, -extra, -extra, -extra);
	if button.label then
		local font = GameFontHighlight:GetFont();
		if font then
			button.label:SetFont(font, 12 / unit, "OUTLINE");
		end
	end
end

-- The minimap when it stands in the screen's lower right quarter, where AzerothSurvivorsUI puts it:
-- the right-hand buttons then go round its left edge, so the map stays in view.
local function CornerMap()
	local map = Minimap;
	if not (map and map:IsVisible()) then
		return nil;
	end
	local x, y = map:GetCenter();
	local right, top = root:GetRight(), root:GetTop();
	if not (x and y and right and top) then
		return nil;
	end
	local s = map:GetEffectiveScale() / root:GetEffectiveScale();
	if x * s > right * 0.5 and y * s < top * 0.5 then
		return map;
	end
end

-- Jump in reach of the right thumb, Dash, the Set Effect key and the Trinket key to its left, each a little higher, the menu
-- over Jump: beside the minimap's left edge when the map is in the corner, else in the corner.
local function Arrange(unit, map)
	jump:ClearAllPoints();
	dash:ClearAllPoints();
	dark:ClearAllPoints();
	trinket:ClearAllPoints();
	menu:ClearAllPoints();
	if map then
		jump:SetPoint("RIGHT", map, "LEFT", -12 / unit, -4 / unit);
		dash:SetPoint("RIGHT", jump, "LEFT", -12 / unit, 14 / unit);
		dark:SetPoint("RIGHT", dash, "LEFT", -10 / unit, 14 / unit);
		trinket:SetPoint("RIGHT", dark, "LEFT", -10 / unit, 14 / unit);
		menu:SetPoint("BOTTOM", jump, "TOP", 0, 16 / unit);
	else
		jump:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -40 / unit, 34 / unit);
		dash:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -98 / unit, 42 / unit);
		dark:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -148 / unit, 42 / unit);
		trinket:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -198 / unit, 42 / unit);
		menu:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -40 / unit, 94 / unit);
	end
end

local function Blocked()
	if AZS.MenuOpen and AZS.MenuOpen() or AZSCardsFrame and AZSCardsFrame:IsVisible() then
		return true;
	end
	for i = 1, 4 do
		local popup = _G["StaticPopup" .. i];
		if popup and popup:IsVisible() then
			return true;
		end
	end
end

local previousUnit, previousMap, radius, leanX, leanY;
-- Seconds since the minimap's corner was last looked at: Edit Mode can move the map.
local sinceMap = 1;
local driver = CreateFrame("Frame", nil, UIParent);
driver:SetScript("OnUpdate", function(_, elapsed)
	local touch, scale, x, y = AZS_TouchInfo();
	local phase = AZS_RUN and AZS_RUN.ph;
	if not touch or scale <= 0 or (phase ~= "ready" and phase ~= "playing") or Blocked() then
		root:Hide();
		return;
	end
	local unit = Unit(scale);
	local map = previousMap;
	sinceMap = sinceMap + (elapsed or 0);
	if sinceMap >= 1 or unit ~= previousUnit then
		sinceMap = 0;
		map = CornerMap();
	end
	if unit ~= previousUnit or map ~= previousMap then
		previousUnit, previousMap = unit, map;
		leanX, leanY = nil, nil;
		radius = 44 / unit;
		stick:SetSize(radius * 2, radius * 2);
		AZS_ApplyPlace("touchstick");
		knob:SetSize(34 / unit, 34 / unit);
		Size(jump, 46, unit);
		Size(dash, 40, unit);
		Size(dark, 40, unit);
		Size(trinket, 40, unit);
		Size(menu, 28, unit);
		Arrange(unit, map);
		for i = 1, 3 do
			menuLines[i]:SetSize(11 / unit, 1.5 / unit);
			menuLines[i]:SetPoint("CENTER", menu, "CENTER", 0, (2 - i) * 3.5 / unit);
		end
	end
	root:Show();
	local centerX, centerY = stick:GetCenter();
	if centerX and centerY then
		-- The client hit-tests in the root's own units: the stick's coordinates times its scale.
		local s = stick:GetEffectiveScale();
		AZS_TouchLayout(centerX * s, centerY * s, radius * s);
	end
	if x ~= leanX or y ~= leanY then
		leanX, leanY = x, y;
		knob:SetPoint("CENTER", stick, "CENTER", x * radius * 0.65, y * radius * 0.65);
	end
	local has, ready, on, cd, _, left = false, false, false, 0, 0, 0;
	if AZS_SetKeyState then
		has, ready, on, cd, _, left = AZS_SetKeyState();
	end
	if has then
		dark:Show();
		dark:SetAlpha((ready or on) and 1 or 0.5);
		local secs = on and left or cd;
		dark.label:SetText(secs > 0 and string.format("%d", math.ceil(secs)) or "");
	else
		dark:Hide();
	end
	has, ready, _, cd = false, false, false, 0;
	if AZS_TrinketKeyState then
		has, ready, _, cd = AZS_TrinketKeyState();
	end
	if has then
		trinket:Show();
		trinket:SetAlpha(ready and 1 or 0.5);
		trinket.label:SetText(cd > 0 and string.format("%d", math.ceil(cd)) or "");
	else
		trinket:Hide();
	end
	local available = AZS_DASH and AZS_DASH.seen and AZS_DASH.off ~= 1;
	if available then
		dash:Show();
		dash:SetAlpha((AZS_DASH.n or 0) > 0 and 1 or 0.5);
	else
		dash:Hide();
	end
end);
