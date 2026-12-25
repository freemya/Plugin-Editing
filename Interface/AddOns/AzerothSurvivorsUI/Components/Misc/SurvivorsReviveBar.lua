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
-- 3.3.5a port: Azeroth Survivors' co-op revive bar, under the boss bar and in its style. Down,
-- the hero sees "You are down" over it and the bar fills while a friend brings them back; standing
-- over a downed friend, the hero sees that friend's bar. From AZS_REVIVE (AzerothSurvivors'
-- Revive.lua, the server's AZSREVIVE line).
local _, ns = ...

local ReviveBar = ns:NewModule("SurvivorsReviveBar", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local LibSmoothBar = LibStub("LibSmoothBar-1.0")

-- The boss bar's bar and case, under the boss bar, clear of the enemies' plates.
local BAR_SIZE = { 293, 22 }
local CASE_SIZE = { 383, 106 }
local TOP_OFFSET = -150
local GREEN = { .25, .78, .3 }
local DOWN_RED = { .9, .2, .15 }

ReviveBar.CreateBar = function(self)
	local config = ns.GetConfig("TargetFrame").Boss

	local frame = CreateFrame("Frame", ns.Prefix.."SurvivorsReviveBar", UIParent)
	frame:SetScale(ns.API.GetEffectiveScale())
	frame:SetSize(CASE_SIZE[1], CASE_SIZE[2])
	frame:SetPoint("TOP", UIParent, "TOP", 0, TOP_OFFSET)
	frame:SetFrameStrata("LOW")
	frame:Hide()

	local bar = LibSmoothBar:CreateSmoothBar(nil, frame)
	bar:SetSize(BAR_SIZE[1], BAR_SIZE[2])
	bar:SetPoint("CENTER", 0, 0)
	bar:SetStatusBarTexture(config.HealthBarTexture)
	bar:SetOrientation("RIGHT")
	bar:SetSparkMap(config.HealthBarSparkMap)
	bar:SetStatusBarColor(GREEN[1], GREEN[2], GREEN[3])
	bar:SetMinMaxValues(0, 1, true)
	bar:SetValue(0, true)

	local case = bar:CreateTexture(nil, "BACKGROUND")
	case:SetSize(CASE_SIZE[1], CASE_SIZE[2])
	case:SetPoint("CENTER", 0, 0)
	case:SetTexture(config.HealthBackdropTexture)
	case:SetVertexColor(Colors.ui[1], Colors.ui[2], Colors.ui[3])

	local overlay = CreateFrame("Frame", nil, bar)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(bar:GetFrameLevel() + 2)

	local label = overlay:CreateFontString(nil, "OVERLAY")
	label:SetPoint("CENTER", bar, "CENTER", 0, 1)
	label:SetFontObject(GetFont(14, true))
	label:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3], .9)

	-- "You are down", over the case.
	local title = overlay:CreateFontString(nil, "OVERLAY")
	title:SetPoint("BOTTOM", bar, "TOP", 0, 22)
	title:SetFontObject(GetFont(32, true))
	title:SetTextColor(DOWN_RED[1], DOWN_RED[2], DOWN_RED[3])

	-- Who brings the hero back, or what to do, under the case.
	local hint = overlay:CreateFontString(nil, "OVERLAY")
	hint:SetPoint("TOP", bar, "BOTTOM", 0, -22)
	hint:SetFontObject(GetFont(16, true))
	hint:SetTextColor(Colors.offwhite[1], Colors.offwhite[2], Colors.offwhite[3], .85)

	self.frame, self.bar, self.label, self.title, self.hint = frame, bar, label, title, hint
end

-- The run's language (AzerothSurvivors' AZS_L), looked up when shown: this addon loads first.
local function L(text)
	return AZS_L and AZS_L[text] or text
end

ReviveBar.UpdateBar = function(self)
	local r = AZS_REVIVE or {}
	local share, text, title, hint
	if (r.down == 1) then
		share = tonumber(r.share) or 0
		title = L("You are down")
		if (r.by and r.by ~= "") then
			text = string.format(L("%s brings you back  ·  %d%%"), r.by, math.floor(share * 100))
		else
			text = string.format(L("Revive  ·  %d%%"), math.floor(share * 100))
			hint = L("A friend standing beside you brings you back.")
		end
	elseif (r.reviving and r.reviving ~= "") then
		share = tonumber(r.rshare) or 0
		text = string.format(L("Reviving %s  ·  %d%%"), r.reviving, math.floor(share * 100))
	end
	if (not share) then
		self.frame:Hide()
		self.shown = nil
		return
	end
	local fresh = not self.shown
	self.bar:SetValue(share, fresh)
	self.label:SetText(text)
	self.title:SetText(title or "")
	self.hint:SetText(hint or "")
	self.frame:Show()
	self.shown = true
end

ReviveBar.OnEnable = function(self)
	if (not self.frame) then
		self:CreateBar()
	end
	self:ScheduleRepeatingTimer("UpdateBar", .1)
end
