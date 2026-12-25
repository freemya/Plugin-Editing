local Addon = ...

-- Switched back on after another interface stood in its place, this addon shows the parts of the run's
-- HUD that interface left put away (the run tracker, the clock, the spell bar...): what
-- /script AZS_SetHudShown("all", true) does by hand. Once per switch, not at every login, so a part put
-- away afterwards stays away. AzerothSurvivors (Settings.lua) notes the characters that play without
-- this addon in AZS_SETTINGS.uiOff; a character it never noted gets its parts back once too.
--
-- Only the parts with no owner (AZS_API_HUD[part] false, AzerothSurvivorsAPI's Hud.lua) are shown: one an
-- addon put away under its name comes back by itself once that addon is gone, and is that addon's while
-- it is there. The meter and the banners are the player's own boxes and keep their choice.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event)
	self:UnregisterEvent(event)
	-- Standing aside for another interface (Conflicts.lua), this one answers as not loaded.
	if (not IsAddOnLoaded(Addon)) then
		return
	end
	AZS_SETTINGS = AZS_SETTINGS or {}
	AZS_SETTINGS.uiOff = AZS_SETTINGS.uiOff or {}
	local who = UnitName("player") or ""
	if (AZS_SETTINGS.uiOff[who] == false) then
		return
	end
	if (not AZS_SetHudShown or not AZS_HUD_CVARS) then
		return
	end
	for part in pairs(AZS_HUD_CVARS) do
		if (AZS_API_HUD and AZS_API_HUD[part] == false) then
			AZS_SetHudShown(part, true)
		end
	end
	AZS_SETTINGS.uiOff[who] = false
end)
