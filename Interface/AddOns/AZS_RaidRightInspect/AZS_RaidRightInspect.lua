-- AZS 团队框架右键查看装备
-- Raid5 与 Raid25 使用完全独立的挂钩逻辑，互不共用标记。

--==================================================
-- Raid5：五人框架
-- 单独绑定，使用独立标记，不依赖 Raid25 的函数或标记。
--==================================================

local function HookRaid5Buttons()
    if type(AZS_InspectUnit) ~= "function" then
        return
    end

    for i = 1, 5 do
        local button = _G["AzerothSurvivorsUnitFrameRaid5" .. i]

        if button and button.HookScript and not button.AZS_Raid5InspectHooked then
            button:HookScript("OnClick", function(self, mouseButton)
                if mouseButton ~= "RightButton" then
                    return
                end

                local unit = self.unit
                if (not unit or unit == "") and self.GetAttribute then
                    local ok, value = pcall(self.GetAttribute, self, "unit")
                    if ok then
                        unit = value
                    end
                end

                if unit and type(AZS_InspectUnit) == "function" then
                    AZS_InspectUnit(unit)
                end
            end)

            button.AZS_Raid5InspectHooked = true
        end
    end
end

--==================================================
-- Raid25：团队框架
-- 仅扫描 Raid25 按钮，不触碰 Raid5 按钮。
--==================================================

local function HookRaid25Buttons()
    if type(AZS_InspectUnit) ~= "function" then
        return
    end

    for i = 1, 40 do
        local button = _G["AzerothSurvivorsRaid25UnitButton" .. i]

        if button and button.HookScript and not button.AZS_Raid25InspectHooked then
            button:HookScript("OnClick", function(self, mouseButton)
                if mouseButton ~= "RightButton" then
                    return
                end

                local unit = self.unit
                if (not unit or unit == "") and self.GetAttribute then
                    local ok, value = pcall(self.GetAttribute, self, "unit")
                    if ok then
                        unit = value
                    end
                end

                if unit and type(AZS_InspectUnit) == "function" then
                    AZS_InspectUnit(unit)
                end
            end)

            button.AZS_Raid25InspectHooked = true
        end
    end
end

-- 定时分别扫描，兼容框架稍后创建及团队人数变化。
local watcher = CreateFrame("Frame")
local elapsed = 0

watcher:SetScript("OnUpdate", function(self, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.5 then
        elapsed = 0
        HookRaid5Buttons()
        HookRaid25Buttons()
    end
end)

HookRaid5Buttons()
HookRaid25Buttons()
