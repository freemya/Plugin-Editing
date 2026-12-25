-- Shift's ability: the steed (survivors-sim game/steed.rs, Divine Steed for every hero: a few
-- seconds on the hero's mount, much faster) or, in a mode whose Shift is the dash, the dash (every
-- hero's movement spell, game/dash.rs). Both share this button, its charges and its line; the
-- line's k=<steed|dash> says which, rd=<seconds> how long the ride still runs.
-- A tap of Shift dashes (the setting dashShift, Settings.lua: on unless /azsdash shift off or the
-- hero menu's Key Bindings window took Shift from the dash), as does the AZS_DASH binding (none by
-- default, any key in the Key Bindings window) and a click on the round button by the action bar.
-- Shift is a modifier the binding table cannot hold, so it is watched here: its press edge dashes
-- only while no chat box has the keyboard and the cursor is over the world, never over a frame, so
-- shift-clicks in bags, chat links and the cards stay what they are.
-- The press is "AZSCMD dash"; the server picks the way (the movement keys and facing of the last
-- movement packet) and answers with AZSDASH: n=<charges>;m=<most>;cd=<seconds to the next>;
-- rc=<recharge seconds>;lg=<0|1 legendary>;w=<seconds the warlock's circle stands>;off=<0|1>;
-- k=<steed|dash>;rd=<seconds of the ride left>.
-- Level-up hands may hold a dash card (key dash_*): AZS_DashCard names it on the card.

local L = AZS_L;

-- The steed's name, icon and what it does (Ability_Mount_RidingHorse: 3.3.5a's riding horse).
local STEED_ICON = "Ability_Mount_RidingHorse";

local function Steed()
	return AZS_DASH and AZS_DASH.k == "steed";
end

local ICONS = "Interface\\Icons\\";
-- Each class's dash: its name and icon (3.3.5a icons).
local CLASS_DASH = {
	WARRIOR = { "Heroic Leap", "Ability_Warrior_Charge" },
	PALADIN = { "Divine Steed", "Ability_Mount_Charger" },
	HUNTER = { "Disengage", "Ability_Rogue_Feint" },
	ROGUE = { "Shadowstep", "Ability_Rogue_Shadowstep" },
	PRIEST = { "Leap of Faith", "Spell_Holy_LayOnHands" },
	SHAMAN = { "Ghost Wolf", "Spell_Nature_SpiritWolf" },
	MAGE = { "Blink", "Spell_Arcane_Blink" },
	WARLOCK = { "Demonic Circle", "Spell_Shadow_DemonicCircleSummon" },
	DRUID = { "Feral Charge", "Spell_Druid_FeralChargeCat" },
	DEATHKNIGHT = { "Death Grip", "Spell_DeathKnight_Strangulate" },
	MONK = { "Roll", "ability_monk_roll" },
	DEMONHUNTER = { "Fel Rush", "ability_demonhunter_felrush" },
};
-- What each class's dash does, for the button's tooltip.
local CLASS_TEXT = {
	WARRIOR = "Leap ahead. The landing throws the enemies around you back and stuns them.",
	PALADIN = "Rush ahead, leaving holy ground that heals every hero in it.",
	HUNTER = "Leap backward and leave a Freezing Trap where you stood.",
	ROGUE = "Step behind the nearest elite or enemy. Your next hit is a sure critical strike.",
	PRIEST = "Leap ahead and gain a shield as you land.",
	SHAMAN = "Rush ahead as a wolf. Every enemy you pass takes a spark of lightning.",
	MAGE = "Teleport ahead. A Mirror Image stays behind and bursts.",
	WARLOCK = "Lay a Demonic Circle and rush ahead. Press again while it stands to teleport back in a burst of shadow.",
	DRUID = "Pounce at the enemy ahead. Every enemy on your way bleeds.",
	DEATHKNIGHT = "Leap ahead and mark the nearest enemy where you land. If it dies while marked, a ghoul rises for you.",
	MONK = "Roll ahead, out of the press.",
	DEMONHUNTER = "Rush ahead in a streak of fel fire, and glide on.",
};
-- The dash cards' names (the server's keys).
local CARD_NAME = {
	dash_charge = "Dash: Extra Charge",
	dash_recharge = "Dash: Quick Recovery",
	dash_ward = "Dash: Evasion",
	dash_reach = "Dash: Long Stride",
	dash_fire = "Dash: Trail of Fire",
	dash_frost = "Dash: Trail of Frost",
	dash_poison = "Dash: Trail of Poison",
};

local function ClassKey()
	local _, class = UnitClass("player");
	return class or "WARRIOR";
end

local function DashName()
	if Steed() then
		return L["Divine Steed"];
	end
	if not CLASS_DASHES then
		return L["Dash"];
	end
	local d = CLASS_DASH[ClassKey()] or CLASS_DASH.WARRIOR;
	return L[d[1]];
end

-- Every class makes the same plain jump for now (survivors-server dash.rs CLASS_DASHES).
local CLASS_DASHES = false;
local JUMP_ICON = "Ability_Rogue_Sprint";

local function DashIcon()
	if Steed() then
		return ICONS .. STEED_ICON;
	end
	if not CLASS_DASHES then
		return ICONS .. JUMP_ICON;
	end
	local key = ClassKey();
	if key == "WARLOCK" and AZS_DASH and (AZS_DASH.w or 0) > 0 then
		return ICONS .. "Spell_Shadow_DemonicCircleTeleport";
	end
	local d = CLASS_DASH[key] or CLASS_DASH.WARRIOR;
	return ICONS .. d[2];
end

-- The dash state as the server last told it, and when (GetTime) it did.
AZS_DASH = { n = 0, m = 2, cd = 0, rc = 6, lg = 0, w = 0, off = 0, at = 0, k = "steed", rd = 0 };

-- The keys held now, the facing and where the hero stands go with the command (AZS_MoveKeys, this
-- client's): the server's last movement packet is stale for a dodge pressed during or right after
-- another, and the hero turns between packets.
local function Send()
	local keys, facing, x, y, z;
	if AZS_MoveKeys then
		keys, facing, x, y, z = AZS_MoveKeys();
	end
	if keys and facing and z then
		SendAddonMessage("AZSCMD", string.format("dash %d %.3f %.2f %.2f %.2f", keys, facing, x, y, z), "PARTY");
	else
		SendAddonMessage("AZSCMD", "dash", "PARTY");
	end
end

local lastPress = 0;
-- Dash now (the binding's, the button's and Shift's), a key bounce once.
function AZS_Dash()
	if AZS_DASH.off == 1 then
		return;
	end
	local now = GetTime();
	if now - lastPress < 0.15 then
		return;
	end
	lastPress = now;
	Send();
end

-- ------------------------------------------------------------ Shift

local function ShiftDashes()
	return not (AZS_Setting and AZS_Setting("dashShift") == false);
end

-- The Key Bindings window's name of the dash: Shift is no key of the table, so the name says it
-- while Shift dashes.
local function NameBinding()
	BINDING_NAME_AZS_DASH = L["Divine Steed"] .. " / " .. L["Dash"] .. (ShiftDashes() and (" (" .. L["Shift"] .. ")") or "");
end
NameBinding();

-- Whether a chat box (or any box we know) holds the keyboard.
local function Typing()
	local boxes = { _G.ChatFrameEditBox };
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		boxes[#boxes + 1] = _G["ChatFrame" .. i .. "EditBox"];
	end
	for _, box in pairs(boxes) do
		if box and box.HasFocus and box:HasFocus() then
			return true;
		end
	end
	return false;
end

-- Whether the cursor stands over the world, not over a frame a shift-click means something on.
local function OverWorld()
	local focus = GetMouseFocus and GetMouseFocus();
	return focus == nil or focus == WorldFrame;
end

local watcher = CreateFrame("Frame");
local shiftWas = false;
watcher:SetScript("OnUpdate", function()
	local down = IsShiftKeyDown() and true or false;
	if down and not shiftWas and ShiftDashes() and AZS_DASH.seen and not Typing() and OverWorld() then
		AZS_Dash();
	end
	shiftWas = down;
end);

-- ------------------------------------------------------------ The button

-- A small round button: the icon cut to a circle in the HUD's rim, the charges as little round
-- gems in an arc under it (gold while there, dark while coming back), the key on a dark tag.
local SIZE = 32;
local PIPS = 4;
local GEM = 12;
local PORTRAIT_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask";
local button = CreateFrame("Button", "AZSDashButton", UIParent);
button:SetWidth(SIZE);
button:SetHeight(SIZE);
-- to the right of AzerothSurvivorsUI's action bar; Edit Mode moves it (EditMode.lua "dash")
button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 440, 48);
button:RegisterForClicks("LeftButtonUp");
button:Hide();

button.shadow = button:CreateTexture(nil, "BACKGROUND");
button.shadow:SetTexture(PORTRAIT_MASK);
button.shadow:SetVertexColor(0, 0, 0, 0.7);
button.shadow:SetWidth(SIZE + 10);
button.shadow:SetHeight(SIZE + 10);
button.shadow:SetPoint("CENTER", button, "CENTER", 0, -1);

button.icon = button:CreateTexture("AZSDashButtonIcon", "ARTWORK");
button.icon:SetWidth(SIZE);
button.icon:SetHeight(SIZE);
button.icon:SetPoint("CENTER", button, "CENTER", 0, 0);
if AZS_IconRim then
	button.ring, button.glow = AZS_IconRim(button, button.icon, SIZE);
end

-- a soft light over the icon while the mouse is on it
button.hover = button:CreateTexture(nil, "HIGHLIGHT");
button.hover:SetTexture(PORTRAIT_MASK);
button.hover:SetBlendMode("ADD");
button.hover:SetVertexColor(1, 0.85, 0.4, 0.25);
button.hover:SetAllPoints(button.icon);

local cooldown = CreateFrame("Frame", nil, button);
button.cooldown = cooldown;
cooldown:SetAllPoints(button.icon);
cooldown:Hide();
local spinBar = LibStub and LibStub("LibSpinBar-1.0", true);
if spinBar then
	local swipe = spinBar:CreateSpinBar(nil, cooldown);
	swipe:SetPoint("CENTER", cooldown, "CENTER");
	swipe:SetSize(button.icon:GetWidth(), button.icon:GetHeight());
	swipe:SetStatusBarTexture(PORTRAIT_MASK);
	swipe:SetStatusBarColor(0, 0, 0, 0.6);
	swipe:SetSparkTexture(nil);
	swipe:SetDegreeOffset(270);
	swipe:DisableSmoothing(true);
	cooldown.swipe = swipe;
end
cooldown.time = (cooldown.swipe or cooldown):CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
cooldown.time:SetPoint("CENTER");

-- the charges: a round gem each, in a shallow arc under the button
button.pips = {};
for i = 1, PIPS do
	-- each gem in its own little frame with the same round rim as the character and friends
	-- buttons (AZS_IconRim), so hiding the frame hides the rim too
	local holder = CreateFrame("Frame", nil, button);
	holder:SetWidth(GEM);
	holder:SetHeight(GEM);
	-- a shaded sphere in greys (tools/patches/gem-texture.js), tinted by Paint
	local gem = holder:CreateTexture(nil, "ARTWORK");
	gem:SetTexture("Interface\\AddOns\\AzerothSurvivors\\Media\\gem");
	gem:SetWidth(GEM);
	gem:SetHeight(GEM);
	gem:SetPoint("CENTER", holder, "CENTER");
	if AZS_IconRim then
		AZS_IconRim(holder, gem, GEM);
	end
	gem.holder = holder;
	button.pips[i] = gem;
end

-- the key under the gems, plain text with a shadow
button.key = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
button.key:SetPoint("TOP", button, "BOTTOM", 0, -18);
button.key:SetShadowColor(0, 0, 0, 1);
button.key:SetShadowOffset(1, -1);
button.key:SetTextColor(0.85, 0.85, 0.85);

local function SetIcon(path)
	if SetPortraitToTexture then
		SetPortraitToTexture(button.icon:GetName(), path);
	else
		button.icon:SetTexture(path);
		button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	end
end

-- What Shift does in this run, by name (the Proving Grounds window says it); nil before the
-- server's first AZSDASH line or while it is off.
function AZS_ShiftName()
	if not AZS_DASH.seen or AZS_DASH.off == 1 then
		return nil;
	end
	return DashName();
end

local function KeyText()
	-- On a gamepad (Controller.lua) the key line gives way to the dash buttons' glyphs.
	if AZS_PAD and AZS_PAD.active then
		return "";
	end
	local bound = GetBindingKey and GetBindingKey("AZS_DASH");
	if ShiftDashes() then
		return bound and (L["Shift"] .. " / " .. bound) or L["Shift"];
	end
	return bound or "";
end

local heldAt;
local phase, cardsUp;
local function PaintCooldown()
	local d = AZS_DASH;
	local remaining = d.cd - ((heldAt or GetTime()) - d.at);
	if remaining > 0 and d.n < d.m then
		if cooldown.swipe then
			cooldown.swipe:SetValue(remaining / math.max(remaining, d.rc), true);
		end
		cooldown.time:SetFormattedText("%d", math.ceil(remaining));
		cooldown:Show();
	else
		cooldown:Hide();
	end
end

local function HoldCooldown()
	local hold = phase == "paused" or phase == "choosing" or cardsUp;
	if hold and not heldAt then
		heldAt = GetTime();
	elseif not hold and heldAt then
		AZS_DASH.at = AZS_DASH.at + GetTime() - heldAt;
		heldAt = nil;
	end
	PaintCooldown();
end

button:SetScript("OnUpdate", function()
	if not heldAt and cooldown:IsShown() then PaintCooldown(); end
end);

AZS.On("AZSRUN", function(msg)
	phase = AZS_Fields(msg).ph;
	HoldCooldown();
end);
AZS.On("AZSCARDS", function(msg)
	local kind = AZS_Fields(msg).kind;
	cardsUp = kind == "spell" or kind == "jewel";
	HoldCooldown();
end);

local function Paint()
	local d = AZS_DASH;
	SetIcon(DashIcon());
	local most = math.min(d.m or 2, PIPS);
	local step = GEM + 4;
	for i = 1, PIPS do
		local gem = button.pips[i];
		if i <= most then
			-- a shallow arc: the middle gems a little lower than the outer ones
			local x = (i - (most + 1) / 2) * step;
			local y = -3 - (1 - math.abs(x) / (step * 2)) * 2;
			gem.holder:ClearAllPoints();
			gem.holder:SetPoint("CENTER", button, "BOTTOM", x, y - GEM / 2);
			if i <= (d.n or 0) then
				-- a muted gold, so the full gems do not outshine the bar
				gem:SetVertexColor(0.72, 0.56, 0.2, 1);
			else
				-- a dark, cool grey: a spent gem, not a brown one
				gem:SetVertexColor(0.11, 0.11, 0.12, 1);
			end
			gem.holder:Show();
		else
			gem.holder:Hide();
		end
	end
	local empty = (d.n or 0) == 0;
	-- even ready the icon sits a little below full light, like the action bar's icons
	local shade = empty and 0.35 or 0.78;
	button.icon:SetVertexColor(shade, shade, shade);
	local key = KeyText();
	button.key:SetText(key);
	-- the swipe runs while a charge is on its way back
	PaintCooldown();
	if button.glow then
		if Steed() and (d.rd or 0) > 0 then
			-- riding: a golden rim until the line says the ride is over
			button.glow:SetVertexColor(1, 0.82, 0.3, 0.55);
			button.glow:Show();
		elseif (d.lg or 0) == 1 then
			button.glow:SetVertexColor(1, 0.5, 0, 0.55);
			button.glow:Show();
		else
			button.glow:Hide();
		end
	end
end

button:SetScript("OnClick", function()
	AZS_Dash();
end);
button:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP");
	GameTooltip:SetText(DashName(), 1, 0.82, 0);
	local d = AZS_DASH;
	GameTooltip:AddLine(string.format(L["%d of %d charges · one back every %.1f sec"], d.n or 0, d.m or 2, d.rc or 6), 0.6, 0.6, 0.6);
	if Steed() then
		GameTooltip:AddLine(L["Mount up and ride much faster for a few seconds. Your spells keep casting."], 1, 1, 1, true);
		GameTooltip:AddLine(L["Rides the mount you chose in the shop, else your class's or your people's own. Pressing again while riding does nothing, so a double tap spends one charge."], 0.8, 0.8, 0.8, true);
	elseif CLASS_DASHES then
		GameTooltip:AddLine(L[CLASS_TEXT[ClassKey()] or CLASS_TEXT.WARRIOR], 1, 1, 1, true);
	else
		GameTooltip:AddLine(L["A quick jump the way you move."], 1, 1, 1, true);
	end
	if not Steed() then
		GameTooltip:AddLine(L["Untouchable for a moment while you dash. Goes where you move, or where you face."], 0.8, 0.8, 0.8, true);
	end
	if (d.lg or 0) == 1 then
		GameTooltip:AddLine(L["Legendary dash"], 1, 0.5, 0);
	end
	GameTooltip:AddLine(string.format(L["Key: %s"], KeyText()), 0.5, 0.8, 1);
	GameTooltip:Show();
end);
button:SetScript("OnLeave", function()
	GameTooltip:Hide();
end);

-- ------------------------------------------------------------ The server's lines

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("UPDATE_BINDINGS");
events:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		heldAt, phase, cardsUp = nil, nil, nil;
		AZS_DASH.seen = nil;
		-- a choice the addon's load moved out of AZS_SETTINGS (Settings.lua) is read by now
		NameBinding();
		button:Hide();
		-- the button to its place (Edit Mode's, or the default by the action bar)
		if AZS_ApplyPlaces then
			AZS_ApplyPlaces();
		end
		return;
	end
	if event == "UPDATE_BINDINGS" then
		if button:IsShown() then
			Paint();
		end
		return;
	end
end);

-- a hero dodged: their model plays its Dodge (anim 30) here, past the combat gate that drops
-- one-shot emotes (survivors-server dash.rs `jump`)
AZS.On("AZSDODGE", function(msg)
	if AZS_PlayAnim and msg and msg ~= "" then
		AZS_PlayAnim(msg, 30);
	end
end);

AZS.On("AZSDASH", function(msg)
	local f = AZS_Fields(msg);
	local d = AZS_DASH;
	d.off = tonumber(f.off) or 0;
	d.n = tonumber(f.n) or d.n;
	d.m = tonumber(f.m) or d.m;
	d.cd = tonumber(f.cd) or 0;
	d.rc = tonumber(f.rc) or d.rc;
	d.lg = tonumber(f.lg) or 0;
	d.w = tonumber(f.w) or 0;
	-- a server before the steed sends no k: its Shift is the dash
	d.k = f.k or "dash";
	d.rd = tonumber(f.rd) or 0;
	d.at = GetTime();
	if heldAt then heldAt = d.at; end
	d.seen = true;
	if d.off == 1 then
		button:Hide();
		return;
	end
	Paint();
	button:Show();
end);

AZS.On("AZSEND", function()
	button:Hide();
end);

-- ------------------------------------------------------------ The cards

-- A dash card on the level-up cards (Cards.lua FillCards): its own name and notes; the
-- tip (AZSCARDTIP) is what it does.
function AZS_DashCard(b, c)
	local key = c and c.key or "";
	if string.sub(key, 1, 5) ~= "dash_" then
		return;
	end
	local name;
	if key == "dash_legend" then
		name = string.format(L["Legendary %s"], DashName());
	else
		name = L[CARD_NAME[key] or "Dash"];
	end
	local color = string.match(b.title:GetText() or "", "^|c(%x%x%x%x%x%x%x%x)") or "ffffffff";
	b.title:SetText("|c" .. color .. name .. "|r");
	b.sub:SetText(L["Dash upgrade"]);
	b.note:SetText(L["Improves your dash · takes no spell slot"]);
end

-- ------------------------------------------------------------ /azsdash

SLASH_AZSDASH1 = "/azsdash";
SlashCmdList["AZSDASH"] = function(arg)
	arg = string.lower(arg or "");
	if arg == "shift off" or arg == "noshift" then
		AZS_SetSetting("dashShift", false);
	elseif arg == "shift on" or arg == "shift" then
		AZS_SetSetting("dashShift", true);
	else
		AZS_Dash();
		return;
	end
	NameBinding();
	DEFAULT_CHAT_FRAME:AddMessage(ShiftDashes() and L["Shift dashes."] or L["Shift no longer dashes; bind a key to Dash in the Key Bindings."]);
	if button:IsShown() then
		Paint();
	end
end;

-- The key line turns into the pad's glyphs (A and RT) while a gamepad is in use (Controller.lua)
-- and back; the client's FontStrings draw no inline textures, so the glyphs are a row of their own.
if AZS_PAD then
	button.padGlyphs = CreateFrame("Frame", nil, button);
	button.padGlyphs:SetHeight(20);
	button.padGlyphs:SetFrameLevel(button:GetFrameLevel() + 5);
	button.padGlyphs:Hide();
	AZS_PAD.OnDevice(function(active)
		local g = button.padGlyphs;
		if active then
			g:SetWidth(AZS_PAD.GlyphRow(g, { { "A" }, { "RT" } }, 20, 10, 2));
			g:ClearAllPoints();
			g:SetPoint("CENTER", button.key, "CENTER", 0, 0);
			g:Show();
		else
			g:Hide();
		end
		if button:IsShown() then
			Paint();
		end
	end);
end
