$ErrorActionPreference = "Stop"

$Target = "D:\oldgame\wow3\1\Interface\AddOns\AzerothSurvivors\Inspect.lua"
$Backup = Get-ChildItem -LiteralPath (Split-Path -Parent $Target) -Filter "Inspect.lua.bak_raidright_*" -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

if (-not $Backup) {
    throw "没有找到团队右键补丁备份，未执行回滚。"
}

Copy-Item -LiteralPath $Backup.FullName -Destination $Target -Force
Write-Host "已还原团队补丁安装前的 Inspect.lua。" -ForegroundColor Green
Write-Host "还原来源：$($Backup.FullName)"
Write-Host "注意：此操作会一并撤销在团队补丁安装之后对 Inspect.lua 所作的修改。"
