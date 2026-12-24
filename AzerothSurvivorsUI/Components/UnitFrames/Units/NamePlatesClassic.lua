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
-- 3.3.5a port: the AzeriteUI nameplate look on this client's own plates. NamePlates.lua needs the
-- modern plate system; here each plate is an anonymous WorldFrame child, found the way the
-- 3.3.5a plate addons find it: its first region carries the Nameplate-Border art, then come the
-- glow, name, level, skull and raid icon, then the cast bar's border, shield and icon. The first
-- child is the health bar, followed by the cast bar on clients that expose one.
local _, ns = ...

if (C_NamePlate) then return end

local NamePlatesClassic = ns:NewModule("NamePlatesClassic", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Lua API
local select = select

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local GetMedia = ns.API.GetMedia
local AbbreviateNumber = ns.API.AbbreviateNumber

local BORDER_TEXTURE = [[Interface\Tooltips\Nameplate-Border]]

-- The plates wear the hp_sym art: a crystal bar in a dark spiked frame (the case). The case is
-- 208 x 71 round a 112 x 14 bar and sits 1/14 of the bar's height below the bar's centre.
local BAR_ASPECT = 14/112
local CASE_SCALE_X, CASE_SCALE_Y = 208/112, 71/14
local CASE_DROP = 1/14
-- The case's drawn edge is at x = 208 of its 1024 wide art: how far it stands out of the bar's side,
-- of the bar's width. The crystal fills the upper four fifths of its art, so the visible bar sits
-- a tenth of the bar's height above the bar's centre.
local CASE_REACH_X = (CASE_SCALE_X - 1)/2 - CASE_SCALE_X * 208/1024
local CRYSTAL_RISE = .1
-- The name stands above the case's spikes, the cast bar's own case below the health bar's, both of
-- the bar's height.
local NAME_LIFT = .55
local CAST_GAP = .8

local IsPlate = function(frame)
	if (frame:GetName()) then return end
	local border = frame:GetRegions()
	if (not border or not border.GetTexture or border:GetTexture() ~= BORDER_TEXTURE) then return end
	local health = frame:GetChildren()
	return health and health:IsObjectType("StatusBar")
end

-- Seat `object` once: the client's own seat is another point, so only a miss re-anchors it.
local Anchor = function(object, point, relativeTo, relativePoint, x, y)
	local p, _, rp, px, py = object:GetPoint()
	if (p ~= point or rp ~= relativePoint or not px or math.abs(px - x) > .01 or math.abs(py - y) > .01) then
		object:ClearAllPoints()
		object:SetPoint(point, relativeTo, relativePoint, x, y)
	end
end

-- The case round `bar`, sized and seated by the bar's size.
local Case_Fit = function(case, bar, width, height)
	case:SetSize(width * CASE_SCALE_X, height * CASE_SCALE_Y)
	Anchor(case, "CENTER", bar, "CENTER", 0, -height * CASE_DROP)
end

local Backdrop_Fit = function(bar)
	local width, height = bar:GetWidth(), bar:GetHeight()
	if (width > 0 and height > 0 and bar.AzeriteBackdrop) then
		Case_Fit(bar.AzeriteBackdrop, bar, width, height)
		if (bar.AzeriteName) then
			Anchor(bar.AzeriteName, "BOTTOM", bar, "TOP", 0, height * NAME_LIFT)
		end
		-- The health stands in the middle of the crystal.
		if (bar.AzeriteValue) then
			Anchor(bar.AzeriteValue, "CENTER", bar, "CENTER", 0, height * CRYSTAL_RISE)
		end
	end
end

-- The unit's health on the bar, shortened with capital letters (3.5K) like every figure of the UI.
-- The client writes the unit's raw health to the bar, so a text is made only when it moved.
local Health_Update = function(bar)
	local current = bar:GetValue()
	if (current == bar.AzeriteCurrent) then return end
	bar.AzeriteCurrent = current
	bar.AzeriteValue:SetText(current and (current > 0 and AbbreviateNumber(current) or "0") or "")
end

local Health_Text = function(bar)
	local text = bar:CreateFontString(nil, "OVERLAY")
	text:SetFontObject(GetFont(10, true))
	text:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3], .85)
	text:SetShadowOffset(0, 0)
	text:SetJustifyH("CENTER")
	text:SetJustifyV("MIDDLE")
	return text
end

-- The bar's height from its width, whenever the client sizes it anew.
local Bar_Fit = function(bar)
	local width = bar:GetWidth()
	local height = width * BAR_ASPECT
	if (width > 0 and math.abs(bar:GetHeight() - height) > .5) then
		bar:SetHeight(height)
	end
	Backdrop_Fit(bar)
end

-- The cast bar is the health bar's twin: the same crystal and case, hung under it, with the spell
-- icon at its left in the action buttons' stone ring (the recipe of SurvivorsResources.lua: the
-- disc under the icon, the ring over it). The client seats the bar on the
-- plate's stock cast border (a thin strip, right-aligned, the icon beside it) and writes that seat
-- again whenever a cast starts or the window changes, so the fit runs on every show, size change
-- and update; a setter that changes nothing costs nothing. A bar hidden when the plate is styled
-- has no size yet, so the fit reads the health bar's.
local BUTTON_SCALE = 1.6 -- the button's size, of the bar's height
local BUTTON_ICON = 44/64 -- the action button's icon, of its size,
local BUTTON_ART = 134.295081967/64 -- and its art (disc and ring)
local BUTTON_REACH = .541 -- from the art's centre to the ring's drawn edge, of the button's size
local BUTTON_GAP = .12 -- from that edge to the case's edge (clears the ring), of the button's size
-- A cast nobody can interrupt lights the case's glow, in the colour NamePlates.lua gives it.

local Cast_Fit = function(cast)
	local health = cast.AzeriteHealth
	local width = health:GetWidth()
	if (not width or width <= 0) then return end
	local height = width * BAR_ASPECT
	cast:SetSize(width, height)
	Anchor(cast, "TOP", health, "BOTTOM", 0, -height * CAST_GAP)
	Case_Fit(cast.AzeriteBackdrop, cast, width, height)
	Case_Fit(cast.AzeriteRing, cast, width, height)

	local button = height * BUTTON_SCALE
	local side, art = button * BUTTON_ICON, button * BUTTON_ART
	cast.AzeriteIcon:SetSize(side, side)
	Anchor(cast.AzeriteIcon, "CENTER", cast, "LEFT", -(width * CASE_REACH_X + button * (BUTTON_REACH + BUTTON_GAP)), height * CRYSTAL_RISE)
	cast.AzeriteButtonBackdrop:SetSize(art, art)
	cast.AzeriteButtonRing:SetSize(art, art)
end

local Cast_Update = function(cast)
	Cast_Fit(cast)

	-- The native bar still owns spell progress, protection and the closing fade.
	local _, _, _, alpha = cast.AzeriteFill:GetVertexColor()
	cast.AzeriteBackdrop:SetAlpha(alpha)
	cast.AzeriteButtonBackdrop:SetAlpha(alpha)
	cast.AzeriteIconFrame:SetAlpha(alpha)
	cast.AzeriteRing:SetAlpha(alpha)

	local protected = cast.AzeriteShield:IsShown() and true or false
	if (protected ~= cast.AzeriteProtected) then
		cast.AzeriteProtected = protected
		if (protected) then
			cast.AzeriteRing:Show()
		else
			cast.AzeriteRing:Hide()
		end
	end
end

local StyleCastBar = function(cast, health, border, shield, icon)
	cast:SetStatusBarTexture(GetMedia("hp_sym_bar"))
	border:SetAlpha(0)
	shield:SetAlpha(0)

	local backdrop = cast:CreateTexture(nil, "BACKGROUND")
	backdrop:SetPoint("CENTER", cast, "CENTER", 0, 0)
	backdrop:SetTexture(GetMedia("hp_sym_case"))
	backdrop:SetVertexColor(Colors.ui[1], Colors.ui[2], Colors.ui[3])

	-- The glow is the case's silhouette, soft round it: it lies under the case, which hides its middle.
	local ring = cast:CreateTexture(nil, "BACKGROUND", nil, -1)
	ring:SetPoint("CENTER", cast, "CENTER", 0, 0)
	ring:SetTexture(GetMedia("hp_sym_case_glow"))
	ring:SetVertexColor(Colors.tapped[1], Colors.tapped[2], Colors.tapped[3], 1)
	ring:Hide()

	-- The icon is the plate's own region, above the bar's level: the disc goes under it on the bar,
	-- the ring over it on a frame above the plate, and both go with the bar.
	icon:SetTexCoord(.08, .92, .08, .92)
	local disc = cast:CreateTexture(nil, "BACKGROUND")
	disc:SetPoint("CENTER", icon, "CENTER", 0, 0)
	disc:SetTexture(GetMedia("actionbutton-backdrop"))
	disc:SetVertexColor(.67, .67, .67)

	local frame = CreateFrame("Frame", nil, cast)
	frame:SetFrameLevel(cast:GetFrameLevel() + 2)
	local button = frame:CreateTexture(nil, "ARTWORK")
	button:SetPoint("CENTER", icon, "CENTER", 0, 0)
	button:SetTexture(GetMedia("actionbutton-border"))
	button:SetVertexColor(Colors.ui[1], Colors.ui[2], Colors.ui[3])

	cast.AzeriteHealth = health
	cast.AzeriteBackdrop = backdrop
	cast.AzeriteRing = ring
	cast.AzeriteIcon = icon
	cast.AzeriteButtonBackdrop = disc
	cast.AzeriteButtonRing = button
	cast.AzeriteIconFrame = frame
	cast.AzeriteShield = shield
	cast.AzeriteFill = cast:GetStatusBarTexture()
	Cast_Fit(cast)

	cast:HookScript("OnShow", Cast_Update)
	cast:HookScript("OnSizeChanged", Cast_Fit)
	cast:HookScript("OnUpdate", Cast_Update)
end

NamePlatesClassic.StylePlate = function(self, plate)
	local border, glow, name, level, skull, raidIcon, castBorder, castShield, castIcon = plate:GetRegions()
	local health, cast = plate:GetChildren()

	-- The stock border, glow, level and skull give way to the AzeriteUI bar.
	border:SetAlpha(0)
	glow:SetAlpha(0)
	level:SetAlpha(0)
	skull:SetAlpha(0)

	health:SetStatusBarTexture(GetMedia("hp_sym_bar"))

	-- The client's bar is a thin strip next to the hp_sym art's.
	Bar_Fit(health)

	local backdrop = health:CreateTexture(nil, "BACKGROUND")
	backdrop:SetPoint("CENTER", health, "CENTER", 0, 0)
	backdrop:SetTexture(GetMedia("hp_sym_case"))
	backdrop:SetVertexColor(Colors.ui[1], Colors.ui[2], Colors.ui[3])
	health.AzeriteBackdrop = backdrop
	health.AzeriteValue = Health_Text(health)
	Backdrop_Fit(health)
	health:HookScript("OnSizeChanged", Bar_Fit)
	-- The client fires OnValueChanged when it moves the health; a plate that a new unit takes
	-- over with the same health shows again instead.
	health:HookScript("OnValueChanged", Health_Update)
	plate:HookScript("OnShow", function() Health_Update(health) end)
	Health_Update(health)
	if (cast and castBorder and castShield and castIcon) then
		StyleCastBar(cast, health, castBorder, castShield, castIcon)
	end

	name:SetFontObject(GetFont(10, true))
	name:SetShadowOffset(0, 0)
	name:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3], .75)
	-- Above the case's spikes; the bar's fit keeps it there.
	name:ClearAllPoints()
	name:SetPoint("BOTTOM", health, "TOP", 0, health:GetHeight() * NAME_LIFT)
	health.AzeriteName = name

	raidIcon:ClearAllPoints()
	raidIcon:SetPoint("BOTTOM", name, "TOP", 0, 4)

	plate.isAzeriteStyled = true
	self.plates[plate] = true
end

-- Azeroth Survivors: a boss's plate is purple. The client decides that in the frame the plate
-- binds (`vplates.rs`, `PLATE_BOSS`), so nothing here repaints it: an `OnUpdate` repaint ran a
-- frame after the bind and left the bar red for that frame whenever the boss changed plates.

NamePlatesClassic.ScanPlates = function(self)
	local count = WorldFrame:GetNumChildren()
	if (count == self.numChildren) then return end
	self.numChildren = count

	-- The children once, not once per child: a field of plates made this quadratic.
	local children = { WorldFrame:GetChildren() }
	for i = 1, count do
		local frame = children[i]
		if (frame and not frame.isAzeriteStyled and IsPlate(frame)) then
			self:StylePlate(frame)
		end
	end
end

NamePlatesClassic.OnEnable = function(self)
	-- Enemy plates start on once: Azeroth Survivors is a field of enemies.
	-- The nameplate key (V) still toggles them after that.
	local db = ns.db and ns.db.global
	if (db and not db.survivorsEnemyPlatesSet) then
		db.survivorsEnemyPlatesSet = true
		SetCVar("nameplateShowEnemies", "1")
	end
	self.plates = self.plates or {}
	self:ScheduleRepeatingTimer("ScanPlates", .2)
end
