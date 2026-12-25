-- Gamepad play in a run. The client reads the pad (benilla-app's gamepad.rs): the left stick moves
-- the hero and the right stick turns the camera on their own; every button reaches the shared core
-- AZS_PAD (gamepad/pad_core.lua, loaded by the client before this addon), which this file tells
-- what the run's screens are and what a press does when no screen is up.
--
-- In a run: A jumps (the JUMP binding, as Space), B sits or swims down (SITORSTAND, as X), RT presses Shift's ability (the steed, or the dash in a mode that picks it), Y opens the hero and gear window, Back opens the run map, Start the Game Menu,
-- LB turns the hero to face the camera's way (the client does it: gamepad.rs; while spectating it
-- picks the friend to watch, as do Left/Right, with RB), a right stick click zooms in and RB zooms
-- out, Up opens the stored level-ups and Down the emote wheel. On the level-up and treasure cards the cards' own
-- keys answer: Left/Right choose, A picks, X skips, Y rerolls, RB banishes, B puts them away, and LT held
-- compares a treasure hand with what the hero wears, as Shift does, unless Key Bindings gives a button
-- another of the cards' actions (AZS_CARD1 and on). Every other window is walked with the d-pad and A,
-- and closed with B.

local PAD = AZS_PAD;
if not PAD then
	return;
end
local L = AZS_L;

-- ------------------------------------------------------------ The cards

-- The cards keep their own keyboard model (AzerothSurvivors.lua's OnKeyDown on AZSCardsFrame):
-- the pad presses its keys.
local CARD_KEYS = { LEFT = "LEFT", RIGHT = "RIGHT", A = "ENTER", B = "ESCAPE", X = "X", Y = "R", RB = "B" };

-- The cards' actions in Key Bindings and the key each presses. They are for the pad's buttons: the
-- client sends a hand's choice only for the card's own key, a click on it or a pad button
-- (hand_presses.rs), so another key bound here picks nothing, and neither does the d-pad.
local CARD_COMMANDS = {
	AZS_CARD1 = "1", AZS_CARD2 = "2", AZS_CARD3 = "3", AZS_CARD4 = "4",
	AZS_CARD_SKIP = "X", AZS_CARD_REROLL = "R", AZS_CARD_BANISH = "B", AZS_CARD_LATER = "ESCAPE",
};
BINDING_HEADER_AZSCARDS = L["Cards (controller)"];
for i = 1, 4 do
	_G["BINDING_NAME_AZS_CARD" .. i] = string.format(L["Pick Card %d"], i);
end
BINDING_NAME_AZS_CARD_SKIP = L["Skip Cards"];
BINDING_NAME_AZS_CARD_REROLL = L["Reroll Cards"];
BINDING_NAME_AZS_CARD_BANISH = L["Banish Card"];
BINDING_NAME_AZS_CARD_LATER = L["Put Cards Away"];
for command in pairs(CARD_COMMANDS) do
	PAD.screenCommands[command] = true;
end

-- The buttons Key Bindings may give a card action, and where an action goes when its stock button was
-- given another and the player put it on none.
local CARD_BUTTONS = { "X", "Y", "B", "A", "LB", "RB", "LT", "RT", "LS", "RS", "BACK", "START" };
local CARD_MOVES = { { "X", "LT" }, { "Y", "RT" }, { "RB", "LB" }, { "B", "BACK" } };

-- The key each button presses on the cards, and the button that presses each key.
local function CardButtons()
	local keys, buttons = {}, {};
	for _, button in ipairs(CARD_BUTTONS) do
		local key = CARD_COMMANDS[GetBindingAction("PAD" .. button) or ""];
		if key then
			keys[button] = key;
			buttons[key] = buttons[key] or button;
		end
	end
	for _, move in ipairs(CARD_MOVES) do
		local key = CARD_KEYS[move[1]];
		if keys[move[1]] and not buttons[key] and not keys[move[2]] then
			keys[move[2]], buttons[key] = key, move[2];
		end
	end
	for button, key in pairs(CARD_KEYS) do
		if not keys[button] then
			keys[button] = key;
			buttons[key] = buttons[key] or button;
		end
	end
	return keys, buttons;
end

-- The replace confirm's answer and a menu's Escape stay on A and B whatever those do on the cards.
local function CardsAsk()
	return AZSReplaceConfirm and AZSReplaceConfirm:IsVisible() or AZS.MenuOpen();
end

PAD.AddScreen({
	name = "cards",
	priority = 50,
	custom = true,
	visible = function()
		return AZSCardsFrame and AZSCardsFrame:IsVisible();
	end,
	press = function(button, down)
		local key;
		if CardsAsk() then
			key = CARD_KEYS[button];
		else
			key = CardButtons()[button];
		end
		-- LT held compares a treasure hand, unless Key Bindings gave LT a card action.
		if not key and button == "LT" and AZS_CARDS and AZS_CARDS.kind == "jewel" then
			AZS.padCompare = down and true or nil;
			return true;
		end
		if not key then
			return false;
		end
		if down then
			local h = AZSCardsFrame:GetScript("OnKeyDown");
			if h then
				h(AZSCardsFrame, key);
			end
		end
		return true;
	end,
	hints = function()
		if AZSReplaceConfirm and AZSReplaceConfirm:IsVisible() then
			return { { "A", L["Replace"] }, { "B", L["Keep"] } };
		end
		local keys, buttons = CardButtons();
		local out = {};
		local function hint(key, text)
			if buttons[key] then
				table.insert(out, { buttons[key], text });
			end
		end
		for i = 1, AZS_CARDS and AZS_CARDS.cards and table.getn(AZS_CARDS.cards) or 0 do
			hint(tostring(i), L["Pick"] .. " " .. i);
		end
		hint("LEFT", L["Choose"]);
		hint("ENTER", L["Pick"]);
		hint("X", L["Skip"]);
		hint("R", L["Reroll"]);
		if (AZS_CARDS and AZS_CARDS.bn or 0) > 0 then
			hint("B", L["Banish"]);
		end
		if AZS_CARDS and AZS_CARDS.kind == "jewel" then
			if not keys.LT then
				table.insert(out, { "LT", L["Compare"] });
			end
		else
			hint("ESCAPE", L["Later"]);
		end
		return out;
	end,
});

-- The cards' footer line (AzerothSurvivors.lua) while the pad is in use: the keyboard's keys mean
-- nothing there, and the hint bar under the screen shows the pad's buttons.
function AZS_PadCardKeys(jewel)
	if not PAD.active then
		return nil;
	end
	return " ";
end

-- ------------------------------------------------------------ The windows

-- A stock popup: B answers with its second button, as Escape does.
for i = 1, 4 do
	local name = "StaticPopup" .. i;
	PAD.AddFrameScreen(name, 200 + i, function()
		local no = _G[name .. "Button2"];
		if no and no:IsVisible() then
			no:Click();
		else
			local f = _G[name];
			if f then
				f:Hide();
			end
		end
	end, {
		first = function()
			return _G[name .. "Button1"];
		end,
	});
end

local function ClickIfShown(name)
	local b = _G[name];
	if b and b:IsVisible() then
		b:Click();
		return true;
	end
	return false;
end

PAD.AddFrameScreen("GameMenuFrame", 100, nil, {
	first = function()
		return GameMenuButtonContinue;
	end,
});
PAD.AddFrameScreen("InterfaceOptionsFrame", 110, function()
	if not ClickIfShown("InterfaceOptionsFrameCancel") then
		HideUIPanel(InterfaceOptionsFrame);
	end
end);
PAD.AddFrameScreen("VideoOptionsFrame", 110, function()
	if not ClickIfShown("VideoOptionsFrameCancel") then
		HideUIPanel(VideoOptionsFrame);
	end
end);
PAD.AddFrameScreen("AudioOptionsFrame", 110, function()
	if not ClickIfShown("AudioOptionsFrameCancel") then
		HideUIPanel(AudioOptionsFrame);
	end
end);
PAD.AddFrameScreen("KeyBindingFrame", 110, function()
	if not ClickIfShown("KeyBindingFrameCancelButton") then
		HideUIPanel(KeyBindingFrame);
	end
end);
-- The run's end and the downed screen: nothing to go back to, A on their buttons.
PAD.AddFrameScreen("AZSEndFrame", 60, function() end, {
	hints = function()
		return { { "A", PAD.T("Select") } };
	end,
});
PAD.AddFrameScreen("AZSRevivePanel", 55, function() end, {
	hints = function()
		return { { "A", PAD.T("Select") } };
	end,
});
for _, name in ipairs({ "AZSDeathLog", "AZSInspect", "AZSFriendsWindow", "AZSProvingGround",
	"AZSHubLooksFrame", "WorldMapFrame", "AZSEmoteWheel", "AZSAddonsWindow" }) do
	PAD.AddFrameScreen(name, 70);
end

-- ------------------------------------------------------------ The run

local function Spectating()
	return AZSSpectateBar and AZSSpectateBar:IsVisible();
end

local ACTIONS = {
	-- A is not here: with no screen up the core runs its JUMP binding (pad_core.lua's
	-- PAD.defaultCommands), so only RT presses Shift's ability.
	RT = function()
		if AZS_Dash then
			AZS_Dash();
		end
	end,
	LT = function()
		if AZS_SetKey then
			AZS_SetKey();
		end
	end,
	X = function()
		if AZS_TrinketKey then
			AZS_TrinketKey();
		end
	end,
	Y = function()
		if AZS_ToggleInspect then
			AZS_ToggleInspect();
		end
	end,
	-- Back opens and closes the run map (RunMap.lua), as M does; it is no pad screen, so the stick
	-- keeps moving the hero while it is open.
	BACK = function()
		if AZS_ToggleRunMap then
			AZS_ToggleRunMap();
		end
	end,
	START = function()
		if ToggleGameMenu then
			ToggleGameMenu();
		end
	end,
	-- LB's turn to the camera is the client's (gamepad.rs); here only the spectate pick.
	LB = function()
		if Spectating() and AZS_SpectatePrev then
			AZS_SpectatePrev();
		end
	end,
	RS = function()
		if CameraZoomIn then
			CameraZoomIn(2);
		end
	end,
	RB = function()
		if Spectating() and AZS_SpectateNext then
			AZS_SpectateNext();
		elseif CameraZoomOut then
			CameraZoomOut(2);
		end
	end,
	UP = function()
		if AZS_OpenLevels then
			AZS_OpenLevels();
		end
	end,
	DOWN = function()
		if AZS_ToggleEmoteWheel then
			AZS_ToggleEmoteWheel();
		end
	end,
	LEFT = function()
		if Spectating() and AZS_SpectatePrev then
			AZS_SpectatePrev();
		end
	end,
	RIGHT = function()
		if Spectating() and AZS_SpectateNext then
			AZS_SpectateNext();
		end
	end,
};
PAD.SetFallback(function(button, down, screen, physical)
	if not down then
		return;
	end
	-- Under a window only Start still acts (it closes it, as Escape does).
	if screen and button ~= "START" then
		return;
	end
	-- Up and Down open windows: only a real press of the d-pad does. A lean of the stick that the
	-- pad still read as a direction a frame after the level-up or treasure cards closed, or a held
	-- direction's repeat, must not pop the emote wheel or the stored level-ups.
	if (button == "UP" or button == "DOWN") and physical == false then
		return;
	end
	local act = ACTIONS[button];
	if act then
		act();
	end
end);

-- ------------------------------------------------------------ Vibration

-- A buzz on a level-up, a hard hit and the fall; the client drops it when vibration is off.
local rumble = CreateFrame("Frame");
rumble:RegisterEvent("UNIT_HEALTH");
rumble:RegisterEvent("PLAYER_DEAD");
rumble:RegisterEvent("PLAYER_LEVEL_UP");
local lastHealth, lastBuzz = nil, 0;
rumble:SetScript("OnEvent", function(self, event, unit)
	if not (PAD.active and AZS_PadRumble) then
		lastHealth = nil;
		return;
	end
	if event == "PLAYER_DEAD" then
		AZS_PadRumble(1, 0.5);
	elseif event == "PLAYER_LEVEL_UP" then
		AZS_PadRumble(0.35, 0.15);
	elseif unit == "player" then
		local hp, most = UnitHealth("player"), UnitHealthMax("player");
		if lastHealth and most and most > 0 then
			local lost = (lastHealth - hp) / most;
			local now = GetTime();
			if lost >= 0.06 and now - lastBuzz > 0.3 then
				lastBuzz = now;
				AZS_PadRumble(math.min(1, 0.25 + lost * 2), 0.12);
			end
		end
		lastHealth = hp;
	end
end);

-- ------------------------------------------------------------ The Game Menu's Controller button

local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, event, name)
	if name ~= "AzerothSurvivors" then
		return;
	end
	self:UnregisterEvent(event);
	if not (GameMenuFrame and GameMenuButtonLogout) then
		return;
	end
	-- Under Edit Interface (EditMode.lua, loaded before this file), else under Key Bindings.
	local above = AZSGameMenuEditButton or GameMenuButtonKeybindings or GameMenuButtonUIOptions;
	if not above then
		return;
	end
	local b = CreateFrame("Button", "AZSGameMenuPadButton", GameMenuFrame, "GameMenuButtonTemplate");
	b:SetText(PAD.T("Controller"));
	b:SetPoint("TOP", above, "BOTTOM", 0, -1);
	b:SetScript("OnClick", function()
		PlaySound("igMainMenuOption");
		HideUIPanel(GameMenuFrame);
		PAD.OpenOptions();
	end);
	GameMenuButtonLogout:ClearAllPoints();
	GameMenuButtonLogout:SetPoint("TOP", b, "BOTTOM", 0, -16);
	GameMenuFrame:SetHeight(GameMenuFrame:GetHeight() + b:GetHeight() + 1);
end);

SLASH_AZSPAD1 = "/controller";
SLASH_AZSPAD2 = "/pad";
SlashCmdList["AZSPAD"] = function()
	PAD.OpenOptions();
end;
