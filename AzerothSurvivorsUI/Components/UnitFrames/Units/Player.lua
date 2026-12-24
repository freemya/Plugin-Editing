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
local _, ns = ...
local oUF = ns.oUF

local PlayerFrameMod = ns:NewModule("PlayerFrame", ns.UnitFrameModule, "LibMoreEvents-1.0")
PlayerFrameMod:SetEnabledState(false)

-- Lua API
local next = next
local string_gsub = string.gsub
local type = type
local unpack = unpack

-- GLOBALS: Enum, PlayerPowerBarAlt
-- GLOBALS: CreateFrame, GetSpecialization, IsXPUserDisabled, IsLevelAtEffectiveMaxLevel
-- GLOBALS: UnitFactionGroup, UnitLevel, UnitPowerType, UnitHasVehicleUI, UnitIsMercenary, UnitIsPVP, UnitIsPVPFreeForAll

-- Addon API
local Colors = ns.Colors

-- Constants
local playerClass = ns.PlayerClass
local playerLevel = UnitLevel("player")
local playerXPDisabled = IsXPUserDisabled()
local SPEC_PALADIN_RETRIBUTION = SPEC_PALADIN_RETRIBUTION or 3
local playerIsRetribution = playerClass == "PALADIN" and (ns.IsRetail and GetSpecialization() == SPEC_PALADIN_RETRIBUTION)
local HasColorPicker = ns.API.IsAddOnEnabled("AzUI_Color_Picker")

local defaults = { profile = ns:Merge({
	useClassColor = false,
	-- Azeroth Survivors: the hero's buffs in a row right of the health bar.
	showAuras = true,
	showCastbar = true,
	aurasBelowFrame = false,
	alwaysUseCrystal = false,
	useWrathCrystal = ns.IsCata
}, ns.MovableModulePrototype.defaults) }

-- Generate module defaults on the fly
-- to recalculate default values relying on
-- changing factors like user interface scale.
PlayerFrameMod.GenerateDefaults = function(self)
	local touch = AZS_TouchInfo and AZS_TouchInfo()
	defaults.profile.savedPosition = {
		scale = ns.API.GetEffectiveScale(),
		[1] = touch and "TOPLEFT" or "BOTTOMLEFT",
		[2] = 46 * ns.API.GetEffectiveScale(),
		[3] = (touch and -28 or 100) * ns.API.GetEffectiveScale()
	}
	return defaults
end

-- Utility Functions
--------------------------------------------
-- Simplify the tagging process a little.
local prefix = function(msg)
	return string_gsub(msg, "*", ns.Prefix)
end

-- Element Callbacks
--------------------------------------------
local PlayerBuffTick = function(button, elapsed)
	button.playerBuffTick = (button.playerBuffTick or 0) + elapsed
	if (button.playerBuffTick < .1) then return end
	button.playerBuffTick = 0
	local left = button.playerBuff.ends - (AZS_GetRunTime() or 0)
	if (left > 0) then
		button.Time:SetFormattedText(ns.API.AbbreviateTime(left))
	else
		button.Time:SetText("")
	end
end

local PlayerPostUpdateAura = function(element, unit, button, ...)
	ns.AuraStyles.PlayerPostUpdateButton(element, unit, button, ...)
	if (button.playerBuff and not element.disableCooldown) then
		button:SetScript("OnUpdate", PlayerBuffTick)
		PlayerBuffTick(button, .1)
	elseif (button.playerBuffTick) then
		button:SetScript("OnUpdate", nil)
		button.playerBuffTick = nil
	end
end

-- Forceupdate health prediction on health updates,
-- to assure our smoothed elements are properly aligned.
local Health_PostUpdate = function(element, unit, cur, max)
	local predict = element.__owner.HealthPrediction
	if (predict) then
		predict:ForceUpdate()
	end
end

-- Update the health preview color on health color updates.
local Health_PostUpdateColor = function(element, unit, r, g, b)
	local preview = element.Preview
	if (preview and g) then
		preview:SetStatusBarColor(r * .7, g * .7, b * .7)
	end
end

-- Azeroth Survivors: "Health Bar in Class Colour" (AZS_Setting "healthClassColor", the run's
-- own Interface panel in AzerothSurvivors/Settings.lua). The hero's class colour from
-- CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS; nil when off, not a player (vehicle) or no entry.
local Health_GetHeroClassColor = function(unit)
	if (not (AZS_Setting and AZS_Setting("healthClassColor")) or not UnitIsPlayer(unit)) then return end
	local _, class = UnitClass(unit)
	if (not class) then return end
	local custom = _G.CUSTOM_CLASS_COLORS
	return (custom and custom[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
end

-- Health.UpdateColor override, run by oUF's health element after every health update, so a
-- class change (new hero, co-op) shows on the next tick. Only the colour of the bar changes:
-- its texture stays, and the preview behind it (the damage trail) keeps its own colour.
-- With the setting off it is the bar's red (`baseColor`, per level art) or AzeriteUI's own
-- class colouring (`colorClass`), as before.
local Health_UpdateColor = function(self, event, unit)
	if (not unit or self.unit ~= unit) then return end
	local element = self.Health
	local color = Health_GetHeroClassColor(unit)
	-- The preview takes the bar's own red, darkened, unless AzeriteUI's class colouring sets it
	-- below; left alone it kept its texture's white.
	local base = element.baseColor
	if (base and element.PostUpdateColor and not (element.colorClass and not color and UnitIsPlayer(unit))) then
		element:PostUpdateColor(unit, base[1], base[2], base[3])
	end
	if (color) then
		element:SetStatusBarColor(color.r, color.g, color.b)
	elseif (element.colorClass and UnitIsPlayer(unit)) then
		local _, class = UnitClass(unit)
		color = self.colors.class[class]
		if (color) then
			element:SetStatusBarColor(color[1], color[2], color[3])
			if (element.PostUpdateColor) then
				element:PostUpdateColor(unit, color[1], color[2], color[3])
			end
		end
	elseif (element.baseColor) then
		element:SetStatusBarColor(unpack(element.baseColor))
	end
end

-- Align our custom health prediction texture
-- based on the plugin's provided values.
local HealPredict_PostUpdate = function(element, unit, myIncomingHeal, otherIncomingHeal, absorb, healAbsorb, hasOverAbsorb, hasOverHealAbsorb, curHealth, maxHealth)

	local allIncomingHeal = myIncomingHeal + otherIncomingHeal
	local allNegativeHeals = healAbsorb
	local showPrediction, change

	if ((allIncomingHeal > 0) or (allNegativeHeals > 0)) and (maxHealth > 0) then
		local startPoint = curHealth/maxHealth

		-- Dev switch to test absorbs with normal healing
		--allIncomingHeal, allNegativeHeals = allNegativeHeals, allIncomingHeal

		-- Hide predictions if the change is very small, or if the unit is at max health.
		change = (allIncomingHeal - allNegativeHeals)/maxHealth
		if ((curHealth < maxHealth) and (change > (element.health.predictThreshold or .05))) then
			local endPoint = startPoint + change

			-- Crop heal prediction overflows
			if (endPoint > 1) then
				endPoint = 1
				change = endPoint - startPoint
			end

			-- Crop heal absorb overflows
			if (endPoint < 0) then
				endPoint = 0
				change = -startPoint
			end

			-- This shouldn't happen, but let's do it anyway.
			if (startPoint ~= endPoint) then
				showPrediction = true
			end
		end
	end

	if (showPrediction) then

		local preview = element.preview
		local growth = preview:GetGrowth()
		local _,max = preview:GetMinMaxValues()
		local value = preview:GetValue() / max
		local previewTexture = preview:GetStatusBarTexture()
		local previewWidth, previewHeight = preview:GetSize()

		if (growth == "RIGHT") then

			if (change > 0) then
				element:ClearAllPoints()
				element:SetPoint("BOTTOMLEFT", previewTexture, "BOTTOMRIGHT", 0, 0)
				element:SetSize(change*previewWidth, previewHeight)
				element:SetTexCoord(curHealth/maxHealth, curHealth/maxHealth + change, 0, 1)
				element:SetVertexColor(0, .7, 0, .25)
				element:Show()

			elseif (change < 0) then
				element:ClearAllPoints()
				element:SetPoint("BOTTOMRIGHT", previewTexture, "BOTTOMRIGHT", 0, 0)
				element:SetSize((-change)*previewWidth, previewHeight)
				element:SetTexCoord(curHealth/maxHealth, curHealth/maxHealth + change, 0, 1)
				element:SetVertexColor(.5, 0, 0, .75)
				element:Show()

			else
				element:Hide()
			end

		elseif (growth == "LEFT") then

			if (change > 0) then
				element:ClearAllPoints()
				element:SetPoint("TOPRIGHT", previewTexture, "TOPLEFT", 0, 0)
				element:SetSize(change*previewWidth, previewHeight)
				element:SetTexCoord(1 - (1 - (curHealth/maxHealth + change)), 1 - (1 - curHealth/maxHealth), 0, 1)
				element:SetVertexColor(0, .7, 0, .25)
				element:Show()

			elseif (change < 0) then
				element:ClearAllPoints()
				element:SetPoint("TOPLEFT", previewTexture, "TOPLEFT", 0, 0)
				element:SetSize(change*previewWidth, previewHeight)
				element:SetTexCoord(1 - (1 - (curHealth/maxHealth + change)), 1 - (1 - curHealth/maxHealth), 0, 1)
				element:SetVertexColor(.5, 0, 0, .75)
				element:Show()

			else
				element:Hide()
			end
		end
	else
		element:Hide()
	end

	if (element.absorbBar) then
		if (hasOverAbsorb and curHealth >= maxHealth) then
			absorb = UnitGetTotalAbsorbs(unit)
			if (absorb > maxHealth * .4) then
				absorb = maxHealth * .4
			end
			element.absorbBar:SetValue(absorb)
		end
	end

end

-- Only show mana orb when mana is the primary resource.
local Mana_UpdateVisibility = function(self, event, unit)
	local element = self.AdditionalPower

	-- There is a short period when entering vehicles where the player unit does not exist.
	-- We don't want the mana orb accidentially popping up during this period.
	-- 3.3.5a port: the crystal is the level bar for every class, so no mana orb behind it.
	local shouldEnable = not ns.IsWrath and not playerIsRetribution and not PlayerFrameMod.db.profile.alwaysUseCrystal and UnitExists("player") and not UnitHasVehicleUI("player") and UnitPowerType(unit) == Enum.PowerType.Mana
	local isEnabled = element.__isEnabled

	if (shouldEnable and not isEnabled) then

		if (element.frequentUpdates) then
			self:RegisterEvent("UNIT_POWER_FREQUENT", element.Override)
		else
			self:RegisterEvent("UNIT_POWER_UPDATE", element.Override)
		end

		self:RegisterEvent("UNIT_MAXPOWER", element.Override)

		element:Show()

		element.__isEnabled = true
		element.Override(self, "ElementEnable", "player", "MANA")

		--[[ Callback: AdditionalPower:PostVisibility(isVisible)
		Called after the element's visibility has been changed.

		* self      - the AdditionalPower element
		* isVisible - the current visibility state of the element (boolean)
		--]]
		if (element.PostVisibility) then
			element:PostVisibility(true)
		end

	elseif (not shouldEnable and (isEnabled or isEnabled == nil)) then

		self:UnregisterEvent("UNIT_MAXPOWER", element.Override)
		self:UnregisterEvent("UNIT_POWER_FREQUENT", element.Override)
		self:UnregisterEvent("UNIT_POWER_UPDATE", element.Override)

		element:Hide()

		element.__isEnabled = false
		element.Override(self, "ElementDisable", "player", "MANA")

		if (element.PostVisibility) then
			element:PostVisibility(false)
		end

	elseif (shouldEnable and isEnabled) then
		element.Override(self, event, unit, "MANA")
	end
end

-- Hide power crystal when mana is the primary resource.
local Power_UpdateVisibility = function(element, unit, cur, min, max)
	if (playerIsRetribution or PlayerFrameMod.db.profile.alwaysUseCrystal) then
		element:Show()
	else
		local powerType = UnitPowerType(unit)
		if (powerType == Enum.PowerType.Mana and not UnitHasVehicleUI("player")) then
			element:Hide()
		else
			element:Show()
		end
	end
end

-- 3.3.5a port: in Azeroth Survivors the crystal is the level bar,
-- filling with the experience towards the next level.
local Power_UpdateExperience = function(self, event, unit)
	local element = self.Power
	local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
	if (max <= 0) then
		max = 1
	end
	element:SetMinMaxValues(0, max)
	element:SetValue(cur)
	element:SetStatusBarColor(0/255, 170/255, 255/255) -- neon blue
	if (element.LevelText) then
		element.LevelText:SetText(UnitLevel("player"))
	end
	element:Show()
end

-- 3.3.5a port: the mana orb as the level bar, as the crystal above. LibOrb's own fill crops through
-- a scroll frame, which this client places off (a small half disc mid-orb), so the orb's fill
-- stays empty and a plain bar, the crystal's kind, fills the orb from below (element.Fill).
local Orb_UpdateExperience = function(self, event, unit)
	local element = self.AdditionalPower
	local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
	if (max <= 0) then
		max = 1
	end
	element:SetMinMaxValues(0, 1, true)
	element:SetValue(0, true)
	-- the bar keeps a size of its own (anchors do not size it): the orb's
	local fill = element.Fill
	fill:ClearAllPoints()
	fill:SetPoint("CENTER", element, "CENTER", 0, 0)
	fill:SetSize(element:GetWidth(), element:GetHeight())
	fill:SetMinMaxValues(0, max)
	fill:SetValue(cur)
	fill:SetStatusBarColor(0/255, 170/255, 255/255) -- neon blue, the crystal's
	if (element.LevelText) then
		element.LevelText:SetText(UnitLevel("player"))
	end
	element:Show()
end

-- Use custom colors for our power crystal. Does not apply to the Wrath crystal.
local Power_PostUpdateColor = function(element, unit, r, g, b)
	local config = ns.GetConfig("PlayerFrame")

	local _, pToken = UnitPowerType(unit)
	local color = pToken and config.PowerBarColors[pToken]
	if (color) then
		element:SetStatusBarColor(color[1], color[2], color[3])
	end
end

-- Toggle cast text color on protected casts.
local Cast_PostCastInterruptible = function(element, unit)
	if (element.notInterruptible) then
		element.Text:SetTextColor(unpack(element.Text.colorProtected))
	else
		element.Text:SetTextColor(unpack(element.Text.color))
	end
end

-- Toggle cast info and health info when castbar is visible.
local Cast_UpdateTexts = function(element)
	local health = element.__owner.Health

	if (element:IsShown()) then
		element.Text:Show()
		element.Time:Show()
		health.Value:Hide()
		health.Percent:Hide()
	else
		element.Text:Hide()
		element.Time:Hide()
		health.Value:Show()
		health.Percent:Show()
	end
end

-- Trigger PvPIndicator post update when combat status is toggled.
local CombatIndicator_PostUpdate = function(element, inCombat)
	element.__owner.PvPIndicator:ForceUpdate()
end

-- Only show Horde/Alliance badges, and hide them in combat.
local PvPIndicator_Override = function(self, event, unit)
	if (unit and unit ~= self.unit) then return end

	local element = self.PvPIndicator
	unit = unit or self.unit

	local status
	local factionGroup = UnitFactionGroup(unit) or "Neutral"

	if (factionGroup ~= "Neutral") then
		if (UnitIsPVPFreeForAll(unit)) then
		elseif (UnitIsPVP(unit)) then
			if (ns.IsRetail and unit == "player" and UnitIsMercenary(unit)) then
				if (factionGroup == "Horde") then
					factionGroup = "Alliance"
				elseif (factionGroup == "Alliance") then
					factionGroup = "Horde"
				end
			end
			status = factionGroup
		end
	end

	if (status and not self.CombatIndicator:IsShown()) then
		element:SetTexture(element[status])
		element:Show()
	else
		element:Hide()
	end

end

-- Update player frame based on player level.
local UnitFrame_UpdateTextures = function(self)
	local playerLevel = playerLevel or UnitLevel("player")
	local key = ns.API.GetLevelArt(playerLevel, playerXPDisabled)
	local config = ns.GetConfig("PlayerFrame")
	local db = config[key]

	local health = self.Health
	health:ClearAllPoints()
	health:SetPoint(unpack(db.HealthBarPosition))
	health:SetSize(unpack(db.HealthBarSize))
	health:SetStatusBarTexture(db.HealthBarTexture)
	health.colorClass = not HasColorPicker and PlayerFrameMod.db.profile.useClassColor
	health.baseColor = db.HealthBarColor

	if (not health.colorClass) then
		health:SetStatusBarColor(unpack(db.HealthBarColor))
	end
	if (health.UpdateColor and self.unit) then
		health.UpdateColor(self, "UpdateTextures", self.unit)
	end

	health:SetOrientation(db.HealthBarOrientation)
	health:SetSparkMap(db.HealthBarSparkMap)

	local healthPreview = self.Health.Preview
	healthPreview:SetStatusBarTexture(db.HealthBarTexture)
	healthPreview:SetOrientation(db.HealthBarOrientation)

	local healthBackdrop = self.Health.Backdrop
	healthBackdrop:ClearAllPoints()
	healthBackdrop:SetPoint(unpack(db.HealthBackdropPosition))
	healthBackdrop:SetSize(unpack(db.HealthBackdropSize))
	healthBackdrop:SetTexture(db.HealthBackdropTexture)
	healthBackdrop:SetVertexColor(unpack(db.HealthBackdropColor))

	local healPredict = self.HealthPrediction
	healPredict:SetTexture(db.HealthBarTexture)

	local absorb = self.HealthPrediction.absorbBar
	if (absorb) then
		absorb:SetStatusBarTexture(db.HealthBarTexture)
		absorb:SetStatusBarColor(unpack(db.HealthAbsorbColor))
		local orientation
		if (db.HealthBarOrientation == "UP") then
			orientation = "DOWN"
		elseif (db.HealthBarOrientation == "DOWN") then
			orientation = "UP"
		elseif (db.HealthBarOrientation == "LEFT") then
			orientation = "RIGHT"
		else
			orientation = "LEFT"
		end
		absorb:SetOrientation(orientation)
		absorb:SetSparkMap(db.HealthBarSparkMap)
	end
	ns.SurvivorsShield_Style(self, db)

	local power = self.Power
	power:ClearAllPoints()
	power:SetPoint(unpack(db.PowerBarPosition))
	power:SetSize(unpack(db.PowerBarSize))
	power:SetStatusBarTexture((PlayerFrameMod.db.profile.useWrathCrystal or ns.API.IsWinterVeil()) and db.PowerBarTextureWrath or db.PowerBarTexture)
	power:SetTexCoord(unpack(db.PowerBarTexCoord))
	power:SetOrientation(db.PowerBarOrientation)
	power:SetSparkMap(db.PowerBarSparkMap)

	local powerBackdrop = self.Power.Backdrop
	powerBackdrop:ClearAllPoints()
	powerBackdrop:SetPoint(unpack(db.PowerBackdropPosition))
	powerBackdrop:SetSize(unpack(db.PowerBackdropSize))
	powerBackdrop:SetTexture((PlayerFrameMod.db.profile.useWrathCrystal or ns.API.IsWinterVeil()) and db.PowerBackdropTextureWrath or db.PowerBackdropTexture)

	local powerCase = self.Power.Case
	powerCase:ClearAllPoints()
	powerCase:SetPoint(unpack(db.PowerBarForegroundPosition))
	powerCase:SetSize(unpack(db.PowerBarForegroundSize))
	powerCase:SetTexture(db.PowerBarForegroundTexture)
	powerCase:SetVertexColor(unpack(db.PowerBarForegroundColor))

	local mana = self.AdditionalPower
	mana:ClearAllPoints()
	mana:SetPoint(unpack(db.ManaOrbPosition))
	mana:SetSize(unpack(db.ManaOrbSize))
	if (type(db.ManaOrbTexture) == "table") then
		mana:SetStatusBarTexture(unpack(db.ManaOrbTexture))
	else
		mana:SetStatusBarTexture(db.ManaOrbTexture)
	end
	mana:SetStatusBarColor(unpack(config.PowerOrbColors.MANA))

	local manaBackdrop = self.AdditionalPower.Backdrop
	manaBackdrop:ClearAllPoints()
	manaBackdrop:SetPoint(unpack(db.ManaOrbBackdropPosition))
	manaBackdrop:SetSize(unpack(db.ManaOrbBackdropSize))
	manaBackdrop:SetTexture(db.ManaOrbBackdropTexture)
	manaBackdrop:SetVertexColor(unpack(db.ManaOrbBackdropColor))

	local manaShade = self.AdditionalPower.Shade
	manaShade:ClearAllPoints()
	manaShade:SetPoint(unpack(db.ManaOrbShadePosition))
	manaShade:SetSize(unpack(db.ManaOrbShadeSize))
	manaShade:SetTexture(db.ManaOrbShadeTexture)
	manaShade:SetVertexColor(unpack(db.ManaOrbShadeColor))

	local manaCase = self.AdditionalPower.Case
	manaCase:ClearAllPoints()
	manaCase:SetPoint(unpack(db.ManaOrbForegroundPosition))
	manaCase:SetSize(unpack(db.ManaOrbForegroundSize))
	manaCase:SetTexture(db.ManaOrbForegroundTexture)
	manaCase:SetVertexColor(unpack(db.ManaOrbForegroundColor))

	local cast = self.Castbar
	cast:ClearAllPoints()
	cast:SetPoint(unpack(db.HealthBarPosition))
	cast:SetSize(unpack(db.HealthBarSize))
	cast:SetStatusBarTexture(db.HealthBarTexture)
	cast:SetStatusBarColor(unpack(db.HealthCastOverlayColor))
	cast:SetOrientation(db.HealthBarOrientation)
	cast:SetSparkMap(db.HealthBarSparkMap)

	local threat = self.ThreatIndicator
	if (threat) then
		for key,texture in next,threat.textures do
			texture:ClearAllPoints()
			texture:SetPoint(unpack(db[key.."ThreatPosition"]))
			texture:SetSize(unpack(db[key.."ThreatSize"]))
			texture:SetTexture(db[key.."ThreatTexture"])
		end
	end

end

local UnitFrame_PostUpdate = function(self)
	UnitFrame_UpdateTextures(self)
end

-- Frame Script Handlers
--------------------------------------------
local UnitFrame_OnEvent = function(self, event, unit, ...)
	if (event == "PLAYER_ENTERING_WORLD") then
		playerXPDisabled = IsXPUserDisabled()
		playerLevel = UnitLevel("player")
		playerIsRetribution = playerClass == "PALADIN" and (ns.IsRetail and GetSpecialization() == SPEC_PALADIN_RETRIBUTION)

		self.Power:ForceUpdate()
		self.AdditionalPower:ForceUpdate()

	elseif (event == "PLAYER_SPECIALIZATION_CHANGED") then
		playerIsRetribution = playerClass == "PALADIN" and (ns.IsRetail and GetSpecialization() == SPEC_PALADIN_RETRIBUTION)

		self.Power:ForceUpdate()
		self.AdditionalPower:ForceUpdate()

	elseif (event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED") then
		self.Auras:ForceUpdate()

	elseif (event == "UNIT_ABSORB_AMOUNT_CHANGED") then


	elseif (event == "ENABLE_XP_GAIN") then
		playerXPDisabled = nil

	elseif (event == "DISABLE_XP_GAIN") then
		playerXPDisabled = true

	elseif (event == "PLAYER_LEVEL_UP") then
		playerLevel = UnitLevel("player")
	end

	UnitFrame_PostUpdate(self)
end

-- Azeroth Survivors: the run's shield (AZS_RUN.sh, of AZS_RUN.hpm) as a pale bar laid over the
-- health bar, filled to the share of the maximum health it holds, its end glowing, its
-- percentage beside the health value. Shared with the alternate player frame.
local SHIELD_COLOR = { .55, .8, 1, .55 }
local SHIELD_TEXT_COLOR = { .6, .85, 1 }
-- The glow at the shield's end, as the boss bar's front but fainter: a white core in a blue
-- halo, breathing.
local SHIELD_SPARK = [[Interface\CastingBar\UI-CastingBar-Spark]]
local SHIELD_GLOW_CORE = { 12, 28 }
local SHIELD_GLOW_HALO = { 48, 40 }
local SHIELD_GLOW_HALO_COLOR = { .45, .75, 1 }
local SHIELD_GLOW_HZ = 1.3
-- The bell shield of a priest's Mythic set: a gold band in the lower part of the bar (its share of the
-- bar's height), its end glowing in a paler gold, its percentage in gold behind the blue one. A wave that
-- fills or refreshes it flashes it white; in its last seconds it pulses faster, and it fades once it ends.
local BELL_COLOR = { 1, .77, .16, .9 }
local BELL_TEXT_COLOR = { 1, .84, .35 }
local BELL_GLOW_HALO_COLOR = { 1, .84, .35 }
local BELL_BAND_SHARE = .42
local BELL_EXPIRING_SECS = 3
local BELL_EXPIRING_HZ = 3
local BELL_FLASH_SECS = .3
local BELL_FADE_SECS = .4

-- No glow on an empty bar, nor past its end at full.
local Shield_UpdateGlow = function(shield)
	local share = shield:GetDisplayValue() or 0
	if (share <= .004 or share >= .996) then
		shield.halo:Hide()
		shield.core:Hide()
		return
	end
	local breathe = .5 + .5 * math.sin(GetTime() * SHIELD_GLOW_HZ * 2 * math.pi)
	shield.halo:SetAlpha(.2 + .12 * breathe)
	shield.core:SetAlpha(.28 + .12 * breathe)
	shield.halo:Show()
	shield.core:Show()
end

ns.SurvivorsShield_Create = function(self, health, healthValue, font)
	local shield = self:CreateBar()
	shield:SetAllPoints(health)
	shield:SetFrameLevel(health:GetFrameLevel() + 3)
	shield:SetSparkTexture("")
	shield:SetMinMaxValues(0, 1)
	shield:SetValue(0)
	shield:Hide()

	local front = shield:GetStatusBarTexture()
	local halo = shield:CreateTexture(nil, "ARTWORK")
	halo:SetTexture(SHIELD_SPARK)
	halo:SetTexCoord(0, 1, 25/80, 55/80)
	halo:SetBlendMode("ADD")
	halo:SetSize(SHIELD_GLOW_HALO[1], SHIELD_GLOW_HALO[2])
	halo:SetPoint("CENTER", front, "RIGHT", 0, 0)
	halo:SetVertexColor(unpack(SHIELD_GLOW_HALO_COLOR))
	halo:Hide()
	local core = shield:CreateTexture(nil, "OVERLAY")
	core:SetTexture(SHIELD_SPARK)
	core:SetTexCoord(0, 1, 25/80, 55/80)
	core:SetBlendMode("ADD")
	core:SetSize(SHIELD_GLOW_CORE[1], SHIELD_GLOW_CORE[2])
	core:SetPoint("CENTER", front, "RIGHT", 0, 0)
	core:SetVertexColor(1, 1, 1)
	core:Hide()
	shield.halo, shield.core = halo, core

	local text = healthValue:GetParent():CreateFontString(nil, "OVERLAY", nil, 1)
	text:SetPoint("LEFT", healthValue, "RIGHT", 10, 0)
	text:SetFontObject(font)
	text:SetTextColor(unpack(SHIELD_TEXT_COLOR))
	text:Hide()

	-- The bell shield of a priest's Mythic set (AZS_RUN.bsh, with AZS_RUN.bsl its seconds left): a gold band
	-- in the lower part of the bar, from 0 % like the shield, over it, so it shows at a full blue one too.
	local band = self:CreateBar()
	band:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT", 0, 0)
	band:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 0, 0)
	band:SetHeight(1)
	band:SetFrameLevel(shield:GetFrameLevel() + 1)
	band:SetSparkTexture("")
	band:SetMinMaxValues(0, 1)
	band:SetValue(0)
	band:Hide()
	local bandFront = band:GetStatusBarTexture()
	local bandHalo = band:CreateTexture(nil, "ARTWORK")
	bandHalo:SetTexture(SHIELD_SPARK)
	bandHalo:SetTexCoord(0, 1, 25/80, 55/80)
	bandHalo:SetBlendMode("ADD")
	bandHalo:SetSize(SHIELD_GLOW_HALO[1], SHIELD_GLOW_HALO[2])
	bandHalo:SetPoint("CENTER", bandFront, "RIGHT", 0, 0)
	bandHalo:SetVertexColor(unpack(BELL_GLOW_HALO_COLOR))
	bandHalo:Hide()
	local bandCore = band:CreateTexture(nil, "OVERLAY")
	bandCore:SetTexture(SHIELD_SPARK)
	bandCore:SetTexCoord(0, 1, 25/80, 55/80)
	bandCore:SetBlendMode("ADD")
	bandCore:SetSize(SHIELD_GLOW_CORE[1], SHIELD_GLOW_CORE[2])
	bandCore:SetPoint("CENTER", bandFront, "RIGHT", 0, 0)
	bandCore:SetVertexColor(1, 1, 1)
	bandCore:Hide()
	band.halo, band.core = bandHalo, bandCore
	-- The white flash over the filled part, when a wave fills or refreshes the shield.
	local flash = band:CreateTexture(nil, "OVERLAY")
	flash:SetTexture(1, 1, 1, 1)
	flash:SetAllPoints(bandFront)
	flash:SetBlendMode("ADD")
	flash:SetAlpha(0)

	local bandText = healthValue:GetParent():CreateFontString(nil, "OVERLAY", nil, 1)
	bandText:SetPoint("LEFT", healthValue, "RIGHT", 10, 0)
	bandText:SetFontObject(font)
	bandText:SetTextColor(unpack(BELL_TEXT_COLOR))
	bandText:Hide()

	local shown, bandShown
	local lastBsh, lastBsl, endsAt, flashAt, fadeAt = 0, nil, 0, nil, nil
	local watcher = CreateFrame("Frame")
	local elapsed = 0
	watcher:SetScript("OnUpdate", function(_, dt)
		-- The glow breathes every frame; the shield is read 20 times a second.
		if (shown) then
			Shield_UpdateGlow(shield)
		end
		if (bandShown) then
			Shield_UpdateGlow(band)
			-- The last seconds pulse faster, the band fades once it ends.
			local left = endsAt - GetTime()
			if (left < BELL_EXPIRING_SECS) then
				band:SetAlpha(.55 + .45 * (.5 + .5 * math.sin(GetTime() * BELL_EXPIRING_HZ * 2 * math.pi)))
			else
				band:SetAlpha(1)
			end
			if (flashAt) then
				local age = GetTime() - flashAt
				if (age >= BELL_FLASH_SECS) then
					flash:SetAlpha(0)
					flashAt = nil
				else
					flash:SetAlpha(.7 * (1 - age / BELL_FLASH_SECS))
				end
			end
		elseif (fadeAt) then
			local age = GetTime() - fadeAt
			if (age >= BELL_FADE_SECS) then
				band:Hide()
				bandHalo:Hide()
				bandCore:Hide()
				fadeAt = nil
			else
				band:SetAlpha(1 - age / BELL_FADE_SECS)
			end
		end
		elapsed = elapsed + dt
		if (elapsed < .05) then return end
		elapsed = 0
		local run = AZS_RUN
		local sh = run and run.ph and tonumber(run.sh) or 0
		local max = run and tonumber(run.hpm) or 0
		if (sh > 0 and max > 0) then
			local share = sh / max
			if (share > 1) then share = 1 end
			shield:SetValue(share)
			if (not shown) then
				shield:Show()
				text:Show()
				shown = true
			end
			text:SetFormattedText("+%d%%", math.floor(sh / max * 100 + .5))
		elseif (shown) then
			shield:SetValue(0, true)
			shield:Hide()
			halo:Hide()
			core:Hide()
			text:Hide()
			shown = nil
		end

		-- The bell shield: the server sends it only while one stands.
		local bsh = run and run.ph and tonumber(run.bsh) or 0
		if (bsh > 0 and max > 0) then
			local bsl = tonumber(run.bsl) or 0
			-- A new reading of the time left: a longer one than the time ran down to, or more shield, is a wave.
			if (run.bsl ~= lastBsl) then
				if (bandShown and (GetTime() + bsl > endsAt + .5 or bsh > lastBsh)) then
					flashAt = GetTime()
				end
				lastBsl = run.bsl
				endsAt = GetTime() + bsl
			end
			if (not bandShown) then
				band:SetHeight(math.max(1, health:GetHeight() * BELL_BAND_SHARE))
				band:SetAlpha(1)
				band:Show()
				bandText:Show()
				bandShown = true
				fadeAt = nil
				flashAt = GetTime()
			end
			band:SetHeight(math.max(1, health:GetHeight() * BELL_BAND_SHARE))
			local bshare = bsh / max
			if (bshare > 1) then bshare = 1 end
			band:SetValue(bshare)
			lastBsh = bsh
			-- Behind the blue percentage when there is one.
			bandText:ClearAllPoints()
			if (shown) then
				bandText:SetPoint("LEFT", text, "RIGHT", 6, 0)
			else
				bandText:SetPoint("LEFT", healthValue, "RIGHT", 10, 0)
			end
			bandText:SetFormattedText("+%d%%", math.floor(bsh / max * 100 + .5))
		elseif (bandShown) then
			bandShown = nil
			lastBsh, lastBsl = 0, nil
			bandText:Hide()
			bandHalo:Hide()
			bandCore:Hide()
			flash:SetAlpha(0)
			fadeAt = GetTime()
		end
	end)

	shield.band = band
	self.Health.Shield = shield
	return shield
end

ns.SurvivorsShield_Style = function(self, db)
	local shield = self.Health.Shield
	if (not shield) then return end
	shield.db = db
	shield:SetStatusBarTexture(db.HealthBarTexture)
	shield:SetStatusBarColor(unpack(SHIELD_COLOR))
	shield:SetOrientation(db.HealthBarOrientation)
	shield:SetSparkMap(db.HealthBarSparkMap)
	local band = shield.band
	if (band) then
		band:SetStatusBarTexture(db.HealthBarTexture)
		band:SetStatusBarColor(unpack(BELL_COLOR))
		band:SetOrientation(db.HealthBarOrientation)
		band:SetSparkMap(db.HealthBarSparkMap)
	end
end

local style = function(self, unit)

	local config = ns.GetConfig("PlayerFrame")

	self:SetSize(unpack(config.Size))
	self:SetHitRectInsets(unpack(config.HitRectInsets))
	self:SetFrameLevel(self:GetFrameLevel() + 2)

	-- Overlay for icons and text
	--------------------------------------------
	local overlay = CreateFrame("Frame", nil, self)
	overlay:SetFrameLevel(self:GetFrameLevel() + 7)
	overlay:SetAllPoints()

	self.Overlay = overlay

	-- Health
	--------------------------------------------
	local health = self:CreateBar()
	health:SetFrameLevel(health:GetFrameLevel() + 2)
	health.colorClass = not HasColorPicker and PlayerFrameMod.db.profile.useClassColor
	health.predictThreshold = .01

	self.Health = health
	self.Health.Override = ns.API.UpdateHealth
	self.Health.PostUpdate = Health_PostUpdate
	self.Health.PostUpdateColor = Health_PostUpdateColor
	if (not HasColorPicker) then
		self.Health.UpdateColor = Health_UpdateColor
	end

	local healthBackdrop = self:CreateTexture(nil, "BACKGROUND", nil, -1)

	self.Health.Backdrop = healthBackdrop

	local healthOverlay = CreateFrame("Frame", nil, health)
	healthOverlay:SetFrameLevel(overlay:GetFrameLevel())
	healthOverlay:SetAllPoints()

	self.Health.Overlay = healthOverlay

	local healthPreview = self:CreateBar(nil, health)
	healthPreview:SetAllPoints(health)
	healthPreview:SetFrameLevel(health:GetFrameLevel() - 1)
	healthPreview:DisableSmoothing(true)
	healthPreview:SetSparkTexture("")
	healthPreview:SetAlpha(.5)

	self.Health.Preview = healthPreview

	-- Health Prediction
	--------------------------------------------
	local healPredictFrame = CreateFrame("Frame", nil, health)
	healPredictFrame:SetFrameLevel(health:GetFrameLevel() + 2)

	local healPredict = healPredictFrame:CreateTexture(nil, "OVERLAY", nil, 1)
	healPredict.health = health
	healPredict.preview = healthPreview
	healPredict.maxOverflow = 1

	self.HealthPrediction = healPredict
	self.HealthPrediction.PostUpdate = HealPredict_PostUpdate

	-- Cast Overlay
	--------------------------------------------
	local castbar = self:CreateBar()
	castbar:SetFrameLevel(self:GetFrameLevel() + 5)
	castbar:DisableSmoothing(true)

	self.Castbar = castbar

	-- Cast Name
	--------------------------------------------
	local castText = healthOverlay:CreateFontString(nil, "OVERLAY", nil, 1)
	castText:SetPoint(unpack(config.HealthValuePosition))
	castText:SetFontObject(config.CastBarTextFont)
	castText:SetTextColor(unpack(config.CastBarTextColor))
	castText:SetJustifyH(config.HealthValueJustifyH)
	castText:SetJustifyV(config.HealthValueJustifyV)
	castText:Hide()
	castText.color = config.CastBarTextColor
	castText.colorProtected = config.CastBarTextProtectedColor

	self.Castbar.Text = castText
	self.Castbar.PostCastInterruptible = Cast_PostCastInterruptible

	-- Cast Time
	--------------------------------------------
	local castTime = healthOverlay:CreateFontString(nil, "OVERLAY", nil, 1)
	castTime:SetPoint(unpack(config.CastBarValuePosition))
	castTime:SetFontObject(config.CastBarValueFont)
	castTime:SetTextColor(unpack(config.CastBarTextColor))
	castTime:SetJustifyH(config.CastBarValueJustifyH)
	castTime:SetJustifyV(config.CastBarValueJustifyV)
	castTime:Hide()

	self.Castbar.Time = castTime

	self.Castbar:HookScript("OnShow", Cast_UpdateTexts)
	self.Castbar:HookScript("OnHide", Cast_UpdateTexts)

	-- Health Value
	--------------------------------------------
	local healthValue = healthOverlay:CreateFontString(nil, "OVERLAY", nil, 1)
	healthValue:SetPoint(unpack(config.HealthValuePosition))
	healthValue:SetFontObject(config.HealthValueFont)
	healthValue:SetTextColor(unpack(config.HealthValueColor))
	healthValue:SetJustifyH(config.HealthValueJustifyH)
	healthValue:SetJustifyV(config.HealthValueJustifyV)
	-- Current and maximum health, as the health bar of the run's HUD shows them.
	if (ns.IsRetail) then
		self:Tag(healthValue, prefix("[*:Health(false,short)]  [*:Absorb]"))
	else
		self:Tag(healthValue, prefix("[*:Health(false,short)]"))
	end

	self.Health.Value = healthValue

	-- Health Percentage
	--------------------------------------------
	local healthPerc = healthOverlay:CreateFontString(nil, "OVERLAY", nil, 1)
	healthPerc:SetPoint(unpack(config.HealthPercentagePosition))
	healthPerc:SetFontObject(config.HealthPercentageFont)
	healthPerc:SetTextColor(unpack(config.HealthPercentageColor))
	healthPerc:SetJustifyH(config.HealthPercentageJustifyH)
	healthPerc:SetJustifyV(config.HealthPercentageJustifyV)
	self:Tag(healthPerc, prefix("[*:HealthPercent(true)]"))

	self.Health.Percent = healthPerc

	-- Absorb Bar
	--------------------------------------------
	if (ns.IsRetail) then
		local absorb = self:CreateBar()
		absorb:SetAllPoints(health)
		absorb:SetFrameLevel(health:GetFrameLevel() + 3)

		--self.Health.absorbBar = absorb
		self.HealthPrediction.absorbBar = absorb
	end
	if (not ns.IsRetail) then
		ns.SurvivorsShield_Create(self, health, healthValue, config.HealthValueFont)
	end

	-- Power Crystal
	--------------------------------------------
	local power = self:CreateBar()
	power:SetFrameLevel(self:GetFrameLevel() - 2)
	power.frequentUpdates = true
	power.displayAltPower = true

	self.Power = power
	self.Power.Override = ns.API.UpdatePower
	self.Power.PostUpdate = Power_UpdateVisibility
	self.Power.PostUpdateColor = not (PlayerFrameMod.db.profile.useWrathCrystal or ns.API.IsWinterVeil()) and Power_PostUpdateColor

	local powerBackdrop = power:CreateTexture(nil, "BACKGROUND", nil, -2)
	local powerCase = power:CreateTexture(nil, "ARTWORK", nil, 2)

	self.Power.Backdrop = powerBackdrop
	self.Power.Case = powerCase

	-- Power Value
	--------------------------------------------
	local powerValue = power:CreateFontString(nil, "OVERLAY", nil, 1)
	powerValue:SetPoint(unpack(config.PowerValuePosition))
	powerValue:SetFontObject(config.PowerValueFont)
	powerValue:SetTextColor(unpack(config.PowerValueColor))
	powerValue:SetJustifyH(config.PowerValueJustifyH)
	powerValue:SetJustifyV(config.PowerValueJustifyV)
	self:Tag(powerValue, prefix("[*:Power]"))

	self.Power.Value = powerValue

	-- 3.3.5a port: the crystal shows experience and the level, not the power.
	if (ns.IsWrath) then
		self.Power.Override = Power_UpdateExperience
		self.Power.PostUpdate = nil
		self.Power.PostUpdateColor = nil
		self.Power.UpdateColor = function(frame) frame.Power:SetStatusBarColor(0/255, 170/255, 255/255) end
		self:Untag(powerValue)
		powerValue:Hide()
		-- The level is the crystal's one number: larger, centred in the stone, bright. A string of
		-- its own, sized before its first text: a re-sized tag string falls back to the small font.
		local levelText = power:CreateFontString(nil, "OVERLAY")
		levelText:SetFontObject(ns.API.GetFont(28, true))
		levelText:SetPoint("CENTER", power, "CENTER", 0, -6)
		levelText:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3], .95)
		levelText:SetText(UnitLevel("player"))
		self.Power.LevelText = levelText
		local updateExperience = function(frame) frame.Power:ForceUpdate() end
		self:RegisterEvent("PLAYER_XP_UPDATE", updateExperience, true)
		self:RegisterEvent("PLAYER_LEVEL_UP", updateExperience, true)
	end

	-- ManaText Value
	-- *when mana isn't primary resource
	--------------------------------------------
	local manaText = power:CreateFontString(nil, "OVERLAY", nil, 1)
	manaText:SetPoint(unpack(config.ManaTextPosition))
	manaText:SetFontObject(config.ManaTextFont)
	manaText:SetTextColor(unpack(config.ManaTextColor))
	manaText:SetJustifyH(config.ManaTextJustifyH)
	manaText:SetJustifyV(config.ManaTextJustifyV)
	self:Tag(manaText, prefix("[*:ManaText:Low]"))

	self.Power.ManaText = manaText

	-- 3.3.5a port: the crystal shows the level alone, not the mana beside it.
	if (ns.IsWrath) then
		self:Untag(manaText)
		manaText:Hide()
	end

	-- Mana Orb
	--------------------------------------------
	local mana = self:CreateOrb()
	mana:SetFrameLevel(self:GetFrameLevel() - 2)
	mana.displayPairs = {}
	mana.frequentUpdates = true

	self.AdditionalPower = mana
	self.AdditionalPower.Override = ns.API.UpdateAdditionalPower
	self.AdditionalPower.OverrideVisibility = Mana_UpdateVisibility

	local manaCaseFrame = CreateFrame("Frame", nil, mana)
	manaCaseFrame:SetFrameLevel(mana:GetFrameLevel() + 1)
	manaCaseFrame:SetAllPoints()

	local manaBackdrop = mana:CreateTexture(nil, "BACKGROUND", nil, -2)
	local manaShade = manaCaseFrame:CreateTexture(nil, "ARTWORK", nil, 1)
	local manaCase = manaCaseFrame:CreateTexture(nil, "ARTWORK", nil, 2)

	self.AdditionalPower.Backdrop = manaBackdrop
	self.AdditionalPower.Shade = manaShade
	self.AdditionalPower.Case = manaCase

	-- Mana Orb Value
	--------------------------------------------
	local manaValue = manaCaseFrame:CreateFontString(nil, "OVERLAY", nil, 1)
	manaValue:SetPoint(unpack(config.ManaValuePosition))
	manaValue:SetFontObject(config.ManaValueFont)
	manaValue:SetTextColor(unpack(config.ManaValueColor))
	manaValue:SetJustifyH(config.ManaValueJustifyH)
	manaValue:SetJustifyV(config.ManaValueJustifyV)
	self:Tag(manaValue, prefix("[*:Mana]"))

	self.AdditionalPower.Value = manaValue

	-- 3.3.5a port: Azeroth Survivors' level bar is the mana orb for every class, filling with the
	-- experience, the level its one number; the crystal stays hidden (alwaysUseCrystal keeps it).
	if (ns.IsWrath and not PlayerFrameMod.db.profile.alwaysUseCrystal) then
		self.Power.Override = function(frame) frame.Power:Hide() end
		self:Untag(manaValue)
		manaValue:Hide()
		local orbLevel = manaCaseFrame:CreateFontString(nil, "OVERLAY", nil, 3)
		orbLevel:SetFontObject(ns.API.GetFont(28, true))
		-- Past the font cache's 34: the level fills the orb's glass.
		orbLevel:SetFont([[Fonts\FRIZQT__.TTF]], 60, "OUTLINE")
		orbLevel:SetPoint("CENTER", mana, "CENTER", 0, 0)
		orbLevel:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3], .95)
		orbLevel:SetText(UnitLevel("player"))
		self.AdditionalPower.LevelText = orbLevel
		local orbFill = self:CreateBar()
		-- over the orb's glass backdrop, under its shade and case
		orbFill:SetParent(mana)
		orbFill:SetFrameLevel(mana:GetFrameLevel() + 1)
		manaCaseFrame:SetFrameLevel(mana:GetFrameLevel() + 2)
		orbFill:SetStatusBarTexture(ns.API.GetMedia("orb2"))
		orbFill:SetOrientation("UP")
		self.AdditionalPower.Fill = orbFill
		self.AdditionalPower.Override = Orb_UpdateExperience
		self.AdditionalPower.OverrideVisibility = function(frame)
			local element = frame.AdditionalPower
			element.__isEnabled = true
			element:Show()
			Orb_UpdateExperience(frame)
		end
		local updateOrb = function(frame) frame.AdditionalPower:ForceUpdate() end
		self:RegisterEvent("PLAYER_XP_UPDATE", updateOrb, true)
		self:RegisterEvent("PLAYER_LEVEL_UP", updateOrb, true)
	end

	-- CombatFeedback Text
	--------------------------------------------
	local feedbackText = overlay:CreateFontString(nil, "OVERLAY")
	feedbackText:SetPoint(config.CombatFeedbackPosition[1], self[config.CombatFeedbackAnchorElement], unpack(config.CombatFeedbackPosition))
	feedbackText:SetFontObject(config.CombatFeedbackFont)
	feedbackText.feedbackFont = config.CombatFeedbackFont
	feedbackText.feedbackFontLarge = config.CombatFeedbackFontLarge
	feedbackText.feedbackFontSmall = config.CombatFeedbackFontSmall

	self.CombatFeedback = feedbackText

	-- Combat Indicator
	--------------------------------------------
	local combatIndicator = overlay:CreateTexture(nil, "OVERLAY", nil, -2)
	combatIndicator:SetSize(unpack(config.CombatIndicatorSize))
	combatIndicator:SetPoint(unpack(config.CombatIndicatorPosition))
	combatIndicator:SetTexture(config.CombatIndicatorTexture)
	combatIndicator:SetVertexColor(unpack(config.CombatIndicatorColor))

	self.CombatIndicator = combatIndicator
	self.CombatIndicator.PostUpdate = CombatIndicator_PostUpdate

	-- PvP Indicator
	--------------------------------------------
	local PvPIndicator = overlay:CreateTexture(nil, "OVERLAY", nil, -2)
	PvPIndicator:SetSize(unpack(config.PvPIndicatorSize))
	PvPIndicator:SetPoint(unpack(config.PvPIndicatorPosition))
	PvPIndicator.Alliance = config.PvPIndicatorAllianceTexture
	PvPIndicator.Horde = config.PvPIndicatorHordeTexture

	self.PvPIndicator = PvPIndicator
	self.PvPIndicator.Override = PvPIndicator_Override

	-- Threat Indicator
	--------------------------------------------
	local threatIndicator = CreateFrame("Frame", nil, self)
	threatIndicator:SetFrameLevel(self:GetFrameLevel() - 2)
	threatIndicator:SetAllPoints()

	threatIndicator.textures = {
		Health = threatIndicator:CreateTexture(nil, "BACKGROUND", nil, -3),
		PowerBar = power:CreateTexture(nil, "BACKGROUND", nil, -3),
		PowerBackdrop = power:CreateTexture(nil, "ARTWORK", nil, 1),
		ManaOrb = mana:CreateTexture(nil, "BACKGROUND", nil, -3),
	}
	threatIndicator.Show = function(self)
		self.isShown = true
		for key,texture in next,self.textures do
			texture:Show()
		end
	end
	threatIndicator.Hide = function(self)
		self.isShown = nil
		for key,texture in next,self.textures do
			texture:Hide()
		end
	end
	threatIndicator.PostUpdate = function(self, unit, status, r, g, b)
		if (self.isShown) then
			for key,texture in next,self.textures do
				texture:SetVertexColor(r, g, b)
			end
		end
	end

	self.ThreatIndicator = threatIndicator

	-- Auras
	--------------------------------------------
	local auras = CreateFrame("Frame", nil, self)
	auras:SetSize(unpack(config.AurasSize))
	auras:SetPoint(unpack(config.AurasPosition))
	auras.size = config.AuraSize
	auras.spacing = config.AuraSpacing
	auras.numTotal = config.AurasNumTotal
	auras.disableMouse = config.AurasDisableMouse
	auras.disableCooldown = config.AurasDisableCooldown
	auras.onlyShowPlayer = config.AurasOnlyShowPlayer
	auras.showStealableBuffs = config.AurasShowStealableBuffs
	auras.showBuffType = false
	auras.showDebuffType = true
	auras.initialAnchor = config.AurasInitialAnchor
	auras["spacing-x"] = config.AurasSpacingX
	auras["spacing-y"] = config.AurasSpacingY
	auras["growth-x"] = config.AurasGrowthX
	auras["growth-y"] = config.AurasGrowthY
	auras.tooltipAnchor = config.AurasTooltipAnchor
	auras.sortMethod = config.AurasSortMethod
	auras.sortDirection = config.AurasSortDirection
	auras.reanchorIfVisibleChanged = true
	auras.CreateButton = ns.AuraStyles.CreateButton
	auras.PostUpdateButton = ns.IsRetail and ns.AuraStyles.PlayerPostUpdateButton or PlayerPostUpdateAura
	auras.CustomFilter = ns.AuraFilters.PlayerAuraFilter -- classic
	auras.FilterAura = ns.AuraFilters.PlayerAuraFilter -- retail
	auras.PreSetPosition = ns.AuraSorts.Default -- only in classic
	auras.SortAuras = ns.AuraSorts.DefaultFunction -- only in retail
	auras.GetPlayerBuffs = function(element, unit)
		if (unit == "player" and AZS_GetRunTime) then
			return AZS_PLAYER_BUFFS, AZS_GetRunTime() or 0
		end
	end
	_G.AZS_RefreshPlayerBuffs = function()
		if (auras.ForceUpdate and self:IsElementEnabled("Auras")) then
			auras:ForceUpdate()
		end
	end

	self.Auras = auras

	-- Seasonal Flavors
	--------------------------------------------
	-- Feast of Winter Veil
	if (ns.API.IsWinterVeil()) then
		local winterVeilPower = power:CreateTexture(nil, "OVERLAY", nil, 0)
		winterVeilPower:SetSize(unpack(config.Seasonal.WinterVeilPowerSize))
		winterVeilPower:SetPoint(unpack(config.Seasonal.WinterVeilPowerPlace))
		winterVeilPower:SetTexture(config.Seasonal.WinterVeilPowerTexture)

		self.Power.WinterVeil = winterVeilPower

		local winterVeilMana = manaCaseFrame:CreateTexture(nil, "OVERLAY", nil, 0)
		winterVeilMana:SetSize(unpack(config.Seasonal.WinterVeilManaSize))
		winterVeilMana:SetPoint(unpack(config.Seasonal.WinterVeilManaPlace))
		winterVeilMana:SetTexture(config.Seasonal.WinterVeilManaTexture)

		self.AdditionalPower.WinterVeil = winterVeilMana
	end

	-- Love is in the Air
	if (ns.API.IsLoveFestival()) then
		combatIndicator:SetSize(unpack(config.Seasonal.LoveFestivalCombatIndicatorSize))
		combatIndicator:ClearAllPoints()
		combatIndicator:SetPoint(unpack(config.Seasonal.LoveFestivalCombatIndicatorPosition))
		combatIndicator:SetTexture(config.Seasonal.LoveFestivalCombatIndicatorTexture)
		combatIndicator:SetVertexColor(unpack(config.Seasonal.LoveFestivalCombatIndicatorColor))
	end

	-- Register events to handle texture updates.
	self:RegisterEvent("PLAYER_ALIVE", UnitFrame_OnEvent, true)
	self:RegisterEvent("PLAYER_ENTERING_WORLD", UnitFrame_OnEvent, true)
	self:RegisterEvent("DISABLE_XP_GAIN", UnitFrame_OnEvent, true)
	self:RegisterEvent("ENABLE_XP_GAIN", UnitFrame_OnEvent, true)
	self:RegisterEvent("PLAYER_LEVEL_UP", UnitFrame_OnEvent, true)
	self:RegisterEvent("PLAYER_XP_UPDATE", UnitFrame_OnEvent, true)
	self:RegisterEvent("PLAYER_REGEN_ENABLED", UnitFrame_OnEvent, true)
	self:RegisterEvent("PLAYER_REGEN_DISABLED", UnitFrame_OnEvent, true)

	if (ns.IsRetail) then
		--self:RegisterEvent("UNIT_HEALTH", UnitFrame_OnEvent)
		--self:RegisterEvent("UNIT_MAXHEALTH", UnitFrame_OnEvent)
		--self:RegisterEvent("UNIT_HEAL_PREDICTION", UnitFrame_OnEvent)
		self:RegisterEvent("UNIT_ABSORB_AMOUNT_CHANGED", UnitFrame_OnEvent)
		--self:RegisterEvent("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", UnitFrame_OnEvent)

		if (playerClass == "PALADIN") then
			self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", UnitFrame_OnEvent)
		end
	end

	-- Textures need an update when frame is displayed.
	self.PostUpdate = UnitFrame_PostUpdate

end

PlayerFrameMod.CreateUnitFrames = function(self)

	local unit, name = "player", "Player"

	oUF:RegisterStyle(ns.Prefix..name, style)
	oUF:SetActiveStyle(ns.Prefix..name)

	self.frame = ns.UnitFrame.Spawn(unit, ns.Prefix.."UnitFrame"..name)

	local enabled = true

	self.frame.Enable = function(self)
		enabled = true
		RegisterAttributeDriver(self, "unit", "[vehicleui]vehicle; player")
		self:Show()
	end

	self.frame.Disable = function(self)
		enabled = false
		UnregisterAttributeDriver(self, "unit")
		self:Hide()
	end

	self.frame.IsEnabled = function(self)
		return enabled
	end

	UnregisterUnitWatch(self.frame)
	self.frame:SetAttribute("toggleForVehicle", false)

end

PlayerFrameMod.Update = function(self)

	if (not HasColorPicker) then
		self.frame.Health.colorClass = self.db.profile.useClassColor

		if (self.db.profile.useClassColor) then
			self.frame.Health:ForceUpdate()
		else
			-- Seems like a lot, but we stored different health colors for different frame textures,
			-- so we need to figure out what texture set the player is using before choosing color.
			local playerLevel = playerLevel or UnitLevel("player")
			local key = ns.API.GetLevelArt(playerLevel, playerXPDisabled)
			local config = ns.GetConfig("PlayerFrame")
			local db = config[key]
			self.frame.Health:SetStatusBarColor(unpack(db.HealthBarColor))
			self.frame.Health:ForceUpdate()
		end
	end

	if (self.db.profile.showAuras) then
		self.frame:EnableElement("Auras")
		self.frame.Auras:ForceUpdate()
	else
		self.frame:DisableElement("Auras")
	end

	if (self.db.profile.showCastbar) then
		self.frame:EnableElement("Castbar")
		self.frame.Castbar:ForceUpdate()
	else
		self.frame:DisableElement("Castbar")
	end

	if (self.db.profile.useWrathCrystal or ns.API.IsWinterVeil()) then
		self.frame.Power.PostUpdateColor = nil
		self.frame.Power:SetStatusBarColor(1,1,1,1)
	else
		self.frame.Power.PostUpdateColor = Power_PostUpdateColor
	end

	if (self.frame:IsElementEnabled("Power")) then
		self.frame.Power:ForceUpdate()
	end
	if (self.frame:IsElementEnabled("AdditionalPower")) then
		self.frame.AdditionalPower:ForceUpdate()
	end

	self.frame:PostUpdate()
end

-- Azeroth Survivors: the run's Interface panel calls this on Okay/Defaults (Settings.lua),
-- so "Health Bar in Class Colour" shows at once, without a reload.
AZS_ApplyPlayerHealthColor = function()
	local frame = PlayerFrameMod.frame
	if (frame and frame.Health and frame.Health.ForceUpdate and frame.unit) then
		frame.Health:ForceUpdate()
	end
end

PlayerFrameMod.OnEnable = function(self)
	self:CreateUnitFrames()
	self:CreateAnchor(HUD_EDIT_MODE_PLAYER_FRAME_LABEL or PLAYER)

	ns.MovableModulePrototype.OnEnable(self)
end

PlayerFrameMod.OnInitialize = function(self)
	self:RegisterEvent("PLAYER_ENTERING_WORLD", "DelayedEnable")
end

PlayerFrameMod.DelayedEnable = function(self)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD", "DelayedEnable")
	ns.UnitFrameModule.OnInitialize(self)
	self:Enable()
	self.frame:UpdateAllElements("DelayedEnable")
end
