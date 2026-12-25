-- The model library: every model the game archives hold, in a window built like the Proving
-- Grounds'. A side column picks what to look at (all models, the favourites, the recent picks) and
-- walks the archive's folders; the middle is a grid of live 3D thumbnails with a search box; the
-- right shows the picked model large, turning, with its size, and places it on the map.
--
-- The editor (SurvivorsEditor.lua) shows and hides it through AZS.ModelLibrary.SetShown and answers
-- to it through AZS.EditorApi (getModel, place, libraryClosed). The catalogue comes from the
-- client's asset index (AZS_EditorModelsReady, AZS_EditorModelCatalogue); favourites and recent picks
-- stay where the old catalogue kept them, in AZS_SETTINGS.editorModelCatalogue.
--
-- Nothing here scans the catalogue in one go: the folder tree, the search and the thumbnail loads
-- each take a slice per frame, so typing, scrolling and opening never stall on a big archive.
if not AZS or not AZS.EditorKit then return end

local kit = AZS.EditorKit
local C = kit.color
local WHITE = kit.WHITE

local lib = {}
AZS.ModelLibrary = lib

local SCAN_SLICE = 4000     -- catalogue entries a frame scans (tree build, search)
local LOADS_PER_FRAME = 2   -- thumbnails a frame hands to the model loader
local MAX_TREE_DEPTH = 5
local FOLDER_ROWS = 14
local TILE_W, TILE_H = 116, 116
local KINDS = { { "all", "All" }, { "props", "Props" }, { "buildings", "Buildings" } }
local SCOPES = {
    { "browse", "Browse", "Interface\\Icons\\INV_Misc_Bag_10" },
    { "favorites", "Favorites", "Interface\\Icons\\INV_Misc_Gem_Variety_01" },
    { "recent", "Recent", "Interface\\Icons\\INV_Misc_PocketWatch_01" },
}

local function api() return AZS.EditorApi end

-- ------------------------------------------------------------------ Saved choices

local function settings()
    AZS_SETTINGS = AZS_SETTINGS or {}
    AZS_SETTINGS.editorModelCatalogue = AZS_SETTINGS.editorModelCatalogue or {}
    local s = AZS_SETTINGS.editorModelCatalogue
    s.favorites = s.favorites or {}
    s.recent = s.recent or {}
    s.view = s.view or {}
    return s
end

local function favoriteCount()
    local n = 0
    for _ in pairs(settings().favorites) do n = n + 1 end
    return n
end

local function isBuilding(path) return path:sub(-4):lower() == ".wmo" end

local function fileName(path)
    return path:match("[^\\/]+$") or path
end

local function shortName(path)
    return (fileName(path):gsub("%.[%w]+$", ""))
end

local function pretty(name)
    name = name:gsub("_", " ")
    return name:sub(1, 1):upper() .. name:sub(2)
end

-- The last `n` folders of a path: "…\passivedoodads\trees".
local function folderTail(path, n)
    local folder = path:match("^(.*)[\\/][^\\/]*$") or ""
    local parts = {}
    for part in folder:gmatch("[^\\/]+") do parts[#parts + 1] = part end
    if #parts <= n then return table.concat(parts, "\\") end
    return "…\\" .. table.concat(parts, "\\", #parts - n + 1)
end

local function rememberRecent(path)
    local recent = settings().recent
    for i, previous in ipairs(recent) do
        if previous == path then
            table.remove(recent, i)
            break
        end
    end
    table.insert(recent, 1, path)
    while #recent > 24 do table.remove(recent) end
end

-- ------------------------------------------------------------------ A 3D pane

-- Where the model's bounds centre sits in the pane under the pane's tilt, at the pane's scale: the
-- old catalogue's maths, kept as it was.
local function frameModel(m, facing)
    local c, s = math.cos(facing), math.sin(facing)
    local x, y, z = m.cx or 0, m.cy or 0, m.cz or 0
    local dx = x * c - y * s
    local yz = x * s + y * c
    local dy = yz * math.cos(m.tilt) - z * math.sin(m.tilt)
    local dz = yz * math.sin(m.tilt) + z * math.cos(m.tilt)
    if m.fitScale then m:SetModelScale(m.fitScale * (m.zoom or 1)) end
    local scale = 1280 * m:GetModelScale()
    m:SetFacing(facing)
    m:SetPosition((m.pw / 2 - dx * scale) / m.units, (m.ph / 2 - dy * scale) / m.units, -dz * scale / m.units)
end

local function sizePane(m, w, h)
    m:SetSize(w, h)
    m.pw, m.ph = w, h
    m.units = 768 * math.sqrt((w / h) ^ 2 + 1)
    if m.path then m.needsFit = true end
end

local function newPane(parent, w, h)
    local m = CreateFrame("Model", nil, parent)
    m:SetFrameLevel(parent:GetFrameLevel() + 3)
    m.tilt = -1.12
    m.cx, m.cy, m.cz = 0, 0, 0
    m.pw, m.ph, m.units = w, h, 768 * math.sqrt((w / h) ^ 2 + 1)
    m:SetSize(w, h)
    frameModel(m, 0)
    m:SetLight(1, 0, -0.4, -0.6, -0.7, 0.55, 1, 1, 1, 0.9, 1, 1, 1)
    m:SetTilt(m.tilt)
    m:SetCamera(-1)
    m:SetScript("OnUpdate", function(self)
        if not self.needsFit then return end
        local x0, y0, z0, x1, y1, z1
        if self.GetModelBounds then x0, y0, z0, x1, y1, z1 = self:GetModelBounds() end
        if x0 then
            local x, y, z = x1 - x0, y1 - y0, z1 - z0
            local diameter = math.sqrt(x * x + y * y + z * z)
            if diameter > 0 and diameter < math.huge then
                self.cx, self.cy, self.cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
                self.fitScale = math.min(self.pw, self.ph) * 0.90 / (1280 * diameter)
                self.size = { x, y, z }
                frameModel(self, self:GetFacing())
                self.needsFit = nil
                kit.fade(self, 1, 0.22)
                if self.onFit then self.onFit(self) end
                return
            end
        end
        if GetTime() - (self.fitStart or 0) > 2.5 then
            self.needsFit = nil
            kit.fade(self, 1, 0.2)
        end
    end)
    return m
end

local function loadModel(m, path)
    if m.path == path then
        m:Show()
        return
    end
    kit.cancel(m.fadeTween)
    m.fadeTween = nil
    m.path, m.size = path, nil
    m:SetModel(path)
    m:SetCamera(-1)
    m.cx, m.cy, m.cz = 0, 0, 0
    m.fitScale, m.zoom = nil, 1
    m:SetModelScale(0.015)
    frameModel(m, -0.55)
    m.needsFit, m.fitStart = true, GetTime()
    m:SetAlpha(0)
    m:Show()
end

local function clearModel(m)
    kit.cancel(m.fadeTween)
    m.fadeTween = nil
    if m.path then
        m:ClearModel()
        m.path, m.size = nil, nil
    end
    m.needsFit = nil
    m:SetAlpha(1)
    m:Hide()
end

-- ------------------------------------------------------------------ The window

local win = kit.window({
    name = "AZSModelLibrary",
    width = 1100,
    height = 690,
    title = "Model library",
    subtitle = "Every model the game archives hold. Pick one, then place it on your map.",
    icon = "INV_Misc_Bag_10",
})
lib.win = win
local frame, inner = win.frame, win.inner
local shownChip = win:Chip("SHOWN", 96, true)
local recentChip = win:Chip("RECENT", 70)
local favoriteChip = win:Chip("FAVORITES", 84)

local sideW, detailW = 210, 330
local state = { scope = "browse", folder = "", kind = "all", query = "", selected = nil, spin = true }
local catalogue          -- the archive's models, once the client has indexed them
local tree = kit.tree(MAX_TREE_DEPTH)   -- the folders of the catalogue, built a slice a frame
local job                -- the running search: { i, out, source, words, prefix, kind }
local layoutNow          -- set below
local grid, detail = nil, {}

-- ------------------------------------------------------------------ Side column

local side = CreateFrame("Frame", nil, inner)
side.ground = kit.solid(side, "BACKGROUND", 1, 1, 1, 0.025)
side.ground:SetAllPoints(side)
kit.edge(kit.border(side, "BORDER"), { 1, 1, 1 }, 0.06)

local scopeHead = kit.heading(side, "SHOW")
scopeHead:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -10)
local scopeRows = {}
local folderHead = kit.heading(side, "FOLDERS")
local folderRows = {}
local folderNote = kit.text(side, 12, GameFontDisableSmall, C.gray)
folderNote:SetJustifyH("LEFT")

local startSearch, paintSide, selectModel, toggleFavorite

local function setScope(scope)
    if state.scope == scope then return end
    state.scope = scope
    settings().view.scope = scope
    startSearch()
    paintSide()
end

local function setFolder(folder)
    state.folder = folder
    settings().view.folder = folder
    startSearch()
    paintSide()
end

for i, def in ipairs(SCOPES) do
    local row = kit.listRow(side, -28 - (i - 1) * 28, true)
    row.icon:SetTexture(def[3])
    row.label:SetText(def[2])
    row:SetScript("OnClick", function() setScope(def[1]) end)
    scopeRows[def[1]] = row
end

local FOLDER_HEAD_Y = -28 - #SCOPES * 28 - 12
local FOLDER_TOP = FOLDER_HEAD_Y - 22
folderHead:SetPoint("TOPLEFT", side, "TOPLEFT", 10, FOLDER_HEAD_Y)
folderNote:SetPoint("TOPLEFT", side, "TOPLEFT", 12, FOLDER_TOP - 4)
folderNote:SetWidth(210 - 24)
for i = 1, FOLDER_ROWS do
    local row = kit.listRow(side, FOLDER_TOP - (i - 1) * 26)
    folderRows[i] = row
end
local folderOffset, folderVisible = 0, FOLDER_ROWS

local function folderEntries()
    local out = {}
    if state.scope ~= "browse" then return out end
    local node = tree:NodeAt(state.folder)
    if state.folder ~= "" then
        local parent = state.folder:match("^(.*\\)[^\\]+\\$") or ""
        out[#out + 1] = { up = true, folder = parent, label = parent == "" and "All models" or pretty(parent:match("([^\\]+)\\$")) }
    end
    if node then
        for _, kid in ipairs(kit.treeKids(node)) do
            out[#out + 1] = { folder = kid.path, label = pretty(kid.name), count = kid.count }
        end
    end
    return out
end

paintSide = function()
    for _, def in ipairs(SCOPES) do
        local row = scopeRows[def[1]]
        row.on = state.scope == def[1]
        row.Paint()
    end
    scopeRows.favorites.count:SetText(kit.number(favoriteCount()))
    scopeRows.recent.count:SetText(kit.number(#settings().recent))
    scopeRows.browse.count:SetText(catalogue and kit.number(#catalogue) or "")
    favoriteChip:Set(kit.number(favoriteCount()))
    recentChip:Set(kit.number(#settings().recent))
    local entries = folderEntries()
    local maxOffset = math.max(0, #entries - folderVisible)
    folderOffset = math.max(0, math.min(folderOffset, maxOffset))
    for i, row in ipairs(folderRows) do
        local entry = i <= folderVisible and entries[folderOffset + i] or nil
        if entry then
            row.entry = entry
            row.label:SetText(entry.up and ("< " .. entry.label) or entry.label)
            row.count:SetText(entry.count and kit.number(entry.count) or "")
            row.on = false
            row.Paint()
            row:SetScript("OnClick", function() setFolder(entry.folder) end)
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
    if state.scope ~= "browse" then
        folderNote:SetText("Folders belong to Browse.")
        folderNote:Show()
    elseif not tree.built then
        folderNote:SetText(catalogue and "Reading the folders…" or "")
        folderNote:Show()
    elseif #entries == 0 then
        folderNote:SetText("No folders below here.")
        folderNote:Show()
    else
        folderNote:Hide()
    end
end

side:EnableMouseWheel(true)
side:SetScript("OnMouseWheel", function(_, delta)
    folderOffset = folderOffset - delta * 2
    paintSide()
end)

-- ------------------------------------------------------------------ Middle: search and grid

local middle = CreateFrame("Frame", nil, inner)
local search = kit.input(middle, 200, 26, { hint = "Search by name or folder…", clear = true, letters = 60 })
local kindButtons = {}
local crumb = kit.text(middle, 12, GameFontHighlightSmall, C.gray)
local countText = kit.text(middle, 12, GameFontHighlightSmall, C.gray)
countText:SetJustifyH("RIGHT")
local waiting = kit.dots(middle)
local emptyText = kit.text(middle, 15, GameFontHighlight, C.gray)
emptyText:SetJustifyH("CENTER")

local function paintKinds()
    for _, def in ipairs(KINDS) do
        local b = kindButtons[def[1]]
        b.selected = state.kind == def[1]
        b.Paint()
    end
end

for _, def in ipairs(KINDS) do
    local b = kit.button(middle, def[2], 78, 26, function()
        if state.kind == def[1] then return end
        state.kind = def[1]
        settings().view.kind = def[1]
        paintKinds()
        startSearch()
    end, 12)
    kindButtons[def[1]] = b
end

local function tileTip(self)
    if not (GameTooltip and self.path) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(shortName(self.path), 1, 0.82, 0.35, 1, true)
    GameTooltip:AddLine(self.path, 0.7, 0.7, 0.75, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to look at it. Double-click to place it. Right-click to favorite it.", 0.5, 0.8, 1, true)
    GameTooltip:Show()
end

local queue = {}           -- tiles waiting for their model to load, oldest first
local function enqueue(card)
    if card.queued then return end
    card.queued = true
    queue[#queue + 1] = card
end

local function paintTile(card)
    local path = card.path
    if not path then return end
    local selected = path == state.selected
    local heat = card.hover and 1 or 0
    card.ground:SetVertexColor(1, 1, 1, selected and 0.09 or heat > 0 and 0.08 or 0.04)
    card.wash:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], selected and 0.09 or 0)
    if selected then
        kit.edge(card.frame, C.gold, 0.9)
    elseif heat > 0 then
        kit.edge(card.frame, { 0.55, 0.5, 0.35 }, 1)
    else
        kit.edge(card.frame, { 1, 1, 1 }, 0.07)
    end
    local c = selected and C.title or C.offwhite
    card.name:SetTextColor(c[1], c[2], c[3])
end

local function makeTile(i, content)
    local c = CreateFrame("Button", nil, content)
    c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    c.ground = kit.solid(c, "BACKGROUND", 1, 1, 1, 0.04)
    c.ground:SetAllPoints(c)
    c.wash = kit.solid(c, "BORDER", C.gold[1], C.gold[2], C.gold[3], 0)
    c.wash:SetAllPoints(c)
    c.frame = kit.border(c, "ARTWORK")
    c.holder = kit.text(c, 11, GameFontDisableSmall, C.dim)
    c.holder:SetJustifyH("CENTER")
    c.holder:SetPoint("TOP", c, "TOP", 0, -30)
    c.model = newPane(c, TILE_W - 12, TILE_H - 38)
    c.model:SetPoint("TOP", c, "TOP", 0, -5)
    c.model:Hide()
    c.name = kit.text(c, 11, GameFontHighlightSmall, C.offwhite)
    c.name:SetJustifyH("CENTER")
    c.name:SetJustifyV("TOP")
    c.name:SetPoint("BOTTOM", c, "BOTTOM", 0, 6)
    c.name:SetSize(TILE_W - 12, 26)
    c.badge = kit.text(c, 11, GameFontNormalSmall, C.orange)
    c.badge:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -5)
    c.badge:SetText("WMO")
    c.badge:Hide()
    c.star = kit.text(c, 14, GameFontNormalSmall, C.orange)
    c.star:SetPoint("TOPRIGHT", c, "TOPRIGHT", -6, -4)
    c.star:SetText("*")
    c.star:Hide()
    c:SetScript("OnClick", function(self, mouse)
        if not self.path then return end
        if mouse == "RightButton" then toggleFavorite(self.path) else selectModel(self.path) end
    end)
    c:SetScript("OnDoubleClick", function(self, mouse)
        if mouse and mouse ~= "LeftButton" then return end
        if not self.path then return end
        selectModel(self.path)
        if GameTooltip then GameTooltip:Hide() end
        if api() then api().place(self.path) end
    end)
    c:SetScript("OnEnter", function(self)
        self.hover = true
        paintTile(self)
        tileTip(self)
    end)
    c:SetScript("OnLeave", function(self)
        self.hover = nil
        paintTile(self)
        if GameTooltip then GameTooltip:Hide() end
    end)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(_, delta) if grid then grid.onWheel(nil, delta) end end)
    return c
end

local function bindTile(card, path)
    card.path = path
    card.want = GetTime()
    card.name:SetText(shortName(path))
    if isBuilding(path) then
        card.badge:Show()
        card.holder:SetText("Building")
        card.holder:Show()
        clearModel(card.model)
    else
        card.badge:Hide()
        if card.model.path ~= path then
            clearModel(card.model)
            card.holder:SetText("…")
            card.holder:Show()
        end
        enqueue(card)
    end
    if settings().favorites[path] then card.star:Show() else card.star:Hide() end
    paintTile(card)
    if GameTooltip and GameTooltip:IsOwned(card) then tileTip(card) end
end

local function unbindTile(card)
    card.path = nil
    clearModel(card.model)
    card.holder:Hide()
    card.badge:Hide()
    card.star:Hide()
end

grid = kit.grid(middle, {
    cellW = TILE_W, cellH = TILE_H, gap = 6, minCols = 3,
    make = makeTile, bind = bindTile, unbind = unbindTile,
    resized = function(card, w, h)
        card.name:SetWidth(w - 12)
        sizePane(card.model, math.max(40, w - 12), h - 38)
    end,
})

-- ------------------------------------------------------------------ Right: the picked model

local pane = CreateFrame("Frame", nil, inner)
pane.ground = kit.solid(pane, "BACKGROUND", 1, 1, 1, 0.025)
pane.ground:SetAllPoints(pane)
kit.edge(kit.border(pane, "BORDER"), { 1, 1, 1 }, 0.06)

detail.name = kit.text(pane, 16, GameFontHighlight, C.title)
detail.name:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -12)
detail.path = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.path:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -4)
detail.path:SetJustifyV("TOP")

detail.stage = CreateFrame("Frame", nil, pane)
detail.stage.ground = kit.solid(detail.stage, "BACKGROUND", 0.03, 0.03, 0.05, 1)
detail.stage.ground:SetAllPoints(detail.stage)
detail.stage.floor = detail.stage:CreateTexture(nil, "BORDER")
detail.stage.floor:SetTexture(WHITE)
detail.stage.floor:SetPoint("BOTTOMLEFT", detail.stage, "BOTTOMLEFT", 1, 1)
detail.stage.floor:SetPoint("BOTTOMRIGHT", detail.stage, "BOTTOMRIGHT", -1, 1)
detail.stage.floor:SetHeight(110)
kit.gradient(detail.stage.floor, "VERTICAL", C.accent[1], C.accent[2], C.accent[3], 0.2, C.accent[1], C.accent[2], C.accent[3], 0)
detail.stage.horizon = kit.solid(detail.stage, "ARTWORK", C.accent[1], C.accent[2], C.accent[3], 0.35)
detail.stage.horizon:SetHeight(1)
kit.edge(kit.border(detail.stage, "ARTWORK"), { 1, 1, 1 }, 0.08)
detail.stage.note = kit.text(detail.stage, 13, GameFontHighlight, C.gray)
detail.stage.note:SetJustifyH("CENTER")
detail.stage.note:SetPoint("CENTER", detail.stage, "CENTER", 0, 0)
detail.stage.note:SetWidth(220)

detail.model = newPane(detail.stage, 280, 260)
detail.model:SetPoint("TOPLEFT", detail.stage, "TOPLEFT", 1, -1)
detail.model:Hide()
detail.model.onFit = function(m)
    if m.size then
        detail.size:SetText(string.format("%.1f x %.1f x %.1f yd", m.size[1], m.size[2], m.size[3]))
    end
end
detail.angle = -0.55
detail.stage:EnableMouse(true)
detail.stage:EnableMouseWheel(true)
detail.stage:SetScript("OnMouseDown", function() detail.dragX = GetCursorPosition() end)
detail.stage:SetScript("OnMouseUp", function() detail.dragX = nil end)
detail.stage:SetScript("OnMouseWheel", function(_, delta)
    local m = detail.model
    if not m.fitScale or delta == 0 then return end
    m.zoom = math.max(0.5, math.min(3, (m.zoom or 1) * (delta > 0 and 1.15 or 1 / 1.15)))
    frameModel(m, detail.angle)
end)
do
    local last
    detail.stage:SetScript("OnUpdate", function()
        local now = GetTime()
        local dt = last and math.min(0.1, now - last) or 0.016
        last = now
        local m = detail.model
        if not m.path or not m.fitScale then return end
        if detail.dragX then
            if not IsMouseButtonDown("LeftButton") then
                detail.dragX = nil
            else
                local x = GetCursorPosition()
                detail.angle = detail.angle + (x - detail.dragX) * 0.015
                detail.dragX = x
                frameModel(m, detail.angle)
            end
        elseif state.spin then
            detail.angle = detail.angle + dt * 0.55
            frameModel(m, detail.angle)
        end
    end)
end

detail.hint = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.hint:SetText("Drag to turn it · scroll to zoom")

detail.spin = kit.button(pane, "Spin", 70, 22, function()
    state.spin = not state.spin
    detail.spin.selected = state.spin
    detail.spin.Paint()
end, 12)
detail.spin.selected = true
detail.spin.Paint()
detail.reset = kit.button(pane, "Reset view", 90, 22, function()
    local m = detail.model
    m.zoom = 1
    detail.angle = -0.55
    if m.fitScale then frameModel(m, detail.angle) end
end, 12)

detail.kind = kit.text(pane, 12, GameFontHighlightSmall, C.offwhite)
detail.size = kit.text(pane, 12, GameFontHighlightSmall, C.offwhite)
detail.folder = kit.text(pane, 12, GameFontHighlightSmall, C.offwhite)
detail.kindLabel = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.kindLabel:SetText("TYPE")
detail.sizeLabel = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.sizeLabel:SetText("SIZE")
detail.folderLabel = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.folderLabel:SetText("FOLDER")

toggleFavorite = function(path)
    local favorites = settings().favorites
    favorites[path] = not favorites[path] or nil
    paintSide()
    if state.scope == "favorites" then startSearch(true) else grid:Refresh() end
    if path == state.selected then
        detail.favorite:SetText(favorites[path] and "Remove favorite" or "Add to favorites")
    end
end
detail.favorite = kit.button(pane, "Add to favorites", 130, 28, function()
    if state.selected then toggleFavorite(state.selected) end
end, 13)
detail.place = kit.button(pane, "Place on map", 160, 28, function()
    if state.selected and api() then api().place(state.selected) end
end, 14)
detail.place.primary = true
detail.place.Paint()

local function paintDetail()
    local path = state.selected
    local m = detail.model
    if not path then
        detail.name:SetText("Nothing picked")
        detail.path:SetText("Click a model to look at it.")
        detail.kind:SetText("")
        detail.size:SetText("")
        detail.folder:SetText("")
        clearModel(m)
        detail.stage.note:SetText("Pick a model on the left")
        detail.stage.note:Show()
        detail.favorite:Disable()
        detail.favorite:SetText("Add to favorites")
        detail.place:Disable()
        return
    end
    detail.name:SetText(pretty(shortName(path)))
    detail.path:SetText(fileName(path))
    detail.folder:SetText(folderTail(path, 3))
    detail.favorite:Enable()
    detail.place:Enable()
    detail.favorite:SetText(settings().favorites[path] and "Remove favorite" or "Add to favorites")
    if isBuilding(path) then
        detail.kind:SetText("Building (WMO)")
        detail.size:SetText("—")
        clearModel(m)
        detail.stage.note:SetText("A building has no preview.\nPlace it to see it in the world.")
        detail.stage.note:Show()
    else
        detail.kind:SetText("Model (M2)")
        detail.size:SetText("…")
        detail.stage.note:Hide()
        detail.angle = -0.55
        loadModel(m, path)
    end
end

selectModel = function(path)
    if state.selected == path then return end
    state.selected = path
    if api() then api().setModel(path) end
    if path then rememberRecent(path) end
    paintDetail()
    paintSide()
    if grid then grid:Refresh() end
end

-- ------------------------------------------------------------------ Search

local function words(text)
    local out = {}
    for word in text:lower():gsub("/", "\\"):gmatch("%S+") do out[#out + 1] = word end
    return out
end

local function sourceList()
    if state.scope == "recent" then return settings().recent end
    if state.scope == "favorites" then
        local list = {}
        for path in pairs(settings().favorites) do list[#list + 1] = path end
        table.sort(list)
        return list
    end
    return catalogue
end

local function paintCount()
    local n = job and #job.out or 0
    shownChip:Set(kit.number(n))
    local where = state.scope == "browse" and (state.folder ~= "" and state.folder:gsub("\\$", ""):gsub("\\", " / ") or "All models")
        or state.scope == "favorites" and "Favorites" or "Recent"
    crumb:SetText(where)
    if not catalogue then
        countText:SetText("")
    elseif job and not job.done then
        countText:SetText("Searching… " .. kit.number(n))
    else
        countText:SetText(kit.number(n) .. (n == 1 and " model" or " models"))
    end
    if not catalogue then
        emptyText:SetText("Reading the game archives…")
        emptyText:Show()
        waiting:Show()
    elseif job and job.done and n == 0 then
        emptyText:SetText(state.scope == "favorites" and "No favorites yet.\nPick a model and add it."
            or state.scope == "recent" and "Nothing picked yet."
            or "No matching models.")
        emptyText:Show()
        waiting:Hide()
    else
        emptyText:Hide()
        if job and not job.done then waiting:Show() else waiting:Hide() end
    end
end

startSearch = function(keepOffset)
    if not catalogue then
        paintCount()
        return
    end
    local ws, kind = words(state.query), state.kind
    local prefix = state.scope == "browse" and state.folder or ""
    local plen, wordCount = #prefix, #ws
    job = kit.scan(sourceList(), function(path)
        if plen > 0 and path:sub(1, plen) ~= prefix then return false end
        if kind ~= "all" and (kind == "buildings") ~= (path:sub(-4) == ".wmo") then return false end
        for w = 1, wordCount do
            if not path:find(ws[w], 1, true) then return false end
        end
        return true
    end, SCAN_SLICE)
    lib.job = job
    grid:SetItems(job.out, keepOffset)
    paintCount()
end

local function searchStep()
    if not job or job.done then return end
    if job:Step() then grid:Grown() end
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

-- ------------------------------------------------------------------ Layout

layoutNow = function()
    local W = math.max(860, math.min(1100, math.floor(UIParent:GetWidth() - 60)))
    local H = math.max(560, math.min(690, math.floor(UIParent:GetHeight() - 60)))
    frame:SetSize(W, H)
    local innerW, innerH = W - 2 * kit.insetX, H - 2 * kit.insetY
    detailW = math.max(290, math.min(340, math.floor(innerW * 0.3)))
    local top, gap = 80, 10
    local bodyH = innerH - top - 8
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", inner, "TOPLEFT", gap, -top)
    side:SetSize(sideW, bodyH)
    folderVisible = math.max(3, math.min(FOLDER_ROWS, math.floor((bodyH + FOLDER_TOP - 10) / 26)))
    pane:ClearAllPoints()
    pane:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -gap, -top)
    pane:SetSize(detailW, bodyH)
    middle:ClearAllPoints()
    middle:SetPoint("TOPLEFT", inner, "TOPLEFT", gap + sideW + gap, -top)
    local midW = innerW - (gap + sideW + gap) - (gap + detailW + gap)
    middle:SetSize(midW, bodyH)

    -- Middle: search row, crumb row, grid.
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
    search:SetSize(midW - 3 * 78 - 3 * 6 - 6, 26)
    local x = midW - 3 * 78 - 2 * 6
    for i, def in ipairs(KINDS) do
        local b = kindButtons[def[1]]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", middle, "TOPLEFT", x + (i - 1) * 84, 0)
    end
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

    -- Right: name, path, stage, controls.
    detail.name:SetWidth(detailW - 28)
    detail.path:SetWidth(detailW - 28)
    detail.path:SetHeight(14)
    local stageTop = 70
    local stageH = math.max(180, bodyH - stageTop - 168)
    detail.stage:ClearAllPoints()
    detail.stage:SetPoint("TOPLEFT", pane, "TOPLEFT", 10, -stageTop)
    detail.stage:SetSize(detailW - 20, stageH)
    detail.stage.horizon:ClearAllPoints()
    detail.stage.horizon:SetPoint("BOTTOMLEFT", detail.stage, "BOTTOMLEFT", 1, math.floor(stageH * 0.22))
    detail.stage.horizon:SetPoint("BOTTOMRIGHT", detail.stage, "BOTTOMRIGHT", -1, math.floor(stageH * 0.22))
    sizePane(detail.model, detailW - 22, stageH - 2)
    detail.hint:ClearAllPoints()
    detail.hint:SetPoint("TOPLEFT", detail.stage, "BOTTOMLEFT", 2, -32)
    detail.reset:ClearAllPoints()
    detail.reset:SetPoint("TOPRIGHT", detail.stage, "BOTTOMRIGHT", 0, -4)
    detail.spin:ClearAllPoints()
    detail.spin:SetPoint("RIGHT", detail.reset, "LEFT", -6, 0)
    local rowY = -(stageTop + stageH + 54)
    for i, pair in ipairs({
        { detail.kindLabel, detail.kind }, { detail.sizeLabel, detail.size }, { detail.folderLabel, detail.folder },
    }) do
        pair[1]:ClearAllPoints()
        pair[1]:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, rowY - (i - 1) * 20)
        pair[2]:ClearAllPoints()
        pair[2]:SetPoint("TOPLEFT", pane, "TOPLEFT", 70, rowY - (i - 1) * 20 + 1)
        pair[2]:SetWidth(detailW - 86)
        pair[2]:SetHeight(14)
    end
    detail.favorite:ClearAllPoints()
    detail.favorite:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 10, 10)
    detail.favorite:SetWidth(120)
    detail.place:ClearAllPoints()
    detail.place:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -10, 10)
    detail.place:SetWidth(detailW - 20 - 120 - 8)
end

-- ------------------------------------------------------------------ Running

local function step()
    if not catalogue then
        if AZS_EditorModelsReady and AZS_EditorModelsReady() then
            catalogue = (AZS_EditorModelCatalogue and AZS_EditorModelCatalogue()) or {}
            tree = kit.tree(MAX_TREE_DEPTH)
            paintSide()
            startSearch()
        end
    else
        if not tree.built then
            tree:Step(catalogue, SCAN_SLICE)
            if tree.built or tree.i % (SCAN_SLICE * 5) == 1 then paintSide() end
        end
        searchStep()
    end
    -- Hand a few thumbnails to the model loader; rows that flash by while scrolling wait their turn.
    local now, loaded, left = GetTime(), 0, #queue
    while left > 0 and loaded < LOADS_PER_FRAME do
        local card = table.remove(queue, 1)
        left = left - 1
        if not card.path or not card:IsShown() then
            card.queued = nil
        elseif now - card.want < 0.12 then
            queue[#queue + 1] = card
        else
            card.queued = nil
            if not isBuilding(card.path) and card.model.path ~= card.path then
                loadModel(card.model, card.path)
                card.holder:Hide()
                loaded = loaded + 1
            end
        end
    end
end

frame:SetScript("OnUpdate", step)

frame:SetScript("OnShow", function()
    layoutNow()
    local view = settings().view
    if view.scope and scopeRows[view.scope] then state.scope = view.scope end
    if type(view.folder) == "string" then state.folder = view.folder end
    if view.kind and kindButtons[view.kind] then state.kind = view.kind end
    -- A list that has run empty is no place to open into.
    if (state.scope == "favorites" and favoriteCount() == 0) or (state.scope == "recent" and #settings().recent == 0) then
        state.scope = "browse"
    end
    paintKinds()
    local chosen = api() and api().getModel()
    if chosen then state.selected = chosen end
    paintDetail()
    paintSide()
    if catalogue then startSearch() else paintCount() end
end)

frame:SetScript("OnHide", function()
    search:ClearFocus()
    kit.cancel(lib.typing)
    lib.typing = nil
    if GameTooltip then GameTooltip:Hide() end
    clearModel(detail.model)
    for _, card in ipairs(grid.cells) do
        clearModel(card.model)
        card.boundIndex, card.queued = nil, nil
    end
    queue = {}
    if api() then api().libraryClosed() end
end)

function lib.SetShown(on)
    if on then
        if not frame:IsShown() then kit.open(win) end
    elseif frame:IsShown() then
        frame:Hide()
    end
end
function lib.IsShown() return frame:IsShown() end

lib.grid, lib.state, lib.detail, lib.search = grid, state, detail, search
paintDetail()
paintKinds()
paintCount()
