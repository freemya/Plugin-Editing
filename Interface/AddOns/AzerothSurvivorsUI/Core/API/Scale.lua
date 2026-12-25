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
local API = ns.API or {}
ns.API = API

-- GLOBALS: UIParent, GetCVar

-- The scale the game's "Auto" Interface Scale gives UIParent on a window 853 px tall or more
-- (its floor, 0.9; a window under that gets up to 1.0).
local AUTO_UI_SCALE = .9

-- Global API
---------------------------------------------------------
-- Get the scale to set when ignoring parent scale
API.GetScale = function()
	return 768/1080
end

-- Get the scale to use on custom elements when slaved to UIParent
-- in order for them to match the scale of custom elements ignoring the parent scale.
API.GetEffectiveScale = function()
	local parentScale = UIParent:GetScale()
	-- A size the player picked on the Video window's Interface Scale (Use UI Scale on) reaches the
	-- elements. Cancelling it too, as Auto does, drew them at the same size at every login whatever
	-- the slider said; only a change made in the running game resized them. They follow it from
	-- Auto's size instead, so a pick smaller than Auto is smaller here as well.
	-- shortcut: Auto's scale is taken as 0.9, so a window under 853 px tall with a picked scale is
	-- off by up to 11 %; upgrade when the game hands the addon the Auto scale itself.
	if (GetCVar("useUiScale") == "1") then
		parentScale = AUTO_UI_SCALE
	end
	return (768/1080) / parentScale
end
