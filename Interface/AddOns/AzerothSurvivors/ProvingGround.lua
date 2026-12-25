-- The Proving Grounds window (the server's `game/proving.rs`, the "proving" game mode): every
-- spell of the class, every ring and trinket, every amulet and every legendary, free to take at
-- any time, and the class's talent trees, free to spend. A left click takes a piece (or a spell,
-- or its next rank; again: it grows), a right click takes it off. The rarity row sets what a pick
-- comes at. The side column holds the field: levels, the horde on call, the training dummies, an
-- elite, clearing the field, the damage meter and starting over.
--
-- The server sends AZSPG lines after every change:
-- `st;horde=;rar=;lvl=;sl=;slm=;dum=;boss=;tal=b<build>;tmax=`, then `sp~key~spell~rank~haslegend`,
-- `jw~id~slot~icon~name~text~picks`, `am~id~rarity~icon~name~text~rank`,
-- `lg~id~spell~icon~name~text~rank`, and `end`; and each second AZSPGDPS `dps=;total=;secs=` for
-- the damage the dummies took. The window answers with "AZSCMD pg <verb> ...". A button at the top
-- of the screen opens it, as /pg does; it opens by itself the first time a run in the mode starts.
--
-- The talent tab draws the class's trees as three flat rows of tiles, one row a tree, its talents
-- left to right in tier order (AZS_TALENT_TREES, Talents/*.lua: copies of the hero
-- menu's files, kept equal by a server test). Points are spent here first and go to the server
-- with Apply (`pg talents <build>`): the field starts anew with the build, the picks kept.
--
-- The simulation tab runs a whole run on the field for balancing (`pg sim <minute> <fresh>`, `pg sim
-- stop`, `pg minute <n>`, `pg hurt|auto on|off`, `pg speed <n>`): waves, elites, bosses and events
-- come as in a standard run. The server sends AZSPGSIM lines each second: `live;on=;t=;from=;fresh=;
-- lvl=;kills=;dealt=;taken=;hp=;hpm=;foes=;hurt=;auto=;spd=;last=`, `boss~i~name~minute~state~came~
-- fell`, `res~outcome~from~to~fresh~level~kills~dealt~taken~<fell:fight or ->,...`, and `end`.

local L = AZS_L;
BINDING_NAME_AZS_PROVING = L["Proving Grounds"];

local WIDTH, HEIGHT = 980, 640;
local SIDE = 220;
local TAB_STEP = 30;
local TILE_W, TILE_H, TILE_ICON, TILE_GAP = 80, 86, 42, 6;
local PER_ROW, ROWS = 8, 5;
local ROW_POINTS = 5;
-- A tree's hub takes this many points, the tree's first, before any of its talents; they count in
-- the tree toward every tier (the run's HUB_POINTS in talents.rs, the hero menu's LO.HUB).
local HUB_POINTS = 1;

-- The card rarities' colours and names (the packs' cards.toml, through Generated/Content.lua).
local RARITY_COLOR = AZS_GEN.rarityRgb;
local RARITY_NAMES = {};
for i, r in pairs(AZS_GEN.rarities) do
	RARITY_NAMES[i] = r.name;
end
local GOLD = { 1, 0.82, 0 };
local NORMAL = { 229 / 255, 178 / 255, 38 / 255 };
local TITLE = { 255 / 255, 234 / 255, 137 / 255 };
local OFFWHITE = { 210 / 255, 210 / 255, 210 / 255 };
local GRAY = { 128 / 255, 128 / 255, 128 / 255 };
local DIM = { 0.38, 0.38, 0.4 };
local GREEN = { 0.25, 1, 0.3 };
local ORANGE = { 1, 0.5, 0.1 };
local RED = { 1, 0.3, 0.25 };
local ACCENT = { 0.55, 0.42, 0.85 };
local WHITE8 = "Interface\\Buttons\\WHITE8X8";

local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BACKDROP = HAS_AZERITE and {
	bgFile = WHITE8,
	edgeFile = "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip", edgeSize = 32, tile = true,
	insets = { left = 8, right = 8, top = 16, bottom = 16 },
} or {
	bgFile = WHITE8,
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, tile = true,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
};
local INSET_X, INSET_Y = BACKDROP.insets.left, BACKDROP.insets.top;

-- What the server last told: the state, the four lists, the damage.
AZS_PG = { active = false, st = {}, spells = {}, jewels = {}, amulets = {}, legends = {}, dps = {},
	sim = { live = {}, bosses = {}, results = {} } };
AZS_PG.build = { gear = {}, sets = {}, perks = {}, companions = {}, racials = {}, training = {} };
local incoming, incomingSim;

local function Send(command)
	SendAddonMessage("AZSCMD", "pg " .. command, "PARTY");
end

local function Font(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

local function Text(parent, size, fallback, color)
	local fs = parent:CreateFontString(nil, "OVERLAY");
	Font(fs, size, fallback);
	fs:SetTextColor(color[1], color[2], color[3]);
	fs:SetJustifyH("LEFT");
	return fs;
end

local function Solid(parent, layer, r, g, b, a)
	local t = parent:CreateTexture(nil, layer);
	t:SetTexture(WHITE8);
	t:SetVertexColor(r, g, b, a or 1);
	return t;
end

-- A one-pixel frame round `f` (a texture per side), coloured by Edge().
local function Border(f, layer)
	local e = {};
	for i = 1, 4 do
		e[i] = f:CreateTexture(nil, layer or "BORDER");
		e[i]:SetTexture(WHITE8);
	end
	e[1]:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0);
	e[1]:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0);
	e[1]:SetHeight(1);
	e[2]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0);
	e[2]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0);
	e[2]:SetHeight(1);
	e[3]:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0);
	e[3]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0);
	e[3]:SetWidth(1);
	e[4]:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0);
	e[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0);
	e[4]:SetWidth(1);
	return e;
end

local function Edge(e, c, a)
	for _, texture in ipairs(e) do
		texture:SetVertexColor(c[1], c[2], c[3], a or 1);
	end
end

local function Shown(region, on)
	if on then
		region:Show();
	else
		region:Hide();
	end
end

local Number = AZS.Short;

local function Clock(secs)
	secs = math.floor(tonumber(secs) or 0);
	return string.format("%d:%02d", math.floor(secs / 60), secs % 60);
end

local function Icon(name)
	if not name or name == "" then
		return "Interface\\Icons\\INV_Misc_QuestionMark";
	end
	if string.find(name, "\\", 1, true) then
		return name;
	end
	return "Interface\\Icons\\" .. name;
end

local function SpellIcon(id)
	local _, _, icon = GetSpellInfo(tonumber(id) or 0);
	return icon or "Interface\\Icons\\INV_Misc_QuestionMark";
end

local function Desaturate(tex, on)
	if tex.SetDesaturated then
		tex:SetDesaturated(on);
	end
	local v = on and 0.6 or 1;
	tex:SetVertexColor(v, v, v);
end

-- ------------------------------------------------------------ Buttons

local function PaintButton(b)
	local enabled = b:IsEnabled() and b:IsEnabled() ~= 0;
	local c = not enabled and GRAY or (b.hover or b.on) and TITLE or OFFWHITE;
	if b.color then
		c = b.color;
	end
	b.text:SetTextColor(c[1], c[2], c[3]);
	local tint = b.tint or { 1, 1, 1 };
	local shade = b.on and 0.3 or (b.hover and enabled) and 0.2 or 0.09;
	b.ground:SetVertexColor(shade * tint[1] + 0.02, shade * tint[2] + 0.02, shade * tint[3] + 0.03, 0.95);
	local edge = b.on and (b.color or GOLD) or b.hover and { 0.55, 0.5, 0.35 } or { 0.24, 0.23, 0.26 };
	Edge(b.edge, edge, b.on and 0.9 or 1);
end

local function FlatButton(parent, label, width, height, onClick, size)
	local b = CreateFrame("Button", nil, parent);
	b:SetWidth(width);
	b:SetHeight(height);
	b:RegisterForClicks("LeftButtonUp");
	b.ground = Solid(b, "BACKGROUND", 0.1, 0.1, 0.1);
	b.ground:SetAllPoints(b);
	b.shine = b:CreateTexture(nil, "BORDER");
	b.shine:SetTexture(WHITE8);
	b.shine:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1);
	b.shine:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1);
	b.shine:SetHeight(math.floor(height / 2));
	if b.shine.SetGradientAlpha then
		b.shine:SetGradientAlpha("VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.06);
	else
		b.shine:SetVertexColor(1, 1, 1, 0.03);
	end
	b.edge = Border(b, "ARTWORK");
	b.text = Text(b, size or 13, GameFontHighlightSmall, OFFWHITE);
	b.text:SetJustifyH("CENTER");
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0);
	b.text:SetText(label);
	b:SetScript("OnEnter", function(self)
		self.hover = true;
		PaintButton(self);
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP");
			GameTooltip:SetText(self.tip, 1, 1, 1, 1, true);
			GameTooltip:Show();
		end
	end);
	b:SetScript("OnLeave", function(self)
		self.hover = nil;
		PaintButton(self);
		GameTooltip:Hide();
	end);
	b:SetScript("OnClick", onClick);
	PaintButton(b);
	return b;
end

-- ------------------------------------------------------------ The window

local frame = CreateFrame("Frame", "AZSProvingGround", UIParent);
frame:SetWidth(WIDTH);
frame:SetHeight(HEIGHT);
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 30);
-- Above the level-up cards (DIALOG), so the window stays usable while they are up.
frame:SetFrameStrata("FULLSCREEN_DIALOG");
frame:SetMovable(true);
frame:SetClampedToScreen(true);
frame:EnableMouse(true);
frame:SetBackdrop(BACKDROP);
frame:SetBackdropColor(0.025, 0.025, 0.035, 0.97);
frame:Hide();
table.insert(UISpecialFrames, "AZSProvingGround");

-- The inner area the parts sit in.
local inner = CreateFrame("Frame", nil, frame);
inner:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET_X, -INSET_Y);
inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET_X, INSET_Y);

-- A soft glow of the mode's colour from the top.
local glow = inner:CreateTexture(nil, "BACKGROUND");
glow:SetTexture(WHITE8);
glow:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0);
glow:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, 0);
glow:SetHeight(150);
if glow.SetGradientAlpha then
	glow:SetGradientAlpha("VERTICAL", ACCENT[1], ACCENT[2], ACCENT[3], 0, ACCENT[1], ACCENT[2], ACCENT[3], 0.16);
else
	glow:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.06);
end

-- ------------------------------------------------------------ The head

local head = CreateFrame("Frame", nil, inner);
head:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0);
head:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, 0);
head:SetHeight(70);
head:EnableMouse(true);
head:RegisterForDrag("LeftButton");
head:SetScript("OnDragStart", function()
	frame:StartMoving();
end);
head:SetScript("OnDragStop", function()
	frame:StopMovingOrSizing();
end);

local crest = CreateFrame("Frame", nil, head);
crest:SetWidth(46);
crest:SetHeight(46);
crest:SetPoint("LEFT", head, "LEFT", 16, -2);
crest.icon = crest:CreateTexture(nil, "ARTWORK");
crest.icon:SetAllPoints(crest);
crest.icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance");
crest.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
Edge(Border(crest, "OVERLAY"), GOLD, 0.8);

local title = Text(head, 24, GameFontNormalLarge, NORMAL);
title:SetPoint("TOPLEFT", crest, "TOPRIGHT", 12, 2);
title:SetText(L["Proving Grounds"]);
local subtitle = Text(head, 12, GameFontHighlightSmall, GRAY);
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -5);
subtitle:SetText(L["A practice field: everything is free to pick, nothing is kept."]);

local close = CreateFrame("Button", nil, head);
close:SetFrameLevel(head:GetFrameLevel() + 5);
close:RegisterForClicks("LeftButtonUp");
close:SetWidth(26);
close:SetHeight(26);
close:SetPoint("TOPRIGHT", head, "TOPRIGHT", -8, -6);
close.label = Text(close, 20, GameFontNormal, GRAY);
close.label:SetPoint("CENTER", close, "CENTER", 0, 1);
close.label:SetText("x");
close:SetScript("OnEnter", function(self)
	self.label:SetTextColor(TITLE[1], TITLE[2], TITLE[3]);
end);
close:SetScript("OnLeave", function(self)
	self.label:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
end);
close:SetScript("OnClick", function()
	frame:Hide();
end);

-- The figures at the right of the head: a label over a value each, the first the largest.
local chips = {};
local function Chip(label, width, big)
	local c = CreateFrame("Frame", nil, head);
	c:SetWidth(width);
	c:SetHeight(46);
	c.ground = Solid(c, "BACKGROUND", 1, 1, 1, 0.035);
	c.ground:SetAllPoints(c);
	Edge(Border(c, "BORDER"), { 1, 1, 1 }, 0.07);
	c.label = Text(c, 11, GameFontDisableSmall, GRAY);
	c.label:SetPoint("TOP", c, "TOP", 0, -6);
	c.label:SetJustifyH("CENTER");
	c.label:SetText(label);
	c.value = Text(c, big and 20 or 16, GameFontHighlight, big and TITLE or OFFWHITE);
	c.value:SetPoint("BOTTOM", c, "BOTTOM", 0, 6);
	c.value:SetJustifyH("CENTER");
	local x = -44;
	for _, o in ipairs(chips) do
		x = x - o:GetWidth() - 6;
	end
	c:SetPoint("RIGHT", head, "RIGHT", x, -2);
	table.insert(chips, c);
	return c;
end
local dpsChip = Chip(L["DAMAGE / SEC"], 116, true);
local totalChip = Chip(L["TOTAL"], 84);
local timeChip = Chip(L["TIME"], 66);
local levelChip = Chip(L["LEVEL"], 62);
local slotChip = Chip(L["SPELLS"], 66);

local rule = inner:CreateTexture(nil, "ARTWORK");
rule:SetTexture(WHITE8);
rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 12, 0);
rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -12, 0);
rule:SetHeight(1);
if rule.SetGradientAlpha then
	rule:SetGradientAlpha("HORIZONTAL", GOLD[1], GOLD[2], GOLD[3], 0.05, GOLD[1], GOLD[2], GOLD[3], 0.5);
else
	rule:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.3);
end

-- ------------------------------------------------------------ The side column

local side = CreateFrame("Frame", nil, inner);
side:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 10, -10);
side:SetPoint("BOTTOMLEFT", inner, "BOTTOMLEFT", 10, 8);
side:SetWidth(SIDE);
local sideGround = Solid(side, "BACKGROUND", 1, 1, 1, 0.025);
sideGround:SetAllPoints(side);
Edge(Border(side, "BORDER"), { 1, 1, 1 }, 0.06);

local function Heading(parent, label)
	local fs = Text(parent, 11, GameFontDisableSmall, GRAY);
	fs:SetText(label);
	local line = parent:CreateTexture(nil, "ARTWORK");
	line:SetTexture(WHITE8);
	line:SetVertexColor(1, 1, 1, 0.08);
	line:SetHeight(1);
	line:SetPoint("LEFT", fs, "RIGHT", 6, 0);
	line:SetPoint("RIGHT", parent, "RIGHT", -10, 0);
	return fs;
end

local TABS = {
	{ key = "spells", label = L["Spells"], icon = "Interface\\Icons\\Spell_Holy_MagicalSentry" },
	{ key = "jewels", label = L["Rings & Trinkets"], icon = "Interface\\Icons\\INV_Jewelry_Ring_03" },
	{ key = "amulets", label = L["Amulets"], icon = "Interface\\Icons\\INV_Jewelry_Necklace_07" },
	{ key = "legends", label = L["Legendaries"], icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01" },
	{ key = "talents", label = L["Talents"], icon = "Interface\\Icons\\Ability_Marksmanship" },
	{ key = "build", label = L["Build lab"], icon = "Interface\\Icons\\INV_Hammer_20" },
	{ key = "sim", label = L["Simulation"], icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
};
local tab = "spells";
local tabButtons = {};
local Paint;
local page = 0;

local navHead = Heading(side, L["PICKS"]);
navHead:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -10);

for i, t in ipairs(TABS) do
	local b = CreateFrame("Button", nil, side);
	b:SetHeight(28);
	b:SetPoint("TOPLEFT", side, "TOPLEFT", 6, -26 - (i - 1) * TAB_STEP);
	b:SetPoint("TOPRIGHT", side, "TOPRIGHT", -6, -26 - (i - 1) * TAB_STEP);
	b:RegisterForClicks("LeftButtonUp");
	b.ground = Solid(b, "BACKGROUND", 1, 1, 1, 0);
	b.ground:SetAllPoints(b);
	b.bar = Solid(b, "ARTWORK", GOLD[1], GOLD[2], GOLD[3], 1);
	b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0);
	b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0);
	b.bar:SetWidth(3);
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetWidth(22);
	b.icon:SetHeight(22);
	b.icon:SetPoint("LEFT", b, "LEFT", 10, 0);
	b.icon:SetTexture(t.icon);
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	b.label = Text(b, 13, GameFontHighlight, OFFWHITE);
	b.label:SetPoint("LEFT", b.icon, "RIGHT", 9, 0);
	b.label:SetText(t.label);
	b.count = Text(b, 12, GameFontHighlightSmall, GRAY);
	b.count:SetPoint("RIGHT", b, "RIGHT", -10, 0);
	b.count:SetJustifyH("RIGHT");
	b:SetScript("OnClick", function()
		tab = t.key;
		page = 0;
		Paint();
	end);
	b:SetScript("OnEnter", function(self)
		self.hover = true;
		Paint();
	end);
	b:SetScript("OnLeave", function(self)
		self.hover = nil;
		Paint();
	end);
	tabButtons[t.key] = b;
end

-- The field's controls, under the tabs.
local fieldHead = Heading(side, L["THE FIELD"]);
fieldHead:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -26 - table.getn(TABS) * TAB_STEP - 12);

local CW = SIDE - 20;
local half = math.floor((CW - 6) / 2);
local controls = CreateFrame("Frame", nil, side);
controls:SetPoint("TOPLEFT", fieldHead, "BOTTOMLEFT", 0, -8);
controls:SetWidth(CW);
controls:SetHeight(260);

local function Place(b, x, y)
	b:SetPoint("TOPLEFT", controls, "TOPLEFT", x, y);
	return b;
end

local function Dummies(dn, db)
	local n = math.max(0, math.min(12, (tonumber(AZS_PG.st.dum) or 0) + dn));
	local b = math.max(0, math.min(12, (tonumber(AZS_PG.st.boss) or 0) + db));
	Send("dummies " .. n .. " " .. b);
end

-- A count between its - and +, with its label: `Dummies  [-] 3 [+]`.
local function Stepper(y, label, tipLess, tipMore, onLess, onMore)
	local fs = Text(controls, 13, GameFontHighlightSmall, OFFWHITE);
	fs:SetPoint("TOPLEFT", controls, "TOPLEFT", 2, y - 6);
	fs:SetText(label);
	local more = Place(FlatButton(controls, "+", 24, 24, onMore, 15), CW - 24, y);
	more.tip = tipMore;
	local value = Text(controls, 15, GameFontHighlight, TITLE);
	value:SetJustifyH("CENTER");
	value:SetWidth(30);
	value:SetPoint("RIGHT", more, "LEFT", -2, 0);
	local less = FlatButton(controls, "-", 24, 24, onLess, 15);
	less:SetPoint("RIGHT", value, "LEFT", -2, 0);
	less.tip = tipLess;
	return value;
end

local y = 0;
Place(FlatButton(controls, L["Level +1"], half, 24, function() Send("level 1"); end), 0, y);
Place(FlatButton(controls, L["Level +10"], half, 24, function() Send("level 10"); end), half + 6, y);
y = y - 30;
local hordeButton = Place(FlatButton(controls, L["Horde"], CW, 26, function()
	Send("horde " .. ((tostring(AZS_PG.st.horde) == "1") and "off" or "on"));
end, 14), 0, y);
hordeButton.tip = L["The campaign's waves come round you while this is on."];
y = y - 32;
Place(FlatButton(controls, L["Elite"], half, 24, function() Send("elite"); end), 0, y).tip =
	L["An elite of the zone steps out near you."];
Place(FlatButton(controls, L["Clear"], half, 24, function() Send("clear"); end), half + 6, y).tip =
	L["Every enemy but the dummies off the field."];
y = y - 34;
local dummyValue = Stepper(y, L["Dummies"], L["One training dummy fewer"], L["One training dummy more"],
	function() Dummies(-1, 0); end, function() Dummies(1, 0); end);
y = y - 28;
local bossValue = Stepper(y, L["Boss dummies"], L["One boss dummy fewer"], L["One boss dummy more (talents against bosses count on it)"],
	function() Dummies(0, -1); end, function() Dummies(0, 1); end);
y = y - 34;
Place(FlatButton(controls, L["Reset meter"], CW, 24, function() Send("meter"); end), 0, y).tip =
	L["The damage on the dummies and the damage meter start again."];
y = y - 30;
Place(FlatButton(controls, L["Take all off"], half, 24, function() Send("strip"); end), 0, y).tip =
	L["Every spell but the first, every ring, trinket, amulet and legendary off."];
local startOver = Place(FlatButton(controls, L["Start over"], half, 24, function() Send("reset"); end), half + 6, y);
startOver.tip = L["The run anew, at level 1."];
startOver.tint = { 1.6, 0.5, 0.4 };
PaintButton(startOver);

-- ------------------------------------------------------------ The content

local content = CreateFrame("Frame", nil, inner);
content:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, 0);
content:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", -10, 8);

local pageTitle = Text(content, 20, GameFontNormalLarge, TITLE);
pageTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -12);
local pageNote = Text(content, 12, GameFontHighlightSmall, GRAY);
pageNote:SetPoint("LEFT", pageTitle, "RIGHT", 10, -1);

-- The rarity the picks come at, right of the title.
local rarityButtons = {};
for r = 4, 0, -1 do
	local b = FlatButton(content, L[RARITY_NAMES[r]], 90, 22, function()
		Send("rarity " .. r);
	end, 12);
	b.color = RARITY_COLOR[r];
	b.tint = RARITY_COLOR[r];
	b.tip = L["Picks come at"] .. " " .. L[RARITY_NAMES[r]];
	b:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(4 - r) * 94, -12);
	rarityButtons[r] = b;
end
-- "Picks come at", small over the rarity row.
local rarityLabel = Text(content, 11, GameFontDisableSmall, GRAY);
rarityLabel:SetPoint("BOTTOMLEFT", rarityButtons[0], "TOPLEFT", 1, 3);
rarityLabel:SetText(L["Picks come at"]);

local hint = Text(content, 12, GameFontDisableSmall, GRAY);
hint:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 2, 4);

-- ------------------------------------------------------------ The tiles

local grid = CreateFrame("Frame", nil, content);
grid:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -42);
grid:SetWidth(PER_ROW * (TILE_W + TILE_GAP) - TILE_GAP);
grid:SetHeight(ROWS * (TILE_H + TILE_GAP) - TILE_GAP);
grid:EnableMouseWheel(true);

local pager = Text(content, 12, GameFontHighlightSmall, GRAY);
pager:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -4, 4);
pager:SetJustifyH("RIGHT");

local cells = {};

local function TileTip(self)
	local e = self.entry;
	if not e then
		return;
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	local color = RARITY_COLOR[e.rarity or 0] or RARITY_COLOR[0];
	GameTooltip:SetText(e.name or "?", color[1], color[2], color[3]);
	if e.sub then
		GameTooltip:AddLine(e.sub, 0.6, 0.6, 0.6);
	end
	if e.text and e.text ~= "" then
		GameTooltip:AddLine((string.gsub(e.text, " · ", "\n")), 1, 1, 1, 1);
	end
	GameTooltip:AddLine(" ");
	GameTooltip:AddLine(e.help or L["Left-click: take it, again to make it stronger. Right-click: take it off."], 0.5, 0.8, 1, 1);
	GameTooltip:Show();
end

local function Cell(i)
	if cells[i] then
		return cells[i];
	end
	local c = CreateFrame("Button", nil, grid);
	c:SetWidth(TILE_W);
	c:SetHeight(TILE_H);
	local row, col = math.floor((i - 1) / PER_ROW), (i - 1) % PER_ROW;
	c:SetPoint("TOPLEFT", grid, "TOPLEFT", col * (TILE_W + TILE_GAP), -row * (TILE_H + TILE_GAP));
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	c.ground = Solid(c, "BACKGROUND", 1, 1, 1, 0.04);
	c.ground:SetAllPoints(c);
	c.wash = c:CreateTexture(nil, "BORDER");
	c.wash:SetTexture(WHITE8);
	c.wash:SetAllPoints(c);
	c.frame = Border(c, "ARTWORK");
	c.slot = CreateFrame("Frame", nil, c);
	c.slot:SetWidth(TILE_ICON + 2);
	c.slot:SetHeight(TILE_ICON + 2);
	c.slot:SetPoint("TOP", c, "TOP", 0, -8);
	c.slotEdge = Border(c.slot, "OVERLAY");
	c.icon = c.slot:CreateTexture(nil, "ARTWORK");
	c.icon:SetPoint("TOPLEFT", c.slot, "TOPLEFT", 1, -1);
	c.icon:SetPoint("BOTTOMRIGHT", c.slot, "BOTTOMRIGHT", -1, 1);
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	c.badge = CreateFrame("Frame", nil, c.slot);
	c.badge:SetFrameLevel(c.slot:GetFrameLevel() + 2);
	c.badge:SetWidth(20);
	c.badge:SetHeight(16);
	c.badge:SetPoint("BOTTOMRIGHT", c.slot, "BOTTOMRIGHT", 6, -5);
	c.badge.ground = Solid(c.badge, "BACKGROUND", 0, 0, 0, 0.85);
	c.badge.ground:SetAllPoints(c.badge);
	c.badge.edge = Border(c.badge, "BORDER");
	c.badge.text = Text(c.badge, 12, NumberFontNormal, TITLE);
	c.badge.text:SetPoint("CENTER", c.badge, "CENTER", 0, 0);
	c.badge.text:SetJustifyH("CENTER");
	c.star = Text(c, 12, GameFontNormalSmall, ORANGE);
	c.star:SetPoint("TOPRIGHT", c, "TOPRIGHT", -4, -3);
	c.star:SetText("*");
	c.name = Text(c, 11, GameFontHighlightSmall, OFFWHITE);
	c.name:SetPoint("TOP", c.slot, "BOTTOM", 0, -5);
	c.name:SetWidth(TILE_W - 6);
	c.name:SetHeight(26);
	c.name:SetJustifyH("CENTER");
	c.name:SetJustifyV("TOP");
	c:SetScript("OnClick", function(self, button)
		local e = self.entry;
		if not e then
			return;
		end
		if button == "RightButton" then
			if e.off then
				Send(e.off);
			end
		elseif e.on then
			Send(e.on);
		end
	end);
	c:SetScript("OnEnter", function(self)
		self.hover = true;
		self.ground:SetVertexColor(1, 1, 1, 0.1);
		TileTip(self);
	end);
	c:SetScript("OnLeave", function(self)
		self.hover = nil;
		self.ground:SetVertexColor(1, 1, 1, 0.04);
		GameTooltip:Hide();
	end);
	cells[i] = c;
	return c;
end

-- The entries of the tab up, each `icon, name, sub, text, count, taken, rarity, on, off`.
local function Entries(which)
	local out = {};
	local rar = tonumber(AZS_PG.st.rar) or 3;
	if which == "spells" then
		for _, s in ipairs(AZS_PG.spells) do
			local rank = tonumber(s.rank) or 0;
			local name = AZS_SpellName and AZS_SpellName(s.spell) or GetSpellInfo(tonumber(s.spell) or 0) or s.key;
			table.insert(out, {
				icon = SpellIcon(s.spell),
				name = name,
				sub = rank > 0 and string.format(L["Rank %d"], rank) or L["Not known"],
				-- a fusion's tip joins its lines with a literal \n
				text = AZS_SPELLTIPS and AZS_SPELLTIPS[s.key] and (string.gsub(AZS_SPELLTIPS[s.key], "\n", "\n")),
				count = rank > 0 and rank or nil,
				taken = rank > 0,
				legend = s.legend == "1",
				rarity = rar,
				on = "spell " .. s.key,
				off = "forget " .. s.key,
				help = L["Left-click: learn it, again for its next rank. Right-click: forget it."],
			});
		end
	elseif which == "jewels" then
		for _, j in ipairs(AZS_PG.jewels) do
			local picks = tonumber(j.picks) or 0;
			table.insert(out, {
				icon = Icon(j.icon),
				name = j.name,
				sub = (j.slot == "ring" and L["Ring"] or L["Trinket"]) .. (picks > 0 and (" · " .. string.format(L["taken %d times"], picks)) or ""),
				text = j.text,
				count = picks > 0 and picks or nil,
				taken = picks > 0,
				rarity = rar,
				on = "jewel " .. j.id,
				off = "unjewel " .. j.id,
			});
		end
	elseif which == "amulets" or which == "legends" then
		local list = which == "amulets" and AZS_PG.amulets or AZS_PG.legends;
		for _, a in ipairs(list) do
			local rank = tonumber(a.rank) or 0;
			local legend = which == "legends";
			table.insert(out, {
				icon = Icon(a.icon),
				name = a.name,
				sub = (legend and L["Legendary"] or L["Amulet"]) .. (rank > 0 and (" · " .. string.format(L["rank %d"], rank)) or ""),
				text = a.text,
				count = rank > 0 and rank or nil,
				taken = rank > 0,
				rarity = legend and 4 or tonumber(a.rarity) or 0,
				on = rank > 0 and ("empower " .. a.id) or ("amulet " .. a.id),
				off = "unamulet " .. a.id,
				help = legend and L["Left-click: wear it beside the rest, again to empower it. Right-click: take it off."]
					or L["Left-click: wear it (one amulet at a time), again to empower it. Right-click: take it off."],
			});
		end
	end
	return out;
end

local function TakenCount(which)
	local n = 0;
	for _, e in ipairs(Entries(which)) do
		if e.taken then
			n = n + 1;
		end
	end
	return n;
end

grid:SetScript("OnMouseWheel", function(_, delta)
	local total = table.getn(Entries(tab));
	local pages = math.max(1, math.ceil(total / (PER_ROW * ROWS)));
	page = math.max(0, math.min(pages - 1, page - delta));
	Paint();
end);

local function PaintTiles()
	local entries = Entries(tab);
	local per = PER_ROW * ROWS;
	local pages = math.max(1, math.ceil(table.getn(entries) / per));
	page = math.min(page, pages - 1);
	local first = page * per;
	local shown = 0;
	for i = 1, per do
		local e = entries[first + i];
		if e then
			shown = i;
			local c = Cell(i);
			c.entry = e;
			c.icon:SetTexture(e.icon);
			Desaturate(c.icon, not e.taken);
			c.name:SetText(e.name or "");
			local color = RARITY_COLOR[e.rarity or 0] or RARITY_COLOR[0];
			if e.taken then
				c.name:SetTextColor(color[1], color[2], color[3]);
				c.wash:SetVertexColor(color[1], color[2], color[3], 0.1);
				Edge(c.frame, color, 0.75);
				Edge(c.slotEdge, color, 1);
				c.badge.text:SetText(tostring(e.count or 1));
				Edge(c.badge.edge, color, 0.9);
				c.badge:Show();
			else
				c.name:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
				c.wash:SetVertexColor(0, 0, 0, 0);
				Edge(c.frame, { 1, 1, 1 }, 0.07);
				Edge(c.slotEdge, { 0, 0, 0 }, 0.9);
				c.badge:Hide();
			end
			Shown(c.star, e.legend);
			c:Show();
		end
	end
	for i = shown + 1, table.getn(cells) do
		cells[i].entry = nil;
		cells[i]:Hide();
	end
	if pages > 1 then
		pager:SetText(string.format(L["Page %d / %d  (mouse wheel)"], page + 1, pages));
	else
		pager:SetText("");
	end
end

-- ------------------------------------------------------------ The talent trees

-- A class whose content has no talent trees (`{}` in the generated table) is left out: the tab
-- shows its no-talents note for it.
local TREES = {};
for class, trees in pairs(AZS_TALENT_TREES or {}) do
	if trees[1] then
		TREES[class] = trees;
	end
end
local talentsView = CreateFrame("Frame", nil, content);
talentsView:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -42);
talentsView:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0);
talentsView:Hide();

-- The content's width: the window less its insets, the side column and the gaps round them.
local CONTENT_W = WIDTH - 2 * INSET_X - 10 - SIDE - 12 - 10;

local talent = { class = nil, ranks = nil, applied = nil, dirty = false, panels = {} };

local function PlayerClass()
	local _, class = UnitClass("player");
	return class;
end

local Parse = AZS_TALENT_BUILD.parse;

local function BuildString(r)
	return AZS_TALENT_BUILD.build(talent.class, r);
end

local function TreeSpent(tree, belowRow)
	local n = talent.ranks[tree].hub and HUB_POINTS or 0;
	for j, tl in ipairs(TREES[talent.class][tree]) do
		if not belowRow or tl.row < belowRow then
			n = n + talent.ranks[tree][j];
		end
	end
	return n;
end

local function TotalSpent()
	local n = 0;
	for tree = 1, table.getn(talent.ranks) do
		n = n + TreeSpent(tree);
	end
	return n;
end

local function MostPoints()
	return tonumber(AZS_PG.st.tmax) or 52;
end

local function FindTalent(tree, key)
	for j, tl in ipairs(TREES[talent.class][tree]) do
		if tl.key == key then
			return j, tl;
		end
	end
end

-- The talent `tl` rules out: the one its text names ("Rules out X.", "Exclusive with X."), or for
-- a capstone (one rank, last row) the other capstone of its tree (as the hero menu's SurvivorsArmory.lua reads it).
local function Rival(tree, tl)
	local name = string.match(tl.text, "Rules out ([^%.\n]+)") or string.match(tl.text, "Exclusive with ([^%.\n]+)");
	for j, other in ipairs(TREES[talent.class][tree]) do
		if other ~= tl then
			if name and other.name == name then
				return j, other;
			end
			if not name and tl.row == 6 and other.row == 6 and tl.ranks == 1 and other.ranks == 1 then
				return j, other;
			end
		end
	end
end

local function IsCapstone(tl)
	return string.find(tl.text, "^Capstone%.") ~= nil;
end

local function IsMilestone(tl)
	return string.find(tl.text, "^Milestone%.") ~= nil;
end

-- Why a point cannot go into talent j now, or nil.
local function Blocker(tree, j)
	local tl = TREES[talent.class][tree][j];
	local r = talent.ranks[tree];
	if r[j] >= tl.ranks then
		return "max";
	end
	if not r.hub then
		return string.format(L["Open %s first: click its hub."], L[TREES[talent.class][tree].name]);
	end
	local need = tl.row * ROW_POINTS;
	if TreeSpent(tree, tl.row) < need then
		return string.format(L["Requires %d points in %s"], need, L[TREES[talent.class][tree].name]);
	end
	if tl.req then
		local k, req = FindTalent(tree, tl.req);
		if k and r[k] < req.ranks then
			if req.ranks == 1 then
				return string.format(L["Requires 1 rank in %s"], L[req.name]);
			end
			return string.format(L["Requires %d ranks in %s"], req.ranks, L[req.name]);
		end
	end
	local k, other = Rival(tree, tl);
	if k and r[k] > 0 then
		return string.format(L["You already chose %s"], L[other.name]);
	end
	-- A named `exclusive` group spans the class's trees (the pair, `true`, is the tree's own):
	-- one talent of the group, as the run holds it (the hero menu's SurvivorsArmory.lua alike).
	if type(tl.exclusive) == "string" and tl.exclusive ~= "pair" then
		for t = 1, #TREES[talent.class] do
			for o, other in ipairs(TREES[talent.class][t]) do
				if other ~= tl and other.exclusive == tl.exclusive and (talent.ranks[t][o] or 0) > 0 then
					return string.format(L["You already chose %s"], L[other.name]);
				end
			end
		end
	end
	if TotalSpent() >= MostPoints() then
		return L["No points left to spend"];
	end
end

-- Whether a point may come back out of talent j: no talent stays where it no longer has the
-- points below it, and none that requires it keeps its ranks.
local function CanRefund(tree, j)
	local list = TREES[talent.class][tree];
	local r = talent.ranks[tree];
	if r[j] == 0 then
		return false;
	end
	r[j] = r[j] - 1;
	local ok = true;
	for k, other in ipairs(list) do
		if r[k] > 0 then
			if TreeSpent(tree, other.row) < other.row * ROW_POINTS then
				ok = false;
			end
			if other.req == list[j].key and r[j] < list[j].ranks then
				ok = false;
			end
		end
	end
	r[j] = r[j] + 1;
	return ok;
end

-- {v} at a rank: the trees keep it per rank; a percentage is kept as a fraction.
local function Amount(tl, rank)
	if not tl.v then
		return "?";
	end
	local v = tl.v * math.max(rank, 1);
	if string.find(tl.text, "{v}%", 1, true) and math.abs(tl.v) < 2 then
		v = v * 100;
	end
	if math.abs(v - math.floor(v + 0.5)) < 0.01 then
		return string.format("%d", math.floor(v + 0.5));
	end
	return (string.gsub(string.format("%.1f", v), "%.0$", ""));
end

local function Describe(tl, rank)
	return (string.gsub(L[tl.text], "{v}", Amount(tl, rank)));
end

local footer = CreateFrame("Frame", nil, talentsView);
footer:SetPoint("BOTTOMLEFT", talentsView, "BOTTOMLEFT", 0, 0);
footer:SetPoint("BOTTOMRIGHT", talentsView, "BOTTOMRIGHT", 0, 0);
footer:SetHeight(34);
local footGround = Solid(footer, "BACKGROUND", 1, 1, 1, 0.03);
footGround:SetAllPoints(footer);
Edge(Border(footer, "BORDER"), { 1, 1, 1 }, 0.06);

local pointsText = Text(footer, 16, GameFontHighlight, TITLE);
pointsText:SetPoint("LEFT", footer, "LEFT", 12, 0);
local pendingText = Text(footer, 12, GameFontHighlightSmall, GRAY);
pendingText:SetPoint("LEFT", pointsText, "RIGHT", 14, 0);

local PaintTalents;

local applyButton = FlatButton(footer, L["Apply talents"], 128, 24, function()
	if not talent.ranks then
		return;
	end
	if AZS_SendTalentBuild then
		AZS_SendTalentBuild(BuildString(talent.ranks), true);
	else
		Send("talents " .. AZS_TALENT_BUILD.legacy(talent.ranks));
	end
	talent.dirty = false;
	talent.waiting = true;
	PaintTalents();
end, 13);
applyButton:SetPoint("RIGHT", footer, "RIGHT", -6, 0);
applyButton.tip = L["The field starts anew with these talents; your spells, jewelry, levels and dummies come back."];
applyButton.tint = { 0.4, 1.6, 0.5 };

local clearButton = FlatButton(footer, L["Clear"], 70, 24, function()
	talent.ranks = Parse(talent.class, "");
	talent.dirty = true;
	PaintTalents();
end, 13);
clearButton:SetPoint("RIGHT", applyButton, "LEFT", -6, 0);
clearButton.tip = L["Every point back (Apply to take them off)."];

local menuButton = FlatButton(footer, L["Hero menu build"], 156, 24, function()
	local class = talent.class;
	if not class then
		return;
	end
	if RegisterCVar then
		pcall(RegisterCVar, "azsTalents" .. class, "");
	end
	local ok, value = pcall(GetCVar, "azsTalents" .. class);
	talent.ranks = Parse(class, ok and value or "");
	talent.dirty = true;
	PaintTalents();
end, 13);
menuButton:SetPoint("RIGHT", clearButton, "LEFT", -6, 0);
menuButton.tip = L["The talents you spent in the hero menu, to try them here."];

local noTrees = Text(talentsView, 14, GameFontHighlight, GRAY);
noTrees:SetPoint("CENTER", talentsView, "CENTER", 0, 20);
noTrees:SetText(L["This class's talent trees are still to be made."]);

-- A talent's tooltip.
local function NodeTip(b)
	local tree, j = b.tree, b.j;
	local tl = TREES[talent.class][tree][j];
	local r = talent.ranks[tree][j];
	local color = IsCapstone(tl) and ORANGE or GOLD;
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT");
	GameTooltip:SetText(L[tl.name], color[1], color[2], color[3]);
	local kind = IsCapstone(tl) and L["Capstone"] or IsMilestone(tl) and L["Milestone"] or L["Talent"];
	GameTooltip:AddLine(string.format(L["Rank %d / %d"], r, tl.ranks) .. "  ·  " .. kind, 0.6, 0.6, 0.6);
	GameTooltip:AddLine(Describe(tl, r), 1, 1, 1, 1);
	if r > 0 and r < tl.ranks then
		GameTooltip:AddLine(" ");
		GameTooltip:AddLine(L["Next rank"], GOLD[1], GOLD[2], GOLD[3]);
		GameTooltip:AddLine(Describe(tl, r + 1), 1, 1, 1, 1);
	end
	local why = Blocker(tree, j);
	if why and why ~= "max" then
		GameTooltip:AddLine(" ");
		GameTooltip:AddLine(why, RED[1], RED[2], RED[3], 1);
	end
	GameTooltip:AddLine(" ");
	GameTooltip:AddLine(L["Left-click: a point in. Right-click: a point out."], 0.5, 0.8, 1, 1);
	GameTooltip:Show();
end

local function NodeClick(b, button)
	local tree, j = b.tree, b.j;
	if button == "RightButton" then
		if CanRefund(tree, j) then
			talent.ranks[tree][j] = talent.ranks[tree][j] - 1;
			talent.dirty = true;
		end
	elseif not Blocker(tree, j) then
		talent.ranks[tree][j] = talent.ranks[tree][j] + 1;
		talent.dirty = true;
	end
	PaintTalents();
	NodeTip(b);
end

-- A tree's hub, the row's first tile: its point is the tree's first.
local function HubTip(b)
	local open = talent.ranks[b.tree].hub;
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT");
	GameTooltip:SetText(L[TREES[talent.class][b.tree].name], GOLD[1], GOLD[2], GOLD[3]);
	GameTooltip:AddLine(string.format(L["Rank %d / %d"], open and 1 or 0, 1) .. "  ·  " .. L["Hub"], 0.6, 0.6, 0.6);
	GameTooltip:AddLine(string.format(L["Opening this tree takes %d of your talent points. Its talents can be learned after that."], HUB_POINTS), 1, 1, 1, 1);
	if not open and TotalSpent() + HUB_POINTS > MostPoints() then
		GameTooltip:AddLine(" ");
		GameTooltip:AddLine(L["No points left to spend"], RED[1], RED[2], RED[3], 1);
	end
	GameTooltip:AddLine(" ");
	GameTooltip:AddLine(L["Left-click: a point in. Right-click: a point out."], 0.5, 0.8, 1, 1);
	GameTooltip:Show();
end

local function HubClick(b, button)
	local r = talent.ranks[b.tree];
	if button == "RightButton" then
		-- The hub's point comes back out of a tree that holds no talent.
		if r.hub and TreeSpent(b.tree) == HUB_POINTS then
			r.hub = nil;
			talent.dirty = true;
		end
	elseif not r.hub and TotalSpent() + HUB_POINTS <= MostPoints() then
		r.hub = true;
		talent.dirty = true;
	end
	PaintTalents();
	HubTip(b);
end

-- The trees as three flat rows, one a tree: its icon, name and points spent, then its hub's tile
-- and its talents as flat tiles left to right in tier order, a wider gap between two tiers (the
-- hub stands as a tier of its own). A tile's edge is ROW.tile at most, and smaller where the class
-- has a tree with more talents than fit at that.
local ROW = { pad = 10, head = 22, lead = 8, tile = 44, gap = 4, tier = 12, space = 10 };
local rowsView = CreateFrame("Frame", nil, talentsView);
rowsView:SetPoint("TOPLEFT", talentsView, "TOPLEFT", 0, 0);
rowsView:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 4);

-- A tree's talents in the order its row shows them, and how many tiers they stand in.
local function RowOrder(tree)
	local order = {};
	for j in ipairs(tree) do
		order[j] = j;
	end
	table.sort(order, function(a, b)
		local x, y = tree[a], tree[b];
		if x.row ~= y.row then
			return x.row < y.row;
		end
		if x.col ~= y.col then
			return x.col < y.col;
		end
		return a < b;
	end);
	local tiers = 0;
	for i, j in ipairs(order) do
		if i == 1 or tree[j].row ~= tree[order[i - 1]].row then
			tiers = tiers + 1;
		end
	end
	return order, tiers;
end

-- A flat tile of row `p` at `x`: an icon in a thin edge, and its count on a small plate at its
-- corner, as the other tabs' tiles wear theirs.
local function Tile(p, x, size, icon)
	local b = CreateFrame("Button", nil, p);
	b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -(ROW.pad + ROW.head + ROW.lead));
	b:SetWidth(size);
	b:SetHeight(size);
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
	b.ground = Solid(b, "BACKGROUND", 1, 1, 1, 0.04);
	b.ground:SetAllPoints(b);
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2);
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2);
	b.icon:SetTexture(Icon(icon));
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	b.edge = Border(b, "OVERLAY");
	b.badge = CreateFrame("Frame", nil, b);
	b.badge:SetFrameLevel(b:GetFrameLevel() + 2);
	b.badge:SetWidth(26);
	b.badge:SetHeight(14);
	b.badge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 5, -6);
	b.badge.ground = Solid(b.badge, "BACKGROUND", 0, 0, 0, 0.85);
	b.badge.ground:SetAllPoints(b.badge);
	b.badge.edge = Border(b.badge, "BORDER");
	b.badge.text = Text(b.badge, 11, NumberFontNormal, GOLD);
	b.badge.text:SetPoint("CENTER", b.badge, "CENTER", 0, 0);
	b.badge.text:SetJustifyH("CENTER");
	b:SetScript("OnLeave", function(self)
		self.ground:SetVertexColor(1, 1, 1, 0.04);
		GameTooltip:Hide();
	end);
	return b;
end

local function BuildPanels(class)
	for _, p in ipairs(talent.panels) do
		p:Hide();
	end
	talent.panels = {};
	local trees = TREES[class] or {};
	-- One tile size for the class's three rows: what its fullest tree leaves room for.
	local size = ROW.tile;
	for _, tree in ipairs(trees) do
		local order, tiers = RowOrder(tree);
		-- The hub's tile stands before the first tier, as a tier of its own.
		local count = table.getn(order) + 1;
		tiers = tiers + 1;
		local room = CONTENT_W - 2 * ROW.pad - (count - tiers) * ROW.gap - math.max(0, tiers - 1) * ROW.tier;
		size = math.max(24, math.min(size, math.floor(room / math.max(1, count))));
	end
	local height = 2 * ROW.pad + ROW.head + ROW.lead + size;
	for k, tree in ipairs(trees) do
		local p = CreateFrame("Frame", nil, rowsView);
		p:SetPoint("TOPLEFT", rowsView, "TOPLEFT", 0, -(k - 1) * (height + ROW.space));
		p:SetPoint("TOPRIGHT", rowsView, "TOPRIGHT", 0, -(k - 1) * (height + ROW.space));
		p:SetHeight(height);
		local ground = Solid(p, "BACKGROUND", 1, 1, 1, 0.03);
		ground:SetAllPoints(p);
		Edge(Border(p, "BORDER"), { 1, 1, 1 }, 0.06);
		p.icon = p:CreateTexture(nil, "ARTWORK");
		p.icon:SetWidth(ROW.head);
		p.icon:SetHeight(ROW.head);
		p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", ROW.pad, -ROW.pad);
		p.icon:SetTexture(Icon(tree.icon));
		p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		p.name = Text(p, 14, GameFontNormal, TITLE);
		p.name:SetPoint("LEFT", p.icon, "RIGHT", 8, 0);
		p.name:SetText(L[tree.name]);
		p.spent = Text(p, 13, GameFontHighlightSmall, GRAY);
		p.spent:SetPoint("LEFT", p.name, "RIGHT", 10, 0);
		p.nodes = {};
		-- The hub's tile, then the talents' a tier's gap after it.
		p.hub = Tile(p, ROW.pad, size, tree.icon);
		p.hub.tree = k;
		p.hub:SetScript("OnClick", HubClick);
		p.hub:SetScript("OnEnter", function(self)
			self.ground:SetVertexColor(1, 1, 1, 0.12);
			HubTip(self);
		end);
		local order = RowOrder(tree);
		local x = ROW.pad + size + ROW.tier;
		for i, j in ipairs(order) do
			local tl = tree[j];
			if i > 1 then
				x = x + (tl.row ~= tree[order[i - 1]].row and ROW.tier or ROW.gap);
			end
			local b = Tile(p, x, size, tl.icon);
			b.tree, b.j = k, j;
			if IsCapstone(tl) then
				b.star = Text(b, 12, GameFontNormalSmall, ORANGE);
				b.star:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -1);
				b.star:SetText("*");
			end
			b:SetScript("OnClick", NodeClick);
			b:SetScript("OnEnter", function(self)
				self.ground:SetVertexColor(1, 1, 1, 0.12);
				NodeTip(self);
			end);
			p.nodes[j] = b;
			x = x + size;
		end
		talent.panels[k] = p;
	end
	talent.built = class;
end

function PaintTalents()
	local class = PlayerClass();
	local applied = string.gsub(tostring(AZS_PG.st.tal or "b-"), "^b", "");
	if class ~= talent.class then
		talent.class = class;
		talent.ranks = nil;
		talent.built = nil;
	end
	if not TREES[class] then
		for _, p in ipairs(talent.panels) do
			p:Hide();
		end
		noTrees:Show();
		footer:Hide();
		return;
	end
	noTrees:Hide();
	footer:Show();
	if talent.built ~= class then
		BuildPanels(class);
	end
	-- The server's build, unless points were moved here and not applied yet.
	if not talent.ranks or (not talent.dirty and talent.applied ~= applied) then
		talent.ranks = Parse(class, applied);
	end
	if talent.applied ~= applied then
		talent.waiting = false;
	end
	talent.applied = applied;
	local trees = TREES[class];
	for k, tree in ipairs(trees) do
		local p = talent.panels[k];
		p:Show();
		local spent = TreeSpent(k);
		p.spent:SetText(tostring(spent));
		if spent > 0 then
			p.spent:SetTextColor(GREEN[1], GREEN[2], GREEN[3]);
		else
			p.spent:SetTextColor(GRAY[1], GRAY[2], GRAY[3]);
		end
		-- The hub's tile: gold once it holds its point, green while a point could open the tree.
		local open = talent.ranks[k].hub;
		local can = not open and TotalSpent() + HUB_POINTS <= MostPoints();
		local hubColor = open and GOLD or (can and GREEN or DIM);
		Desaturate(p.hub.icon, not open and not can);
		Edge(p.hub.edge, hubColor, (open or can) and 1 or 0.6);
		p.hub.badge.text:SetText((open and 1 or 0) .. "/1");
		p.hub.badge.text:SetTextColor(hubColor[1], hubColor[2], hubColor[3]);
		Edge(p.hub.badge.edge, hubColor, 0.9);
		for j, tl in ipairs(tree) do
			local b = p.nodes[j];
			local r = talent.ranks[k][j];
			local why = Blocker(k, j);
			local maxed = r >= tl.ranks;
			local open = not why;
			local color = maxed and (IsCapstone(tl) and ORANGE or GOLD) or (r > 0 and GREEN) or (open and GREEN) or DIM;
			Desaturate(b.icon, r == 0 and not open);
			if r == 0 and open then
				b.icon:SetVertexColor(0.85, 0.85, 0.85);
			end
			Edge(b.edge, color, (r > 0 or open) and 1 or 0.6);
			if r > 0 or open then
				b.badge.text:SetText(r .. "/" .. tl.ranks);
				b.badge.text:SetTextColor(color[1], color[2], color[3]);
				Edge(b.badge.edge, color, 0.9);
				b.badge:Show();
			else
				b.badge:Hide();
			end
		end
	end
	pointsText:SetText(string.format(L["Points %d / %d"], TotalSpent(), MostPoints()));
	if talent.waiting then
		pendingText:SetText(L["Applying..."]);
		pendingText:SetTextColor(GOLD[1], GOLD[2], GOLD[3]);
	elseif talent.dirty and BuildString(talent.ranks) ~= BuildString(Parse(class, applied)) then
		pendingText:SetText(L["Not applied yet"]);
		pendingText:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3]);
	else
		talent.dirty = false;
		pendingText:SetText(L["Active on the field"]);
		pendingText:SetTextColor(GREEN[1], GREEN[2], GREEN[3]);
	end
	applyButton.on = talent.dirty;
	PaintButton(applyButton);
end

-- ------------------------------------------------------------ The simulation

local simView = CreateFrame("Frame", nil, content);
simView:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -42);
simView:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 22);
simView:Hide();
local PaintSim;

do
	-- The start minute and the fresh-hero switch are the window's own until Start sends them.
	local startMinute, fresh = 0, false;

	local function Live()
		return AZS_PG.sim.live or {};
	end

	local function On(key)
		return tostring(Live()[key]) == "1";
	end

	local function Toggle(label, tip, x, y, width, onClick)
		local b = FlatButton(simView, label, width, 24, onClick, 13);
		b:SetPoint("TOPLEFT", simView, "TOPLEFT", x, y);
		b.tip = tip;
		return b;
	end

	-- The start minute: `Start at  [-] 5:00 [+]`.
	local startLabel = Text(simView, 13, GameFontHighlightSmall, OFFWHITE);
	startLabel:SetPoint("TOPLEFT", simView, "TOPLEFT", 2, -6);
	startLabel:SetText(L["Start at"]);
	local less = FlatButton(simView, "-", 24, 24, function()
		startMinute = math.max(0, startMinute - 1);
		PaintSim();
	end, 15);
	less:SetPoint("TOPLEFT", simView, "TOPLEFT", 70, 0);
	less.tip = L["One minute earlier"];
	local minuteText = Text(simView, 15, GameFontHighlight, TITLE);
	minuteText:SetJustifyH("CENTER");
	minuteText:SetWidth(48);
	minuteText:SetPoint("LEFT", less, "RIGHT", 2, 0);
	local more = FlatButton(simView, "+", 24, 24, function()
		startMinute = math.min(tonumber(Live().last) or 30, startMinute + 1);
		PaintSim();
	end, 15);
	more:SetPoint("LEFT", minuteText, "RIGHT", 2, 0);
	more.tip = L["One minute later (the bosses before it count as passed)"];

	local freshButton = Toggle(L["Fresh hero"], L["Start from level 1 with the first spell and nothing worn, as a real run does (the talents stay). Off: your picks and levels stay."],
		190, 0, 116, function()
			fresh = not fresh;
			PaintSim();
		end);
	local hurtButton = Toggle(L["Hero can fall"], L["The enemies' blows land; a fall ends the simulation."],
		312, 0, 126, function()
			Send("hurt " .. (On("hurt") and "off" or "on"));
		end);
	local autoButton = Toggle(L["Auto-pick cards"], L["Level-up and jewelry cards pick themselves at random."],
		444, 0, 136, function()
			Send("auto " .. (On("auto") and "off" or "on"));
		end);

	local speedLabel = Text(simView, 13, GameFontHighlightSmall, OFFWHITE);
	speedLabel:SetPoint("TOPLEFT", simView, "TOPLEFT", 2, -38);
	speedLabel:SetText(L["Speed"]);
	local speedButtons = {};
	for i, factor in ipairs({ 1, 2, 4, 8 }) do
		local b = FlatButton(simView, "x" .. factor, 44, 24, function()
			Send("speed " .. factor);
		end, 13);
		b:SetPoint("TOPLEFT", simView, "TOPLEFT", 70 + (i - 1) * 48, -32);
		b.tip = L["The game runs this many times as fast."];
		b.factor = factor;
		speedButtons[i] = b;
	end

	local startButton = FlatButton(simView, L["Start simulation"], 220, 28, function()
		if On("on") then
			Send("sim stop");
		else
			Send("sim " .. startMinute .. " " .. (fresh and "1" or "0"));
		end
	end, 14);
	startButton:SetPoint("TOPRIGHT", simView, "TOPRIGHT", -2, -30);

	-- The live figures.
	local liveChips = {};
	local CHIP_W = math.floor((CONTENT_W - 7 * 4) / 8);
	local function LiveChip(i, label)
		local c = CreateFrame("Frame", nil, simView);
		c:SetWidth(CHIP_W);
		c:SetHeight(44);
		c:SetPoint("TOPLEFT", simView, "TOPLEFT", (i - 1) * (CHIP_W + 4), -70);
		c.ground = Solid(c, "BACKGROUND", 1, 1, 1, 0.035);
		c.ground:SetAllPoints(c);
		Edge(Border(c, "BORDER"), { 1, 1, 1 }, 0.07);
		c.label = Text(c, 10, GameFontDisableSmall, GRAY);
		c.label:SetPoint("TOP", c, "TOP", 0, -5);
		c.label:SetJustifyH("CENTER");
		c.label:SetText(label);
		c.value = Text(c, 15, GameFontHighlight, OFFWHITE);
		c.value:SetPoint("BOTTOM", c, "BOTTOM", 0, 6);
		c.value:SetJustifyH("CENTER");
		liveChips[i] = c;
		return c;
	end
	local clockChip = LiveChip(1, L["RUN CLOCK"]);
	local spanChip = LiveChip(2, L["SIMULATED"]);
	local lvlChip = LiveChip(3, L["LEVEL"]);
	local killChip = LiveChip(4, L["KILLS"]);
	local simDpsChip = LiveChip(5, L["DAMAGE / SEC"]);
	local takenChip = LiveChip(6, L["TAKEN"]);
	local hpChip = LiveChip(7, L["HEALTH"]);
	local foeChip = LiveChip(8, L["ENEMIES"]);

	-- The bosses at the left, the results at the right.
	local COL_W = math.floor((CONTENT_W - 12) / 2);
	local bossHead = Heading(simView, L["BOSSES"]);
	bossHead:SetPoint("TOPLEFT", simView, "TOPLEFT", 2, -128);
	local resultHead = Text(simView, 11, GameFontDisableSmall, GRAY);
	resultHead:SetPoint("TOPLEFT", simView, "TOPLEFT", COL_W + 14, -128);
	resultHead:SetText(L["RESULTS"]);

	local bossRows, resultRows = {}, {};
	local function BossRow(i)
		if bossRows[i] then
			return bossRows[i];
		end
		local r = {};
		local y = -146 - (i - 1) * 36;
		r.spawn = FlatButton(simView, L["Spawn"], 52, 22, function() Send("boss " .. r.index); end, 11);
		r.spawn:SetPoint("TOPLEFT", simView, "TOPLEFT", COL_W - 52, y);
		r.name = Text(simView, 12, GameFontHighlightSmall, OFFWHITE);
		r.name:SetPoint("TOPLEFT", simView, "TOPLEFT", 2, y);
		r.name:SetWidth(COL_W - 60);
		r.info = Text(simView, 12, GameFontHighlightSmall, GRAY);
		r.info:SetPoint("TOPLEFT", simView, "TOPLEFT", 2, y - 16);
		r.info:SetWidth(COL_W - 60);
		bossRows[i] = r;
		return r;
	end
	local function ResultRow(i)
		if resultRows[i] then
			return resultRows[i];
		end
		local r = {};
		local x, y = COL_W + 14, -146 - (i - 1) * 50;
		for k = 1, 3 do
			local fs = Text(simView, k == 1 and 12 or 11, GameFontHighlightSmall, k == 1 and OFFWHITE or GRAY);
			fs:SetPoint("TOPLEFT", simView, "TOPLEFT", x, y - (k - 1) * 15);
			fs:SetWidth(COL_W);
			r[k] = fs;
		end
		resultRows[i] = r;
		return r;
	end
	local noResults = Text(simView, 12, GameFontDisableSmall, GRAY);
	noResults:SetPoint("TOPLEFT", simView, "TOPLEFT", COL_W + 14, -146);
	noResults:SetWidth(COL_W);
	noResults:SetText(L["No simulation yet. Start one: it ends when the final boss falls, you fall, or you stop it."]);

	local OUTCOME = {
		won = { "Won", GREEN }, fell = { "Fell", RED }, stopped = { "Stopped", GOLD },
	};

	function PaintSim()
		local live = Live();
		local on = On("on");
		local last = tonumber(live.last) or 30;
		startMinute = math.min(startMinute, last);
		-- While one runs, the minute it started at.
		minuteText:SetText(on and Clock(tonumber(live.from) or 0) or Clock(startMinute * 60));
		freshButton.on = fresh;
		PaintButton(freshButton);
		hurtButton.on = On("hurt");
		hurtButton.color = hurtButton.on and RED or nil;
		PaintButton(hurtButton);
		autoButton.on = On("auto");
		PaintButton(autoButton);
		local spd = tonumber(live.spd) or 1;
		for _, b in ipairs(speedButtons) do
			b.on = math.abs(b.factor - spd) < 0.01;
			PaintButton(b);
		end
		startButton.text:SetText(on and L["Stop simulation"] or L["Start simulation"]);
		startButton.on = on;
		startButton.color = on and RED or GREEN;
		startButton.tint = on and { 1.8, 0.4, 0.3 } or { 0.4, 1.6, 0.5 };
		PaintButton(startButton);
		local t, from = tonumber(live.t) or 0, tonumber(live.from) or 0;
		local span = math.max(0, t - from);
		clockChip.value:SetText(Clock(t));
		spanChip.value:SetText(on and Clock(span) or "-");
		lvlChip.value:SetText(tostring(live.lvl or 1));
		killChip.value:SetText(on and Number(live.kills) or "-");
		simDpsChip.value:SetText(on and AZS.CombatAmount((tonumber(live.dealt) or 0) / math.max(1, span)) or "-");
		takenChip.value:SetText(on and AZS.CombatAmount(live.taken) or "-");
		local hp, hpm = tonumber(live.hp) or 0, math.max(1, tonumber(live.hpm) or 1);
		hpChip.value:SetText(math.floor(hp / hpm * 100 + 0.5) .. "%");
		foeChip.value:SetText(tostring(live.foes or 0));
		-- The bosses: when each comes, and in a simulation when it came and fell.
		local bosses = AZS_PG.sim.bosses;
		local firstDue = false;
		for i, b in ipairs(bosses) do
			local r = BossRow(i);
			-- The line numbers the bosses from 1 (shown as "1. Name"); `pg boss` counts from 0.
			r.index = (tonumber(b.index) or i) - 1;
			if b.state == "up" then r.spawn:Disable(); else r.spawn:Enable(); end
			PaintButton(r.spawn);
			r.spawn:Show();
			r.name:SetText(b.index .. ". " .. b.name);
			local came, fell = tonumber(b.came) or -1, tonumber(b.fell) or -1;
			local info, c;
			if b.state == "dead" then
				info, c = string.format(L["slain at %s (fight %s)"], Clock(fell), Clock(fell - came)), GREEN;
			elseif b.state == "up" then
				info, c = string.format(L["fighting since %s"], Clock(came)), ORANGE;
			elseif b.state == "passed" then
				info, c = L["passed (before the start)"], DIM;
			else
				-- On the rift bar the next boss comes when the bar is full (and by its minute only
				-- with the rift clock on); the ones after it wait for it.
				local at = Clock((tonumber(b.minute) or 0) * 60);
				local rift = tonumber(live.rift) or -1;
				if rift < 0 then
					info = string.format(L["comes at %s"], at);
				elseif firstDue then
					info = string.format(L["after it"]);
				elseif tostring(live.riftclock) == "1" then
					info = string.format(L["at %s or a full rift bar (%d%%)"], at, rift);
				else
					info = string.format(L["with a full rift bar (%d%%)"], rift);
				end
				firstDue = true;
				c = GRAY;
			end
			r.info:SetText(info);
			r.info:SetTextColor(c[1], c[2], c[3]);
			r.name:SetTextColor((b.state == "passed" and DIM or OFFWHITE)[1], (b.state == "passed" and DIM or OFFWHITE)[2], (b.state == "passed" and DIM or OFFWHITE)[3]);
			r.name:Show();
			r.info:Show();
		end
		for i = table.getn(bosses) + 1, table.getn(bossRows) do
			bossRows[i].name:Hide();
			bossRows[i].info:Hide();
			bossRows[i].spawn:Hide();
		end
		-- The results, newest first.
		local results = AZS_PG.sim.results;
		local n = table.getn(results);
		Shown(noResults, n == 0);
		for i = 1, n do
			local res = results[n - i + 1];
			local r = ResultRow(i);
			local o = OUTCOME[res.outcome] or OUTCOME.stopped;
			local from, to = tonumber(res.from) or 0, tonumber(res.to) or 0;
			local secs = math.max(1, to - from);
			r[1]:SetText(string.format("%s  ·  %s - %s  (%s)  ·  %s", L[o[1]], Clock(from), Clock(to), Clock(to - from),
				res.fresh == "1" and L["fresh hero"] or L["your build"]));
			r[1]:SetTextColor(o[2][1], o[2][2], o[2][3]);
			r[2]:SetText(string.format(L["Level %s  ·  %s kills  ·  %s per second  ·  %s taken"], res.level,
				Number(res.kills), AZS.CombatAmount((tonumber(res.dealt) or 0) / secs), AZS.CombatAmount(res.taken)));
			local times = {};
			for part in string.gmatch((res.bosses or "") .. ",", "([^,]*),") do
				local at, fight = string.match(part, "^(%d+):(%d+)$");
				if at then
					table.insert(times, Clock(at) .. " (" .. Clock(fight) .. ")");
				elseif part ~= "" then
					table.insert(times, "-");
				end
			end
			local slain = false;
			for _, t in ipairs(times) do
				slain = slain or t ~= "-";
			end
			r[3]:SetText(L["Bosses:"] .. " " .. (slain and table.concat(times, ", ") or L["none slain"]));
			for k = 1, 3 do
				r[k]:Show();
			end
		end
		for i = n + 1, table.getn(resultRows) do
			for k = 1, 3 do
				resultRows[i][k]:Hide();
			end
		end
	end
end

local buildView = AZS_CreateProvingBuild(content, {
	Send = function(command)
		if string.sub(command, 1, 9) == "baseline " then talent.dirty = false; talent.ranks = nil; end
		Send(command);
	end, Text = Text, Button = FlatButton, Icon = Icon,
	Shown = Shown, PaintButton = PaintButton, Data = function() return AZS_PG.build; end,
	-- The talents the practice field holds (the server's applied build), for the set bonuses that need one.
	Ranks = function(class) return Parse(class, (string.gsub(tostring(AZS_PG.st.tal or "b-"), "^b", ""))); end,
});

-- ------------------------------------------------------------ Painting

local PAGE_NOTE = {
	spells = "Left-click: learn it, again for its next rank. Right-click: forget it.",
	jewels = "Left-click: take it, again to make it stronger. Right-click: take it off.",
	amulets = "Left-click: wear it (one amulet at a time), again to empower it. Right-click: take it off.",
	legends = "Left-click: wear it beside the rest, again to empower it. Right-click: take it off.",
	talents = "Free points: spend them, then Apply.",
	build = "Equipment, account talents, companions and racials for this practice build.",
	sim = "A whole run on the field: waves, elites, bosses and events, for balancing.",
};

function Paint()
	if not frame:IsShown() then
		return;
	end
	local st = AZS_PG.st;
	for key, b in pairs(tabButtons) do
		local on = key == tab;
		b.bar:SetAlpha(on and 1 or 0);
		b.ground:SetVertexColor(1, 1, 1, on and 0.09 or b.hover and 0.05 or 0);
		local c = on and TITLE or b.hover and OFFWHITE or { 0.7, 0.7, 0.7 };
		b.label:SetTextColor(c[1], c[2], c[3]);
		Desaturate(b.icon, not on and not b.hover);
		if key == "sim" then
			b.count:SetText(tostring((AZS_PG.sim.live or {}).on) == "1" and L["running"] or "");
		elseif key == "build" then
			b.count:SetText("");
		elseif key == "talents" then
			local spent = 0;
			local applied = string.gsub(tostring(st.tal or "b-"), "^b", "");
			for _, list in ipairs(Parse(PlayerClass(), applied)) do
				spent = spent + (list.hub and HUB_POINTS or 0);
				for _, rank in ipairs(list) do
					spent = spent + rank;
				end
			end
			b.count:SetText(spent > 0 and tostring(spent) or "");
		else
			local n = TakenCount(key);
			b.count:SetText(n > 0 and tostring(n) or "");
		end
	end
	local rar = tonumber(st.rar) or 3;
	for r, b in pairs(rarityButtons) do
		b.on = r == rar;
		PaintButton(b);
	end
	local showRarity = tab == "spells" or tab == "jewels";
	Shown(rarityLabel, showRarity);
	for _, b in pairs(rarityButtons) do
		Shown(b, showRarity);
	end
	for _, t in ipairs(TABS) do
		if t.key == tab then
			pageTitle:SetText(t.label);
		end
	end
	local isTalents = tab == "talents";
	local isSim = tab == "sim";
	local isBuild = tab == "build";
	pageNote:SetText("");
	hint:SetText((isTalents or isSim or isBuild) and "" or L[PAGE_NOTE[tab]]);
	Shown(grid, not isTalents and not isSim and not isBuild);
	Shown(buildView, isBuild);
	Shown(talentsView, isTalents);
	Shown(simView, isSim);
	if isTalents then
		pager:SetText("");
		pageNote:SetText(L[PAGE_NOTE.talents]);
		PaintTalents();
	elseif isBuild then
		pager:SetText("");
		buildView.Paint();
	elseif isSim then
		pager:SetText("");
		pageNote:SetText(L[PAGE_NOTE.sim]);
		PaintSim();
	else
		PaintTiles();
	end
	local horde = tostring(st.horde) == "1";
	hordeButton.text:SetText(horde and L["Horde: on"] or L["Horde: off"]);
	hordeButton.on = horde;
	hordeButton.color = horde and RED or nil;
	hordeButton.tint = horde and { 1.8, 0.4, 0.3 } or nil;
	PaintButton(hordeButton);
	dummyValue:SetText(tostring(tonumber(st.dum) or 0));
	bossValue:SetText(tostring(tonumber(st.boss) or 0));
	local d = AZS_PG.dps;
	dpsChip.value:SetText(AZS.CombatAmount(d.dps));
	totalChip.value:SetText(AZS.CombatAmount(d.total));
	timeChip.value:SetText(Clock(d.secs));
	levelChip.value:SetText(tostring(st.lvl or 1));
	slotChip.value:SetText((st.sl or 1) .. "/" .. (st.slm or 6));
end

frame:SetScript("OnShow", Paint);

-- ------------------------------------------------------------ The button that opens it

local opener = CreateFrame("Button", "AZSProvingButton", UIParent);
opener:SetWidth(176);
opener:SetHeight(28);
opener:SetPoint("TOP", UIParent, "TOP", 0, -96);
opener:SetFrameStrata("HIGH");
opener:RegisterForClicks("LeftButtonUp");
opener.ground = Solid(opener, "BACKGROUND", 0.08, 0.06, 0.13, 0.88);
opener.ground:SetAllPoints(opener);
opener.edge = Border(opener, "BORDER");
Edge(opener.edge, ACCENT, 0.7);
opener.icon = opener:CreateTexture(nil, "ARTWORK");
opener.icon:SetWidth(20);
opener.icon:SetHeight(20);
opener.icon:SetPoint("LEFT", opener, "LEFT", 5, 0);
opener.icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance");
opener.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
opener.text = Text(opener, 13, GameFontNormalSmall, TITLE);
opener.text:SetJustifyH("CENTER");
opener.text:SetPoint("CENTER", opener, "CENTER", 11, 0);
opener.text:SetText(L["Proving Grounds"]);
opener:SetScript("OnClick", function()
	AZS_ToggleProving();
end);
opener:SetScript("OnEnter", function(self)
	self.ground:SetVertexColor(0.2, 0.15, 0.32, 0.95);
	Edge(self.edge, GOLD, 0.9);
end);
opener:SetScript("OnLeave", function(self)
	self.ground:SetVertexColor(0.08, 0.06, 0.13, 0.88);
	Edge(self.edge, ACCENT, 0.7);
end);
opener:Hide();

function AZS_ToggleProving()
	if not AZS_PG.active then
		return;
	end
	if frame:IsShown() then
		frame:Hide();
	else
		frame:Show();
	end
end

SLASH_AZSPROVING1 = "/pg";
SLASH_AZSPROVING2 = "/proving";
SlashCmdList["AZSPROVING"] = function()
	AZS_ToggleProving();
end;

-- ------------------------------------------------------------ The server's lines

local function Split(line)
	local out = {};
	for v in string.gmatch(line .. "~", "([^~]*)~") do
		table.insert(out, v);
	end
	return out;
end

local opened;

AZS.On("AZSPGDPS", function(msg)
	AZS_PG.dps = AZS_Fields and AZS_Fields(";" .. msg) or {};
	if frame:IsShown() then
		Paint();
	end
end);

AZS.On("AZSPGSIM", function(msg)
	if string.sub(msg, 1, 5) == "live;" then
		incomingSim = { live = AZS_Fields and AZS_Fields(string.sub(msg, 5)) or {}, bosses = {}, results = {} };
	elseif not incomingSim then
		return;
	elseif msg == "end" then
		AZS_PG.sim = incomingSim;
		incomingSim = nil;
		if frame:IsShown() then
			Paint();
		end
	else
		local f = Split(msg);
		if f[1] == "boss" then
			table.insert(incomingSim.bosses, { index = f[2], name = f[3], minute = f[4], state = f[5], came = f[6], fell = f[7] });
		elseif f[1] == "res" then
			table.insert(incomingSim.results, { outcome = f[2], from = f[3], to = f[4], fresh = f[5], level = f[6],
				kills = f[7], dealt = f[8], taken = f[9], bosses = f[10] });
		end
	end
end);

AZS.On("AZSPG", function(msg)
	if string.sub(msg, 1, 3) == "st;" then
		incoming = { st = AZS_Fields and AZS_Fields(string.sub(msg, 3)) or {}, spells = {}, jewels = {}, amulets = {}, legends = {}, build = { gear = {}, sets = {}, perks = {}, companions = {}, racials = {}, training = {} } };
		return;
	end
	if not incoming then
		return;
	end
	if msg == "end" then
		AZS_PG.st, AZS_PG.spells, AZS_PG.jewels = incoming.st, incoming.spells, incoming.jewels;
		AZS_PG.amulets, AZS_PG.legends = incoming.amulets, incoming.legends;
		AZS_PG.build = incoming.build;
		incoming = nil;
		AZS_PG.active = true;
		-- An Apply is answered: the field is new (even with the same build).
		talent.waiting = false;
		opener:Show();
		-- The first time the field opens in this session, the window comes up by itself.
		if not opened then
			opened = true;
			frame:Show();
		end
		Paint();
		return;
	end
	local f = Split(msg);
	local kind = f[1];
	if kind == "sp" then
		table.insert(incoming.spells, { key = f[2], spell = f[3], rank = f[4], legend = f[5] });
	elseif kind == "jw" then
		table.insert(incoming.jewels, { id = f[2], slot = f[3], icon = f[4], name = f[5], text = f[6], picks = f[7] });
	elseif kind == "am" then
		table.insert(incoming.amulets, { id = f[2], rarity = f[3], icon = f[4], name = f[5], text = f[6], rank = f[7] });
	elseif kind == "ge" then
		-- Gear entries send the inventory icon name without its INV_ prefix.
		local icon = f[9];
		if icon and icon ~= "" then icon = "INV_" .. icon; end
		table.insert(incoming.build.gear, { id = f[2], slot = f[3], rarity = f[4], name = f[5], stars = f[6], worn = f[7], maxstars = f[8], icon = icon, text = f[10], armor = f[11] });
	elseif kind == "gs" then
		table.insert(incoming.build.sets, { rarity = f[2], name = f[3], title = f[4] });
	elseif kind == "pk" then
		table.insert(incoming.build.perks, { key = f[2], name = f[3], rank = f[4], maxrank = f[5], branch = f[6], row = f[7], text = f[8] });
	elseif kind == "cp" then
		table.insert(incoming.build.companions, { key = f[2], name = f[3], selected1 = f[4], selected2 = f[5], text = f[6] });
	elseif kind == "rt" then
		table.insert(incoming.build.racials, { kind = f[2], key = f[3], name = f[4], selected = f[5], text = f[6] });
	elseif kind == "tr" then
		incoming.build.training = { leash = f[2], paws = f[3], second = f[4], instinct1 = f[5], instinct2 = f[6], maxrank = f[7] };
	elseif kind == "lg" then
		table.insert(incoming.legends, { id = f[2], spell = f[3], icon = f[4], name = f[5], text = f[6], rank = f[7] });
	end
end);
