-- MiniChat - 聊天框换成现代一点的样子(不花哨):
--   滚动条:原生那根带上下箭头、棕色滑块的滚动条收起来,换成右边一根 2 像素的细线,只在往上翻过的时候出现;
--           "回到最底下"的按钮换成一个淡蓝色的向下箭头(什么时候出现仍由游戏决定)。滚动用滚轮(Shift 到顶 / 到底)。
--   输入框:原生的花边框换成深色平底 + 1 像素细边,打字时细边变成淡蓝色。

-- 每一样有自己的开关;关掉要重载界面才完全恢复(原生的东西我们没有删,只是收起来了)。

local ADDON, ns = ...
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ARROW = "Interface\\AddOns\\MiniChat\\Textures\\bottom"
local ACCENT = { 0.55, 0.85, 1.00 } -- 淡蓝
local NUM_WINDOWS = NUM_CHAT_WINDOWS or 10

local function EachChatFrame(fn)
  -- 临时弹出来的密语窗口编号会超过 10(从 11 往后排):一直数到没有为止
  for i = 1, math.max(NUM_WINDOWS, 50) do
    local f = _G["ChatFrame" .. i]
    if f then fn(f, i) end
  end
end

-- 让一个东西一直藏着:游戏再叫它显示,立刻又藏回去
local function KeepHidden(f)
  if type(f) ~= "table" or not f.Hide or f.miniChatKeepHidden then return end
  f.miniChatKeepHidden = true
  f:Hide()
  f:HookScript("OnShow", function(self) self:Hide() end)
end

-- 一张贴图永远透明(游戏会 Show / Hide 它,但不会动它的透明度)
local function Clear(tex)
  if type(tex) == "table" and tex.SetAlpha then tex:SetAlpha(0) end
end

------------------------------------------------------------------------
-- 滚动条
------------------------------------------------------------------------
local function UpdateIndicator(f)
  local ind = f.miniChatScroll
  if not ind then return end
  local ok, offset = pcall(f.GetScrollOffset, f)
  local okMax, max = pcall(function() return f:GetMaxScrollRange() end)
  if not okMax or type(max) ~= "number" then
    local okN, n = pcall(f.GetNumMessages, f)
    max = okN and type(n) == "number" and n or 0
  end
  if not ok or type(offset) ~= "number" or offset <= 0 or max <= 0 then
    ind:Hide()
    return
  end
  ind:Show()
  local h = ind:GetHeight()
  local len = math.max(16, h * 0.18)
  local pos = math.min(1, offset / max) -- 0 = 最底下,1 = 最上面
  ind.thumb:ClearAllPoints()
  ind.thumb:SetPoint("BOTTOM", ind, "BOTTOM", 0, (h - len) * pos)
  ind.thumb:SetHeight(len)
end

local function ModernScroll(f)
  if f.miniChatScroll then return end
  -- 原生滚动条(新版是一整根 f.ScrollBar;老版是按钮框里的上 / 下 / 到底三个按钮)
  KeepHidden(f.ScrollBar)
  local name = f:GetName()
  for _, suffix in ipairs({ "ButtonFrameUpButton", "ButtonFrameDownButton", "ButtonFrameBottomButton" }) do
    KeepHidden(_G[name .. suffix])
  end
  -- 右边一根细线:轨道很淡,滑块淡蓝;只在往上翻过的时候出现
  local ind = CreateFrame("Frame", nil, f)
  ind:SetWidth(2)
  ind:SetPoint("TOPRIGHT", f, "TOPRIGHT", 19, -44) -- 右边那一竖条的最右边,让开上面两个图标
  ind:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 19, 22) -- 下面让开"回到最底下"的箭头
  ind:SetFrameLevel(f:GetFrameLevel() + 4)
  local track = ind:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(1, 1, 1, 0.08)
  ind.thumb = ind:CreateTexture(nil, "ARTWORK")
  ind.thumb:SetWidth(2)
  ind.thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.85)
  ind:Hide()
  f.miniChatScroll = ind
  -- 位置跟着滚动走:每 0.1 秒看一眼(只看显示着的窗口)
  local t = 0
  f:HookScript("OnUpdate", function(self, dt)
    t = t + dt
    if t < 0.1 then return end
    t = 0
    UpdateIndicator(self)
  end)
  -- 回到最底下:换成淡蓝色的向下箭头
  local btb = f.ScrollToBottomButton
  if btb then
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
      local tex = btb[getter] and btb[getter](btb)
      if tex then
        tex:SetTexture(ARROW)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:ClearAllPoints()
        tex:SetPoint("CENTER")
        tex:SetSize(14, 14)
        if getter == "GetHighlightTexture" then
          tex:SetVertexColor(1, 1, 1, 0.5)
        else
          tex:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
        end
      end
    end
    Clear(btb.Flash)
  end
end

------------------------------------------------------------------------
-- 输入框
------------------------------------------------------------------------
local function ModernEdit(eb)
  if not eb or eb.miniChatModern then return end
  eb.miniChatModern = true
  local name = eb:GetName()
  for _, suffix in ipairs({ "Left", "Right", "Mid", "FocusLeft", "FocusRight", "FocusMid" }) do Clear(_G[name .. suffix]) end
  Clear(eb.focusLeft) Clear(eb.focusRight) Clear(eb.focusMid)
  -- 深色平底 + 1 像素细边(比输入框本身上下各收 5 像素,和文字贴得刚好)
  local edge = eb:CreateTexture(nil, "BACKGROUND", nil, -8)
  edge:SetPoint("TOPLEFT", 4, -5)
  edge:SetPoint("BOTTOMRIGHT", -4, 5)
  local fill = eb:CreateTexture(nil, "BACKGROUND", nil, -7)
  fill:SetPoint("TOPLEFT", edge, "TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -1, 1)
  fill:SetColorTexture(0.05, 0.05, 0.06, 0.92)
  local strip = eb:CreateTexture(nil, "BORDER")
  strip:SetSize(2, 12)
  strip:SetPoint("LEFT", edge, "LEFT", 5, 0)
  local function Paint(focused)
    if focused then
      edge:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
      strip:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    else
      edge:SetColorTexture(0.30, 0.30, 0.32, 1)
      strip:SetColorTexture(0.45, 0.45, 0.48, 1)
    end
  end
  Paint(eb:HasFocus())
  eb:HookScript("OnEditFocusGained", function() Paint(true) end)
  eb:HookScript("OnEditFocusLost", function() Paint(false) end)
  -- 文字往右让出竖条的位置
  if eb.GetTextInsets and eb.SetTextInsets then
    local l, r, t, b = eb:GetTextInsets()
    if type(l) == "number" then eb:SetTextInsets(l + 6, r or 0, t or 0, b or 0) end
  end
end

------------------------------------------------------------------------
ns.OnLogin(function()
  local db = ns.db
  if db.modernScroll then EachChatFrame(function(f) pcall(ModernScroll, f) end) end
  if db.modernEdit then EachChatFrame(function(f) pcall(ModernEdit, f.editBox or _G[f:GetName() .. "EditBox"]) end) end
  -- 临时开出来的密语窗口也换上
  if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
      EachChatFrame(function(f)
        if db.modernScroll then pcall(ModernScroll, f) end
        if db.modernEdit then pcall(ModernEdit, f.editBox or _G[f:GetName() .. "EditBox"]) end
      end)
    end)
  end
end)
