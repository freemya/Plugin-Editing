-- The holiday a run plays in (survivors-server events.rs, game/festival.rs): while one runs,
-- kills drop its currency, picked up like gold. The server tells the hero's own count as it
-- changes (AZSEVENT: `key=<holiday>;n=<picked up this run>`), which shows in the resource row with
-- the currency's icon and goes on the end screen as "+42 Candy Corn". A co-op guest hears the
-- host's holiday; what the guest picks up goes to the guest's own account. Spent in the hero
-- menu's Event Shop (SurvivorsEvents.lua).

local L = AZS_L or setmetatable({}, { __index = function(_, k) return k end });

local ICONS = "Interface\\Icons\\";

-- By the server's key: the currency's name and icon, the holiday's colour.
local HOLIDAYS = {
	hallows_end = { L["Candy Corn"], "Achievement_Halloween_Candy_01", { 1, 0.5, 0.1 } },
	winter_veil = { L["Snowballs"], "INV_Ammo_Snowball", { 0.55, 0.85, 1 } },
	lunar_festival = { L["Coins of Ancestry"], "INV_Misc_ElvenCoins", { 1, 0.35, 0.25 } },
	love_in_the_air = { L["Love Tokens"], "INV_ValentinesCard02", { 1, 0.45, 0.75 } },
	noblegarden = { L["Noblegarden Chocolate"], "Achievement_Noblegarden_Chocolate_Egg", { 0.6, 1, 0.5 } },
	midsummer = { L["Burning Blossoms"], "INV_SummerFest_FireFlower", { 1, 0.6, 0.15 } },
	brewfest = { L["Brewfest Tokens"], "INV_Misc_Coin_17", { 1, 0.8, 0.3 } },
	darkmoon = { L["Darkmoon Tickets"], "INV_Misc_Ticket_Darkmoon_01", { 0.75, 0.5, 1 } },
};

AZS_EVENT = { key = nil, n = 0 };

-- The count sits in AzerothSurvivorsUI's resource row (SurvivorsResources.lua), a ring like the
-- gold's left of it; it asks here for the currency's name, icon and colour.
function AZS_EventCurrency(key)
	local h = HOLIDAYS[key or ""];
	if not h then
		return nil;
	end
	return h[1], ICONS .. h[2], h[3];
end

-- On the end screen, over its numbers: what this run picked up of the holiday's currency.
local strip;
local function EndStrip()
	local finish = AZSEndFrame;
	if not finish then
		return nil;
	end
	if not strip then
		strip = CreateFrame("Frame", nil, finish);
		strip:SetWidth(300);
		strip:SetHeight(30);
		strip:SetPoint("BOTTOM", finish, "TOP", 0, 6);
		strip:SetFrameLevel(finish:GetFrameLevel() + 5);
		strip.icon = strip:CreateTexture(nil, "ARTWORK");
		strip.icon:SetWidth(26);
		strip.icon:SetHeight(26);
		strip.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		strip.text = strip:CreateFontString(nil, "OVERLAY");
		strip.text:SetFont("Fonts\\FRIZQT__.TTF", 18, "OUTLINE");
		strip.text:SetPoint("CENTER", strip, "CENTER", 16, 0);
		strip.icon:SetPoint("RIGHT", strip.text, "LEFT", -8, 0);
	end
	return strip;
end

local function ShowEnd()
	local s = EndStrip();
	if not s then
		return;
	end
	local h = HOLIDAYS[AZS_EVENT.key or ""];
	if not h or (AZS_EVENT.n or 0) <= 0 then
		s:Hide();
		return;
	end
	s.icon:SetTexture(ICONS .. h[2]);
	s.text:SetText(string.format(L["+%d %s"], AZS_EVENT.n, h[1]));
	s.text:SetTextColor(h[3][1], h[3][2], h[3][3]);
	s:Show();
end

if AZSEndFrame then
	AZSEndFrame:HookScript("OnShow", ShowEnd);
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	-- A new run (or a hub) starts with nothing until the server says otherwise.
	AZS_EVENT = { key = nil, n = 0 };
end);

AZS.On("AZSEVENT", function(msg)
	local f = AZS_Fields and AZS_Fields(msg) or {};
	AZS_EVENT = { key = f.key, n = tonumber(f.n) or 0 };
	if AZSEndFrame and AZSEndFrame:IsShown() then
		ShowEnd();
	end
end);
