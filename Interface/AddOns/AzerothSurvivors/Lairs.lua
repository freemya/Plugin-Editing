-- The guardians' lairs (AZSLAIRS: index, state, name, id, left, x, y, z, mx, my, flag) on the
-- minimap: a held lair within the minimap's reach shows a skull where its guardian stands, one
-- beyond it an arrow on the rim pointing the way, the flagged (nearest) one brightest. They are
-- the only arrows on the rim: the client's own (landmarks, party, corpse) go off with
-- minimapRimArrows.

AZS_LAIRS = {};

local ARROW_TEXTURE = "Interface\\Minimap\\Rotating-MinimapArrow";
-- With AzerothSurvivorsUI the guardian wears the UI's skull badges, the boss's red while awake
-- and the elite's gold asleep (the arrow's two colours); without it the plain targeting skull.
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local SKULL_AWAKE = HAS_AZERITE and AZERITE .. "icon_badges_boss" or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull";
local SKULL_ASLEEP = HAS_AZERITE and AZERITE .. "icon_classification_elite" or SKULL_AWAKE;
local ARROW_SIZE = 28;
-- The badge's art fills about half of its texture, the rest its soft shadow.
local SKULL_SIZE = HAS_AZERITE and 40 or 16;

local marks = {};

local function Mark(i)
	local mark = marks[i];
	if not mark then
		mark = CreateFrame("Frame", nil, Minimap);
		mark:SetWidth(ARROW_SIZE);
		mark:SetHeight(ARROW_SIZE);
		mark:SetFrameLevel(Minimap:GetFrameLevel() + 6);
		mark.arrow = mark:CreateTexture(nil, "OVERLAY");
		mark.arrow:SetAllPoints(mark);
		mark.arrow:SetTexture(ARROW_TEXTURE);
		mark.skull = mark:CreateTexture(nil, "OVERLAY");
		mark.skull:SetWidth(SKULL_SIZE);
		mark.skull:SetHeight(SKULL_SIZE);
		mark.skull:SetPoint("CENTER", mark, "CENTER", 0, 0);
		marks[i] = mark;
	end
	return mark;
end

-- Turn the arrow's art clockwise by `a` radians about its centre: each screen corner samples
-- the texture turned the other way (uv is y-down, as the screen).
function AZS_TurnArrow(tex, a)
	local s, c = math.sin(a), math.cos(a);
	local function uv(x, y)
		return 0.5 + x * c + y * s, 0.5 - x * s + y * c;
	end
	local ulx, uly = uv(-0.5, -0.5);
	local llx, lly = uv(-0.5, 0.5);
	local urx, ury = uv(0.5, -0.5);
	local lrx, lry = uv(0.5, 0.5);
	tex:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry);
end

function AZS_UpdateLairMarks()
	local shown = 0;
	-- none while another addon marks the lairs (AzerothSurvivorsAPI's AZS_IsHudShown)
	local view = (not AZS_IsHudShown or AZS_IsHudShown("flag") ~= false) and AZS_MinimapView() or nil;
	for _, lair in ipairs(view and AZS_LAIRS or {}) do
		local x, y, radius;
		if lair.state ~= "empty" then
			x, y, radius = AZS_MinimapOffset(lair.mx, lair.my, view);
		end
		if x then
			shown = shown + 1;
			local mark = Mark(shown);
			local d = math.sqrt(x * x + y * y);
			local edge = radius - ARROW_SIZE / 2;
			if d > edge then
				x, y = x * edge / d, y * edge / d;
				-- Clockwise from north, as the screen has y up.
				AZS_TurnArrow(mark.arrow, math.atan2(x, y));
				mark.arrow:Show();
				mark.skull:Hide();
			else
				mark.arrow:Hide();
				mark.skull:Show();
			end
			-- Awake red, asleep amber; the flagged lair at full strength.
			local skull = SKULL_ASLEEP;
			if lair.state == "awake" then
				mark.arrow:SetVertexColor(1, 0.2, 0.15);
				skull = SKULL_AWAKE;
			else
				mark.arrow:SetVertexColor(1, 0.7, 0.2);
			end
			if mark.skullTexture ~= skull then
				mark.skullTexture = skull;
				mark.skull:SetTexture(skull);
			end
			mark:SetAlpha(lair.flag == 1 and 1 or 0.7);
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
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	-- A client without the CVar raises on it: pcall.
	pcall(function()
		if GetCVar("minimapRimArrows") ~= "0" then
			SetCVar("minimapRimArrows", "0");
		end
	end);
end);

AZS.On("AZSLAIRS", function(msg)
	-- `hp,hpm` past the first eleven: the guardian's health (AzerothSurvivorsAPI's AZS_GetGuardians)
	AZS_LAIRS = AZS_List(msg, { "index", "state", "name", "id", "left", "x", "y", "z", "mx", "my", "flag", "hp", "hpm" });
	AZS_UpdateLairMarks();
end);

local wait = 0;
events:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.1;
	AZS_UpdateLairMarks();
end);
