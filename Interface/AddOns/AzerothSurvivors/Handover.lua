-- The host handover's overlay and End Run for Everyone's vote window (docs/plans/PLAN-P2P.md 2.5.5,
-- 2.1).
--
-- AZSHANDOVER, from the hero's own server (server_handover.rs), "st=<state>;name=<new host>":
--   start   the host is gone and the next heir takes the run over: a card like the spectate bar's
--           at the bottom centre, a gear turning by "HOST GONE" and "Host gone - <name> is taking
--           over...". The client stays on its map, the game seen behind the card.
--   done    "<name> took over the run" for the run's regroup (3 s paused), then the card fades.
--   failed  no one could take the run over: the end line, until the hero menu comes.
-- AZSVOTE, from the run (game/endvote.rs), "st=<state>;name=;yes=;of=;secs=;wait=", `wait` the
-- heroes still to answer, comma-separated (shown under the count, so the party sees who is away),
-- `need` the yes count that ends the run (below `of` under majority rule, after votes went unanswered):
--   ask     the vote window: "<name> wants to end the run for everyone", Yes and No.
--   wait    this hero said yes (or asked): the window waits for the others.
--   no, yes the vote is over: the window closes (the end screen follows a yes).

local L = AZS_L;

-- The regroup's pause after a takeover (game/seats.rs REGROUP_SECONDS), the failed line's stay,
-- the fade, and the gear's turn in radians a second.
local REGROUP, FAILED_STAY, FADE, TURN = 3, 6, 0.5, 2.5;

-- ── The handover card ───────────────────────────────────────────────────────────────────────
--
-- A card like the spectate bar's (Spectate.lua): AzerothSurvivorsUI's tooltip border round a
-- near-black card at the bottom centre, a title in its gold with a small gear turning beside it,
-- the line under it and a grey note. The game goes on being seen behind it.

local AZERITE = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\";
local HAS_AZERITE = IsAddOnLoaded("AzerothSurvivorsUI");
local BACKDROP = HAS_AZERITE and {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = AZERITE .. "border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
local GOLD, GREY = { 229 / 255, 178 / 255, 38 / 255 }, { 0.5, 0.5, 0.5 };
local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

local overlay = CreateFrame("Frame", "AZSHandoverOverlay", UIParent);
overlay:SetWidth(460);
overlay:SetHeight(104);
overlay:SetFrameStrata("DIALOG");
overlay:EnableMouse(false);
overlay:SetBackdrop(BACKDROP);
overlay:SetBackdropColor(0.04, 0.04, 0.04, 0.9);
overlay:SetBackdropBorderColor(0.75, 0.75, 0.75, 1);
overlay:Hide();

-- The bottom centre, where the spectate bar stands; above it while a downed hero spectates.
local function Place()
	overlay:ClearAllPoints();
	local bar = _G.AZSSpectateBar;
	if bar and bar:IsShown() then
		overlay:SetPoint("BOTTOM", bar, "TOP", 0, 6);
	else
		overlay:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180);
	end
end

local title = overlay:CreateFontString(nil, "OVERLAY");
Font(title, 16, GameFontNormalLarge);
title:SetPoint("TOP", overlay, "TOP", 12, -20);
title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);

local gear = overlay:CreateTexture("AZSHandoverGear", "ARTWORK");
gear:SetWidth(24);
gear:SetHeight(24);
gear:SetPoint("RIGHT", title, "LEFT", -8, 0);
-- The gear icon made round, so it turns without its square frame.
if SetPortraitToTexture then
	SetPortraitToTexture("AZSHandoverGear", "Interface\\Icons\\INV_Misc_Gear_01");
else
	gear:SetTexture("Interface\\Icons\\INV_Misc_Gear_01");
end

local line = overlay:CreateFontString(nil, "OVERLAY");
Font(line, 13, GameFontHighlight);
line:SetPoint("TOP", overlay, "TOP", 0, -46);
line:SetWidth(420);
line:SetJustifyH("CENTER");
line:SetTextColor(0.95, 0.95, 0.95);

local note = overlay:CreateFontString(nil, "OVERLAY");
Font(note, 10, GameFontHighlightSmall);
note:SetPoint("TOP", line, "BOTTOM", 0, -4);
note:SetWidth(420);
note:SetJustifyH("CENTER");
note:SetTextColor(GREY[1], GREY[2], GREY[3]);

-- What the card does now: "turning" until the next line, else hold until `hideAt` and fade.
local turning, angle, hideAt = false, 0, nil;

local function Show(head, text, small, turn, stay)
	title:SetText(head);
	line:SetText(text);
	note:SetText(small or "");
	turning = turn;
	hideAt = stay and (GetTime() + stay) or nil;
	gear:SetAlpha(turn and 1 or 0.5);
	Place();
	overlay:SetAlpha(1);
	overlay:Show();
end

overlay:SetScript("OnUpdate", function(self, elapsed)
	if turning then
		angle = (angle + elapsed * TURN) % (2 * math.pi);
		if gear.SetRotation then
			-- Clockwise, as a gear seen turning.
			gear:SetRotation(-angle);
		end
	end
	if not hideAt then
		return;
	end
	local left = hideAt - GetTime();
	if left <= 0 then
		hideAt = nil;
		self:Hide();
	elseif left < FADE then
		self:SetAlpha(left / FADE);
	end
end);

-- ── The vote window ─────────────────────────────────────────────────────────────────────────

local vote = CreateFrame("Frame", "AZSEndVoteFrame", UIParent);
vote:SetWidth(340);
vote:SetHeight(146);
-- Below the warning lines in the screen's upper middle (UIErrorsFrame, then RaidWarningFrame under
-- it, where the run's banners and the handover's "took over" line show), never over them.
if RaidWarningFrame then
	vote:SetPoint("TOP", RaidWarningFrame, "BOTTOM", 0, -8);
else
	vote:SetPoint("TOP", UIParent, "TOP", 0, -260);
end
vote:SetFrameStrata("DIALOG");
vote:EnableMouse(true);
vote:SetBackdrop(BACKDROP);
vote:SetBackdropColor(0.04, 0.04, 0.04, 0.9);
vote:SetBackdropBorderColor(0.75, 0.75, 0.75, 1);
vote:Hide();

vote.text = vote:CreateFontString(nil, "OVERLAY");
Font(vote.text, 13, GameFontHighlight);
vote.text:SetTextColor(0.95, 0.95, 0.95);
vote.text:SetPoint("TOP", vote, "TOP", 0, -22);
vote.text:SetWidth(300);
vote.text:SetJustifyH("CENTER");

vote.note = vote:CreateFontString(nil, "OVERLAY");
Font(vote.note, 10, GameFontNormalSmall);
vote.note:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
vote.note:SetPoint("TOP", vote.text, "BOTTOM", 0, -6);
vote.note:SetWidth(300);
vote.note:SetJustifyH("CENTER");

local function Answer(word)
	PlaySound("igMainMenuOptionCheckBoxOn");
	vote.yes:Hide();
	vote.no:Hide();
	AZS.SendCommand("endvote " .. word);
end

local FL = ForeverLogin;
local skinButton = FL and FL.ThreeSliceButton;
local BUTTON_FONTS = { "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall" };
local function VoteButton(name, label, answer)
	local button = CreateFrame("Button", name, vote, not skinButton and "UIPanelButtonTemplate" or nil);
	button:SetSize(120, skinButton and 28 or 22);
	button:SetText(label);
	if skinButton then
		skinButton(button, "128-redbutton", BUTTON_FONTS);
	end
	button:SetScript("OnClick", function()
		Answer(answer);
	end);
	return button;
end

vote.yes = VoteButton("AZSEndVoteYes", L["Yes"], "yes");
vote.yes:SetPoint("BOTTOMLEFT", vote, "BOTTOMLEFT", 36, 18);

vote.no = VoteButton("AZSEndVoteNo", L["No"], "no");
vote.no:SetPoint("BOTTOMRIGHT", vote, "BOTTOMRIGHT", -36, 18);

-- The vote as the last line told it: its state, the counts and when it lapses.
local state = { st = nil, yes = 0, of = 0, untilAt = 0, wait = "", need = 0 };

local function Paint()
	local left = math.max(0, math.ceil(state.untilAt - GetTime()));
	local text;
	if state.st == "ask" then
		text = string.format(L["%d of %d agree. %d s left."], state.yes, state.of, left);
	else
		text = string.format(L["Waiting for the others: %d of %d agree. %d s left."], state.yes, state.of, left);
	end
	if state.need > 0 and state.need < state.of then
		text = text .. "\n" .. string.format(L["Majority rule: %d yes votes end the run."], state.need);
	end
	if state.wait ~= "" then
		text = text .. "\n" .. string.format(L["Not answered yet: %s"], state.wait);
	end
	vote.note:SetText(text);
end

vote:SetScript("OnUpdate", function(self, elapsed)
	self.t = (self.t or 0) + elapsed;
	if self.t < 0.25 then
		return;
	end
	self.t = 0;
	Paint();
end);

local function CloseVote()
	state.st = nil;
	vote:Hide();
end

AZS.On("AZSVOTE", function(msg)
	local f = AZS.ParseKV(msg);
	local st = f.st;
	if st ~= "ask" and st ~= "wait" then
		CloseVote();
		return;
	end
	local name = tostring(f.name or "");
	local fresh = state.st == nil;
	state.st = st;
	state.yes, state.of = tonumber(f.yes) or 0, tonumber(f.of) or 0;
	state.untilAt = GetTime() + (tonumber(f.secs) or 0);
	state.wait = string.gsub(tostring(f.wait or ""), ",", ", ");
	state.need = tonumber(f.need) or 0;
	if st == "wait" and name == UnitName("player") then
		vote.text:SetText(L["You asked the party to end the run for everyone."]);
	else
		vote.text:SetText(string.format(L["|cffffd100%s|r wants to end the run for everyone."], name));
	end
	if st == "ask" then
		vote.yes:Show();
		vote.no:Show();
	else
		vote.yes:Hide();
		vote.no:Hide();
	end
	Paint();
	vote:Show();
	if fresh then
		PlaySound("ReadyCheck");
	end
end);

-- ── The handover's lines ────────────────────────────────────────────────────────────────────

local choiceUntil, choiceAnswered, choiceHost = 0, false, false;

local function CloseChoice()
	StaticPopup_Hide("AZS_CONTINUE_AFTER_HANDOVER");
	choiceAnswered = false;
end

StaticPopupDialogs["AZS_CONTINUE_AFTER_HANDOVER"] = {
	text = L["The host left. Keep playing?"],
	button1 = L["Keep Playing"],
	button2 = L["Collect and Leave"],
	timeout = 0,
	whileDead = 1,
	OnAccept = function()
		choiceAnswered = true;
		AZS.SendCommand("continuevote stay");
	end,
	OnCancel = function(_, _, reason)
		if reason == "clicked" then
			choiceAnswered = true;
			if choiceHost then
				AZS.SendCommand("continuevote leave");
			else
				Logout();
			end
		end
	end,
	OnUpdate = function(self)
		local seconds = math.ceil(choiceUntil - GetTime());
		if seconds <= 0 then
			self:Hide();
		else
			_G[self:GetName() .. "Text"]:SetText(string.format(L["The host left. Keep playing? (%d s)"], seconds));
		end
	end,
};

AZS.On("AZSHANDOVER", function(msg)
	local f = AZS.ParseKV(msg);
	if f.st == "choose" then
		if not choiceAnswered then
			choiceUntil = GetTime() + (tonumber(f.secs) or 0);
			choiceHost = f.host == 1;
			if not StaticPopup_Visible("AZS_CONTINUE_AFTER_HANDOVER") then
				StaticPopup_Show("AZS_CONTINUE_AFTER_HANDOVER");
			end
		end
		return;
	end
	if f.st == "choice_done" then
		CloseChoice();
		return;
	end
	local name = tostring(f.name or "");
	-- A vote under the old host is gone with it.
	CloseVote();
	if f.st == "start" then
		CloseChoice();
		local text = name == "" and L["Host gone - the next player is taking over..."]
			or string.format(L["Host gone - %s is taking over..."], name);
		Show(L["HOST GONE"], text, L["Your hero, level and gear stay as they are."], true, nil);
	elseif f.st == "done" then
		Show(L["NEW HOST"], string.format(L["%s took over the run"], name),
			L["Everyone regroups for a moment, then the run goes on."], false, REGROUP + FADE);
	elseif f.st == "failed" then
		CloseChoice();
		Show(L["RUN OVER"], L["The host is gone, and no one could take the run over."], nil, false, FAILED_STAY);
	end
end);

-- A fresh world (the hero menu and back, a reload) never keeps the overlay or the window.
local reset = CreateFrame("Frame");
reset:RegisterEvent("PLAYER_ENTERING_WORLD");
reset:SetScript("OnEvent", function()
	hideAt = nil;
	overlay:Hide();
	CloseVote();
	CloseChoice();
end);
