local rpg = ix.haven.rpg

--- Ordered bioresonance proficiency ids (tier 1 = gedampft … tier 10 = goett).
--- Tier 0 is unlabeled ownership: display as Muffled (not bioresonant). Tier 1 Gedämpft
--- is the first granted rank and is also muffled-flavored; gates treat 0 and 1 as non-speakers.
rpg.BIORESONANCE_TIER_IDS = {
	"gedampft",
	"hoerer",
	"aufmerksam",
	"lautsprecher",
	"saenger",
	"musiker",
	"pianist",
	"influencer",
	"conduktor",
	"goett",
}

--- Short labels for "N, Name." formatting. Tier 0 is always Muffled (not "none").
rpg.BIORESONANCE_TIER_SHORT = {
	[0] = "Muffled",
	[1] = "Muffled",
	[2] = "Listener",
	[3] = "Attentive",
	[4] = "Speaker",
	[5] = "Vocalist",
	[6] = "Musician",
	[7] = "Pianist",
	[8] = "Influencer",
	[9] = "Conduktor",
	[10] = "Gott/Gottin",
}

rpg.BIORESONANCE_MAX_TIER = #rpg.BIORESONANCE_TIER_IDS -- 10

--- @realm shared
function rpg.BioresonanceTierForProficiency(id)
	if (!isstring(id) or id == "") then
		return 0
	end

	for tier, pid in ipairs(rpg.BIORESONANCE_TIER_IDS) do
		if (pid == id) then
			return tier
		end
	end

	return 0
end

--- @realm shared
function rpg.BioresonanceProficiencyForTier(tier)
	tier = math.floor(tonumber(tier) or 0)

	if (tier < 1 or tier > #rpg.BIORESONANCE_TIER_IDS) then
		return nil
	end

	return rpg.BIORESONANCE_TIER_IDS[tier]
end

--- Short name for a tier (0–10). Tier 0 and 1 both read as Muffled.
-- @realm shared
function rpg.BioresonanceTierLabel(tier)
	tier = math.Clamp(math.floor(tonumber(tier) or 0), 0, rpg.BIORESONANCE_MAX_TIER)

	local short = rpg.BIORESONANCE_TIER_SHORT[tier]

	if (isstring(short) and short != "") then
		return short
	end

	local id = rpg.BioresonanceProficiencyForTier(tier)
	local def = id and rpg.proficiencies.list[id]

	if (istable(def) and isstring(def.name) and def.name != "") then
		return def.name
	end

	return id or tostring(tier)
end

--- Formatted tier line, e.g. "0, Muffled." / "10, Gott/Gottin."
-- @realm shared
function rpg.FormatBioresonanceTier(tier)
	tier = math.Clamp(math.floor(tonumber(tier) or 0), 0, rpg.BIORESONANCE_MAX_TIER)

	return string.format("%d, %s.", tier, rpg.BioresonanceTierLabel(tier))
end

local function proficiencySetFromCharacter(character)
	local set = {}
	local raw = character:GetData(rpg.DATA_PROFICIENCIES, {})

	if (!istable(raw)) then
		return set
	end

	if (raw[1]) then
		for _, pid in ipairs(raw) do
			if (isstring(pid) and pid != "") then
				set[pid] = true
			end
		end
	else
		for pid, on in pairs(raw) do
			if (on) then
				local resolved = isstring(on) and on or pid

				if (isstring(resolved) and resolved != "") then
					set[resolved] = true
				end
			end
		end
	end

	return set
end

--- Highest bioresonance tier on the character (0 = Muffled / not bioresonant).
-- @realm shared
function rpg.GetCharacterBioresonanceTier(character)
	if (!character) then
		return 0
	end

	local set = proficiencySetFromCharacter(character)
	local maxTier = 0

	for tier, pid in ipairs(rpg.BIORESONANCE_TIER_IDS) do
		if (set[pid]) then
			maxTier = math.max(maxTier, tier)
		end
	end

	return maxTier
end

--- True if the character owns any bioresonance proficiency (Gedämpft+).
-- @realm shared
function rpg.CharacterHasBioresonance(character)
	return rpg.GetCharacterBioresonanceTier(character) >= 1
end

--- Staff/tooling: set bioresonance to exactly `tier` (0 clears). Grants tiers 1..N.
-- @realm server
function rpg.SetCharacterBioresonanceTier(character, tier)
	if (!SERVER or !character) then
		return false
	end

	tier = math.Clamp(math.floor(tonumber(tier) or 0), 0, #rpg.BIORESONANCE_TIER_IDS)

	local kept = {}

	for _, owned in ipairs(rpg.GetProficiencyList(character)) do
		if (!rpg.IsBioresonanceProficiency(owned)) then
			kept[#kept + 1] = owned
		end
	end

	for i = 1, tier do
		kept[#kept + 1] = rpg.BIORESONANCE_TIER_IDS[i]
	end

	table.sort(kept)
	character:SetData(rpg.DATA_PROFICIENCIES, kept)

	return true
end

--- @realm shared
function rpg.GetPlayerBioresonanceTier(ply)
	if (!IsValid(ply)) then
		return 0
	end

	local character = ply.GetCharacter and ply:GetCharacter()

	return rpg.GetCharacterBioresonanceTier(character)
end

--- @realm shared
function rpg.CharacterMeetsBioresonanceTier(character, minTier)
	minTier = math.floor(tonumber(minTier) or 0)

	return rpg.GetCharacterBioresonanceTier(character) >= minTier
end

--- @realm shared
function rpg.PlayerMeetsBioresonanceTier(ply, minTier)
	if (!IsValid(ply)) then
		return minTier <= 0
	end

	local character = ply.GetCharacter and ply:GetCharacter()

	return rpg.CharacterMeetsBioresonanceTier(character, minTier)
end

--- Power traits from sh_bioresonance_traits.lua (not ordinary YOU-tab Traits).
-- @realm shared
function rpg.IsBioresonanceTrait(defOrId)
	local def = istable(defOrId) and defOrId or nil

	if (!def and (isstring(defOrId) or isnumber(defOrId))) then
		def = rpg.traits and rpg.traits.list and rpg.traits.list[defOrId]
	end

	if (!istable(def)) then
		return false
	end

	if (def.category == "bioresonance") then
		return true
	end

	return isstring(def.powerGroup) and def.powerGroup != ""
end
