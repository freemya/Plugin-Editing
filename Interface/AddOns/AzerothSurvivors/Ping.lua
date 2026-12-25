-- Pings: mark a spot or a thing on the field for everyone in the run, as Apex's pings do.
--
-- The ping key (AZS_PING, the middle mouse button by default, else G) pings where the cursor
-- points when tapped: the ground under it, or the enemy, elite, boss, cache, rift orb, portal,
-- rune or hero under it, whose kind the server takes from what it is ("ping auto"). Held a moment
-- it opens a small ring of kinds round the cursor (Go here, Danger, Boss, Loot, Help me, Group up);
-- moving the mouse picks one and letting go pings it, letting go in the middle pings nothing.
-- Pinging one's own ping again takes it back. /azsping [kind] pings where the cursor points.
--
-- The press sends "AZSCMD ping <kind> <x> <y> <z> [guid]": the point is AZS_CursorWorld's (a
-- benilla extension, survivors_cursor.rs; "-" over the sky), the guid the thing under the cursor.
-- The server (survivors-server game/pings.rs) limits each hero to three pings in four seconds
-- (AZSPING busy=1 past that) and tells every hero of the run each ping:
--   AZSPING id=;s=<seat>;k=<kind>;x=;y=;z=;mx=;my=;t=<seconds left>;o=<owner guid>;g=<target>;
--           c=<rrggbb, the seat's colour>;n=<name>[;mv=1 when a followed ping moved]
--   AZSPING del=<id>
-- and draws a ring on the ground in the seat's colour (AZSHAZ, survivors_markers.rs).
-- Here each ping shows as a round icon over its spot (projected with AZS_WorldToScreen in
-- AZS_OnWorldProjected, beside the caches' price tags), an arrow on the screen's edge while the
-- spot is off screen, a pin on the minimap (on its rim when beyond it), a line in the chat frame
-- and a short sound (off with the Ping Sounds setting).

local L = AZS_L;
BINDING_NAME_AZS_PING = L["Ping"];

local DEFAULT_KEY = "BUTTON3";
local FALLBACK_KEY = "G";
-- The retail ping cursor (patch-0) while the key is held. The world cursor takes the pointer back
-- each frame nothing else sets it, so the hold sets it every frame.
local PING_CURSOR = "Interface\\Cursor\\Ping";
local ICONS = "Interface\\Icons\\";
local WHITE = "Interface\\Buttons\\WHITE8X8";
local ARROW_TEXTURE = "Interface\\Minimap\\Rotating-MinimapArrow";
local GOLD = { 1, 0.82, 0.3 };

-- key = name, icon, whether its sound is the loud one.
local KINDS = {
	here = { L["Go here"], "Ability_Rogue_Sprint" },
	danger = { L["Danger"], "Spell_Fire_SelfDestruct", true },
	boss = { L["Boss"], "INV_Misc_Bone_HumanSkull_01", true },
	loot = { L["Loot"], "INV_Box_02" },
	help = { L["Help me"], "Spell_Holy_Resurrection", true },
	group = { L["Group up"], "Ability_Warrior_RallyingCry" },
	enemy = { L["Enemy"], "Ability_CriticalStrike" },
	elite = { L["Elite"], "Ability_Warrior_Rampage", true },
	rift = { L["Rift"], "INV_Misc_Gem_Amethyst_02" },
	portal = { L["Portal"], "Spell_Arcane_PortalIronForge" },
	rune = { L["Rune"], "Spell_Holy_SurgeOfLight" },
};
-- The wheel's kinds, clockwise from the top.
local WHEEL = { "here", "danger", "boss", "loot", "help", "group" };

local function KindName(kind)
	local k = KINDS[kind];
	return k and k[1] or tostring(kind);
end
local function KindIcon(kind)
	local k = KINDS[kind] or KINDS.here;
	return ICONS .. k[2];
end
-- A kind's name and icon, for the run map (RunMap.lua).
function AZS_PingKind(kind)
	return KindName(kind), KindIcon(kind);
end

-- The fields of a line as strings (AZS_Fields would read a guid as a number).
local function Fields(msg)
	local t = {};
	for k, v in string.gmatch(msg or "", "(%w+)=([^;]*)") do
		t[k] = v;
	end
	return t;
end

local function Colour(hex)
	hex = tostring(hex or "");
	if string.len(hex) ~= 6 then
		return GOLD[1], GOLD[2], GOLD[3];
	end
	local function part(i)
		return (tonumber(string.sub(hex, i, i + 1), 16) or 255) / 255;
	end
	return part(1), part(3), part(5);
end

-- ------------------------------------------------------------ Sending

-- The world point under the cursor and the thing there.
local function Cursor()
	local x, y, z, guid;
	if AZS_CursorWorld then
		x, y, z, guid = AZS_CursorWorld();
	end
	if not guid and UnitExists("mouseover") then
		guid = UnitGUID("mouseover");
	end
	return x, y, z, guid;
end

local function Coord(v)
	if v then
		return string.format("%.2f", v);
	end
	return "-";
end

local function SendPing(kind, h)
	if not h.x and not h.guid then
		UIErrorsFrame:AddMessage(L["Nothing to ping there."], 1, 0.3, 0.3);
		return;
	end
	local msg = "ping " .. kind .. " " .. Coord(h.x) .. " " .. Coord(h.y) .. " " .. Coord(h.z);
	if h.guid then
		msg = msg .. " " .. h.guid;
	end
	SendAddonMessage("AZSCMD", msg, "PARTY");
end

-- ------------------------------------------------------------ The wheel

-- Sized and drawn as the emote wheel (Emotes.lua): its disc, its hub and its icon rings.
local RADIUS = 104;
local ICON = 46;
-- Within this many pixels of the middle nothing is picked: letting go there pings nothing.
local DEAD = 26;
-- Held this long, the key opens the wheel.
local HOLD = 0.22;

local SIZE = 2 * RADIUS + ICON * 2;
local wheel = CreateFrame("Frame", "AZSPingWheel", UIParent);
wheel:SetWidth(SIZE);
wheel:SetHeight(SIZE);
wheel:SetFrameStrata("FULLSCREEN_DIALOG");
-- The mouse goes through: the pick is the cursor's way from the middle, not a click.
wheel:EnableMouse(false);
wheel:Hide();
table.insert(UISpecialFrames, "AZSPingWheel");

wheel.disc = wheel:CreateTexture("AZSPingWheelDisc", "BACKGROUND");
wheel.disc:SetWidth(2 * RADIUS + ICON + 10);
wheel.disc:SetHeight(2 * RADIUS + ICON + 10);
wheel.disc:SetPoint("CENTER", wheel, "CENTER", 0, 0);
SetPortraitToTexture("AZSPingWheelDisc", WHITE);
wheel.disc:SetVertexColor(0.02, 0.02, 0.04, 0.72);
wheel.hub = wheel:CreateTexture("AZSPingWheelHub", "BORDER");
wheel.hub:SetWidth(2 * RADIUS - ICON - 10);
wheel.hub:SetHeight(2 * RADIUS - ICON - 10);
wheel.hub:SetPoint("CENTER", wheel, "CENTER", 0, 0);
SetPortraitToTexture("AZSPingWheelHub", WHITE);
wheel.hub:SetVertexColor(0.08, 0.08, 0.12, 0.9);
wheel.title = wheel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
wheel.title:SetPoint("CENTER", wheel, "CENTER", 0, 6);
wheel.title:SetWidth(2 * RADIUS - ICON - 30);
wheel.hint = wheel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
wheel.hint:SetPoint("TOP", wheel.title, "BOTTOM", 0, -3);
wheel.hint:SetWidth(2 * RADIUS - ICON - 30);
wheel.hint:SetTextColor(0.7, 0.7, 0.7);

wheel.slots = {};
for i, kind in ipairs(WHEEL) do
	local s = CreateFrame("Frame", nil, wheel);
	s:SetWidth(ICON);
	s:SetHeight(ICON);
	s:SetFrameLevel(wheel:GetFrameLevel() + 2);
	local a = math.pi / 2 - (i - 1) * 2 * math.pi / table.getn(WHEEL);
	s.angle = a;
	s:SetPoint("CENTER", wheel, "CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS);
	local name = "AZSPingSlot" .. i;
	s.glow = s:CreateTexture(name .. "Glow", "BACKGROUND");
	s.glow:SetWidth(ICON + 14);
	s.glow:SetHeight(ICON + 14);
	s.glow:SetPoint("CENTER", s, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Glow", WHITE);
	s.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.85);
	s.glow:Hide();
	s.icon = s:CreateTexture(name .. "Icon", "ARTWORK");
	s.icon:SetWidth(ICON);
	s.icon:SetHeight(ICON);
	s.icon:SetPoint("CENTER", s, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Icon", KindIcon(kind));
	-- The cards' ring and rim (Cards.lua's AZS_IconRim), as the emote wheel's icons
	-- wear them; a plain dark rim where that art is not loaded.
	if AZS_IconRim then
		s.rim = AZS_IconRim(s, s.icon, ICON);
	else
		s.rim = s:CreateTexture(name .. "Rim", "BORDER");
		s.rim:SetWidth(ICON + 4);
		s.rim:SetHeight(ICON + 4);
		s.rim:SetPoint("CENTER", s, "CENTER", 0, 0);
		SetPortraitToTexture(name .. "Rim", WHITE);
		s.rim:SetVertexColor(0.25, 0.22, 0.15, 1);
	end
	s.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	s.label:SetPoint("TOP", s, "BOTTOM", 0, -1);
	s.label:SetText(KindName(kind));
	s.kind = kind;
	wheel.slots[i] = s;
end

local function Pick(choice)
	wheel.choice = choice;
	for _, s in ipairs(wheel.slots) do
		if s.kind == choice then
			s.glow:Show();
			s:SetAlpha(1);
		else
			s.glow:Hide();
			s:SetAlpha(choice and 0.75 or 1);
		end
	end
	if choice then
		wheel.title:SetText(KindName(choice));
		wheel.hint:SetText(L["Release to ping"]);
	else
		wheel.title:SetText(L["Ping"]);
		wheel.hint:SetText(L["Release here to cancel"]);
	end
end

wheel:SetScript("OnUpdate", function(self, elapsed)
	self.t = (self.t or 0) + elapsed;
	self:SetAlpha(math.min(1, self.t / 0.1));
	-- Shown without being opened at the cursor: nothing to pick from.
	if not self.cx then
		return;
	end
	-- Opened at the cursor: the key is held until the wheel hides.
	SetCursor(PING_CURSOR);
	local cx, cy = GetCursorPosition();
	local scale = UIParent:GetEffectiveScale();
	local dx, dy = cx / scale - self.cx, cy / scale - self.cy;
	local choice;
	if dx * dx + dy * dy >= DEAD * DEAD then
		local a = math.atan2(dy, dx);
		local best, bestOff;
		for _, s in ipairs(self.slots) do
			-- The way round from the slot to the cursor, 0 to pi either side.
			local off = math.abs(math.fmod(a - s.angle + 3 * math.pi, 2 * math.pi) - math.pi);
			if not bestOff or off < bestOff then
				best, bestOff = s.kind, off;
			end
		end
		choice = best;
	end
	if choice ~= self.choice or not self.painted then
		self.painted = true;
		Pick(choice);
	end
end);

-- The key's press as it stands: the cursor's point and thing as it went down, and how long held.
local held;

wheel:SetScript("OnHide", function(self)
	-- Esc while holding: the release pings nothing.
	if held then
		held.cancel = true;
	end
end);

local function OpenWheel(h)
	wheel:ClearAllPoints();
	wheel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", h.cx, h.cy);
	wheel.cx, wheel.cy = h.cx, h.cy;
	wheel.t, wheel.choice, wheel.painted = 0, nil, nil;
	wheel:SetAlpha(0);
	wheel:Show();
end

local holder = CreateFrame("Frame");
holder:Hide();
holder:SetScript("OnUpdate", function(self, elapsed)
	if not held then
		self:Hide();
		return;
	end
	SetCursor(PING_CURSOR);
	held.t = held.t + elapsed;
	if held.t >= HOLD and not wheel:IsShown() and not held.cancel then
		OpenWheel(held);
		self:Hide();
	end
end);

-- The binding's body, with "down" on the press and "up" on the release (runOnUp).
function AZS_PingKey(keystate)
	if keystate ~= "up" then
		local x, y, z, guid = Cursor();
		local cx, cy = GetCursorPosition();
		local scale = UIParent:GetEffectiveScale();
		held = { t = 0, x = x, y = y, z = z, guid = guid, cx = cx / scale, cy = cy / scale };
		holder:Show();
		SetCursor(PING_CURSOR);
		return;
	end
	local h = held;
	held = nil;
	holder:Hide();
	ResetCursor();
	if not h or h.cancel then
		wheel:Hide();
		return;
	end
	if wheel:IsShown() then
		local choice = wheel.choice;
		wheel:Hide();
		if choice then
			SendPing(choice, h);
		end
	else
		SendPing("auto", h);
	end
end

SLASH_AZSPING1 = "/azsping";
SlashCmdList["AZSPING"] = function(kind)
	kind = string.lower(kind or "");
	local x, y, z, guid = Cursor();
	SendPing(KINDS[kind] and kind or "auto", { x = x, y = y, z = z, guid = guid });
end

-- ------------------------------------------------------------ The pings on screen

-- Each ping by id: its fields, when it goes (ends), its marker and minimap pin. The run map
-- (RunMap.lua) reads it as AZS_PINGS.
local pings = {};
AZS_PINGS = pings;
-- Yards over its spot the marker hangs, its size, the screen edge's inset for the arrows.
local LIFT = 2.6;
local MARK = 30;
local EDGE = 46;
local POP_TIME = 0.3;
local FADE_TIME = 0.8;

local layer = CreateFrame("Frame", nil, UIParent);
layer:SetAllPoints(UIParent);
layer:SetFrameStrata("BACKGROUND");
layer:SetFrameLevel(4);

local markerPool, pinPool = {}, {};
local markerCount, pinCount = 0, 0;

local function NewMarker()
	markerCount = markerCount + 1;
	local name = "AZSPingMarker" .. markerCount;
	local m = CreateFrame("Frame", nil, layer);
	m:SetWidth(MARK);
	m:SetHeight(MARK);
	m.pulse = m:CreateTexture(name .. "Pulse", "BACKGROUND");
	m.pulse:SetPoint("CENTER", m, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Pulse", WHITE);
	m.pulse:SetBlendMode("ADD");
	m.rim = m:CreateTexture(name .. "Rim", "BORDER");
	m.rim:SetWidth(MARK + 6);
	m.rim:SetHeight(MARK + 6);
	m.rim:SetPoint("CENTER", m, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Rim", WHITE);
	m.icon = m:CreateTexture(name .. "Icon", "ARTWORK");
	m.icon:SetWidth(MARK);
	m.icon:SetHeight(MARK);
	m.icon:SetPoint("CENTER", m, "CENTER", 0, 0);
	m.iconName = name .. "Icon";
	m.arrow = m:CreateTexture(nil, "OVERLAY");
	m.arrow:SetWidth(MARK + 18);
	m.arrow:SetHeight(MARK + 18);
	m.arrow:SetPoint("CENTER", m, "CENTER", 0, 0);
	m.arrow:SetTexture(ARROW_TEXTURE);
	m.arrow:SetBlendMode("ADD");
	m.label = m:CreateFontString(nil, "OVERLAY");
	m.label:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE");
	m.label:SetPoint("TOP", m, "BOTTOM", 0, -3);
	m.owner = m:CreateFontString(nil, "OVERLAY");
	m.owner:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE");
	m.owner:SetPoint("TOP", m.label, "BOTTOM", 0, -1);
	return m;
end

local function NewPin()
	pinCount = pinCount + 1;
	local name = "AZSPingPin" .. pinCount;
	local p = CreateFrame("Frame", nil, Minimap);
	p:SetWidth(16);
	p:SetHeight(16);
	p:SetFrameLevel(Minimap:GetFrameLevel() + 7);
	p.pulse = p:CreateTexture(name .. "Pulse", "BACKGROUND");
	p.pulse:SetPoint("CENTER", p, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Pulse", WHITE);
	p.pulse:SetBlendMode("ADD");
	p.rim = p:CreateTexture(name .. "Rim", "BORDER");
	p.rim:SetAllPoints(p);
	SetPortraitToTexture(name .. "Rim", WHITE);
	p.icon = p:CreateTexture(name .. "Icon", "ARTWORK");
	p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2);
	p.icon:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 2);
	p.iconName = name .. "Icon";
	return p;
end

local function Drop(id)
	local p = pings[id];
	if not p then
		return;
	end
	if p.marker then
		p.marker:Hide();
		table.insert(markerPool, p.marker);
	end
	if p.pin then
		p.pin:Hide();
		table.insert(pinPool, p.pin);
	end
	pings[id] = nil;
end

local function DropAll()
	for id in pairs(pings) do
		Drop(id);
	end
end

-- The ping's look on a marker or pin: its kind's icon in its seat's colour.
local function Dress(f, p)
	SetPortraitToTexture(f.iconName, KindIcon(p.kind));
	f.rim:SetVertexColor(p.r, p.g, p.b, 1);
	f.pulse:SetVertexColor(p.r, p.g, p.b, 1);
	if f.arrow then
		f.arrow:SetVertexColor(p.r, p.g, p.b, 1);
		f.label:SetText(KindName(p.kind));
		f.label:SetTextColor(p.r, p.g, p.b);
		f.owner:SetText(p.name);
		f.owner:SetTextColor(0.85, 0.85, 0.85);
	end
end

-- How far a ping has come: its pop scale, its alpha and its pulse (size share, alpha).
local function Pose(p, now)
	local age = now - p.born;
	local left = p.ends - now;
	local pop = math.min(1, age / POP_TIME);
	local scale = 0.6 + 0.4 * (1 - (1 - pop) * (1 - pop)) + 0.25 * math.max(0, 1 - age / 0.5);
	local alpha = math.min(1, age / 0.12, math.max(0, left) / FADE_TIME);
	local beat = math.fmod(age, 1.4) / 1.4;
	return scale, alpha, 1 + beat * 1.4, (1 - beat) * 0.55;
end

local function PlaceMarkers()
	if not AZS_WorldToScreen then
		return;
	end
	local now = GetTime();
	local width, height = UIParent:GetWidth(), UIParent:GetHeight();
	for id, p in pairs(pings) do
		if now >= p.ends then
			Drop(id);
		elseif p.x then
			local m = p.marker;
			if not m then
				m = table.remove(markerPool) or NewMarker();
				p.marker = m;
				Dress(m, p);
			end
			local scale, alpha, grow, glow = Pose(p, now);
			local sx, sy = AZS_WorldToScreen(p.x, p.y, p.z + LIFT);
			local inside = sx and sx >= EDGE and sx <= width - EDGE and sy >= EDGE and sy <= height - EDGE;
			if not inside then
				-- On the edge, toward the spot; behind the camera, toward the bottom.
				local dx, dy = 0, -1;
				if sx then
					dx, dy = sx - width / 2, sy - height / 2;
				end
				if dx == 0 and dy == 0 then
					dy = -1;
				end
				local k = math.min((width / 2 - EDGE) / math.max(math.abs(dx), 0.001),
					(height / 2 - EDGE) / math.max(math.abs(dy), 0.001));
				sx, sy = width / 2 + dx * k, height / 2 + dy * k;
				if AZS_TurnArrow then
					AZS_TurnArrow(m.arrow, math.atan2(dx, dy));
				end
				m.arrow:Show();
				m.label:Hide();
				m.owner:Hide();
			else
				m.arrow:Hide();
				m.label:Show();
				m.owner:Show();
			end
			m.pulse:SetWidth(MARK * grow);
			m.pulse:SetHeight(MARK * grow);
			m.pulse:SetAlpha(glow);
			m:SetScale(scale);
			m:SetAlpha(alpha);
			m:ClearAllPoints();
			m:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx / scale, sy / scale);
			m:Show();
		end
	end
end

-- Beside the caches' price tags (Chests.lua), placed after this frame's camera.
local chestsProjected = AZS_OnWorldProjected;
function AZS_OnWorldProjected()
	if chestsProjected then
		chestsProjected();
	end
	PlaceMarkers();
end

local function PlacePins()
	local now = GetTime();
	local view = AZS_MinimapView and AZS_ZONE and AZS_MinimapView();
	for _, p in pairs(pings) do
		local x, y, radius;
		if view and p.mx then
			x, y, radius = AZS_MinimapOffset(p.mx, p.my, view);
		end
		if x then
			local pin = p.pin;
			if not pin then
				pin = table.remove(pinPool) or NewPin();
				p.pin = pin;
				Dress(pin, p);
			end
			-- Beyond the minimap's reach, on its rim.
			local d = math.sqrt(x * x + y * y);
			local rim = radius - 9;
			if d > rim and d > 0 then
				x, y = x * rim / d, y * rim / d;
			end
			local _, alpha, grow, glow = Pose(p, now);
			pin.pulse:SetWidth(16 * grow);
			pin.pulse:SetHeight(16 * grow);
			pin.pulse:SetAlpha(glow);
			pin:SetAlpha(alpha);
			pin:ClearAllPoints();
			pin:SetPoint("CENTER", Minimap, "CENTER", x, y);
			pin:Show();
		elseif p.pin then
			p.pin:Hide();
		end
	end
end

local clock = CreateFrame("Frame");
clock:SetScript("OnUpdate", function(self, elapsed)
	self.t = (self.t or 0) + elapsed;
	if self.t < 0.03 then
		return;
	end
	self.t = 0;
	-- Spent pings go here too: the projection's hook runs only while the world's UI shows.
	local now = GetTime();
	for id, p in pairs(pings) do
		if now >= p.ends then
			Drop(id);
		end
	end
	PlacePins();
end);

-- ------------------------------------------------------------ The server's lines

local function OnPing(msg)
	local f = Fields(msg);
	if f.busy then
		UIErrorsFrame:AddMessage(L["Too many pings. Wait a moment."], 1, 0.3, 0.3);
		return;
	end
	if f.del then
		Drop(f.del);
		return;
	end
	local id = f.id;
	if not id then
		return;
	end
	local p = pings[id];
	local fresh = not p;
	if fresh then
		p = { born = GetTime() };
		pings[id] = p;
	end
	local kindChanged = p.kind ~= f.k;
	p.kind = f.k or "here";
	p.x, p.y, p.z = tonumber(f.x), tonumber(f.y), tonumber(f.z);
	p.mx, p.my = tonumber(f.mx), tonumber(f.my);
	p.ends = GetTime() + (tonumber(f.t) or 6);
	p.r, p.g, p.b = Colour(f.c);
	local own = f.o and string.upper(f.o) == string.upper(UnitGUID("player") or "");
	local name = f.n;
	if not name or name == "" then
		name = own and UnitName("player") or L["A hero"];
	end
	p.name = name;
	if kindChanged and not fresh then
		if p.marker then
			Dress(p.marker, p);
		end
		if p.pin then
			Dress(p.pin, p);
		end
	end
	if not fresh or f.mv then
		return;
	end
	if AZS_Setting("pingSound") then
		PlaySound(KINDS[p.kind] and KINDS[p.kind][3] and "RaidWarning" or "MapPing");
	end
	local hex = string.format("%02x%02x%02x", math.floor(p.r * 255 + 0.5), math.floor(p.g * 255 + 0.5),
		math.floor(p.b * 255 + 0.5));
	DEFAULT_CHAT_FRAME:AddMessage(string.format(L["%s pinged: %s"], "|cff" .. hex .. name .. "|r", KindName(p.kind)),
		1, 0.86, 0.55);
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	DropAll();
	held = nil;
	wheel:Hide();
	-- The middle mouse button while it is free or the stock steer, and G as well while it is
	-- free: both ping until the player binds the ping elsewhere.
	local action = GetBindingAction(DEFAULT_KEY) or "";
	if action == "" or action == "MOVEANDSTEER" then
		SetBinding(DEFAULT_KEY, "AZS_PING");
	end
	if (GetBindingAction(FALLBACK_KEY) or "") == "" then
		SetBinding(FALLBACK_KEY, "AZS_PING");
	end
end);

AZS.On("AZSPING", function(msg)
	OnPing(msg);
end);
