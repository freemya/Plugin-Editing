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
-- Azeroth Survivors: the death knight's Frost Tomb stacks over every enemy that carries them. The
-- server's debuffs are no real auras (the nameplates' Auras element sees none), so AZS_TOMBS (the
-- server's AZSTOMBS: the stacks by the low 24 bits of an enemy's guid, only changes sent, only the
-- enemies near) is drawn here as a small icon with its stack count beside each nameplate's health
-- bar, styled like TargetDebuffs' buttons, with a gold rim once an enemy carries every stack.
-- The nameplates' own aura options switch it (showAuras, showAurasOnTargetOnly).
local _, ns = ...

local TombMarks = ns:NewModule("SurvivorsTombMarks", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local GetMedia = ns.API.GetMedia

local MARK_SIZE, MARK_GAP = 20, 6

local FALLBACK_ICON = "INV_Misc_QuestionMark"

local CreateMark = function(parent)
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(MARK_SIZE, MARK_SIZE)
	mark.texture = mark:CreateTexture(nil, "BACKGROUND", nil, 1)
	mark.texture:SetAllPoints()
	mark.texture:SetMask(GetMedia("actionbutton-mask-square"))
	mark.border = CreateFrame("Frame", nil, mark, ns.BackdropTemplate)
	mark.border:SetBackdrop({ edgeFile = GetMedia("border-aura"), edgeSize = 12 })
	mark.border:SetPoint("TOPLEFT", -6, 6)
	mark.border:SetPoint("BOTTOMRIGHT", 6, -6)
	mark.border:SetFrameLevel(mark:GetFrameLevel() + 2)
	mark.count = mark.border:CreateFontString(nil, "OVERLAY")
	mark.count:SetFontObject(GetFont(12, true))
	mark.count:SetTextColor(Colors.offwhite[1], Colors.offwhite[2], Colors.offwhite[3])
	mark.count:SetPoint("BOTTOMRIGHT", mark, "BOTTOMRIGHT", -1, 2)
	return mark
end

-- The enemy's id as in AZSUNITS/AZSTOMBS: the low 24 bits of its guid.
local PlateId = function(frame)
	local guid = frame.unit and UnitGUID(frame.unit)
	if (not guid) then return end
	return tonumber(string.sub(guid, -6), 16)
end

TombMarks.Update = function(self)
	local plates = ns:GetModule("NamePlates", true)
	local profile = plates and plates.db and plates.db.profile
	local tombs = AZS_TOMBS
	local active = ns.ActiveNamePlates or {}
	local marks = self.marks

	for frame in next, active do
		local id = (tombs and profile and profile.showAuras and not frame.isPRD) and PlateId(frame)
		local row = id and tombs.rows[id]
		if (row and frame.Health and (not profile.showAurasOnTargetOnly or frame.isTarget)) then
			local mark = marks[frame]
			if (not mark) then
				mark = CreateMark(frame)
				marks[frame] = mark
			end
			local stacks = tonumber(row.stacks) or 1
			mark.texture:SetTexture("Interface\\Icons\\" .. ((tombs.icon ~= "") and tombs.icon or FALLBACK_ICON))
			mark.count:SetText(stacks)
			mark:ClearAllPoints()
			mark:SetPoint("RIGHT", frame.Health, "LEFT", -MARK_GAP, 0)
			if (tombs.most > 0 and stacks >= tombs.most) then
				-- every stack: a gold rim, so the enemy that is "full" shows at once
				mark.border:SetBackdropBorderColor(1, .82, 0)
			else
				mark.border:SetBackdropBorderColor(Colors.verydarkgray[1], Colors.verydarkgray[2], Colors.verydarkgray[3])
			end
			mark:Show()
		elseif (marks[frame]) then
			marks[frame]:Hide()
		end
	end

	-- the plates that went away take their marks with them
	for frame, mark in next, marks do
		if (not active[frame]) then
			mark:Hide()
		end
	end
end

TombMarks.OnEnable = function(self)
	self.marks = {}
	self:ScheduleRepeatingTimer("Update", .1)
end
