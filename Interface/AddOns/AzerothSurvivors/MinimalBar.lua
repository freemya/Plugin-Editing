-- The hero menu's scroll bar in the game: ForeverLogin's minimal bar (G.MinimalBar of its glue kit,
-- GlueXML ForeverLoginTemplates.lua), built here from the same atlas pieces. ForeverLogin's in-game
-- half (FrameXML ForeverLoginAtlas.lua) carries the pieces but not the bar.
--
-- AZS.MinimalBar(parent, name), called as the hero menu calls G.MinimalBar: 8 wide, an arrow at each
-- end, a thumb sized to the visible part (at least 23) that drags, a click on the track pages, the
-- whole bar hidden while everything fits (bar.hideIfUnneeded). bar:Configure(total, visible,
-- position) sets it, bar.step is an arrow's move, bar.onScroll(position) hears the player move it.
-- Nil where ForeverLogin's atlas is missing.

local FL = ForeverLogin;
if not (FL and FL.atlas and FL.PlaceAtlas and FL.Hook and FL.atlas["minimal-scrollbar-track-top"]) then
	return;
end

-- The pressed arrows, which the in-game atlas leaves out, as the hero menu's atlas has them.
local PRESSED = {
	["minimal-scrollbar-arrow-top-down"] = { "interface\\ForeverLogin\\buttons\\minimalscrollbarproportional",
		0.835938, 0.968750, 0.015625, 0.187500, 17, 11 },
	["minimal-scrollbar-arrow-bottom-down"] = { "interface\\ForeverLogin\\buttons\\minimalscrollbarproportional-alt",
		0.390625, 0.523438, 0.015625, 0.187500, 17, 11 },
};
for key, entry in pairs(PRESSED) do
	FL.atlas[key] = FL.atlas[key] or entry;
end

local Place, Truthy, SetShown = FL.PlaceAtlas, FL.Truthy, FL.SetShown;

function AZS.MinimalBar(parent, name)
	local bar = CreateFrame("Frame", name, parent);
	bar:SetWidth(8);
	bar.total, bar.visible, bar.position, bar.step = 0, 0, 0, 0;

	local track = CreateFrame("Frame", nil, bar);
	track:SetWidth(8);
	track:SetPoint("TOP", bar, "TOP", 0, -19);
	track:SetPoint("BOTTOM", bar, "BOTTOM", 0, 19);
	track:EnableMouse(true);
	local ph = track:CreateTexture(nil, "ARTWORK");
	Place(ph, "minimal-scrollbar-track-top", true);
	ph:SetPoint("TOPLEFT", track, "TOPLEFT");
	local pb = track:CreateTexture(nil, "ARTWORK");
	Place(pb, "minimal-scrollbar-track-bottom", true);
	pb:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT");
	local pm = track:CreateTexture(nil, "ARTWORK");
	Place(pm, "!minimal-scrollbar-track-middle", true);
	pm:SetPoint("TOPLEFT", ph, "BOTTOMLEFT");
	pm:SetPoint("BOTTOMRIGHT", pb, "TOPRIGHT");

	local cursor = CreateFrame("Button", nil, track);
	cursor:SetWidth(8);
	cursor:SetHitRectInsets(-4, -4, -4, -4);
	local ch = cursor:CreateTexture(nil, "ARTWORK");
	ch:SetPoint("TOPLEFT", cursor, "TOPLEFT");
	local cb = cursor:CreateTexture(nil, "ARTWORK");
	cb:SetPoint("BOTTOMLEFT", cursor, "BOTTOMLEFT");
	local cm = cursor:CreateTexture(nil, "ARTWORK");
	cm:SetPoint("TOPLEFT", ch, "BOTTOMLEFT");
	cm:SetPoint("BOTTOMRIGHT", cb, "TOPRIGHT");
	local function PaintCursor(state)
		local s = state and ("-" .. state) or "";
		Place(ch, "minimal-scrollbar-small-thumb-top" .. s, true);
		Place(cb, "minimal-scrollbar-small-thumb-bottom" .. s, true);
		local e = Place(cm, "minimal-scrollbar-small-thumb-middle" .. s, true);
		-- the middle keeps its native scale instead of stretching
		local h = math.max(0, (cursor:GetHeight() or 0) - ch:GetHeight() - cb:GetHeight());
		cm:SetTexCoord(e[2], e[3], e[4], e[4] + (e[5] - e[4]) * math.min(1, h / e[7]));
	end
	bar.cursor = cursor;

	local function Arrow(top)
		local base = top and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom";
		local f = CreateFrame("Button", nil, bar);
		local t = f:CreateTexture(nil, "ARTWORK");
		local e = Place(t, base, true);
		f:SetWidth(e[6]);
		f:SetHeight(e[7]);
		t:SetPoint("CENTER", f, "CENTER");
		f:SetPoint(top and "TOP" or "BOTTOM", bar, top and "TOP" or "BOTTOM");
		local function Paint()
			local n = base;
			local enabled = Truthy(f:IsEnabled());
			if enabled then
				if f.down then n = base .. "-down"; elseif f.hovered then n = base .. "-over"; end
			end
			Place(t, n, true);
			t:SetDesaturated(not enabled);
			t:ClearAllPoints();
			if f.down and enabled then
				t:SetPoint("CENTER", f, "CENTER", 1, -1);
			else
				t:SetPoint("CENTER", f, "CENTER");
			end
		end
		f:SetScript("OnEnter", function() f.hovered = true; Paint(); end);
		f:SetScript("OnLeave", function() f.hovered = false; Paint(); end);
		f:SetScript("OnMouseDown", function() f.down = true; Paint(); end);
		f:SetScript("OnMouseUp", function() f.down = false; Paint(); end);
		f:SetScript("OnClick", function()
			bar:MoveTo(bar.position + (top and -bar.step or bar.step));
		end);
		f.paint = Paint;
		return f;
	end
	local up, down = Arrow(true), Arrow(false);
	bar.up, bar.down = up, down;

	local function Maximum()
		return math.max(0, bar.total - bar.visible);
	end

	function bar:Reposition()
		local travel = track:GetHeight() or 0;
		local maxValue = Maximum();
		if self.hideIfUnneeded then
			SetShown(self, maxValue > 0);
			-- when the bar appears or hides, bar.onVisibility(hasBar) lets the content resize
			if (maxValue > 0) ~= self.wasNeeded then
				self.wasNeeded = maxValue > 0;
				if self.onVisibility then self.onVisibility(self.wasNeeded); end
			end
		end
		if maxValue <= 0 or travel <= 0 then
			cursor:Hide();
			up:Disable();
			down:Disable();
		else
			local h = math.max(23, travel * self.visible / self.total);
			if h > travel then h = travel; end
			cursor:SetHeight(h);
			cursor:ClearAllPoints();
			cursor:SetPoint("TOP", track, "TOP", 0, -(travel - h) * self.position / maxValue);
			cursor:Show();
			PaintCursor(cursor.down and "down" or (cursor.hovered and "over" or nil));
			if self.position > 0 then up:Enable(); else up:Disable(); end
			if self.position < maxValue then down:Enable(); else down:Disable(); end
		end
		up.paint();
		down.paint();
	end

	function bar:MoveTo(to)
		to = math.max(0, math.min(to, Maximum()));
		if to == self.position then return; end
		self.position = to;
		self:Reposition();
		if self.onScroll then self.onScroll(to); end
	end

	function bar:Configure(total, visible, position)
		self.total, self.visible = total, visible;
		self.position = math.max(0, math.min(position or 0, Maximum()));
		self:Reposition();
	end

	-- drag the thumb (3.3.5 has no mouse tracking: poll in OnUpdate)
	local function MouseY()
		local _, y = GetCursorPosition();
		return y / (track:GetEffectiveScale() or 1);
	end
	cursor:SetScript("OnEnter", function(self) self.hovered = true; bar:Reposition(); end);
	cursor:SetScript("OnLeave", function(self) self.hovered = false; bar:Reposition(); end);
	cursor:SetScript("OnMouseDown", function(self)
		self.down = true;
		self.grab, self.grabPos = MouseY(), bar.position;
		self:SetScript("OnUpdate", function(me)
			local travel = (track:GetHeight() or 0) - (me:GetHeight() or 0);
			if travel > 0 then
				bar:MoveTo(me.grabPos + (me.grab - MouseY()) / travel * Maximum());
			end
		end);
		bar:Reposition();
	end);
	cursor:SetScript("OnMouseUp", function(self)
		self.down = false;
		self:SetScript("OnUpdate", nil);
		bar:Reposition();
	end);
	-- a click on the track moves one page toward the click
	track:SetScript("OnMouseDown", function()
		local y = MouseY();
		if cursor:IsShown() then
			if y > (cursor:GetTop() or 0) then
				bar:MoveTo(bar.position - bar.visible);
			elseif y < (cursor:GetBottom() or 0) then
				bar:MoveTo(bar.position + bar.visible);
			end
		end
	end);
	FL.Hook(bar, "OnSizeChanged", function() bar:Reposition(); end);
	return bar;
end
