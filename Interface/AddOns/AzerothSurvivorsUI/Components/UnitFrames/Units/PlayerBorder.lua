-- Azeroth Survivors: the shop's player-frame borders (survivors-server frames.rs, the hero menu's
-- Titles & Frames category). A border is a coloured rim on the level orb of the player frame
-- (Player.lua's mana orb, AzeriteUI's orb_case_glow tinted) and the stock target frame's dragon
-- (3.3.5a Interface\TargetingFrame\UI-TargetingFrame-Elite / -Rare / -Rare-Elite) winging out of
-- it, greyed and tinted for the coloured ones. The frame asks "AZSCMD frames" as it enters the
-- world and wears what the AZSACCT `frames;…;worn=<key>;…` reply names; none, no border.
local _, ns = ...

-- The stock dragon: the target frame's portrait ring sits at 194,44 of the 256x128 texture with
-- an outer radius of 34, the dragon right of it. The crop (x 152..256, y 0..100) is mirrored, so
-- the dragon wings out to the left of the orb, away from the health bar.
local DRAGON = [[Interface\TargetingFrame\UI-TargetingFrame-]]
local CROP_W, CROP_H, RING_X, RING_Y, RING_R = 104, 100, 62, 44, 34
-- The ring the dragon's stock ring is scaled to, round the orb's 103 of glass. `TUNE`
local RING = 64

-- Per border: the dragon texture, whether it is greyed before its tint, its tint, the rim's
-- colour. The keys are frames.rs FRAMES'; the hero menu's SurvivorsTitles.lua has the same art.
local ART = {
	rare_silver = { "Rare", false, { 1, 1, 1 }, { 0.8, 0.86, 1 } },
	elite_gold = { "Elite", false, { 1, 1, 1 }, { 1, 0.82, 0.3 } },
	rare_elite = { "Rare-Elite", false, { 1, 1, 1 }, { 0.85, 0.9, 1 } },
	fel_green = { "Elite", true, { 0.45, 1, 0.25 }, { 0.35, 1, 0.2 } },
	titan_bronze = { "Rare-Elite", true, { 1, 0.72, 0.38 }, { 1, 0.65, 0.3 } },
	ebon_blade = { "Rare-Elite", true, { 0.62, 0.5, 0.9 }, { 0.6, 0.35, 1 } },
	lich_frost = { "Elite", true, { 0.6, 0.9, 1 }, { 0.45, 0.85, 1 } },
}

local worn
local holder

-- The player frame's level orb, once Player.lua has spawned it.
local function Orb()
	local mod = ns.GetModule and ns:GetModule("PlayerFrame", true)
	local frame = mod and mod.frame
	return frame and frame.AdditionalPower
end

-- Dress the orb in the worn border; whether the orb was there to dress.
local function Apply()
	local orb = Orb()
	if (not orb) then
		return false
	end
	if (not holder) then
		-- Over the orb's case and fill, a child of the orb: hidden when it is.
		holder = CreateFrame("Frame", nil, orb)
		holder:SetAllPoints(orb)
		holder:SetFrameLevel(orb:GetFrameLevel() + 6)
		holder.rim = holder:CreateTexture(nil, "BACKGROUND")
		holder.rim:SetWidth(188)
		holder.rim:SetHeight(188)
		holder.rim:SetPoint("CENTER", orb, "CENTER", 0, 0)
		holder.rim:SetTexture(ns.API.GetMedia("orb_case_glow"))
		holder.rim:SetBlendMode("ADD")
		holder.dragon = holder:CreateTexture(nil, "ARTWORK")
		local k = RING / RING_R
		holder.dragon:SetWidth(CROP_W * k)
		holder.dragon:SetHeight(CROP_H * k)
		holder.dragon:SetPoint("TOPLEFT", orb, "CENTER", -RING_X * k, RING_Y * k)
		holder.dragon:SetTexCoord(256 / 256, (256 - CROP_W) / 256, 0, CROP_H / 128)
	end
	local a = worn and ART[worn]
	if (not a) then
		holder:Hide()
		return true
	end
	holder.rim:SetVertexColor(a[4][1], a[4][2], a[4][3], 0.9)
	holder.dragon:SetTexture(DRAGON .. a[1])
	holder.dragon:SetDesaturated(a[2])
	holder.dragon:SetVertexColor(a[3][1], a[3][2], a[3][3])
	holder:Show()
	return true
end

-- The player frame spawns as the world is entered: a reply that came first waits for it.
local waiter = CreateFrame("Frame")
waiter:Hide()
waiter:SetScript("OnUpdate", function(self, elapsed)
	self.left = (self.left or 0) - elapsed
	if (Apply() or self.left <= 0) then
		self:Hide()
	end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(self, event, prefix, msg)
	if (event == "PLAYER_ENTERING_WORLD") then
		SendAddonMessage("AZSCMD", "frames", "PARTY")
		return
	end
	if (prefix ~= "AZSACCT" or not msg or string.sub(msg, 1, 7) ~= "frames;") then
		return
	end
	local key = string.match(msg, ";worn=([^;]*)")
	worn = (key and key ~= "") and key or nil
	if (not Apply()) then
		waiter.left = 10
		waiter:Show()
	end
end)
