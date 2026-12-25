-- The goblin treasury (AZSVAULT: st, left, secs, got, of; the server's `game/vault.rs`): a short
-- entry sequence while the rift's countdown runs (the screen goes dark gold, a loading bar fills
-- and the horde is swapped for the goblins behind it), then a gold timer bar under the boss bar
-- for as long as the treasury stands, with the goblins caught. Both stages also turn the world
-- gold through `azsVaultActive` (the engine's treasury mood).

AZS_VAULT = {};
local L = AZS_L;

local COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_02";
local BAR_TEXTURE = IsAddOnLoaded("AzerothSurvivorsUI") and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\nameplate_bar"
	or "Interface\\TargetingFrame\\UI-StatusBar";
local GOLD = { 1, 0.78, 0.18 };
local DEEP = { 0.16, 0.09, 0.0 };
local URGENT = { 1, 0.35, 0.15 };
-- The entry sequence's fades, seconds, and the timer bar's warning from these seconds on. A
-- countdown that stops (in co-op a hero stepped out of the portal) fades the veil quicker.
local FADE_IN, HOLD, FADE_OUT = 0.3, 0.15, 0.5;
local CANCEL_HOLD, CANCEL_FADE = 0.6, 0.4;
local WARN = 10;
-- The coins drifting down the veil.
local DRIFT_COINS = 12;

-- Easing for the veil's tweens, `x` from 0 to 1.
local function Clamp01(x)
	if x < 0 then
		return 0;
	elseif x > 1 then
		return 1;
	end
	return x;
end

local function EaseOut(x)
	local u = 1 - Clamp01(x);
	return 1 - u * u * u;
end

local function EaseIn(x)
	x = Clamp01(x);
	return x * x * x;
end

local function Smooth(x)
	x = Clamp01(x);
	return x * x * (3 - 2 * x);
end

-- Past 1 a little, then back: the coin pops in.
local function EaseOutBack(x)
	local u = Clamp01(x) - 1;
	return 1 + 2.7 * u * u * u + 1.7 * u * u;
end

local function Font(fs, size, fallback)
	local object = _G["AzeriteFont" .. size .. "Outline"];
	fs:SetFontObject(object or fallback);
	fs:SetShadowOffset(0, 0);
end

local function Clock(secs)
	secs = math.max(0, math.ceil(secs));
	return string.format("%d:%02d", math.floor(secs / 60), secs % 60);
end

-- Whether the server's clock for the stage runs: the Game Menu holds both stages, the level-up
-- cards hold the treasury but not the countdown into it (`tick_arena` in `game.rs`).
local function StageRuns()
	local ph = AZS_RUN and AZS_RUN.ph;
	return ph == "playing" or (ph == "choosing" and AZS_VAULT.st == "enter");
end

-- The seconds left in the stage now, run on from the line's `left` at its arrival. While the run
-- holds, the clock holds with it (it used to run down to 0:00 behind the Game Menu).
local function Left()
	local now = GetTime();
	if not StageRuns() then
		AZS_VAULT.held = AZS_VAULT.held or now;
	elseif AZS_VAULT.held then
		AZS_VAULT.at = (AZS_VAULT.at or now) + (now - AZS_VAULT.held);
		AZS_VAULT.held = nil;
	end
	local left = tonumber(AZS_VAULT.left) or 0;
	return math.max(0, left - ((AZS_VAULT.held or now) - (AZS_VAULT.at or now)));
end

---------------------------------------------------------------------------------------------------
-- The entry sequence: a full-screen veil, dark at the centre band and gold at the edges.

local veil = CreateFrame("Frame", "AZSVaultVeil", UIParent);
veil:SetAllPoints(UIParent);
veil:SetFrameStrata("FULLSCREEN");
veil:EnableMouse(false);
veil:Hide();

local dark = veil:CreateTexture(nil, "BACKGROUND");
dark:SetAllPoints(veil);
dark:SetTexture(DEEP[1], DEEP[2], DEEP[3], 0.92);

local glowTop = veil:CreateTexture(nil, "BORDER");
glowTop:SetPoint("TOPLEFT", veil, "TOPLEFT", 0, 0);
glowTop:SetPoint("TOPRIGHT", veil, "TOPRIGHT", 0, 0);
glowTop:SetHeight(260);
glowTop:SetTexture(1, 1, 1, 1);
glowTop:SetGradientAlpha("VERTICAL", GOLD[1], GOLD[2], GOLD[3], 0, GOLD[1], GOLD[2], GOLD[3], 0.55);

local glowBottom = veil:CreateTexture(nil, "BORDER");
glowBottom:SetPoint("BOTTOMLEFT", veil, "BOTTOMLEFT", 0, 0);
glowBottom:SetPoint("BOTTOMRIGHT", veil, "BOTTOMRIGHT", 0, 0);
glowBottom:SetHeight(260);
glowBottom:SetTexture(1, 1, 1, 1);
glowBottom:SetGradientAlpha("VERTICAL", GOLD[1], GOLD[2], GOLD[3], 0.55, GOLD[1], GOLD[2], GOLD[3], 0);

-- A few coins drifting down the veil, swaying, each its own size and pace; round like the big one.
local drift = {};
for i = 1, DRIFT_COINS do
	local name = "AZSVaultDrift" .. i;
	local tex = veil:CreateTexture(name, "ARTWORK");
	if SetPortraitToTexture then
		SetPortraitToTexture(name, COIN_ICON);
	else
		tex:SetTexture(COIN_ICON);
		tex:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	end
	drift[i] = { tex = tex };
end

-- A coin starts again above the top (or anywhere on the screen, `anywhere`, as the veil opens).
local function DropCoin(c, anywhere)
	local h = UIParent:GetHeight();
	c.x = math.random();
	c.y = anywhere and math.random() * h or h + 20 + math.random() * 120;
	c.speed = 40 + math.random() * 70;
	c.sway = 6 + math.random() * 18;
	c.phase = math.random() * 6.28;
	local size = 14 + math.random() * 18;
	c.tex:SetWidth(size);
	c.tex:SetHeight(size);
	c.tex:SetAlpha(0.25 + math.random() * 0.4);
end

-- The coin, round in a ring like the cards' icons, on a slow burst of gold light.
local COIN_SIZE = 84;
local coinFrame = CreateFrame("Frame", nil, veil);
coinFrame:SetWidth(COIN_SIZE);
coinFrame:SetHeight(COIN_SIZE);
coinFrame:SetPoint("BOTTOM", veil, "CENTER", 0, 78);

local burst = veil:CreateTexture(nil, "ARTWORK");
burst:SetTexture("Interface\\Cooldown\\star4");
burst:SetBlendMode("ADD");
burst:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]);
burst:SetPoint("CENTER", coinFrame, "CENTER", 0, 0);

local coin = coinFrame:CreateTexture("AZSVaultCoin", "ARTWORK");
coin:SetWidth(COIN_SIZE);
coin:SetHeight(COIN_SIZE);
coin:SetPoint("CENTER", coinFrame, "CENTER", 0, 0);
if SetPortraitToTexture then
	SetPortraitToTexture("AZSVaultCoin", COIN_ICON);
else
	coin:SetTexture(COIN_ICON);
	coin:SetTexCoord(0.08, 0.92, 0.08, 0.92);
end
if AZS_IconRim then
	local ring = AZS_IconRim(coinFrame, coin, COIN_SIZE);
	ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]);
end

local title = veil:CreateFontString(nil, "OVERLAY");
Font(title, 34, GameFontNormalHuge);
title:SetPoint("TOP", coinFrame, "BOTTOM", 0, -26);
title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
title:SetShadowColor(0, 0, 0, 1);
title:SetShadowOffset(2, -2);
title:SetText(L["THE GOBLIN TREASURY"]);

-- Thin gold lines either side of the title, fading outward.
local function Flourish(side)
	local line = veil:CreateTexture(nil, "OVERLAY");
	line:SetHeight(2);
	line:SetWidth(180);
	line:SetTexture(1, 1, 1, 1);
	if side == "LEFT" then
		line:SetPoint("RIGHT", title, "LEFT", -18, 0);
		line:SetGradientAlpha("HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0, GOLD[1], GOLD[2], GOLD[3], 0.9);
	else
		line:SetPoint("LEFT", title, "RIGHT", 18, 0);
		line:SetGradientAlpha("HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.9, GOLD[1], GOLD[2], GOLD[3], 0);
	end
end
Flourish("LEFT");
Flourish("RIGHT");

local subtitle = veil:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
Font(subtitle, 16, GameFontHighlight);
subtitle:SetPoint("TOP", title, "BOTTOM", 0, -12);
subtitle:SetTextColor(0.95, 0.9, 0.78);
subtitle:SetText(L["The horde is held in the rift. Catch every treasure goblin before they escape!"]);

-- The loading bar in the boss bar's look (AzerothSurvivorsUI lends it), its words on it; else a
-- plain bar with the words under it. Built when first shown, so the interface's look is ready.
local loadingHolder = CreateFrame("Frame", nil, veil);
loadingHolder:SetWidth(360);
loadingHolder:SetHeight(12);
loadingHolder:SetPoint("TOP", subtitle, "BOTTOM", 0, -40);
local loading, loadingText, spark;

-- A shine riding the bar's filling head, over the bar.
local function BuildSpark()
	local front = CreateFrame("Frame", nil, loading);
	front:SetAllPoints(loading);
	front:SetFrameLevel(loading:GetFrameLevel() + 5);
	spark = front:CreateTexture(nil, "OVERLAY");
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark");
	spark:SetBlendMode("ADD");
	spark:SetVertexColor(1, 0.92, 0.6);
	spark:SetWidth(28);
	spark:SetHeight(math.max(30, (loading:GetHeight() or 12) * 2.6));
end

local function BuildLoading()
	if loading then
		return;
	end
	if AZS_BuildBossStyleBar then
		local ok, bar, label = pcall(AZS_BuildBossStyleBar, loadingHolder, GOLD);
		if ok and bar then
			loading, loadingText = bar, label;
			BuildSpark();
			return;
		end
	end
	loading = CreateFrame("StatusBar", nil, loadingHolder);
	loading:SetAllPoints(loadingHolder);
	loading:SetStatusBarTexture(BAR_TEXTURE);
	loading:SetStatusBarColor(GOLD[1], GOLD[2], GOLD[3]);
	loading:SetMinMaxValues(0, 1);
	local bg = loading:CreateTexture(nil, "BACKGROUND");
	bg:SetPoint("TOPLEFT", loading, "TOPLEFT", -2, 2);
	bg:SetPoint("BOTTOMRIGHT", loading, "BOTTOMRIGHT", 2, -2);
	bg:SetTexture(0, 0, 0, 0.8);
	loadingText = loading:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
	loadingText:SetPoint("TOP", loading, "BOTTOM", 0, -6);
	BuildSpark();
end

-- The veil's own clock: `since` the sequence began (its pieces come in one after another), `out`
-- seconds into its fade once the treasury stands or the countdown stopped (nil before),
-- `cancel` whether it stopped, `base` the veil's alpha it faded in from, `bar` the bar shown.
local seq = { since = 0, fade = 0, out = nil, cancel = false, base = 0, from = 1, bar = 0 };

-- A piece coming in `delay` seconds into the sequence: eased alpha and slide.
local function Intro(delay)
	return EaseOut((seq.since - delay) / 0.45);
end

local function StartVeil()
	BuildLoading();
	-- Back in while the veil still fades (a countdown stopped and began again): on from there.
	local again = veil:IsShown();
	seq.base = again and veil:GetAlpha() or 0;
	seq.since, seq.fade, seq.out, seq.cancel = again and 1 or 0, 0, nil, false;
	seq.bar = 0;
	veil:SetAlpha(seq.base);
	loading:SetValue(0, true);
	loadingText:SetText(L["Stepping through the rift..."]);
	if not again then
		for i = 1, DRIFT_COINS do
			DropCoin(drift[i], true);
		end
	end
	veil:Show();
	pcall(PlaySound, "ReadyCheck");
end

local function EndVeil()
	if veil:IsShown() and not seq.out then
		seq.out, seq.cancel, seq.from = 0, false, veil:GetAlpha();
		loadingText:SetText(L["Go!"]);
		pcall(PlaySound, "LOOTWINDOWCOINSOUND");
	end
end

-- The countdown stopped before the treasury (in co-op someone stepped out of the portal): the
-- veil says so and fades quickly; the server's banner tells who is missing.
local function CancelVeil()
	if veil:IsShown() and not seq.out then
		seq.out, seq.cancel, seq.from = 0, true, veil:GetAlpha();
		loadingText:SetText(L["Everyone must stand in the portal..."]);
	elseif not seq.out then
		veil:Hide();
	end
end

veil:SetScript("OnUpdate", function(self, elapsed)
	seq.since, seq.fade = seq.since + elapsed, seq.fade + elapsed;
	local t = GetTime();
	-- the coin pops in, bobs gently, the light behind it breathes
	local pop = 0.55 + 0.45 * EaseOutBack((seq.since - 0.05) / 0.5);
	coinFrame:SetScale(math.max(0.05, pop));
	coinFrame:SetPoint("BOTTOM", veil, "CENTER", 0, (78 + 4 * math.sin(t * 2)) / math.max(0.05, pop));
	local breath = 0.5 + 0.5 * math.sin(t * 1.6);
	local flare = 0;
	if seq.out and not seq.cancel then
		flare = EaseOut(seq.out / 0.5) * (1 - Smooth((seq.out - 0.3) / (HOLD + FADE_OUT)));
	end
	burst:SetWidth(COIN_SIZE * (2.6 + 0.4 * breath + 3 * flare));
	burst:SetHeight(COIN_SIZE * (2.6 + 0.4 * breath + 3 * flare));
	burst:SetAlpha(math.min(1, 0.45 + 0.35 * breath + 0.4 * flare));
	-- the title slides up into place, the words and the bar after it
	local a = Intro(0.1);
	title:SetAlpha(a);
	title:SetPoint("TOP", coinFrame, "BOTTOM", 0, -26 - 18 * (1 - a));
	a = Intro(0.25);
	subtitle:SetAlpha(a);
	subtitle:SetPoint("TOP", title, "BOTTOM", 0, -12 - 10 * (1 - a));
	loadingHolder:SetAlpha(Intro(0.4));
	-- the coins drift down
	local w = self:GetWidth();
	for i = 1, DRIFT_COINS do
		local c = drift[i];
		c.y = c.y - c.speed * elapsed;
		if c.y < -40 then
			DropCoin(c, false);
		end
		c.tex:SetPoint("CENTER", self, "BOTTOMLEFT", c.x * w + c.sway * math.sin(t * 1.3 + c.phase), c.y);
	end
	-- the bar fills smoothly with the countdown, toward the end at "Go!"
	local target;
	if seq.out then
		target = seq.cancel and 0 or 1;
	else
		local secs = tonumber(AZS_VAULT.secs) or 1;
		target = Smooth(1 - Left() / math.max(0.1, secs));
	end
	seq.bar = seq.bar + (target - seq.bar) * math.min(1, elapsed * 12);
	loading:SetValue(seq.bar, true);
	if spark then
		local bw = loading:GetWidth() or 0;
		if seq.bar > 0.01 and seq.bar < 0.995 and bw > 0 then
			spark:SetPoint("CENTER", loading, "LEFT", bw * seq.bar, 0);
			spark:SetAlpha(0.7 + 0.3 * math.sin(t * 9));
			spark:Show();
		else
			spark:Hide();
		end
	end
	if seq.out then
		seq.out = seq.out + elapsed;
		local hold, out = HOLD, FADE_OUT;
		if seq.cancel then
			hold, out = CANCEL_HOLD, CANCEL_FADE;
		end
		local fade = (seq.out - hold) / out;
		if fade >= 1 then
			self:Hide();
			seq.out, seq.cancel = nil, false;
			return;
		end
		self:SetAlpha(seq.from * (1 - EaseIn(fade)));
		return;
	end
	self:SetAlpha(seq.base + (1 - seq.base) * EaseOut(seq.fade / FADE_IN));
end);

---------------------------------------------------------------------------------------------------
-- The timer bar under the boss bar while the treasury stands: the time left draining, the goblins
-- caught on it. In the boss bar's look (AzerothSurvivorsUI lends it), else a plain bar.

local timer = CreateFrame("Frame", "AZSVaultTimer", UIParent);
timer:SetWidth(260);
timer:SetHeight(16);
timer:SetFrameStrata("LOW");
timer:Hide();

local timerBar, timerText, timerGlow, timerIcon;

-- Built when first shown, so the interface addon's look is ready.
local function BuildTimer()
	if timerBar then
		return;
	end
	local front, texture = timer, BAR_TEXTURE;
	if AZS_BuildBossStyleBar then
		local ok, bar, label, overlay, tex = pcall(AZS_BuildBossStyleBar, timer, GOLD);
		if ok and bar then
			timerBar, timerText, front, texture = bar, label, overlay, tex or BAR_TEXTURE;
		end
	end
	if not timerBar then
		timerBar = CreateFrame("StatusBar", nil, timer);
		timerBar:SetAllPoints(timer);
		timerBar:SetStatusBarTexture(BAR_TEXTURE);
		timerBar:SetStatusBarColor(GOLD[1], GOLD[2], GOLD[3]);
		timerBar:SetMinMaxValues(0, 1);
		local bg = timerBar:CreateTexture(nil, "BACKGROUND");
		bg:SetPoint("TOPLEFT", timerBar, "TOPLEFT", -2, 2);
		bg:SetPoint("BOTTOMRIGHT", timerBar, "BOTTOMRIGHT", 2, -2);
		bg:SetTexture(0, 0, 0, 0.8);
		timerText = timerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
		timerText:SetPoint("CENTER", timerBar, "CENTER", 0, 0);
		front = timerBar;
	end
	-- a goblin caught: the bar glows gold
	timerGlow = front:CreateTexture(nil, "ARTWORK");
	timerGlow:SetTexture(texture);
	timerGlow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]);
	timerGlow:SetBlendMode("ADD");
	timerGlow:SetAllPoints(timerBar);
	timerGlow:SetAlpha(0);
	timerIcon = front:CreateTexture("AZSVaultTimerCoin", "OVERLAY");
	if SetPortraitToTexture then
		SetPortraitToTexture("AZSVaultTimerCoin", COIN_ICON);
	else
		timerIcon:SetTexture(COIN_ICON);
		timerIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	end
	timerIcon:SetWidth(26);
	timerIcon:SetHeight(26);
	-- at the bar's right end, as the boss bar's skull sits on its own, clear of the centred text
	timerIcon:SetPoint("CENTER", timerBar, "RIGHT", 4, 0);
end

-- Under the boss bar (AzerothSurvivorsUI's, wherever the edit mode put it), else under the run bar.
local function PlaceTimer()
	timer:ClearAllPoints();
	local boss = _G["AzerothSurvivorsSurvivorsBossBar"];
	if boss and boss:IsShown() then
		timer:SetPoint("TOP", boss, "CENTER", 0, -36);
	elseif AZSHudFrame then
		timer:SetPoint("TOP", AZSHudFrame, "BOTTOM", 0, -8);
	else
		timer:SetPoint("TOP", UIParent, "TOP", 0, -110);
	end
end

local glowLeft = 0;
-- The anchor and the text every TEXT_TICK seconds (the clock shows whole seconds), the bar, the
-- pulse and the glow every frame. TUNE
local TEXT_TICK, textWait = 0.1, 0;
timer:SetScript("OnUpdate", function(self, elapsed)
	local left = Left();
	local secs = math.max(0.1, tonumber(AZS_VAULT.secs) or 1);
	timerBar:SetValue(left / secs, true);
	textWait = textWait - elapsed;
	if textWait <= 0 then
		textWait = TEXT_TICK;
		PlaceTimer();
		local got, of = tonumber(AZS_VAULT.got) or 0, tonumber(AZS_VAULT.of) or 0;
		timerText:SetText(string.format(L["Goblin Treasury   %d / %d   %s"], got, of, Clock(left)));
	end
	if left <= WARN then
		local pulse = 0.5 + 0.5 * math.sin(GetTime() * 8);
		timerBar:SetStatusBarColor(GOLD[1] + (URGENT[1] - GOLD[1]) * pulse, GOLD[2] + (URGENT[2] - GOLD[2]) * pulse,
			GOLD[3] + (URGENT[3] - GOLD[3]) * pulse);
	else
		timerBar:SetStatusBarColor(GOLD[1], GOLD[2], GOLD[3]);
	end
	if glowLeft > 0 then
		glowLeft = glowLeft - elapsed;
		timerGlow:SetAlpha(math.max(0, glowLeft / 0.6) * 0.8);
	end
end);

---------------------------------------------------------------------------------------------------

local function SetMood(on)
	local v = on and "1" or "0";
	if GetCVar("azsVaultActive") ~= v then
		SetCVar("azsVaultActive", v);
	end
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	-- No treasury until the server says so (its sync sends the stage again).
	AZS_VAULT = {};
	SetMood(false);
	veil:Hide();
	timer:Hide();
end);
-- The hold is marked each frame even while the bar and the veil are hidden (the interface hidden).
events:SetScript("OnUpdate", function()
	if AZS_VAULT.st == "enter" or AZS_VAULT.st == "open" then
		Left();
	end
end);

AZS.On("AZSEND", function()
	AZS_VAULT = {};
	SetMood(false);
	veil:Hide();
	timer:Hide();
end);

AZS.On("AZSVAULT", function(msg)
	local was = AZS_VAULT.st;
	local lastGot = tonumber(AZS_VAULT.got) or 0;
	AZS_VAULT = AZS_Fields(msg);
	AZS_VAULT.at = GetTime();
	local st = AZS_VAULT.st;
	if st == "enter" then
		SetMood(true);
		timer:Hide();
		if was ~= "enter" then
			StartVeil();
		end
	elseif st == "open" then
		SetMood(true);
		EndVeil();
		BuildTimer();
		PlaceTimer();
		-- the line's count and clock on the next frame
		textWait = 0;
		timer:Show();
		if was == "open" and (tonumber(AZS_VAULT.got) or 0) > lastGot then
			glowLeft = 0.6;
		end
	else
		SetMood(false);
		if was == "enter" then
			-- the countdown stopped short of the treasury: the veil fades out on its own
			CancelVeil();
		else
			veil:Hide();
		end
		timer:Hide();
	end
end);
