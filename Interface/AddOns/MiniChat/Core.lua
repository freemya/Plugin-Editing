-- MiniChat - 聊天增强(精简版)
--
-- 不做新的聊天框,只在游戏自带的聊天框上加几样常用的东西,每样一个开关,关掉就完全不做事:
--   频道快捷按钮、名字按职业着色、频道名缩写、时间戳、复制聊天、点击网址复制、
--   输入框(上移 / 方向键 / 历史)、隐藏原生按钮、滚轮、关键字提醒、/tt 密语目标。
-- 只用游戏自带的接口,不依赖也不改动别的插件。
-- 聊天文字在战斗 / 副本里可能是读不了的"秘密值":凡是要改写文字的地方,读不了就原样放过。

local ADDON, ns = ...
local L = ns.L

ns.defaults = {
  lang = "AUTO",          -- 界面语言:"AUTO" 按客户端 / "zh" / "en"

  chatBar = true,         -- 聊天框上方的频道快捷按钮
  barScale = 100, barX = 0, barY = 0,      -- 频道快捷按钮:大小(%)、左右、上下偏移
  sideScale = 100, sideX = 0, sideY = 0,   -- 侧边按钮(密语气泡 + 复制):大小(%)、左右、上下偏移
  optW = nil, optH = nil, -- 设置窗口大小(右下角拖动;没拖过就是默认大小)
  classColor = true,      -- 名字按职业着色
  shortNames = true,      -- 频道名缩写:[1. 综合] -> [综],[小队] -> [队]
  timestamps = true,      -- 每行前面加时间
  tsFormat = "HM",        -- "HM" 时:分 / "HMS" 时:分:秒
  copyButton = true,      -- 聊天框右上角的"复制"小按钮
  urlCopy = true,         -- 网址变成可点的,点一下弹出来复制

  arrowKeys = true,       -- 输入框:不按 Alt 也能用方向键(左右移动光标,上下翻历史)
  editTop = false,        -- 输入框移到聊天框上方(改动后重载)
  hideButtons = false,    -- 隐藏聊天框旁边的原生按钮(改动后重载)
  modernScroll = true,    -- 现代样式:细线滚动条 + 淡蓝"回到底部"箭头(改动后重载)
  modernEdit = true,      -- 现代样式:平底细边的输入框(改动后重载)
  wheel = true,           -- 滚轮:Shift 到顶 / 到底,Ctrl 一次翻一页

  highlight = true,       -- 有人提到我的名字或关键字:高亮
  mentionSound = false,   -- (已取消:不再响提示音,留着这一项只为兼容旧存档)
  keywords = "",          -- 关键字,用逗号或空格隔开
  nameParts = true,       -- 名字的一部分也算点名(名字里连续两个字以上;英文三个字母以上)

  spamOn = true,          -- 屏蔽商业刷屏(Spam.lua)
  spamRepeat = true,      -- 同一个人两分钟内发同样的话:第二遍起不显示
  spamHits = 2,           -- 一句话命中几个屏蔽词才屏蔽
  spamOff = {},           -- 不屏蔽的频道:[频道名] = true(说 = SAY,喊话 = YELL)
  -- spamWords:自己改过的屏蔽词;没有就用默认的(ns.SPAM_WORDS)
  tellTarget = true,      -- /tt 密语当前目标

  tabStrip = true,        -- 聊天标签上的小竖条(纯装饰)
  tabColors = {},         -- 每个标签的竖条颜色:[标签号] = 颜色

  whisper = true,         -- 密语记录和弹窗(Whisper.lua)
  whisperSound = false,   -- 收到密语时多响一声(游戏本身已经有提示音)
  whisperKeep = true,     -- 记录跨登录保存
  whisperMax = 200,       -- 每个人最多留多少条

  minimap = true,         -- 小地图按钮
  minimapAngle = 170,
}

local db

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      CopyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

function ns.ResetAll()
  for k in pairs(db) do db[k] = nil end
  CopyDefaults(ns.defaults, db)
end

function ns.Print(msg)
  print("|cff40adffMiniChat|r " .. tostring(msg))
end

local IsSecret = issecretvalue or function() return false end
local NUM_WINDOWS = NUM_CHAT_WINDOWS or 10

------------------------------------------------------------------------
-- 事件:ns.On(事件, 函数) 登记;同一个事件可以有多个处理函数。出错只记下来,不刷报错
------------------------------------------------------------------------
local driver = CreateFrame("Frame")
local handlers = {}
local loginQueue = {}
ns.errors = {} -- 最近的错误,/mchat debug 查看

local function Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    ns.errors[#ns.errors + 1] = tostring(err)
    if #ns.errors > 10 then table.remove(ns.errors, 1) end
  end
end

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    pcall(driver.RegisterEvent, driver, event) -- 有的事件名在这个客户端不存在:登记失败就算了
  end
  table.insert(handlers[event], fn)
end

function ns.OnLogin(fn) loginQueue[#loginQueue + 1] = fn end

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" and ... == ADDON then
    if type(MiniChatDB) ~= "table" then MiniChatDB = {} end
    db = MiniChatDB
    CopyDefaults(ns.defaults, db)
    ns.db = db
    ns.SetLanguage(db.lang)
  end
  if not db then return end
  if event == "PLAYER_LOGIN" then
    for _, fn in ipairs(loginQueue) do Safe(fn) end
  end
  local list = handlers[event]
  if list then
    for _, fn in ipairs(list) do Safe(fn, ...) end
  end
end)

local refreshers = {}
function ns.OnRefresh(fn) refreshers[#refreshers + 1] = fn end
function ns.Refresh()
  for _, fn in ipairs(refreshers) do Safe(fn) end
end

local function OpenChat(text)
  if ChatFrame_OpenChat then
    ChatFrame_OpenChat(text)
  elseif ChatFrameUtil and ChatFrameUtil.OpenChat then
    ChatFrameUtil.OpenChat(text)
  end
end

-- 每个聊天窗口做一遍(战斗记录那个窗口除外)
local function EachChatFrame(fn)
  -- 临时弹出来的密语窗口编号会超过 10(从 11 往后排):一直数到没有为止
  for i = 1, math.max(NUM_WINDOWS, 50) do
    local f = _G["ChatFrame" .. i]
    if f and f ~= COMBATLOG then fn(f, i) end
  end
end

------------------------------------------------------------------------
-- 频道快捷按钮:聊天窗口标签上方的一排小字,点一下切到对应频道
------------------------------------------------------------------------
local BUTTONS = {
  { "说", "/s ",    1.00, 1.00, 1.00 },
  { "喊", "/y ",    1.00, 0.25, 0.25 },
  { "队", "/p ",    0.67, 0.67, 1.00 },
  { "团", "/raid ", 1.00, 0.50, 0.00 },
  { "会", "/g ",    0.25, 1.00, 0.25 },
  { "综", "/1 ",    1.00, 0.75, 0.75 },
  { "交", "/2 ",    1.00, 0.75, 0.75 },
  { "骰", nil,      1.00, 0.82, 0.00 }, -- 掷骰子 1-100
}

-- 需要先加入才能说话的频道:左键在该频道说话(没加入就先加入),右键加入 / 退出。
-- 没加入时按钮是暗的。默认都不加入。
local CHANNELS = {
  { "组", LOOK_FOR_GROUP or "LookingForGroup", 1.00, 0.75, 0.40 },
  { "世", "大脚世界频道", 0.55, 0.85, 1.00 },
}

local function ChannelId(name)
  local id = GetChannelName(name)
  return (type(id) == "number" and id > 0) and id or nil
end

local function JoinChannel(name)
  JoinPermanentChannel(name, nil, DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME:GetID() or 1)
  if ChatFrame_AddChannel and DEFAULT_CHAT_FRAME then pcall(ChatFrame_AddChannel, DEFAULT_CHAT_FRAME, name) end
end

local channelButtons = {}
local function UpdateChannels()
  for _, b in ipairs(channelButtons) do
    b.text:SetAlpha(ChannelId(b.channel) and 1 or 0.35)
  end
end

local bar
local function BarButton(index, def)
  local b = CreateFrame("Button", nil, bar)
  b:SetSize(22, 20)
  b:SetPoint("LEFT", (index - 1) * 24, 0)
  b:RegisterForClicks("AnyUp")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  bg:SetColorTexture(0, 0, 0, 0.45)
  b.text = b:CreateFontString(nil, "OVERLAY")
  b.text:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
  b.text:SetPoint("CENTER")
  b.text:SetText(L[def[1]])
  b.text:SetTextColor(def[3], def[4], def[5])
  b:SetScript("OnEnter", function() bg:SetColorTexture(1, 1, 1, 0.25) end)
  b:SetScript("OnLeave", function() bg:SetColorTexture(0, 0, 0, 0.45) end)
  return b
end

local function BuildBar()
  local anchor = ChatFrame1Tab or ChatFrame1
  if not anchor then return end
  bar = CreateFrame("Frame", "MiniChatBar", UIParent)
  bar:SetSize((#BUTTONS + #CHANNELS) * 24, 20)
  bar:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 2, 2)
  bar:SetFrameStrata("LOW")
  for i, def in ipairs(BUTTONS) do
    local b = BarButton(i, def)
    b:SetScript("OnClick", function()
      if def[2] then OpenChat(def[2]) else RandomRoll(1, 100) end
    end)
  end
  for i, def in ipairs(CHANNELS) do
    local b = BarButton(#BUTTONS + i, def)
    b.channel = def[2]
    b:SetScript("OnClick", function(self, mouse)
      local id = ChannelId(self.channel)
      if mouse == "RightButton" then
        if id then LeaveChannelByName(self.channel) else JoinChannel(self.channel) end
      elseif id then
        OpenChat("/" .. id .. " ")
      else
        JoinChannel(self.channel)
      end
      C_Timer.After(0.6, UpdateChannels) -- 加入 / 退出要等服务器回应
    end)
    channelButtons[i] = b
  end
  UpdateChannels()
end

ns.On("CHANNEL_UI_UPDATE", function() if bar then UpdateChannels() end end)

------------------------------------------------------------------------
-- 名字按职业着色:用的是游戏自带的开关,只是替你把各频道都打开
------------------------------------------------------------------------
local COLOR_TYPES = { "SAY", "EMOTE", "YELL", "GUILD", "OFFICER", "WHISPER", "PARTY", "PARTY_LEADER",
                      "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" }

local function ApplyClassColor(on)
  if not SetChatColorNameByClass then return end
  for _, t in ipairs(COLOR_TYPES) do pcall(SetChatColorNameByClass, t, on) end
  for i = 1, 20 do pcall(SetChatColorNameByClass, "CHANNEL" .. i, on) end
end

local colorApplied -- 只在开关变化时动游戏设置,不反复改

------------------------------------------------------------------------
-- 改写聊天文字:频道名缩写、时间戳、网址
-- 做法:接管每个聊天窗口"加一行字"的入口,字先过我们这一道再显示
------------------------------------------------------------------------
-- 方括号里的频道标签 -> 缩写
local SHORT_LABEL = {
  ["小队"] = "队", ["小队队长"] = "队长", ["团队"] = "团", ["团队领袖"] = "团长", ["团队警告"] = "警",
  ["公会"] = "会", ["官员"] = "官", ["副本"] = "本", ["副本领袖"] = "本长", ["副本向导"] = "向导",
  ["Party"] = "P", ["Party Leader"] = "PL", ["Raid"] = "R", ["Raid Leader"] = "RL", ["Raid Warning"] = "RW",
  ["Guild"] = "G", ["Officer"] = "O", ["Instance"] = "I", ["Instance Leader"] = "IL",
}
-- 带编号的频道:按名字开头认
local SHORT_CHANNEL = {
  ["综合"] = "综", ["交易"] = "交", ["本地防务"] = "防", ["世界防务"] = "世防", ["寻求组队"] = "组",
  ["大脚世界频道"] = "世",
  ["General"] = "G", ["Trade"] = "T", ["LocalDefense"] = "LD", ["WorldDefense"] = "WD", ["LookingForGroup"] = "LFG",
}

local function ShortLabel(head, label, tail)
  local short = SHORT_LABEL[label]
  if not short then
    local num, name = label:match("^(%d+)%.%s*(.+)$")
    if num then
      name = name:match("^([^%s%-]+)") or name -- "综合 - 奥格瑞玛" 只看前面那一段
      short = SHORT_CHANNEL[name] or num
    end
  end
  if not short then return nil end
  return head .. "[" .. short .. "]" .. tail
end

local URL_CHARS = "[%w%.%-_/%?%%=&#:~%+@!,;]+"
local function UrlLink(url)
  return "|cff4da6ff|Hmcurl:" .. url .. "|h[" .. url .. "]|h|r"
end

-- 点名的那一行:过滤器在消息里塞一个看不见的记号,到这里(整行拼好之后)换成行首的一根小竖条
local MENTION_MARK = "|cffffe04e|r"
local function Process(text, size)
  if type(text) ~= "string" or IsSecret(text) then return text end
  local mentioned = false
  if text:find(MENTION_MARK, 1, true) then
    mentioned = true
    text = text:gsub("|cffffe04e|r", "")
  end
  if db.shortNames and text:find("|Hchannel:", 1, true) then
    text = text:gsub("(|Hchannel:[^|]+|h)%[([^%]]+)%](|h)", ShortLabel, 1)
  end
  if db.urlCopy and not text:find("|Hmcurl:", 1, true) and (text:find("://", 1, true) or text:find("www.", 1, true)) then
    local changed
    text, changed = text:gsub("(%a+://" .. URL_CHARS .. ")", UrlLink)
    if changed == 0 then text = text:gsub("(www%." .. URL_CHARS .. ")", UrlLink) end
  end
  if db.timestamps and not CHAT_TIMESTAMP_FORMAT then -- 游戏自己的时间戳开着时不重复加
    text = "|cff808080" .. date(db.tsFormat == "HMS" and "%H:%M:%S" or "%H:%M") .. "|r " .. text
  end
  if mentioned then -- 行首一根和字一样高的亮黄色小竖条
    local h = math.max(8, math.floor((tonumber(size) or 14) + 0.5))
    text = "|TInterface\\Buttons\\WHITE8X8:" .. h .. ":3:0:0:8:8:0:8:0:8:255:224:77|t " .. text
  end
  return text
end

local hooked = {}
-- 旧客户端(尤其 1.12.1)没有 ScrollingMessageFrame:GetMessageInfo。
-- 在 AddMessage 入口留一份最近记录,供复制按钮读取。
local copyHistory = setmetatable({}, { __mode = "k" })
local function HookFrame(f)
  if hooked[f] or not f.AddMessage then return end
  hooked[f] = true
  local orig = f.AddMessage
  f.AddMessage = function(self, text, ...)
    local size
    if self.GetFont then
      local okFont, _, fontSize = pcall(self.GetFont, self)
      if okFont then size = fontSize end
    end
    local ok, out = pcall(Process, text, size)
    if ok then text = out end
    if type(text) == "string" and not IsSecret(text) then
      local history = copyHistory[self]
      if not history then
        history = {}
        copyHistory[self] = history
      end
      history[#history + 1] = text
      if #history > 300 then table.remove(history, 1) end
    end
    return orig(self, text, ...)
  end
end

------------------------------------------------------------------------
-- 复制窗口:一个能选中文字的大输入框。复制聊天和复制网址都用它
------------------------------------------------------------------------
local copyWin
local function CopySetColor(texture, r, g, b, a)
  if texture.SetColorTexture then
    texture:SetColorTexture(r, g, b, a)
  else
    texture:SetTexture(r, g, b, a)
  end
end

local function ShowCopy(text, title)
  if not copyWin then
    local f = CreateFrame("Frame", "MiniChatCopy", UIParent)
    copyWin = f
    f:SetSize(560, 340)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local edge = f:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    CopySetColor(edge, 0, 0, 0, 1)
    local fill = f:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    CopySetColor(fill, 0.06, 0.06, 0.07, 0.97)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(STANDARD_TEXT_FONT, 13, "")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetTextColor(1, 0.82, 0)
    f.hint = f:CreateFontString(nil, "OVERLAY")
    f.hint:SetFont(STANDARD_TEXT_FONT, 11, "")
    f.hint:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
    f.hint:SetTextColor(0.55, 0.55, 0.55)
    f.hint:SetText(L["Ctrl+C 复制,Esc 关闭"])
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -7, -6)
    local cbg = close:CreateTexture(nil, "ARTWORK")
    cbg:SetAllPoints()
    CopySetColor(cbg, 0.14, 0.14, 0.15, 1)
    local cx = close:CreateFontString(nil, "OVERLAY")
    cx:SetFont(STANDARD_TEXT_FONT, 13, "")
    cx:SetPoint("CENTER")
    cx:SetText("X")
    close:SetScript("OnEnter", function() CopySetColor(cbg, 0.60, 0.12, 0.10, 1) end)
    close:SetScript("OnLeave", function() CopySetColor(cbg, 0.14, 0.14, 0.15, 1) end)
    close:SetScript("OnClick", function() f:Hide() end)

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", 10, -34)
    scroll:SetPoint("BOTTOMRIGHT", -22, 14) -- 右边留给滚动条,右下角留给拉伸手柄
    scroll:EnableMouseWheel(true)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(STANDARD_TEXT_FONT, 12, "")
    box:SetWidth(520)
    box:SetTextColor(0.92, 0.92, 0.92)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(box)
    scroll:SetScript("OnMouseDown", function() box:SetFocus() end)

    -- 滚动条:右边一条细槽 + 一个可以拖的滑块。内容一屏放得下时不显示
    local bar = CreateFrame("Slider", nil, f)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(8)
    bar:SetPoint("TOPRIGHT", -8, -34)
    bar:SetPoint("BOTTOMRIGHT", -8, 22)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    CopySetColor(track, 1, 1, 1, 0.06)
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = bar:GetThumbTexture()
    thumb:SetSize(8, 40)
    thumb:SetVertexColor(0.55, 0.60, 0.68, 0.9)
    local syncing = false
    local function SyncBar()
      local max = scroll:GetVerticalScrollRange() or 0
      syncing = true
      bar:SetMinMaxValues(0, math.max(1, max))
      bar:SetValue(math.max(0, math.min(max, scroll:GetVerticalScroll())))
      if max > 1 then bar:Show() else bar:Hide() end
      -- 滑块的长短跟"能看到的占全部的多少"走,最短 24
      local view, all = scroll:GetHeight(), scroll:GetHeight() + max
      thumb:SetHeight(math.max(24, bar:GetHeight() * view / math.max(1, all)))
      syncing = false
    end
    bar:SetScript("OnValueChanged", function(_, v)
      if not syncing then scroll:SetVerticalScroll(v) end
    end)
    scroll:SetScript("OnScrollRangeChanged", SyncBar)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
      self:SetVerticalScroll(offset)
      SyncBar()
    end)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local max = self:GetVerticalScrollRange()
      self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
      SyncBar()
    end)

    -- 右下角:拖动改窗口大小(记住,下次打开还是这么大)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(320, 160, 1400, 1000) elseif f.SetMinResize then f:SetMinResize(320, 160) end
    local db = ns.db
    if db and db.copyW and db.copyH then
      f:SetSize(math.max(320, math.min(1400, db.copyW)), math.max(160, math.min(1000, db.copyH)))
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    local function StopSizing()
      f:StopMovingOrSizing()
      if ns.db then ns.db.copyW, ns.db.copyH = f:GetWidth(), f:GetHeight() end
    end
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", StopSizing)
    grip:SetScript("OnHide", StopSizing)
    -- 窗口变宽变窄:文字框跟着变宽(换行会重排),滚动条跟着重算
    f:SetScript("OnSizeChanged", function()
      box:SetWidth(math.max(50, scroll:GetWidth() - 4))
      SyncBar()
    end)
    box:SetWidth(math.max(50, f:GetWidth() - 36))
    f.scroll, f.box, f.syncBar = scroll, box, SyncBar
  end
  copyWin.title:SetText(title or "")
  copyWin.box:SetText(text)
  copyWin:Show()
  copyWin.box:SetFocus()
  copyWin.box:HighlightText()
  local function ScrollToLatest()
    copyWin.scroll:SetVerticalScroll(copyWin.scroll:GetVerticalScrollRange())
    copyWin.syncBar()
  end
  if C_Timer and C_Timer.After then
    C_Timer.After(0, ScrollToLatest)
  else
    ScrollToLatest()
  end
end

-- 去掉颜色、图标、链接这些控制码,只留看得见的字
local function Plain(text)
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  text = text:gsub("|H.-|h(.-)|h", "%1")
  text = text:gsub("|K.-|k", "***")
  return text
end
ns.ShowCopy = function(text, title) ShowCopy(text, title) end

local function CopyFrame(f)
  local lines = {}
  local n = f.GetNumMessages and f:GetNumMessages() or 0
  -- 新客户端优先直接读取聊天框自身保存的历史。
  if f.GetMessageInfo then
    for i = math.max(1, n - 299), n do -- 最多最近 300 行
      local ok, text = pcall(f.GetMessageInfo, f, i)
      if ok and type(text) == "string" and not IsSecret(text) then
        local ok2, plain = pcall(Plain, text)
        lines[#lines + 1] = ok2 and plain or text
      end
    end
  end
  -- 1.12.1 等旧客户端没有 GetMessageInfo:使用 AddMessage 钩子保存的记录。
  if #lines == 0 then
    local history = copyHistory[f]
    if history then
      for i = 1, #history do
        local text = history[i]
        if type(text) == "string" and not IsSecret(text) then
          local ok, plain = pcall(Plain, text)
          lines[#lines + 1] = ok and plain or text
        end
      end
    end
  end
  if #lines == 0 then
    ns.Print(L["这个窗口没有可复制的内容"])
    return
  end
  ShowCopy(table.concat(lines, "\n"), L["复制聊天"])
end


------------------------------------------------------------------------
-- 聊天标签上的小竖条:纯装饰,每个标签一个颜色(可以自己改)
------------------------------------------------------------------------
ns.TAB_NEON = { { 0.25, 0.90, 1.00 }, { 1.00, 0.82, 0.25 }, { 0.30, 1.00, 0.55 }, { 1.00, 0.30, 0.35 },
                { 0.75, 0.45, 1.00 }, { 1.00, 0.55, 0.20 }, { 1.00, 0.45, 0.85 } }

-- 第 i 个标签的颜色(没改过就用默认那一套,第一次读的时候存一份,方便设置里直接改)
function ns.TabColor(i)
  db.tabColors = type(db.tabColors) == "table" and db.tabColors or {}
  local c = db.tabColors[i]
  if type(c) ~= "table" then
    local d = ns.TAB_NEON[(i - 1) % #ns.TAB_NEON + 1]
    c = { r = d[1], g = d[2], b = d[3] }
    db.tabColors[i] = c
  end
  return c
end

-- 现在选中的是哪个聊天窗口(停靠在一起的那一组里);没停靠的独立窗口一律算"选中"
local function SelectedFrame()
  if GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow then
    local ok, f = pcall(FCFDock_GetSelectedWindow, GENERAL_CHAT_DOCK)
    if ok then return f end
  end
  return SELECTED_CHAT_FRAME
end

local function ApplyTabStrips()
  local selected = SelectedFrame()
  -- 临时弹出来的密语窗口编号会超过 10(从 11 往后排):一直数到没有为止
  for i = 1, math.max(NUM_WINDOWS, 50) do
    local tab = _G["ChatFrame" .. i .. "Tab"]
    local frame = _G["ChatFrame" .. i]
    if tab then
      if not tab.miniChatStrip then
        tab.miniChatStrip = tab:CreateTexture(nil, "OVERLAY", nil, 7)
        tab.miniChatGlow = tab:CreateTexture(nil, "OVERLAY", nil, 6)
      end
      local s, g = tab.miniChatStrip, tab.miniChatGlow
      -- 贴着标签上的文字摆:竖条在文字左边一点,高度和文字一样,上下居中对齐文字。
      -- (贴着标签的左边框摆会压到标签自带的边框花纹上,看着像多了一道裂缝)
      local text = tab.Text or _G[tab:GetName() .. "Text"]
      local h = 10
      s:ClearAllPoints()
      if text then
        h = math.max(9, math.min(14, (text:GetStringHeight() or 12)))
        s:SetPoint("RIGHT", text, "LEFT", -4, 0)
      else
        s:SetPoint("LEFT", tab, "LEFT", 10, 0)
      end
      -- 实心 3 像素 + 一圈 1 像素的黑边:不发虚,压在什么底色上都看得清
      s:SetSize(3, h)
      g:ClearAllPoints()
      g:SetPoint("CENTER", s, "CENTER")
      g:SetSize(5, h + 2)
      g:SetColorTexture(0, 0, 0, 0.85)
      local c = ns.TabColor(i)
      local active = (frame == selected) or not (frame and frame.isDocked)
      if active then
        -- 选中的那个标签:颜色再提亮一点
        s:SetColorTexture(c.r + (1 - c.r) * 0.25, c.g + (1 - c.g) * 0.25, c.b + (1 - c.b) * 0.25, 1)
      else
        s:SetColorTexture(c.r, c.g, c.b, 1)
      end
      s:SetShown(db.tabStrip and true or false)
      g:SetShown(db.tabStrip and true or false)
    end
  end
end
ns.ApplyTabStrips = ApplyTabStrips

local copyButtons = {}
local function BuildCopyButton(f)
  if copyButtons[f] then return end
  local b = CreateFrame("Button", nil, f)
  copyButtons[f] = b
  b:SetSize(18, 18)
  -- 放在聊天框右边那一竖条里(原来滚动条的位置,黑底还在,文字不会排到这里):密语气泡在上,复制在下
  if ns.PlaceSide then ns.PlaceSide(b, f, 1) else b:SetPoint("TOPLEFT", f, "TOPRIGHT", 3, -22) end
  b:SetFrameLevel(f:GetFrameLevel() + 5)
  local tex = b:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
  b:SetAlpha(0.7)
  b:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["复制聊天"], 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self:SetAlpha(0.7)
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", function() CopyFrame(f) end)
end

-- 网址被点了:游戏会把链接交给"物品提示框"去显示,在那里截下我们自己的链接
local function HookUrlClick()
  if not ItemRefTooltip or ItemRefTooltip.miniChatHooked then return end
  ItemRefTooltip.miniChatHooked = true
  local orig = ItemRefTooltip.SetHyperlink
  ItemRefTooltip.SetHyperlink = function(self, link, ...)
    if type(link) == "string" and link:sub(1, 6) == "mcurl:" then
      if HideUIPanel then pcall(HideUIPanel, self) else self:Hide() end
      ShowCopy(link:sub(7), L["复制网址"])
      return
    end
    return orig(self, link, ...)
  end
end

------------------------------------------------------------------------
-- 输入框、原生按钮、滚轮
------------------------------------------------------------------------
local function ApplyEditBox()
  EachChatFrame(function(_, i)
    local eb = _G["ChatFrame" .. i .. "EditBox"]
    if eb and eb.SetAltArrowKeyMode then eb:SetAltArrowKeyMode(not db.arrowKeys) end
  end)
end

-- 输入框移到聊天框上方(在频道快捷按钮的上面)。关掉这一项要重载才回到原位。
-- 每个聊天标签都有自己的输入框:点哪个标签里的名字密语,游戏就打开那个标签的输入框。
-- 以前只挪了第一个,点别的标签里的名字时,输入框开在聊天框下面原来的位置(常常在屏幕外),看着像"点名字没反应"。
-- 现在全部挪:停靠在一起的标签都放到同一处;单独拖出来的窗口放在它自己的标签上面
local function MoveEditBox()
  if not db.editTop or not ChatFrame1 then return end
  local main = (bar and db.chatBar) and bar or (ChatFrame1Tab or ChatFrame1)
  EachChatFrame(function(f)
    local eb = f.editBox or _G[f:GetName() .. "EditBox"]
    if not eb then return end
    local docked = f == ChatFrame1 or f.isDocked
    local anchor = docked and main or (_G[f:GetName() .. "Tab"] or f)
    eb:ClearAllPoints()
    eb:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", -6, 0)
    eb:SetWidth((docked and ChatFrame1 or f):GetWidth() + 12)
  end)
end

local NATIVE_BUTTONS = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
                         "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" }
local function HideOne(f)
  if type(f) ~= "table" or not f.Hide or f.miniChatHidden then return end
  f.miniChatHidden = true
  f:Hide()
  f:HookScript("OnShow", function(self) self:Hide() end)
end

-- 隐藏聊天框旁边那一列原生按钮。只在登录时做一次;关掉这一项要重载才回来
local function HideNativeButtons()
  if not db.hideButtons then return end
  for _, name in ipairs(NATIVE_BUTTONS) do pcall(HideOne, _G[name]) end
  EachChatFrame(function(_, i) pcall(HideOne, _G["ChatFrame" .. i .. "ButtonFrame"]) end)
end

local function OnWheel(self, delta)
  if not db.wheel then
    if FloatingChatFrame_OnMouseScroll then FloatingChatFrame_OnMouseScroll(self, delta) end
    return
  end
  if IsShiftKeyDown() then
    if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
  elseif IsControlKeyDown() then
    if delta > 0 then self:PageUp() else self:PageDown() end
  else
    for _ = 1, 3 do
      if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end
  end
end

------------------------------------------------------------------------
-- 关键字提醒:别人的话里出现我的名字或关键字,那个词高亮,行首加一根小竖条
------------------------------------------------------------------------
local MENTION_EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
  "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_CHANNEL" }

local words, wordsFrom, myName = {}, nil, nil


local function Words()
  local src = (db.keywords or "") .. "|" .. tostring(myName) .. "|" .. tostring(db.nameParts)
  if src == wordsFrom then return words end
  wordsFrom = src
  words = {}
  if myName and myName ~= "" then
    words[#words + 1] = myName
    -- 别人一般只打名字的一部分(比如"燕七"):名字里每段连续的字也算。中文至少两个字,英文至少三个字母
    if db.nameParts then
      local chars = {}
      for ch in myName:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
      local seen = { [myName] = true }
      for i = 1, #chars do
        for j = i + 1, #chars do
          local part = table.concat(chars, "", i, j)
          local need = part:find("[\128-\255]") and 2 or 3
          if j - i + 1 >= need and not seen[part] then
            seen[part] = true
            words[#words + 1] = part
          end
        end
      end
    end
  end
  local list = (db.keywords or ""):gsub("，", ","):gsub("、", ",") -- 中文逗号、顿号先换成英文逗号再拆
  for w in list:gmatch("[^,%s]+") do
    if #w >= 2 then words[#words + 1] = w end
  end
  table.sort(words, function(a, b) return #a > #b end) -- 长的先比:整名命中后,它里面的片段不再重复上色
  return words
end

local function MentionFilter(_, _, msg, author, ...)
  if not db.highlight or type(msg) ~= "string" or IsSecret(msg) or IsSecret(author) then return false end
  if type(author) == "string" and myName and author:find(myName, 1, true) == 1 then return false end -- 自己说的不算
  local lower, hit, done = msg:lower(), false, {}
  for _, w in ipairs(Words()) do
    local lw = w:lower()
    local inside = false
    for _, d in ipairs(done) do if d:find(lw, 1, true) then inside = true break end end
    if not inside and lower:find(lw, 1, true) then
      hit = true
      done[#done + 1] = lw
      if not msg:find("|H", 1, true) then -- 带链接的消息不改写,免得把链接弄坏
        msg = msg:gsub(w:gsub("%p", "%%%0"), "|cffffe04d%0|r")
      end
    end
  end
  if not hit then return false end
  return false, MENTION_MARK .. msg, author, ... -- 记号:这一行拼好后,行首换成一根小竖条(见 Process)
end

------------------------------------------------------------------------
-- /tt:密语当前目标(把"/w 名字"填进输入框,内容由你自己发出去)
------------------------------------------------------------------------
SLASH_MINICHATTT1 = "/tt"
SlashCmdList["MINICHATTT"] = function(msg)
  if not db or not db.tellTarget then return end
  if not UnitExists("target") or not UnitIsPlayer("target") then
    ns.Print(L["没有选中玩家"])
    return
  end
  local name = GetUnitName("target", true)
  if name and not IsSecret(name) then OpenChat("/w " .. name:gsub("%s", "") .. " " .. (msg or "")) end
end

------------------------------------------------------------------------
-- 清理异常频道:名字是空的频道,和别的插件留下的数据频道(删掉那个插件后它还挂着)
------------------------------------------------------------------------
local JUNK_CHANNELS = { "PIG" }

function ns.CleanChannels()
  local done = {}
  local RemoveFromFrame = ChatFrame_RemoveChannel or (ChatFrameUtil and ChatFrameUtil.RemoveChannel)
  for _, name in ipairs(JUNK_CHANNELS) do
    local joined = ChannelId(name)
    if joined then pcall(LeaveChannelByName, name) end
    local listed = false
    EachChatFrame(function(f)
      if RemoveFromFrame then
        local ok = pcall(RemoveFromFrame, f, name)
        listed = listed or ok
      end
    end)
    if joined or listed then done[#done + 1] = name end
  end
  -- 名字是空的频道:按编号退出
  local list = { GetChannelList() }
  for i = 1, #list, 3 do
    local id, name = list[i], list[i + 1]
    if type(id) == "number" and (type(name) ~= "string" or name == "") then
      if LeaveChannelByLocalID then pcall(LeaveChannelByLocalID, id) end
      done[#done + 1] = "#" .. id
    end
  end
  if #done > 0 then
    ns.Print(L["已清理: "] .. table.concat(done, ", "))
  else
    ns.Print(L["没有发现异常频道"])
  end
end

------------------------------------------------------------------------
-- 小地图按钮:贴着小地图边缘,可以沿着边拖动。它是 Minimap 下一个有名字的普通按钮,
-- 各种"小地图按钮收纳"都能收它。
------------------------------------------------------------------------
local minimapButton
local function BuildMinimapButton()
  if minimapButton or not Minimap then return end
  local b = CreateFrame("Button", "MiniChatMinimapButton", Minimap)
  minimapButton = b
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture("Interface\\AddOns\\MiniChat\\Textures\\icon")
  icon:SetPoint("TOPLEFT", 7, -6)
  local ring = b:CreateTexture(nil, "OVERLAY")
  ring:SetSize(53, 53)
  ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  ring:SetPoint("TOPLEFT")
  local function Place()
    local a = math.rad(db.minimapAngle or 170)
    local radius = Minimap:GetWidth() / 2 + 5
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
  end
  Place()
  b:SetScript("OnDragStart", function(self)
    if self:GetParent() ~= Minimap then return end
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      db.minimapAngle = math.deg(math.atan2(py / s - my, px / s - mx))
      Place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", function(_, button)
    if button == "RightButton" and db.whisper and ns.ToggleWhisper then ns.ToggleWhisper() return end
    if ns.ToggleOptions then ns.ToggleOptions() end
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("MiniChat")
    GameTooltip:AddLine(L["点击打开设置"], 1, 1, 1)
    if db.whisper then GameTooltip:AddLine(L["右键打开密语"], 1, 1, 1) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------
-- 总开关:登录时把各项装上;设置变化后刷新
------------------------------------------------------------------------
-- 两组按钮各自的大小和位置:顶部 = 频道快捷按钮;侧边 = 密语气泡 + 复制按钮。
-- 整体缩放;偏移按缩放折回,所以偏移量始终是屏幕上的像素
local function Num(key, def, lo, hi)
  local v = tonumber(db and db[key]) or def
  return math.max(lo, math.min(hi, v))
end
-- 侧边按钮摆放:slot 0 = 密语气泡(最上),1 = 复制按钮(在它下面)
function ns.PlaceSide(b, parent, slot)
  local s = Num("sideScale", 100, 80, 200) / 100
  local x, y = Num("sideX", 0, -20, 40), Num("sideY", 0, -150, 20)
  b:SetScale(s)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", parent, "TOPRIGHT", (3 + x) / s, (-2 + y) / s - slot * 20)
end
local function ApplyButtonLayout()
  if bar then
    local s = Num("barScale", 100, 80, 200) / 100
    local anchor = ChatFrame1Tab or ChatFrame1
    bar:SetScale(s)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", (2 + Num("barX", 0, -40, 200)) / s, (2 + Num("barY", 0, -20, 80)) / s)
  end
  for f, b in pairs(copyButtons) do ns.PlaceSide(b, f, 1) end
  if ns.PlaceNotifies then ns.PlaceNotifies() end
end

local function Refresh()
  if db.chatBar and not bar then BuildBar() end
  if bar then bar:SetShown(db.chatBar and true or false) end
  local want = db.classColor and true or false
  if colorApplied ~= want then
    -- 登录时开关是关的:不去动玩家原有的游戏设置
    if colorApplied ~= nil or want then ApplyClassColor(want) end
    colorApplied = want
  end
  EachChatFrame(function(f)
    if db.copyButton then BuildCopyButton(f) end
    if copyButtons[f] then copyButtons[f]:SetShown(db.copyButton and true or false) end
  end)
  ApplyButtonLayout()
  ApplyEditBox()
  ApplyTabStrips()
  if db.minimap and not minimapButton then BuildMinimapButton() end
  if minimapButton and minimapButton:GetParent() == Minimap then minimapButton:SetShown(db.minimap and true or false) end
end

ns.OnLogin(function()
  myName = UnitName("player")
  EachChatFrame(function(f)
    HookFrame(f)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", OnWheel)
  end)
  -- 临时开出来的密语窗口也接上
  if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
      EachChatFrame(function(f) pcall(HookFrame, f) end)
      pcall(ApplyTabStrips)
      pcall(MoveEditBox)
    end)
  end
  for _, fn in ipairs({ "FCF_DockFrame", "FCF_UnDockFrame" }) do -- 拖进 / 拖出停靠:输入框跟着换位置
    if type(_G[fn]) == "function" then hooksecurefunc(fn, function() pcall(MoveEditBox) end) end
  end
  HookUrlClick()
  -- 切换聊天标签时:选中的那个竖条提亮
  for _, fn in ipairs({ "FCF_Tab_OnClick", "FCFDock_SelectWindow" }) do
    if type(_G[fn]) == "function" then hooksecurefunc(fn, function() pcall(ApplyTabStrips) end) end
  end
  local AddFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if AddFilter then
    for _, e in ipairs(MENTION_EVENTS) do pcall(AddFilter, e, MentionFilter) end
  end
  Refresh()
  MoveEditBox()
  HideNativeButtons()
end)
ns.OnRefresh(Refresh)

------------------------------------------------------------------------
-- 命令
------------------------------------------------------------------------
SLASH_MINICHAT1 = "/mchat"
SLASH_MINICHAT2 = "/minichat"
SlashCmdList["MINICHAT"] = function(msg)
  if not db then return end
  msg = strtrim((msg or ""):lower())
  if msg == "debug" then
    ns.Print("errors: " .. #ns.errors)
    for _, e in ipairs(ns.errors) do print("  " .. e) end
  elseif msg == "clean" then
    ns.CleanChannels()
  elseif ns.ToggleOptions then
    ns.ToggleOptions()
  end
end
