-- MiniChat - 语言
-- 源文字是中文;英文是下面这张表。用法:ns.L["中文"]。

local ADDON, ns = ...

local EN = {
  -- 密语
  ["密语"] = "Whispers", ["打开"] = "Open", ["清空"] = "Clear", ["密语记录"] = "Whisper log", ["密语窗口"] = "Whisper window",
  ["记录跨登录保存"] = "Keep across sessions", ["新密语提示音"] = "Sound on new whisper", ["每人保留条数"] = "Lines per contact",
  ["清空全部记录"] = "Clear all records", ["右键打开密语"] = "Right-click: whispers", ["还没有密语"] = "No whispers yet",
  ["多选"] = "Select", ["全部已读"] = "Mark all read", ["全选"] = "All", ["删除(%d)"] = "Delete (%d)", ["删除陌生人"] = "Delete strangers", ["取消"] = "Cancel", ["非好友、非公会"] = "Not a friend or guild member",
  ["复制"] = "Copy",
  ["回复(回车发送)"] = "Reply (Enter to send)", ["我"] = "Me", ["我:"] = "Me: ", ["%d 条新消息"] = "%d new",
  ["(战斗中收到)"] = "(received in combat)", ["(战斗中收到的密语,内容读不了)"] = "(received in combat, text unavailable)",
  ["复制名字"] = "Copy name", ["加为好友"] = "Add friend", ["邀请组队"] = "Invite", ["查询玩家"] = "Who",
  ["屏蔽"] = "Ignore", ["删除记录"] = "Delete",
  -- 外观
  ["标签小竖条"] = "Tab accent strips", ["标签"] = "Tab", ["细线滚动条"] = "Thin scroll indicator", ["平底输入框"] = "Flat edit box",
  ["MiniChat 选项面板"] = "MiniChat Options",
  ["恢复默认设置"] = "Reset to defaults",
  ["/mchat 打开本窗口"] = "/mchat opens this window",
  -- 分页
  ["显示"] = "Display",
  ["工具"] = "Tools",
  ["输入"] = "Input",
  ["提醒"] = "Alerts", ["屏蔽广告"] = "Spam filter",
  ["通用"] = "General",
  -- 各项
  ["频道快捷按钮"] = "Channel buttons",
  ["快捷按钮大小 (%)"] = "Channel button size (%)",
  ["快捷按钮左右"] = "Channel buttons X",
  ["快捷按钮上下"] = "Channel buttons Y",
  ["侧边按钮大小 (%)"] = "Side button size (%)",
  ["侧边按钮左右"] = "Side buttons X",
  ["侧边按钮上下"] = "Side buttons Y",
  ["拖动调整窗口大小"] = "Drag to resize",
  ["名字按职业着色"] = "Class colored names",
  ["频道名缩写"] = "Short channel names",
  ["时间戳"] = "Timestamps",
  ["时间格式"] = "Time format",
  ["时:分"] = "HH:MM",
  ["时:分:秒"] = "HH:MM:SS",
  ["复制聊天按钮"] = "Copy chat button",
  ["点击网址复制"] = "Click URLs to copy",
  ["/tt 密语目标"] = "/tt whispers target",
  ["清理异常频道"] = "Clean up broken channels",
  ["清理"] = "Clean",
  ["方向键不用按 Alt"] = "Arrow keys without Alt",
  ["输入框在上方"] = "Edit box on top",
  ["隐藏原生按钮"] = "Hide default buttons",
  ["滚轮加强"] = "Better mouse wheel",
  ["点名高亮"] = "Highlight mentions",
  ["名字的一部分也算"] = "Match part of my name",
  ["屏蔽商业刷屏"] = "Block trade spam", ["屏蔽重复消息"] = "Block repeated messages", ["命中几个词才屏蔽"] = "Words needed to block",
  ["屏蔽词(空格隔开)"] = "Blocked words (space separated)", ["恢复默认词"] = "Default words",
  ["屏蔽哪些频道(小队、团队、公会、密语不管)"] = "Channels to filter (party, raid, guild, whispers never)",
  ["说"] = "Say", ["喊话"] = "Yell",
  ["提示音"] = "Alert sound",
  ["关键字"] = "Keywords",
  ["小地图按钮"] = "Minimap button",
  ["点击打开设置"] = "Click to open settings",
  ["语言"] = "Language",
  ["自动"] = "Auto",
  ["中文"] = "Chinese",
  -- 频道快捷按钮上的字
  ["说"] = "S", ["喊"] = "Y", ["队"] = "P", ["团"] = "R", ["会"] = "G", ["综"] = "1", ["交"] = "2", ["骰"] = "D", ["组"] = "L", ["世"] = "W",
  -- 提示
  ["复制聊天"] = "Copy chat",
  ["复制网址"] = "Copy URL",
  ["Ctrl+C 复制,Esc 关闭"] = "Ctrl+C to copy, Esc to close",
  ["这个窗口没有可复制的内容"] = "Nothing to copy in this window",
  ["没有选中玩家"] = "No player targeted",
  ["已清理: "] = "Cleaned: ",
  ["没有发现异常频道"] = "No broken channels found",
}

local useEN = false

-- lang: "AUTO"(按客户端语言)/ "zh" / "en"
function ns.SetLanguage(lang)
  if lang == "en" then
    useEN = true
  elseif lang == "zh" then
    useEN = false
  else
    local loc = GetLocale()
    useEN = not (loc == "zhCN" or loc == "zhTW")
  end
end
ns.SetLanguage("AUTO")

ns.L = setmetatable({}, {
  __index = function(_, key)
    if useEN then return EN[key] or key end
    return key
  end,
})
