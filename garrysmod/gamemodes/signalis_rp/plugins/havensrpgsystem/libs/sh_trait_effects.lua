-- Feat-driven world effects: crafting yields, carry weight, hunger and thirst.
-- Replaces the pre-SF2e trait bonus system; all values now come from feats.

local rpg = ix.haven.rpg

--- Sums a numeric field across every feat the character owns.
-- @realm shared
function rpg.SumFeatField(character, field)
	if (!character or !isstring(field)) then
		return 0
	end

	local total = 0

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (feat and feat[field]) then
			total = total + (tonumber(feat[field]) or 0)
		end
	end

	return total
end

--- Multiplies a feat field across every feat the character owns.
-- @realm shared
function rpg.MultiplyFeatField(character, field)
	if (!character or !isstring(field)) then
		return 1
	end

	local mult = 1

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]

		if (feat and feat[field]) then
			mult = mult * (tonumber(feat[field]) or 1)
		end
	end

	return mult
end

--- Extra HP granted by feats (flat plus per-level).
-- @realm shared
function rpg.GetMaxHealthBonus(character)
	if (!character) then
		return 0
	end

	local level = rpg.GetLevel(character)

	return rpg.SumFeatField(character, "hitPointsBonus") + rpg.SumFeatField(character, "hitPointsPerLevel") * level
end

--- Bulk limit is 5 + Strength; feats extend it. Helix grid weight is separate.
-- Flat `carryWeightBonus` then multiplicative `carryWeightMult` (Strong Back 1.25, Pack Mule 2).
-- @realm shared
function rpg.ModifyMaxCarryWeight(character, weight)
	weight = tonumber(weight) or 0

	if (!character) then
		return weight
	end

	weight = weight + rpg.SumFeatField(character, "carryWeightBonus")
	weight = weight * rpg.MultiplyFeatField(character, "carryWeightMult")

	return weight
end

local function recipeLooksLikeSmelting(recipe)
	if (!istable(recipe)) then return false end
	if (recipe.sfSmelting == true) then return true end

	local id = tostring(recipe.uniqueID or "")

	if (string.find(id, "smelt_", 1, true)
		or id == "iron_recipe" or id == "brass_recipe" or id == "steel_recipe"
		or string.find(id, "forge_scrapmetal", 1, true)) then
		return true
	end

	return false
end

--- Feat yield bonus (Bulk Fabricator, Reloading Expert, Master Ironworker, etc.).
--- Specialty Basic/Advanced/Master ranks do NOT change yield.
-- @realm shared
function rpg.GetCraftFeatYieldBonus(character, recipe)
	if (!character or !istable(recipe)) then
		return 0
	end

	local bonus = 0
	local specialty = recipe.sfCraftSpecialty
	local isBulk = rpg.IsBulkCommodityCraft and rpg.IsBulkCommodityCraft(recipe)

	for _, featId in ipairs(rpg.GetFeatList(character)) do
		local feat = rpg.feats.list[featId]
		if (!feat) then continue end

		if (isBulk and feat.bulkCommodityYieldBonus) then
			local excluded = false
			local exclude = feat.bulkCommodityYieldExcludeSpecialties

			if (istable(exclude) and isstring(specialty)) then
				for _, spec in ipairs(exclude) do
					if (spec == specialty) then
						excluded = true
						break
					end
				end
			end

			if (!excluded) then
				bonus = bonus + (tonumber(feat.bulkCommodityYieldBonus) or 0)
			end
		end

		if (feat.ammoCraftYieldBonus and specialty == "ammunition_manufacturing") then
			bonus = bonus + (tonumber(feat.ammoCraftYieldBonus) or 0)
		end

		if (feat.smeltingYieldBonus and recipeLooksLikeSmelting(recipe)) then
			bonus = bonus + (tonumber(feat.smeltingYieldBonus) or 0)
		end
	end

	return bonus
end

--- Apply degree-of-success + feat yield. Crit success +20% is applied before feat bonuses.
-- degree: 0 crit fail (caller should not grant), 1 fail, 2 success, 3 crit success
-- @realm shared
function rpg.GetCraftResultAmount(character, recipe, amount, degree)
	amount = math.max(0, math.floor(tonumber(amount) or 0))

	if (amount <= 0) then
		return 0
	end

	degree = math.floor(tonumber(degree) or 2)

	-- Crit success: +20% before feats (commodities / bulk only).
	if (degree >= 3 and !(rpg.IsArtisanCraft and rpg.IsArtisanCraft(recipe))) then
		amount = math.max(1, math.floor(amount * 1.2 + 0.5))
	end

	local featBonus = rpg.GetCraftFeatYieldBonus(character, recipe)

	if (featBonus != 0) then
		amount = math.max(1, math.floor(amount * (1 + featBonus) + 0.5))
	end

	-- Failure: percentage less yield on non-artisan crafts (min 1).
	if (degree == 1 and !(rpg.IsArtisanCraft and rpg.IsArtisanCraft(recipe))) then
		local penalty = 0.25

		if (ix.config and ix.config.Get) then
			penalty = math.Clamp(tonumber(ix.config.Get("craftFailYieldPenalty", 0.25)) or 0.25, 0, 1)
		end

		amount = math.max(1, math.floor(amount * (1 - penalty) + 0.5))
	end

	return amount
end

--- Fraction of normal material cost from feats only (not specialty ranks).
-- @realm shared
function rpg.GetCraftCostMultiplier(character, recipe)
	if (!character or !istable(recipe)) then
		return 1
	end

	local mult = 1

	if (rpg.IsBulkCommodityCraft and rpg.IsBulkCommodityCraft(recipe)) then
		for _, featId in ipairs(rpg.GetFeatList(character)) do
			local feat = rpg.feats.list[featId]

			if (feat and feat.bulkCommodityCostMult) then
				mult = mult * (tonumber(feat.bulkCommodityCostMult) or 1)
			end
		end
	end

	return math.max(0.1, mult)
end

--- Effect keys the movement toggle actions bind to. SF2e replaced the old
--- gait/sprinting subskills with Speed and Constitution.
rpg.MOVEMENT_SUBSKILLS = {
	walk = "speed_walk",
	run = "speed_run"
}

-- Crafting bridge -----------------------------------------------------------------
-- The crafting plugin calls these guarded, so an unimplemented one silently
-- disables the matching feats. Keep every name below in sync with sh_recipe.lua.

--- Material count needed for a recipe after specialty feats reduce it.
-- @realm shared
function rpg.GetCraftRequirementAmount(character, recipe, amount)
	amount = tonumber(amount) or 0

	if (!character or amount <= 0) then
		return amount
	end

	local reduced = amount * rpg.GetCraftCostMultiplier(character, recipe)

	-- Never round a requirement away entirely.
	return math.max(1, math.ceil(reduced - 0.001))
end

--- Thermo / fuel litres needed after specialty feats. Fractional values are kept.
-- @realm shared
function rpg.GetCraftThermoAmount(character, recipe, liters)
	liters = tonumber(liters) or 0

	if (!character or liters <= 0) then
		return liters
	end

	return math.max(0.1, liters * rpg.GetCraftCostMultiplier(character, recipe))
end

--- Craft duration multiplier. Quick Repair, Crafting proficiency, Perfectionist.
-- @realm shared
function rpg.GetCraftTimeMult(character)
	if (!character) then
		return 1
	end

	local mult = 1

	if (rpg.HasFeat(character, "quick_repair")) then
		mult = mult * 0.75
	end

	if (rpg.HasPerfectionist(character)) then
		mult = mult * 2
	end

	-- Crafting proficiency itself shaves time: Expert 10%, Master 20%, Legendary 30%.
	local rank = rpg.GetSkillRank(character, "crafting")

	if (rank >= rpg.RANK_EXPERT) then
		mult = mult * (1 - 0.1 * (rank - rpg.RANK_TRAINED))
	end

	return math.max(0.35, mult)
end

--- Lines shown on the crafting UI describing how this character's feats change a recipe.
-- @realm shared
function rpg.GetCraftTraitAlterationLines(character, recipe)
	local lines = {}

	if (!character) then
		return lines
	end

	if (istable(recipe)) then
		local productType = rpg.GetCraftProductType and rpg.GetCraftProductType(recipe) or "commodity"
		local dc = tonumber(recipe.sfCraftDC) or 0
		local needRank = math.floor(tonumber(recipe.sfCraftRank) or 0)
		local specialty = recipe.sfCraftSpecialty

		if (isstring(specialty) and specialty != "") then
			local have = rpg.GetCraftSpecialtyRank(character, specialty) or 0
			local needLabel = needRank > 0 and (rpg.CRAFT_RANK_NAMES[needRank] or tostring(needRank)) or "none"
			lines[#lines + 1] = string.format("Specialty: %s (need %s, you: %s)",
				specialty, needLabel, rpg.CRAFT_RANK_NAMES[have] or "none")
		end

		if (dc > 0) then
			lines[#lines + 1] = string.format("Craft DC %d (%s)", dc, productType)
		else
			lines[#lines + 1] = "Product: " .. productType
		end

		local costMult = rpg.GetCraftCostMultiplier(character, recipe)
		local yieldBonus = rpg.GetCraftFeatYieldBonus(character, recipe)

		if (costMult < 1) then
			lines[#lines + 1] = string.format("Materials %d%%", math.floor(costMult * 100 + 0.5))
		end

		if (yieldBonus != 0) then
			lines[#lines + 1] = string.format("Yield %+d%%", math.floor(yieldBonus * 100 + 0.5))
		end
	end

	local timeMult = rpg.GetCraftTimeMult(character)

	if (timeMult != 1) then
		lines[#lines + 1] = string.format("Craft time %d%%", math.floor(timeMult * 100 + 0.5))
	end

	if (rpg.HasPerfectionist(character)) then
		lines[#lines + 1] = "Perfectionist: +1 quality, full condition, double craft time"
	end

	if (istable(recipe) and rpg.GetArtisanQualityShift) then
		local onSuccess = rpg.GetArtisanQualityShift(character, recipe, 2)
		local onCrit = rpg.GetArtisanQualityShift(character, recipe, 3)

		if (onSuccess != 0 or onCrit != 0) then
			lines[#lines + 1] = string.format("Artisan feats: %+d quality on success, %+d on critical success (extra)", onSuccess, onCrit)
		end
	end

	return lines
end

--- Apply artisan quality shift for fail (−1) / crit success (+1) / perfectionist (+1) / artisan feats.
--- Artisan feats (libs/sh_artisan_feats.lua) add steps for the recipe's own specialty.
--- Feats can't push a craft past rpg.CRAFT_FEAT_QUALITY_CAP (Legendary and Artifact are GM-only).
-- @realm shared
function rpg.ResolveCraftResultQualityId(character, recipe, degree, baseQualityId)
	if (!(rpg.IsArtisanCraft and rpg.IsArtisanCraft(recipe))) then
		return baseQualityId
	end

	degree = math.floor(tonumber(degree) or 2)
	local qualityId = baseQualityId

	if (degree == 1) then
		qualityId = rpg.ShiftCraftQualityId(qualityId, -1)
	elseif (degree >= 3) then
		qualityId = rpg.ShiftCraftQualityId(qualityId, 1)
	end

	if (rpg.HasPerfectionist(character)) then
		qualityId = rpg.ShiftCraftQualityId(qualityId, 1)
	end

	local featShift = rpg.GetArtisanQualityShift and rpg.GetArtisanQualityShift(character, recipe, degree) or 0

	if (featShift != 0) then
		qualityId = rpg.ShiftCraftQualityId(qualityId, featShift)

		local capIndex = rpg.GetCraftQualityStepIndex(rpg.CRAFT_FEAT_QUALITY_CAP)
		local baseIndex = rpg.GetCraftQualityStepIndex(baseQualityId)

		-- Never lower a result that started above the cap; only stop feats climbing past it.
		if (rpg.GetCraftQualityStepIndex(qualityId) > math.max(capIndex, baseIndex)) then
			qualityId = rpg.CRAFT_QUALITY_STEPS[math.max(capIndex, baseIndex)]
		end
	end

	return qualityId
end

--- @realm shared
function rpg.HasPerfectionist(character)
	return character != nil and rpg.HasFeat(character, "perfectionist")
end

--- Perfectionist tops up durability-style data on a freshly crafted item.
-- @realm server
function rpg.ApplyPerfectionistItemBonus(item)
	if (!item or !item.SetData) then
		return
	end

	for _, key in ipairs({"condition", "durability", "quality", "integrity"}) do
		if (item:GetData(key) != nil or item[key] != nil) then
			item:SetData(key, 100)
		end
	end
end

--- Hunger and thirst drain multipliers consumed by the hunger/thirst plugin.
-- @realm shared
function rpg.GetHungerDrainRateMult(character)
	return rpg.GetHungerMult(character)
end

--- @realm shared
function rpg.GetThirstDrainRateMult(character)
	return rpg.GetThirstMult(character)
end

hook.Add("HavenRpgAdjustHunger", "ixSf2eFeatHunger", function(character, offset)
	if (!character or !rpg.GetHungerMult) then
		return
	end

	return offset * rpg.GetHungerMult(character)
end)

hook.Add("HavenRpgAdjustThirst", "ixSf2eFeatThirst", function(character, offset)
	if (!character or !rpg.GetThirstMult) then
		return
	end

	return offset * rpg.GetThirstMult(character)
end)
