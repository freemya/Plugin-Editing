-- The run for third-party addons: the tables and functions Survivor UI and Survivor Plates read.
--
-- Our own addon (AzerothSurvivors) already keeps most of the run's tables off the server's lines,
-- under the same names and in the same shapes: AZS_RUN, AZS_ZONE, AZS_SCHEDULE, AZS_UNITS,
-- AZS_SPELLS, AZS_BUFFS, AZS_CHESTS, AZS_LAIRS, AZS_REVIVE, AZS_END, AZS_STATS and AZS_GetRunTime
-- are its. It replaces each table on every line, so everything here reads the live global and
-- never keeps a reference. This file adds what the addon API has and ours does not: the tables of
-- the lines ours reads into locals or not at all (AZS_METER, AZS_HEALING, AZS_BOSSMETER, AZS_AMPMETER,
-- AZS_TIMERS, AZS_PETS, AZS_TOTEMS, AZS_PARTY, AZS_TAKEN, AZS_SHIELDS, AZS_TARGET, AZS_BANNERS), every
-- `*_UPDATED` stamp, and the API's functions.
--
-- The lines come through our addon's router (AZS.On, Core.lua); these handlers are registered
-- after AzerothSurvivors' own, so each runs once ours has put its table in place.

AZS_API = AZS_API or {};

local On = AZS.On;
local Fields, List = AZS.ParseKV, AZS.ParseList;
local getn = table.getn;

-- ─── The tables ours does not keep ───────────────────────────────────────────────────────────────

AZS_TARGET = AZS_TARGET or { kind = "none" };
AZS_TIMERS = AZS_TIMERS or {};
AZS_PETS = AZS_PETS or {};
AZS_TOTEMS = AZS_TOTEMS or {};
AZS_METER = AZS_METER or {};
AZS_HEALING = AZS_HEALING or {};
AZS_BOSSMETER = AZS_BOSSMETER or {};
AZS_AMPMETER = AZS_AMPMETER or {};
AZS_PARTY = AZS_PARTY or {};
AZS_TAKEN = AZS_TAKEN or {};
AZS_SHIELDS = AZS_SHIELDS or {};
AZS_CAPS = AZS_CAPS or {};
AZS_ABILITIES = AZS_ABILITIES or {};
AZS_BANNERS = AZS_BANNERS or {};
AZS_BANNER_HANDLERS = AZS_BANNER_HANDLERS or {};
AZS_EFFECTS = AZS_EFFECTS or {};

-- AZSDEBUFFS in the API's fields. Ours keeps AZS_DEBUFFS in its own shape (`secs` left as of
-- AZS_DEBUFFS_AT); the server appends the API's fields after it, read here into a list of
-- this file's own.
local DEBUFF_FIELDS = { "id", "spell", "stacks", "secs", "name", "duration", "ends", "permanent", "dispel", "icon" };
local debuffs, debuffsAt = {}, 0;

-- The meter lines: the API's fields, ours with the spell id after them.
local METER_FIELDS = { "name", "dmg", "dps", "share", "proc", "spell" };

-- ─── The lines ───────────────────────────────────────────────────────────────────────────────────

local function Stamp(name)
	_G[name] = GetTime();
end

-- ─── The run's id ────────────────────────────────────────────────────────────────────────────────
-- Our server's AZSZONE `run` is the run's own id, "r" and eight hex digits, the same all the run
-- through and after a /reload: the id is "azs:<that>". An older server says 1; there a run is
-- counted up as AZSRUN's clock starts again after an AZSZONE (or runs back without one):
-- "azs:<session>:<n>", which a /reload starts over. Meter.lua's AZSApiMeter.RunId() gives the
-- same id (it asks this one). AZS_ZONE.run carries it, as the API's string; nil before the
-- first run.

local SESSION = string.format("%d", time());
local runs, zoneNew, lastClock = 0, false, nil;
local serverRun;

function AZS_API_RunId()
	if serverRun then
		return "azs:" .. serverRun;
	end
	if runs == 0 then
		return nil;
	end
	return "azs:" .. SESSION .. ":" .. runs;
end

local RunId = AZS_API_RunId;

On("AZSZONE", function()
	-- Run.lua read the line first: its `run` is still the server's own here.
	local id = tostring(AZS_ZONE.run or "");
	serverRun = string.match(id, "^r%x+$") and id or nil;
	zoneNew = true;
	AZS_ZONE.run = RunId();
	Stamp("AZS_ZONE_UPDATED");
end);

-- The API's AZSRUN reads `el` as the elites alive and `nb` as the seconds to the next boss;
-- ours sends those as `ela` and `nbin` (ours' `el` is the elites slain, also `ek`; `nb` the
-- boss's run second). The API's meanings go into AZS_RUN, which Survivor UI reads; our
-- addon reads `ek` for the elites slain and no `nb`.
On("AZSRUN", function()
	local t = tonumber(AZS_RUN.t);
	if t then
		local back = lastClock ~= nil and t < lastClock;
		if runs == 0 or (zoneNew and back) or (lastClock and t + 5 < lastClock) then
			runs = runs + 1;
		end
		zoneNew = false;
		lastClock = t;
		AZS_ZONE.run = RunId();
	end
	if AZS_RUN.ela ~= nil then
		AZS_RUN.el = AZS_RUN.ela;
	end
	if AZS_RUN.nbin ~= nil then
		AZS_RUN.nb = AZS_RUN.nbin;
	end
end);

-- The API's character-pane line ("AZS"): factors by its own names,
-- every value a number. Our addon keeps its own AZSSTATS as AZS_RUNSTATS.
if not AZS_Parse then
	function AZS_Parse(msg)
		local t = {};
		for k, v in string.gmatch(msg or "", "(%w+)=([^;]*)") do
			t[k] = tonumber(v) or 0;
		end
		return t;
	end
end

On("AZS", function(msg)
	AZS_STATS = AZS_Parse(msg);
	Stamp("AZS_STATS_UPDATED");
end);

-- The stat caps ("AZSCAPS", ours, the original has none): how far each stat can reach, in
-- percent, as the hero's build allows it now: cdr (cooldown reduction), crit, red (damage
-- reduction, lifted by Titan), echo, haste (what a haste buff takes off a cooldown) and multi (Multi-Strike,
-- which may pass 100: every 100 is one extra hit on the enemy a hit struck). The server
-- reads them off the rules the run itself applies, so an addon asks here and keeps no copy. The
-- table is empty until the world's first line; it holds a hero's own caps, told again when one moves.
On("AZSCAPS", function(msg)
	AZS_CAPS = AZS_Parse(msg);
	Stamp("AZS_CAPS_UPDATED");
end);

function AZS_GetStatCaps()
	return AZS_CAPS;
end

On("AZSBOSSES", function()
	Stamp("AZS_SCHEDULE_UPDATED");
end);

On("AZSUNITS", function()
	Stamp("AZS_UNITS_UPDATED");
	AZS_API.DeriveTarget();
end);

On("AZSDEBUFFS", function(msg)
	debuffs = List(msg or "", DEBUFF_FIELDS);
	debuffsAt = GetTime();
	AZS_DEBUFFS_UPDATED = debuffsAt;
end);

On("AZSSPELLS", function()
	Stamp("AZS_SPELLS_UPDATED");
end);
-- An explicit request returns a snapshot, including passive spells and mixed-race picks.
function AZS_RequestAbilities()
	AZS_SendCommand("abilities");
end
On("AZSABILITIES", function(msg)
	AZS_ABILITIES = List(msg or "", { "key", "spell", "rank", "passive", "kind", "cd", "cdmax", "name", "icon", "text" });
	for _, ability in ipairs(AZS_ABILITIES) do
		ability.passive = tonumber(ability.passive) == 1;
	end
	Stamp("AZS_ABILITIES_UPDATED");
end);
On("AZSZONE", function()
	AZS_ABILITIES = {};
	AZS_ABILITIES_UPDATED = nil;
end);

On("AZSBUFFS", function()
	Stamp("AZS_BUFFS_UPDATED");
end);

On("AZSREVIVE", function()
	Stamp("AZS_REVIVE_UPDATED");
end);

On("AZSEND", function()
	Stamp("AZS_END_UPDATED");
end);

-- The API's coordinate spaces on every destination; ours keeps the rest of the entry.
On("AZSCHESTS", function()
	AZS_TagSpace(AZS_CHESTS);
	Stamp("AZS_CHESTS_UPDATED");
end);

On("AZSLAIRS", function()
	AZS_TagSpace(AZS_LAIRS);
	Stamp("AZS_LAIRS_UPDATED");
	-- a guardian's numbers ride on its lair
	AZS_API.DeriveTarget();
end);

local LISTS = {
	AZSTIMERS = { "AZS_TIMERS", { "name", "icon", "kind", "ready", "wait" } },
	AZSPETS = { "AZS_PETS", { "id", "entry", "key", "kind", "ends", "dur", "icon", "name" } },
	AZSTOTEMS = { "AZS_TOTEMS", { "key", "spell", "count", "cap", "ends", "dur", "icon", "name" } },
	AZSMETER = { "AZS_METER", METER_FIELDS },
	AZSHEAL = { "AZS_HEALING", METER_FIELDS },
	AZSBOSSDMG = { "AZS_BOSSMETER", METER_FIELDS },
	AZSMETERAMP = { "AZS_AMPMETER", METER_FIELDS },
	AZSPARTY = { "AZS_PARTY", { "name", "class", "dmg", "dps", "share", "top", "topdps" } },
	AZSTAKEN = { "AZS_TAKEN", { "source", "dmg" } },
	AZSSHIELDS = { "AZS_SHIELDS", { "name", "shield" } },
};
for prefix, entry in pairs(LISTS) do
	local global, names = entry[1], entry[2];
	On(prefix, function(msg)
		_G[global] = List(msg or "", names);
		Stamp(global .. "_UPDATED");
	end);
end

-- The server's own target line, when it sends one: from then on it, not the client's guess.
local serverTarget = false;
On("AZSTGT", function(msg)
	serverTarget = true;
	AZS_TARGET = Fields(msg or "");
	Stamp("AZS_TARGET_UPDATED");
end);

On("AZSBANNER", function(msg)
	AZS_OnBanner(msg);
end);

On("AZSEFFECT", function(msg)
	AZS_OnEffect(msg);
end);

-- The damage logs the server kept back (its budget): summary events of the combat text feed (CombatText.lua).
On("AZSLOGGAP", function(msg)
	if AZS_ApiWorld and AZS_ApiWorld.OnLogGap then
		AZS_ApiWorld.OnLogGap(msg);
	end
end);

-- ─── The run ─────────────────────────────────────────────────────────────────────────────────────

-- ready, playing, choosing, paused, dead or victory; nil out of a run. A hub (AZSZONE hub=1)
-- reports "playing" on our server and is no run here.
function AZS_GetPhase()
	if tonumber(AZS_ZONE.hub) == 1 then
		return nil;
	end
	return AZS_RUN.ph;
end

-- When the final boss comes, in run seconds.
function AZS_GetRunLength()
	return AZS_ZONE.len;
end

-- The run's end, as the end screen shows it, once the hero fell, left or won; nil while it goes on.
function AZS_GetRunSummary()
	if not AZS_END.result then
		return nil;
	end
	return AZS_END;
end

-- The shield up on a hero of the run, the whole it would still soak; 0 for none. `who` is a unit
-- ("player", "party1", ...) or a hero's name, as UnitName gives it.
function AZS_GetShield(who)
	if type(who) ~= "string" then
		return 0;
	end
	local name = UnitExists and UnitExists(who) and UnitName(who) or who;
	for i = 1, getn(AZS_SHIELDS) do
		local row = AZS_SHIELDS[i];
		if row.name == name then
			return tonumber(row.shield) or 0;
		end
	end
	return 0;
end

-- A party's revives: { down, share, by, reviving, rshare } (ours adds `friends`).
function AZS_GetRevive()
	return AZS_REVIVE;
end

-- ─── Bosses, guardians and what weighs on them ───────────────────────────────────────────────────

-- The debuffs on a boss or guardian by its id: { spell, name, icon, stacks, duration, remaining,
-- permanent, dispelType } each; timings nil when unknown, `remaining` off the run's clock.
function AZS_GetDebuffs(id)
	local out = {};
	local now = AZS_GetRunTime() or 0;
	for i = 1, getn(debuffs) do
		local d = debuffs[i];
		if d.id == id then
			local duration, remaining, permanent, dispel, icon;
			local ends = tonumber(d.ends);
			if ends and ends >= 0 then
				duration = tonumber(d.duration);
				remaining = math.max(0, ends - now);
			elseif tonumber(d.secs) and d.secs >= 0 then
				-- a server without the API's fields: ours counts down from the line
				remaining = math.max(0, d.secs - (GetTime() - debuffsAt));
			end
			if d.permanent == 1 then
				permanent = true;
			end
			if d.dispel and d.dispel ~= "" then
				dispel = d.dispel;
			end
			if d.icon and d.icon ~= "" then
				-- ours sends the file under Interface\Icons alone
				icon = tostring(d.icon);
				if not string.find(icon, "\\", 1, true) then
					icon = "Interface\\Icons\\" .. icon;
				end
			else
				local _, _, texture = GetSpellInfo(tonumber(d.spell) or 0);
				icon = texture;
			end
			table.insert(out, { spell = d.spell, name = d.name, icon = icon, stacks = d.stacks,
				duration = duration, remaining = remaining, permanent = permanent, dispelType = dispel });
		end
	end
	return out;
end

-- The bosses alive now: { id, name, hp, hpm, final, rift, enraged, debuffs } each.
function AZS_GetBosses()
	local out = {};
	for i = 1, getn(AZS_UNITS) do
		local u = AZS_UNITS[i];
		if u.kind == "boss" or u.kind == "final" or u.kind == "rift" then
			table.insert(out, { id = u.id, name = u.name, hp = u.hp, hpm = u.hpm,
				final = (u.kind == "final"), rift = (u.kind == "rift"), enraged = (u.state == 1),
				debuffs = AZS_GetDebuffs(u.id) });
		end
	end
	return out;
end

-- The guardians as the API's AZSUNITS rows ({ kind = "guardian", id, name, hp, hpm, state }):
-- ours has no guardian rows there (our boss bar reads it), so they come from AZSLAIRS
-- (index,state,name,id,left,x,y,z,mx,my,flag,hp,hpm), a held lair's guardian, state 1 awake.
-- Never put into AZS_UNITS.
function AZS_API.GuardianUnits()
	local out = {};
	for i = 1, getn(AZS_LAIRS) do
		local l = AZS_LAIRS[i];
		if l.state ~= "empty" and tonumber(l.id) then
			table.insert(out, { kind = "guardian", id = l.id, name = l.name, hp = l.hp, hpm = l.hpm,
				state = (l.state == "awake") and 1 or 0 });
		end
	end
	return out;
end

-- The guardians alive now: { id, name, hp, hpm, awake, debuffs } each.
function AZS_GetGuardians()
	local out = {};
	local units = AZS_API.GuardianUnits();
	for i = 1, getn(units) do
		local u = units[i];
		table.insert(out, { id = u.id, name = u.name, hp = u.hp, hpm = u.hpm, awake = (u.state == 1),
			debuffs = AZS_GetDebuffs(u.id) });
	end
	return out;
end

-- The bosses still to come: { index, name, at, left, final } each, `left` seconds from now.
function AZS_GetUpcomingBosses()
	local out = {};
	local now = AZS_GetRunTime() or 0;
	for i = 1, getn(AZS_SCHEDULE) do
		local b = AZS_SCHEDULE[i];
		if b.state == "due" then
			table.insert(out, { index = b.index, name = b.name, at = b.at, left = (tonumber(b.at) or 0) - now,
				final = (tonumber(b.final) == 1) });
		end
	end
	return out;
end

-- ─── Summons, totems and the talents' clocks ─────────────────────────────────────────────────────

-- Your summons out, in the order they came: { id, entry, key, kind, name, icon, permanent,
-- duration, remaining } each; with `which` (a key or a kind), only those.
function AZS_GetSummons(which)
	local out = {};
	local now = AZS_GetRunTime() or 0;
	for i = 1, getn(AZS_PETS) do
		local p = AZS_PETS[i];
		if not which or p.key == which or p.kind == which then
			local duration, remaining, permanent;
			local ends = tonumber(p.ends) or -1;
			if ends >= 0 then
				duration = p.dur;
				remaining = math.max(0, ends - now);
			else
				permanent = true;
			end
			local icon;
			if p.icon and p.icon ~= "" then
				icon = p.icon;
			end
			table.insert(out, { id = p.id, entry = p.entry, key = p.key, kind = p.kind, name = p.name,
				icon = icon, permanent = permanent, duration = duration, remaining = remaining });
		end
	end
	return out;
end

function AZS_GetSummonCount(which)
	return getn(AZS_GetSummons(which));
end

-- Your summons by kind of creature: { key, kind, name, icon, count, permanent, temporary,
-- remaining } each, and the count of all.
function AZS_GetSummonGroups()
	local groups = {};
	local all = AZS_GetSummons();
	for i = 1, getn(all) do
		local p = all[i];
		local g;
		for j = 1, getn(groups) do
			if groups[j].key == p.key then
				g = groups[j];
			end
		end
		if not g then
			g = { key = p.key, kind = p.kind, name = p.name, icon = p.icon, count = 0, permanent = 0, temporary = 0 };
			table.insert(groups, g);
		end
		g.count = g.count + 1;
		if p.permanent then
			g.permanent = g.permanent + 1;
		else
			g.temporary = g.temporary + 1;
			if not g.remaining or p.remaining < g.remaining then
				g.remaining = p.remaining;
			end
		end
	end
	return groups, getn(all);
end

-- The hero's totems standing, a row a kind: { key, spell, name, icon, count, cap, duration,
-- remaining }; with `which` (a totem's key), that kind's alone.
function AZS_GetTotems(which)
	local out = {};
	local now = AZS_GetRunTime() or 0;
	for i = 1, getn(AZS_TOTEMS) do
		local t = AZS_TOTEMS[i];
		if not which or t.key == which then
			table.insert(out, { key = t.key, spell = t.spell, name = t.name, icon = t.icon,
				count = t.count, cap = t.cap, duration = t.dur, remaining = math.max(0, (tonumber(t.ends) or 0) - now) });
		end
	end
	return out;
end

function AZS_GetTotemCount(which)
	local n = 0;
	local all = AZS_GetTotems(which);
	for i = 1, getn(all) do
		n = n + (tonumber(all[i].count) or 0);
	end
	return n;
end

-- The talents' (and jewelry's) own clocks: { name, icon, kind, duration, remaining, ready } each;
-- with `name`, only that talent's.
function AZS_GetTimers(name)
	local out = {};
	local now = AZS_GetRunTime() or 0;
	for i = 1, getn(AZS_TIMERS) do
		local t = AZS_TIMERS[i];
		if not name or t.name == name then
			local remaining = math.max(0, (tonumber(t.ready) or 0) - now);
			table.insert(out, { name = t.name, icon = t.icon, kind = t.kind, duration = t.wait,
				remaining = remaining, ready = remaining == 0 });
		end
	end
	return out;
end

-- ─── The meters ──────────────────────────────────────────────────────────────────────────────────

-- The damage meter: its lines, the most first ({ name, dmg, dps, share, proc }), the run's total
-- and damage per second.
function AZS_GetMeter()
	local total = 0;
	for i = 1, getn(AZS_METER) do
		total = total + (tonumber(AZS_METER[i].dmg) or 0);
	end
	local t = AZS_GetRunTime() or 0;
	if t < 1 then
		t = 1;
	end
	return AZS_METER, total, total / t;
end

-- A meter's lines, its total and its total per second (the sum of the lines' own).
function AZS_MeterTotals(lines)
	local total, rate = 0, 0;
	for i = 1, getn(lines) do
		total = total + (tonumber(lines[i].dmg) or 0);
		rate = rate + (tonumber(lines[i].dps) or 0);
	end
	return lines, total, rate;
end

function AZS_GetHealing()
	return AZS_MeterTotals(AZS_HEALING);
end

function AZS_GetBossMeter()
	return AZS_MeterTotals(AZS_BOSSMETER);
end

-- A party's damage meter: a line a hero ({ name, class, dmg, dps, share, top, topdps }).
function AZS_GetPartyMeter()
	return AZS_MeterTotals(AZS_PARTY);
end

-- ─── Lairs, caches and places ────────────────────────────────────────────────────────────────────

-- The guardians' lairs, each with `active` true while a guardian holds it.
function AZS_GetLairs()
	for i = 1, getn(AZS_LAIRS) do
		AZS_LAIRS[i].active = (AZS_LAIRS[i].state ~= "empty");
	end
	return AZS_LAIRS;
end

-- The coordinate space of map `map` in run `run` (nil: no run).
function AZS_SpaceOf(map, run)
	return "m" .. tostring(map) .. ":" .. (run or "none");
end

-- Each destination of `list` tagged with the run, map and coordinate space it is in.
function AZS_TagSpace(list)
	local run = RunId();
	local map = AZS_ZONE.map;
	for i = 1, getn(list) do
		list[i].runId = run or "none";
		list[i].mapId = map;
		list[i].spaceId = AZS_SpaceOf(map, run);
	end
	return list;
end

-- The lair the minimap's flag points at (the nearest held, else the one back soonest); nil before
-- the first.
function AZS_GetFlaggedLair()
	local lairs = AZS_GetLairs();
	for i = 1, getn(lairs) do
		if lairs[i].flag == 1 then
			return lairs[i];
		end
	end
end

-- The hero's place in the world, in the caches' and lairs' yards (x north, y west): the server's
-- px, py when its run line carries them, else the map position laid over a destination that has
-- both its world and its map place (AZSZONE's mw, mh are the map's size in yards).
local function HeroFromMap()
	local mw, mh = tonumber(AZS_ZONE.mw), tonumber(AZS_ZONE.mh);
	if not (mw and mh) then
		return nil;
	end
	local ref;
	for _, list in ipairs({ AZS_CHESTS, AZS_LAIRS }) do
		for i = 1, getn(list or {}) do
			local e = list[i];
			if not ref and tonumber(e.x) and tonumber(e.y) and tonumber(e.mx) and tonumber(e.my)
				and tonumber(e.mx) >= 0 and tonumber(e.my) >= 0 then
				ref = e;
			end
		end
	end
	if not ref then
		return nil;
	end
	local px, py = GetPlayerMapPosition("player");
	if not px or (px == 0 and py == 0) then
		return nil;
	end
	return ref.x - (py - ref.my) * mh, ref.y - (px - ref.mx) * mw, tonumber(ref.z);
end

-- { apiVersion, mapId, spaceId, runId, x, y, z, facing }, or nil and an error { code, message,
-- retryable } (the meter API contract).
function AZS_GetPlayerPosition()
	if not UnitExists("player") then
		return nil, { code = "NO_PLAYER", message = "no player position", retryable = true, retryAfterSeconds = 0.2 };
	end
	-- the client's own place first (AZS_UnitWorldPosition, a Survivors extension; nothing on its
	-- very first call), then the server's px, py, then the map
	local x, y, z;
	if AZS_UnitWorldPosition then
		x, y, z = AZS_UnitWorldPosition("player");
	end
	if not (tonumber(x) and tonumber(y)) then
		x, y, z = tonumber(AZS_RUN.px), tonumber(AZS_RUN.py), tonumber(AZS_RUN.pz);
	end
	if not (x and y) then
		x, y, z = HeroFromMap();
	end
	if not (x and y) then
		return nil, { code = "NOT_READY", message = "no valid position this frame", retryable = true, retryAfterSeconds = 0.2 };
	end
	local facing = (GetPlayerFacing and GetPlayerFacing()) or tonumber(AZS_RUN.pf) or 0;
	local run = RunId();
	local map = tonumber(AZS_ZONE.map) or 0;
	local p = { apiVersion = 1, mapId = map, spaceId = AZS_SpaceOf(map, run), x = x, y = y, z = z or 0,
		facing = facing };
	if run then
		p.runId = run;
	end
	return p, nil;
end

-- The computer's clock: { hour, minute, second }.
function AZS_GetLocalTime()
	if AZS_LocalTime then
		local hour, minute, second = AZS_LocalTime();
		return { hour = hour, minute = minute, second = second or date("*t").sec };
	end
	local t = date("*t");
	return { hour = t.hour, minute = t.min, second = t.sec };
end

-- ─── Stored level-ups ────────────────────────────────────────────────────────────────────────────
-- Ours keeps Store Level-Ups as its own setting (AZS_Setting("storeLevels"), the Interface page's
-- box), sent to the run as "store on/off"; the stored count rides on AZSRUN's `sl`, and "open"
-- offers them (AZS_OpenLevels, the T key).

function AZS_GetStoredLevels()
	return tonumber(AZS_RUN.sl) or 0;
end

function AZS_OpenStoredLevels()
	if AZS_OpenLevels then
		AZS_OpenLevels();
	end
end

function AZS_IsStoringLevels()
	return AZS_Setting and AZS_Setting("storeLevels") == true or false;
end

function AZS_SetStoringLevels(on)
	AZS_SetSetting("storeLevels", on and true or false);
	if AZS_ApplyStoreLevels then
		AZS_ApplyStoreLevels();
	end
end

-- ─── Banners ─────────────────────────────────────────────────────────────────────────────────────

AZS_BANNERS_KEPT = 20;

-- Call `handler(banner)` for every banner from now on ({ id, kind, boss, name, text, time }),
-- shown or hidden; once per handler however often it is registered.
function AZS_RegisterBannerHandler(handler)
	for i = 1, getn(AZS_BANNER_HANDLERS) do
		if AZS_BANNER_HANDLERS[i] == handler then
			return;
		end
	end
	table.insert(AZS_BANNER_HANDLERS, handler);
end

function AZS_UnregisterBannerHandler(handler)
	for i = getn(AZS_BANNER_HANDLERS), 1, -1 do
		if AZS_BANNER_HANDLERS[i] == handler then
			table.remove(AZS_BANNER_HANDLERS, i);
		end
	end
end

-- A banner line, "id=..;kind=..;boss=0|1;name=..;text=..": its fields, the text last and whole.
function AZS_ParseBanner(msg)
	local _, _, id, kind, boss, name, text = string.find(msg or "", "^id=(%d+);kind=(%w+);boss=(%d);name=([^;]*);text=(.*)$");
	if not id then
		return nil;
	end
	return { id = tonumber(id), kind = kind, boss = (boss == "1"), name = name, text = text, time = GetTime() };
end

function AZS_OnBanner(msg)
	local b = AZS_ParseBanner(msg);
	if not b then
		return;
	end
	AZS_BANNER = b;
	table.insert(AZS_BANNERS, b);
	while getn(AZS_BANNERS) > AZS_BANNERS_KEPT do
		table.remove(AZS_BANNERS, 1);
	end
	AZS_BANNER_UPDATED = b.time;
	-- One addon's error leaves the others theirs.
	for i = 1, getn(AZS_BANNER_HANDLERS) do
		local ok, err = pcall(AZS_BANNER_HANDLERS[i], b);
		if not ok and geterrorhandler then
			geterrorhandler()(err);
		end
	end
end

-- ─── Effects ─────────────────────────────────────────────────────────────────────────────────────

AZS_EFFECTS_KEPT = 50;

-- An effect line, "id=..;effect=..;source=..;row=..;from=x,y;parent=..", the projectile that leaves:
-- { id, effect, source, row, x, y, parent, time }, or nil for a line that holds no id.
function AZS_ParseEffect(msg)
	-- `to` (a pendulum chain's swing: the hero it went to) stays the string UnitGUID writes.
	local f = Fields(msg or "", { to = "to" });
	if type(f.id) ~= "number" then
		return nil;
	end
	local _, _, x, y = string.find(tostring(f.from or ""), "^(-?[%d%.]+),(-?[%d%.]+)$");
	return {
		id = f.id,
		effect = tostring(f.effect or ""),
		source = tostring(f.source or ""),
		row = tostring(f.row or ""),
		x = tonumber(x),
		y = tonumber(y),
		parent = tonumber(f.parent) or 0,
		to = f.to,
		time = GetTime(),
	};
end

function AZS_OnEffect(msg)
	local e = AZS_ParseEffect(msg);
	if not e then
		return;
	end
	table.insert(AZS_EFFECTS, e);
	while getn(AZS_EFFECTS) > AZS_EFFECTS_KEPT do
		table.remove(AZS_EFFECTS, 1);
	end
	AZS_EFFECT_UPDATED = e.time;
end

-- ─── Units: the kind of a unit, the target ───────────────────────────────────────────────────────

-- "final", "rift", "boss", "guardian", "elite" or "normal" for an enemy; nil for a player or a pet.
function AZS_UnitKind(unit)
	if not UnitExists(unit) or UnitIsPlayer(unit) or UnitPlayerControlled(unit) then
		return nil;
	end
	local name = UnitName(unit);
	if UnitIsUnit(unit, "target") and AZS_TARGET.name == name and AZS_TARGET.kind ~= "none" then
		return AZS_TARGET.kind;
	end
	local u = AZS_API.RunUnit(unit);
	if u then
		return u.kind;
	end
	for i = 1, getn(AZS_UNITS) do
		u = AZS_UNITS[i];
		if u.name == name and (u.kind == "final" or u.kind == "rift" or u.kind == "boss") then
			return u.kind;
		end
	end
	local c = UnitClassification(unit);
	if c == "worldboss" then
		return "boss";
	elseif c == "elite" or c == "rareelite" then
		return "elite";
	end
	return "normal";
end

-- The run's own row for `unit` (a boss's, the final boss's or a rift boss's from AZSUNITS, a guardian's from
-- AZSLAIRS): the server's ids are the low 24 bits of the creature's guid.
function AZS_API.RunUnit(unit)
	local guid = UnitGUID(unit);
	local low = guid and tonumber(string.sub(guid, -6), 16);
	if not low then
		return nil;
	end
	for i = 1, getn(AZS_UNITS) do
		local u = AZS_UNITS[i];
		if tonumber(u.id) == low and (u.kind == "boss" or u.kind == "final" or u.kind == "rift") then
			return u;
		end
	end
	local guardians = AZS_API.GuardianUnits();
	for i = 1, getn(guardians) do
		if tonumber(guardians[i].id) == low then
			return guardians[i];
		end
	end
	return nil;
end

-- AZS_TARGET ({ kind, name, id, hp, hpm }) from the client, as our server sends no AZSTGT line:
-- "none" without a target; a boss's, the final boss's or a guardian's kind, id and numbers from
-- the run's own rows by its guid; else "elite" or "normal" by its classification, its health.
function AZS_API.DeriveTarget()
	if serverTarget then
		return;
	end
	local t = { kind = "none" };
	if UnitExists("target") and not UnitIsPlayer("target") and not UnitPlayerControlled("target") then
		t.name = UnitName("target");
		local u = AZS_API.RunUnit("target");
		if u then
			t.kind, t.id, t.hp, t.hpm = u.kind, u.id, u.hp, u.hpm;
		else
			local c = UnitClassification("target");
			t.kind = (c == "elite" or c == "rareelite" or c == "worldboss") and "elite" or "normal";
			t.hp, t.hpm = UnitHealth("target"), UnitHealthMax("target");
		end
	end
	AZS_TARGET = t;
	AZS_TARGET_UPDATED = GetTime();
end

local targetEvents = CreateFrame("Frame");
targetEvents:RegisterEvent("PLAYER_TARGET_CHANGED");
targetEvents:RegisterEvent("UNIT_HEALTH");
targetEvents:RegisterEvent("PLAYER_ENTERING_WORLD");
targetEvents:SetScript("OnEvent", function(self, ev, unit)
	if ev == "UNIT_HEALTH" and unit ~= "target" then
		return;
	end
	AZS_API.DeriveTarget();
end);
