-- MiniChat - 设置窗口 (/mchat)
-- 和本系列其它插件同一套样式:深色底、左侧黄字分类、一行一项、右上角 X。

local ADDON, ns = ...

local WHITE = "Interface\\Buttons\\WHITE8X8"
local GOLD = { 1.00, 0.82, 0.00 }
local TEXT = { 0.90, 0.90, 0.90 }
local DIM  = { 0.55, 0.55, 0.55 }
local BLUE = { 0.40, 0.65, 0.90 }

-- 每一页有哪些项。type 缺省是开关;"choice" 一排互斥按钮;"text" 输入框;"button" 按钮。
-- reload = true:这一项只在登录时生效,改动后直接重载界面。
local PAGES = {
  { "显示", {
    { key = "chatBar", text = "频道快捷按钮" },
    { key = "barScale", text = "快捷按钮大小 (%)", type = "slider", min = 80, max = 200, step = 10, need = "chatBar" },
    { key = "barX", text = "快捷按钮左右", type = "slider", min = -40, max = 200, step = 1, need = "chatBar" },
    { key = "barY", text = "快捷按钮上下", type = "slider", min = -20, max = 80, step = 1, need = "chatBar" },
    { key = "sideScale", text = "侧边按钮大小 (%)", type = "slider", min = 80, max = 200, step = 10 },
    { key = "sideX", text = "侧边按钮左右", type = "slider", min = -20, max = 40, step = 1 },
    { key = "sideY", text = "侧边按钮上下", type = "slider", min = -150, max = 20, step = 1 },
    { key = "classColor", text = "名字按职业着色" },
    { key = "shortNames", text = "频道名缩写" },
    { key = "timestamps", text = "时间戳" },
    { key = "tsFormat", text = "时间格式", type = "choice",
      choices = { { "HM", "时:分" }, { "HMS", "时:分:秒" } } },
    { key = "tabStrip", text = "标签小竖条" },
    -- 每个聊天标签一行颜色;行名就是标签上的名字(没有这个标签的行不显示)
    { type = "color", tab = 1 }, { type = "color", tab = 2 }, { type = "color", tab = 3 }, { type = "color", tab = 4 },
    { type = "color", tab = 5 }, { type = "color", tab = 6 }, { type = "color", tab = 7 },
  } },
  { "密语", {
    { key = "whisper", text = "密语记录" },
    { text = "密语窗口", type = "button", label = "打开", click = function() if ns.ToggleWhisper then ns.ToggleWhisper() end end,
      need = "whisper" },
    { key = "whisperKeep", text = "记录跨登录保存", need = "whisper" },
    { key = "whisperSound", text = "新密语提示音", need = "whisper" },
    { key = "whisperMax", text = "每人保留条数", type = "slider", min = 50, max = 500, step = 50, need = "whisper" },
    { text = "清空全部记录", type = "button", label = "清空", click = function() if ns.ClearWhispers then ns.ClearWhispers() end end,
      need = "whisper" },
  } },
  { "工具", {
    { key = "copyButton", text = "复制聊天按钮" },
    { key = "urlCopy", text = "点击网址复制" },
    { key = "tellTarget", text = "/tt 密语目标" },
    { text = "清理异常频道", type = "button", label = "清理", click = function() ns.CleanChannels() end },
  } },
  { "输入", {
    { key = "arrowKeys", text = "方向键不用按 Alt" },
    { key = "editTop", text = "输入框在上方", reload = true },
    { key = "hideButtons", text = "隐藏原生按钮", reload = true },
    { key = "modernScroll", text = "细线滚动条", reload = true },
    { key = "modernEdit", text = "平底输入框", reload = true },
    { key = "wheel", text = "滚轮加强" },
  } },
  { "提醒", {
    { key = "highlight", text = "点名高亮" },
    { key = "nameParts", text = "名字的一部分也算", need = "highlight" },
    { key = "keywords", text = "关键字", type = "text" },
  } },
  { "屏蔽广告", {
    { key = "spamOn", text = "屏蔽商业刷屏" },
    { key = "spamRepeat", text = "屏蔽重复消息", need = "spamOn" },
    { key = "spamHits", text = "命中几个词才屏蔽", type = "slider", min = 1, max = 3, step = 1, need = "spamOn" },
    { type = "words", need = "spamOn" },
    { type = "chanhead" },
    { type = "chan", n = 1 }, { type = "chan", n = 2 }, { type = "chan", n = 3 }, { type = "chan", n = 4 },
    { type = "chan", n = 5 }, { type = "chan", n = 6 }, { type = "chan", n = 7 }, { type = "chan", n = 8 },
    { type = "chan", n = 9 }, { type = "chan", n = 10 }, { type = "chan", n = 11 }, { type = "chan", n = 12 },
  } },
  { "通用", {
    { key = "minimap", text = "小地图按钮" },
    { key = "lang", text = "语言", type = "choice", reload = true,
      choices = { { "AUTO", "自动" }, { "zh", "中文" }, { "en", "English" } } },
  } },
}

local GAME_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local CJK_FONT = "Fonts\\ARKai_T.ttf" -- 客户端自带的中文字体
local clientLocale = GetLocale()
local CLIENT_IS_CJK = clientLocale == "zhCN" or clientLocale == "zhTW"

local function SetUIFont(obj, size)
  -- 非中文客户端上选了中文:游戏字体里没有汉字,先试自带的中文字体
  local first, second = GAME_FONT, CJK_FONT
  if not CLIENT_IS_CJK and ns.db and ns.db.lang == "zh" then first, second = CJK_FONT, GAME_FONT end
  obj:SetFont(first, size, "")
  if obj:GetFont() then return end
  obj:SetFont(second, size, "")
  if obj:GetFont() then return end
  obj:SetFontObject(GameFontHighlightSmall)
end

local W, H = 560, 330
local CX = 172
local MAX_W, MAX_H = 1200, 900 -- 右下角拖动的上限;下限就是默认大小
local ROW = 26

local window
local syncers = {}
local function Sync(fn) syncers[#syncers + 1] = fn end

local function SyncAll()
  for _, fn in ipairs(syncers) do fn() end
end

local function Changed()
  ns.Refresh()
  SyncAll()
end

------------------------------------------------------------------------
-- 基础控件
------------------------------------------------------------------------
local function Label(parent, text, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  SetUIFont(fs, size or 12)
  color = color or TEXT
  fs:SetTextColor(color[1], color[2], color[3], 1)
  fs:SetText(text and ns.L[text] or "") -- 所有界面文字都经过语言表
  return fs
end

local function Box(frame, r, g, b, er, eg, eb)
  local edge = frame:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints(frame)
  edge:SetColorTexture(er, eg, eb, 1)
  local fill = frame:CreateTexture(nil, "BORDER")
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  fill:SetColorTexture(r, g, b, 1)
  return fill, edge
end

local function Btn(parent, text, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.fill = Box(b, 0.17, 0.17, 0.17, 0.05, 0.05, 0.05)
  b.label = Label(b, text, 12, GOLD)
  b.label:SetPoint("CENTER")
  b:SetScript("OnEnter", function(self) self.fill:SetColorTexture(0.26, 0.26, 0.26, 1) end)
  b:SetScript("OnLeave", function(self) self.fill:SetColorTexture(0.17, 0.17, 0.17, 1) end)
  b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  return b
end

-- 设置页比窗口长时:超出的部分裁掉,用滚轮上下滚(右边有一条细细的位置标记)。
-- 页面建完、第一次显示时,把页面里的东西整体搬进一个可以上下移动的内框。
-- 页面用 p.y 记着内容排到了哪(负数),所以内容多高是知道的。
local function Scrollable(p)
  local inner, bar
  local scroll = 0
  local function Place()
    if not inner then return 0 end
    local view, total = p:GetHeight() or 0, -(p.y or 0)
    local max = math.max(0, total - view)
    scroll = math.max(0, math.min(max, scroll))
    inner:ClearAllPoints()
    inner:SetPoint("TOPLEFT", p, "TOPLEFT", 0, scroll)
    inner:SetWidth(math.max(1, p:GetWidth() or 1)) -- 窗口拉宽时跟着变宽
    if max > 0 then
      local len = math.max(20, view * view / total)
      bar:SetHeight(len)
      bar:ClearAllPoints()
      bar:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -(view - len) * scroll / max)
      bar:Show()
    else
      bar:Hide()
    end
    return max
  end
  -- 返回 true = 这页能滚(滑条据此决定滚轮是滚页面还是改数值)
  function p.Wheel(delta)
    if Place() <= 0 then return false end
    scroll = scroll - delta * (ROW + 1) * 2 -- 滚一下走两行
    Place()
    return true
  end
  local function Move(obj)
    local pts = {}
    for i = 1, obj:GetNumPoints() do pts[i] = { obj:GetPoint(i) } end
    obj:SetParent(inner)
    obj:ClearAllPoints()
    for _, pt in ipairs(pts) do
      if pt[2] == nil or pt[2] == p then pt[2] = inner end
      obj:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
    end
  end
  -- 页面里的滑条:这页能滚时,滚轮滚页面,不改数值(免得滚着滚着把数值改了)
  local function HookSliders(frame)
    for _, child in ipairs({ frame:GetChildren() }) do
      if child.IsObjectType and child:IsObjectType("Slider") then
        local old = child:GetScript("OnMouseWheel")
        child:SetScript("OnMouseWheel", function(self, delta)
          if p.Wheel(delta) then return end
          if old then old(self, delta) end
        end)
      end
      HookSliders(child)
    end
  end
  local function Setup()
    if inner then return end
    local kids, regions = { p:GetChildren() }, { p:GetRegions() }
    inner = CreateFrame("Frame", nil, p)
    inner:SetSize(math.max(1, p:GetWidth() or 1), 1) -- 和页面一样宽:贴着右边摆的东西位置不变
    bar = p:CreateTexture(nil, "OVERLAY")
    bar:SetColorTexture(1, 1, 1, 0.35)
    bar:SetWidth(2)
    for _, obj in ipairs(kids) do
      if not obj.stayOnPage then Move(obj) end -- 盖住整页的遮罩留在原处,不跟着滚
    end
    for _, obj in ipairs(regions) do Move(obj) end
    p:SetClipsChildren(true)
    HookSliders(inner)
  end
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, delta) p.Wheel(delta) end)
  p:HookScript("OnShow", function()
    if not pcall(Setup) then return end
    Place()
  end)
  p:HookScript("OnSizeChanged", function() if inner then Place() end end) -- 拖大小:重算能不能滚
end

local function Row(p, text)
  local r = CreateFrame("Frame", nil, p)
  r:SetPoint("TOPLEFT", 0, p.y)
  r:SetPoint("TOPRIGHT", 0, p.y) -- 左右都贴着页面:窗口拉宽,这一行跟着变宽
  r:SetHeight(ROW)
  local strip = r:CreateTexture(nil, "BACKGROUND")
  strip:SetAllPoints(r)
  strip:SetColorTexture(1, 1, 1, (p.n % 2 == 0) and 0.055 or 0.03)
  r.label = Label(r, text, 12)
  r.label:SetPoint("LEFT", 8, 0)
  p.y = p.y - ROW - 1
  p.lastRow = r
  p.n = p.n + 1
  return r
end

local function Toggle(p, item)
  local db = ns.db
  local r = Row(p, item.text)
  local b = CreateFrame("Button", nil, r)
  b:SetSize(20, 20)
  b:SetPoint("RIGHT", -6, 0)
  Box(b, 0.10, 0.10, 0.10, 0.32, 0.32, 0.32)
  local mark = b:CreateTexture(nil, "OVERLAY")
  mark:SetPoint("TOPLEFT", 4, -4)
  mark:SetPoint("BOTTOMRIGHT", -4, 4)
  mark:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 1)
  b:SetScript("OnClick", function()
    db[item.key] = not db[item.key]
    if item.reload then ReloadUI() return end
    Changed()
  end)
  Sync(function() mark:SetShown(db[item.key] and true or false) end)
end

local function Slider(p, item)
  local db = ns.db
  local r = Row(p, item.text)
  local val = Label(r, "", 12, { 1, 1, 1 })
  val:SetPoint("RIGHT", -10, 0)
  val:SetWidth(30)
  val:SetJustifyH("RIGHT")

  local s = CreateFrame("Slider", nil, r)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(180, 18)
  s:SetPoint("RIGHT", -50, 0)
  s:SetMinMaxValues(item.min, item.max)
  s:SetValueStep(item.step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(4)
  track:SetColorTexture(0.22, 0.22, 0.22, 1)
  s:SetThumbTexture(WHITE)
  local thumb = s:GetThumbTexture()
  thumb:SetSize(8, 18)
  thumb:SetVertexColor(0.62, 0.82, 1.00, 1)
  local fill = s:CreateTexture(nil, "BORDER")
  fill:SetHeight(4)
  fill:SetPoint("LEFT", track, "LEFT", 0, 0)
  fill:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
  fill:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 1)

  local function Snap(v)
    v = math.floor(v / item.step + 0.5) * item.step
    return math.max(item.min, math.min(item.max, v))
  end
  local syncing = false
  s:SetScript("OnValueChanged", function(_, v)
    v = Snap(v)
    val:SetText(v)
    if syncing then return end
    db[item.key] = v
    ns.Refresh()
  end)
  s:SetScript("OnMouseWheel", function(self, delta) self:SetValue(Snap(self:GetValue() + delta * item.step)) end)
  Sync(function()
    syncing = true
    s:SetValue(db[item.key])
    val:SetText(db[item.key])
    syncing = false
  end)
end

local function Choice(p, item)
  local db = ns.db
  local r = Row(p, item.text)
  local segW = 72
  local buttons = {}
  for i, c in ipairs(item.choices) do
    local b = CreateFrame("Button", nil, r)
    b:SetSize(segW, 20)
    b:SetPoint("RIGHT", -6 - (#item.choices - i) * (segW + 2), 0)
    b.fill, b.edge = Box(b, 0.15, 0.15, 0.15, 0.05, 0.05, 0.05)
    b.label = Label(b, c[2], 12)
    b.label:SetPoint("CENTER")
    b.value = c[1]
    b:SetScript("OnClick", function()
      db[item.key] = c[1]
      if item.reload then ReloadUI() return end -- 界面文字只在创建时取一次,换语言直接重载
      Changed()
    end)
    buttons[i] = b
  end
  Sync(function()
    for _, b in ipairs(buttons) do
      if db[item.key] == b.value then
        b.fill:SetColorTexture(0.36, 0.29, 0.05, 1)
        b.edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        b.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3], 1)
      else
        b.fill:SetColorTexture(0.15, 0.15, 0.15, 1)
        b.edge:SetColorTexture(0.05, 0.05, 0.05, 1)
        b.label:SetTextColor(TEXT[1], TEXT[2], TEXT[3], 1)
      end
    end
  end)
end

-- 输入框:回车或点到别处时保存
local function TextBox(p, item)
  local db = ns.db
  local r = Row(p, item.text)
  local box = CreateFrame("EditBox", nil, r)
  box:SetSize(250, 20)
  box:SetPoint("RIGHT", -6, 0)
  box:SetAutoFocus(false)
  SetUIFont(box, 12)
  box:SetTextColor(1, 1, 1, 1)
  box:SetTextInsets(6, 6, 0, 0)
  box:SetMaxLetters(200)
  Box(box, 0.10, 0.10, 0.10, 0.32, 0.32, 0.32)
  local function Save(self)
    db[item.key] = strtrim(self:GetText() or "")
    self:ClearFocus()
  end
  box:SetScript("OnEnterPressed", Save)
  box:SetScript("OnEditFocusLost", Save)
  box:SetScript("OnEscapePressed", function(self)
    self:SetText(db[item.key] or "")
    self:ClearFocus()
  end)
  Sync(function() if not box:HasFocus() then box:SetText(db[item.key] or "") end end)
end

-- 一行文字 + 右边一个按钮
local function ActionRow(p, item)
  local r = Row(p, item.text)
  local b = Btn(r, item.label, 80, 20, item.click)
  b:SetPoint("RIGHT", -6, 0)
end

-- 屏蔽词:一个多行大框,词之间用空格隔开;下面一行"恢复默认词"
local function WordsBox(p, item)
  local db = ns.db
  local H = 120
  local r = CreateFrame("Frame", nil, p)
  r:SetPoint("TOPLEFT", 0, p.y)
  r:SetPoint("TOPRIGHT", 0, p.y)
  r:SetHeight(H + 30)
  local title = Label(r, "屏蔽词(空格隔开)", 12)
  title:SetPoint("TOPLEFT", 8, -6)
  local reset = Btn(r, "恢复默认词", 90, 20, function()
    db.spamWords = nil
    SyncAll()
  end)
  reset:SetPoint("TOPRIGHT", -6, -3)
  local bg = CreateFrame("Frame", nil, r)
  bg:SetPoint("TOPLEFT", 6, -28)
  bg:SetPoint("BOTTOMRIGHT", -6, 2)
  Box(bg, 0.10, 0.10, 0.10, 0.32, 0.32, 0.32)
  local box = CreateFrame("EditBox", nil, bg)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetPoint("TOPLEFT", 6, -5)
  box:SetPoint("BOTTOMRIGHT", -6, 5)
  SetUIFont(box, 12)
  box:SetTextColor(1, 1, 1, 1)
  box:SetMaxLetters(4000)
  bg:EnableMouse(true)
  bg:SetScript("OnMouseDown", function() box:SetFocus() end)
  local function Save(self)
    local t = strtrim((self:GetText() or ""):gsub("[\r\n]+", " "))
    db.spamWords = (t ~= ns.SPAM_WORDS) and t or nil
  end
  box:SetScript("OnEditFocusLost", Save)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  Sync(function() if not box:HasFocus() then box:SetText(db.spamWords or ns.SPAM_WORDS) end end)
  p.y = p.y - (H + 30) - 1
  p.lastRow = r
  p.n = p.n + 1
end

-- 屏蔽哪些频道:说、喊话 + 当前加入的数字频道,一行一个勾(默认都勾上)
local function ChanHead(p)
  local r = Row(p, "")
  r.label:SetText("")
  local t = Label(r, "屏蔽哪些频道(小队、团队、公会、密语不管)", 12, GOLD)
  t:SetPoint("LEFT", 8, 0)
end

local function ChanRow(p, item)
  local db = ns.db
  local r = Row(p, "")
  local b = CreateFrame("Button", nil, r)
  b:SetSize(20, 20)
  b:SetPoint("RIGHT", -6, 0)
  Box(b, 0.10, 0.10, 0.10, 0.32, 0.32, 0.32)
  local mark = b:CreateTexture(nil, "OVERLAY")
  mark:SetPoint("TOPLEFT", 4, -4)
  mark:SetPoint("BOTTOMRIGHT", -4, 4)
  mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  local key
  b:SetScript("OnClick", function()
    if not key then return end
    db.spamOff = db.spamOff or {}
    db.spamOff[key] = (not db.spamOff[key]) and true or nil
    SyncAll()
  end)
  Sync(function()
    local list = {}
    for _, c in ipairs(ns.SPAM_FIXED) do list[#list + 1] = { c[1], ns.L[c[2]] } end
    for _, name in ipairs(ns.SpamChannels and ns.SpamChannels() or {}) do list[#list + 1] = { name, name } end
    local c = list[item.n]
    key = c and c[1]
    r:SetShown(c and true or false)
    if not c then return end
    r.label:SetText(c[2])
    mark:SetShown(not (db.spamOff and db.spamOff[key]))
    r:SetAlpha(db.spamOn and 1 or 0.3)
    b:EnableMouse(db.spamOn and true or false)
  end)
end

local function OpenColorPicker(color)
  local prev = { r = color.r, g = color.g, b = color.b }
  local function Apply(r, g, b)
    color.r, color.g, color.b = r, g, b
    Changed()
  end
  if not ColorPickerFrame then return end
  if ColorPickerFrame.SetupColorPickerAndShow then
    ColorPickerFrame:SetupColorPickerAndShow({
      r = prev.r, g = prev.g, b = prev.b, hasOpacity = false,
      swatchFunc = function() Apply(ColorPickerFrame:GetColorRGB()) end,
      cancelFunc = function() Apply(prev.r, prev.g, prev.b) end,
    })
  else
    ColorPickerFrame.hasOpacity = false
    ColorPickerFrame.previousValues = prev
    ColorPickerFrame.func = function() Apply(ColorPickerFrame:GetColorRGB()) end
    ColorPickerFrame.cancelFunc = function() Apply(prev.r, prev.g, prev.b) end
    ColorPickerFrame:SetColorRGB(prev.r, prev.g, prev.b)
    ColorPickerFrame:Show()
  end
end

-- 聊天标签的竖条颜色:行名跟着标签上的名字走
local function TabColorRow(p, item)
  local r = Row(p, "")
  local b = CreateFrame("Button", nil, r)
  b:SetSize(54, 18)
  b:SetPoint("RIGHT", -6, 0)
  local fill = Box(b, 1, 1, 1, 0, 0, 0)
  b:SetScript("OnClick", function() OpenColorPicker(ns.TabColor(item.tab)) end)
  Sync(function()
    local tab = _G["ChatFrame" .. item.tab .. "Tab"]
    local name = tab and tab.GetText and tab:GetText()
    if type(name) ~= "string" or name == "" then name = ns.L["标签"] .. " " .. item.tab end
    r.label:SetText("    " .. name)
    local c = ns.TabColor(item.tab)
    fill:SetColorTexture(c.r, c.g, c.b, 1)
    local on = ns.db.tabStrip and true or false
    r:SetAlpha(on and 1 or 0.3)
    b:EnableMouse(on)
  end)
end

------------------------------------------------------------------------
-- 窗口
------------------------------------------------------------------------
local function BuildWindow()
  local f = CreateFrame("Frame", "MiniChatOptions", UIParent)
  if UISpecialFrames then tinsert(UISpecialFrames, "MiniChatOptions") end -- Esc 关闭
  f:SetSize(W, H)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  Box(f, 0.06, 0.06, 0.06, 0, 0, 0)

  local title = Label(f, "MiniChat 选项面板", 14, GOLD)
  title:SetPoint("TOP", 0, -12)

  local close = CreateFrame("Button", nil, f)
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  local closeFill = Box(close, 0.12, 0.12, 0.12, 0.40, 0.40, 0.40)
  local x = Label(close, "X", 13, { 1, 1, 1 })
  x:SetPoint("CENTER", 0, 0)
  close:SetScript("OnEnter", function() closeFill:SetColorTexture(0.60, 0.12, 0.10, 1) end)
  close:SetScript("OnLeave", function() closeFill:SetColorTexture(0.12, 0.12, 0.12, 1) end)
  close:SetScript("OnClick", function() f:Hide() end)

  local side = CreateFrame("Frame", nil, f)
  side:SetPoint("TOPLEFT", 10, -46)
  side:SetPoint("BOTTOMLEFT", 10, 12)
  side:SetWidth(150)
  local sideBg = side:CreateTexture(nil, "BACKGROUND")
  sideBg:SetAllPoints(side)
  sideBg:SetColorTexture(1, 1, 1, 0.03)

  local pages, items = {}, {}
  local function Select(i)
    for n, p in ipairs(pages) do
      p:SetShown(n == i)
      items[n].fill:SetColorTexture(n == i and 0.36 or 0.13, n == i and 0.29 or 0.13, n == i and 0.05 or 0.13, 1)
    end
  end
  for i, def in ipairs(PAGES) do
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", CX, -46)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
    p:Hide()
    p.y, p.n = 0, 0
    Scrollable(p)
    for _, item in ipairs(def[2]) do
      if item.type == "slider" then
        Slider(p, item)
      elseif item.type == "text" then
        TextBox(p, item)
      elseif item.type == "button" then
        ActionRow(p, item)
      elseif item.type == "color" then
        TabColorRow(p, item)
      elseif item.type == "choice" then
        Choice(p, item)
      elseif item.type == "words" then
        WordsBox(p, item)
      elseif item.type == "chanhead" then
        ChanHead(p)
      elseif item.type == "chan" then
        ChanRow(p, item)
      else
        Toggle(p, item)
      end
      -- need = 另一个开关:那个开关关着时,这一行变灰、点不动
      if item.need and p.lastRow then
        local r = p.lastRow
        local cover = CreateFrame("Frame", nil, r)
        cover:SetAllPoints(r)
        cover:SetFrameLevel(r:GetFrameLevel() + 10)
        cover:EnableMouse(true)
        Sync(function()
          local on = ns.db[item.need] and true or false
          r:SetAlpha(on and 1 or 0.3)
          cover:SetShown(not on)
        end)
      end
    end
    pages[i] = p

    local b = CreateFrame("Button", nil, side)
    b:SetSize(150, 28)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
    b.fill = b:CreateTexture(nil, "BORDER")
    b.fill:SetAllPoints(b)
    -- 每项前面一根彩色小竖条(套件的标志)
    local nc = ns.TAB_NEON[(i - 1) % #ns.TAB_NEON + 1]
    local glow = b:CreateTexture(nil, "ARTWORK")
    glow:SetSize(7, 20)
    glow:SetPoint("LEFT", 2, 0)
    glow:SetColorTexture(nc[1], nc[2], nc[3], 0.22)
    local bar = b:CreateTexture(nil, "OVERLAY")
    bar:SetSize(3, 16)
    bar:SetPoint("LEFT", 4, 0)
    bar:SetColorTexture(nc[1], nc[2], nc[3], 1)
    local text = Label(b, def[1], 14, GOLD)
    text:SetPoint("LEFT", 14, 0)
    b:SetScript("OnClick", function() Select(i) end)
    items[i] = b
  end
  Select(1)

  local reset = Btn(side, "恢复默认设置", 150, 24, function()
    ns.ResetAll()
    Changed()
  end)
  reset:SetPoint("BOTTOMLEFT", 0, 0)
  local hint = Label(side, "/mchat 打开本窗口", 11, DIM)
  hint:SetPoint("BOTTOMLEFT", reset, "TOPLEFT", 2, 8)

  -- 右下角拖动:改窗口宽高(文字、按钮大小不变,每行跟着变宽,高了能多看几行);记在存档里
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(W, H, MAX_W, MAX_H)
  elseif f.SetMinResize then f:SetMinResize(W, H); f:SetMaxResize(MAX_W, MAX_H) end
  local db = ns.db
  if db and db.optW and db.optH then
    f:SetSize(math.max(W, math.min(MAX_W, db.optW)), math.max(H, math.min(MAX_H, db.optH)))
  end
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetFrameLevel(f:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local function StopSizing()
    f:StopMovingOrSizing()
    if ns.db then ns.db.optW, ns.db.optH = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) end
  end
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", StopSizing)
  grip:SetScript("OnHide", StopSizing)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.L["拖动调整窗口大小"], 1, 1, 1)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

  f:Hide()
  return f
end

function ns.ToggleOptions()
  if not window then window = BuildWindow() end
  if window:IsShown() then
    window:Hide()
  else
    SyncAll()
    window:Show()
  end
end
