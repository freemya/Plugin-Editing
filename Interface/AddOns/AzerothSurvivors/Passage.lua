-- The way on's veil (AZSPASSAGE: st, left, secs, name; the server's `game/passage.rs`): as the
-- heroes step into an arena portal (or its patience runs out) the screen goes dark violet, the
-- arena's name rises over a loading bar, and behind the veil the server carries the heroes to the
-- next arena; "arrive" lifts it. The goblin treasury's entry (Vault.lua) is its model.

AZS_PASSAGE = {};
local L = AZS_L;

local SPARK_ICON = "Interface\\Cooldown\\star4";
local BAR_TEXTURE = IsAddOnLoaded("AzerothSurvivorsUI") and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\nameplate_bar"
	or "Interface\\TargetingFrame\\UI-StatusBar";
local VIOLET = { 0.62, 0.42, 1 };
local DEEP = { 0.05, 0.03, 0.14 };
-- The veil's fades, seconds: in as the heroes step through, out once they stand in the new arena
-- (held a moment first: the client streams a far arena in as the heroes land).
local FADE_IN, HOLD, FADE_OUT = 0.3, 0.7, 0.8;
-- A veil that no "arrive" lifts (a line lost) goes by itself this long after its seconds.
local STRAY = 6;
-- The sparks of light drifting up the veil.
local SPARKS = 14;

local function Clamp01(x)
	if x < 0 then
		return 0;
	elseif x > 1 then
		return 1;
	end
	return x;
end

local function EaseOut(x)
	local u = 1 - Clamp01(x);
	return 1 - u * u * u;
end

local function EaseIn(x)
	x = Clamp01(x);
	return x * x * x;
end

local function Smooth(x)
	x = Clamp01(x);
	return x * x * (3 - 2 * x);
end

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

-- The seconds left before the move now, run on from the line's `left` at its arrival.
local function Left()
	local left = tonumber(AZS_PASSAGE.left) or 0;
	return math.max(0, left - (GetTime() - (AZS_PASSAGE.at or GetTime())));
end

---------------------------------------------------------------------------------------------------
-- A full-screen veil, dark at the centre band and violet at the edges.

local veil = CreateFrame("Frame", "AZSPassageVeil", UIParent);
veil:SetAllPoints(UIParent);
veil:SetFrameStrata("FULLSCREEN");
veil:EnableMouse(false);
veil:Hide();

local dark = veil:CreateTexture(nil, "BACKGROUND");
dark:SetAllPoints(veil);
dark:SetTexture(DEEP[1], DEEP[2], DEEP[3], 0.94);

local glowTop = veil:CreateTexture(nil, "BORDER");
glowTop:SetPoint("TOPLEFT", veil, "TOPLEFT", 0, 0);
glowTop:SetPoint("TOPRIGHT", veil, "TOPRIGHT", 0, 0);
glowTop:SetHeight(260);
glowTop:SetTexture(1, 1, 1, 1);
glowTop:SetGradientAlpha("VERTICAL", VIOLET[1], VIOLET[2], VIOLET[3], 0, VIOLET[1], VIOLET[2], VIOLET[3], 0.5);

local glowBottom = veil:CreateTexture(nil, "BORDER");
glowBottom:SetPoint("BOTTOMLEFT", veil, "BOTTOMLEFT", 0, 0);
glowBottom:SetPoint("BOTTOMRIGHT", veil, "BOTTOMRIGHT", 0, 0);
glowBottom:SetHeight(260);
glowBottom:SetTexture(1, 1, 1, 1);
glowBottom:SetGradientAlpha("VERTICAL", VIOLET[1], VIOLET[2], VIOLET[3], 0.5, VIOLET[1], VIOLET[2], VIOLET[3], 0);

-- Sparks of light rising through the veil, swaying, each its own size and pace.
local drift = {};
for i = 1, SPARKS do
	local tex = veil:CreateTexture(nil, "ARTWORK");
	tex:SetTexture(SPARK_ICON);
	tex:SetBlendMode("ADD");
	tex:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3]);
	drift[i] = { tex = tex };
end

-- A spark starts again below the bottom (or anywhere on the screen, `anywhere`, as the veil opens).
local function Raise(c, anywhere)
	local h = UIParent:GetHeight();
	c.x = math.random();
	c.y = anywhere and math.random() * h or -20 - math.random() * 120;
	c.speed = 50 + math.random() * 90;
	c.sway = 6 + math.random() * 18;
	c.phase = math.random() * 6.28;
	local size = 16 + math.random() * 26;
	c.tex:SetWidth(size);
	c.tex:SetHeight(size);
	c.tex:SetAlpha(0.2 + math.random() * 0.45);
end

-- The portal's light: a slow burst of violet and a smaller one of white at its heart.
local BURST_SIZE = 150;
local burstFrame = CreateFrame("Frame", nil, veil);
burstFrame:SetWidth(BURST_SIZE);
burstFrame:SetHeight(BURST_SIZE);
burstFrame:SetPoint("BOTTOM", veil, "CENTER", 0, 70);

local burst = veil:CreateTexture(nil, "ARTWORK");
burst:SetTexture(SPARK_ICON);
burst:SetBlendMode("ADD");
burst:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3]);
burst:SetPoint("CENTER", burstFrame, "CENTER", 0, 0);

local heart = veil:CreateTexture(nil, "OVERLAY");
heart:SetTexture(SPARK_ICON);
heart:SetBlendMode("ADD");
heart:SetVertexColor(1, 1, 1);
heart:SetPoint("CENTER", burstFrame, "CENTER", 0, 0);

local title = veil:CreateFontString(nil, "OVERLAY");
Font(title, 34, GameFontNormalHuge);
title:SetPoint("TOP", burstFrame, "BOTTOM", 0, -10);
title:SetTextColor(0.86, 0.78, 1);
title:SetShadowColor(0, 0, 0, 1);
title:SetShadowOffset(2, -2);

-- Thin violet lines either side of the title, fading outward.
local function Flourish(side)
	local line = veil:CreateTexture(nil, "OVERLAY");
	line:SetHeight(2);
	line:SetWidth(180);
	line:SetTexture(1, 1, 1, 1);
	if side == "LEFT" then
		line:SetPoint("RIGHT", title, "LEFT", -18, 0);
		line:SetGradientAlpha("HORIZONTAL", VIOLET[1], VIOLET[2], VIOLET[3], 0, VIOLET[1], VIOLET[2], VIOLET[3], 0.9);
	else
		line:SetPoint("LEFT", title, "RIGHT", 18, 0);
		line:SetGradientAlpha("HORIZONTAL", VIOLET[1], VIOLET[2], VIOLET[3], 0.9, VIOLET[1], VIOLET[2], VIOLET[3], 0);
	end
end
Flourish("LEFT");
Flourish("RIGHT");

-- The loading bar in the boss bar's look (AzerothSurvivorsUI lends it), its words on it; else a
-- plain bar with the words under it. Built when first shown, so the interface's look is ready.
local loadingHolder = CreateFrame("Frame", nil, veil);
loadingHolder:SetWidth(360);
loadingHolder:SetHeight(12);
loadingHolder:SetPoint("TOP", title, "BOTTOM", 0, -48);
local loading, loadingText, spark;

-- A shine riding the bar's filling head, over the bar.
local function BuildSpark()
	local front = CreateFrame("Frame", nil, loading);
	front:SetAllPoints(loading);
	front:SetFrameLevel(loading:GetFrameLevel() + 5);
	spark = front:CreateTexture(nil, "OVERLAY");
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark");
	spark:SetBlendMode("ADD");
	spark:SetVertexColor(0.86, 0.78, 1);
	spark:SetWidth(28);
	spark:SetHeight(math.max(30, (loading:GetHeight() or 12) * 2.6));
end

local function BuildLoading()
	if loading then
		return;
	end
	if AZS_BuildBossStyleBar then
		local ok, bar, label = pcall(AZS_BuildBossStyleBar, loadingHolder, VIOLET);
		if ok and bar then
			loading, loadingText = bar, label;
			BuildSpark();
			return;
		end
	end
	loading = CreateFrame("StatusBar", nil, loadingHolder);
	loading:SetAllPoints(loadingHolder);
	loading:SetStatusBarTexture(BAR_TEXTURE);
	loading:SetStatusBarColor(VIOLET[1], VIOLET[2], VIOLET[3]);
	loading:SetMinMaxValues(0, 1);
	local bg = loading:CreateTexture(nil, "BACKGROUND");
	bg:SetPoint("TOPLEFT", loading, "TOPLEFT", -2, 2);
	bg:SetPoint("BOTTOMRIGHT", loading, "BOTTOMRIGHT", 2, -2);
	bg:SetTexture(0, 0, 0, 0.8);
	loadingText = loading:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	loadingText:SetPoint("TOP", loading, "BOTTOM", 0, -6);
	BuildSpark();
end

-- The veil's own clock: `since` the sequence began (its pieces come in one after another), `fade`
-- seconds into its fading in, `out` seconds into its fade once the heroes arrived (nil before),
-- `base` the veil's alpha it faded in from, `from` the alpha it faded out from, `bar` the bar shown.
local seq = { since = 0, fade = 0, out = nil, base = 0, from = 1, bar = 0 };

-- A piece coming in `delay` seconds into the sequence: eased alpha and slide.
local function Intro(delay)
	return EaseOut((seq.since - delay) / 0.45);
end

local function StartVeil(name, floor, note)
	BuildLoading();
	-- Back in while the veil still fades (a second enter): on from there.
	local again = veil:IsShown();
	seq.base = again and veil:GetAlpha() or 0;
	seq.since, seq.fade, seq.out = again and 1 or 0, 0, nil;
	seq.bar = 0;
	veil:SetAlpha(seq.base);
	-- An endless climb's line carries the floor: "Floor 4" before the name.
	local n = tonumber(floor);
	title:SetText(n and (string.format(L["Floor %d"], n) .. "  " .. (name or "")) or name or "");
	loading:SetValue(0, true);
	loadingText:SetText(note or L["Stepping through the rift..."]);
	if not again then
		for i = 1, SPARKS do
			Raise(drift[i], true);
		end
	end
	veil:Show();
	pcall(PlaySound, "ReadyCheck");
end

local function EndVeil()
	if veil:IsShown() and not seq.out then
		seq.out, seq.from = 0, veil:GetAlpha();
		loadingText:SetText(L["Go!"]);
	end
end

local function Lift()
	veil:Hide();
	seq.out = nil;
end

veil:SetScript("OnUpdate", function(self, elapsed)
	seq.since, seq.fade = seq.since + elapsed, seq.fade + elapsed;
	local t = GetTime();
	-- the portal's light pops in and breathes, flaring as the veil lifts
	local pop = 0.55 + 0.45 * EaseOut((seq.since - 0.05) / 0.5);
	local breath = 0.5 + 0.5 * math.sin(t * 1.7);
	local flare = 0;
	if seq.out then
		flare = EaseOut(seq.out / 0.5) * (1 - Smooth((seq.out - 0.3) / (HOLD + FADE_OUT)));
	end
	burst:SetWidth(BURST_SIZE * pop * (2.4 + 0.5 * breath + 3 * flare));
	burst:SetHeight(BURST_SIZE * pop * (2.4 + 0.5 * breath + 3 * flare));
	burst:SetAlpha(math.min(1, 0.4 + 0.3 * breath + 0.4 * flare));
	heart:SetWidth(BURST_SIZE * pop * (0.9 + 0.2 * (1 - breath) + 1.5 * flare));
	heart:SetHeight(BURST_SIZE * pop * (0.9 + 0.2 * (1 - breath) + 1.5 * flare));
	heart:SetAlpha(math.min(1, 0.55 + 0.25 * breath));
	-- the title slides up into place, the bar after it
	local a = Intro(0.15);
	title:SetAlpha(a);
	title:SetPoint("TOP", burstFrame, "BOTTOM", 0, -10 - 18 * (1 - a));
	loadingHolder:SetAlpha(Intro(0.4));
	-- the sparks rise
	local w = self:GetWidth();
	local h = UIParent:GetHeight();
	for i = 1, SPARKS do
		local c = drift[i];
		c.y = c.y + c.speed * elapsed;
		if c.y > h + 40 then
			Raise(c, false);
		end
		c.tex:SetPoint("CENTER", self, "BOTTOMLEFT", c.x * w + c.sway * math.sin(t * 1.3 + c.phase), c.y);
	end
	-- the bar fills smoothly with the seconds before the move, then at once as the heroes arrive
	local target;
	if seq.out then
		target = 1;
	else
		local secs = tonumber(AZS_PASSAGE.secs) or 1;
		target = Smooth(1 - Left() / math.max(0.1, secs));
		-- no "arrive" long after the move was due: the line was lost, the veil goes by itself
		if Left() <= 0 and (GetTime() - (AZS_PASSAGE.at or GetTime())) > (tonumber(AZS_PASSAGE.left) or 0) + STRAY then
			Lift();
			return;
		end
	end
	seq.bar = seq.bar + (target - seq.bar) * math.min(1, elapsed * 12);
	loading:SetValue(seq.bar, true);
	if spark then
		local bw = loading:GetWidth() or 0;
		if seq.bar > 0.01 and seq.bar < 0.995 and bw > 0 then
			spark:SetPoint("CENTER", loading, "LEFT", bw * seq.bar, 0);
			spark:SetAlpha(0.7 + 0.3 * math.sin(t * 9));
			spark:Show();
		else
			spark:Hide();
		end
	end
	if seq.out then
		seq.out = seq.out + elapsed;
		local fade = (seq.out - HOLD) / FADE_OUT;
		if fade >= 1 then
			Lift();
			return;
		end
		self:SetAlpha(seq.from * (1 - EaseIn(fade)));
		return;
	end
	self:SetAlpha(seq.base + (1 - seq.base) * EaseOut(seq.fade / FADE_IN));
end);

---------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	AZS_PASSAGE = {};
	Lift();
end);

AZS.On("AZSEND", function()
	AZS_PASSAGE = {};
	Lift();
end);

AZS.On("AZSPASSAGE", function(msg)
	local fields = AZS_Fields(msg);
	fields.at = GetTime();
	AZS_PASSAGE = fields;
	if fields.st == "enter" then
		StartVeil(fields.name, fields.floor, fields.note);
	elseif fields.st == "arrive" then
		EndVeil();
	end
end);

---------------------------------------------------------------------------------------------------
-- The portals' plates (AZSGATE: `id,x,y,z,wing,entry:boss|entry:boss;…`, a row for each portal
-- standing; the server's `Run::gate_line`). Over each portal hangs a plate naming the wing it leads
-- to and the boss waiting there, a round portrait and the name for each boss of the wing, so the
-- choice between two portals is no blind one. It is violet, as the veil is, and larger than the
-- caches' gold price pills (Chests.lua): meant to be read from afar, it stays up for as long as its
-- portal stands, held inside the screen's edge where the portal itself is out of the view.
-- An endless exit appends its destination floor number after the boss list. Its plate is no
-- signpost: it opens only once the hero stands before the portal, so the climb's way on is found by
-- walking the floor.
--
-- The client projects each portal's world point (AZS_WorldToScreen) and calls AZS_OnWorldProjected
-- after its camera; this file chains it, as Ping.lua does.

local WHITE = "Interface\\Buttons\\WHITE8X8";
local ICON_PATH = "Interface\\Icons\\";
local ICON_UNKNOWN = "INV_Misc_QuestionMark";
-- Pointing up; flipped, it points down at the portal.
local ARROW_TEXTURE = "Interface\\Minimap\\Rotating-MinimapArrow";
local PLATE_FONT = "Fonts\\FRIZQT__.TTF";
-- The plate's violet, the veil's own, a deeper one for its card, and the names' white.
local PLATE_VIOLET = { 0.7, 0.5, 1 };
local PLATE_DEEP = { 0.07, 0.04, 0.16 };
local PLATE_WING = { 0.78, 0.68, 1 };
local PLATE_NAME = { 0.96, 0.92, 1 };
-- Yards above the portal's foot the plate's arrow points from; the bob's height in pixels and speed.
local PLATE_LIFT = 6;
local PLATE_BOB = 4;
local PLATE_BOB_SPEED = 2;
-- Seconds the plate takes to come in, and the least pixels it keeps from the screen's edge.
local PLATE_POP = 0.45;
local PLATE_EDGE = 12;
-- The yards from an endless exit's foot within which its plate opens, and past which it closes
-- again, so it does not flicker on the edge.
local EXIT_SHOW = 8;
local EXIT_HIDE = 10;
-- The card's measures in pixels: its padding, the round portrait (and its ring), a boss's row, the
-- band of the wing's name over the rows, the arrow's size, the plate's narrowest width.
local PAD = 14;
local PORTRAIT = 30;
local RING = 2;
local ROW_HEIGHT = 38;
local WING_BAND = 28;
local ARROW = 24;
local MIN_WIDTH = 160;
-- The most bosses of a wing a plate lists (the Citadel's wings hold one each).
local MAX_ROWS = 4;

-- The portals standing as the last AZSGATE gave them, each { id, x, y, z, wing, bosses = { {
-- entry, name }, … } }, and the plates over them by portal id, with those out of use.
local gates = {};
local plates = {};
local platePool = {};
local plateCount = 0;

-- The plates' layer, behind the interface's own windows as the caches' tags are.
local plateLayer = CreateFrame("Frame", nil, UIParent);
plateLayer:SetAllPoints(UIParent);
plateLayer:SetFrameStrata("BACKGROUND");

local function ReadGates(msg)
	local list = {};
	for row in string.gmatch(msg or "", "[^;]+") do
		local id, x, y, z, wing, bosses = string.match(row, "^([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),(.*)$");
		x, y, z = tonumber(x), tonumber(y), tonumber(z);
		if id and x and y and z then
			local bossList, floor = string.match(bosses, "^(.*),(%d+)$");
			if floor then
				bosses = bossList;
				floor = tonumber(floor);
				wing = string.format(L["Floor %d"], floor);
			end
			local gate = { id = id, x = x, y = y, z = z, wing = wing, floor = floor, bosses = {} };
			for item in string.gmatch(bosses, "[^|]+") do
				local entry, name = string.match(item, "^(%d+):(.*)$");
				if entry then
					table.insert(gate.bosses, { entry = tonumber(entry), name = name });
				end
			end
			table.insert(list, gate);
		end
	end
	return list;
end

local function NewPlate()
	plateCount = plateCount + 1;
	local name = "AZSGatePlate" .. plateCount;
	-- The container reaches from the card's top to the arrow's tip, which stands on the portal.
	local plate = CreateFrame("Frame", nil, plateLayer);
	plate.phase = plateCount * 2.3;

	local card = CreateFrame("Frame", nil, plate);
	card:SetPoint("TOP", plate, "TOP", 0, 0);
	card:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, tile = true, tileSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	});
	card:SetBackdropColor(PLATE_DEEP[1], PLATE_DEEP[2], PLATE_DEEP[3], 0.92);
	card:SetBackdropBorderColor(PLATE_VIOLET[1], PLATE_VIOLET[2], PLATE_VIOLET[3], 0.95);
	plate.card = card;

	-- The wing's name over a thin violet rule.
	plate.wing = card:CreateFontString(nil, "OVERLAY");
	plate.wing:SetFont(PLATE_FONT, 12, "OUTLINE");
	plate.wing:SetTextColor(PLATE_WING[1], PLATE_WING[2], PLATE_WING[3]);
	plate.wing:SetPoint("TOP", card, "TOP", 0, -9);
	plate.rule = card:CreateTexture(nil, "ARTWORK");
	plate.rule:SetHeight(1);
	plate.rule:SetTexture(1, 1, 1, 1);
	plate.rule:SetGradientAlpha("HORIZONTAL", PLATE_VIOLET[1], PLATE_VIOLET[2], PLATE_VIOLET[3], 0.15,
		PLATE_VIOLET[1], PLATE_VIOLET[2], PLATE_VIOLET[3], 0.85);
	plate.rule:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(WING_BAND - 4));
	plate.rule:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -(WING_BAND - 4));

	-- One row for each boss: the portrait cut round inside a violet ring, and the boss's name.
	plate.rows = {};
	for i = 1, MAX_ROWS do
		local row = {};
		row.rim = card:CreateTexture(name .. "Rim" .. i, "BORDER");
		row.rim:SetWidth(PORTRAIT + 2 * RING);
		row.rim:SetHeight(PORTRAIT + 2 * RING);
		SetPortraitToTexture(name .. "Rim" .. i, WHITE);
		row.rim:SetVertexColor(PLATE_VIOLET[1], PLATE_VIOLET[2], PLATE_VIOLET[3]);
		row.rim:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -(WING_BAND + (i - 1) * ROW_HEIGHT + 3));
		row.icon = card:CreateTexture(name .. "Icon" .. i, "ARTWORK");
		row.icon:SetWidth(PORTRAIT);
		row.icon:SetHeight(PORTRAIT);
		row.icon:SetPoint("CENTER", row.rim, "CENTER", 0, 0);
		row.iconName = name .. "Icon" .. i;
		row.name = card:CreateFontString(nil, "OVERLAY");
		row.name:SetFont(PLATE_FONT, 17, "OUTLINE");
		row.name:SetTextColor(PLATE_NAME[1], PLATE_NAME[2], PLATE_NAME[3]);
		row.name:SetShadowColor(0, 0, 0, 1);
		row.name:SetShadowOffset(1, -1);
		row.name:SetPoint("LEFT", row.rim, "RIGHT", 9, 0);
		plate.rows[i] = row;
	end

	-- The arrow below the card, pointing down at the portal.
	plate.arrow = plate:CreateTexture(nil, "OVERLAY");
	plate.arrow:SetWidth(ARROW);
	plate.arrow:SetHeight(ARROW);
	plate.arrow:SetTexture(ARROW_TEXTURE);
	plate.arrow:SetTexCoord(0, 1, 1, 0);
	plate.arrow:SetBlendMode("ADD");
	plate.arrow:SetVertexColor(PLATE_WING[1], PLATE_WING[2], PLATE_WING[3]);
	plate.arrow:SetPoint("BOTTOM", plate, "BOTTOM", 0, 0);
	return plate;
end

-- The plate's words and portraits for a portal, and its size from them.
local function DressPlate(plate, gate)
	plate.wing:SetText(gate.wing);
	local icons = AZS_GEN and AZS_GEN.creatureIcons or {};
	local widest, shown = 0, 0;
	for i = 1, MAX_ROWS do
		local row, boss = plate.rows[i], gate.bosses[i];
		if boss then
			shown = i;
			SetPortraitToTexture(row.iconName, ICON_PATH .. (icons[boss.entry] or ICON_UNKNOWN));
			row.name:SetText(boss.name);
			widest = math.max(widest, row.name:GetStringWidth());
			row.rim:Show();
			row.icon:Show();
			row.name:Show();
		else
			row.rim:Hide();
			row.icon:Hide();
			row.name:Hide();
		end
	end
	local width = math.max(MIN_WIDTH, plate.wing:GetStringWidth() + 2 * PAD + 16,
		2 * PAD + PORTRAIT + 2 * RING + 9 + widest);
	local height = WING_BAND + shown * ROW_HEIGHT + 8;
	plate.card:SetWidth(width);
	plate.card:SetHeight(height);
	plate:SetWidth(width);
	plate:SetHeight(height + ARROW - 4);
	plate.born = GetTime();
end

local function ReleasePlates()
	for id, plate in pairs(plates) do
		plate:Hide();
		table.insert(platePool, plate);
		plates[id] = nil;
	end
end

-- The hero's feet in world yards: the client's own place (AZS_UnitWorldPosition, a Survivors
-- extension; nothing on its very first call), else the server's px, py without a height.
local function HeroAt()
	if AZS_UnitWorldPosition then
		local x, y, z = AZS_UnitWorldPosition("player");
		if tonumber(x) and tonumber(y) then
			return tonumber(x), tonumber(y), tonumber(z);
		end
	end
	return tonumber(AZS_RUN and AZS_RUN.px), tonumber(AZS_RUN and AZS_RUN.py), nil;
end

-- Whether a portal's plate may show: a passage's always, an endless exit's only while the hero
-- stands before it (EXIT_SHOW yards, held up to EXIT_HIDE); none while the hero's place is unknown.
local function InReach(gate)
	if not gate.floor then
		return true;
	end
	local x, y, z = HeroAt();
	local reach = gate.near and EXIT_HIDE or EXIT_SHOW;
	local near = false;
	if x and y then
		local dz = (z or gate.z) - gate.z;
		near = (x - gate.x) ^ 2 + (y - gate.y) ^ 2 + dz * dz <= reach * reach;
	end
	gate.near = near;
	return near;
end

-- Each plate over its portal, after this frame's camera: in with a pop, bobbing a little, its
-- portraits' rings and its arrow breathing.
local function PlaceGates()
	local now = GetTime();
	local playing = AZS_WorldToScreen and AZS_RUN and AZS_RUN.ph == "playing";
	local width, height = UIParent:GetWidth(), UIParent:GetHeight();
	for _, gate in ipairs(gates) do
		local plate = plates[gate.id];
		local near = InReach(gate);
		local sx, sy;
		if playing and near then
			sx, sy = AZS_WorldToScreen(gate.x, gate.y, gate.z + PLATE_LIFT);
		end
		if not sx then
			-- Behind the camera, out of reach, or not in a run that plays: nothing to hang it on.
			if plate then
				plate:Hide();
				if not near then
					-- Back to the pool, so it pops in anew when the hero comes back.
					table.insert(platePool, plate);
					plates[gate.id] = nil;
				end
			end
		else
			if not plate then
				plate = table.remove(platePool) or NewPlate();
				plates[gate.id] = plate;
				DressPlate(plate, gate);
			end
			local age = now - plate.born;
			local pop = EaseOut(age / PLATE_POP);
			local scale = 0.7 + 0.3 * pop;
			local w, h = plate:GetWidth() * scale, plate:GetHeight() * scale;
			-- Held inside the screen's edge; the arrow shows only where the portal is in sight.
			local x = math.max(w / 2 + PLATE_EDGE, math.min(width - w / 2 - PLATE_EDGE, sx));
			local y = math.max(PLATE_EDGE, math.min(height - h - PLATE_EDGE, sy));
			local inside = x == sx and y == sy;
			local breath = 0.5 + 0.5 * math.sin(now * 3 + plate.phase);
			for i = 1, MAX_ROWS do
				plate.rows[i].rim:SetAlpha(0.65 + 0.35 * breath);
			end
			if inside then
				plate.arrow:SetAlpha(0.55 + 0.45 * breath);
				plate.arrow:Show();
			else
				plate.arrow:Hide();
			end
			local bob = math.sin(now * PLATE_BOB_SPEED + plate.phase) * PLATE_BOB;
			plate:SetScale(scale);
			plate:SetAlpha(Clamp01(age / 0.2));
			plate:ClearAllPoints();
			plate:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x / scale, (y + bob) / scale);
			plate:Show();
		end
	end
end

local projectedBefore = AZS_OnWorldProjected;
function AZS_OnWorldProjected()
	if projectedBefore then
		projectedBefore();
	end
	-- A fault here must not take the pings' markers and the anchors after it down.
	pcall(PlaceGates);
end

AZS.On("AZSGATE", function(msg)
	ReleasePlates();
	gates = ReadGates(msg);
end);

-- A run's end, or the world loading, takes the plates with it.
local function ClearGates()
	gates = {};
	ReleasePlates();
end

AZS.On("AZSEND", ClearGates);

local gateEvents = CreateFrame("Frame");
gateEvents:RegisterEvent("PLAYER_ENTERING_WORLD");
gateEvents:SetScript("OnEvent", ClearGates);
