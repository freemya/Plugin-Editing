-- The run's units and the hero's numbers off the server's lines: the hero's power meters and
-- stats, the bosses up, what weighs on them, the cursed chest's hexes, the hero's buffs, the
-- other heroes' sheets, the jewelry worn and the chests on the map.

AZS_DEBUFFS = {};

-- No buff icons at the top right: the run's buffs speak through its spells and jewelry.
local buffHider = CreateFrame("Frame");
buffHider:Hide();
for _, name in ipairs({ "BuffFrame", "TemporaryEnchantFrame", "ConsolidatedBuffs" }) do
	local frame = _G[name];
	if frame then
		frame:SetParent(buffHider);
	end
end

AZS.On("AZSPOWER", function(msg)
	-- The meters the hero's spells keep (rage, combo, shards); the UI's crystals read them.
	AZS_POWER = AZS_Fields(msg);
end);

AZS.On("AZSSTATS", function(msg)
	AZS_RUNSTATS = AZS_Fields(msg);
	if AZSInspect and AZSInspect:IsShown() then
		AZSInspect:RefreshStats();
	end
end);

-- A unit plays one animation once (a companion's attack, cast, coming or going: its pack's `animations`): its
-- model plays it here, past the gate that drops one-shot emotes in combat, as the dodge's does (AZSDODGE). A
-- model without that animation plays its stand.
AZS.On("AZSANIM", function(msg)
	local guid, anim = string.match(msg or "", "^(0x%x+);(%d+)$");
	if guid and AZS_PlayAnim then
		AZS_PlayAnim(guid, tonumber(anim));
	end
end);

AZS.On("AZSUNITS", function(msg)
	AZS_UNITS = AZS_List(msg, { "kind", "id", "name", "hp", "hpm", "state" }, { hp = "rawHp", hpm = "rawHpm" });
end);

AZS.On("AZSDEBUFFS", function(msg)
	-- what weighs on the bosses and lair guardians up, `secs` left as of now; `icon` is the file under
	-- Interface\Icons the server names (empty: the spell's own icon)
	AZS_DEBUFFS = AZS_List(msg, { "id", "spell", "stacks", "secs", "name", "duration", "ends", "permanent", "dispel", "icon" });
	AZS_DEBUFFS_AT = GetTime();
end);

AZS.On("AZSTOMBS", function(msg)
	-- the Frost Tomb stacks on the enemies near: `icon,most` first (the icon file under Interface\Icons,
	-- the stacks that make one full), then `id,stacks,ends` each by the low 24 bits of the enemy's guid;
	-- empty while there are none
	local head, rest = string.match(msg or "", "^([^;]*);?(.*)$");
	local icon, most = string.match(head or "", "^([^,]*),?(%d*)$");
	local rows = {};
	for _, t in ipairs(AZS_List(rest or "", { "id", "stacks", "ends" })) do
		rows[t.id] = t;
	end
	AZS_TOMBS = { icon = icon or "", most = tonumber(most) or 0, rows = rows };
end);

AZS.On("AZSHEX", function(msg)
	AZS_HEXES = AZS_List(msg, { "key", "until", "secs", "pct" });
end);

-- A dungeon run's keys: `held` for one won, `boss` for a key boss still to fall before the run's
-- clock reads `until` (of `secs` in all); empty for none.
AZS.On("AZSKEYS", function(msg)
	AZS_KEYS = AZS_List(msg, { "kind", "key", "until", "secs" });
end);

AZS.On("AZSBUFFS", function(msg)
	AZS_BUFFS = AZS_List(msg, { "spell", "left", "stacks" });
	for _, buff in ipairs(AZS_BUFFS) do
		buff.stacks = tonumber(buff.stacks) or 1;
	end
	AZS_BUFFS_UPDATED = GetTime();
end);

AZS.On("AZSPLAYERBUFFS", function(msg)
	AZS_PLAYER_BUFFS = AZS_List(msg, { "key", "stacks", "ends", "duration", "icon", "name" });
	AZS_PLAYER_BUFFS_UPDATED = GetTime();
	if AZS_RefreshPlayerBuffs then AZS_RefreshPlayerBuffs(); end
end);

AZS.On("AZSPEER", function(msg)
	AZS_SetPeer(msg);
end);

function AZS.ParseJewelry(msg)
	return AZS_List(msg, { "slot", "rarity", "bonus", "amount", "icon", "name", "text" });
end

AZS.On("AZSGEAR", function(msg)
	AZS_GEAR = AZS.ParseJewelry(msg);
	AZS_UpdateGearRow();
	if AZSInspect and AZSInspect:IsShown() and AZSInspect.unit == "player" then
		AZSInspect:Refresh();
	end
end);

-- The armor and weapons the run's gear bonuses come from, a row a slot (the character window's
-- paper doll); never sent while the hero wears none.
function AZS.ParseArmor(msg)
	return AZS_List(msg, {
		"slot", "rarity", "stars", "icon", "name", "set", "stats",
		"ilvl", "kind", "implicit", "affixes", "setTier", "setCount", "setTwo", "setFour",
	});
end

AZS.On("AZSARMOR", function(msg)
	AZS_ARMOR = AZS.ParseArmor(msg);
	if AZSInspect and AZSInspect:IsShown() and AZSInspect.unit == "player" then
		AZSInspect:Refresh();
	end
end);

AZS.On("AZSPOWERS", function(msg)
	AZS_POWERS = AZS_List(msg, { "name", "text" });
	if AZSInspect and AZSInspect:IsShown() and AZSInspect.unit == "player" then
		AZSInspect:Refresh();
	end
end);

AZS.On("AZSCHESTS", function(msg)
	AZS_CHESTS = AZS_List(msg, { "id", "x", "y", "z", "mx", "my", "boss" });
	AZS_UpdateChestPins();
end);
