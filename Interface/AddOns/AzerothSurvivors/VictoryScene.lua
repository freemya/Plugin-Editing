-- The victory scene: a run won ends with its heroes lined up on their mounts at the arena's centre
-- and the camera flying over them, before the end screen's numbers.
--
-- The server sets the scene (survivors-server game/victory.rs): it takes the enemies off the
-- field, teleports every hero into a shallow arc facing one way and mounts them, then tells every
-- client with AZSVICTORY lines, before AZSENDHEROES and AZSEND:
--   n=<heroes>;o=<facing>;c=<x>,<y>,<z>;h=<guid>,<x>,<y>,<z>/<guid>,<x>,<y>,<z>...
-- at most four heroes a line (WoW world yards, `o` WoW's orientation in radians); the set is whole
-- once it holds `n` heroes. Every client plays the same scene from it.
--
-- The scene, ~5 s plus a beat on the last shot (FLIGHT, HOLD):
-- - the HUD fades out, a letterbox comes in;
-- - the camera (benilla's AZS_CameraFlight, engine/benilla/crates/benilla-app/src/
--   survivors_flight.rs) starts close on the own hero, pulls back past them, runs to one end of
--   the line low along it, sweeps across its front to the other end and lands on a wide shot;
-- - the own hero's mount rears early, the others' as the camera sweeps by (AZS_MountFlourish);
-- - the zone's name and VICTORY come up over the wide shot;
-- - Esc, Space, Enter or a click skips to the last shot, a second one ends it.
-- Then the end screen opens (AZS_UpdateEnd) over the last shot, which holds until the run leaves
-- its victory (Keep fighting, Try again), when the follow camera has the view again.
--
-- When the final boss's fall ends the run and the boss has last words (its `death`), the server
-- first sends AZSBOSSFALL g=<guid>;at=<x>,<y>,<z>;o=<facing>: the scene opens on its body for
-- FALL seconds (its death and its voice line), the camera between it and the heroes, then pans
-- (PAN) to the own hero and the flight goes on as above. The body stays meanwhile (the server
-- keeps it past the corpse sweep).
--
-- The victory emote is not played (the heroes are mounted); only its music, if it has a track.
-- Without the engine call or the line (an older client or server) the end screen opens at once, as
-- before, and a defeat always keeps the emote line-up.

AZS_VICTORY = { played = false };
local V = AZS_VICTORY;
local L = AZS_L;

-- The timeline, seconds. `TUNE`
local FLIGHT = 5.0;
local HOLD = 1.0;
-- The own hero's mount rears this soon; the others' as the sweep passes, one after another.
-- (the own one not at once: the mount's model may still be loading)
local OWN_REAR_AT, SWEEP_REAR_AT, REAR_STEP = 1.0, 2.9, 0.14;
local BANNER_AT = 3.8;
-- A skip lands on the last shot with this much of the hold left.
local SKIP_HOLD = 0.7;
-- The height the camera looks at on a mounted hero, yards over the ground. `TUNE`
local RIDER = 2.3;
-- The fall: seconds on the boss's body, the pan from it to the heroes, the height looked at on
-- it, and the longest the shot holds waiting for the heroes' set. `TUNE`
local FALL, PAN, BODY, FALL_WAIT = 4.5, 1.6, 1.6, 12.0;

-- The set as it comes in, the last whole one (for /azsvictory), and the scene playing.
local set, last;
local scene;
-- The fall's shot: its last key (where the pan starts), and the set that came meanwhile.
local fallFrom, pending;

local function Parse(msg)
	local n, o, cx, cy, cz, list = string.match(msg,
		"^n=(%d+);o=([-%d%.]+);c=([-%d%.]+),([-%d%.]+),([-%d%.]+);h=(.*)$");
	if not n then
		return;
	end
	n = tonumber(n);
	if not set or set.whole or set.n ~= n then
		set = { n = n, o = tonumber(o), c = { tonumber(cx), tonumber(cy), tonumber(cz) }, heroes = {} };
	end
	for entry in string.gmatch(list, "[^/]+") do
		local guid, x, y, z = string.match(entry, "^(0x%x+),([-%d%.]+),([-%d%.]+),([-%d%.]+)$");
		if guid then
			table.insert(set.heroes, { guid = string.upper(guid), x = tonumber(x), y = tonumber(y), z = tonumber(z) });
		end
	end
	if table.getn(set.heroes) >= set.n then
		set.whole = true;
		last = set;
		return true;
	end
end

-- A point `f` yards ahead of `p`, `r` to the heroes' right and `u` up.
local function At(p, F, R, f, r, u)
	return p[1] + F[1] * f + R[1] * r, p[2] + F[2] * f + R[2] * r, p[3] + u;
end

-- The flight's keys over the set `s`, the own hero `own` (a hero of it): AZS_CameraFlight's flat
-- list, `t, eye, target` per key.
local function Keys(s, own, from)
	local F = { math.cos(s.o), math.sin(s.o) };
	local R = { math.sin(s.o), -math.cos(s.o) };
	local C = s.c;
	local P = { own.x, own.y, own.z };
	-- how far the line runs to either side of the centre
	local half = 2;
	for _, h in ipairs(s.heroes) do
		local side = math.abs((h.x - C[1]) * R[1] + (h.y - C[2]) * R[2]);
		half = math.max(half, side);
	end
	local keys = {};
	-- after the fall's shot every key comes a pan later, the pan from its last key
	local shift = from and PAN or 0;
	local function Key(t, ex, ey, ez, tx, ty, tz)
		for _, v in ipairs({ t + shift, ex, ey, ez, tx, ty, tz }) do
			table.insert(keys, v);
		end
	end
	if from then
		for _, v in ipairs(from) do
			table.insert(keys, v);
		end
		keys[1] = 0;
	end
	-- close on the own hero, a little to their right
	local ex, ey, ez = At(P, F, R, 4.2, 1.6, RIDER + 0.2);
	local tx, ty, tz = At(P, F, R, 0, 0, RIDER);
	Key(0, ex, ey, ez, tx, ty, tz);
	-- pulled back past them to their left, a little higher
	ex, ey, ez = At(P, F, R, 7, -3.5, RIDER + 1);
	tx, ty, tz = At(P, F, R, 0, 0, RIDER - 0.2);
	Key(1.3, ex, ey, ez, tx, ty, tz);
	-- at the line's left end, low, looking along it
	ex, ey, ez = At(C, F, R, 5, -(half + 6), RIDER + 0.6);
	tx, ty, tz = At(C, F, R, 0, half * 0.5, RIDER - 0.3);
	Key(2.5, ex, ey, ez, tx, ty, tz);
	-- swept across its front to the right end, rising
	ex, ey, ez = At(C, F, R, 9, half + 6, RIDER + 3);
	tx, ty, tz = At(C, F, R, 0, -half * 0.3, RIDER - 0.3);
	Key(3.8, ex, ey, ez, tx, ty, tz);
	-- the wide shot, in front and above, the whole line in it
	ex, ey, ez = At(C, F, R, 15 + half * 1.2, 0, 6 + half * 0.3);
	tx, ty, tz = At(C, F, R, -1.5, 0, RIDER - 0.2);
	Key(FLIGHT, ex, ey, ez, tx, ty, tz);
	return keys;
end

-- The overlay: it takes the mouse and the keys meanwhile, holds the letterbox and the banner.
local fontFile = GameFontNormalHuge:GetFont();
local overlay = CreateFrame("Frame", "AZSVictoryScene", nil);
overlay:SetAllPoints(UIParent);
overlay:SetFrameStrata("FULLSCREEN_DIALOG");
overlay:EnableMouse(true);
overlay:EnableKeyboard(true);
overlay:Hide();

local bars = {};
for i, side in ipairs({ "TOP", "BOTTOM" }) do
	local bar = overlay:CreateTexture(nil, "BACKGROUND");
	bar:SetTexture(0, 0, 0, 1);
	bar:SetPoint(side .. "LEFT", overlay, side .. "LEFT", 0, 0);
	bar:SetPoint(side .. "RIGHT", overlay, side .. "RIGHT", 0, 0);
	bar:SetHeight(1);
	bars[i] = bar;
end

local zoneText = overlay:CreateFontString(nil, "OVERLAY");
zoneText:SetFont(fontFile, 22, "OUTLINE");
zoneText:SetTextColor(0.95, 0.9, 0.75);
zoneText:SetPoint("CENTER", overlay, "CENTER", 0, 150);
local title = overlay:CreateFontString(nil, "OVERLAY");
title:SetFont(fontFile, 64, "THICKOUTLINE");
title:SetTextColor(1, 0.82, 0.2);
title:SetPoint("TOP", zoneText, "BOTTOM", 0, -6);
local hint = overlay:CreateFontString(nil, "OVERLAY");
hint:SetFont(fontFile, 12, "OUTLINE");
hint:SetTextColor(0.75, 0.75, 0.75);
hint:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -24, 18);

local function Clamp(u)
	return math.max(0, math.min(1, u));
end

local function OutCubic(u)
	return 1 - (1 - u) ^ 3;
end

-- The own victory emote's music, once, as the end screen would have played it.
local function PlayEmoteMusic()
	local me = UnitGUID("player");
	for _, h in ipairs(AZS_END_HEROES or {}) do
		if me and string.upper(h.guid or "") == string.upper(me) then
			local e = AZS_EMOTES and AZS_EMOTES.Get and AZS_EMOTES.Get(h.key);
			if e and e.music then
				if AZS_EMOTES.StopMusic then
					AZS_EMOTES.StopMusic();
				end
				PlaySoundFile(e.music);
			end
			return;
		end
	end
end

-- Declared ahead: the overlay's script and the skip start the heroes' part and let go.
local StartHeroes, Release;

-- The scene is over: the HUD back, the end screen up, the last shot held under it.
local function Finish()
	if not scene then
		return;
	end
	scene = nil;
	overlay:Hide();
	UIParent:SetAlpha(1);
	if AZS_UpdateEnd then
		AZS_UpdateEnd();
	end
end

local function Skip()
	if not scene then
		return;
	end
	-- on the fall's shot a skip goes on to the heroes once their set is in
	if scene.fall then
		if pending then
			local p = pending;
			pending = nil;
			StartHeroes(p, fallFrom);
		end
		return;
	end
	if scene.t >= FLIGHT then
		Finish();
		return;
	end
	if AZS_CameraFlightSkip then
		AZS_CameraFlightSkip();
	end
	scene.t = math.max(scene.t, FLIGHT + HOLD - SKIP_HOLD);
	-- every rear still owed is dropped; the banner is up at once
	scene.rears = {};
	scene.bannerFrom = scene.t - 0.6;
end

overlay:SetScript("OnMouseDown", Skip);
overlay:SetScript("OnKeyDown", function(self, key)
	if key == "ESCAPE" or key == "SPACE" or key == "ENTER" then
		Skip();
	end
end);

overlay:SetScript("OnUpdate", function(self, elapsed)
	local s = scene;
	if not s then
		return;
	end
	s.t = s.t + elapsed;
	local t = s.t;
	-- the HUD out, the letterbox in (in already when the heroes' part follows the fall's shot)
	local shown = s.fromFall and 1 or t;
	UIParent:SetAlpha(1 - Clamp(shown / 0.4));
	local bar = (GetScreenHeight() or 768) * 0.1 * OutCubic(Clamp(shown / 0.6));
	for _, b in ipairs(bars) do
		b:SetHeight(math.max(1, bar));
	end
	-- the fall's shot holds on the body, then the heroes' part pans on from it
	if s.fall then
		if t >= FALL and pending then
			local p = pending;
			pending = nil;
			StartHeroes(p, fallFrom);
		elseif t >= FALL + FALL_WAIT then
			Release();
		end
		return;
	end
	if not s.music and t > 0.15 then
		s.music = true;
		PlayEmoteMusic();
	end
	while s.rears[1] and s.rears[1].at <= t do
		local r = table.remove(s.rears, 1);
		if AZS_MountFlourish then
			AZS_MountFlourish(r.guid);
		end
	end
	-- the zone and the title drop in over the wide shot
	local u = Clamp((t - (s.bannerFrom or BANNER_AT)) / 0.6);
	zoneText:SetAlpha(u);
	title:SetAlpha(u);
	title:SetTextHeight(64 * (1 + 0.35 * (1 - OutCubic(u))));
	hint:SetAlpha(t < FLIGHT and 1 - Clamp((t - 2.2) / 0.8) or 0);
	if t >= FLIGHT + HOLD then
		Finish();
	end
end);

-- Play the heroes' part of the scene for the whole set `s`, after the fall's shot when `from` (its
-- last key) is given; whether it plays.
StartHeroes = function(s, from)
	if not AZS_CameraFlight then
		return false;
	end
	local me = string.upper(UnitGUID("player") or "");
	local own;
	for _, h in ipairs(s.heroes) do
		if h.guid == me then
			own = h;
		end
	end
	-- a hero who left meanwhile watches the line's middle
	own = own or s.heroes[math.floor((table.getn(s.heroes) + 1) / 2)];
	if not own or not AZS_CameraFlight(Keys(s, own, from)) then
		return false;
	end
	-- The heroes stand on foot in the scene (the server no longer mounts them): no mount rears.
	-- After the fall's shot the timeline starts a pan early, so its marks fall where they did.
	scene = { t = from and -PAN or 0, rears = {}, fromFall = from ~= nil };
	V.played = true;
	local zone = AZS_ZoneTitle and AZS_ZoneTitle() or "";
	zoneText:SetText(zone);
	title:SetText(L["VICTORY"]);
	hint:SetText(L["Esc or click: skip"]);
	zoneText:SetAlpha(0);
	title:SetAlpha(0);
	overlay:Show();
	return true;
end

local function Start(s)
	return StartHeroes(s, nil);
end

-- The fall's shot on the boss's body at `at`, the heroes off towards `o`: the camera between them,
-- low, drifting round it while it falls and speaks; whether it plays.
local function StartFall(at, o)
	if not AZS_CameraFlight then
		return false;
	end
	local F = { math.cos(o), math.sin(o) };
	local R = { math.sin(o), -math.cos(o) };
	local keys = {};
	local function Key(t, f, r, u, lookUp)
		local ex, ey, ez = At(at, F, R, f, r, u);
		local tx, ty, tz = At(at, F, R, 0, 0, lookUp);
		for _, v in ipairs({ t, ex, ey, ez, tx, ty, tz }) do
			table.insert(keys, v);
		end
		return { t, ex, ey, ez, tx, ty, tz };
	end
	Key(0, 7.5, 2.5, 3.2, BODY + 0.6);
	Key(FALL * 0.55, 6.5, 0.5, 2.6, BODY);
	fallFrom = Key(FALL, 6.0, -1.8, 2.3, BODY - 0.3);
	if not AZS_CameraFlight(keys) then
		return false;
	end
	scene = { t = 0, rears = {}, fall = true };
	pending = nil;
	zoneText:SetAlpha(0);
	title:SetAlpha(0);
	hint:SetText(L["Esc or click: skip"]);
	hint:SetAlpha(0);
	overlay:Show();
	return true;
end

-- Whether the scene holds the end screen back.
function V.Holding()
	return scene ~= nil;
end

-- The camera back to the hero: the run left its victory, or the world was left.
Release = function()
	if scene then
		Finish();
	end
	V.played = false;
	set = nil;
	pending = nil;
	UIParent:SetAlpha(1);
	if AZS_CameraFlightStop then
		AZS_CameraFlightStop();
	end
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	Release();
end);

AZS.On("AZSBOSSFALL", function(msg)
	local fields = AZS_Fields(msg);
	local x, y, z = string.match(fields.at or "", "^([-%d%.]+),([-%d%.]+),([-%d%.]+)$");
	local o = tonumber(fields.o);
	if x and o and not scene then
		StartFall({ tonumber(x), tonumber(y), tonumber(z) }, o);
	end
end);

AZS.On("AZSVICTORY", function(msg)
	if Parse(msg) then
		if scene and scene.fall then
			-- the heroes' part waits for the fall's shot, then pans on from it
			if scene.t >= FALL then
				StartHeroes(set, fallFrom);
			else
				pending = set;
			end
		else
			Start(set);
		end
	end
end);

-- The last shot holds under the end screen until the run moves on.
events:SetScript("OnUpdate", function()
	if V.played and not scene and AZS_RUN and AZS_RUN.ph ~= "victory" then
		Release();
	end
end);

-- /azsvictory: the last victory scene again, from where it was set (3.3.5a's Lua knows no world
-- position of its own to set a new one), to look at it; the server is not asked.
SLASH_AZSVICTORY1 = "/azsvictory";
SlashCmdList["AZSVICTORY"] = function()
	if last and not scene then
		Start(last);
	end
end
