-- The run's banners (AZSBANNER): objective cues, raid warnings and boss arrival horns.

-- A boss come blows a horn: the Scourge's long one for the zone's last boss, a short war horn for
-- the others. One horn at a time: the final boss's council comes the same moment.
local HORN_FINAL = "Sound\\Events\\scourge_horn.wav";
local HORN_BOSS = "Sound\\Events\\gruntling_horn_aa.wav";
local HORN_GAP = 3;
local hornAt;
function AZS_BossHorn(name)
	local now = GetTime();
	if hornAt and now - hornAt < HORN_GAP then
		return;
	end
	hornAt = now;
	local final = false;
	for _, boss in ipairs(AZS_SCHEDULE) do
		if boss.name == name and boss.final == "1" then
			final = true;
		end
	end
	pcall(PlaySoundFile, final and HORN_FINAL or HORN_BOSS);
end

local objective = CreateFrame("Frame", nil, UIParent);
objective:SetPoint("TOP", UIParent, "TOP", 0, -108);
objective:Hide();
local backdrop = AZS.CardBackdrop(objective, true);
local instruction = backdrop:CreateFontString(nil, "OVERLAY");
instruction:SetFontObject(_G.AzeriteFont14Outline or GameFontNormal);
instruction:SetPoint("CENTER");
instruction:SetTextColor(1, 0.91, 0.73);
instruction:SetJustifyH("CENTER");

local function ClearObjective()
	objective:Hide();
end

objective:RegisterEvent("PLAYER_ENTERING_WORLD");
objective:SetScript("OnEvent", ClearObjective);
AZS.On("AZSEND", ClearObjective);
AZS.On("AZSPASSAGE", function(msg)
	local state = AZS_Fields(msg).st;
	if state == "retry" or state == "enter" then
		ClearObjective();
	end
end);

AZS.On("AZSBANNER", function(msg)
	local text = string.match(msg, ";text=(.*)$");
	if string.find(msg, ";kind=objective;", 1, true) then
		if text and text ~= "" then
			instruction:SetText(text);
			local width = math.max(1, math.ceil(math.min(instruction:GetStringWidth(), 352)));
			instruction:SetWidth(width);
			objective:SetSize(width + 24, math.ceil(instruction:GetStringHeight()) + 8);
			objective:Show();
		else
			ClearObjective();
		end
		return;
	end
	if AZS_IsHudShown and not AZS_IsHudShown("banners") then return; end
	if string.find(msg, ";kind=boss;", 1, true) then
		AZS_BossHorn(string.match(msg, ";name=([^;]*)"));
	end
	if text and RaidNotice_AddMessage and AZS_Setting("banners") then
		RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"]);
	end
end);
