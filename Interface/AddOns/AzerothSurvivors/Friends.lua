-- Friends asking to join the run. The run asks the server for the friends list as it starts and
-- then every 45 seconds (the friends line's poll=), every two while the friends window shows (the
-- server asks the cloud afresh only every ten) ("AZSCMD friends"), which also shows this hero to
-- the friends as in a run; the AZSACCT
-- "friends;ask=<name>" lines are friends who would like in. Each one pops a question; Let in opens
-- a co-op lobby for this run when there is none ("coop host"), then invites them with its code
-- ("friends invite <name> <code>"), which their hero menu joins at once. Not now declines
-- ("friends refuse <name>"). The whole list it hears is kept for the friends window
-- (FriendsWindow.lua), whose Invite takes the same way as Let in (AZS_InviteFriend).

local POLL_SECONDS = 45;

local Send = AZS.SendCommand;

-- Asks this run has answered (or is answering), by lower-case name: not asked again.
local answered = {};
-- The friends asking, as the last list said, in order.
local asks, gathering = {}, nil;
-- The friend to invite once the lobby has its code.
local letting;

local function Fields(line)
	local f = {};
	for k, v in string.gmatch(line, "(%w+)=([^;]*)") do
		f[k] = v;
	end
	return f;
end

local ShowNext;

StaticPopupDialogs["AZS_JOIN_ASK"] = {
	text = AZS_L["%s would like to join your run.\nThey start at level 1."],
	button1 = AZS_L["Let in"],
	button2 = AZS_L["Not now"],
	OnAccept = function(self)
		local name = self.data;
		letting = name;
		-- How the lobby stands: its code comes back on the coop line, a new one if there is none.
		Send("coop");
		ShowNext();
	end,
	OnCancel = function(self, _, reason)
		if reason == "clicked" then
			Send("friends refuse " .. self.data);
		end
		ShowNext();
	end,
	timeout = 60,
	whileDead = 1,
	hideOnEscape = 1,
	showAlert = 1,
};

ShowNext = function()
	-- The Network panel's "Let Friends Join My Run" off (Settings.lua): every ask is declined
	-- without a question, as Not now would.
	if AZS_Setting and not AZS_Setting("allowJoins") then
		for _, name in ipairs(asks) do
			local key = string.lower(name);
			if not answered[key] then
				answered[key] = true;
				Send("friends refuse " .. name);
			end
		end
		return;
	end
	if StaticPopup_Visible("AZS_JOIN_ASK") then
		return;
	end
	for _, name in ipairs(asks) do
		local key = string.lower(name);
		if not answered[key] then
			answered[key] = true;
			PlaySound("ReadyCheck");
			StaticPopup_Show("AZS_JOIN_ASK", name, nil, name);
			return;
		end
	end
end

-- The hero a right click on a unit frame named, until the coop line says whether we host.
local menuFor;
local OpenKickMenu;

-- How the run's lobby stands, for the friends window's Open for Players (FriendsWindow.lua): our
-- side in it and whether the host opened it for players (matchmaking).
AZS_COOP_STATE = { side = "none", open = false };
-- A toggle asked from here waits for its answer, which the chat then names.
local opening;

local function OnCoop(f)
	-- The lobby's code, seats and members too, for Discord's status (Presence.lua).
	local _, size = string.gsub(f.members or "", "[^,]+", "");
	AZS_COOP_STATE = {
		side = f.role or "none", open = f.role == "host" and f.open == "1",
		code = f.code or "", most = tonumber(f.most) or 0, size = size,
	};
	if opening ~= nil then
		opening = nil;
		if f.err and f.err ~= "" then
			DEFAULT_CHAT_FRAME:AddMessage("|cffff5555" .. AZS_L[f.err] .. "|r");
		elseif AZS_COOP_STATE.open then
			DEFAULT_CHAT_FRAME:AddMessage("|cff80c0ff" .. AZS_L["Your run is open for players: strangers searching for this zone can join."] .. "|r");
		elseif not AZS_COOP_STATE.open then
			DEFAULT_CHAT_FRAME:AddMessage("|cff80c0ff" .. AZS_L["Your run is closed for players."] .. "|r");
		end
	end
	if AZS_RunLobbyChanged then
		AZS_RunLobbyChanged();
	end
	if AZS_PresenceChanged then
		AZS_PresenceChanged();
	end
	if menuFor then
		local m = menuFor;
		menuFor = nil;
		if f.role == "host" then
			OpenKickMenu(m);
		end
	end
	if not letting then
		return;
	end
	if f.role == "host" and f.code and f.code ~= "" then
		Send("friends invite " .. letting .. " " .. f.code);
		DEFAULT_CHAT_FRAME:AddMessage(string.format(AZS_L["|cffffd100%s|r is invited into your run's lobby."], letting));
		letting = nil;
	elseif f.role == "guest" then
		-- In someone else's run: not ours to open.
		DEFAULT_CHAT_FRAME:AddMessage("|cffff5555" .. AZS_L["Only the run's host can invite."] .. "|r");
		letting = nil;
	elseif f.err and f.err ~= "" then
		DEFAULT_CHAT_FRAME:AddMessage("|cffff5555" .. AZS_L["Could not open a lobby:"] .. "|r " .. AZS_L[f.err]);
		letting = nil;
	else
		Send("coop host");
	end
end

-- The whole list as the last reply gave it, for the friends window (FriendsWindow.lua): the head
-- (state, me, loading, a note or refusal), the friends, the requests both ways.
AZS_FRIENDS = { state = "connecting", me = "", loading = true, friends = {}, incoming = {}, outgoing = {} };
local list;

local function OnFriends(f)
	if f.state then
		gathering = {};
		list = { state = f.state, me = f.me or "", loading = f.loading == "1", note = f.note, err = f.err,
			friends = {}, incoming = {}, outgoing = {}, poll = tonumber(f.poll) };
		return;
	end
	if not gathering then
		return;
	end
	if f.ask then
		gathering[#gathering + 1] = f.ask;
	elseif f.friend then
		table.insert(list.friends, { name = f.friend, online = f.online == "1", playing = f.playing == "1" });
	elseif f.incoming then
		table.insert(list.incoming, f.incoming);
	elseif f.outgoing then
		table.insert(list.outgoing, f.outgoing);
	elseif f["end"] then
		AZS_FRIENDS = list;
		if AZS_FriendsChanged then
			AZS_FriendsChanged();
		end
		asks, gathering = gathering, nil;
		-- An ask gone (it expired, or was taken back) may come again later.
		local open = {};
		for _, name in ipairs(asks) do
			open[string.lower(name)] = true;
		end
		for key in pairs(answered) do
			if not open[key] then
				answered[key] = nil;
			end
		end
		ShowNext();
	end
end

-- Invite a friend into this run, as Let in does: the lobby opens first when there is none.
function AZS_InviteFriend(name)
	letting = name;
	answered[string.lower(name)] = true;
	Send("coop");
end

-- Open this run for players, or close it ("coop open 1|0"): strangers searching for the run's zone
-- and difficulty may join it, at level 1 as a friend would. A run without a lobby opens one. It
-- changes this run only: the default for the next ones is the Public Lobby choice (Settings.lua).
function AZS_OpenRun(on)
	opening = on;
	Send(on and "coop open 1" or "coop open 0");
end

-- /azsopen: the same as a toggle.
SLASH_AZSOPEN1 = "/azsopen";
SlashCmdList["AZSOPEN"] = function()
	AZS_OpenRun(not AZS_COOP_STATE.open);
end

-- A friends command from the window ("friends add <name>", …); the reply repaints it.
function AZS_FriendsCommand(args)
	Send("friends" .. (args and (" " .. args) or ""));
end

-- /kick <name>: the host removes a guest from the run and its lobby, for as long as the lobby
-- lasts ("coop kick <name>"); the server says in the chat whom, or why not.
SLASH_AZSKICK1 = "/kick";
SLASH_AZSKICK2 = "/azskick";
SlashCmdList["AZSKICK"] = function(msg)
	local name = string.match(msg or "", "^%s*(.-)%s*$");
	if name == "" then
		DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. AZS_L["/kick <name>: remove a player from your co-op run."] .. "|r");
		return;
	end
	Send("coop kick " .. name);
end
-- The stock chat also knows /kick (the party's uninvite, which a run has no party for) and
-- takes whichever of the two its lookup meets first; its cache of resolved commands is asked
-- before that, so ours is put there.
if type(hash_SlashCmdList) == "table" then
	hash_SlashCmdList["/KICK"] = SlashCmdList["AZSKICK"];
end

-- The host can kick another hero from their party or raid frame, with confirmation.
-- The hero goes by its guid: two heroes may share a name.
StaticPopupDialogs["AZS_KICK"] = {
	text = AZS_L["Remove %s from your run and its lobby?"],
	button1 = AZS_L["Kick"],
	button2 = AZS_L["Cancel"],
	OnAccept = function(self)
		Send("coop kick " .. self.data);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

local kickMenu = CreateFrame("Frame", "AZSKickMenu", UIParent, "UIDropDownMenuTemplate");

local function ConfirmKick(m)
	StaticPopup_Show("AZS_KICK", m.name, nil, m.guid or m.name);
end

OpenKickMenu = function(m)
	if not EasyMenu then
		ConfirmKick(m);
		return;
	end
	EasyMenu({
		{ text = m.name, isTitle = true, notCheckable = true },
		{ text = AZS_L["Kick"], notCheckable = true, func = function()
			ConfirmKick(m);
		end },
		{ text = AZS_L["Cancel"], notCheckable = true, func = function()
			CloseDropDownMenus();
		end },
	}, kickMenu, "cursor", 0, 0, "MENU");
end

function AZS.OnGroupFrameMouseUp(self, button)
	if button ~= "RightButton" then
		return;
	end
	local unit = self.unit or (self.GetAttribute and self:GetAttribute("unit"));
	if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then
		return;
	end
	local guid = UnitGUID(unit);
	menuFor = { name = UnitName(unit), guid = guid and string.match(guid, "^0[xX]%x+$") and guid or nil };
	-- Whether we host comes back on the coop line.
	Send("coop");
end

local frame = CreateFrame("Frame", "AZSFriendsFrame");
frame:RegisterEvent("PLAYER_ENTERING_WORLD");
frame:SetScript("OnEvent", function()
	Send("friends");
	-- Whether the lobby the run came from is still open for players, for the badge.
	Send("coop");
end);

AZS.OnAcct("friends", function(msg)
	OnFriends(Fields(msg));
end);

AZS.OnAcct("coop", function(msg)
	OnCoop(Fields(msg));
end);

-- The group panel at the top left, over the group's first frame: a host's run open for players,
-- with its Close button, and in somebody else's run the link to the host, "Direct 23 ms" (Net.lua
-- hands it over with AZS_GroupPanelLink). A host away from keyboard and mouse lets no stranger in:
-- from AWAY_WARN seconds without input the panel counts down, and at AWAY_CLOSE the run closes for
-- players (AZS_IdleTime, the auto-AFK's clock).
local AWAY_WARN, AWAY_CLOSE = 90, 120;
local WHITE8 = "Interface\\Buttons\\WHITE8X8";
local PANEL_FONT = _G.AzeriteFont11Outline or GameFontNormalSmall;
local SHADOW = _G.AzeriteFont11Outline and 0 or 1;
local BLUE, CREAM = { 0.5, 0.75, 1 }, { 1, 234 / 255, 137 / 255 };
-- Drawn as AzerothSurvivorsUI draws its tooltips and Watch.lua / Spectate.lua their cards: its border
-- round a near-black card, its group-finder eye for "looking", its round steel plate for the close X.
-- Without it the stock border and plain shapes stand in.
local ASSETS = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BACKDROP = HAS_AZERITE and {
	bgFile = WHITE8,
	edgeFile = ASSETS .. "border-tooltip", edgeSize = 24, tile = true,
	insets = { left = 6, right = 6, top = 12, bottom = 12 },
} or {
	bgFile = WHITE8,
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
-- The border art is mostly clear air round a thin rail: AIR_X / AIR_Y is how far the rail stands in
-- from the frame's edge, PAD_X / PAD_Y how far the rows keep from the frame's edge.
local AIR_X, AIR_Y = HAS_AZERITE and 1.5 or 0, HAS_AZERITE and 7.5 or 0;
-- The panel is OPEN_WIDTH while it only says "looking" (wide enough for the longest translation),
-- PANEL_WIDTH when it holds the link row or the away countdown.
local OPEN_WIDTH, PANEL_WIDTH = 150, 214;
local PAD_X, PAD_Y, OPEN_HEIGHT, AWAY_HEIGHT, LINK_HEIGHT = 12, 15, 18, 13, 16;
local DOT = HAS_AZERITE and 14 or 7;
local CLOSE_SIZE = 16;
-- The link to the host of the run we are a guest in, { name, direct, ms }, or nil.
local link;

local panel = CreateFrame("Frame", "AZSGroupPanel", UIParent);
panel:SetWidth(OPEN_WIDTH);
panel:SetHeight(PAD_Y * 2 + OPEN_HEIGHT);
panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50 - AIR_X, -14 + AIR_Y);
panel:SetFrameStrata("HIGH");
panel:SetClampedToScreen(true);
panel:SetBackdrop(BACKDROP);
panel:SetBackdropColor(0.055, 0.05, 0.065, 0.9);
panel:SetBackdropBorderColor(1, 1, 1, 1);
panel:Hide();

local function PanelText(parent, r, g, b)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	fs:SetFontObject(PANEL_FONT);
	fs:SetShadowOffset(SHADOW, -SHADOW);
	fs:SetTextColor(r, g, b);
	return fs;
end

-- The open row: a pulsing eye (a dot without AzerothSurvivorsUI), "Looking..." and the close X.
local openRow = CreateFrame("Frame", nil, panel);
openRow:SetHeight(OPEN_HEIGHT);
openRow:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD_X, -PAD_Y);
openRow:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD_X, -PAD_Y);
local dot = openRow:CreateTexture(nil, "ARTWORK");
dot:SetWidth(DOT);
dot:SetHeight(DOT);
dot:SetPoint("LEFT", openRow, "LEFT", 0, 0);
if HAS_AZERITE then
	dot:SetTexture(ASSETS .. "group-finder-eye-blue");
else
	dot:SetTexture(BLUE[1], BLUE[2], BLUE[3], 1);
end
local openText = PanelText(openRow, BLUE[1], BLUE[2], BLUE[3]);
openText:SetPoint("LEFT", dot, "RIGHT", 6, 0);
openText:SetJustifyH("LEFT");
local awayText = PanelText(panel, 1, 0.5, 0.25);
awayText:SetPoint("TOPLEFT", openRow, "BOTTOMLEFT", DOT + 6, 0);
awayText:SetJustifyH("LEFT");

local close = CreateFrame("Button", nil, openRow);
close:SetWidth(CLOSE_SIZE);
close:SetHeight(CLOSE_SIZE);
close:SetPoint("RIGHT", openRow, "RIGHT", 0, 0);
local ground = close:CreateTexture(nil, "BACKGROUND");
if HAS_AZERITE then
	-- AzerothSurvivorsUI's round steel plate (point_plate): a 70 px plate inside a 128 px picture,
	-- grown until the plate is the button.
	ground:SetTexture(ASSETS .. "point_plate");
	ground:SetWidth(CLOSE_SIZE * 128 / 70);
	ground:SetHeight(CLOSE_SIZE * 128 / 70);
	ground:SetPoint("CENTER", close, "CENTER", 0, 0);
else
	ground:SetAllPoints(close);
	ground:SetTexture(0.15, 0.13, 0.16, 1);
	local rule = close:CreateTexture(nil, "BORDER");
	rule:SetPoint("BOTTOMLEFT", close, "BOTTOMLEFT", 0, 0);
	rule:SetPoint("BOTTOMRIGHT", close, "BOTTOMRIGHT", 0, 0);
	rule:SetHeight(1);
	rule:SetTexture(0.55, 0.44, 0.25, 1);
end
local closeLabel = PanelText(close, CREAM[1], CREAM[2], CREAM[3]);
closeLabel:SetPoint("CENTER", close, "CENTER", 0, 0);
closeLabel:SetText("X");

-- The link row: the host's name and the path to it.
local linkRow = CreateFrame("Frame", nil, panel);
linkRow:SetHeight(LINK_HEIGHT);
local linkName = PanelText(linkRow, 0.9, 0.87, 0.8);
linkName:SetPoint("LEFT", linkRow, "LEFT", 0, 0);
linkName:SetWidth(112);
linkName:SetHeight(LINK_HEIGHT);
linkName:SetJustifyH("LEFT");
local linkPath = PanelText(linkRow, 1, 1, 1);
linkPath:SetPoint("RIGHT", linkRow, "RIGHT", 0, 0);
linkPath:SetJustifyH("RIGHT");

-- The group's first frame (AzerothSurvivorsUI's party header, top left), if it shows.
local PARTY_PREFIXES = { "AzerothSurvivorsPartyUnitButton", "AzeritePartyUnitButton" };
local function PartyFrame()
	for _, prefix in ipairs(PARTY_PREFIXES) do
		local button = _G[prefix .. "1"];
		if button and button:IsVisible() then
			return button;
		end
	end
	return nil;
end
close:SetScript("OnClick", function()
	PlaySound("igMainMenuOptionCheckBoxOff");
	AZS_OpenRun(false);
end);
close:SetScript("OnEnter", function(self)
	closeLabel:SetTextColor(1, 1, 1);
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM");
	GameTooltip:SetText(AZS_L["Close the run for players"]);
	GameTooltip:Show();
end);
close:SetScript("OnLeave", function()
	closeLabel:SetTextColor(CREAM[1], CREAM[2], CREAM[3]);
	GameTooltip:Hide();
end);

-- The panel's height and where each row stands, for the rows that show.
local function Display(f, on)
	if on then
		f:Show();
	else
		f:Hide();
	end
end

local function Shape(open, away, withLink)
	local y = PAD_Y;
	panel:SetWidth((away or withLink) and PANEL_WIDTH or OPEN_WIDTH);
	Display(openRow, open);
	Display(awayText, open and away);
	if open then
		y = y + OPEN_HEIGHT + (away and AWAY_HEIGHT or 0) + (withLink and 4 or 0);
	end
	Display(linkRow, withLink);
	if withLink then
		linkRow:ClearAllPoints();
		linkRow:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD_X, -y);
		linkRow:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD_X, -y);
		y = y + LINK_HEIGHT;
	end
	panel:SetHeight(y + PAD_Y);
end

-- The panel's rows and place, for the run now (`open`: our run is open for players).
local shape;
local function PaintPanel(open, idle)
	if not open and not link then
		panel:Hide();
		return;
	end
	local away = open and idle >= AWAY_WARN;
	if open then
		openText:SetText(AZS_L["Looking..."]);
		awayText:SetText(away and string.format(AZS_L["Away? Closing in %d s."], AWAY_CLOSE - idle) or "");
	end
	if link then
		local label = link.direct and AZS_L["Direct"] or AZS_L["Relay"];
		linkName:SetText(link.name);
		linkPath:SetText(link.ms and string.format(AZS_L["%s %d ms"], label, link.ms) or label);
		if link.direct then
			linkPath:SetTextColor(0.35, 1, 0.35);
		else
			linkPath:SetTextColor(0.8, 0.8, 0.8);
		end
	end
	local now = (open and (away and "A" or "O") or "-") .. (link and "L" or "-");
	if now ~= shape then
		shape = now;
		Shape(open, away, link ~= nil);
	end
	-- over the group at the top left, away from the run bar's clock
	local party = PartyFrame();
	panel:ClearAllPoints();
	if party then
		panel:SetPoint("BOTTOMLEFT", party, "TOPLEFT", -AIR_X, 4 - AIR_Y);
	else
		panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50 - AIR_X, -14 + AIR_Y);
	end
	panel:Show();
end

local function Idle()
	return AZS_IdleTime and AZS_IdleTime() or 0;
end

local since = 0;
-- The panel's text, rows and anchor every PANEL_TICK seconds (its countdown shows whole seconds),
-- the open dot's pulse every frame. TUNE
local PANEL_TICK, panelWait = 0.2, 0;

-- Net.lua's link to the host (nil: none, or not a guest); painted at the next tick.
function AZS_GroupPanelLink(host)
	link = host;
	panelWait = 0;
end

frame:SetScript("OnUpdate", function(_, elapsed)
	local idle = Idle();
	if AZS_COOP_STATE.open and idle >= AWAY_CLOSE then
		Send("coop open 0");
		AZS_COOP_STATE.open = false;
		DEFAULT_CHAT_FRAME:AddMessage("|cffff8040" .. AZS_L["Your run is closed for players: you were away."] .. "|r");
		panelWait = 0;
	end
	local open = AZS_COOP_STATE.open;
	if open then
		dot:SetAlpha(idle >= AWAY_WARN and 1 or 0.45 + 0.55 * math.abs(math.sin(GetTime() * 2)));
	end
	panelWait = panelWait - elapsed;
	if panelWait <= 0 then
		panelWait = PANEL_TICK;
		PaintPanel(open, idle);
	end
	since = since + elapsed;
	-- quicker while the friends window shows
	local every = (AZSFriendsWindow and AZSFriendsWindow:IsShown()) and 2 or (AZS_FRIENDS.poll or POLL_SECONDS);
	if since >= every then
		since = 0;
		Send("friends");
	end
end);
