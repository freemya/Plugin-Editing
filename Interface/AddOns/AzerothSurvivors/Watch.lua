-- The replay viewer's bar (survivors-server server_watch.rs). An admin's Play button on the
-- dashboard's Review page opens a recorded run in this game: its heroes are other players to the
-- client, so the camera follows one of them (benilla's AZS_SetCameraFollow, survivors_spectate.rs)
-- and this bar at the top says whom, how the replay stands and lets the admin pause it, follow
-- another hero or leave.
--
-- The server's AZSWATCH lines, once a second and when something changes:
--   st=play|pause|over|load;t=<seconds played>;of=<seconds in all>;zone=<name>;diff=<name>;n=<heroes>
--       [;ok=1|0 (over: the run came to the recorded end)][;err=<why it stopped>]
--       [;made=<game version> (another game made the replay: it plays, but may not go as it went)]
--   hero=<place>;guid=0x<16 hex>;name=<name>;class=<id>;lvl=<level>;hp=<health>;hpm=<maximum>;down=0|1;...
--   event=<kind>;t=<replay seconds>;name=<hero name>[;value=<level>]
-- A hero's guid is kept as text: AZS_SetCameraFollow takes it as UnitGUID writes it.
-- The bar's commands are AZSCMD `watch pause`, `watch play` and `watch stop`. The text is English
-- only: the viewer is a tool of the admins and moderators.
--
-- An admin watching a live co-op run unseen (survivors-server server_watch_live.rs) gets the same
-- lines from the run's host with `st=live`: `t` the run's clock, `of` 0. The bar then has no Pause and
-- no timeline; the clock runs on, the events come as they happen, and Leave is `watch stop` too.
-- AZSWATCHCOMBAT snapshots follow the roster: `spells|meter|armor|jewelry=<guid>;rows=<list>`.
--
-- Nothing here wakes in a normal run: no AZSWATCH line comes.

AZS_WATCH = { active = false };

local WIDTH, HEIGHT = 480, 168;
local TRACK_WIDTH = WIDTH - 36;
local CREAM, GREY = { 1, 234 / 255, 137 / 255 }, { 0.6, 0.6, 0.6 };
local AMBER = { 1, 0.56, 0.21 };
local WHITE8 = "Interface\\Buttons\\WHITE8X8";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local PANEL = HAS_AZERITE and {
	bgFile = WHITE8,
	edgeFile = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
};
local BACKDROP = {
	bgFile = WHITE8,
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};

local state = {
	-- the last status line, and when it came
	st = "load", t = 0, of = 0, at = 0, zone = "", diff = "", ok = nil, err = nil, made = nil,
	-- the heroes by place, each { guid, name, class, lvl, hp, hpm, down }
	heroes = {},
	-- the guid followed now
	guid = nil,
	events = {}, flags = 0,
	freeFly = false, showSelf = false, showMeter = true, showSpells = true, showGroup = true,
};

local frame = CreateFrame("Frame", "AZSWatchBar", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(HEIGHT);
frame:SetPoint("TOP", UIParent, "TOP", 0, -38);
frame:SetFrameStrata("FULLSCREEN_DIALOG");
frame:EnableMouse(true);
frame:SetBackdrop(PANEL or BACKDROP);
frame:SetBackdropColor(0.055, 0.05, 0.065, 0.97);
frame:SetBackdropBorderColor(0.76, 0.68, 0.49, 1);
frame:Hide();

local function Text(size, fallback, r, g, b, name)
	local fs = frame:CreateFontString(name, "OVERLAY");
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
	fs:SetTextColor(r, g, b);
	return fs;
end

local title = Text(16, GameFontNormalLarge, CREAM[1], CREAM[2], CREAM[3]);
title:SetPoint("TOP", frame, "TOP", 0, -14);
title:SetWidth(WIDTH - 180);
title:SetWordWrap(false);

local info = Text(11, GameFontHighlightSmall, 0.85, 0.85, 0.85);
info:SetPoint("TOP", title, "BOTTOM", 0, -2);
info:SetWidth(TRACK_WIDTH);
info:SetHeight(23);

local health = CreateFrame("StatusBar", "AZSWatchHealth", frame);
health:SetWidth(244);
health:SetHeight(13);
health:SetPoint("TOP", frame, "TOP", 0, -56);
health:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar");
health:SetMinMaxValues(0, 1);
local healthBg = health:CreateTexture(nil, "BACKGROUND");
healthBg:SetAllPoints(health);
healthBg:SetTexture(0.03, 0.03, 0.03, 0.95);
local healthText = health:CreateFontString(nil, "OVERLAY");
healthText:SetFontObject(GameFontHighlightSmall);
healthText:SetPoint("CENTER", health, "CENTER", 0, 0);

local stats = Text(11, GameFontHighlightSmall, 0.9, 0.87, 0.8, "AZSWatchStats");
stats:SetPoint("TOP", health, "BOTTOM", 0, -5);
stats:SetWidth(TRACK_WIDTH);
stats:SetHeight(14);

local clock = Text(11, GameFontNormalSmall, CREAM[1], CREAM[2], CREAM[3]);
clock:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -99);
local flags = Text(11, GameFontHighlightSmall, AMBER[1], AMBER[2], AMBER[3]);
flags:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -99);

local track = CreateFrame("StatusBar", nil, frame);
track:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -115);
track:SetSize(TRACK_WIDTH, 5);
track:SetStatusBarTexture(WHITE8);
track:SetStatusBarColor(0.68, 0.51, 0.25);
track:SetMinMaxValues(0, 1);
local trackBg = track:CreateTexture(nil, "BACKGROUND");
trackBg:SetAllPoints(track);
trackBg:SetTexture(0.2, 0.18, 0.21, 1);
local marks = {};

-- Under the timeline, when another game version made the replay; the bar grows by its line.
local NOTE_HEIGHT = 18;
local note = Text(11, GameFontHighlightSmall, AMBER[1], AMBER[2], AMBER[3], "AZSWatchNote");
note:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -126);
note:SetWidth(TRACK_WIDTH);
note:SetHeight(14);
note:SetJustifyH("LEFT");
note:Hide();

local detail = Text(11, GameFontHighlightSmall, 0.9, 0.87, 0.8, "AZSWatchEvent");
detail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 17);
detail:SetWidth(TRACK_WIDTH - 62);
detail:SetJustifyH("LEFT");
detail:SetHeight(15);

-- A small text button on the bar's own backdrop.
local function Button(label, width, name, parent)
	local b = CreateFrame("Button", name, parent or frame);
	b:SetWidth(width);
	b:SetHeight(18);
	local ground = b:CreateTexture(nil, "BACKGROUND");
	ground:SetAllPoints(b);
	ground:SetTexture(0.15, 0.13, 0.16, 1);
	local rule = b:CreateTexture(nil, "BORDER");
	rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0);
	rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0);
	rule:SetHeight(1);
	rule:SetTexture(0.55, 0.44, 0.25, 1);
	local fs = b:CreateFontString(nil, "OVERLAY");
	fs:SetFontObject(_G.AzeriteFont11Outline or GameFontNormalSmall);
	fs:SetPoint("CENTER", b, "CENTER", 0, 0);
	fs:SetText(label);
	b.label = fs;
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD");
	return b;
end

local prevButton = Button("<", 22);
prevButton:SetPoint("RIGHT", health, "LEFT", -8, 0);
local nextButton = Button(">", 22);
nextButton:SetPoint("LEFT", health, "RIGHT", 8, 0);
local pauseButton = Button("Pause", 54);
pauseButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -16);
local stopButton = Button("Leave", 54);
stopButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -16);
local cameraButton = Button("Free fly", 78, "AZSWatchCamera");
cameraButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -16);
local spellsButton = Button("Hide spells", 82, "AZSWatchSpellsToggle");
spellsButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -115);
local meterButton = Button("Hide meter", 82, "AZSWatchMeterToggle");
meterButton:SetPoint("RIGHT", spellsButton, "LEFT", -5, 0);
local groupButton = Button("Hide group", 82, "AZSWatchGroupToggle");
groupButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -115);
local selfButton = Button("Show my hero", 98, "AZSWatchSelfToggle");
selfButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -137);
local flightKeys = Text(11, GameFontHighlightSmall, 0.8, 0.78, 0.74);
flightKeys:SetPoint("LEFT", groupButton, "RIGHT", 8, 0);
flightKeys:SetText("WASD · Space/C · Ctrl boost");
local nextEvent = Button(">", 24, "AZSWatchNextEvent");
nextEvent:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 14);
local prevEvent = Button("<", 24, "AZSWatchPrevEvent");
prevEvent:SetPoint("RIGHT", nextEvent, "LEFT", -5, 0);

local group = CreateFrame("Frame", "AZSWatchGroup", UIParent);
group:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 18, -44);
group:SetWidth(214);
group:SetFrameStrata("HIGH");
group:SetBackdrop(PANEL or BACKDROP);
group:SetBackdropColor(0.055, 0.05, 0.065, 0.93);
group:Hide();
local groupTitle = group:CreateFontString(nil, "OVERLAY", "GameFontNormal");
groupTitle:SetPoint("TOPLEFT", group, "TOPLEFT", 17, -14);
local groupRows = {};

local function Find(guid)
	for i, h in ipairs(state.heroes) do
		if h.guid == guid then
			return i, h;
		end
	end
end

local function Follow(guid)
	state.guid = guid;
	AZS_WATCH.guid = guid;
	if AZS_SetCameraFollow then
		AZS_SetCameraFollow(not state.freeFly and guid or nil);
	end
end

local function ApplyWatchCamera()
	if AZS_SetWatchCamera then
		if AZS_WATCH.active and state.st == "live" then
			AZS_SetWatchCamera(state.freeFly, state.showSelf);
		else
			AZS_SetWatchCamera(nil);
		end
	end
end

local function PaintCombat()
	local _, hero = Find(state.guid);
	local live = state.st == "live" and AZS_WATCH.active and hero;
	local hasSpells = live and hero.spells ~= nil;
	local hasMeter = live and hero.meter ~= nil;
	if hasSpells then spellsButton:Show(); else spellsButton:Hide(); end
	if hasMeter then meterButton:Show(); else meterButton:Hide(); end
	local showSpells = hasSpells and state.showSpells;
	local showMeter = hasMeter and state.showMeter;
	AZS_SetWatchSpells(showSpells and hero.spells or nil, showSpells and hero.spellsAt);
	if AZS_SetWatchMeter then
		AZS_SetWatchMeter(showMeter and hero.guid or nil, showMeter and hero.meter, state.t);
	end
end

local function RefreshWatchedInspect()
	local inspected = AZSInspect.watch;
	if not inspected then return; end
	local _, hero = Find(inspected.guid);
	if state.st ~= "live" or not AZS_WATCH.active or not hero then
		AZSInspect:Hide();
	else
		AZSInspect.watch = hero;
		AZSInspect:Refresh();
	end
end

local function Switch(dir)
	local n = table.getn(state.heroes);
	if n == 0 then
		return;
	end
	local i = Find(state.guid) or 0;
	i = (i - 1 + dir) % n + 1;
	Follow(state.heroes[i].guid);
end

local function Seconds(n)
	return AZS.Clock and AZS.Clock(n) or string.format("%d", n or 0);
end

local EVENT_LABEL = {
	pace = "Movement pace flagged", level = "Level up", down = "Downed",
	revive = "Revived", boss = "Boss defeated", mismatch = "Replay digest mismatch",
	stopped = "Playback stopped",
};

local PaintGroup;

local function PaintEvent()
	local i = state.selected or #state.events;
	local e = state.events[i];
	flags:SetText(state.flags > 0 and ("Review flags: " .. state.flags) or "Review flags: 0");
	if e then
		local seconds = math.floor(e.t);
		local timestamp = Seconds(seconds) .. "." .. math.floor((e.t - seconds) * 10 + 0.5);
		local description = EVENT_LABEL[e.kind];
		if e.value then
			description = description .. " " .. e.value;
		end
		if e.name ~= "" then
			description = description .. " · " .. e.name;
		end
		detail:SetText(timestamp .. "   " .. description);
		detail:SetTextColor(unpack(e.flag and AMBER or CREAM));
	else
		detail:SetText("No events yet");
		detail:SetTextColor(unpack(GREY));
	end
	if i > 1 then prevEvent:Show(); else prevEvent:Hide(); end
	if i < #state.events then nextEvent:Show(); else nextEvent:Hide(); end
end

local function Mark(e)
	if state.of <= 0 then return; end
	local x = math.floor(math.min(e.t / state.of, 1) * (TRACK_WIDTH - 2) / 3) * 3;
	local key = (e.flag and "flag" or "event") .. x;
	local mark = marks[key];
	if not mark then
		mark = track:CreateTexture(nil, "OVERLAY");
		marks[key] = mark;
		mark:SetSize(2, e.flag and 10 or 5);
		mark:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", x, 0);
		local c = e.flag and AMBER or CREAM;
		mark:SetTexture(c[1], c[2], c[3], 1);
	end
	mark:Show();
end

local function PaintClock()
	local t = state.t;
	if state.st == "live" then
		clock:SetText(Seconds(t + (GetTime() - state.at)) .. "  live");
		return;
	end
	if state.st == "play" then
		t = math.min(state.of, t + (GetTime() - state.at));
	end
	clock:SetText(Seconds(t) .. " / " .. Seconds(state.of));
	track:SetValue(state.of > 0 and math.min(t / state.of, 1) or 0);
end

local function Paint()
	local _, hero = Find(state.guid);
	if state.st == "over" then
		if state.err then
			title:SetText("Replay stopped");
			info:SetText(state.err);
		elseif state.ok then
			title:SetText("Replay over");
			info:SetText("The final run state matches the recording.");
		else
			title:SetText("Replay over");
			info:SetText("The final run state differs from the recording.");
		end
	elseif state.st == "load" then
		title:SetText("Loading the replay");
		info:SetText(state.zone .. " · " .. state.diff);
	else
		local live = state.st == "live";
		title:SetText(hero and ("Watching " .. hero.name .. (live and " (live)" or "")) or (live and "Watching live" or "Watching replay"));
		info:SetText(hero and string.format("Level %s · %s · %s", tostring(hero.lvl), state.zone, state.diff)
			or (state.zone .. " · " .. state.diff));
	end
	if hero and hero.hpm > 0 then
		local share = math.max(0, math.min(1, hero.hp / hero.hpm));
		health:SetValue(share);
		health:SetStatusBarColor(0.25 + (1 - share) * 0.7, 0.15 + share * 0.6, 0.2);
		healthText:SetText(AZS.CombatPair(hero.rawHp or hero.hp, hero.rawHpm or hero.hpm) .. (hero.down and "  (down)" or ""));
		health:Show();
	else
		health:Hide();
	end
	if hero and hero.kills then
		stats:SetText(string.format("Kills %s  ·  Bosses %s  ·  Damage dealt %s  ·  Taken %s",
			AZS.Short(hero.kills), AZS.Short(hero.bosses), AZS.Short(hero.dealt), AZS.Short(hero.taken)));
	else
		stats:SetText("");
	end
	if table.getn(state.heroes) > 1 then
		prevButton:Show();
		nextButton:Show();
	else
		prevButton:Hide();
		nextButton:Hide();
	end
	pauseButton.label:SetText(state.st == "pause" and "Play" or "Pause");
	-- A live run is never paused from here, and has no end to show on a timeline.
	if state.st == "over" or state.st == "load" or state.st == "live" then
		pauseButton:Hide();
	else
		pauseButton:Show();
	end
	if state.st == "live" then
		frame:SetHeight(190);
		track:Hide();
		if AZS_SetWatchCamera then
			cameraButton:Show();
			cameraButton.label:SetText(state.freeFly and "Follow hero" or "Free fly");
			selfButton:Show();
			selfButton.label:SetText(state.showSelf and "Hide my hero" or "Show my hero");
		end
		spellsButton.label:SetText(state.showSpells and "Hide spells" or "Show spells");
		meterButton.label:SetText(state.showMeter and "Hide meter" or "Show meter");
		groupButton.label:SetText(state.showGroup and "Hide group" or "Show group");
		groupButton:Show();
		if state.freeFly then flightKeys:Show(); else flightKeys:Hide(); end
	else
		frame:SetHeight(state.made and HEIGHT + NOTE_HEIGHT or HEIGHT);
		track:Show();
		cameraButton:Hide();
		selfButton:Hide();
		spellsButton:Hide();
		meterButton:Hide();
		groupButton:Hide();
		flightKeys:Hide();
	end
	if state.made and state.st ~= "live" then
		note:SetText("Made by game " .. state.made .. ": it may play differently than it was recorded.");
		note:Show();
	else
		note:Hide();
	end
	PaintClock();
	PaintEvent();
	PaintGroup();
end

PaintGroup = function()
	local n = #state.heroes;
	if state.st ~= "live" or not state.showGroup or n == 0 then
		group:Hide();
		return;
	end
	groupTitle:SetText(string.format("Group (%d)", n));
	group:SetHeight(48 + n * 21);
	for i, hero in ipairs(state.heroes) do
		local row = groupRows[i];
		if not row then
			row = CreateFrame("Frame", nil, group);
			row:SetSize(180, 18);
			row:SetPoint("TOPLEFT", group, "TOPLEFT", 17, -36 - (i - 1) * 21);
			local selectHero = Button("", 134, nil, row);
			selectHero:SetPoint("LEFT", row, "LEFT");
			selectHero.label:ClearAllPoints();
			selectHero.label:SetPoint("LEFT", selectHero, "LEFT", 6, 0);
			selectHero.label:SetWidth(86);
			selectHero.label:SetJustifyH("LEFT");
			selectHero.label:SetWordWrap(false);
			selectHero:SetScript("OnClick", function()
				Follow(row.guid);
				Paint();
				PaintCombat();
			end);
			row.name = selectHero.label;
			row.hp = selectHero:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
			row.hp:SetPoint("RIGHT", selectHero, "RIGHT", -5, 0);
			row.gear = Button("Gear", 42, nil, row);
			row.gear:SetPoint("RIGHT", row, "RIGHT");
			row.gear:SetScript("OnClick", function()
				local _, selected = Find(row.guid);
				if selected and selected.armor then AZS_InspectWatchedHero(selected); end
			end);
			groupRows[i] = row;
		end
		row.guid = hero.guid;
		local class = AZS_GEN.classById[hero.class];
		local color = class and class.color or CREAM;
		row.name:SetTextColor(unpack(color));
		row.name:SetText((hero.guid == state.guid and "> " or "") .. hero.name);
		row.hp:SetText(hero.down and "Down" or (hero.hpm > 0 and string.format("%d%%",
			math.floor(math.max(0, math.min(100, 100 * hero.hp / hero.hpm)) + 0.5)) or ""));
		if hero.armor then row.gear:Show(); else row.gear:Hide(); end
		row:Show();
	end
	for i = n + 1, #groupRows do groupRows[i]:Hide(); end
	group:Show();
end

prevButton:SetScript("OnClick", function()
	Switch(-1);
	Paint();
	PaintCombat();
end);
nextButton:SetScript("OnClick", function()
	Switch(1);
	Paint();
	PaintCombat();
end);
cameraButton:SetScript("OnClick", function()
	state.freeFly = not state.freeFly;
	ApplyWatchCamera();
	Follow(state.guid);
	Paint();
end);
selfButton:SetScript("OnClick", function()
	state.showSelf = not state.showSelf;
	ApplyWatchCamera();
	Paint();
end);
spellsButton:SetScript("OnClick", function()
	state.showSpells = not state.showSpells;
	Paint();
	PaintCombat();
end);
meterButton:SetScript("OnClick", function()
	state.showMeter = not state.showMeter;
	Paint();
	PaintCombat();
end);
groupButton:SetScript("OnClick", function()
	state.showGroup = not state.showGroup;
	Paint();
end);
pauseButton:SetScript("OnClick", function()
	AZS.SendCommand(state.st == "pause" and "watch play" or "watch pause");
end);
stopButton:SetScript("OnClick", function()
	AZS.SendCommand("watch stop");
end);
prevEvent:SetScript("OnClick", function()
	state.selected = math.max(1, (state.selected or #state.events) - 1);
	PaintEvent();
end);
nextEvent:SetScript("OnClick", function()
	local i = (state.selected or #state.events) + 1;
	state.selected = i < #state.events and i or nil;
	PaintEvent();
end);

-- A status line: how the replay stands. The heroes come after it, one line each, and replace the
-- list once all are here (the bar keeps the old list meanwhile, so it does not blink).
local function OnStatus(msg)
	local f = AZS_Fields(msg);
	local wasLive = state.st == "live";
	state.st = tostring(f.st or "load");
	if wasLive and state.st ~= "live" then
		state.freeFly, state.showSelf = false, false;
		ApplyWatchCamera();
		Follow(state.guid);
		PaintCombat();
	end
	local oldDuration = state.of;
	state.t, state.of = tonumber(f.t) or 0, tonumber(f.of) or 0;
	if state.of ~= oldDuration then
		for _, mark in pairs(marks) do mark:Hide(); end
		for _, e in ipairs(state.events) do Mark(e); end
	end
	state.at = GetTime();
	state.zone, state.diff = tostring(f.zone or ""), tostring(f.diff or "");
	state.ok = f.ok ~= nil and tonumber(f.ok) == 1 or nil;
	state.err = f.err ~= nil and tostring(f.err) or nil;
	-- raw: AZS_Fields would read a version such as "1.0" as a number
	state.made = string.match(msg, ";made=([^;]+)");
	state.count = tonumber(f.n) or 0;
	state.next = state.count > 0 and {} or nil;
	if state.count == 0 then
		state.heroes = {};
		Follow(nil);
		PaintCombat();
		RefreshWatchedInspect();
	end
	AZS_WATCH.active = true;
	ApplyWatchCamera();
	frame:Show();
	Paint();
end

-- A hero's line.
local function OnHero(msg)
	local f = AZS_Fields(msg, { hp = "rawHp", hpm = "rawHpm" });
	local guid = string.match(msg, "guid=(0x%x+)");
	if not guid or not state.next then
		return;
	end
	local _, previous = Find(guid);
	table.insert(state.next, {
		guid = guid,
		name = tostring(f.name or "?"),
		class = tonumber(f.class) or 0,
		lvl = f.lvl,
		hp = tonumber(f.hp) or 0,
		hpm = tonumber(f.hpm) or 0,
		rawHp = f.rawHp, rawHpm = f.rawHpm,
		down = tonumber(f.down) == 1,
		kills = tonumber(f.kills),
		bosses = tonumber(f.bosses) or 0,
		dealt = tonumber(f.dealt) or 0,
		taken = tonumber(f.taken) or 0,
		spells = previous and previous.spells, spellsAt = previous and previous.spellsAt,
		meter = previous and previous.meter,
		armor = previous and previous.armor, jewelry = previous and previous.jewelry,
	});
	if table.getn(state.next) < state.count then
		return;
	end
	state.heroes, state.next = state.next, nil;
	-- the first hero is followed until the admin picks another; one that left, the first again
	if not state.guid or not Find(state.guid) then
		Follow(state.heroes[1].guid);
	end
	Paint();
	PaintCombat();
	RefreshWatchedInspect();
end

local function OnDetails(kind, guid, rows)
	if state.st ~= "live" then return; end
	local _, hero = Find(guid);
	if not hero then return; end
	if kind == "armor" or kind == "jewelry" then
		hero[kind] = kind == "armor" and AZS.ParseArmor(rows) or AZS.ParseJewelry(rows);
		if kind == "armor" then PaintGroup(); end
		if AZSInspect.watch and AZSInspect.watch.guid == guid then RefreshWatchedInspect(); end
		return;
	end
	hero[kind] = rows;
	if kind == "spells" then hero.spellsAt = GetTime(); end
	if guid == state.guid then PaintCombat(); end
end

local function OnEventLine(msg)
	local f = AZS_Fields(msg);
	local t = tonumber(f.t);
	if not t or t < 0 or not EVENT_LABEL[f.event] then return; end
	local flagged = f.event == "pace" or f.event == "mismatch" or f.event == "stopped";
	local e = { kind = f.event, t = t, name = tostring(f.name or ""), value = tonumber(f.value), flag = flagged };
	table.insert(state.events, e);
	if flagged then state.flags = state.flags + 1; end
	Mark(e);
	PaintEvent();
end

AZS.On("AZSWATCHCOMBAT", function(msg)
	local kind, guid, rows = string.match(msg, "^([a-z]+)=(0x%x+);rows=(.*)$");
	if kind == "spells" or kind == "meter" or kind == "armor" or kind == "jewelry" then
		OnDetails(kind, guid, rows);
	end
end);

AZS.On("AZSWATCH", function(msg)
	if string.find(msg, "hero=", 1, true) == 1 then
		OnHero(msg);
	elseif string.find(msg, "event=", 1, true) == 1 then
		OnEventLine(msg);
	else
		OnStatus(msg);
	end
end);

-- The clock runs between the server's lines.
local wait = 0;
frame:SetScript("OnUpdate", function(self, elapsed)
	wait = wait - elapsed;
	if wait <= 0 then
		wait = 0.2;
		PaintClock();
	end
end);

-- A new world: the camera home and the bar gone (the next replay brings it again).
local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_LEAVING_WORLD");
events:SetScript("OnEvent", function()
	if AZS_WATCH.active then
		AZS_WATCH.active = false;
		state.freeFly, state.showSelf = false, false;
		ApplyWatchCamera();
		Follow(nil);
		PaintCombat();
		RefreshWatchedInspect();
		state.heroes, state.guid = {}, nil;
		state.events, state.selected, state.flags, state.of = {}, nil, 0, 0;
		for _, mark in pairs(marks) do mark:Hide(); end
		frame:Hide();
		group:Hide();
	end
end);
