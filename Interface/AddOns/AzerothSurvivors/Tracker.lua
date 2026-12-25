-- The run tracker, a dungeon tracker's look over the damage meter (right side): the hero's level
-- and the run's clock over the zone's name, the boss bar charging toward the next boss (it leaves
-- the middle of the screen while this shows), this week's affixes, and the run's objectives: the
-- enemies slain and each boss, ticked once slain. "Show Run Tracker" in the settings turns it off.
-- It reads what the run bar reads: AZS_RUN, AZS_ZONE, AZS_SCHEDULE.

local L = AZS_L;

local WIDTH = 270;
local HEAD_H = 58;
local BAR_H = 12;
local ICON = 24;
local ROW_H = 22;
local DOT = 14;
-- The bar's room under the head; the boss bar's look needs more than the plain bar.
local SPOT_H = 28;
local GOLD = { 1, 0.82, 0 };
local GREEN = { 0.45, 0.85, 0.1 };
-- A boss that is up glows amber; one still to come is a dark dot.
local AMBER = { 1, 0.6, 0.1 };
local DARK = { 0.08, 0.08, 0.08 };
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMaskSmall";
-- AzerothSurvivorsUI's class-power points: a stone socket with a coloured crystal in it.
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local PLATE, PLATE_SIZE = AZERITE .. "point_plate", 41;
local GEM, GEM_SIZE = AZERITE .. "point_crystal", 10;
local BAR = "Interface\\TargetingFrame\\UI-StatusBar";
local BG = "Interface\\Tooltips\\UI-Tooltip-Background";
local BORDER = "Interface\\Tooltips\\UI-Tooltip-Border";
-- AzerothSurvivorsUI's frame for its buff icons (Classic_AuraStyling.lua): the dark border-aura edge
-- (verydarkgray) laid over the icon's rim, 6 out and 12 wide, so its line sits on the icon's edge.
local AURA_BORDER = HAS_AZERITE and (AZERITE .. "border-aura") or BORDER;
local AURA_RIM, AURA_EDGE = 6, 12;
local AURA_COLOR = { 69 / 255, 59 / 255, 49 / 255 };
-- The affixes by their name on the wire (survivors-server heroic.rs).
local AFFIX_ICON = {
	Bolstering = "Interface\\Icons\\Spell_Nature_Strength",
	Volcanic = "Interface\\Icons\\Spell_Fire_Volcano",
	Explosive = "Interface\\Icons\\Spell_Fire_SelfDestruct",
};
local AFFIX_TEXT = {
	Bolstering = L["A slain enemy empowers the enemies near it."],
	Volcanic = L["The ground erupts beneath you; keep moving."],
	Explosive = L["Orbs appear; destroy them before they burst."],
};
local MAX_ROWS = 12;
-- The cursed chest's hexes (AZSHEX): a round icon each in the affixes' row, its seconds left in it.
local HEX_ICON = {
	frenzy = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy",
	surge = "Interface\\Icons\\Spell_Shadow_AuraOfDarkness",
	frailty = "Interface\\Icons\\Spell_Shadow_FingerOfDeath",
	wither = "Interface\\Icons\\Ability_Warrior_SavageBlow",
};
local HEX_NAME = {
	frenzy = L["Frenzy"], surge = L["Surge"], frailty = L["Frailty"], wither = L["Withering"],
};
local HEX_TEXT = {
	frenzy = L["A cursed chest's curse: your foes move %d%% faster."],
	surge = L["A cursed chest's curse: the horde comes faster and thicker."],
	frailty = L["A cursed chest's curse: you take %d%% more damage."],
	wither = L["A cursed chest's curse: your healing is cut by %d%%."],
};
local HEX_SIZE = 30;
local HEX_RIM = 2;
-- The last seconds of a hex: its icon pulses.
local HEX_PULSE = 5;

local function Font(fs, size, r, g, b)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	if object then
		fs:SetFontObject(object);
	else
		fs:SetFontObject(GameFontHighlight);
	end
	fs:SetShadowOffset(0, 0);
	fs:SetTextColor(r or 1, g or 1, b or 1);
end

local tracker = CreateFrame("Frame", "AZSTrackerFrame", UIParent);
tracker:SetWidth(WIDTH);
tracker:SetHeight(HEAD_H);
tracker:SetFrameStrata("MEDIUM");
tracker:Hide();

-- The unit frames up top on the right, which the tracker over the meter never covers.
local TOP_FRAMES = { "AzerothSurvivorsUnitFrameTarget", "AzerothSurvivorsUnitFrameToT" };
local GAP, MIN_GAP, CLEAR = 46, 6, 8;

-- The lowest bottom edge of TOP_FRAMES, in screen pixels.
local function TopFramesBottom()
	local low;
	for _, name in ipairs(TOP_FRAMES) do
		local f = _G[name];
		local b = f and f:GetBottom();
		if b then
			b = b * f:GetEffectiveScale();
			if not low or b < low then
				low = b;
			end
		end
	end
	return low;
end

-- Where Edit Mode put it (AZS_SETTINGS.places.tracker), else over the damage meter's title, its
-- right edges in line, so it follows the meter until it is moved on its own. Over the meter it
-- stays below the unit frames up top: on a short screen the gap to the meter closes first, then the
-- meter goes down towards the minimap (AZS_LowerMeter).
local function Place()
	tracker:ClearAllPoints();
	local saved = AZS_SETTINGS and AZS_SETTINGS.places and AZS_SETTINGS.places.tracker;
	if saved then
		tracker:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4]);
	elseif AZSMeterFrame then
		if AZS_LowerMeter then
			AZS_LowerMeter(0);
		end
		tracker:SetPoint("BOTTOMRIGHT", AZSMeterFrame, "TOPRIGHT", 10, GAP);
		local low, top = TopFramesBottom(), tracker:GetTop();
		if low and top then
			local scale = tracker:GetEffectiveScale();
			local over = top - (low - CLEAR) / scale;
			if over > 0 then
				local cut = math.min(over, GAP - MIN_GAP);
				tracker:ClearAllPoints();
				tracker:SetPoint("BOTTOMRIGHT", AZSMeterFrame, "TOPRIGHT", 10, GAP - cut);
				if over > cut and AZS_LowerMeter then
					AZS_LowerMeter((over - cut) * scale);
				end
			end
		end
	else
		tracker:SetPoint("RIGHT", UIParent, "RIGHT", -24, 160);
	end
end
Place();
AZS_PlaceTracker = Place;

-- The head: a dark panel with the level and clock over the zone's name.
local head = CreateFrame("Frame", nil, tracker);
head:SetPoint("TOPLEFT", tracker, "TOPLEFT", 0, 0);
head:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", 0, 0);
head:SetHeight(HEAD_H);
head:SetBackdrop({ bgFile = BG, edgeFile = BORDER, edgeSize = 14, tile = true, tileSize = 16,
	insets = { left = 3, right = 3, top = 3, bottom = 3 } });
head:SetBackdropColor(0.16, 0.12, 0.09, 0.92);
head:SetBackdropBorderColor(0.55, 0.5, 0.45, 1);

local level = head:CreateFontString(nil, "OVERLAY");
Font(level, 15);
level:SetPoint("TOPLEFT", head, "TOPLEFT", 16, -12);

local clock = head:CreateFontString(nil, "OVERLAY");
Font(clock, 15);
clock:SetPoint("TOPRIGHT", head, "TOPRIGHT", -16, -12);

local zone = head:CreateFontString(nil, "OVERLAY");
Font(zone, 15, GOLD[1], GOLD[2], GOLD[3]);
zone:SetPoint("TOPLEFT", head, "TOPLEFT", 16, -31);
zone:SetPoint("RIGHT", head, "RIGHT", -16, 0);
zone:SetJustifyH("LEFT");

-- The bar toward the next boss: AzerothSurvivorsUI's boss bar as it charges (built on first show),
-- else a plain green bar. `slot` is where it sits; `spot` its room, what the rest hangs under: it
-- folds away (the bar fading) while a boss is up or none is left to come, the rest moving up.
local SPOT_GAP = 8;
local FOLD_TIME = 0.35;
local slot = CreateFrame("Frame", nil, tracker);
slot:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 4, -SPOT_GAP);
slot:SetWidth(WIDTH - 8);
slot:SetHeight(SPOT_H);
local spot = CreateFrame("Frame", nil, tracker);
spot:SetWidth(WIDTH - 8);
-- How open the bar's room is (0 folded, 1 open), what it heads for, and the room under it.
local open, openTarget, below = 1, 1, 0;
local function Unfold()
	local eased = open * open * (3 - 2 * open);
	spot:ClearAllPoints();
	spot:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 4, -SPOT_GAP * eased);
	spot:SetHeight(math.max(0.01, SPOT_H * eased));
	slot:SetAlpha(eased);
	tracker:SetHeight(HEAD_H + SPOT_H * eased + 4 + below);
end
Unfold();
local charge, holder;
local bar = CreateFrame("StatusBar", nil, slot);
-- The bar as wide as the head, less its inset.
bar:SetPoint("LEFT", slot, "LEFT", 0, 0);
bar:SetWidth(WIDTH - 8);
bar:SetHeight(BAR_H);
bar:SetStatusBarTexture(BAR);
bar:SetStatusBarColor(GREEN[1], GREEN[2], GREEN[3]);
bar:SetMinMaxValues(0, 1);
local barBg = bar:CreateTexture(nil, "BACKGROUND");
barBg:SetTexture(0.16, 0.16, 0.16, 0.9);
barBg:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1);
barBg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1);
local barText = bar:CreateFontString(nil, "OVERLAY");
Font(barText, 12);
barText:SetPoint("CENTER", bar, "CENTER", 0, 0);

-- The buff frame around a square aura icon `b` of the row (an affix, a key), over the icon.
local function AuraFrame(b)
	local frame = CreateFrame("Frame", nil, b);
	frame:SetPoint("TOPLEFT", b, "TOPLEFT", -AURA_RIM, AURA_RIM);
	frame:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", AURA_RIM, -AURA_RIM);
	frame:SetFrameLevel(b:GetFrameLevel() + 2);
	frame:SetBackdrop({ edgeFile = AURA_BORDER, edgeSize = AURA_EDGE });
	frame:SetBackdropBorderColor(AURA_COLOR[1], AURA_COLOR[2], AURA_COLOR[3]);
	return frame;
end

-- The affixes' icons, each with its text on hover.
local affixes = {};
local function Affix(i)
	local b = affixes[i];
	if not b then
		b = CreateFrame("Frame", nil, tracker);
		b:SetWidth(ICON);
		b:SetHeight(ICON);
		-- Down by the frame's rim and a gap, so it never touches the head or the boss bar above.
		b:SetPoint("TOPLEFT", spot, "BOTTOMLEFT", (i - 1) * (ICON + 8) + AURA_RIM, -(AURA_RIM + 4));
		b.icon = b:CreateTexture(nil, "ARTWORK");
		b.icon:SetAllPoints();
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		AuraFrame(b);
		b:EnableMouse(true);
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT");
			GameTooltip:SetText(L[self.name] or self.name, 1, 1, 1);
			if self.text then
				GameTooltip:AddLine(self.text, 1, 0.82, 0, true);
			end
			GameTooltip:Show();
		end);
		b:SetScript("OnLeave", function()
			GameTooltip:Hide();
		end);
		affixes[i] = b;
	end
	return b;
end

-- The hexes' round icons: a purple disc, the icon cut round on it, darkened under the seconds
-- left, each with its name and text on hover.
local hexes = {};
local function Hex(i)
	local b = hexes[i];
	if not b then
		b = CreateFrame("Frame", nil, tracker);
		b:SetWidth(HEX_SIZE);
		b:SetHeight(HEX_SIZE);
		local name = "AZSTrackerHex" .. i;
		b.rim = b:CreateTexture(name .. "Rim", "BORDER");
		b.rim:SetAllPoints();
		SetPortraitToTexture(name .. "Rim", "Interface\\Buttons\\WHITE8X8");
		b.rim:SetVertexColor(0.62, 0.25, 0.95);
		b.icon = b:CreateTexture(name .. "Icon", "ARTWORK");
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", HEX_RIM, -HEX_RIM);
		b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -HEX_RIM, HEX_RIM);
		b.icon:SetVertexColor(0.6, 0.6, 0.6);
		b.iconName = name .. "Icon";
		b.time = b:CreateFontString(nil, "OVERLAY");
		Font(b.time, 13);
		b.time:SetPoint("CENTER", b, "CENTER", 0, 0);
		b:EnableMouse(true);
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT");
			GameTooltip:SetText(HEX_NAME[self.key] or self.key, 0.75, 0.45, 1);
			local text = HEX_TEXT[self.key];
			if text then
				GameTooltip:AddLine(string.format(text, self.pct or 0), 1, 0.82, 0, true);
			end
			GameTooltip:AddLine(string.format(L["%d sec left"], self.left or 0), 1, 1, 1);
			GameTooltip:Show();
		end);
		b:SetScript("OnLeave", function()
			GameTooltip:Hide();
		end);
		hexes[i] = b;
	end
	return b;
end

-- A dungeon run's keys (AZSKEYS): an icon each after the hexes, a key still to be won by its
-- boss counting its seconds down in it. A table, for the chunk's local count.
local KEYS = {
	won = "Interface\\Icons\\INV_Misc_Key_03",
	boss = "Interface\\Icons\\INV_Misc_Key_14",
	size = 30,
	pool = {},
};
function KEYS.Icon(i)
	local b = KEYS.pool[i];
	if not b then
		b = CreateFrame("Frame", "AZSTrackerKey" .. i, tracker);
		b:SetWidth(KEYS.size);
		b:SetHeight(KEYS.size);
		b.icon = b:CreateTexture(nil, "ARTWORK");
		b.icon:SetAllPoints();
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		-- The countdown on the frame, so its rim never covers the digits.
		b.time = AuraFrame(b):CreateFontString(nil, "OVERLAY");
		Font(b.time, 13);
		b.time:SetPoint("CENTER", b, "CENTER", 0, 0);
		b:EnableMouse(true);
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_LEFT");
			GameTooltip:SetText(L["Key"], 1, 0.82, 0);
			GameTooltip:AddLine(self.hint, 1, 1, 1, true);
			GameTooltip:Show();
		end);
		b:SetScript("OnLeave", function()
			GameTooltip:Hide();
		end);
		KEYS.pool[i] = b;
	end
	return b;
end

-- The objectives: a dot (dark, amber while a boss is up, green once done) and its text.
local rows = {};
local function Row(i)
	local r = rows[i];
	if not r then
		r = CreateFrame("Frame", nil, tracker);
		r:SetHeight(ROW_H);
		r:SetWidth(WIDTH - 24);
		-- The socket is drawn far larger than its stone: its art fills the middle of the texture.
		local ring, dot = DOT, DOT - 4;
		if HAS_AZERITE then
			ring, dot = PLATE_SIZE, GEM_SIZE;
		end
		r.mark = CreateFrame("Frame", nil, r);
		r.mark:SetWidth(DOT);
		r.mark:SetHeight(DOT);
		r.mark:SetPoint("LEFT", r, "LEFT", 0, 0);
		r.ring = r:CreateTexture(nil, "BACKGROUND");
		r.ring:SetTexture(HAS_AZERITE and PLATE or CIRCLE);
		if not HAS_AZERITE then
			r.ring:SetVertexColor(0.45, 0.45, 0.45);
		end
		r.ring:SetWidth(ring);
		r.ring:SetHeight(ring);
		r.ring:SetPoint("CENTER", r.mark, "CENTER", 0, 0);
		r.dot = r:CreateTexture(nil, "ARTWORK");
		r.dot:SetTexture(HAS_AZERITE and GEM or CIRCLE);
		r.dot:SetWidth(dot);
		r.dot:SetHeight(dot);
		r.dot:SetPoint("CENTER", r.mark, "CENTER", 0, 0);
		r.text = r:CreateFontString(nil, "OVERLAY");
		Font(r.text, 13);
		r.text:SetPoint("LEFT", r.mark, "RIGHT", 10, 0);
		rows[i] = r;
	end
	return r;
end

local function Clock(seconds)
	seconds = math.max(0, math.floor(seconds or 0));
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60);
end

-- The share toward the next boss, as the boss bar fills it; all bosses come, full.
local function NextShare()
	local last = 0;
	for _, boss in ipairs(AZS_SCHEDULE or {}) do
		if boss.state == "due" then
			if AZS_RUN.rift then
				return math.max(0, math.min(1, AZS_RUN.rift / 100));
			end
			local now = AZS_GetRunTime and AZS_GetRunTime() or 0;
			return math.max(0, math.min(1, (now - last) / math.max(1, (boss.at or 0) - last)));
		end
		last = boss.at or last;
	end
	return 1;
end

local function Refresh()
	level:SetText(string.format(L["Level %d"], tonumber(AZS_RUN.lvl) or 1));
	-- A hub has no clock (its boss bar folds: the server lists it no boss).
	clock:SetText(AZS_ZONE.hub == "1" and "" or Clock(AZS_GetRunTime and AZS_GetRunTime() or AZS_RUN.t));
	local name = AZS_ZONE.zname or AZS_ZONE.zone or "";
	if (tonumber(AZS_ZONE.dt) or 0) > 0 and AZS_ZONE.diff then
		name = name .. "  |cffbbbbbb" .. AZS_ZONE.diff .. "|r";
	end
	zone:SetText(name);

	-- The boss bar's charging bar where AzerothSurvivorsUI lends it, sized to the tracker's width.
	if not charge and AZS_BuildBossChargeBar then
		holder = CreateFrame("Frame", nil, slot);
		local fill, width = AZS_BuildBossChargeBar(holder);
		holder:SetScale((WIDTH - 8) / width);
		holder:SetPoint("CENTER", slot, "CENTER", 0, 0);
		charge = fill;
		bar:Hide();
	end
	local share, text;
	if AZS_NextBossProgress then
		share, text = AZS_NextBossProgress();
	end
	-- Folded while a boss is up, or once none is left to come; open again for the next one.
	local due, up = false, false;
	for _, boss in ipairs(AZS_SCHEDULE or {}) do
		if boss.state == "due" then
			due = true;
		elseif boss.state == "up" then
			up = true;
		end
	end
	openTarget = (due and not up) and 1 or 0;
	share = share or NextShare();
	if charge then
		-- Out of sight it jumps; it fades back in where it stands.
		charge(share, text or string.format("%d%%", math.floor(share * 100)), open <= 0);
	else
		bar:SetValue(share);
		barText:SetText(string.format("%d%%", math.floor(share * 100)));
	end

	-- This week's affixes, or none.
	local n = 0;
	for affix in string.gmatch(AZS_ZONE.affixes or "", "[^,]+") do
		n = n + 1;
		local b = Affix(n);
		b.name, b.text = affix, AFFIX_TEXT[affix];
		b.icon:SetTexture(AFFIX_ICON[affix] or "Interface\\Icons\\INV_Misc_QuestionMark");
		b:Show();
	end
	for i = n + 1, table.getn(affixes) do
		affixes[i]:Hide();
	end
	-- The hexes holding, after the affixes in their row, their seconds counting down.
	local now = AZS_GetRunTime and AZS_GetRunTime() or 0;
	local x = n > 0 and n * (ICON + 8) + AURA_RIM + 4 or 0;
	local shown = 0;
	for _, hex in ipairs(AZS_HEXES or {}) do
		local left = (tonumber(hex["until"]) or 0) - now;
		if left > 0 and HEX_ICON[hex.key] then
			shown = shown + 1;
			local b = Hex(shown);
			if b.key ~= hex.key then
				SetPortraitToTexture(b.iconName, HEX_ICON[hex.key]);
			end
			b.key, b.pct, b.left = hex.key, tonumber(hex.pct), math.ceil(left);
			b.time:SetText(math.ceil(left));
			b:ClearAllPoints();
			-- Centred on the affixes' row (their icons sit AURA_RIM + 4 down).
			b:SetPoint("TOPLEFT", spot, "BOTTOMLEFT", x + (shown - 1) * (HEX_SIZE + 6),
				-(AURA_RIM + 4 + (ICON - HEX_SIZE) / 2));
			b:SetAlpha(left < HEX_PULSE and (0.65 + 0.35 * math.abs(math.sin(GetTime() * 4))) or 1);
			b:Show();
		end
	end
	for i = shown + 1, table.getn(hexes) do
		hexes[i]:Hide();
	end
	-- The dungeon's keys, after the hexes in the same row, spaced as the affixes so their frames
	-- stay inside the row and clear of the hexes.
	local keyed = 0;
	local kx = x + shown * (HEX_SIZE + 6) + AURA_RIM;
	for _, key in ipairs(AZS_KEYS or {}) do
		local boss = key.kind == "boss";
		local left = (tonumber(key["until"]) or 0) - now;
		if not boss or left > 0 then
			keyed = keyed + 1;
			local b = KEYS.Icon(keyed);
			b.icon:SetTexture(boss and KEYS.boss or KEYS.won);
			b.hint = boss and L["A guardian holds this key. Slay it before the time runs out."]
				or L["You hold this key. It opens a door in this arena."];
			b.time:SetText(boss and Clock(left) or "");
			b:ClearAllPoints();
			b:SetPoint("TOPLEFT", spot, "BOTTOMLEFT", kx + (keyed - 1) * (KEYS.size + 8),
				-(AURA_RIM + 4 + (ICON - KEYS.size) / 2));
			b:Show();
		end
	end
	for i = keyed + 1, table.getn(KEYS.pool) do
		KEYS.pool[i]:Hide();
	end
	shown = shown + keyed;
	local top = (shown > 0 and -(HEX_SIZE + 12)) or (n > 0 and -(ICON + 2 * AURA_RIM + 10)) or -8;

	-- The enemies slain, then each boss in its order.
	local list = { { string.format(L["Enemies slain  %d"], tonumber(AZS_RUN.kills) or 0), "on" } };
	for _, boss in ipairs(AZS_SCHEDULE or {}) do
		local done = boss.state == "dead";
		table.insert(list, { string.format(L["%s slain  %d / 1"], boss.name or "?", done and 1 or 0),
			done and "done" or (boss.state == "up" and "up" or "due") });
	end
	for i = 1, math.min(table.getn(list), MAX_ROWS) do
		local r = Row(i);
		r:ClearAllPoints();
		r:SetPoint("TOPLEFT", spot, "BOTTOMLEFT", 20, top - (i - 1) * ROW_H);
		r.text:SetText(list[i][1]);
		local state = list[i][2];
		local c = state == "done" and GREEN or ((state == "up" or state == "on") and AMBER or DARK);
		r.dot:SetVertexColor(c[1], c[2], c[3]);
		-- A boss still to come: the socket empty.
		if HAS_AZERITE and state == "due" then
			r.dot:Hide();
		else
			r.dot:Show();
		end
		local t = state == "done" and 0.75 or 1;
		r.text:SetTextColor(t, t, t);
		r:Show();
	end
	for i = table.getn(list) + 1, table.getn(rows) do
		rows[i]:Hide();
	end
	below = -top + table.getn(list) * ROW_H;
	Unfold();
end

local wait = 0;
tracker:SetScript("OnUpdate", function(self, elapsed)
	-- The bar's room folding or unfolding, every frame.
	if open ~= openTarget then
		local step = elapsed / FOLD_TIME;
		if open < openTarget then
			open = math.min(openTarget, open + step);
		else
			open = math.max(openTarget, open - step);
		end
		Unfold();
	end
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.25;
	Refresh();
end);

-- Shown in a run while "Show Run Tracker" is on; checked twice a second from a hidden frame.
local watch = CreateFrame("Frame");
local watchWait = 0;
watch:SetScript("OnUpdate", function(self, elapsed)
	watchWait = watchWait - elapsed;
	if watchWait > 0 then
		return;
	end
	watchWait = 0.5;
	-- and while no other addon put the run's clock away (AzerothSurvivorsAPI's AZS_IsHudShown)
	local on = AZS_Setting and AZS_Setting("tracker") and AZS_RUN.ph and AZS_ZONE.zone
		and (not AZS_IsHudShown or AZS_IsHudShown("clock") ~= false);
	if on and not tracker:IsShown() then
		Place();
		tracker:Show();
		Refresh();
	elseif not on and tracker:IsShown() then
		tracker:Hide();
	end
end);

-- Whether the tracker shows the way to the next boss: the boss bar then leaves it out.
function AZS_TrackerShown()
	return tracker:IsShown();
end

-- Called by Settings.lua's ApplySettings: the HUD's scale, a touch under it so the tracker's top
-- stays clear of the target frame's buffs.
local OWN_SCALE = 0.9;
function AZS_ApplyTrackerSettings()
	tracker:SetScale(OWN_SCALE);
	Place();
end
