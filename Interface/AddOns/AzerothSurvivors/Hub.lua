-- A social hub's run-interface pieces (survivors-server game/hubnpcs.rs, game/hublooks.rs):
--
-- * The wardrobe window. The Wardrobe Keeper's menu sends AZSHUBUI "looks"; the window opens
--   and asks the hero's own server with "AZSCMD hublooks", which answers AZSLOOKS lines:
--   `begin~class~gold`, per row `r~row~label` (a gear slot by number, or wings, horns, tabard,
--   enchant, trail), per owned look `o~row~command~icon~price~on~name`, then `end`. A click
--   sends the option's command ("AZSCMD gear look <class> <slot> <look>", "AZSCMD wings wear
--   <key>", ...): the server keeps the ownership and price rules, everyone in the hub sees the
--   new look at once, and the list comes again. An icon "#<item>" is that item's own icon.
-- * The training dummies' damage meter: AZSHUBDPS `dps=;total=;secs=` each second while the hero
--   strikes the Combat Trainer's dummies, `off=1` once they stopped.

local L = AZS_L;

local WIDTH, HEIGHT = 560, 470;
local ROW_W, ROW_H = 150, 22;
local ICON, GAP, PER_ROW = 36, 6, 9;
local TITLE = { 1, 0.92, 0.54 };
local OFFWHITE = { 0.77, 0.77, 0.77 };
local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t";

local looks = { class = 0, gold = 0, rows = {}, options = {} };
local incoming;
local chosen;

local frame = CreateFrame("Frame", "AZSHubLooksFrame", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(HEIGHT);
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
frame:SetFrameStrata("DIALOG");
frame:SetBackdrop({
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
	edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, tile = true, tileSize = 32,
	insets = { left = 11, right = 12, top = 12, bottom = 11 },
});
frame:EnableMouse(true);
frame:SetMovable(true);
frame:RegisterForDrag("LeftButton");
frame:SetScript("OnDragStart", frame.StartMoving);
frame:SetScript("OnDragStop", frame.StopMovingOrSizing);
frame:Hide();
if UISpecialFrames then
	table.insert(UISpecialFrames, "AZSHubLooksFrame");
end

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
title:SetPoint("TOP", frame, "TOP", 0, -18);
title:SetText(L["Wardrobe"]);

local gold = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
gold:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -22);

local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton");
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6);

local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 22);
hint:SetWidth(WIDTH - 200);
hint:SetJustifyH("LEFT");
hint:SetText(L["Only the looks you own are listed. Everyone in the hub sees the change at once."]);

local rowButtons, iconButtons = {}, {};

local Send = AZS.SendCommand;

local Paint;

local function RowButton(i)
	if rowButtons[i] then
		return rowButtons[i];
	end
	local b = CreateFrame("Button", nil, frame);
	b:SetWidth(ROW_W);
	b:SetHeight(ROW_H);
	b:SetPoint("TOPLEFT", frame, "TOPLEFT", 20, -48 - (i - 1) * (ROW_H + 2));
	b.ground = b:CreateTexture(nil, "BACKGROUND");
	b.ground:SetTexture("Interface\\Buttons\\WHITE8X8");
	b.ground:SetAllPoints(b);
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
	b.text:SetPoint("LEFT", b, "LEFT", 6, 0);
	b:SetScript("OnClick", function(self)
		chosen = self.row;
		Paint();
	end);
	rowButtons[i] = b;
	return b;
end

local function IconButton(i)
	if iconButtons[i] then
		return iconButtons[i];
	end
	local b = CreateFrame("Button", nil, frame);
	b:SetWidth(ICON);
	b:SetHeight(ICON);
	local col, line = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW);
	b:SetPoint("TOPLEFT", frame, "TOPLEFT", 20 + ROW_W + 14 + col * (ICON + GAP), -48 - line * (ICON + GAP));
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetAllPoints(b);
	b.on = b:CreateTexture(nil, "OVERLAY");
	b.on:SetTexture("Interface\\Buttons\\CheckButtonHilight");
	b.on:SetBlendMode("ADD");
	b.on:SetAllPoints(b);
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD");
	b:SetScript("OnClick", function(self)
		if self.option then
			Send(self.option.command);
		end
	end);
	b:SetScript("OnEnter", function(self)
		local o = self.option;
		if not o then
			return;
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip:AddLine(o.name, 1, 1, 1);
		if o.on then
			GameTooltip:AddLine(L["Worn now"], 0.1, 1, 0.1);
		elseif o.price > 0 then
			GameTooltip:AddLine(string.format(L["Costs %d gold"], o.price) .. " " .. GOLD_ICON, 1, 0.82, 0);
		else
			GameTooltip:AddLine(L["Free"], 0.8, 0.8, 0.8);
		end
		GameTooltip:Show();
	end);
	b:SetScript("OnLeave", function()
		GameTooltip:Hide();
	end);
	iconButtons[i] = b;
	return b;
end

local function IconOf(o)
	local icon = o.icon or "";
	local item = tonumber(string.match(icon, "^#(%d+)$") or "");
	if item then
		return (GetItemIcon and GetItemIcon(item)) or "Interface\\Icons\\INV_Misc_QuestionMark";
	end
	if icon == "" then
		return "Interface\\Icons\\INV_Misc_QuestionMark";
	end
	return "Interface\\Icons\\" .. icon;
end

Paint = function()
	gold:SetText((looks.gold or 0) .. " " .. GOLD_ICON);
	if not chosen and looks.rows[1] then
		chosen = looks.rows[1].row;
	end
	for i, b in ipairs(rowButtons) do
		b:Hide();
	end
	for i, r in ipairs(looks.rows) do
		local b = RowButton(i);
		b.row = r.row;
		b.text:SetText(r.label);
		local on = r.row == chosen;
		local c = on and TITLE or OFFWHITE;
		b.text:SetTextColor(c[1], c[2], c[3]);
		local shade = on and 0.3 or 0.08;
		b.ground:SetVertexColor(shade, shade, shade);
		b.ground:SetAlpha(0.8);
		b:Show();
	end
	for _, b in ipairs(iconButtons) do
		b:Hide();
		b.option = nil;
	end
	local n = 0;
	for _, o in ipairs(looks.options) do
		if o.row == chosen then
			n = n + 1;
			local b = IconButton(n);
			b.option = o;
			b.icon:SetTexture(IconOf(o));
			if o.on then
				b.on:Show();
			else
				b.on:Hide();
			end
			b:Show();
		end
	end
end

local reset = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate");
reset:SetWidth(160);
reset:SetHeight(22);
reset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 18);
reset:SetText(L["Reset to worn gear"]);
reset:SetScript("OnClick", function()
	-- Every gear slot showing another look goes back to its worn piece (free).
	for _, o in ipairs(looks.options) do
		if tonumber(o.row) and not o.on and string.match(o.command, " worn$") then
			Send(o.command);
		end
	end
end);

function AZS_OpenHubLooks()
	frame:Show();
	Send("hublooks");
end

AZS.On("AZSHUBUI", function(msg)
	if msg == "looks" then
		AZS_OpenHubLooks();
	end
end);

AZS.On("AZSHUBDPS", function(msg)
	AZS_ShowHubDps(AZS_Fields(msg));
end);

AZS.On("AZSLOOKS", function(msg)
	if not msg then
		return;
	end
	local kind = string.sub(msg, 1, 2);
	if kind == "be" then
		local class, g = string.match(msg, "^begin~(%d+)~(%d+)");
		incoming = { class = tonumber(class) or 0, gold = tonumber(g) or 0, rows = {}, options = {} };
	elseif not incoming then
		return;
	elseif kind == "r~" then
		local row, label = string.match(msg, "^r~([^~]*)~(.*)$");
		if row then
			table.insert(incoming.rows, { row = row, label = label });
		end
	elseif kind == "o~" then
		local row, command, icon, price, on, name = string.match(msg, "^o~([^~]*)~([^~]*)~([^~]*)~(%d+)~(%d)~(.*)$");
		if row then
			table.insert(incoming.options, {
				row = row, command = command, icon = icon, price = tonumber(price) or 0, on = on == "1", name = name,
			});
		end
	elseif msg == "end" then
		looks = incoming;
		incoming = nil;
		if frame:IsShown() then
			Paint();
		end
	end
end);

-- The damage meter on the training dummies: a line under the top of the screen.
local dps = CreateFrame("Frame", "AZSHubDpsFrame", UIParent);
dps:SetWidth(320);
dps:SetHeight(40);
dps:SetPoint("TOP", UIParent, "TOP", 0, -150);
dps:Hide();
local dpsText = dps:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
dpsText:SetPoint("TOP", dps, "TOP", 0, 0);
local dpsSub = dps:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
dpsSub:SetPoint("TOP", dpsText, "BOTTOM", 0, -2);

function AZS_ShowHubDps(f)
	if not f or f.off == 1 then
		dps:Hide();
		return;
	end
	dpsText:SetText(string.format((L["%d damage per second"]:gsub("%%d", "%%s")), AZS.CombatAmount(f.dps or 0)));
	dpsSub:SetText(AZS.CombatAmount(f.total or 0) .. "  ·  " .. AZS.Clock(f.secs or 0));
	dps:Show();
end

-- Asks to be let into this hero's password hub (the hub list's password dialog has an Ask button).
-- The server tells the game of each ask waiting for the host's answer, on its own and again every
-- ten seconds until it is answered: the AZSACCT line "hubs;ask=<account>;name=<name>". A question
-- pops with the name. Let in lets that hero join without the password, once ("AZSCMD hubs answer
-- <account> yes"); Not now turns them down for ten minutes ("... no"). An ask this game heard of
-- pops once: it is held for the five minutes the Worker keeps it, and a few seconds after an
-- answer (a heartbeat already on its way may still name it).
local ASK_HOLD, ANSWER_HOLD = 330, 15;
local asks, held, askNames = {}, {}, {};

local ShowNextAsk;

local function AnswerAsk(account, yes)
	Send("hubs answer " .. account .. (yes and " yes" or " no"));
	held[account] = GetTime() + ANSWER_HOLD;
	if yes then
		DEFAULT_CHAT_FRAME:AddMessage(string.format(L["|cffffd100%s|r may join your hub now."], askNames[account] or "?"));
	end
end

StaticPopupDialogs["AZS_HUB_ASK"] = {
	text = L["%s asks to join your hub."],
	button1 = L["Let in"],
	button2 = L["Not now"],
	OnAccept = function(self)
		AnswerAsk(self.data, true);
		ShowNextAsk();
	end,
	OnCancel = function(self, _, reason)
		if reason == "clicked" then
			AnswerAsk(self.data, false);
		end
		ShowNextAsk();
	end,
	timeout = 60,
	whileDead = 1,
	hideOnEscape = 1,
	showAlert = 1,
};

ShowNextAsk = function()
	if StaticPopup_Visible("AZS_HUB_ASK") or not asks[1] then
		return;
	end
	local account = table.remove(asks, 1);
	PlaySound("ReadyCheck");
	StaticPopup_Show("AZS_HUB_ASK", askNames[account] or "?", nil, account);
end

AZS.OnAcct("hubs", function(msg)
	local account = string.match(msg or "", ";ask=([^;]*)");
	if not account or account == "" then
		return;
	end
	local now = GetTime();
	if held[account] and held[account] > now then
		return;
	end
	held[account] = now + ASK_HOLD;
	askNames[account] = string.match(msg, ";name=([^;]*)");
	table.insert(asks, account);
	ShowNextAsk();
end);
