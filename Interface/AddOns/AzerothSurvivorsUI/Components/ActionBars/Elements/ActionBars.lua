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

if (ns.API.IsAddOnEnabled("ConsolePort_Bar")) then return end

local ActionBarMod = ns:NewModule("ActionBars", "LibMoreEvents-1.0", "LibFadingFrames-1.0", "AceConsole-3.0", "AceTimer-3.0")
ActionBarMod:SetEnabledState(false)

-- Lua API
local next = next
local pairs = pairs
local string_format = string.format
local tonumber = tonumber
local unpack = unpack

-- GLOBALS: C_LevelLink, hooksecurefunc, InCombatLockdown, IsMounted, UnitIsDeadOrGhost
-- GLOBALS: CreateFrame, ClearOverrideBindings, RegisterStateDriver, UnregisterStateDriver, UIParent

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local GetMedia = ns.API.GetMedia
local IsAddOnEnabled = ns.API.IsAddOnEnabled
local RegisterCooldown = ns.Widgets.RegisterCooldown
local UIHider = ns.Hider
local noop = ns.Noop

-- Return blizzard barID by from own bar numbers.
local BAR_TO_ID = {
	[1] = 1,
	[2] = BOTTOMLEFT_ACTIONBAR_PAGE,
	[3] = BOTTOMRIGHT_ACTIONBAR_PAGE,
	[4] = RIGHT_ACTIONBAR_PAGE,
	[5] = LEFT_ACTIONBAR_PAGE
}
if (ns.IsRetail) then
	BAR_TO_ID[6] = MULTIBAR_5_ACTIONBAR_PAGE
	BAR_TO_ID[7] = MULTIBAR_6_ACTIONBAR_PAGE
	BAR_TO_ID[8] = MULTIBAR_7_ACTIONBAR_PAGE
end

-- Return our bar number from blizzard barID.
local ID_TO_BAR = {}
for i,j in next,BAR_TO_ID do ID_TO_BAR[j] = i end

-- Module defaults.
local defaults = { profile = ns:Merge({
	outOfRangeColoring = "button", -- "button", "hotkey"
	tooltip = "enabled", -- "enabled", "disabled", "nocombat"
	-- 3.3.5a port: Azeroth Survivors shows every slot, so the run's free spell slots are seen.
	showGrid = true, -- empty buttons should be hidden by default, only visible when moving spells
	colors = {
		range = { 1, .15, .15 },
		mana = { .25, .25, 1 }
	},
	hideElements = {
		macro = true,
		hotkey = false,
		equipped = true, -- use brighter border?
		border = false,
		borderIfEmpty = true
	},
	keyBoundTarget = false, -- will be set by the actionbar object on each of its buttons
	keyBoundClickButton = "LeftButton", -- just leave this as is
	clickOnDown = false, 
	cooldownCount = nil, -- nil: use cvar, true/false: enable/disable
	lossOfControlCooldown = true,
	flyoutDirection = "UP",
	actionButtonUI = true, -- register the button with SetActionUIButton, this has some side-effects if the button changes from action type to another type, but is required for certain UI integrations. Recommended to only set on pure type=action buttons
	assistedHighlight = true, -- requires actionButtonUI to be set to work
	spellCastVFX = false, -- enable cast vfx
	text = {
		hotkey = {
			font = {
				fontObject = GetFont(15, "Outline", "Number"),
				size = 17,
				flags = "THINOUTLINE"
			},
			color = { 128/255, 128/255, 128/255, .75 },
			position = {
				anchor = "TOPLEFT",
				relAnchor = "TOPLEFT",
				offsetX = 3, 
				offsetY = -3 
			},
			justifyH = "LEFT",
			justifyV = "TOP"
		},
		count = {
			font = {
				fontObject = GetFont(16, "Outline", "Number"),
				size = 18,
				flags = "THINOUTLINE"
			},
			color = { 229/255, 178/255, 38/255, .85 },
			position = {
				anchor = "BOTTOMRIGHT",
				relAnchor = "BOTTOMRIGHT",
				offsetX = -3,
				offsetY = 3 
			},
			justifyH = "RIGHT",
			justifyV = "MIDDLE"
		},
		macro = {
			font = {
				fontObject = GetFont(10, "Outline", "Number"),
				size = 10,
				flags = "THINOUTLINE"
			},
			color = { 128/255, 128/255, 128/255, .75 },
			position = {
				anchor = "BOTTOM",
				relAnchor = "BOTTOM",
				offsetX = 0,
				offsetY = 2
			},
			justifyH = "CENTER",
			justifyV = "BOTTOM"
		}
	}
}, ns.MovableModulePrototype.defaults) }

-- Generate module defaults on the fly
-- to recalculate default values relying on
-- changing factors like user interface scale.
-- Where a mode seats the primary bar for its run (AZS_SetModeActionBar): an anchor point of the screen, the saved
-- height kept; nil leaves the bar at its saved place. Not saved: it ends with the run.
local modeBarPoint

ActionBarMod.GenerateDefaults = function(self)
	local touch = AZS_TouchInfo and AZS_TouchInfo()
	defaults.profile.bars = {
		[1] = ns:Merge({ --[[ primary action bar ]]
			enabled = true,
			enableBarFading = false, -- 3.3.5a port: no fading, every slot stays in view
			numbuttons = 6, -- 3.3.5a port: a run holds six spells at most
			fadeFrom = 8,
			layout = "zigzag",
			startAt = 9, -- at which button the zigzag pattern should begin
			growth = "horizontal", -- which direction the bar goes in
			growthHorizontal = "RIGHT", -- the bar's horizontal growth direction
			growthVertical = "UP", -- the bar's vertical growth direction
			visibility = {
				dragon = true,
				possess = true,
				overridebar = true,
				vehicleui = true
			},
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = touch and "BOTTOM" or "BOTTOMLEFT",
				[2] = touch and 0 or 60 * ns.API.GetEffectiveScale(),
				[3] = 42 * ns.API.GetEffectiveScale()
			}
		}, ns.ActionBar.defaults),

		[2] = ns:Merge({ --[[ bottomleft multibar ]]
			enabled = false,
			enableBarFading = true,
			fadeFrom = 1,
			layout = "zigzag",
			startAt = 2, -- at which button the zigzag pattern should begin
			growth = "horizontal", -- which direction the bar goes in
			growthHorizontal = "RIGHT", -- the bar's horizontal growth direction
			growthVertical = "DOWN", -- the bar's vertical growth direction
			offset = (64 - 44 + 8)/64, -- 28
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "BOTTOMLEFT",
				[2] = 752 * ns.API.GetEffectiveScale(),
				[3] = 42 * ns.API.GetEffectiveScale()
			}
		}, ns.ActionBar.defaults),

		[3] = ns:Merge({ --[[ bottomright multibar ]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = 6,
			growth = "vertical",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "RIGHT",
				[2] = -40 * ns.API.GetEffectiveScale(),
				[3] = 0
			}
		}, ns.ActionBar.defaults),

		[4] = ns:Merge({ --[[ right multibar 1 ]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = 6,
			growth = "vertical",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "RIGHT",
				[2] = -194 * ns.API.GetEffectiveScale(),
				[3] = 0
			}
		}, ns.ActionBar.defaults),

		[5] = ns:Merge({ --[[ right multibar 2 ]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = 6,
			growth = "vertical",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "RIGHT",
				[2] = -348 * ns.API.GetEffectiveScale(),
				[3] = 0
			}
		}, ns.ActionBar.defaults)
	}

	if (ns.IsRetail) then
		defaults.profile.bars[6] = ns:Merge({ --[[]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = NUM_ACTIONBAR_BUTTONS,
			growth = "horizontal",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "CENTER",
				[2] = 0,
				[3] = 82 * ns.API.GetEffectiveScale()
			}
		}, ns.ActionBar.defaults)

		defaults.profile.bars[7] = ns:Merge({ --[[]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = NUM_ACTIONBAR_BUTTONS,
			growth = "horizontal",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "CENTER",
				[2] = 0,
				[3] = 0
			}
		}, ns.ActionBar.defaults)

		defaults.profile.bars[8] = ns:Merge({ --[[]]
			enabled = false,
			fadeAlone = true,
			layout = "grid",
			breakpoint = NUM_ACTIONBAR_BUTTONS,
			growth = "horizontal",
			growthHorizontal = "RIGHT",
			growthVertical = "DOWN",
			savedPosition = {
				scale = ns.API.GetEffectiveScale(),
				[1] = "CENTER",
				[2] = 0,
				[3] = -82 * ns.API.GetEffectiveScale()
			}
		}, ns.ActionBar.defaults)
	end

	return defaults
end

local style = function(self)

	local db = ns.GetConfig("ActionButton")

	local m = db.ButtonMaskTexture
	local b = "" -- GetMedia("blank")

	self:SetAttribute("buttonLock", true)
	self:SetSize(unpack(db.ButtonSize))
	self:SetHitRectInsets(unpack(db.ButtonHitRects))
	self.hitRects = { unpack(db.ButtonHitRects) }

	self.PushedTexture = self.PushedTexture or self:GetPushedTexture()
	self.HighlightTexture = self.HighlightTexture or self:GetHighlightTexture()
	self.CheckedTexture = self.CheckedTexture or self:GetCheckedTexture()

	-- hide unused elements
	self.NewActionTexture:SetParent(UIHider) -- initial hiding
	self.NewActionTexture:Hide() -- initial hiding
	self.NewActionTexture = false -- should be enough, LAB checks for existence before running methods 
	self.NormalTexture:SetTexture("") -- default border texture
	self.NormalTexture:SetParent(UIHider)
	self.SpellHighlightAnim:Stop() -- default spell highlight, we use our own
	self.SpellHighlightTexture:SetParent(UIHider)

	-- Some sort of border/normal texture I just can't get rid of
	self:DisableDrawLayer("ARTWORK")

	-- Custom slot texture
	self.backdrop = self:CreateTexture(nil, "BACKGROUND", nil, -7)
	self.backdrop:SetSize(unpack(db.ButtonBackdropSize))
	self.backdrop:SetPoint(unpack(db.ButtonBackdropPosition))
	self.backdrop:SetTexture(db.ButtonBackdropTexture)
	self.backdrop:SetVertexColor(unpack(db.ButtonBackdropColor))

	-- Icon
	-- remove default mask texture
	for i = 1, self.icon:GetNumMaskTextures() do
		self.icon:RemoveMaskTexture(self.icon:GetMaskTexture(i))
	end

	-- 3.3.5a port: this client ignores sublevels, so above the backdrop takes the next layer.
	self.icon:SetDrawLayer("BORDER", -7)
	self.icon:ClearAllPoints()
	self.icon:SetPoint(unpack(db.ButtonIconPosition))
	self.icon:SetSize(unpack(db.ButtonIconSize))
	self.icon:SetMask(m)

	self:GetPushedTexture():SetTexture(m)
	self:GetPushedTexture():SetVertexColor(1, 1, 1, .2)
	self:GetPushedTexture():SetAllPoints(self.icon)
	self:GetPushedTexture():SetBlendMode("ADD")
	self:GetPushedTexture():SetDrawLayer("OVERLAY", 2)

	self:GetCheckedTexture():SetTexture(m)
	self:GetCheckedTexture():SetVertexColor(1, .82, .1, .2)
	self:GetCheckedTexture():SetAllPoints(self.icon)
	self:GetCheckedTexture():SetBlendMode("ADD")
	self:GetCheckedTexture():SetDrawLayer("OVERLAY", 1)

	self:GetHighlightTexture():SetTexture(m)
	self:GetHighlightTexture():SetVertexColor(1, 1, 1, .2)
	self:GetHighlightTexture():SetAllPoints(self.icon)
	self:GetHighlightTexture():SetBlendMode("ADD")
	self:GetHighlightTexture():SetDrawLayer("HIGHLIGHT")

	-- Autoattack flash
	self.Flash:SetDrawLayer("OVERLAY", 2)
	self.Flash:SetAllPoints(self.icon)
	self.Flash:SetVertexColor(1, 0, 0, .25)
	self.Flash:SetTexture(m)
	self.Flash:Hide()

	-- Button cooldown frame
	-- ToDo: Make all this more streamlined through the back-end
	self.cooldown:SetFrameLevel(self:GetFrameLevel() + 1)
	self.cooldown:ClearAllPoints()
	self.cooldown:SetAllPoints(self.icon)
	self.cooldown:SetUseCircularEdge(true)
	self.cooldown:SetReverse(false)
	self.cooldown:SetSwipeTexture(m)
	self.cooldown:SetDrawSwipe(true)
	self.cooldown:SetBlingTexture(b, 0, 0, 0, 0)
	self.cooldown:SetDrawBling(false)
	self.cooldown:SetEdgeTexture(b)
	self.cooldown:SetDrawEdge(false)
	self.cooldown:SetHideCountdownNumbers(true)

	self.UpdateCharge = function(self)
		local m = db.ButtonMaskTexture
		local b = GetMedia("blank")

		local cooldown = self.chargeCooldown
		if (not cooldown) then return end

		cooldown:SetFrameStrata(self:GetFrameStrata())
		cooldown:SetFrameLevel(self:GetFrameLevel() + 2)
		cooldown:SetUseCircularEdge(true)
		cooldown:SetReverse(false)
		cooldown:SetSwipeTexture(m)
		cooldown:SetDrawSwipe(true)
		cooldown:SetBlingTexture(b, 0, 0, 0, 0)
		cooldown:SetDrawBling(false)
		cooldown:SetEdgeTexture(b)
		cooldown:SetDrawEdge(false)
		cooldown:SetHideCountdownNumbers(true)
		cooldown:SetAlpha(.5)
		cooldown:ClearAllPoints()
		cooldown:SetAllPoints(self.icon)
	end

	-- Overlay Frame
	self.OverlayFrame = CreateFrame("Frame", nil, self)
	self.OverlayFrame:SetFrameLevel(self:GetFrameLevel() + 3)
	self.OverlayFrame:SetAllPoints()

	-- Icon Border
	self.IconBorder = self.OverlayFrame:CreateTexture(nil, "BORDER", nil, 1)
	self.IconBorder:SetPoint(unpack(db.ButtonBorderPosition))
	self.IconBorder:SetSize(unpack(db.ButtonBorderSize))
	self.IconBorder:SetTexture(db.ButtonBorderTexture)
	self.IconBorder:SetVertexColor(unpack(db.ButtonBorderColor))
	--self.IconBorder:Hide()

	-- Blizzard Spell Activation / MaxDps (addon) / SpellActivationOverlay (addon for Wrath/Classic Era)
	self.CustomSpellActivationAlert = self.OverlayFrame:CreateTexture(nil, "ARTWORK", nil, -7)
	self.CustomSpellActivationAlert:SetSize(unpack(db.ButtonSpellHighlightSize))
	self.CustomSpellActivationAlert:SetPoint(unpack(db.ButtonSpellHighlightPosition))
	self.CustomSpellActivationAlert:SetTexture(db.ButtonSpellHighlightTexture)
	self.CustomSpellActivationAlert:SetVertexColor(249/255, 188/255, 65/255, .75)
	self.CustomSpellActivationAlert:Hide()

	-- Cooldown Timer Text
	self.cooldownCount = self.OverlayFrame:CreateFontString(nil, "ARTWORK", nil, 1)
	self.cooldownCount:SetPoint(unpack(db.ButtonCooldownCountPosition))
	self.cooldownCount:SetFontObject(db.ButtonCooldownCountFont)
	self.cooldownCount:SetJustifyH(db.ButtonCooldownCountJustifyH)
	self.cooldownCount:SetJustifyV(db.ButtonCooldownCountJustifyV)
	self.cooldownCount:SetTextColor(unpack(db.ButtonCooldownCountColor))

	-- Spell Charge / Item Stack Count
	self.Count:SetParent(self.OverlayFrame)
	self.Count:SetDrawLayer("OVERLAY", 1)
	self.Count:ClearAllPoints()
	self.Count:SetPoint(unpack(db.ButtonCountPosition))
	self.Count:SetFontObject(db.ButtonCountFont)
	self.Count:SetJustifyH(db.ButtonCountJustifyH)
	self.Count:SetJustifyV(db.ButtonCountJustifyV)
	self.Count:SetTextColor(unpack(db.ButtonCountColor))

	-- HotKey
	self.HotKey:SetParent(self.OverlayFrame)
	self.HotKey:SetDrawLayer("OVERLAY", 1)
	self.HotKey:ClearAllPoints()
	self.HotKey:SetPoint(unpack(db.ButtonKeybindPosition))
	self.HotKey:SetJustifyH(db.ButtonKeybindJustifyH)
	self.HotKey:SetJustifyV(db.ButtonKeybindJustifyV)
	self.HotKey:SetFontObject(db.ButtonKeybindFont)
	self.HotKey:SetTextColor(unpack(db.ButtonKeybindColor))

	-- 3.3.5a port: Azeroth Survivors casts every spell on its own, so there are no keybinds
	-- or stacks to show; the keybind's spot shows the spell's rank instead.
	self.HotKey:SetAlpha(0)
	self.Count:SetAlpha(0)
	self.RankText = self.OverlayFrame:CreateFontString(nil, "OVERLAY", nil, 1)
	self.RankText:SetPoint(unpack(db.ButtonKeybindPosition))
	self.RankText:SetJustifyH(db.ButtonKeybindJustifyH)
	self.RankText:SetJustifyV(db.ButtonKeybindJustifyV)
	self.RankText:SetFontObject(db.ButtonKeybindFont)
	self.RankText:SetTextColor(unpack(db.ButtonCountColor))

	RegisterCooldown(self.cooldown, self.cooldownCount)

	-- ToDo: Handle this in the back-end
	hooksecurefunc(self.cooldown, "SetSwipeTexture", function(c,t) if t ~= m then c:SetSwipeTexture(m) end end)
	hooksecurefunc(self.cooldown, "SetBlingTexture", function(c,t) if t ~= b then c:SetBlingTexture(b,0,0,0,0) end end)
	hooksecurefunc(self.cooldown, "SetEdgeTexture", function(c,t) if t ~= b then c:SetEdgeTexture(b) end end)
	--hooksecurefunc(self.cooldown, "SetSwipeColor", function(c,r,g,b,a) if not a or a>.76 then c:SetSwipeColor(r,g,b,.75) end end)
	hooksecurefunc(self.cooldown, "SetDrawSwipe", function(c,h) if not h then c:SetDrawSwipe(true) end end)
	hooksecurefunc(self.cooldown, "SetDrawBling", function(c,h) if h then c:SetDrawBling(false) end end)
	hooksecurefunc(self.cooldown, "SetDrawEdge", function(c,h) if h then c:SetDrawEdge(false) end end)
	hooksecurefunc(self.cooldown, "SetHideCountdownNumbers", function(c,h) if not h then c:SetHideCountdownNumbers(true) end end)
	hooksecurefunc(self.cooldown, "SetCooldown", function(c) c:SetAlpha(.75) end)

	-- These don't exist in classics
	--[=[
	local button = self
	--[[
		AssistedCombatHighlightFrame 
		- blue glow, next in rotation
	--]]
	-- assisted combat highlight (basically blizzard's own MaxDPS, sort of)
	-- *note to self, make compatible with MaxDPS if possible
	local ACH = button.OverlayFrame:CreateTexture(nil, "ARTWORK", nil, 1)
	ACH:SetSize(134.295081967, 134.295081967)
	ACH:SetPoint("CENTER", 0, 0)
	ACH:SetTexture(GetMedia("actionbutton-spellhighlight"))
	ACH:SetVertexColor(136/255, 189/255, 249/255, .75) -- AzeriteUI6 blue, closer to Blizz defaults
	--ACH:SetVertexColor(190/255, 119/255, 238/255, .75) -- AzeriteUI5 purple
	ACH:Hide()

	-- create a dummy object to safely take control of the assisted combat highlights
	-- *this objects contain everything LAB calls or references.
	button.AssistedCombatHighlightFrame = {
		Show = function() ACH:Show() end,
		Hide = function() ACH:Hide() end,
		Flipbook = { Anim = { Play = function() end, Stop = function() end } }
	}

	--[[
		SpellActivationAlert 
		- yellow bright glow, activated spell
		- uses LBG
			- LBG.ShowOverlayGlow(button)
			- LBG.HideOverlayGlow(button)
	--]]
	-- spell highlight
	local spellActivationAlert = button.OverlayFrame:CreateTexture(nil, "ARTWORK", nil, -7)
	--spellActivationAlert:SetSize(134.295081967, 134.295081967)
	spellActivationAlert:SetSize(110, 110)
	spellActivationAlert:SetPoint("CENTER", 0, 0)
	spellActivationAlert:SetTexture(GetMedia("actionbutton-spellhighlight"))
	spellActivationAlert:SetVertexColor(249/255, 234/255, 137/255, .75) -- bright yellow tinted white
	spellActivationAlert:Hide()

	-- fully faking this one.
	-- *can NOT guarantee it works with anything else than our buttons and Bartender,
	--  will look into it and replace more frame methods if a problem occurs.
	button.__LBGoverlay = {
		-- We don't really do any anims out, we simply hide
		animOut = {
			IsPlaying = function() return not spellActivationAlert:IsShown() end, -- it won't show unless it's hidden. doh.
			Play = function() spellActivationAlert:Hide() end, 
			Stop = function() spellActivationAlert:Hide() end 
		},
		-- This is when the activation alerts are shown
		animIn = {
			IsPlaying = function() return not spellActivationAlert:IsShown() end, -- it won't show unless it's hidden. 
			Play = function() spellActivationAlert:Show() end, -- this is pretty much the only time we want it shown, we don't animate
			Stop = function() spellActivationAlert:Hide() end 
		}
	}

	-- This could break some functionality in other parts of the addon, 
	-- so I should make a habit out of calling the :__IsVisible() original instead.
	button.__IsVisible = button.IsVisible
	button.IsVisible = function() return true end 
	--]=]

	-- Stop button skinners from messing with it
	self.MasqueSkinned = true -- disables LAB from changing a few textures
	self.AddToButtonFacade = function() end -- disables LAB from overriding it
	self.AddToMasque = function() end -- disables LAB from overriding it

	local buttonConfig = self.config or {}

	-- 3.3.5a port: Azeroth Survivors casts every spell on its own, so usability
	-- and range say nothing here; keep the icons at full brightness.
	buttonConfig.usableColoring = false

	buttonConfig.text = {
		hotkey = {
			font = {
				font = db.ButtonKeybindFont:GetFont(),
				size = select(2, db.ButtonKeybindFont:GetFont()),
				flags = select(3, db.ButtonKeybindFont:GetFont()),
			},
			color = db.ButtonKeybindColor,
			position = {
				anchor = db.ButtonKeybindPosition[1],
				relAnchor = db.ButtonKeybindPosition[1],
				offsetX = db.ButtonKeybindPosition[2],
				offsetY = db.ButtonKeybindPosition[3],
			},
			justifyH = db.ButtonKeybindJustifyH,
		},
		count = {
			font = {
				font = db.ButtonCountFont:GetFont(),
				size = select(2, db.ButtonCountFont:GetFont()),
				flags = select(3, db.ButtonCountFont:GetFont()),
			},
			color = db.ButtonCountColor,
			position = {
				anchor = db.ButtonCountPosition[1],
				relAnchor = db.ButtonCountPosition[1],
				offsetX = db.ButtonCountPosition[2],
				offsetY = db.ButtonCountPosition[3],
			},
			justifyH = db.ButtonCountJustifyH,
		}
	}

	self:UpdateConfig(buttonConfig)

	return self
end

ActionBarMod.CreateBars = function(self)
	if (next(self.bars)) then return end

	for i = 1,#BAR_TO_ID do

		local config = self.db.profile.bars[i]
		config.clickOnDown = self.db.profile.clickOnDown
		config.hideElements = self.db.profile.hideElements

		local bar = ns.ActionBar:Create(BAR_TO_ID[i], config, ns.Prefix.."ActionBar"..i)
		bar.buttonWidth, bar.buttonHeight = unpack(ns.GetConfig("ActionButton").ButtonSize)
		bar.defaults = defaults.profile.bars[i]

		for id,button in next,bar.buttons do
			style(button)
			self.buttons[button] = true
		end

		self.bars[i] = bar
	end
end

ActionBarMod.CreateAnchors = function(self)
	if (not next(self.bars)) then return end
	if (next(self.anchors)) then return end

	local defaults = self:GetDefaults()

	for i,bar in next,self.bars do

		local defaultPos = defaults.profile.bars[i].savedPosition
		local pos = self.db.profile.bars[i].savedPosition

		local anchor = ns:GetModule("MovableFramesManager"):RequestAnchor()
		anchor:SetAnchorPointLocked(pos.lockAnchorPoint)
		anchor:SetScalable(true)

		-- Set defaults explicitly
		anchor:SetDefaultScale(defaultPos.scale)
		anchor:SetDefaultPosition(defaultPos[1], defaultPos[2], defaultPos[3])

		-- Size & position according to saved settings
		anchor:SetSize(bar:GetSize()) -- assume this exists
		anchor:SetPoint(pos[1], pos[2], pos[3])
		anchor:SetScale(pos.scale)
		anchor:SetTitle(self:GenerateBarDisplayName(i))

		-- Update anchor according to current bar layout
		-- This will be called before anchors are shown
		anchor.PreUpdate = function(self)
			local pos = self.bar.config.savedPosition
			anchor:SetSize(self.bar:GetSize())
			anchor:SetScale(pos.scale)
			anchor:ClearAllPoints()
			anchor:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
		end

		-- Color the anchor according to anchor type
		anchor:SetColorGroup("actionbars")

		anchor.bar = bar
		bar.anchor = anchor

		self.anchors[bar] = anchor
	end

	self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnAnchorEvent")
	self:RegisterEvent("PLAYER_REGEN_DISABLED", "OnAnchorEvent")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnAnchorEvent")

	ns.RegisterCallback(self, "MFM_PositionUpdated", "OnAnchorEvent")
	ns.RegisterCallback(self, "MFM_AnchorShown", "OnAnchorEvent")
	ns.RegisterCallback(self, "MFM_ScaleUpdated", "OnAnchorEvent")
	ns.RegisterCallback(self, "MFM_Dragging", "OnAnchorEvent")
	ns.RegisterCallback(self, "MFM_UIScaleChanged", "OnAnchorEvent")

end

ActionBarMod.GenerateBarDisplayName = function(self, id)
	local barID = tonumber(id)
	if (barID == RIGHT_ACTIONBAR_PAGE) then
		return SHOW_MULTIBAR3_TEXT -- "Right Action Bar 1"
	elseif (barID == LEFT_ACTIONBAR_PAGE) then
		return SHOW_MULTIBAR4_TEXT -- "Right Action Bar 2"
	else
		return ITEM_SUFFIX_TEMPLATE:format(BINDING_HEADER_ACTIONBAR, barID)
		--return HUD_EDIT_MODE_ACTION_BAR_LABEL:format(barID) -- "Action Bar %d"
	end
end

ActionBarMod.GetDefaults = function(self)
	if (self.GenerateDefaults) then
		return self:GenerateDefaults()
	end
	return self.defaults
end

ActionBarMod.SetDefaults = function(self, defaults)
	self.db:RegisterDefaults(defaults)
end

ActionBarMod.UpdateAnchors = function(self)
	for i,bar in next,self.bars do
		if (bar.anchor) then
			local config = self.db.profile.bars[i].savedPosition
			if (config) then
				bar.anchor:SetSize(bar:GetSize())
				bar.anchor:SetScale(config.scale)
				bar.anchor:ClearAllPoints()
				bar.anchor:SetPoint(config[1], UIParent, config[1], config[2], config[3])
			end
		end
	end
end

ActionBarMod.UpdateBars = function(self, event)
	if (InCombatLockdown()) then
		return self:RegisterEvent("PLAYER_REGEN_ENABLED", "UpdateBars")
	end
	if (event == "PLAYER_REGEN_ENABLED") then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED", "UpdateBars")
	end
	for id,bar in next,self.bars do
		bar:Update()
	end
end

-- A mode seats the primary bar at the middle of the bottom for its run (a kart run: the items stand on it);
-- AZS_SetModeActionBar(nil) gives the saved place back.
function AZS_SetModeActionBar(point)
	modeBarPoint = point
	if ActionBarMod:IsEnabled() then
		ActionBarMod:UpdatePositionAndScales()
	end
end

function AZS_SetEditorActionBarsHidden(hidden)
	ns.ActionBar.editorHidden = hidden
	if ActionBarMod:IsEnabled() then
		ActionBarMod:UpdateBars()
	end
end

ActionBarMod.UpdateBarButtonCounts = function(self)
	for i,bar in next,self.bars do
		for j,button in next,bar.buttons do
			if j > bar.config.numbuttons then break end
			--button:ForceUpdate()
		end
	end
end

ActionBarMod.UpdateBindings = function(self)
	for i,bar in next,self.bars do
		if (bar:IsEnabled()) then
			bar:UpdateBindings()
		end
	end
end

-- Called by the movable frame manager
-- when defaults somehow are changed,
-- like when the user interface scale is modified.
ActionBarMod.UpdateDefaults = function(self)
	local defaults = self:GetDefaults()
	for i,bar in next,self.bars do
		if (bar.anchor) then
			local config = defaults.profile.bars[i].savedPosition
			config.scale = bar.anchor:GetDefaultScale()
			config[1], config[2], config[3] = bar.anchor:GetDefaultPosition()
		end
	end
	self:SetDefaults(defaults)
end

ActionBarMod.UpdatePositionAndScales = function(self)
	if (not next(self.bars)) then return end
	if (InCombatLockdown()) then
		self.updateneeded = true
		return
	end

	self.updateneeded = nil

	for i,bar in next,self.bars do
		local config = bar.config.savedPosition
		if (config) then
			local point, x = config[1], config[2]
			if (i == 1 and modeBarPoint) then
				point, x = modeBarPoint, 0
			end
			bar:SetScale(config.scale)
			bar:ClearAllPoints()
			bar:SetPoint(point, UIParent, point, x/config.scale, config[3]/config.scale)
		end
	end
end

ActionBarMod.UpdateEnabled = function(self, event)
	if (not next(self.bars)) then return end
	if (InCombatLockdown()) then
		return self:RegisterEvent("PLAYER_REGEN_ENABLED", "UpdateEnabled")
	end
	if (event == "PLAYER_REGEN_ENABLED") then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED", "UpdateEnabled")
	end
	for id,bar in next,self.bars do
		if (bar.config.enabled) then
			bar:Enable()
		else
			bar:Disable()
		end
	end
end

ActionBarMod.UpdateSettings = function(self, event)
	if (InCombatLockdown()) then
		return self:RegisterEvent("PLAYER_REGEN_ENABLED", "UpdateSettings")
	end
	if (event == "PLAYER_REGEN_ENABLED") then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED", "UpdateSettings")
	end

	-- Follow the global click on down settings in WoW10 and above.
	if (ns.WoW10 or ns.IsTBC) then
		SetCVar("ActionButtonUseKeyDown", self.db.profile.clickOnDown)
	end

	-- Copy global settings to individual bars for easier updates.
	-- We do not grant user access to these settings per bar.
	for i,bar in next,self.bars do
		bar.config.clickOnDown = self.db.profile.clickOnDown
		--bar.config.dimWhenResting = self.db.profile.dimWhenResting
		--bar.config.dimWhenInactive = self.db.profile.dimWhenInactive
		bar.config.hideElements = self.db.profile.hideElements

		-- Copy select settings into each button's config table.
		for id,button in pairs(bar.buttons) do
			button.config.clickOnDown = bar.config.clickOnDown
			--button.config.dimWhenResting = bar.config.dimWhenResting
			--button.config.dimWhenInactive = bar.config.dimWhenInactive
			button.config.hideElements = bar.config.hideElements
			-- 3.3.5a port: the module's showGrid never reached the buttons.
			button.config.showGrid = self.db.profile.showGrid
			button:UpdateConfig(button.config)
			--button:ForceUpdate()
		end
	end

	self:UpdateEnabled()
	self:UpdateBars()
	self:UpdateBarButtonCounts()
	self:UpdateBindings()
	self:UpdatePositionAndScales()
	self:UpdateAnchors()
end

ActionBarMod.RefreshConfig = function(self)
	for i,bar in next,self.bars do
		bar.config = self.db.profile.bars[i]
	end
	self:UpdateSettings()
end

ActionBarMod.OnAnchorEvent = function(self, event, ...)
	if (event == "PLAYER_ENTERING_WORLD" or event == "VARIABLES_LOADED") then
		self.incombat = nil

		self:UpdatePositionAndScales()
		self:UpdateAnchors()

	elseif (event == "PLAYER_REGEN_ENABLED") then
		if (InCombatLockdown()) then return end

		self.incombat = nil

		if (self.updateneeded) then
			self:UpdatePositionAndScales()
			self:UpdateAnchors()
		end

	elseif (event == "PLAYER_REGEN_DISABLED") then
		self.incombat = true

	elseif (event == "MFM_PositionUpdated") then
		local anchor, point, x, y = ...
		if (not anchor.bar) then return end

		anchor.bar.config.savedPosition[1] = point
		anchor.bar.config.savedPosition[2] = x
		anchor.bar.config.savedPosition[3] = y

		self:UpdatePositionAndScales()

	elseif (event == "MFM_ScaleUpdated") then
		local anchor, scale = ...
		if (not anchor.bar) then return end

		anchor.bar.config.savedPosition.scale = scale

		self:UpdatePositionAndScales()

	elseif (event == "MFM_Dragging") then
		if (not self.incombat) then
			local anchor = ...
			if (not anchor.bar) then return end

			self:OnAnchorEvent("MFM_PositionUpdated", ...)
		end

	elseif (event == "MFM_UIScaleChanged") then
		self:UpdateDefaults()
	end
end

ActionBarMod.OnEnable = function(self)

	self:CreateBars()

	-- 3.3.5a port: Azeroth Survivors' own spell bar gives way to ours,
	-- which takes over its ranks and gains a glow on new and upgraded spells.
	-- Under a hidden parent, not hidden: its own code shows it on every spell line and HUD switch.
	if (AZSSpellBar) then
		local hider = CreateFrame("Frame")
		hider:Hide()
		AZSSpellBar:SetParent(hider)
	end
	self:ScheduleRepeatingTimer("UpdateSurvivorsSpells", .25)

	-- Will this fix the positioning bug that occurs more often than not on bar 2 for a lot of users? No.
	-- The idea is to avoid parsing bugs of the initial position by ensuring
	-- that the bars have the same size and layout as previous session.
	self:UpdatePositionAndScales()

	-- Create the anchors and update settings
	-- only after all the bars have been created
	-- and their previous settings restored.
	self:CreateAnchors()

	self.db.RegisterCallback(self, "OnProfileChanged", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileCopied", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileReset", "RefreshConfig")

	self:RegisterEvent("PLAYER_ENTERING_WORLD", "UpdateSettings")
	self:RegisterEvent("UPDATE_BINDINGS", "UpdateBindings")

	self:UpdateSettings()

end

-- 3.3.5a port: Azeroth Survivors' spells, their ranks from the game's AZS_SPELLS
-- ({ spell, rank, ... } per known spell), and a pulsing glow on each button
-- whose spell is new on the bar or has gone up a rank.
local GLOW_TIME, GLOW_PULSE = 3, .6
local glowing = {}

local glowDriver = CreateFrame("Frame")
glowDriver:Hide()
glowDriver:SetScript("OnUpdate", function(self)
	local now = GetTime()
	for button, started in next, glowing do
		local t = now - started
		if (t >= GLOW_TIME) then
			button.CustomSpellActivationAlert:Hide()
			button.CustomSpellActivationAlert:SetVertexColor(249/255, 188/255, 65/255, .75)
			glowing[button] = nil
		else
			-- Pulse between faint and full, fading out over the last pulse.
			local alpha = .5 + .5 * math.cos(t / GLOW_PULSE * 2 * math.pi)
			if (t > GLOW_TIME - GLOW_PULSE) then
				alpha = alpha * (GLOW_TIME - t) / GLOW_PULSE
			end
			button.CustomSpellActivationAlert:SetAlpha(.25 + .75 * alpha)
		end
	end
	if (not next(glowing)) then
		self:Hide()
	end
end)

local StartGlow = function(button)
	button.CustomSpellActivationAlert:SetVertexColor(255/255, 214/255, 90/255, 1)
	button.CustomSpellActivationAlert:SetAlpha(1)
	button.CustomSpellActivationAlert:Show()
	glowing[button] = GetTime()
	glowDriver:Show()
end

-- A button's cooldown as LibActionButton reads it: the game's (UpdateSurvivorsSpells), none else.
local SurvivorsCooldownInfo = function(button)
	local cd = button.survivorsCooldown
	if (cd and cd.start + cd.duration > GetTime()) then
		return { startTime = cd.start, duration = cd.duration, isEnabled = true, modRate = 1, isActive = true }
	end
	return { startTime = 0, duration = 0, isEnabled = false, modRate = 1, isActive = false }
end

ActionBarMod.UpdateSurvivorsSpells = function(self)
	local bar = self.bars and self.bars[1]
	if (not bar or not bar.buttons) then return end

	-- By name: on this client GetActionInfo gives a spell's spellbook index, not its id.
	local ranks, cooldowns = {}, {}
	local at = AZS_SPELLS_AT or GetTime()
	for _,s in ipairs(AZS_SPELLS or {}) do
		local name = s.spell and GetSpellInfo(tonumber(s.spell))
		if (name) then
			ranks[name] = tonumber(s.rank)
			-- The game's own cooldown, after its reductions: `cd` left of `cdmax` when the line came.
			local cd, cdmax = tonumber(s.cd) or 0, tonumber(s.cdmax) or 0
			if (cd > 0 and cdmax > 0) then
				cooldowns[name] = { start = at + cd - cdmax, duration = cdmax }
			end
		end
	end

	local anySpell
	for _,button in ipairs(bar.buttons) do
		local spell
		local slot = button._state_action
		if (slot and HasAction(slot)) then
			local kind, id, bookType = GetActionInfo(slot)
			-- A slot can still name a spellbook index the book no longer holds (the book changed
			-- under the bar); GetSpellName raises on that, so read only an index inside the book.
			if (kind == "spell" and id) then
				local ok, name = pcall(GetSpellName, id, bookType or BOOKTYPE_SPELL)
				if (ok) then spell = name end
			end
		end
		local rank = spell and ranks[spell]

		if (button.RankText) then
			button.RankText:SetText(rank and rank > 0 and rank or "")
		end

		-- The swipe follows the game's cooldown, not the client's: the bar's own updates
		-- read it through GetCooldownInfo, and a changed one is set here at once.
		if (not button.survivorsCooldownHooked) then
			button.survivorsCooldownHooked = true
			button.GetCooldownInfo = SurvivorsCooldownInfo
			CooldownFrame_Set(button.cooldown, 0, 0, false)
		end
		local cd = spell and cooldowns[spell]
		local old = button.survivorsCooldown
		if (cd and (not old or math.abs((cd.start + cd.duration) - (old.start + old.duration)) > .3)) then
			button.survivorsCooldown = cd
			CooldownFrame_Set(button.cooldown, cd.start, cd.duration, true)
		elseif (not cd and old) then
			button.survivorsCooldown = nil
			CooldownFrame_Set(button.cooldown, 0, 0, false)
		end

		-- No glow for what the bar already held when this first ran.
		if (self.survivorsSeen and spell) then
			if (spell ~= button.survivorsSpell or (rank and button.survivorsRank and rank > button.survivorsRank)) then
				StartGlow(button)
			end
		end
		button.survivorsSpell = spell
		button.survivorsRank = rank
		anySpell = anySpell or spell
	end
	-- The login's bar counts as seen once it holds a spell.
	if (anySpell) then
		self.survivorsSeen = true
	end
end

ActionBarMod.OnInitialize = function(self)
	if (ns.API.IsAddOnEnabled("ConsolePort_Bar")) then return self:Disable() end

	self:RegisterEvent("PLAYER_ENTERING_WORLD", "DelayedEnable")
end

ActionBarMod.DelayedEnable = function(self)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD", "DelayedEnable")

	self.db = ns.db:RegisterNamespace(self:GetName(), self:GetDefaults())

	if (ns.WoW10 or ns.IsTBC) then
		self.db.profile.clickOnDown = GetCVarBool("ActionButtonUseKeyDown")
	end

	self.bars = {}
	self.buttons = {}
	self.anchors = {}

	self:Enable()

	ns:GetModule("PetBar"):Enable()
end
