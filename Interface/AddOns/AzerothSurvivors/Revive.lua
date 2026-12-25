-- Co-op's revives (AZSREVIVE, the party revive fields: down, share, by, reviving, rshare, and
-- friends as name,mx,my,share split by "/"). A hero who is down sees it: the screen's edge goes
-- red, a line says so, and a bar fills while a friend stands beside them. A hero standing over a
-- downed friend sees that friend's bar. Every downed friend shows on the minimap, an arrow on the
-- rim while out of its reach. With AzerothSurvivorsUI its SurvivorsReviveBar draws the bar and
-- the line instead of the plain panel here.

AZS_REVIVE = {};
local L = AZS_L;
local OWN_PANEL = not IsAddOnLoaded("AzerothSurvivorsUI");

local BAR_TEXTURE = IsAddOnLoaded("AzerothSurvivorsUI") and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\nameplate_bar"
	or "Interface\\TargetingFrame\\UI-StatusBar";
local ARROW_TEXTURE = "Interface\\Minimap\\Rotating-MinimapArrow";
-- With AzerothSurvivorsUI a downed friend is its grey skull, else the resurrection icon.
local MARK_TEXTURE = IsAddOnLoaded("AzerothSurvivorsUI") and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\icon_skull_dead"
	or "Interface\\Icons\\Spell_Holy_Resurrection";
local ARROW_SIZE = 28;
-- The skull's art fills about a third of its texture, the rest its soft shadow.
local MARK_SIZE = IsAddOnLoaded("AzerothSurvivorsUI") and 38 or 14;

-- The downed screen: a red edge, the line and the bar.
local screen = CreateFrame("Frame", "AZSReviveScreen", UIParent);
screen:SetAllPoints(UIParent);
screen:SetFrameStrata("BACKGROUND");
screen:Hide();
local edge = screen:CreateTexture(nil, "BACKGROUND");
edge:SetAllPoints(screen);
edge:SetTexture("Interface\\FullScreenTextures\\LowHealth");
edge:SetBlendMode("ADD");
edge:SetVertexColor(1, 0.1, 0.1);

local panel = CreateFrame("Frame", "AZSRevivePanel", UIParent);
panel:SetWidth(360);
panel:SetHeight(80);
panel:SetPoint("CENTER", UIParent, "CENTER", 0, 120);
panel:Hide();
local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge");
title:SetPoint("TOP", panel, "TOP", 0, 0);
title:SetTextColor(1, 0.25, 0.2);
local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
hint:SetPoint("TOP", title, "BOTTOM", 0, -6);

local bar = CreateFrame("StatusBar", "AZSReviveBar", panel);
bar:SetWidth(280);
bar:SetHeight(14);
bar:SetPoint("TOP", hint, "BOTTOM", 0, -10);
bar:SetStatusBarTexture(BAR_TEXTURE);
bar:SetStatusBarColor(0.35, 0.85, 0.35);
bar:SetMinMaxValues(0, 1);
local barBg = bar:CreateTexture(nil, "BACKGROUND");
barBg:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1);
barBg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1);
barBg:SetTexture(0, 0, 0, 0.75);
local barText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
barText:SetPoint("CENTER", bar, "CENTER", 0, 0);

local function Percent(share)
	return math.floor((tonumber(share) or 0) * 100 + 0.5) .. "%";
end

local function Paint()
	local r = AZS_REVIVE;
	-- the panel away while another addon draws the revive bar (AzerothSurvivorsAPI's AZS_IsHudShown)
	if not OWN_PANEL or (AZS_IsHudShown and AZS_IsHudShown("revive") == false) then
		if r.down == 1 then screen:Show(); else screen:Hide(); end
		panel:Hide();
		return;
	end
	if r.down == 1 then
		screen:Show();
		title:SetText(L["You are down"]);
		if r.by and r.by ~= "" then
			hint:SetText(string.format(L["%s is bringing you back."], r.by));
		else
			hint:SetText(L["A friend standing beside you brings you back."]);
		end
		bar:SetValue(tonumber(r.share) or 0);
		barText:SetText(Percent(r.share));
		bar:Show();
		panel:Show();
	elseif r.reviving and r.reviving ~= "" then
		screen:Hide();
		title:SetText("");
		hint:SetText(string.format(L["Bringing %s back: stay beside them."], r.reviving));
		bar:SetValue(tonumber(r.rshare) or 0);
		barText:SetText(Percent(r.rshare));
		bar:Show();
		panel:Show();
	else
		screen:Hide();
		panel:Hide();
	end
end

-- The downed friends on the minimap.
local marks = {};

local function Mark(i)
	local mark = marks[i];
	if not mark then
		mark = CreateFrame("Frame", nil, Minimap);
		mark:SetWidth(ARROW_SIZE);
		mark:SetHeight(ARROW_SIZE);
		mark:SetFrameLevel(Minimap:GetFrameLevel() + 7);
		mark.arrow = mark:CreateTexture(nil, "OVERLAY");
		mark.arrow:SetAllPoints(mark);
		mark.arrow:SetTexture(ARROW_TEXTURE);
		mark.arrow:SetVertexColor(0.35, 1, 0.35);
		mark.icon = mark:CreateTexture(nil, "OVERLAY");
		mark.icon:SetWidth(MARK_SIZE);
		mark.icon:SetHeight(MARK_SIZE);
		mark.icon:SetPoint("CENTER", mark, "CENTER", 0, 0);
		mark.icon:SetTexture(MARK_TEXTURE);
		marks[i] = mark;
	end
	return mark;
end

local function UpdateMarks()
	local shown = 0;
	local view = AZS_MinimapView();
	for _, friend in ipairs(AZS_REVIVE.friends or {}) do
		local x, y, radius = AZS_MinimapOffset(friend.mx, friend.my, view);
		if x then
			shown = shown + 1;
			local mark = Mark(shown);
			local d = math.sqrt(x * x + y * y);
			local rim = radius - ARROW_SIZE / 2;
			if d > rim then
				x, y = x * rim / d, y * rim / d;
				AZS_TurnArrow(mark.arrow, math.atan2(x, y));
				mark.arrow:Show();
				mark.icon:Hide();
			else
				mark.arrow:Hide();
				mark.icon:Show();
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
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	-- A new run: no one is down.
	AZS_REVIVE = {};
	Paint();
	UpdateMarks();
end);

AZS.On("AZSREVIVE", function(msg)
	local r = AZS_Fields(msg);
	r.friends = AZS_List((string.gsub(tostring(r.friends or ""), "/", ";")), { "name", "mx", "my", "share" });
	AZS_REVIVE = r;
	Paint();
	UpdateMarks();
end);

-- The minimap turns and the hero moves between the server's lines.
local wait = 0;
events:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.1;
	UpdateMarks();
end);
