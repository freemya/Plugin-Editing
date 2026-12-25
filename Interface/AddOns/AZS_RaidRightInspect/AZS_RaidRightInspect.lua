-- AZS 团队框架右键查看装备
-- Raid25：同时扫描全局按钮名称和框架实际子按钮。
-- Raid5：保留原有挂钩方式，不修改其行为。

local function GetInspectUnit(button)
    if not button then
        return nil
    end

    local unit = button.unit

    if (not unit or unit == "") and button.GetAttribute then
        local ok, value = pcall(button.GetAttribute, button, "unit")
        if ok then
            unit = value
        end
    end

    if unit and unit ~= "" then
        return unit
    end

    return nil
end

local function HookInspectButton(button)
    if not button or not button.HookScript then
        return
    end

    if button.AZS_RaidInspectHooked then
        return
    end

    button:HookScript("OnClick", function(self, mouseButton)
        if mouseButton ~= "RightButton" then
            return
        end

        local unit = GetInspectUnit(self)
        if unit and type(AZS_InspectUnit) == "function" then
            AZS_InspectUnit(unit)
        end
    end)

    button.AZS_RaidInspectHooked = true
end

local function HookRaid25Buttons()
    -- 按全局名称扫描，兼容已验证过的按钮命名方式。
    for i = 1, 40 do
        HookInspectButton(_G["AzerothSurvivorsRaid25UnitButton" .. i])
    end

    -- 再扫描 Raid25 框架的实际子按钮，兼容人数变化时的动态创建。
    local raid25 = _G["AzerothSurvivorsRaid25"]
    if raid25 and raid25.GetChildren then
        local children = { raid25:GetChildren() }
        for i = 1, table.getn(children) do
            HookInspectButton(children[i])
        end
    end
end

local function HookRaid5Buttons()
    -- Raid5 原有逻辑保持不变。
    for i = 1, 5 do
        HookInspectButton(_G["AzerothSurvivorsUnitFrameRaid5" .. i])
    end
end

local function HookRaidButtons()
    HookRaid25Buttons()
    HookRaid5Buttons()
end

-- 定期扫描，兼容团队人数变化后才创建的按钮。
local watcher = CreateFrame("Frame")
local elapsed = 0

watcher:SetScript("OnUpdate", function(self, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.5 then
        elapsed = 0
        HookRaidButtons()
    end
end)

HookRaidButtons()
