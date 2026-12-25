-- The run map (M, the pad's Back): the zone's painted map framed on the current arena, with every
-- area drawn as if explored; what the minimap marks on it (guardians, caches, the rift, downed
-- friends, pings, the party and the hero), each with a tooltip; the run's tasks bottom left; a
-- legend that slides in from the right edge, collapsed whenever the map opens; a short opening.
-- The run goes on while it is open, and it takes no keys, so the hero keeps moving and fighting.
-- AzerothSurvivorsUI's kit when it is loaded (the frame of RunStats.lua, the Azerite fonts).
-- Design: docs/archive/superpowers/specs/2026-12-11-run-map-design.md.

local L = AZS_L;
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local MENU = "Interface\\AddOns\\AzerothSurvivors\\Menu\\";
local BORDER = HAS_AZERITE and (AZERITE .. "border-tooltip") or "Interface\\Tooltips\\UI-Tooltip-Border";
local BG = "Interface\\Tooltips\\UI-Tooltip-Background";
local WHITE = "Interface\\Buttons\\WHITE8X8";
-- A soft dark bar from the kit behind the title and the tasks, in place of a plate.
local SHADOW = HAS_AZERITE and (AZERITE .. "nameplate_backdrop") or BG;
local GOLD = { 1, 0.82, 0 };

-- The zone map in map units (the stock world map's detail frame), the window, and the view's least
-- span across in yards: a smaller view enlarges the painted art into a blur, so a small battlefield
-- sits in the middle of its surroundings until it grows. The margin goes round the widest reach.
local MAP_W, MAP_H = 1002, 668;
local WIN_W, WIN_H = 1000, 660;
local FLOOR_YARDS = 1400;
local MARGIN = 0.15;
-- A point this close to the window's edge is not drawn (the frame's art lies there).
local EDGE = 8;

-- The marks, as the minimap draws them (Lairs.lua, Chests.lua, Rift.lua, Revive.lua), larger.
local SKULL_AWAKE = HAS_AZERITE and (AZERITE .. "icon_badges_boss") or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull";
local SKULL_ASLEEP = HAS_AZERITE and (AZERITE .. "icon_classification_elite") or SKULL_AWAKE;
-- The badges' art fills about half of their texture, the rest is soft shadow.
local SKULL_SIZE = HAS_AZERITE and 56 or 22;
local KILLS_ICON = HAS_AZERITE and (AZERITE .. "icon_skull") or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull";
local FRIEND_ICON = HAS_AZERITE and (AZERITE .. "icon_skull_dead") or "Interface\\Icons\\Spell_Holy_Resurrection";
local FRIEND_SIZE = HAS_AZERITE and 52 or 20;
local CHESTS = {
	[0] = { MENU .. "minimap-cache", "Cache" },
	{ MENU .. "minimap-boss-chest", "Boss chest" },
	{ MENU .. "minimap-cursed-chest", "Cursed chest" },
};
local CHEST_SIZE = 32;
local RIFT = {
	c = { MENU .. "minimap-rift-crystal", "Rift crystal", 30 },
	p = { MENU .. "minimap-portal-sealed", "Sealed portal", 34 },
	o = { MENU .. "minimap-portal-open", "Open portal", 34 },
	v = { MENU .. "minimap-vault", "Goblin treasury", 34 },
	w = { MENU .. "minimap-boss-portal", "Boss portal", 34 },
};
local PING_SIZE = 24;
local PARTY_ICON = "Interface\\WorldMap\\WorldMapPartyIcon";
local PARTY_SIZE = 22;
local HERO_ARROW = "Interface\\Minimap\\MinimapArrow";
local HERO_SIZE = 34;
local LEGEND_ROWS = 10;

local function Font(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
end

local function Clock(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5));
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60);
end

local function Ease(t)
	t = math.min(1, math.max(0, t));
	return 1 - (1 - t) * (1 - t) * (1 - t);
end

-- ─── What it shows ───────────────────────────────────────────────────────────────────────────────

-- The view on the zone map (MAP_W x MAP_H units): centred on (cx, cy) in 0..1, spanning the widest
-- reach and a margin but at least FLOOR_YARDS across, fitted to a w x h window and kept on the map
-- (moved, not shrunk). `mw` is the zone map's width in yards. `s` is window units per map unit.
function AZS_RunMapView(cx, cy, reach, mw, w, h)
	local yards = math.max(2 * (tonumber(reach) or 0) * (1 + MARGIN), FLOOR_YARDS);
	local aspect = w / h;
	local vw = math.min(yards * MAP_W / mw, MAP_W, MAP_H * aspect);
	local vh = vw / aspect;
	local x = math.min(math.max(cx * MAP_W - vw / 2, 0), MAP_W - vw);
	local y = math.min(math.max(cy * MAP_H - vh / 2, 0), MAP_H - vh);
	return { x = x, y = y, w = vw, h = vh, s = w / vw };
end

-- The run's tasks for the row bottom left, each { icon, label }; a task that does not apply now is
-- left out.
function AZS_RunMapTasks()
	local run = AZS_RUN or {};
	local out = {};
	local nb = tonumber(run.nb);
	if nb and nb >= 0 then
		table.insert(out, { SKULL_AWAKE, L["Boss"] .. " " .. Clock(nb) });
	end
	local rift = AZS_RIFT or {};
	local need = tonumber(rift.need) or 0;
	if need > 0 then
		table.insert(out, { RIFT.p[1], string.format("%s %d/%d", L["Rift"], tonumber(rift.got) or 0, need) });
	end
	local awake = tonumber(run.ga) or 0;
	if awake > 0 then
		table.insert(out, { SKULL_AWAKE, L["Guardians"] .. " " .. awake });
	end
	local elites = tonumber(run.el) or 0;
	if elites > 0 then
		table.insert(out, { SKULL_ASLEEP, L["Elites"] .. " " .. elites });
	end
	local chests = table.getn(AZS_CHESTS or {});
	if chests > 0 then
		table.insert(out, { CHESTS[0][1], L["Chests"] .. " " .. chests });
	end
	local kills = tonumber(run.kills);
	if kills then
		table.insert(out, { KILLS_ICON, AZS.Short(kills) });
	end
	return out;
end

-- The points on the map, each { key, icon, size, mx, my, title, detail, round, colour, turn,
-- legend }: the marks first, then the party and the hero on top. `round` draws the icon cut round
-- on a disc of `colour` (the pings, as on the minimap); `turn` turns the icon clockwise in radians;
-- `legend` lists it in the legend.
function AZS_RunMapPoints()
	local out = {};
	for i, lair in ipairs(AZS_LAIRS or {}) do
		if lair.state ~= "empty" and tonumber(lair.mx) then
			local awake = lair.state == "awake";
			table.insert(out, { key = "lair" .. (lair.index or i), icon = awake and SKULL_AWAKE or SKULL_ASLEEP,
				size = SKULL_SIZE, mx = tonumber(lair.mx), my = tonumber(lair.my), legend = true,
				title = lair.name or L["Guardian"],
				detail = L["Guardian"] .. ", " .. (awake and L["Awake"] or L["Asleep"]) });
		end
	end
	local cost = tonumber(AZS_RUN and AZS_RUN.cache) or 0;
	for i, chest in ipairs(AZS_CHESTS or {}) do
		if tonumber(chest.mx) then
			local kind = tonumber(chest.boss) or 0;
			local def = CHESTS[kind] or CHESTS[0];
			local detail = L["Free"];
			if not CHESTS[kind] or kind == 0 then
				detail = cost > 0 and string.format(L["%s gold"], AZS.Short(cost)) or nil;
			end
			table.insert(out, { key = "chest" .. (chest.id or i), icon = def[1], size = CHEST_SIZE,
				mx = tonumber(chest.mx), my = tonumber(chest.my), title = L[def[2]], detail = detail, legend = true });
		end
	end
	local rift = AZS_RIFT or {};
	local need = tonumber(rift.need) or 0;
	for i, mark in ipairs(rift.marks or {}) do
		if mark.mx then
			-- any other letter is a portal, as the minimap draws it
			local def = RIFT[mark.kind] or RIFT.p;
			local detail;
			if need > 0 and (mark.kind == "p" or mark.kind == "o") then
				detail = string.format("%d/%d", tonumber(rift.got) or 0, need);
			end
			table.insert(out, { key = "rift" .. i, icon = def[1], size = def[3], mx = mark.mx, my = mark.my,
				title = L[def[2]], detail = detail, legend = true });
		end
	end
	for i, friend in ipairs(AZS_REVIVE and AZS_REVIVE.friends or {}) do
		if tonumber(friend.mx) then
			local share = tonumber(friend.share) or 0;
			table.insert(out, { key = "friend" .. i, icon = FRIEND_ICON, size = FRIEND_SIZE,
				mx = tonumber(friend.mx), my = tonumber(friend.my), title = friend.name, legend = true,
				detail = share > 0 and string.format("%s %d%%", L["Downed"], math.floor(share * 100 + 0.5)) or L["Downed"] });
		end
	end
	local now = GetTime();
	for id, ping in pairs(AZS_PINGS or {}) do
		if ping.mx and ping.my and (not ping.ends or ping.ends > now) and AZS_PingKind then
			local name, icon = AZS_PingKind(ping.kind);
			table.insert(out, { key = "ping" .. tostring(id), icon = icon, size = PING_SIZE, mx = ping.mx, my = ping.my,
				round = true, colour = { ping.r or GOLD[1], ping.g or GOLD[2], ping.b or GOLD[3] },
				title = name, detail = ping.name, legend = true });
		end
	end
	for i = 1, GetNumPartyMembers and GetNumPartyMembers() or 0 do
		local unit = "party" .. i;
		local x, y = GetPlayerMapPosition(unit);
		if x and y and (x ~= 0 or y ~= 0) then
			table.insert(out, { key = unit, icon = PARTY_ICON, size = PARTY_SIZE, mx = x, my = y, title = UnitName(unit) });
		end
	end
	local x, y = GetPlayerMapPosition("player");
	if x and y and (x ~= 0 or y ~= 0) then
		-- The facing turns counter-clockwise from north; the arrow's art points north. The client
		-- has no GetPlayerFacing: the run line's `pf` is the hero's, as AzerothSurvivorsAPI reads it.
		local facing = (GetPlayerFacing and GetPlayerFacing()) or tonumber(AZS_RUN and AZS_RUN.pf) or 0;
		table.insert(out, { key = "hero", icon = HERO_ARROW, size = HERO_SIZE, mx = x, my = y,
			turn = -facing, title = UnitName("player") });
	end
	return out;
end

-- ─── The window ──────────────────────────────────────────────────────────────────────────────────

local win = CreateFrame("Frame", "AZSRunMap", UIParent);
win:SetWidth(WIN_W);
win:SetHeight(WIN_H);
win:SetPoint("CENTER", UIParent, "CENTER", 0, 20);
win:SetFrameStrata("HIGH");
win:SetToplevel(true);
-- Clicks stop at the map; keys do not, so the hero keeps moving.
win:EnableMouse(true);
win:Hide();
table.insert(UISpecialFrames, "AZSRunMap");

-- Behind the map (and in a place without map art): RunStats' dark fill.
local fill = win:CreateTexture(nil, "BACKGROUND");
fill:SetAllPoints(win);
fill:SetTexture(BG);
fill:SetVertexColor(0.09, 0.09, 0.1, 1);

-- The map, filling the window; its own scale settles it in when the map opens.
local body = CreateFrame("Frame", nil, win);
body:SetWidth(WIN_W);
body:SetHeight(WIN_H);
body:SetPoint("CENTER", win, "CENTER", 0, 0);

local pins = CreateFrame("Frame", nil, body);
pins:SetAllPoints(body);
pins:SetFrameLevel(body:GetFrameLevel() + 2);

-- RunStats' frame, over the map's edge.
local edge = CreateFrame("Frame", nil, win);
if HAS_AZERITE then
	edge:SetPoint("TOPLEFT", win, "TOPLEFT", -10, 18);
	edge:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 10, -18);
	edge:SetBackdrop({ edgeFile = BORDER, edgeSize = 32, tile = true, insets = { left = 8, right = 8, top = 16, bottom = 16 } });
	edge:SetBackdropBorderColor(192 / 255, 192 / 255, 192 / 255, 1);
else
	edge:SetPoint("TOPLEFT", win, "TOPLEFT", -6, 6);
	edge:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 6, -6);
	edge:SetBackdrop({ edgeFile = BORDER, edgeSize = 16, tile = true, insets = { left = 4, right = 4, top = 4, bottom = 4 } });
	edge:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
end
edge:SetFrameLevel(win:GetFrameLevel() + 20);

-- Over the map, under the frame: the title, the tasks, the legend and its tab.
local deco = CreateFrame("Frame", nil, win);
deco:SetAllPoints(win);
deco:SetFrameLevel(win:GetFrameLevel() + 10);

-- Remembers where a sliding piece rests, so the opening can move it from there.
local function Rest(frame, point, rel, relPoint, x, y)
	frame.rest = { point, rel, relPoint, x, y };
	frame:ClearAllPoints();
	frame:SetPoint(point, rel, relPoint, x, y);
end

-- `frame` at `k` (0 to 1) of its way in: from (dx, dy) off its rest, faded.
local function SlideIn(frame, k, dx, dy)
	local r = frame.rest;
	frame:SetAlpha(k);
	frame:ClearAllPoints();
	frame:SetPoint(r[1], r[2], r[3], r[4] + dx * (1 - k), r[5] + dy * (1 - k));
end

-- A soft dark bar behind a piece of text, no plate and no border.
local function Shade(frame)
	local t = frame:CreateTexture(nil, "BACKGROUND");
	t:SetTexture(SHADOW);
	t:SetVertexColor(0, 0, 0, HAS_AZERITE and 0.6 or 0.45);
	t:SetPoint("TOPLEFT", frame, "TOPLEFT", -18, 8);
	t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 18, -8);
	return t;
end

-- The title, top left.
local title = CreateFrame("Frame", nil, deco);
title:SetWidth(420);
title:SetHeight(52);
Rest(title, "TOPLEFT", deco, "TOPLEFT", 20, -16);
Shade(title);
local zoneName = title:CreateFontString(nil, "OVERLAY");
Font(zoneName, 22, GameFontNormalHuge);
zoneName:SetPoint("TOPLEFT", title, "TOPLEFT", 0, 0);
zoneName:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
local zoneSub = title:CreateFontString(nil, "OVERLAY");
Font(zoneSub, 13, GameFontHighlightSmall);
zoneSub:SetPoint("TOPLEFT", zoneName, "BOTTOMLEFT", 1, -4);
zoneSub:SetTextColor(0.88, 0.88, 0.88);

-- The tasks, bottom left: a row of signs, each with its label under it.
local SIGN, SIGN_GAP = 46, 66;
local tasks = CreateFrame("Frame", nil, deco);
tasks:SetHeight(SIGN + 40);
tasks:SetWidth(SIGN_GAP);
Rest(tasks, "BOTTOMLEFT", deco, "BOTTOMLEFT", 20, 16);
Shade(tasks);
local tasksTitle = tasks:CreateFontString(nil, "OVERLAY");
Font(tasksTitle, 16, GameFontNormal);
tasksTitle:SetPoint("TOPLEFT", tasks, "TOPLEFT", 0, 0);
tasksTitle:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
tasksTitle:SetText(L["Tasks"]);
local signs = {};

local function Sign(i)
	local s = signs[i];
	if not s then
		s = {};
		s.icon = tasks:CreateTexture(nil, "ARTWORK");
		s.icon:SetWidth(SIGN);
		s.icon:SetHeight(SIGN);
		s.icon:SetPoint("TOP", tasks, "TOPLEFT", SIGN_GAP / 2 + (i - 1) * SIGN_GAP, -20);
		s.label = tasks:CreateFontString(nil, "OVERLAY");
		Font(s.label, 12, GameFontHighlightSmall);
		s.label:SetPoint("TOP", s.icon, "BOTTOM", 0, 2);
		signs[i] = s;
	end
	return s;
end

local function RefreshTasks()
	local list = AZS_RunMapTasks();
	for i, task in ipairs(list) do
		local s = Sign(i);
		s.icon:SetTexture(task[1]);
		s.label:SetText(task[2]);
		s.icon:Show();
		s.label:Show();
	end
	for i = table.getn(list) + 1, table.getn(signs) do
		signs[i].icon:Hide();
		signs[i].label:Hide();
	end
	tasks:SetWidth(math.max(SIGN_GAP, table.getn(list) * SIGN_GAP));
	if table.getn(list) == 0 then
		tasks:Hide();
	else
		tasks:Show();
	end
end

-- ─── The picture ─────────────────────────────────────────────────────────────────────────────────

local pieces = { BORDER = {}, ARTWORK = {} };
local picture = {};
local view;

local function PowerOfTwo(n)
	local f = 16;
	while f < n do
		f = f * 2;
	end
	return f;
end

-- The explored overlays, for an engine without AZS_GetMapOverlays.
local function StockOverlays()
	local list = {};
	for i = 1, GetNumMapOverlays and GetNumMapOverlays() or 0 do
		local texture, w, h, x, y = GetMapOverlayInfo(i);
		if texture and texture ~= "" then
			table.insert(list, { texture = texture, width = w, height = h, offsetX = x, offsetY = y });
		end
	end
	return list;
end

-- The zone map's pieces in map units, as the stock world map lays them out: twelve 256-unit tiles
-- of the base, then each overlay cut into 256-unit pieces (the last of a row or column a smaller
-- power-of-two file, of which only the overlay's part shows). Nothing where the zone has no map.
local function BuildPicture()
	picture = {};
	if SetMapToCurrentZone then
		SetMapToCurrentZone();
	end
	local file = GetMapInfo and GetMapInfo();
	if not file or file == "" then
		return;
	end
	local level = GetCurrentMapDungeonLevel and GetCurrentMapDungeonLevel() or 0;
	if level > 0 and DungeonUsesTerrainMap and DungeonUsesTerrainMap() then
		level = level - 1;
	end
	local stem = level > 0 and (file .. level .. "_") or file;
	for i = 1, 12 do
		table.insert(picture, { texture = "Interface\\WorldMap\\" .. file .. "\\" .. stem .. i, layer = "BORDER",
			x = ((i - 1) % 4) * 256, y = math.floor((i - 1) / 4) * 256, w = 256, h = 256, u = 1, v = 1 });
	end
	if level > 0 then
		return;
	end
	for _, o in ipairs(AZS_GetMapOverlays and AZS_GetMapOverlays() or StockOverlays()) do
		local across, down = math.ceil(o.width / 256), math.ceil(o.height / 256);
		for j = 1, down do
			local h = j < down and 256 or (o.height % 256 == 0 and 256 or o.height % 256);
			local fileH = j < down and 256 or PowerOfTwo(h);
			for k = 1, across do
				local w = k < across and 256 or (o.width % 256 == 0 and 256 or o.width % 256);
				local fileW = k < across and 256 or PowerOfTwo(w);
				table.insert(picture, { texture = o.texture .. ((j - 1) * across + k), layer = "ARTWORK",
					x = o.offsetX + 256 * (k - 1), y = o.offsetY + 256 * (j - 1), w = w, h = h, u = w / fileW, v = h / fileH });
			end
		end
	end
end

-- `tex` shows the map rect (x, y, w, h) with its file's coords (0, 0)..(u, v), cut to the view;
-- hidden when none of it is in view.
local function PlaceCut(tex, piece)
	local x0, y0 = math.max(piece.x, view.x), math.max(piece.y, view.y);
	local x1, y1 = math.min(piece.x + piece.w, view.x + view.w), math.min(piece.y + piece.h, view.y + view.h);
	if x1 <= x0 or y1 <= y0 then
		tex:Hide();
		return;
	end
	local du, dv = piece.u / piece.w, piece.v / piece.h;
	tex:SetTexture(piece.texture);
	tex:SetTexCoord((x0 - piece.x) * du, (x1 - piece.x) * du, (y0 - piece.y) * dv, (y1 - piece.y) * dv);
	tex:ClearAllPoints();
	tex:SetPoint("TOPLEFT", body, "TOPLEFT", (x0 - view.x) * view.s, -(y0 - view.y) * view.s);
	tex:SetWidth((x1 - x0) * view.s);
	tex:SetHeight((y1 - y0) * view.s);
	tex:Show();
end

-- The view from the zone line, and the picture placed in it. An older server sends no arena: the
-- hero's place stands in for its centre.
local function Layout()
	local z = AZS_ZONE or {};
	local cx, cy = tonumber(z.acx), tonumber(z.acy);
	if not (cx and cy) then
		cx, cy = GetPlayerMapPosition("player");
	end
	local mw = tonumber(z.mw) or 0;
	view = AZS_RunMapView(cx or 0.5, cy or 0.5, tonumber(z.ar) or 0, mw > 0 and mw or FLOOR_YARDS, WIN_W, WIN_H);
	local used = { BORDER = 0, ARTWORK = 0 };
	for _, piece in ipairs(picture) do
		local pool = pieces[piece.layer];
		used[piece.layer] = used[piece.layer] + 1;
		local tex = pool[used[piece.layer]];
		if not tex then
			tex = body:CreateTexture(nil, piece.layer);
			pool[used[piece.layer]] = tex;
		end
		PlaceCut(tex, piece);
	end
	for layer, pool in pairs(pieces) do
		for i = used[layer] + 1, table.getn(pool) do
			pool[i]:Hide();
		end
	end
	zoneName:SetText(z.zname or "");
	zoneSub:SetText(z.zsub or "");
	-- the shadow as wide as the longer line
	title:SetWidth(math.max(80, zoneName:GetStringWidth() or 0, zoneSub:GetStringWidth() or 0));
end

-- ─── The points ──────────────────────────────────────────────────────────────────────────────────

local points = {};
local pulseKey;

local function PointEnter(self)
	if not self.title then
		return;
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip:SetText(self.title, GOLD[1], GOLD[2], GOLD[3]);
	if self.detail then
		GameTooltip:AddLine(self.detail, 1, 1, 1);
	end
	GameTooltip:Show();
end

local function PointLeave()
	GameTooltip:Hide();
end

local function Point(i)
	local p = points[i];
	if not p then
		p = CreateFrame("Frame", nil, pins);
		p:EnableMouse(true);
		p.rimName, p.iconName = "AZSRunMapPointRim" .. i, "AZSRunMapPointIcon" .. i;
		p.rim = p:CreateTexture(p.rimName, "BORDER");
		p.rim:SetAllPoints(p);
		p.icon = p:CreateTexture(p.iconName, "ARTWORK");
		p:SetScript("OnEnter", PointEnter);
		p:SetScript("OnLeave", PointLeave);
		points[i] = p;
	end
	return p;
end

-- A point dressed as its entry asks: plain, turned, or cut round on a coloured disc.
local function Dress(p, e)
	p:SetWidth(e.size);
	p:SetHeight(e.size);
	if e.round then
		if p.look ~= "round" then
			p.look = "round";
			SetPortraitToTexture(p.rimName, WHITE);
			p.icon:ClearAllPoints();
			p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2);
			p.icon:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 2);
			p.icon:SetTexCoord(0, 1, 0, 1);
			p.path = nil;
		end
		if p.path ~= e.icon then
			p.path = e.icon;
			SetPortraitToTexture(p.iconName, e.icon);
		end
		p.rim:SetVertexColor(e.colour[1], e.colour[2], e.colour[3]);
		p.rim:Show();
	else
		if p.look ~= "plain" then
			p.look = "plain";
			p.rim:Hide();
			p.icon:ClearAllPoints();
			p.icon:SetAllPoints(p);
			p.path = nil;
		end
		if p.path ~= e.icon then
			p.path = e.icon;
			p.icon:SetTexture(e.icon);
		end
		if e.turn then
			AZS_TurnArrow(p.icon, e.turn);
		else
			p.icon:SetTexCoord(0, 1, 0, 1);
		end
	end
	p.title, p.detail, p.key = e.title, e.detail, e.key;
end

-- Where (mx, my) on the zone map lies in the window, from its top left; nil outside the view.
local function WindowXY(mx, my)
	local x = (mx * MAP_W - view.x) * view.s;
	local y = (my * MAP_H - view.y) * view.s;
	if x < EDGE or y < EDGE or x > WIN_W - EDGE or y > WIN_H - EDGE then
		return nil;
	end
	return x, y;
end

local entries = {};

local function RefreshPoints()
	entries = AZS_RunMapPoints();
	local shown = 0;
	for _, e in ipairs(entries) do
		local x, y = WindowXY(e.mx, e.my);
		e.inView = x ~= nil;
		if x then
			shown = shown + 1;
			local p = Point(shown);
			Dress(p, e);
			p:ClearAllPoints();
			p:SetPoint("CENTER", body, "TOPLEFT", x, -y);
			p:SetAlpha(1);
			p:Show();
		end
	end
	for i = shown + 1, table.getn(points) do
		points[i]:Hide();
	end
end

-- ─── The legend ──────────────────────────────────────────────────────────────────────────────────

local ROW_H, LEGEND_W = 42, 250;
local legend = CreateFrame("Frame", nil, deco);
legend:SetWidth(LEGEND_W);
legend:SetBackdrop({ bgFile = BG, edgeFile = BORDER, edgeSize = 16, tile = true, insets = { left = 4, right = 4, top = 4, bottom = 4 } });
legend:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
legend:SetBackdropColor(0.09, 0.09, 0.1, 0.9);
legend:EnableMouse(true);
legend:Hide();
local legendTitle = legend:CreateFontString(nil, "OVERLAY");
Font(legendTitle, 15, GameFontNormal);
legendTitle:SetPoint("TOPLEFT", legend, "TOPLEFT", 14, -12);
legendTitle:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
legendTitle:SetText(L["On the map"]);
local rows = {};

local function RowEnter(self)
	pulseKey = self.key;
end

local function RowLeave()
	pulseKey = nil;
end

local function Row(i)
	local r = rows[i];
	if not r then
		r = CreateFrame("Frame", nil, legend);
		r:SetWidth(LEGEND_W - 24);
		r:SetHeight(ROW_H - 4);
		r:SetPoint("TOPLEFT", legend, "TOPLEFT", 12, -36 - (i - 1) * ROW_H);
		r:EnableMouse(true);
		r.icon = r:CreateTexture(nil, "ARTWORK");
		r.icon:SetWidth(30);
		r.icon:SetHeight(30);
		r.icon:SetPoint("LEFT", r, "LEFT", 0, 0);
		r.name = r:CreateFontString(nil, "OVERLAY");
		Font(r.name, 14, GameFontHighlight);
		r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 38, -2);
		r.name:SetWidth(LEGEND_W - 70);
		r.name:SetJustifyH("LEFT");
		r.detail = r:CreateFontString(nil, "OVERLAY");
		Font(r.detail, 11, GameFontHighlightSmall);
		r.detail:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2);
		r.detail:SetTextColor(0.65, 0.65, 0.65);
		r:SetScript("OnEnter", RowEnter);
		r:SetScript("OnLeave", RowLeave);
		rows[i] = r;
	end
	return r;
end

local function RefreshLegend()
	local n = 0;
	for _, e in ipairs(entries) do
		if e.legend and n < LEGEND_ROWS then
			n = n + 1;
			local r = Row(n);
			r.key = e.key;
			-- A badge's art is the middle half of its texture; a disc keeps its whole.
			r.icon:SetTexture(e.icon);
			if e.size >= 50 then
				r.icon:SetTexCoord(0.22, 0.78, 0.22, 0.78);
			else
				r.icon:SetTexCoord(0, 1, 0, 1);
			end
			r.name:SetText(e.title or "");
			r.detail:SetText(e.detail or "");
			r:SetAlpha(e.inView and 1 or 0.5);
			r:Show();
		end
	end
	for i = n + 1, table.getn(rows) do
		rows[i]:Hide();
	end
	legend:SetHeight(48 + math.max(1, n) * ROW_H);
end

-- The tab on the right edge opens and closes the legend; it is closed whenever the map opens.
local tab = CreateFrame("Button", nil, deco);
tab:SetWidth(26);
tab:SetHeight(72);
tab:SetPoint("TOPRIGHT", deco, "TOPRIGHT", -12, -20);
tab:SetBackdrop({ bgFile = BG, edgeFile = BORDER, edgeSize = 16, tile = true, insets = { left = 4, right = 4, top = 4, bottom = 4 } });
tab:SetBackdropBorderColor(0.6, 0.6, 0.6, 1);
tab:SetBackdropColor(0.09, 0.09, 0.1, 0.9);
local tabArrow = tab:CreateFontString(nil, "OVERLAY");
Font(tabArrow, 18, GameFontNormal);
tabArrow:SetPoint("CENTER", tab, "CENTER", 0, 0);
tabArrow:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
Rest(legend, "TOPRIGHT", tab, "TOPLEFT", -6, 0);

local legendOpen = false;
local legendSince;

local function SetLegend(open)
	legendOpen = open;
	legendSince = GetTime();
	tabArrow:SetText(open and ">" or "<");
	if open then
		RefreshLegend();
		SlideIn(legend, 0, 24, 0);
		legend:Show();
	end
end

tab:SetScript("OnClick", function()
	SetLegend(not legendOpen);
end);
tab:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT");
	GameTooltip:SetText(L["On the map"], GOLD[1], GOLD[2], GOLD[3]);
	GameTooltip:Show();
end);
tab:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

-- ─── Opening, closing, the beat ──────────────────────────────────────────────────────────────────

local openedAt, closingAt;
local OPEN_TIME, CLOSE_TIME, SLIDE_TIME, LEGEND_TIME = 0.25, 0.12, 0.25, 0.2;
local wait = 0;

local function Refresh()
	RefreshPoints();
	RefreshTasks();
	if legendOpen then
		RefreshLegend();
	end
end

win:SetScript("OnShow", function(self)
	self:SetAlpha(1);
	closingAt = nil;
	openedAt = GetTime();
	legendOpen = false;
	legendSince = nil;
	tabArrow:SetText("<");
	legend:Hide();
	BuildPicture();
	Layout();
	Refresh();
	-- The opening's first frame: everything waits to come in.
	body:SetAlpha(0);
	title:SetAlpha(0);
	tasks:SetAlpha(0);
	tab:SetAlpha(0);
end);

win:SetScript("OnHide", function()
	openedAt, closingAt, pulseKey = nil, nil, nil;
	-- a tooltip of a point or of the tab goes with the map
	local owner = GameTooltip.GetOwner and GameTooltip:GetOwner();
	if owner and (owner == tab or owner.rimName) then
		GameTooltip:Hide();
	end
end);

win:SetScript("OnUpdate", function(self, elapsed)
	local now = GetTime();
	if openedAt then
		-- The map fades in and settles from 96 %, then the title drops in, the tasks rise and the
		-- legend's tab shows, each a little after the last.
		local t = now - openedAt;
		local k = Ease(t / OPEN_TIME);
		body:SetAlpha(k);
		body:SetScale(0.96 + 0.04 * k);
		SlideIn(title, Ease((t - 0.1) / SLIDE_TIME), 0, 16);
		SlideIn(tasks, Ease((t - 0.2) / SLIDE_TIME), 0, -20);
		tab:SetAlpha(Ease((t - 0.3) / SLIDE_TIME));
		if t > 0.3 + SLIDE_TIME then
			openedAt = nil;
		end
	end
	if closingAt then
		local a = 1 - (now - closingAt) / CLOSE_TIME;
		if a <= 0 then
			self:Hide();
			self:SetAlpha(1);
			return;
		end
		self:SetAlpha(a);
	end
	if legendSince then
		local k = Ease((now - legendSince) / LEGEND_TIME);
		SlideIn(legend, legendOpen and k or 1 - k, 24, 0);
		if k >= 1 then
			legendSince = nil;
			if not legendOpen then
				legend:Hide();
			end
		end
	end
	-- The point a legend row is hovered over pulses.
	for _, p in ipairs(points) do
		if p:IsShown() then
			p:SetAlpha(pulseKey and p.key == pulseKey and (0.55 + 0.45 * math.sin(now * 8)) or 1);
		end
	end
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.1;
	Refresh();
end);

-- The arena moved on (a passage) or the zone changed while the map is open.
AZS.On("AZSZONE", function()
	if win:IsShown() then
		BuildPicture();
		Layout();
		Refresh();
	end
end);

-- ─── Opening it: M and the pad's Back ────────────────────────────────────────────────────────────

-- A run or the hub is on (AZS_ZONE stays set after one, so its zone key tells).
local function InRun()
	return AZS_ZONE and AZS_ZONE.zone and AZS_ZONE.zone ~= "";
end

function AZS_ToggleRunMap()
	if win:IsShown() and not closingAt then
		closingAt = GetTime();
	else
		closingAt = nil;
		win:SetAlpha(1);
		win:Show();
	end
end

-- In a run the run map stands in for the world map wherever the game would show it: M (the
-- TOGGLEWORLDMAP binding, whose body is ToggleFrame(WorldMapFrame) in 3.3.5a's Bindings.xml, on
-- whatever key it lies) and the minimap's world map button both come to ShowUIPanel(WorldMapFrame),
-- and the stock map never shows, so ToggleFrame finds it closed each time and the press toggles ours.
local stockShowUIPanel = ShowUIPanel;
function ShowUIPanel(frame, ...)
	if frame and frame == WorldMapFrame and InRun() then
		AZS_ToggleRunMap();
		return;
	end
	return stockShowUIPanel(frame, ...);
end

-- A player who took M off the world map still opens the run map with M while M is free: an
-- override binding (as Run.lua's kart keys) to this button, dropped outside a run.
local toggle = CreateFrame("Button", "AZSRunMapToggle", UIParent);
toggle:SetScript("OnClick", function()
	AZS_ToggleRunMap();
end);

local keys = CreateFrame("Frame");
local function BindKeys()
	ClearOverrideBindings(keys);
	local action = GetBindingAction("M");
	if InRun() and (not action or action == "") then
		SetOverrideBindingClick(keys, false, "M", "AZSRunMapToggle");
	end
end

-- The override table raises no UPDATE_BINDINGS, so binding again on it cannot loop.
keys:RegisterEvent("PLAYER_ENTERING_WORLD");
keys:RegisterEvent("UPDATE_BINDINGS");
keys:SetScript("OnEvent", BindKeys);
AZS.On("AZSZONE", BindKeys);
