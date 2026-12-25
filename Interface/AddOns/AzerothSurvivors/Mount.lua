-- The mount in a social hub: the hero gets on the mount the shop's Mounts category chose, or off
-- it again. Three ways in: the AZS_MOUNT binding (N by default, while N is free), a round button
-- by the action bar that shows only in a hub (AZSZONE `hub=1`), and /azsmount (also /azsride).
-- The press is "AZSCMD ride"; the server (survivors-server game/cosmetic.rs) sets the mount for
-- every client in view and the faster run speed, and says why not in a fighting run or without a
-- chosen mount.

local L = AZS_L;
BINDING_NAME_AZS_MOUNT = L["Mount"];

local DEFAULT_KEY = "N";
local ICON = "Interface\\Icons\\Ability_Mount_RidingHorse";

local inHub = false;

function AZS_Mount()
	if not inHub then
		UIErrorsFrame:AddMessage(L["Mounts are for the social hub."], 1, 0.3, 0.3);
		return;
	end
	SendAddonMessage("AZSCMD", "ride", "PARTY");
end

SLASH_AZSMOUNT1 = "/azsmount";
SLASH_AZSMOUNT2 = "/azsride";
SlashCmdList["AZSMOUNT"] = function()
	SendAddonMessage("AZSCMD", "ride", "PARTY");
end

-- The round button: the mount icon in a ring, the key under it, a soft glow and a "Mount up" line
-- over it the first time the hero is in a hub this session.
-- The same small round look as the dash button beside it (Dash.lua).
local SIZE = 32;
local button = CreateFrame("Button", "AZSMountButton", UIParent);
button:SetWidth(SIZE);
button:SetHeight(SIZE);
-- left of the dash button, wherever that stands
button:SetPoint("RIGHT", AZSDashButton, "LEFT", -14, 0);
button:SetFrameStrata("MEDIUM");
button:RegisterForClicks("LeftButtonUp");
button:Hide();

button.shadow = button:CreateTexture(nil, "BACKGROUND");
button.shadow:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask");
button.shadow:SetVertexColor(0, 0, 0, 0.7);
button.shadow:SetWidth(SIZE + 10);
button.shadow:SetHeight(SIZE + 10);
button.shadow:SetPoint("CENTER", button, "CENTER", 0, -1);

button.icon = button:CreateTexture("AZSMountButtonIcon", "ARTWORK");
button.icon:SetWidth(SIZE);
button.icon:SetHeight(SIZE);
button.icon:SetPoint("CENTER", button, "CENTER");
if SetPortraitToTexture then
	SetPortraitToTexture("AZSMountButtonIcon", ICON);
else
	button.icon:SetTexture(ICON);
	button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
end
if AZS_IconRim then
	button.ring = AZS_IconRim(button, button.icon, SIZE);
end

button.hover = button:CreateTexture(nil, "HIGHLIGHT");
button.hover:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask");
button.hover:SetBlendMode("ADD");
button.hover:SetVertexColor(1, 0.85, 0.4, 0.25);
button.hover:SetAllPoints(button.icon);

-- a gold pulse round it the first time in a hub
button.glow = button:CreateTexture(nil, "BACKGROUND");
button.glow:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask");
button.glow:SetBlendMode("ADD");
button.glow:SetWidth(SIZE + 22);
button.glow:SetHeight(SIZE + 22);
button.glow:SetPoint("CENTER", button, "CENTER");
button.glow:SetVertexColor(1, 0.75, 0.2);
button.glow:Hide();

button.key = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall");
button.key:SetPoint("TOP", button, "BOTTOM", 0, -14);
button.key:SetTextColor(0.85, 0.85, 0.85);
button.key:SetShadowColor(0, 0, 0, 1);
button.key:SetShadowOffset(1, -1);

button.hint = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
button.hint:SetPoint("BOTTOM", button, "TOP", 0, 6);
button.hint:SetText(L["Mount up"]);
button.hint:Hide();

local function KeyText()
	local key = GetBindingKey("AZS_MOUNT");
	return key and GetBindingText(key, "KEY_") or "";
end

local noticed = false;
local glowSince;

local function Show(hub)
	inHub = hub;
	if not hub then
		button:Hide();
		return;
	end
	button.key:SetText(KeyText());
	button:Show();
	if not noticed then
		noticed = true;
		glowSince = GetTime();
		button.glow:Show();
		button.hint:Show();
	end
end

button:SetScript("OnUpdate", function(self)
	if not glowSince then
		return;
	end
	local t = GetTime() - glowSince;
	if t > 8 then
		glowSince = nil;
		self.glow:Hide();
		self.hint:Hide();
		return;
	end
	self.glow:SetAlpha(0.45 + 0.45 * math.sin(t * 4));
end);

button:SetScript("OnClick", function()
	AZS_Mount();
end);

button:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP");
	GameTooltip:AddLine(L["Mount"], 1, 0.82, 0);
	GameTooltip:AddLine(L["Ride the mount you chose in the shop. Only in the social hub, a little faster than on foot."], 1, 1, 1, true);
	local key = KeyText();
	if key ~= "" then
		GameTooltip:AddLine(string.format(L["Key: %s"], key), 0.6, 0.8, 1);
	end
	GameTooltip:Show();
end);
button:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("UPDATE_BINDINGS");
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		if not GetBindingKey("AZS_MOUNT") and (GetBindingAction(DEFAULT_KEY) or "") == "" then
			SetBinding(DEFAULT_KEY, "AZS_MOUNT");
		end
		button.key:SetText(KeyText());
		return;
	end
	if event == "UPDATE_BINDINGS" then
		button.key:SetText(KeyText());
	end
end);

AZS.On("AZSZONE", function(msg)
	local f = AZS_Fields(msg);
	Show(f.hub == "1");
end);
