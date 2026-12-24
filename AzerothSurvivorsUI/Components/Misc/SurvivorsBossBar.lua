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
-- 3.3.5a port: Azeroth Survivors' boss bar, top center: a small purple bar in the target frame's
-- boss style. While bosses are up it is each boss's health, a bar each one under the other (the
-- final boss's on top, from AZS_UNITS); else, darker, it fills toward the next boss, from the rift
-- bar's share (AZS_RUN.rift) or the clock between two bosses' minutes (AZS_SCHEDULE), its front
-- glowing; Azeroth Survivors' run tracker takes that bar over while it is shown.
local _, ns = ...

-- The run's language (AzerothSurvivors' AZS_L), looked up when shown: this addon loads first.
local function L(text)
	return AZS_L and AZS_L[text] or text
end

local BossBar = ns:NewModule("SurvivorsBossBar", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local AbbreviateNumber = ns.API.AbbreviateNumber
local LibSmoothBar = LibStub("LibSmoothBar-1.0")

-- The target frame's boss bar and case at a little over half their size, in 1080-line units.
local BAR_SIZE = { 293, 22 }
local CASE_SIZE = { 383, 106 }
local TOP_OFFSET = -58
-- The boss's health bright, the way to the next boss dark (no boss is here yet), with his skull
-- at its end.
local PURPLE = { .62, .32, .92 }
local PROGRESS = { .22, .15, .3 }
local SKULL = [[Interface\TargetingFrame\UI-TargetingFrame-Skull]]
-- seconds the flash takes to fade when a boss comes, and the glow when a rift orb is taken: a jump
-- of the bar this big (a share) at once
local FLASH = .9
local ORB_GLOW, ORB_JUMP = .7, .03

-- The bar in its case with a label over it, centered in `frame`; also lent to Azeroth Survivors'
-- other run bars (the goblin treasury's timer) so they match it.
local BuildBar = function(frame, color)
	local config = ns.GetConfig("TargetFrame").Boss

	local bar = LibSmoothBar:CreateSmoothBar(nil, frame)
	bar:SetSize(BAR_SIZE[1], BAR_SIZE[2])
	bar:SetPoint("CENTER", 0, 0)
	bar:SetStatusBarTexture(config.HealthBarTexture)
	bar:SetOrientation("RIGHT")
	bar:SetSparkMap(config.HealthBarSparkMap)
	bar:SetStatusBarColor(color[1], color[2], color[3])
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

	return bar, label, overlay, config.HealthBarTexture
end

-- For Azeroth Survivors: `frame` scaled and sized like the boss bar, with its bar inside.
-- Returns the bar (a smooth bar: SetValue(value, instant)), its label, an overlay frame over it
-- and the bar's texture.
AZS_BuildBossStyleBar = function(frame, color)
	frame:SetScale(ns.API.GetEffectiveScale())
	frame:SetSize(BAR_SIZE[1], BAR_SIZE[2])
	return BuildBar(frame, color or PURPLE)
end

-- A bar for each boss up, one under the other: the final boss's at the top, the rest in the order
-- they came; at most this many, this far apart (1080-line units).
local MAX_ROWS = 4
local ROW_GAP = 38
-- The glow at the fill's front while it charges toward the next boss (a boss's health has none):
-- a hot white core in a purple halo, breathing.
local SPARK = [[Interface\CastingBar\UI-CastingBar-Spark]]
local GLOW_CORE = { 12, 32 }
local GLOW_HALO = { 52, 40 }
local GLOW_HZ = 1.3

-- One bar in its case; the first is the module's own frame, the others hang under it.
local NewRow = function(frame)
	local bar, label, overlay, texture = BuildBar(frame, PURPLE)
	local row = { frame = frame, bar = bar, label = label }

	-- The skull of the boss to come, at the end the bar fills toward.
	row.skull = overlay:CreateTexture(nil, "OVERLAY")
	row.skull:SetTexture(SKULL)
	row.skull:SetSize(22, 22)
	row.skull:SetPoint("CENTER", bar, "RIGHT", 2, 0)

	-- A boss come: the bar flashes white and fades back; a rift orb taken: it glows purple.
	row.flash = overlay:CreateTexture(nil, "ARTWORK")
	row.flash:SetTexture(texture)
	row.flash:SetBlendMode("ADD")
	row.flash:SetAllPoints(bar)
	row.flash:SetAlpha(0)

	-- The fill's glowing front, riding the fill texture's right edge.
	local front = bar:GetStatusBarTexture()
	row.halo = overlay:CreateTexture(nil, "ARTWORK")
	row.halo:SetTexture(SPARK)
	row.halo:SetTexCoord(0, 1, 25/80, 55/80)
	row.halo:SetBlendMode("ADD")
	row.halo:SetSize(GLOW_HALO[1], GLOW_HALO[2])
	row.halo:SetPoint("CENTER", front, "RIGHT", 0, 0)
	row.halo:SetVertexColor(PURPLE[1], PURPLE[2], PURPLE[3])
	row.core = overlay:CreateTexture(nil, "OVERLAY")
	row.core:SetTexture(SPARK)
	row.core:SetTexCoord(0, 1, 25/80, 55/80)
	row.core:SetBlendMode("ADD")
	row.core:SetSize(GLOW_CORE[1], GLOW_CORE[2])
	row.core:SetPoint("CENTER", front, "RIGHT", 0, 0)
	row.core:SetVertexColor(1, 1, 1)

	frame:SetScript("OnUpdate", function(_, elapsed)
		if (row.flashLeft and row.flashLeft > 0) then
			row.flashLeft = row.flashLeft - elapsed
			row.flash:SetAlpha(math.max(0, row.flashLeft / row.flashTotal))
		end
		-- Only while charging; no front on an empty bar, nor past its end at full.
		local share = bar:GetDisplayValue() or 0
		if (not row.charging or share <= .004 or share >= .996) then
			row.halo:Hide()
			row.core:Hide()
		else
			local breathe = .5 + .5 * math.sin(GetTime() * GLOW_HZ * 2 * math.pi)
			row.halo:SetAlpha(.55 + .35 * breathe)
			row.core:SetAlpha(.75 + .25 * breathe)
			row.halo:Show()
			row.core:Show()
		end
	end)
	return row
end

BossBar.CreateBar = function(self)
	local frame = CreateFrame("Frame", ns.Prefix.."SurvivorsBossBar", UIParent)
	frame:SetScale(ns.API.GetEffectiveScale())
	frame:SetSize(CASE_SIZE[1], CASE_SIZE[2])
	frame:SetPoint("TOP", UIParent, "TOP", 0, TOP_OFFSET)
	-- or where Azeroth Survivors' edit mode put it
	if (AZS_ApplyPlace) then
		AZS_ApplyPlace("bossbar")
	end
	frame:SetFrameStrata("LOW")
	frame:Hide()

	self.frame = frame
	self.rows = { NewRow(frame) }
end

-- The row `i`, made the first time it is wanted.
BossBar.Row = function(self, i)
	local row = self.rows[i]
	if (not row) then
		local frame = CreateFrame("Frame", nil, self.frame)
		frame:SetSize(CASE_SIZE[1], CASE_SIZE[2])
		frame:SetPoint("TOP", self.frame, "TOP", 0, -(i - 1) * ROW_GAP)
		frame:Hide()
		row = NewRow(frame)
		self.rows[i] = row
	end
	return row
end

local Flash = function(row, r, g, b, seconds)
	row.flash:SetVertexColor(r, g, b)
	row.flashLeft, row.flashTotal = seconds, seconds
end

-- The bars to show, each its share, text and whose it is: every boss up, the final boss first;
-- with none up the next boss to come; none when no boss is left.
local Progress = function()
	local bosses = {}
	for i,unit in ipairs(AZS_UNITS or {}) do
		if (unit.hpm and unit.hpm > 0 and (unit.hp or 0) > 0) then
			table.insert(bosses, { unit = unit, order = i })
		end
	end
	if (#bosses > 0) then
		table.sort(bosses, function(a, b)
			local af, bf = a.unit.kind == "final", b.unit.kind == "final"
			if (af ~= bf) then
				return af
			end
			return a.order < b.order
		end)
		local list = {}
		for i,entry in ipairs(bosses) do
			local boss = entry.unit
			local health = AbbreviateNumber(boss.rawHp or boss.hp)
			list[i] = { boss.hp / boss.hpm, string.format("%s   %s", boss.name, health), boss.id }
		end
		return list
	end
	-- The way to the next boss, here unless Azeroth Survivors' run tracker shows it.
	if (AZS_TrackerShown and AZS_TrackerShown()) then
		return
	end
	local share, text = AZS_NextBossProgress()
	if (share) then
		return { { share, text, "next" } }
	end
end

-- The share toward the next boss to come and its text; nil when no boss is left to come. From
-- the rift bar's share (AZS_RUN.rift) or the clock between two bosses' minutes (AZS_SCHEDULE).
AZS_NextBossProgress = function()
	local schedule, last = AZS_SCHEDULE or {}, 0
	for _,boss in ipairs(schedule) do
		if (boss.state == "due") then
			local share
			if (AZS_RUN.rift) then
				share = AZS_RUN.rift / 100
			else
				local now = AZS_GetRunTime and AZS_GetRunTime() or 0
				share = (now - last) / math.max(1, (boss.at or 0) - last)
			end
			share = math.max(0, math.min(1, share))
			return share, string.format(L("%s approaches  ·  %d%%"), boss.name, math.floor(share * 100))
		end
		last = boss.at or last
	end
end

-- For Azeroth Survivors' run tracker: the bar toward the next boss (purple like a boss's health,
-- the skull at its end, its front glowing), built in `frame`, which takes the boss bar's case
-- size. Returns a function(share, text, instant) that fills it (instant: no glide, no glow), and
-- the bar's own width.
AZS_BuildBossChargeBar = function(frame)
	frame:SetSize(CASE_SIZE[1], CASE_SIZE[2])
	local row = NewRow(frame)
	row.bar:SetStatusBarColor(PURPLE[1], PURPLE[2], PURPLE[3])
	row.charging = true
	return function(share, text, instant)
		instant = instant or row.share == nil
		-- a rift orb taken: the bar glides up and glows
		if (not instant and share - row.share >= ORB_JUMP) then
			Flash(row, 1, 1, 1, ORB_GLOW)
		end
		row.bar:SetValue(share, instant)
		row.share = share
		row.label:SetText(text)
	end, BAR_SIZE[1]
end

BossBar.UpdateBar = function(self)
	local phase = AZS_RUN and AZS_RUN.ph
	local list
	if (phase and phase ~= "ready") then
		list = Progress()
	end
	if (not list) then
		self.frame:Hide()
		self.shown = nil
		return
	end
	-- Whose bars stood last time: a boss not among them just came.
	local before = self.shown or {}
	local shown = {}
	for i = 1, math.min(#list, MAX_ROWS) do
		local share, text, whose = list[i][1], list[i][2], list[i][3]
		local row = self:Row(i)
		shown[whose] = true
		-- A fresh bar (a boss come or slain, a new run) starts where it stands, unsmoothed.
		local fresh = not row.frame:IsShown() or not self.frame:IsShown() or whose ~= row.whose
		if (fresh) then
			local coming = whose == "next"
			local color = coming and PROGRESS or PURPLE
			row.bar:SetStatusBarColor(color[1], color[2], color[3])
			if (coming) then row.skull:Show() else row.skull:Hide() end
			row.charging = coming
			-- the boss is here: flash
			if (not coming and not before[whose] and next(before) ~= nil) then
				Flash(row, 1, 1, 1, FLASH)
			end
		elseif (whose == "next" and share - (row.share or 0) >= ORB_JUMP) then
			-- a rift orb taken: the bar glides up (the smoothing) and glows purple
			Flash(row, PURPLE[1], PURPLE[2], PURPLE[3], ORB_GLOW)
		end
		if (whose == "next") then
			row.bar:SetValue(share, fresh)
		else
			row.bar:SetHealthValue(share, fresh)
		end
		row.whose, row.share = whose, share
		row.label:SetText(text)
		row.frame:Show()
	end
	for i = #list + 1, #self.rows do
		local row = self.rows[i]
		if (i > 1) then
			row.frame:Hide()
		end
		row.whose = nil
	end
	self.shown = shown
	self.frame:Show()
end

BossBar.OnEnable = function(self)
	if (not self.frame) then
		self:CreateBar()
	end
	self:ScheduleRepeatingTimer("UpdateBar", .1)
end
