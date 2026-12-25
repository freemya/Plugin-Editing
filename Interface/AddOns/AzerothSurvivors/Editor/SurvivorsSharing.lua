-- Local desktop map sharing: a map as a code to copy, a code to bring in, a lobby to test the
-- open draft together, and the open map as a package. "Export package" writes it as a map package
-- (docs/guides/HOWTO-CONTENT.md, "Map packages") under the author name typed into the box:
-- UserData\maps\exports\<author>.<map>\<version>, with a zip for a GitHub release. The server
-- validates and writes imported maps. A window in the Proving Grounds' look (EditorKit).
if not AZS or not AZS.On or not AZS.EditorKit then return end

local kit = AZS.EditorKit
local C = kit.color

local CHUNK = 160
local MAX_CODE = 8 * 1024 * 1024
local active, testing = false, false
local incoming, outgoing

local win = kit.window({
    name = "AZSMapShare",
    width = 560,
    height = 322,
    title = "Share maps",
    subtitle = "Hand a map to a friend as a code, or open a lobby to test it together.",
    icon = "INV_Misc_Note_01",
    y = 120,
})
local panel, inner = win.frame, win.inner
panel:SetFrameStrata("DIALOG")

local function send(command)
    SendAddonMessage("AZSCMD", "map share " .. command, "PARTY")
end

local function caption(text, x, y, width)
    local fs = kit.text(inner, 11, GameFontDisableSmall, C.gray)
    fs:SetPoint("TOPLEFT", inner, "TOPLEFT", x, -y)
    fs:SetWidth(width)
    fs:SetJustifyV("TOP")
    fs:SetText(text)
    return fs
end

kit.heading(inner, "MAP CODE"):SetPoint("TOPLEFT", inner, "TOPLEFT", 16, -88)
local entry = kit.input(inner, 500, 28, { hint = "Paste or copy a map share code (AZM1:…)", clear = true, letters = MAX_CODE })
entry:SetPoint("TOPLEFT", inner, "TOPLEFT", 16, -108)

local status = kit.text(inner, 12, GameFontHighlightSmall, C.gray)
status:SetPoint("BOTTOMLEFT", inner, "BOTTOMLEFT", 16, 18)
status:SetWidth(500)
status:SetHeight(32)
status:SetJustifyV("TOP")
local function say(text, bad)
    status:SetText(text)
    local c = bad and C.red or C.gray
    status:SetTextColor(c[1], c[2], c[3])
end

local export = kit.button(inner, "Export draft", 160, 28, function()
    incoming = nil
    send("export")
end, 13)
export:SetPoint("TOPLEFT", inner, "TOPLEFT", 16, -152)
local import = kit.button(inner, "Import code", 160, 28, function()
    if outgoing then return end
    local code = entry:GetText():match("^%s*(AZM1:[%w_%-]+)%s*$")
    if not code or #code > MAX_CODE then
        say("Paste a valid map share code.", true)
        return
    end
    entry:ClearFocus()
    outgoing = { code = code, offset = 0 }
    send("begin " .. #code)
    say("Importing the map…")
end, 13)
import:SetPoint("LEFT", export, "RIGHT", 10, 0)
local host = kit.button(inner, "Host draft", 160, 28, function()
    say("Opening an unranked map lobby…")
    send("host")
end, 13)
host:SetPoint("LEFT", import, "RIGHT", 10, 0)
-- An author name: what a package's id starts with (`<author>.<map key>`); a version number after it
-- when the Community asks for one (an author whose export ledger is gone, e.g. on another PC).
local exportPackage = kit.button(inner, "Export package", 160, 28, function()
    local typed = entry:GetText()
    local author, version = typed:match("^%s*([a-z0-9][a-z0-9_%-]*)%s*$"), nil
    if not author then
        author, version = typed:match("^%s*([a-z0-9][a-z0-9_%-]*)%s+([1-9]%d?%d?%d?%d?%d?)%s*$")
    end
    if not author or #author > 24 then
        say("Type your author name (a-z, 0-9, - and _) into the box, and a version number after it if the Community asks for one, then export the package.", true)
        return
    end
    entry:ClearFocus()
    say("Exporting the map package…")
    send("package " .. author .. (version and (" " .. version) or ""))
end, 13)
exportPackage:SetPoint("TOPLEFT", inner, "TOPLEFT", 16, -218)
local exportNote = caption("Puts a code for the open draft in the box.", 16, 186, 160)
local importNote = caption("Brings a pasted code into your maps.", 186, 186, 160)
local hostNote = caption("Opens an unranked lobby for friends.", 356, 186, 160)
local packageNote = caption("Writes the open map as a package under the author name in the box.", 186, 224, 330)

local closeLobby = kit.button(inner, "Close lobby", 130, 26, function(self)
    SendAddonMessage("AZSCMD", "coop leave", "PARTY")
    self:Hide()
    say("Lobby closed. Back to the editor is available again.")
end, 12)
closeLobby:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", -16, 18)
closeLobby:Hide()

local parts = { export, import, host, exportPackage, exportNote, importNote, hostNote, packageNote }
local function showParts(on)
    for _, part in ipairs(parts) do
        if on then part:Show() else part:Hide() end
    end
end

local function openPanel()
    if active and not panel:IsShown() then kit.open(win) end
end

local launch = AZSMapEditorTools and AZS.EditorStyle.button(AZSMapEditorTools, "Share maps", 0, 0, 108, openPanel)
if launch then
    launch:ClearAllPoints()
    launch:SetPoint("BOTTOMRIGHT", AZSMapEditorTools, "BOTTOMRIGHT", -16, 44)
    launch:Hide()
end

local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function()
    if not outgoing then return end
    for _ = 1, 8 do
        local start = outgoing.offset
        local part = outgoing.code:sub(start + 1, start + CHUNK)
        send("part " .. start .. " " .. part)
        outgoing.offset = start + #part
        if outgoing.offset == #outgoing.code then
            outgoing = nil
            break
        end
    end
end)

panel:HookScript("OnHide", function() entry:ClearFocus() end)

AZS.On("AZSMAP", function(message)
    local err = message:match(";err=([^;]*)")
    if err ~= "" then return end
    local open = message:match("^open=1;") ~= nil
    testing = open and message:find(";testing=1;", 1, true) ~= nil
    active = open and not testing
    if active then
        if launch then launch:Show() end
        showParts(true)
        closeLobby:Hide()
    else
        if launch then launch:Hide() end
        showParts(false)
        incoming, outgoing = nil, nil
        entry:ClearFocus()
        panel:Hide()
    end
end)

AZS.On("AZSSHARE", function(message)
    local size = tonumber(message:match("^begin=(%d+)$"))
    if size and size > 0 and size <= MAX_CODE then
        incoming = { size = size, offset = 0, chunks = {} }
        return
    end
    local offset, data = message:match("^part=(%d+);data=([A-Za-z0-9_:%-]+)$")
    if incoming and tonumber(offset) == incoming.offset and data and #data <= CHUNK
        and incoming.offset + #data <= incoming.size then
        incoming.chunks[#incoming.chunks + 1] = data
        incoming.offset = incoming.offset + #data
        if incoming.offset == incoming.size then
            entry:SetText(table.concat(incoming.chunks))
            entry:SetFocus()
            entry:HighlightText()
            incoming = nil
            say("Copy the selected map code.")
        end
        return
    end
    local key = message:match("^imported=([a-z0-9_]+)$")
    if key then
        say("Saved " .. key .. ". Open it from Maps.")
        return
    end
    local id, version, fresh = message:match("^package=([a-z0-9_%.%-]+) (%d+) (%a+)$")
    if id then
        say((fresh == "new" and "Exported " or "Already exported as ") .. id .. " version " .. version
            .. " (UserData\\maps\\exports). Submitting the map now sends this package along.")
        return
    end
    local lobby = message:match("^lobby=(%w+)$")
    if lobby and testing then
        if not panel:IsShown() then kit.open(win) end
        showParts(false)
        closeLobby:Show()
        entry:SetText(lobby)
        entry:SetFocus()
        entry:HighlightText()
        say("Give this co-op lobby code to desktop guests.")
        return
    end
    local problem = message:match("^err=(.+)$")
    if problem then
        outgoing, incoming = nil, nil
        say(problem, true)
    end
end)

if SlashCmdList then
    SlashCmdList["AZSMAPSHARE"] = openPanel
    SLASH_AZSMAPSHARE1 = "/mapshare"
end
