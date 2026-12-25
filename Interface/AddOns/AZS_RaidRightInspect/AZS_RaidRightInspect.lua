-- AZS_RaidRightInspect
-- 五人框架优先；只有团队人数大于 5 人时才启用 Raid25 框架。

local function GetRaidCount()
    if type(GetNumRaidMembers) == "function" then
        return GetNumRaidMembers() or 0
    end
    return 0
end

--==================================================
-- 第一优先：五人框架（始终启用）
--==================================================
local function HookRaid5Buttons()
    if type(AZS_InspectUnit) ~= "function" then
        return
    end

    for i = 1, 5 do
        local button = _G["AzerothSurvivorsUnitFrameRaid5" .. i]
        if button then
            if button.RegisterForClicks then
                button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            end

            if button.HookScript and not button.AZS_Raid5InspectHooked then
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
end

--==================================================
-- 第二优先：Raid25 框架（团队人数大于 5 人才生效）
--==================================================
local function HookRaid25Buttons()
    if GetRaidCount() <= 5 then
        return
    end

    if type(AZS_InspectUnit) ~= "function" then
        return
    end

    for i = 1, 40 do
        local button = _G["AzerothSurvivorsRaid25UnitButton" .. i]
        if button then
            if button.RegisterForClicks then
                button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            end

            if button.HookScript and not button.AZS_Raid25InspectHooked then
                button:HookScript("OnClick", function(self, mouseButton)
                    if mouseButton ~= "RightButton" or GetRaidCount() <= 5 then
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
end

-- 定时等待按钮创建；每次都先处理五人，再判断是否需要 Raid25。
local watcher = CreateFrame("Frame")
local elapsed = 0
watcher:SetScript("OnUpdate", function(self, delta)
    elapsed = elapsed + delta
    if elapsed >= 0.5 then
        elapsed = 0
        HookRaid5Buttons()
        if GetRaidCount() > 5 then
            HookRaid25Buttons()
        end
    end
end)

-- 插件载入时先立即尝试五人框架。
HookRaid5Buttons()
if GetRaidCount() > 5 then
    HookRaid25Buttons()
end
