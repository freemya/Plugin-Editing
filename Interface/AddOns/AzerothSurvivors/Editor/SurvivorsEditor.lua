-- The desktop map editor. The server owns the draft, the camera and tools follow its reply.
if not AZS or not AZS.On then return end

-- cmd: map list
-- cmd: map new elwynn fence_test
-- cmd: map open fence_test
-- cmd: map save
-- cmd: map close
-- cmd: map undo
-- cmd: map redo
-- cmd: map check
-- cmd: map xform 10 1 2 3 0 0 4 5 6 0 0 15 1 World\Fence.m2
-- cmd: map delete 10 1 2 3 0 0 World\Fence.m2
-- cmd: map place 1 2 3 0 0 0 1 World\Fence.m2
-- cmd: map centre 1 2
-- cmd: map radius 60
-- cmd: map spawn 1 2
-- cmd: map spawn off
-- cmd: map brush raise 1 2 12 3
-- cmd: map place_arena -9530 40
-- cmd: map place_arena -9530 40 12
-- cmd: map brush lower 1 2 12 3
-- cmd: map brush smooth 1 2 12 3
-- cmd: map brush flatten 1 2 12 3
-- cmd: map hole_fill 1 2 12
-- cmd: map paint 1 12 0.6 1 2 3 4
-- cmd: map water_fill 1 2 12 15
-- cmd: map water_dry 1 2 12
-- cmd: map stroke_surface 9 0 water_fill 12 18 2 1 2 3 4
-- cmd: map stroke_surface 9 0 water_fill 12 liquid=magma 18 2 1 2 3 4
-- cmd: map stroke_surface 9 0 paint_texture 12 falloff=linear inner=0.30 0.6 1 1 2 tileset\elwynn\elwynngrassbase.blp
-- cmd: map stroke_group 9 0 raise 12 3 falloff=sharp inner=0.25 1 2 3 4
-- cmd: map stroke_group 9 0 flatten 12 3 falloff=flat level=12.5000 slope=10 facing=90 from=1.00,2.00 only=up 1 2
-- cmd: map copies 2 1 2 3 4 5 6 turn=180 tilt=5 size=0.1 seed=77 World\Fence.m2
-- cmd: map copies 2 1 2 3 4 5 6 turn=0 tilt=0 size=0 spread=8 align=1 seed=77 World\Fence.m2
-- cmd: map stroke_surface 9 0 block 20 2 1 2 3 4
-- cmd: map stroke_surface 9 0 unblock 20 1 1 2
-- cmd: map stroke_surface 9 0 tint 12 color=1.35,1.05,0.75 falloff=linear 0.5 1 1 2
-- cmd: map stroke_surface 9 0 water_fill 12 liquid=magma crop=1 18 2 1 2 3 4
-- cmd: map stroke_group 9 0 clone 12 3 clone=40.00,-5.00,1.500 1 2
-- cmd: map xform 10 1 2 3 0 0 4 5 6 0 0 15 1 set=2 World\Keep.wmo
-- cmd: map test
-- cmd: map edit

-- The Proving Grounds' look (a violet frame, fine gold edges, flat controls) lives in EditorKit.lua.
local kit = AZS.EditorKit
local white = kit.WHITE
local gold = kit.color.normal
local violet = kit.color.accent
local solid, skin = kit.solid, kit.skin

local function label(parent, value, x, y, size)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(_G["AzeriteFont" .. (size or 13) .. "Outline"] or
        (size and GameFontNormalLarge or GameFontHighlightSmall))
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, (parent.editorY or 0) - y)
    text:SetText(value)
    text:SetJustifyH("LEFT")
    return text
end

local function button(parent, title, x, y, width, click)
    local b = kit.button(parent, title, width, 24, click, 13)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, (parent.editorY or 0) - y)
    return b
end

-- The bars on the screen (top, bottom, side) keep the game's own buttons; only the windows are flat.
-- Same fields as kit.button: `selected` and `primary` (a gold underline and gold text), `Paint()`.
local function hudButton(parent, title, x, y, width, click)
    local fl = ForeverLogin
    local skinned = fl and fl.ThreeSliceButton
    local b = CreateFrame("Button", nil, parent, not skinned and "UIPanelButtonTemplate" or nil)
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, (parent.editorY or 0) - y)
    if skinned then
        b:SetText(" ")
        fl.ThreeSliceButton(b, "128-redbutton",
            {"GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall"})
    end
    local lit = solid(b, "OVERLAY", 0.91, 0.75, 0.43, 0.8)
    lit:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 10, 4)
    lit:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 4)
    lit:SetHeight(1)
    local text = label(b, title, 0, 0)
    text:ClearAllPoints()
    text:SetPoint("CENTER", b, "CENTER", 0, 0)
    text:SetWidth(width - 8)
    text:SetJustifyH("CENTER")
    b:SetFontString(text)
    function b.Paint()
        local on = b.selected or b.primary
        if on then lit:Show() else lit:Hide() end
        text:SetTextColor(on and 0.91 or 0.92, on and 0.75 or 0.91, on and 0.43 or 0.94)
    end
    b:SetScript("OnClick", click)
    b.Paint()
    return b
end

AZS.EditorStyle = { skin = skin, button = button, label = label }

local sidebar = CreateFrame("Frame", "AZSMapEditorSidebar", UIParent)
sidebar:SetSize(64, 273)
sidebar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -18, -98)
sidebar:SetFrameStrata("DIALOG")
sidebar:EnableMouse(true)
skin(sidebar)
sidebar:Hide()

local panel = CreateFrame("Frame", "AZSMapEditorPanel", UIParent)
panel:SetSize(448, 370)
panel:SetPoint("TOPRIGHT", sidebar, "TOPLEFT", -6, 0)
panel:SetFrameStrata("DIALOG")
panel:SetClampedToScreen(true)
skin(panel)
panel:EnableMouse(true)
panel:Hide()

local header = CreateFrame("Frame", nil, panel)
header:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -10)
header:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -10)
header:SetHeight(46)
local crest = header:CreateTexture(nil, "ARTWORK")
crest:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
crest:SetSize(29, 29)
crest:SetPoint("TOPLEFT", header, "TOPLEFT", 10, -11)
crest:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local heading = label(header, "Map editor (Alpha)", 48, 9, 20)
heading:SetTextColor(gold[1], gold[2], gold[3])
local divider = solid(header, "ARTWORK", gold[1], gold[2], gold[3], 0.32)
divider:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 5, 0)
divider:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -5, 0)
divider:SetHeight(1)

local function box(parent, value, x, y, width)
    local e = kit.input(parent, width, 22)
    e:SetTextColor(0.96, 0.94, 0.89)
    e:SetPoint("TOPLEFT", parent, "TOPLEFT", x, (parent.editorY or 0) - y)
    e:SetText(value)
    return e
end
AZS.EditorStyle.box = box

local title = label(header, "", 49, 31)
title:SetTextColor(0.73, 0.68, 0.80)
local notice = label(panel, "", 16, 0)
notice:ClearAllPoints()
notice:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 10)
notice:SetWidth(418)
notice:SetJustifyH("LEFT")
local sidebarError = label(sidebar, "", 0, 0)
sidebarError:ClearAllPoints()
sidebarError:SetPoint("TOPRIGHT", sidebar, "BOTTOMRIGHT", -4, -6)
sidebarError:SetWidth(230)
sidebarError:SetJustifyH("RIGHT")
sidebarError:SetTextColor(1, 0.35, 0.32)
local function say(text, bad)
    sidebarError:SetText(bad and text or "")
    notice:SetTextColor(bad and 1 or 0.72, bad and 0.35 or 0.86, bad and 0.32 or 0.94)
    if text ~= "" and text ~= notice:GetText() then
        notice:SetAlpha(0.35)
        kit.fade(notice, 1, 0.3)
    end
    notice:SetText(text)
end
-- A frame that was hidden comes in with a short fade, rising by `rise` pixels; a shown one stays.
local function appear(frame, rise)
    if frame:IsShown() then frame:Show() else kit.reveal(frame, 0.2, rise) end
end

local pending, sentAt, pendingGesture, pendingSlow, pendingCommand
local stroke, cancelledStroke, lastEditId
local rulesDirty, revealRules, refreshRules
local function nextEditId()
    lastEditId = math.max((lastEditId or 0) + 1, math.floor(GetTime() * 1000000))
    return lastEditId
end
local function send(command)
    if pending then return false end
    local verb = command:match("^%S+")
    local gesture = command:match("^(stroke_%a+ %d+ %d+)") or command:match("^(xform_drag %d+ %d+)")
        or command:match("^(copies_drag %d+ %d+)")
        or command:match("^(group_edit %d+ %d+)")
    if (stroke or cancelledStroke) and not command:match("^stroke_") then
        say("Finish the current brush stroke first.", true)
        return false
    end
    pending, sentAt, pendingGesture, pendingSlow = verb, GetTime(), gesture, nil
    pendingCommand = (verb == "place_arena" or (verb == "copies_drag" and gesture)) and command or nil
    SendAddonMessage("AZSCMD", "map " .. command, "PARTY")
    return true
end

local open, testing, fly = false, false, false
local current, selection, action, selectedModel
local selectionGroup, maxGroup = {}, 256
local switching = false
local files, fileIndex = {}, 1
local savedFiles, recoveryFiles, recoveryDue = {}, {}, nil
local groundCenter, groundSpawn, centerZ, spawnZ
local redraw, setSelection, cancel
local placements, groundDirty
local objectDrag

local confirmChange = CreateFrame("Frame", nil, UIParent)
confirmChange:SetAllPoints(UIParent)
confirmChange:SetFrameStrata("FULLSCREEN_DIALOG")
confirmChange:EnableMouse(true)
confirmChange:Hide()
solid(confirmChange, "BACKGROUND", 0, 0, 0, 0.45):SetAllPoints(confirmChange)
local confirmBox = CreateFrame("Frame", nil, confirmChange)
confirmBox:SetSize(358, 138)
confirmBox:SetPoint("CENTER", confirmChange, "CENTER")
skin(confirmBox)
local confirmTitle = label(confirmBox, "Unsaved map changes", 18, 18, 16)
confirmTitle:SetTextColor(unpack(gold))
local confirmHelp = label(confirmBox, "", 18, 45)
confirmHelp:SetWidth(322)
local nextMapCommand, afterSave
local saveAndContinue = button(confirmBox, "Save", 18, 100, 100, function()
    if not testing and send("save") then
        afterSave = nextMapCommand
        confirmChange:Hide()
    end
end)
confirmChange.action = button(confirmBox, "Discard", 129, 100, 100, function()
    if send(nextMapCommand) then confirmChange:Hide() end
end)
button(confirmBox, "Cancel", 240, 100, 100, function() confirmChange:Hide() end)
local function requestMapChange(command)
    if pending then return end
    if current and current.dirty then
        nextMapCommand = command
        confirmTitle:SetText("Unsaved map changes")
        confirmChange.action:SetText("Discard")
        saveAndContinue:Show()
        if testing then saveAndContinue:Disable() else saveAndContinue:Enable() end
        confirmHelp:SetText(testing and "Return to the editor to save this draft." or "Save the draft before leaving it?")
        confirmChange:Show()
    else
        send(command)
    end
end

confirmChange.terrainBoundaryHint = "The brush crosses the editable boundary.\nMove closer to the arena centre or use a smaller brush."
confirmChange.centreBoundaryHint = "Existing terrain edits would fall outside the new area.\nUse Place arena here to review removal."

local setup = CreateFrame("Frame", nil, panel)
setup:SetAllPoints(panel)
-- The list of saved maps keeps its parts in one table: this chunk is at Lua's limit of 200 locals.
local maps = { rows = {}, top = 0 }
local function word(e) return e:GetText():match("^%s*([a-z0-9_]+)%s*$") end
kit.heading(setup, "NEW MAP"):SetPoint("TOPLEFT", setup, "TOPLEFT", 14, -68)
local mutedText = { 0.62, 0.6, 0.66 }
label(setup, "Campaign zone", 14, 92):SetTextColor(unpack(mutedText))
label(setup, "Map key", 232, 92):SetTextColor(unpack(mutedText))
local like = box(setup, "elwynn", 44, 108, 130)
local key = box(setup, "", 232, 108, 118)
maps.zoneName = label(setup, "", 44, 136)
local function zoneIndex()
    local zones = AZS_GEN and AZS_GEN.zones or {}
    local typed = word(like)
    for i, zone in ipairs(zones) do
        if zone.key == typed then return i, zones end
    end
    return nil, zones
end
local function paintZone()
    local i, zones = zoneIndex()
    local zone = i and zones[i]
    maps.zoneName:SetText(zone and ((AZS_L and AZS_L[zone.name]) or zone.name) or "Unknown zone: type a campaign zone key")
    if zone then maps.zoneName:SetTextColor(0.78, 0.74, 0.83) else maps.zoneName:SetTextColor(1, 0.35, 0.32) end
end
like.onChange = paintZone
local function stepZone(step)
    local i, zones = zoneIndex()
    if #zones > 0 then
        like:SetText(zones[((i or 1) - 1 + step) % #zones + 1].key)
        paintZone()
    end
end
button(setup, "<", 14, 108, 26, function() stepZone(-1) end)
button(setup, ">", 178, 108, 26, function() stepZone(1) end)
paintZone()
maps.create = button(setup, "Create", 358, 108, 76, function()
    local z, k = word(like), word(key)
    if z and k then requestMapChange("new " .. z .. " " .. k) else say("Enter a campaign zone and a map key.", true) end
end)
maps.create.primary = true
maps.create.Paint()

kit.heading(setup, "YOUR MAPS"):SetPoint("TOPLEFT", setup, "TOPLEFT", 14, -164)
maps.count = label(setup, "", 0, 0)
maps.count:ClearAllPoints()
maps.count:SetPoint("TOPRIGHT", setup, "TOPRIGHT", -16, -165)
maps.count:SetJustifyH("RIGHT")
maps.count:SetTextColor(unpack(mutedText))
maps.empty = label(setup, "No saved maps yet. Name one above and press Create.", 16, 196)
maps.empty:SetTextColor(unpack(mutedText))
local function showFile()
    local total = #files
    local rowCount = #maps.rows
    -- The picked row stays in view.
    if fileIndex < maps.top + 1 then maps.top = fileIndex - 1
    elseif fileIndex > maps.top + rowCount then maps.top = fileIndex - rowCount end
    maps.top = math.max(0, math.min(maps.top, math.max(0, total - rowCount)))
    for i, row in ipairs(maps.rows) do
        local file = files[maps.top + i]
        if file then
            local at = recoveryFiles[file]
            row:SetText(file)
            row.meta:SetText(at and ((savedFiles[file] and "Recovery newer · " or "Recovery only · ")
                .. (date and date("%Y-%m-%d %H:%M", at) or "snapshot")) or "")
            row.selected = maps.top + i == fileIndex
            row.Paint()
            row:Show()
        else
            row:Hide()
        end
    end
    maps.count:SetText(total == 0 and "" or (total == 1 and "1 map" or total .. " maps"))
    if total == 0 then maps.empty:Show() else maps.empty:Hide() end
end
function maps.open()
    local file = files[fileIndex]
    if file and savedFiles[file] then
        requestMapChange("open " .. file)
    elseif file and recoveryFiles[file] then
        say("Use Recover to open this snapshot.")
    end
end
for i = 1, 5 do
    local index = i
    local row = button(setup, "", 14, 186 + (i - 1) * 28, 420, function()
        if files[maps.top + index] then
            fileIndex = maps.top + index
            showFile()
        end
    end)
    row:SetHeight(26)
    row.text:SetJustifyH("LEFT")
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row, "LEFT", 12, 0)
    row.text:SetWidth(230)
    row.meta = label(row, "", 0, 0)
    row.meta:ClearAllPoints()
    row.meta:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.meta:SetJustifyH("RIGHT")
    row.meta:SetTextColor(unpack(mutedText))
    row:SetScript("OnDoubleClick", function() maps.open() end)
    row:Hide()
    maps.rows[i] = row
end
setup:EnableMouseWheel(true)
setup:SetScript("OnMouseWheel", function(_, delta)
    maps.top = maps.top - delta
    showFile()
end)
button(setup, "Open", 14, 336, 100, function() maps.open() end)
button(setup, "Recover", 120, 336, 110, function()
    local file = files[fileIndex]
    if file and recoveryFiles[file] then requestMapChange("recover " .. file) end
end)
button(setup, "Refresh", 236, 336, 90, function() send("list") end)
button(setup, "Back", 344, 336, 90, function()
    switching = false
    redraw()
end)

local tools = CreateFrame("Frame", "AZSMapEditorTools", panel)
tools:SetAllPoints(panel)
local navbar = CreateFrame("Frame", nil, UIParent)
navbar:SetSize(674, 60)
navbar:SetPoint("TOP", UIParent, "TOP", 0, -10)
navbar:SetFrameStrata("DIALOG")
navbar:EnableMouse(true)
skin(navbar)
navbar:Hide()
local commands = {
    {"Save", "save", 76, "INV_Misc_Book_09"},
    {"Undo", "undo", 76, "INV_Misc_PocketWatch_01"},
    {"Redo", "redo", 76, "INV_Misc_PocketWatch_02"},
    {"Test run", "test", 94, "Ability_Warrior_Charge"},
    {"Maps", nil, 76, "INV_Misc_Map_01"},
    {"Close", "close", 78, "Spell_Shadow_Teleport"},
}
local left = 21
for _, item in ipairs(commands) do
    local command = item[2]
    local control = hudButton(navbar, item[1], left, 17, item[3], function()
        if command == "test" and rulesDirty and rulesDirty() then
            revealRules()
            say("Apply or revert the edited rules before starting a test run.", true)
            return
        end
        if command == "close" then
            requestMapChange(command)
        elseif command then
            send(command)
        elseif stroke or cancelledStroke or pendingGesture then
            say("Finish the current brush stroke first.", true)
        else
            switching = not switching
            redraw()
            if switching then send("list") end
        end
    end)
    control:SetHeight(26)
    if command == "save" then navbar.saveButton = control end
    if not command then navbar.mapsButton = control end
    local icon = control:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", control, "LEFT", 8, 0)
    icon:SetTexture("Interface\\Icons\\" .. item[4])
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local caption = control:GetFontString()
    caption:ClearAllPoints()
    caption:SetPoint("LEFT", control, "LEFT", 30, 0)
    caption:SetWidth(item[3] - 35)
    caption:SetJustifyH("LEFT")
    left = left + item[3] + 6
end
navbar.guildPublish = hudButton(navbar, (AZS_L and AZS_L["Publish"]) or "Publish", 0, 17, 76, function()
    if send("guild_publish") then
        say((AZS_L and AZS_L["Publishing guild home..."]) or "Publishing guild home...")
    end
end)
navbar.guildPublish:ClearAllPoints()
navbar.guildPublish:SetPoint("TOPLEFT", navbar.mapsButton, "TOPLEFT")
navbar.guildPublish:SetHeight(26)
navbar.guildPublish:Hide()
local gps = label(navbar, "", left + 10, 16)
gps:SetWidth(113)

local pages, tabs = {}, {}
local activePage, drawerOpen
local function selectPage(page, showDrawer)
    if showDrawer ~= nil then drawerOpen = showDrawer end
    if activePage and activePage ~= page and cancel then cancel() end
    local changed = activePage ~= page
    activePage = page
    for i, child in ipairs(pages) do
        if child == page then
            if changed and not child:IsShown() then kit.reveal(child, 0.15) else child:Show() end
        else
            child:Hide()
        end
        tabs[i].selected = drawerOpen and child == page
        tabs[i].Paint()
    end
    if redraw then redraw() end
end
local function section(name, firstRow, texture)
    local page = CreateFrame("Frame", nil, tools)
    page:SetPoint("TOPLEFT", tools, "TOPLEFT", 0, -93)
    page:SetPoint("TOPRIGHT", tools, "TOPRIGHT", 0, -93)
    page:SetHeight(214)
    page.editorY = firstRow
    page:Hide()
    pages[#pages + 1] = page
    local tab = hudButton(sidebar, "", 12, 16 + (#pages - 1) * 49, 40, function()
        selectPage(page, activePage ~= page or not drawerOpen)
    end)
    tab:SetHeight(42)
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER", tab, "CENTER")
    icon:SetSize(24, 24)
    icon:SetTexture("Interface\\Icons\\" .. texture)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab:HookScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(name)
            GameTooltip:Show()
        end
    end)
    tab:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    tabs[#tabs + 1] = tab
    return page
end

local function slider(parent, name, x, y, width, minimum, maximum, step, value, update)
    local control = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    control:SetPoint("TOPLEFT", parent, "TOPLEFT", x, parent.editorY - y)
    control:SetSize(width, 18)
    control:SetMinMaxValues(minimum, maximum)
    control:SetValueStep(step)
    control:SetValue(value)
    control:SetScript("OnValueChanged", function(_, amount) update(amount) end)
    return control
end

local objects = section("Objects", 90, "INV_Misc_Spyglass_02")
objects:SetHeight(206)
local objectHeader = CreateFrame("Frame", nil, objects)
objectHeader:SetPoint("TOPLEFT", objects, "TOPLEFT", 14, -2)
objectHeader:SetSize(418, 20)
objectHeader:EnableMouse(true)
local object = label(objectHeader, "Click or drag a world object.", 0, 0)
object:SetWidth(418)
object:SetTextColor(unpack(gold))
objectHeader:SetScript("OnEnter", function(self)
    if not (selection and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(selection.model, 1, 1, 1, 1, true)
    if #selectionGroup > 1 then
        GameTooltip:AddLine("Transforms apply relative to the last selected object.", 0.82, 0.80, 0.87, true)
    end
    GameTooltip:Show()
end)
objectHeader:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

local fields = {}
for row, names in ipairs({{"x", "y", "z", "doodadSet"}, {"rx", "ry", "rz", "scale"}}) do
    for column, name in ipairs(names) do
        local x = 14 + (column - 1) * 106
        local y = 117 + (row - 1) * 48
        local caption = name == "scale" and "Scale" or name == "doodadSet" and "Doodad set"
            or (row == 2 and "Rotation " .. name:sub(2):upper() or name:upper())
        fields[name] = box(objects, "", x, y + 17, 100)
        fields[name]:SetMultiLine(false)
        fields[name].caption = label(objects, caption, x, y)
        fields[name].caption:SetTextColor(0.78, 0.74, 0.83)
    end
end

-- The native addon chat buffer holds 2036 characters, the "map " of the command included. A
-- group's rows go in as many messages as they take, each with the room its header leaves.
local GROUP_ROOM, GROUP_ROWS, GROUP_PARTS = 1900, 24, 64
-- The parts of a group edit still to send, and the list the server's reply will not give back.
local groupJob

-- Edit `items` together about `anchor`, whose new pose is `x y z rx ry rz size`: the others keep
-- their place around it. Format object IDs with %.0f: they can exceed the range of Windows Lua's %d.
local function editGroupOf(items, anchor, operation, x, y, z, rx, ry, rz, size, revision)
    if not (anchor and current) then return false end
    local factor, heading, cosine, sine
    if operation ~= "delete" then
        factor = size / anchor.scale
        heading = ry - anchor.ry
        cosine, sine = math.cos(math.rad(heading)), math.sin(math.rad(heading))
    end
    local rows, targets = {}, {}
    for _, item in ipairs(items) do
        local pick = string.format("%.0f %.9g %.9g %.9g %d %d", item.id, item.x, item.y, item.z, item.doodadSet, item.nameSet)
        if operation == "delete" then
            rows[#rows + 1] = pick .. " " .. item.model .. "~"
        else
            local dx, dy = item.x - anchor.x, item.y - anchor.y
            local tx = x + (dx * cosine - dy * sine) * factor
            local ty = y + (dx * sine + dy * cosine) * factor
            local tz = z + (item.z - anchor.z) * factor
            local itemScale = item.model:lower():match("%.wmo$") and 1 or item.scale * factor
            local trx, try, trz = item.rx + rx - anchor.rx, item.ry + heading, item.rz + rz - anchor.rz
            rows[#rows + 1] = string.format("%s %.9g %.9g %.9g %.9g %.9g %.9g %.9g %s~", pick,
                tx, ty, tz, trx, try, trz, itemScale, item.model)
            targets[#targets + 1] = { id = item.id, x = tx, y = ty, z = tz, rx = trx, ry = try, rz = trz,
                scale = itemScale, doodadSet = item.doodadSet, nameSet = item.nameSet, model = item.model }
        end
    end
    local packs, pack, used = {}, {}, 0
    for _, row in ipairs(rows) do
        if #row > GROUP_ROOM then
            say("An object's model name is too long to edit.", true)
            return false
        end
        if #pack > 0 and (used + #row > GROUP_ROOM or #pack >= GROUP_ROWS) then
            packs[#packs + 1], pack, used = pack, {}, 0
        end
        pack[#pack + 1] = row
        used = used + #row
    end
    packs[#packs + 1] = pack
    if #packs > GROUP_PARTS or #rows == 0 then
        say("This selection is too large to edit together. Select fewer objects.", true)
        return false
    end
    local id, rev = nextEditId(), revision or current.rev
    local parts = {}
    for i, rowsOfPart in ipairs(packs) do
        local part = #packs > 1 and string.format(" part=%d/%d", i - 1, #packs) or ""
        parts[i] = string.format("group_edit %.0f %s %s %d%s ", id, rev, operation, #rowsOfPart, part) .. table.concat(rowsOfPart)
    end
    groupJob = { parts = parts, sent = 1, operation = operation, targets = targets }
    if not send(parts[1]) then
        groupJob = nil
        return false
    end
    return true
end

local function editGroup(operation, x, y, z, rx, ry, rz, size, revision)
    return editGroupOf(selectionGroup, selection, operation, x, y, z, rx, ry, rz, size, revision)
end

local function xform(x, y, z, rx, ry, rz, scale, dragRevision, doodadSet)
    local function finite(n) return n and n == n and math.abs(n) < math.huge end
    if not selection or not (finite(x) and finite(y) and finite(z) and finite(rx) and finite(ry) and finite(rz) and finite(scale) and scale > 0) then
        say("Select an object and enter valid numbers with a positive scale.", true)
        return
    end
    if #selectionGroup > 1 then return editGroup("transform", x, y, z, rx, ry, rz, scale, dragRevision) end
    local s = selection
    local set = ""
    if doodadSet and doodadSet ~= s.doodadSet then
        if not (s.model:lower():match("%.wmo$") and doodadSet >= 0 and doodadSet < 65536 and doodadSet == math.floor(doodadSet)) then
            say("Only a building has doodad sets: enter a whole number from 0.", true)
            return
        end
        set = string.format(" set=%d", doodadSet)
    end
    local command = dragRevision and string.format("xform_drag %.0f %s", nextEditId(), dragRevision) or "xform"
    return send(string.format("%s %.0f %.9g %.9g %.9g %d %d %.9g %.9g %.9g %.9g %.9g %.9g %.9g%s %s",
        command, s.id, s.x, s.y, s.z, s.doodadSet, s.nameSet, x, y, z, rx, ry, rz, scale, set, s.model))
end

local function move(x, y, z, dragRevision)
    local s = selection
    if s then return xform(x, y, z, s.rx, s.ry, s.rz, s.scale, dragRevision) end
end

-- The transform tool's functions are set below, where the objects page is built.
local transformTools = { buttons = {} }

local function turn(delta)
    local p = transformTools.base()
    if p then -- MDDF/MODF store the heading in the middle component.
        p.ry = p.ry + delta
        transformTools.commit(p)
    end
end

local function scale(factor)
    local p = transformTools.base()
    if p then
        p.scale = p.scale * factor
        transformTools.commit(p)
    end
end

local function delete()
    local s = selection
    if #selectionGroup > 1 then
        editGroup("delete")
    elseif s then
        send(string.format("delete %.0f %.9g %.9g %.9g %d %d %s", s.id, s.x, s.y, s.z, s.doodadSet, s.nameSet, s.model))
    end
end

local palette = CreateFrame("Frame", nil, UIParent)
palette:SetSize(433, 86)
palette:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 26)
palette:SetFrameStrata("DIALOG")
palette:EnableMouse(true)
skin(palette)
palette:Hide()

local brushControls = CreateFrame("Frame", nil, palette)
brushControls:SetSize(488, 78)
brushControls:SetPoint("BOTTOM", palette, "TOP", 0, 4)
brushControls:EnableMouse(true)
brushControls.editorY = 0
skin(brushControls)
brushControls:Hide()
local brushTitle = label(brushControls, "", 16, 10)
brushTitle:SetTextColor(unpack(gold))
local radiusText = label(brushControls, "Radius   12 yd", 16, 30)
local strengthText = label(brushControls, "Strength   2.0", 253, 30)
local brushRadius = slider(brushControls, "AZSEditorBrushRadius", 16, 46, 218, 4, 60, 1, 12, function(value)
    radiusText:SetText(string.format("Radius   %.0f yd", value))
end)
local brushStrength = slider(brushControls, "AZSEditorBrushStrength", 253, 46, 218, 0.5, 40, 0.5, 2, function(value)
    strengthText:SetText(string.format("Strength   %.1f", value))
end)
brushRadius:SetHeight(22)
brushStrength:SetHeight(22)
local brushMode
local surface = { layer = 0, buttons = {} }
surface.opacity = slider(brushControls, "AZSEditorPaintOpacity", 253, 46, 218, 5, 100, 5, 65, function(value)
    strengthText:SetText(string.format("Opacity   %.0f%%", value))
end)
function surface.waterHeight(ground)
    return (surface.waterAnchor or ground) + surface.level:GetValue()
end
function surface.waterOffsetText(value)
    if surface.waterAnchor then
        return string.format("Z %.2f   (%+.2f yd)", surface.waterAnchor + value, value)
    end
    return string.format("Water offset   %+.2f yd", value)
end
surface.level = slider(brushControls, "AZSEditorWaterLevel", 253, 46, 218, -8, 16, 0.25, 0.5, function(value)
    strengthText:SetText(surface.waterOffsetText(value))
    if surface.heightInput and not surface.heightInput:HasFocus() then
        surface.heightInput:SetText(surface.waterAnchor and string.format("%.4f", surface.waterAnchor + value) or "")
    end
end)
surface.opacity:SetHeight(22)
surface.level:SetHeight(22)

-- The brush's shape: its curve and hardness, a flatten brush's level and ramp, a fill's liquid.
-- A field of `surface`, not a local: this chunk is at Lua's limit of 200 locals.
surface.shape = { falloff = "smooth", inner = 0, slope = 0, facing = 0, liquid = "water", controls = {}, flatten = {} }
surface.shape.curves = { "smooth", "linear", "flat", "sharp" }
surface.shape.curveNames = { smooth = "Smooth", linear = "Linear", flat = "Flat top", sharp = "Peak" }
surface.shape.liquids = { "water", "ocean", "magma", "slime" }
surface.shape.liquidNames = { water = "Water", ocean = "Ocean", magma = "Lava", slime = "Slime" }
function surface.shape.nextIn(list, current)
    for i, value in ipairs(list) do
        if value == current then return list[i % #list + 1] end
    end
    return list[1]
end
surface.shape.curve = button(brushControls, "Curve · Smooth", 16, 86, 218, function(self)
    surface.shape.falloff = surface.shape.nextIn(surface.shape.curves, surface.shape.falloff)
    self:SetText("Curve · " .. surface.shape.curveNames[surface.shape.falloff])
end)
-- Controls carry a "Button"/"Slider" suffix: `surface.shape.liquid`, `.slope` and `.facing` hold the values.
surface.shape.liquidButton = button(brushControls, "Liquid · Water", 16, 86, 218, function(self)
    surface.shape.liquid = surface.shape.nextIn(surface.shape.liquids, surface.shape.liquid)
    self:SetText("Liquid · " .. surface.shape.liquidNames[surface.shape.liquid])
end)
-- A cropped fill pours only where the ground dips under the surface: the shore follows the land.
surface.shape.cropButton = button(brushControls, "Shore · fill the circle", 253, 86, 218, function(self)
    surface.shape.crop = not surface.shape.crop
    self.selected = surface.shape.crop
    self:SetText(surface.shape.crop and "Shore · follow the ground" or "Shore · fill the circle")
    self.Paint()
end)
-- Tint: the ground's vertex colours lean toward a colour; Neutral wipes a tint off again.
surface.shape.tints = { "warm", "cool", "shade", "bright", "neutral" }
surface.shape.tintColors = { warm = "1.35,1.05,0.75", cool = "0.80,0.95,1.30", shade = "0.60,0.60,0.65",
    bright = "1.40,1.40,1.35", neutral = "1,1,1" }
surface.shape.tintNames = { warm = "Warm", cool = "Cool", shade = "Shade", bright = "Bright", neutral = "Neutral · wipe" }
surface.shape.tint = "warm"
surface.shape.tintButton = button(brushControls, "Colour · Warm", 16, 126, 218, function(self)
    surface.shape.tint = surface.shape.nextIn(surface.shape.tints, surface.shape.tint)
    self:SetText("Colour · " .. surface.shape.tintNames[surface.shape.tint])
    if surface.shape.refresh then surface.shape.refresh() end
end)
-- Clone: the ground around a source spot is stamped where the stroke goes, at the first click's height.
surface.shape.cloneButton = button(brushControls, "Clone from · pick a spot", 16, 126, 218, function()
    surface.shape.pickCloneSource()
end)
surface.shape.hardnessText = label(brushControls, "Hardness   0%", 253, 78)
surface.shape.hardness = slider(brushControls, "AZSEditorBrushHardness", 253, 94, 218, 0, 95, 5, 0, function(value)
    surface.shape.inner = value / 100
    surface.shape.hardnessText:SetText(string.format("Hardness   %.0f%%", value))
end)
surface.shape.hardness:SetHeight(22)
-- Flatten: a locked level holds across strokes; unlocked, each stroke levels at its first click.
function surface.shape.lockText()
    return surface.shape.level and string.format("Level %.2f · unlock", surface.shape.level) or "Lock level on click"
end
surface.shape.lock = button(brushControls, "Lock level on click", 16, 126, 126, function(self)
    if surface.shape.level then
        surface.shape.level, surface.shape.from = nil, nil
        self:SetText(surface.shape.lockText())
        surface.shape.levelInput:SetText("")
    else
        surface.shape.lockNext = true
        self:SetText("Click the ground…")
    end
    if surface.shape.refresh then surface.shape.refresh() end
end)
surface.shape.levelInput = box(brushControls, "", 148, 127, 86)
surface.shape.levelInput:SetScript("OnEnterPressed", function(self)
    local value = tonumber(self:GetText())
    self:ClearFocus()
    if not value or not (value >= -4096 and value <= 4096) then
        say("Enter a level between -4096 and 4096.", true)
        return
    end
    surface.shape.level = value
    surface.shape.lock:SetText(surface.shape.lockText())
    if surface.shape.refresh then surface.shape.refresh() end
end)
surface.shape.levelInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
surface.shape.up = button(brushControls, "Raise only", 16, 158, 105, function(self)
    surface.shape.only = surface.shape.only ~= "up" and "up" or nil
    surface.shape.paintOnly()
end)
surface.shape.down = button(brushControls, "Lower only", 127, 158, 107, function(self)
    surface.shape.only = surface.shape.only ~= "down" and "down" or nil
    surface.shape.paintOnly()
end)
function surface.shape.paintOnly()
    surface.shape.up.selected = surface.shape.only == "up"
    surface.shape.down.selected = surface.shape.only == "down"
    surface.shape.up.Paint()
    surface.shape.down.Paint()
end
surface.shape.slopeText = label(brushControls, "Ramp   0°", 253, 118)
surface.shape.slopeSlider = slider(brushControls, "AZSEditorFlattenSlope", 253, 134, 218, 0, 60, 1, 0, function(value)
    surface.shape.slope = value
    surface.shape.slopeText:SetText(string.format("Ramp   %.0f°", value))
end)
surface.shape.facingText = label(brushControls, "Rises toward   0°", 253, 160)
surface.shape.facingSlider = slider(brushControls, "AZSEditorFlattenFacing", 253, 176, 218, 0, 345, 15, 0, function(value)
    surface.shape.facing = value
    surface.shape.facingText:SetText(string.format("Rises toward   %.0f°", value))
end)
surface.shape.slopeSlider:SetHeight(22)
surface.shape.facingSlider:SetHeight(22)
surface.shape.flatten = { surface.shape.lock, surface.shape.levelInput, surface.shape.up, surface.shape.down, surface.shape.slopeText,
    surface.shape.slopeSlider, surface.shape.facingText, surface.shape.facingSlider }
-- Remember a stroke's level and ramp at its first stamp; with no lock, the clicked ground.
function surface.shape.startLevel(x, y, z)
    if surface.shape.lockNext and z then
        surface.shape.lockNext = nil
        surface.shape.level, surface.shape.from = z, { x, y }
        surface.shape.lock:SetText(surface.shape.lockText())
        surface.shape.levelInput:SetText(string.format("%.4f", z))
        if surface.shape.refresh then surface.shape.refresh() end
    end
    local level = surface.shape.level or z
    if not level then return nil end
    return { level = level, from = surface.shape.from or { x, y } }
end
-- The words a height stroke carries after its strength.
function surface.shape.heightWords(mode, start)
    local words = {}
    if surface.shape.falloff ~= "smooth" then words[#words + 1] = "falloff=" .. surface.shape.falloff end
    if surface.shape.inner > 0 then words[#words + 1] = string.format("inner=%.2f", surface.shape.inner) end
    if mode == "flatten" and start then
        words[#words + 1] = string.format("level=%.4f", start.level)
        if surface.shape.slope > 0 then
            words[#words + 1] = string.format("slope=%g facing=%g from=%.2f,%.2f",
                surface.shape.slope, surface.shape.facing, start.from[1], start.from[2])
        end
    end
    if (mode == "flatten" or mode == "smooth") and surface.shape.only then words[#words + 1] = "only=" .. surface.shape.only end
    local source = surface.shape.cloneSource
    if mode == "clone" and start and source then
        -- The source spot lands at the first click's height.
        words[#words + 1] = string.format("clone=%.2f,%.2f,%.3f", source[1] - start[1], source[2] - start[2],
            (start[3] or source[3]) - source[3])
    end
    return #words > 0 and (" " .. table.concat(words, " ")) or ""
end
-- Placing copies: each may turn, tilt and size by its own draw (Noggit's random paste).
-- Spread drops each copy up to that many yards from where it was dragged; Lean stands it along the ground.
surface.shape.vary = { turn = 0, tilt = 0, size = 0, spread = 0, align = 0 }
surface.shape.varySteps = { turn = { 0, 180 }, tilt = { 0, 5, 12 }, size = { 0, 0.1, 0.25 }, spread = { 0, 4, 8, 16 },
    align = { 0, 1 } }
function surface.shape.varyText(kind)
    local value = surface.shape.vary[kind]
    if kind == "turn" then return value > 0 and "Turn · random" or "Turn · fixed" end
    if kind == "tilt" then return value > 0 and string.format("Tilt · up to %d°", value) or "Tilt · upright" end
    if kind == "spread" then return value > 0 and string.format("Spread · %d yd", value) or "Spread · on the path" end
    if kind == "align" then return value > 0 and "Lean · with the ground" or "Lean · upright" end
    return value > 0 and string.format("Size · ±%d%%", value * 100) or "Size · fixed"
end
surface.shape.varyButtons = {}
for i, kind in ipairs({ "turn", "tilt", "size", "spread", "align" }) do
    surface.shape.varyButtons[#surface.shape.varyButtons + 1] = button(brushControls, surface.shape.varyText(kind),
        16 + (i - 1) % 3 * 154, i > 3 and 72 or 40, 148,
        function(self)
            surface.shape.vary[kind] = surface.shape.nextIn(surface.shape.varySteps[kind], surface.shape.vary[kind])
            self:SetText(surface.shape.varyText(kind))
            self.selected = surface.shape.vary[kind] > 0
            self.Paint()
        end)
end
-- The words a copies command carries before its model.
function surface.shape.placeWords()
    local v = surface.shape.vary
    if v.turn == 0 and v.tilt == 0 and v.size == 0 and v.spread == 0 and v.align == 0 then return "" end
    local seed = math.random and math.random(1, 2147483646) or math.floor(GetTime() * 1000) % 2147483646
    return string.format(" turn=%g tilt=%g size=%g spread=%g align=%d seed=%d", v.turn, v.tilt, v.size, v.spread, v.align, seed)
end

-- The words a surface stroke carries after its radius.
function surface.shape.surfaceWords(mode)
    if mode == "paint" or mode == "paint_texture" or mode == "paint_replace" or mode == "tint" then
        local words = {}
        if mode == "tint" then words[1] = "color=" .. surface.shape.tintColors[surface.shape.tint] end
        if surface.shape.falloff ~= "smooth" then words[#words + 1] = "falloff=" .. surface.shape.falloff end
        if surface.shape.inner > 0 then words[#words + 1] = string.format("inner=%.2f", surface.shape.inner) end
        return #words > 0 and (" " .. table.concat(words, " ")) or ""
    elseif mode == "water_fill" then
        return (surface.shape.liquid ~= "water" and " liquid=" .. surface.shape.liquid or "")
            .. (surface.shape.crop and " crop=1" or "")
    end
    return ""
end

local function updateBrushControls()
    if surface.shape.paintSlots then surface.shape.paintSlots() end
    if surface.lockWater then
        surface.lockWater.selected = surface.waterAnchor ~= nil
        surface.lockWater:SetText(surface.waterAnchor and "Unlock height" or "Lock height")
        surface.lockWater.Paint()
    end
    if surface.heightInput and not surface.heightInput:HasFocus() then
        surface.heightInput:SetText(surface.waterAnchor and string.format("%.4f", surface.waterHeight()) or "")
    end
    local hole = action == "hole_open" or action == "hole_fill"
    local paint, water = action == "paint", action == "water_fill" or action == "water_dry"
    local replacing = action == "paint_replace"
    local placing = action == "place"
    local walling, tinting = action == "block" or action == "unblock", action == "tint"
    local cloning = action == "brush" and brushMode == "clone"
    for _, control in ipairs(surface.shape.varyButtons) do
        if placing then control:Show() else control:Hide() end
    end
    for _, control in ipairs({ brushRadius, radiusText }) do
        if placing then control:Hide() else control:Show() end
    end
    if open and not testing and not switching and (action == "brush" or hole or paint or water or replacing or placing
        or walling or tinting) then
        if placing then
            brushTitle:SetText("Place copies · click or drag on the ground")
        elseif walling then
            brushTitle:SetText(action == "block" and "Wall off ground · whole chunks" or "Open walled ground · whole chunks")
        elseif tinting then
            brushTitle:SetText("Tint ground · " .. surface.shape.tintNames[surface.shape.tint])
            strengthText:SetText(string.format("Opacity   %.0f%%", surface.opacity:GetValue()))
        elseif hole then
            brushTitle:SetText(action == "hole_fill" and "Fill terrain" or "Cut terrain")
        elseif paint then
            local texture = surface.texture and surface.texture:match("([^/\\]+)$")
            if texture and #texture > 36 then texture = texture:sub(1, 33) .. "..." end
            brushTitle:SetText(texture and ("Paint · " .. texture)
                or (surface.layer == 0 and "Erase · back to the base texture" or "Paint · layer " .. surface.layer))
            strengthText:SetText(string.format("Opacity   %.0f%%", surface.opacity:GetValue()))
        elseif replacing then
            brushTitle:SetText("Replace texture layer · whole chunks")
        elseif water then
            brushTitle:SetText(action == "water_fill" and "Set water level" or "Erase water")
            strengthText:SetText(surface.waterOffsetText(surface.level:GetValue()))
        else
            brushTitle:SetText(brushMode:sub(1, 1):upper() .. brushMode:sub(2) .. " brush")
            strengthText:SetText(string.format("Strength   %.1f", brushStrength:GetValue()))
        end
        if action == "brush" then brushStrength:Show() else brushStrength:Hide() end
        if paint or tinting then surface.opacity:Show() else surface.opacity:Hide() end
        if action == "water_fill" then surface.level:Show() else surface.level:Hide() end
        if action == "brush" or paint or tinting or action == "water_fill" then strengthText:Show() else strengthText:Hide() end
        local curved = action == "brush" or paint or tinting
        local flattening = action == "brush" and brushMode == "flatten"
        for _, control in ipairs({ surface.shape.curve, surface.shape.hardness, surface.shape.hardnessText }) do
            if curved then control:Show() else control:Hide() end
        end
        for control, shown in pairs({ [surface.shape.liquidButton] = action == "water_fill",
            [surface.shape.cropButton] = action == "water_fill", [surface.shape.tintButton] = tinting,
            [surface.shape.cloneButton] = cloning }) do
            if shown then control:Show() else control:Hide() end
        end
        for _, control in ipairs(surface.shape.flatten) do
            if flattening then control:Show() else control:Hide() end
        end
        if flattening then
            brushTitle:SetText(surface.shape.level and string.format("Flatten brush · level %.2f", surface.shape.level)
                or "Flatten brush · levels at each stroke's first click")
        end
        local source = surface.shape.cloneSource
        if cloning and source then
            brushTitle:SetText("Clone brush · stamps the ground around the source")
            surface.shape.cloneButton:SetText(string.format("Source %.0f, %.0f · pick again", source[1], source[2]))
        end
        brushControls:SetHeight(flattening and 206 or (tinting or cloning) and 160
            or (curved or action == "water_fill") and 120 or placing and 108 or 78)
        brushControls:Show()
    else
        brushControls:Hide()
    end
end

surface.shape.refresh = updateBrushControls

local function arm(tool, text)
    if stroke then cancel() end
    action = tool
    surface.drag = nil
    if AZS_EditorSetTexturePick then
        AZS_EditorSetTexturePick(tool == "texture_pick" or tool == "texture_replace_pick")
    end
    if AZS_EditorSetLiquidPick then AZS_EditorSetLiquidPick(tool == "liquid_pick") end
    if AZS_EditorSetFillCursor then
        AZS_EditorSetFillCursor(tool == "hole_fill" or tool == "water_fill" or tool == "water_dry")
    end
    if AZS_EditorSkipPicking then AZS_EditorSkipPicking(true) end
    updateBrushControls()
    say(text)
end

function surface.shape.pickCloneSource()
    arm("clone_source", "Click the ground to copy from. Esc cancels.")
end

local function grab()
    if not selection then return end
    if AZS_EditorTransformTool then AZS_EditorBegin("move")
    else arm("grab", "Click a new position. Esc cancels.") end
end

button(objects, "Apply", 14, 256, 100, function()
    local function n(field) return tonumber(fields[field]:GetText()) end
    xform(n("x"), n("y"), n("z"), n("rx"), n("ry"), n("rz"), n("scale"), nil, n("doodadSet"))
end)
button(objects, "To ground", 120, 256, 100, function() transformTools.drop() end)
button(objects, "Delete", 332, 256, 100, delete)
local duplicateButton = button(objects, "Duplicate", 226, 256, 100, function()
    if selection then arm("duplicate", "Click where the copy should go. Esc cancels.") end
end)

-- The transform tool. The gizmo at the selection and the G, R and S sessions run natively
-- (`transform.rs`), so the pointer moves the object in the frame it moves; this side tells them what
-- is selected, takes what a session came to and sends it to the editor's server. A pose is sent as
-- soon as the line is free: edits made faster than the server answers wait as one, the newest.
function transformTools.preview(s, committed)
    if AZS_EditorTransformPreview then
        AZS_EditorTransformPreview(s.id, s.x, s.y, s.z, s.rx, s.ry, s.rz, s.scale, committed)
    end
end

-- Where the selection stands for the next edit: the pose last sent, or the server's.
function transformTools.base()
    local s, shown = selection, transformTools.shown
    if not s then return nil end
    local p = (shown and shown.id == s.id) and shown or s
    return { id = s.id, x = p.x, y = p.y, z = p.z, rx = p.rx, ry = p.ry, rz = p.rz, scale = p.scale }
end

function transformTools.isBuilding()
    return selection and selection.model:lower():match("%.wmo$") ~= nil
end

function transformTools.commit(pose)
    if not (selection and current) then return false end
    if transformTools.isBuilding() and math.abs(pose.scale - 1) > 1e-6 then
        say("A building cannot be resized.", true)
        return false
    end
    pose.id = selection.id
    transformTools.shown, transformTools.queued = pose, pose
    -- At once, whatever the server is doing.
    transformTools.preview(pose, true)
    return true
end

-- Send the waiting pose when the line to the server is free.
function transformTools.flush()
    local pose = transformTools.queued
    if not pose or pending or stroke or cancelledStroke then return end
    transformTools.queued = nil
    if not (selection and selection.id == pose.id and current) then
        transformTools.shown = nil
        return
    end
    if not xform(pose.x, pose.y, pose.z, pose.rx, pose.ry, pose.rz, pose.scale, current.rev) then
        transformTools.shown = nil
        if AZS_EditorClearMovePreview then AZS_EditorClearMovePreview() end
    end
end

function transformTools.nudge(dx, dy, dz)
    local p = transformTools.base()
    if not p then return end
    p.x, p.y, p.z = p.x + dx, p.y + dy, p.z + dz
    transformTools.commit(p)
end

-- The way the camera looks over the ground, snapped to the world's nearer axis so that a nudge
-- stays on the grid: as WoW's X and Y (X north, Y west). Without a camera, +Y.
function transformTools.heading()
    if not AZS_EditorCameraForward then return 0, 1 end
    local fx, fy = AZS_EditorCameraForward()
    if not (fx and fy) then return 0, 1 end
    if math.abs(fx) >= math.abs(fy) then return fx > 0 and 1 or -1, 0 end
    return 0, fy > 0 and 1 or -1
end

-- Move `ahead` yards away from the viewer and `right` yards to its right, the way the arrow keys
-- read: up is away, left is left, whichever way the camera is turned.
function transformTools.step(ahead, right)
    local hx, hy = transformTools.heading()
    -- The viewer's right hand is the heading turned a quarter turn clockwise seen from above.
    transformTools.nudge(hx * ahead + hy * right, hy * ahead - hx * right, 0)
end

-- A box dragged over bare ground came back with the placements inside it.
function transformTools.boxSelect(additive, picks)
    if not (current and current.groupEdit) then return end
    local group = additive and selectionGroup or {}
    local held = {}
    for _, item in ipairs(group) do held[item.id] = true end
    local left = 0
    for _, picked in ipairs(picks) do
        if not held[picked.id] then
            if #group >= maxGroup then
                left = left + 1
            else
                group[#group + 1] = picked
                held[picked.id] = true
            end
        end
    end
    if #group == 0 then
        setSelection(nil)
        say("Nothing in the box.")
        return
    end
    setSelection(group[#group], group)
    if left > 0 then
        say(string.format("The box held %d more than the %d objects the editor takes at once.", left, maxGroup), true)
    else
        say(string.format("%d objects selected.", #group))
    end
end

-- What Ctrl+C took: the selected objects as they stood, and the one the others are placed around.
function transformTools.copy()
    if #selectionGroup == 0 or not selection then
        say("Select objects to copy.", true)
        return
    end
    local items = {}
    for i, item in ipairs(selectionGroup) do
        items[i] = { id = i, x = item.x, y = item.y, z = item.z, rx = item.rx, ry = item.ry, rz = item.rz,
            scale = item.scale, doodadSet = item.doodadSet, nameSet = item.nameSet, model = item.model }
    end
    local anchor = items[#items]
    for i, item in ipairs(selectionGroup) do
        if item == selection then anchor = items[i] end
    end
    transformTools.clipboard = { items = items, anchor = anchor }
    say(string.format("Copied %d %s.", #items, #items == 1 and "object" or "objects"))
end

-- Ctrl+V: the copied objects where the cursor is, arranged as they were. The copies get numbers of
-- their own here: the server does not check a copy's source, only that no object is named twice.
function transformTools.paste()
    local board = transformTools.clipboard
    if not board then
        say("Nothing is copied. Select objects and press Ctrl+C.", true)
        return
    end
    local x, y, z = AZS_CursorWorld()
    if not x then
        say("Point at the ground to paste.", true)
        return
    end
    local a = board.anchor
    editGroupOf(board.items, a, "duplicate", x, y, z, a.rx, a.ry, a.rz, a.scale)
end

function transformTools.drop()
    if selection and AZS_EditorDrop then AZS_EditorDrop() end
end

function transformTools.reset(kind)
    local p = transformTools.base()
    if not p then return end
    if kind == "turn" then p.rx, p.ry, p.rz = 0, 0, 0 else p.scale = 1 end
    transformTools.commit(p)
end

function transformTools.orientation()
    if not AZS_EditorSpace then return end
    local now = AZS_EditorSpace(AZS_EditorSpace() == "local" and "global" or "local")
    transformTools.axes:SetText(now == "local" and "Axes: Own  O" or "Axes: World  O")
    say(now == "local" and "The gizmo's axes follow the object." or "The gizmo's axes follow the world.")
end

function transformTools.begin(kind)
    return function()
        if selection and AZS_EditorBegin then AZS_EditorBegin(kind) end
    end
end
transformTools.buttons.move = button(objects, "Move  G", 14, 218, 100, transformTools.begin("move"))
transformTools.buttons.turn = button(objects, "Turn  R", 120, 218, 100, transformTools.begin("turn"))
transformTools.buttons.size = button(objects, "Size  Shift+S", 226, 218, 100, transformTools.begin("size"))
transformTools.axes = button(objects, "Axes: World  O", 14, 294, 100, function() transformTools.orientation() end)
button(objects, "Reset turn", 120, 294, 100, function() transformTools.reset("turn") end)
button(objects, "Reset size", 226, 294, 100, function() transformTools.reset("size") end)
local function showObjectShortcuts(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Editor shortcuts")
    for _, line in ipairs({
        "G / R / Shift+S: move, turn or size with the mouse; click to confirm (S alone flies the camera back)",
        "X / Y / Z: hold to an axis (again: the object's own)   Shift: to a plane",
        "Type a number for an exact amount   Ctrl: snap   Shift: fine",
        "Esc or right-click: cancel   Drag the gizmo's arrows, squares and rings",
        "Arrows: move away, back and sideways as the camera looks   PgUp / PgDn: height",
        "Q / E: turn 15   [ / ]: size   End: to ground",
        "O: gizmo axes   F: focus   Del: delete   Tab: tools",
        "Ctrl+S: Save   Ctrl+Z / Y: Undo / Redo   Shift: fine adjustment",
    }) do
        GameTooltip:AddLine(line, 0.92, 0.90, 0.96, true)
    end
    if current and current.groupEdit then
        GameTooltip:AddLine("Drag over bare ground: box select (Shift adds)   Shift-click: Toggle selection", 0.92, 0.90, 0.96, true)
        GameTooltip:AddLine("Ctrl+C / Ctrl+V: copy and paste at the cursor   Ctrl+D: Duplicate   Shift+D: Duplicate and move", 0.92, 0.90, 0.96, true)
    end
    GameTooltip:Show()
end
local shortcutHelp = button(objects, "Shortcuts", 332, 218, 100, showObjectShortcuts)
shortcutHelp:HookScript("OnEnter", showObjectShortcuts)
shortcutHelp:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

function transformTools.hide()
    if AZS_EditorTargetClear then AZS_EditorTargetClear() end
end

function transformTools.hotkeys(actions)
    if not actions or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return end
    for _, actionName in ipairs(actions) do
        local fine = actionName:sub(1, 5) == "fine_"
        local name = fine and actionName:sub(6) or actionName
        local amount = fine and 0.1 or 1
        if name == "toggle_tools" then
            selectPage(activePage or objects, not drawerOpen)
            redraw()
        elseif name == "focus" then
            local s = selection
            if s and AZS_EditorFocus then AZS_EditorFocus(s.id, s.x, s.y, s.z) end
        elseif name == "orientation" then
            transformTools.orientation()
        elseif not stroke and not placements and not objectDrag then
            local s = selection
            if name == "save" then
                if not pending then send("save") end
            elseif name == "duplicate" and s and not pending then
                editGroup("duplicate", s.x + amount, s.y + amount, s.z, s.rx, s.ry, s.rz, s.scale)
            elseif name == "duplicate_grab" and s and not pending then
                -- The copy goes where the mouse is taking it from the moment it exists.
                if editGroup("duplicate", s.x + 1, s.y + 1, s.z, s.rx, s.ry, s.rz, s.scale) then
                    transformTools.grabNext = true
                end
            elseif name == "drop" then transformTools.drop()
            elseif name == "copy" then transformTools.copy()
            elseif name == "paste" and not pending then transformTools.paste()
            elseif name == "raise" then transformTools.nudge(0, 0, amount)
            elseif name == "lower" then transformTools.nudge(0, 0, -amount)
            elseif name == "nudge_left" then transformTools.step(0, -amount)
            elseif name == "nudge_right" then transformTools.step(0, amount)
            elseif name == "nudge_forward" then transformTools.step(amount, 0)
            elseif name == "nudge_back" then transformTools.step(-amount, 0) end
        end
    end
end

local markers = section("Gameplay", 205, "INV_Misc_Map_01")
revealRules = function()
    switching = false
    selectPage(markers, true)
end
label(markers, "Gameplay markers", 14, 184)
button(markers, "Set centre", 14, 204, 98, function() arm("centre", "Click the new arena centre.") end)
local radiusPopup = CreateFrame("Frame", nil, markers)
radiusPopup:SetSize(280, 105)
radiusPopup:SetFrameLevel(markers:GetFrameLevel() + 10)
radiusPopup:EnableMouse(true)
radiusPopup.editorY = 0
skin(radiusPopup)
radiusPopup:Hide()
local radiusButton = button(markers, "Arena radius", 118, 204, 98, function()
    if radiusPopup:IsShown() then radiusPopup:Hide()
    elseif current then radiusPopup:Show() end
end)
radiusPopup:SetPoint("TOPLEFT", radiusButton, "BOTTOMLEFT", -12, -4)
local radiusLabel = label(radiusPopup, "", 14, 14)
local arenaRadius = slider(radiusPopup, "AZSEditorArenaRadius", 14, 36, 250, 20, 400, 1, 100, function(value)
    radiusLabel:SetText(string.format("Arena radius   %.0f yd", value))
end)
radiusPopup:SetScript("OnShow", function()
    local value = current and current.radius or 100
    arenaRadius:SetValue(value)
    radiusLabel:SetText(string.format("Arena radius   %.0f yd", value))
end)
markers:SetScript("OnHide", function() radiusPopup:Hide() end)
button(radiusPopup, "Apply", 14, 62, 94, function()
    if send(string.format("radius %.0f", arenaRadius:GetValue())) then radiusPopup:Hide() end
end)
button(radiusPopup, "Pick in world", 117, 62, 147, function()
    radiusPopup:Hide()
    arm("radius", "Click a point on the arena boundary.")
end)
button(markers, "Set spawn", 222, 204, 98, function() arm("spawn", "Click the new spawn.") end)
button(markers, "Clear spawn", 326, 204, 104, function() send("spawn off") end)
local gameplay = label(markers, "", 14, 231)
button(markers, "Place arena here", 14, 254, 146, function()
    radiusPopup:Hide()
    if current then arm("place_arena", "Click the ground to set the arena centre and spawn.") end
end)
button(markers, "Check terrain", 166, 254, 122, function() send("check") end)
label(markers, "Enemies and elites", 14, 295, 16)
local encounterZones = AZS_GEN and AZS_GEN.zones or {}
local encounterIndex, bossIndex = 1, 0
local encounterName = label(markers, "", 54, 325)
encounterName:SetWidth(196)
local encounterBosses = label(markers, "", 14, 358)
encounterBosses:SetWidth(398)
local function encounterText(value)
    return (AZS_L and AZS_L[value]) or value
end
local function paintEncounters()
    local zone = encounterZones[encounterIndex]
    encounterName:SetText(zone and encounterText(zone.name) or "No campaign zones available")
    local bosses = {}
    local bossZone = encounterZones[bossIndex] or zone
    for _, boss in ipairs(bossZone and bossZone.bosses or {}) do
        bosses[#bosses + 1] = string.format("%s (%dm)", encounterText(boss.name), boss.minute)
    end
    encounterBosses:SetText(table.concat(bosses, "  ·  "))
end
local function stepEncounters(step)
    if #encounterZones == 0 then return end
    encounterIndex = (encounterIndex - 1 + step) % #encounterZones + 1
    paintEncounters()
end
button(markers, "<", 14, 320, 32, function() stepEncounters(-1) end)
button(markers, ">", 258, 320, 32, function() stepEncounters(1) end)
button(markers, "Apply", 302, 320, 90, function()
    local zone = encounterZones[encounterIndex]
    if zone then send("encounters " .. zone.key) end
end)
paintEncounters()

local function objectiveLabel(value)
    if value == "waves" then return "Clear all authored waves" end
    local seconds = (value or ""):match("^survive:(%d+)$")
    if seconds then return "Survive " .. seconds .. " seconds" end
    return "Defeat the final boss"
end

local paintRules
do
    local rules = CreateFrame("Frame", nil, markers)
    rules:SetPoint("TOPLEFT", markers, "TOPLEFT", 0, -201)
    rules:SetSize(448, 397)
    rules.editorY = 0
    rules:Hide()
    label(rules, "Run rules", 14, 0, 16):SetTextColor(unpack(gold))
    -- A hub map is walked, not run: its practice run and its Community Maps play spawn no
    -- enemies (the server's `hub on|off`, saved with the map).
    local hubMap
    local hubButton = button(rules, "Hub map · off", 250, -4, 180, function()
        if hubMap ~= nil then send(hubMap and "hub off" or "hub on") end
    end)
    hubButton:HookScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Hub map")
            GameTooltip:AddLine("On: this map is a place to hang out. Its test run and its Community Maps play spawn no enemies, have no end and earn nothing. The rules below wait until it is off.", 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    hubButton:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local function paintHub(reply)
        hubMap = reply.hub == "1"
        hubButton.selected = hubMap
        hubButton:SetText(hubMap and "Hub map · on, no enemies" or "Hub map · off")
        hubButton.Paint()
    end
    local modes = {
        {"test", "Practice", "Standard rules for a private test run."},
        {"standard", "Campaign", "Standard campaign waves and boss progression."},
        {"swarm", "Swarm", "More enemies with less health. Faster levelling."},
        {"warband", "Warband", "Campaign rules with warband scaling."},
        {"timed_bosses", "Timed Bosses", "Bosses appear at the minutes shown above."},
        {"scripted_encounters", "Scripted Encounters", "Only authored waves. Set them in the Scenario drawer."},
    }
    local modeIndex = 1
    local modeName = label(rules, modes[1][2], 54, 32)
    local modeHint = label(rules, "", 14, 60)
    modeHint:SetWidth(416)
    modeHint:SetTextColor(0.76, 0.73, 0.80)
    local function stepMode(delta)
        modeIndex = (modeIndex - 1 + delta) % #modes + 1
        modeName:SetText(modes[modeIndex][2])
        modeHint:SetText(modes[modeIndex][3])
        if refreshRules then refreshRules() end
    end
    button(rules, "<", 14, 28, 32, function() if pending ~= "rules" then stepMode(-1) end end)
    button(rules, ">", 198, 28, 32, function() if pending ~= "rules" then stepMode(1) end end)
    local controls = {}
    for i, spec in ipairs({
        {"Game speed", "speed", 0.5, 2.0},
        {"Spawn rate", "spawn_rate", 0.25, 4.0},
        {"Enemy health", "enemy_health", 0.25, 4.0},
        {"Enemy damage", "enemy_damage", 0.25, 4.0},
    }) do
        local x, y = 14 + (i - 1) % 2 * 211, 84 + math.floor((i - 1) / 2) * 43
        local caption = label(rules, spec[1], x, y)
        local function show(value)
            caption:SetText(string.format("%s   %.2f×", spec[1], value))
            if refreshRules then refreshRules() end
        end
        controls[i] = { spec[2], slider(rules, "AZSEditorRule" .. i, x, y + 17, 192, spec[3], spec[4], 0.05, 1, show), show }
        show(1)
    end
    label(rules, "Boss source", 14, 171)
    local bossName = label(rules, "", 54, 196)
    bossName:SetWidth(194)
    local function showBoss()
        local zone = encounterZones[bossIndex]
        bossName:SetText(zone and encounterText(zone.name) or "Same as enemies")
        paintEncounters()
        if refreshRules then refreshRules() end
    end
    local function stepBoss(delta)
        bossIndex = (bossIndex + delta) % (#encounterZones + 1)
        showBoss()
    end
    button(rules, "<", 14, 192, 32, function() if pending ~= "rules" then stepBoss(-1) end end)
    button(rules, ">", 250, 192, 32, function() if pending ~= "rules" then stepBoss(1) end end)
    local function command()
        local zone = encounterZones[bossIndex]
        return string.format("rules %s %.2f %.2f %.2f %.2f %s", modes[modeIndex][1],
            controls[1][2]:GetValue(), controls[2][2]:GetValue(), controls[3][2]:GetValue(),
            controls[4][2]:GetValue(), zone and zone.key or "-")
    end
    local applied, appliedCommand
    local function loadRules(reply)
        modeIndex = 1
        for i, mode in ipairs(modes) do if mode[1] == reply.mode then modeIndex = i; break end end
        stepMode(0)
        bossIndex = 0
        for i, zone in ipairs(encounterZones) do if zone.key == reply.boss_like then bossIndex = i; break end end
        showBoss()
        for _, control in ipairs(controls) do
            control[2]:SetValue(tonumber(reply[control[1]]) or 1)
            control[3](control[2]:GetValue())
        end
    end
    local state = label(rules, "", 14, 232)
    state:SetWidth(177)
    local revert = button(rules, "Revert", 207, 226, 84, function()
        if applied and pending ~= "rules" then loadRules(applied); refreshRules() end
    end)
    local apply = button(rules, "Apply rules", 297, 226, 133, function()
        if rulesDirty() and send(command()) then refreshRules() end
    end)
    rulesDirty = function() return appliedCommand ~= nil and command() ~= appliedCommand end
    refreshRules = function()
        local applying, dirty = pending == "rules", rulesDirty()
        state:SetText(applying and "Applying…" or dirty and "Unapplied changes" or "Rules applied")
        state:SetTextColor(dirty and gold[1] or 0.76, dirty and gold[2] or 0.73, dirty and gold[3] or 0.80)
        if dirty and not applying then
            apply:Enable()
            revert:Enable()
        else
            apply:Disable()
            revert:Disable()
        end
        for _, control in ipairs(controls) do control[2]:EnableMouse(not applying) end
    end
    local signature
    local objectiveIndex, objectiveValue = 1, nil
    local objective = label(rules, "", 54, 294)
    objective:SetWidth(163)
    local duration = box(rules, "120", 259, 290, 53)
    label(rules, "Win condition", 14, 264, 16):SetTextColor(unpack(gold))
    local objectives = {"Defeat the final boss", "Clear all waves", "Survive (seconds)"}
    local function refreshObjective()
        objective:SetText(objectives[objectiveIndex])
        if objectiveIndex == 3 then duration:Show() else duration:Hide() end
    end
    local function stepObjective(delta)
        objectiveIndex = (objectiveIndex - 1 + delta) % #objectives + 1
        refreshObjective()
    end
    button(rules, "<", 14, 290, 32, function() stepObjective(-1) end)
    button(rules, ">", 220, 290, 32, function() stepObjective(1) end)
    button(rules, "Apply goal", 318, 290, 112, function()
        if objectiveIndex == 1 then send("objective boss")
        elseif objectiveIndex == 2 then send("objective waves")
        else
            local seconds = tonumber(duration:GetText())
            if not seconds or seconds % 1 ~= 0 or seconds < 1 or seconds > 3600 then
                say("Enter a survival time from 1 to 3600 seconds.", true)
                return
            end
            send(string.format("objective survive:%d", seconds))
        end
    end)
    label(rules, "Scenario presets", 14, 331, 16):SetTextColor(unpack(gold))
    button(rules, "Wave Defense", 14, 357, 132, function() send("preset wave_defense") end)
    button(rules, "Boss Gauntlet", 154, 357, 132, function() send("preset boss_gauntlet") end)
    button(rules, "Timed Survival", 294, 357, 136, function()
        local seconds = tonumber(duration:GetText())
        if not seconds or seconds % 1 ~= 0 or seconds < 1 or seconds > 3600 then
            say("Enter a survival time from 1 to 3600 seconds.", true)
            return
        end
        send(string.format("preset timed_survival %d", seconds))
    end)
    paintRules = function(reply)
        if not reply or not reply.mode then
            rules:Hide()
            signature, applied, appliedCommand = nil, nil, nil
            objectiveValue = nil
            return
        end
        if objectiveValue ~= reply.objective then
            objectiveValue = reply.objective
            local seconds = (objectiveValue or ""):match("^survive:(%d+)$")
            objectiveIndex = seconds and 3 or objectiveValue == "waves" and 2 or 1
            duration:SetText(seconds or "120")
            refreshObjective()
        end
        rules:Show()
        paintHub(reply)
        local nextSignature = table.concat({reply.key, reply.mode, reply.speed, reply.spawn_rate,
            reply.enemy_health, reply.enemy_damage, reply.boss_like}, ";")
        if signature ~= nextSignature then
            signature, applied = nextSignature, reply
            loadRules(reply)
            appliedCommand = command()
        end
        refreshRules()
    end
end

local scenario, paintScenario, loadScenarioCatalog, placeWave, scenarioPoint
do
    scenario = section("Scenario", 0, "INV_Misc_Book_11")
    local encountersPage = CreateFrame("Frame", nil, scenario)
    encountersPage:SetAllPoints(scenario)
    encountersPage.editorY = scenario.editorY
    local markersPage = CreateFrame("Frame", nil, scenario)
    markersPage:SetAllPoints(scenario)
    markersPage.editorY = scenario.editorY
    markersPage:Hide()
    local source, creature, page, selected = 1, 1, 1, nil
    local bossMode, markersMode, afterClear = false, false, false
    local catalogs, timeline = {}, {}
    local spawnMarkers, markerChoice, selectedMarker, markerPage = {}, nil, nil, 1
    local markerRows = {}
    local markerName, markerPageText, spawnChoice, trigger
    local roster, rosterText, queueCreature, clearRoster = {}
    local rows, pageSize = {}, 5
    local sourceText = label(encountersPage, "", 54, 40)
    sourceText:SetWidth(300)
    local creatureText = label(encountersPage, "", 54, 76)
    creatureText:SetWidth(300)
    local timeCaption = label(encountersPage, "Time (seconds)", 14, 112)
    local time = box(encountersPage, "30", 14, 132, 94)
    local countCaption = label(encountersPage, "Count", 119, 112)
    local count = box(encountersPage, "5", 119, 132, 64)
    local pageText = label(encountersPage, "", 61, 345)
    local function pool()
        local zone = encounterZones[source]
        local catalog = zone and catalogs[zone.key]
        return catalog and catalog[bossMode and "bosses" or "enemies"] or {}
    end
    local function displayName(zone, entry, kind)
        local catalog = catalogs[zone]
        for _, option in ipairs(catalog and catalog[kind] or {}) do
            if option.entry == entry then return encounterText(option.name) end
        end
        return string.format("%s · #%d", zone, entry)
    end
    local function findMarker(key)
        for i, marker in ipairs(spawnMarkers) do
            if marker.key == key then return marker, i end
        end
    end
    local function refreshMarkers()
        local pages = math.max(1, math.ceil(#spawnMarkers / pageSize))
        markerPage = math.max(1, math.min(pages, markerPage))
        markerPageText:SetText(string.format("%d / %d", markerPage, pages))
        for i, row in ipairs(markerRows) do
            local marker = spawnMarkers[(markerPage - 1) * pageSize + i]
            if marker then
                row.selected = marker.key == selectedMarker
                row:SetText(string.format("%s   (%.1f, %.1f)", marker.key, marker.x, marker.y))
                row:Show()
                row.Paint()
            else
                row:Hide()
            end
        end
    end
    local function refresh()
        local zone, options = encounterZones[source], pool()
        local chosen = options[creature]
        local total = 0
        for _, member in ipairs(roster) do total = total + member.count end
        rosterText:SetText(#roster > 0 and string.format("%d entries · %d enemies", #roster, total) or "Optional mixed wave")
        spawnChoice:SetText(markerChoice or (bossMode and "Near hero" or "Pick ground"))
        trigger:SetText(afterClear and "After previous waves clear" or "At scheduled time")
        sourceText:SetText(zone and encounterText(zone.name) or "No source zones")
        creatureText:SetText(chosen and encounterText(chosen.name)
            or zone and catalogs[zone.key] and "No encounters in this zone" or "Loading encounters…")
        local pages = math.max(1, math.ceil(#timeline / pageSize))
        page = math.max(1, math.min(pages, page))
        pageText:SetText(string.format("%d / %d", page, pages))
        for i, row in ipairs(rows) do
            local index = (page - 1) * pageSize + i
            local item = timeline[index]
            row.selected = index == selected
            if item then
                local name = displayName(item.zone, item.entry, bossMode and "bosses" or "enemies")
                local text = bossMode and string.format("%dm   %s", item.time, name)
                    or string.format("%ds%s   %d× %s", item.time, item.after and "+" or "", item.count,
                        item.extra and item.extra > 0 and (item.extra + 1) .. " entries" or name)
                row:SetText(item.marker and (text .. "   @ " .. item.marker) or text)
                row:Show()
            else
                row:Hide()
            end
            row.Paint()
        end
    end
    scenarioPoint = function()
        local item = not markersMode and selected and timeline[selected]
        if markersMode then item = findMarker(selectedMarker) end
        if item then return item.x, item.y end
    end
    loadScenarioCatalog = function()
        if markersMode then return end
        local zone = encounterZones[source]
        if zone and not catalogs[zone.key] and not pending then send("encounter_catalog " .. zone.key) end
    end
    local function stepSource(delta)
        if #encounterZones == 0 then return end
        source = (source - 1 + delta) % #encounterZones + 1
        creature = 1
        refresh()
        loadScenarioCatalog()
    end
    local function stepCreature(delta)
        local options = pool()
        if #options > 0 then creature = (creature - 1 + delta) % #options + 1 end
        refresh()
    end
    local add
    local currentReply
    local function readOptions(text)
        local entries = {}
        for entry, name in (text or ""):gmatch("(%d+):([^,]+)") do
            entries[#entries + 1] = {entry = tonumber(entry), name = name}
        end
        return entries
    end
    paintScenario = function(reply, verb)
        if reply then
            local mapChanged = not currentReply or currentReply.key ~= reply.key
            local changed = mapChanged or currentReply.waves ~= reply.waves or currentReply.bosses ~= reply.bosses
                or currentReply.markers ~= reply.markers
            if reply.catalog then
                catalogs[reply.catalog] = {
                    enemies = readOptions(reply.catalog_enemies),
                    bosses = readOptions(reply.catalog_bosses),
                }
            end
            if changed then selected = nil end
            if mapChanged or verb == "wave_add" then roster = {} end
            if mapChanged then
                selectedMarker, markerChoice, markerPage = nil, nil, 1
                markerName:SetText("")
            end
            currentReply = reply
            if not changed and not reply.catalog then return end
        end
        spawnMarkers = {}
        timeline = {}
        if currentReply then
            for key, x, y in (currentReply.markers or ""):gmatch("([%w_]+):([^:,]+):([^:,]+)") do
                spawnMarkers[#spawnMarkers + 1] = {key = key, x = tonumber(x), y = tonumber(y)}
            end
            if not findMarker(selectedMarker) then selectedMarker = nil end
            if not findMarker(markerChoice) then markerChoice = nil end
            for record in (currentReply[bossMode and "bosses" or "waves"] or ""):gmatch("[^,]+") do
                local when, zone, entry, amount, x, y, key, after, extra
                if bossMode then
                    when, zone, entry, key = record:match("^(%d+):([%w_]+):(%d+):([^:]+)$")
                    local marker = findMarker(key)
                    if marker then x, y = marker.x, marker.y end
                else
                    when, zone, entry, amount, x, y, key, after, extra =
                        record:match("^(%d+):([%w_]+):(%d+):(%d+):([^:]+):([^:]+):([^:]+):([01]):(%d+)$")
                end
                if when then timeline[#timeline + 1] = {
                    time = tonumber(when), zone = zone, entry = tonumber(entry), count = tonumber(amount),
                    x = tonumber(x), y = tonumber(y), marker = key ~= "-" and key or nil, after = after == "1",
                    extra = tonumber(extra),
                } end
            end
        end
        refresh()
        refreshMarkers()
    end
    local function setBossMode(on)
        markersMode = false
        markersPage:Hide()
        encountersPage:Show()
        if bossMode == on then return end
        bossMode, creature, page, selected = on, 1, 1, nil
        timeCaption:SetText(on and "Time (minutes)" or "Time (seconds)")
        time:SetText(on and "3" or "30")
        if on then
            count:Hide(); countCaption:Hide(); trigger:Hide()
            rosterText:Hide(); queueCreature:Hide(); clearRoster:Hide()
        else
            count:Show(); countCaption:Show(); trigger:Show()
            rosterText:Show(); queueCreature:Show(); clearRoster:Show()
        end
        add:SetText(on and "Add boss" or "Add wave")
        paintScenario()
    end
    button(scenario, "Enemy waves", 14, 3, 136, function() setBossMode(false) end)
    button(scenario, "Boss schedule", 156, 3, 136, function() setBossMode(true) end)
    button(scenario, "Spawn markers", 298, 3, 130, function()
        markersMode = true
        encountersPage:Hide()
        markersPage:Show()
        refreshMarkers()
    end)
    button(encountersPage, "<", 14, 35, 32, function() stepSource(-1) end)
    button(encountersPage, ">", 396, 35, 32, function() stepSource(1) end)
    button(encountersPage, "<", 14, 71, 32, function() stepCreature(-1) end)
    button(encountersPage, ">", 396, 71, 32, function() stepCreature(1) end)
    trigger = button(encountersPage, "At scheduled time", 14, 163, 210, function()
        afterClear = not afterClear
        refresh()
    end)
    label(encountersPage, "Spawn", 247, 169)
    spawnChoice = button(encountersPage, "Pick ground", 292, 163, 136, function()
        local _, index = findMarker(markerChoice)
        local marker = spawnMarkers[(index or 0) + 1]
        markerChoice = marker and marker.key
        refresh()
    end)
    add = button(encountersPage, "Add wave", 246, 129, 182, function()
        local zone, option = encounterZones[source], pool()[creature]
        local when, amount = tonumber(time:GetText()), tonumber(count:GetText())
        if (bossMode or #roster == 0) and (not zone or not option) then say("Choose an encounter first.", true); return end
        if not when or when % 1 ~= 0 or when < 1 or when > (bossMode and 60 or 3600) then
            say(bossMode and "Enter a minute from 1 to 60." or "Enter a time from 1 to 3600 seconds.", true)
            return
        end
        if bossMode then
            local spawn = markerChoice and (" " .. markerChoice) or ""
            send(string.format("boss_add %d %s %d%s", when, zone.key, option.entry, spawn))
        elseif #roster == 0 and (not amount or amount % 1 ~= 0 or amount < 1 or amount > 24) then
            say("Enter an enemy count from 1 to 24.", true)
        else
            local first = roster[1] or {zone = zone.key, entry = option.entry, count = amount}
            local command = string.format("wave_add %d %s %d %d", when, first.zone, first.entry, first.count)
            local triggerArg = afterClear and " after" or ""
            if #roster > 1 then
                local args = {}
                for i = 2, #roster do
                    local member = roster[i]
                    args[#args + 1] = string.format("%s %d %d", member.zone, member.entry, member.count)
                end
                triggerArg = triggerArg .. " with " .. table.concat(args, " ")
            end
            if markerChoice then
                send(command .. " marker " .. markerChoice .. triggerArg)
            else
                placeWave = function(x, y)
                    send(command .. string.format(" %.6f %.6f", x, y) .. triggerArg)
                end
                arm("wave_spawn", "Click open ground inside the arena to place the wave.")
            end
        end
    end)
    for i = 1, pageSize do
        local rowIndex = i
        rows[i] = button(encountersPage, "", 14, 195 + (i - 1) * 28, 414, function()
            selected = (page - 1) * pageSize + rowIndex
            refresh()
        end)
    end
    button(encountersPage, "<", 14, 339, 32, function() page = page - 1; refresh() end)
    button(encountersPage, ">", 122, 339, 32, function() page = page + 1; refresh() end)
    button(encountersPage, "Remove selected", 246, 339, 182, function()
        if selected and timeline[selected] then
            send(string.format("%s_remove %d", bossMode and "boss" or "wave", selected - 1))
        end
    end)
    rosterText = label(encountersPage, "", 14, 381)
    rosterText:SetWidth(185)
    queueCreature = button(encountersPage, "Queue creature", 209, 375, 126, function()
        local zone, option = encounterZones[source], pool()[creature]
        local amount = tonumber(count:GetText())
        if not zone or not option or not amount or amount % 1 ~= 0 or amount < 1 then
            say("Choose a creature and enter a positive count.", true)
            return
        end
        local total = amount
        for _, member in ipairs(roster) do total = total + member.count end
        if #roster >= 6 or total > 24 then
            say("A mixed wave can contain up to six entries and 24 enemies.", true)
            return
        end
        roster[#roster + 1] = {zone = zone.key, entry = option.entry, count = amount}
        refresh()
    end)
    clearRoster = button(encountersPage, "Clear", 343, 375, 85, function()
        roster = {}
        refresh()
    end)
    label(markersPage, "Marker name", 14, 43)
    markerName = box(markersPage, "", 14, 63, 182)
    markerName:SetMaxLetters(32)
    button(markersPage, "Place or move marker", 246, 62, 182, function()
        local key = markerName:GetText()
        if #key == 0 or not key:match("^[a-z0-9_]+$") then
            say("Use lowercase letters, numbers, or underscores for the marker name.", true)
            return
        end
        placeWave = function(x, y)
            if send(string.format("marker_set %s %.6f %.6f", key, x, y)) then selectedMarker = key end
        end
        arm("wave_spawn", "Click open ground inside the arena to place " .. key .. ".")
    end)
    for i = 1, pageSize do
        local rowIndex = i
        markerRows[i] = button(markersPage, "", 14, 106 + (i - 1) * 28, 414, function()
            local marker = spawnMarkers[(markerPage - 1) * pageSize + rowIndex]
            if marker then
                selectedMarker = marker.key
                markerName:SetText(marker.key)
                refreshMarkers()
            end
        end)
    end
    markerPageText = label(markersPage, "", 61, 257)
    button(markersPage, "<", 14, 251, 32, function() markerPage = markerPage - 1; refreshMarkers() end)
    button(markersPage, ">", 122, 251, 32, function() markerPage = markerPage + 1; refreshMarkers() end)
    button(markersPage, "Remove selected", 246, 251, 182, function()
        if selectedMarker then send("marker_remove " .. selectedMarker) end
    end)
    button(markersPage, "Test from marker", 246, 283, 182, function()
        if not selectedMarker then
            say("Select a spawn marker first.", true)
            return
        end
        if rulesDirty and rulesDirty() then
            revealRules()
            say("Apply or revert the edited rules before starting a test run.", true)
            return
        end
        send("test_at " .. selectedMarker)
    end)
    paintScenario()
end

-- The Models page opens the model library (ModelLibrary.lua), a window of its own; the page itself
-- holds nothing. The library reaches the editor through AZS.EditorApi.
local models = section("Models", 280, "INV_Misc_Bag_10")
models:SetHeight(1)
AZS.EditorApi = {
    getModel = function() return selectedModel end,
    setModel = function(path)
        selectedModel = path
        surface.shape.paintModelName()
    end,
    -- Arms the place tool with `path` and closes the drawer, which closes the library.
    place = function(path)
        if not path then
            say("Choose a model from the library first.", true)
            return
        end
        selectedModel = path
        surface.shape.paintModelName()
        arm("place", "Click or drag on open ground to place the selected model. Esc cancels.")
        selectPage(activePage, false)
    end,
    -- The library went away by itself (Esc, its close button): the drawer follows.
    libraryClosed = function()
        if activePage == models and drawerOpen then selectPage(models, false) end
    end,
}

local terrain = section("Terrain", 490, "Spell_Nature_StoneskinTotem")
terrain:SetHeight(AZS_EditorSurfaceStroke and 344 or 278)
label(terrain, "Terrain brush", 14, 469):SetTextColor(unpack(gold))
local function brushNumbers()
    local radius, strength = brushRadius:GetValue(), brushStrength:GetValue()
    if not (radius and strength and radius > 0 and strength > 0
        and radius < math.huge and strength < math.huge) then
        say("Enter a positive brush radius and strength in yards.", true)
        return
    end
    return radius, strength
end
local function chooseBrush(mode)
    if not brushNumbers() then return end
    brushMode = mode
    if mode == "clone" and not surface.shape.cloneSource then
        surface.shape.pickCloneSource()
        return
    end
    arm("brush", mode == "clone" and "Hold left click to stamp the ground around the source. Esc cancels."
        or "Hold left click to paint. Undo reverses applied steps.")
end
for i, mode in ipairs({"raise", "lower", "smooth", "flatten", "clone"}) do
    local name = mode
    button(terrain, name:sub(1, 1):upper() .. name:sub(2), 14 + (i - 1) * 84, 500, 80, function()
        chooseBrush(name)
    end)
end
label(terrain, "Terrain holes", 14, 540):SetTextColor(unpack(gold))
button(terrain, "Cut ground", 14, 567, 130, function()
    arm("hole_open", AZS_EditorSurfaceStroke and "Drag to cut openings in the ground. Esc cancels."
        or "Click the ground to cut a hole. Esc cancels.")
end)
button(terrain, "Fill ground", 151, 567, 130, function()
    arm("hole_fill", AZS_EditorSurfaceStroke and "Drag over openings to restore the ground. Esc cancels."
        or "Click a hole to restore the ground. Esc cancels.")
end)
label(terrain, "Terrain textures", 14, 606):SetTextColor(unpack(gold))
function surface.selectTexture(texture)
    surface.texture = texture
    for _, control in pairs(surface.buttons) do
        control.selected = false
        control.Paint()
    end
    arm("paint", "Drag to paint this texture. Chunks need a free layer if the texture is new.")
end
if AZS_EditorRequestTerrainTextures and AZS_EditorTerrainTextures then
    -- The texture library (TextureLibrary.lua) is a window of its own. This stands where the old
    -- frame stood, for the places that ask whether it is up and hide it.
    surface.catalogue = {
        Show = function() if AZS.TextureLibrary then AZS.TextureLibrary.SetShown(true) end end,
        Hide = function() if AZS.TextureLibrary then AZS.TextureLibrary.SetShown(false) end end,
        IsShown = function() return AZS.TextureLibrary and AZS.TextureLibrary.IsShown() end,
    }
    AZS.EditorApi.paintTexture = function(path)
        surface.catalogue:Hide()
        surface.selectTexture(path)
    end
    terrain:HookScript("OnHide", function() surface.catalogue:Hide() end)
    button(terrain, "Browse textures", 169, 600, 130, function()
        cancel()
        surface.catalogue:Show()
    end)
end
if AZS_EditorSetTexturePick and AZS_EditorPickedTexture then
    button(terrain, "Pick texture", 304, 600, 126, function()
        arm("texture_pick", "Click the terrain to sample its strongest texture. Esc cancels.")
    end)
end
for layer = 0, 3 do
    surface.buttons[layer] = button(terrain, layer == 0 and "Erase" or "Layer " .. layer,
        14 + layer * 105, 633, 100, function()
            surface.layer = layer
            surface.texture = nil
            for index, control in pairs(surface.buttons) do
                control.selected = index == layer
                control.Paint()
            end
            arm("paint", "Drag over the ground to paint this texture layer. Release to apply. Esc cancels.")
        end)
end
if AZS_EditorSurfaceStroke and AZS_EditorSetTexturePick and AZS_EditorPickedTexture then
    button(terrain, "Replace texture", 14, 665, 135, function()
        if not surface.texture then
            say("Choose the replacement texture in the catalogue or with the pipette first.", true)
            return
        end
        arm("texture_replace_pick", "Click the old texture you want to replace.")
    end)
end
label(terrain, "Water", 14, 705):SetTextColor(unpack(gold))
if AZS_EditorSetLiquidPick and AZS_EditorPickedLiquidHeight then
    button(terrain, "Sample surface", 288, 699, 130, function()
        arm("liquid_pick", "Click a visible liquid surface to match its height. Esc cancels.")
    end)
end
function surface.armWater()
    local apply = AZS_EditorSurfaceStroke and "Drag to lay water" or "Click to lay water"
    local level = surface.waterAnchor and " at the locked height." or " at the first clicked level."
    arm("water_fill", apply .. level .. " Esc cancels.")
end
function surface.setWaterHeight(height)
    if not height or not (height >= -4096 and height <= 4096) then
        say("Enter a water height between -4096 and 4096.", true)
        return
    end
    surface.waterAnchor = height
    surface.level:SetValue(0)
    surface.armWater()
end
label(terrain, "Height Z", 94, 705)
surface.heightInput = box(terrain, "", 166, 700, 107)
surface.heightInput:SetScript("OnEnterPressed", function(self)
    local value = tonumber(self:GetText())
    self:ClearFocus()
    surface.setWaterHeight(value)
end)
terrain:HookScript("OnHide", function() surface.heightInput:ClearFocus() end)
button(terrain, "Set water level", 14, 732, 130, surface.armWater)
surface.lockWater = button(terrain, "Lock height", 288, 732, 130, function()
    if surface.waterAnchor then
        surface.waterAnchor = nil
        surface.armWater()
    else
        arm("water_anchor", "Click the ground to lock the base height for all water strokes.")
    end
end)
button(terrain, "Erase water", 151, 732, 130, function()
    arm("water_dry", AZS_EditorSurfaceStroke and "Drag over water to erase it. Esc cancels."
        or "Click to clear water inside the brush. Esc cancels.")
end)
if AZS_EditorSurfaceStroke then
    label(terrain, "Walls and tint", 14, 771):SetTextColor(unpack(gold))
    button(terrain, "Wall off", 14, 798, 130, function()
        arm("block", "Drag over the ground to wall it off: whole chunks nobody can walk into. Esc cancels.")
    end)
    button(terrain, "Open walls", 151, 798, 130, function()
        arm("unblock", "Drag over walled ground to open it again. Esc cancels.")
    end)
    button(terrain, "Tint ground", 288, 798, 130, function()
        arm("tint", "Drag to tint the ground's colour. Neutral wipes a tint. Esc cancels.")
    end)
end
local function choosePlace()
    local closing = activePage == models and drawerOpen
    selectPage(models, not closing)
    if selectedModel then
        arm("place", "Click or drag on the ground to place copies. Esc cancels.")
    elseif not closing then
        say("Choose a model from the library.")
    end
end
local function chooseTerrain(mode)
    selectPage(terrain)
    chooseBrush(mode)
end
local slots = {
    {"Select", "INV_Misc_Spyglass_02", function() selectPage(objects); cancel() end},
    {"Grab", "Ability_Rogue_Feint", function() selectPage(objects); grab() end},
    {"Models", "INV_Misc_Bag_10", choosePlace},
    {"Raise", "Spell_Nature_StoneskinTotem", function() chooseTerrain("raise") end},
    {"Lower", "Spell_Nature_Earthquake", function() chooseTerrain("lower") end},
    {"Smooth", "Spell_Nature_Purge", function() chooseTerrain("smooth") end},
    {"Flatten", "INV_Misc_StoneTablet_05", function() chooseTerrain("flatten") end},
}
surface.shape.slotButtons = {}
for i, slot in ipairs(slots) do
    local tile = CreateFrame("Button", nil, palette)
    tile:SetSize(49, 49)
    tile:SetPoint("TOPLEFT", palette, "TOPLEFT", 18 + (i - 1) * 58, -13)
    tile:SetScript("OnClick", slot[3])
    local art = tile:CreateTexture(nil, "ARTWORK")
    -- UI-Quickslot2 has transparent padding around its metal ring.
    art:SetPoint("CENTER", tile, "CENTER")
    art:SetSize(25, 25)
    art:SetTexture("Interface\\Icons\\" .. slot[2])
    art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = tile:CreateTexture(nil, "OVERLAY")
    ring:SetPoint("CENTER", tile, "CENTER")
    ring:SetSize(55, 55)
    ring:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    local key = label(tile, tostring(i), 0, 0)
    key:ClearAllPoints()
    key:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -10, 10)
    tile.tip = slot[1] .. " (" .. i .. ")"
    -- The ring is gold while the tile is hovered or holds the tool in hand.
    function tile.Paint()
        if tile.selected or tile.hover then ring:SetVertexColor(1, 0.85, 0.55) else ring:SetVertexColor(1, 1, 1) end
    end
    tile:HookScript("OnEnter", function(self)
        self.hover = true
        self.Paint()
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip)
            GameTooltip:Show()
        end
    end)
    tile:HookScript("OnLeave", function(self)
        self.hover = false
        self.Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    surface.shape.slotButtons[i] = tile
end
-- The tool in hand has its tile lit: the Select tile while nothing is armed.
function surface.shape.paintSlots()
    local tiles = surface.shape.slotButtons
    if not tiles then return end
    local libraryShown = AZS.ModelLibrary and AZS.ModelLibrary.IsShown()
    local lit = { not action and not libraryShown, action == "grab", action == "place" or libraryShown }
    for i, mode in ipairs({ "raise", "lower", "smooth", "flatten" }) do
        lit[3 + i] = action == "brush" and brushMode == mode
    end
    for i, tile in ipairs(tiles) do
        tile.selected = lit[i] and true or false
        tile.Paint()
    end
end
surface.shape.modelName = label(palette, "", 18, 68)
surface.shape.modelName:SetWidth(370)
surface.shape.modelName:SetTextColor(unpack(mutedText))
function surface.shape.paintModelName()
    local name = selectedModel and (selectedModel:match("([^\\/]+)$") or selectedModel)
    surface.shape.modelName:SetText(name and ("Model · " .. name) or "")
end

selectPage(objects)

local test = CreateFrame("Frame", nil, panel)
test:SetAllPoints(panel)
test.editorY = -20
local testGoal = label(test, "", 14, 48)
button(test, "Back to the editor", 14, 79, 160, function() send("edit") end)
button(test, "Close editor", 180, 79, 110, function() requestMapChange("close") end)
button(test, "Restart same seed", 296, 79, 136, function() send("test_restart") end)

-- `marker`: a pointer or a selection ring, whose radius is what it measures 8 yards from the camera
-- and which keeps its size on the screen when the camera zooms; any other ring keeps its radius in
-- the world (a brush, the arena).
local function ring(id, x, y, radius, r, g, b, marker)
    if x and y and radius and radius > 0 then AZS_EditorRing(id, x, y, radius, r, g, b, 0.88, marker and true or false)
    else AZS_EditorRingClear(id) end
end

local function clearMoveRings()
    AZS_EditorRingClear("move-preview")
    for i = 1, maxGroup do AZS_EditorRingClear("move-preview-" .. i) end
end

-- What the native side knows of the selection, every frame: where the gizmo stands and what G, R
-- and S start from. A pose sent and not yet answered is the pose shown, not the server's old one.
function transformTools.poll()
    if not AZS_EditorTransformTool then return end
    local s = selection
    if s and not action and not objectDrag and not stroke and not placements then
        local p = transformTools.base()
        AZS_EditorTarget(s.id, p.x, p.y, p.z, p.rx, p.ry, p.rz, p.scale, not transformTools.isBuilding())
    else
        AZS_EditorTargetClear()
    end
    if transformTools.start then
        local kind = transformTools.start
        transformTools.start = nil
        AZS_EditorBegin(kind)
    end
    -- A session that runs: its words under the tools, its pose in the fields.
    local label, x, y, z, rx, ry, rz, size = AZS_EditorSession()
    if label then
        transformTools.live = true
        if label ~= transformTools.label then
            transformTools.label = label
            say(label)
        end
        local now = GetTime()
        if now >= (transformTools.fieldsAt or 0) then
            transformTools.fieldsAt = now + 0.1
            for field, value in pairs({ x = x, y = y, z = z, rx = rx, ry = ry, rz = rz, scale = size }) do
                if fields[field] then fields[field]:SetText(string.format("%.9g", value)) end
            end
        end
        if #selectionGroup > 1 then
            local dx, dy = x - selection.x, y - selection.y
            for i, item in ipairs(selectionGroup) do
                ring("move-preview-" .. i, item.x + dx, item.y + dy, 1.6, 0.35, 0.75, 1, true)
            end
        end
    elseif transformTools.live then
        transformTools.live, transformTools.label = false, nil
        clearMoveRings()
    end
    -- How the last one ended.
    local what, ex, ey, ez, erx, ery, erz, escale, why = AZS_EditorSessionTake()
    if what == "done" then
        transformTools.commit({ x = ex, y = ey, z = ez, rx = erx, ry = ery, rz = erz, scale = escale })
    elseif what == "cancel" then
        say("")
        clearMoveRings()
    elseif what == "refused" then
        say(why, true)
    end
end

cancel = function(resetSession)
    if AZS_EditorSetFillCursor then AZS_EditorSetFillCursor(false) end
    if AZS_EditorSetTexturePick then AZS_EditorSetTexturePick(false) end
    if AZS_EditorSetLiquidPick then AZS_EditorSetLiquidPick(false) end
    action = nil
    surface.drag = nil
    if AZS_EditorSkipPicking then AZS_EditorSkipPicking(false) end
    updateBrushControls()
    if stroke and stroke.batch > 0 then cancelledStroke = stroke end
    stroke, placements, objectDrag = nil, nil, nil
    AZS_EditorRingClear("cursor")
    AZS_EditorRingClear("clone-source")
    clearMoveRings()
    if AZS_EditorClearPlacePreview then AZS_EditorClearPlacePreview() end
    if resetSession and AZS_EditorClearMovePreview then
        AZS_EditorClearMovePreview()
    elseif AZS_EditorCancelMovePreview and pending ~= "xform_drag" then
        AZS_EditorCancelMovePreview()
    end
end

setSelection = function(value, group)
    selection = value
    selectionGroup = group or (value and {value} or {})
    local count = #selectionGroup
    local name = value and (value.model:match("([^/\\]+)$") or value.model)
    if name and #name > 36 then name = name:sub(1, 33) .. "..." end
    object:SetText(count > 1 and string.format("%d objects selected", count)
        or name or "Click or drag a world object.")
    for field, edit in pairs(fields) do
        edit:SetText(value and value[field] and string.format("%.9g", value[field]) or "")
    end
    -- Only a single building picks its doodad set.
    local building = value and count == 1 and value.model:lower():match("%.wmo$")
    for _, part in ipairs({ fields.doodadSet, fields.doodadSet.caption }) do
        if building then part:Show() else part:Hide() end
    end
    for i = 1, maxGroup do
        local item = selectionGroup[i]
        local anchor = item and item == value
        ring("selection-" .. i, item and item.x, item and item.y, 1.6,
            anchor and 0.96 or 0.35, anchor and 0.78 or 0.75, anchor and 0.4 or 1, true)
    end
end

local function pickWorldObject(picked, extend)
    local index
    if picked then
        for i, item in ipairs(selectionGroup) do
            if item.id == picked.id then index = i; break end
        end
    end
    if extend then
        if not picked then return end
        if index then
            table.remove(selectionGroup, index)
        elseif #selectionGroup >= maxGroup then
            say(string.format("Select up to %d objects at once.", maxGroup), true)
            return
        else
            selectionGroup[#selectionGroup + 1] = picked
        end
        setSelection(selectionGroup[#selectionGroup], selectionGroup)
    elseif index and #selectionGroup > 1 then
        table.remove(selectionGroup, index)
        selectionGroup[#selectionGroup + 1] = picked
        setSelection(picked, selectionGroup)
    else
        setSelection(picked)
    end
end

local function bits(value, mask)
    return math.floor(value / mask) % 2 == 1
end

local function commit(tool, x, y, z)
    if tool == "grab" then move(x, y, z)
    elseif tool == "duplicate" and selection then
        local s = selection
        editGroup("duplicate", x, y, z, s.rx, s.ry, s.rz, s.scale)
    elseif tool == "wave_spawn" and placeWave then placeWave(x, y)
    elseif tool == "place_arena" or tool == "centre" or tool == "spawn" then
        send(string.format("%s %.9g %.9g", tool, x, y))
    elseif tool == "radius" and current and current.x then
        local dx, dy = x - current.x, y - current.y
        send(string.format("radius %.9g", math.sqrt(dx * dx + dy * dy)))
    end
end

local handles = {}
local dragging
for _, spec in ipairs({
    {"centre", "Arena centre", "INV_Misc_Map_01"},
    {"radius", "Arena radius", "Ability_Hunter_SniperShot"},
    {"spawn", "Player spawn", "Spell_Arcane_Blink"},
}) do
    local kind, title, icon = unpack(spec)
    local h = CreateFrame("Button", nil, UIParent)
    h:SetFrameStrata("DIALOG")
    h:SetSize(28, 28)
    local art = h:CreateTexture(nil, "ARTWORK")
    art:SetPoint("CENTER")
    art:SetSize(24, 24)
    art:SetTexture("Interface\\Icons\\" .. icon)
    art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local rim = h:CreateTexture(nil, "OVERLAY")
    rim:SetPoint("CENTER")
    rim:SetSize(52, 52)
    rim:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    local function clearHover(self)
        rim:SetVertexColor(1, 1, 1)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    h:SetScript("OnEnter", function(self)
        rim:SetVertexColor(1, 0.85, 0.55)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(title)
            GameTooltip:AddLine(kind == "spawn" and "Drag to move. Right-click to clear." or "Drag to adjust.", 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    h:SetScript("OnLeave", clearHover)
    h:SetScript("OnHide", clearHover)
    h:RegisterForClicks("RightButtonUp")
    h:SetScript("OnMouseDown", function(_, mouse)
        if mouse == "LeftButton" then dragging = kind; cancel() end
    end)
    h:SetScript("OnClick", function(_, mouse)
        if kind == "spawn" and mouse == "RightButton" then send("spawn off") end
    end)
    h:Hide()
    handles[kind] = h
end

local function project(handle, x, y, z, offsetX, offsetY)
    if x and y and z and AZS_ProjectWorldPoint then
        local sx, sy, _, _, visible = AZS_ProjectWorldPoint(x, y, z + 0.35)
        if visible then
            handle:ClearAllPoints()
            handle:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx + (offsetX or 0), sy + (offsetY or 0))
            handle:Show()
            return
        end
    end
    handle:Hide()
end

local function tint(status)
    if status == "ok" then return 0.2, 1, 0.42 end
    if status == "bad" then return 1, 0.22, 0.22 end
    return 0.65, 0.67, 0.72
end

local function markerState()
    if not current then return end
    local x, y, sx, sy = current.x, current.y, current.sx, current.sy
    local r, g, b = tint(groundCenter)
    ring("radius", x, y, radiusPopup:IsVisible() and arenaRadius:GetValue() or current.radius, r, g, b)
    ring("centre", x, y, 1.5, r, g, b, true)
    r, g, b = tint(groundSpawn)
    ring("spawn", sx, sy, 1.5, r, g, b, true)
    -- The ticker runs every frame: a text is set only when it changed.
    local summary = string.format("Radius %.1f   Centre %s   Spawn %s", current.radius or 0,
        groundCenter or "checking", groundSpawn or "checking")
    if summary ~= gameplay.shown then
        gameplay.shown = summary
        gameplay:SetText(summary)
    end
end

redraw = function()
    local editing = open and not testing
    local communityShown = AZSCommunityMaps and AZSCommunityMaps:IsShown()
    if surface.catalogue and (communityShown or not editing or switching or not drawerOpen or activePage ~= terrain) then
        surface.catalogue:Hide()
    end
    local showLibrary = editing and not communityShown and not switching and drawerOpen and activePage == models
    if AZS.ModelLibrary then AZS.ModelLibrary.SetShown(showLibrary) end
    updateBrushControls()
    if AZS_SetEditorHud then AZS_SetEditorHud(editing) end
    if editing then
        local isGuildHome = current and current.guildHome
        if isGuildHome then
            navbar.mapsButton:Hide()
            navbar.guildPublish:Show()
        else
            navbar.mapsButton:Show()
            navbar.guildPublish:Hide()
        end
        appear(navbar, -12)
        appear(palette, 12)
    else
        navbar:Hide()
        palette:Hide()
    end
    if editing and not switching then appear(sidebar, 0) else sidebar:Hide() end
    if drawerOpen then sidebarError:Hide() else sidebarError:Show() end
    if showLibrary or communityShown or not open or (editing and not switching and not drawerOpen) then
        panel:Hide()
        return
    end
    if panel:IsShown() then panel:Show() else kit.reveal(panel, 0.14, 8) end
    panel:SetWidth(448)
    setup:Hide(); tools:Hide(); test:Hide()
    panel:SetFrameStrata(testing and "FULLSCREEN_DIALOG" or "DIALOG")
    if testing then
        panel:SetHeight(165)
        test:Show()
    elseif open and not switching then
        local height = activePage == terrain and (AZS_EditorSurfaceStroke and 508 or 442) or activePage == objects and 372
            or activePage == markers and (current and current.rules and 747 or 395)
            or activePage == scenario and 574 or 512
        panel:SetHeight(height)
        tools:Show()
    else
        panel:SetHeight(384)
        setup:Show()
    end
end

function panel:RefreshAfterCommunityToggle()
    if AZSCommunityMaps:IsShown() then
        dragging = nil
        cancel()
    end
    redraw()
end

local function pair(value)
    if not value then return nil end
    local x, y = value:match("^([^,]+),([^,]+)$")
    return tonumber(x), tonumber(y)
end

local function parsePick(value)
    local parts = {}
    for v in (value or ""):gmatch("[^,]+") do parts[#parts + 1] = v end
    if #parts ~= 11 then return nil end
    return { id = tonumber(parts[1]), x = tonumber(parts[2]), y = tonumber(parts[3]), z = tonumber(parts[4]),
        rx = tonumber(parts[5]), ry = tonumber(parts[6]), rz = tonumber(parts[7]), scale = tonumber(parts[8]),
        doodadSet = tonumber(parts[9]), nameSet = tonumber(parts[10]), model = parts[11] }
end

AZS.On("AZSMAP", function(message)
    local reply = {}
    for k, v in message:gmatch("([%a_]+)=([^;]*)") do reply[k] = v end
    if reply.guild_pending == "1" or reply.gesture_ack ~= pendingGesture then return end
    local verb, gesture, wasSlow, command = pending, pendingGesture, pendingSlow, pendingCommand
    pending, pendingGesture, pendingSlow, pendingCommand = nil, nil, nil, nil
    if wasSlow then say("") end
    if verb == "group_edit" and groupJob and not (reply.err and reply.err ~= "") and groupJob.sent < #groupJob.parts then
        -- The next message of the same edit; the reply that counts is the last one's.
        groupJob.sent = groupJob.sent + 1
        if send(groupJob.parts[groupJob.sent]) then return end
        groupJob = nil
        transformTools.queued, transformTools.shown = nil, nil
        say("The group edit did not finish. Select the objects again.", true)
    end
    if verb == "xform" or verb == "xform_drag" or verb == "group_edit" then clearMoveRings() end
    if reply.err and reply.err ~= "" then
        if verb == "save" then afterSave = nil end
        if verb == "rules" and refreshRules then refreshRules() end
        if verb == "stroke_group" or verb == "stroke_surface" or verb == "stroke_end" then
            local id, batch = gesture:match(" (%d+) (%d+)$")
            cancelledStroke = { id = tonumber(id), batch = tonumber(batch) }
            stroke = nil
        end
        if verb == "xform" or verb == "xform_drag" or verb == "group_edit" then
            transformTools.queued, transformTools.shown = nil, nil
        end
        if verb == "group_edit" then groupJob = nil end
        if verb == "xform_drag" then
            if AZS_EditorClearMovePreview then AZS_EditorClearMovePreview() end
        end
        if verb == "xform_drag" or verb == "group_edit" or verb == "copies_drag" then
            if current and reply.key == current.key and reply.rev and reply.rev ~= current.rev then
                current.rev = reply.rev
                setSelection(nil)
            end
        end
        if open then
            if verb == "place_arena" and command and current and current.rev
                and reply.err == "Moving the arena would leave edits outside the editable area." then
                nextMapCommand = command .. " " .. current.rev
                confirmTitle:SetText("Move arena and remove edits?")
                confirmHelp:SetText("Terrain and object edits outside the new area will be removed. Undo restores them.")
                confirmChange.action:SetText("Move arena")
                saveAndContinue:Hide()
                say("")
                confirmChange:Show()
            elseif reply.err:match("brush extends beyond the editable area$") then
                say(verb == "centre" and confirmChange.centreBoundaryHint or confirmChange.terrainBoundaryHint, true)
            else
                say(reply.err, true)
            end
        end
        return
    end
    local wasOpen, wasTesting, before = open, testing, current
    open, testing = reply.open == "1", reply.testing == "1"
    local opening = verb == "new" or verb == "open" or verb == "recover"
    if opening or not open then
        switching = false
        surface.waterAnchor = nil
        updateBrushControls()
    end
    if verb == "list" then
        files, savedFiles, recoveryFiles = {}, {}, {}
        for k in (reply.maps or ""):gmatch("[^,]+") do
            files[#files + 1] = k
            savedFiles[k] = true
        end
        for k, at in (reply.recoveries or ""):gmatch("([a-z0-9_]+):(%d+)") do
            recoveryFiles[k] = tonumber(at)
            if not savedFiles[k] then files[#files + 1] = k end
        end
        table.sort(files)
        fileIndex = math.max(1, math.min(fileIndex, #files))
        showFile()
    end
    if open then
        local x, y = pair(reply.center)
        local sx, sy = pair(reply.spawn)
        if reply.encounters and (not before or before.encounters ~= reply.encounters) then
            for i, zone in ipairs(encounterZones) do
                if zone.key == reply.encounters then encounterIndex = i; break end
            end
            paintEncounters()
        end
        if opening then paintRules(nil) end
        paintRules(reply)
        testGoal:SetText(objectiveLabel(reply.objective))
        paintScenario(reply, verb)
        current = { encounters = reply.encounters, rules = reply.mode ~= nil, groupEdit = reply.group_edit == "1",
            x = x, y = y, sx = sx, sy = sy,
            radius = tonumber(reply.radius), rev = reply.rev, key = reply.key, dirty = reply.dirty == "1",
            guildHome = reply.guild_home == "1" }
        if current.groupEdit then duplicateButton:Show() else duplicateButton:Hide() end
        title:SetText(string.format("%s%s  /  Revision %s  /  %s edits",
            reply.key, current.dirty and " *" or "", reply.rev, reply.objects))
        navbar.saveButton.primary = current.dirty
        navbar.saveButton.Paint()
        local pick = parsePick(reply.sel)
        if verb == "xform" or verb == "xform_drag" or verb == "group_edit" then
            -- A newer pose waits to be sent: it stays the pose shown, and its preview stays.
            if not transformTools.queued then transformTools.shown = nil end
        end
        if verb == "xform_drag" and not transformTools.queued then
            if pick and AZS_EditorTransformPreview then
                transformTools.preview(pick, true)
            elseif pick and AZS_EditorMovePreview then
                AZS_EditorMovePreview(pick.id, pick.x, pick.y, pick.z, true)
            elseif AZS_EditorClearMovePreview then
                AZS_EditorClearMovePreview()
            end
        end
        local changed = opening or not before or before.key ~= current.key or before.rev ~= current.rev
        if not current.dirty or opening then
            recoveryDue = current.dirty and verb == "new" and GetTime() + 3 or nil
        elseif (changed and verb ~= "stroke_group" and verb ~= "stroke_surface" and verb ~= "stroke_cancel")
            or verb == "stroke_end" then
            recoveryDue = GetTime() + 3
        end
        if verb == "group_edit" then
            local group = {}
            for entry in (reply.group_sel or ""):gmatch("[^~]+") do
                local item = parsePick(entry)
                if item then group[#group + 1] = item end
            end
            local job = groupJob
            groupJob = nil
            local first = tonumber(reply.group_first)
            if #group == 0 and job and first then
                -- Too many for the reply to list them: they are the ones that were sent, and a
                -- copy's new objects are numbered from `first` in the order they were sent.
                for i, target in ipairs(job.targets) do
                    if job.operation == "duplicate" then target.id = first + i - 1 end
                    group[#group + 1] = target
                end
            end
            setSelection(group[#group], group)
            if transformTools.grabNext then
                transformTools.grabNext = nil
                transformTools.start = "move"
            end
        elseif pick or changed or wasTesting ~= testing then
            setSelection(pick)
        end
        if opening or not wasOpen or wasTesting ~= testing or (before and before.key ~= current.key) then
            fly = false
            dragging = nil
            cancel(true)
        end
        if reply.ground_center and reply.ground_center ~= "" then
            groundCenter, groundSpawn = reply.ground_center, reply.ground_spawn
            centerZ, spawnZ = tonumber(reply.center_z), tonumber(reply.spawn_z)
            groundDirty = false
        elseif not testing and ((changed and verb ~= "rules" and verb ~= "encounters" and verb ~= "objective") or verb == "edit") then
            groundCenter, groundSpawn = nil, nil
            groundDirty = true
        end
        local passive = verb == "check" or verb == "stroke_cancel"
        local info = notice:GetText()
        if verb ~= "recover_write" and not (passive and (info == confirmChange.terrainBoundaryHint or info == confirmChange.centreBoundaryHint)) then
            local testNotice = reply.test_seed and reply.test_seed ~= ""
                and ("Practice · Seed " .. reply.test_seed) or "Test run: nothing is kept"
            say(testing and testNotice
                or reply.guild_published == "1" and ((AZS_L and AZS_L["Guild home published."]) or "Guild home published.")
                or verb == "save" and "Map saved."
                or verb == "recover" and "Recovery opened. Save to replace the named map."
                or string.format("Undo %s · Redo %s", reply.undo, reply.redo))
        end
    else
        stroke, cancelledStroke = nil, nil
        AZS_EditorRingClear("wave-point")
        recoveryDue = nil
        confirmChange:Hide()
        paintRules(nil)
        current = nil
        fly = false
        title:SetText("")
        say("")
        if wasOpen then
            cancel(true)
            setSelection(nil)
            for _, id in ipairs({"centre", "radius", "spawn"}) do AZS_EditorRingClear(id) end
        end
    end
    redraw()
    if verb == "save" and afterSave then
        local command = afterSave
        afterSave = nil
        send(command)
    end
end)

local ticker = CreateFrame("Frame")
ticker:RegisterEvent("PLAYER_ENTERING_WORLD")
ticker:SetScript("OnEvent", function()
    if AZS_EditorActions then
        if pending then return end
        if refreshRules then refreshRules() end
        send("list")
    end
end)
local bootProbe
-- The inactive leg below has cleared the marks the active leg shows; it clears them once.
local idleCleared = false
ticker:SetScript("OnUpdate", function()
    if not AZS_EditorActions then return end
    -- Always drain edges, including while inactive or a text field owns the keyboard.
    local hotkeys = AZS_EditorHotkeys and AZS_EditorHotkeys()
    if not bootProbe then
        bootProbe = true
        if not pending then send("list") end
    end
    local preparing = pending == "new" or pending == "open" or pending == "recover" or pending == "edit"
        or pending == "test" or pending == "test_at" or pending == "test_restart"
    if pending and pendingSlow ~= true and GetTime() - sentAt > (preparing and 120 or 5) then
        -- A slow reply can still acknowledge an edit. Keep its command slot until it arrives.
        if pending == "copies_drag" and pendingCommand then
            -- Tracked placement is conditional on its original draft revision.
            local command = pendingCommand
            pendingCommand, sentAt, pendingSlow = nil, GetTime(), "retry"
            SendAddonMessage("AZSCMD", "map " .. command, "PARTY")
            say("Waiting for placement confirmation. Retrying once.", true)
        else
            pendingSlow = true
            say("Still waiting for the editor server.", true)
        end
    end
    if cancelledStroke and not pending then
        local job = cancelledStroke
        if send(string.format("stroke_cancel %.0f %d", job.id, job.batch)) then
            cancelledStroke = nil
        end
        return
    end
    local communityShown = AZSCommunityMaps and AZSCommunityMaps:IsShown()
    if not open or testing or switching or communityShown then
        -- Only the active leg shows these: hide them on the way out, not on every frame after.
        if not idleCleared then
            idleCleared = true
            AZS_EditorRingClear("wave-point")
            for _, h in pairs(handles) do h:Hide() end
            transformTools.hide()
        end
        if communityShown and bits(AZS_EditorActions(), 4) then AZSCommunityMaps:Hide() end
        return
    end
    idleCleared = false
    if not fly then fly = AZS_SetFreeFly(true) end
    if drawerOpen and activePage == scenario then loadScenarioCatalog() end
    if drawerOpen and activePage == scenario then
        local x, y = scenarioPoint()
        ring("wave-point", x, y, 3, 0.35, 0.75, 1, true)
    else
        AZS_EditorRingClear("wave-point")
    end
    if drawerOpen and activePage == markers and groundDirty and not pending and not stroke and not placements then
        groundDirty = false
        send("check")
    end
    markerState()
    if drawerOpen and activePage == markers and current then
        local sharedPoint = current.x == current.sx and current.y == current.sy
        project(handles.centre, current.x, current.y, centerZ, sharedPoint and -16 or 0)
        project(handles.radius, current.x and current.x + (current.radius or 0), current.y, centerZ)
        project(handles.spawn, current.sx, current.sy, spawnZ, sharedPoint and 16 or 0)
    else
        for _, handle in pairs(handles) do handle:Hide() end
    end
    local edges = AZS_EditorActions()
    if surface.catalogue and surface.catalogue:IsShown() then
        transformTools.hide()
        if bits(edges, 4) then surface.catalogue:Hide() end
        return
    end
    if AZS.ModelLibrary and AZS.ModelLibrary.IsShown() then
        transformTools.hide()
        if bits(edges, 4) then AZS.ModelLibrary.SetShown(false) end
        return
    end
    if confirmChange:IsShown() then
        transformTools.hide()
        if bits(edges, 4) then confirmChange:Hide() end
        return
    end
    transformTools.hotkeys(hotkeys)
    transformTools.poll()
    if AZS_EditorBoxTake then
        -- Not `a and f()`: that keeps the first of a call's values only.
        local additive, boxed = AZS_EditorBoxTake()
        if boxed then transformTools.boxSelect(additive, boxed) end
    end
    transformTools.flush()
    if recoveryDue and GetTime() >= recoveryDue and edges == 0 and not pending and not stroke and not placements and not objectDrag then
        if send("recover_write") then recoveryDue = nil end
    end
    local x, y, z = AZS_CursorWorld()
    if (action == "hole_fill" or action == "water_fill" or action == "water_dry")
        and AZS_EditorFillCursor and not bits(edges, 67108864) then
        local hx, hy, hz = AZS_EditorFillCursor()
        if hx then x, y, z = hx, hy, hz end
    end
    local readout = x and string.format("X %.0f\nY %.0f  Z %.0f", x, y, z) or "Cursor —"
    if readout ~= gps.shown then
        gps.shown = readout
        gps:SetText(readout)
    end
    for i, slot in ipairs(slots) do
        if bits(edges, 2 ^ (13 + i)) then slot[3]() end
    end
    if bits(edges, 4) then
        dragging = nil
        cancel()
    end
    local canPreviewPlacement = action == "place" and selectedModel and x
        and not bits(edges, 33554432) and not bits(edges, 67108864)
    if canPreviewPlacement and AZS_EditorPlacePreview then
        AZS_EditorPlacePreview(selectedModel, x, y, z, 0, 0, 0, 1)
    elseif AZS_EditorClearPlacePreview then
        AZS_EditorClearPlacePreview()
    end
    if dragging or action then
        local tool = dragging or action
        local surfaceTool = tool == "brush" or tool == "paint" or tool == "paint_replace" or tool == "hole_open"
            or tool == "hole_fill" or tool == "water_fill" or tool == "water_dry" or tool == "block" or tool == "unblock"
            or tool == "tint"
        local r = surfaceTool and brushRadius:GetValue() or 1.5
        -- A clone shows where it copies from: the source, then the spot under the cursor's offset.
        local source, first = surface.shape.cloneSource, stroke and stroke.cloneFrom
        if tool == "brush" and brushMode == "clone" and source and x then
            ring("clone-source", source[1] + (first and x - first[1] or 0), source[2] + (first and y - first[2] or 0), r,
                0.45, 0.95, 0.55)
        else
            ring("clone-source")
        end
        if tool == "radius" and x and current and current.x then
            local dx, dy = x - current.x, y - current.y
            r = math.sqrt(dx * dx + dy * dy)
            ring("cursor", current.x, current.y, r, 0.85, 0.86, 0.9)
        elseif tool == "place" and canPreviewPlacement and AZS_EditorPlacePreview then
            AZS_EditorRingClear("cursor")
        else
            if tool == "place_arena" then r = current and current.radius end
            -- A brush or the arena measures its radius in the world; the pointer of any other tool is a marker.
            ring("cursor", x, y, r, 0.85, 0.86, 0.9, not surfaceTool and tool ~= "place_arena")
        end
    end
    if bits(edges, 512) or bits(edges, 1024) then
        if stroke then return end
        placements = nil
        send(bits(edges, 512) and "undo" or "redo")
        return
    end
    local surfaceBrush = AZS_EditorSurfaceStroke and (action == "paint" or action == "paint_replace" or action == "hole_open"
        or action == "hole_fill" or action == "water_fill" or action == "water_dry" or action == "block"
        or action == "unblock" or action == "tint")
    if action == "brush" or surfaceBrush then
        if x and bits(edges, 2048) and not stroke and not pending and not bits(edges, 33554432) then
            local radius, strength = brushNumbers()
            if radius then
                local mode = surfaceBrush and action or brushMode
                if mode == "paint" and surface.texture then mode = "paint_texture" end
                stroke = { id = nextEditId(), batch = 0, mode = mode, radius = radius,
                    strength = strength, surface = surfaceBrush, points = {}, nextUpdate = GetTime() + 0.085,
                    nextIdleStamp = 0 }
                if mode == "paint" or mode == "paint_texture" then
                    stroke.opacity = surface.opacity:GetValue() / 100
                    stroke.layer = surface.layer
                    stroke.texture = surface.texture
                elseif mode == "tint" then
                    stroke.opacity = surface.opacity:GetValue() / 100
                elseif mode == "clone" then
                    -- The source stays fixed to the stroke's first click.
                    stroke.cloneFrom = { x, y, z }
                elseif mode == "paint_replace" then
                    stroke.texture = surface.texture
                    stroke.sourceTexture = surface.sourceTexture
                elseif mode == "water_fill" then
                    -- All stamps in the drag share the first clicked water level.
                    stroke.level = surface.waterHeight(z)
                end
                -- The shape is fixed for the whole stroke, a flatten level at its first stamp.
                stroke.words = surfaceBrush and surface.shape.surfaceWords(mode)
                    or surface.shape.heightWords(mode, mode == "flatten" and surface.shape.startLevel(x, y, z)
                        or stroke.cloneFrom)
            end
        end
        if stroke and not stroke.released and x and not bits(edges, 33554432)
            and (bits(edges, 8192) or bits(edges, 2048) or bits(edges, 16777216)) then
            local points = stroke.points
            local last = stroke.last
            local step = math.max(1, stroke.radius * 0.45)
            if not last then
                stroke.last = {x, y}
                points[1] = stroke.last
            else
                local dx, dy = x - last[1], y - last[2]
                local distance = math.sqrt(dx * dx + dy * dy)
                if distance >= step then
                    for i = 1, math.min(64 - #points, math.floor(distance / step)) do
                        stroke.last = {last[1] + dx * i * step / distance, last[2] + dy * i * step / distance}
                        points[#points + 1] = stroke.last
                    end
                end
            end
        end
        if stroke then
            if bits(edges, 4096) or not (bits(edges, 2048) or IsMouseButtonDown("LeftButton")) then
                stroke.released = true
            end
            local now = GetTime()
            local canSend = not pending and not bits(edges, 4194304)
            local ready = canSend and x and bits(edges, 8192) and not bits(edges, 33554432) and now >= stroke.nextUpdate
            if ready and not stroke.released and #stroke.points == 0 and now >= stroke.nextIdleStamp
                and (not stroke.surface or stroke.opacity) then
                stroke.last = {x, y}
                stroke.points[1] = stroke.last
            end
            if canSend and #stroke.points > 0 and (stroke.released or ready) then
                local args
                if stroke.surface then
                    args = {string.format("stroke_surface %.0f %d %s %.6g", stroke.id, stroke.batch, stroke.mode, stroke.radius)
                        .. (stroke.words or "")}
                    if stroke.mode == "paint" then args[#args + 1] = tostring(stroke.layer) end
                    if stroke.opacity then args[#args + 1] = string.format("%.6g", stroke.opacity) end
                    if stroke.level then args[#args + 1] = string.format("%.4f", stroke.level) end
                    args[#args + 1] = tostring(#stroke.points)
                else
                    args = {string.format("stroke_group %.0f %d %s %.6g %.6g",
                        stroke.id, stroke.batch, stroke.mode, stroke.radius, stroke.strength) .. (stroke.words or "")}
                end
                for _, point in ipairs(stroke.points) do
                    args[#args + 1] = string.format("%.2f %.2f", point[1], point[2])
                end
                if stroke.sourceTexture then
                    args[#args + 1] = stroke.sourceTexture .. "|" .. stroke.texture
                elseif stroke.texture then
                    args[#args + 1] = stroke.texture
                end
                if send(table.concat(args, " ")) then
                    stroke.batch = stroke.batch + 1
                    stroke.points = {}
                    stroke.nextUpdate = now + 0.085
                    stroke.nextIdleStamp = now + 0.35
                end
            end
            if stroke.released and #stroke.points == 0 and not pending then
                if stroke.batch == 0 or send(string.format("stroke_end %.0f %d", stroke.id, stroke.batch)) then
                    stroke = nil
                end
            end
        end
    elseif action == "liquid_pick" then
        if bits(edges, 1) and not bits(edges, 33554432) and not bits(edges, 67108864) then
            local height = AZS_EditorPickedLiquidHeight()
            if height then
                surface.setWaterHeight(height)
            else
                say("No liquid surface under the cursor. Click a visible surface to try again.", true)
            end
        end
    elseif action == "water_anchor" then
        if x and z and bits(edges, 1) and not bits(edges, 33554432) and not bits(edges, 67108864) then
            surface.waterAnchor = z
            surface.armWater()
        end
    elseif action == "clone_source" then
        if x and z and bits(edges, 1) and not bits(edges, 33554432) and not bits(edges, 67108864) then
            surface.shape.cloneSource = { x, y, z }
            chooseBrush("clone")
        end
    elseif action == "texture_pick" or action == "texture_replace_pick" then
        if bits(edges, 1) and not bits(edges, 33554432) then
            local texture = AZS_EditorPickedTexture()
            if texture and action == "texture_replace_pick" then
                if texture == surface.texture then
                    say("That is already the replacement texture. Pick a different source.", true)
                else
                    surface.sourceTexture = texture
                    arm("paint_replace", "Drag over the chunks to replace the sampled layer. Escape cancels.")
                end
            elseif texture then
                surface.selectTexture(texture)
            else
                say("No terrain texture found there. Click the ground to sample again.", true)
            end
        end
    elseif action == "paint" then
        if x and bits(edges, 2048) and not pending and not bits(edges, 33554432) then
            surface.drag = { layer = surface.layer, texture = surface.texture, radius = brushRadius:GetValue(),
                opacity = surface.opacity:GetValue() / 100, points = {}, x = x, y = y }
        end
        local drag = surface.drag
        if drag then
            if x and not bits(edges, 33554432) and not bits(edges, 67108864) then
                local spacing = math.max(1, drag.radius * 0.45)
                local dx, dy = x - drag.x, y - drag.y
                local distance = math.sqrt(dx * dx + dy * dy)
                if #drag.points == 0 then
                    drag.points[1] = string.format("%.2f %.2f", drag.x, drag.y)
                end
                while #drag.points < 64 and distance >= spacing do
                    drag.x = drag.x + dx * spacing / distance
                    drag.y = drag.y + dy * spacing / distance
                    drag.points[#drag.points + 1] = string.format("%.2f %.2f", drag.x, drag.y)
                    dx, dy = x - drag.x, y - drag.y
                    distance = math.sqrt(dx * dx + dy * dy)
                end
            end
            if bits(edges, 4096) then
                surface.drag = nil
                if #drag.points > 0 and not pending then
                    local points = table.concat(drag.points, " ")
                    if drag.texture then
                        send(string.format("paint_texture %.6g %.6g %d %s %s", drag.radius,
                            drag.opacity, #drag.points, points, drag.texture))
                    else
                        send(string.format("paint %d %.6g %.6g %s", drag.layer, drag.radius, drag.opacity, points))
                    end
                end
            end
        end
    elseif action == "hole_open" or action == "hole_fill" or action == "water_fill" or action == "water_dry" then
        if x and bits(edges, 1) and not pending then
            local stamp = string.format("%s %.6f %.6f %.6g", action, x, y, brushRadius:GetValue())
            if action == "water_fill" then
                stamp = stamp .. string.format(" %.4f", surface.waterHeight(z)) .. surface.shape.surfaceWords(action)
            end
            send(stamp)
        end
    elseif action == "place" then
        if bits(edges, 2048) and not pending and selectedModel then
            placements = { model = selectedModel, points = {} }
        end
        if placements and x and (bits(edges, 8192) or bits(edges, 2048)) then
            local points = placements.points
            local last = points[#points]
            if #points < 32 and (not last or (x - last[1])^2 + (y - last[2])^2 >= 9) then
                points[#points + 1] = {x, y, z}
            end
        end
        if placements and bits(edges, 4096) then
            local finished = placements
            placements = nil
            if #finished.points > 0 then
                local command = AZS_EditorTrackedCopies and current and current.rev
                    and string.format("copies_drag %.0f %s", nextEditId(), current.rev) or "copies"
                local args = {command, tostring(#finished.points)}
                for _, point in ipairs(finished.points) do
                    args[#args + 1] = string.format("%.2f %.2f %.2f", point[1], point[2], point[3])
                end
                send(table.concat(args, " ") .. surface.shape.placeWords() .. " " .. finished.model)
            end
        end
    elseif dragging and not IsMouseButtonDown("LeftButton") then
        local tool = dragging
        dragging = nil
        cancel()
        if x then commit(tool, x, y, z) end
    elseif not action and AZS_EditorDragSupported and bits(edges, 2048) and not pending and not bits(edges, 4194304) then
        local picked = AZS_EditorPick()
        local extend = current.groupEdit and IsShiftKeyDown()
        pickWorldObject(picked, extend)
        if picked and not extend then
            objectDrag = { dx = x and picked.x - x or 0, dy = y and picked.y - y or 0,
                dz = picked.ground and picked.z - picked.ground or 0, revision = current and current.rev }
        end
    elseif objectDrag then
        if x and bits(edges, 8388608) and not bits(edges, 33554432) then
            objectDrag.moved = true
            objectDrag.x, objectDrag.y, objectDrag.z = x + objectDrag.dx, y + objectDrag.dy, z + objectDrag.dz
            if #selectionGroup > 1 then
                local dx, dy = objectDrag.x - selection.x, objectDrag.y - selection.y
                for i, item in ipairs(selectionGroup) do
                    ring("move-preview-" .. i, item.x + dx, item.y + dy, 1.6, 0.35, 0.75, 1, true)
                end
            else
                if AZS_EditorMovePreview then
                    AZS_EditorMovePreview(selection.id, objectDrag.x, objectDrag.y, objectDrag.z, false)
                end
                ring("move-preview", objectDrag.x, objectDrag.y, 1.6, 0.35, 0.75, 1, true)
            end
        end
        if bits(edges, 4096) then
            local target = objectDrag
            objectDrag = nil
            local pose = target.moved and bits(edges, 16777216) and transformTools.base()
            if pose then pose.x, pose.y, pose.z = target.x, target.y, target.z end
            if not (pose and transformTools.commit(pose)) then
                if AZS_EditorClearMovePreview then AZS_EditorClearMovePreview() end
                clearMoveRings()
            end
        end
    elseif bits(edges, 1) then
        if action then
            if x then
                local tool = action
                cancel()
                commit(tool, x, y, z)
            end
        elseif not AZS_EditorDragSupported then
            pickWorldObject(AZS_EditorPick(), current.groupEdit and IsShiftKeyDown())
        end
    elseif bits(edges, 8) then grab()
    elseif bits(edges, 16) then turn(-15)
    elseif bits(edges, 32) then turn(15)
    elseif bits(edges, 64) then scale(0.9)
    elseif bits(edges, 128) then scale(1.1)
    elseif bits(edges, 256) then delete() end
end)

SlashCmdList["AZSMAPEDITOR"] = function()
    if open then
        redraw()
        send("list")
    end
end
SLASH_AZSMAPEDITOR1 = "/mapeditor"
