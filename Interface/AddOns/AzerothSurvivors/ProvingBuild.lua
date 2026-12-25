-- Proving-only build controls. All mutations use pg commands; account saves are never touched.
function AZS_CreateProvingBuild(parent, api)
	local L, Send, Text, Button = AZS_L, api.Send, api.Text, api.Button;
	local view = CreateFrame("Frame", nil, parent);
	view:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -42);
	view:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 20);
	local state = { tab = "sets", page = 0, stars = 1, rows = {}, tabs = {}, controls = {} };
	local Paint;
	view:EnableMouseWheel(true);
	view:SetScript("OnMouseWheel", function(_, delta) state.page = math.max(0, state.page - delta); Paint(); end);
	-- One star is a text of its own (`1 star`, not `1 stars`); the other counts use the plural's.
	local function starsText(one, many, n)
		n = tonumber(n) or 0;
		return string.format(L[n == 1 and one or many], n);
	end
	local function starMax()
		local max = 0;
		for _, e in ipairs(api.Data().gear or {}) do max = math.max(max, tonumber(e.maxstars) or 0); end
		return max;
	end
	local function label(text, x, y, width)
		local fs = Text(view, 12, GameFontHighlightSmall, { 0.82, 0.84, 0.9 });
		fs:SetPoint("TOPLEFT", view, "TOPLEFT", x, y); fs:SetWidth(width or 680); fs:SetText(text); return fs;
	end
	local function button(text, x, y, width, action)
		local b = Button(view, text, width, 24, action, 12);
		b:SetPoint("TOPLEFT", view, "TOPLEFT", x, y); return b;
	end
	local function control(group, text, x, y, width, action)
		local b = button(text, x, y, width, action);
		state.controls[#state.controls + 1] = { group = group, frame = b }; return b;
	end
	for i, t in ipairs({ { "sets", "Sets" }, { "gear", "Equipment" }, { "perks", "Account talents" }, { "companions", "Companions" }, { "racials", "Racials" } }) do
		local key = t[1];
		state.tabs[key] = button(L[t[2]], (i - 1) * 138, 0, 132, function() state.tab = key; state.page = 0; Paint(); end);
	end
	button(L["Account build"], 0, -32, 132, function() Send("baseline account"); end).tip = L["Copy your account's equipment, talents, companions and racials into this practice build."];
	button(L["Empty build"], 138, -32, 132, function() Send("baseline empty"); end).tip = L["Clear equipment, talents and companions for a clean test. Your account stays unchanged."];
	local note = label(L["Practice only. Changes never spend gold or change your account."], 280, -38, 410);
	local starLabel = label("", 0, -72, 142);
	control("gear", "-", 145, -66, 24, function() state.stars = math.max(0, state.stars - 1); Paint(); end);
	control("gear", "+", 175, -66, 24, function() state.stars = math.min(starMax(), state.stars + 1); Paint(); end);
	local equipSet = control("sets", L["Equip full set"], 212, -66, 175, function()
		if state.set then Send("set " .. state.set .. " " .. state.stars); end
	end);
	equipSet.tip = L["Equip the set and its weapons at the selected stars."];
	control("perks", L["All ranks"], 0, -66, 120, function() Send("perks full"); end);
	control("perks", L["Clear"], 126, -66, 100, function() Send("perks none"); end);
	local training = {};
	for i, t in ipairs({ { "leash", "Leash" }, { "paws", "Paws" }, { "second", "Second companion" } }) do
		local key = t[1]; local x = (i - 1) * 229;
		training[key] = label("", x, -72, 164);
		control("companions", "-", x + 166, -66, 24, function() local tr = api.Data().training or {}; Send("training " .. key .. " " .. math.max(0, (tonumber(tr[key]) or 0) - 1)); end);
		control("companions", "+", x + 194, -66, 24, function() local tr = api.Data().training or {}; Send("training " .. key .. " " .. math.min(key == "second" and 1 or tonumber(tr.maxrank) or 5, (tonumber(tr[key]) or 0) + 1)); end);
	end
	local instinctButtons = {};
	for slot = 1, 2 do
		local n = slot;
		for i, key in ipairs({ "none", "gold", "wisp", "rune" }) do
			local instinct = key;
			local b = control("companions", tostring(n) .. ": " .. L[({ none = "None", gold = "Gold", wisp = "Wisp", rune = "Rune" })[key]], (slot - 1) * 345 + (i - 1) * 85, -96, 81, function() Send("instinct " .. n .. " " .. instinct); end);
			instinctButtons[#instinctButtons + 1] = { button = b, slot = n, key = key };
		end
	end
	control("companions", L["Clear slot 1"], 0, -126, 132, function() Send("companion 1 none"); end);
	control("companions", L["Clear slot 2"], 138, -126, 132, function() Send("companion 2 none"); end);
	local empty = label(L["Waiting for the practice build catalog."], 0, -180, 680);
	local pager = label("", 260, -422, 180); pager:SetJustifyH("CENTER");
	local previous = button(L["Previous"], 168, -416, 88, function() state.page = math.max(0, state.page - 1); Paint(); end);
	local nextPage = button(L["Next"], 446, -416, 88, function() state.page = state.page + 1; Paint(); end);
	-- Under the set list at the left while the Sets tab shows (a set's bonus text runs down the right
	-- and would cover the arrows); at the bottom centre for the other lists.
	local function placePager(underSets)
		previous:ClearAllPoints(); nextPage:ClearAllPoints(); pager:ClearAllPoints();
		if underSets then
			previous:SetWidth(94); nextPage:SetWidth(94); pager:SetWidth(194);
			previous:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -402);
			nextPage:SetPoint("TOPLEFT", view, "TOPLEFT", 100, -402);
			pager:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -432);
		else
			previous:SetWidth(88); nextPage:SetWidth(88); pager:SetWidth(180);
			previous:SetPoint("TOPLEFT", view, "TOPLEFT", 168, -416);
			nextPage:SetPoint("TOPLEFT", view, "TOPLEFT", 446, -416);
			pager:SetPoint("TOPLEFT", view, "TOPLEFT", 260, -422);
		end
	end
	local racialHelp = label(L["Choose one active and one passive racial."], 0, -72, 680);
	local function racial(kind, key)
		local choices = state.racial or {};
		for _, r in ipairs(api.Data().racials or {}) do
			if r.selected == "1" and not choices[r.kind] then choices[r.kind] = r.key; end
		end
		choices[kind] = key; state.racial = choices;
		if choices.active and choices.passive then Send("racials " .. choices.active .. " " .. choices.passive); end
		Paint();
	end

	local setPanel = CreateFrame("Frame", nil, view);
	setPanel:SetAllPoints(view);
	local setButtons, pieceButtons = {}, {};
	local setTitle = Text(setPanel, 17, GameFontHighlight, { 1, 0.87, 0.57 });
	setTitle:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 210, -103);
	setTitle:SetWidth(474);
	local function setText(size, color)
		local fs = Text(setPanel, size, GameFontHighlightSmall, color);
		fs:SetWidth(474);
		return fs;
	end
	local help = setText(11, { 0.77, 0.81, 0.87 });
	help:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 210, -189);
	help:SetText(L["Click a piece to equip it. Right-click to remove it."]);
	local bonusRows = {};
	for i = 1, 2 do
		bonusRows[i] = {
			title = setText(13, { 1, 0.87, 0.57 }),
			effect = setText(12, { 0.9, 0.9, 0.94 }),
			progress = setText(11, { 0.77, 0.81, 0.87 }),
		};
	end
	local function pieceIcon(parent, size)
		local icon = parent:CreateTexture(nil, "ARTWORK");
		icon:SetWidth(size); icon:SetHeight(size);
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92);
		return icon;
	end
	local function setButton(i)
		if setButtons[i] then return setButtons[i]; end
		local b = Button(setPanel, "", 194, 33, function(self)
			state.set = self.rarity; Paint();
		end, 12);
		b:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 0, -102 - (i - 1) * 37);
		b.icon = pieceIcon(b, 25);
		b.icon:SetPoint("LEFT", b, "LEFT", 5, 0);
		b.text:ClearAllPoints(); b.text:SetPoint("LEFT", b.icon, "RIGHT", 7, 0);
		b.count = Text(b, 11, GameFontHighlightSmall, { 0.83, 0.85, 0.9 });
		b.count:SetPoint("RIGHT", b, "RIGHT", -8, 0);
		setButtons[i] = b;
		return b;
	end
	local function pieceButton(i)
		if pieceButtons[i] then return pieceButtons[i]; end
		local b = Button(setPanel, "", 49, 49, function(self, mouse)
			local e = self.entry;
			if mouse == "RightButton" then
				if e.worn == "1" then Send("ungear " .. e.slot); end
			else
				Send("gear " .. e.id .. " " .. math.min(state.stars, tonumber(e.maxstars) or state.stars));
			end
		end, 11);
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
		b:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 210 + (i - 1) * 59, -132);
		b.icon = pieceIcon(b, 43);
		b.icon:SetPoint("CENTER", b, "CENTER", 0, 0);
		b.stars = Text(b, 11, GameFontHighlightSmall, { 1, 0.87, 0.57 });
		b.stars:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 3);
		b:HookScript("OnEnter", function(self)
			local e = self.entry;
			GameTooltip:SetOwner(self, "ANCHOR_TOP");
			GameTooltip:SetText(L[e.name]);
			GameTooltip:AddLine(e.worn == "1" and starsText("Equipped · %d star", "Equipped · %d stars", e.stars) or L["Not equipped"], 0.85, 0.85, 0.9);
			if e.text and e.text ~= "" then GameTooltip:AddLine(L[e.text], 1, 1, 1, true); end
			GameTooltip:Show();
		end);
		pieceButtons[i] = b;
		return b;
	end
	local function values(template, fields)
		return (string.gsub(template, "{(%w+)}", fields));
	end
	local function paintSets(data)
		local list, byTier, wornByTier, selected = {}, {}, {};
		for _, e in ipairs(data.gear or {}) do
			if e.armor == "1" or (not e.armor and (tonumber(e.slot) or 8) < 8) then
				local pieces = byTier[e.rarity] or {};
				byTier[e.rarity] = pieces;
				pieces[#pieces + 1] = e;
				if e.worn == "1" then wornByTier[e.rarity] = (wornByTier[e.rarity] or 0) + 1; end
			end
		end
		local best;
		for _, set in ipairs(data.sets or {}) do
			if byTier[set.rarity] then
				list[#list + 1] = set;
				if set.rarity == state.set then selected = set; end
				if not best or (wornByTier[set.rarity] or 0) > (wornByTier[best.rarity] or 0) then best = set; end
			end
		end
		local pages = math.max(1, math.ceil(#list / 8));
		state.page = math.min(state.page, pages - 1);
		selected = selected or best;
		state.set = selected and selected.rarity;
		for i = 1, 8 do
			local set, b = list[state.page * 8 + i], setButton(i);
			api.Shown(b, set ~= nil);
			if set then
				local pieces = byTier[set.rarity];
				b.rarity = set.rarity;
				b.icon:SetTexture(api.Icon(pieces[1].icon));
				b.text:SetText(L[set.name]);
				b.count:SetText((wornByTier[set.rarity] or 0) .. "/" .. #pieces);
				b.on = set == selected;
				api.PaintButton(b);
			end
		end
		api.Shown(setTitle, selected ~= nil); api.Shown(help, selected ~= nil);
		api.Shown(equipSet, selected ~= nil);
		local pieces = selected and byTier[selected.rarity] or {};
		if selected then
			local color = AZS_GEN.rarityRgb[tonumber(selected.rarity)] or { 1, 0.87, 0.57 };
			local title = L[selected.title or selected.name];
			setTitle:SetText(string.find(title, "^%l") and string.format(L["%s set"], title) or title);
			setTitle:SetTextColor(color[1], color[2], color[3]);
		end
		for i = 1, math.max(#pieces, #pieceButtons) do
			local e, b = pieces[i], pieceButton(i);
			api.Shown(b, e ~= nil);
			if e then
				b.entry = e;
				b.icon:SetTexture(api.Icon(e.icon));
				local worn = e.worn == "1";
				b.icon:SetVertexColor(worn and 1 or 0.65, worn and 1 or 0.65, worn and 1 or 0.65);
				b.stars:SetText(worn and ((e.stars or "0") .. "★") or "");
				b.on = worn;
				api.PaintButton(b);
			end
		end
		local rules = AZS_GEN.setRules;
		local _, token = UnitClass("player");
		local class = token and AZS_GEN.classByToken[token];
		local anchor = help;
		for i, row in ipairs(bonusRows) do
			local bonus;
			if selected and rules and class then
				for _, b in ipairs(AZS_GEN.setBonuses or {}) do
					if b.rarity == tonumber(selected.rarity) and b.pieces == rules.pieces[i] then
						if b.class == class.key then bonus = b; break; end
						if b.class == "" then bonus = b; end
					end
				end
			end
			for _, fs in pairs(row) do api.Shown(fs, bonus ~= nil); end
			if bonus then
				local have, strong = 0, 0;
				-- The stars the set's tier needs: its row in the packs' `tiers` of the set rules, else the rule's own.
				local wake = (rules.tiers and rules.tiers[tonumber(selected.rarity)] or rules).stars;
				for _, e in ipairs(pieces) do
					if e.worn == "1" then
						local stars = tonumber(e.stars) or 0;
						if stars >= wake[i] then have = have + 1; end
						if stars >= rules.empowerStars then strong = strong + 1; end
					end
				end
				local need = rules.pieces[i];
				local active = have >= need;
				local empowered = i == 2 and strong >= need;
				-- A small bonus that `follows` its set shows the empowered numbers with it (no "Empowered" tag).
				local at = (empowered or (bonus.follows and active and strong >= rules.pieces[2])) and 2 or 1;
				-- A bonus that `needs` a talent gives nothing without it: asleep, with the hint, while the practice build lacks it
				-- (Inspect.lua's AZS.SetNeedsText, as the hero menu words it); where the build is not known, the plain requirement.
				local needs, missing = AZS.SetNeedsText(token, bonus.needs, api.Ranks and api.Ranks(token));
				if missing then active, empowered = false, false; end
				row.title:SetText(string.format(L["%d-piece bonus"], need) .. (empowered and "  ·  " .. L["Empowered"] or active and "  ·  " .. L["Active"] or ""));
				row.title:SetTextColor(active and 0.56 or 0.86, active and 0.95 or 0.77, active and 0.59 or 0.57);
				row.effect:SetText(values(L[bonus.text], { v = bonus.v and L[bonus.v[at]], v2 = bonus.v2 and L[bonus.v2[at]], v3 = bonus.v3 and L[bonus.v3[at]] }));
				-- A bonus that needs no star (a starter set's small one) names none.
				local progress = values(wake[i] > 0 and L["{n}/{of} pieces at {stars}+ stars"] or L["{n}/{of} pieces"], { n = math.min(have, need), of = need, stars = wake[i] });
				if i == 2 then
					progress = progress .. "    ·    " .. L["Empowered"] .. ": " ..
						values(L["{n}/{of} pieces at {stars}+ stars"], { n = math.min(strong, need), of = need, stars = rules.empowerStars });
				end
				if needs then progress = progress .. "    ·    " .. needs; end
				row.progress:SetText(progress);
				row.title:ClearAllPoints(); row.title:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14);
				row.effect:ClearAllPoints(); row.effect:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4);
				row.progress:ClearAllPoints(); row.progress:SetPoint("TOPLEFT", row.effect, "BOTTOMLEFT", 0, -4);
				anchor = row.progress;
			end
		end
		return #list, pages;
	end
	-- The server's perk, companion and racial lines carry no icon; the generated content has them by
	-- key (account tree, races, pets). Nothing found shows the question mark, as before.
	local icons = {};
	local function contentIcon(tab, key)
		if not icons[tab] then
			local byKey, gen = {}, AZS_GEN or {};
			if tab == "perks" then
				for _, branch in ipairs(gen.accountTree or {}) do
					for _, t in ipairs(branch.talents or {}) do byKey[t.key] = byKey[t.key] or t.icon; end
				end
			elseif tab == "racials" then
				for _, race in ipairs(gen.races or {}) do
					for _, r in ipairs(race.racials or {}) do byKey[r.key] = byKey[r.key] or r.icon; end
				end
			elseif tab == "companions" then
				for _, pet in ipairs(gen.pets or {}) do byKey[pet.key] = pet.icon; end
			end
			icons[tab] = byKey;
		end
		return icons[tab][key];
	end
	local function row(i)
		if state.rows[i] then return state.rows[i]; end
		local f = CreateFrame("Frame", nil, view); f:SetWidth(688); f:SetHeight(38);
		f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetWidth(30); f.icon:SetHeight(30); f.icon:SetPoint("LEFT", f, "LEFT", 4, 0);
		f.name = Text(f, 13, GameFontHighlightSmall, { 0.93, 0.87, 0.65 }); f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 42, -2); f.name:SetWidth(360);
		f.sub = Text(f, 11, GameFontHighlightSmall, { 0.7, 0.76, 0.84 }); f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3); f.sub:SetWidth(360);
		f:EnableMouse(true);
		f:SetScript("OnEnter", function(self)
			local e = self.entry; if not e then return; end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L[e.name or e.key or "Equipment"]);
			if e.text and e.text ~= "" then GameTooltip:AddLine(L[e.text], 1, 1, 1, true); end
			GameTooltip:Show();
		end);
		f:SetScript("OnLeave", function() GameTooltip:Hide(); end);
		f.buttons = {};
		for j = 1, 3 do
			local index = j;
			local b = Button(f, "", j == 1 and 94 or 74, 24, function()
				local e = f.entry; if not e then return; end
				if state.tab == "gear" then
					if index == 1 then Send("gear " .. e.id .. " " .. math.min(state.stars, tonumber(e.maxstars) or 10));
					elseif index == 2 then Send("gear " .. e.id .. " " .. math.max(0, (tonumber(e.stars) or state.stars) - 1));
					else Send("ungear " .. e.slot); end
				elseif state.tab == "perks" then
					local rank = tonumber(e.rank) or 0; local max = tonumber(e.maxrank) or 0;
					Send("perk " .. e.key .. " " .. (index == 1 and math.min(max, rank + 1) or index == 2 and math.max(0, rank - 1) or max));
				elseif state.tab == "companions" then Send("companion " .. (index == 2 and 2 or 1) .. " " .. e.key);
				else racial(e.kind, e.key); end
			end, 12);
			b:SetPoint("LEFT", f, "LEFT", 418 + (j - 1) * 88, 0); f.buttons[j] = b;
		end
		state.rows[i] = f; return f;
	end
	function Paint()
		local data = api.Data();
		if state.snapshot ~= data then state.racial = nil; state.snapshot = data; end
		state.stars = math.min(state.stars, starMax());
		api.Shown(racialHelp, state.tab == "racials");
		for key, b in pairs(state.tabs) do b.on = key == state.tab; api.PaintButton(b); end
		for _, c in ipairs(state.controls) do api.Shown(c.frame, c.group == state.tab or c.group == "gear" and state.tab == "sets"); end
		api.Shown(starLabel, state.tab == "gear" or state.tab == "sets");
		starLabel:SetText(starsText("Equip at %d star", "Equip at %d stars", state.stars));
		api.Shown(setPanel, state.tab == "sets");
		local tr = data.training or {};
		for key, fs in pairs(training) do api.Shown(fs, state.tab == "companions"); fs:SetText(L[({leash="Leash",paws="Paws",second="Second companion"})[key]] .. " " .. tostring(tr[key] or 0) .. "/" .. tostring(key == "second" and 1 or tr.maxrank or 5)); end
		for _, e in ipairs(instinctButtons) do e.button.on = (tr["instinct" .. e.slot] or "none") == e.key; api.PaintButton(e.button); end
		if state.tab == "sets" then
			for _, f in ipairs(state.rows) do f:Hide(); end
			local count, pages = paintSets(data);
			placePager(true);
			api.Shown(empty, count == 0);
			api.Shown(pager, pages > 1); api.Shown(previous, pages > 1); api.Shown(nextPage, pages > 1);
			pager:SetText(string.format(L["Page %d / %d"], state.page + 1, pages));
			return;
		end
		placePager(false);
		api.Shown(pager, true); api.Shown(previous, true); api.Shown(nextPage, true);
		local list = data[state.tab] or {};
		local per = state.tab == "companions" and 6 or 8;
		local pages = math.max(1, math.ceil(#list / per)); state.page = math.min(state.page, pages - 1);
		local top = state.tab == "companions" and -158 or -102;
		for i = 1, 8 do
			-- Past `per` the entry is `false`, not nil: only a real entry shows its row.
			local e = i <= per and list[state.page * per + i]; local f = row(i); api.Shown(f, e and true or false);
			if e then
				f.entry = e; f:ClearAllPoints(); f:SetPoint("TOPLEFT", view, "TOPLEFT", 0, top - (i - 1) * 38);
				f.name:SetText(L[e.name or e.key]); f.icon:SetTexture(api.Icon(e.icon or contentIcon(state.tab, e.key)));
				local a, b, c;
				local selected = state.racial and state.racial[e.kind] == e.key or not state.racial and e.selected == "1";
				if state.tab == "gear" then
					f.sub:SetText(L[e.slot] .. "  ·  " .. (e.worn == "1" and starsText("Equipped · %d star", "Equipped · %d stars", tonumber(e.stars) or 1) or L["Not equipped"]));
					a, b, c = L["Equip"], L["- Star"], L["Remove"];
				elseif state.tab == "perks" then
					f.sub:SetText(L[e.branch or ""] .. "  ·  " .. tostring(e.rank or 0) .. "/" .. tostring(e.maxrank or 0)); a, b, c = "+", "-", L["Max"];
				elseif state.tab == "companions" then
					f.sub:SetText(e.selected1 == "1" and L["Slot 1"] or e.selected2 == "1" and L["Slot 2"] or L["Not selected"]); a, b = L["Slot 1"], L["Slot 2"];
				else f.sub:SetText(L[e.kind == "active" and "Active" or "Passive"] .. (selected and "  ·  " .. L["Selected"] or "")); a = L["Select"];
				end
				for j, text in ipairs({ a or "", b or "", c or "" }) do
					local bt = f.buttons[j]; api.Shown(bt, text ~= ""); bt.text:SetText(text);
					bt.on = j == 1 and (e.worn == "1" or selected or e.selected1 == "1") or state.tab == "companions" and j == 2 and e.selected2 == "1";
					local enabled = true;
					if state.tab == "gear" and j > 1 then enabled = e.worn == "1" and (j ~= 2 or (tonumber(e.stars) or 0) > 0);
					elseif state.tab == "perks" then enabled = j == 2 and (tonumber(e.rank) or 0) > 0 or j ~= 2 and (tonumber(e.rank) or 0) < (tonumber(e.maxrank) or 0);
					elseif state.tab == "companions" and j == 2 then enabled = (tonumber(tr.second) or 0) > 0; end
					if enabled then bt:Enable(); else bt:Disable(); end
					api.PaintButton(bt);
				end
			end
		end
		api.Shown(empty, #list == 0);
		pager:SetText(string.format(L["Page %d / %d"], state.page + 1, pages));
	end
	view.Paint = Paint;
	view:Hide(); return view;
end
