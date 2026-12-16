--- Default chat / fluency fields for `RegisterLanguage` / `RegisterMany`.
--- Anything you omit (nil) in overrides is filled from `ForLangName(langName)`.
--- Set `ix.langtables.DEFAULT_FLUENCY_BANDS` / `DEFAULT_FLUENCY_LABEL_UNKNOWN` schema-wide if you want shared fluency UI labels.
---
--- **Help tab only (Languages → Help):**
---   `helpDisplayName` — extended headline on the bold row when set; otherwise the true name is the headline.
---   `helpListName` / `LANGUAGE.name` — short “true” name; muted second line when it differs from `helpDisplayName`.
---   `helpDescription` — lore under that; blank → `LANGUAGE.name` for fallback text only.
---   `helpFluencyLabelUnknown` or `helpStatusUnknown` — red-tier label when you have no fluency row; overrides `fluencyLabelUnknown` for that UI only.
---   `fluencyLabelUnknown` — also used by `ix.languages.GetFluencyLabel(def, nil)` (language menu + help when no help-specific override).
---
--- **Presets (one-line `RegisterMany`)** — define bundles in `ix.langtables.presets`, then pass `"@key"` as row[5],
--- or pass `ix.langtables.presets.key` (same table; copied on merge so presets stay read-only).
---
--- **Random lines:** For `formatUnrecognized`, `formatUnknown`, `formatWhisperingUnknown`, etc., you may use a
--- Lua list `{ "line A with %s", "line B with %s", ... }`. Each time a player sees that situation, one line is
--- picked at random. (Helix's chat `format` field still uses the first line for metadata; the in-game line uses the pool.)

ix.langtables = ix.langtables or {}

--- Named bundles: `{ fluencyBands = {...}, formatUnrecognizedWhisper = "..." OR { ... }, ... }` merged on top of `ForLangName`.
ix.langtables.presets = ix.langtables.presets or {
	sig_eusan = {
		helpDisplayName = "Eusan Standard",
		helpDescription = "This is the everyday standard taught across Standard ships and stations. Even the Empire still teaches a version of it.",
		formatUnrecognized = {"%s speaks in clipped words you cannot place."},
		formatUnrecognizedWhisper = {"%s whispers softly, but you catch nothing."},
		formatUnrecognizedYell = {"%s yells in sharp sounds you don't understand."},
		formatUnrecognizedScream = {"%s screams in sounds you do not understand."},
	},
	sig_morse = {
		helpDisplayName = "Eusan Signal Code",
		helpDescription = "Used by the military and civilians as an older and far more practical alternative to binary communication. Can communicate visually with things like lights or gestures, or with sounds via clicks or beeps. Offiziers are required to have basic fluency.",
		formatUnrecognized = {"%s taps in a pattern you cannot decode."},
		formatUnrecognizedWhisper = {"%s clicks quietly in beats you do not follow."},
		formatUnrecognizedYell = {"%s pounds out loud bursts you cannot fathom."},
		formatUnrecognizedScream = {"%s slams frantic signals you do not understand."},
	},
	sig_esl = {
		isSignLanguage = true,
		helpDisplayName = "Eusan Sign Language",
		helpDescription = "It is the common sign language used across the Nation and Empire alike. It is especially useful on loud ships and work environments or communicating with those who are hearing impaired. It's relatively easy to learn and commonly taught, too.",
		formatUnrecognized = {"%s signs quickly, but you cannot follow."},
		formatUnrecognizedWhisper = {"%s makes small signs you cannot read."},
		formatUnrecognizedYell = {"%s throws wide signs you do not recognize."},
		formatUnrecognizedScream = {"%s signs frantically, but it means nothing to you."},
	},
	sig_ebl = {
		isSignLanguage = true,
		helpDisplayName = "Kommando Battle-Sign",
		helpDescription = "A specialized military vernacular sign language designed to be more readable and robust than regular sign languages. It is more complex and time consuming to learn, so it is rarely taught to individuals who only stay their minimum conscription length or have no need for it. It is mandatory to achieve at least basic fluency for all NCOs and COs within the Nation.",
		formatUnrecognized = {"%s uses sharp hand signals you cannot read."},
		formatUnrecognizedWhisper = {"%s gives low hand signs you do not follow."},
		formatUnrecognizedYell = {"%s snaps harsh signals that mean nothing to you."},
		formatUnrecognizedScream = {"%s cuts the air with frantic signs you cannot decode."},
	},
	sig_kitezhyak = {
		helpDisplayName = "Kitezhyak",
		helpDescription = "Every town, camp, and settlement on Kitezh seems to pronounce words differently. It's a semi-homogenous local language, but you have to be careful who you learn it from. You'll be talking like you're from there in no time.",
		formatUnrecognized = {"%s speaks in clipped sounds you cannot place."},
		formatUnrecognizedWhisper = {"%s whispers in fragments you cannot follow."},
		formatUnrecognizedYell = {"%s yells in jagged phrases you do not understand."},
		formatUnrecognizedScream = {"%s screams in rough bursts you cannot parse."},
	},
	sig_binary = {
		helpDescription = "Machines and specialists mimic speech as digits, taps, or tones.",
		formatUnrecognized = {"%s recites numbers you cannot decode."},
		formatUnrecognizedWhisper = {"%s whispers in short number bursts you cannot follow."},
		formatUnrecognizedYell = {"%s yells in hard pulses you do not understand."},
		formatUnrecognizedScream = {"%s screams in harsh bursts that sound like code."},
	},
	sig_putonghua = {
		helpDisplayName = "Eusan Technical Standard",
		helpDescription = "Many locales keep it beside Standard for military orders, technical documents, and note-taking because the writing system is far more compact than the more analytical Eusan Standard. It is very difficult to learn, but basic fluency is a typical requirement of Offiziers. In many territories it even supercedes Standard, even if AEON isn't fond of it. Non-speakers often call it \"draft\" or \"Ara Ventspeak\".",
		formatUnrecognized = {"%s speaks in tones you do not recognize."},
		formatUnrecognizedWhisper = {"%s whispers in soft tones you cannot follow."},
		formatUnrecognizedYell = {"%s yells in sharp tones you cannot parse."},
		formatUnrecognizedScream = {"%s screams in rising tones you do not understand."},
	},
	sig_kaimal = {
		helpDisplayName = "Vinetan",
		helpDescription = "Often spoken by the locals on Vineta as a common tongue, though other territories use it for this as well. Kaimal is said to mean \"sea-tongue\" in reference to Vineta.",
		formatUnrecognized = {"%s speaks quickly, but you cannot follow."},
		formatUnrecognizedWhisper = {"%s whispers in clipped sounds you cannot parse."},
		formatUnrecognizedYell = {"%s yells in forceful words you do not understand."},
		formatUnrecognizedScream = {"%s screams in rapid syllables you cannot decode."},
	},
	sig_urimal = {
		helpDisplayName = "High Vinetan",
		helpDescription = "A name that originally meant \"Our Language\" and originally acted as a language of status on Vineta. It is sometimes still used as a language of status, but it has been all but replaced by Eusan High Standard.",
		formatUnrecognized = {"%s speaks in smooth phrases you cannot follow."},
		formatUnrecognizedWhisper = {"%s whispers in tight syllables you cannot parse."},
		formatUnrecognizedYell = {"%s yells in sharp bursts you do not understand."},
		formatUnrecognizedScream = {"%s screams in rapid tones you cannot decode."},
	},
	sig_jyutjyu = {
		helpDisplayName = "Eusan High Standard",
		helpDescription = "Commonly spoken by AEON, the Kommissariat, and those of status. It is extremely difficult to learn, moreso than Eusan Technical Standard, and it is a requirement for senior Offiziers to learn at least basic fluency under normal circumstances. Sometimes called Buyani, but don't let a Kommissar hear you call it that.",
		formatUnrecognized = {"%s speaks in lively tones you cannot place."},
		formatUnrecognizedWhisper = {"%s whispers quick fragments you do not follow."},
		formatUnrecognizedYell = {"%s yells in bright bursts you cannot parse."},
		formatUnrecognizedScream = {"%s screams in harsh tones you do not understand."},
	},
	sig_corruption = {
		isHidden = true,
		helpDisplayName = "Song of the Gods",
		helpDescription = "The language of the "
			.. utf8.char(0x63, 0x35e, 0x35f, 0x33f, 0x333, 0x6f, 0x35e, 0x35f, 0x33f, 0x333, 0x73, 0x35e, 0x35f, 0x33f, 0x333, 0x6d, 0x35e, 0x35f, 0x33f, 0x333, 0x6f, 0x35e, 0x35f, 0x33f, 0x333, 0x73, 0x35e, 0x35f, 0x33f, 0x333)
			.. ". The word of "
			.. utf8.char(0x332, 0x62, 0x332, 0x332, 0x65, 0x332, 0x332, 0x69, 0x332, 0x332, 0x6e, 0x332, 0x332, 0x67, 0x332)
			.. ".",
		helpFluencyLabelUnknown = "Unknowable",
		formatUnrecognized = {"%s speaks in distorted esoteric sounds that send shivers up your spine."},
		formatUnrecognizedWhisper = {"%s whispers in arcane syllables you cannot fathom."},
		formatUnrecognizedYell = {"%s yells warped words that break apart in your mind to mean nothing."},
		formatUnrecognizedScream = {"%s screams in an impossible way. You do not even understand this scream to contain words."},
	},
	--- Hidden Earth-origin tongues; use category `Minor Languages` (omit from `HELP_CATEGORY_ORDER` so help sorts it last).
	old_human = {
		isHidden = true,
		helpDescription = "An old semi-forgotten language used by people of the past and potentially people today.",
		formatUnrecognized = {"%s speaks in clipped words you cannot place."},
		formatUnrecognizedWhisper = {"%s whispers softly, but you catch nothing."},
		formatUnrecognizedYell = {"%s yells in sharp sounds you don't understand."},
		formatUnrecognizedScream = {"%s screams in sounds you do not understand."},
	},
	sig_finnish = {
		isHidden = true,
		formatUnrecognized = {"%s speaks in flowing sounds you cannot place."},
		formatUnrecognizedWhisper = {"%s whispers softly, but none of it clicks."},
		formatUnrecognizedYell = {"%s yells in hard words you do not recognize."},
		formatUnrecognizedScream = {"%s screams in long vowels you cannot decode."},
	},
}

--- Help tab: category header order. `LANGUAGE.category` → rank (lower = higher). Categories not listed sort
--- alphabetically after every listed one. Replace the table or call `ix.langtables.SetHelpCategoryOrder`.
--- `hook.Run("ixLanguagesHelpCategorySortRank", categoryKey)` may return a number to override / supply a rank.
ix.langtables.HELP_CATEGORY_ORDER = ix.langtables.HELP_CATEGORY_ORDER or {
	["Common Languages"] = 1,
	["Uncommon Languages"] = 2,
	["Rare Languages"] = 3,
	["Esoteric Languages"] = 4,
	-- Intentionally omit `Minor Languages`: unranked categories sort after these (see `HelpCategorySortRank` in help UI).
}

function ix.langtables.SetHelpCategoryOrder(map)
	if (istable(map)) then
		ix.langtables.HELP_CATEGORY_ORDER = map
	end
end

function ix.langtables.HelpCategorySortRank(categoryKey)
	categoryKey = tostring(categoryKey or "")
	local ord = ix.langtables.HELP_CATEGORY_ORDER
	if (istable(ord)) then
		local v = ord[categoryKey]
		if (isnumber(v)) then return v end
		local low = categoryKey:lower()
		for k, n in pairs(ord) do
			if (isstring(k) and k:lower() == low and isnumber(n)) then
				return n
			end
		end
	end
	local hooked = hook.Run("ixLanguagesHelpCategorySortRank", categoryKey)
	if (isnumber(hooked)) then return hooked end
	return nil
end

--- Optional: shared `{ min, max, label }` list for every language unless overridden per-language.
ix.langtables.DEFAULT_FLUENCY_BANDS = ix.langtables.DEFAULT_FLUENCY_BANDS or nil

--- Optional: label when `GetEffectiveLanguageFluency` is nil (unknown language).
ix.langtables.DEFAULT_FLUENCY_LABEL_UNKNOWN = ix.langtables.DEFAULT_FLUENCY_LABEL_UNKNOWN or nil

--- @param langName string Inserted into default speak/whisper/yell/scream patterns (e.g. "Russian").
--- @return table
function ix.langtables.ForLangName(langName)
	langName = tostring(langName or "an unknown tongue")
	return {
		format = "%s says in " .. langName .. " \"%s\"",
		formatUnknown = "%s says something in " .. langName,
		formatWhispering = "%s whispers in " .. langName .. " \"%s\"",
		formatWhisperingUnknown = "%s whispers something in " .. langName,
		formatYelling = "%s yells in " .. langName .. " \"%s\"",
		formatYellingUnknown = "%s yells something in " .. langName,
		formatScreaming = "%s screams in " .. langName .. " \"%s\"",
		formatScreamingUnknown = "%s screams something in " .. langName,
		-- nil ⇒ `libs/sh_languages.lua` falls through to plugin `UNRECOGNIZED_*` strings.
		formatUnrecognized = nil,
		formatUnrecognizedWhisper = nil,
		formatUnrecognizedYell = nil,
		formatUnrecognizedScream = nil,
		fluencyBands = ix.langtables.DEFAULT_FLUENCY_BANDS,
		fluencyLabelUnknown = ix.langtables.DEFAULT_FLUENCY_LABEL_UNKNOWN,
		chatIcon = nil,
		color = nil,
		phrases = nil,
	}
end

--- Add or replace a named preset (schema plugins can call this before language defs run — e.g. `InitializedChatClasses` if defs use that hook).
function ix.langtables.RegisterPreset(name, def)
	if (!isstring(name) or name:Trim() == "" or !istable(def)) then
		return
	end
	ix.langtables.presets[name:Trim()] = def
end

local function resolvePresetKey(key)
	local preset = ix.langtables.presets[key]
	if (!preset) then
		ErrorNoHalt("[1havenslanguages] unknown ix.langtables preset '" .. tostring(key) .. "' (use ix.langtables.RegisterPreset first).\n")
		return {}
	end
	if (istable(preset)) then
		return table.Copy(preset)
	end
	ErrorNoHalt("[1havenslanguages] ix.langtables.presets['" .. tostring(key) .. "'] must be a table.\n")
	return {}
end

local function normalizeExtras(extras)
	if (extras == nil) then
		return {}
	end
	if (isstring(extras)) then
		extras = extras:Trim()
		if (extras == "") then
			return {}
		end
		if (extras:sub(1, 1) == "@") then
			local key = extras:sub(2):Trim()
			if (key != "") then
				return resolvePresetKey(key)
			end
			return {}
		end
		return {formatUnrecognized = extras}
	end
	if (!istable(extras)) then
		return {}
	end
	return table.Copy(extras)
end

--- Merge defaults for `langName` with optional per-language `extras`. Non-nil override wins.
--- @param langName string
--- @param extras table|string|nil
--- @return table merged Plain key → value for assignment onto a LANGUAGE object.
function ix.langtables.MergeLangDef(langName, extras)
	local base = ix.langtables.ForLangName(langName)
	extras = normalizeExtras(extras)
	local out = {}
	for k, v in pairs(base) do
		out[k] = v
	end
	for k, v in pairs(extras) do
		if (v != nil) then
			out[k] = v
		end
	end
	return out
end
