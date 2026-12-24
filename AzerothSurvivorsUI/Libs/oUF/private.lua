local _, ns = ...
local Private = ns.oUF.Private

function Private.argcheck(value, num, ...)
	assert(type(num) == 'number', "Bad argument #2 to 'argcheck' (number expected, got " .. type(num) .. ')')

	for i = 1, select('#', ...) do
		if(type(value) == select(i, ...)) then return end
	end

	local types = string.join(', ', ...)
	local name = debugstack(2,2,0):match(": in function [`<](.-)['>]")
	error(string.format("Bad argument #%d to '%s' (%s expected, got %s)", num, name, types, type(value)), 3)
end

function Private.print(...)
	print('|cff33ff99oUF:|r', ...)
end

function Private.error(...)
	Private.print('|cffff0000Error:|r ' .. string.format(...))
end

function Private.nierror(...)
	return geterrorhandler()(...)
end

function Private.unitExists(unit)
	return unit and (UnitExists(unit) or ShowBossFrameWhenUninteractable(unit))
end

local validator = CreateFrame('Frame')

-- 3.3.5a port: IsEventRegistered names no unit on this client (that came with unit events in
-- 7.x), so a unit token is checked against the ones the client knows.
local unitBases = { 'player', 'pet', 'target', 'focus', 'mouseover', 'vehicle', 'npc', 'none' }
local unitIndexed = { 'party%d', 'partypet%d', 'raid%d+', 'raidpet%d+', 'arena%d', 'arenapet%d', 'boss%d' }

local isKnownUnit = function(unit)
	local base = string.gsub(unit:lower(), 'target$', '')
	while (string.find(base, 'target$')) do
		base = string.gsub(base, 'target$', '')
	end
	if (base == '') then return true end -- 'target', 'targettarget'
	for _, token in next, unitBases do
		if (base == token) then return true end
	end
	for _, pattern in next, unitIndexed do
		if (string.find(base, '^' .. pattern .. '$')) then return true end
	end
end

function Private.validateUnit(unit)
	local isOK, _ = pcall(validator.RegisterUnitEvent, validator, 'UNIT_HEALTH', unit)
	if(isOK) then
		local unitArg = select(2, validator:IsEventRegistered('UNIT_HEALTH'))
		validator:UnregisterEvent('UNIT_HEALTH')

		if (unitArg ~= nil) then
			return not not unitArg
		end
		return type(unit) == 'string' and isKnownUnit(unit) or false
	end
end

local selectionTypes = {
	[ 0] = 0,
	[ 1] = 1,
	[ 2] = 2,
	[ 3] = 3,
	[ 4] = 4,
	[ 5] = 5,
	[ 6] = 6,
	[ 7] = 7,
	[ 8] = 8,
	[ 9] = 9,
	-- [10] = 10, -- unavailable to players
	-- [11] = 11, -- unavailable to players
	-- [12] = 12, -- inconsistent due to bugs and its reliance on cvars
	[13] = 13,
}

function Private.unitSelectionType(unit, considerHostile)
	if(considerHostile and UnitThreatSituation('player', unit)) then
		return 0
	else
		return selectionTypes[UnitSelectionType(unit, true)]
	end
end

function Private.xpcall(func, ...)
	return xpcall(func, Private.nierror, ...)
end

function Private.validateEvent(event)
	local isOK = xpcall(validator.RegisterEvent, Private.nierror, validator, event)
	if(isOK) then
		validator:UnregisterEvent(event)
	end

	return isOK
end

function Private.isUnitEvent(event, unit)
	local isOK = pcall(validator.RegisterUnitEvent, validator, event, unit)
	if(isOK) then
		validator:UnregisterEvent(event)
	end

	return isOK
end
