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
-- 3.3.5a port: Azeroth Survivors' spell meters (AZS_POWER, the server's AZSPOWER line) in the
-- class power's crystal arc beside the player frame: Bloodrage's rage (five crystals of 20 each,
-- filling), Seal Fate's combo points and Soulfire's shards (one crystal each). A hero whose spells
-- keep more than one meter gets an arc for each, side by side.
local _, ns = ...

local Power = ns:NewModule("SurvivorsPower", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local LibSmoothBar = LibStub("LibSmoothBar-1.0")

-- The meters in the order their arcs stand, each with its crystals' layout, colour and size.
local METERS = {
	{ key = "rage", layout = "ComboPoints", color = "RAGE", max = 100 },
	{ key = "combo", layout = "ComboPoints", color = "COMBO_POINTS", max = 5 },
	{ key = "shards", layout = "SoulShards", color = "SOUL_SHARDS", max = 5 },
	{ key = "storm_chi", layout = "ComboPoints", color = "CHI", max = 4, points = 4 },
}
local POINTS = 5
-- Arcs past the first stand this far further left.
local ARC_STEP = 66

-- One crystal, as the class power element makes its points: a bar over a slot in a case.
local CreatePoint = function(parent)
	local db = ns.GetConfig("PlayerClassPower")

	local point = LibSmoothBar:CreateSmoothBar(nil, parent)
	point:SetOrientation(db.ClassPowerPointOrientation)
	point:SetSparkTexture(db.ClassPowerSparkTexture)
	point:SetMinMaxValues(0, 1, true)
	point:SetValue(0, true)

	local case = point:CreateTexture(nil, "BACKGROUND", nil, -2)
	case:SetPoint("CENTER")
	case:SetVertexColor(unpack(db.ClassPowerCaseColor))
	point.case = case

	local slot = point:CreateTexture(nil, "BACKGROUND", nil, -1)
	slot:SetPoint("TOPLEFT", -db.ClassPowerSlotOffset, db.ClassPowerSlotOffset)
	slot:SetPoint("BOTTOMRIGHT", db.ClassPowerSlotOffset, -db.ClassPowerSlotOffset)
	slot:SetVertexColor(unpack(db.ClassPowerSlotColor))
	point.slot = slot

	return point
end

local CreateArc = function(parent, meter)
	local db = ns.GetConfig("PlayerClassPower")
	local layout = db.ClassPowerLayouts[meter.layout]

	local arc = CreateFrame("Frame", nil, parent)
	arc:SetSize(unpack(db.ClassPowerFrameSize))
	arc:Hide()

	local color = Colors.power[meter.color] or Colors.highlight
	local points = meter.points or POINTS
	for i = 1, points do
		local info = layout[i]
		local point = CreatePoint(arc)
		point:SetPoint(unpack(info.Position))
		point:SetSize(unpack(info.Size))
		point:SetStatusBarTexture(info.Texture)
		point:SetStatusBarColor(color[1], color[2], color[3])
		point.case:SetSize(unpack(info.BackdropSize))
		point.case:SetTexture(info.BackdropTexture)
		point.slot:SetTexture(info.Texture)
		arc[i] = point
	end

	-- Rage's number at the arc's foot: five crystals tell it only in fifths.
	if (meter.max > points) then
		local value = arc:CreateFontString(nil, "OVERLAY")
		value:SetPoint("TOP", arc[1], "BOTTOM", 0, -6)
		value:SetFontObject(GetFont(14, true))
		value:SetTextColor(color[1], color[2], color[3])
		arc.value = value
	end

	arc.meter = meter
	return arc
end

Power.CreateDisplay = function(self)
	local frame = CreateFrame("Frame", ns.Prefix.."SurvivorsPower", UIParent)
	frame:SetFrameStrata("LOW")
	frame:SetSize(unpack(ns.GetConfig("PlayerClassPower").ClassPowerFrameSize))

	self.arcs = {}
	for i, meter in ipairs(METERS) do
		self.arcs[i] = CreateArc(frame, meter)
	end
	self.frame = frame
end

-- On the class power frame, so its place (and the edit mode's moves) are the crystals' too; else
-- where that frame stands by default.
Power.Place = function(self)
	local frame = self.frame
	local anchor = _G[ns.Prefix.."UnitFrame".."PlayerClassPower"]
	frame:ClearAllPoints()
	if (anchor) then
		frame:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
		frame:SetPoint("CENTER", anchor, "CENTER", 0, 0)
		self.anchor = anchor
	else
		local scale = ns.API.GetEffectiveScale()
		frame:SetScale(scale)
		frame:SetPoint("CENTER", UIParent, "CENTER", -223, -84)
	end
end

Power.Update = function(self)
	local anchor = _G[ns.Prefix.."UnitFrame".."PlayerClassPower"]
	if (not self.placed or anchor ~= self.anchor) then
		self:Place()
		self.placed = true
	end

	local power = AZS_POWER
	local run = AZS_RUN
	local shown = 0
	for _, arc in ipairs(self.arcs) do
		local meter = arc.meter
		local value = run and run.ph and power and tonumber(power[meter.key])
		if (meter.key == "storm_chi" and run and run.proc == meter.key) then
			value = tonumber(run.pv)
		end
		if (value) then
			local points = meter.points or POINTS
			local per = meter.max / points
			for i = 1, points do
				local fill = (value - per * (i - 1)) / per
				fill = fill < 0 and 0 or fill > 1 and 1 or fill
				arc[i]:SetValue(fill)
				arc[i]:SetAlpha(fill >= 1 and 1 or fill > 0 and .75 or .5)
			end
			if (arc.value) then
				arc.value:SetText(value)
			end
			arc:ClearAllPoints()
			arc:SetPoint("CENTER", self.frame, "CENTER", -ARC_STEP * shown, 0)
			arc:Show()
			shown = shown + 1
		else
			arc:Hide()
		end
	end
	-- 3.3.5a has no SetShown.
	if (shown > 0) then
		self.frame:Show()
	else
		self.frame:Hide()
	end
end

Power.OnEnable = function(self)
	self:CreateDisplay()
	self:ScheduleRepeatingTimer("Update", .1)
end
