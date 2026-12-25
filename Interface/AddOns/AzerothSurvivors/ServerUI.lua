-- Interface the server sends for this account alone (`AZSADMINUI` lines: `b`, `l<line>`,
-- `+<rest of a long line>`, `e`), run once per interface load. The client asks for it on entering
-- the world and at each run's start until it came; a server with nothing to send stays silent.

local lines, ran;

local function Ask()
	if not ran then
		SendAddonMessage("AZSCMD", "admin ui", "PARTY");
	end
end

local events = CreateFrame("Frame");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:SetScript("OnEvent", function()
	Ask();
end);

AZS.On("AZSZONE", function()
	Ask();
end);

AZS.On("AZSADMINUI", function(msg)
	if ran then
		return;
	end
	local kind, text = string.sub(msg, 1, 1), string.sub(msg, 2);
	if kind == "b" then
		lines = {};
	elseif not lines then
		return;
	elseif kind == "l" then
		table.insert(lines, text);
	elseif kind == "+" then
		local n = table.getn(lines);
		if n > 0 then
			lines[n] = lines[n] .. text;
		end
	elseif kind == "e" then
		local code = table.concat(lines, "\n");
		lines = nil;
		local fn, err = loadstring(code, "AZSServerUI");
		-- Once either way: a script that does not compile is not asked for again each zone.
		ran = true;
		if not fn then
			DEFAULT_CHAT_FRAME:AddMessage("|cffff4040AZS:|r " .. tostring(err));
			return;
		end
		local ok, failed = pcall(fn);
		if not ok then
			DEFAULT_CHAT_FRAME:AddMessage("|cffff4040AZS:|r " .. tostring(failed));
		end
	end
end);
