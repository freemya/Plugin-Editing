-- The emote wheel: eight emotes on a ring in the middle of the screen, opened with its key
-- (AZS_EMOTEWHEEL, B by default). A left click plays one ("AZSCMD emote <key>"; the server checks
-- the account owns it and shows it to every hero of the run), a right click on a slot picks what
-- it holds from the emotes the account owns (AZSEMOTES: owned=<keys>, asked with "emote list").
-- The slots are kept in AZS_SETTINGS.emoteSlots.
-- The music is played here: as a hero starts an emote with a track (AZSEMOTE: <guid>\t<key>) the
-- track plays as the music, and stops when that hero's emote ends (AZSEMOTE: <guid>\t).
-- The keys and the server's table are survivors-server emotes.rs EMOTES.
-- The icons are round as the level-up cards' are: masked to their circle with the cards' rim
-- (AZS_IconRim) over the icon art's own frame.

AZS_EMOTES = {};
local L = AZS_L;

local ICONS = "Interface\\Icons\\";
-- key, name, icon, music track (nil for none); starters first.
local CATALOG = {
	{ "wave", "Wave", "Ability_Warrior_RallyingCry" },
	{ "cheer", "Cheer", "Achievement_Reputation_01" },
	{ "dance", "Dance", "Achievement_Halloween_Smiley_01" },
	{ "laugh", "Laugh", "INV_Misc_Ticket_Tarot_Madness" },
	{ "salute", "Salute", "Spell_Holy_Heroism" },
	{ "roar", "Roar", "Ability_Warrior_BattleShout" },
	{ "bow", "Bow", "Spell_Holy_HolyGuidance" },
	{ "flex", "Flex", "Ability_Warrior_StrengthOfArms" },
	{ "disco", "Undercity Disco", "INV_Misc_DiscoBall_01", "Sound\\Music\\ZoneMusic\\TavernHorde\\undead_dance.mp3" },
	{ "rock_concert", "Rock Concert", "INV_Misc_Drum_02", "Sound\\Music\\ZoneMusic\\DMF_L70ETC01.mp3" },
	{ "goblin_party", "Goblin Party", "INV_Misc_Bomb_04", "Sound\\Music\\ZoneMusic\\BrewFest\\BF_Goblins1.mp3" },
	{ "dwarf_jig", "Dwarven Jig", "INV_Holiday_BrewfestBuff_01", "Sound\\Music\\ZoneMusic\\BrewFest\\BF_Dwarves1.mp3" },
	{ "pirate_shanty", "Pirate Shanty", "INV_Misc_Flute_01", "Sound\\Music\\ZoneMusic\\TavernPirate\\RA_PirateTavern1A.mp3" },
	{ "tavern_cheer", "Tavern Cheers", "INV_Drink_04", "Sound\\Music\\ZoneMusic\\TavernHuman\\RA_HumanTavern1A.mp3" },
	{ "victory_roar", "Victory Roar", "Ability_Druid_ChallangingRoar" },
	{ "cackle", "Endless Cackle", "Spell_Shadow_Charm" },
	{ "firework_salute", "Firework Salute", "INV_Misc_MissileSmall_Red" },
	{ "lovestruck", "Lovestruck", "INV_Misc_Roses_01" },
	{ "witch_broom", "Witch's Broom", "Achievement_Halloween_Witch_01" },
	{ "pumpkin_dance", "Jack-o'-Lantern Dance", "Achievement_Halloween_Smiley_01" },
	{ "prestige_emote", "Paragon Salute", "Spell_Holy_Heroism" },
	{ "hodirs_oath", "Hodir's Oath", "Achievement_Boss_Hodir_01" },
	{ "thorims_challenge", "Thorim's Challenge", "Spell_Nature_ChainLightning" },
	{ "argent_salute", "Argent Salute", "Achievement_Reputation_ArgentChampion" },
	{ "legions_fury", "Legion's Fury", "Spell_Fire_FelImmolation" },
	{ "ashen_oath", "Ashen Oath", "Spell_Holy_LayOnHands" },
	{ "frostmourne_hungers", "Frostmourne Hungers", "INV_Sword_122" },
	-- The admins' (survivors-server admin.rs): the server lists it as owned for an admin alone.
	-- Its track is patch-~'s (tools/patches/admin-emotes-patch.js).
	{ "uiia", "UIIA", "Ability_Druid_CatForm", "Sound\\Spells\\uiiagrenade.mp3", admin = true },
};
local BY_KEY = {};
for _, e in ipairs(CATALOG) do
	BY_KEY[e[1]] = { key = e[1], name = L[e[2]], icon = ICONS .. e[3], music = e[4], admin = e.admin };
end
-- The emote by key (key, name, icon, music), for the end screen's heroes.
function AZS_EMOTES.Get(key)
	return BY_KEY[key or ""];
end

local SLOTS = 8;
local DEFAULT_SLOTS = { "wave", "cheer", "dance", "laugh", "salute", "roar", "bow", "flex" };
local DEFAULT_KEY = "B";
local RADIUS = 122;
local ICON = 50;
-- The ring and rim are sized once, so a hovered slot lights its glow rather than growing.
local HOVER = 1;
local WHITE = "Interface\\Buttons\\WHITE8X8";
local GOLD = { 1, 0.82, 0.3 };

-- The emotes the account may play, as the server last said; the starters until it answers.
local owned = {};
for i = 1, #DEFAULT_SLOTS do
	owned[DEFAULT_SLOTS[i]] = true;
end
-- The emote the account's heroes play on the run's end screen, as the server last said
-- (AZSEMOTES victory=); a shift-click on a slot makes its emote that one.
local victory = "dance";

local Send = AZS.SendCommand;

local function Slots()
	AZS_SETTINGS = AZS_SETTINGS or {};
	local slots = AZS_SETTINGS.emoteSlots;
	if type(slots) ~= "table" then
		slots = {};
		for i = 1, SLOTS do
			slots[i] = DEFAULT_SLOTS[i];
		end
		AZS_SETTINGS.emoteSlots = slots;
	end
	return slots;
end

-- A round texture of `size` on `parent`, the art masked to its circle (SetPortraitToTexture
-- takes the texture's name).
local roundCount = 0;
local function Round(parent, layer, size)
	roundCount = roundCount + 1;
	local t = parent:CreateTexture("AZSEmoteRound" .. roundCount, layer);
	t:SetWidth(size);
	t:SetHeight(size);
	return t;
end
local function Paint(t, path)
	if SetPortraitToTexture then
		SetPortraitToTexture(t:GetName(), path);
	else
		t:SetTexture(path);
	end
end

-- An icon with the cards' ring and rim, or a plain gold rim where the cards' art is not loaded.
local function Rim(owner, icon, size)
	if AZS_IconRim then
		return AZS_IconRim(owner, icon, size);
	end
	local ring = Round(owner, "BORDER", size + 6);
	ring:SetPoint("CENTER", icon, "CENTER", 0, 0);
	Paint(ring, WHITE);
	ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1);
	return ring, nil;
end

-- An admins' emote's frame: a soft glow and a round edge round the icon, both added and run round
-- the hue circle by the clock below while shown.
local admins = {};
local function Aura(owner, icon, size)
	local glow = owner:CreateTexture(nil, "BACKGROUND");
	glow:SetWidth(size * 1.9);
	glow:SetHeight(size * 1.9);
	glow:SetPoint("CENTER", icon, "CENTER", 0, 0);
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border");
	glow:SetBlendMode("ADD");
	local edge = Round(owner, "BACKGROUND", size + 10);
	edge:SetPoint("CENTER", icon, "CENTER", 0, 0);
	Paint(edge, WHITE);
	edge:SetBlendMode("ADD");
	local a = { glow = glow, edge = edge };
	admins[owner] = a;
	return a;
end
local function ShowAura(owner, on)
	local a = admins[owner];
	if a then
		if on then
			a.glow:Show();
			a.edge:Show();
		else
			a.glow:Hide();
			a.edge:Hide();
		end
	end
end
-- The colour `deg` round the hue circle, full and bright.
local function Rainbow(deg)
	local h = (deg % 360) / 60;
	local x = 1 - math.abs(h % 2 - 1);
	local i = math.floor(h);
	if i == 0 then
		return 1, x, 0;
	elseif i == 1 then
		return x, 1, 0;
	elseif i == 2 then
		return 0, 1, x;
	elseif i == 3 then
		return 0, x, 1;
	elseif i == 4 then
		return x, 0, 1;
	end
	return 1, 0, x;
end
local auraClock = CreateFrame("Frame");
auraClock.t = 0;
auraClock:SetScript("OnUpdate", function(self, elapsed)
	self.t = self.t + elapsed;
	local n = 0;
	for _, a in pairs(admins) do
		n = n + 1;
		if a.glow:IsVisible() then
			local r, g, b = Rainbow(self.t * 90 + n * 50);
			a.glow:SetVertexColor(r, g, b, 0.7 + 0.3 * math.sin(self.t * 4 + n));
			a.edge:SetVertexColor(r, g, b, 0.9);
		end
	end
end);

-- ------------------------------------------------------------ The wheel

local SIZE = 2 * RADIUS + ICON * 2;
local wheel = CreateFrame("Frame", "AZSEmoteWheel", UIParent);
wheel:SetWidth(SIZE);
wheel:SetHeight(SIZE);
wheel:SetPoint("CENTER", UIParent, "CENTER", 0, 40);
-- Over the level-up cards and every other window.
wheel:SetFrameStrata("FULLSCREEN_DIALOG");
wheel:EnableMouse(true);
wheel:Hide();
table.insert(UISpecialFrames, "AZSEmoteWheel");

-- The dark disc the slots sit on, the hub in the middle, and the hovered emote's name on it.
wheel.disc = wheel:CreateTexture("AZSEmoteWheelDisc", "BACKGROUND");
wheel.disc:SetWidth(2 * RADIUS + ICON + 10);
wheel.disc:SetHeight(2 * RADIUS + ICON + 10);
wheel.disc:SetPoint("CENTER", wheel, "CENTER", 0, 0);
SetPortraitToTexture("AZSEmoteWheelDisc", WHITE);
wheel.disc:SetVertexColor(0.02, 0.02, 0.04, 0.72);
wheel.hub = wheel:CreateTexture("AZSEmoteWheelHub", "BORDER");
wheel.hub:SetWidth(2 * RADIUS - ICON - 10);
wheel.hub:SetHeight(2 * RADIUS - ICON - 10);
wheel.hub:SetPoint("CENTER", wheel, "CENTER", 0, 0);
SetPortraitToTexture("AZSEmoteWheelHub", WHITE);
wheel.hub:SetVertexColor(0.08, 0.08, 0.12, 0.9);

local hub = {};
hub.title = wheel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
hub.title:SetPoint("CENTER", wheel, "CENTER", 0, 8);
hub.title:SetWidth(2 * RADIUS - ICON - 30);
hub.hint = wheel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
hub.hint:SetPoint("TOP", hub.title, "BOTTOM", 0, -6);
hub.hint:SetWidth(2 * RADIUS - ICON - 30);
hub.hint:SetTextColor(0.7, 0.7, 0.7);

local function ShowHub(e, hint)
	if e then
		hub.title:SetText(e.name);
		hub.hint:SetText(hint or (e.music and ("|cffffd100" .. L["with music"] .. "|r") or ""));
	else
		hub.title:SetText(L["Emotes"]);
		hub.hint:SetText(hint or (L["Click to play\nRight-click to change"] .. "\n" .. L["Shift-click: victory emote"]));
	end
end

-- ------------------------------------------------------------ The slots

local buttons = {};
local picker;

local function Grow(b, f)
	-- the cards' ring grows its icon inside it (Cards.lua ICON_GROW); the hover keeps that
	local g = AZS_IconRim and AZS_ICON_GROW or 1;
	b:SetWidth(ICON * f);
	b:SetHeight(ICON * f);
	b.icon:SetWidth(ICON * f * g);
	b.icon:SetHeight(ICON * f * g);
end

local function PaintSlots()
	local slots = Slots();
	for i = 1, SLOTS do
		local b = buttons[i];
		local e = BY_KEY[slots[i] or ""];
		local usable = e and owned[e.key];
		b.emote = usable and e or nil;
		if usable then
			Paint(b.icon, e.icon);
			b.icon:SetVertexColor(1, 1, 1);
			if e.music then
				b.note:Show();
			else
				b.note:Hide();
			end
		else
			Paint(b.icon, ICONS .. "INV_Misc_QuestionMark");
			b.icon:SetVertexColor(0.4, 0.4, 0.4);
			b.note:Hide();
		end
		ShowAura(b, usable and e.admin);
		if usable and e.key == victory then
			b.cup:Show();
		else
			b.cup:Hide();
		end
	end
end

for i = 1, SLOTS do
	local b = CreateFrame("Button", "AZSEmoteSlot" .. i, wheel);
	b:SetFrameLevel(wheel:GetFrameLevel() + 3);
	-- Clockwise from the top.
	local a = math.pi / 2 - (i - 1) * 2 * math.pi / SLOTS;
	b:SetPoint("CENTER", wheel, "CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS);
	b.icon = Round(b, "ARTWORK", ICON);
	b.icon:SetPoint("CENTER", b, "CENTER", 0, 0);
	Grow(b, 1);
	b.ring, b.glow = Rim(b, b.icon, ICON);
	Aura(b, b.icon, ICON);
	ShowAura(b, false);
	-- A speaker marks an emote with music.
	b.note = b:CreateTexture(nil, "OVERLAY");
	b.note:SetWidth(16);
	b.note:SetHeight(16);
	b.note:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4);
	b.note:SetTexture("Interface\\Common\\VoiceChat-Speaker-Small");
	-- A cup marks the victory emote.
	b.cup = b:CreateTexture(nil, "OVERLAY");
	b.cup:SetWidth(18);
	b.cup:SetHeight(18);
	b.cup:SetPoint("TOPRIGHT", b, "TOPRIGHT", 5, 5);
	b.cup:SetTexture(ICONS .. "Achievement_Arena_2v2_7");
	b.cup:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	b:SetScript("OnEnter", function(self)
		Grow(self, HOVER);
		if self.glow then
			self.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.9);
			self.glow:Show();
		end
		if self.emote then
			ShowHub(self.emote);
		else
			ShowHub(nil, L["Empty  ·  Right-click to fill"]);
		end
	end);
	b:SetScript("OnLeave", function(self)
		Grow(self, 1);
		if self.glow then
			self.glow:Hide();
		end
		ShowHub(nil);
	end);
	b:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			picker.Open(i);
			return;
		end
		if self.emote and IsShiftKeyDown() then
			-- the end screen's emote from now on; the server answers with AZSEMOTES
			PlaySound("igMainMenuOptionCheckBoxOn");
			victory = self.emote.key;
			Send("emote victory " .. self.emote.key);
			PaintSlots();
			ShowHub(self.emote, "|cffffd100" .. L["Your victory emote"] .. "|r");
		elseif self.emote then
			PlaySound("igMainMenuOptionCheckBoxOn");
			Send("emote " .. self.emote.key);
			wheel.Close();
		end
	end);
	buttons[i] = b;
end

-- ------------------------------------------------------------ The picker

-- Every owned emote as a row of round icons under the wheel; a click puts it in the slot being
-- changed.
local PICK = 36;
picker = CreateFrame("Frame", nil, wheel);
picker:SetPoint("TOP", wheel, "BOTTOM", 0, 6);
picker:SetHeight(PICK + 16);
picker:SetFrameLevel(wheel:GetFrameLevel() + 4);
picker:Hide();
picker.ground = picker:CreateTexture(nil, "BACKGROUND");
picker.ground:SetAllPoints(picker);
picker.ground:SetTexture(0.03, 0.03, 0.05, 0.9);
picker.edge = picker:CreateTexture(nil, "BORDER");
picker.edge:SetPoint("TOPLEFT", picker, "TOPLEFT", 0, 0);
picker.edge:SetPoint("TOPRIGHT", picker, "TOPRIGHT", 0, 0);
picker.edge:SetHeight(1);
picker.edge:SetTexture(GOLD[1], GOLD[2], GOLD[3], 0.6);
picker.label = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
picker.label:SetPoint("BOTTOM", picker, "TOP", 0, 4);
picker.icons = {};

function picker.Open(slot)
	picker.slot = slot;
	local list = {};
	for _, e in ipairs(CATALOG) do
		if owned[e[1]] then
			table.insert(list, BY_KEY[e[1]]);
		end
	end
	local gap = 8;
	picker:SetWidth(#list * (PICK + gap) + gap);
	for n, e in ipairs(list) do
		local p = picker.icons[n];
		if not p then
			p = CreateFrame("Button", nil, picker);
			p:SetWidth(PICK);
			p:SetHeight(PICK);
			p.icon = Round(p, "ARTWORK", PICK);
			p.icon:SetPoint("CENTER", p, "CENTER", 0, 0);
			p.ring, p.glow = Rim(p, p.icon, PICK);
			Aura(p, p.icon, PICK);
			p:SetScript("OnEnter", function(self)
				if self.glow then
					self.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.9);
					self.glow:Show();
				end
				ShowHub(self.emote);
			end);
			p:SetScript("OnLeave", function(self)
				if self.glow then
					self.glow:Hide();
				end
				ShowHub(nil);
			end);
			p:SetScript("OnClick", function(self)
				PlaySound("igMainMenuOptionCheckBoxOn");
				Slots()[picker.slot] = self.emote.key;
				picker:Hide();
				PaintSlots();
			end);
			picker.icons[n] = p;
		end
		p.emote = e;
		ShowAura(p, e.admin);
		Paint(p.icon, e.icon);
		p:ClearAllPoints();
		p:SetPoint("LEFT", picker, "LEFT", gap + (n - 1) * (PICK + gap), 0);
		p:Show();
	end
	for n = #list + 1, #picker.icons do
		picker.icons[n]:Hide();
	end
	picker.label:SetText(string.format(L["Slot %d: pick an emote"], slot));
	picker:Show();
end

-- ------------------------------------------------------------ Opening and closing

-- A short fade and swell in, a shorter fade out.
local FADE_IN, FADE_OUT = 0.14, 0.1;
wheel:SetScript("OnUpdate", function(self, elapsed)
	if not self.fade then
		return;
	end
	self.t = self.t + elapsed;
	local p = math.min(1, self.t / self.fade);
	if self.closing then
		self:SetAlpha(1 - p);
		if p >= 1 then
			self.fade, self.closing = nil, nil;
			self:Hide();
		end
	else
		local e = 1 - (1 - p) * (1 - p);
		self:SetAlpha(e);
		if p >= 1 then
			self.fade = nil;
		end
	end
end);

function wheel.Close()
	if not wheel:IsShown() or wheel.closing then
		return;
	end
	picker:Hide();
	wheel.fade, wheel.t, wheel.closing = FADE_OUT, 0, true;
end

wheel:SetScript("OnShow", function(self)
	picker:Hide();
	for i = 1, SLOTS do
		Grow(buttons[i], 1);
		if buttons[i].glow then
			buttons[i].glow:Hide();
		end
	end
	ShowHub(nil);
	PaintSlots();
	self:SetAlpha(0);
	self.fade, self.t, self.closing = FADE_IN, 0, nil;
	Send("emote list");
end);
wheel:SetScript("OnHide", function(self)
	picker:Hide();
	self.fade, self.closing = nil, nil;
	self:SetAlpha(1);
end);

function AZS_ToggleEmoteWheel()
	if wheel:IsShown() and not wheel.closing then
		wheel.Close();
	else
		wheel:Show();
	end
end

-- ------------------------------------------------------------ The server's lines and the music

-- The hero whose emote plays the music now, by guid; nil while none does.
local playing;

-- Stop an emote's track, for the end screen's own.
function AZS_EMOTES.StopMusic()
	if playing then
		playing = nil;
		StopMusic();
	end
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		if not GetBindingKey("AZS_EMOTEWHEEL") and (GetBindingAction(DEFAULT_KEY) or "") == "" then
			SetBinding(DEFAULT_KEY, "AZS_EMOTEWHEEL");
		end
		if playing then
			playing = nil;
			StopMusic();
		end
		Send("emote list");
	end
end);

AZS.On("AZSEMOTES", function(msg)
	local fields = AZS_Fields(msg);
	owned = {};
	for key in string.gmatch(tostring(fields.owned or ""), "[^,]+") do
		owned[key] = true;
	end
	AZS_EMOTES.owned = owned;
	if fields.victory and fields.victory ~= "" then
		victory = fields.victory;
	end
	AZS_EMOTES.victory = victory;
	if wheel:IsShown() then
		PaintSlots();
	end
end);

AZS.On("AZSEMOTE", function(msg)
	local guid, key = string.match(msg or "", "^([^\t]*)\t?(.*)$");
	if not guid then
		return;
	end
	AZS_EMOTES.last = msg;
	local e = key ~= "" and BY_KEY[key];
	if e and e.music then
		playing = guid;
		PlayMusic(e.music);
	elseif playing == guid then
		-- That hero's emote ended (or a one-shot replaced it): the zone's music again.
		playing = nil;
		StopMusic();
	end
end);
