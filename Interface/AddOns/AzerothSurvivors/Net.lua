-- Co-op's link paths in a run (docs/plans/PLAN-P2P.md §1.8, §1.9): each party and raid frame of a hero
-- this game has a link to gets a small line under its health, "Direct 23 ms" or "Relay 41 ms". A
-- host's game knows its link to every guest; a guest's game knows its own link to the host, which
-- shows in the group panel at the top left (Friends.lua) instead of under the host's frame.
--
-- Direct links are always on: this game tells its server so as the hero comes in ("AZSCMD net
-- direct 1"; there is no option for it any more). The server answers with the AZSACCT "net;"
-- line: its peers, each `name:D|R:ms` (ms `-` when none was measured), and the others' ranks,
-- each `name:paragon level:account level` (0 for none).
--
-- The same line gives a party frame its rank: the hero's paragon level (gold), or the account level
-- of one with no paragon (blue), in a small hexagon under the portrait, centred like its ring and
-- overlapping the health bar's plate. The hero's run level stays alone on top of the ring. A host's
-- link line sits small and centred above the health bar.

local L = AZS_L;
local Send = AZS.SendCommand;

-- How often the paths are asked while in a group, and the unit frames looked for again.
local ASK_EVERY = 3;
local FIND_EVERY = 3;

local net = { peers = {}, ranks = {} };
-- The unit frames with a path line of ours, and the line on each.
local frames = {};

local RANK_FONT = _G.AzeriteFont11Outline or GameFontNormalSmall;
local PARAGON_RGB, ACCOUNT_RGB = { 1, 0.83, 0.43 }, { 0.5, 0.75, 1 };
-- The rank's hexagon (the portrait frame's own art, darkened): its size and how far its middle
-- hangs below the health bar's lower edge, which puts its top over the plate's lower strip.
local MEDAL_ART = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\portrait_frame_hi";
local MEDAL_SIZE, MEDAL_DROP, MEDAL_SHADE = 28, 12, 0.62;
-- A party frame's link line is this much smaller than the stock small font, and rests this far above
-- the health bar.
local LINK_SHRINK, LINK_RISE = 2, 2;

-- oUF's party and raid buttons (they carry their style), found by their unit.
local function IsGroupFrame(f)
	local unit = f.unit;
	if type(unit) ~= "string" or not f.style then
		return false;
	end
	return string.find(unit, "^party%d") or string.find(unit, "^raid%d");
end

local function LineOf(f)
	local t = f.azsPath;
	if t then
		return t;
	end
	-- On a frame of its own over the unit frame's bars: the line is a region of the button, and the
	-- health bar, its plate and the cast overlay are child frames, which draw over it.
	local over = CreateFrame("Frame", nil, f);
	over:SetAllPoints(f);
	over:SetFrameLevel(f:GetFrameLevel() + 20);
	t = over:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	if f.Level and f.Health then
		-- A party frame: small, centred on the plate's top edge, over the bar.
		local face, size = t:GetFont();
		if face and size then
			t:SetFont(face, size - LINK_SHRINK, "OUTLINE");
		end
		t:SetPoint("BOTTOM", f.Health, "TOP", 0, LINK_RISE);
		t:SetJustifyH("CENTER");
	else
		if f.Health then
			t:SetPoint("TOPLEFT", f.Health, "BOTTOMLEFT", 2, -2);
		else
			t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 2);
		end
		t:SetJustifyH("LEFT");
	end
	t:Hide();
	f.azsPath = t;
	-- The rank: its number in a hexagon, centred under the health bar and over its plate's lower edge
	-- (the party frames have a level, the raid frames none and no rank).
	if f.Level then
		local medal = over:CreateTexture(nil, "ARTWORK");
		medal:SetTexture(MEDAL_ART);
		medal:SetWidth(MEDAL_SIZE);
		medal:SetHeight(MEDAL_SIZE);
		medal:SetVertexColor(MEDAL_SHADE, MEDAL_SHADE, MEDAL_SHADE + 0.04);
		medal:SetPoint("CENTER", f.Health or f, "BOTTOM", 0, -MEDAL_DROP);
		local number = over:CreateFontString(nil, "OVERLAY");
		number:SetFontObject(RANK_FONT);
		number:SetPoint("CENTER", medal, "CENTER", 0, 0);
		medal:Hide();
		number:Hide();
		f.azsRank = { medal = medal, number = number };
	end
	return t;
end

-- The rank of a party frame: the paragon level if its hero has one, else the account level.
local function PaintRank(f)
	local badge = f.azsRank;
	if not badge then
		return;
	end
	local name = f:IsVisible() and f.unit and UnitName(f.unit);
	-- shortcut: heroes are told apart by name, as the link lines are, so two heroes sharing a
	-- name get the same rank; upgrade when the `net` line names its members by guid.
	local rank = name and net.ranks[string.lower(name)];
	local level, rgb = 0, nil;
	if rank and rank.paragon > 0 then
		level, rgb = rank.paragon, PARAGON_RGB;
	elseif rank and rank.account > 0 then
		level, rgb = rank.account, ACCOUNT_RGB;
	end
	if rgb then
		badge.number:SetText(tostring(level));
		badge.number:SetTextColor(rgb[1], rgb[2], rgb[3]);
		badge.medal:Show();
		badge.number:Show();
	else
		badge.medal:Hide();
		badge.number:Hide();
	end
end

local function Find()
	local f = EnumerateFrames();
	while f do
		if not frames[f] and IsGroupFrame(f) then
			frames[f] = LineOf(f);
			f:HookScript("OnMouseUp", AZS.OnGroupFrameMouseUp);
		end
		f = EnumerateFrames(f);
	end
end

local function Paint()
	-- The Network panel's "Show Connection in Group Frames" (Settings.lua), on by default.
	local shown = not AZS_Setting or AZS_Setting("linkInfo");
	-- A guest has the one link, to the host (shortcut: the first peer, a guest has no other).
	local guest = AZS_COOP_STATE and AZS_COOP_STATE.side == "guest";
	if AZS_GroupPanelLink then
		AZS_GroupPanelLink(shown and guest and select(2, next(net.peers)) or nil);
	end
	for f, t in pairs(frames) do
		PaintRank(f);
		local name = shown and not guest and f:IsVisible() and f.unit and UnitName(f.unit);
		local p = name and net.peers[string.lower(name)];
		if p then
			local label = p.direct and L["Direct"] or L["Relay"];
			if p.ms then
				t:SetText(string.format(L["%s %d ms"], label, p.ms));
			else
				t:SetText(label);
			end
			if p.direct then
				t:SetTextColor(0.35, 1, 0.35);
			else
				t:SetTextColor(0.8, 0.8, 0.8);
			end
			t:Show();
		else
			t:Hide();
		end
	end
end

-- The box changed: paint the lines in or out at once.
function AZS_ApplyLinkInfo()
	Paint();
end

local function OnNet(msg)
	net.peers = {};
	local peers = string.match(msg, ";peers=([^;]*)") or "";
	for name, path, ms in string.gmatch(peers, "([^,:]+):([DR]):([^,]*)") do
		net.peers[string.lower(name)] = { name = name, direct = path == "D", ms = tonumber(ms) };
	end
	net.ranks = {};
	local ranks = string.match(msg, ";ranks=([^;]*)") or "";
	for name, paragon, account in string.gmatch(ranks, "([^,:]+):(%d+):(%d+)") do
		net.ranks[string.lower(name)] = { paragon = tonumber(paragon), account = tonumber(account) };
	end
	Paint();
end

AZS.OnAcct("net", OnNet);

local frame = CreateFrame("Frame", "AZSNetFrame");
frame:RegisterEvent("PLAYER_ENTERING_WORLD");
frame:RegisterEvent("PARTY_MEMBERS_CHANGED");
frame:RegisterEvent("RAID_ROSTER_UPDATE");
frame:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		-- Direct links first, so the server answers with the line as it now stands.
		Send("net direct 1");
		Find();
		return;
	end
	Find();
	Paint();
end);

local since, sinceFind = 0, 0;
frame:SetScript("OnUpdate", function(_, elapsed)
	since = since + elapsed;
	sinceFind = sinceFind + elapsed;
	local grouped = GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0;
	if since >= ASK_EVERY then
		since = 0;
		if grouped then
			Send("net");
		elseif next(net.peers) or next(net.ranks) then
			net.peers = {};
			net.ranks = {};
			Paint();
		end
	end
	-- Every frame is walked: on a phone 30 to 40 ms of one frame each time, so only in a group, the
	-- one place party and raid frames are.
	if sinceFind >= FIND_EVERY then
		sinceFind = 0;
		if grouped then
			Find();
			Paint();
		end
	end
end);
