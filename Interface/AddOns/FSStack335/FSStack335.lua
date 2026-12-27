-- FSStack335-2.5v
-- Lightweight Frame Stack inspector for WoW 3.3.5a (Build 12340).

local FS = {
    enabled = false,
    pinned = nil,
    target = nil,
    elapsed = 0,
    lastFocus = nil,
    rows = {},
    rowCount = 0,
    frameCache = {},
    enumCursor = nil,
    enumDone = false,
    scanX = nil,
    scanY = nil,
}
local STRATA = {
    "TOOLTIP", "FULLSCREEN_DIALOG", "DIALOG", "FULLSCREEN",
    "HIGH", "MEDIUM", "LOW", "BACKGROUND",
}
local STRATA_RANK = {}
for i, name in ipairs(STRATA) do STRATA_RANK[name] = i end

local function Safe(obj, method, ...)
    if not obj or type(obj[method]) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(obj[method], obj, ...)
    if ok then return a, b, c, d, e end
    return nil
end

local function IsOurs(frame)
    local p, depth = frame, 0
    while p and depth < 12 do
        local name = Safe(p, "GetName") or ""
        if string.find(name, "^FSStack335") then return true end
        p = Safe(p, "GetParent")
        depth = depth + 1
    end
    return false
end

local function Label(frame)
    if not frame then return "<nil>" end
    local name = Safe(frame, "GetName")
    if name and name ~= "" then return name end
    local kind = Safe(frame, "GetObjectType") or "Frame"
    local id = Safe(frame, "GetID")
    if id and id ~= 0 then return "<" .. kind .. "#" .. id .. ">" end
    return "<unnamed " .. kind .. ">"
end

local function BuildPath(frame)
    local parts, p, depth = {}, frame, 0
    while p and depth < 30 do
        table.insert(parts, 1, Label(p))
        p = Safe(p, "GetParent")
        depth = depth + 1
    end
    return table.concat(parts, " > ")
end

local function BuildAnchors(frame)
    local lines = {}
    local count = Safe(frame, "GetNumPoints") or 0
    for i = 1, count do
        local point, relative, relativePoint, x, y = Safe(frame, "GetPoint", i)
        if point then
            lines[#lines + 1] = string.format("%s -> %s (%s) %.1f, %.1f",
                tostring(point), Label(relative), tostring(relativePoint or "?"),
                tonumber(x) or 0, tonumber(y) or 0)
        end
    end
    if #lines == 0 then return "No anchors reported." end
    return table.concat(lines, "\n")
end

local function BuildDetails(frame)
    if not frame then return "No frame selected." end
    local out = {}
    local function add(value) out[#out + 1] = value end
    add("FRAME: " .. Label(frame))
    add("PATH: " .. BuildPath(frame))
    add("Type: " .. tostring(Safe(frame, "GetObjectType") or "Unknown"))
    add("Parent: " .. Label(Safe(frame, "GetParent")))
    local w, h = Safe(frame, "GetWidth"), Safe(frame, "GetHeight")
    if w and h then add(string.format("Size: %.1f x %.1f", w, h)) end
    add("Strata / Level: " .. tostring(Safe(frame, "GetFrameStrata") or "?")
        .. " / " .. tostring(Safe(frame, "GetFrameLevel") or "?"))
    local id = Safe(frame, "GetID")
    if id ~= nil then add("ID: " .. tostring(id)) end
    local children, regions = Safe(frame, "GetNumChildren"), Safe(frame, "GetNumRegions")
    if children ~= nil then add("Children: " .. tostring(children)) end
    if regions ~= nil then add("Regions: " .. tostring(regions)) end
    add("ANCHORS:")
    add(BuildAnchors(frame))
    add("SOURCE: Not exposed by the WoW 3.3.5a client API.")
    return table.concat(out, "\n")
end

local panel = CreateFrame("Frame", "FSStack335Panel", UIParent)
panel:SetWidth(380)
panel:SetHeight(390)
panel:SetFrameStrata("TOOLTIP")
panel:EnableMouse(true)
panel:Hide()
panel:SetBackdrop({
    bgFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Background",
    edgeFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
panel:SetBackdropColor(0.015, 0.02, 0.035, 0.90)
panel:SetBackdropBorderColor(0.25, 0.42, 0.68, 0.95)

local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
header:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -10)
header:SetText("|cffffffffFrame Stack|r  |cff888888/ fstack|r")

local status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -5)
status:SetWidth(350)
status:SetJustifyH("LEFT")
status:SetText("Move the cursor over a UI element.")

local scroll = CreateFrame("ScrollFrame", "FSStack335ListScroll", panel)
scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -48)
scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 40)
local content = CreateFrame("Frame", "FSStack335ListContent", scroll)
content:SetWidth(335)
content:SetHeight(1)
scroll:SetScrollChild(content)

local function MakeRow(index)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(16)
    row:SetWidth(335)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\\\" .. "FRIZQT__.TTF", 10)
    fs:SetPoint("LEFT", row, "LEFT", 2, 0)
    fs:SetWidth(330)
    fs:SetJustifyH("LEFT")
    row.text = fs
    row:SetScript("OnClick", function(self)
        if self.frameRef then
            FS.pinned = self.frameRef
            FS.target = self.frameRef
            FS.lastFocus = nil
            status:SetText("|cffaaaaaaPinned:|r |cffffffff" .. Label(self.frameRef) .. "|r")
        end
    end)
    FS.rows[index] = row
    return row
end

local function PutRow(index, y, text, color, indent, frame, selectable)
    local row = FS.rows[index] or MakeRow(index)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", indent or 0, -y)
    row.text:SetText(color .. text .. "|r")
    row.frameRef = frame
    if selectable then row:Enable() else row:Disable() end
    row:Show()
end

local function HideUnusedRows(count)
    for i = count + 1, FS.rowCount do
        if FS.rows[i] then FS.rows[i]:Hide() end
    end
    FS.rowCount = count
end

local function AddParentChain(stack, seen, focus)
    local frame, depth = focus, 0
    while frame and depth < 40 do
        if not seen[frame] and not IsOurs(frame) and Safe(frame, "IsVisible") then
            seen[frame] = true
            stack[#stack + 1] = frame
        end
        frame = Safe(frame, "GetParent")
        depth = depth + 1
    end
end

local function BuildFrameCache()
    if FS.enumDone or type(EnumerateFrames) ~= "function" then
        FS.enumDone = true
        return
    end
    local count = 0
    while count < 250 do
        local frame = EnumerateFrames(FS.enumCursor)
        FS.enumCursor = frame
        if not frame then
            FS.enumDone = true
            break
        end
        if not IsOurs(frame) then
            FS.frameCache[#FS.frameCache + 1] = frame
        end
        count = count + 1
    end
end

local function GetStack(focus, cursorX, cursorY)
    local stack, seen = {}, {}
    -- Keep all overlapping frames, but build the global frame list gradually.
    AddParentChain(stack, seen, focus)
    for _, frame in ipairs(FS.frameCache) do
        if not seen[frame] and Safe(frame, "IsVisible") then
            local left = Safe(frame, "GetLeft")
            local bottom = Safe(frame, "GetBottom")
            local width = Safe(frame, "GetWidth")
            local height = Safe(frame, "GetHeight")
            if left and bottom and width and height and width > 0 and height > 0
                and cursorX >= left and cursorX <= left + width
                and cursorY >= bottom and cursorY <= bottom + height then
                seen[frame] = true
                stack[#stack + 1] = frame
            end
        end
    end
    table.sort(stack, function(a, b)
        local sa = STRATA_RANK[Safe(a, "GetFrameStrata") or "MEDIUM"] or 99
        local sb = STRATA_RANK[Safe(b, "GetFrameStrata") or "MEDIUM"] or 99
        if sa ~= sb then return sa < sb end
        return (Safe(a, "GetFrameLevel") or 0) > (Safe(b, "GetFrameLevel") or 0)
    end)
    return stack
end

local function Render(focus)
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local cx, cy = GetCursorPosition()
    local stack = GetStack(focus, cx / scale, cy / scale)
    local y, index = 0, 0
    local activeStrata
    for _, frame in ipairs(stack) do
        local strata = Safe(frame, "GetFrameStrata") or "MEDIUM"
        if strata ~= activeStrata then
            activeStrata = strata
            index = index + 1
            PutRow(index, y, strata, "|cffffffff", 0, nil, false)
            y = y + 17
        end
        index = index + 1
        local level = Safe(frame, "GetFrameLevel") or 0
        PutRow(index, y, string.format("%02d  %s", level, Label(frame)),
            "|cff66bfff", 12, frame, true)
        y = y + 16
    end
    if index == 0 then
        index = 1
        PutRow(index, 0, "No frames found under cursor.", "|cffaaaaaa", 0, nil, false)
        y = 18
    end
    HideUnusedRows(index)
    content:SetHeight(y + 4)
    if FS.pinned then
        status:SetText("|cffaaaaaaPinned:|r |cffffffff" .. Label(FS.pinned)
            .. "|r  |cff888888(click a row to change)|r")
    else
        status:SetText("|cffaaaaaaFrames in parent stack:|r " .. tostring(#stack))
    end
end

local copyWindow = CreateFrame("Frame", "FSStack335CopyWindow", UIParent)
copyWindow:SetWidth(500)
copyWindow:SetHeight(300)
copyWindow:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
copyWindow:SetFrameStrata("DIALOG")
copyWindow:SetBackdrop({
    bgFile = "Interface\\\\" .. "DialogFrame\\\\" .. "UI-DialogBox-Background",
    edgeFile = "Interface\\\\" .. "DialogFrame\\\\" .. "UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
copyWindow:SetMovable(true)
copyWindow:EnableMouse(true)
copyWindow:RegisterForDrag("LeftButton")
copyWindow:SetScript("OnDragStart", function(self) self:StartMoving() end)
copyWindow:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
copyWindow:Hide()

local copyTitle = copyWindow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
copyTitle:SetPoint("TOPLEFT", copyWindow, "TOPLEFT", 18, -16)
copyTitle:SetText("Frame information - Ctrl+A, Ctrl+C")

local copyScroll = CreateFrame("ScrollFrame", "FSStack335CopyScroll", copyWindow, "UIPanelScrollFrameTemplate")
copyScroll:SetPoint("TOPLEFT", copyWindow, "TOPLEFT", 18, -42)
copyScroll:SetPoint("BOTTOMRIGHT", copyWindow, "BOTTOMRIGHT", -38, 45)
local edit = CreateFrame("EditBox", "FSStack335CopyEdit", copyWindow)
edit:SetMultiLine(true)
edit:SetAutoFocus(false)
edit:SetFont("Fonts\\\\" .. "FRIZQT__.TTF", 11)
edit:SetWidth(440)
edit:SetHeight(240)
edit:SetTextInsets(4, 4, 4, 4)
edit:SetScript("OnEscapePressed", function() copyWindow:Hide() end)
copyScroll:SetScrollChild(edit)

local close = CreateFrame("Button", nil, copyWindow, "UIPanelButtonTemplate")
close:SetWidth(70)
close:SetHeight(22)
close:SetPoint("BOTTOMRIGHT", copyWindow, "BOTTOMRIGHT", -16, 13)
close:SetText("关闭")
close:SetScript("OnClick", function() copyWindow:Hide() end)

local copy = CreateFrame("Button", "FSStack335CopyButton", panel, "UIPanelButtonTemplate")
copy:SetWidth(64)
copy:SetHeight(20)
copy:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -8)
copy:SetFrameLevel(panel:GetFrameLevel() + 10)
copy:EnableMouse(true)
copy:RegisterForClicks("LeftButtonUp")
copy:SetText("复制")
copy:SetScript("OnClick", function()
    edit:SetText(BuildDetails(FS.pinned or FS.target))
    copyWindow:Show()
    edit:SetFocus()
    edit:HighlightText()
end)

local function MovePanelToCursor()
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale

    -- Keep the cursor outside the panel; this also prevents the panel
    -- from chasing the pointer while the user clicks its controls.
    local panelX = x + 26
    if panelX + panel:GetWidth() > UIParent:GetWidth() then
        panelX = x - panel:GetWidth() - 26
    end
    local panelY = y - panel:GetHeight() * 0.35
    if panelY < 4 then panelY = 4 end
    if panelY + panel:GetHeight() > UIParent:GetHeight() - 4 then
        panelY = UIParent:GetHeight() - panel:GetHeight() - 4
    end
    if panelX < 4 then panelX = 4 end
    if panelX + panel:GetWidth() > UIParent:GetWidth() - 4 then
        panelX = UIParent:GetWidth() - panel:GetWidth() - 4
    end
    panel:ClearAllPoints()
    panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", panelX, panelY)
end

local function Enable()
    FS.enabled = true
    FS.pinned = nil
    FS.target = nil
    FS.lastFocus = nil
    FS.elapsed = 0
    FS.frameCache = {}
    FS.enumCursor = nil
    FS.enumDone = false
    FS.scanX = nil
    FS.scanY = nil
    panel:Show()
    MovePanelToCursor()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r Frame Stack enabled.")
end

local function Disable()
    FS.enabled = false
    FS.pinned = nil
    FS.target = nil
    FS.lastFocus = nil
    panel:Hide()
    copyWindow:Hide()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r Frame Stack disabled.")
end

panel:SetScript("OnUpdate", function(self, elapsed)
    if not FS.enabled then return end
    FS.elapsed = FS.elapsed + (elapsed or 0)
    if FS.elapsed < 0.10 then return end
    FS.elapsed = 0

    BuildFrameCache()

    local focus = GetMouseFocus and GetMouseFocus() or nil
    local overPanel = focus and IsOurs(focus)

    -- Also test the panel's screen rectangle. GetMouseFocus can return a
    -- child owned by another template, so ancestry alone is not sufficient.
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local mx, my = GetCursorPosition()
    mx, my = mx / scale, my / scale
    local left, bottom = panel:GetLeft(), panel:GetBottom()
    local overPanelRect = left and bottom
        and mx >= left and mx <= left + panel:GetWidth()
        and my >= bottom and my <= bottom + panel:GetHeight()

    -- Freeze panel movement whenever the cursor is anywhere over its area.
    if not overPanel and not overPanelRect then
        MovePanelToCursor()
    else
        return
    end

    if FS.pinned then
        if FS.lastFocus ~= FS.pinned then
            FS.lastFocus = FS.pinned
            Render(FS.pinned)
        end
        return
    end

    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local px, py = GetCursorPosition()
    px, py = px / scale, py / scale
    local moved = not FS.scanX or math.abs(px - FS.scanX) > 3 or math.abs(py - FS.scanY) > 3
    if moved or focus ~= FS.lastFocus then
        FS.scanX, FS.scanY = px, py
        FS.lastFocus = focus
        if focus and not overPanel then
            FS.target = focus
        end
        Render(focus or FS.target)
    end
end)

SLASH_FSSTACK3351 = "/fstack"
SLASH_FSSTACK3352 = "/fs335"
SlashCmdList["FSSTACK335"] = function(msg)
    msg = string.lower(msg or "")
    if msg == "on" then
        Enable()
    elseif msg == "off" then
        Disable()
    elseif msg == "copy" then
        copy:Click()
    elseif msg == "lock" then
        FS.pinned = FS.target
        FS.lastFocus = nil
    elseif msg == "unlock" then
        FS.pinned = nil
        FS.lastFocus = nil
    else
        if FS.enabled then Disable() else Enable() end
    end
end

DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335 2.5|r loaded. Type /fstack.")
-- FSStack335-2.5v