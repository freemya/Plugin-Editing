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
-- 3.3.5a port: Azeroth Survivors' gold and the next cache's price, under the player's health bar,
-- each in a small action button ring. The numbers come from the game's AZS_RUN (gold, cache).
local _, ns = ...

local Resources = ns:NewModule("SurvivorsResources", "LibMoreEvents-1.0", "AceTimer-3.0")

-- Addon API
local Colors = ns.Colors
local GetFont = ns.API.GetFont
local GetMedia = ns.API.GetMedia

-- The action button's art at 54/64 of its size.
local RING = 54
local ART = 134.295081967 * RING / 64
local ICON = 44 * RING / 64

local CreateItem = function(parent, icon)
	local item = CreateFrame("Frame", nil, parent)
	item:SetSize(RING, RING)

	local backdrop = item:CreateTexture(nil, "BACKGROUND")
	backdrop:SetSize(ART, ART)
	backdrop:SetPoint("CENTER")
	backdrop:SetTexture(GetMedia("actionbutton-backdrop"))
	backdrop:SetVertexColor(.67, .67, .67)

	-- BORDER, not a BACKGROUND sublevel: this client draws a layer's sublevels as one.
	local texture = item:CreateTexture(nil, "BORDER")
	texture:SetSize(ICON, ICON)
	texture:SetPoint("CENTER")
	texture:SetTexture(icon)
	texture:SetTexCoord(.08, .92, .08, .92)

	local overlay = CreateFrame("Frame", nil, item)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(item:GetFrameLevel() + 2)

	local border = overlay:CreateTexture(nil, "ARTWORK")
	border:SetSize(ART, ART)
	border:SetPoint("CENTER")
	border:SetTexture(GetMedia("actionbutton-border"))
	border:SetVertexColor(Colors.ui[1], Colors.ui[2], Colors.ui[3])

	local value = overlay:CreateFontString(nil, "OVERLAY")
	value:SetFontObject(GetFont(24, true))
	value:SetJustifyH("RIGHT")

	-- The coin as its own texture: this client draws no |T escapes in text.
	local coin = overlay:CreateTexture(nil, "OVERLAY")
	coin:SetSize(20, 20)
	coin:SetTexture([[Interface\MoneyFrame\UI-GoldIcon]])

	item.icon, item.value, item.coin = texture, value, coin
	return item
end

-- Chains an item right to left from its tail: the coin (if any) ends at the anchor, the number
-- ends before the coin, the ring ends before the number. Anchored to the drawn text, not to
-- GetStringWidth(), whose width did not match the drawn one and left uneven gaps.
local Chain = function(item, anchor, point, x, coin)
	item.value:ClearAllPoints()
	item.coin:ClearAllPoints()
	if (coin) then
		item.coin:SetPoint("RIGHT", anchor, point, x, 0)
		item.value:SetPoint("RIGHT", item.coin, "LEFT", -3, 0)
	else
		item.value:SetPoint("RIGHT", anchor, point, x, 0)
	end
	item:ClearAllPoints()
	item:SetPoint("RIGHT", item.value, "LEFT", -6, 0)
end

-- 999 stays as it is, then 1K, 1.5K, 12.3K, 250K, 1.2M.
local Short = function(n)
	n = math.floor(tonumber(n) or 0)
	local a = math.abs(n)
	local s
	if (a < 1000) then
		return tostring(n)
	elseif (a < 100000) then
		s = string.format("%.1f", math.floor(a / 100) / 10) .. "K"
	elseif (a < 1000000) then
		s = math.floor(a / 1000) .. "K"
	elseif (a < 100000000) then
		s = string.format("%.1f", math.floor(a / 100000) / 10) .. "M"
	elseif (a < 1000000000) then
		s = math.floor(a / 1000000) .. "M"
	elseif (a < 100000000000) then
		s = string.format("%.1f", math.floor(a / 100000000) / 10) .. "B"
	else
		s = math.floor(a / 1000000000) .. "B"
	end
	s = s:gsub("%.0([KMB])$", "%1")
	return (n < 0 and "-" or "") .. s
end

Resources.CreateDisplay = function(self)
	local frame = CreateFrame("Frame", ns.Prefix.."SurvivorsResources", UIParent)
	frame:SetScale(ns.API.GetEffectiveScale())
	frame:SetSize(1, RING)
	frame:SetFrameStrata("LOW")

	local gold = CreateItem(frame, [[Interface\Icons\INV_Misc_Bag_10]])
	local cache = CreateItem(frame, [[Interface\Icons\INV_Box_02]])
	gold.value:SetTextColor(Colors.normal[1], Colors.normal[2], Colors.normal[3])

	-- A holiday's currency (Azeroth Survivors' Events.lua), left of the gold while one runs.
	local event = CreateItem(frame, nil)
	event.coin:Hide()
	event:EnableMouse(true)
	event:SetScript("OnEnter", function(item)
		if (item.name) then
			GameTooltip:SetOwner(item, "ANCHOR_TOP")
			GameTooltip:SetText(item.name, item.r, item.g, item.b)
			GameTooltip:Show()
		end
	end)
	event:SetScript("OnLeave", function() GameTooltip:Hide() end)
	event:Hide()

	-- Right-aligned: the cache last, the gold before it, the holiday currency before that.
	local spacing = 18
	Chain(cache, frame, "RIGHT", 0, true)
	Chain(gold, cache, "LEFT", -spacing, true)
	Chain(event, gold, "LEFT", -spacing, false)

	self.frame, self.gold, self.cache, self.event = frame, gold, cache, event
end

-- Beside the minimap, in the Info module's place (zone, clock, latency), which gives way to it.
Resources.Place = function(self)
	local info = ns:GetModule("Info", true)
	if (info and info.frame) then
		info.frame:SetParent(ns.Hider)
	end
	self.frame:ClearAllPoints()
	self.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -284, 36)
	-- or where Azeroth Survivors' edit mode put it
	if (AZS_ApplyPlace) then
		AZS_ApplyPlace("resources")
	end
	self.placed = true
end

Resources.Update = function(self)
	if (not self.placed) then
		self:Place()
	end
	local run = AZS_RUN
	if (not run or not run.ph) then
		self.frame:Hide()
		return
	end

	local gold, price = tonumber(run.gold) or 0, tonumber(run.cache) or 0
	self.gold.value:SetText(Short(gold))
	self.cache.value:SetText(Short(price))
	if (gold >= price) then
		self.cache.value:SetTextColor(Colors.highlight[1], Colors.highlight[2], Colors.highlight[3])
		self.cache.icon:SetVertexColor(1, 1, 1)
		self.cache.coin:SetVertexColor(1, 1, 1)
	else
		self.cache.value:SetTextColor(Colors.gray[1], Colors.gray[2], Colors.gray[3])
		self.cache.icon:SetVertexColor(.5, .5, .5)
		self.cache.coin:SetVertexColor(.5, .5, .5)
	end

	local ev = AZS_EVENT
	local name, icon, rgb
	if (ev and AZS_EventCurrency) then
		name, icon, rgb = AZS_EventCurrency(ev.key)
	end
	if (name) then
		local event = self.event
		event.icon:SetTexture(icon)
		event.value:SetText(Short(ev.n))
		event.value:SetTextColor(rgb[1], rgb[2], rgb[3])
		event.name, event.r, event.g, event.b = name, rgb[1], rgb[2], rgb[3]
		event:Show()
	else
		self.event:Hide()
	end
	self.frame:Show()
end

-- Its own OnUpdate, not an AceTimer: a repeating AceTimer re-arms only after its callback
-- returns, so one Lua error in Update stopped the display for good (the gold frozen while the
-- cache's tag still showed the live price).
Resources.OnEnable = function(self)
	if (self.frame) then
		return
	end
	self:CreateDisplay()
	local wait = 0
	self.frame.driver = CreateFrame("Frame")
	self.frame.driver:SetScript("OnUpdate", function(_, elapsed)
		wait = wait - elapsed
		if (wait > 0) then
			return
		end
		wait = .25
		self:Update()
	end)
end
