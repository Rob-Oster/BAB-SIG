local PLUGIN = PLUGIN

--- Optional `extras`: overrides (see `ix.langtables.MergeLangDef`), legacy string = `formatUnrecognized`,
--- or `"@preset"` / `ix.langtables.presets.preset` for a named bundle from `libs/sh_langtables.lua`.
--- Nil / missing keys use `ix.langtables.ForLangName(langName)`.
local function RegisterLanguage(name, uniqueID, category, icon, langName, extras)
    local LANGUAGE = ix.languages:New()
    LANGUAGE.name = name
    LANGUAGE.uniqueID = uniqueID
    LANGUAGE.category = category

    local merged = ix.langtables.MergeLangDef(langName, extras)
    for k, v in pairs(merged) do
        LANGUAGE[k] = v
    end

    if (icon != nil) then
        LANGUAGE.chatIcon = icon
    end

    LANGUAGE:Register()
end

--- Bulk helper rows: `{ LANGUAGE.name, uniqueID, category, nameInFormatString [, extras ] }`.
--- Use preset `helpDisplayName` / `helpListName` for Languages → Help titles; `LANGUAGE.name` is the usual in-game short label.
--- `extras`: `nil` = defaults only; plain string = `formatUnrecognized`; `"@presetName"` = `ix.langtables.presets[presetName]`;
--- table = inline overrides (copied); `ix.langtables.presets.foo` = same as `@foo` but readable as one identifier.
local function RegisterMany(rows)
    for _, row in ipairs(rows) do
        local extras = row[5]
        if (isstring(extras)) then
            extras = (extras != "") and extras or nil
        elseif (!istable(extras)) then
            extras = nil
        end
        RegisterLanguage(row[1], row[2], row[3], nil, row[4], extras)
    end
end

--- `Minor Languages` is not in `HELP_CATEGORY_ORDER` so the help tab lists it after ranked categories.
local MINOR_OLD_HUMAN_NAMES = {
	"Welsh", "Bulgarian", "Arabic", "Hindi", "Bengali", "Italian", "Portuguese", "Spanish", "Farsi", "Malay",
	"Swahili", "French", "Turkish", "Zulu", "Ukrainian", "Polish", "Serbian", "Scots Gaelic", "Irish", "Yiddish",
	"Czech", "Latin", "Latvian", "Dutch", "Estonian", "Lithuanian", "Norwegian", "Swedish", "Danish", "Icelandic",
	"Afrikaans", "Hokkien", "Wu", "Hakka", "Xiang", "Gan", "Indonesian", "Thai", "Vietnamese", "Tagalog",
	"Urdu", "Hebrew", "Greek", "Yoruba", "Amharic", "Pashto", "Punjabi", "Burmese", "Khmer", "Lao",
	"Tibetan", "Uyghur", "Mongolian", "Kazakh", "Romanian", "Finnish", "Hungarian", "Armenian", "Croatian", "Slovak",
	"Catalan", "Ainu", "Pawnee", "Sumerian", "Akkadian", "Sanskrit", "Avestan", "Gothic", "Hittite", "Faroese",
	"Navajo", "Breton", "Mazatec", "Choctaw", "Lakota", "Cree", "Igbo", "Shona", "Maori", "Olelo", "English",

	"Deutsch", "Nihongo", "Hanguko", "Euskara", "Suomi", "Magyar", "Polska", "Shqip", "Kartuli", "Azərbaycan",
	"Hayeren", "Oromoo", "Somali", "Hausa", "Amharinya", "Tigrinya", "Wolof", "Bamanankan", "Malagasy", "Luganda",
	"Kalaallisut", "Inuktitut", "Quechua", "Aymara", "Guarani", "Nahuatl", "Kiche", "Maya", "Tseltal", "Mixtec",
	"Cherokee", "Hopi", "Zuni", "Anishinaabemowin", "Innu", "Mi'kmaq", "Gwich'in", "Haida", "Tlingit", "Salish",
	"Bislama", "Tok Pisin", "Fijian", "Samoan", "Tongan", "Chamorro", "Marshallese", "Palauan", "Tahitian", "RapaNui",
	"Javanese", "Sundanese", "Madurese", "Balinese", "Minangkabau", "Buginese", "Makassarese", "Acehnese", "Tetum", "Iban",
	"Sinhala", "Tamil", "Telugu", "Kannada", "Malayalam", "Marathi", "Gujarati", "Oriya", "Assamese", "Maithili",
	"Santali", "Sindhi", "Nepali", "Dzongkha", "Bhojpuri", "Marwari", "Konkani", "Tulu", "Dogri", "Kashmiri",
	"Cebuano", "Ilocano", "Hiligaynon", "Waray", "Kapampangan", "Pangasinan", "Bikol", "Chavacano", "Maguindanao", "Tausug",
	"Belarusian", "Macedonian", "Bosnian", "Montenegrin", "Slovenian", "Luxembourgish", "Frisian", "Saterlandic", "Ladin", "Romansh",
	"Galician", "Asturian", "Aragonese", "Occitan", "Corsican", "Sardinian", "Sicilian", "Neapolitan", "Venetian", "Lombard",
	"Ancient Egyptian", "Coptic", "Phoenician", "Etruscan", "Elamite", "Lycian", "Lydian", "Pali", "Chamicuro", "Mapudungun", "Old Norse",
}

local function registerMinorOldHumanLanguages()
	local cat = "Minor Languages"
	for _, display in ipairs(MINOR_OLD_HUMAN_NAMES) do
		local slug = string.lower(display):gsub("%s+", "_")
		RegisterLanguage(display, "language_" .. slug, cat, nil, display, "@old_human")
	end
end

--- Must run after Helix's `InitializedConfig` → default chat (`w`, `y`, `ooc`, …) registers `ix.command` entries.
--- `InitializedPlugins` runs before `ix.config.Load()`, so registering here overwrote core commands (e.g. `w`+`hisper` → `whisper`).
hook.Add("InitializedChatClasses", "ixLanguagesRegisterDefinitions", function()
    -- -------------------------------------------------------------------------
    -- Common Languages
    -- -------------------------------------------------------------------------
    RegisterMany({
        {"Eusan", "language_sig_eusan", "Common Languages", "Eusan", "@sig_eusan"},
        {"Signal Code", "language_sig_morse", "Common Languages", "Signal Code", "@sig_morse"},
        {"ESL", "language_sig_esl", "Common Languages", "ESL", "@sig_esl"},
        {"Putonghua", "language_sig_putonghua", "Common Languages", "Putonghua", "@sig_putonghua"},
    })

    -- -------------------------------------------------------------------------
    -- Uncommon Languages
    -- -------------------------------------------------------------------------
    RegisterMany({
        {"KBSL", "language_sig_ebl", "Uncommon Languages", "KBSL", "@sig_ebl"},
        {"Kityak", "language_sig_kitezhyak", "Uncommon Languages", "Kityak", "@sig_kitezhyak"},
        {"Kaimal", "language_sig_japanese", "Uncommon Languages", "Kaimal", "@sig_kaimal"},
    })

    -- -------------------------------------------------------------------------
    -- Rare Languages
    -- -------------------------------------------------------------------------
    RegisterMany({
        {"Binary", "language_sig_binary", "Rare Languages", "Binary", "@sig_binary"},
        {"Urimal", "language_sig_korean", "Rare Languages", "Urimal", "@sig_urimal"},
        {"Jyutjyu", "language_sig_jyutjyu", "Rare Languages", "Jyutjyu", "@sig_jyutjyu"},
    })

    -- -------------------------------------------------------------------------
    -- Esoteric Languages
    -- -------------------------------------------------------------------------
    RegisterMany({
        {"God-Song", "language_sig_corruption", "Esoteric Languages", "God-Song", "@sig_corruption"},
    })

    -- -------------------------------------------------------------------------
    -- Minor Languages (hidden until known; help category sorts last)
    -- -------------------------------------------------------------------------
    registerMinorOldHumanLanguages()
end)
