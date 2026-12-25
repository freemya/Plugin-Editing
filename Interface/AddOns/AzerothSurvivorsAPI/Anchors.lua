-- The addon API's world anchors: AZS_GetWorldAnchors, AZS_ProjectWorldAnchors,
-- AZS_RegisterWorldAnchorFrameHandler and AZS_GetDownedPartyMembers, on what our client knows.
--
-- Anchors that stay put come from the server's lines: the caches (AZSCHESTS, "cache:<id>"), the
-- lairs (AZSLAIRS, "lair:<index>", kept where their guardian slept) and the pings (AZSPING,
-- "ping:<id>"). Anchors that move are units, by their guid as UnitGUID writes it: the bosses up
-- (AZSUNITS), the guardians (AZSLAIRS' ids), the elites (any creature rank above normal), every
-- other creature ("enemy", only when a query names that kind) and the party's heroes; their
-- places are the client's (AZS_UnitWorldPosition and AZS_WorldUnits, survivors_projection.rs), a
-- unit gone keeping its last place a few seconds. "player" is the hero's own unit.
--
-- AZS_GetWorldAnchors(query, cursor, limit) -> { entries, hasMore, nextCursor, snapshotId }
--   query { kinds = { ... }, states = { ... } } (each optional); kinds: cache, guardianLair,
--   guardian, elite, boss, finalBoss, riftBoss, enemy, partyMember, downedPartyMember, ping,
--   localPlayer. A boss up is boss, finalBoss or riftBoss as AZSUNITS' kind says (boss, final, rift).
--   An entry: { anchorId, kind, state, x, y, z, name, attachments, unitId (the guid's low 24
--   bits, as AZSUNITS and AZSLAIRS count them), guid, occupantUnitId and lairIndex (a lair),
--   reviveShare (a friend down) }. States: units alive or dead, a friend down "downed", caches
--   "present", lairs asleep, awake or empty, pings "active". Pages of `limit` (1 to 256, 256 at
--   most); `nextCursor` asks for the next one.
-- AZS_ProjectWorldAnchors(requests) -> { entries, frameId }: a request is { anchorId,
--   attachment = "position" | "overhead", offset = { x, y, z } in yards }; each answer, in the
--   requests' order, is { anchorId, attachment, state = "onScreen" | "offscreen" | "behindCamera" |
--   "unavailable", x, y (WorldFrame units from its bottom-left, onScreen only), uiUnitsPerYard (in
--   WorldFrame units), cameraDepth, playerDistance, worldX, worldY, worldZ, reason }. An anchor
--   with no overhead point (a cache, a lair, a ping) answers its position.
-- AZS_RegisterWorldAnchorFrameHandler(fn): fn() every frame right after the camera has moved
--   (AZS_OnWorldProjected), so frames placed there do not trail it.
-- AZS_GetDownedPartyMembers() -> { { name, unit, guid, anchorId, anchorStatus = "ready" |
--   "unavailable", positionAvailable, x, y, z, reviveShare, mapX, mapY }, ... }
--
-- AZS_OnWorldProjected is a global hook Chests.lua defines and Ping.lua chains; this file chains
-- it again as it loads (after both, its dependency loading first) and runs the frame handlers of
-- this file and CombatText.lua after them.

local Err, Bad = AZSApiMeter.Err, AZSApiMeter.Bad;

AZS_ApiWorld = AZS_ApiWorld or {};
local W = AZS_ApiWorld;

local MAX_PAGE = 256;
local MAX_REQUESTS = 256;
-- How long a unit's last place answers once the client knows it no more, in seconds.
local KEEP_LAST = 5;
-- The order the catalog lists its kinds in.
local KIND_ORDER = { "downedPartyMember", "partyMember", "localPlayer", "finalBoss", "riftBoss", "boss", "guardian", "elite",
	"enemy", "guardianLair", "cache", "ping" };
local KIND_RANK = {};
for i, kind in ipairs(KIND_ORDER) do
	KIND_RANK[kind] = i;
end
local UNIT_KINDS = { boss = "boss", final = "finalBoss", rift = "riftBoss" };

-- ─── the places, a frame at a time ────────────────────────────────────────────────────────────

local memoAt, memo, ratio;
local lastPlace = {};       -- [guid] = { x, y, z, h, at }: a unit's last place known
local forgotAt = 0;         -- GetTime() of the last sweep of lastPlace

local function Fresh()
	local now = GetTime();
	if memoAt ~= now then
		memoAt, memo, ratio = now, {}, nil;
		-- A slain enemy is never asked for again, and every enemy is a new guid: once a second the
		-- places past answering go, or an endless run keeps tens of thousands of them.
		if now - forgotAt >= 1 then
			forgotAt = now;
			for guid, last in pairs(lastPlace) do
				if now - last.at >= KEEP_LAST then
					lastPlace[guid] = nil;
				end
			end
		end
	end
	return now;
end

-- A unit's place: { x, y, z, h, alive, gone, rank, entry }, or nil.
function W.UnitPlace(guid)
	if type(guid) ~= "string" then
		return nil;
	end
	local now = Fresh();
	local m = memo[guid];
	if m ~= nil then
		return m or nil;
	end
	m = false;
	if AZS_UnitWorldPosition then
		local x, y, z, h, alive, gone, rank, entry = AZS_UnitWorldPosition(guid);
		if x then
			m = { x = x, y = y, z = z, h = h or 0, alive = alive and true or false, gone = gone or 0, rank = rank, entry = entry };
			lastPlace[guid] = { x = x, y = y, z = z, h = h or 0, at = now - (gone or 0) };
		end
	end
	if not m then
		local last = lastPlace[guid];
		if last and now - last.at < KEEP_LAST then
			m = { x = last.x, y = last.y, z = last.z, h = last.h, alive = false, gone = now - last.at };
		elseif last then
			lastPlace[guid] = nil;
		end
	end
	memo[guid] = m;
	return m or nil;
end

-- UIParent units to WorldFrame units.
local function Ratio()
	Fresh();
	if not ratio then
		local ui = UIParent and UIParent:GetEffectiveScale() or 1;
		local world = WorldFrame and WorldFrame:GetEffectiveScale() or 1;
		ratio = (world and world > 0) and ui / world or 1;
	end
	return ratio;
end

-- A WoW point on the screen: state, x, y (WorldFrame units, on screen only), depth, a yard's
-- size in WorldFrame units.
function W.Project(x, y, z)
	if not AZS_ProjectWorldPoint then
		return "unavailable";
	end
	local sx, sy, depth, perYard, onScreen = AZS_ProjectWorldPoint(x, y, z);
	if not sx then
		return "behindCamera";
	end
	local k = Ratio();
	if not onScreen then
		return "offscreen", nil, nil, depth, perYard * k;
	end
	return "onScreen", sx * k, sy * k, depth, perYard * k;
end

function W.PlayerDistance(x, y, z)
	local me = W.UnitPlace("player");
	if not me then
		return nil;
	end
	local dx, dy, dz = x - me.x, y - me.y, (z or me.z) - me.z;
	return math.sqrt(dx * dx + dy * dy + dz * dz);
end

local function LowOf(guid)
	return tonumber(string.sub(guid, -6), 16);
end

-- ─── the anchors that stay put ────────────────────────────────────────────────────────────────

local pings = {};           -- [id] = { x, y, z, ends, kind, name }
local lairHomes = {};       -- [index] = { x, y, z, name }

AZS.On("AZSPING", function(msg)
	local f = AZS_Fields(msg or "");
	if f.del then
		pings[tostring(f.del)] = nil;
		return;
	end
	if not f.id then
		return;
	end
	local x, y, z = tonumber(f.x), tonumber(f.y), tonumber(f.z);
	if not (x and y) then
		return;
	end
	pings[tostring(f.id)] = { x = x, y = y, z = z or 0, ends = GetTime() + (tonumber(f.t) or 6), kind = f.k, name = f.n };
end);

-- Where each lair is: where its guardian stood asleep, else where it was first seen.
local function NoteLairs()
	for i, lair in ipairs(AZS_LAIRS or {}) do
		local index = tonumber(lair.index) or i;
		local x, y = tonumber(lair.x), tonumber(lair.y);
		local held = (tonumber(lair.id) or 0) > 0;
		local home = lairHomes[index];
		if held and x and y and (lair.state == "asleep" or not home) then
			lairHomes[index] = { x = x, y = y, z = tonumber(lair.z) or 0, name = lair.name };
		elseif home and held and lair.name and lair.name ~= "" then
			home.name = lair.name;
		end
	end
end
AZS.On("AZSLAIRS", NoteLairs);

-- A new run's lairs and pings are its own; leaving the world forgets every place.
AZS.On("AZSZONE", function()
	pings, lairHomes = {}, {};
end);

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_LEAVING_WORLD");
events:SetScript("OnEvent", function()
	pings, lairHomes, lastPlace = {}, {}, {};
end);

-- The static anchors by id, for the projection: { x, y, z }.
local function StaticPlace(id)
	local kind, key = string.match(id, "^(%a+):(.+)$");
	if kind == "cache" then
		for _, chest in ipairs(AZS_CHESTS or {}) do
			if tostring(chest.id) == key then
				return tonumber(chest.x), tonumber(chest.y), tonumber(chest.z) or 0;
			end
		end
	elseif kind == "lair" then
		local home = lairHomes[tonumber(key)];
		if home then
			return home.x, home.y, home.z;
		end
	elseif kind == "ping" then
		local p = pings[key];
		if p and p.ends > GetTime() then
			return p.x, p.y, p.z;
		end
	end
	return nil;
end

-- ─── the catalog ──────────────────────────────────────────────────────────────────────────────

local function GroupUnits()
	local units = {};
	local raid = GetNumRaidMembers and GetNumRaidMembers() or 0;
	if raid > 0 then
		for i = 1, raid do
			table.insert(units, "raid" .. i);
		end
	else
		for i = 1, (GetNumPartyMembers and GetNumPartyMembers() or 0) do
			table.insert(units, "party" .. i);
		end
	end
	return units;
end

local function DownedNames()
	local down = {};
	for _, f in ipairs(AZS_REVIVE and AZS_REVIVE.friends or {}) do
		if f.name then
			down[tostring(f.name)] = f;
		end
	end
	return down;
end

local function UnitEntry(kind, guid, place, name)
	return { anchorId = guid, kind = kind, state = place.alive and "alive" or "dead", x = place.x, y = place.y, z = place.z,
		name = name, guid = guid, unitId = LowOf(guid), attachments = { "position", "overhead" } };
end

-- Every anchor now; `enemies` adds every other creature.
local function Catalog(enemies)
	local list = {};
	-- The bosses and the guardians by their low guid, and their names.
	local bosses, guardians = {}, {};
	for _, u in ipairs(AZS_UNITS or {}) do
		if tonumber(u.id) then
			bosses[tonumber(u.id)] = { kind = UNIT_KINDS[u.kind] or "boss", name = u.name };
		end
	end
	for _, lair in ipairs(AZS_LAIRS or {}) do
		if (tonumber(lair.id) or 0) > 0 then
			guardians[tonumber(lair.id)] = lair.name;
		end
	end
	local units = AZS_WorldUnits and AZS_WorldUnits(enemies and 0 or 1) or {};
	for _, u in ipairs(units) do
		if not u.player then
			local low = LowOf(u.guid);
			local boss = bosses[low];
			local kind, name;
			if boss then
				kind, name = boss.kind, boss.name;
			elseif guardians[low] then
				kind, name = "guardian", guardians[low];
			elseif (u.rank or 0) >= 3 then
				kind = "boss";
			elseif (u.rank or 0) >= 1 then
				kind = "elite";
			else
				kind = "enemy";
			end
			local entry = UnitEntry(kind, u.guid, u, name or u.name);
			table.insert(list, entry);
		end
	end
	-- The party: a friend down is listed as one.
	local down = DownedNames();
	for _, unit in ipairs(GroupUnits()) do
		local guid, name = UnitGUID(unit), UnitName(unit);
		if guid and name and not UnitIsUnit(unit, "player") then
			local place = W.UnitPlace(guid);
			if place then
				local friend = down[name];
				local entry = UnitEntry(friend and "downedPartyMember" or "partyMember", guid, place, name);
				if friend then
					entry.state = "downed";
					entry.reviveShare = tonumber(friend.share);
				end
				table.insert(list, entry);
			end
		end
	end
	local me = W.UnitPlace("player");
	if me then
		local entry = UnitEntry("localPlayer", "player", me, UnitName("player"));
		entry.guid, entry.unitId = UnitGUID("player"), nil;
		table.insert(list, entry);
	end
	for _, chest in ipairs(AZS_CHESTS or {}) do
		local x, y = tonumber(chest.x), tonumber(chest.y);
		if chest.id and x and y then
			table.insert(list, { anchorId = "cache:" .. tostring(chest.id), kind = "cache", state = "present", x = x, y = y,
				z = tonumber(chest.z) or 0, cacheKind = (tonumber(chest.boss) == 1 and "boss") or (tonumber(chest.boss) == 2 and "cursed")
				or "normal", attachments = { "position" } });
		end
	end
	-- Lairs not placed yet (a run entered again keeps its last line): placed from that line.
	NoteLairs();
	for i, lair in ipairs(AZS_LAIRS or {}) do
		local index = tonumber(lair.index) or i;
		local home = lairHomes[index];
		if home then
			local held = (tonumber(lair.id) or 0) > 0;
			local name = (lair.name and lair.name ~= "" and lair.name) or home.name;
			table.insert(list, { anchorId = "lair:" .. index, kind = "guardianLair", state = held and tostring(lair.state) or "empty",
				x = home.x, y = home.y, z = home.z, name = name, lairIndex = index, occupantUnitId = held and tonumber(lair.id) or nil,
				attachments = { "position" } });
		end
	end
	local now = GetTime();
	for id, p in pairs(pings) do
		if p.ends > now then
			table.insert(list, { anchorId = "ping:" .. id, kind = "ping", state = "active", x = p.x, y = p.y, z = p.z,
				name = p.name, pingKind = p.kind, attachments = { "position" } });
		else
			pings[id] = nil;
		end
	end
	table.sort(list, function(a, b)
		if a.kind ~= b.kind then
			return (KIND_RANK[a.kind] or 99) < (KIND_RANK[b.kind] or 99);
		end
		return a.anchorId < b.anchorId;
	end);
	return list;
end

local catalogAt, catalogs = nil, {};

local function CatalogNow(enemies)
	local now = GetTime();
	if catalogAt ~= now then
		catalogAt, catalogs = now, {};
	end
	local key = enemies and "all" or "special";
	if not catalogs[key] then
		catalogs[key] = Catalog(enemies);
	end
	return catalogs[key];
end

local function StringSet(list, path)
	if list == nil then
		return true, nil;
	end
	if type(list) ~= "table" then
		return false, path;
	end
	local set = {};
	for _, v in ipairs(list) do
		if type(v) ~= "string" then
			return false, path;
		end
		set[v] = true;
	end
	return true, set;
end

local serial = 0;

local function GetAnchors(query, cursor, limit)
	if query ~= nil and type(query) ~= "table" then
		return Bad("query", "query must be a table or nil");
	end
	query = query or {};
	local ok, kinds = StringSet(query.kinds, "query.kinds");
	if not ok then
		return Bad(kinds, "kinds must be a list of strings");
	end
	local okStates, states = StringSet(query.states, "query.states");
	if not okStates then
		return Bad(states, "states must be a list of strings");
	end
	if limit == nil then
		limit = MAX_PAGE;
	end
	if type(limit) ~= "number" or limit < 1 or math.floor(limit) ~= limit then
		return Bad("limit", "limit must be an integer from 1 to " .. MAX_PAGE);
	end
	limit = math.min(limit, MAX_PAGE);
	local from = 0;
	if cursor ~= nil then
		from = type(cursor) == "string" and tonumber(string.match(cursor, "^wa:(%d+)$") or "");
		if not from then
			return Bad("cursor", "not a cursor this API gave");
		end
	end
	if not (UnitExists and UnitExists("player")) then
		return Err("NO_PLAYER", "the local player is not available");
	end
	local enemies = kinds and kinds.enemy;
	local matched = {};
	for _, entry in ipairs(CatalogNow(enemies)) do
		local wanted = (not kinds and entry.kind ~= "enemy" and entry.kind ~= "localPlayer") or (kinds and kinds[entry.kind]);
		if wanted and (not states or states[entry.state]) then
			table.insert(matched, entry);
		end
	end
	local entries = {};
	for i = from + 1, math.min(#matched, from + limit) do
		table.insert(entries, matched[i]);
	end
	serial = serial + 1;
	local more = from + limit < #matched;
	return { entries = entries, hasMore = more, nextCursor = more and ("wa:" .. (from + limit)) or nil,
		snapshotId = "wa" .. serial, total = #matched }, nil;
end

-- ─── the projection ───────────────────────────────────────────────────────────────────────────

-- An anchor's point: x, y, z of its position, and its overhead height (0 for none); nil unknown.
function W.AnchorPoint(id)
	if string.sub(id, 1, 2) == "0x" or id == "player" then
		local place = W.UnitPlace(id);
		if place then
			return place.x, place.y, place.z, place.h or 0;
		end
		return nil;
	end
	local x, y, z = StaticPlace(id);
	if x and y then
		return x, y, z or 0, 0;
	end
	return nil;
end

-- One request's answer.
function W.ProjectOne(request)
	if type(request) ~= "table" or type(request.anchorId) ~= "string" then
		return { state = "unavailable", reason = "invalid_request" };
	end
	local id = request.anchorId;
	local attachment = request.attachment or "position";
	local answer = { anchorId = id, attachment = attachment };
	if attachment ~= "position" and attachment ~= "overhead" then
		answer.state, answer.reason = "unavailable", "unknown_attachment";
		return answer;
	end
	local x, y, z, height = W.AnchorPoint(id);
	if not x then
		answer.state, answer.reason = "unavailable", "unknown_anchor";
		return answer;
	end
	local offset = type(request.offset) == "table" and request.offset or nil;
	if offset then
		x, y, z = x + (tonumber(offset.x) or 0), y + (tonumber(offset.y) or 0), z + (tonumber(offset.z) or 0);
	end
	answer.playerDistance = W.PlayerDistance(x, y, z);
	if attachment == "overhead" then
		z = z + height;
	end
	answer.worldX, answer.worldY, answer.worldZ = x, y, z;
	local state, sx, sy, depth, perYard = W.Project(x, y, z);
	answer.state, answer.x, answer.y, answer.cameraDepth, answer.uiUnitsPerYard = state, sx, sy, depth, perYard;
	return answer;
end

local frameId = 0;

local function ProjectAnchors(requests)
	if type(requests) ~= "table" then
		return Bad("requests", "requests must be a list of tables");
	end
	if #requests > MAX_REQUESTS then
		return Err("RESOURCE_LIMIT", "at most " .. MAX_REQUESTS .. " requests a call", "requests");
	end
	local entries = {};
	for i = 1, #requests do
		entries[i] = W.ProjectOne(requests[i]);
	end
	return { entries = entries, frameId = frameId }, nil;
end

-- ─── the friends down ─────────────────────────────────────────────────────────────────────────

local function Downed()
	local out = {};
	local units = {};
	for _, unit in ipairs(GroupUnits()) do
		local name = UnitName(unit);
		if name then
			units[name] = unit;
		end
	end
	for _, f in ipairs(AZS_REVIVE and AZS_REVIVE.friends or {}) do
		if f.name then
			local name = tostring(f.name);
			local unit = units[name];
			local guid = unit and UnitGUID(unit);
			local place = guid and W.UnitPlace(guid);
			table.insert(out, { name = name, unit = unit, guid = guid, anchorId = guid,
				anchorStatus = place and "ready" or "unavailable", positionAvailable = place and true or false,
				x = place and place.x, y = place and place.y, z = place and place.z, reviveShare = tonumber(f.share),
				mapX = tonumber(f.mx), mapY = tonumber(f.my) });
		end
	end
	return out;
end

-- ─── the frame handlers ───────────────────────────────────────────────────────────────────────

W.worldHandlers = W.worldHandlers or {};
W.textHandlers = W.textHandlers or {};
local failed = {};

-- `fn` into `list` once; true, or nil and an error.
function W.Register(list, fn, name)
	if type(fn) ~= "function" then
		return Bad("handler", name .. " takes a function");
	end
	for _, known in ipairs(list) do
		if known == fn then
			return true, nil;
		end
	end
	table.insert(list, fn);
	return true, nil;
end

local function Unregister(list, fn)
	for i, known in ipairs(list) do
		if known == fn then
			table.remove(list, i);
			return true;
		end
	end
	return false;
end

local running;
local function OnError(err)
	if not failed[running] then
		failed[running] = true;
		return geterrorhandler()(err);
	end
end

local function RunAll(list)
	for i = 1, #list do
		running = list[i];
		xpcall(running, OnError);
	end
	running = nil;
end

local before = AZS_OnWorldProjected;
function AZS_OnWorldProjected()
	if before then
		before();
	end
	frameId = frameId + 1;
	if #W.worldHandlers > 0 then
		RunAll(W.worldHandlers);
	end
	if #W.textHandlers > 0 then
		RunAll(W.textHandlers);
	end
end

function W.FrameId()
	return frameId;
end

-- ─── the API ──────────────────────────────────────────────────────────────────────────────────

local function Call(f, ...)
	local ok, r, e = pcall(f, ...);
	if not ok then
		return Err("INTERNAL_ERROR", tostring(r));
	end
	return r, e;
end

function AZS_GetWorldAnchors(query, cursor, limit)
	return Call(GetAnchors, query, cursor, limit);
end

function AZS_ProjectWorldAnchors(requests)
	return Call(ProjectAnchors, requests);
end

function AZS_RegisterWorldAnchorFrameHandler(fn)
	return W.Register(W.worldHandlers, fn, "AZS_RegisterWorldAnchorFrameHandler");
end

function AZS_UnregisterWorldAnchorFrameHandler(fn)
	return Unregister(W.worldHandlers, fn);
end

function AZS_GetDownedPartyMembers()
	local ok, list = pcall(Downed);
	if not ok then
		return Err("INTERNAL_ERROR", tostring(list));
	end
	return list, nil;
end
