--[[

	The MIT License (MIT)

	Copyright (c) 2025 Lars Norberg

	Permission is hereby granted, free of charge, to any person obtaining a copy
	of this software and associated documentation files (the "Software"), to deal
	in the Software without restriction, including without limitation the rights
	to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
	copies of the Software, and to permit persons to whom the Software is
	furnished to do so, subject to the following conditions:

	The above copyright notice and this permission notice shall be included in all
	copies or substantial portions of the Software.

	THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
	IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
	FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
	AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
	LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
	OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
	SOFTWARE.

--]]
-- 3.3.5a port: Azeroth Survivors' debuffs on the target frame. The server's debuffs are no real
-- auras (oUF sees none), so the targeted boss's AZS_DEBUFFS (by the low 24 bits of its guid) are
-- drawn here as a row in the target frame's aura spot, styled like its aura buttons.
local _, ns = ...

local TargetDebuffs = ns:NewModule("SurvivorsTargetDebuffs", "LibMoreEvents-1.0", "AceTimer-3.0")
local L = LibStub("AceLocale-3.0"):GetLocale((...))

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local GetMedia = ns.API.GetMedia

-- Size and spacing as the target frame's aura buttons (TargetUnitFrame AuraSize, AurasSpacingX).
local DEBUFF_SIZE, DEBUFF_GAP, DEBUFF_MAX = 36, 4, 8

local Left = function(icon)
	return math.max(0, icon.secs - (GetTime() - (AZS_DEBUFFS_AT or 0)))
end

local DebuffTooltip = function(icon)
	GameTooltip:SetOwner(icon, "ANCHOR_BOTTOMRIGHT")
	GameTooltip:SetText(icon.name or "", 1, 1, 1)
	if (icon.stacks > 1) then
		GameTooltip:AddLine(string.format(L["%d stacks"], icon.stacks), .7, .7, .7)
	end
	if (icon.secs > 0) then
		GameTooltip:AddLine(string.format(L["%d sec remaining"], math.ceil(Left(icon))), 1, .82, 0)
	end
	GameTooltip:Show()
end

-- Styled like the unit frames' aura buttons (ns.AuraStyles.CreateButton): square-masked icon,
-- aura border, stacks bottom right, timer top left.
local CreateIcon = function(parent)
	local icon = CreateFrame("Frame", nil, parent)
	icon:SetSize(DEBUFF_SIZE, DEBUFF_SIZE)
	icon:EnableMouse(true)
	icon.texture = icon:CreateTexture(nil, "BACKGROUND", nil, 1)
	icon.texture:SetAllPoints()
	icon.texture:SetMask(GetMedia("actionbutton-mask-square"))
	icon.border = CreateFrame("Frame", nil, icon, ns.BackdropTemplate)
	icon.border:SetBackdrop({ edgeFile = GetMedia("border-aura"), edgeSize = 12 })
	icon.border:SetBackdropBorderColor(Colors.verydarkgray[1], Colors.verydarkgray[2], Colors.verydarkgray[3])
	icon.border:SetPoint("TOPLEFT", -6, 6)
	icon.border:SetPoint("BOTTOMRIGHT", 6, -6)
	icon.border:SetFrameLevel(icon:GetFrameLevel() + 2)
	icon.count = icon.border:CreateFontString(nil, "OVERLAY")
	icon.count:SetFontObject(GetFont(12, true))
	icon.count:SetTextColor(Colors.offwhite[1], Colors.offwhite[2], Colors.offwhite[3])
	icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 3)
	icon.time = icon.border:CreateFontString(nil, "OVERLAY")
	icon.time:SetFontObject(GetFont(14, true))
	icon.time:SetTextColor(Colors.offwhite[1], Colors.offwhite[2], Colors.offwhite[3])
	icon.time:SetPoint("TOPLEFT", icon, "TOPLEFT", -4, 4)
	icon:SetScript("OnEnter", DebuffTooltip)
	icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return icon
end

-- The target's id as in AZSUNITS/AZSDEBUFFS: the low 24 bits of its guid.
local TargetId = function()
	local guid = UnitExists("target") and UnitGUID("target")
	if (not guid) then return end
	return tonumber(string.sub(guid, -6), 16)
end

TargetDebuffs.Update = function(self)
	local targetFrame = ns:GetModule("TargetFrame", true)
	local auras = targetFrame and targetFrame.frame and targetFrame.frame.Auras
	if (not auras) then return end

	local icons = self.icons
	local shown = 0
	local id = TargetId()
	if (id) then
		for _,d in ipairs(AZS_DEBUFFS or {}) do
			if (tonumber(d.id) == id and shown < DEBUFF_MAX) then
				shown = shown + 1
				local icon = icons[shown]
				if (not icon) then
					icon = CreateIcon(auras)
					icons[shown] = icon
				end
				local secs = tonumber(d.secs) or 0
				local stacks = tonumber(d.stacks) or 1
				icon.name, icon.secs, icon.stacks = d.name, secs, stacks
				-- the server's own icon file when it names one, else the spell's
				if (type(d.icon) == "string" and d.icon ~= "") then
					icon.texture:SetTexture("Interface\\Icons\\" .. d.icon)
				else
					icon.texture:SetTexture(select(3, GetSpellInfo(tonumber(d.spell) or 0)))
				end
				icon.count:SetText(stacks > 1 and stacks or "")
				icon.time:SetText(secs > 0 and string.format("%d", math.ceil(Left(icon))) or "")
				icon:ClearAllPoints()
				icon:SetPoint("TOPRIGHT", auras, "TOPRIGHT", -(shown - 1) * (DEBUFF_SIZE + DEBUFF_GAP), 0)
				icon:Show()
			end
		end
	end
	for i = shown + 1, #icons do
		icons[i]:Hide()
	end
end

TargetDebuffs.OnEnable = function(self)
	self.icons = {}
	self:ScheduleRepeatingTimer("Update", .1)
end
