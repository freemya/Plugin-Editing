-- The caches on the minimap: one pin per AZSCHESTS entry, placed from its map coordinates
-- (mx, my) against GetPlayerMapPosition and the zone map's size in yards (AZSZONE mw, mh).
-- A cache beyond the minimap's reach is not shown: the rim is the guardians' arrows' alone
-- (Lairs.lua).

AZS_CHESTS = {};
local L = AZS_L;

-- The minimap's diameter in yards at each zoom, outdoors and indoors (3.3.5a's own scales).
local OUTDOOR_YARDS = { [0] = 466.6667, 400, 333.3333, 266.6667, 200, 133.3333 };
local INDOOR_YARDS = { [0] = 300, 240, 180, 120, 80, 50 };

local CACHE_ICON = "Interface\\Icons\\INV_Box_02";
local BOSS_ICON = "Interface\\Icons\\INV_Misc_Ornatebox";
local CURSED_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras";
local RIM_TEXTURE = "Interface\\Buttons\\WHITE8X8";
-- With AzerothSurvivorsUI a pin is our own sign in the role icons' stone ring (tools/art/minimap-icons.py)
-- by AZSCHESTS' kind, 4 px larger for the ring; without it the stock icon on a coloured disc.
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local MENU = "Interface\\AddOns\\AzerothSurvivors\\Menu\\";
local OWN_ICONS = HAS_AZERITE and { [0] = MENU .. "minimap-cache", MENU .. "minimap-boss-chest", MENU .. "minimap-cursed-chest" };
local PIN_SIZE = OWN_ICONS and 22 or 18;
-- The rim's width around the round icon, in pixels.
local RIM = 2;

local pins = {};

-- A round pin: the icon cut to a circle (SetPortraitToTexture takes the texture's global name)
-- on a slightly larger disc, gold for the boss chest, purple for the cursed chest and dark for a
-- cache.
local function Pin(i)
	local pin = pins[i];
	if not pin then
		pin = CreateFrame("Frame", nil, Minimap);
		pin:SetWidth(PIN_SIZE);
		pin:SetHeight(PIN_SIZE);
		pin:SetFrameLevel(Minimap:GetFrameLevel() + 5);
		local name = "AZSChestPin" .. i;
		pin.icon = pin:CreateTexture(name .. "Icon", "ARTWORK");
		if OWN_ICONS then
			pin.icon:SetAllPoints(pin);
		else
			pin.rim = pin:CreateTexture(name .. "Rim", "BORDER");
			pin.rim:SetAllPoints(pin);
			SetPortraitToTexture(name .. "Rim", RIM_TEXTURE);
			pin.icon:SetPoint("TOPLEFT", pin, "TOPLEFT", RIM, -RIM);
			pin.icon:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", -RIM, RIM);
		end
		pin.iconName = name .. "Icon";
		pins[i] = pin;
	end
	return pin;
end

-- `kind`: AZSCHESTS' seventh field, 0 a cache, 1 the boss chest, 2 the cursed chest.
local function SetPinKind(pin, kind)
	if pin.kind == kind then
		return;
	end
	pin.kind = kind;
	if OWN_ICONS then
		pin.icon:SetTexture(OWN_ICONS[kind] or OWN_ICONS[0]);
	elseif kind == 1 then
		SetPortraitToTexture(pin.iconName, BOSS_ICON);
		pin.rim:SetVertexColor(1, 0.82, 0.2);
	elseif kind == 2 then
		SetPortraitToTexture(pin.iconName, CURSED_ICON);
		pin.rim:SetVertexColor(0.62, 0.25, 0.95);
	else
		SetPortraitToTexture(pin.iconName, CACHE_ICON);
		pin.rim:SetVertexColor(0.1, 0.08, 0.05);
	end
end

-- Inside a building the minimap keeps its own zoom and scale, and SetZoom writes the CVar of the
-- mode it is in, so the two CVars tell the mode only once they differ (both start at 3). The
-- mode is therefore found by moving the zoom to a level neither CVar holds and putting it back,
-- on each MINIMAP_UPDATE_ZOOM (the client raises it when the hero walks in or out), not per pin.
local inside;
local probing;

local function MinimapInside()
	if inside == nil then
		local zoom = Minimap:GetZoom();
		local outdoor, indoor = tonumber(GetCVar("minimapZoom")), tonumber(GetCVar("minimapInsideZoom"));
		local level = 0;
		while level == zoom or level == outdoor or level == indoor do
			level = level + 1;
		end
		probing = true;
		Minimap:SetZoom(level);
		inside = tonumber(GetCVar("minimapInsideZoom")) == level;
		Minimap:SetZoom(zoom);
		probing = false;
	end
	return inside;
end

local modeWatch = CreateFrame("Frame");
modeWatch:RegisterEvent("MINIMAP_UPDATE_ZOOM");
modeWatch:RegisterEvent("PLAYER_ENTERING_WORLD");
modeWatch:SetScript("OnEvent", function()
	if not probing then
		inside = nil;
	end
end);

local function MinimapYards()
	local zoom = Minimap:GetZoom();
	return (MinimapInside() and INDOOR_YARDS or OUTDOOR_YARDS)[zoom] or OUTDOOR_YARDS[0];
end

-- The map SetMapToCurrentZone last set. Setting it fires WORLD_MAP_UPDATE through every map
-- addon at once, so it runs only when the map moved off the zone (the World Map was browsed, or
-- a new run is in another zone), not for every pin of every frame.
local zoneMap;

local function PlayerMapPosition()
	if WorldMapFrame and WorldMapFrame:IsShown() then
		return GetPlayerMapPosition("player");
	end
	local px, py = GetPlayerMapPosition("player");
	if GetCurrentMapAreaID() ~= zoneMap or (px == 0 and py == 0) then
		SetMapToCurrentZone();
		zoneMap = GetCurrentMapAreaID();
		px, py = GetPlayerMapPosition("player");
	end
	return px, py;
end

-- Where the zone map point (mx, my) sits on the minimap: its offset from the minimap's centre
-- in pixels (x east, y north, turned with a rotating minimap) and the minimap's radius; nil
-- outside a run or before the hero has a map position.
-- `view`: the minimap's state for one pass over many points (`MinimapView`), so a pass reads the
-- minimap's width once: a pin moved by the pass before would make every read lay the UI out anew.
function AZS_MinimapOffset(mx, my, view)
	mx, my = tonumber(mx), tonumber(my);
	view = view or AZS_MinimapView();
	if not (mx and my and view) then
		return nil;
	end
	-- East is +x, south is +my and screen-down.
	local x = (mx - view.px) * view.mw * view.perYard;
	local y = -(my - view.py) * view.mh * view.perYard;
	return x * view.cos - y * view.sin, x * view.sin + y * view.cos, view.radius;
end

-- The hero's map position and the minimap's scale and turn; nil outside a run or before the hero
-- has a map position.
function AZS_MinimapView()
	local px, py = PlayerMapPosition();
	local mw, mh = tonumber(AZS_ZONE.mw), tonumber(AZS_ZONE.mh);
	if not (mw and mh and px and (px ~= 0 or py ~= 0)) then
		return nil;
	end
	local width = Minimap:GetWidth();
	local facing = GetCVar("rotateMinimap") == "1" and GetPlayerFacing and GetPlayerFacing() or 0;
	return {
		px = px, py = py, mw = mw, mh = mh,
		perYard = width / MinimapYards(),
		cos = math.cos(facing), sin = math.sin(facing),
		radius = width / 2,
	};
end

function AZS_UpdateChestPins()
	local view = AZS_MinimapView();
	for i, chest in ipairs(AZS_CHESTS) do
		local pin = Pin(i);
		local x, y, radius = AZS_MinimapOffset(chest.mx, chest.my, view);
		if x and math.sqrt(x * x + y * y) <= radius - PIN_SIZE / 2 then
			SetPinKind(pin, tonumber(chest.boss) or 0);
			pin:ClearAllPoints();
			pin:SetPoint("CENTER", Minimap, "CENTER", x, y);
			pin:Show();
		else
			pin:Hide();
		end
	end
	for i = #AZS_CHESTS + 1, #pins do
		pins[i]:Hide();
	end
end

-- A cache's price pops up over the cache itself once the hero stands right by it: a dark pill
-- with a gold coin and the price, bobbing gently, the number white when the gold is there and
-- red when not; the boss chest's says free. The client projects the cache's world point
-- (AZS_WorldToScreen, a Survivors extension) and calls AZS_OnWorldProjected after its camera,
-- so the tags paint without lag.
-- The tag opens within SHOW_RANGE yards and closes past HIDE_RANGE, so it does not flicker on
-- the edge.
local SHOW_RANGE = 7;
local HIDE_RANGE = 9;
-- Yards above the cache's point, and the bob's height in pixels and speed.
local TAG_LIFT = 2.4;
local BOB = 3;
local BOB_SPEED = 2.4;
-- The pop's length and its rise in pixels, and the close's length.
local POP_TIME = 0.32;
local POP_RISE = 14;
local CLOSE_TIME = 0.14;
-- The group loot's greed coin: round in its own alpha, so it needs no portrait mask.
local COIN_ICON = "Interface\\Buttons\\UI-GroupLoot-Coin-Up";
local TAG_FONT = "Fonts\\FRIZQT__.TTF";

local tagLayer = CreateFrame("Frame", nil, UIParent);
tagLayer:SetAllPoints(UIParent);
tagLayer:SetFrameStrata("BACKGROUND");
-- The tag frames, a pool, and each cache's tag and state by its id: open, and since when.
local pool = {};
local tagCount = 0;
local states = {};

local function NewTag()
	tagCount = tagCount + 1;
	local tag = CreateFrame("Frame", nil, tagLayer);
	tag:SetHeight(34);
	tag:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12, tile = true, tileSize = 16,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	});
	tag:SetBackdropColor(0.04, 0.03, 0.02, 0.85);
	tag:SetBackdropBorderColor(1, 0.78, 0.25, 0.9);
	local name = "AZSChestTag" .. tagCount;
	-- A gold ring round a dark disc inside the pill's left end, and the coin on it.
	tag.rim = tag:CreateTexture(name .. "Rim", "BORDER");
	tag.rim:SetWidth(26);
	tag.rim:SetHeight(26);
	tag.rim:SetPoint("CENTER", tag, "LEFT", 17, 0);
	SetPortraitToTexture(name .. "Rim", RIM_TEXTURE);
	tag.rim:SetVertexColor(1, 0.8, 0.28);
	tag.disc = tag:CreateTexture(name .. "Disc", "ARTWORK");
	tag.disc:SetWidth(22);
	tag.disc:SetHeight(22);
	tag.disc:SetPoint("CENTER", tag.rim, "CENTER", 0, 0);
	SetPortraitToTexture(name .. "Disc", RIM_TEXTURE);
	tag.disc:SetVertexColor(0.08, 0.06, 0.03);
	tag.icon = tag:CreateTexture(nil, "OVERLAY");
	tag.icon:SetWidth(22);
	tag.icon:SetHeight(22);
	tag.icon:SetPoint("CENTER", tag.rim, "CENTER", 0, 0);
	tag.icon:SetTexture(COIN_ICON);
	tag.text = tag:CreateFontString(nil, "OVERLAY");
	tag.text:SetFont(TAG_FONT, 17, "OUTLINE");
	tag.text:SetShadowColor(0, 0, 0, 1);
	tag.text:SetShadowOffset(1, -1);
	tag.text:SetPoint("LEFT", tag.rim, "RIGHT", 5, 0);
	tag.phase = tagCount * 1.7;
	return tag;
end

local function Release(id)
	local state = states[id];
	if state and state.tag then
		state.tag:Hide();
		table.insert(pool, state.tag);
	end
	states[id] = nil;
end

-- The pop: an ease-out that overshoots a little and settles, from 0 to 1.
local function BackOut(p)
	local c = 1.70158;
	local q = p - 1;
	return 1 + (c + 1) * q * q * q + c * q * q;
end

-- The scale, alpha and rise of a tag `since` seconds after it opened or closed, or nil once
-- a close has run out.
local function Pose(open, since)
	if open then
		local p = math.min(since / POP_TIME, 1);
		return math.max(BackOut(p), 0.05), math.min(since / (POP_TIME * 0.5), 1), POP_RISE * (BackOut(p) - 1);
	end
	local p = since / CLOSE_TIME;
	if p >= 1 then
		return nil;
	end
	return 1 - 0.4 * p, 1 - p, 0;
end

-- The hero's feet in world yards for the tags: the client's own place (AZS_UnitWorldPosition, a
-- Survivors extension; nothing on its very first call), else the server's px, py. Not the world
-- map's position: where a zone's map row is not its map_bounds (Torghast's is a copy of Icecrown
-- Citadel's), it put the hero far from every cache, and no tag opened there.
local function HeroAt()
	if AZS_UnitWorldPosition then
		local x, y = AZS_UnitWorldPosition("player");
		if tonumber(x) and tonumber(y) then
			return tonumber(x), tonumber(y);
		end
	end
	return tonumber(AZS_RUN and AZS_RUN.px), tonumber(AZS_RUN and AZS_RUN.py);
end

function AZS_OnWorldProjected()
	local playing = AZS_RUN and AZS_RUN.ph == "playing" and AZS_WorldToScreen;
	local hx, hy = HeroAt();
	local cost, gold = tonumber(AZS_RUN and AZS_RUN.cache) or 0, tonumber(AZS_RUN and AZS_RUN.gold) or 0;
	local now = GetTime();
	local seen = {};
	for _, chest in ipairs(playing and AZS_CHESTS or {}) do
		local id = chest.id;
		local x, y, z = tonumber(chest.x), tonumber(chest.y), tonumber(chest.z);
		if id and x and y and z and hx and hy then
			seen[id] = true;
			local yards = math.sqrt((x - hx) ^ 2 + (y - hy) ^ 2);
			local state = states[id];
			local wasOpen = state and state.open;
			local open = yards <= SHOW_RANGE or (wasOpen and yards <= HIDE_RANGE);
			if open and not wasOpen then
				state = state or {};
				state.open, state.at = true, now;
				states[id] = state;
			elseif state and wasOpen and not open then
				state.open, state.at = false, now;
			end
			local scale, alpha, rise;
			if state then
				scale, alpha, rise = Pose(state.open, now - state.at);
				if not scale then
					Release(id);
				end
			end
			local sx, sy;
			if scale then
				sx, sy = AZS_WorldToScreen(x, y, z + TAG_LIFT);
			end
			if sx then
				local tag = state.tag;
				if not tag then
					tag = table.remove(pool) or NewTag();
					state.tag = tag;
				end
				if chest.boss == 1 then
					tag.text:SetText(L["BOSS LOOT"]);
					tag.text:SetTextColor(1, 0.85, 0.2);
				elseif chest.boss == 2 then
					tag.text:SetText(L["CURSED"]);
					tag.text:SetTextColor(0.75, 0.45, 1);
				else
					tag.text:SetText(cost);
					if gold >= cost then
						tag.text:SetTextColor(1, 1, 1);
					else
						tag.text:SetTextColor(1, 0.25, 0.2);
					end
				end
				tag:SetWidth(tag.text:GetStringWidth() + 43);
				tag:SetScale(scale);
				tag:SetAlpha(alpha);
				local bob = math.sin(now * BOB_SPEED + tag.phase) * BOB;
				tag:ClearAllPoints();
				tag:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", sx / scale, (sy + bob + rise) / scale);
				tag:Show();
			elseif state and state.tag then
				state.tag:Hide();
			end
		end
	end
	-- A cache that was opened, or a run that ended, takes its tag with it.
	for id in pairs(states) do
		if not seen[id] then
			Release(id);
		end
	end
end

-- Without the client's projection, the price is a line over the hero while a cache is near,
-- green when the gold is there, red when not.
local PRICE_RANGE = 12;
local price = UIParent:CreateFontString("AZSCachePrice", "OVERLAY", "GameFontNormalHuge");
price:SetPoint("CENTER", UIParent, "CENTER", 0, 140);
price:Hide();

local function NearestChest()
	local px, py = PlayerMapPosition();
	local mw, mh = tonumber(AZS_ZONE and AZS_ZONE.mw), tonumber(AZS_ZONE and AZS_ZONE.mh);
	if not (px and mw and mh and (px ~= 0 or py ~= 0)) then
		return nil;
	end
	local best, bestYards;
	for _, chest in ipairs(AZS_CHESTS) do
		local mx, my = tonumber(chest.mx), tonumber(chest.my);
		if mx and my then
			local yards = math.sqrt(((mx - px) * mw) ^ 2 + ((my - py) * mh) ^ 2);
			if yards <= PRICE_RANGE and (not bestYards or yards < bestYards) then
				best, bestYards = chest, yards;
			end
		end
	end
	return best;
end

local function UpdatePrice()
	local chest = not AZS_WorldToScreen and AZS_RUN and AZS_RUN.ph == "playing" and NearestChest();
	if not chest then
		price:Hide();
		return;
	end
	if chest.boss == 1 then
		price:SetText("|cffffd100" .. L["Boss Treasure: free"] .. "|r");
	elseif chest.boss == 2 then
		price:SetText("|cffbf73ff" .. L["Cursed Chest: free, but cursed"] .. "|r");
	else
		local cost, gold = tonumber(AZS_RUN.cache) or 0, tonumber(AZS_RUN.gold) or 0;
		local color = gold >= cost and "ff20ff20" or "ffff3030";
		price:SetText(string.format(L["|c%sCache: %d gold|r  |cffaaaaaa(you have %d)|r"], color, cost, gold));
	end
	price:Show();
end

-- The lid as a chest's jewelry hand comes up (SoundEntries kits by name): a plain chest for a
-- cache, Icecrown's for the boss treasure, Ahn'Qiraj's for the cursed chest. Off with the
-- interface's Chest Opening Sound box (AZS_SETTINGS.chestSound).
local OPEN_SOUNDS = {
	cache = "ChestOpen",
	boss = "IC_Citadel_Chest_Open",
	cursed = "G_ChestAhnQirajOpen",
};

function AZS_PlayChestOpen(src)
	local kit = OPEN_SOUNDS[src];
	if kit and not (AZS_Setting and not AZS_Setting("chestSound")) then
		pcall(PlaySound, kit);
	end
end

local ticker = CreateFrame("Frame");
local wait = 0;
ticker:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait > 0 then
		return;
	end
	wait = 0.1;
	AZS_UpdateChestPins();
	UpdatePrice();
end);
