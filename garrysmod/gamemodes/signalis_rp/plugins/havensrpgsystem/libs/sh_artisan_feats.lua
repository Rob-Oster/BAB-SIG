-- Artisan / Artisan of Renown / Artisan of Legend, generated for every craft specialty.
--
-- The specialties come from the existing craft feats (any feat with FEAT.craftSpecialty), so a new
-- specialty gets its three artisan feats automatically. Nothing needs a file per specialty.
--
-- Quality shifts, only for artisan crafts made with the matching specialty:
--   Artisan            +1 on a critical success (stacks with the normal critical bonus)
--   Artisan of Renown  +1 on a regular success (not on a critical success)
--   Artisan of Legend  +1 on a critical success (stacks with Artisan)
-- With Perfectionist, a critical success caps out at Mastercrafted. Legendary and Artifact stay GM-only.

local rpg = ix.haven.rpg

--- Highest quality craft feats can reach without a GM. Legendary and Artifact are GM-granted.
rpg.CRAFT_FEAT_QUALITY_CAP = "Mastercrafted"

--- Tier data. `level` is the minimum character level (raised to the prerequisite's level when that is higher).
rpg.ARTISAN_FEAT_TIERS = {
	{
		tier = 1,
		idSuffix = "artisan",
		nameFormat = "Artisan (%s)",
		level = 3,
		description = "Your %s artisan work is a cut above. When you critically succeed at crafting an artisan item with the %s specialty, its quality improves by one more step, on top of the normal critical success bonus."
	},
	{
		tier = 2,
		idSuffix = "artisan_renown",
		nameFormat = "Artisan of Renown (%s)",
		level = 7,
		description = "Your %s name carries weight. Artisan items you craft with the %s specialty are one quality step higher on a regular success."
	},
	{
		tier = 3,
		idSuffix = "artisan_legend",
		nameFormat = "Artisan of Legend (%s)",
		level = 11,
		description = "Your %s work is the stuff of legend. When you critically succeed at crafting an artisan item with the %s specialty, its quality improves by one more step, stacking with Artisan."
	}
}

--- Feat id for a specialty and tier (1 = Artisan, 2 = Renown, 3 = Legend).
function rpg.GetArtisanFeatId(specialty, tier)
	local data = rpg.ARTISAN_FEAT_TIERS[tier]

	if (!data or !isstring(specialty) or specialty == "") then
		return nil
	end

	return "craft_" .. specialty .. "_" .. data.idSuffix
end

local function titleCase(text)
	text = string.gsub(tostring(text or ""), "_", " ")

	return (string.gsub(text, "(%a)([%w']*)", function(first, rest)
		return string.upper(first) .. rest
	end))
end

--- Every specialty that has at least one craft feat, with the feats we need to base the artisan feats on.
-- @return table specialty -> {name = string, gate = feat table (highest rank up to Advanced), gateRank = number}
local function collectCraftSpecialties()
	local found = {}

	for id, feat in pairs(rpg.feats.list) do
		local specialty = feat.craftSpecialty

		if (feat.artisanTier == nil and isstring(specialty) and specialty != "" and specialty != "choose") then
			local entry = found[specialty]

			if (!entry) then
				entry = {name = nil, gate = nil, gateRank = -1}
				found[specialty] = entry
			end

			local rank = math.floor(tonumber(feat.craftRank) or 0)

			-- Prefer the Basic feat's name ("Blacksmithing (Basic)" -> "Blacksmithing").
			if (!entry.name or rank == 1) then
				local base = string.Trim((string.gsub(tostring(feat.name or ""), "%s*%b()%s*$", "")))

				if (base != "" and base != "Unknown") then
					entry.name = base
				end
			end

			-- Gate on the highest rank up to Advanced.
			if (rank >= 1 and rank <= 2 and rank > entry.gateRank) then
				entry.gate = feat
				entry.gateRank = rank
			end
		end
	end

	return found
end

--- Build the artisan feats for every craft specialty. Call after the feat folder has loaded.
function rpg.RegisterArtisanFeats(pluginId)
	local specialties = collectCraftSpecialties()
	local sorted = {}

	for specialty in pairs(specialties) do
		sorted[#sorted + 1] = specialty
	end

	table.sort(sorted)

	for _, specialty in ipairs(sorted) do
		local entry = specialties[specialty]
		local label = entry.name or titleCase(specialty)
		local previousId = entry.gate and entry.gate.uniqueID or nil
		local previousLevel = entry.gate and entry.gate.level or 1

		for _, data in ipairs(rpg.ARTISAN_FEAT_TIERS) do
			local id = rpg.GetArtisanFeatId(specialty, data.tier)
			local level = math.max(data.level, previousLevel)

			rpg.feats.list[id] = {
				uniqueID = id,
				plugin = pluginId,
				name = string.format(data.nameFormat, label),
				description = string.format(data.description, string.lower(label), string.lower(label)),
				kind = "skill",
				level = level,
				prereqs = previousId and {previousId} or {},
				traits = {"skill", "crafting"},
				artisanSpecialty = specialty,
				artisanTier = data.tier
			}

			previousId = id
			previousLevel = level
		end
	end
end

--- Which artisan tiers the character owns for a specialty: {[1] = bool, [2] = bool, [3] = bool}.
function rpg.GetArtisanFeatTiers(character, specialty)
	local owned = {}

	if (!character or !isstring(specialty) or specialty == "") then
		return owned
	end

	for _, data in ipairs(rpg.ARTISAN_FEAT_TIERS) do
		owned[data.tier] = rpg.HasFeat(character, rpg.GetArtisanFeatId(specialty, data.tier)) == true
	end

	return owned
end

--- Quality steps the artisan feats add for one craft result.
-- degree: 1 fail, 2 success, 3 critical success. Only artisan crafts using a specialty qualify.
function rpg.GetArtisanQualityShift(character, recipe, degree)
	if (!character or !istable(recipe) or !(rpg.IsArtisanCraft and rpg.IsArtisanCraft(recipe))) then
		return 0
	end

	local owned = rpg.GetArtisanFeatTiers(character, recipe.sfCraftSpecialty)
	degree = math.floor(tonumber(degree) or 2)
	local shift = 0

	if (degree >= 3) then
		if (owned[1]) then shift = shift + 1 end
		if (owned[3]) then shift = shift + 1 end
	elseif (degree == 2) then
		if (owned[2]) then shift = shift + 1 end
	end

	return shift
end
