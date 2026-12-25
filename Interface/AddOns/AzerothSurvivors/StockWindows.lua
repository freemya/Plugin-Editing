-- The stock windows a run has no use for. The game brings its own friends window (AZS_FRIENDS),
-- character window (AZS_INSPECT) and talents (hero menu), so the stock toggles are redirected or
-- emptied here. Keys, the gear menu's /click buttons and slash commands all look these globals up
-- when they run, so this one place covers every way in. The engine's own tests load no addons and
-- keep the stock frames.

local function noop() end

-- Friends: the stock social window (friends, who, guild, raid tabs) has nothing to show here.
ToggleFriendsFrame = function()
	if AZS_ToggleFriends then
		AZS_ToggleFriends();
	end
end

-- Character: the paper doll goes to the game's own character window, the other tabs (pets,
-- reputation, skills, currency) are empty in a run.
ToggleCharacter = function(tab)
	if (tab == nil or tab == "PaperDollFrame") and AZS_ToggleInspect then
		AZS_ToggleInspect();
	end
end

for _, name in ipairs({
	"ToggleTalentFrame", "ToggleGlyphFrame", "ToggleSpellBook", "ToggleQuestLog",
	"ToggleHelpFrame", "ToggleCalendar", "ShowMacroFrame", "ToggleAchievementFrame",
	"ToggleLFDParentFrame", "ToggleLFRParentFrame", "TogglePVPFrame", "ToggleGuildFrame",
	"ToggleRaidFrame", "ShowWhoPanel", "ToggleFrame_Calendar",
	-- Bags: a run's items live in the Gear window, so the stock backpack is empty. B, SHIFT-B,
	-- F8-F12, the bag bar and the keyring button all end in these verbs.
	"ToggleBackpack", "ToggleBag", "OpenAllBags", "OpenBag", "OpenBackpack", "ToggleKeyRing",
}) do
	if _G[name] then
		_G[name] = noop;
	end
end

-- Whatever still shows one of them (a link, an event, ShowUIPanel) closes it at once.
local function Seal(frame)
	if frame and not frame.azsSealed then
		frame.azsSealed = true;
		frame:HookScript("OnShow", function(self)
			HideUIPanel(self);
			self:Hide();
		end);
	end
end

Seal(FriendsFrame);
Seal(SpellBookFrame);
Seal(QuestLogFrame);
Seal(HelpFrame);
Seal(LFDParentFrame);
Seal(LFRParentFrame);
Seal(PVPParentFrame);

-- The container windows too: a path that skips the verbs (ContainerFrame_GenerateFrame called
-- directly) still leaves them shut. They are no UI panels, so a plain Hide closes them.
for i = 1, NUM_CONTAINER_FRAMES or 13 do
	local bag = _G["ContainerFrame" .. i];
	if bag then
		bag:HookScript("OnShow", function(self)
			self:Hide();
		end);
	end
end

-- The load-on-demand stock windows are sealed as they load.
local onDemand = {
	Blizzard_TalentUI = "PlayerTalentFrame",
	Blizzard_GlyphUI = "GlyphFrame",
	Blizzard_Calendar = "CalendarFrame",
	Blizzard_MacroUI = "MacroFrame",
	Blizzard_AchievementUI = "AchievementFrame",
	Blizzard_RaidUI = "RaidFrame",
};
for _, frameName in pairs(onDemand) do
	Seal(_G[frameName]);
end
local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(_, _, addon)
	local frameName = onDemand[addon];
	if frameName then
		Seal(_G[frameName]);
	end
end);

-- The stock slash commands for them.
SlashCmdList["FRIENDS"] = function()
	ToggleFriendsFrame();
end
SlashCmdList["CALENDAR"] = nil;
