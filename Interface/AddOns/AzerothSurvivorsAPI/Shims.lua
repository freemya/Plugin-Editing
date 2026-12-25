-- The 1.12 combat chat events (CHAT_MSG_SPELL_*, CHAT_MSG_COMBAT_*) for 1.12 addons (Survivor UI,
-- Survivor Plates: `## Interface: 11200`), written from 3.3.5a's combat log in 1.12's English
-- sentences. 3.3.5a writes the combat log as COMBAT_LOG_EVENT_UNFILTERED; a frame registering one
-- of 1.12's combat chat events registers nothing the client fires. !AzerothSurvivorsCompat's
-- Legacy.lua keeps the frames that register one (AZS_API.CombatListeners, from the first addon on)
-- and gives 1.12 addons the rest of the 1.12 shapes; this file fires each such event to them,
-- here so that CombatText.lua's combat log frame sees each hit first (this addon's .toc).

AZS_API = AZS_API or {};

-- event -> list of frames, in registration order (Legacy.lua's).
local listeners = AZS_API.CombatListeners or {};

-- The stock GetScript, for firing the combat events (a frame's own handler as set): Legacy.lua's
-- from before its wrap, which would look at the stack on every line.
local rawGetScript = AZS_API.RawGetScript or CreateFrame("Frame").GetScript;

local function Fire(ev, message)
	local list = listeners[ev];
	if not list or not list[1] then
		return;
	end
	-- a copy: a handler may unregister itself
	local frames = {};
	for i = 1, table.getn(list) do
		frames[i] = list[i];
	end
	for i = 1, table.getn(frames) do
		local frame = frames[i];
		-- read as a 3.3.5a caller would: this file is not a 1.12 addon's
		local func = rawGetScript(frame, "OnEvent");
		if func then
			local savedThis, savedEvent, s1 = this, event, arg1;
			this, event, arg1 = frame, ev, message;
			local ok, err = pcall(func, frame, ev, message);
			this, event, arg1 = savedThis, savedEvent, s1;
			if not ok and geterrorhandler then
				geterrorhandler()(err);
			end
		end
	end
end

local SCHOOL = { [1] = "Physical", [2] = "Holy", [4] = "Fire", [8] = "Nature", [16] = "Frost", [32] = "Shadow",
	[64] = "Arcane" };

-- COMBATLOG_OBJECT_AFFILIATION_MINE, _TYPE_PET, _TYPE_GUARDIAN, _REACTION_HOSTILE.
local MINE, PET, GUARDIAN, HOSTILE = 0x1, 0x1000, 0x2000, 0x40;

local function Has(flags, bit_)
	return type(flags) == "number" and bit.band(flags, bit_) ~= 0;
end

-- The hero's own pets and guardians (a demon, a treant, a totem's elemental): 1.12's "pet".
local function IsMyPet(flags)
	return Has(flags, MINE) and (Has(flags, PET) or Has(flags, GUARDIAN));
end

-- An amount whole: "%d" casts to a 32-bit C long on Windows and wraps past 2^31, and a hit in
-- endless play runs past it; "%.0f" holds a double whole.
local function Whole(amount)
	return string.format("%.0f", amount or 0);
end

-- "for 50" for physical damage, "for 50 Fire damage" for a school's, as 1.12's spell lines read.
local function Amount(amount, school)
	local name = SCHOOL[tonumber(school) or 1];
	if not name or name == "Physical" then
		return Whole(amount);
	end
	return string.format("%s %s damage", Whole(amount), name);
end

local function Name(n)
	if type(n) ~= "string" or n == "" then
		return UNKNOWN or "Unknown";
	end
	return n;
end

-- The last foes the hero slew (by guid), so the UNIT_DIED after a PARTY_KILL writes no second line.
local slain = {};

-- 3.3.5a's arguments: timestamp, subevent, source guid, name, flags, dest guid, name, flags, then
-- the subevent's own.
local function OnCombatLog(_, ev, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, ...)
	local me = UnitGUID("player");
	local fromMe = srcGUID ~= nil and srcGUID == me;
	local toMe = dstGUID ~= nil and dstGUID == me;
	local fromPet = not fromMe and IsMyPet(srcFlags);
	local src, dst = Name(srcName), Name(dstName);

	if ev == "SWING_DAMAGE" then
		local amount, _, _, _, _, _, critical = ...;
		local verb = critical and "crit" or "hit";
		local verbs = critical and "crits" or "hits";
		if fromMe and not toMe then
			Fire("CHAT_MSG_COMBAT_SELF_HITS", string.format("You %s %s for %s.", verb, dst, Whole(amount)));
		elseif fromPet then
			Fire("CHAT_MSG_COMBAT_PET_HITS", string.format("%s %s %s for %s.", src, verbs, dst, Whole(amount)));
		elseif toMe then
			Fire("CHAT_MSG_COMBAT_CREATURE_VS_SELF_HITS", string.format("%s %s you for %s.", src, verbs, Whole(amount)));
		end
	elseif ev == "SWING_MISSED" then
		if fromMe and not toMe then
			Fire("CHAT_MSG_COMBAT_SELF_MISSES", string.format("You miss %s.", dst));
		elseif fromPet then
			Fire("CHAT_MSG_COMBAT_PET_MISSES", string.format("%s misses %s.", src, dst));
		elseif toMe then
			Fire("CHAT_MSG_COMBAT_CREATURE_VS_SELF_MISSES", string.format("%s misses you.", src));
		end
	elseif ev == "SPELL_DAMAGE" or ev == "RANGE_DAMAGE" then
		local _, spellName, _, amount, _, school, _, _, _, critical = ...;
		local spell = Name(spellName);
		local verbs = critical and "crits" or "hits";
		if fromMe and not toMe then
			Fire("CHAT_MSG_SPELL_SELF_DAMAGE", string.format("Your %s %s %s for %s.", spell, verbs, dst, Amount(amount, school)));
		elseif fromPet then
			Fire("CHAT_MSG_SPELL_PET_DAMAGE", string.format("%s's %s %s %s for %s.", src, spell, verbs, dst, Amount(amount, school)));
		elseif toMe and not fromMe then
			Fire("CHAT_MSG_SPELL_CREATURE_VS_SELF_DAMAGE", string.format("%s's %s %s you for %s.", src, spell, verbs, Amount(amount, school)));
		end
	elseif ev == "SPELL_PERIODIC_DAMAGE" then
		local _, spellName, _, amount, _, school = ...;
		local spell = Name(spellName);
		local kind = SCHOOL[tonumber(school) or 1] or "Physical";
		if fromMe and not toMe then
			Fire("CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE", string.format("%s suffers %s %s damage from your %s.", dst, Whole(amount), kind, spell));
		elseif fromPet then
			Fire("CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE", string.format("%s suffers %s %s damage from %s's %s.", dst, Whole(amount), kind, src, spell));
		elseif toMe and not fromMe then
			Fire("CHAT_MSG_SPELL_PERIODIC_SELF_DAMAGE", string.format("You suffer %s %s damage from %s's %s.", Whole(amount), kind, src, spell));
		end
	elseif ev == "DAMAGE_SHIELD" then
		local _, _, _, amount, _, school = ...;
		if fromMe and not toMe then
			local kind = SCHOOL[tonumber(school) or 1] or "Physical";
			Fire("CHAT_MSG_SPELL_DAMAGESHIELDS_ON_SELF", string.format("You reflect %s %s damage to %s.", Whole(amount), kind, dst));
		end
	elseif ev == "PARTY_KILL" then
		if fromMe and dstGUID then
			slain[dstGUID] = GetTime();
			Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", string.format("You have slain %s!", dst));
		end
	elseif ev == "UNIT_DIED" then
		if dstGUID and slain[dstGUID] then
			slain[dstGUID] = nil;
		elseif Has(dstFlags, HOSTILE) then
			Fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", string.format("%s dies.", dst));
		end
	end
end

local combat = CreateFrame("Frame");
combat:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED");
combat:SetScript("OnEvent", function(self, ev, ...)
	if next(listeners) == nil then
		return;
	end
	OnCombatLog(...);
end);

-- The slain list stays short: a dead foe's UNIT_DIED follows its PARTY_KILL at once.
local sweep = 0;
combat:SetScript("OnUpdate", function(self, elapsed)
	sweep = sweep + elapsed;
	if sweep < 5 then
		return;
	end
	sweep = 0;
	local now = GetTime();
	for guid, at in pairs(slain) do
		if now - at > 5 then
			slain[guid] = nil;
		end
	end
end);
