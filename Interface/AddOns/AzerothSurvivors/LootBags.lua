-- Random loot on the ground: every item a boss, an elite or the rift drops for the hero falls as a
-- sack where the enemy died (survivors-server game/ground.rs). The server lists the hero's sacks
-- (AZSBAGS: each `id~x~y~z~mx~my~rarity~icon~name~ilvl~stats~up~use~kind~stars~set`, split by "/", the stats by
-- "^"). Standing near one, a card pops up over it: the item's icon in its colour (Items.lua), its
-- name, item level and stats, "Upgrade" when it beats what the hero wears, and Pick Up, which
-- asks the server ("pickup <id>"). The Pick Up Loot key picks up the nearest one as well. A sack
-- never picked up is the hero's at the run's end all the same. The card rides the client's
-- projection of the sack's point (AZS_WorldToScreen), as the caches' price tags do (Chests.lua).

AZS_BAGS = {};

local L = AZS_L;

-- The card opens within SHOW_RANGE yards and closes past HIDE_RANGE; LIFT yards over the sack.
local SHOW_RANGE = 6;
local HIDE_RANGE = 8;
local LIFT = 1.6;
local VICTORY_LIFT = 0.7;
local VICTORY_SCALE = 0.78;
local POP_TIME = 0.25;
local WIDTH = 250;

local Send = AZS.SendCommand;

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

-- The hero's feet in world yards: the client's own place (AZS_UnitWorldPosition, a Survivors
-- extension; nothing on its very first call), else the server's px, py. Not the world map's
-- position: where a zone's map row is not its map_bounds (Torghast's is a copy of Icecrown
-- Citadel's), it put the hero far from every sack, and no card opened there.
local function HeroAt()
	if AZS_UnitWorldPosition then
		local x, y = AZS_UnitWorldPosition("player");
		if tonumber(x) and tonumber(y) then
			return tonumber(x), tonumber(y);
		end
	end
	return tonumber(AZS_RUN and AZS_RUN.px), tonumber(AZS_RUN and AZS_RUN.py);
end

local layer = CreateFrame("Frame", nil, UIParent);
layer:SetAllPoints(UIParent);
-- Over the world, under the cards and menus.
layer:SetFrameStrata("LOW");
local pool, states = {}, {};
local PICKUP_RETRY = 0.35;
local function RequestPickup(id)
	local state = id and states[id];
	local now = GetTime();
	if state and now >= (state.pickupAt or 0) then
		state.pickupAt = now + PICKUP_RETRY;
		Send("pickup " .. id);
	end
end

-- Victory chest bursts ride the same projection as the sacks they land on.
local chestFlights, chestSprites = {}, {};
local CHEST_SPARK = "Interface\\Cooldown\\star4";
local CHEST_COIN = "Interface\\MoneyFrame\\UI-GoldIcon";
local CHEST_ITEM_LIMIT = 12;

local function LaunchChestSprite(flight, path)
	local texture = table.remove(chestSprites) or layer:CreateTexture(nil, "ARTWORK");
	local spark = path == CHEST_SPARK;
	texture:SetTexture(path);
	texture:SetBlendMode(spark and "ADD" or "BLEND");
	texture:SetVertexColor(1, spark and 0.76 or 1, spark and 0.22 or 1);
	local inset = flight.gear and 0.07 or 0;
	texture:SetTexCoord(inset, 1 - inset, inset, 1 - inset);
	texture:Hide();
	flight.texture = texture;
	chestFlights[#chestFlights + 1] = flight;
end

local function ProjectChestBursts(show, now)
	for i = #chestFlights, 1, -1 do
		local flight = chestFlights[i];
		local texture = flight.texture;
		local t = (now - flight.start) / flight.duration;
		if not show or t >= 1 then
			texture:Hide();
			chestSprites[#chestSprites + 1] = texture;
			table.remove(chestFlights, i);
		elseif t >= 0 then
			local from = flight.from;
			local arc = 4 * t * (1 - t);
			local x, y = AZS_WorldToScreen(from.x + flight.dx * t, from.y + flight.dy * t,
				from.z + flight.dz * t + flight.lift * arc);
			if x then
				local size = flight.size * (1 + 0.2 * arc - 0.38 * t);
				local width = flight.coin and size * (0.35 + 0.65 * math.abs(math.cos(t * 12))) or size;
				texture:SetSize(width, size);
				texture:SetAlpha(math.min(1, 4 * (1 - t)));
				texture:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y);
				texture:Show();
			else
				texture:Hide();
			end
		end
	end
end

AZS.On("AZSCHESTBURST", function(msg)
	if not AZS_WorldToScreen then return; end
	local fields = Split(msg, "~");
	local x, y, z = tonumber(fields[1]), tonumber(fields[2]), tonumber(fields[3]);
	if not (x and y and z) then return; end
	local from = { x = x, y = y, z = z + 1.2 };
	local now = GetTime();
	LaunchChestSprite({ from = from, dx = 0, dy = 0, dz = 0.25, lift = 0.25,
		start = now, duration = 0.32, size = 46 }, CHEST_SPARK);
	for i = 1, 12 do
		local angle, reach = i * 2.4, 0.9 + (i % 5) * 0.28;
		local coin = i % 3 ~= 0;
		LaunchChestSprite({ from = from, dx = math.cos(angle) * reach, dy = math.sin(angle) * reach,
			dz = -1, lift = 1 + (i % 4) * 0.25, start = now + (i % 3) * 0.025,
			duration = 0.48 + (i % 5) * 0.045, size = coin and 12 or 16, coin = coin }, coin and CHEST_COIN or CHEST_SPARK);
	end
	local bags = {};
	for _, bag in ipairs(AZS_BAGS) do bags[bag.id] = bag; end
	for i = 4, math.min(#fields, 3 + CHEST_ITEM_LIMIT) do
		local bag = bags[fields[i]];
		if bag and bag.icon then
			local bx, by, bz = tonumber(bag.x), tonumber(bag.y), tonumber(bag.z);
			if bx and by and bz then
				LaunchChestSprite({ from = from, dx = bx - x, dy = by - y, dz = bz + 0.3 - from.z,
					lift = 1.45 + (i % 3) * 0.2, start = now + math.min(i - 4, 6) * 0.045,
					duration = 0.64, size = 26, gear = true }, "Interface\\Icons\\" .. bag.icon);
			end
		end
	end
end);

-- The cards wear AzerothSurvivorsUI's tooltip frame and fonts, as the loot toast does (Loot.lua).
local HAS_AZERITE = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI");
local BORDER = HAS_AZERITE and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip"
	or "Interface\\Tooltips\\UI-Tooltip-Border";
-- AzeriteUI's border for small things (its aura icons'), 12-pixel edge.
local SMALL_BORDER = HAS_AZERITE and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-aura"
	or "Interface\\Tooltips\\UI-Tooltip-Border";

local function Font(fs, size, fallback)
	fs:SetFontObject(_G["AzeriteFont" .. size .. "Outline"] or fallback);
	fs:SetShadowOffset(0, 0);
end

-- A horizontal line that fades out to both ends: two textures meeting in the middle.
local function FadingLine(parent, r, g, b, a)
	local left = parent:CreateTexture(nil, "ARTWORK");
	left:SetTexture("Interface\\Buttons\\WHITE8X8");
	left:SetHeight(1);
	left:SetGradientAlpha("HORIZONTAL", r, g, b, 0, r, g, b, a);
	local right = parent:CreateTexture(nil, "ARTWORK");
	right:SetTexture("Interface\\Buttons\\WHITE8X8");
	right:SetHeight(1);
	right:SetGradientAlpha("HORIZONTAL", r, g, b, a, r, g, b, 0);
	return {
		Place = function(_, y, width)
			left:ClearAllPoints();
			left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y);
			left:SetWidth(width / 2);
			right:ClearAllPoints();
			right:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0);
			right:SetWidth(width / 2);
		end,
		Show = function() left:Show(); right:Show(); end,
		Hide = function() left:Hide(); right:Hide(); end,
	};
end

-- A card: AzerothSurvivorsUI's tooltip frame on an opaque dark ground, a wash of the rarity's
-- colour across its head, the icon in AzeriteUI's aura border in that colour, the name large,
-- what it is and its item level under it, then (the full card) a fading gold rule, the stats and
-- a key prompt: the key in a keycap and "Pick up", the whole line a button.
local function NewCard()
	local card = CreateFrame("Frame", nil, layer);
	card:SetWidth(WIDTH);
	local frame = CreateFrame("Frame", nil, card);
	frame:SetFrameLevel(card:GetFrameLevel());
	if HAS_AZERITE then
		frame:SetPoint("TOPLEFT", card, "TOPLEFT", -12, 20);
		frame:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 12, -20);
		frame:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = BORDER, edgeSize = 32,
			insets = { left = 8, right = 8, top = 16, bottom = 16 },
		});
	else
		frame:SetPoint("TOPLEFT", card, "TOPLEFT", -8, 8);
		frame:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 8, -8);
		frame:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = BORDER, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		});
	end
	frame:SetBackdropColor(0.035, 0.035, 0.045, 0.96);
	frame:SetBackdropBorderColor(0.47, 0.47, 0.47, 1);
	card.frame = frame;
	local art = CreateFrame("Frame", nil, card);
	art:SetAllPoints(card);
	art:SetFrameLevel(frame:GetFrameLevel() + 2);
	-- The rarity's wash over the head, fading down.
	card.wash = art:CreateTexture(nil, "BACKGROUND");
	card.wash:SetTexture("Interface\\Buttons\\WHITE8X8");
	card.wash:SetPoint("TOPLEFT", card, "TOPLEFT", -4, 12);
	card.wash:SetPoint("TOPRIGHT", card, "TOPRIGHT", 4, 12);
	card.wash:SetHeight(60);
	card.icon = art:CreateTexture(nil, "ARTWORK");
	card.icon:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0);
	card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
	card.stars = AZS_StarRow(art, card.icon, "TOPLEFT", 1, -1, 14);
	card.ring = CreateFrame("Frame", nil, art);
	card.ring:SetPoint("TOPLEFT", card.icon, "TOPLEFT", -6, 6);
	card.ring:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", 6, -6);
	card.ring:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
	card.name = art:CreateFontString(nil, "OVERLAY");
	Font(card.name, 15, GameFontNormalLarge);
	card.name:SetJustifyH("LEFT");
	card.kind = art:CreateFontString(nil, "OVERLAY");
	Font(card.kind, 12, GameFontHighlightSmall);
	card.kind:SetJustifyH("LEFT");
	card.kind:SetTextColor(0.62, 0.62, 0.62);
	card.level = art:CreateFontString(nil, "OVERLAY");
	Font(card.level, 12, GameFontHighlightSmall);
	card.level:SetJustifyH("LEFT");
	card.level:SetTextColor(0.62, 0.62, 0.62);
	card.verdict = art:CreateFontString(nil, "OVERLAY");
	Font(card.verdict, 12, GameFontHighlightSmall);
	card.verdict:SetJustifyH("RIGHT");
	card.rule = FadingLine(art, 1, 0.78, 0.3, 0.7);
	card.stats = art:CreateFontString(nil, "OVERLAY");
	Font(card.stats, 13, GameFontHighlightSmall);
	card.stats:SetJustifyH("LEFT");
	card.stats:SetTextColor(0.35, 1, 0.35);
	card.stats:SetSpacing(3);
	-- The key prompt: a keycap (AzeriteUI's aura border round a dark square with the key's
	-- letter) and "Pick up" beside it, centred; the line a button that lights under the mouse.
	local take = CreateFrame("Button", nil, art);
	take:SetHeight(24);
	take.cap = CreateFrame("Frame", nil, take);
	take.cap:SetWidth(22);
	take.cap:SetHeight(22);
	take.cap:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", insets = { left = 0, right = 0, top = 0, bottom = 0 } });
	take.cap:SetBackdropColor(0.12, 0.12, 0.14, 1);
	take.capEdge = CreateFrame("Frame", nil, take.cap);
	take.capEdge:SetPoint("TOPLEFT", take.cap, "TOPLEFT", -6, 6);
	take.capEdge:SetPoint("BOTTOMRIGHT", take.cap, "BOTTOMRIGHT", 6, -6);
	take.capEdge:SetBackdrop({ edgeFile = SMALL_BORDER, edgeSize = 12 });
	take.capEdge:SetBackdropBorderColor(0.75, 0.75, 0.75);
	take.letter = take.cap:CreateFontString(nil, "OVERLAY");
	Font(take.letter, 14, GameFontNormal);
	take.letter:SetPoint("CENTER", take.cap, "CENTER", 1, 0);
	take.letter:SetTextColor(1, 1, 1);
	take.label = take:CreateFontString(nil, "OVERLAY");
	Font(take.label, 14, GameFontNormal);
	take.label:SetText(L["Pick Up"]);
	take.label:SetTextColor(1, 0.82, 0.25);
	take.glow = take:CreateTexture(nil, "BACKGROUND");
	take.glow:SetTexture("Interface\\Buttons\\WHITE8X8");
	take.glow:SetAllPoints(take);
	take.glow:SetGradientAlpha("HORIZONTAL", 1, 0.78, 0.3, 0, 1, 0.78, 0.3, 0);
	-- Without a key bound, the label alone, centred.
	take.Lay = function(self, key)
		self.letter:SetText(key);
		self.label:ClearAllPoints();
		if key == "" then
			self.cap:Hide();
			self.label:SetPoint("CENTER", self, "CENTER", 0, 0);
			return;
		end
		self.cap:Show();
		local w = 22 + 10 + self.label:GetStringWidth();
		self.cap:ClearAllPoints();
		self.cap:SetPoint("LEFT", self, "CENTER", -w / 2, 0);
		self.label:SetPoint("LEFT", self.cap, "RIGHT", 10, 0);
	end;
	take:SetScript("OnEnter", function(self)
		self.label:SetTextColor(1, 1, 1);
		self.capEdge:SetBackdropBorderColor(1, 0.82, 0.25);
		self.glow:SetGradientAlpha("HORIZONTAL", 1, 0.78, 0.3, 0, 1, 0.78, 0.3, 0.18);
	end);
	take:SetScript("OnLeave", function(self)
		self.label:SetTextColor(1, 0.82, 0.25);
		self.capEdge:SetBackdropBorderColor(0.75, 0.75, 0.75);
		self.glow:SetGradientAlpha("HORIZONTAL", 1, 0.78, 0.3, 0, 1, 0.78, 0.3, 0);
	end);
	take:SetScript("OnClick", function(self)
		RequestPickup(self.id);
	end);
	take:Hide();
	card.take = take;
	local pick = CreateFrame("Button", nil, card);
	pick:SetAllPoints(card);
	pick:SetScript("OnClick", function() RequestPickup(card.bagId); end);
	pick:Hide();
	card.pick = pick;
	-- The burst behind the card as it opens, in the item's rarity's colour (the toast's).
	card.flash = card:CreateTexture(nil, "BACKGROUND");
	card.flash:SetTexture("Interface\\Cooldown\\star4");
	card.flash:SetBlendMode("ADD");
	card.flash:SetPoint("CENTER", card, "CENTER", 0, 0);
	card.flash:Hide();
	return card;
end

local function Release(id)
	local s = states[id];
	if s and s.card then
		s.card:Hide();
		table.insert(pool, s.card);
	end
	states[id] = nil;
end

-- A card for `bag`: full (the rule, the stats and the prompt) for the nearest sack, else a plate
-- with the icon, the name and the item level only.
local function Paint(card, bag, full)
	local c = { AZS_ItemRgb(bag.rarity, bag.set) };
	local icon = full and 40 or 24;
	local width = full and WIDTH or 200;
	card:SetWidth(width);
	card.icon:SetWidth(icon);
	card.icon:SetHeight(icon);
	card.icon:SetTexture("Interface\\Icons\\" .. bag.icon);
	card.stars:Paint(bag.stars);
	card.ring:SetBackdropBorderColor(c[1], c[2], c[3], 1);
	card.flash:SetVertexColor(c[1], c[2], c[3]);
	card.wash:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], full and 0.22 or 0.14);
	card.wash:SetHeight(full and 64 or 40);
	local textX = icon + 14;
	local textW = width - textX;
	card.name:ClearAllPoints();
	card.name:SetPoint("TOPLEFT", card, "TOPLEFT", textX, full and 1 or 2);
	card.name:SetWidth(textW);
	card.name:SetText(bag.name);
	card.name:SetTextColor(c[1], c[2], c[3]);
	Font(card.name, full and 15 or 13, GameFontNormal);
	local what = AZS_ItemWhat(bag.rarity, bag.set) .. ((bag.kind and bag.kind ~= "") and ("  ·  " .. bag.kind) or "");
	if full and bag.set and bag.set ~= "" then
		what = what .. "  ·  " .. bag.set;
	end
	card.kind:ClearAllPoints();
	card.kind:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3);
	card.kind:SetWidth(textW);
	card.kind:SetText(what);
	card.level:ClearAllPoints();
	card.level:SetText(string.format(L["Item Level %d"], tonumber(bag.ilvl) or 0) .. AZS_ItemMythic(bag.ilvl));
	card.verdict:ClearAllPoints();
	if bag.up == "1" then
		card.verdict:SetText(L["Upgrade"]);
		card.verdict:SetTextColor(0.3, 1, 0.3);
	elseif bag.use == "0" then
		card.verdict:SetText(L["Not for your class"]);
		card.verdict:SetTextColor(1, 0.35, 0.3);
	else
		card.verdict:SetText("");
	end
	local h;
	if full then
		card.kind:Show();
		card.level:SetPoint("TOPLEFT", card.kind, "BOTTOMLEFT", 0, -2);
		card.verdict:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -(card.name:GetStringHeight() + 3 + card.kind:GetStringHeight() + 2));
		local head = math.max(icon, card.name:GetStringHeight() + 3 + card.kind:GetStringHeight() + 2 + card.level:GetStringHeight());
		local y = head + 10;
		card.rule:Place(y, width);
		card.rule:Show();
		y = y + 9;
		local hasStats = (bag.stats or "") ~= "";
		if hasStats then
			card.stats:ClearAllPoints();
			card.stats:SetPoint("TOPLEFT", card, "TOPLEFT", 2, -y);
			card.stats:SetWidth(width - 2);
			card.stats:SetText(AZS_AffixText(bag.stats, "\n"));
			card.stats:Show();
			y = y + card.stats:GetStringHeight() + 12;
		else
			card.stats:SetText("");
			card.stats:Hide();
			y = y + 2;
		end
		card.take:ClearAllPoints();
		card.take:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y);
		card.take:SetWidth(width);
		card.take.id = bag.id;
		card.take:Lay(GetBindingKey and GetBindingKey("AZS_PICKUP") or "");
		card.take:Show();
		card.takeTop = y;
		h = y + 24;
	else
		card.kind:Hide();
		card.level:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -2);
		card.verdict:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -(card.name:GetStringHeight() + 2));
		card.rule:Hide();
		card.stats:Hide();
		card.take:Hide();
		card.take.id = nil;
		h = math.max(icon, card.name:GetStringHeight() + 2 + card.level:GetStringHeight());
	end
	card:SetHeight(h);
	card.full, card.bagId = full, bag.id;
end

-- The opening: the card pops out of the sack (an overshooting scale, a rise, a fade in) with a
-- burst of its rarity's colour behind it; a card that becomes the full one fades its stats in. The
-- button itself does not move or fade: it stands still under the stats.
local POP_RISE = 18;
local FLASH_TIME = 0.6;
local function Clamp(x)
	return x < 0 and 0 or (x > 1 and 1 or x);
end
local function EaseOut(x)
	x = Clamp(x);
	return 1 - (1 - x) * (1 - x) * (1 - x);
end
local function BackOut(x)
	local c = 1.70158;
	local q = Clamp(x) - 1;
	return 1 + (c + 1) * q * q * q + c * q * q;
end
local function Animate(s, now)
	local card = s.card;
	local t = now - s.at;
	local p = Clamp(t / POP_TIME);
	s.scale = math.max(0.35 + 0.65 * BackOut(p), 0.05);
	s.alpha = Clamp(t / (POP_TIME * 0.6));
	s.rise = -POP_RISE * (1 - EaseOut(p));
	if card.full then
		local u = now - (s.fullAt or s.at);
		card.stats:SetAlpha(Clamp((u - 0.06) / 0.18));
	end
	local f = (now - (s.fullAt or s.at)) / FLASH_TIME;
	if f < 1 then
		local size = card:GetWidth() * (0.5 + 0.9 * EaseOut(f));
		card.flash:SetWidth(size);
		card.flash:SetHeight(size);
		card.flash:SetAlpha((1 - f) * 0.8);
		card.flash:Show();
	else
		card.flash:Hide();
	end
end

-- The nearest sack that can accept another pickup request.
local pickupTarget;
-- The room the tooltip frame takes past a card's edges, so cards keep apart by it.
local PAD_Y = HAS_AZERITE and 36 or 14;
local VICTORY_PAD_X = HAS_AZERITE and 12 or 8;
local VICTORY_PAD_Y = HAS_AZERITE and 20 or 8;
-- Keep each card at its drop if possible. At a collision, try the shoulders of the
-- already placed cards and keep the free position closest to the drop.
local function FitVictoryCards(cards, width, top, bottom)
	if #cards == 0 then return 1; end
	if width <= 0 or top <= bottom then return nil; end
	local scale, area = 1, 0;
	for _, card in ipairs(cards) do
		scale = math.min(scale, width / card.w, (top - bottom) / card.h);
		area = area + card.w * card.h;
	end
	scale = math.min(scale, math.sqrt(width * (top - bottom) / area));
	while true do
		local gap = 6 * scale;
		for i, card in ipairs(cards) do
			local w, h = card.w * scale, card.h * scale;
			local best, px, py;
			local function Try(x, y)
				x = math.max(w / 2, math.min(width - w / 2, x));
				y = math.max(bottom, math.min(top - h, y));
				local distance = ((x - card.x) / w) ^ 2 + ((y - card.y) / h) ^ 2;
				if best and distance >= best then return; end
				for j = 1, i - 1 do
					local b = cards[j];
					if math.abs(x - b.px) < (w + b.w * scale) / 2 + gap / 2
						and y < b.py + b.h * scale + gap / 2 and b.py < y + h + gap / 2 then
						return;
					end
				end
				best, px, py = distance, x, y;
			end
			Try(card.x, card.y);
			if not best then
				for j = 1, i - 1 do
					local b = cards[j];
					local side = (w + b.w * scale) / 2 + gap;
					local middle = b.py + (b.h * scale - h) / 2;
					Try(b.px - side, middle + h / 4);
					Try(b.px + side, middle - h / 4);
					local stagger = (i % 2 == 0 and 1 or -1) * w / 4;
					Try(card.x + stagger, b.py + b.h * scale + gap);
					Try(card.x - stagger, b.py - h - gap);
				end
			end
			if not best then break; end
			card.px, card.py = px, py;
			if i == #cards then
				for _, placed in ipairs(cards) do
					placed.x, placed.y = placed.px, placed.py;
				end
				return scale;
			end
		end
		scale = scale * 0.85;
	end
end
local function ShowCard(card, scale, alpha, x, y, inset)
	card:SetScale(scale);
	card:SetAlpha(alpha);
	card:ClearAllPoints();
	card:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x / scale, y / scale + inset);
	card:Show();
end

local victoryDetail;
local function ShowVictoryDetail(selected, width, top, bottom)
	if not selected then
		if victoryDetail then victoryDetail:Hide(); end
		return;
	end
	if not victoryDetail then
		victoryDetail = NewCard();
		victoryDetail:SetFrameStrata("TOOLTIP");
	end
	if victoryDetail.bag ~= selected.bag then
		Paint(victoryDetail, selected.bag, true);
		victoryDetail.bag = selected.bag;
	end
	local w = victoryDetail:GetWidth() + VICTORY_PAD_X * 2;
	local h = victoryDetail:GetHeight() + VICTORY_PAD_Y * 2;
	local scale = math.min(0.88, width / w, (top - bottom) / h);
	local offset = (selected.w + w * scale) / 2 + 8;
	local x = selected.x + (selected.x <= width / 2 and offset or -offset);
	x = math.max(w * scale / 2, math.min(width - w * scale / 2, x));
	local y = math.max(bottom, math.min(top - h * scale, selected.y));
	ShowCard(victoryDetail, scale, 1, x, y, VICTORY_PAD_Y);
end

-- A beam of light over a sack worth walking to, seen from afar, in the colour the packs give its
-- set, stars or rarity (AZS_ItemBeam). A glowing column from the sack up BEAM_PIXELS on screen,
-- breathing slowly; under the cards.
local BEAM_PIXELS = 180;
local beams, beamPool = {}, {};

local function BeamColor(bag)
	local hex = AZS_ItemBeam(bag.rarity, bag.stars, bag.set);
	if hex then
		return AZS_HexRgb(hex);
	end
end

-- The column is soft and round, not a box: STRIPS thin upright strips side by side, each fading
-- out upwards, their strength falling off from the middle like a bell, the middle ones white-hot;
-- a glow at the foot, and SPARKS motes rising through it.
local STRIPS, STRIP_W, SPARKS = 13, 4, 6;

local function NewBeam()
	local b = CreateFrame("Frame", nil, UIParent);
	b:SetFrameStrata("BACKGROUND");
	b:SetWidth(STRIPS * STRIP_W);
	b.strips = {};
	for k = 1, STRIPS do
		local t = b:CreateTexture(nil, "ARTWORK");
		t:SetTexture("Interface\\Buttons\\WHITE8X8");
		t:SetBlendMode("ADD");
		t:SetWidth(STRIP_W);
		t:SetPoint("TOP", b, "TOP", (k - (STRIPS + 1) / 2) * STRIP_W, 0);
		t:SetPoint("BOTTOM", b, "BOTTOM", (k - (STRIPS + 1) / 2) * STRIP_W, 0);
		-- How far from the middle, -1 to 1, and the bell's height there.
		local d = (k - (STRIPS + 1) / 2) / ((STRIPS - 1) / 2);
		t.weight = math.exp(-(d * d) / (2 * 0.32 * 0.32));
		b.strips[k] = t;
	end
	b.foot = b:CreateTexture(nil, "OVERLAY");
	b.foot:SetTexture("Interface\\Cooldown\\star4");
	b.foot:SetBlendMode("ADD");
	b.foot:SetPoint("CENTER", b, "BOTTOM", 0, 2);
	b.sparks = {};
	for k = 1, SPARKS do
		local s = b:CreateTexture(nil, "OVERLAY");
		s:SetTexture("Interface\\Cooldown\\star4");
		s:SetBlendMode("ADD");
		s:SetWidth(9);
		s:SetHeight(9);
		s.phase = (k - 1) / SPARKS;
		b.sparks[k] = s;
	end
	return b;
end

-- Paint beam `b` in its colour at time `now`: the bell, the foot and the rising motes.
local function PaintBeam(b, r, g, bl, now)
	local height = b:GetHeight();
	local pulse = 0.85 + 0.15 * math.sin(now * 2.2);
	for _, t in ipairs(b.strips) do
		local w = t.weight;
		-- The middle burns toward white; the edge keeps the colour and fades to nothing.
		local white = w * w * 0.7;
		local cr, cg, cb = r + (1 - r) * white, g + (1 - g) * white, bl + (1 - bl) * white;
		t:SetGradientAlpha("VERTICAL", cr, cg, cb, 0.75 * w * pulse, r, g, bl, 0);
	end
	b.foot:SetVertexColor(r, g, bl);
	b.foot:SetWidth(STRIPS * STRIP_W * 1.6);
	b.foot:SetHeight(STRIPS * STRIP_W * 0.9);
	b.foot:SetAlpha(0.9 * pulse);
	for k, s in ipairs(b.sparks) do
		local p = (now * 0.32 + s.phase) % 1;
		local fade = math.min(1, p * 8) * (1 - p);
		s:ClearAllPoints();
		s:SetPoint("CENTER", b, "BOTTOM", math.sin(now * 1.7 + k * 2.1) * STRIP_W * 2.5, p * height);
		s:SetVertexColor(r + (1 - r) * 0.5, g + (1 - g) * 0.5, bl + (1 - bl) * 0.5);
		s:SetAlpha(fade);
	end
end

local function Beams(playing, now)
	local lit = {};
	for _, bag in ipairs(playing and AZS_BAGS or {}) do
		local r, g, bl = BeamColor(bag);
		local x, y, z = tonumber(bag.x), tonumber(bag.y), tonumber(bag.z);
		if r and bag.id and x then
			-- The camera looks steeply down, so a point high above the sack projects badly: the
			-- column stands a fixed height on screen.
			local bx, by = AZS_WorldToScreen(x, y, z);
			if bx then
				local b = beams[bag.id] or table.remove(beamPool) or NewBeam();
				beams[bag.id] = b;
				lit[bag.id] = true;
				b:ClearAllPoints();
				b:SetHeight(BEAM_PIXELS);
				b:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", bx, by);
				PaintBeam(b, r, g, bl, now);
				b:Show();
			end
		end
	end
	for id, b in pairs(beams) do
		if not lit[id] then
			b:Hide();
			beams[id] = nil;
			table.insert(beamPool, b);
		end
	end
end

-- The sack's own glow is the client's: the chests' gold rim on its model (aura_visual.rs).
local function Project()
	local phase = AZS_RUN and AZS_RUN.ph;
	local claiming = phase == "victory" and AZS_END and (tonumber(AZS_END.claimleft) or 0) > 0
		and not (AZS_VICTORY and AZS_VICTORY.Holding());
	local looting = AZS_WorldToScreen and (phase == "playing" or claiming);
	local now = GetTime();
	ProjectChestBursts(claiming and AZS_WorldToScreen, now);
	Beams(looting, now);
	local hx, hy = HeroAt();
	local seen = {};
	-- First which sacks are near and which is nearest, then the cards.
	local near = {};
	pickupTarget = nil;
	local nearest, best, pickupDistance, pickupVisible;
	for _, bag in ipairs(looting and AZS_BAGS or {}) do
		local id = bag.id;
		local x, y, z = tonumber(bag.x), tonumber(bag.y), tonumber(bag.z);
		if id and x and y and z and hx and hy then
			seen[id] = true;
			-- On the ground, as the server's reach is measured.
			local yards = math.sqrt((x - hx) ^ 2 + (y - hy) ^ 2);
			local s = states[id];
			local open = yards <= SHOW_RANGE or (s and s.open and yards <= HIDE_RANGE);
			if open then
				if not (s and s.open) then
					s = { open = true, at = now };
					states[id] = s;
				end
				local sx, sy = AZS_WorldToScreen(x, y, z + (claiming and VICTORY_LIFT or LIFT));
				local visible = not claiming or sx ~= nil;
				if visible and (not best or yards < best) then
					nearest, best = id, yards;
				end
				if now >= (s.pickupAt or 0) and (not pickupDistance or (visible and not pickupVisible)
					or (visible == pickupVisible and yards < pickupDistance)) then
					pickupTarget, pickupDistance, pickupVisible = id, yards, visible;
				end
				table.insert(near, { bag = bag, s = s, x = sx, y = sy });
			elseif s then
				Release(id);
			end
		end
	end
	-- Project each card from its sack before resolving overlaps for the current phase.
	local placed = {};
	for _, n in ipairs(near) do
		local sx, sy = n.x, n.y;
		local s = n.s;
		if sx then
			local full = n.bag.id == nearest;
			if not s.card then
				s.card = table.remove(pool) or NewCard();
				Paint(s.card, n.bag, full);
				s.fullAt = full and now or nil;
			elseif s.card.full ~= full or s.card.bagId ~= n.bag.id then
				Paint(s.card, n.bag, full);
				s.fullAt = full and now or nil;
			end
			Animate(s, now);
			local scale = claiming and VICTORY_SCALE * math.min(s.scale, 1) or s.scale;
			local layoutScale = claiming and VICTORY_SCALE or scale;
			local padX = claiming and VICTORY_PAD_X * 2 or 0;
			local padY = claiming and VICTORY_PAD_Y * 2 or PAD_Y;
			table.insert(placed, {
				card = s.card, bag = n.bag, scale = scale, alpha = s.alpha, x = sx, y = sy + s.rise,
				w = (s.card:GetWidth() + padX) * layoutScale, h = (s.card:GetHeight() + padY) * layoutScale,
			});
		elseif s.card then
			s.card:Hide();
		end
	end
	table.sort(placed, function(a, b)
		if claiming then
			if a.card.full ~= b.card.full then return a.card.full; end
			return a.bag.id < b.bag.id;
		end
		return a.y < b.y;
	end);
	if claiming then
		local width, height = UIParent:GetWidth(), UIParent:GetHeight();
		local inset = AZS.VictoryRewardInset and AZS.VictoryRewardInset() or 0;
		local bottom = math.min(inset + 8, math.max(0, height - 1));
		local top = bottom + (height - bottom) * 0.62;
		local fit = FitVictoryCards(placed, width, top, bottom);
		local hovered, held;
		local overDetail = victoryDetail and victoryDetail:IsShown() and MouseIsOver(victoryDetail);
		for _, a in ipairs(placed) do
			if fit then
				a.w = a.w * fit;
				a.card.pick:Show();
				ShowCard(a.card, a.scale * fit, a.alpha, a.x, a.y, VICTORY_PAD_Y);
				if not a.card.full and overDetail and victoryDetail.bagId == a.bag.id then
					held = a;
				elseif not a.card.full and not overDetail and MouseIsOver(a.card.pick) then
					hovered = a;
				end
			else
				a.card:Hide();
			end
		end
		ShowVictoryDetail(held or hovered, width, top, bottom);
	else
		if victoryDetail then victoryDetail:Hide(); end
		for i, a in ipairs(placed) do
			for j = 1, i - 1 do
				local b = placed[j];
				local apart = math.abs(a.x - b.x) >= (a.w + b.w) / 2 + 8;
				if not apart and a.y < b.y + b.h then
					a.y = b.y + b.h;
				end
			end
			a.card.pick:Hide();
			ShowCard(a.card, a.scale, a.alpha, a.x, a.y, PAD_Y / 2);
		end
	end
	for id in pairs(states) do
		if not seen[id] then
			Release(id);
		end
	end
end

-- Chests.lua's projection hook runs first, then the sacks'.
local chests = AZS_OnWorldProjected;
function AZS_OnWorldProjected()
	if chests then
		chests();
	end
	Project();
end

-- The Pick Up Loot key (Bindings.xml, F by default).
function AZS_PickUpNearest()
	RequestPickup(pickupTarget);
end
local DEFAULT_KEY = "F";

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	ProjectChestBursts(false, GetTime());
	-- F when the action has no key and F holds nothing but the stock Assist Target, which a run
	-- has no use for (as Mount.lua and Emotes.lua take a free key).
	local held = GetBindingAction(DEFAULT_KEY) or "";
	if not GetBindingKey("AZS_PICKUP") and (held == "" or held == "ASSISTTARGET") then
		SetBinding(DEFAULT_KEY, "AZS_PICKUP");
	end
end);

AZS.On("AZSBAGS", function(msg)
	msg = msg or "";
	local list = {};
	for _, s in ipairs(msg ~= "" and Split(msg, "/") or {}) do
		local f = Split(s, "~");
		if table.getn(f) >= 13 then
			table.insert(list, {
				id = f[1], x = f[2], y = f[3], z = f[4], mx = f[5], my = f[6],
				rarity = tonumber(f[7]) or 0, icon = f[8], name = f[9], ilvl = f[10],
				stats = f[11], up = f[12], use = f[13], kind = f[14], stars = tonumber(f[15]) or 0, set = f[16],
			});
		end
	end
	AZS_BAGS = list;
	-- A sack picked up takes its card with it at the next projection.
end);
