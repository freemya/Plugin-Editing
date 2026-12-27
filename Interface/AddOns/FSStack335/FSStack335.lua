-- FSStack335-1.8v
-- Classic Frame Stack-style inspector for WoW 3.3.5a (30300).

local FS = { enabled = false, pinned = nil, target = nil, elapsed = 0, rows = {} }
local STRATA = {
    "TOOLTIP", "FULLSCREEN_DIALOG", "DIALOG", "FULLSCREEN", "HIGH",
    "MEDIUM", "LOW", "BACKGROUND"
}
local STRATA_RANK = {}
for i, name in ipairs(STRATA) do STRATA_RANK[name] = i end

local function Call(obj, method, ...)
    if not obj or type(obj[method]) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(obj[method], obj, ...)
    if ok then return a, b, c, d, e end
    return nil
end

local function FrameLabel(obj)
    if not obj then return "<nil>" end
    local name = Call(obj, "GetName")
    local kind = Call(obj, "GetObjectType") or "Frame"
    if name and name ~= "" then return name end
    local id = Call(obj, "GetID")
    if id and id ~= 0 then return "<" .. tostring(kind) .. "#" .. tostring(id) .. ">" end
    return "<unnamed " .. tostring(kind) .. ">"
end

local function IsOurs(frame)
    local p, depth = frame, 0
    while p and depth < 12 do
        local n = Call(p, "GetName") or ""
        if string.find(n, "^FSStack335") then return true end
        p = Call(p, "GetParent")
        depth = depth + 1
    end
    return false
end

local function BuildPath(frame)
    local parts, p, depth = {}, frame, 0
    while p and depth < 30 do
        table.insert(parts, 1, FrameLabel(p))
        p = Call(p, "GetParent")
        depth = depth + 1
    end
    return table.concat(parts, " > ")
end

local function BuildAnchors(frame)
    local out = {}
    local count = Call(frame, "GetNumPoints") or 0
    for i = 1, count do
        local point, relative, relativePoint, x, y = Call(frame, "GetPoint", i)
        if point then
            table.insert(out, string.format("%s -> %s (%s)  %.1f, %.1f",
                tostring(point), FrameLabel(relative), tostring(relativePoint or "?"),
                tonumber(x) or 0, tonumber(y) or 0))
        end
    end
    if #out == 0 then return "No anchors reported." end
    return table.concat(out, "\n")
end

local function BuildDetails(frame)
    if not frame then return "Move the cursor over a UI element." end
    local out = {}
    local function add(s) table.insert(out, s) end
    add("|cffffd200FRAME|r  " .. FrameLabel(frame))
    add("|cff66ccffPATH|r  " .. BuildPath(frame))
    add("Type: " .. tostring(Call(frame, "GetObjectType") or "Unknown"))
    add("Parent: " .. FrameLabel(Call(frame, "GetParent")))
    local w, h = Call(frame, "GetWidth"), Call(frame, "GetHeight")
    if w and h then add(string.format("Size: %.1f x %.1f", w, h)) end
    add("Strata / Level: " .. tostring(Call(frame, "GetFrameStrata") or "?")
        .. " / " .. tostring(Call(frame, "GetFrameLevel") or "?"))
    local id = Call(frame, "GetID")
    if id ~= nil then add("ID: " .. tostring(id)) end
    local children, regions = Call(frame, "GetNumChildren"), Call(frame, "GetNumRegions")
    if children ~= nil then add("Children: " .. tostring(children)) end
    if regions ~= nil then add("Regions: " .. tostring(regions)) end
    add("|cffffd200ANCHORS|r")
    add(BuildAnchors(frame))
    add("|cffffd200SOURCE|r  Not exposed by the 3.3.5a client API.")
    return table.concat(out, "\n")
end

local panel = CreateFrame("Frame", "FSStack335Panel", UIParent)
panel:SetWidth(440)
panel:SetHeight(440)
panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 8, -80)
panel:SetFrameStrata("TOOLTIP")
panel:EnableMouse(true)
panel:Hide()
panel:SetBackdrop({
    bgFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Background",
    edgeFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
panel:SetBackdropColor(0.015, 0.02, 0.035, 0.88)
panel:SetBackdropBorderColor(0.25, 0.38, 0.58, 0.95)

local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
header:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -10)
header:SetText("|cffffffffFrame Stack|r  |cff888888/ fstack|r")

local status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -5)
status:SetWidth(414)
status:SetJustifyH("LEFT")
status:SetText("Move the cursor over a UI element.")

local scroll = CreateFrame("ScrollFrame", "FSStack335ListScroll", panel)
scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -48)
scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -28, 43)
local content = CreateFrame("Frame", "FSStack335ListContent", scroll)
content:SetWidth(400)
content:SetHeight(1)
scroll:SetScrollChild(content)

local function ClearRows()
    for _, row in ipairs(FS.rows) do row:Hide() end
    FS.rows = {}
end

local function AddLine(y, value, color, indent, size)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(16)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", indent or 0, -y)
    row:SetWidth(400)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\\\" .. "FRIZQT__.TTF", size or 10)
    fs:SetPoint("LEFT", row, "LEFT", 2, 0)
    fs:SetWidth(394 - (indent or 0))
    fs:SetJustifyH("LEFT")
    fs:SetText(color .. value .. "|r")
    row:SetScript("OnClick", function()
        if row.frameRef then
            FS.pinned = row.frameRef
            FS.target = row.frameRef
        end
    end)
    row.frameRef = nil
    table.insert(FS.rows, row)
    return row
end

local function CursorPosition()
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    return x / scale, y / scale
end

local function UnderCursor(frame, x, y)
    if not frame or not Call(frame, "IsVisible") then return false end
    local l, b, w, h = Call(frame, "GetLeft"), Call(frame, "GetBottom"),
        Call(frame, "GetWidth"), Call(frame, "GetHeight")
    if not l or not b or not w or not h or w <= 0 or h <= 0 then return false end
    return x >= l and x <= l + w and y >= b and y <= b + h
end

local function CollectStack()
    local x, y = CursorPosition()
    local found, seen = {}, {}
    if type(EnumerateFrames) == "function" then
        local frame = EnumerateFrames()
        local guard = 0
        while frame and guard < 12000 do
            guard = guard + 1
            if not seen[frame] then
                seen[frame] = true
                if not IsOurs(frame) and UnderCursor(frame, x, y) then
                    table.insert(found, frame)
                end
            end
            frame = EnumerateFrames(frame)
        end
    end
    if #found == 0 then
        local focus = GetMouseFocus and GetMouseFocus() or nil
        if focus and not IsOurs(focus) then table.insert(found, focus) end
    end
    table.sort(found, function(a, b)
        local sa, sb = Call(a, "GetFrameStrata") or "MEDIUM", Call(b, "GetFrameStrata") or "MEDIUM"
        local ra, rb = STRATA_RANK[sa] or 99, STRATA_RANK[sb] or 99
        if ra ~= rb then return ra < rb end
        local la, lb = Call(a, "GetFrameLevel") or 0, Call(b, "GetFrameLevel") or 0
        if la ~= lb then return la > lb end
        return tostring(FrameLabel(a)) < tostring(FrameLabel(b))
    end)
    return found
end

local function RenderStack()
    local stack = CollectStack()
    ClearRows()
    local y = 0
    local groups = {}
    for _, frame in ipairs(stack) do
        local strata = Call(frame, "GetFrameStrata") or "MEDIUM"
        groups[strata] = groups[strata] or {}
        table.insert(groups[strata], frame)
    end
    for _, strata in ipairs(STRATA) do
        local frames = groups[strata]
        if frames and #frames > 0 then
            local titleRow = AddLine(y, strata, "|cffffffff", 0, 10)
            titleRow:Disable()
            y = y + 17
            for _, frame in ipairs(frames) do
                local level = Call(frame, "GetFrameLevel") or 0
                local line = string.format("%02d  %s", level, FrameLabel(frame))
                local row = AddLine(y, line, "|cff66bfff", 13, 10)
                row.frameRef = frame
                if frame == FS.target then
                    local highlight = row:CreateTexture(nil, "BACKGROUND")
                    highlight:SetAllPoints(row)
                    highlight:SetTexture(0.15, 0.28, 0.48, 0.42)
                end
                y = y + 16
            end
            y = y + 4
        end
    end
    if y == 0 then
        local row = AddLine(0, "No frames found under cursor.", "|cffaaaaaa", 0, 10)
        row:Disable()
        y = 18
    end
    content:SetHeight(y + 4)
    local focus = FS.pinned or FS.target
    if focus then
        status:SetText("|cffaaaaaaSelected:|r |cffffffff" .. FrameLabel(focus) .. "|r  |cff888888(click a row to pin)|r")
    else
        status:SetText("|cffaaaaaaFrames under cursor:|r " .. tostring(#stack))
    end
    return stack
end

local details = CreateFrame("Frame", "FSStack335Details", UIParent)
details:SetWidth(440)
details:SetHeight(180)
details:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -5)
details:SetFrameStrata("TOOLTIP")
details:SetBackdrop({
    bgFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Background",
    edgeFile = "Interface\\\\" .. "Tooltips\\\\" .. "UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
details:SetBackdropColor(0.015, 0.02, 0.035, 0.9)
details:SetBackdropBorderColor(0.25, 0.38, 0.58, 0.95)
details:EnableMouse(true)
details:Hide()

local detailText = details:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
detailText:SetFont("Fonts\\\\" .. "FRIZQT__.TTF", 10)
detailText:SetPoint("TOPLEFT", details, "TOPLEFT", 10, -9)
detailText:SetWidth(418)
detailText:SetJustifyH("LEFT")
detailText:SetJustifyV("TOP")

local copy = CreateFrame("Button", "FSStack335CopyButton", panel, "UIPanelButtonTemplate")
copy:SetWidth(64)
copy:SetHeight(20)
copy:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 9)
copy:SetText("Copy")
copy:SetScript("OnClick", function()
    local report = BuildDetails(FS.pinned or FS.target)
    FSStack335CopyEdit:SetText(report)
    FSStack335CopyWindow:Show()
    FSStack335CopyEdit:SetFocus()
    FSStack335CopyEdit:HighlightText()
end)

local copyWindow = CreateFrame("Frame", "FSStack335CopyWindow", UIParent)
copyWindow:SetWidth(500)
copyWindow:SetHeight(300)
copyWindow:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
copyWindow:SetFrameStrata("DIALOG")
copyWindow:SetBackdrop({
    bgFile = "Interface\\\\" .. "DialogFrame\\\\" .. "UI-DialogBox-Background",
    edgeFile = "Interface\\\\" .. "DialogFrame\\\\" .. "UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 }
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
close:SetText("Close")
close:SetScript("OnClick", function() copyWindow:Hide() end)
FSStack335CopyEdit = edit
FSStack335CopyWindow = copyWindow

local function Enable()
    FS.enabled = true
    FS.pinned = nil
    FS.target = nil
    panel:Show()
    details:Show()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r Frame Stack enabled.")
end
local function Disable()
    FS.enabled = false
    FS.pinned = nil
    panel:Hide()
    details:Hide()
    copyWindow:Hide()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r Frame Stack disabled.")
end

panel:SetScript("OnUpdate", function(self, elapsed)
    if not FS.enabled then return end
    FS.elapsed = FS.elapsed + (elapsed or 0)
    if FS.elapsed < 0.10 then return end
    FS.elapsed = 0
    if not FS.pinned then
        local focus = GetMouseFocus and GetMouseFocus() or nil
        if focus and not IsOurs(focus) then FS.target = focus end
    end
    RenderStack()
    detailText:SetText(BuildDetails(FS.pinned or FS.target))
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
        FSStack335CopyButton:Click()
    elseif msg == "lock" then
        FS.pinned = FS.target
    elseif msg == "unlock" then
        FS.pinned = nil
    else
        if FS.enabled then Disable() else Enable() end
    end
end

DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335 1.6|r loaded. Type /fstack.")
-- FSStack335-1.8v
