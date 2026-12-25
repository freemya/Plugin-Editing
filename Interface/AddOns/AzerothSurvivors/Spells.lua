-- The hero's spells: their names and tooltips with the numbers they cast with now, and the spell
-- bar with each one's rank and cooldown.

local L = AZS_L;

-- What each of the hero's spells does with the numbers it casts with now (the server's
-- AZSSPELLTIP, by spell key): the tooltip of such a spell shows this in place of the stock text,
-- which knows nothing of our damage, areas or durations.
AZS_SPELLTIPS = {};

-- The spell id the action bar shows each of those spells as while a set's form holds (a fusion's
-- "Frostfire Breath"), by spell key: the button's tooltip carries the form's name, not the spell's.
-- The server tells it with the tip (`form=`) and leaves it out once the form is gone.
AZS_SPELLFORMS = {};

-- What a friend's spells do with the numbers they cast with (the server's AZSPEERTIP), by the
-- friend's hero name and the spell's key: the tooltip of their spell in the inspect window.
local peerTips = {};

function AZS_PeerTip(name, key)
	local tips = peerTips[name or ""];
	return tips and tips[key or ""];
end

-- A hero's spell tooltip: the spell's name, its rank and what it does with the numbers it casts with.
local function ShowTip(tooltip, spell, name, rank, text)
	tooltip:ClearLines();
	tooltip:AddLine(AZS_SpellName(spell) or name, 1, 1, 1);
	if rank > 0 then
		tooltip:AddLine(string.format(L["Rank %d"], rank), 0.6, 0.6, 0.6);
	end
	-- a fusion's tip is one line a share: the server joins them with a literal \n (a chat line has no break)
	for line in string.gmatch(text .. "\n", "(.-)\n") do
		tooltip:AddLine(line, 1, 0.82, 0, true);
	end
	tooltip:Show();
end

GameTooltip:HookScript("OnTooltipSetSpell", function(self)
	-- this client's tooltip has no GetSpell: a spell's tooltip opens with its name
	local name = self.GetSpell and self:GetSpell();
	if not name and GameTooltipTextLeft1 then
		name = GameTooltipTextLeft1:GetText();
	end
	if not name then
		return;
	end
	-- another hero's spell in the inspect window: the text its hero's server told, in place of the
	-- stock one, which knows nothing of this game (a spell not told yet keeps the stock text)
	local owner = self:GetOwner();
	if owner and owner.spellID and AZSInspect and AZSInspect.unit ~= "player" then
		if AZSInspect.watch then return; end
		local tip = AZS_PeerTip(AZSInspect.name, owner.spellKey);
		if tip then
			ShowTip(self, owner.spellID, name, tonumber(owner.level) or 0, tip);
		end
		return;
	end
	for i = 1, table.getn(AZS_SPELLS) do
		local s = AZS_SPELLS[i];
		local text = AZS_SPELLTIPS[s.key];
		local form = AZS_SPELLFORMS[s.key];
		if text and (GetSpellInfo(tonumber(s.spell) or 0) == name
			or (form and GetSpellInfo(form) == name)) then
			ShowTip(self, form or s.spell, name, tonumber(s.rank) or 0, text);
			return;
		end
	end
end);

-- The battleground runes' buffs (the server's SPEED_RUNE_SPELL and BERSERK_RUNE_SPELL in
-- game/loot.rs): their text and the percent the standard mode gives (modes/standard.toml,
-- [runes] speed_pct and berserk_pct).
local RUNE_TIPS = {
	[23451] = { "Movement speed increased by %d%%.", 60 },
	[23505] = { "Damage increased by %d%%.", 50 },
};

-- A buff's tooltip is the stock aura text and never runs OnTooltipSetSpell, so Berserk's buff read
-- "Immune to Fear effects." while the spell gives damage: the buff of one of our spells shows its
-- own tip in the description line (the second), above the time left.
local function AuraTip(self, unit, index, filter)
	if unit ~= "player" or type(index) ~= "number" or self:NumLines() < 2 then
		return;
	end
	local id = select(11, UnitAura(unit, index, filter));
	for i = 1, table.getn(AZS_SPELLS) do
		local s = AZS_SPELLS[i];
		if id and tonumber(s.spell) == id and AZS_SPELLTIPS[s.key] then
			GameTooltipTextLeft2:SetText(AZS_SPELLTIPS[s.key]);
			self:Show();
			return;
		end
	end
	-- The battleground runes' boons show what they give here, not WoW's stock aura text (the
	-- Berserker Rune's read 30% damage while the rune gives 50%).
	local rune = id and RUNE_TIPS[id];
	if rune then
		GameTooltipTextLeft2:SetText(string.format(L[rune[1]], rune[2]));
		self:Show();
		return;
	end
	-- Racials have no action-bar slot, but their content still describes the buff's effect.
	for _, race in ipairs(AZS_GEN and AZS_GEN.races or {}) do
		local active = race.racials[1];
		if id and race.spell == id and active then
			GameTooltipTextLeft2:SetText(L[active.effect]);
			self:Show();
			return;
		end
	end
end
hooksecurefunc(GameTooltip, "SetUnitAura", AuraTip);
hooksecurefunc(GameTooltip, "SetUnitBuff", function(self, unit, index)
	AuraTip(self, unit, index, "HELPFUL");
end);

-- The known spells, the spell bar: icon, rank and the seconds until each casts again.
local bar = CreateFrame("Frame", "AZSSpellBar", UIParent);
bar:SetWidth(40);
bar:SetHeight(40);
bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 130);
local slots = {};
local fields = { "key", "spell", "rank", "cd", "cdmax" };
local watchBar = CreateFrame("Frame", "AZSWatchSpellBar", UIParent);
watchBar:SetHeight(40);
watchBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 32, 24);
watchBar:SetFrameStrata("HIGH");
watchBar:Hide();
local watchSlots = {};

local function PaintSlots(bar, slots, spells, elapsed)
	local n = table.getn(spells);
	for i = 1, math.max(n, table.getn(slots)) do
		local s = spells[i];
		local slot = slots[i];
		if s and not slot then
			slot = CreateFrame("Frame", nil, bar);
			slot:SetWidth(36);
			slot:SetHeight(36);
			slot:SetPoint("LEFT", bar, "LEFT", (i - 1) * 40, 0);
			local iconName = bar == watchBar and ("AZSWatchSpell" .. i) or nil;
			slot.icon = slot:CreateTexture(iconName, "ARTWORK");
			slot.icon:SetAllPoints(slot);
			slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
			slot.rank = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal");
			slot.rank:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1);
			slot.cd = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge");
			slot.cd:SetPoint("CENTER", slot, "CENTER", 0, 0);
			if bar == watchBar then
				slot:EnableMouse(true);
				slot:SetScript("OnEnter", function(self)
					local spell = self.spell;
					local name = GetSpellInfo(spell.spell);
					GameTooltip:SetOwner(self, "ANCHOR_TOP");
					GameTooltip:SetText(name or spell.key);
					GameTooltip:AddLine(string.format(L["Rank %d"], spell.rank));
					GameTooltip:Show();
				end);
				slot:SetScript("OnLeave", function() GameTooltip:Hide(); end);
			end
			slots[i] = slot;
		end
		if s then
			local _, _, icon = GetSpellInfo(s.spell or 0);
			local cd = (s.cd or 0) - elapsed;
			local waiting = cd >= 1;
			slot.spell = s;
			icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark";
			if bar == watchBar then
				local button = _G["AzerothSurvivorsActionBar1Button" .. i];
				local anchor = button and button:IsVisible() and (button.icon or button) or nil;
				if slot.anchor ~= anchor then
					slot.anchor = anchor;
					slot:ClearAllPoints();
					if anchor then
						slot:SetAllPoints(anchor);
					else
						slot:SetPoint("LEFT", bar, "LEFT", (i - 1) * 40, 0);
					end
				end
				if SetPortraitToTexture then
					SetPortraitToTexture(slot.icon:GetName(), icon);
				else
					slot.icon:SetTexture(icon);
				end
			else
				slot.icon:SetTexture(icon);
			end
			slot.icon:SetVertexColor(waiting and 0.45 or 1, waiting and 0.45 or 1, waiting and 0.45 or 1);
			slot.rank:SetText(s.rank);
			slot.cd:SetText(waiting and string.format("%d", cd) or "");
			slot:Show();
		elseif slot then
			slot:Hide();
		end
	end
	bar:SetWidth(math.max(1, n) * 40);
end

local function UpdateSpells()
	PaintSlots(bar, slots, AZS_SPELLS, 0);
	-- away while another addon draws the build (AzerothSurvivorsAPI's AZS_IsHudShown)
	if not AZS_IsHudShown or AZS_IsHudShown("build") ~= false then
		bar:Show();
	else
		bar:Hide();
	end
end

local watchSpells, watchAt, watchMessage;
function AZS_SetWatchSpells(msg, at)
	if watchAt == at and watchMessage == msg then return; end
	if watchMessage ~= msg then
		watchSpells = msg and AZS_List(msg, fields) or nil;
		watchMessage = msg;
	end
	watchAt = at;
	if watchSpells and #watchSpells > 0 then
		PaintSlots(watchBar, watchSlots, watchSpells, math.max(0, GetTime() - watchAt));
		watchBar:Show();
	else
		watchBar:Hide();
	end
end

local watchUpdate = 0;
watchBar:SetScript("OnUpdate", function(self, elapsed)
	watchUpdate = watchUpdate - elapsed;
	if watchUpdate <= 0 then
		watchUpdate = 0.2;
		PaintSlots(self, watchSlots, watchSpells, math.max(0, GetTime() - watchAt));
	end
end);

AZS.On("AZSNAMES", function(msg)
	AZS_ReadSpellNames(msg);
end);

AZS.On("AZSSPELLTIP", function(msg)
	local key = string.match(msg, "^key=([^;]+)");
	if key then
		AZS_SPELLTIPS[key] = string.match(msg, ";text=(.*)$") or "";
		AZS_SPELLFORMS[key] = tonumber(string.match(msg, "^key=[^;]+;form=(%d+);"));
	end
end);

AZS.On("AZSPEERTIP", function(msg)
	local name, key = string.match(msg, "^name=([^;]*);key=([^;]+)");
	if key then
		peerTips[name] = peerTips[name] or {};
		peerTips[name][key] = string.match(msg, ";text=(.*)$") or "";
	end
end);

-- The level-up cards' spells row follows this line too (Cards.lua).
AZS.On("AZSSPELLS", function(msg)
	AZS_SPELLS = AZS_List(msg, fields);
	-- when the line came, which each spell's `cd` counts from
	AZS_SPELLS_AT = GetTime();
	UpdateSpells();
	if AZSInspect and AZSInspect:IsShown() and AZSInspect.unit == "player" then
		AZSInspect:Refresh();
	end
end);
