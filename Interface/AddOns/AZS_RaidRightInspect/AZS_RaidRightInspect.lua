-- AZS 团队框架右键查看装备独立插件

local function HookRaidButtons()

    if type(AZS_InspectUnit) ~= "function" then
        return
    end

    for i = 1, 40 do

        local button =
            _G["AzerothSurvivorsRaid25UnitButton" .. i]

        if button
            and button.HookScript
            and not button.AZS_RaidInspectHooked then

            button:HookScript("OnClick",
                function(self, mouseButton)

                    if mouseButton ~= "RightButton" then
                        return
                    end

                    local unit = self.unit

                    if (not unit or unit == "")
                        and self.GetAttribute then

                        local ok, value =
                            pcall(self.GetAttribute, self, "unit")

                        if ok then
                            unit = value
                        end
                    end

                    if unit and type(AZS_InspectUnit) == "function" then
                        AZS_InspectUnit(unit)
                    end

                end
            )

            button.AZS_RaidInspectHooked = true

        end
    end
end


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