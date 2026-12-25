-- The version 1 meter API on our server's lines: AZS_GetMeterCapabilities, AZS_GetMeterContext,
-- AZS_GetMeterSnapshot, AZS_GetMeterLoadout, the checkpoint calls, and the portrait call, which
-- says it is not supported.
--
-- Our server speaks the meters the HUD shows:
-- AZSMETER (the run's damage), AZSHEAL (its healing), AZSBOSSDMG (the last boss fight's damage),
-- each name,dmg,dps,share,proc and the spell id, and in co-op AZSGROUP, AZSGROUPHEAL and
-- AZSGROUPBOSS, every hero's rows as "Hero: spell" with the hero's class id last. The loadout comes
-- from AZSSPELLS (the abilities), AZSGEAR (the jewelry), the friends' AZSPEER sheets and the
-- talents the hero menu spent (the azsTalents<CLASS> CVar over AZS_TALENT_TREES).
--
-- Each call returns its answer and nil, or nil and an error table { code, message, retryable,
-- retryAfterSeconds, argument, reason } with the API's codes; nothing raises. What our lines
-- cannot answer is refused honestly, and AZS_GetMeterCapabilities().features tells it:
-- - recent windows and checkpoints work off the totals the lines carry: the server tells the meters
--   once a second, so a window is worked out from a history of those totals, kept for 125 run
--   seconds, and a rate inside a second is interpolated (`approximate`, `resolutionSeconds`); a run
--   heard of in the middle (a /reload) has no history before that (`history_not_retained`);
-- - healing is the healing the hero's spells did ("performed"): "received" is not supported;
-- - the boss fight's healing is not kept (period "encounter" is damage only);
-- - a friend's loadout has their abilities and jewelry but not their talents (complete = false);
-- - no portraits; every row is non_proc (our meters do not tell procs apart).
--
-- The ids: a run is Api.lua's AZS_API_RunId() when there is one, else "azs:<session>:<n>", counted
-- up as AZSRUN's clock starts again after an AZSZONE; a hero is "hero:<name>"; a source is
-- "ability:<key>", "talent:<key>", "jewel:<slot>" or "line:<the meter row's name>".
-- AZSApiMeter (below) shares the run, the owner and the meter's line for a spell with Anchors.lua
-- and CombatText.lua.

local L = AZS_L or setmetatable({}, { __index = function(_, key) return key end });

-- The languages our client speaks (AZS_LANGUAGES, the azsLanguage CVar's), as two-letter codes.
local LANGS = {};
for _, lang in ipairs(AZS_LANGUAGES or { { key = "enUS" } }) do
	table.insert(LANGS, string.sub(lang.key, 1, 2));
end

-- What this game supplies of the version 1 contract (see the header).
local FEATURES = {
	liveInstancePosition = false, completeSourceBreakdowns = true, partySourceBreakdowns = true,
	partyHealing = true, performedHealing = true, nativeSourceIcons = true, currentLoadouts = true,
	partyLoadouts = true, retainedPortraits = false, atomicCheckpoints = true,
	nativeRecentWindows = true, localizedMetadata = true,
};

-- The API's error codes: retryable, and after how long.
local ERRS = {
	INVALID_ARGUMENT = { false }, UNSUPPORTED_VERSION = { false }, UNSUPPORTED_QUERY = { false },
	NO_WORLD = { true, 1 }, NO_PLAYER = { true, 0.2 }, NO_RUN = { true, 1 }, RUN_MISMATCH = { false },
	NOT_READY = { true, 0.2 }, NO_PARTY = { true, 1 }, NO_ENCOUNTER = { true, 0.2 },
	UNKNOWN_OWNER = { false }, OWNER_NOT_PRESENT = { true, 1 }, INVALID_CHECKPOINT = { false },
	CHECKPOINT_EXPIRED = { false }, CHECKPOINT_INVALIDATED = { false }, RESOURCE_LIMIT = { false },
	UNKNOWN_PORTRAIT = { false }, ART_NOT_READY = { true, 0.2 }, ART_UNAVAILABLE = { false },
	INTERNAL_ERROR = { true, 1 },
};

-- The class ids (ChrClasses, the packs' monk and demon hunter among them), for a friend's class
-- when no party unit names it: AzerothSurvivors' generated class table.
local function ClassToken(classId)
	local c = AZS_GEN and AZS_GEN.classById and AZS_GEN.classById[tonumber(classId) or 0];
	return c and c.token or nil;
end

-- The lines read, by the key each is kept under; the group ones carry the hero's class id last.
local PREFIX = { AZSMETER = "damage", AZSBOSSDMG = "boss", AZSHEAL = "heal",
	AZSGROUP = "gdamage", AZSGROUPBOSS = "gboss", AZSGROUPHEAL = "gheal" };
local FIELDS = { "name", "dmg", "dps", "share", "proc", "spell" };
local GROUP_FIELDS = { "name", "dmg", "dps", "share", "proc", "spell", "class" };

local QUERY = { apiVersion = 1, runId = 1, metric = 1, healingPerspective = 1, scope = 1, ownerId = 1, period = 1,
	groupBy = 1, windowSeconds = 1, checkpointId = 1 };
local LOADOUT = { apiVersion = 1, runId = 1, ownerId = 1 };

-- The API's limits: a window of 5 to 120 run seconds, 64 checkpoints at once.
local MINW, MAXW, MAXCP = 5, 120, 64;
-- The history's resolution, seconds: the server tells the meters once a second, so a change
-- happened within the second before it was told. The history keeps KEEP run seconds.
local STEP, KEEP = 1, MAXW + 5;
-- A run heard of within this many run seconds of its start is known from its start.
local FRESH = 3;

local SESSION = string.format("%x%03d", time and time() or 0, math.floor(GetTime() * 1000) % 1000);

local M = {
	inWorld = IsLoggedIn and IsLoggedIn() and true or false,
	runs = 0,
	run = nil,
	lastT = nil,
	zoneNew = false,
	seq = 0,
	rows = { damage = {}, boss = {}, heal = {}, gdamage = {}, gboss = {}, gheal = {} },
	-- The boss fights: { n, state = "active" | "completed", start, stop } in run seconds.
	enc = nil,
	encounters = 0,
	-- The meter's line for a spell id, off AZSMETER.
	lineBySpell = {},
	-- The history: a row's amount over the run as knots { t, v } by the row's id (`sid`), from run
	-- second `histFrom` on (`histWhy` says why it is not from the start).
	hist = {},
	histFrom = nil,
	histWhy = "history_not_retained",
	-- The checkpoints made (by id) and how many, the serial of the next, the world's number.
	cps = {},
	ncp = 0,
	serial = 0,
	world = 1,
};

-- ─── small helpers ────────────────────────────────────────────────────────────────────────────

local function Err(code, message, argument, reason)
	local d = ERRS[code];
	local e = { code = code, message = message, retryable = d[1] };
	if d[1] then
		e.retryAfterSeconds = d[2];
	end
	if argument then
		e.argument = argument;
	end
	if reason then
		e.reason = reason;
	end
	return nil, e;
end

local function Bad(path, what)
	return Err("INVALID_ARGUMENT", what or ("invalid " .. path), path);
end

local function IsInt(v)
	return type(v) == "number" and v == v and v >= 0 and v <= 9007199254740991 and math.floor(v) == v;
end

local function IsId(v)
	return type(v) == "string" and v ~= "";
end

local function Copy(v)
	if type(v) ~= "table" then
		return v;
	end
	local out = {};
	for k, x in pairs(v) do
		out[k] = Copy(x);
	end
	return out;
end

-- Bytewise order, whatever the locale.
local function Less(a, b)
	if a == b then
		return false;
	end
	local la, lb = string.len(a), string.len(b);
	for i = 1, math.min(la, lb) do
		local x, y = string.byte(a, i), string.byte(b, i);
		if x ~= y then
			return x < y;
		end
	end
	return la < lb;
end

-- A checkpoint's id is a token: "%", "|" and ":" in a part are written %XX.
local function Esc(s)
	return (string.gsub(tostring(s), "([%%|:])", function(c)
		return string.format("%%%02X", string.byte(c));
	end));
end

local function Unesc(s)
	return (string.gsub(s or "", "%%(%x%x)", function(h)
		return string.char(tonumber(h, 16));
	end));
end

-- `s` split on the one character `sep`, empty pieces kept.
local function Split(s, sep)
	local out, pos = {}, 1;
	while true do
		local i = string.find(s, sep, pos, true);
		if not i then
			table.insert(out, string.sub(s, pos));
			return out;
		end
		table.insert(out, string.sub(s, pos, i - 1));
		pos = i + 1;
	end
end

local function Hash(s)
	local h1, h2 = 5381, 52711;
	for i = 1, string.len(s) do
		local b = string.byte(s, i);
		h1 = (h1 * 33 + b) % 16777213;
		h2 = (h2 * 31 + b) % 16777199;
	end
	return string.format("%06x%06x", h1, h2);
end

-- The request table's first unknown key (bytewise), or `path` for a key that is no string.
local function Unknown(q, declared, path)
	local unknown = {};
	for k in pairs(q) do
		if type(k) ~= "string" then
			return path;
		elseif not declared[k] then
			table.insert(unknown, k);
		end
	end
	if #unknown > 0 then
		table.sort(unknown, Less);
		return path .. "." .. unknown[1];
	end
	return nil;
end

local function Num(v)
	return tonumber(v) or 0;
end

local function Lang()
	return string.sub(AZS_LOCALE or "enUS", 1, 2);
end

local function RunSeconds()
	if AZS_GetRunTime then
		local ok, t = pcall(AZS_GetRunTime);
		if ok and tonumber(t) then
			return tonumber(t);
		end
	end
	return Num(AZS_RUN and AZS_RUN.t);
end

local function Phase()
	if AZS_GetPhase then
		local ok, phase = pcall(AZS_GetPhase);
		if ok and type(phase) == "string" then
			return phase;
		end
	end
	return AZS_RUN and AZS_RUN.ph or "none";
end

local function OwnerOf(name)
	return "hero:" .. tostring(name);
end

local function Icon(path)
	if type(path) == "string" and path ~= "" then
		if not string.find(path, "\\", 1, true) then
			path = "Interface\\Icons\\" .. path;
		end
		return { status = "ready", path = path };
	end
	return { status = "missing", reason = "no_icon" };
end

-- ─── the heroes ───────────────────────────────────────────────────────────────────────────────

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

-- A hero's class token: a party unit of that name, their AZSPEER sheet, else the stock class id.
local function ClassOf(name, classId)
	for _, u in ipairs(GroupUnits()) do
		if UnitName(u) == name then
			local _, token = UnitClass(u);
			if token then
				return token;
			end
		end
	end
	local peer = AZS_PEERS and AZS_PEERS[name];
	if peer and peer.class then
		return string.upper(peer.class);
	end
	return classId and ClassToken(classId) or nil;
end

-- "Hero: spell" as the hero and the spell.
local function SplitGroupName(name)
	local hero, spell = string.match(tostring(name or ""), "^(.-): (.*)$");
	return hero, spell;
end

-- Every hero of the run: ourselves first, then the group meters' heroes and the party's units.
local function Heroes()
	local me = UnitName("player") or "?";
	local _, myClass = UnitClass("player");
	local list = { { id = OwnerOf(me), name = me, classKey = myClass, own = true } };
	local seen = { [me] = list[1] };
	local function Add(name, classId)
		if not name or name == "" then
			return;
		end
		local hero = seen[name];
		if not hero then
			hero = { id = OwnerOf(name), name = name };
			seen[name] = hero;
			table.insert(list, hero);
		end
		hero.classKey = hero.classKey or ClassOf(name, classId);
	end
	for _, key in ipairs({ "gdamage", "gheal", "gboss" }) do
		for _, row in ipairs(M.rows[key]) do
			local hero = SplitGroupName(row.name);
			Add(hero, row.class);
		end
	end
	for _, u in ipairs(GroupUnits()) do
		if UnitExists(u) and not UnitIsUnit(u, "player") then
			Add(UnitName(u));
		end
	end
	return list, seen;
end

local function HeroById(id)
	local list = Heroes();
	for _, hero in ipairs(list) do
		if hero.id == id then
			return hero, list;
		end
	end
	return nil, list;
end

local function Actor(hero)
	return { actorId = hero.id, kind = "hero", name = hero.name, nameLanguageCode = Lang(), state = "present",
		classKey = hero.classKey, portrait = { portraitKey = hero.id, status = "missing", reason = "not_retained" } };
end

-- ─── the sources ──────────────────────────────────────────────────────────────────────────────

-- The talents of a class by the name shown (its language's, and English), and by key.
local talentsByName, talentsByKey = {}, {};

local function Talents(class)
	if not class or talentsByName[class] then
		return talentsByName[class] or {}, talentsByKey[class] or {};
	end
	local byName, byKey = {}, {};
	for tree, list in ipairs(AZS_TALENT_TREES and AZS_TALENT_TREES[class] or {}) do
		for index, talent in ipairs(list) do
			local entry = { talent = talent, tree = tree, index = index };
			byKey[talent.key] = entry;
			byName[talent.name] = entry;
			byName[L[talent.name]] = entry;
		end
	end
	talentsByName[class], talentsByKey[class] = byName, byKey;
	return byName, byKey;
end

local function TalentSource(entry, rank)
	local talent = entry.talent;
	return { sourceKey = "talent:" .. talent.key, kind = "talent", attribution = "owner", name = L[talent.name],
		nameLanguageCode = Lang(), localizationKey = talent.name, talentKey = talent.key, rank = rank,
		spellIds = {}, originSourceKeys = {}, relatedSourceKeys = {}, icon = Icon(talent.icon) };
end

local function SpellName(id)
	return (AZS_SpellName and AZS_SpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or nil;
end

local function AbilitySource(key, id, rank)
	local english, _, icon = nil, nil, nil;
	if GetSpellInfo and tonumber(id) then
		english, _, icon = GetSpellInfo(tonumber(id));
	end
	return { sourceKey = "ability:" .. key, kind = "ability", attribution = "owner", name = SpellName(id) or key,
		nameLanguageCode = Lang(), localizationKey = english, abilityKey = key, rank = tonumber(rank),
		spellIds = { tonumber(id) }, originSourceKeys = {}, relatedSourceKeys = {}, icon = Icon(icon) };
end

local function JewelSource(slot, gear)
	return { sourceKey = "jewel:" .. tostring(slot), kind = "item", attribution = "owner", name = tostring(gear.name or "?"),
		nameLanguageCode = Lang(), itemKey = tostring(gear.bonus or ""), rank = tonumber(gear.amount),
		spellIds = {}, originSourceKeys = {}, relatedSourceKeys = {}, icon = Icon(gear.icon) };
end

-- A hero's abilities as { key, spell, rank } rows: ours from AZSSPELLS, a friend's from AZSPEER.
local function Abilities(hero)
	if hero.own then
		return AZS_SPELLS or {};
	end
	local peer = AZS_PEERS and AZS_PEERS[hero.name];
	return peer and peer.spells or {};
end

local function Jewelry(hero)
	if hero.own then
		return AZS_GEAR or {};
	end
	local peer = AZS_PEERS and AZS_PEERS[hero.name];
	return peer and peer.gear or {};
end

-- The source of a meter row: a talent by its name, else an ability by its spell id, else the
-- row itself.
local function RowSource(hero, name, spell)
	local byName = Talents(hero.classKey);
	local talent = byName[name];
	if talent then
		return TalentSource(talent);
	end
	spell = tonumber(spell);
	if spell and spell > 0 then
		for _, a in ipairs(Abilities(hero)) do
			if tonumber(a.spell) == spell and a.key then
				return AbilitySource(tostring(a.key), spell, a.rank);
			end
		end
	end
	local english, icon;
	if spell and spell > 0 and GetSpellInfo then
		local _, _, path = GetSpellInfo(spell);
		icon = path;
		english = GetSpellInfo(spell);
	end
	return { sourceKey = "line:" .. tostring(name), kind = "other", attribution = "owner", name = tostring(name),
		nameLanguageCode = Lang(), localizationKey = english, spellIds = spell and spell > 0 and { spell } or {},
		originSourceKeys = {}, relatedSourceKeys = {}, icon = Icon(icon) };
end

-- ─── the run, the lines ───────────────────────────────────────────────────────────────────────

-- ─── the history ──────────────────────────────────────────────────────────────────────────────

-- A row's amount over the run, kept as knots { t, v } (`v` the amount told at run second `t`), one
-- where it changed. The server tells the meters once a second, so a change happened within the
-- second before its knot: an amount at a time inside that second is interpolated (`approximate`).
local function Sample(list)
	local now = RunSeconds();
	for _, row in ipairs(list) do
		local v = Num(row.dmg);
		local knots = M.hist[row.sid];
		local last = knots and knots[#knots];
		if last and (v < last.v or now < last.t) then
			-- The meter started over (the next boss fight's) or the clock went back.
			knots, last = nil, nil;
		end
		if not knots then
			knots = {};
			M.hist[row.sid] = knots;
		end
		if not last or v ~= last.v then
			if last and last.t == now then
				last.v = v;
			else
				table.insert(knots, { t = now, v = v });
			end
		end
		-- The last KEEP run seconds, and the last knot before them.
		local keep = now - KEEP;
		while knots[2] and knots[2].t < keep do
			table.remove(knots, 1);
		end
	end
end

-- A row's amount just before run second R, and whether it was worked out inside a second.
local function Before(knots, R)
	if not knots then
		return 0, false;
	end
	local n = #knots;
	local lo, hi = 1, n + 1;
	while lo < hi do
		local mid = math.floor((lo + hi) / 2);
		if knots[mid].t < R then
			lo = mid + 1;
		else
			hi = mid;
		end
	end
	local prev = lo > 1 and knots[lo - 1].v or 0;
	if lo > n then
		return prev, false;
	end
	local e = knots[lo];
	if e.t == R then
		return e.v, false;
	end
	if e.v == prev then
		return prev, false;
	end
	-- The change came within the second before the knot (or after the knot before it).
	local p = e.t - STEP;
	if lo > 1 and knots[lo - 1].t > p then
		p = knots[lo - 1].t;
	end
	if R <= p then
		return prev, false;
	end
	return prev + (e.v - prev) * (R - p) / (e.t - p), true;
end

local function ClearRun()
	for key in pairs(M.rows) do
		M.rows[key] = {};
	end
	M.enc = nil;
	M.lineBySpell = {};
	M.hist, M.histFrom, M.histWhy = {}, nil, "history_not_retained";
end

-- A run begins as the interface hears of it, at run second `t`: the checkpoints of the one before
-- are gone and their quota free again; the history is the run's whole when it is heard of at its
-- start, else it begins here.
local function NewRun(t)
	M.runs = M.runs + 1;
	M.run = "azs:" .. SESSION .. ":" .. M.runs;
	M.encounters = 0;
	M.seq = M.seq + 1;
	ClearRun();
	M.cps, M.ncp = {}, 0;
	M.histFrom = (t and t <= FRESH) and 0 or t;
end

AZS.On("AZSZONE", function()
	M.zoneNew = true;
	M.inWorld = true;
end);

AZS.On("AZSRUN", function(msg)
	M.inWorld = true;
	-- Run.lua read the line first (its handler registered before this one).
	local t = tonumber(AZS_RUN and AZS_RUN.t) or tonumber(string.match(msg or "", "^t=([%d%.]+)"));
	if not M.run or (t and M.lastT and (t + 1 < M.lastT or (M.zoneNew and t < M.lastT))) then
		NewRun(t);
	end
	M.zoneNew = false;
	M.lastT = t or M.lastT;
end);

local function OnMeter(msg, prefix)
	local key = PREFIX[prefix];
	if not key then
		return;
	end
	local list = AZS_List(msg or "", string.sub(key, 1, 1) == "g" and GROUP_FIELDS or FIELDS);
	-- A row's id for the history: its meter, name and spell (a repeat counted).
	local seen = {};
	for _, row in ipairs(list) do
		local base = key .. "|" .. tostring(row.name) .. "|" .. tostring(row.spell);
		seen[base] = (seen[base] or 0) + 1;
		row.sid = seen[base] > 1 and (base .. "#" .. seen[base]) or base;
	end
	M.rows[key] = list;
	Sample(list);
	M.seq = M.seq + 1;
	if key == "damage" then
		local by = {};
		for _, row in ipairs(M.rows.damage) do
			local id = tonumber(row.spell);
			if id and id > 0 and not by[id] then
				by[id] = tostring(row.name);
			end
		end
		M.lineBySpell = by;
	elseif (key == "boss" or key == "gboss") and #M.rows[key] > 0 and not M.enc then
		-- A boss fight fought before this interface loaded: its start is not known.
		M.encounters = M.encounters + 1;
		M.enc = { n = M.encounters, state = "completed" };
	end
end
for prefix in pairs(PREFIX) do
	AZS.On(prefix, OnMeter);
end

-- The boss fights: one starts as a boss comes up, ends as none is.
AZS.On("AZSBOSSES", function()
	local up = false;
	for _, boss in ipairs(AZS_SCHEDULE or {}) do
		up = up or boss.state == "up";
	end
	local now = RunSeconds();
	if up and not (M.enc and M.enc.state == "active") then
		M.encounters = M.encounters + 1;
		M.enc = { n = M.encounters, state = "active", start = now };
	elseif not up and M.enc and M.enc.state == "active" then
		M.enc.state, M.enc.stop = "completed", now;
	end
end);

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("PLAYER_LEAVING_WORLD");
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		M.inWorld = true;
	else
		M.inWorld = false;
		M.run, M.lastT = nil, nil;
		ClearRun();
		-- The world's lifetime ends: its checkpoints with it.
		M.cps, M.ncp = {}, 0;
		M.world = M.world + 1;
	end
end);

-- The run's id: Api.lua's (AZS_API_RunId: the server's own, or its per-run counter on an older
-- server) when it is there, else ours. Both count the run starts the same way.
local function RunId()
	if AZS_API_RunId then
		local ok, id = pcall(AZS_API_RunId);
		if ok and id ~= nil and id ~= "" then
			return M.run and tostring(id) or nil;
		end
	end
	return M.run;
end

-- ─── gates and context ────────────────────────────────────────────────────────────────────────

local function Gate()
	if not M.inWorld then
		return Err("NO_WORLD", "no gameplay world is loaded");
	end
	if UnitExists and not UnitExists("player") then
		return Err("NO_PLAYER", "the local player is not available");
	end
	if not RunId() then
		return Err("NO_RUN", "no run is retained");
	end
	return true;
end

local function Encounter()
	local e = M.enc;
	local out = { encounterId = RunId() .. ":e" .. e.n, startRunSeconds = e.start, bossActorIds = {},
		startFenceId = "f" .. e.n };
	if e.state == "completed" then
		out.state = "completed";
		out.endRunSeconds = e.stop;
		out.endFenceId = "f" .. e.n;
	else
		out.state = "active";
	end
	return out;
end

local function Context(heroes)
	local epoch = RunId() .. ".0";
	local c = { apiVersion = 1, uiSessionId = "u" .. SESSION, runId = RunId(), authorityId = "server",
		counterEpoch = epoch, snapshotId = RunId() .. ":s" .. M.seq, counterRevision = epoch .. ":c" .. M.seq,
		metadataRevision = "m" .. M.seq, languageCode = Lang(), languageRevision = "l." .. Lang(), phase = Phase(),
		asOfRunSeconds = RunSeconds(), localOwnerId = OwnerOf(UnitName("player") or "?"),
		partyState = #heroes > 1 and "party" or "solo" };
	if #heroes > 1 then
		c.partyId = RunId() .. ":party";
	end
	if M.enc then
		c.encounter = Encounter();
	end
	return c;
end

-- ─── the snapshot ─────────────────────────────────────────────────────────────────────────────

-- A rate over run seconds s to e. `approx`: worked out inside the history's resolution.
local function Rate(status, amount, s, e, approx, mode)
	local el = math.max(0, e - s);
	local denom = math.max(1, el);
	local r = { status = status, amount = amount, startRunSeconds = s, endRunSeconds = e, elapsedSeconds = el };
	if status == "ready" then
		if mode == "recent" then
			r.denominatorSeconds = el;
			r.value = amount / el;
		else
			r.denominatorSeconds = denom;
			r.value = amount / denom;
		end
	else
		r.denominatorSeconds = denom;
	end
	r.resolutionSeconds = approx and STEP or 0;
	r.approximate = approx and true or false;
	return r;
end

-- The Stats of amounts `x` ({ pa, since, win, approx }) under the snapshot's clock `w`: A now, the
-- period S to E, the checkpoint's C, the window's R.
local function StatsOf(x, w)
	local s = { periodAmount = x.pa };
	if w.cp then
		s.sinceCheckpointAmount = x.since;
		s.displayAmount = x.since;
	else
		s.displayAmount = x.pa;
	end
	s.periodAverage = Rate("ready", x.pa, w.S, w.E, false);
	if w.cp then
		s.checkpointAverage = Rate("ready", x.since, w.C, w.A, false);
	end
	if w.W == 0 then
		s.recentRate = { status = "not_requested" };
	elseif w.unavailable then
		s.recentRate = { status = "unavailable", startRunSeconds = w.R, endRunSeconds = w.A,
			elapsedSeconds = w.A - w.R, reason = w.unavailable };
	else
		s.windowAmount = x.win;
		if w.A - w.R < 1 then
			s.recentRate = Rate("warming_up", x.win, w.R, w.A, x.approx);
		else
			s.recentRate = Rate("ready", x.win, w.R, w.A, x.approx, "recent");
		end
	end
	if w.W > 0 then
		s.displayRate = Copy(s.recentRate);
	elseif w.cp then
		s.displayRate = Copy(s.checkpointAverage);
	else
		s.displayRate = Copy(s.periodAverage);
	end
	return s;
end

-- The amounts of one meter row under the snapshot's clock `w`: the period's, since the checkpoint,
-- and over the window. A row the meter started over (a new boss fight) since the checkpoint counts
-- from nothing.
local function Amounts(row, amount, w)
	local x = { pa = amount, approx = false };
	local base = w.cp and w.cp.base[row.sid] or 0;
	if base > amount then
		base = 0;
	end
	if w.cp then
		x.since = amount - base;
	end
	if w.W > 0 and not w.unavailable then
		local from = 0;
		if w.cp and w.R == w.C then
			from = base;
		elseif w.R ~= w.S then
			from, x.approx = Before(M.hist[row.sid], w.R);
		end
		x.win = math.min(math.max(0, amount - from), w.cp and x.since or amount);
	end
	return x;
end

-- ─── the checkpoints ──────────────────────────────────────────────────────────────────────────

-- The tag every checkpoint of this game process carries. It lives in a CVar, so it survives a
-- /reload: a checkpoint of the interface before it reads expired, a made-up one invalid.
local fallbackTag = SESSION;

local function ProcessTag()
	if RegisterCVar and GetCVar and SetCVar then
		pcall(RegisterCVar, "azsProcess", "");
		local ok, tag = pcall(GetCVar, "azsProcess");
		if ok and type(tag) == "string" and tag ~= "" then
			return tag;
		end
		tag = string.format("%x.%d", time and time() or 0, math.floor(GetTime() * 1000));
		if pcall(SetCVar, "azsProcess", tag) then
			return tag;
		end
	end
	return fallbackTag;
end

-- A token's parts, or nil for an id this API did not issue.
local function Token(id)
	local f = Split(id, ":");
	if #f ~= 8 or f[1] ~= "azscp1" then
		return nil;
	end
	local payload = f[2] .. ":" .. f[3] .. ":" .. f[4] .. ":" .. f[5] .. ":" .. f[6] .. ":" .. f[7];
	if Hash(ProcessTag() .. "|" .. payload) ~= f[8] then
		return nil;
	end
	return { ui = f[2], serial = f[3], run = Unesc(f[4]), auth = Unesc(f[5]), ep = Unesc(f[6]), world = f[7] };
end

local AUTHORITY = "server";

local function Epoch()
	return RunId() .. ".0";
end

-- Checkpoint `id`, in the contract's order: whether it is ours, its UI session and world, its run,
-- authority and counter epoch, then whether it was released.
local function CheckpointFor(id)
	local tok = Token(id);
	if not tok then
		return Err("INVALID_CHECKPOINT", "not a checkpoint this API issued");
	end
	if tok.ui ~= "u" .. SESSION or tok.world ~= tostring(M.world) then
		return Err("CHECKPOINT_EXPIRED", "its UI session or world has ended");
	end
	if tok.run ~= RunId() then
		return Err("CHECKPOINT_INVALIDATED", "made in another run", nil, "run_changed");
	end
	if tok.auth ~= AUTHORITY then
		return Err("CHECKPOINT_INVALIDATED", "made under another authority", nil, "authority_changed");
	end
	if tok.ep ~= Epoch() then
		return Err("CHECKPOINT_INVALIDATED", "made in another counter epoch", nil, "counter_epoch_changed");
	end
	local cp = M.cps[id];
	if not cp then
		return Err("CHECKPOINT_EXPIRED", "released");
	end
	return cp;
end

local function CheckpointTable(cp)
	return { checkpointId = cp.id, runId = cp.run, uiSessionId = cp.ui, authorityId = cp.auth, counterEpoch = cp.ep,
		atRunSeconds = cp.t, fenceId = "f" .. cp.fence };
end

-- A hero's rows of the meter `key` ("damage", "boss", "heal"): ours, or theirs from the group's.
local function OwnerRows(hero, key)
	if hero.own and #M.rows[key] > 0 then
		return M.rows[key];
	end
	local out = {};
	for _, row in ipairs(M.rows["g" .. key]) do
		local who, spell = SplitGroupName(row.name);
		if who == hero.name then
			table.insert(out, { name = spell, dmg = row.dmg, spell = row.spell, sid = row.sid });
		end
	end
	return out;
end

local function Snapshot(...)
	if select("#", ...) ~= 1 then
		return Bad("arguments", "AZS_GetMeterSnapshot takes one query table");
	end
	local q = ...;
	if type(q) ~= "table" or getmetatable(q) ~= nil then
		return Bad("query", "query must be a plain table");
	end
	local version = rawget(q, "apiVersion");
	if not IsInt(version) then
		return Bad("query.apiVersion", "apiVersion must be an integer");
	end
	local runId = rawget(q, "runId");
	if not IsId(runId) then
		return Bad("query.runId", "runId must be a nonempty string");
	end
	local metric = rawget(q, "metric");
	if metric ~= "damage" and metric ~= "healing" then
		return Bad("query.metric", "metric must be \"damage\" or \"healing\"");
	end
	local persp = rawget(q, "healingPerspective");
	if persp ~= nil then
		if persp ~= "received" and persp ~= "performed" then
			return Bad("query.healingPerspective", "healingPerspective must be \"received\" or \"performed\"");
		end
		if metric == "damage" then
			return Bad("query.healingPerspective", "healingPerspective is for healing only");
		end
	end
	local scope = rawget(q, "scope");
	if scope ~= "self" and scope ~= "party" and scope ~= "owner" then
		return Bad("query.scope", "scope must be \"self\", \"party\" or \"owner\"");
	end
	local ownerId = rawget(q, "ownerId");
	if scope == "owner" then
		if not IsId(ownerId) then
			return Bad("query.ownerId", "ownerId is required for scope \"owner\"");
		end
	elseif ownerId ~= nil then
		return Bad("query.ownerId", "ownerId is for scope \"owner\" only");
	end
	local period = rawget(q, "period");
	if period ~= "run" and period ~= "encounter" then
		return Bad("query.period", "period must be \"run\" or \"encounter\"");
	end
	local groupBy = rawget(q, "groupBy");
	if groupBy ~= "source" and groupBy ~= "owner" and groupBy ~= "actor_source" and groupBy ~= "detail" then
		return Bad("query.groupBy", "groupBy must be \"source\", \"owner\", \"actor_source\" or \"detail\"");
	end
	local W = rawget(q, "windowSeconds");
	if not IsInt(W) or (W ~= 0 and (W < 5 or W > 120)) then
		return Bad("query.windowSeconds", "windowSeconds must be 0 or an integer from 5 to 120");
	end
	local cpId = rawget(q, "checkpointId");
	if cpId ~= nil and not IsId(cpId) then
		return Bad("query.checkpointId", "checkpointId must be a nonempty string");
	end
	local unknown = Unknown(q, QUERY, "query");
	if unknown then
		return Bad(unknown, "unknown request key");
	end
	if version ~= 1 then
		return Err("UNSUPPORTED_VERSION", "only apiVersion 1 is supported", "query.apiVersion");
	end
	if metric == "healing" and not persp then
		persp = "performed";
	end
	local F = FEATURES;
	if (scope ~= "self" and not F.partySourceBreakdowns)
		or (metric == "healing" and scope ~= "self" and not F.partyHealing)
		or persp == "received"
		or (metric == "healing" and period == "encounter")
		or (W > 0 and not F.nativeRecentWindows) or (cpId and not F.atomicCheckpoints) then
		return Err("UNSUPPORTED_QUERY", "this query is not supported");
	end
	local ok, e = Gate();
	if not ok then
		return nil, e;
	end
	if runId ~= RunId() then
		return Err("RUN_MISMATCH", "runId is not the retained run");
	end
	local heroes = Heroes();
	local owners = {};
	if scope == "self" then
		owners = { heroes[1] };
	elseif scope == "party" then
		if #heroes < 2 then
			return Err("NO_PARTY", "this run has no party");
		end
		owners = heroes;
	else
		local hero = HeroById(ownerId);
		if not hero then
			return Err("UNKNOWN_OWNER", "not a hero of this run");
		end
		owners = { hero };
	end
	if period == "encounter" and not M.enc then
		return Err("NO_ENCOUNTER", "no boss encounter in this run yet");
	end
	local cp;
	if cpId then
		cp, e = CheckpointFor(cpId);
		if not cp then
			return nil, e;
		end
	end
	-- The clock: A now, the period S to E, the checkpoint's C, the window from R.
	local now = RunSeconds();
	local w = { S = 0, E = now, A = now, W = W, cp = cp };
	if period == "encounter" then
		w.S = M.enc.start or 0;
		w.E = M.enc.stop or now;
	end
	if cp then
		w.C = cp.t;
	end
	if W > 0 then
		w.R = w.S;
		if w.A - W > w.R then
			w.R = w.A - W;
		end
		if cp and cp.t > w.R then
			w.R = cp.t;
		end
		-- Before the history begins (a run heard of in the middle) the window is not known.
		if not ((cp and w.R == cp.t) or w.R == w.S) and (M.histFrom == nil or w.R < M.histFrom) then
			w.unavailable = M.histWhy;
		end
	end
	local key = metric == "healing" and "heal" or (period == "encounter" and "boss" or "damage");
	local ns = RunId() .. "|" .. metric .. "|" .. (persp or "-") .. "|" .. period;
	if period == "encounter" then
		ns = ns .. ":" .. M.enc.n;
	end
	-- The leaves: one a meter row of each hero chosen.
	local leaves, sources, actors = {}, {}, {};
	local total, tie = { pa = 0, since = 0, win = 0, approx = false }, 0;
	local ownerIds = {};
	for _, hero in ipairs(owners) do
		table.insert(ownerIds, hero.id);
		actors[hero.id] = Actor(hero);
		local used = {};
		for _, row in ipairs(OwnerRows(hero, key)) do
			local amount = Num(row.dmg);
			if amount > 0 then
				local source = RowSource(hero, tostring(row.name), row.spell);
				-- Two rows under one name keep two sources.
				if used[source.sourceKey] then
					source.sourceKey = source.sourceKey .. "#" .. (tie + 1);
				end
				used[source.sourceKey] = true;
				sources[source.sourceKey] = source;
				tie = tie + 1;
				local x = Amounts(row, amount, w);
				table.insert(leaves, { rowId = ns .. "|c|" .. hero.id .. "." .. tie, ownerId = hero.id, actorId = hero.id,
					sourceKey = source.sourceKey, nativeProc = false, originSourceKeys = {}, tieOrder = tie, x = x });
				total.pa = total.pa + x.pa;
				total.since = total.since + (x.since or 0);
				total.win = total.win + (x.win or 0);
				total.approx = total.approx or x.approx;
			end
		end
	end
	local totals = StatsOf(total, w);
	local contributions = {};
	for _, c in ipairs(leaves) do
		local out = StatsOf(c.x, w);
		for k, v in pairs(c) do
			if k ~= "x" then
				out[k] = Copy(v);
			end
		end
		out.periodicity = "unknown";
		out.reflection = "not_reflected";
		out.schoolState = "unknown";
		out.creditKind = metric == "healing" and "health_restored" or "health_damage";
		out.sourceOwnerState = "known";
		out.sourceOwnerId = c.ownerId;
		out.share = totals.displayAmount > 0 and out.displayAmount / totals.displayAmount or 0;
		c.out = out;
		table.insert(contributions, out);
	end
	-- The display grouping.
	local groups, glist = {}, {};
	for _, c in ipairs(leaves) do
		local gkey;
		if groupBy == "detail" then
			gkey = c.rowId;
		elseif groupBy == "actor_source" then
			gkey = ns .. "|actor_source|" .. c.ownerId .. "|" .. c.actorId .. "|" .. c.sourceKey .. "|false";
		elseif groupBy == "source" then
			gkey = ns .. "|source|" .. c.ownerId .. "|" .. c.sourceKey .. "|false";
		else
			gkey = ns .. "|owner|" .. c.ownerId;
		end
		local g = groups[gkey];
		if not g then
			g = { rowId = gkey, ownerId = c.ownerId, members = {}, tieOrder = c.tieOrder,
				x = { pa = 0, since = 0, win = 0, approx = false } };
			if groupBy == "actor_source" then
				g.actorId, g.sourceKey = c.actorId, c.sourceKey;
			elseif groupBy == "source" then
				g.sourceKey = c.sourceKey;
			end
			groups[gkey] = g;
			table.insert(glist, g);
		end
		table.insert(g.members, c);
		g.x.pa = g.x.pa + c.x.pa;
		g.x.since = g.x.since + (c.x.since or 0);
		g.x.win = g.x.win + (c.x.win or 0);
		g.x.approx = g.x.approx or c.x.approx;
	end
	local rows, maxRow = {}, 0;
	for _, g in ipairs(glist) do
		local row;
		if groupBy == "detail" then
			row = Copy(g.members[1].out);
		else
			row = StatsOf(g.x, w);
			row.rowId, row.ownerId, row.tieOrder = g.rowId, g.ownerId, g.tieOrder;
			if g.sourceKey then
				row.sourceKey, row.nativeProc = g.sourceKey, false;
			end
			if g.actorId then
				row.actorId = g.actorId;
			end
		end
		-- A row with nothing to show (nothing since the checkpoint) is left out.
		if row.displayAmount > 0 then
			row.memberIds = {};
			for _, c in ipairs(g.members) do
				table.insert(row.memberIds, c.rowId);
			end
			row.procClassification = "non_proc";
			row.share = totals.displayAmount > 0 and row.displayAmount / totals.displayAmount or 0;
			maxRow = math.max(maxRow, row.displayAmount);
			table.insert(rows, row);
		end
	end
	table.sort(rows, function(x, y)
		if x.displayAmount ~= y.displayAmount then
			return x.displayAmount > y.displayAmount;
		end
		return x.tieOrder < y.tieOrder;
	end);
	for i, row in ipairs(rows) do
		row.rank = i;
	end
	local per = { kind = period, startRunSeconds = w.S, endRunSeconds = w.E, elapsedSeconds = math.max(0, w.E - w.S) };
	if period == "encounter" then
		per.encounter = Encounter();
	end
	local out = { apiVersion = 1, status = #rows == 0 and "ready_empty" or "ready", complete = true, context = Context(heroes),
		query = { apiVersion = 1, runId = runId, metric = metric, scope = scope, period = period, groupBy = groupBy,
			windowSeconds = W, healingPerspective = persp, ownerId = ownerId, checkpointId = cpId },
		ownerIds = ownerIds, period = per, totals = totals, contributions = contributions, rows = rows,
		maxRowAmount = maxRow, sources = sources, actors = actors, amountBasis = cp and "checkpoint" or "period" };
	if cp then
		out.checkpoint = CheckpointTable(cp);
	end
	return out, nil;
end

-- ─── the loadout ──────────────────────────────────────────────────────────────────────────────

-- The ranks the hero menu spent for `class` (azsTalents<CLASS>: a digit a talent, trees split by
-- "-"), as { tree, index, rank } with a rank above 0.
local function SpentTalents(class)
	local out = {};
	if not class then
		return out;
	end
	if RegisterCVar then
		pcall(RegisterCVar, "azsTalents" .. class, "");
	end
	local ok, saved = pcall(GetCVar, "azsTalents" .. class);
	if not ok or type(saved) ~= "string" then
		return out;
	end
	local tree = 1;
	for part in string.gmatch(saved .. "-", "([^-]*)-") do
		for index = 1, string.len(part) do
			local rank = tonumber(string.sub(part, index, index)) or 0;
			if rank > 0 then
				table.insert(out, { tree = tree, index = index, rank = rank });
			end
		end
		tree = tree + 1;
	end
	return out;
end

local function Loadout(...)
	if select("#", ...) ~= 1 then
		return Bad("arguments", "AZS_GetMeterLoadout takes one query table");
	end
	local q = ...;
	if type(q) ~= "table" or getmetatable(q) ~= nil then
		return Bad("query", "query must be a plain table");
	end
	local version = rawget(q, "apiVersion");
	if not IsInt(version) then
		return Bad("query.apiVersion", "apiVersion must be an integer");
	end
	local runId = rawget(q, "runId");
	if not IsId(runId) then
		return Bad("query.runId", "runId must be a nonempty string");
	end
	local ownerId = rawget(q, "ownerId");
	if ownerId ~= nil and not IsId(ownerId) then
		return Bad("query.ownerId", "ownerId must be a nonempty string");
	end
	local unknown = Unknown(q, LOADOUT, "query");
	if unknown then
		return Bad(unknown, "unknown request key");
	end
	if version ~= 1 then
		return Err("UNSUPPORTED_VERSION", "only apiVersion 1 is supported", "query.apiVersion");
	end
	local ok, e = Gate();
	if not ok then
		return nil, e;
	end
	if runId ~= RunId() then
		return Err("RUN_MISMATCH", "runId is not the retained run");
	end
	local hero, heroes = HeroById(ownerId or OwnerOf(UnitName("player") or "?"));
	if not hero then
		return Err("UNKNOWN_OWNER", "not a hero of this run");
	end
	local sources = {};
	local abilities, talents, jewelry = {}, {}, {};
	for index, a in ipairs(Abilities(hero)) do
		if a.key and tonumber(a.spell) then
			local source = AbilitySource(tostring(a.key), a.spell, a.rank);
			sources[source.sourceKey] = source;
			table.insert(abilities, { sourceKey = source.sourceKey, learned = true, selected = true, passive = false,
				rank = tonumber(a.rank), slotId = index, effectSourceKeys = {} });
		end
	end
	if hero.own then
		local _, byKey = Talents(hero.classKey);
		local trees = AZS_TALENT_TREES and AZS_TALENT_TREES[hero.classKey] or {};
		for _, spent in ipairs(SpentTalents(hero.classKey)) do
			local talent = trees[spent.tree] and trees[spent.tree][spent.index];
			if talent and byKey[talent.key] then
				local rank = math.min(spent.rank, tonumber(talent.ranks) or spent.rank);
				local source = TalentSource(byKey[talent.key], rank);
				sources[source.sourceKey] = source;
				table.insert(talents, { sourceKey = source.sourceKey, rank = rank,
					treeKey = hero.classKey .. ":tree" .. (spent.tree - 1), effectSourceKeys = {}, modifiedSourceKeys = {} });
			end
		end
	end
	for index, gear in ipairs(Jewelry(hero)) do
		local slot = gear.slot or index;
		local source = JewelSource(slot, gear);
		sources[source.sourceKey] = source;
		table.insert(jewelry, { itemInstanceKey = "gear:" .. tostring(slot) .. ":" .. tostring(gear.bonus or ""),
			sourceKey = source.sourceKey, category = tostring(slot), slotId = tonumber(slot) or index, effectSourceKeys = {} });
	end
	table.sort(talents, function(x, y)
		if x.treeKey ~= y.treeKey then
			return Less(x.treeKey, y.treeKey);
		end
		return Less(x.sourceKey, y.sourceKey);
	end);
	return { apiVersion = 1, complete = hero.own and true or false, context = Context(heroes), ownerId = hero.id,
		loadoutRevision = "l" .. M.seq, equipment = {}, abilities = abilities, talents = talents, runJewelry = jewelry,
		sources = sources, actors = { [hero.id] = Actor(hero) } }, nil;
end

-- ─── the API ──────────────────────────────────────────────────────────────────────────────────

-- `f` on the arguments, a raised error an INTERNAL_ERROR rather than a raised one.
local function Call(f, ...)
	local ok, r, e = pcall(f, ...);
	if not ok then
		return Err("INTERNAL_ERROR", tostring(r));
	end
	return r, e;
end

function AZS_GetMeterCapabilities(...)
	if select("#", ...) ~= 0 then
		return Bad("arguments", "AZS_GetMeterCapabilities takes no arguments");
	end
	local lang = Lang();
	local features = Copy(FEATURES);
	features.liveInstancePosition = AZS_GetPlayerPosition ~= nil;
	return { apiVersion = 1, apiMinor = 0, uiSessionId = "u" .. SESSION, languageCode = lang, languageRevision = "l." .. lang,
		metrics = { "damage", "healing" }, healingPerspectives = { "performed" },
		scopes = { "self", "party", "owner" }, periods = { "run", "encounter" },
		groupings = { "source", "owner", "actor_source", "detail" }, minWindowSeconds = MINW, maxWindowSeconds = MAXW,
		historyResolutionSeconds = STEP, historyRetentionSeconds = MAXW, maxCheckpoints = MAXCP,
		languageCodes = Copy(LANGS), features = features }, nil;
end

function AZS_GetMeterContext(...)
	if select("#", ...) ~= 0 then
		return Bad("arguments", "AZS_GetMeterContext takes no arguments");
	end
	return Call(function()
		local ok, e = Gate();
		if not ok then
			return nil, e;
		end
		return Context((Heroes())), nil;
	end);
end

function AZS_GetMeterSnapshot(...)
	return Call(Snapshot, ...);
end

function AZS_GetMeterLoadout(...)
	return Call(Loadout, ...);
end

-- A checkpoint: every meter row's amount now, to count from. All the scopes are in one capture.
local function CreateCheckpoint(...)
	if select("#", ...) ~= 1 then
		return Bad("arguments", "AZS_CreateMeterCheckpoint takes the run id alone");
	end
	local runId = ...;
	if not IsId(runId) then
		return Bad("runId", "runId must be a nonempty string");
	end
	if not FEATURES.atomicCheckpoints then
		return Err("UNSUPPORTED_QUERY", "checkpoints are not supported");
	end
	local ok, e = Gate();
	if not ok then
		return nil, e;
	end
	if runId ~= RunId() then
		return Err("RUN_MISMATCH", "runId is not the retained run");
	end
	if M.ncp >= MAXCP then
		return Err("RESOURCE_LIMIT", MAXCP .. " checkpoints are active: release one first");
	end
	M.serial = M.serial + 1;
	local ui, run, epoch = "u" .. SESSION, RunId(), Epoch();
	local payload = ui .. ":" .. M.serial .. ":" .. Esc(run) .. ":" .. Esc(AUTHORITY) .. ":" .. Esc(epoch) .. ":" .. M.world;
	local id = "azscp1:" .. payload .. ":" .. Hash(ProcessTag() .. "|" .. payload);
	local cp = { id = id, run = run, auth = AUTHORITY, ep = epoch, ui = ui, t = RunSeconds(), fence = M.seq, base = {} };
	for _, list in pairs(M.rows) do
		for _, row in ipairs(list) do
			cp.base[row.sid] = Num(row.dmg);
		end
	end
	M.cps[id] = cp;
	M.ncp = M.ncp + 1;
	return CheckpointTable(cp), nil;
end

local function ReleaseCheckpoint(...)
	if select("#", ...) ~= 1 then
		return Bad("arguments", "AZS_ReleaseMeterCheckpoint takes the checkpoint id alone");
	end
	local id = ...;
	if not IsId(id) then
		return Bad("checkpointId", "checkpointId must be a nonempty string");
	end
	if not FEATURES.atomicCheckpoints then
		return Err("UNSUPPORTED_QUERY", "checkpoints are not supported");
	end
	if not Token(id) then
		return Err("INVALID_CHECKPOINT", "not a checkpoint this API issued");
	end
	if M.cps[id] then
		M.cps[id] = nil;
		M.ncp = M.ncp - 1;
	end
	return true, nil;
end

function AZS_CreateMeterCheckpoint(...)
	return Call(CreateCheckpoint, ...);
end

function AZS_ReleaseMeterCheckpoint(...)
	return Call(ReleaseCheckpoint, ...);
end

function AZS_SetMeterPortrait()
	return Err("UNSUPPORTED_QUERY", "portraits are not supported");
end

-- For Anchors.lua and CombatText.lua: the run, our owner id, the meter's line for a spell id.
AZSApiMeter = {
	RunId = function()
		return RunId();
	end,
	LocalOwnerId = function()
		return OwnerOf(UnitName("player") or "?");
	end,
	OwnerOf = OwnerOf,
	LineForSpell = function(id)
		return M.lineBySpell[tonumber(id) or -1];
	end,
	Err = Err,
	Bad = Bad,
};
