-- Two round buttons by AzerothSurvivorsUI's settings button (the gear at the bottom right): the
-- hero's portrait left of it opens the character window (its key written on it), the group icon
-- over it the friends window. The window lists the friends as Friends.lua last heard them
-- (AZS_FRIENDS): a friend online and not in a run gets Invite, which opens this run's lobby and
-- sends them its code, which their hero menu joins; requests to answer get Accept and X, requests
-- sent an X; a name typed at the top asks someone to be friends. A right click on a friend offers
-- to remove them.
--
-- It wears the hero menu's SOCIALS window (SurvivorsFriends.lua): ForeverLogin's framed window
-- with its red close button, the entry box of character creation, the list in a marble inset,
-- rows on the character list's plate and the menu's red buttons. ForeverLogin's in-game half
-- (patch-Y, FrameXML) carries the window pieces; the two glue pieces below are placed by hand.

local WIDTH = 340;
local ROWS, ROW_H = 9, 36;
local BUTTON = 34;
local MESSAGE_SECONDS = 6;
local INVITED_SECONDS = 15;
local STATUS_ONLINE = "Interface\\FriendsFrame\\StatusIcon-Online";
local STATUS_OFFLINE = "Interface\\FriendsFrame\\StatusIcon-Offline";
local GROUP_ICON = "Interface\\Icons\\INV_Misc_GroupNeedMore";
local NORMAL = { 1, 0.82, 0 };
local OFFWHITE = { 0.8, 0.8, 0.8 };
local GRAY = { 0.6, 0.6, 0.6 };

local FL = ForeverLogin;
local SKINNED = FL and FL.Window and FL.Inset and FL.ThreeSliceButton and FL.WindowCloseButton and true or false;

-- The glue atlas entries the in-game atlas lacks (GlueXML ForeverLoginAtlas.lua): file, u1, u2,
-- v1, v2.
local ROW_PLATE = { "Interface\\ForeverLogin\\glues\\characterselect\\uicharacterselectglues",
	0.000977, 0.362305, 0.443359, 0.515625 };
local ENTRY_LEFT = { "Interface\\ForeverLogin\\common\\commongraybuttonentrybox",
	0.916016, 0.954102, 0.142578, 0.282227 };
local ENTRY_BODY = { "Interface\\ForeverLogin\\common\\commongraybuttonentrybox",
	0.000977, 0.914062, 0.142578, 0.282227 };

local function Place(t, e)
	t:SetTexture(e[1]);
	t:SetTexCoord(e[2], e[3], e[4], e[5]);
end

local function AzFont(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

local function Text(parent, size, fallback, color)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	AzFont(fs, size, fallback);
	fs:SetTextColor(color[1], color[2], color[3]);
	fs:SetJustifyH("LEFT");
	return fs;
end

-- The menu's red button (ForeverLogin's 128-RedButton in three slices), or the client's panel
-- button without ForeverLogin.
local function RedButton(parent, label, width, height)
	local b;
	if SKINNED then
		b = CreateFrame("Button", nil, parent);
		b:SetWidth(width);
		b:SetHeight(height);
		b:SetText(" ");
		FL.ThreeSliceButton(b, "128-redbutton",
			{ "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall" });
	else
		b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate");
		b:SetWidth(width);
		b:SetHeight(height);
	end
	b:RegisterForClicks("LeftButtonUp");
	b:SetText(label ~= "" and label or " ");
	return b;
end

-- ------------------------------------------------------------ The window

local LIST_TOP = -118;
local FOOT = 96;
local frame = CreateFrame("Frame", "AZSFriendsWindow", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(-LIST_TOP + 24 + ROWS * ROW_H + FOOT);
frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -80, 120);
frame:SetFrameStrata("DIALOG");
frame:SetToplevel(true);
frame:SetMovable(true);
frame:SetClampedToScreen(true);
frame:EnableMouse(true);
frame:Hide();
table.insert(UISpecialFrames, "AZSFriendsWindow");

local close = CreateFrame("Button", nil, frame);
if SKINNED then
	local w = FL.Window(frame, string.upper(AZS_L["Friends"]));
	-- fully dark: the world behind it would show through the menu's 0.8
	w.background:SetTexture(0.02, 0.02, 0.03, 1);
	FL.WindowCloseButton(close, frame);
else
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, tile = true, tileSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 },
	});
	local t = Text(frame, 16, GameFontNormal, NORMAL);
	t:SetPoint("TOP", frame, "TOP", 0, -16);
	t:SetText(AZS_L["Friends"]);
	close:SetWidth(32);
	close:SetHeight(32);
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4);
	close:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up");
	close:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down");
	close:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD");
end
close:SetFrameLevel(frame:GetFrameLevel() + 20);
close:SetScript("OnClick", function()
	frame:Hide();
end);

-- the title bar drags the window
local head = CreateFrame("Frame", nil, frame);
head:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0);
head:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, 0);
head:SetHeight(22);
head:EnableMouse(true);
head:RegisterForDrag("LeftButton");
head:SetScript("OnDragStart", function()
	frame:StartMoving();
end);
head:SetScript("OnDragStop", function()
	frame:StopMovingOrSizing();
end);

local INNER = WIDTH - 36;

local status = Text(frame, 13, GameFontHighlightSmall, OFFWHITE);
status:SetPoint("TOP", frame, "TOP", 0, -32);
status:SetJustifyH("CENTER");
status:SetWidth(INNER);

-- A name to add, and Add beside it: character creation's entry box, its left cap then the body
-- with the right cap, as the menu's search box.
local box = CreateFrame("EditBox", "AZSFriendsName", frame);
box:SetWidth(INNER - 90);
box:SetHeight(34);
box:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -50);
box:SetAutoFocus(false);
box:SetMaxLetters(16);
box:SetFontObject(GameFontHighlight);
box:SetTextColor(1, 1, 1);
box:SetJustifyH("CENTER");
box:SetTextInsets(8, 8, 0, 0);
box.left = box:CreateTexture(nil, "BACKGROUND");
Place(box.left, ENTRY_LEFT);
box.left:SetPoint("TOPLEFT", box, "TOPLEFT");
box.left:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT");
box.left:SetWidth(13);
box.body = box:CreateTexture(nil, "BACKGROUND");
Place(box.body, ENTRY_BODY);
box.body:SetPoint("TOPLEFT", box.left, "TOPRIGHT");
box.body:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT");
box.hint = Text(box, 13, GameFontDisable, { 0.5, 0.5, 0.5 });
box.hint:SetPoint("CENTER", box, "CENTER", 0, 0);
box.hint:SetJustifyH("CENTER");
box.hint:SetText(AZS_L["A friend's name"]);
box:SetScript("OnTextChanged", function(self)
	if self:GetText() == "" then
		self.hint:Show();
	else
		self.hint:Hide();
	end
end);
box:SetScript("OnEscapePressed", function(self)
	self:ClearFocus();
end);
local addButton = RedButton(frame, AZS_L["Add"], 84, 34);
addButton:SetPoint("LEFT", box, "RIGHT", 6, 0);

local msg = Text(frame, 13, GameFontNormalSmall, OFFWHITE);
msg:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -6);
msg:SetWidth(INNER);
local message, messageIsErr, messageUntil;

local function Say(text, isErr)
	message, messageIsErr, messageUntil = text, isErr, GetTime() + MESSAGE_SECONDS;
end

local Paint;

local function Add()
	local typed = string.gsub(box:GetText() or "", "%s", "");
	if typed == "" then
		box:SetFocus();
		return;
	end
	box:ClearFocus();
	if not string.find(typed, "^[A-Za-z][A-Za-z0-9]+$") or string.len(typed) < 3 or string.len(typed) > 16 then
		Say(AZS_L["A name is 3 to 16 letters and digits."], true);
		Paint();
		return;
	end
	PlaySound("igMainMenuOptionCheckBoxOn");
	box:SetText("");
	AZS_FriendsCommand("add " .. typed);
end
addButton:SetScript("OnClick", Add);
box:SetScript("OnEnterPressed", Add);

-- Friends invited from here, by lower-case name, until when: their button waits meanwhile.
local invited = {};

StaticPopupDialogs["AZS_REMOVE_FRIEND"] = {
	text = AZS_L["Remove %s from your friends?"],
	button1 = AZS_L["Remove"],
	button2 = AZS_L["Cancel"],
	OnAccept = function(self)
		AZS_FriendsCommand("remove " .. self.data);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

-- The list in an inset of its own, as the menu's.
local listBox = CreateFrame("Frame", nil, frame);
listBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, LIST_TOP);
listBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, LIST_TOP);
listBox:SetHeight(24 + ROWS * ROW_H);
if SKINNED then
	FL.Inset(frame, listBox);
end

local rows, entries, offset = {}, {}, 0;

for i = 1, ROWS do
	local r = CreateFrame("Frame", nil, frame);
	r:SetHeight(ROW_H - 4);
	r:SetPoint("TOPLEFT", listBox, "TOPLEFT", 10, -12 - (i - 1) * ROW_H);
	r:SetPoint("TOPRIGHT", listBox, "TOPRIGHT", -10, -12 - (i - 1) * ROW_H);
	r:EnableMouse(true);
	r:SetScript("OnMouseUp", function(self, mouse)
		local e = self.entry;
		if mouse == "RightButton" and e and e.kind == "friend" then
			StaticPopup_Show("AZS_REMOVE_FRIEND", e.name, nil, e.name);
		end
	end);
	r.ground = r:CreateTexture(nil, "BACKGROUND");
	r.ground:SetAllPoints(r);
	if SKINNED then
		Place(r.ground, ROW_PLATE);
	else
		r.ground:SetTexture(1, 1, 1, 0.05);
	end
	r.dot = r:CreateTexture(nil, "ARTWORK");
	r.dot:SetWidth(16);
	r.dot:SetHeight(16);
	r.dot:SetPoint("LEFT", r, "LEFT", 8, 0);
	r.name = Text(r, 14, GameFontNormal, OFFWHITE);
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 32, -3);
	r.sub = Text(r, 12, GameFontNormalSmall, GRAY);
	r.sub:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 32, 3);
	r.x = RedButton(r, "X", 30, 26);
	r.x:SetPoint("RIGHT", r, "RIGHT", -2, 0);
	r.act = RedButton(r, "", 84, 26);
	r.act:SetScript("OnClick", function(self)
		local e = self:GetParent().entry;
		if not e then
			return;
		end
		PlaySound("igMainMenuOptionCheckBoxOn");
		if e.kind == "incoming" then
			AZS_FriendsCommand("add " .. e.name);
		elseif e.kind == "friend" then
			invited[string.lower(e.name)] = GetTime() + INVITED_SECONDS;
			AZS_InviteFriend(e.name);
			Say(string.format(AZS_L["%s is invited into your run."], e.name), false);
		end
		Paint();
	end);
	r.x:SetScript("OnClick", function(self)
		local e = self:GetParent().entry;
		if e then
			PlaySound("igMainMenuOptionCheckBoxOff");
			AZS_FriendsCommand("remove " .. e.name);
		end
	end);
	rows[i] = r;
end

local empty = Text(listBox, 13, GameFontHighlight, { 0.7, 0.7, 0.7 });
empty:SetPoint("CENTER", listBox, "CENTER", 0, 0);
empty:SetJustifyH("CENTER");
empty:SetWidth(INNER - 20);

local more = Text(frame, 12, GameFontNormalSmall, GRAY);
more:SetPoint("TOPLEFT", listBox, "BOTTOMLEFT", 4, -8);
more:SetWidth(INNER);

frame:EnableMouseWheel(true);
frame:SetScript("OnMouseWheel", function(_, delta)
	offset = math.max(0, math.min(offset - delta, math.max(0, #entries - ROWS)));
	Paint();
end);

-- Requests to answer first, then friends online, offline, and the requests sent.
local function EntriesNow(list)
	local out = {};
	for _, n in ipairs(list.incoming or {}) do
		table.insert(out, { kind = "incoming", name = n });
	end
	for pass = 1, 2 do
		for _, f in ipairs(list.friends or {}) do
			if (pass == 1) == f.online then
				table.insert(out, { kind = "friend", name = f.name, online = f.online, playing = f.playing });
			end
		end
	end
	for _, n in ipairs(list.outgoing or {}) do
		table.insert(out, { kind = "outgoing", name = n });
	end
	return out;
end

-- A button's enabled state, the red slices repainted with it (3.3.5 fires no OnEnable/OnDisable).
local function SetEnabled(b, yes)
	if yes then
		b:Enable();
	else
		b:Disable();
	end
	if b.foreverThreeSlice and b:IsShown() then
		b:Hide();
		b:Show();
	end
end

Paint = function()
	local list = AZS_FRIENDS or {};
	local named = (list.me or "") ~= "";
	if list.state == "off" then
		status:SetText(AZS_L["The cloud is off. Turn it on in Account to use friends."]);
	elseif list.state == "offline" then
		status:SetText(AZS_L["The cloud is offline. Trying again..."]);
	elseif list.loading or list.state == "connecting" then
		status:SetText(AZS_L["Loading friends..."]);
	elseif not named then
		status:SetText(AZS_L["Name your hero first: friends find you by that name."]);
	else
		status:SetText(string.format(AZS_L["You are |cffffffff%s|r."], list.me));
	end
	local usable = list.state ~= "off" and named;
	if usable then
		box:Show();
		addButton:Show();
	else
		box:Hide();
		addButton:Hide();
	end
	if message and GetTime() > messageUntil then
		message = nil;
	end
	msg:SetText(message or "");
	if messageIsErr then
		msg:SetTextColor(1, 0.35, 0.35);
	else
		msg:SetTextColor(0.6, 1, 0.6);
	end

	entries = EntriesNow(list);
	offset = math.max(0, math.min(offset, #entries - ROWS));
	local now = GetTime();
	for i = 1, ROWS do
		local r, e = rows[i], entries[i + offset];
		r.entry = e;
		if e then
			r:Show();
			r.name:SetText(e.name);
			r.act:ClearAllPoints();
			if e.kind == "friend" then
				r.x:Hide();
				r.act:SetPoint("RIGHT", r, "RIGHT", -2, 0);
			else
				r.x:Show();
				r.act:SetPoint("RIGHT", r.x, "LEFT", -2, 0);
			end
			local enabled = true;
			if e.kind == "incoming" then
				r.dot:SetTexture(GROUP_ICON);
				r.dot:SetTexCoord(0.08, 0.92, 0.08, 0.92);
				r.name:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
				r.sub:SetText(AZS_L["Wants to be friends"]);
				r.act:SetText(AZS_L["Accept"]);
				r.act:Show();
			elseif e.kind == "outgoing" then
				r.dot:SetTexture(STATUS_OFFLINE);
				r.dot:SetTexCoord(0, 1, 0, 1);
				r.name:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
				r.sub:SetText(AZS_L["Asked, no answer yet"]);
				r.act:Hide();
			else
				r.dot:SetTexture(e.online and STATUS_ONLINE or STATUS_OFFLINE);
				r.dot:SetTexCoord(0, 1, 0, 1);
				if e.online then
					r.name:SetTextColor(1, 1, 1);
				else
					r.name:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
				end
				local waiting = (invited[string.lower(e.name)] or 0) > now;
				if e.playing then
					r.sub:SetText(AZS_L["In a run"]);
				elseif waiting then
					r.sub:SetText(AZS_L["Invited"]);
				else
					r.sub:SetText(e.online and AZS_L["Online"] or AZS_L["Offline"]);
				end
				-- Only a friend at their hero menu can take an invite into this run.
				r.act:SetText(waiting and AZS_L["Invited"] or AZS_L["Invite"]);
				if e.online and not e.playing then
					r.act:Show();
				else
					r.act:Hide();
				end
				enabled = not waiting;
			end
			local was = r.act:IsEnabled();
			if (was and was ~= 0 and true or false) ~= enabled then
				SetEnabled(r.act, enabled);
			end
		else
			r:Hide();
		end
	end
	local hidden = #entries - ROWS - offset;
	if #entries == 0 and usable and not list.loading then
		empty:SetText(AZS_L["No friends yet. Add one by name above."]);
	else
		empty:SetText("");
	end
	if hidden > 0 then
		more:SetText(string.format(AZS_L["+%d more (scroll)"], hidden));
	else
		more:SetText(AZS_L["Invite a friend at their hero menu into your run. Right-click a friend to remove them."]);
	end
end

-- Open for Players at the foot (matchmaking, Friends.lua AZS_OpenRun): strangers searching for this
-- zone may join the run; the host closes it again here. A guest in another's run has none.
local openButton = RedButton(frame, "", INNER, 32);
openButton:SetPoint("BOTTOM", frame, "BOTTOM", 2, 14);
openButton:SetScript("OnClick", function()
	PlaySound("igMainMenuOptionCheckBoxOn");
	AZS_OpenRun(not (AZS_COOP_STATE and AZS_COOP_STATE.open));
end);

local function PaintOpen()
	local lobby = AZS_COOP_STATE or {};
	if lobby.side == "guest" then
		openButton:Hide();
		return;
	end
	openButton:Show();
	openButton:SetText(lobby.open and AZS_L["Close the run for players"] or AZS_L["Open the run for players"]);
end

function AZS_RunLobbyChanged()
	PaintOpen();
end

frame:SetScript("OnShow", function()
	AZS_FriendsCommand();
	-- Whether the run's lobby is open, for its button.
	SendAddonMessage("AZSCMD", "coop", "PARTY");
	PaintOpen();
	Paint();
end);

-- the message fades on its own, between replies
frame:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + elapsed;
	if self.acc >= 0.5 then
		self.acc = 0;
		Paint();
	end
end);

function AZS_ToggleFriends()
	if frame:IsShown() then
		frame:Hide();
	else
		frame:Show();
	end
end

-- ------------------------------------------------------------ The buttons by the gear

-- A round button: an icon in the action buttons' ring (AZS_IconRim), lit white under the mouse.
local function RoundButton(name, tip, onClick)
	local b = CreateFrame("Button", name, UIParent);
	b:SetWidth(BUTTON);
	b:SetHeight(BUTTON);
	b:SetFrameStrata("MEDIUM");
	b:RegisterForClicks("LeftButtonUp");
	b.icon = b:CreateTexture(name .. "Icon", "ARTWORK");
	b.icon:SetWidth(BUTTON);
	b.icon:SetHeight(BUTTON);
	b.icon:SetPoint("CENTER", b, "CENTER", 0, 0);
	if AZS_IconRim then
		b.ring, b.glow = AZS_IconRim(b, b.icon, BUTTON);
	end
	b.label = b:CreateFontString(nil, "OVERLAY");
	AzFont(b.label, 13, NumberFontNormal);
	b.label:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -3);
	b:SetScript("OnClick", function()
		PlaySound("igMainMenuOptionCheckBoxOn");
		onClick();
	end);
	b:SetScript("OnEnter", function(self)
		if self.glow then
			self.glow:SetVertexColor(1, 1, 1);
			self.glow:Show();
		end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT");
		GameTooltip:SetText(tip());
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function(self)
		if self.glow then
			self.glow:Hide();
		end
		GameTooltip:Hide();
	end);
	return b;
end

local function CharacterKey()
	return GetBindingKey and GetBindingKey("AZS_INSPECT") or "C";
end

local character = RoundButton("AZSCharacterButton", function()
	return string.format(AZS_L["Character (%s)"], CharacterKey() or AZS_L["no key"]);
end, function()
	if AZS_ToggleInspect then
		AZS_ToggleInspect();
	end
end);
character.label:SetTextColor(1, 1, 1);

local function FriendsKey()
	return GetBindingKey and GetBindingKey("AZS_FRIENDS");
end

local friends = RoundButton("AZSFriendsButton", function()
	return string.format(AZS_L["Friends (%s)"], FriendsKey() or AZS_L["no key"]);
end, AZS_ToggleFriends);
friends.label:SetTextColor(1, 1, 1);
-- its key sits where the character button's does; the friends online over it
friends.count = friends:CreateFontString(nil, "OVERLAY");
AzFont(friends.count, 13, NumberFontNormal);
friends.count:SetPoint("TOPRIGHT", friends, "TOPRIGHT", 4, 3);
if SetPortraitToTexture then
	SetPortraitToTexture("AZSFriendsButtonIcon", GROUP_ICON);
else
	friends.icon:SetTexture(GROUP_ICON);
	friends.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
end

-- The online friends on the friends button, gold while someone asks to be friends.
local function PaintFriendsButton()
	local list = AZS_FRIENDS or {};
	local online = 0;
	for _, f in ipairs(list.friends or {}) do
		if f.online then
			online = online + 1;
		end
	end
	if #(list.incoming or {}) > 0 then
		friends.count:SetText(#list.incoming);
		friends.count:SetTextColor(NORMAL[1], NORMAL[2], NORMAL[3]);
	elseif online > 0 then
		friends.count:SetText(online);
		friends.count:SetTextColor(0.25, 1, 0.25);
	else
		friends.count:SetText("");
	end
end

function AZS_FriendsChanged()
	local list = AZS_FRIENDS or {};
	if list.err and list.err ~= "" then
		Say(list.err, true);
	elseif list.note and list.note ~= "" then
		Say(list.note, false);
	end
	PaintFriendsButton();
	if frame:IsShown() then
		Paint();
	end
end

-- Beside AzerothSurvivorsUI's gear, in its scale; without it, at the screen's bottom right.
local PlaceButtons;
PlaceButtons = function()
	local gear = _G["AzerothSurvivorsMicroMenuToggleButton"];
	character:ClearAllPoints();
	friends:ClearAllPoints();
	if gear then
		-- it scales anew with the UI (MicroMenu.UpdateScale)
		if not gear.azsFollowed then
			gear.azsFollowed = true;
			hooksecurefunc(gear, "SetScale", PlaceButtons);
		end
		local scale = gear:GetScale();
		character:SetScale(scale);
		friends:SetScale(scale);
		character:SetPoint("RIGHT", gear, "LEFT", -8, 0);
		friends:SetPoint("BOTTOM", gear, "TOP", 0, 8);
	else
		friends:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -12, 12);
		character:SetPoint("RIGHT", friends, "LEFT", -10, 0);
	end
	character.label:SetText(CharacterKey() or "");
	friends.label:SetText(FriendsKey() or "");
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("UNIT_PORTRAIT_UPDATE");
events:RegisterEvent("UPDATE_BINDINGS");
events:RegisterEvent("UI_SCALE_CHANGED");
events:RegisterEvent("DISPLAY_SIZE_CHANGED");
events:SetScript("OnEvent", function(_, event, unit)
	if event == "UNIT_PORTRAIT_UPDATE" and unit ~= "player" then
		return;
	end
	SetPortraitTexture(character.icon, "player");
	PlaceButtons();
	PaintFriendsButton();
end);
