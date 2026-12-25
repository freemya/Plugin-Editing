-- The addon API's combat text feed: the hero's hits, each with an anchor in the
-- world over what it struck, for an addon that draws its own numbers. Our HUD keeps its own
-- floating numbers; this only tells.
--
-- The hits come from the combat log (COMBAT_LOG_EVENT_UNFILTERED, which our server's damage and
-- heal packets fill as 3.3.5a's do): every damage and heal whose source is the hero or the hero's
-- own (the combat log's "mine" affiliation), kept for a few seconds in a ring.
--
-- AZS_GetCombatTextEvents(cursor, limit) -> { apiVersion, cursor, events, hasMore, gap }
--   cursor: nil (the hits of the last second) or the cursor a last call gave (the hits after it);
--   limit 1 to 256 (256). An event: { seq, at (GetTime), runSeconds, kind = "damage" | "heal",
--   anchorId (the target's guid), targetName, amount, overkill, overheal, critical, periodic,
--   spellId, abilityName (the spell's name, "Attack" for a melee swing), school, meterSource (the
--   damage meter's line for that spell, when it has one), sourceId (the meter's owner id for the
--   hero, else the source's guid), sourceName, sourceGuid }. A heal also names its origin (game
--   0.8.16): "spell", "rider", "talent", "jewelry", "gear", "pet", "set", "leech", "regen", "kill" or
--   "other" (nil from an older server); a tick of a heal over time is periodic. A spell's hit names where its cast came from
--   (game 0.8.24) as its origin: "cast", "echo", "talent", "set", "jewel", "copy" or "double" (nil from an older server and for
--   a hit no cast of the hero dealt). `gap` is true when the cursor was older
--   than the ring keeps. The server sends a client a share of the damage logs a second (its budget; the
--   biggest hits get through first): what it kept back arrives each tick as one event of
--   kind = "summary" per meter line, { seq, at, runSeconds, kind, meterSource, count (the hits kept back),
--   amount (their damage), skipped = true }, and `skipped = { count, damage }` sums the summaries of the
--   page (0 and 0 for none). The page's damage events and its summaries together are every hit.
-- AZS_ProjectCombatTextAnchors(ids, mode) -> { entries, frameId }: for each anchor id, in order,
--   { anchorId, state = "onScreen" | "offscreen" | "behindCamera" | "unavailable", x, y (WorldFrame
--   units), playerDistance, cameraDepth, uiUnitsPerYard }. Mode "follow" (the default) is over
--   the unit's head where it is now, its last place a few seconds once it is gone; "spawn" is where
--   it stood at its latest hit.
-- AZS_RegisterCombatTextFrameHandler(fn): fn() every frame after the camera has moved, after the
--   world anchors' handlers (Anchors.lua runs both).
--
-- This file loads first of the addon's (the .toc): its combat log frame must take each hit before
-- Shims.lua fires that hit's 1.12 chat line, whose readers ask this feed for it at once. Meter.lua
-- and Anchors.lua, loaded later, are reached only when a call runs.

AZS_ApiWorld = AZS_ApiWorld or {};
local W = AZS_ApiWorld;

local function Err(...)
	return AZSApiMeter.Err(...);
end

local function Bad(...)
	return AZSApiMeter.Bad(...);
end

-- How many hits the ring keeps, and for how long, in seconds.
local RING = 512;
local KEEP = 3;
-- A nil cursor's reach back, in seconds.
local FRESH = 1;
local MAX_PAGE = 256;
local MAX_IDS = 256;

-- The combat log's damage events, and whether each is periodic; its heals likewise.
local DAMAGE = { SWING_DAMAGE = false, RANGE_DAMAGE = false, SPELL_DAMAGE = false, SPELL_PERIODIC_DAMAGE = true,
	DAMAGE_SHIELD = false, DAMAGE_SPLIT = false };
local HEAL = { SPELL_HEAL = false, SPELL_PERIODIC_HEAL = true };

local ring = {};            -- [seq] = event
local seq = 0;
local hitPlace = {};        -- [anchorId] = { x, y, z, h, at }: where it stood at its latest hit
local forgotAt = 0;         -- GetTime() of the last sweep of hitPlace
local me;                   -- the hero's guid

-- Forget the places struck long ago. Every enemy is a new guid, so an endless run's places would
-- otherwise pile up by the tens of thousands: a hit sweeps them at most once a second.
local function Forget(now)
	forgotAt = now;
	for id, p in pairs(hitPlace) do
		if now - p.at > KEEP + 2 then
			hitPlace[id] = nil;
		end
	end
end

local function RunSeconds()
	if AZS_GetRunTime then
		local ok, t = pcall(AZS_GetRunTime);
		if ok then
			return tonumber(t);
		end
	end
	return nil;
end

local function Mine(guid, flags)
	me = me or UnitGUID("player");
	if guid and guid == me then
		return true;
	end
	-- COMBATLOG_OBJECT_AFFILIATION_MINE, bit 0.
	return type(flags) == "number" and flags % 2 == 1;
end

local function Push(ev)
	seq = seq + 1;
	ev.seq = seq;
	ring[seq] = ev;
	ring[seq - RING] = nil;
	local place = ev.anchorId and W.UnitPlace and W.UnitPlace(ev.anchorId);
	if place then
		hitPlace[ev.anchorId] = { x = place.x, y = place.y, z = place.z, h = place.h, at = ev.at };
	end
	if ev.at - forgotAt >= 1 then
		Forget(ev.at);
	end
end

-- The server's gap line (AZSLOGGAP, `n=;dmg=;rows=<line>|<own>|<count>|<damage>/...`): the hero's own hits it
-- kept back since its last tick, one summary event a meter line. A friend's (own 0) are no hits of ours.
function W.OnLogGap(msg)
	local rows = string.match(msg or "", "rows=([^;]*)");
	if not rows then
		return;
	end
	for entry in string.gmatch(rows, "[^/]+") do
		local name, own, n, dmg = string.match(entry, "^(.*)|(%d)|(%d+)|(%d+)$");
		if name and own == "1" then
			Push({ at = GetTime(), runSeconds = RunSeconds(), kind = "summary", meterSource = name,
				count = tonumber(n), amount = tonumber(dmg), skipped = true });
		end
	end
end

local feed = CreateFrame("Frame");
feed:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
feed:RegisterEvent("PLAYER_ENTERING_WORLD");
feed:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_ENTERING_WORLD" then
		me = UnitGUID("player");
		hitPlace = {};
		return;
	end
	local _, sub, srcGuid, srcName, srcFlags, dstGuid, dstName = ...;
	local periodicDamage, periodicHeal = DAMAGE[sub], HEAL[sub];
	if periodicDamage == nil and periodicHeal == nil then
		return;
	end
	if not Mine(srcGuid, srcFlags) or not dstGuid then
		return;
	end
	local ev = { at = GetTime(), runSeconds = RunSeconds(), anchorId = dstGuid, targetName = dstName,
		sourceGuid = srcGuid, sourceName = srcName };
	ev.sourceId = srcGuid == me and AZSApiMeter and AZSApiMeter.LocalOwnerId() or srcGuid;
	if periodicDamage ~= nil then
		ev.kind, ev.periodic = "damage", periodicDamage;
		if sub == "SWING_DAMAGE" then
			local amount, overkill, school, _, _, _, critical = select(9, ...);
			ev.amount, ev.overkill, ev.school, ev.critical = amount, overkill, school, critical and true or false;
			ev.abilityName = "Attack";
		else
			local spellId, spellName, _, amount, overkill, school, _, _, _, critical, _, _, origin = select(9, ...);
			ev.spellId, ev.abilityName, ev.amount, ev.overkill, ev.school = spellId, spellName, amount, overkill, school;
			ev.critical = critical and true or false;
			ev.origin = type(origin) == "string" and origin or nil;
			ev.meterSource = AZSApiMeter and AZSApiMeter.LineForSpell(spellId);
		end
	else
		local spellId, spellName, school, amount, overheal, _, critical, origin = select(9, ...);
		ev.kind, ev.periodic = "heal", periodicHeal;
		ev.spellId, ev.abilityName, ev.school, ev.amount, ev.overheal = spellId, spellName, school, amount, overheal;
		ev.critical = critical and true or false;
		ev.origin = type(origin) == "string" and origin or nil;
	end
	if type(ev.amount) ~= "number" then
		return;
	end
	Push(ev);
end);

local function Copy(ev)
	local out = {};
	for k, v in pairs(ev) do
		out[k] = v;
	end
	return out;
end

local function GetEvents(cursor, limit)
	if limit == nil then
		limit = MAX_PAGE;
	end
	if type(limit) ~= "number" or limit < 1 or math.floor(limit) ~= limit then
		return Bad("limit", "limit must be an integer from 1 to " .. MAX_PAGE);
	end
	limit = math.min(limit, MAX_PAGE);
	local after;
	if cursor ~= nil then
		after = tonumber(cursor) or (type(cursor) == "string" and tonumber(string.match(cursor, "^ct:(%d+)$") or ""));
		if not after then
			return Bad("cursor", "not a cursor this API gave");
		end
		-- A cursor from before a reload, past what this session counted: as none.
		if after > seq then
			after = nil;
		end
	end
	local now = GetTime();
	local oldest = math.max(1, seq - RING + 1);
	while ring[oldest] and now - ring[oldest].at > KEEP do
		oldest = oldest + 1;
	end
	local gap = false;
	local from;
	if after then
		from = after + 1;
		if from < oldest then
			gap, from = true, oldest;
		end
	else
		from = seq + 1;
		while from > oldest and ring[from - 1] and now - ring[from - 1].at <= FRESH do
			from = from - 1;
		end
	end
	local events, last = {}, from - 1;
	local skipped = { count = 0, damage = 0 };
	for n = from, seq do
		if #events >= limit then
			break;
		end
		local ev = ring[n];
		if ev then
			table.insert(events, Copy(ev));
			if ev.skipped then
				skipped.count = skipped.count + (ev.count or 0);
				skipped.damage = skipped.damage + (ev.amount or 0);
			end
		end
		last = n;
	end
	return { apiVersion = 1, cursor = "ct:" .. math.max(last, 0), events = events, hasMore = last < seq, gap = gap,
		skipped = skipped }, nil;
end

local function ProjectIds(ids, mode)
	if type(ids) ~= "table" then
		return Bad("ids", "ids must be a list of anchor ids");
	end
	if #ids > MAX_IDS then
		return Err("RESOURCE_LIMIT", "at most " .. MAX_IDS .. " anchors a call", "ids");
	end
	mode = mode or "follow";
	if mode ~= "follow" and mode ~= "spawn" then
		return Bad("mode", "mode must be \"follow\" or \"spawn\"");
	end
	local now = GetTime();
	local entries = {};
	for i = 1, #ids do
		local id = ids[i];
		local answer;
		if type(id) ~= "string" then
			answer = { state = "unavailable", reason = "invalid_anchor" };
		elseif mode == "spawn" then
			local p = hitPlace[id];
			answer = { anchorId = id };
			if p and now - p.at <= KEEP + 2 then
				local z = p.z + (p.h or 0);
				answer.playerDistance = W.PlayerDistance(p.x, p.y, p.z);
				answer.state, answer.x, answer.y, answer.cameraDepth, answer.uiUnitsPerYard = W.Project(p.x, p.y, z);
			else
				answer.state, answer.reason = "unavailable", "unknown_anchor";
			end
		else
			answer = W.ProjectOne({ anchorId = id, attachment = "overhead" });
			if answer.state == "unavailable" and hitPlace[id] and now - hitPlace[id].at <= KEEP + 2 then
				-- Gone from the client's units: where it was struck.
				local p = hitPlace[id];
				answer.playerDistance = W.PlayerDistance(p.x, p.y, p.z);
				answer.state, answer.x, answer.y, answer.cameraDepth, answer.uiUnitsPerYard = W.Project(p.x, p.y, p.z + (p.h or 0));
				answer.reason = nil;
			end
		end
		entries[i] = answer;
	end
	Forget(now);
	return { entries = entries, frameId = W.FrameId() }, nil;
end

local function Call(f, ...)
	local ok, r, e = pcall(f, ...);
	if not ok then
		return Err("INTERNAL_ERROR", tostring(r));
	end
	return r, e;
end

function AZS_GetCombatTextEvents(cursor, limit)
	return Call(GetEvents, cursor, limit);
end

function AZS_ProjectCombatTextAnchors(ids, mode)
	return Call(ProjectIds, ids, mode);
end

function AZS_RegisterCombatTextFrameHandler(fn)
	return W.Register(W.textHandlers, fn, "AZS_RegisterCombatTextFrameHandler");
end
