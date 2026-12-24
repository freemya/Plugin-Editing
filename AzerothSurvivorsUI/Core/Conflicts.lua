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
local Addon, ns = ...

-- Survivor UI, a 1.12 interface (run here through AzerothSurvivorsAPI),
-- restyles the stock frames this one replaces: on for this character, this interface stands
-- aside as for the UIs below, leaving it the stock frames. Enabled and loadable (3.3.5a's
-- GetAddOnInfo: name, title, notes, enabled, loadable), as it loads after this one.
local function SurvivorUIOn()
	local _, _, _, enabled, loadable = GetAddOnInfo("SurvivorUI")
	return enabled and loadable
end

for _,a in next,{"ElvUI","KkthnxUI","TukUI","SurvivorUI"} do
	if (a ~= Addon and ((a == "SurvivorUI" and SurvivorUIOn()) or (a ~= "SurvivorUI" and ns.API.IsAddOnEnabled(a)))) then
		-- Standing aside, it is not there for the addons that ask (AzerothSurvivors draws its own
		-- panels then).
		local stockIsAddOnLoaded = IsAddOnLoaded
		IsAddOnLoaded = function(name, ...)
			if (type(name) == "string" and string.lower(name) == string.lower(Addon)) then
				return nil
			end
			return stockIsAddOnLoaded(name, ...)
		end
		local n=ns.Noop;ns.OnInitialize=n;ns.OnEnable=n;ns.OnDisable=n
		for _,m in ns:IterateModules() do
			m.OnInitialize=n;m.OnEnable=n;m.OnDisable=n
			for i,v in next,m do if(type(v)=="function") then m[i]=n end end
		end
		local f=CreateFrame("Frame");f:RegisterEvent("PLAYER_ENTERING_WORLD")
		f:SetScript("OnEvent", function(f)
			for name,module in next,ns.modules do for i,v in next,module do module[i]=nil end end
			for i,v in next,ns do ns[i]=nil end
			f:UnregisterAllEvents();f:Hide()
		end)
		return
	end
end
