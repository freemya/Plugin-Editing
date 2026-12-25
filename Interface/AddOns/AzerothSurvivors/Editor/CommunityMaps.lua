-- The community catalogue inside the map editor: what other players built, to bring into the
-- editor's map list or to report, and a button to send the open draft for review. The local server
-- checks every downloaded map before it saves it. A window in the Proving Grounds' look (EditorKit):
-- a card per map with its zone's icon, a detail pane for the one picked, live search.
--
-- The server answers `communitymap;...` account lines: begin, row;id;name;author;zone;status;note
-- (then plays;likes;dislikes;my vote;played;own when the server counts them), end;<more>,
-- submitted;<status>, notice;<text>, error;<text>. Rating a map happens in the hero menu's Game
-- Modes page, where the map is played; this window only shows the numbers.
if not AZS or not AZS.OnAcct or not AZS.EditorKit then return end

local kit = AZS.EditorKit
local C = kit.color
local WHITE = kit.WHITE

local ROW_H = 58

local win = kit.window({
    name = "AZSCommunityMaps",
    width = 900,
    height = 580,
    title = "Community maps",
    subtitle = "Maps other players built. Bring one into your editor, or send yours for review.",
    icon = "INV_Misc_Map_01",
})
local panel, inner = win.frame, win.inner
local mapsChip = win:Chip("MAPS", 70, true)
local pageChip = win:Chip("PAGE", 60)

local function refreshEditor()
    if AZSMapEditorPanel and AZSMapEditorPanel.RefreshAfterCommunityToggle then
        AZSMapEditorPanel:RefreshAfterCommunityToggle()
    end
end
panel:SetScript("OnShow", refreshEditor)
panel:HookScript("OnHide", refreshEditor)

-- ------------------------------------------------------------------ State and the server

local maps, incoming, page, filter, more, selected = {}, {}, 0, "", false, nil
local pending, askedAt
local wanted           -- a search that arrived while the server was busy: { page, filter }
local reporting = false
local statusText, grid, detail, search = nil, nil, {}, nil

local function zoneOf(key)
    for _, zone in ipairs(AZS_GEN and AZS_GEN.zones or {}) do
        if zone.key == key then return zone end
    end
end

local function zoneName(key)
    local zone = zoneOf(key)
    return zone and ((AZS_L and AZS_L[zone.name]) or zone.name) or key
end

local function zoneIcon(key)
    local zone = zoneOf(key)
    return "Interface\\Icons\\" .. (zone and zone.icon or "INV_Misc_Map_01")
end

-- 12 -> "12", 1234 -> "1.2K", 12345 -> "12K": a row has little room for a number.
local function short(n)
    if n < 1000 then return tostring(n) end
    if n < 10000 then return (string.format("%.1fK", n / 1000):gsub("%.0K$", "K")) end
    return string.format("%dK", math.floor(n / 1000))
end

-- A map's play count and ratings, for a row ("12 plays  ·  +5 / -1") or the detail (spelled out);
-- nil from a server that does not count them.
local function numbers(map, long)
    if not map.plays then return nil end
    local plays = map.plays == 1 and "1 play" or ((long and map.plays or short(map.plays)) .. " plays")
    if long then
        local likes, dislikes = map.likes or 0, map.dislikes or 0
        return plays .. "  ·  " .. likes .. (likes == 1 and " like" or " likes")
            .. "  ·  " .. dislikes .. (dislikes == 1 and " dislike" or " dislikes")
    end
    if (map.likes or 0) + (map.dislikes or 0) > 0 then
        return plays .. "  ·  +" .. short(map.likes) .. " / -" .. short(map.dislikes)
    end
    return plays
end

local function showStatus(text, bad)
    statusText:SetText(text or "")
    local c = bad and C.red or C.gray
    statusText:SetTextColor(c[1], c[2], c[3])
end

local paint
local function busy(on)
    if on then detail.waiting:Show() else detail.waiting:Hide() end
end

local function send(verb, text)
    if pending then return false end
    pending, askedAt = verb, GetTime()
    showStatus("Contacting the catalogue…")
    busy(true)
    SendAddonMessage("AZSCMD", "map community " .. text, "PARTY")
    paint()
    return true
end

local function load(nextPage, nextFilter)
    if send("list", "list " .. nextPage .. " " .. nextFilter) then
        page, filter = nextPage, nextFilter
        wanted = nil
    else
        wanted = { page = nextPage, filter = nextFilter }
    end
end

-- ------------------------------------------------------------------ The list

local function paintRow(card)
    local map = card.map
    if not map then return end
    local on = map == selected
    card.ground:SetVertexColor(1, 1, 1, on and 0.09 or card.hover and 0.07 or 0.035)
    if on then
        kit.edge(card.frame, C.gold, 0.85)
        card.bar:Show()
    else
        kit.edge(card.frame, card.hover and { 0.55, 0.5, 0.35 } or { 1, 1, 1 }, card.hover and 1 or 0.07)
        card.bar:Hide()
    end
    local c = on and C.title or C.offwhite
    card.name:SetTextColor(c[1], c[2], c[3])
end

local function makeRow(_, content)
    local c = CreateFrame("Button", nil, content)
    c:RegisterForClicks("LeftButtonUp")
    c.ground = kit.solid(c, "BACKGROUND", 1, 1, 1, 0.035)
    c.ground:SetAllPoints(c)
    c.frame = kit.border(c, "ARTWORK")
    c.bar = kit.solid(c, "OVERLAY", C.gold[1], C.gold[2], C.gold[3], 1)
    c.bar:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.bar:SetWidth(3)
    c.slot = CreateFrame("Frame", nil, c)
    c.slot:SetSize(40, 40)
    c.slot:SetPoint("LEFT", c, "LEFT", 12, 0)
    kit.edge(kit.border(c.slot, "OVERLAY"), C.gold, 0.55)
    c.icon = c.slot:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c.slot, "TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", c.slot, "BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = kit.text(c, 15, GameFontHighlight, C.offwhite)
    c.name:SetPoint("TOPLEFT", c.slot, "TOPRIGHT", 12, -2)
    c.name:SetWidth(300)
    c.meta = kit.text(c, 12, GameFontHighlightSmall, C.gray)
    c.meta:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
    c.meta:SetWidth(300)
    c.state = kit.text(c, 11, GameFontNormalSmall, C.orange)
    c.state:SetPoint("RIGHT", c, "RIGHT", -12, 0)
    c.state:SetJustifyH("RIGHT")
    c:SetScript("OnClick", function(self)
        if not self.map or selected == self.map then return end
        selected, reporting = self.map, false
        paint()
        if grid then grid:Refresh() end
        detail.pane:SetAlpha(0.35)
        kit.fade(detail.pane, 1, 0.22)
    end)
    c:SetScript("OnDoubleClick", function(self)
        if self.map and selected == self.map then detail.import:Click() end
    end)
    c:SetScript("OnEnter", function(self)
        self.hover = true
        paintRow(self)
    end)
    c:SetScript("OnLeave", function(self)
        self.hover = nil
        paintRow(self)
    end)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(_, delta) if grid then grid.onWheel(nil, delta) end end)
    return c
end

local function bindRow(card, map)
    card.map = map
    card.icon:SetTexture(zoneIcon(map.zone))
    card.name:SetText(map.name)
    card.meta:SetText("by " .. map.author .. "  ·  " .. zoneName(map.zone))
    local state = map.status
    if state and state ~= "" and state ~= "approved" then
        card.state:SetText(state)
        card.state:SetTextColor(C.orange[1], C.orange[2], C.orange[3])
    else
        card.state:SetText(numbers(map) or "")
        card.state:SetTextColor(C.gray[1], C.gray[2], C.gray[3])
    end
    paintRow(card)
end

local middle = CreateFrame("Frame", nil, inner)
search = kit.input(middle, 300, 26, { hint = "Search by name, author or zone…", clear = true, letters = 40 })
local empty = kit.text(middle, 15, GameFontHighlight, C.gray)
empty:SetJustifyH("CENTER")
grid = kit.grid(middle, {
    cellW = 300, cellH = ROW_H, gap = 6, maxCols = 1,
    make = makeRow, bind = bindRow,
    resized = function(card, w)
        card.name:SetWidth(math.max(80, w - 140))
        card.meta:SetWidth(math.max(80, w - 140))
    end,
})
local pager = CreateFrame("Frame", nil, middle)
local previous = kit.button(pager, "<", 34, 24, function()
    if page > 0 then load(page - 1, filter) end
end, 14)
local nextPage = kit.button(pager, ">", 34, 24, function()
    if more then load(page + 1, filter) end
end, 14)
local pageText = kit.text(pager, 12, GameFontHighlightSmall, C.gray)
pageText:SetJustifyH("CENTER")

-- ------------------------------------------------------------------ The picked map

local pane = CreateFrame("Frame", nil, inner)
detail.pane = pane
pane.ground = kit.solid(pane, "BACKGROUND", 1, 1, 1, 0.025)
pane.ground:SetAllPoints(pane)
kit.edge(kit.border(pane, "BORDER"), { 1, 1, 1 }, 0.06)

detail.card = CreateFrame("Frame", nil, pane)
detail.card:SetSize(296, 96)
detail.card:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -12)
detail.slot = CreateFrame("Frame", nil, detail.card)
detail.slot:SetSize(72, 72)
detail.slot:SetPoint("TOPLEFT", detail.card, "TOPLEFT", 0, 0)
kit.edge(kit.border(detail.slot, "OVERLAY"), C.gold, 0.8)
detail.icon = detail.slot:CreateTexture(nil, "ARTWORK")
detail.icon:SetPoint("TOPLEFT", detail.slot, "TOPLEFT", 1, -1)
detail.icon:SetPoint("BOTTOMRIGHT", detail.slot, "BOTTOMRIGHT", -1, 1)
detail.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
detail.name = kit.text(detail.card, 20, GameFontNormalLarge, C.title)
detail.name:SetPoint("TOPLEFT", detail.slot, "TOPRIGHT", 12, -2)
detail.name:SetWidth(206)
detail.author = kit.text(detail.card, 13, GameFontHighlightSmall, C.offwhite)
detail.author:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -5)
detail.author:SetWidth(206)
detail.zone = kit.text(detail.card, 12, GameFontHighlightSmall, C.gray)
detail.zone:SetPoint("TOPLEFT", detail.author, "BOTTOMLEFT", 0, -3)
detail.zone:SetWidth(206)
detail.note = kit.text(pane, 12, GameFontHighlightSmall, C.gray)
detail.note:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -122)
detail.note:SetWidth(292)
detail.note:SetJustifyV("TOP")
detail.hint = kit.text(pane, 13, GameFontHighlight, C.gray)
detail.hint:SetJustifyH("CENTER")
detail.hint:SetPoint("CENTER", pane, "CENTER", 0, 60)
detail.hint:SetWidth(250)
detail.hint:SetText("Pick a map on the left to see it here.")

detail.import = kit.button(pane, "Bring into my maps", 296, 30, function()
    if selected then send("import", "import " .. selected.id) else showStatus("Select a map first.", true) end
end, 14)
detail.import.primary = true
detail.import.Paint()
detail.import:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -190)

detail.report = kit.button(pane, "Report this map…", 296, 24, function()
    if not selected then
        showStatus("Select a map first.", true)
        return
    end
    reporting = not reporting
    paint()
    if reporting then detail.reason:SetFocus() end
end, 12)
detail.report:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -228)
detail.reasonLabel = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.reasonLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 14, -262)
detail.reasonLabel:SetText("WHY IS THIS MAP A PROBLEM?")
detail.reason = kit.input(pane, 296, 26, { hint = "A few words…", letters = 240 })
detail.reason:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -278)
detail.send = kit.button(pane, "Send report", 144, 24, function()
    local why = detail.reason:GetText():match("^%s*(.-)%s*$")
    if not selected then showStatus("Select a map first.", true)
    elseif why == "" then showStatus("Enter a reason for reporting this map.", true)
    else send("report", "report " .. selected.id .. " " .. why) end
end, 12)
detail.send:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -312)
detail.cancel = kit.button(pane, "Cancel", 144, 24, function()
    reporting = false
    paint()
end, 12)
detail.cancel:SetPoint("TOPLEFT", pane, "TOPLEFT", 164, -312)

detail.mineHead = kit.heading(pane, "YOUR MAP")
detail.mineHead:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 14, 112)
detail.submit = kit.button(pane, "Submit the open draft", 296, 28, function()
    send("publish", "publish")
end, 13)
detail.submit:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 12, 76)
detail.submitHint = kit.text(pane, 11, GameFontDisableSmall, C.gray)
detail.submitHint:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 14, 54)
detail.submitHint:SetWidth(292)
detail.submitHint:SetText("A moderator looks at it before anyone else can.")

detail.waiting = kit.dots(pane)
detail.waiting:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 14, 38)
statusText = kit.text(pane, 12, GameFontHighlightSmall, C.gray)
statusText:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 14, 12)
statusText:SetWidth(292)
statusText:SetHeight(22)
statusText:SetJustifyV("TOP")

-- ------------------------------------------------------------------ Painting

paint = function()
    mapsChip:Set(tostring(#maps))
    pageChip:Set(tostring(page + 1))
    pageText:SetText("Page " .. (page + 1))
    local idle = not pending
    if page > 0 and idle then previous:Enable() else previous:Disable() end
    if more and idle then nextPage:Enable() else nextPage:Disable() end
    if #maps == 0 and not pending then
        empty:SetText(filter ~= "" and "No maps matched." or "No community maps yet.")
        empty:Show()
    else
        empty:Hide()
    end
    local picked = selected
    if picked then
        detail.hint:Hide()
        detail.card:Show()
        detail.icon:SetTexture(zoneIcon(picked.zone))
        detail.name:SetText(picked.name)
        detail.author:SetText("by " .. picked.author)
        detail.zone:SetText(zoneName(picked.zone))
        local state = picked.status
        local note = picked.note
        local lines = {}
        if state and state ~= "" and state ~= "approved" then lines[#lines + 1] = "Status: " .. state end
        local counts = numbers(picked, true)
        if counts and (not state or state == "" or state == "approved") then lines[#lines + 1] = counts end
        if note and note ~= "" then lines[#lines + 1] = note end
        detail.note:SetText(table.concat(lines, "\n"))
        detail.import:Show()
        detail.report:Show()
        if pending then detail.import:Disable() else detail.import:Enable() end
        detail.report.selected = reporting
        detail.report.Paint()
    else
        detail.hint:Show()
        detail.card:Hide()
        detail.note:SetText("")
        detail.import:Hide()
        detail.report:Hide()
    end
    for _, part in ipairs({ detail.reasonLabel, detail.reason, detail.send, detail.cancel }) do
        if reporting and picked then part:Show() else part:Hide() end
    end
    if pending then detail.submit:Disable() else detail.submit:Enable() end
end

local function layout()
    local W = math.max(760, math.min(900, math.floor(UIParent:GetWidth() - 60)))
    local H = math.max(520, math.min(580, math.floor(UIParent:GetHeight() - 60)))
    panel:SetSize(W, H)
    local innerW, innerH = W - 2 * kit.insetX, H - 2 * kit.insetY
    local top, gap, paneW = 80, 10, 320
    local bodyH = innerH - top - 8
    pane:ClearAllPoints()
    pane:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -gap, -top)
    pane:SetSize(paneW, bodyH)
    middle:ClearAllPoints()
    middle:SetPoint("TOPLEFT", inner, "TOPLEFT", gap, -top)
    local midW = innerW - paneW - 3 * gap
    middle:SetSize(midW, bodyH)
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, 0)
    search:SetSize(midW, 26)
    grid.viewport:ClearAllPoints()
    grid.viewport:SetPoint("TOPLEFT", middle, "TOPLEFT", 0, -36)
    grid.bar:ClearAllPoints()
    grid.bar:SetPoint("TOPRIGHT", middle, "TOPRIGHT", 0, -36)
    grid:Resize(midW - 14, bodyH - 36 - 34)
    pager:ClearAllPoints()
    pager:SetPoint("BOTTOMLEFT", middle, "BOTTOMLEFT", 0, 0)
    pager:SetSize(midW, 26)
    previous:ClearAllPoints()
    previous:SetPoint("LEFT", pager, "LEFT", 0, 0)
    nextPage:ClearAllPoints()
    nextPage:SetPoint("LEFT", previous, "RIGHT", 6, 0)
    pageText:ClearAllPoints()
    pageText:SetPoint("LEFT", nextPage, "RIGHT", 12, 0)
    empty:ClearAllPoints()
    empty:SetPoint("CENTER", middle, "CENTER", 0, 0)
    empty:SetWidth(midW * 0.7)
end

search.onChange = function(text)
    kit.cancel(detail.typing)
    detail.typing = kit.after(0.35, function()
        detail.typing = nil
        if text ~= filter then load(0, text) end
    end)
end
search.onEnter = function(text)
    kit.cancel(detail.typing)
    detail.typing = nil
    load(0, text)
end

-- ------------------------------------------------------------------ Opening and closing

local active = false
AZS.On("AZSMAP", function(message)
    if message:match(";err=([^;]*)") ~= "" then return end
    active = message:match("^open=1;") ~= nil and message:find(";testing=0;", 1, true) ~= nil
    if not active then panel:Hide() end
end)

local function open()
    if not active then return end
    if panel:IsShown() then return end
    layout()
    kit.open(win)
    if not pending then load(0, search:GetText()) end
end

panel:HookScript("OnShow", function()
    layout()
    paint()
end)
panel:HookScript("OnHide", function()
    search:ClearFocus()
    detail.reason:ClearFocus()
    kit.cancel(detail.typing)
    detail.typing = nil
    reporting = false
end)

if AZSMapEditorTools then
    local launch = AZS.EditorStyle.button(AZSMapEditorTools, "Community", 0, 0, 98, open)
    launch:ClearAllPoints()
    launch:SetPoint("BOTTOMLEFT", AZSMapEditorTools, "BOTTOMLEFT", 16, 44)
end
SLASH_AZSCOMMUNITYMAPS1 = "/communitymaps"
SlashCmdList.AZSCOMMUNITYMAPS = open

panel:SetScript("OnUpdate", function()
    if pending and GetTime() - askedAt > 20 then
        pending = nil
        busy(false)
        showStatus("The community catalogue did not answer.", true)
        paint()
    end
end)

-- A search typed while the server was busy runs as soon as it is free.
local function settle()
    pending = nil
    busy(false)
    if wanted then
        local next = wanted
        wanted = nil
        load(next.page, next.filter)
    end
end

AZS.OnAcct("communitymap", function(payload)
    local kind, rest = payload:match("^communitymap;([^;]+);?(.*)$")
    if kind == "begin" and pending == "list" then
        incoming = {}
    elseif kind == "row" and pending == "list" then
        local f = {}
        for piece in (rest .. ";"):gmatch("([^;]*);") do f[#f + 1] = piece end
        if f[1] ~= "" and (f[4] or "") ~= "" and f[2] ~= "" and f[3] ~= "" then
            incoming[#incoming + 1] = { id = f[1], name = f[2], author = f[3], zone = f[4], status = f[5] or "", note = f[6] or "",
                plays = tonumber(f[7]), likes = tonumber(f[8]), dislikes = tonumber(f[9]) }
        end
    elseif kind == "end" and pending == "list" then
        maps, more, selected = incoming, rest == "1", nil
        reporting = false
        showStatus(#maps == 0 and "" or "Pick a map to bring it into your editor or report it.")
        grid:SetItems(maps)
        grid.content:SetAlpha(0)
        kit.fade(grid.content, 1, 0.25)
        settle()
    elseif kind == "submitted" and pending == "publish" then
        showStatus(rest == "approved" and "This map is already approved." or "Map submitted for review.")
        settle()
    elseif kind == "notice" or kind == "error" then
        if pending == "report" and kind == "notice" then
            detail.reason:SetText("")
            reporting = false
        end
        showStatus(rest, kind == "error")
        settle()
    end
    paint()
end)

layout()
paint()
