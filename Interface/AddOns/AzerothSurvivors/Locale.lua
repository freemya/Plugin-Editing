-- The interface's own text in the language GetLocale() answers (the azsLanguage CVar: enUS, deDE,
-- frFR, esES, ptBR, ruRU, itIT, plPL, trTR, jaJP, zhCN or koKR). AZS_L["English text"] is the translation, or the English text itself when there is none,
-- so a string not yet translated still reads. A format string is a key like any other:
-- string.format(AZS_L["%d kills"], n). One file that runs twice, in the hero menu
-- (assets/ui/survivors/SurvivorsLocale.lua) and in the world (AzerothSurvivors/Locale.lua, a copy);
-- each language's table is a file of its own after it (SurvivorsLocale_deDE.lua, Locale_deDE.lua,
-- SurvivorsLocale_frFR.lua, ...).

-- The languages the interface offers, in the order a picker lists them, each named in itself.
AZS_LANGUAGES = {
	{ key = "enUS", name = "English" },
	{ key = "deDE", name = "Deutsch" },
	{ key = "frFR", name = "Français" },
	{ key = "esES", name = "Español" },
	{ key = "ptBR", name = "Português" },
	{ key = "ruRU", name = "Русский" },
	{ key = "itIT", name = "Italiano" },
	{ key = "plPL", name = "Polski" },
	{ key = "trTR", name = "Türkçe" },
	-- Friz Quadrata has none of their letters: each name is drawn in its language's face.
	{ key = "jaJP", name = "日本語", file = "Fonts\\KOSUGI.TTF" },
	{ key = "zhCN", name = "简体中文", file = "Fonts\\ZCOOLKUAILE.TTF" },
	{ key = "koKR", name = "한국어", file = "Fonts\\NANUMGOTHIC.TTF" },
}

local offered = {}
for _, lang in ipairs(AZS_LANGUAGES) do
	offered[lang.key] = true
end

AZS_LOCALE = GetLocale and GetLocale() or "enUS"
if not offered[AZS_LOCALE] then
	AZS_LOCALE = "enUS"
end

local strings = {}
AZS_L = setmetatable({}, {
	__index = function(_, key)
		return strings[key] or key
	end,
})


-- The ability names the server sends for this language (AZSNAMES, `id=name;...`), shown in place
-- of the client's own enUS Spell.dbc names. Display only: code that matches names against the
-- client's (buffs, the tooltip's title) keeps GetSpellInfo.
AZS_SPELL_NAMES = {}

function AZS_ReadSpellNames(msg)
	for id, name in string.gmatch(msg or "", "(%d+)=([^;]+)") do
		AZS_SPELL_NAMES[tonumber(id)] = name
	end
end

-- A spell's name to show: the server's in this language, else the client's.
function AZS_SpellName(id)
	id = tonumber(id)
	if not id then
		return nil
	end
	return AZS_SPELL_NAMES[id] or (GetSpellInfo and GetSpellInfo(id))
end

-- A language file's table, kept only when it is the running language.
function AZS_LocaleStrings(locale, t)
	if locale ~= AZS_LOCALE then
		return
	end
	for k, v in pairs(t) do
		strings[k] = v
	end
end

-- The client's own texts (Blizzard's Game Menu, Video, Sound and Interface windows): the English
-- text as the client draws it -> this language's, from the Locale_<lang>_Stock.lua files. Apart
-- from AZS_L because they are not the interface's own words: StockText.lua puts them over the
-- client's GlobalStrings and over the labels its windows were built with, which are English
-- whatever the language.
local stock = {}
function AZS_StockStrings(locale, t)
	if locale ~= AZS_LOCALE then
		return
	end
	for k, v in pairs(t) do
		stock[k] = v
	end
end

-- The language's text for one of the client's own English ones, nil when it has none.
function AZS_StockText(english)
	return stock[english]
end

-- A fresh load of the interface (the hero menu's AZS_ReloadGlue, the world's ReloadUI), as every
-- text is set and measured at load.
local function reloadInterface()
	if AZS_ReloadGlue then
		AZS_ReloadGlue()
	elseif ReloadUI then
		ReloadUI()
	end
end

-- Switch the interface language: the CVar, then the server's texts, then a fresh load.
function AZS_SetLanguage(locale)
	if not offered[locale] then
		locale = "enUS"
	end
	if locale == AZS_LOCALE then
		return
	end
	SetCVar("azsLanguage", locale)
	reloadInterface()
end

-- The interface fonts a picker lists, in its order, the `azsFont` CVar's values. The client draws
-- every Friz Quadrata text in the face a key names (`PICKABLE_FONTS` in ui_text/engine/faces.rs
-- has each one but "auto" and "friz", and a test keeps the two lists the same); "auto" is Friz,
-- except where Friz lacks the language's letters (Russian: Prototype; Japanese, Chinese, Korean:
-- their own faces), and "friz" keeps Friz whatever the language. `name` is the font's own name ("auto" has none and reads as AZS_L["Auto"]) and `file`
-- the face a picker draws that name in (none for "auto", which has no face of its own). A picker
-- cannot show Friz itself while another face stands in for it: that row draws in the stand-in.
AZS_FONTS = {
	{ key = "auto" },
	{ key = "friz", name = "Friz Quadrata", file = "Fonts\\FRIZQT__.TTF" },
	{ key = "arialn", name = "Arial Narrow", file = "Fonts\\ARIALN.TTF" },
	{ key = "morpheus", name = "Morpheus", file = "Fonts\\MORPHEUS.TTF" },
	{ key = "skurri", name = "Skurri", file = "Fonts\\SKURRI.TTF" },
	{ key = "prototype", name = "Prototype", file = "Fonts\\PROTOTYPE.TTF" },
	{ key = "kosugi", name = "Kosugi", file = "Fonts\\KOSUGI.TTF" },
	{ key = "zcool", name = "ZCOOL KuaiLe", file = "Fonts\\ZCOOLKUAILE.TTF" },
	{ key = "nanum", name = "Nanum Gothic", file = "Fonts\\NANUMGOTHIC.TTF" },
}

local fontOffered = {}
for _, font in ipairs(AZS_FONTS) do
	fontOffered[font.key] = true
end

AZS_FONT = GetCVar and GetCVar("azsFont") or "auto"
if not fontOffered[AZS_FONT] then
	AZS_FONT = "auto"
end

-- A font's name as a picker shows it.
function AZS_FontName(key)
	for _, font in ipairs(AZS_FONTS) do
		if font.key == key then
			return font.name or AZS_L["Auto"]
		end
	end
	return key
end

-- Switch the interface font: the CVar, which the client follows at once, then a fresh load.
function AZS_SetFont(key)
	if not fontOffered[key] then
		key = "auto"
	end
	if key == AZS_FONT then
		return
	end
	SetCVar("azsFont", key)
	reloadInterface()
end

-- Tell the server which language its texts (spells, cards) speak: the hero menu through its
-- command channel, the world as an addon line.
function AZS_SendLanguage()
	if AZS_ServerCommand then
		AZS_ServerCommand("lang " .. AZS_LOCALE)
	elseif SendAddonMessage then
		SendAddonMessage("AZSCMD", "lang " .. AZS_LOCALE, "PARTY")
	end
end

-- In the world the server hears the language as the hero comes in, before the run's first card.
if not AZS_ServerCommand and CreateFrame then
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", function()
		AZS_SendLanguage()
	end)
end
