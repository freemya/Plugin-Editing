$ErrorActionPreference = "Stop"

$GameRoot = "D:\oldgame\wow3\1"
$Target = Join-Path $GameRoot "Interface\AddOns\AzerothSurvivors\Inspect.lua"
$Marker = "AZS_RAID_RIGHT_INSPECT_HOOK_V1"

if (-not (Test-Path -LiteralPath $Target -PathType Leaf)) {
    throw "找不到目标文件：$Target"
}

$Content = [System.IO.File]::ReadAllText($Target, [System.Text.Encoding]::UTF8)

if ($Content.Contains($Marker)) {
    throw "检测到团队右键补丁标记，可能已经安装。未作任何修改。"
}

$Anchor = 'local watcher = CreateFrame("Frame");'
$AnchorCount = ([regex]::Matches($Content, [regex]::Escape($Anchor))).Count
if ($AnchorCount -ne 1) {
    throw "安全检查失败：Inspect.lua 中未找到唯一插入位置（local watcher = CreateFrame(""Frame"");）。匹配数：$AnchorCount。文件未修改。"
}

if (-not $Content.Contains("function AZS_InspectUnit")) {
    throw "安全检查失败：未找到 AZS_InspectUnit 函数。文件未修改。"
}

$RaidHook = @'
-- AZS_RAID_RIGHT_INSPECT_HOOK_V1
-- Add a right-click inspect hook to the stock raid roster buttons.
local AZS_RaidInspectHooked = {};
local AZS_RaidInspectScan = CreateFrame("Frame");
local AZS_RaidInspectElapsed = 0;

local function AZS_HookRaidInspectButtons()
    for i = 1, 40 do
        local button = _G["RaidGroupButton" .. i];
        if button and not AZS_RaidInspectHooked[button] then
            AZS_RaidInspectHooked[button] = true;
            button:HookScript("OnClick", function(self, mouseButton)
                local clickedButton = mouseButton or arg1;
                if clickedButton ~= "RightButton" then
                    return;
                end

                local unit = self.unit;
                if (not unit) and self.GetAttribute then
                    unit = self:GetAttribute("unit");
                end

                if unit and UnitExists(unit) and not UnitIsUnit(unit, "player") then
                    AZS_InspectUnit(unit);
                end
            end);
        end
    end
end

AZS_RaidInspectScan:RegisterEvent("PLAYER_LOGIN");
AZS_RaidInspectScan:RegisterEvent("RAID_ROSTER_UPDATE");
AZS_RaidInspectScan:RegisterEvent("PARTY_MEMBERS_CHANGED");
AZS_RaidInspectScan:SetScript("OnEvent", function()
    AZS_HookRaidInspectButtons();
end);
AZS_RaidInspectScan:SetScript("OnUpdate", function()
    AZS_RaidInspectElapsed = AZS_RaidInspectElapsed + arg1;
    if AZS_RaidInspectElapsed >= 1 then
        AZS_RaidInspectElapsed = 0;
        AZS_HookRaidInspectButtons();
    end
end);
'@

$Backup = "$Target.bak_raidright_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
Copy-Item -LiteralPath $Target -Destination $Backup

try {
    $Updated = $Content.Replace($Anchor, $RaidHook + [Environment]::NewLine + $Anchor)
    [System.IO.File]::WriteAllText($Target, $Updated, [System.Text.UTF8Encoding]::new($false))
}
catch {
    Copy-Item -LiteralPath $Backup -Destination $Target -Force
    throw
}

Write-Host ""
Write-Host "团队框架右键查看补丁安装完成。" -ForegroundColor Green
Write-Host "修改文件：$Target"
Write-Host "原文件备份：$Backup"
Write-Host "扫描按钮：RaidGroupButton1 至 RaidGroupButton40"
Write-Host "效果：右键团队成员按钮调用现有 AZS_InspectUnit；左键不处理。"
Write-Host "队伍右键代码保持原样；未重写窗口或修改 tooltip 汉化。"
Write-Host "请完全退出游戏后重新启动，再进入团队测试。"
