-- AddOns in the game: the Game Menu's AddOns button opens a window that switches the player's addons
-- on and off without going back to the hero menu. The client loads addons once, when the interface
-- loads, so a change waits for Reload Now (ReloadUI: the run goes on, and Run.lua asks the server
-- for all of it again) or for the next time the hero enters the game. Either way the client writes
-- it to the hero's AddOns.txt, the file the hero menu's AddOns window (SurvivorsAddons.lua) ticks for
-- every hero, so both windows show the same choice.
--
-- The rows as that window has them: the player's addons first, the game's own last with a gold
-- edge; switching off one the game or another addon needs asks first; an addon AddonCost.lua
-- measured says so, with a red edge when it slows the game. A row whose tick differs from the one
-- the interface loaded with says "Reload to apply". While the window is open a solo run stays
-- paused, as under the Game Menu (Run.lua's MENU_FRAMES).

if not (GetNumAddOns and GetAddOnInfo and EnableAddOn and DisableAddOn and ReloadUI) then
	return;
end

local L = AZS_L;
local OWN = AZS.OWN_ADDONS or {};

local WIDTH, EDGE = 600, 16;
local ROWS, ROW_H = 10, 38;
-- down from the window's top: the hint under the title, then the list
local HINT_Y, LIST_Y = -40, -64;
local BOX = 26;
local WHITE = "Interface\\Buttons\\WHITE8X8";
local SOUND_ON, SOUND_OFF = "igMainMenuOptionCheckBoxOn", "igMainMenuOptionCheckBoxOff";
-- AzerothSurvivorsUI's colours (Core\Common\Colors.lua), as DeathLog.lua wears them: its title
-- gold and its normal gold, off-white, gray, and the health red.
local GOLD = { 255 / 255, 234 / 255, 137 / 255 };
local NORMAL = { 229 / 255, 178 / 255, 38 / 255 };
local OFFWHITE = { 196 / 255, 196 / 255, 196 / 255 };
local GRAY = { 128 / 255, 128 / 255, 128 / 255 };
local RED = { 245 / 255, 0, 45 / 255 };
local OWN_TINT = { 0.8, 0.68, 0.4 };
-- Why the client does not load a ticked addon (GetAddOnInfo's reason), as the hero menu words it;
-- every DEP_ reason reads "Dependency missing", and one with no words here shows the client's own.
local REASON = { INTERFACE_VERSION = L["Out of date"], INCOMPATIBLE = L["Incompatible"] };

-- A title without its colour codes.
local function Plain(text)
	text = string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", "");
	return (string.gsub(text, "|r", ""));
end

-- What AddonCost.lua measured of each addon, by its key in the azsAddonCost CVar: { ms, level }.
local function CostKey(folder)
	return (string.gsub(string.lower(folder), '[;=,"%c]', "_"));
end
local function Costs()
	local out = {};
	local ok, value = pcall(GetCVar, "azsAddonCost");
	if ok and type(value) == "string" then
		for key, ms, level in string.gmatch(value, "([^;=]+)=([%d%.]+),(%d)") do
			out[key] = { ms = tonumber(ms) or 0, level = tonumber(level) or 0 };
		end
	end
	return out;
end

-- Each addon's tick as the interface loaded with it, by folder.
local atLoad = {};
for i = 1, GetNumAddOns() do
	local name, _, _, enabled = GetAddOnInfo(i);
	if name then
		atLoad[string.lower(name)] = enabled and true or false;
	end
end

-- The rows: an addon each, the player's first and the game's own last, with what the row's note
-- needs: whether it loads and why not, which ticked addons need it (their TOCs' dependencies),
-- what it took of the frames, and whether its tick changed since the interface loaded.
local function Addons()
	local list, own, needed, cost = {}, {}, {}, Costs();
	for i = 1, GetNumAddOns() do
		local name, title, notes, enabled, loadable, reason = GetAddOnInfo(i);
		if name then
			local folder = string.lower(name);
			local a = { name = name, folder = folder, title = title or name, notes = notes,
				on = enabled and true or false, reason = reason, own = OWN[folder] };
			a.loads = (loadable and true or false) or reason == "DEMAND_LOADED" or reason == "DEP_DEMAND_LOADED";
			a.changed = atLoad[folder] ~= nil and atLoad[folder] ~= a.on;
			-- The game's own are not judged.
			a.cost = (not a.own and a.on and a.loads) and cost[CostKey(name)] or nil;
			if a.on then
				for _, dep in ipairs({ GetAddOnDependencies(i) }) do
					local k = string.lower(dep);
					needed[k] = needed[k] and (needed[k] .. ", " .. Plain(a.title)) or Plain(a.title);
				end
			end
			table.insert(a.own and own or list, a);
		end
	end
	for _, a in ipairs(own) do
		table.insert(list, a);
	end
	local changed = false;
	for _, a in ipairs(list) do
		a.neededBy = needed[a.folder];
		changed = changed or a.changed;
	end
	return list, changed;
end

-- The note at a row's right and its colour: a change that waits for the reload, why a ticked addon
-- does not load, what it costs, that it ships with the game, or who needs it.
local function Note(a)
	if a.changed then
		return L["Reload to apply"], GOLD;
	elseif a.on and a.reason and not a.loads then
		local words = REASON[a.reason] or (string.sub(a.reason, 1, 4) == "DEP_" and L["Dependency missing"]);
		return words or _G["ADDON_" .. a.reason] or a.reason, RED;
	elseif a.cost and a.cost.level == 2 then
		return L["Slows the game"], RED;
	elseif a.cost and a.cost.level == 1 then
		return L["Uses some FPS"], NORMAL;
	elseif a.own then
		return L["Part of the game"], OWN_TINT;
	elseif a.on and a.neededBy then
		return string.format(L["Needed by %s"], a.neededBy), GRAY;
	end
	return "", GRAY;
end

local Paint;

local function Switch(name, on)
	PlaySound(on and SOUND_ON or SOUND_OFF);
	if on then
		EnableAddOn(name);
	else
		DisableAddOn(name);
	end
	Paint();
end

StaticPopupDialogs["AZS_ADDON_OFF"] = {
	text = "%s\n\n%s",
	button1 = L["Switch off"],
	button2 = L["Cancel"],
	OnAccept = function(self)
		Switch(self.data, false);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

-- A click on a row or its box. An addon the game or another addon needs goes off only after the
-- question says what needs it.
local function Tick(a)
	if not a then
		return;
	end
	if a.on and (a.own or a.neededBy) then
		PlaySound(SOUND_ON);
		StaticPopup_Show("AZS_ADDON_OFF", string.format(L["Switch off %s?"], Plain(a.title)),
			a.own and L["The game needs this AddOn. Without it a run may not work."]
				or string.format(L["%s needs this AddOn and stops loading without it."], a.neededBy),
			a.name);
		-- The box unticked itself at the click: back to the addon's state.
		Paint();
		return;
	end
	Switch(a.name, not a.on);
end

---------------------------------------------------------------------------------------------------
-- The window: AzerothSurvivorsUI's tooltip frame, the title over a line on when a change counts,
-- the list with its scroll bar, and under it Reload Now.

local function Text(parent, size, fallback, color)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
	fs:SetTextColor(color[1], color[2], color[3]);
	return fs;
end

-- A text of one line, cut at its width: a height for one line, as the hero menu's rows have (the
-- client's FontString has no SetWordWrap; only the Compat addon, which this window can switch off,
-- stands one in).
local function Line(parent, size, fallback, color)
	local fs = Text(parent, size, fallback, color);
	fs:SetJustifyH("LEFT");
	fs:SetHeight(size + 2);
	return fs;
end

local win = CreateFrame("Frame", "AZSAddonsWindow", UIParent);
win:SetWidth(WIDTH);
win:SetHeight(-LIST_Y + ROWS * ROW_H + 52);
win:SetPoint("CENTER", UIParent, "CENTER", 0, 20);
win:SetFrameStrata("DIALOG");
win:SetClampedToScreen(true);
win:EnableMouse(true);
win:SetMovable(true);
win:RegisterForDrag("LeftButton");
win:SetScript("OnDragStart", function(self) self:StartMoving(); end);
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
win:Hide();
table.insert(UISpecialFrames, "AZSAddonsWindow");

local backdrop = AZS.CardBackdrop(win, true);
local body = CreateFrame("Frame", nil, win);
body:SetAllPoints(win);
body:SetFrameLevel(backdrop:GetFrameLevel() + 2);

local title = Text(body, 18, GameFontNormalLarge, GOLD);
title:SetPoint("TOP", body, "TOP", 0, -14);
title:SetText(L["ADDONS"]);

local close = CreateFrame("Button", nil, body, "UIPanelCloseButton");
close:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2);
close:SetScript("OnClick", function() win:Hide(); end);

local hint = Text(body, 12, GameFontHighlightSmall, OFFWHITE);
hint:SetPoint("TOP", body, "TOP", 0, HINT_Y);
hint:SetWidth(WIDTH - 2 * EDGE);

-- The rows on a frame of their own, with the hero menu's scroll bar at their right (MinimalBar.lua)
-- while there are more addons than rows, as the hero menu's AddOns list has it: the bar, the mouse
-- wheel and the pad's right stick move the list a row at a time, and the rows leave the bar room.
local listFrame = CreateFrame("Frame", nil, body);
listFrame:SetPoint("TOPLEFT", body, "TOPLEFT", EDGE, LIST_Y);
listFrame:SetPoint("TOPRIGHT", body, "TOPRIGHT", -EDGE, LIST_Y);
listFrame:SetHeight(ROWS * ROW_H);

local ROW_W = WIDTH - 2 * EDGE;
local BAR = 20;
local rows, addons, offset = {}, {}, 0;

local bar = AZS.MinimalBar and AZS.MinimalBar(body, "AZSAddonsScroll");
if bar then
	bar:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", -4, 0);
	bar:SetHeight(ROWS * ROW_H);
	bar.hideIfUnneeded = true;
	bar.step = 1;
	bar.onScroll = function(to)
		offset = math.floor(to + 0.5);
		Paint();
	end;
end
local function Wheel(_, delta)
	offset = offset - delta;
	Paint();
end
listFrame:EnableMouseWheel(true);
listFrame:SetScript("OnMouseWheel", Wheel);
listFrame.padWheel = true;

for i = 1, ROWS do
	local r = CreateFrame("Button", nil, listFrame);
	r:SetHeight(ROW_H - 2);
	r:EnableMouseWheel(true);
	r:SetScript("OnMouseWheel", Wheel);
	r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -(i - 1) * ROW_H);
	r:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", 0, -(i - 1) * ROW_H);
	r.shade = r:CreateTexture(nil, "BACKGROUND");
	r.shade:SetAllPoints(r);
	r.shade:SetTexture(1, 1, 1, 0.04);
	r.hover = r:CreateTexture(nil, "BORDER");
	r.hover:SetAllPoints(r);
	r.hover:SetTexture(1, 1, 1, 0.07);
	r.hover:Hide();
	-- The game's own addons carry a gold edge, one that slows the game a red one.
	r.edge = r:CreateTexture(nil, "ARTWORK");
	r.edge:SetTexture(WHITE);
	r.edge:SetWidth(2);
	r.edge:SetPoint("TOPLEFT", r, "TOPLEFT");
	r.edge:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT");
	r.box = CreateFrame("CheckButton", "AZSAddonsBox" .. i, r, "OptionsCheckButtonTemplate");
	r.box:SetWidth(BOX);
	r.box:SetHeight(BOX);
	r.box:SetPoint("LEFT", r, "LEFT", 6, 0);
	r.box:SetScript("OnClick", function(self)
		Tick(self:GetParent().addon);
	end);
	r.name = Line(r, 14, GameFontNormal, NORMAL);
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 40, -4);
	r.sub = Line(r, 12, GameFontHighlightSmall, GRAY);
	r.sub:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 40, 4);
	r.note = Text(r, 12, GameFontNormalSmall, GRAY);
	r.note:SetPoint("RIGHT", r, "RIGHT", -10, 0);
	r.note:SetJustifyH("RIGHT");
	r:SetScript("OnClick", function(self)
		Tick(self.addon);
	end);
	-- The whole title and notes, which the row cuts.
	r:SetScript("OnEnter", function(self)
		local a = self.addon;
		if not a then
			return;
		end
		self.hover:Show();
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:SetText(Plain(a.title), GOLD[1], GOLD[2], GOLD[3]);
		if a.notes and a.notes ~= "" then
			GameTooltip:AddLine(a.notes, OFFWHITE[1], OFFWHITE[2], OFFWHITE[3], 1);
		end
		GameTooltip:Show();
	end);
	r:SetScript("OnLeave", function(self)
		self.hover:Hide();
		GameTooltip:Hide();
	end);
	rows[i] = r;
end

local function PaintRow(r, a, width)
	r.addon = a;
	r.box:SetChecked(a.on);
	-- The stock list's colours: gold when it loads, red when it is on and cannot, gray when off.
	local c = NORMAL;
	if not a.loads then
		c = (a.on and a.reason ~= "DEP_DISABLED") and RED or GRAY;
	end
	r.name:SetTextColor(c[1], c[2], c[3]);
	r.name:SetText(a.title);
	r.sub:SetText(a.notes or "");
	local note, tint = Note(a);
	r.note:SetText(note);
	r.note:SetTextColor(tint[1], tint[2], tint[3]);
	-- The two lines take the room the note leaves.
	local room = width - 50 - (note ~= "" and ((r.note:GetStringWidth() or 0) + 16) or 0);
	r.name:SetWidth(room);
	r.sub:SetWidth(room);
	local much = a.cost ~= nil and a.cost.level == 2;
	if much then
		r.edge:SetVertexColor(RED[1], RED[2], RED[3], 0.9);
	else
		r.edge:SetVertexColor(0.9, 0.72, 0.3, 0.8);
	end
	if much or a.own then
		r.edge:Show();
	else
		r.edge:Hide();
	end
end

local FL = ForeverLogin;
local reload;
if FL and FL.ThreeSliceButton then
	reload = CreateFrame("Button", "AZSAddonsReload", body);
	reload:SetWidth(170);
	reload:SetHeight(30);
	reload:SetText(" ");
	FL.ThreeSliceButton(reload, "128-redbutton", { "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall" });
else
	reload = CreateFrame("Button", "AZSAddonsReload", body, "UIPanelButtonTemplate");
	reload:SetWidth(170);
	reload:SetHeight(24);
end
reload:SetText(L["Reload Now"]);
reload:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -EDGE, 12);
reload:SetScript("OnClick", function()
	PlaySound(SOUND_ON);
	ReloadUI();
end);

-- A button's enabled state, the red slices repainted with it (3.3.5 fires no OnEnable/OnDisable).
local function SetEnabled(b, yes)
	local was = b:IsEnabled();
	if (was and was ~= 0 and true or false) == yes then
		return;
	end
	if yes then
		b:Enable();
	else
		b:Disable();
	end
	if b.foreverThreeSlice and b:IsShown() then
		b:Hide();
		b:Show();
	end
end

Paint = function()
	local changed;
	addons, changed = Addons();
	local count = table.getn(addons);
	-- The window as tall as its rows, ROWS at most.
	local shown = math.max(1, math.min(ROWS, count));
	listFrame:SetHeight(shown * ROW_H);
	win:SetHeight(-LIST_Y + shown * ROW_H + 52);
	offset = math.max(0, math.min(offset, count - ROWS));
	if bar then
		bar:Configure(count, ROWS, offset);
	end
	local right = (bar and count > ROWS) and -BAR or 0;
	for i = 1, ROWS do
		local r, a = rows[i], addons[i + offset];
		r:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", right, -(i - 1) * ROW_H);
		if a then
			PaintRow(r, a, ROW_W + right);
			r:Show();
		else
			r.addon = nil;
			r:Hide();
		end
	end
	if changed then
		hint:SetText(L["Reload the interface to apply your changes."]);
		hint:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
	else
		hint:SetText(L["A change takes effect after a reload."]);
		hint:SetTextColor(OFFWHITE[1], OFFWHITE[2], OFFWHITE[3]);
	end
	SetEnabled(reload, changed);
end;

win:SetScript("OnShow", function()
	PlaySound("igCharacterInfoOpen");
	Paint();
end);
win:SetScript("OnHide", function()
	PlaySound("igCharacterInfoClose");
	StaticPopup_Hide("AZS_ADDON_OFF");
end);

function AZS_ToggleAddons()
	if win:IsShown() then
		win:Hide();
	else
		win:Show();
	end
end

-- ─── The Game Menu's button ──────────────────────────────────────────────────────────────────────

-- Under Controller (Controller.lua), else Edit Interface (EditMode.lua), else Key Bindings: one row
-- more over Leave Run, which GameMenu.lua anchors under this button at every opening.
local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, event, name)
	if name ~= "AzerothSurvivors" then
		return;
	end
	self:UnregisterEvent(event);
	if not (GameMenuFrame and GameMenuButtonLogout) then
		return;
	end
	local above = AZSGameMenuPadButton or AZSGameMenuEditButton or GameMenuButtonKeybindings or GameMenuButtonUIOptions;
	if not above then
		return;
	end
	local b = CreateFrame("Button", "AZSGameMenuAddonsButton", GameMenuFrame, "GameMenuButtonTemplate");
	b:SetText(L["AddOns"]);
	b:SetPoint("TOP", above, "BOTTOM", 0, -1);
	b:SetScript("OnClick", function()
		PlaySound("igMainMenuOption");
		HideUIPanel(GameMenuFrame);
		win:Show();
	end);
	GameMenuButtonLogout:ClearAllPoints();
	GameMenuButtonLogout:SetPoint("TOP", b, "BOTTOM", 0, -16);
	GameMenuFrame:SetHeight(GameMenuFrame:GetHeight() + b:GetHeight() + 1);
end);
