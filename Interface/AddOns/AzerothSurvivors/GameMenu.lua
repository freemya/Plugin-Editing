-- The Game Menu (Escape) during a run: no "Logout" and "Exit Game", one "Leave Run" that goes back
-- to the hero menu (the logout's way there). The game is quit from the hero menu.
-- Above it "End Run" ends the run where it stands, as a loss with its end screen: the run is
-- recorded (account experience, achievements, boards) and the screen's buttons lead on. The server
-- offers it (AZSRUN quit=1) solo and to a co-op run's host, never in a hub or the Proving Grounds.
-- In co-op the host's End Run ends only its own part: the run goes to the next heir and the others
-- play on (docs/plans/PLAN-P2P.md 2.1). "End Run for Everyone" asks the party (Handover.lua's window,
-- game/endvote.rs), and only everyone's yes ends the run; every hero of a co-op run under way has
-- it.

StaticPopupDialogs["AZS_END_RUN"] = {
	text = AZS_L["End the run here? It counts as a loss, and everything it earned is kept: gold, gear, account experience and achievements."],
	button1 = AZS_L["End Run"],
	button2 = AZS_L["Cancel"],
	OnAccept = function()
		SendAddonMessage("AZSCMD", "giveup", "PARTY");
		HideUIPanel(GameMenuFrame);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

StaticPopupDialogs["AZS_END_OWN_RUN"] = {
	text = AZS_L["End your run here? It counts as a loss for you, and everything it earned is kept. Your friends play on if one of them can take the run over."],
	button1 = AZS_L["End Run"],
	button2 = AZS_L["Cancel"],
	OnAccept = function()
		SendAddonMessage("AZSCMD", "giveup", "PARTY");
		HideUIPanel(GameMenuFrame);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

StaticPopupDialogs["AZS_END_RUN_ALL"] = {
	text = AZS_L["Ask the party to end the run for everyone? It ends only if everyone agrees, and counts as a loss for all."],
	button1 = AZS_L["Ask the Party"],
	button2 = AZS_L["Cancel"],
	OnAccept = function()
		SendAddonMessage("AZSCMD", "endvote ask", "PARTY");
		HideUIPanel(GameMenuFrame);
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
};

local endRun, endAll;

-- In a co-op run: the heroes are in a group.
local function InCoop()
	return (GetNumPartyMembers() or 0) > 0 or (GetNumRaidMembers() or 0) > 0;
end

-- End Run for Everyone: a co-op run under way, not a hub or the Proving Grounds.
local function MayAskAll()
	local ph = AZS_RUN and AZS_RUN.ph;
	local underWay = ph == "playing" or ph == "choosing" or ph == "paused";
	local hub = AZS_ZONE and tonumber(AZS_ZONE.hub) == 1;
	local proving = AZS_PG and AZS_PG.active;
	return InCoop() and underWay and not hub and not proving;
end

local function Layout()
	local leave, quit, continue = GameMenuButtonLogout, GameMenuButtonQuit, GameMenuButtonContinue;
	if not (leave and quit and continue and GameMenuFrame) then
		return;
	end
	leave:SetText(AZS_L["Leave Run"]);
	if quit:IsShown() then
		quit:Hide();
		-- The client's menu stands "Return to Game" under "Exit Game"; it moves up a button.
		continue:ClearAllPoints();
		continue:SetPoint("TOP", leave, "BOTTOM", 0, -20);
		GameMenuFrame:SetHeight(GameMenuFrame:GetHeight() - quit:GetHeight());
	end
	if not endRun then
		endRun = CreateFrame("Button", "AZSGameMenuEndRunButton", GameMenuFrame, "GameMenuButtonTemplate");
		endRun:SetScript("OnClick", function()
			-- The menu stays open (a solo run stays paused) until the answer.
			PlaySound("igMainMenuOption");
			StaticPopup_Show(InCoop() and "AZS_END_OWN_RUN" or "AZS_END_RUN");
		end);
	end
	if not endAll then
		endAll = CreateFrame("Button", "AZSGameMenuEndAllButton", GameMenuFrame, "GameMenuButtonTemplate");
		endAll:SetScript("OnClick", function()
			PlaySound("igMainMenuOption");
			StaticPopup_Show("AZS_END_RUN_ALL");
		end);
	end
	endRun:SetText(AZS_L["End Run"]);
	endAll:SetText(AZS_L["End Run for Everyone"]);
	-- Under Edit Interface (EditMode.lua), else under Key Bindings (Settings.lua's trimmed menu).
	-- The Controller button (Controller.lua) sits under Edit Interface, AddOns (AddonList.lua) under it.
	local above = AZSGameMenuAddonsButton or AZSGameMenuPadButton or AZSGameMenuEditButton or GameMenuButtonKeybindings
		or GameMenuButtonUIOptions;
	leave:ClearAllPoints();
	local last, gap = above, -16;
	if AZS_RUN and tonumber(AZS_RUN.quit) == 1 then
		endRun:ClearAllPoints();
		endRun:SetPoint("TOP", last, "BOTTOM", 0, gap);
		endRun:Show();
		last, gap = endRun, -1;
	else
		endRun:Hide();
	end
	local all = MayAskAll();
	if all then
		endAll:ClearAllPoints();
		endAll:SetPoint("TOP", last, "BOTTOM", 0, gap);
		endAll:Show();
		last, gap = endAll, -1;
	else
		endAll:Hide();
	end
	-- The menu's height follows its buttons (Settings.lua's OnShow, which runs after this one).
	leave:SetPoint("TOP", last, "BOTTOM", 0, gap);
end

if GameMenuFrame then
	GameMenuFrame:HookScript("OnShow", Layout);
	-- The menu's slate (ForeverLoginGameMenu.lua's G.DialogFrame) a little see-through and darker, so the world shows faintly behind it.
	-- Found by what it is: a BACKGROUND texture pinned 5 to 7 units inside the menu's corners (the frame's own pieces sit at its edge).
	local SLATE_ALPHA, SLATE_SHADE = 0.9, 0.6;
	for _, region in ipairs({ GameMenuFrame:GetRegions() }) do
		if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "BACKGROUND" then
			local _, _, _, x = region:GetPoint(1);
			if x and x >= 5 and x <= 7 then
				region:SetVertexColor(SLATE_SHADE, SLATE_SHADE, SLATE_SHADE);
				region:SetAlpha(SLATE_ALPHA);
			end
		end
	end
end
