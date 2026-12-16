local rpg = ix.haven.rpg

--- Old spell uniqueIDs → current filenames (hotbars / feat grants).
rpg.SPELL_ID_ALIASES = {
	bind_shell = "hold",
	choir_burst = "dinblast",
	command_pulse = "perplex",
	corridor_veil = "illusory_fog",
	drift_step = "quick_step",
	empyrean_veil = "magnanimous_veil",
	fear_tone = "death_knell",
	flesh_mend = "adaptive_mend",
	gestalt_echo = "false_visage",
	harmonic_ward = "stringshield",
	hollow_hymn = "anathemic_detonation",
	influence_dread = "dread",
	machine_whisper = "chipspeaker",
	memory_glint = "glean",
	mind_blank_ward = "counteractive_ward",
	protektor_command = "authority",
	puppet_twitch = "puppeteer",
	red_eye = "tear",
	restore_frame = "weave_inorganic",
	restore_pulse = "soothing_pulse_flesh",
	["restore_pulse - Copy"] = "soothing_pulse_machine",
	rewrite_impulse = "impulse",
	signal_spike = "keening",
	song_storm = "mindstorm",
	static_hum = "miasmic_sound",
	static_lash = "shocking_lash",
	void_lull = "sickening_lullaby",
	ward_flicker = "shielding_thought",
}

rpg.SPELL_BRANCHES = {
	song = true,
	influence = true,
	flesh = true,
	machine = true,
	empyrean = true,
}

--- @realm shared
function rpg.NormalizeSpellId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.SPELL_ID_ALIASES[id] or id
end

--- @realm shared
function rpg.GetSpellDef(id)
	id = rpg.NormalizeSpellId(id)

	return id and rpg.spells.list[id] or nil
end

--- @realm shared
function rpg.GetCharacterSubclass(character)
	if (!character) then
		return nil
	end

	local id = character:GetData(rpg.DATA_SUBCLASS, "")

	return rpg.NormalizeSubclassId and rpg.NormalizeSubclassId(id) or id
end

--- Whether caster subclass satisfies a spell's requiresSubclass tag.
--- Empyrean-only: empyrean.
--- Machine / Influence / Flesh: that branch or Empyrean.
--- Song: Song, any of the three specialties, or Empyrean.
-- @realm shared
function rpg.CharacterMeetsSpellSubclass(character, required)
	if (!isstring(required) or required == "") then
		return true
	end

	required = string.lower(required)
	local sub = rpg.GetCharacterSubclass(character)

	if (!isstring(sub) or sub == "") then
		return false
	end

	sub = string.lower(sub)

	if (required == "empyrean") then
		return sub == "empyrean"
	end

	if (required == "song") then
		return sub == "song" or sub == "influence" or sub == "flesh" or sub == "machine" or sub == "empyrean"
	end

	if (required == "influence" or required == "flesh" or required == "machine") then
		return sub == required or sub == "empyrean"
	end

	return sub == required
end

--- @realm shared
function rpg.CharacterCanAccessSpell(character, spell)
	if (!istable(spell)) then
		return false
	end

	return rpg.CharacterMeetsSpellSubclass(character, spell.requiresSubclass)
end

--- Organic ancestry (Gestalt / named Organic).
-- @realm shared
function rpg.IsOrganicAncestry(character)
	if (!character) then
		return false
	end

	local id = character:GetData(rpg.DATA_ANCESTRY, "")

	if (id == "gestalt") then
		return true
	end

	local def = rpg.GetAncestryDef and rpg.GetAncestryDef(character)

	return istable(def) and (def.organic == true or def.name == "Organic")
end

--- Inorganic ancestry (Replika / Servant).
-- @realm shared
function rpg.IsInorganicAncestry(character)
	if (!character) then
		return false
	end

	local id = character:GetData(rpg.DATA_ANCESTRY, "")

	if (id == "replika" or id == "servant") then
		return true
	end

	local def = rpg.GetAncestryDef and rpg.GetAncestryDef(character)

	return istable(def) and (def.inorganic == true or def.name == "Inorganic" or def.name == "Replika" or def.name == "Servant")
end

--- Cantrip scale rank: Song subclass uses SF2e-style level rank; everyone else uses bioresonance tier (flat, min 1).
-- @realm shared
function rpg.GetCantripScaleRank(character)
	if (!character) then
		return 1
	end

	local sub = rpg.GetCharacterSubclass(character)

	if (sub == "song") then
		local level = rpg.GetLevel and rpg.GetLevel(character) or 1

		return math.max(1, math.min(10, math.floor((level + 1) / 2)))
	end

	local tier = rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(character) or 0

	return math.max(1, math.floor(tonumber(tier) or 0))
end

local function parseDice(expr)
	expr = tostring(expr or "")
	local count, sides = string.match(expr, "^(%d+)d(%d+)$")

	count = tonumber(count)
	sides = tonumber(sides)

	if (!count or !sides) then
		return nil, nil
	end

	return count, sides
end

--- Scaled cantrip damage expression (e.g. "3d4" from base "1d4" at scale 3).
-- @realm shared
function rpg.GetScaledCantripDamage(character, spell)
	if (!istable(spell)) then
		return nil
	end

	local count, sides = parseDice(spell.damage)

	if (!count or !sides) then
		return spell.damage
	end

	local scale = rpg.GetCantripScaleRank(character)
	local dice = math.max(1, count + (scale - 1))

	return string.format("%dd%d", dice, sides)
end

--- @realm shared
function rpg.IsCantripSpell(spell)
	if (!istable(spell)) then
		return false
	end

	if (spell.cantrip) then
		return true
	end

	if ((tonumber(spell.rank) or 0) <= 0) then
		return true
	end

	for _, trait in ipairs(spell.traits or {}) do
		if (trait == "cantrip") then
			return true
		end
	end

	return false
end

--- Player-facing description with live cantrip power / scale note.
-- @realm shared
function rpg.GetSpellDescription(character, spell)
	if (!istable(spell)) then
		return ""
	end

	local desc = tostring(spell.description or "")

	if (!rpg.IsCantripSpell(spell) or !spell.damage or !character) then
		return desc
	end

	local scaled = rpg.GetScaledCantripDamage(character, spell) or spell.damage
	local scale = rpg.GetCantripScaleRank(character)
	local sub = rpg.GetCharacterSubclass(character)
	local source

	if (sub == "song") then
		source = string.format("Song specialisation (level %d → rank %d)", rpg.GetLevel(character) or 1, scale)
	else
		source = string.format("bioresonance tier %d", rpg.GetCharacterBioresonanceTier(character) or 0)
	end

	return string.format("%s\nCurrent power: %s %s (%s).",
		desc, scaled, spell.damageType or "damage", source)
end

--- Adaptive Mend: double healing for Empyrean T6+, or matching Flesh/Organic / Machine/Inorganic (Empyrean counts as Flesh/Machine).
-- @realm shared
function rpg.GetAdaptiveMendHealMultiplier(casterChar, targetChar)
	local sub = rpg.GetCharacterSubclass(casterChar)

	if (sub == "empyrean") then
		local tier = rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(casterChar) or 0

		if (tier >= 6) then
			return 2
		end
	end

	if ((sub == "flesh" or sub == "empyrean") and rpg.IsOrganicAncestry(targetChar)) then
		return 2
	end

	if ((sub == "machine" or sub == "empyrean") and rpg.IsInorganicAncestry(targetChar)) then
		return 2
	end

	return 1
end
