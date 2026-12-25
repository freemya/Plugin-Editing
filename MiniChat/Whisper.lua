-- MiniChat - 密语:把收发的密语按人记下来,一个弹窗里看。思路参考 WhisperPop(Abin),这里是重写,没有搬代码。
--
-- 弹窗:左边是联系人(职业图标 + 名字,没看过的消息有一根小竖条和数字),右边是和这个人的聊天记录,
-- 最下面一行可以直接回复。联系人上点右键:密语、复制名字、加好友、邀请组队、查询、屏蔽、删除记录。
-- 入口:聊天框右上角的小气泡(有新密语时亮起来并显示数字)、小地图按钮右键、/mw。
-- 记录全账号共用(存在 MiniChatWhispersDB),换角色也看得到。
-- 战斗中收到的密语,文字可能是读不了的"秘密值":那一条只记"战斗中收到",不去碰内容。

local ADDON, ns = ...
local L = ns.L
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICON = "Interface\\AddOns\\MiniChat\\Textures\\whisper"
local CLASS_ICONS = "Interface\\WorldStateFrame\\Icons-Classes"
local IsSecret = issecretvalue or function() return false end
local GOLD = { 1.00, 0.82, 0.00 }
local IN_COLOR = { 1.00, 0.50, 1.00 }   -- 别人发来的
local OUT_COLOR = { 0.70, 0.60, 1.00 }  -- 我发出去的
local NEW_COLOR = { 1.00, 0.45, 0.85 }  -- 没看过的消息:小竖条

local db, log
local win
local notifies = {} -- 每个聊天窗口一个密语气泡(和复制按钮一样挂在各自的窗口上:哪个标签亮着,哪个就看得见)
local selected            -- 当前看的是谁(记录里的名字)
local listOffset = 0
local multi = false       -- 多选模式
local picked = {}         -- 多选时勾了谁:[名字] = true

local function Plain(v) return type(v) == "string" and not IsSecret(v) end
local function Font(fs, size, flags)
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
end

------------------------------------------------------------------------
-- 记录
------------------------------------------------------------------------
local function Find(name)
  for i, e in ipairs(log.list) do
    if e.name == name then return i, e end
  end
end

local function Unread()
  local n = 0
  for _, e in ipairs(log.list) do n = n + (e.new or 0) end
  return n
end

-- 名字怎么显示:同一个服务器的不带服务器名;战网好友只显示 # 前面那一段
local function Display(e)
  if e.class == "BN" then return (e.name:gsub("#%d+$", "")) end
  if Ambiguate then
    local ok, s = pcall(Ambiguate, e.name, "none")
    if ok and Plain(s) then return s end
  end
  return e.name
end

local function ClassColor(e)
  if e.class == "BN" then return 0.51, 0.77, 1.00 end
  if e.class == "GM" then return 0.00, 0.80, 1.00 end
  local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
  if c then return c.r, c.g, c.b end
  return 0.85, 0.85, 0.85
end

local Refresh -- 弹窗和提示按钮的刷新,定义在后面

local function Record(name, class, text, out, guid, bnid)
  db = ns.db
  if not log or not db or not db.whisper or not Plain(name) then return end
  local i, e = Find(name)
  if i then
    table.remove(log.list, i)
  else
    e = { name = name, msgs = {} }
  end
  table.insert(log.list, 1, e)
  if Plain(class) then e.class = class end
  if not e.class and Plain(guid) and GetPlayerInfoByGUID then
    local ok, _, cls = pcall(GetPlayerInfoByGUID, guid)
    if ok and Plain(cls) then e.class = cls end
  end
  if bnid and not IsSecret(bnid) then e.bnid = bnid end
  local m = { t = time(), o = out and 1 or nil }
  if Plain(text) then m.x = text else m.s = 1 end -- s = 战斗中收到,内容读不了
  e.msgs[#e.msgs + 1] = m
  local max = db.whisperMax or 200
  while #e.msgs > max do table.remove(e.msgs, 1) end
  e.last = m.t
  if out then
    e.new = nil
  elseif not (win and win:IsShown() and selected == name) then
    e.new = (e.new or 0) + 1
    if db.whisperSound and PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then pcall(PlaySound, SOUNDKIT.TELL_MESSAGE) end
  end
  Refresh()
end

-- 战网好友:按战网昵称(battleTag)找到这次登录里的编号,回复要用它
local function BNInfo(e)
  if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then return nil end
  for i = 1, BNGetNumFriends() do
    local ok, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
    if ok and type(info) == "table" and info.battleTag == e.name then return info end
  end
end

------------------------------------------------------------------------
-- 右键菜单
------------------------------------------------------------------------
local menu, catcher
local function HideMenu()
  if menu then menu:Hide() end
  if catcher then catcher:Hide() end
end

local function ShowMenu(anchor, items)
  if not menu then
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", HideMenu)
    menu = CreateFrame("Frame", nil, catcher)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
    menu:EnableMouse(true)
    local edge = menu:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0.35, 0.35, 0.35, 1)
    local fill = menu:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.05, 0.05, 0.06, 0.98)
    menu.items = {}
  end
  for i, item in ipairs(items) do
    local b = menu.items[i]
    if not b then
      b = CreateFrame("Button", nil, menu)
      b:SetSize(130, 22)
      b:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 22)
      b.hl = b:CreateTexture(nil, "BACKGROUND")
      b.hl:SetAllPoints()
      b.hl:SetColorTexture(1, 1, 1, 0.12)
      b.hl:Hide()
      b.text = b:CreateFontString(nil, "OVERLAY")
      Font(b.text, 12)
      b.text:SetPoint("LEFT", 10, 0)
      b:SetScript("OnEnter", function(self) self.hl:Show() end)
      b:SetScript("OnLeave", function(self) self.hl:Hide() end)
      menu.items[i] = b
    end
    b.text:SetText(L[item[1]])
    if item.danger then b.text:SetTextColor(1, 0.45, 0.40) else b.text:SetTextColor(0.92, 0.92, 0.92) end
    b:SetScript("OnClick", function()
      HideMenu()
      item[2]()
    end)
    b:Show()
  end
  for i = #items + 1, #menu.items do menu.items[i]:Hide() end
  menu:SetSize(136, #items * 22 + 6)
  menu:ClearAllPoints()
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s + 4, y / s - 4)
  catcher:Show()
  menu:Show()
end

local function OpenTell(e)
  local U = ChatFrameUtil or {}
  if e.class == "BN" then
    local info = BNInfo(e)
    local Tell = ChatFrame_SendBNetTell or U.SendBNetTell
    if info and info.accountName and Tell then Tell(info.accountName) end
  else
    local Tell = ChatFrame_SendTell or U.SendTell
    if Tell then Tell(e.name) end
  end
end

local function DeleteContact(e)
  local i = Find(e.name)
  if i then table.remove(log.list, i) end
  if selected == e.name then selected = log.list[1] and log.list[1].name or nil end
  Refresh()
end

-- 批量:全部已读、删除所选、删除陌生人(不是好友、不是公会成员;战网好友和 GM 留着)
local function MarkAllRead()
  for _, e in ipairs(log.list) do e.new = nil end
  Refresh()
end

local function PickedCount()
  local n = 0
  for _ in pairs(picked) do n = n + 1 end
  return n
end

local function DeleteWhere(test)
  for i = #log.list, 1, -1 do
    if test(log.list[i]) then table.remove(log.list, i) end
  end
  if selected and not Find(selected) then selected = log.list[1] and log.list[1].name or nil end
  wipe(picked)
  Refresh()
end

local function KnownNames()
  local known = {}
  local function Add(n)
    if Plain(n) then
      known[n] = true
      known[(n:gsub("%-.*$", ""))] = true
    end
  end
  if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
    for i = 1, C_FriendList.GetNumFriends() or 0 do
      local ok, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
      if ok and type(info) == "table" then Add(info.name) end
    end
  end
  if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
    for i = 1, GetNumGuildMembers() or 0 do
      local ok, n = pcall(GetGuildRosterInfo, i)
      if ok then Add(n) end
    end
  end
  return known
end

local function DeleteStrangers()
  local known = KnownNames()
  DeleteWhere(function(e)
    if e.class == "BN" or e.class == "GM" then return false end
    return not (known[e.name] or known[(e.name:gsub("%-.*$", ""))])
  end)
end

local function ContactMenu(e)
  local items = { { "密语", function() OpenTell(e) end } }
  items[#items + 1] = { "复制名字", function() if ns.ShowCopy then ns.ShowCopy(e.name, L["复制名字"]) end end }
  if e.class ~= "BN" then
    items[#items + 1] = { "加为好友", function()
      if C_FriendList and C_FriendList.AddFriend then pcall(C_FriendList.AddFriend, e.name) elseif AddFriend then pcall(AddFriend, e.name) end
    end }
    items[#items + 1] = { "邀请组队", function()
      if C_PartyInfo and C_PartyInfo.InviteUnit then pcall(C_PartyInfo.InviteUnit, e.name) elseif InviteUnit then pcall(InviteUnit, e.name) end
    end }
    items[#items + 1] = { "查询玩家", function()
      local who = (WHO_TAG_EXACT or "n-") .. '"' .. e.name:gsub("%-.*$", "") .. '"'
      if C_FriendList and C_FriendList.SendWho then pcall(C_FriendList.SendWho, who) elseif SendWho then pcall(SendWho, who) end
    end }
    items[#items + 1] = { "屏蔽", function()
      if C_FriendList and C_FriendList.AddIgnore then pcall(C_FriendList.AddIgnore, e.name) elseif AddIgnore then pcall(AddIgnore, e.name) end
    end }
  end
  items[#items + 1] = { "删除记录", function() DeleteContact(e) end, danger = true }
  ShowMenu(nil, items)
end

------------------------------------------------------------------------
-- 弹窗
------------------------------------------------------------------------
local ROW_H = 38
local LIST_W = 176

local function Box(f, r, g, b, a, er, eg, eb)
  local edge = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  edge:SetAllPoints()
  edge:SetColorTexture(er or 0, eg or 0, eb or 0, 1)
  local fill = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  fill:SetPoint("TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", -1, 1)
  fill:SetColorTexture(r, g, b, a or 1)
  return fill
end

local function SetAvatar(tex, e)
  if e.class == "BN" then
    tex:SetTexture("Interface\\FriendsFrame\\Battlenet-Portrait")
    tex:SetTexCoord(0, 1, 0, 1)
  elseif e.class == "GM" then
    tex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Blizz")
    tex:SetTexCoord(0, 1, 0, 1)
  elseif e.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[e.class] then
    local c = CLASS_ICON_TCOORDS[e.class]
    tex:SetTexture(CLASS_ICONS)
    tex:SetTexCoord(c[1] + 0.02, c[2] - 0.02, c[3] + 0.02, c[4] - 0.02)
  else
    tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
end

local function Stamp(t)
  if not t then return "" end
  if date("%Y%m%d", t) == date("%Y%m%d") then return date("%H:%M", t) end
  return date("%m-%d", t)
end

local function NewRow(i)
  local r = CreateFrame("Button", nil, win.list)
  r:SetHeight(ROW_H)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.fill = r:CreateTexture(nil, "BACKGROUND")
  r.fill:SetAllPoints()
  r.strip = r:CreateTexture(nil, "ARTWORK")
  r.strip:SetSize(3, ROW_H - 14)
  r.strip:SetPoint("LEFT", 2, 0)
  r.stripGlow = r:CreateTexture(nil, "BORDER")
  r.stripGlow:SetSize(7, ROW_H - 10)
  r.stripGlow:SetPoint("CENTER", r.strip, "CENTER")
  -- 多选时的选择框:最左边,头像往右让一点
  r.check = CreateFrame("Frame", nil, r)
  r.check:SetSize(12, 12)
  r.check:SetPoint("LEFT", 4, 0)
  local cEdge = r.check:CreateTexture(nil, "BACKGROUND")
  cEdge:SetAllPoints()
  cEdge:SetColorTexture(0.45, 0.45, 0.48, 1)
  local cFill = r.check:CreateTexture(nil, "BORDER")
  cFill:SetPoint("TOPLEFT", 1, -1)
  cFill:SetPoint("BOTTOMRIGHT", -1, 1)
  cFill:SetColorTexture(0.08, 0.08, 0.09, 1)
  r.check.mark = r.check:CreateTexture(nil, "ARTWORK")
  r.check.mark:SetPoint("TOPLEFT", 3, -3)
  r.check.mark:SetPoint("BOTTOMRIGHT", -3, 3)
  r.check.mark:SetColorTexture(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3], 1)
  r.check:Hide()
  r.avatarEdge = r:CreateTexture(nil, "ARTWORK")
  r.avatarEdge:SetSize(28, 28)
  r.avatarEdge:SetPoint("LEFT", 9, 0)
  r.avatarEdge:SetColorTexture(0, 0, 0, 1)
  r.avatar = r:CreateTexture(nil, "OVERLAY")
  r.avatar:SetPoint("TOPLEFT", r.avatarEdge, "TOPLEFT", 1, -1)
  r.avatar:SetPoint("BOTTOMRIGHT", r.avatarEdge, "BOTTOMRIGHT", -1, 1)
  r.name = r:CreateFontString(nil, "OVERLAY")
  Font(r.name, 13)
  r.name:SetPoint("TOPLEFT", r.avatarEdge, "TOPRIGHT", 8, 0)
  r.name:SetPoint("RIGHT", -34, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.sub = r:CreateFontString(nil, "OVERLAY")
  Font(r.sub, 11)
  r.sub:SetPoint("BOTTOMLEFT", r.avatarEdge, "BOTTOMRIGHT", 8, 0)
  r.sub:SetPoint("RIGHT", -8, 0)
  r.sub:SetJustifyH("LEFT")
  r.sub:SetWordWrap(false)
  r.sub:SetTextColor(0.55, 0.55, 0.58)
  r.time = r:CreateFontString(nil, "OVERLAY")
  Font(r.time, 10)
  r.time:SetPoint("TOPRIGHT", -8, -5)
  r.time:SetTextColor(0.55, 0.55, 0.58)
  r.count = r:CreateFontString(nil, "OVERLAY")
  Font(r.count, 11, "OUTLINE")
  r.count:SetPoint("BOTTOMRIGHT", -8, 6)
  r.count:SetTextColor(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3])
  r:SetScript("OnEnter", function(self) if self.e and self.e.name ~= selected then self.fill:SetColorTexture(1, 1, 1, 0.06) end end)
  r:SetScript("OnLeave", function(self) if self.e and self.e.name ~= selected then self.fill:SetColorTexture(0, 0, 0, 0) end end)
  r:SetScript("OnClick", function(self, button)
    if not self.e then return end
    if multi then -- 多选:点整行就是勾选 / 取消
      local n = self.e.name
      picked[n] = (not picked[n]) and true or nil
      Refresh()
      return
    end
    if button == "RightButton" then
      ContactMenu(self.e)
    else
      selected = self.e.name
      Refresh()
    end
  end)
  win.rows[i] = r
  return r
end

local function Preview(e)
  local m = e.msgs[#e.msgs]
  if not m then return "" end
  local text = m.x and m.x:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "") or L["(战斗中收到)"]
  if m.o then text = L["我:"] .. text end
  return text
end

local function UpdateList()
  local visible = math.max(1, math.floor((win.list:GetHeight() + 1) / ROW_H))
  listOffset = math.max(0, math.min(listOffset, #log.list - visible))
  for i = 1, visible do
    local r = win.rows[i] or NewRow(i)
    local e = log.list[i + listOffset]
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
    r.e = e
    if e then
      SetAvatar(r.avatar, e)
      r.name:SetText(Display(e))
      r.name:SetTextColor(ClassColor(e))
      r.sub:SetText(Preview(e))
      r.time:SetText(Stamp(e.last))
      local n = e.new or 0
      r.count:SetText(n > 0 and n or "")
      r.strip:SetShown(n > 0)
      r.stripGlow:SetShown(n > 0)
      r.strip:SetColorTexture(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3], 1)
      r.stripGlow:SetColorTexture(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3], 0.22)
      if e.name == selected and not multi then r.fill:SetColorTexture(0.36, 0.29, 0.05, 0.9) else r.fill:SetColorTexture(0, 0, 0, 0) end
      r.check:SetShown(multi)
      r.check.mark:SetShown(picked[e.name] and true or false)
      r.avatarEdge:ClearAllPoints()
      r.avatarEdge:SetPoint("LEFT", multi and 20 or 9, 0)
      if multi then
        r.strip:Hide()
        r.stripGlow:Hide()
      end
      r:Show()
    else
      r:Hide()
    end
  end
  for i = visible + 1, #win.rows do win.rows[i]:Hide() end
  win.empty:SetShown(#log.list == 0)
end

local function Line(e, m)
  local c = m.o and OUT_COLOR or IN_COLOR
  local who = m.o and L["我"] or Display(e)
  local text = m.x or ("|cff888888" .. L["(战斗中收到的密语,内容读不了)"] .. "|r")
  return string.format("|cff777777%s|r |cff%02x%02x%02x%s|r  %s", date("%H:%M", m.t),
    c[1] * 255, c[2] * 255, c[3] * 255, who, text)
end

local function UpdateMessages()
  local box = win.msgs
  box:Clear()
  local _, e = Find(selected or "")
  win.header:SetText(e and Display(e) or "")
  if e then win.header:SetTextColor(ClassColor(e)) end
  win.reply:SetShown(e ~= nil)
  if not e then return end
  e.new = nil
  local day
  for _, m in ipairs(e.msgs) do
    local d = date("%Y-%m-%d", m.t)
    if d ~= day then
      day = d
      box:AddMessage("|cff555555—— " .. d .. " ——|r", 1, 1, 1)
    end
    box:AddMessage(Line(e, m), 1, 1, 1)
  end
  box:ScrollToBottom()
end

local function UpdateOne(notify)
  if not notify then return end
  local n = Unread()
  notify:SetShown(db.whisper and true or false)
  notify.count:SetText(n > 0 and n or "")
  notify.lit = n > 0
  notify:SetAlpha((n > 0 or notify:IsMouseOver()) and 1 or 0.7)
  notify.strip:SetShown(n > 0)
  if n > 0 and notify:IsShown() then
    if not notify.breathe:IsPlaying() then notify.breathe:Play() end
  else
    notify.breathe:Stop()
    notify.halo:SetAlpha(0)
  end
end

local function UpdateNotify()
  for _, b in pairs(notifies) do UpdateOne(b) end
end

Refresh = function()
  if win and win:IsShown() then
    if selected and not Find(selected) then selected = nil end
    if not selected and log.list[1] then selected = log.list[1].name end
    UpdateMessages()
    UpdateList()
    -- 多选:底部换成批量按钮,标题栏的"多选"亮着
    win.batch:SetShown(multi)
    win.list:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 8, multi and 38 or 8) -- 多选时列表底下让出一行给按钮
    win.delBtn.label:SetText(string.format(L["删除(%d)"], PickedCount()))
    win.multiBtn.Lit(multi)
  end
  UpdateNotify()
end

local function SendReply(self)
  local text = strtrim(self:GetText() or "")
  local _, e = Find(selected or "")
  if text == "" or not e then return end
  local ok
  if e.class == "BN" then
    local info = BNInfo(e)
    local Send = (C_BattleNet and C_BattleNet.SendWhisper) or BNSendWhisper
    if info and info.bnetAccountID and Send then ok = pcall(Send, info.bnetAccountID, text) end
  else
    -- 新版本里这个函数搬进了 C_ChatInfo;两种都试
    local Send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if Send then ok = pcall(Send, text, "WHISPER", nil, e.name) end
  end
  if ok then self:SetText("") end -- 发出去了才清空;没发出去,打的字留着
end

local function BuildWindow()
  local saved = log.win or {}
  log.win = saved
  local f = CreateFrame("Frame", "MiniChatWhisper", UIParent)
  win = f
  if UISpecialFrames then tinsert(UISpecialFrames, "MiniChatWhisper") end
  f:SetSize(saved.w or 560, saved.h or 360)
  if saved.x then f:SetPoint("CENTER", UIParent, "CENTER", saved.x, saved.y) else f:SetPoint("CENTER", 0, 80) end
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(420, 240, 1200, 900) elseif f.SetMinResize then f:SetMinResize(420, 240) end
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  local function SavePos()
    local cx, cy = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if cx then saved.x, saved.y = cx - ux, cy - uy end
    saved.w, saved.h = f:GetWidth(), f:GetHeight()
  end
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function() f:StopMovingOrSizing() SavePos() end)
  Box(f, 0.06, 0.06, 0.07, 0.97)

  -- 顶部:标题(前面一根小竖条)和关闭
  local tStrip = f:CreateTexture(nil, "ARTWORK")
  tStrip:SetSize(3, 16)
  tStrip:SetPoint("TOPLEFT", 12, -11)
  tStrip:SetColorTexture(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3], 1)
  local title = f:CreateFontString(nil, "OVERLAY")
  Font(title, 14)
  title:SetPoint("LEFT", tStrip, "RIGHT", 8, 0)
  title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  title:SetText(L["密语"])
  local close = CreateFrame("Button", nil, f)
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -7, -6)
  local cbg = close:CreateTexture(nil, "ARTWORK")
  cbg:SetAllPoints()
  cbg:SetColorTexture(0.14, 0.14, 0.15, 1)
  local cx = close:CreateFontString(nil, "OVERLAY")
  Font(cx, 13)
  cx:SetPoint("CENTER")
  cx:SetText("X")
  close:SetScript("OnEnter", function() cbg:SetColorTexture(0.60, 0.12, 0.10, 1) end)
  close:SetScript("OnLeave", function() cbg:SetColorTexture(0.14, 0.14, 0.15, 1) end)
  close:SetScript("OnClick", function() f:Hide() end)

  -- 小按钮:深色底、金字;移上去变亮
  local function SmallBtn(parent, text, w, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    local bg = b:CreateTexture(nil, "ARTWORK")
    bg:SetAllPoints()
    bg:SetColorTexture(0.14, 0.14, 0.15, 1)
    b.label = b:CreateFontString(nil, "OVERLAY")
    Font(b.label, 12)
    b.label:SetPoint("CENTER")
    b.label:SetText(L[text])
    b.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    local lit = false
    function b.Lit(on)
      lit = on and true or false
      bg:SetColorTexture(lit and 0.36 or 0.14, lit and 0.29 or 0.14, lit and 0.05 or 0.15, 1)
    end
    b:SetScript("OnEnter", function(self)
      if not lit then bg:SetColorTexture(0.24, 0.24, 0.26, 1) end
      if tip then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L[tip], 1, 1, 1)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function()
      b.Lit(lit)
      GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    return b
  end

  -- 标题栏左边(标题后面):全部已读、多选、删除陌生人
  local readBtn = SmallBtn(f, "全部已读", 72, MarkAllRead)
  readBtn:SetPoint("LEFT", title, "RIGHT", 14, 0)
  local multiBtn = SmallBtn(f, "多选", 52, function()
    multi = not multi
    wipe(picked)
    Refresh()
  end)
  multiBtn:SetPoint("LEFT", readBtn, "RIGHT", 4, 0)
  local strangerBtn = SmallBtn(f, "删除陌生人", 88, DeleteStrangers, "非好友、非公会")
  strangerBtn.label:SetTextColor(1, 0.45, 0.40)
  strangerBtn:SetPoint("LEFT", multiBtn, "RIGHT", 4, 0)
  f.multiBtn = multiBtn

  -- 左边:联系人
  local list = CreateFrame("Frame", nil, f)
  list:SetPoint("TOPLEFT", 8, -36)
  list:SetPoint("BOTTOMLEFT", 8, 8)
  list:SetWidth(LIST_W)
  local lbg = list:CreateTexture(nil, "BACKGROUND")
  lbg:SetAllPoints()
  lbg:SetColorTexture(1, 1, 1, 0.03)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, d)
    listOffset = listOffset - d
    UpdateList()
  end)
  list:SetScript("OnSizeChanged", function() if f:IsShown() then UpdateList() end end)
  f.list, f.rows = list, {}
  f.empty = list:CreateFontString(nil, "OVERLAY")
  Font(f.empty, 12)
  f.empty:SetPoint("TOP", 0, -20)
  f.empty:SetTextColor(0.5, 0.5, 0.5)
  f.empty:SetText(L["还没有密语"])

  -- 右边:名字、聊天记录、回复
  local right = CreateFrame("Frame", nil, f)
  right:SetPoint("TOPLEFT", list, "TOPRIGHT", 8, 0)
  right:SetPoint("BOTTOMRIGHT", -8, 8)
  local rbg = right:CreateTexture(nil, "BACKGROUND")
  rbg:SetAllPoints()
  rbg:SetColorTexture(1, 1, 1, 0.03)
  f.header = right:CreateFontString(nil, "OVERLAY")
  Font(f.header, 14)
  f.header:SetPoint("TOPLEFT", 10, -8)
  local headerBtn = CreateFrame("Button", nil, right)
  headerBtn:SetPoint("TOPLEFT", f.header, "TOPLEFT")
  headerBtn:SetPoint("BOTTOMRIGHT", f.header, "BOTTOMRIGHT")
  headerBtn:RegisterForClicks("RightButtonUp")
  headerBtn:SetScript("OnClick", function()
    local _, e = Find(selected or "")
    if e then ContactMenu(e) end
  end)
  -- 复制聊天记录:聊天记录框里的字游戏不让直接选,放进复制窗口里选
  local copyBtn = SmallBtn(right, "复制", 52, function()
    local _, e = Find(selected or "")
    if not (e and ns.ShowCopy) then return end
    local out = {}
    for _, m in ipairs(e.msgs) do
      local text = m.x and m.x:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "") or L["(战斗中收到)"]
      out[#out + 1] = date("%Y-%m-%d %H:%M", m.t) .. "  " .. (m.o and L["我"] or Display(e)) .. ": " .. text
    end
    ns.ShowCopy(table.concat(out, "\n"), L["复制"])
  end)
  copyBtn:SetPoint("TOPRIGHT", -6, -4)
  local line = right:CreateTexture(nil, "ARTWORK")
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", 8, -28)
  line:SetPoint("TOPRIGHT", -8, -28)
  line:SetColorTexture(1, 1, 1, 0.08)

  local reply = CreateFrame("EditBox", nil, right)
  reply:SetHeight(24)
  reply:SetPoint("BOTTOMLEFT", 6, 6)
  reply:SetPoint("BOTTOMRIGHT", -6, 6)
  reply:SetAutoFocus(false)
  Font(reply, 13)
  reply:SetTextColor(1, 1, 1)
  reply:SetTextInsets(8, 8, 0, 0)
  reply:SetMaxLetters(255)
  Box(reply, 0.10, 0.10, 0.11, 1, 0.30, 0.30, 0.32)
  reply.hint = reply:CreateFontString(nil, "OVERLAY")
  Font(reply.hint, 12)
  reply.hint:SetPoint("LEFT", 9, 0)
  reply.hint:SetTextColor(0.45, 0.45, 0.48)
  reply.hint:SetText(L["回复(回车发送)"])
  reply:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end)
  reply:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
  reply:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
  reply:SetScript("OnEnterPressed", SendReply)
  reply:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  f.reply = reply

  -- 多选时:全选、删除所选、取消
  local batch = CreateFrame("Frame", nil, f) -- 放在左边联系人列表的底下(多选时列表往上让出这一行)
  batch:SetHeight(24)
  batch:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 8)
  batch:SetWidth(LIST_W)
  batch:Hide()
  local allBtn = SmallBtn(batch, "全选", 44, function()
    local all = PickedCount() == #log.list
    wipe(picked)
    if not all then for _, e in ipairs(log.list) do picked[e.name] = true end end
    Refresh()
  end)
  allBtn:SetPoint("LEFT", 0, 0)
  local delBtn = SmallBtn(batch, "删除(%d)", 72, function()
    if PickedCount() == 0 then return end
    DeleteWhere(function(e) return picked[e.name] end)
  end)
  delBtn.label:SetTextColor(1, 0.45, 0.40)
  delBtn:SetPoint("LEFT", allBtn, "RIGHT", 4, 0)
  local cancelBtn = SmallBtn(batch, "取消", 44, function()
    multi = false
    wipe(picked)
    Refresh()
  end)
  cancelBtn:SetPoint("RIGHT", 0, 0)
  f.batch, f.delBtn = batch, delBtn

  local msgs = CreateFrame("ScrollingMessageFrame", nil, right)
  msgs:SetPoint("TOPLEFT", 10, -34)
  msgs:SetPoint("BOTTOMRIGHT", reply, "TOPRIGHT", -4, 8)
  msgs:SetFontObject(ChatFontNormal or GameFontHighlight)
  msgs:SetJustifyH("LEFT")
  msgs:SetFading(false)
  msgs:SetMaxLines(1000)
  msgs:SetSpacing(2)
  msgs:SetIndentedWordWrap(true)
  msgs:EnableMouseWheel(true)
  msgs:SetScript("OnMouseWheel", function(self, d)
    if d > 0 then self:ScrollUp() self:ScrollUp() else self:ScrollDown() self:ScrollDown() end
  end)
  msgs:SetHyperlinksEnabled(true)
  msgs:SetScript("OnHyperlinkClick", function(_, link, text, button)
    if SetItemRef then pcall(SetItemRef, link, text, button) end
  end)
  f.msgs = msgs

  -- 右下角:拖着改大小
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel(f:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    SavePos()
    UpdateList()
  end)

  f:SetScript("OnShow", Refresh)
  f:SetScript("OnHide", function()
    HideMenu()
    multi = false -- 关窗口就退出多选
    wipe(picked)
    UpdateNotify()
  end)
  f:Hide()
end

function ns.ToggleWhisper()
  if not db.whisper then return end
  if not win then BuildWindow() end
  if win:IsShown() then
    win:Hide()
  else
    -- 打开时先看有新消息的那个人
    for _, e in ipairs(log.list) do
      if (e.new or 0) > 0 then selected = e.name break end
    end
    win:Show()
  end
end

------------------------------------------------------------------------
-- 聊天框右上角的小气泡:有新密语时亮起来,显示数字
------------------------------------------------------------------------
function ns.PlaceNotifies()
  for parent, b in pairs(notifies) do ns.PlaceSide(b, parent, 0) end
end

local function BuildNotify(parent)
  if not parent or notifies[parent] then return end


  local b = CreateFrame("Button", nil, parent)
  notifies[parent] = b
  b:SetSize(18, 18)
  -- 聊天框右边那一竖条(原来滚动条的位置)的最上面,复制按钮在它下面;大小和位置跟"侧边按钮"设置
  if ns.PlaceSide then ns.PlaceSide(b, parent, 0) else b:SetPoint("TOPLEFT", parent, "TOPRIGHT", 3, -2) end


  b:SetFrameLevel(parent:GetFrameLevel() + 5)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture(ICON)
  -- 有新消息时的效果:背后一团淡淡的粉色光慢慢呼吸(亮一下、暗一下,约 1.6 秒一轮),看过就停
  b.halo = b:CreateTexture(nil, "BACKGROUND")
  b.halo:SetSize(34, 34)
  b.halo:SetPoint("CENTER")
  b.halo:SetTexture("Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64")
  b.halo:SetBlendMode("ADD")
  b.halo:SetVertexColor(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3])
  b.halo:SetAlpha(0)
  local breathe = b.halo:CreateAnimationGroup()
  breathe:SetLooping("REPEAT")
  local up = breathe:CreateAnimation("Alpha")
  up:SetFromAlpha(0.15)
  up:SetToAlpha(0.75)
  up:SetDuration(0.8)
  up:SetSmoothing("IN_OUT")
  up:SetOrder(1)
  local down = breathe:CreateAnimation("Alpha")
  down:SetFromAlpha(0.75)
  down:SetToAlpha(0.15)
  down:SetDuration(0.8)
  down:SetSmoothing("IN_OUT")
  down:SetOrder(2)
  b.breathe = breathe
  b.strip = b:CreateTexture(nil, "OVERLAY")
  b.strip:SetSize(12, 2)
  b.strip:SetPoint("TOP", b, "BOTTOM", 0, -1)
  b.strip:SetColorTexture(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3], 1)
  b.count = b:CreateFontString(nil, "OVERLAY")
  Font(b.count, 11, "OUTLINE")
  b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3) -- 数字压在图标右下角(两边都没地方放)
  b.count:SetTextColor(NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3])
  b:SetScript("OnEnter", function(self)
    self:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["密语"], 1, 1, 1)
    local n = Unread()
    if n > 0 then GameTooltip:AddLine(string.format(L["%d 条新消息"], n), NEW_COLOR[1], NEW_COLOR[2], NEW_COLOR[3]) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
    UpdateNotify()
  end)
  b:SetScript("OnClick", ns.ToggleWhisper)
  b:SetScript("OnShow", function(self) UpdateOne(self) end) -- 切到这个标签时:有新消息的话接着呼吸
end

------------------------------------------------------------------------
-- 事件
------------------------------------------------------------------------
ns.On("CHAT_MSG_WHISPER", function(text, author, _, _, _, flag, _, _, _, _, _, guid)
  local class = (not IsSecret(flag) and (flag == "GM" or flag == "DEV")) and "GM" or nil
  Record(author, class, text, false, guid)
end)
ns.On("CHAT_MSG_WHISPER_INFORM", function(text, target, _, _, _, flag, _, _, _, _, _, guid)
  local class = (not IsSecret(flag) and (flag == "GM" or flag == "DEV")) and "GM" or nil
  Record(target, class, text, true, guid)
end)
local function BNName(bnid)
  if not (C_BattleNet and C_BattleNet.GetAccountInfoByID) or IsSecret(bnid) then return nil end
  local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnid)
  if ok and type(info) == "table" and Plain(info.battleTag) then return info.battleTag end
end
ns.On("CHAT_MSG_BN_WHISPER", function(text, _, _, _, _, _, _, _, _, _, _, _, bnid)
  Record(BNName(bnid), "BN", text, false, nil, bnid)
end)
ns.On("CHAT_MSG_BN_WHISPER_INFORM", function(text, _, _, _, _, _, _, _, _, _, _, _, bnid)
  Record(BNName(bnid), "BN", text, true, nil, bnid)
end)
ns.On("PLAYER_LOGOUT", function()
  if db and not db.whisperKeep then wipe(log.list) end
end)

function ns.ClearWhispers()
  wipe(log.list)
  selected = nil
  Refresh()
end

ns.OnLogin(function()
  db = ns.db
  if type(MiniChatWhispersDB) ~= "table" then MiniChatWhispersDB = {} end
  log = MiniChatWhispersDB
  if type(log.list) ~= "table" then log.list = {} end
  -- 每个聊天窗口(战斗记录那个除外)挂一个;临时开出来的密语窗口也补上
  local function BuildAll()
    for i = 1, math.max(NUM_CHAT_WINDOWS or 10, 50) do -- 临时密语窗口编号会超过 10
      local f = _G["ChatFrame" .. i]
      if f and f ~= COMBATLOG then pcall(BuildNotify, f) end
    end
  end
  BuildAll()
  if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
      BuildAll()
      UpdateNotify()
    end)
  end
  UpdateNotify()
end)
ns.OnRefresh(function()
  if not log then return end
  if win and not db.whisper then win:Hide() end
  UpdateNotify()
end)

SLASH_MINICHATWHISPER1 = "/mw"
SlashCmdList["MINICHATWHISPER"] = function() if ns.ToggleWhisper then ns.ToggleWhisper() end end
