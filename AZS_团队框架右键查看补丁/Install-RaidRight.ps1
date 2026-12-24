$ErrorActionPreference = "Stop"

$GameRoot = "D:\oldgame\wow3\1"
$Target = Join-Path $GameRoot "Interface\AddOns\AzerothSurvivors\Inspect.lua"
$Marker = "AZS_RAID_RIGHT_INSPECT_HOOK_V1"

if (-not (Test-Path -LiteralPath $Target -PathType Leaf)) {
    throw "Target file not found: $Target"
}

$Content = [System.IO.File]::ReadAllText($Target)

if ($Content.Contains($Marker)) {
    throw "Patch marker already exists. No changes were made."
}

$Anchor = 'local watcher = CreateFrame("Frame");'
$AnchorCount = ([regex]::Matches($Content, [regex]::Escape($Anchor))).Count
if ($AnchorCount -ne 1) {
    throw "Safety check failed: expected exactly one insertion anchor; found $AnchorCount. No changes were made."
}

if (-not $Content.Contains("function AZS_InspectUnit")) {
    throw "Safety check failed: AZS_InspectUnit was not found. No changes were made."
}

$LuaLines = @(
'-- AZS_RAID_RIGHT_INSPECT_HOOK_V1'
'-- Right-click hook for stock raid roster buttons.'
'local AZS_RaidInspectHooked = {};'
'local AZS_RaidInspectScan = CreateFrame("Frame");'
'local AZS_RaidInspectElapsed = 0;'
''
'local function AZS_HookRaidInspectButtons()'
'    for i = 1, 40 do'
'        local button = _G["RaidGroupButton" .. i];'
'        if button and not AZS_RaidInspectHooked[button] then'
'            AZS_RaidInspectHooked[button] = true;'
'            button:HookScript("OnClick", function(self, mouseButton)'
'                local clickedButton = mouseButton or arg1;'
'                if clickedButton ~= "RightButton" then'
'                    return;'
'                end'
'                local unit = self.unit;'
'                if (not unit) and self.GetAttribute then'
'                    unit = self:GetAttribute("unit");'
'                end'
'                if unit and UnitExists(unit) and not UnitIsUnit(unit, "player") then'
'                    AZS_InspectUnit(unit);'
'                end'
'            end);'
'        end'
'    end'
'end'
''
'AZS_RaidInspectScan:RegisterEvent("PLAYER_LOGIN");'
'AZS_RaidInspectScan:RegisterEvent("RAID_ROSTER_UPDATE");'
'AZS_RaidInspectScan:RegisterEvent("PARTY_MEMBERS_CHANGED");'
'AZS_RaidInspectScan:SetScript("OnEvent", function()'
'    AZS_HookRaidInspectButtons();'
'end);'
'AZS_RaidInspectScan:SetScript("OnUpdate", function()'
'    AZS_RaidInspectElapsed = AZS_RaidInspectElapsed + arg1;'
'    if AZS_RaidInspectElapsed >= 1 then'
'        AZS_RaidInspectElapsed = 0;'
'        AZS_HookRaidInspectButtons();'
'    end'
'end);'
''
)

$RaidHook = $LuaLines -join [Environment]::NewLine
$Backup = "$Target.bak_raidright_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
Copy-Item -LiteralPath $Target -Destination $Backup

try {
    $Updated = $Content.Replace($Anchor, $RaidHook + [Environment]::NewLine + $Anchor)
    [System.IO.File]::WriteAllText($Target, $Updated, (New-Object System.Text.UTF8Encoding($false)))
}
catch {
    Copy-Item -LiteralPath $Backup -Destination $Target -Force
    throw
}

Write-Host ""
Write-Host "Raid right-click patch installed." -ForegroundColor Green
Write-Host "Modified: $Target"
Write-Host "Backup: $Backup"
Write-Host "Scanned button names: RaidGroupButton1 through RaidGroupButton40"
Write-Host "Only right-click is handled; left-click is unchanged."
Write-Host "Exit the game completely and restart it before testing."
