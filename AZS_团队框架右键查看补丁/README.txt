Azeroth Survivors 团队框架右键查看装备补丁

目标：
右键标准团队框架成员按钮时，打开游戏现有 AZSInspect 装备查看窗口。
左键不处理。队伍右键功能保持原样。

安装：
1. 下载本目录中的 Install-RaidRight.ps1。
2. 在 PowerShell 中执行：
   powershell -NoProfile -ExecutionPolicy Bypass -File ".\Install-RaidRight.ps1"
3. 完全退出游戏，再重新启动进入团队测试。

脚本固定检查游戏目录：
D:\oldgame\wow3\1

脚本只在 AzerothSurvivors\Inspect.lua 中插入一个独立的团队按钮钩子：
- 扫描 RaidGroupButton1 至 RaidGroupButton40；
- 通过事件及每秒一次的轻量扫描处理延迟创建的团队按钮；
- 仅响应 RightButton；
- 调用现有 AZS_InspectUnit(unit)。

安全措施：
- 自动备份 Inspect.lua；
- 如果目标文件、插入锚点或函数检查不符合预期，会停止且不修改；
- 如果检测到补丁标记，会阻止重复安装；
- 不重写 HookParty；
- 不改动装备查看窗口 UI；
- 不改动战斗提示汉化内容。

回滚：
   powershell -NoProfile -ExecutionPolicy Bypass -File ".\Rollback-RaidRight.ps1"

注意：
这是针对标准 RaidGroupButton1..40 的补丁。如果游戏团队框架使用完全独立的自定义按钮名称，仍需根据实际框体名称追加适配；不能仅凭标准按钮钩子保证覆盖自定义框架。
