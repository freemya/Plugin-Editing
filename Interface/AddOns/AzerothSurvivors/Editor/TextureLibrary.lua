-- The terrain texture library: the ground textures the install holds, to paint with. A window in the
-- Proving Grounds' look (EditorKit): folders at the left, a grid of live swatches with a search box,
-- and a large look at the texture under the mouse at the right. A click picks a texture and closes
-- the window; the editor then arms its paint brush (AZS.EditorApi.paintTexture).
--
-- The client reads the list in the background: AZS_EditorRequestTerrainTextures() asks for it,
-- AZS_EditorTerrainTextures() answers nil until it is ready. Like the model library, the folder tree
-- and the search take a slice of the list per frame.
if not AZS or not AZS.EditorKit then return end

local kit = AZS.EditorKit
local C = kit.color

local lib = {}
AZS.TextureLibrary = lib

local SCAN_SLICE = 4000
local MAX_TREE_DEPTH = 3
local FOLDER_ROWS = 16
local TILE_W, TILE_H = 104, 104
local SIDE_W, PANE_W = 200, 250

local function api() return AZS.EditorApi end

local function fileName(path) return path:match("[^\\/]+$") or path end
local function shortName(path) return (fileName(path):gsub("%.[%w]+$", "")) end
local function pretty(name)
    name = name:gsub("_", " ")
    return name:sub(1, 1):upper() .. name:sub(2)
end

local win = kit.window({
    name = "AZSTextureLibrary",
    width = 980,
    height = 640,
    title = "Terrain textures",
    subtitle = "Pick a texture, then drag over the ground to paint with it.",
    icon = "Spell_Nature_StoneskinTotem",
})
local frame, inner = win.frame, win.inner
local shownChip = win:Chip("SHOWN", 96, true)
local totalChip = win:Chip("INSTALLED", 96)

local state = { folder = "", query = "" }
local names                       -- the install's terrain textures, once the client has read them
local tree = kit.tree(MAX_TREE_DEPTH)
local job
local grid
local startSearch, paintSide

-- ------------------------------------------------------------------ Side: folders

local side = CreateFrame("Frame", nil, inner)
side.ground = kit.solid(side, "BACKGROUND", 1, 1, 1, 0.025)
side.ground:SetAllPoints(side)
kit.edge(kit.border(side, "BORDER"), { 1, 1, 1 }, 0.06)
kit.heading(side, "FOLDERS"):SetPoint("TOPLEFT", side, "TOPLEFT", 10, -10)
local folderRows, folderVisible, folderOffset = {}, FOLDER_ROWS, 0
for i = 1, FOLDER_ROWS do
    local row = kit.listRow(side, -32 - (i - 1) * 26)
    folderRows[i] = row
end
local folderNote = kit.text(side, 12, GameFontDisableSmall, C.gray)
folderNote:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -36)
folderNote:SetWidth(SIDE_W - 24)

local function setFolder(folder)
    state.folder = folder
    startSearch()
    paintSide()
end

local function folderEntries()
    local out = {}
    if state.folder ~= "" then
        local parent = state.folder:match("^(.*\\)[^\\]+\\$") or ""
        out[#out + 1] = { up = true, folder = parent, label = parent == "" and "All textures" or pretty(parent:match("([^\\]+)\\$")) }
    end
    local node = tree:NodeAt(state.folder)
    if node then
        for _, kid in ipairs(kit.treeKids(node)) do
            out[#out + 1] = { folder = kid.path, label = pretty(kid.name), count = kid.count }
        end
    end
    return out
end

paintSide = function()
    local entries = folderEntries()
    folderOffset = math.max(0, math.min(folderOffset, math.max(0, #entries - folderVisible)))
    for i, row in ipairs(folderRows) do
        local entry = i <= folderVisible and entries[folderOffset + i] or nil
        if entry then
            row.label:SetText(entry.up and ("< " .. entry.label) or entry.label)
            row.count:SetText(entry.count and kit.number(entry.count) or "")
            row.on = false
            row.Paint()
            row:SetScript("OnClick", function() setFolder(entry.folder) end)
            row:Show()
        else
            row:Hide()
        end
    end
    if not names then
        folderNote:SetText("")
    elseif not tree.built then
        folderNote:SetText("Reading the folders…")
    elseif #entries == 0 then
        folderNote:SetText("No folders below here.")
    else
        folderNote:SetText("")
    end
end
side:EnableMouseWheel(true)
side:SetScript("OnMouseWheel", function(_, delta)
    folderOffset = folderOffset - delta * 2
    paintSide()
end)

-- ------------------------------------------------------------------ Middle: search and grid

local middle = CreateFrame("Frame", nil, inner)
local search = kit.input(middle, 300, 26, { hint = "Search by name or folder…", clear = true, letters = 60 })
local crumb = kit.text(middle, 12, GameFontHighlightSmall, C.gray)
local countText = kit.text(middle, 12, GameFontHighlightSmall, C.gray)
countText:SetJustifyH("RIGHT")
local waiting = kit.dots(middle)
local emptyText = kit.text(middle, 15, GameFontHighlight, C.gray)
emptyText:SetJustifyH("CENTER")

-- ------------------------------------------------------------------ Right: a look at one texture

local pane = CreateFrame("Frame", nil, inner)
pane.ground = kit.solid(pane, "BACKGROUND", 1, 1, 1, 0.025)
pane.ground:SetAllPoints(pane)
kit.edge(kit.border(pane, "BORDER"), { 1, 1, 1 }, 0.06)
local look = {}
look.name = kit.text(pane, 16, GameFontHighlight, C.title)
look.name:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -12)
look.name:SetWidth(PANE_W - 28)
look.folder = kit.text(pane, 11, GameFontDisableSmall, C.gray)
look.folder:SetPoint("TOPLEFT", look.name, "BOTTOMLEFT", 0, -4)
look.folder:SetWidth(PANE_W - 28)
look.folder:SetHeight(14)
look.slot = CreateFrame("Frame", nil, pane)
look.slot:SetSize(PANE_W - 24, PANE_W - 24)
look.slot:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -62)
look.slot.ground = kit.solid(look.slot, "BACKGROUND", 0.03, 0.03, 0.05, 1)
look.slot.ground:SetAllPoints(look.slot)
kit.edge(kit.border(look.slot, "OVERLAY"), { 1, 1, 1 }, 0.1)
look.swatch = look.slot:CreateTexture(nil, "ARTWORK")
look.swatch:SetPoint("TOPLEFT", look.slot, "TOPLEFT", 1, -1)
look.swatch:SetPoint("BOTTOMRIGHT", look.slot, "BOTTOMRIGHT", -1, 1)
look.note = kit.text(pane, 12, GameFontHighlightSmall, C.gray)
look.note:SetPoint("TOPLEFT", look.slot, "BOTTOMLEFT", 2, -10)
look.note:SetWidth(PANE_W - 28)
look.note:SetJustifyV("TOP")
look.note:SetText("Hover a swatch to look at it.\nClick one to paint with it.")

local function lookAt(path)
    if not path then
        look.name:SetText("")
        look.folder:SetText("")
        look.swatch:SetTexture(nil)
        look.slot:Hide()
        look.note:Show()
        return
    end
    look.name:SetText(pretty(shortName(path)))
    look.folder:SetText(path:match("^(.*)[\\/][^\\/]*$") or "")
    look.swatch:SetTexture(path)
    look.slot:Show()
    look.note:Hide()
end

local function pick(path)
    if api() and api().paintTexture then api().paintTexture(path) end
end

local function paintTile(card)
    card.ground:SetVertexColor(1, 1, 1, card.hover and 0.1 or 0.04)
    if card.hover then kit.edge(card.frame, { 0.55, 0.5, 0.35 }, 1) else kit.edge(card.frame, { 1, 1, 1 }, 0.07) end
    local c = card.hover and C.title or C.offwhite
    card.name:SetTextColor(c[1], c[2], c[3])
end

grid = kit.grid(middle, {
    cellW = TILE_W, cellH = TILE_H, gap = 6, minCols = 3,
    make = function(_, content)
        local c = CreateFrame("Button", nil, content)
        c:RegisterForClicks("LeftButtonUp")
        c.ground = kit.solid(c, "BACKGROUND", 1, 1, 1, 0.04)
        c.ground:SetAllPoints(c)
        c.frame = kit.border(c, "ARTWORK")
        c.swatch = c:CreateTexture(nil, "ARTWORK")
        c.swatch:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -6)
        c.swatch:SetPoint("TOPRIGHT", c, "TOPRIGHT", -6, -6)
        c.swatch:SetHeight(TILE_H - 40)
        c.name = kit.text(c, 11, GameFontHighlightSmall, C.offwhite)
        c.name:SetJustifyH("CENTER")
        c.name:SetPoint("BOTTOM", c, "BOTTOM", 0, 7)
        c.name:SetSize(TILE_W - 10, 24)
        c.name:SetJustifyV("TOP")
        c:SetScript("OnClick", function(self)
            if self.path then pick(self.path) end
        end)
        c:SetScript("OnEnter", function(self)
            self.hover = true
            paintTile(self)
            lookAt(self.path)
        end)
        c:SetScript("OnLeave", function(self)
            self.hover = nil
            paintTile(self)
        end)
        c:EnableMouseWheel(true)
        c:SetScript("OnMouseWheel", function(_, delta) if grid then grid.onWheel(nil, delta) end end)
        return c
    end,
    bind = function(card, path)
        card.path = path
        card.swatch:SetTexture(path)
        card.name:SetText(shortName(path))
        paintTile(card)
        if card.hover then lookAt(path) end
    end,
    unbind = function(card)
        card.path = nil
        card.swatch:SetTexture(nil)
    end,
    resized = function(card, w) card.name:SetWidth(w - 10) end,
})

-- ------------------------------------------------------------------ Search

local function paintCount()
    local n = job and #job.out or 0
    shownChip:Set(kit.number(n))
    totalChip:Set(names and kit.number(#names) or "…")
    local where = state.folder ~= "" and state.folder:gsub("\\$", ""):gsub("\\", " / ") or "All textures"
    crumb:SetText(where)
    if not names then
        countText:SetText("")
        emptyText:SetText("Reading the installed textures…")
        emptyText:Show()
        waiting:Show()
    elseif job and not job.done then
        countText:SetText("Searching… " .. kit.number(n))
        emptyText:Hide()
        waiting:Show()
    else
        countText:SetText(kit.number(n) .. (n == 1 and " texture" or " textures"))
        if n == 0 then
            emptyText:SetText("No matching textures.")
            emptyText:Show()
        else
            emptyText:Hide()
        end
        waiting:Hide()
    end
end

local function words(text)
    local out = {}
    for word in text:lower():gsub("/", "\\"):gmatch("%S+") do out[#out + 1] = word end
    return out
end

startSearch = function()
    if not names then
        paintCount()
        return
    end
    local ws, prefix = words(state.query), state.folder
    local plen, wordCount = #prefix, #ws
    job = kit.scan(names, function(path)
        if plen > 0 and path:sub(1, plen) ~= prefix then return false end
        for w = 1, wordCount do
            if not path:find(ws[w], 1, true) then return false end
        end
        return true
    end, SCAN_SLICE)
    lib.job = job
    grid:SetItems(job.out)
    paintCount()
end

search.onChange = function(text)
    if text == state.query then return end
    state.query = text
    kit.cancel(lib.typing)
    lib.typing = kit.after(0.22, function()
        lib.typing = nil
        startSearch()
    end)
end
search.onEnter = function()
    kit.cancel(lib.typing)
    lib.typing = nil
    startSearch()
end

-- ------------------------------------------------------------------ Layout and running

local function layout()
    local W = math.max(820, math.min(980, math.floor(UIParent:GetWidth() - 60)))
    local H = math.max(540, math.min(640, math.floor(UIParent:GetHeight() - 60)))
    frame:SetSize(W, H)
    local innerW, innerH = W - 2 * kit.insetX, H - 2 * kit.insetY
    local top, gap = 80, 10
    local bodyH = innerH - top - 8
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", inner, "TOPLEFT", gap, -top)
    side:SetSize(SIDE_W, bodyH)
    folderVisible = math.max(3, math.min(FOLDER_ROWS, math.floor((bodyH - 40) / 26)))
    pane:ClearAllPoints()
    pane:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -gap, -top)
    pane:SetSize(PANE_W, bodyH)
    middle:ClearAllPoints()
    middle:SetPoint("TOPLEFT", inner, "TOPLEFT", 2 * gap + SIDE_W, -top)
    local midW = innerW - SIDE_W - PANE_W - 4 * gap
    middle:SetSize(midW, bodyH)
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
    search:SetSize(midW, 26)
    crumb:ClearAllPoints()
    crumb:SetPoint("TOPLEFT", middle, "TOPLEFT", 2, -38)
    crumb:SetWidth(midW * 0.6)
    countText:ClearAllPoints()
    countText:SetPoint("TOPRIGHT", middle, "TOPRIGHT", -2, -38)
    countText:SetWidth(midW * 0.4)
    grid.viewport:ClearAllPoints()
    grid.viewport:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, -58)
    grid.bar:ClearAllPoints()
    grid.bar:SetPoint("TOPRIGHT", middle, "TOPRIGHT", 0, -58)
    grid:Resize(midW - 14, bodyH - 58)
    emptyText:ClearAllPoints()
    emptyText:SetPoint("CENTER", middle, "CENTER", 0, -20)
    emptyText:SetWidth(midW * 0.7)
    waiting:ClearAllPoints()
    waiting:SetPoint("TOP", emptyText, "BOTTOM", 0, -12)
end

frame:SetScript("OnUpdate", function()
    if not names then
        local list = AZS_EditorTerrainTextures and AZS_EditorTerrainTextures()
        if list then
            names = list
            tree = kit.tree(MAX_TREE_DEPTH)
            paintSide()
            startSearch()
        end
        return
    end
    if not tree.built then
        tree:Step(names, SCAN_SLICE)
        if tree.built then paintSide() end
    end
    if job and not job.done then
        if job:Step() then grid:Grown() end
        paintCount()
    end
end)

frame:SetScript("OnShow", function()
    layout()
    lookAt(nil)
    if not names and AZS_EditorRequestTerrainTextures then AZS_EditorRequestTerrainTextures() end
    paintSide()
    if names then startSearch() else paintCount() end
end)
frame:SetScript("OnHide", function()
    search:ClearFocus()
    kit.cancel(lib.typing)
    lib.typing = nil
    if GameTooltip then GameTooltip:Hide() end
    for _, card in ipairs(grid.cells) do
        card.swatch:SetTexture(nil)
        card.boundIndex = nil
    end
end)

function lib.SetShown(on)
    if on then
        if not frame:IsShown() then kit.open(win) end
    elseif frame:IsShown() then
        frame:Hide()
    end
end
function lib.IsShown() return frame:IsShown() end

lib.grid, lib.state = grid, state
lookAt(nil)
paintCount()
