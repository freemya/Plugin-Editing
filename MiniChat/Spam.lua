-- MiniChat - 屏蔽商业刷屏
-- 主城频道里附魔、开门、大水、收宝箱这类广告:同一个人短时间发同样的话(刷屏),
-- 或者一句话里命中好几个屏蔽词,就不显示。小队、团队、公会、密语、系统消息、NPC 一概不管;
-- 自己、好友、公会成员、同队的人说的话永远放行。

local ADDON, ns = ...

local IsSecret = issecretvalue or function() return false end

-- 默认屏蔽词(比对前消息会去掉空格和符号、英文转小写,所以这里也写成连在一起的小写)
ns.SPAM_WORDS = table.concat({
  "附魔", "fm", "十字军", "灼热", "启示", "洞察", "法伤", "移速", "护腕", "项链", "披风", "胸甲",
  "代工", "询价", "平价", "真人", "大水", "面包", "开门", "接送", "6组", "1g", "宝箱", "长期收",
  "报销", "来报装备", "金团", "代练", "mmm",
}, " ")

-- 能选的频道:说、喊话,外加当前加入的数字频道(综合、交易、本地防务、寻求组队、世界频道……)。
-- 存的是"关掉的"名字,新加入的频道默认就在屏蔽范围里
ns.SPAM_FIXED = { { "SAY", "说" }, { "YELL", "喊话" } }

function ns.SpamChannels()
  local out = {}
  local list = { GetChannelList() }
  for i = 1, #list, 3 do
    local name = list[i + 1]
    if type(name) == "string" and not IsSecret(name) then
      name = name:match("^([^%-]-)%s*%-") or name -- "综合 - 奥格瑞玛" 只留前面
      out[#out + 1] = strtrim(name)
    end
  end
  return out
end

-- 比对用的文本:链接只留文字、去掉颜色和图标、去掉空格和各种符号(全角也去)、全角字母数字转半角、英文转小写
local FULL_PUNCT = { "，", "。", "！", "？", "、", "；", "：", "（", "）", "【", "】", "《", "》", "“", "”", "‘", "’",
  "…", "～", "·", "｜", "—", "＋", "－", "／", "＊", "　", "〔", "〕", "「", "」", "『", "』", "￥" }
local function Normalize(msg)
  local s = msg:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  for _, p in ipairs(FULL_PUNCT) do s = s:gsub(p, "") end
  -- 全角 ０-９ Ａ-Ｚ ａ-ｚ(EF BC 90-99 / A1-BA,EF BD 81-9A)
  s = s:gsub("\239\188([\144-\153])", function(c) return string.char(c:byte() - 144 + 48) end)
  s = s:gsub("\239\188([\161-\186])", function(c) return string.char(c:byte() - 161 + 97) end)
  s = s:gsub("\239\189([\129-\154])", function(c) return string.char(c:byte() - 129 + 97) end)
  s = s:gsub("[%s%p]", ""):lower()
  return s
end

local words, wordsFrom = {}, nil
local function Words()
  local src = ns.db.spamWords or ns.SPAM_WORDS
  if src == wordsFrom then return words end
  wordsFrom, words = src, {}
  local seen = {}
  for w in src:gsub("[，、,;；]", " "):gmatch("%S+") do
    w = Normalize(w)
    if w ~= "" and not seen[w] then
      seen[w] = true
      words[#words + 1] = w
    end
  end
  return words
end

-- 放行的人:自己、好友、公会、同队
local function Trusted(author, guid)
  local short = Ambiguate and Ambiguate(author, "none") or author
  if short == UnitName("player") then return true end
  if type(guid) == "string" and not IsSecret(guid) and guid ~= "" then
    if C_FriendList and C_FriendList.IsFriend then
      local ok, yes = pcall(C_FriendList.IsFriend, guid)
      if ok and yes then return true end
    end
    if IsGuildMember then
      local ok, yes = pcall(IsGuildMember, guid)
      if ok and yes then return true end
    end
  end
  if UnitInParty(short) or UnitInRaid(short) then return true end
  return false
end

-- 同一行消息会给每个聊天标签各过一遍:按消息编号记住第一次的结论,后面直接用(刷屏计数也只算一次)
local decided, decidedN = {}, 0
local last = {} -- [发言人] = { text, time }
local REPEAT_WINDOW = 120

local function Decide(event, msg, author, chanBase, guid)
  local db = ns.db
  local key = event == "CHAT_MSG_CHANNEL" and chanBase or (event == "CHAT_MSG_SAY" and "SAY" or "YELL")
  if type(key) ~= "string" or (db.spamOff and db.spamOff[key]) then return false end
  if Trusted(author, guid) then return false end
  local norm = Normalize(msg)
  if norm == "" then return false end
  local now = GetTime()
  if db.spamRepeat and #norm >= 8 then
    local prev = last[author]
    last[author] = { norm, now }
    if prev and prev[1] == norm and now - prev[2] < REPEAT_WINDOW then return true end
  end
  local need, hits = db.spamHits or 2, 0
  for _, w in ipairs(Words()) do
    if norm:find(w, 1, true) then
      hits = hits + 1
      if hits >= need then return true end
    end
  end
  return false
end

local function Filter(_, event, msg, author, _, _, _, _, _, _, chanBase, _, lineID, guid)
  local db = ns.db
  if not db or not db.spamOn then return false end
  if type(msg) ~= "string" or type(author) ~= "string" or IsSecret(msg) or IsSecret(author) then return false end
  if IsSecret(lineID) or IsSecret(chanBase) then return false end
  if type(chanBase) == "string" then chanBase = strtrim(chanBase:match("^([^%-]-)%s*%-") or chanBase) end
  if lineID and decided[lineID] ~= nil then return decided[lineID] end
  local ok, block = pcall(Decide, event, msg, author, chanBase, guid)
  block = ok and block or false
  if lineID then
    decidedN = decidedN + 1
    if decidedN > 500 then wipe(decided) decidedN = 0 end
    decided[lineID] = block
  end
  return block
end

ns.OnLogin(function()
  local AddFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if not AddFilter then return end
  for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do pcall(AddFilter, e, Filter) end
  -- 刷屏记录别越攒越多:每 5 分钟清掉旧的
  C_Timer.NewTicker(300, function()
    local now = GetTime()
    for k, v in pairs(last) do
      if now - v[2] > REPEAT_WINDOW then last[k] = nil end
    end
  end)
end)
