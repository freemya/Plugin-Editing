-- The bag in a run (docs/plans/PLAN-LOOT.md): the account's items as the hero menu's Gear window lists
-- them (the same `bag;`, `bagi;`, `bagr;` AZSACCT lines, survivors-server bagmenu.rs; the bank's
-- `banki;` pages stay in the hero menu), opened with the Bag key (Bindings.xml AZS_BAG, Y by
-- default). It only shows: putting items on stays in the hero menu. The one thing to do here is
-- throwing an item on the ground (the button, or drag the item out of the window and let go;
-- "bag <class> throw <uid>"): it lies as a sack every hero in the run sees and may pick up, the
-- way to hand a friend an item; left lying, it comes back at the run's end. What this run found
-- is marked new.

local L = AZS_L;
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BORDER = HAS_AZERITE and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip"
	or "Interface\\Tooltips\\UI-Tooltip-Border";
local SMALL_BORDER = HAS_AZERITE and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-aura"
	or "Interface\\Tooltips\\UI-Tooltip-Border";

local COLS, CELL, ICON = 8, 46, 40;
local ROWS = 6;
local GRID_W = COLS * CELL;
local DETAIL_W = 250;
local DEFAULT_KEY = "Y";

local Send = AZS.SendCommand;

local function Font(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

local function Split(s, sep)
	local out, from = {}, 1;
	while true do
		local at = string.find(s, sep, from, true);
		if not at then
			table.insert(out, string.sub(s, from));
			return out;
		end
		table.insert(out, string.sub(s, from, at - 1));
		from = at + string.len(sep);
	end
end

local function ClassId()
	local _, token = UnitClass("player");
	local c = AZS_GEN.classByToken[token or ""];
	return c and c.id or 0;
end

-- What the server last said, and the items' uids when the run began (anything above is new).
local view = { items = {}, cap = 100, picked = nil, scroll = 0, err = nil };
local pending;
local firstUid;

-- ------------------------------------------------------------ The window

local w = CreateFrame("Frame", "AZSRunBag", UIParent);
w:SetWidth(GRID_W + 24 + DETAIL_W + 20);
w:SetHeight(ROWS * CELL + 70);
w:SetPoint("RIGHT", UIParent, "RIGHT", -120, 40);
w:SetFrameStrata("HIGH");
w:EnableMouse(true);
w:Hide();
table.insert(UISpecialFrames, "AZSRunBag");
local frame = CreateFrame("Frame", nil, w);
frame:SetFrameLevel(w:GetFrameLevel());
if HAS_AZERITE then
	frame:SetPoint("TOPLEFT", w, "TOPLEFT", -12, 20);
	frame:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 12, -20);
	frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = BORDER, edgeSize = 32,
		insets = { left = 8, right = 8, top = 16, bottom = 16 } });
else
	frame:SetPoint("TOPLEFT", w, "TOPLEFT", -8, 8);
	frame:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 8, -8);
	frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = BORDER, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 } });
end
frame:SetBackdropColor(0.035, 0.035, 0.045, 0.96);
frame:SetBackdropBorderColor(0.47, 0.47, 0.47, 1);
local art = CreateFrame("Frame", nil, w);
art:SetAllPoints(w);
art:SetFrameLevel(frame:GetFrameLevel() + 2);

local title = art:CreateFontString(nil, "OVERLAY");
Font(title, 16, GameFontNormalLarge);
title:SetPoint("TOPLEFT", w, "TOPLEFT", 4, -2);
title:SetTextColor(1, 0.82, 0.25);
title:SetText(L["Bag"]);
local count = art:CreateFontString(nil, "OVERLAY");
Font(count, 12, GameFontHighlightSmall);
count:SetPoint("LEFT", title, "RIGHT", 10, 0);
count:SetTextColor(0.62, 0.62, 0.62);
local hint = art:CreateFontString(nil, "OVERLAY");
Font(hint, 12, GameFontHighlightSmall);
hint:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, -4);
hint:SetTextColor(0.62, 0.62, 0.62);
hint:SetText(L["Drag an item out to throw it on the ground."]);

local grid = CreateFrame("Frame", nil, art);
grid:SetPoint("TOPLEFT", w, "TOPLEFT", 4, -34);
grid:SetWidth(GRID_W);
grid:SetHeight(ROWS * CELL);
grid:EnableMouseWheel(true);
local cells = {};

-- ------------------------------------------------------------ The detail beside the grid

local d = CreateFrame("Frame", nil, art);
d:SetPoint("TOPLEFT", grid, "TOPRIGHT", 22, 0);
d:SetWidth(DETAIL_W);
d:SetHeight(ROWS * CELL);
d.wash = d:CreateTexture(nil, "BACKGROUND");
d.wash:SetTexture("Interface\\Buttons\\WHITE8X8");
d.wash:SetPoint("TOPLEFT", d, "TOPLEFT", -6, 6);
d.wash:SetPoint("TOPRIGHT", d, "TOPRIGHT", 6, 6);
d.wash:SetHeight(64);
d.icon = d:CreateTexture(nil, "ARTWORK");
d.icon:SetWidth(40);
d.icon:SetHeight(40);
d.icon:SetPoint("TOPLEFT", d, "TOPLEFT", 6, -6);
d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
d.ring = CreateFrame("Frame", nil, d);
d.ring:SetPoint("TOPLEFT", d.icon, "TOPLEFT", -6, 6);
d.ring:SetPoint("BOTTOMRIGHT", d.icon, "BOTTOMRIGHT", 6, -6);
d.ring:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
d.name = d:CreateFontString(nil, "OVERLAY");
Font(d.name, 15, GameFontNormalLarge);
d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 14, 1);
d.name:SetWidth(DETAIL_W - 64);
d.name:SetJustifyH("LEFT");
d.kind = d:CreateFontString(nil, "OVERLAY");
Font(d.kind, 12, GameFontHighlightSmall);
d.kind:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3);
d.kind:SetTextColor(0.62, 0.62, 0.62);
d.level = d:CreateFontString(nil, "OVERLAY");
Font(d.level, 12, GameFontHighlightSmall);
d.level:SetPoint("TOPLEFT", d.kind, "BOTTOMLEFT", 0, -2);
d.level:SetTextColor(0.62, 0.62, 0.62);
d.rule = d:CreateTexture(nil, "ARTWORK");
d.rule:SetTexture("Interface\\Buttons\\WHITE8X8");
d.rule:SetHeight(1);
d.rule:SetPoint("TOPLEFT", d, "TOPLEFT", 6, -64);
d.rule:SetPoint("TOPRIGHT", d, "TOPRIGHT", -6, -64);
d.rule:SetGradientAlpha("HORIZONTAL", 1, 0.78, 0.3, 0.7, 1, 0.78, 0.3, 0);
d.stats = d:CreateFontString(nil, "OVERLAY");
Font(d.stats, 13, GameFontHighlightSmall);
d.stats:SetPoint("TOPLEFT", d, "TOPLEFT", 8, -74);
d.stats:SetWidth(DETAIL_W - 12);
d.stats:SetJustifyH("LEFT");
d.stats:SetJustifyV("TOP");
d.stats:SetSpacing(3);
d.note = d:CreateFontString(nil, "OVERLAY");
Font(d.note, 12, GameFontHighlightSmall);
d.note:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 8, 40);
d.note:SetWidth(DETAIL_W - 12);
d.note:SetJustifyH("LEFT");
d.empty = d:CreateFontString(nil, "OVERLAY");
Font(d.empty, 12, GameFontHighlightSmall);
d.empty:SetPoint("CENTER", d, "CENTER", 0, 0);
d.empty:SetWidth(DETAIL_W - 20);
d.empty:SetTextColor(0.62, 0.62, 0.62);
d.empty:SetText(L["Point at an item, click to keep it here.\n\nThrow one on the ground and anyone in the run can pick it up."]);
-- Throw on the ground: the cards' button (the tooltip's dark ground in AzeriteUI's aura border).
local throw = CreateFrame("Button", nil, d);
throw:SetHeight(26);
throw:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 8, 6);
throw:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -8, 6);
throw:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", insets = { left = 0, right = 0, top = 0, bottom = 0 } });
throw:SetBackdropColor(0.12, 0.1, 0.06, 0.95);
throw.edge = CreateFrame("Frame", nil, throw);
throw.edge:SetPoint("TOPLEFT", throw, "TOPLEFT", -6, 6);
throw.edge:SetPoint("BOTTOMRIGHT", throw, "BOTTOMRIGHT", 6, -6);
throw.edge:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
throw.edge:SetBackdropBorderColor(0.75, 0.75, 0.75);
throw.label = throw:CreateFontString(nil, "OVERLAY");
Font(throw.label, 14, GameFontNormal);
throw.label:SetPoint("CENTER", throw, "CENTER", 0, 0);
throw.label:SetText(L["Throw on the ground"]);
throw.label:SetTextColor(1, 0.82, 0.25);
throw:SetScript("OnEnter", function(self)
	if self:IsEnabled() == 1 then
		self.label:SetTextColor(1, 1, 1);
		self.edge:SetBackdropBorderColor(1, 0.82, 0.25);
	end
end);
throw:SetScript("OnLeave", function(self)
	self.label:SetTextColor(1, 0.82, 0.25);
	self.edge:SetBackdropBorderColor(0.75, 0.75, 0.75);
end);

local function Lines(list, color)
	local out = {};
	for _, s in ipairs(list) do
		table.insert(out, color .. AZS_TranslateItemStat(s) .. "|r");
	end
	return table.concat(out, "\n");
end

local function PaintDetail(it)
	local parts = { d.wash, d.icon, d.ring, d.name, d.kind, d.level, d.rule, d.stats, d.note, throw };
	if not it then
		for _, p in ipairs(parts) do
			p:Hide();
		end
		d.empty:Show();
		return;
	end
	d.empty:Hide();
	for _, p in ipairs(parts) do
		p:Show();
	end
	local c = { AZS_ItemRgb(it.rarity, it.set) };
	d.wash:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 0.22);
	d.icon:SetTexture(it.icon);
	d.ring:SetBackdropBorderColor(c[1], c[2], c[3]);
	d.name:SetText(it.name);
	d.name:SetTextColor(c[1], c[2], c[3]);
	d.kind:SetText(AZS_ItemWhat(it.rarity, it.set) .. (it.kind ~= "" and ("  ·  " .. it.kind) or ""));
	d.level:SetText(string.format(L["Item Level %d"], it.ilvl) .. AZS_ItemMythic(it.ilvl));
	-- The rule and the stats under the head as tall as it is (a name may take two lines).
	local head = math.max(46, d.name:GetStringHeight() + 3 + d.kind:GetStringHeight() + 2 + d.level:GetStringHeight() + 6);
	d.rule:ClearAllPoints();
	d.rule:SetPoint("TOPLEFT", d, "TOPLEFT", 6, -head - 6);
	d.rule:SetPoint("TOPRIGHT", d, "TOPRIGHT", -6, -head - 6);
	d.stats:ClearAllPoints();
	d.stats:SetPoint("TOPLEFT", d, "TOPLEFT", 8, -head - 16);
	local body = Lines(it.implicit, "|cffffffff");
	if it.affixes ~= "" then
		body = body .. (body ~= "" and "\n" or "") .. AZS_AffixText(it.affixes, "\n", "|cff5aff5a");
	end
	d.stats:SetText(body);
	local worn = next(it.wornBy) ~= nil;
	if worn then
		d.note:SetText("|cffff5a4d" .. L["Worn: take it off in the hero menu to throw it."] .. "|r");
	elseif it.locked then
		d.note:SetText("|cffff5a4d" .. L["A favorite: it stays in the bag."] .. "|r");
	elseif it.inSet then
		d.note:SetText("|cffff5a4d" .. L["In a saved outfit: it stays in the bag."] .. "|r");
	elseif it.new then
		d.note:SetText("|cff5aff5a" .. L["Found in this run."] .. "|r");
	else
		d.note:SetText(view.err and ("|cffff5a4d" .. view.err .. "|r") or "");
	end
	if worn or it.locked or it.inSet then
		throw:Disable();
		throw:SetAlpha(0.45);
	else
		throw:Enable();
		throw:SetAlpha(1);
	end
	throw.uid = it.uid;
end

throw:SetScript("OnClick", function(self)
	if self.uid then
		Send(string.format("bag %d throw %d", ClassId(), self.uid));
		view.picked = nil;
	end
end);

-- ------------------------------------------------------------ Dragging an item out

-- An item dragged out of the grid: its icon rides the cursor with a word under it, and let go
-- outside the bag window it is thrown on the ground. A worn one, a favourite or a saved set's says it stays.
local ghost = CreateFrame("Frame", nil, UIParent);
ghost:SetWidth(40);
ghost:SetHeight(40);
ghost:SetFrameStrata("TOOLTIP");
ghost:Hide();
ghost.icon = ghost:CreateTexture(nil, "ARTWORK");
ghost.icon:SetAllPoints(ghost);
ghost.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
ghost.edge = CreateFrame("Frame", nil, ghost);
ghost.edge:SetPoint("TOPLEFT", ghost, "TOPLEFT", -6, 6);
ghost.edge:SetPoint("BOTTOMRIGHT", ghost, "BOTTOMRIGHT", 6, -6);
ghost.edge:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
ghost.word = ghost:CreateFontString(nil, "OVERLAY");
Font(ghost.word, 12, GameFontHighlightSmall);
ghost.word:SetPoint("TOP", ghost, "BOTTOM", 0, -8);
ghost:SetScript("OnUpdate", function(self)
	local x, y = GetCursorPosition();
	local s = UIParent:GetEffectiveScale();
	self:ClearAllPoints();
	self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s + 14, y / s - 14);
	local stays = self.item and (next(self.item.wornBy) ~= nil or self.item.locked or self.item.inSet);
	local inside = MouseIsOver(w);
	if stays then
		self.word:SetText("|cffff5a4d" .. (next(self.item.wornBy) ~= nil and L["Worn: it stays"]
			or (self.item.locked and L["Favorite: it stays"] or L["In an outfit: it stays"])) .. "|r");
	elseif inside then
		self.word:SetText("|cffbbbbbb" .. L["Drop outside the bag to throw it"] .. "|r");
	else
		self.word:SetText("|cffffd140" .. L["Let go: throw it on the ground"] .. "|r");
	end
	self:SetAlpha(inside and 0.75 or 1);
end);

local function StartDrag(item)
	local c = { AZS_ItemRgb(item.rarity, item.set) };
	ghost.item = item;
	ghost.icon:SetTexture(item.icon);
	ghost.edge:SetBackdropBorderColor(c[1], c[2], c[3]);
	ghost:Show();
end

local function StopDrag()
	local item = ghost.item;
	ghost.item = nil;
	ghost:Hide();
	if not item or MouseIsOver(w) then
		return;
	end
	if next(item.wornBy) ~= nil or item.locked or item.inSet then
		return;
	end
	Send(string.format("bag %d throw %d", ClassId(), item.uid));
	if view.picked == item.uid then
		view.picked = nil;
	end
end

-- ------------------------------------------------------------ The grid

local function Cell(i)
	local b = cells[i];
	if b then
		return b;
	end
	b = CreateFrame("Button", nil, grid);
	b:SetWidth(ICON);
	b:SetHeight(ICON);
	local r, col = math.floor((i - 1) / COLS), (i - 1) % COLS;
	b:SetPoint("TOPLEFT", grid, "TOPLEFT", col * CELL + 3, -r * CELL - 3);
	b.icon = b:CreateTexture(nil, "ARTWORK");
	b.icon:SetAllPoints(b);
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	b.edge = CreateFrame("Frame", nil, b);
	b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", -6, 6);
	b.edge:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6, -6);
	b.edge:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
	-- The badges the hero menu's Gear window has: the ready check for worn by this class, the
	-- equipment manager's icon for an item of a saved set, the lock for a favourite, the raid
	-- stars for the item's stars.
	b.worn = b:CreateTexture(nil, "OVERLAY");
	b.worn:SetTexture("Interface\\RAIDFRAME\\ReadyCheck-Ready");
	b.worn:SetWidth(14);
	b.worn:SetHeight(14);
	b.worn:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1);
	b.worn:Hide();
	b.set = b:CreateTexture(nil, "OVERLAY");
	b.set:SetTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-Button");
	b.set:SetWidth(13);
	b.set:SetHeight(13);
	b.set:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1);
	b.set:Hide();
	b.new = b:CreateTexture(nil, "OVERLAY");
	b.new:SetTexture("Interface\\Buttons\\WHITE8X8");
	b.new:SetWidth(6);
	b.new:SetHeight(6);
	b.new:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -2);
	b.new:SetVertexColor(0.35, 1, 0.35);
	b.star = b:CreateTexture(nil, "OVERLAY");
	b.star:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-LOCK");
	b.star:SetWidth(12);
	b.star:SetHeight(12);
	b.star:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 2);
	b.star:Hide();
	b.stars = AZS_StarRow(b, b, "TOPLEFT", 1, -1, 13);
	b:RegisterForDrag("LeftButton");
	b:SetScript("OnDragStart", function(self)
		if self.item then
			StartDrag(self.item);
		end
	end);
	b:SetScript("OnDragStop", function()
		StopDrag();
	end);
	b:SetScript("OnEnter", function(self)
		if self.item then
			PaintDetail(self.item);
		end
	end);
	b:SetScript("OnLeave", function()
		PaintDetail(view.picked and view.byUid and view.byUid[view.picked]);
	end);
	b:SetScript("OnClick", function(self)
		if self.item then
			view.picked = self.item.uid;
			PaintDetail(self.item);
		end
	end);
	cells[i] = b;
	return b;
end

local function Paint()
	local list = view.items;
	local rows = math.max(1, math.ceil(table.getn(list) / COLS));
	view.scroll = math.max(0, math.min(view.scroll, rows - ROWS));
	-- The places in use are the server's count (`n=`), which leaves out what the hero wears; the grid lists the worn items too.
	count:SetText(string.format("%d / %d", view.used or table.getn(list), view.cap));
	for i = 1, COLS * ROWS do
		local b = Cell(i);
		local it = list[view.scroll * COLS + i];
		b.item = it;
		if it then
			local c = { AZS_ItemRgb(it.rarity, it.set) };
			b.icon:SetTexture(it.icon);
			b.icon:SetVertexColor(1, 1, 1);
			b.edge:SetBackdropBorderColor(c[1], c[2], c[3]);
			local worn = it.wornBy[ClassId()];
			if worn then
				b.worn:Show();
			else
				b.worn:Hide();
			end
			if it.inSet and not worn then
				b.set:Show();
			else
				b.set:Hide();
			end
			if it.locked then
				b.star:Show();
			else
				b.star:Hide();
			end
			if it.new then
				b.new:Show();
			else
				b.new:Hide();
			end
			b.stars:Paint(it.stars);
		else
			b.icon:SetTexture(0, 0, 0, 0.45);
			b.edge:SetBackdropBorderColor(0.25, 0.25, 0.25);
			b.worn:Hide();
			b.set:Hide();
			b.new:Hide();
			b.star:Hide();
			b.stars:Paint(0);
		end
	end
	PaintDetail(view.picked and view.byUid[view.picked]);
end

grid:SetScript("OnMouseWheel", function(_, delta)
	view.scroll = view.scroll - delta;
	Paint();
end);

-- ------------------------------------------------------------ The server's lines

local function ParseItem(s)
	local f = Split(s, "~");
	if table.getn(f) < 15 then
		return nil;
	end
	local worn = {};
	for c in string.gmatch(f[12], "%d+") do
		worn[tonumber(c)] = true;
	end
	local stats = function(t)
		return t ~= "" and Split(t, "^") or {};
	end
	local uid = tonumber(f[1]);
	return {
		uid = uid, rarity = tonumber(f[2]) or 0, ilvl = tonumber(f[3]) or 0,
		icon = "Interface\\Icons\\" .. f[4], name = f[5], kind = f[7],
		implicit = stats(f[8]), affixes = f[9], stars = tonumber(f[17]) or 0, set = f[19] and f[19] ~= "" and tonumber(f[19]) or nil,
		locked = (tonumber(f[11]) or 0) % 2 == 1,
		wornBy = worn, inSet = f[16] == "1",
	};
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	firstUid = nil;
	-- Y while it is free (as Mount.lua and Emotes.lua take a free key).
	if not GetBindingKey("AZS_BAG") and (GetBindingAction(DEFAULT_KEY) or "") == "" then
		SetBinding(DEFAULT_KEY, "AZS_BAG");
	end
	-- The bag as the run begins: what is in it now is not new.
	Send("bag " .. ClassId());
end);

AZS.OnAcct("bag", function(msg)
	pending = { items = {}, used = tonumber(string.match(msg, ";n=(%d+)")), cap = tonumber(string.match(msg, ";cap=(%d+)")) or AZS_GEN.itemRules.bag.start };
end);

AZS.OnAcct("bagi", function(msg)
	if not pending then
		return;
	end
	local body = string.match(msg, "^bagi;%d+;(.*)$") or "";
	if body ~= "" then
		for _, s in ipairs(Split(body, "|")) do
			local it = ParseItem(s);
			if it then
				table.insert(pending.items, it);
			end
		end
	end
end);

AZS.OnAcct("bagr", function(msg)
	if pending then
		local top = 0;
		for _, it in ipairs(pending.items) do
			top = math.max(top, it.uid);
		end
		firstUid = firstUid or top;
		view.byUid = {};
		for _, it in ipairs(pending.items) do
			it.new = it.uid > firstUid;
			view.byUid[it.uid] = it;
		end
		-- Newest first, so this run's finds lead.
		table.sort(pending.items, function(a, b) return a.uid > b.uid; end);
		view.items, view.cap, view.used = pending.items, pending.cap, pending.used;
		view.err = string.match(msg, ";err=([^;]*)");
		if view.picked and not view.byUid[view.picked] then
			view.picked = nil;
		end
		pending = nil;
		if w:IsShown() then
			Paint();
		end
	end
end);

-- Pickups and a friend's trades change the bag as the run goes: while open, it asks again every
-- few seconds.
local since = 0;
w:SetScript("OnUpdate", function(_, elapsed)
	since = since + elapsed;
	if since >= 3 then
		since = 0;
		Send("bag " .. ClassId());
	end
end);
w:SetScript("OnShow", function()
	since = 0;
	Send("bag " .. ClassId());
	Paint();
end);

function AZS_ToggleBag()
	if w:IsShown() then
		w:Hide();
	else
		w:Show();
	end
end
