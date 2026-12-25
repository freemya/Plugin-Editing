-- The settings windows, cut down to what Azeroth Survivors lets a player change: the Game Menu
-- without Macros, the Interface window with the run's own panel and the few stock
-- panels that still mean something, and Video and Sound without the rows benilla ignores or this
-- addon overrides. The stock panels stay; what goes is hidden and taken out of their Okay/Defaults.

-- ─── Our own settings ────────────────────────────────────────────────────────────────────────────

local DEFAULTS = {
	hud = true,
	spellbar = true,
	banners = true,
	meter = true,
	tracker = true,
	runstats = false,
	storeLevels = false,
	autoSkipJewels = false,
	-- Turns Auto-Skip Jewelry Upgrades off at the start of every new run (AZSZONE below).
	autoSkipJewelsOffEachRun = false,
	healthClassColor = false,
	chestSound = true,
	pingSound = true,
	-- The client's own plate and blood CVars the boxes below stand for are kept per character and
	-- per account and loaded only inside a world, which the hero menu cannot see: each has a
	-- setting of its own that follows it (CVAR_BOXES `follow`, FollowIn and FollowOut).
	nameplatesEnemies = false,
	nameplatesFriends = false,
	blood = true,
	-- The Network panel's (Net.lua, Friends.lua, Voice.lua).
	linkInfo = true,
	allowJoins = true,
	voiceAutoJoin = false,
	-- No box: whether a tap of Shift dashes (Dash.lua). The hero menu's Key Bindings window shows it
	-- as the dash's first key and changes it (SurvivorsOptions.lua), as /azsdash shift does here.
	dashShift = true,
};

-- On a touch screen (a phone or tablet, AZS_TouchInfo) the defaults that leave the small screen's
-- right edge to the tracker, the minimap and the thumb's buttons; a box ticked either way wins.
local TOUCH_DEFAULTS = {
	meter = false,
};

-- Each box lives in a CVar of its own, "azsSetting" and the key with a capital (azsSettingHud,
-- azsSettingStoreLevels), so the hero menu's Interface and Network windows (SurvivorsOptions.lua; the
-- glue VM cannot read this addon's SavedVariables) show and change the very same boxes. That file
-- keeps a twin of DEFAULTS and TOUCH_DEFAULTS; tools/tests/hero-options.py keeps the two equal.
-- "1" and "0" are the player's choice and "" is untouched: the default (the touch screen's, on one)
-- stands, so a default changed later reaches everyone who never ticked the box.
local function SettingCVar(key)
	return "azsSetting" .. string.upper(string.sub(key, 1, 1)) .. string.sub(key, 2);
end
for key in pairs(DEFAULTS) do
	if RegisterCVar then
		pcall(RegisterCVar, SettingCVar(key), "");
	end
end

local function Setting(key)
	if DEFAULTS[key] == nil then
		-- Not one of the boxes: something this addon keeps for itself (the places, the meter's tab).
		return AZS_SETTINGS and AZS_SETTINGS[key];
	end
	local v = GetCVar(SettingCVar(key));
	if v == "1" then
		return true;
	elseif v == "0" then
		return false;
	end
	if TOUCH_DEFAULTS[key] ~= nil and AZS_TouchInfo and (AZS_TouchInfo()) then
		return TOUCH_DEFAULTS[key];
	end
	return DEFAULTS[key];
end
AZS_Setting = Setting;

-- A box's choice: true or false, nil puts it back to untouched. The one writer, so the CVar is what
-- every reader sees (the Interface page below, the API's Hud and level-up calls).
local function SetSetting(key, value)
	if DEFAULTS[key] == nil then
		AZS_SETTINGS = AZS_SETTINGS or {};
		AZS_SETTINGS[key] = value;
		return;
	end
	SetCVar(SettingCVar(key), value == nil and "" or (value and "1" or "0"));
end
AZS_SetSetting = SetSetting;

-- Alpha, not Hide: the run bar's OnUpdate drives the HUD and the end screen.
local function ApplySettings()
	AZSHudFrame:SetAlpha(Setting("hud") and 1 or 0);
	AZSSpellBar:SetAlpha(Setting("spellbar") and 1 or 0);
	-- The HUD's own scale row is gone (the Video window's UI Scale sizes the whole interface); a
	-- saved value from before stays ignored.
	local scale = 1.0;
	AZSHudFrame:SetScale(scale);
	AZSSpellBar:SetScale(scale);
	AZSCardsFrame:SetScale(scale);
	AZSEndFrame:SetScale(scale);
	AZS_ApplyPlaces();
	if AZS_ApplyRunStatsSettings then
		AZS_ApplyRunStatsSettings();
	end
	AZS_ApplyUpgradeSettings();
	if AZS_ApplyTrackerSettings then
		AZS_ApplyTrackerSettings();
	end
	-- The player frame's health bar (AzerothSurvivorsUI, Units/Player.lua) reads the setting itself.
	if AZS_ApplyPlayerHealthColor then
		AZS_ApplyPlayerHealthColor();
	end
	-- The Network panel's rows (Net.lua, Voice.lua; Friends.lua reads its own at each ask).
	if AZS_ApplyLinkInfo then
		AZS_ApplyLinkInfo();
	end
	if AZS_ApplyVoiceAutoJoin then
		AZS_ApplyVoiceAutoJoin();
	end
end

function AZS_ApplyStoreLevels()
	AZS_SendCommand(Setting("storeLevels") and "store on" or "store off");
end

-- Send the saved upgrade settings when changed and on every world entry.
function AZS_ApplyUpgradeSettings()
	AZS_SendCommand(Setting("autoSkipJewels") and "autoskipjewels on" or "autoskipjewels off");
	AZS_ApplyStoreLevels();
end

-- Turn Auto-Skip Off Each Run: the first AZSZONE of a run the player has not seen yet unticks
-- Auto-Skip Jewelry Upgrades, if they turned it on during the last one. The run seen last
-- is kept in the SavedVariables, so a /reload or a rejoin in the same run leaves their choice.
function AZS_AutoSkipJewelsForRun(run)
	if not run or run == "" or not Setting("autoSkipJewelsOffEachRun") then
		return;
	end
	AZS_SETTINGS = AZS_SETTINGS or {};
	if AZS_SETTINGS.autoSkipJewelsRun == run then
		return;
	end
	AZS_SETTINGS.autoSkipJewelsRun = run;
	if Setting("autoSkipJewels") then
		SetSetting("autoSkipJewels", false);
		AZS_ApplyUpgradeSettings();
	end
end
AZS.On("AZSZONE", function(msg)
	AZS_AutoSkipJewelsForRun(AZS_Fields(msg).run);
end);

-- ─── Hiding stock rows ───────────────────────────────────────────────────────────────────────────

local function noop() end

-- A sibling anchored to the hidden row takes the row's own anchor, so a column closes up.
local function Collapse(frame)
	local parent = frame:GetParent();
	if not parent or frame:GetNumPoints() == 0 then
		return;
	end
	local point, rel, relPoint, x, y = frame:GetPoint(1);
	local children = { parent:GetChildren() };
	for i = 1, table.getn(children) do
		local child = children[i];
		if child ~= frame and child:GetNumPoints() == 1 then
			local p, r, rp = child:GetPoint(1);
			if r == frame and p == "TOPLEFT" and rp == "BOTTOMLEFT" and point == "TOPLEFT" then
				child:ClearAllPoints();
				child:SetPoint(point, rel, relPoint, x, y);
			end
		end
	end
end

-- Out of the panel's controls, so Okay and Defaults leave its CVar alone. A nested row (the Names
-- panel's sub-lists) registers with its grandparent.
local function Unregister(frame)
	local owner = frame:GetParent();
	while owner do
		local controls = owner.controls;
		if controls then
			for i = table.getn(controls), 1, -1 do
				if controls[i] == frame then
					table.remove(controls, i);
				end
			end
		end
		owner = owner:GetParent();
	end
end

local function Remove(name)
	local frame = _G[name];
	if not frame then
		return;
	end
	Collapse(frame);
	Unregister(frame);
	frame:Hide();
	frame.Show = noop;
end

-- ─── Game Menu ───────────────────────────────────────────────────────────────────────────────────

local function TrimGameMenu()
	Remove("GameMenuButtonMacros");
	Remove("GameMenuButtonRatings");
	-- Help (the stock GM ticket window) has no one to answer it. The button under it takes its
	-- place at the top, whatever anchor point the stock layout uses.
	local help = GameMenuButtonHelp;
	if help and help:GetNumPoints() > 0 then
		local point, rel, relPoint, x, y = help:GetPoint(1);
		local children = { GameMenuFrame:GetChildren() };
		for i = 1, table.getn(children) do
			local child = children[i];
			if child ~= help and child:GetNumPoints() > 0 then
				local _, r = child:GetPoint(1);
				if r == help then
					child:ClearAllPoints();
					child:SetPoint(point, rel, relPoint, x, y);
				end
			end
		end
	end
	Remove("GameMenuButtonHelp");
	GameMenuButtonLogout:ClearAllPoints();
	GameMenuButtonLogout:SetPoint("TOP", GameMenuButtonKeybindings, "BOTTOM", 0, -16);
	-- Logout's own OnShow re-anchors under Ratings only while Ratings shows, which it never does.
	GameMenuFrame:HookScript("OnShow", function(self)
		self:SetHeight(self:GetTop() - GameMenuButtonContinue:GetBottom() + 20);
	end);
end

-- ─── Video and Sound ─────────────────────────────────────────────────────────────────────────────

-- Rows whose CVar benilla reads nowhere, or the main file sets on every world entry
-- (AZS_ApplyForcedCVars), or that only a stereo or hardware-mixing rig would use.
local VIDEO_ROWS = {
	"VideoOptionsResolutionPanelHardwareCursor",
	"VideoOptionsResolutionPanelDisableResize",
	"VideoOptionsResolutionPanelDesktopGamma",
	"VideoOptionsEffectsPanelTerrainDetail",
	"VideoOptionsEffectsPanelParticleDensity",
	"VideoOptionsEffectsPanelTextureFiltering",
	"VideoOptionsEffectsPanelProjectedTextures",
};
local SOUND_ROWS = {
	"AudioOptionsSoundPanelHRTF",
	"AudioOptionsSoundPanelEnableDSPs",
	"AudioOptionsSoundPanelSoundQuality",
	"AudioOptionsSoundPanelSoundChannels",
	"AudioOptionsSoundPanelUseHardware",
};

-- In the browser (AZS_WEB, set by the browser build) also what a page cannot do: the resolution
-- and refresh lists (no display modes), vsync and the frame latency rows (requestAnimationFrame
-- is always synced), the window's own modes, and the sound device (the browser picks it).
local WEB_VIDEO_ROWS = {
	"VideoOptionsResolutionPanelResolutionDropDown",
	"VideoOptionsResolutionPanelRefreshDropDown",
	"VideoOptionsResolutionPanelMaximized",
	"VideoOptionsResolutionPanelVSync",
	"VideoOptionsResolutionPanelTripleBuffer",
	"VideoOptionsResolutionPanelFixInputLag",
};
local WEB_SOUND_ROWS = {
	"AudioOptionsSoundPanelHardwareDropDown",
	"AudioOptionsSoundPanelHardware",
};

-- The Windowed box, in the browser: Fullscreen, the page's own Fullscreen API at once, not
-- latched to Okay; it follows the page when Esc leaves fullscreen.
local function FullscreenBox()
	local box = VideoOptionsResolutionPanelWindowed;
	if not box or not AZS_SetFullscreen then
		return;
	end
	Unregister(box);
	local label = _G[box:GetName() .. "Text"];
	if label then
		label:SetText(AZS_L["Fullscreen"]);
	end
	box.tooltipText = AZS_L["The game fills the whole screen. Esc leaves it, as in every browser."];
	box.tooltipRequirement = nil;
	box:SetScript("OnClick", function(self)
		AZS_SetFullscreen(self:GetChecked() and true or false);
	end);
	local since = 0;
	box:SetScript("OnUpdate", function(self, elapsed)
		since = since + (elapsed or 0);
		if since < 0.25 then
			return;
		end
		since = 0;
		local on = AZS_IsFullscreen and AZS_IsFullscreen() or false;
		if (self:GetChecked() and true or false) ~= on then
			self:SetChecked(on);
		end
	end);
	box:SetScript("OnShow", function(self)
		self:SetChecked(AZS_IsFullscreen and AZS_IsFullscreen() or false);
	end);
end

local function TrimVideoAndSound()
	VideoOptionsStereoPanel.hidden = true;
	AudioOptionsVoicePanel.hidden = true;
	for i = 1, table.getn(VIDEO_ROWS) do
		Remove(VIDEO_ROWS[i]);
	end
	for i = 1, table.getn(SOUND_ROWS) do
		Remove(SOUND_ROWS[i]);
	end
	if AZS_WEB then
		for i = 1, table.getn(WEB_VIDEO_ROWS) do
			Remove(WEB_VIDEO_ROWS[i]);
		end
		for i = 1, table.getn(WEB_SOUND_ROWS) do
			Remove(WEB_SOUND_ROWS[i]);
		end
		FullscreenBox();
	else
		-- "Show FPS" stays: natively it is the fps pill (`perf::hud`).
	end
	-- The Hardware box keeps only the output device; Volume hangs below it.
	AudioOptionsSoundPanelHardware:SetHeight(64);
	-- The Quality presets and Defaults write the rows this addon owns; put them back.
	VideoOptionsFrame:HookScript("OnHide", AZS_ApplyForcedCVars);
end

-- ─── Interface ───────────────────────────────────────────────────────────────────────────────────

-- The stock panels that stay, the rest are taken off the list.
local KEEP_PANELS = {
	InterfaceOptionsCombatTextPanel = true,
	InterfaceOptionsNamesPanel = true,
	InterfaceOptionsCameraPanel = true,
	InterfaceOptionsMousePanel = true,
};
-- (The Combat panel is the Network category's, BuildNetworkPanel.)
local HIDE_PANELS = {
	"InterfaceOptionsDisplayPanel",
	"InterfaceOptionsObjectivesPanel",
	"InterfaceOptionsSocialPanel",
	"InterfaceOptionsActionBarsPanel",
	"InterfaceOptionsStatusTextPanel",
	"InterfaceOptionsUnitFramePanel",
	"InterfaceOptionsBuffsPanel",
	"InterfaceOptionsBattlenetPanel",
	"InterfaceOptionsFeaturesPanel",
	"InterfaceOptionsHelpPanel",
	"InterfaceOptionsLanguagesPanel",
};
-- Rows of the kept panels about guilds, titles, PvP, reputation, pets and totems.
local INTERFACE_ROWS = {
	"InterfaceOptionsCombatTextPanelRepChanges",
	"InterfaceOptionsCombatTextPanelFriendlyHealerNames",
	"InterfaceOptionsCombatTextPanelHonorGains",
	"InterfaceOptionsNamesPanelGuilds",
	"InterfaceOptionsNamesPanelTitles",
	"InterfaceOptionsNamesPanelFriendlyTotems",
	"InterfaceOptionsNamesPanelFriendlyGuardians",
	"InterfaceOptionsNamesPanelFriendlyPets",
	"InterfaceOptionsNamesPanelEnemyTotems",
	"InterfaceOptionsNamesPanelEnemyGuardians",
	"InterfaceOptionsNamesPanelEnemyPets",
	"InterfaceOptionsNamesPanelUnitNameplatesFriendlyTotems",
	"InterfaceOptionsNamesPanelUnitNameplatesFriendlyGuardians",
	"InterfaceOptionsNamesPanelUnitNameplatesFriendlyPets",
	"InterfaceOptionsNamesPanelUnitNameplatesEnemyTotems",
	"InterfaceOptionsNamesPanelUnitNameplatesEnemyGuardians",
	"InterfaceOptionsNamesPanelUnitNameplatesEnemyPets",
	"InterfaceOptionsMousePanelWoWMouse",
};

-- The run's panel takes the Controls panel's place at the top of the list: an addon's own panel
-- could only go on the AddOns tab.
local panel = InterfaceOptionsControlsPanel;
local L = AZS_L;
local pending = {};
local widgets = {};

-- The kit's box (ForeverLogin's, our art), as the stock rows of these windows wear it: its skin
-- (ForeverLoginOptions.lua) dressed the rows the client had built before this addon loaded, so the
-- boxes made here showed the client's square box with a yellow tick.
local function KitBox(b)
	if ForeverLogin and ForeverLogin.Checkbox then
		ForeverLogin.Checkbox(b);
	end
end

-- OptionsCheckButtonTemplate's own OnClick only plays the toggle sound; the stock rows reach their
-- setFunc through InterfaceOptionsCheckButtonTemplate, which these boxes do not inherit.
local function ClickSets(b)
	b:HookScript("OnClick", function(self)
		self.setFunc(self:GetChecked() and "1" or "0");
	end);
end

-- The settings that follow a client CVar (CVAR_BOXES `follow`): CommitCVars and FollowOut write them,
-- never this table's boxes.
local FOLLOWED = {};

-- Every box applies as it is clicked; Cancel puts back what the window opened with.
local function Commit()
	for key, value in pairs(pending) do
		-- Only a box that moved is written: the others stay untouched.
		if not FOLLOWED[key] and Setting(key) ~= value then
			SetSetting(key, value);
		end
	end
	ApplySettings();
end

-- A box's label is as wide as its column and wraps inside it: a long translation (Russian "Show
-- Friendly Nameplates") ran past the window's right edge. The run's panel has two columns (the
-- second from the class-colour health bar on, 250 further right) and the Network panel one.
local labelWidth = 214;
-- Between a box and the next: 32 from box to box, the Video window's pitch.
local ROW_GAP = 6;

local function FitLabel(b)
	local text = _G[b:GetName() .. "Text"];
	if (text:GetStringWidth() or 0) > labelWidth then
		text:SetWidth(labelWidth);
		text:SetJustifyH("LEFT");
	end
end

local function Checkbox(key, label, tip, anchor, parent)
	local b = CreateFrame("CheckButton", "AZSOption_" .. key, parent or panel, "OptionsCheckButtonTemplate");
	KitBox(b);
	b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -ROW_GAP);
	_G[b:GetName() .. "Text"]:SetText(label);
	FitLabel(b);
	b.tooltipText = tip;
	b.setFunc = function(value)
		pending[key] = value == "1";
		Commit();
	end;
	ClickSets(b);
	b.Refresh = function()
		b:SetChecked(pending[key]);
	end;
	table.insert(widgets, b);
	return b;
end

-- The nameplates are the client's own, so their boxes stand for its CVars (the V key and the Names
-- panel set the same ones); each applies as it is clicked like the rest. A row with `follow` also
-- keeps the setting of that name (DEFAULTS) equal to the CVar, for the hero menu (FollowIn, FollowOut).
local CVAR_BOXES = {
	{ cvar = "nameplateShowEnemies", default = "1", follow = "nameplatesEnemies" },
	{ cvar = "nameplateShowFriends", default = "0", follow = "nameplatesFriends" },
	{ cvar = "azsSmoothHealth", default = "1" },
	-- Blood on hits: `violenceLevel` 2 is full color, 0 none (1, green, has no box).
	{ cvar = "violenceLevel", default = "2", on = "2", follow = "blood" },
	-- Crash reports, on by default; the server keeps it in the cloud file for the launcher.
	{ cvar = "azsCrashReports", default = "1" },
	-- Runs and lobbies open for players when they start (hero menu, SurvivorsMatch.lua
	-- AZS.OpenPublic); off by default, so they are private. Registered when the addon loads (the
	-- loader below).
	{ cvar = "azsOpenPublic", default = "0" },
	-- Discord's status (Presence.lua, the hero menu's SurvivorsCoop.lua): on by default.
	{ cvar = "azsDiscordPresence", default = "1" },
};
local pendingCVars = {};
for i = 1, table.getn(CVAR_BOXES) do
	if CVAR_BOXES[i].follow then
		FOLLOWED[CVAR_BOXES[i].follow] = true;
	end
end

-- The value a box's CVar holds when ticked: "1" unless the row says otherwise.
local function OnValue(cvar)
	for i = 1, table.getn(CVAR_BOXES) do
		if CVAR_BOXES[i].cvar == cvar then
			return CVAR_BOXES[i].on or "1";
		end
	end
	return "1";
end

-- The crash reports box, told to this game's server ("account reports on|off"), which keeps it
-- in the cloud file beside the save: its own uploads and the launcher's read it there. Sent on
-- every world entry too, so the file follows the CVar.
function AZS_SendCrashReportsOption()
	AZS_SendCommand("account reports " .. (GetCVar("azsCrashReports") == "0" and "off" or "on"));
end

-- The stock Names panel has boxes for the nameplates too, and Okay, Cancel and Defaults run every panel
-- of the window: a stock box writes back the value it remembers (OptionsPanelTemplates.lua `control.value`)
-- whenever its CVar holds another, so it undid a box ticked here, the V key and the hero menu's
-- choice. It is told each value written here, and what the CVars hold whenever the window opens; its
-- default is the box's here, or Defaults would put the enemies' plates back off.
local STOCK_BOXES = {
	nameplateShowEnemies = "InterfaceOptionsNamesPanelUnitNameplatesEnemies",
	nameplateShowFriends = "InterfaceOptionsNamesPanelUnitNameplatesFriends",
};
local function TellStockBox(cvar)
	local b = STOCK_BOXES[cvar] and _G[STOCK_BOXES[cvar]];
	if b then
		b.value, b.newValue = GetCVar(cvar), nil;
		b:SetChecked(b.value == "1");
		for i = 1, table.getn(CVAR_BOXES) do
			if CVAR_BOXES[i].cvar == cvar then
				b.defaultValue = CVAR_BOXES[i].default;
			end
		end
	end
end

-- Write the boxes' CVars; the crash-reports one is sent to the server as well.
local function CommitCVars()
	for cvar, value in pairs(pendingCVars) do
		if GetCVar(cvar) ~= value then
			SetCVar(cvar, value);
			TellStockBox(cvar);
		end
	end
	for i = 1, table.getn(CVAR_BOXES) do
		local box = CVAR_BOXES[i];
		if box.follow then
			SetSetting(box.follow, pendingCVars[box.cvar] == OnValue(box.cvar));
		end
	end
	AZS_SendCrashReportsOption();
end

-- A followed box's CVar is loaded per character (or per account) inside a world, and the hero menu
-- sets the box's setting instead. At the run's start the setting goes to the CVar, once (a plate
-- key pressed in the run stays pressed until it ends); at its end the CVar, as the box, the key or
-- the Names panel left it, becomes the setting. Untouched settings change nothing.
local followedIn = false;
local function FollowIn()
	if followedIn then
		return;
	end
	followedIn = true;
	for i = 1, table.getn(CVAR_BOXES) do
		local box = CVAR_BOXES[i];
		local v = box.follow and GetCVar(SettingCVar(box.follow));
		if v == "1" or v == "0" then
			local want = v == "1" and OnValue(box.cvar) or "0";
			if GetCVar(box.cvar) ~= want then
				SetCVar(box.cvar, want);
			end
		end
	end
end

local function FollowOut()
	for i = 1, table.getn(CVAR_BOXES) do
		local box = CVAR_BOXES[i];
		if box.follow then
			SetSetting(box.follow, GetCVar(box.cvar) == OnValue(box.cvar));
		end
	end
	-- Another start of this very state (a world entered without a fresh interface) hands over again.
	followedIn = false;
end

local function CVarCheckbox(cvar, label, tip, anchor, parent)
	local b = CreateFrame("CheckButton", "AZSOption_" .. cvar, parent or panel, "OptionsCheckButtonTemplate");
	KitBox(b);
	b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -ROW_GAP);
	_G[b:GetName() .. "Text"]:SetText(label);
	FitLabel(b);
	b.tooltipText = tip;
	b.setFunc = function(value)
		pendingCVars[cvar] = value == "1" and OnValue(cvar) or "0";
		CommitCVars();
	end;
	ClickSets(b);
	b.Refresh = function()
		b:SetChecked(pendingCVars[cvar] == OnValue(cvar));
	end;
	table.insert(widgets, b);
	return b;
end

-- A dropdown of choices ({ key = ..., ... } rows): `nameOf(choice)` is a row's text, `get()` the
-- pending key and `set(key)` takes a pick. A pick is pending until Okay, which reloads the
-- interface when the language or the font changed. Its label stands over it, as the Video window's
-- lists have theirs, in `column`'s line and under `below`.
local function PickerRow(frameName, labelText, tip, choices, nameOf, get, set, column, below)
	local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall");
	label:SetPoint("LEFT", column, "LEFT", 4, 0);
	label:SetPoint("TOP", below, "BOTTOM", 0, -14);
	label:SetText(labelText);
	local d = CreateFrame("Frame", frameName, panel, "UIDropDownMenuTemplate");
	-- The kit's case (ForeverLogin's style 2, the Video window's): made after its skin ran, this one
	-- wore the client's frame.
	if ForeverLogin and ForeverLogin.DropDown then
		pcall(ForeverLogin.DropDown, d, 2);
	end
	-- The template's box starts 16 in from its frame: the case hangs under the label's start.
	d:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -16, -3);
	UIDropDownMenu_SetWidth(d, 155);
	local function Show()
		UIDropDownMenu_SetSelectedValue(d, get());
		for i = 1, table.getn(choices) do
			if choices[i].key == get() then
				UIDropDownMenu_SetText(d, nameOf(choices[i]));
			end
		end
	end
	UIDropDownMenu_Initialize(d, function()
		for i = 1, table.getn(choices) do
			local choice = choices[i];
			local info = UIDropDownMenu_CreateInfo();
			info.text = nameOf(choice);
			info.value = choice.key;
			info.checked = choice.key == get();
			info.func = function()
				set(choice.key);
				Show();
			end;
			UIDropDownMenu_AddButton(info);
		end
	end);
	local button = _G[frameName .. "Button"];
	if button then
		button:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
			GameTooltip:SetText(tip, nil, nil, nil, nil, 1);
		end);
		button:HookScript("OnLeave", function()
			GameTooltip:Hide();
		end);
	end
	d.Refresh = Show;
	table.insert(widgets, d);
	return d;
end

-- The interface language (AZS_SetLanguage, Locale.lua): every language, each named in itself.
local pendingLanguage = AZS_LOCALE;
local function LanguageRow(column, below)
	return PickerRow("AZSOption_language", L["Language"],
		L["The interface language. The interface reloads when you press Okay."], AZS_LANGUAGES,
		function(lang) return lang.name; end,
		function() return pendingLanguage; end, function(key) pendingLanguage = key; end, column, below);
end

-- The interface font (AZS_SetFont, Locale.lua): every font in AZS_FONTS, Auto first.
local pendingFont = AZS_FONT;
local function FontRow(column, below)
	return PickerRow("AZSOption_font", L["Font"],
		L["The interface font. The interface reloads when you press Okay."], AZS_FONTS,
		function(font) return AZS_FontName(font.key); end,
		function() return pendingFont; end, function(key) pendingFont = key; end, column, below);
end

-- What the window opened with, for Cancel.
local opened = {};
local openedCVars = {};

local function LoadPending()
	pendingLanguage = AZS_LOCALE;
	pendingFont = AZS_FONT;
	for key in pairs(DEFAULTS) do
		pending[key] = Setting(key);
		opened[key] = pending[key];
	end
	for i = 1, table.getn(CVAR_BOXES) do
		local cvar = CVAR_BOXES[i].cvar;
		local on = OnValue(cvar);
		pendingCVars[cvar] = GetCVar(cvar) == on and on or "0";
		openedCVars[cvar] = pendingCVars[cvar];
	end
end

-- Cancel: every box back to the value the window opened with, applied like a click.
local function Revert()
	for key, value in pairs(opened) do
		pending[key] = value;
	end
	for cvar, value in pairs(openedCVars) do
		pendingCVars[cvar] = value;
	end
	Commit();
	CommitCVars();
end

local function RefreshWidgets()
	for i = 1, table.getn(widgets) do
		widgets[i].Refresh();
	end
end

local function BuildPanel()
	-- Off with the Controls rows: sticky targeting, auto loot and the like have no place in a run.
	local children = { panel:GetChildren() };
	for i = 1, table.getn(children) do
		children[i]:Hide();
		children[i].Show = noop;
	end
	panel.controls = {};
	panel.name = "Azeroth Survivors";
	InterfaceOptionsControlsPanelTitle:SetText("Azeroth Survivors");
	InterfaceOptionsControlsPanelSubText:SetText(L["The run's own display. Every box applies as you click it."]);

	local a = Checkbox("hud", L["Show Run Bar"],
		L["The run's clock, level, kills, gold and the next boss, at the top of the screen."],
		InterfaceOptionsControlsPanelSubText);
	a = Checkbox("spellbar", L["Show Spell Bar"], L["Your spells with their ranks and cooldowns."], a);
	a = Checkbox("banners", L["Show Banners"], L["The messages in the middle of the screen, such as a boss arriving."], a);
	a = Checkbox("meter", L["Show Damage Meter"],
		L["The damage meter's window: your damage, the last boss fight and your healing, spell by spell."], a);
	a = Checkbox("tracker", L["Show Run Tracker"],
		L["The run's level, clock, zone, affixes and bosses as a list over the damage meter."], a);
	a = Checkbox("runstats", L["Show Run Stats"],
		L["A window with the run's counts (time, kills and their pace, damage, gold, caches) and each spell's biggest critical hit. Off until you want it."], a);
	a = Checkbox("storeLevels", L["Store Level-Ups"],
		L["Level-ups no longer stop the fight with their cards. They are stored, the run bar counts them, "
		.. "and the Open Level-Ups key (T) opens them when you want, one hand after another."], a);
	-- No HUD scale row: the Video window's UI Scale (Graphics.lua) sizes the whole interface.
	-- One list ran out of the frame under Okay and Cancel: the rest is a second column, whose labels
	-- have the room up to the panel's right edge.
	labelWidth = 200;
	a = Checkbox("healthClassColor", L["Health Bar in Class Colour"],
		L["Your health bar next to the level orb takes your hero's class colour instead of red."], a);
	a:ClearAllPoints();
	a:SetPoint("TOPLEFT", AZSOption_hud, "TOPLEFT", 250, 0);
	a = Checkbox("autoSkipJewels", L["Auto-Skip Jewelry Upgrades"],
		L["Automatically take the skip gold for jewelry offers instead of opening their cards."], a);
	a = Checkbox("autoSkipJewelsOffEachRun", L["Turn Auto-Skip Off Each Run"],
		L["Each new run starts with Auto-Skip Jewelry Upgrades off, even if you turned it on during the last one."], a);
	a = Checkbox("chestSound", L["Chest Opening Sound"],
		L["A creaking lid when a cache, the boss treasure or a cursed chest opens."], a);
	a = Checkbox("pingSound", L["Ping Sounds"],
		L["A short sound when you or a friend pings a spot, an enemy or a chest."], a);
	a = CVarCheckbox("nameplateShowEnemies", L["Show Enemy Nameplates"],
		L["A health bar with the name over every enemy near you. The nameplate key (V) toggles it too."], a);
	a = CVarCheckbox("nameplateShowFriends", L["Show Friendly Nameplates"],
		L["A health bar with the name over friendly units near you."], a);
	a = CVarCheckbox("azsSmoothHealth", L["Smooth Health Loss"],
		L["Animate damage on health bars and nameplates."], a);
	a = CVarCheckbox("violenceLevel", L["Show Blood"],
		L["Blood spurts and splats when enemies are hit. Off for a cleaner screen and a little more speed."], a);
	-- Language and Font side by side under the columns, the right one being the longer: the Font
	-- list under the right column ran out of the window under Okay and Cancel.
	LanguageRow(AZSOption_hud, a);
	FontRow(AZSOption_healthClassColor, a);
	-- The boxes have applied themselves; Okay only reloads for a changed language or font.
	panel.okay = function()
		if pendingFont ~= AZS_FONT then
			AZS_SetFont(pendingFont);
		end
		if pendingLanguage ~= AZS_LOCALE then
			AZS_SetLanguage(pendingLanguage);
		end
	end;
	panel.cancel = Revert;
	panel.default = function()
		AZS_SETTINGS = {};
		for key in pairs(DEFAULTS) do
			SetSetting(key, nil);
			pending[key] = Setting(key);
		end
		for i = 1, table.getn(CVAR_BOXES) do
			local box = CVAR_BOXES[i];
			pendingCVars[box.cvar] = box.default;
		end
		Commit();
		CommitCVars();
	end;
	panel.refresh = function()
		LoadPending();
		RefreshWidgets();
	end;
end

-- The Network category, under the run's panel in the list: how the game reaches the others in
-- co-op. It takes the stock Combat panel's place, the next in the list (the stock category list
-- is the file's own local; an addon's panel could only go on the AddOns tab).
local network = InterfaceOptionsCombatPanel;
local function BuildNetworkPanel()
	local children = { network:GetChildren() };
	for i = 1, table.getn(children) do
		children[i]:Hide();
		children[i].Show = noop;
	end
	network.controls = {};
	-- One column: the whole panel's width is the label's.
	labelWidth = 430;
	network.name = L["Network"];
	InterfaceOptionsCombatPanelTitle:SetText(L["Network"]);
	InterfaceOptionsCombatPanelSubText:SetText(L["How your game reaches the others in co-op. Every box applies as you click it."]);
	local coop = network:CreateFontString("AZSOption_coopTitle", "ARTWORK", "GameFontNormal");
	coop:SetPoint("TOPLEFT", InterfaceOptionsCombatPanelSubText, "BOTTOMLEFT", 0, -16);
	coop:SetText(L["Co-op"]);
	local a = Checkbox("linkInfo", L["Show Connection in Group Frames"],
		L["A small line under each friend's health in the group frames, or in a small panel over them when you joined someone else's run: Direct or Relay, and the ping in ms."], coop, network);
	a = Checkbox("allowJoins", L["Let Friends Join My Run"],
		L["Friends may ask into your running run from their friends list; each ask pops a question. "
		.. "Off, every ask is declined without a question."], a, network);
	a = Checkbox("voiceAutoJoin", L["Join Voice Chat with the Group"],
		L["Joins the group's voice chat as soon as you are in a group, instead of offering a [Join] link in the party chat. "
		.. "Your microphone stays muted while Push to Talk has a key."], a, network);
	a = CVarCheckbox("azsOpenPublic", L["Public Lobby"],
		L["Off, your runs and lobbies start private: Enter on Solo and Open Lobby keep strangers out. On, they open for "
		.. "strangers searching for your zone and are listed on the Lobbies tab. Applies from your next Enter or Open Lobby."], a, network);
	a = CVarCheckbox("azsDiscordPresence", L["Show My Game in Discord"],
		L["Shows on your Discord profile what you are playing, what you are doing and, in a lobby, your party. "
		.. "Friends can ask to join a lobby you host. Off, nothing is sent to Discord."], a, network);
	local reports = network:CreateFontString("AZSOption_reportsTitle", "ARTWORK", "GameFontNormal");
	reports:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -16);
	reports:SetText(L["Crash Reports"]);
	CVarCheckbox("azsCrashReports", L["Send Crash Reports"],
		L["When the game closes unexpectedly, a short report of what went wrong goes to us, so we can find and fix the cause. "
		.. "It names your account's cloud id and nothing else about you. Off, nothing is sent."], reports, network);
	-- The run's panel's Okay, Cancel and Defaults cover every box, this one's included.
	network.okay = noop;
	network.cancel = noop;
	network.default = noop;
	network.refresh = RefreshWidgets;
end

-- The crash reports choice reaches the server's cloud file on every world entry, and the hero
-- menu's choices reach the client's CVars (FollowIn, FollowOut).
local entering = CreateFrame("Frame");
entering:RegisterEvent("PLAYER_ENTERING_WORLD");
entering:RegisterEvent("PLAYER_LOGOUT");
entering:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_LOGOUT" then
		FollowOut();
		return;
	end
	FollowIn();
	AZS_SendCrashReportsOption();
end);

-- The lists: 40 under the window's top, where the Video window's stands (the skin,
-- ForeverLoginOptions.lua, lowered them to 76 for the Game and AddOns tabs, which this window
-- hides); 140 wide, room for "Azeroth Survivors", the longest name in every language (the client's
-- 175 left the panel's words crowding the line after it); as tall as the run's panel, whose Language
-- and Font row is its lowest; and the Video window's 51 under them for the buttons.
local LIST_TOP, LIST_WIDTH, LIST_HEIGHT, BUTTON_ROOM = 40, 140, 406, 51;

local function TrimInterface()
	-- Wider than the stock 648 (710): the run's panel has two columns of long rows (the German
	-- labels ran past the frame). The panel container and the buttons hang on the edges and the
	-- lists; the lists are the frame's only fixed heights.
	local frame = InterfaceOptionsFrame;
	frame:SetWidth(710);
	frame:SetHeight(LIST_TOP + LIST_HEIGHT + BUTTON_ROOM);
	for _, list in ipairs({ InterfaceOptionsFrameCategories, InterfaceOptionsFrameAddOns }) do
		list:ClearAllPoints();
		list:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -LIST_TOP);
		list:SetWidth(LIST_WIDTH);
		list:SetHeight(LIST_HEIGHT);
		-- Its rows (the client's 175) and the skin's lit and hover bars on them end at its edge.
		for _, row in ipairs(list.buttons or {}) do
			row:SetWidth(LIST_WIDTH);
			for _, bar in ipairs({ row.foreverActive, row.foreverHover }) do
				bar:SetWidth(LIST_WIDTH);
			end
		end
	end
	-- The skin's inner frame drew its line between the list and the panel at the list's width when
	-- it ran: drawn again at this one.
	local inner = frame.foreverInner;
	if inner and inner.pieces and ForeverLogin and ForeverLogin.Interior then
		for _, piece in ipairs(inner.pieces) do
			piece:Hide();
		end
		frame.foreverInner = ForeverLogin.Interior(inner:GetParent(), frame, InterfaceOptionsFrameCategories);
	end
	BuildPanel();
	BuildNetworkPanel();
	for i = 1, table.getn(HIDE_PANELS) do
		local p = _G[HIDE_PANELS[i]];
		if p then
			p.hidden = true;
		end
	end
	for i = 1, table.getn(INTERFACE_ROWS) do
		Remove(INTERFACE_ROWS[i]);
	end
	-- The Friendly and Enemy boxes held the sub-lists too; the nameplates hang below them.
	InterfaceOptionsNamesPanelFriendly:SetHeight(InterfaceOptionsNamesPanelFriendlyPlayerNames:GetHeight());
	InterfaceOptionsNamesPanelEnemy:SetHeight(InterfaceOptionsNamesPanelEnemyPlayerNames:GetHeight());
	InterfaceCategoryList_Update();

	-- One list, no Game/AddOns tabs: the addons' own panels are not the player's to change.
	hooksecurefunc("InterfaceAddOnsList_Update", function()
		for i = 1, table.getn(INTERFACEOPTIONS_ADDONCATEGORIES) do
			INTERFACEOPTIONS_ADDONCATEGORIES[i].hidden = true;
		end
		InterfaceOptionsFrameTab1:Hide();
		InterfaceOptionsFrameTab2:Hide();
		InterfaceOptionsFrameCategoriesTop:Show();
		InterfaceOptionsFrameAddOnsTop:Show();
		InterfaceOptionsFrameAddOns:Hide();
		InterfaceOptionsFrameCategories:Show();
	end);
	-- The stock OnShow opens "Controls" by name, which no panel carries now.
	InterfaceOptionsFrame:HookScript("OnShow", function()
		for cvar in pairs(STOCK_BOXES) do
			TellStockBox(cvar);
		end
		local shown = InterfaceOptionsFramePanelContainer.displayedPanel;
		if not shown or not shown:IsShown() or shown.hidden then
			InterfaceOptionsFrame_OpenToCategory(panel);
		end
	end);
end

local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:RegisterEvent("PLAYER_LOGIN");
loader:SetScript("OnEvent", function(self, event, name)
	if event == "PLAYER_LOGIN" then
		-- This character plays without AzerothSurvivorsUI: noted for when that addon is switched on again
		-- (its Core/BringBackHud.lua).
		if not IsAddOnLoaded("AzerothSurvivorsUI") then
			AZS_SETTINGS = AZS_SETTINGS or {};
			AZS_SETTINGS.uiOff = AZS_SETTINGS.uiOff or {};
			AZS_SETTINGS.uiOff[UnitName("player") or ""] = true;
		end
		return;
	end
	if name ~= "AzerothSurvivors" then
		return;
	end
	self:UnregisterEvent(event);
	AZS_SETTINGS = AZS_SETTINGS or {};
	-- The boxes lived in this table once: a choice kept there moves to its CVar, unless the hero
	-- menu already set the box.
	for key in pairs(DEFAULTS) do
		local v = AZS_SETTINGS[key];
		if v ~= nil then
			AZS_SETTINGS[key] = nil;
			if GetCVar(SettingCVar(key)) == "" then
				SetSetting(key, v and true or false);
			end
		end
	end
	-- The Network page's Public Lobby box keeps its choice in a CVar of its own: declared here so a
	-- saved value is found and the box may write it (the hero menu reads it, SurvivorsMatch.lua).
	if RegisterCVar then
		RegisterCVar("azsOpenPublic", "0");
		RegisterCVar("azsDiscordPresence", "1");
	end
	TrimGameMenu();
	TrimVideoAndSound();
	TrimInterface();
	LoadPending();
	ApplySettings();
end);
