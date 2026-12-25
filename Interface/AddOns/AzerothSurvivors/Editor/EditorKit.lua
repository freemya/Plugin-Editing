-- The parts the map editor's windows share, in the Proving Grounds' look: a violet frame, fine gold
-- edges, flat buttons with a shine and a one-pixel frame, a head with a crest and figures, flat
-- entry boxes and scroll bars. It also holds a small tween driver (fades, rises, hover heat, timers)
-- and a virtual grid, so a window with thousands of entries draws a screenful and scrolls softly.
--
-- Loaded before SurvivorsEditor.lua; the windows reach it as AZS.EditorKit. Nothing in here knows
-- about maps: the editor (SurvivorsEditor.lua), the model library (ModelLibrary.lua) and the
-- community catalogue (CommunityMaps.lua) each build their own parts from it.
if not AZS then return end

local kit = {}
AZS.EditorKit = kit

local WHITE = "Interface\\Buttons\\WHITE8X8"
kit.WHITE = WHITE

kit.color = {
    gold = { 1, 0.82, 0 },
    normal = { 229 / 255, 178 / 255, 38 / 255 },
    title = { 255 / 255, 234 / 255, 137 / 255 },
    offwhite = { 210 / 255, 210 / 255, 210 / 255 },
    gray = { 128 / 255, 128 / 255, 128 / 255 },
    dim = { 0.38, 0.38, 0.4 },
    green = { 0.25, 1, 0.3 },
    orange = { 1, 0.5, 0.1 },
    red = { 1, 0.3, 0.25 },
    accent = { 0.55, 0.42, 0.85 },
}
local C = kit.color

local azerite = IsAddOnLoaded and IsAddOnLoaded("AzerothSurvivorsUI")
kit.backdrop = {
    bgFile = WHITE,
    edgeFile = azerite and "Interface\\AddOns\\AzerothSurvivorsUI\\Assets\\border-tooltip"
        or "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = azerite and 32 or 16,
    tile = true,
    insets = azerite and { left = 8, right = 8, top = 16, bottom = 16 } or { left = 4, right = 4, top = 4, bottom = 4 },
}
kit.insetX, kit.insetY = kit.backdrop.insets.left, kit.backdrop.insets.top

local function lerp(a, b, t) return a + (b - a) * t end
local function mix(a, b, t) return { lerp(a[1], b[1], t), lerp(a[2], b[2], t), lerp(a[3], b[3], t) } end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
kit.lerp, kit.mix, kit.clamp = lerp, mix, clamp

--- 12431 -> "12,431".
function kit.number(n)
    local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function guarded(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    end
    return ok
end

-- ------------------------------------------------------------------ Tweens and timers

local tweens = {}
local driver = CreateFrame("Frame")
driver:Hide()

local function outCubic(t)
    t = 1 - t
    return 1 - t * t * t
end
kit.outCubic = outCubic

driver:SetScript("OnUpdate", function()
    local now = GetTime()
    local i = 1
    while i <= #tweens do
        local t = tweens[i]
        local p = t.dead and 1 or math.min(1, (now - t.start) / t.duration)
        if not t.dead and t.update and not guarded(t.update, t.ease(p), p) then t.dead = true end
        if p >= 1 or t.dead then
            table.remove(tweens, i)
            if not t.dead and t.finish then guarded(t.finish) end
        else
            i = i + 1
        end
    end
    if #tweens == 0 then driver:Hide() end
end)

--- Calls update(eased, linear) each frame for `duration` seconds, then finish(). Returns a handle.
function kit.tween(duration, update, finish, ease)
    local t = { start = GetTime(), duration = math.max(0.01, duration), update = update, finish = finish,
        ease = ease or outCubic }
    tweens[#tweens + 1] = t
    driver:Show()
    return t
end

--- Stops a tween (or timer) for good; its finish() does not run.
function kit.cancel(handle)
    if handle then handle.dead = true end
end

--- Runs fn once after `delay` seconds. Returns a handle for kit.cancel.
function kit.after(delay, fn)
    return kit.tween(delay, nil, fn, function(t) return t end)
end

--- Fades a frame's alpha to `to`; done() runs when it arrives. A new fade replaces the one running.
function kit.fade(frame, to, duration, done)
    kit.cancel(frame.fadeTween)
    local from = frame:GetAlpha() or 1
    frame.fadeTween = kit.tween(duration or 0.15, function(e) frame:SetAlpha(lerp(from, to, e)) end, function()
        frame.fadeTween = nil
        frame:SetAlpha(to)
        if done then done() end
    end)
    return frame.fadeTween
end

--- Slides a frame up by `dy` into its place (a one-point anchor), over `duration`.
function kit.rise(frame, dy, duration)
    if not frame.GetPoint then return end
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    if not point then return end
    kit.cancel(frame.riseTween)
    local base = frame.riseBase
    if not base then
        base = { point, relative, relativePoint, x or 0, y or 0 }
        frame.riseBase = base
    end
    local function place(offset)
        frame:ClearAllPoints()
        frame:SetPoint(base[1], base[2], base[3], base[4], base[5] - offset)
    end
    frame.riseTween = kit.tween(duration or 0.18, function(e) place(dy * (1 - e)) end, function()
        place(0)
        frame.riseTween, frame.riseBase = nil, nil
    end)
end

--- Shows a frame by fading it in (and, with `rise`, sliding it up that many pixels).
function kit.reveal(frame, duration, rise)
    frame:SetAlpha(0)
    frame:Show()
    kit.fade(frame, 1, duration or 0.16)
    if rise then kit.rise(frame, rise, duration or 0.16) end
end

--- Hides a frame by fading it out; its alpha is whole again when it is hidden.
function kit.dismiss(frame, duration)
    if not frame:IsShown() then return end
    kit.fade(frame, 0, duration or 0.12, function()
        frame:Hide()
        frame:SetAlpha(1)
    end)
end

-- ------------------------------------------------------------------ Drawing parts

function kit.solid(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(WHITE)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end

--- A one-pixel frame round `f` (a texture per side), coloured by kit.edge().
function kit.border(f, layer)
    local e = {}
    for i = 1, 4 do
        e[i] = f:CreateTexture(nil, layer or "BORDER")
        e[i]:SetTexture(WHITE)
    end
    e[1]:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    e[1]:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    e[2]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    e[3]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    e[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    e[4]:SetWidth(1)
    return e
end

function kit.edge(e, c, a)
    for _, texture in ipairs(e) do texture:SetVertexColor(c[1], c[2], c[3], a or 1) end
end

local function gradient(texture, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if texture.SetGradientAlpha then
        texture:SetGradientAlpha(orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    else
        texture:SetVertexColor(r2, g2, b2, a2 * 0.4)
    end
end
kit.gradient = gradient

local KNOWN_SIZES = { 11, 12, 13, 15, 16, 20, 24 }
function kit.font(fs, size, fallback)
    local pick = KNOWN_SIZES[1]
    for _, known in ipairs(KNOWN_SIZES) do
        if known <= (size or 13) then pick = known end
    end
    fs:SetFontObject(_G["AzeriteFont" .. pick .. "Outline"] or fallback or GameFontHighlightSmall)
    fs:SetShadowOffset(0, 0)
end

function kit.text(parent, size, fallback, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    kit.font(fs, size, fallback)
    color = color or C.offwhite
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    return fs
end

--- The editor's frame: dark ground, violet border, a soft violet glow from the top.
function kit.skin(frame, glowHeight)
    frame:SetBackdrop(kit.backdrop)
    frame:SetBackdropColor(0.025, 0.025, 0.035, 0.97)
    frame:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.85)
    local glow = kit.solid(frame, "BACKGROUND", C.accent[1], C.accent[2], C.accent[3], 0.06)
    glow:SetPoint("TOPLEFT", frame, "TOPLEFT", kit.insetX, -kit.insetY)
    glow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -kit.insetX, -kit.insetY)
    glow:SetHeight(glowHeight or 106)
    gradient(glow, "VERTICAL", C.accent[1], C.accent[2], C.accent[3], 0, C.accent[1], C.accent[2], C.accent[3], 0.15)
    return glow
end

--- A label over a line of the page, as the Proving Grounds' column headings: `HEADING ———`.
function kit.heading(parent, label)
    local fs = kit.text(parent, 11, GameFontDisableSmall, C.gray)
    fs:SetText(label)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture(WHITE)
    line:SetVertexColor(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
    fs.line = line
    return fs
end

-- ------------------------------------------------------------------ Buttons

local function enabledState(b)
    local state = b:IsEnabled()
    return state and state ~= 0
end

local function paintButton(b)
    local enabled = enabledState(b)
    local heat = enabled and (b.heat or 0) or 0
    local text
    if not enabled then
        text = C.gray
    elseif b.color then
        text = mix(b.color, C.title, heat * 0.5)
    elseif b.selected or b.primary then
        text = mix(C.title, C.gold, 0.4)
    else
        text = mix(C.offwhite, C.title, heat)
    end
    b.text:SetTextColor(text[1], text[2], text[3])
    local tint = b.tint or { 1, 1, 1 }
    local shade = b.selected and 0.26 or lerp(0.09, 0.2, heat)
    if b.primary and enabled then
        b.ground:SetVertexColor(lerp(0.22, 0.34, heat), lerp(0.17, 0.26, heat), lerp(0.04, 0.06, heat), 0.97)
    else
        b.ground:SetVertexColor(shade * tint[1] + 0.02, shade * tint[2] + 0.02, shade * tint[3] + 0.03, 0.95)
    end
    local edge
    if b.selected or (b.primary and enabled) then
        edge = b.color or C.gold
        kit.edge(b.edge, edge, b.selected and 0.9 or lerp(0.6, 0.95, heat))
    else
        edge = mix({ 0.24, 0.23, 0.26 }, { 0.55, 0.5, 0.35 }, enabled and heat or 0)
        kit.edge(b.edge, edge, 1)
    end
    if b.selected then b.bar:Show() else b.bar:Hide() end
end

local function warm(b, target)
    if b.heatTween then kit.cancel(b.heatTween) end
    local from = b.heat or 0
    b.heatTween = kit.tween(0.12, function(e)
        b.heat = lerp(from, target, e)
        paintButton(b)
    end, function()
        b.heat, b.heatTween = target, nil
        paintButton(b)
    end)
end

--- A flat button: dark ground, a faint shine, a one-pixel frame that warms on hover.
--- Fields: `selected` (gold frame and underline), `primary` (gold ground), `color`, `tint`, `tip`.
--- `b.Paint()` repaints after a field changes; `b:SetText()` and `b:GetFontString()` are the label's.
function kit.button(parent, label, width, height, onClick, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b:RegisterForClicks("LeftButtonUp")
    b.ground = kit.solid(b, "BACKGROUND", 0.1, 0.1, 0.1)
    b.ground:SetAllPoints(b)
    b.shine = b:CreateTexture(nil, "BORDER")
    b.shine:SetTexture(WHITE)
    b.shine:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.shine:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
    b.shine:SetHeight(math.max(2, math.floor(height / 2)))
    gradient(b.shine, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.06)
    b.edge = kit.border(b, "ARTWORK")
    b.bar = kit.solid(b, "OVERLAY", C.gold[1], C.gold[2], C.gold[3], 0.85)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 3)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 3)
    b.bar:SetHeight(1)
    b.text = kit.text(b, size or 13, GameFontHighlightSmall, C.offwhite)
    b.text:SetJustifyH("CENTER")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text:SetWidth(math.max(8, width - 8))
    b.text:SetText(label or "")
    b.heat = 0
    b.SetText = function(self, value) self.text:SetText(value) end
    b.GetText = function(self) return self.text:GetText() end
    b.GetFontString = function(self) return self.text end
    local nativeEnable, nativeDisable = b.Enable, b.Disable
    b.Enable = function(self)
        nativeEnable(self)
        paintButton(self)
    end
    b.Disable = function(self)
        nativeDisable(self)
        paintButton(self)
    end
    b.Paint = function() paintButton(b) end
    b:SetScript("OnEnter", function(self)
        warm(self, 1)
        if self.tip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        warm(self, 0)
        if self.tip and GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnMouseDown", function(self)
        if enabledState(self) then self.text:SetPoint("CENTER", self, "CENTER", 0, -1) end
    end)
    b:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", self, "CENTER", 0, 0) end)
    b:SetScript("OnClick", onClick)
    paintButton(b)
    return b
end

-- ------------------------------------------------------------------ Entry boxes and scroll bars

local function paintInput(e)
    local on = e.focused
    kit.edge(e.edge, on and C.gold or { 0.3, 0.29, 0.32 }, on and 0.85 or 1)
    e.ground:SetVertexColor(on and 0.05 or 0.02, on and 0.05 or 0.02, on and 0.07 or 0.03, 0.95)
end

--- A flat entry box. spec: hint (grey text while empty), clear (an x that empties it), letters.
--- `e.onChange(text)` is called on each edit, `e.onEnter(text)` on Enter.
function kit.input(parent, width, height, spec)
    spec = spec or {}
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width, height or 24)
    e:SetAutoFocus(false)
    e:SetFontObject(GameFontHighlightSmall)
    e:SetTextInsets(8, spec.clear and 24 or 8, 0, 0)
    if spec.letters then e:SetMaxLetters(spec.letters) end
    e.ground = kit.solid(e, "BACKGROUND", 0.02, 0.02, 0.03, 0.95)
    e.ground:SetAllPoints(e)
    e.edge = kit.border(e, "BORDER")
    e.hint = kit.text(e, 12, GameFontDisableSmall, C.dim)
    e.hint:SetPoint("LEFT", e, "LEFT", 9, 0)
    e.hint:SetText(spec.hint or "")
    if spec.clear then
        e.clear = CreateFrame("Button", nil, e)
        e.clear:SetSize(18, 18)
        e.clear:SetPoint("RIGHT", e, "RIGHT", -3, 0)
        e.clear.glyph = kit.text(e.clear, 13, GameFontNormal, C.gray)
        e.clear.glyph:SetPoint("CENTER", e.clear, "CENTER", 0, 1)
        e.clear.glyph:SetText("x")
        e.clear:SetScript("OnEnter", function(self) self.glyph:SetTextColor(C.title[1], C.title[2], C.title[3]) end)
        e.clear:SetScript("OnLeave", function(self) self.glyph:SetTextColor(C.gray[1], C.gray[2], C.gray[3]) end)
        e.clear:SetScript("OnClick", function()
            e:SetText("")
            e:SetFocus()
        end)
        e.clear:Hide()
    end
    local function sync()
        local empty = e:GetText() == ""
        if empty and not e.focused then e.hint:Show() else e.hint:Hide() end
        if e.clear then if empty then e.clear:Hide() else e.clear:Show() end end
    end
    e:SetScript("OnEditFocusGained", function()
        e.focused = true
        paintInput(e)
        sync()
    end)
    e:SetScript("OnEditFocusLost", function()
        e.focused = nil
        paintInput(e)
        sync()
    end)
    e:SetScript("OnTextChanged", function()
        sync()
        if e.onChange then e.onChange(e:GetText()) end
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if self.onEnter then self.onEnter(self:GetText()) end
    end)
    paintInput(e)
    sync()
    return e
end

--- A thin vertical scroll bar. onChange(value) gets the dragged position in pixels.
function kit.scrollbar(parent, height, onChange)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(8, height)
    s:SetOrientation("VERTICAL")
    s:SetMinMaxValues(0, 1)
    s:SetValueStep(1)
    s:SetThumbTexture(WHITE)
    s.thumb = s:GetThumbTexture()
    s.thumb:SetSize(8, 28)
    s.thumb:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.75)
    local track = kit.solid(s, "BACKGROUND", 1, 1, 1, 0.06)
    track:SetPoint("TOPLEFT", s, "TOPLEFT", 3, 0)
    track:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -3, 0)
    s:SetScript("OnValueChanged", function(self, value)
        if not self.syncing and onChange then onChange(value) end
    end)
    --- Moves the thumb without calling onChange; `range` is the scrollable pixels.
    function s:Sync(value, range, viewport, content)
        self.syncing = true
        self:SetMinMaxValues(0, math.max(1, range))
        self:SetValue(clamp(value, 0, math.max(1, range)))
        self.syncing = nil
        self.thumb:SetHeight(clamp(height * viewport / math.max(1, content), 24, height))
        if range > 0 then self:Show() else self:Hide() end
    end
    return s
end

-- ------------------------------------------------------------------ Windows

--- A Proving-Grounds-style window: head (crest, title, subtitle, close, figures), a gold rule, and
--- an inner area. spec: name, width, height, title, subtitle, icon, y (offset), onClose.
--- Returns win with .frame .inner .head .title .subtitle .crest and win:Chip(label, width, big).
function kit.window(spec)
    local win = { chips = {} }
    local f = CreateFrame("Frame", spec.name, UIParent)
    f:SetSize(spec.width, spec.height)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, spec.y or 30)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetBackdrop(kit.backdrop)
    f:SetBackdropColor(0.025, 0.025, 0.035, 0.97)
    f:SetBackdropBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.85)
    f:Hide()
    if spec.name and UISpecialFrames then table.insert(UISpecialFrames, spec.name) end
    win.frame = f

    local inner = CreateFrame("Frame", nil, f)
    inner:SetPoint("TOPLEFT", f, "TOPLEFT", kit.insetX, -kit.insetY)
    inner:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -kit.insetX, kit.insetY)
    win.inner = inner

    local glow = inner:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(WHITE)
    glow:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0)
    glow:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, 0)
    glow:SetHeight(150)
    gradient(glow, "VERTICAL", C.accent[1], C.accent[2], C.accent[3], 0, C.accent[1], C.accent[2], C.accent[3], 0.16)

    local head = CreateFrame("Frame", nil, inner)
    head:SetPoint("TOPLEFT", inner, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", inner, "TOPRIGHT", 0, 0)
    head:SetHeight(70)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() f:StartMoving() end)
    head:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    win.head = head

    local crest = CreateFrame("Frame", nil, head)
    crest:SetSize(46, 46)
    crest:SetPoint("LEFT", head, "LEFT", 16, -2)
    crest.icon = crest:CreateTexture(nil, "ARTWORK")
    crest.icon:SetAllPoints(crest)
    crest.icon:SetTexture("Interface\\Icons\\" .. (spec.icon or "INV_Misc_Map_01"))
    crest.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    kit.edge(kit.border(crest, "OVERLAY"), C.gold, 0.8)
    win.crest = crest

    win.title = kit.text(head, 24, GameFontNormalLarge, C.normal)
    win.title:SetPoint("TOPLEFT", crest, "TOPRIGHT", 12, 2)
    win.title:SetText(spec.title or "")
    win.subtitle = kit.text(head, 12, GameFontHighlightSmall, C.gray)
    win.subtitle:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 1, -5)
    win.subtitle:SetText(spec.subtitle or "")

    local close = CreateFrame("Button", nil, head)
    close:SetFrameLevel(head:GetFrameLevel() + 5)
    close:RegisterForClicks("LeftButtonUp")
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", head, "TOPRIGHT", -8, -6)
    close.label = kit.text(close, 20, GameFontNormal, C.gray)
    close.label:SetPoint("CENTER", close, "CENTER", 0, 1)
    close.label:SetText("x")
    close:SetScript("OnEnter", function(self) self.label:SetTextColor(C.title[1], C.title[2], C.title[3]) end)
    close:SetScript("OnLeave", function(self) self.label:SetTextColor(C.gray[1], C.gray[2], C.gray[3]) end)
    close:SetScript("OnClick", function() f:Hide() end)
    win.close = close

    local rule = inner:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(WHITE)
    rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 12, 0)
    rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -12, 0)
    rule:SetHeight(1)
    gradient(rule, "HORIZONTAL", C.gold[1], C.gold[2], C.gold[3], 0.05, C.gold[1], C.gold[2], C.gold[3], 0.5)

    --- A figure at the right of the head: a label over a value, newest to the left of the rest.
    function win:Chip(label, width, big)
        local c = CreateFrame("Frame", nil, head)
        c:SetSize(width, 46)
        c.ground = kit.solid(c, "BACKGROUND", 1, 1, 1, 0.035)
        c.ground:SetAllPoints(c)
        kit.edge(kit.border(c, "BORDER"), { 1, 1, 1 }, 0.07)
        c.label = kit.text(c, 11, GameFontDisableSmall, C.gray)
        c.label:SetPoint("TOP", c, "TOP", 0, -6)
        c.label:SetJustifyH("CENTER")
        c.label:SetText(label)
        c.value = kit.text(c, big and 20 or 16, GameFontHighlight, big and C.title or C.offwhite)
        c.value:SetPoint("BOTTOM", c, "BOTTOM", 0, 6)
        c.value:SetJustifyH("CENTER")
        local x = -44
        for _, other in ipairs(self.chips) do x = x - other.width - 6 end
        c.width = width
        c:SetPoint("RIGHT", head, "RIGHT", x, -2)
        self.chips[#self.chips + 1] = c
        function c:Set(value) self.value:SetText(value) end
        return c
    end

    f:HookScript("OnHide", function() f:StopMovingOrSizing() end)
    return win
end

--- Shows `win.frame` with a short fade and rise (the window's one-point anchor survives dragging).
function kit.open(win)
    if win.frame:IsShown() then return end
    kit.reveal(win.frame, 0.18, 14)
end

-- ------------------------------------------------------------------ The virtual grid

--- A scrolling grid that keeps only the cells on screen (and one row more) and binds them to the
--- entries in view. spec:
---   cellW, cellH, gap (6), minCols (1), maxCols
---   make(i, content) -> a cell (a frame; its size is set by the grid)
---   bind(cell, item, index)   called when a cell takes a new entry (or after Refresh)
---   unbind(cell)              called when a cell loses its entry (optional)
---   resized(cell, w, h)       called when the cell size changes (optional)
--- Methods: g:Resize(w, h), g:SetItems(list, keepOffset), g:Refresh(), g:ScrollToTop(), g:Count().
--- g.viewport is the frame to anchor; the caller keeps its size through Resize, not through anchors.
function kit.grid(parent, spec)
    local gap = spec.gap or 6
    local g = { items = {}, cells = {}, cols = 1, gap = gap, offset = 0, target = 0, viewW = 100, viewH = 100,
        cellW = spec.cellW, cellH = spec.cellH, rowH = spec.cellH + gap, poolRows = 1 }
    g.viewport = CreateFrame("ScrollFrame", nil, parent)
    g.content = CreateFrame("Frame", nil, g.viewport)
    g.viewport:SetScrollChild(g.content)
    g.content:SetSize(100, 100)

    local function range() return math.max(0, g.contentH - g.viewH) end

    g.bar = kit.scrollbar(parent, 100, function(value)
        g.offset, g.target = value, value
        g.viewport:SetVerticalScroll(value)
        g:Paint()
    end)

    function g:Paint()
        local firstRow = math.floor(self.offset / self.rowH)
        local cols, count = self.cols, #self.items
        for i = 1, self.poolRows * cols do
            local cell = self.cells[i]
            local col, slot = (i - 1) % cols, math.floor((i - 1) / cols)
            local gridRow = firstRow + (slot - firstRow) % self.poolRows
            local index = gridRow * cols + col + 1
            if index <= count then
                if cell.gridRow ~= gridRow or cell.gridCol ~= col or cell.gridCols ~= cols then
                    cell.gridRow, cell.gridCol, cell.gridCols = gridRow, col, cols
                    cell:ClearAllPoints()
                    cell:SetPoint("TOPLEFT", self.content, "TOPLEFT", col * (self.cellW + gap), -gridRow * self.rowH)
                end
                if cell.boundIndex ~= index or cell.boundItem ~= self.items[index] then
                    cell.boundIndex, cell.boundItem = index, self.items[index]
                    spec.bind(cell, self.items[index], index)
                end
                cell:Show()
            elseif cell.boundIndex then
                cell.boundIndex, cell.boundItem, cell.gridRow = nil, nil, nil
                if spec.unbind then spec.unbind(cell) end
                cell:Hide()
            else
                cell:Hide()
            end
        end
    end

    function g:Layout()
        local w, h = self.viewW, self.viewH
        local cols = math.max(spec.minCols or 1, math.floor((w + gap) / (spec.cellW + gap)))
        if spec.maxCols then cols = math.min(cols, spec.maxCols) end
        local cellW = (w + gap) / cols - gap
        local widthChanged = math.abs(cellW - self.cellW) > 0.01
        self.cols, self.cellW = cols, cellW
        self.poolRows = math.ceil(h / self.rowH) + 1
        self.contentH = math.max(h, math.ceil(#self.items / cols) * self.rowH - gap)
        self.content:SetSize(w, self.contentH)
        for i = 1, self.poolRows * cols do
            local cell = self.cells[i]
            if not cell then
                cell = spec.make(i, self.content)
                self.cells[i] = cell
                widthChanged = true
                cell.boundIndex = nil
            end
            cell:SetSize(cellW, spec.cellH)
            if widthChanged and spec.resized then spec.resized(cell, cellW, spec.cellH) end
        end
        for i = self.poolRows * cols + 1, #self.cells do
            local cell = self.cells[i]
            if cell.boundIndex and spec.unbind then spec.unbind(cell) end
            cell.boundIndex, cell.boundItem, cell.gridRow = nil, nil, nil
            cell:Hide()
        end
        for _, cell in ipairs(self.cells) do cell.gridRow = nil end
        self.offset = clamp(self.offset, 0, range())
        self.target = clamp(self.target, 0, range())
        self.viewport:SetVerticalScroll(self.offset)
        self.bar:Sync(self.offset, range(), h, self.contentH)
        self:Paint()
    end

    function g:Resize(w, h)
        w, h = math.floor(w + 0.5), math.floor(h + 0.5)
        if w == self.viewW and h == self.viewH and self.laidOut then return end
        self.viewW, self.viewH, self.laidOut = w, h, true
        self.viewport:SetSize(w, h)
        self.bar:SetHeight(h)
        self:Layout()
    end

    function g:SetItems(list, keepOffset)
        self.items = list
        if not keepOffset then self.offset, self.target = 0, 0 end
        for _, cell in ipairs(self.cells) do cell.boundIndex, cell.boundItem = nil, nil end
        self:Layout()
    end

    function g:Refresh()
        for _, cell in ipairs(self.cells) do cell.boundIndex = nil end
        self:Paint()
    end

    --- The list grew at its end (a scan still running): the content gets taller, the cells stay.
    function g:Grown()
        self.contentH = math.max(self.viewH, math.ceil(#self.items / self.cols) * self.rowH - gap)
        self.content:SetSize(self.viewW, self.contentH)
        self.bar:Sync(self.offset, range(), self.viewH, self.contentH)
        self:Paint()
    end

    function g:ScrollToTop()
        self.offset, self.target = 0, 0
        self.viewport:SetVerticalScroll(0)
        self.bar:Sync(0, range(), self.viewH, self.contentH)
        self:Paint()
    end

    function g:Count() return #self.items end

    --- Scrolls by `rows` rows, softly.
    function g:ScrollBy(rows)
        self.target = clamp(self.target + rows * self.rowH, 0, range())
    end

    local function onWheel(_, delta) g:ScrollBy(-delta * 0.9) end
    g.viewport:EnableMouseWheel(true)
    g.viewport:SetScript("OnMouseWheel", onWheel)
    g.bar:EnableMouseWheel(true)
    g.bar:SetScript("OnMouseWheel", onWheel)
    g.onWheel = onWheel

    local last
    g.viewport:SetScript("OnUpdate", function()
        local now = GetTime()
        local dt = last and math.min(0.1, now - last) or 0.016
        last = now
        if math.abs(g.target - g.offset) < 0.5 then
            if g.offset ~= g.target then
                g.offset = g.target
                g.viewport:SetVerticalScroll(g.offset)
                g.bar:Sync(g.offset, range(), g.viewH, g.contentH)
                g:Paint()
            end
            return
        end
        g.offset = g.offset + (g.target - g.offset) * math.min(1, dt * 16)
        g.viewport:SetVerticalScroll(g.offset)
        g.bar:Sync(g.offset, range(), g.viewH, g.contentH)
        g:Paint()
    end)
    return g
end

-- ------------------------------------------------------------------ Folders, scans and list rows

--- A tree of the folders in a sorted list of backslash paths, built a slice at a time:
--- t:Step(names, slice) until t.built; t:NodeAt("world\\azeroth\\") finds a folder's node; node.count
--- is how many paths lie below it; kit.treeKids(node) lists its folders by name.
function kit.tree(maxDepth)
    local t = { root = { name = "", path = "", count = 0, kids = {} }, built = false, i = 1, maxDepth = maxDepth or 5 }
    function t:Step(names, slice)
        local last = math.min(#names, self.i + slice - 1)
        local root, depth = self.root, self.maxDepth
        for i = self.i, last do
            local path = names[i]
            local node, pos, level = root, 1, 0
            node.count = node.count + 1
            while level < depth do
                local slash = path:find("\\", pos, true)
                if not slash then break end
                local name = path:sub(pos, slash - 1)
                local kid = node.kids[name]
                if not kid then
                    kid = { name = name, path = path:sub(1, slash), count = 0, kids = {} }
                    node.kids[name] = kid
                    node.order = nil
                end
                kid.count = kid.count + 1
                node, pos, level = kid, slash + 1, level + 1
            end
        end
        self.i = last + 1
        if self.i > #names then self.built = true end
    end
    function t:NodeAt(folder)
        local node = self.root
        for part in folder:gmatch("[^\\]+") do
            node = node.kids[part]
            if not node then return nil end
        end
        return node
    end
    return t
end

function kit.treeKids(node)
    if not node.order then
        local list = {}
        for _, kid in pairs(node.kids) do list[#list + 1] = kid end
        table.sort(list, function(a, b) return a.name < b.name end)
        node.order = list
    end
    return node.order
end

--- A scan of `source` (a list) for the entries `match(entry)` accepts, a slice per t:Step():
--- t.out grows, t.done turns true at the end. Step() says whether the output grew.
function kit.scan(source, match, slice)
    local t = { source = source, match = match, i = 1, out = {}, done = false, slice = slice or 4000 }
    if #source == 0 then t.done = true end
    function t:Step()
        if self.done then return false end
        local source_, out, test = self.source, self.out, self.match
        local last = math.min(#source_, self.i + self.slice - 1)
        local before = #out
        for i = self.i, last do
            local entry = source_[i]
            if test(entry) then out[#out + 1] = entry end
        end
        self.i = last + 1
        if self.i > #source_ then self.done = true end
        return #out ~= before
    end
    return t
end

--- A list row (a button with a gold bar at its left edge when `on`): `.icon` (hidden unless
--- `withIcon`), `.label`, `.count`. Anchored TOPLEFT/TOPRIGHT at `y` inside `parent`, 6 px in.
--- Set row.on and call row.Paint().
function kit.listRow(parent, y, withIcon)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(26)
    b:RegisterForClicks("LeftButtonUp")
    b.ground = kit.solid(b, "BACKGROUND", 1, 1, 1, 0)
    b.ground:SetAllPoints(b)
    b.bar = kit.solid(b, "ARTWORK", C.gold[1], C.gold[2], C.gold[3], 1)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.bar:SetWidth(3)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if not withIcon then b.icon:Hide() end
    b.label = kit.text(b, 13, GameFontHighlight, C.offwhite)
    b.label:SetPoint("LEFT", b, "LEFT", withIcon and 36 or 12, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -52, 0)
    b.count = kit.text(b, 12, GameFontHighlightSmall, C.gray)
    b.count:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    b.count:SetJustifyH("RIGHT")
    b.Paint = function()
        local hot = b.hover and not b.on
        b.ground:SetVertexColor(1, 1, 1, b.on and 0.09 or hot and 0.05 or 0)
        if b.on then b.bar:Show() else b.bar:Hide() end
        local c = (b.on or hot) and C.title or C.offwhite
        b.label:SetTextColor(c[1], c[2], c[3])
    end
    b:SetScript("OnEnter", function(self)
        self.hover = true
        self.Paint()
    end)
    b:SetScript("OnLeave", function(self)
        self.hover = nil
        self.Paint()
    end)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, y)
    b.Paint()
    return b
end

-- ------------------------------------------------------------------ Loading dots

--- Three dots that pulse while `active`; the shape of "waiting for an answer".
function kit.dots(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(36, 10)
    f.dots = {}
    for i = 1, 3 do
        local d = kit.solid(f, "OVERLAY", C.accent[1], C.accent[2], C.accent[3], 0.9)
        d:SetSize(6, 6)
        d:SetPoint("LEFT", f, "LEFT", (i - 1) * 12, 0)
        f.dots[i] = d
    end
    f:SetScript("OnUpdate", function(self)
        local t = GetTime() * 3
        for i, d in ipairs(self.dots) do
            d:SetAlpha(0.25 + 0.75 * math.max(0, math.sin(t - i * 0.7)))
        end
    end)
    f:Hide()
    return f
end
