-- Voice chat in a run (survivors-server voice.rs, web/voice.js): the group's members talk peer to
-- peer once they join it. Joining a group asks for no microphone: in a group and out of voice, the
-- party chat gets a line with a [Join] link (once per group), and in voice one with [Leave]. In
-- voice a bar over the level orb holds the microphone, the speaker and the volume, which is the
-- azsVoiceVolume CVar, shared with the hero menu. Each party and raid frame, and your own player frame, gets a
-- speaker in its corner while that hero is in voice: lit green while they speak, crossed while
-- muted (yours) or muted for you (theirs). Two key bindings: Push to talk (once a key is bound,
-- the microphone sends only while it is held) and Mute microphone.
--
-- It asks the server with "AZSCMD voice …" and hears back the AZSACCT "voice;" line: on, can,
-- mic, muted, deaf, ptt, vol, talking and peers, each `name:link:speaking:quiet`. The frames are the
-- unit frames of any layout (AzerothSurvivorsUI's party, Raid5, Raid25, Raid40), found by their
-- `unit`: a hero is matched to a voice peer by name.

local L = AZS_L;

BINDING_NAME_AZS_PUSHTOTALK = L["Push to Talk"];
BINDING_NAME_AZS_VOICEMUTE = L["Mute Microphone"];

local Send = AZS.SendCommand;

local voice = { on = false, can = false, known = false, muted = false, talking = false, ptt = false, peers = {}, count = 0 };
local VOLUME_CVAR = "azsVoiceVolume";
-- tools/art/voice-icons.ps1 draws them into patch-5.MPQ: white (tinted here) with a dark rim.
local ICON = "Interface\\AzerothSurvivors\\Voice\\";
-- How often the unit frames are looked for again (layouts spawn and swap their buttons).
local FIND_EVERY = 3;

-- The unit frames with a speaker of ours, and the speaker on each.
local frames = {};
-- Names for the marks' round textures (SetPortraitToTexture wants a named texture).
local markCount = 0;
-- Puts the voice bar over the player frame's level orb (made with the bar, below).
local AnchorVoiceBar;

local function IsUnitFrame(f)
	-- oUF's own unit buttons (they carry their style), not the bars inside them or stock frames.
	local unit = f.unit;
	if type(unit) ~= "string" or not f.style then
		return false;
	end
	-- The player's own frame only, not its class power or cast bar, which show the player too.
	if unit == "player" then
		local name = f:GetName() or "";
		return not string.find(name, "ClassPower") and not string.find(name, "CastBar") and not string.find(name, "Alternate");
	end
	return string.find(unit, "^party%d") or string.find(unit, "^raid%d");
end

local function MarkOf(f)
	local m = f.azsVoice;
	if m then
		return m;
	end
	-- A frame of its own over the unit frame's bars, so the bars do not cover it.
	m = CreateFrame("Frame", nil, f);
	m:SetWidth(22);
	m:SetHeight(22);
	-- Out on the portrait's right corner, else over the health bar's left end: a unit frame itself
	-- can be far wider than what it shows (the player's spans its whole bar).
	if f.Portrait then
		m:SetPoint("TOPRIGHT", f.Portrait, "TOPRIGHT", 14, 4);
	elseif f.Health then
		m:SetPoint("BOTTOMLEFT", f.Health, "TOPLEFT", 2, 2);
	else
		m:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2);
	end
	m:SetFrameLevel(f:GetFrameLevel() + 20);
	-- A gold ring round a dark disc, as the chest tags wear their coin.
	markCount = markCount + 1;
	local name = "AZSVoiceMark" .. markCount;
	m.rim = m:CreateTexture(name .. "Rim", "BORDER");
	m.rim:SetAllPoints(m);
	SetPortraitToTexture(name .. "Rim", "Interface\\Buttons\\WHITE8X8");
	m.rim:SetVertexColor(1, 0.8, 0.28);
	m.disc = m:CreateTexture(name .. "Disc", "ARTWORK");
	m.disc:SetPoint("TOPLEFT", m, "TOPLEFT", 2, -2);
	m.disc:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -2, 2);
	SetPortraitToTexture(name .. "Disc", "Interface\\Buttons\\WHITE8X8");
	m.disc:SetVertexColor(0.08, 0.06, 0.03);
	m.icon = m:CreateTexture(nil, "OVERLAY");
	m.icon:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4);
	m.icon:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -4, 4);
	m.icon:SetTexture(ICON .. "Speaker");
	m.cross = m:CreateTexture(nil, "OVERLAY");
	m.cross:SetAllPoints(m.icon);
	m.cross:SetTexture(ICON .. "Slash");
	m:Hide();
	f.azsVoice = m;
	return m;
end

-- Whether a walk has met the player's own frame, which the voice bar hangs on.
local playerFound = false;

local function Find()
	local f = EnumerateFrames();
	while f do
		if not frames[f] and IsUnitFrame(f) then
			frames[f] = MarkOf(f);
			if f.unit == "player" and AnchorVoiceBar then
				AnchorVoiceBar(f);
				playerFound = true;
			end
		end
		f = EnumerateFrames(f);
	end
end

-- The peer a unit is, by name; your own state for the player.
local function StateOf(unit)
	if not voice.on or voice.count == 0 then
		return nil;
	end
	if unit == "player" or UnitIsUnit(unit, "player") then
		return { link = "connected", speaking = voice.talking, quiet = voice.muted };
	end
	local name = UnitName(unit);
	return name and voice.peers[string.lower(name)];
end

local function Paint()
	for f, m in pairs(frames) do
		local s = f:IsVisible() and f.unit and StateOf(f.unit);
		if s then
			if s.quiet then
				m.cross:Show();
			else
				m.cross:Hide();
			end
			if s.speaking then
				m.icon:SetVertexColor(0.3, 1, 0.3);
				m:SetAlpha(1);
			elseif s.link == "connected" then
				m.icon:SetVertexColor(1, 1, 1);
				m:SetAlpha(0.7);
			else
				m.icon:SetVertexColor(1, 0.4, 0.4);
				m:SetAlpha(0.5);
			end
			if not m:IsShown() then
				m:Show();
				-- A frame shown on a visible parent is drawn only after a strata change
				-- (docs/operations/CLIENT-BUGS.md).
				local strata = f:GetFrameStrata();
				m:SetFrameStrata(strata == "MEDIUM" and "HIGH" or "MEDIUM");
				m:SetFrameStrata(strata);
			end
		else
			m:Hide();
		end
	end
end

-- ─── Joining from the party chat ────────────────────────────────────────────────────────────────

local JOIN_LINK, LEAVE_LINK = "azsvoice:join", "azsvoice:leave";

local function InGroup()
	return GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0;
end

-- A line in the party chat's colour, as the chat frames show party messages.
local function PartyLine(text)
	local c = ChatTypeInfo and ChatTypeInfo["PARTY"];
	for i = 1, NUM_CHAT_WINDOWS or 1 do
		local cf = _G["ChatFrame" .. i];
		if cf and (i == 1 or (cf.IsShown and cf:IsShown())) then
			cf:AddMessage(text, c and c.r or 0.67, c and c.g or 0.67, c and c.b or 1);
			if i == 1 then
				break;
			end
		end
	end
end

local function Link(kind, label)
	return "|H" .. kind .. "|h|cff66ddff[" .. label .. "]|r|h";
end

-- Offered once per group: a new group (out of one and into another) offers again.
local offered = false;
local function Offer()
	if not voice.known or not voice.can then
		return;
	end
	if not InGroup() then
		offered = false;
		return;
	end
	if not voice.on and not offered then
		offered = true;
		-- The Network panel's "Join Voice Chat with the Group" (Settings.lua): straight in, no link.
		if AZS_Setting and AZS_Setting("voiceAutoJoin") then
			Send("voice on");
			return;
		end
		PartyLine(L["Voice chat: the group can talk."] .. " " .. Link(JOIN_LINK, L["Join"]));
	end
end

-- The box turned on while in a group: join now, as a new group would.
function AZS_ApplyVoiceAutoJoin()
	if AZS_Setting("voiceAutoJoin") and voice.can and not voice.on and InGroup() then
		offered = true;
		Send("voice on");
	end
end

local wasOn = nil;
local function SayState()
	if wasOn == nil then
		wasOn = voice.on;
		return;
	end
	if voice.on ~= wasOn then
		wasOn = voice.on;
		if voice.on then
			PartyLine(L["You joined the voice chat."] .. " " .. Link(LEAVE_LINK, L["Leave"]));
		elseif InGroup() then
			PartyLine(L["You left the voice chat."] .. " " .. Link(JOIN_LINK, L["Join"]));
		end
	end
end

-- The chat frames hand a clicked link to SetItemRef; ours never reach the item tooltip.
local StockSetItemRef = SetItemRef;
SetItemRef = function(link, text, button, ...)
	if link == JOIN_LINK then
		Send("voice on");
		return;
	end
	if link == LEAVE_LINK then
		Send("voice off");
		return;
	end
	return StockSetItemRef(link, text, button, ...);
end;

-- ─── Volume ─────────────────────────────────────────────────────────────────────────────────────

local function SavedVolume()
	local v = tonumber(GetCVar(VOLUME_CVAR));
	if not v or v < 0 or v > 100 then
		return 100;
	end
	return v;
end

function AZS_GetVoiceVolume()
	return SavedVolume() / 100;
end

function AZS_SetVoiceVolume(fraction)
	local v = math.floor((fraction or 1) * 100 + 0.5);
	SetCVar(VOLUME_CVAR, tostring(v));
	Send("voice volume " .. v);
end

-- ─── The bar over the level orb ─────────────────────────────────────────────────────────────────
-- While in voice: the microphone (click mutes, right click leaves), the speaker (click mutes all
-- the others) and the volume sliders (click opens the volume over them).

-- The buttons wear AzerothSurvivorsUI's round action button: its backdrop and silver ring, each
-- 2.1 times the button as on its stance buttons (Layouts/Data/StanceButton.lua).
local UI_ASSETS = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local BUTTON, GAP, RING = 30, 10, 30 * 100.72 / 48;

local bar = CreateFrame("Frame", "AZSVoiceBar", UIParent);
bar:SetWidth(3 * BUTTON + 2 * GAP);
bar:SetHeight(BUTTON);
bar:SetFrameStrata("MEDIUM");
bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 46, 170);
local barAnchored = false;

local function BarButton(texture, index, tip)
	local b = CreateFrame("Button", nil, bar);
	b:SetWidth(BUTTON);
	b:SetHeight(BUTTON);
	b:SetPoint("LEFT", bar, "LEFT", (index - 1) * (BUTTON + GAP), 0);
	b.ground = b:CreateTexture(nil, "BACKGROUND");
	b.ground:SetPoint("CENTER", b, "CENTER");
	b.ground:SetWidth(RING);
	b.ground:SetHeight(RING);
	b.ground:SetTexture(UI_ASSETS .. "actionbutton-backdrop.tga");
	b.ground:SetVertexColor(0.67, 0.67, 0.67, 1);
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetPoint("CENTER", b, "CENTER");
	b.icon:SetWidth(BUTTON * 0.7);
	b.icon:SetHeight(BUTTON * 0.7);
	b.icon:SetTexture(ICON .. texture);
	b.cross = b:CreateTexture(nil, "OVERLAY");
	b.cross:SetAllPoints(b.icon);
	b.cross:SetTexture(ICON .. "Slash");
	b.cross:Hide();
	b.ring = b:CreateTexture(nil, "BORDER");
	b.ring:SetPoint("CENTER", b, "CENTER");
	b.ring:SetWidth(RING);
	b.ring:SetHeight(RING);
	b.ring:SetTexture(UI_ASSETS .. "actionbutton-border.tga");
	b.ring:SetVertexColor(192 / 255, 192 / 255, 192 / 255, 1);
	b:SetHighlightTexture(UI_ASSETS .. "actionbutton-spellhighlight.tga", "ADD");
	local glow = b:GetHighlightTexture();
	glow:ClearAllPoints();
	glow:SetPoint("CENTER", b, "CENTER");
	glow:SetWidth(RING);
	glow:SetHeight(RING);
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP");
		GameTooltip:SetText(tip(), 1, 1, 1, 1, 1);
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	return b;
end

local micButton = BarButton("Mic", 1, function()
	return L["Click: mute or unmute your microphone.\nRight-click: leave the voice chat."];
end);
local speakerButton = BarButton("Speaker", 2, function()
	return voice.deaf and L["Unmute All"] or L["Mute All"];
end);
local volumeButton = BarButton("Volume", 3, function()
	return L["Voice Chat Volume"];
end);

micButton:SetScript("OnClick", function(_, which)
	PlaySound("igMainMenuOptionCheckBoxOn");
	if which == "RightButton" then
		Send("voice off");
	else
		Send("voice mute " .. (voice.muted and "0" or "1"));
	end
end);
speakerButton:SetScript("OnClick", function()
	PlaySound("igMainMenuOptionCheckBoxOn");
	Send("voice deaf " .. (voice.deaf and "0" or "1"));
end);

-- The volume over the bar: a slider of the others' loudness, kept in azsVoiceVolume.
local volumePanel = CreateFrame("Frame", "AZSVoiceVolumePanel", bar);
volumePanel:SetWidth(190);
volumePanel:SetHeight(52);
volumePanel:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 14);
volumePanel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 });
volumePanel:SetBackdropColor(0.04, 0.03, 0.02, 0.95);
volumePanel:SetBackdropBorderColor(0.55, 0.45, 0.25, 0.9);
volumePanel:EnableMouse(true);
volumePanel:Hide();
local volumeSlider = CreateFrame("Slider", "AZSVoiceVolumeSlider", volumePanel, "OptionsSliderTemplate");
volumeSlider:SetPoint("BOTTOM", volumePanel, "BOTTOM", 0, 10);
volumeSlider:SetWidth(160);
volumeSlider:SetMinMaxValues(0, 100);
volumeSlider:SetValueStep(5);
AZSVoiceVolumeSliderLow:SetText("");
AZSVoiceVolumeSliderHigh:SetText("");
volumeSlider:SetScript("OnValueChanged", function(_, value)
	value = math.floor(value + 0.5);
	AZSVoiceVolumeSliderText:SetText(string.format(L["Volume: %d%%"], value));
	if value ~= SavedVolume() then
		AZS_SetVoiceVolume(value / 100);
	end
end);
volumeButton:SetScript("OnClick", function()
	PlaySound("igMainMenuOptionCheckBoxOn");
	if volumePanel:IsShown() then
		volumePanel:Hide();
	else
		volumeSlider:SetValue(SavedVolume());
		AZSVoiceVolumeSliderText:SetText(string.format(L["Volume: %d%%"], SavedVolume()));
		volumePanel:Show();
	end
end);

-- Over the player frame's level orb, once the layout has made it.
AnchorVoiceBar = function(f)
	if barAnchored then
		return;
	end
	local orb = f.AdditionalPower;
	if orb and orb.Case then
		orb = orb.Case;
	end
	if orb then
		barAnchored = true;
		bar:ClearAllPoints();
		bar:SetPoint("BOTTOM", orb, "TOP", 0, 4);
	end
end

-- Shown in voice, hidden out of it. A frame shown on a visible parent may be left out of the
-- client's cached draw list until a strata change (docs/operations/CLIENT-BUGS.md): shown, then its strata
-- flipped a frame later.
local barOn = nil;
local function SetBarOn(on)
	if on == barOn then
		return;
	end
	barOn = on;
	if not on then
		bar:Hide();
		volumePanel:Hide();
		return;
	end
	bar:Show();
	bar:SetFrameStrata("HIGH");
	local waker = AZSVoiceFrame;
	waker.wakeBar = function()
		waker.wakeBar = nil;
		bar:SetFrameStrata("MEDIUM");
	end;
end
bar:Hide();

local function PaintBar()
	SetBarOn(voice.on);
	if not voice.on then
		return;
	end
	if voice.talking and not voice.muted then
		micButton.icon:SetVertexColor(0.35, 1, 0.35);
	else
		micButton.icon:SetVertexColor(1, 1, 1);
	end
	if voice.muted then
		micButton.cross:Show();
	else
		micButton.cross:Hide();
	end
	if voice.deaf then
		speakerButton.cross:Show();
	else
		speakerButton.cross:Hide();
	end
end

local function OnVoice(line)
	local f = {};
	for k, v in string.gmatch(line, "(%w+)=([^;]*)") do
		f[k] = v;
	end
	voice.known = true;
	voice.can = f.can == "1";
	voice.on = f.on == "1";
	voice.deaf = f.deaf == "1";
	voice.muted = f.muted == "1";
	voice.talking = f.talking == "1";
	voice.ptt = f.ptt == "1";
	voice.peers = {};
	voice.count = 0;
	for name, link, speaking, quiet in string.gmatch(f.peers or "", "([^:,]+):(%a+):(%d):(%d)") do
		voice.peers[string.lower(name)] = { link = link, speaking = speaking == "1", quiet = quiet == "1" };
		voice.count = voice.count + 1;
	end
	Paint();
	PaintBar();
	SayState();
	Offer();
end

-- Push to talk is on while a key is bound to it.
local function KeepPushToTalk()
	local bound = GetBindingKey("AZS_PUSHTOTALK") ~= nil;
	if bound ~= voice.ptt then
		voice.ptt = bound;
		Send("voice ptt " .. (bound and "1" or "0"));
	end
end

function AZS_PushToTalk(keystate)
	Send("voice talk " .. (keystate == "down" and "1" or "0"));
end

function AZS_ToggleVoiceMute()
	Send("voice mute " .. (voice.muted and "0" or "1"));
end

local frame = CreateFrame("Frame", "AZSVoiceFrame");
frame:RegisterEvent("PLAYER_ENTERING_WORLD");
frame:RegisterEvent("UPDATE_BINDINGS");
frame:RegisterEvent("PARTY_MEMBERS_CHANGED");
frame:RegisterEvent("RAID_ROSTER_UPDATE");
frame:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		pcall(RegisterCVar, VOLUME_CVAR, "100");
		Send("voice volume " .. SavedVolume());
		Send("voice");
		KeepPushToTalk();
		Find();
		return;
	end
	if event == "UPDATE_BINDINGS" then
		KeepPushToTalk();
		return;
	end
	if event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
		Find();
		Paint();
		Offer();
	end
end);

AZS.OnAcct("voice", function(msg)
	OnVoice(msg);
end);

-- Who speaks changes quickly: asked four times a second while anyone is in voice, every two
-- seconds otherwise; the frames are looked for again every few seconds.
local since, sinceFind = 0, 0;
frame:SetScript("OnUpdate", function(self, elapsed)
	if self.wakeBar then
		self.wakeBar();
	end
	since = since + elapsed;
	sinceFind = sinceFind + elapsed;
	local every = (voice.on and voice.count > 0) and 0.25 or 2;
	if since >= every then
		since = 0;
		Send("voice");
	end
	if sinceFind >= FIND_EVERY then
		sinceFind = 0;
		-- Every frame is walked: on a phone 30 to 40 ms of one frame each time. Only party and raid
		-- frames come and go, so once the player's own is found a solo run walks no more.
		if not playerFound or InGroup() then
			Find();
		end
	end
end);
