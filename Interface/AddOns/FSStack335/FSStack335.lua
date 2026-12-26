-- FSStack335-1.5v
-- Compact cursor-following Frame Stack inspector for WoW 3.3.5a (30300).

local FS = { enabled = false, pinned = nil, target = nil, elapsed = 0 }

local function Call(obj, method, ...)
    if not obj or type(obj[method]) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(obj[method], obj, ...)
    if ok then return a, b, c, d, e end
    return nil
end

local function Name(obj)
    if not obj then return "<nil>" end
    return Call(obj, "GetName") or "<unnamed>"
end

local function IsOurFrame(obj)
    local depth = 0
    while obj and depth < 8 do
        local n = Name(obj)
        if string.find(n, "^FSStack335") then return true end
        obj = Call(obj, "GetParent")
        depth = depth + 1
    end
    return false
end

local function FrameLabel(obj)
    if not obj then return "<nil>" end
    local name = Call(obj, "GetName")
    local kind = Call(obj, "GetObjectType") or "Frame"
    if name and name ~= "" then return name end
    local id = Call(obj, "GetID")
    if id ~= nil and id ~= 0 then
        return "<" .. tostring(kind) .. "#" .. tostring(id) .. ">"
    end
    return "<unnamed " .. tostring(kind) .. ">"
end

local function BuildPath(frame)
    local parts, p, depth = {}, frame, 0
    while p and depth < 24 do
        table.insert(parts, 1, FrameLabel(p))
        p = Call(p, "GetParent")
        depth = depth + 1
    end
    return table.concat(parts, " > ")
end

local function BuildReport(frame)
    if not frame then return "No frame under cursor." end
    local out = {}
    local function add(s) table.insert(out, s) end
    add("|cffffd200Frame:|r " .. FrameLabel(frame))
    add("|cffffd200Path:|r " .. BuildPath(frame))
    add("Type: " .. tostring(Call(frame, "GetObjectType") or "Unknown"))
    local parent = Call(frame, "GetParent")
    add("Parent: " .. (parent and FrameLabel(parent) or "<none>"))
    local w, h = Call(frame, "GetWidth"), Call(frame, "GetHeight")
    if w and h then add(string.format("Size: %.1f x %.1f", w, h)) end
    local strata, level = Call(frame, "GetFrameStrata"), Call(frame, "GetFrameLevel")
    if strata then add("Strata: " .. tostring(strata)) end
    if level then add("FrameLevel: " .. tostring(level)) end
    local left, bottom, right, top = Call(frame, "GetLeft"), Call(frame, "GetBottom"), Call(frame, "GetRight"), Call(frame, "GetTop")
    if left and bottom and right and top then
        add(string.format("Rect: %.1f, %.1f - %.1f, %.1f", left, bottom, right, top))
    end
    local id = Call(frame, "GetID")
    if id ~= nil then add("ID: " .. tostring(id)) end
    local children, regions = Call(frame, "GetNumChildren"), Call(frame, "GetNumRegions")
    if children ~= nil then add("Children: " .. tostring(children)) end
    if regions ~= nil then add("Regions: " .. tostring(regions)) end

    add("|cffffd200Parent hierarchy:|r")
    local p, depth = frame, 0
    while p and depth < 24 do
        add(string.rep("  ", depth) .. FrameLabel(p) .. " [" .. tostring(Call(p, "GetObjectType") or "Frame") .. "]")
        p = Call(p, "GetParent")
        depth = depth + 1
    end
    return table.concat(out, "\n")
end

local panel = CreateFrame("Frame", "FSStack335Panel", UIParent)
panel:SetWidth(410)
panel:SetHeight(248)
panel:SetFrameStrata("TOOLTIP")
panel:EnableMouse(true)
panel:Hide()
panel:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 }
})
panel:SetBackdropColor(0.015, 0.015, 0.02, 0.96)
panel:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
title:SetPoint("TOPLEFT", panel, "TOPLEFT", 9, -7)
title:SetText("|cffffd200Frame Stack|r")

local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
text:SetFont("Fonts\\FRIZQT__.TTF", 9)
text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
text:SetWidth(390)
text:SetJustifyH("LEFT")
text:SetJustifyV("TOP")
text:SetText("Move the mouse over a UI element.")

local copy = CreateFrame("Button", "FSStack335CopyButton", panel, "UIPanelButtonTemplate")
copy:SetWidth(62)
copy:SetHeight(18)
copy:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -7, 6)
copy:SetText("复制")
copy:SetScript("OnClick", function()
    local report = BuildReport(FS.pinned or FS.target)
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
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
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
copyTitle:SetText("Frame 信息 - Ctrl+A 后 Ctrl+C")

local scroll = CreateFrame("ScrollFrame", "FSStack335CopyScroll", copyWindow, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", copyWindow, "TOPLEFT", 18, -42)
scroll:SetPoint("BOTTOMRIGHT", copyWindow, "BOTTOMRIGHT", -38, 45)

local edit = CreateFrame("EditBox", "FSStack335CopyEdit", copyWindow)
edit:SetMultiLine(true)
edit:SetAutoFocus(false)
edit:SetFont("Fonts\\FRIZQT__.TTF", 11)
edit:SetWidth(440)
edit:SetHeight(240)
edit:SetTextInsets(4, 4, 4, 4)
edit:SetScript("OnEscapePressed", function() copyWindow:Hide() end)
scroll:SetScrollChild(edit)

local close = CreateFrame("Button", nil, copyWindow, "UIPanelButtonTemplate")
close:SetWidth(70)
close:SetHeight(22)
close:SetPoint("BOTTOMRIGHT", copyWindow, "BOTTOMRIGHT", -16, 13)
close:SetText("关闭")
close:SetScript("OnClick", function() copyWindow:Hide() end)

-- Alias used by the copy button.
FSStack335CopyEdit = edit
FSStack335CopyWindow = copyWindow

local function CursorNearPanel()
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale
    local left, right = panel:GetLeft(), panel:GetRight()
    local bottom, top = panel:GetBottom(), panel:GetTop()
    if not left or not right or not bottom or not top then return false end
    -- Freeze the panel as the cursor approaches, so its buttons can be reached.
    local margin = 42
    return x >= left - margin and x <= right + margin
       and y >= bottom - margin and y <= top + margin
end

local function UpdatePosition()
    if CursorNearPanel() then return end
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale == 0 then scale = 1 end
    local x, y = GetCursorPosition()
    x, y = x / scale, y / scale
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local pw, ph = panel:GetWidth(), panel:GetHeight()
    local px, py = x + 18, y + 18

    if px + pw > sw then px = x - pw - 18 end
    if py + ph > sh then py = y - ph - 18 end
    if py < 0 then py = 0 end
    if px < 0 then px = 0 end

    panel:ClearAllPoints()
    panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", px, py)
end

panel:SetScript("OnUpdate", function(self, elapsed)
    if not FS.enabled then return end
    FS.elapsed = FS.elapsed + (elapsed or 0)
    if FS.elapsed < 0.04 then return end
    FS.elapsed = 0

    if not FS.pinned then
        local focus = GetMouseFocus and GetMouseFocus() or nil
        if focus and not IsOurFrame(focus) then
            FS.target = focus
            text:SetText(BuildReport(focus))
        end
    else
        text:SetText(BuildReport(FS.pinned))
    end
    UpdatePosition()
end)

local function Enable()
    FS.enabled = true
    FS.pinned = nil
    panel:Show()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r 已开启。")
end

local function Disable()
    FS.enabled = false
    FS.pinned = nil
    panel:Hide()
    copyWindow:Hide()
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335:|r 已关闭。")
end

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

DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSStack335 1.0|r 已加载。输入 /fstack 开关。")
-- FSStack335-1.5v