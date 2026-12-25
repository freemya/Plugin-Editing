-- AZS 团队框架右键查看装备
-- Raid25 动态团队按钮已在游戏内验证：
-- OnClick 的第二个参数为 "RightButton"。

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
        -- 旧客户端中 OnClick 的第二个参数就是鼠标按键。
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

local function HookRaidButtons()
    -- Raid25：动态团队框架，最多扫描 40 个单位按钮。
    for i = 1, 40 do
        HookInspectButton(_G["AzerothSurvivorsRaid25UnitButton" .. i])
    end

    -- Raid5：独立的 5 人团队框架按钮。
    for i = 1, 5 do
        HookInspectButton(_G["AzerothSurvivorsUnitFrameRaid5" .. i])
    end
end

-- 持续扫描，确保团队框架稍后创建的按钮也能挂接事件。
local watcher = CreateFrame("Frame")
local elapsed = 0

watcher:SetScript("OnUpdate", function(self, delta)
    elapsed = elapsed + delta

    if elapsed >= 1 then
        elapsed = 0
        HookRaidButtons()
    end
end)

HookRaidButtons()
