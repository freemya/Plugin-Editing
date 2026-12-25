-- Blizzard's own windows (the Game Menu, Video, Sound, Interface and Key Bindings) are built from the
-- client's GlobalStrings, which are the enUS install's whatever the interface language, so they
-- stayed English next to the interface's own translated words. Each language's
-- Locale_<lang>_Stock.lua says what its words are for the client's English ones (AZS_StockStrings,
-- Locale.lua); this file puts them in place, in three ways:
--   * every global that holds one of those English texts takes the language's, so a window that
--     reads its words when it shows (the Game Menu's Sound button, the Video quality line) speaks it;
--   * the labels, buttons, tooltips and category names the windows were built with are set again;
--   * a button whose text no longer fits its art shrinks it, as the hero menu's buttons do.
-- One file that runs twice, in the hero menu (assets/ui/survivors/SurvivorsStock.lua) and in the
-- world (AzerothSurvivors/StockText.lua, a copy). A window the client has not made yet is skipped
-- until it shows or its addon loads.

local stockText = AZS_StockText;
if not stockText or AZS_LOCALE == "enUS" then
	return;
end

local ROOTS = { "GameMenuFrame", "VideoOptionsFrame", "AudioOptionsFrame", "InterfaceOptionsFrame", "KeyBindingFrame" };
-- The panels of these windows carry their category's name, which the category list shows.
local CONTAINERS = { "VideoOptionsFramePanelContainer", "AudioOptionsFramePanelContainer", "InterfaceOptionsFramePanelContainer" };
-- Texts a control keeps in a field (the client reads them when the mouse enters).
local FIELDS = { "tooltipText", "tooltipRequirement", "tooltip" };
-- A box's label is as wide as its column: a longer one wraps instead of running over the next column
-- or past the window's edge.
local LABEL_WIDTH = 210;

-- ─── Globals ─────────────────────────────────────────────────────────────────────────────────────

-- Assigning to a field the table already has is allowed while it is walked.
local function TranslateGlobals()
	for name, value in pairs(_G) do
		if type(name) == "string" and type(value) == "string" and string.find(name, "^[A-Z][A-Z0-9_]*$") then
			local text = stockText(value);
			if text and text ~= value then
				_G[name] = text;
			end
		end
	end
end

-- ─── Fit ─────────────────────────────────────────────────────────────────────────────────────────

-- A button's label that runs over its art shrinks until it sits inside: the buttons are sized for
-- the English words. The label's font objects (normal, highlight, disabled) give way to smaller
-- copies, which the button keeps through its states; a label that fits takes the originals back.
local FIT_EDGE, FIT_STEP, FIT_MIN = 12, 0.05, 0.7;
local FIT_STATES = { "Normal", "Highlight", "Disabled" };
local fitFonts = {};

local function SmallerFont(orig, scale)
	local path, size, flags = orig:GetFont();
	if not (path and size) then
		return orig;
	end
	local px = math.floor(size * scale);
	local sizes = fitFonts[orig];
	if not sizes then
		sizes = {};
		fitFonts[orig] = sizes;
	end
	if not sizes[px] then
		-- CreateFont wants a name (it becomes a global); one a size keeps the copy the same on a reload.
		local copy = CreateFont("AzerothSurvivorsStockFit_" .. (orig:GetName() or "Font") .. "_" .. px);
		copy:CopyFontObject(orig);
		copy:SetFont(path, px, flags);
		sizes[px] = copy;
	end
	return sizes[px];
end

local function FitButton(b)
	local fs = b:GetFontString();
	if not fs then
		return;
	end
	local base = b.azsFitBase;
	if not base then
		base = { b:GetNormalFontObject(), b:GetHighlightFontObject(), b:GetDisabledFontObject() };
		b.azsFitBase = base;
	end
	local function apply(scale)
		for i = 1, table.getn(FIT_STATES) do
			if base[i] then
				b["Set" .. FIT_STATES[i] .. "FontObject"](b, scale < 1 and SmallerFont(base[i], scale) or base[i]);
			end
		end
	end
	if not base[1] then
		return;
	end
	apply(1);
	local room, scale = (b:GetWidth() or 0) - 2 * FIT_EDGE, 1;
	while room > 0 and scale > FIT_MIN and (fs:GetStringWidth() or 0) > room do
		scale = scale - FIT_STEP;
		apply(scale);
	end
end

-- ─── Frames ──────────────────────────────────────────────────────────────────────────────────────

-- A text object (a label or a button) says the language's words for the client's English ones;
-- true when it changed.
local function Retext(object)
	local text = object:GetText();
	if text and text ~= "" then
		local translated = stockText(text);
		if translated and translated ~= text then
			object:SetText(translated);
			return true;
		end
	end
	return false;
end

local function Walk(frame, seen)
	if seen[frame] then
		return;
	end
	seen[frame] = true;
	local kind = frame:GetObjectType();
	-- An edit box's text is the player's own.
	if kind ~= "EditBox" and frame.GetText then
		Retext(frame);
	end
	for i = 1, table.getn(FIELDS) do
		local value = frame[FIELDS[i]];
		if type(value) == "string" then
			local translated = stockText(value);
			if translated then
				frame[FIELDS[i]] = translated;
			end
		end
	end
	local name = frame:GetName();
	local label = kind == "CheckButton" and name and _G[name .. "Text"];
	local relabelled = false;
	local regions = { frame:GetRegions() };
	for i = 1, table.getn(regions) do
		if regions[i].GetText and Retext(regions[i]) and regions[i] == label then
			relabelled = true;
		end
	end
	-- A box's new label: its column's width at most, unless a window already gave it a narrower one.
	if relabelled and (label:GetStringWidth() or 0) > LABEL_WIDTH then
		local set = label:GetWidth() or 0;
		if set == 0 or set > LABEL_WIDTH then
			label:SetWidth(LABEL_WIDTH);
			label:SetJustifyH("LEFT");
		end
	end
	if kind == "Button" then
		FitButton(frame);
	end
	local children = { frame:GetChildren() };
	for i = 1, table.getn(children) do
		Walk(children[i], seen);
	end
end

-- The metal header over the Game Menu (ForeverLogin's) is as wide as its title was.
local function ResizeGameMenuHeader()
	local menu = ForeverLogin and ForeverLogin.GameMenu;
	local header = menu and menu.header;
	if header and header.Place and header.Text then
		header:Place(header.Text:GetText());
	end
end

local hooked = {};

local function TranslateWindow(name)
	local frame = _G[name];
	if not frame then
		return;
	end
	Walk(frame, {});
	if not hooked[name] and frame.HookScript then
		hooked[name] = true;
		-- The client sets some texts as a window shows (a window's header, a list's rows).
		frame:HookScript("OnShow", function()
			TranslateWindow(name);
		end);
	end
end

function AZS_ApplyStockText()
	TranslateGlobals();
	for i = 1, table.getn(CONTAINERS) do
		local container = _G[CONTAINERS[i]];
		if container then
			local panels = { container:GetChildren() };
			for p = 1, table.getn(panels) do
				local name = panels[p].name;
				if type(name) == "string" and stockText(name) then
					panels[p].name = stockText(name);
				end
			end
		end
	end
	for i = 1, table.getn(ROOTS) do
		TranslateWindow(ROOTS[i]);
	end
	ResizeGameMenuHeader();
end

AZS_ApplyStockText();

-- In the world the windows the addons add to are all there once this addon has loaded, and the
-- Key Bindings window when the client loads it.
local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, event, name)
	if name == "AzerothSurvivors" or name == "Blizzard_BindingUI" then
		AZS_ApplyStockText();
	end
end);
