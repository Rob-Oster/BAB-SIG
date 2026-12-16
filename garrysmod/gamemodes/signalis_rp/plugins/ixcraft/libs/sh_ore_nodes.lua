--[[
	Ore node helpers (shared).
	Admin/O-flag build recipes that behave as always-mineable deposits.
]]

ix.ore = ix.ore or {}

ix.flag.Add("O", "Access to spawning ore nodes.")

ix.ore.CATEGORY = "Admin"
ix.ore.MODEL = "models/misc/signalis_misc_mining_stone1/signalis_misc_mining_stone1.mdl"
ix.ore.LASER_WEAPON = "kanade_tfa_signalis_laser"
ix.ore.MINING_SKILL_ID = "mining"
ix.ore.MINING_SKILL_SOFTCAP = 38
ix.ore.MINING_HIT_POINTS_AT_SOFTCAP = 12
-- ~1440s continuous mining at Mining 0: 1 pt / 0.5s cooldown -> 2 pts/s * 1440s = 2880
ix.ore.DEFAULT_MINE_POINTS = 2880
-- Mining laser damage contribution per successful shot (not an instant break).
ix.ore.LASER_HIT_POINTS = 1440
-- Pickaxe / laser work hits use ~65; final breaks use louder levels below.
ix.ore.MINE_HIT_SOUND_LEVEL = 65
ix.ore.BREAK_SOUND_LEVEL = 100
ix.ore.VEIN_BREAK_SOUND_LEVEL = 105
ix.ore.BREAK_SOUNDS = {
	"physics/concrete/concrete_break2.wav",
	"physics/concrete/concrete_break3.wav",
	"physics/concrete/boulder_impact_hard1.wav",
	"physics/concrete/boulder_impact_hard2.wav",
	"physics/concrete/boulder_impact_hard3.wav",
	"physics/concrete/boulder_impact_hard4.wav",
}
-- Mining this high shows ore tooltips on look and lets you start mining without E > Survey.
ix.ore.DETECTION_SKILL = 10
ix.ore.HIDDEN_TITLE = "Ore Deposit"
ix.ore.HIDDEN_DESCRIPTION = "Some sort of mineral deposit. It could be useful, but you can't tell what it is."

-- Stone mesh variant 0-2 for ghost / spawn.
function ix.ore.RollBodyVariant()
	return math.random(0, 2)
end

-- Apply ore visual variant. Prefers a bodygroup with 3+ options; falls back to skins.
function ix.ore.ApplyBodyVariant(ent, variant)
	if (!IsValid(ent)) then
		return
	end

	variant = math.Clamp(math.floor(tonumber(variant) or 0), 0, 2)
	ent.ixOreBodygroup = variant

	if (ent.SetNW2Int) then
		ent:SetNW2Int("ixOreBodygroup", variant)
	end

	local applied = false

	for _, group in ipairs(ent:GetBodyGroups() or {}) do
		local count = tonumber(group.num) or 0
		local id = tonumber(group.id)

		if (id == nil or count < 2) then
			continue
		end

		if (count >= 3) then
			ent:SetBodygroup(id, math.min(variant, count - 1))
			applied = true
		elseif (count == 2) then
			ent:SetBodygroup(id, math.min(variant, 1))
			applied = true
		end
	end

	local skinCount = (ent.SkinCount and ent:SkinCount()) or 0

	if (!applied and skinCount >= 3) then
		ent:SetSkin(variant)
		applied = true
	elseif (applied and skinCount >= 3) then
		-- Some packs drive both; keep skin aligned when available.
		ent:SetSkin(math.min(variant, skinCount - 1))
	end

	if (!applied and ent:GetNumBodyGroups() > 0) then
		ent:SetBodygroup(0, variant)
	end
end

-- Information Skills thresholds (title reveal if any one is met).
ix.ore.INFO_SKILLS = {
	{id = "mining", name = "Mining", level = 15},
	{id = "blacksmithing", name = "Blacksmithing", level = 30},
	{id = "chemistry", name = "Chemistry", level = 25},
}

-- Tool mining tick-speed multipliers (shorter cooldown = faster). 1.0 = baseline.
ix.ore.CLASS_MINE_TICK_SPEED = {
	MNHR = 1.5, -- +50%
	WRNR = 2.5, -- 250% of baseline
}

ix.ore.VEIN_SHOT_BASELINE = 5
ix.ore.VEIN_SHOT_BONUS_PER = 3
ix.ore.NON_MNHR_LASER_SHOT_MULT = 3
ix.ore.VEIN_CATEGORY = "Admin"

ix.ore.VEIN_MODELS = {
	{model = "models/props/cs_militia/boulder01.mdl", shots = 10, label = "Boulder 01"},
	{model = "models/mass_effect_3/props/nature/rockboulder03.mdl", shots = 3, label = "Rock Boulder 03"},
	{model = "models/mass_effect_3/props/nature/rockboulder01.mdl", shots = 2, label = "Rock Boulder 01"},
	{model = "models/props_foliage/rock_coast02c.mdl", shots = 10, label = "Coast Rock 02c"},
	{model = "models/props_wasteland/rockcliff01f.mdl", shots = 7, label = "Rock Cliff 01f"},
	{model = "models/props_wasteland/rockgranite64a.mdl", shots = 5, label = "Granite 64a"},
	{model = "models/props_wasteland/rockgranite64b.mdl", shots = 6, label = "Granite 64b"},
	{model = "models/props/cs_militia/militiarock02.mdl", shots = 4, label = "Militia Rock 02"},
}

ix.ore.DEFS = {
	{id = "recipe_build_ore_boulder", name = "Ore: Boulder", oreItem = "rawstone", weight = 35, description = "A large boulder of mixed-mineral stone. It's probably useful for masonry and concrete at least."},
	{id = "recipe_build_ore_hematite", name = "Ore: Hematite", oreItem = "ironore", weight = 25, description = "A heavy deposit of iron-bearing hematite."},
	{id = "recipe_build_ore_malachite", name = "Ore: Malachite", oreItem = "copperore", weight = 20, description = "A green deposit of malachite."},
	{id = "recipe_build_ore_bauxite", name = "Ore: Bauxite", oreItem = "bauxiteore", weight = 15, description = "A reddish deposit of bauxite."},
	{id = "recipe_build_ore_sphalerite", name = "Ore: Sphalerite", oreItem = "zincore", weight = 12, description = "A deposit of sphalerite."},
	{id = "recipe_build_ore_galena", name = "Ore: Galena", oreItem = "galenaore", weight = 12, description = "A dense deposit of galena."},
	{id = "recipe_build_ore_halite", name = "Ore: Halite", oreItem = "saltore", weight = 10, description = "A crystalline deposit of rock salt."},
	{id = "recipe_build_ore_olivine", name = "Ore: Olivine", oreItem = "magnesiumore", weight = 8, description = "A deposit of olivine."},
	{id = "recipe_build_ore_pentlandite", name = "Ore: Pentlandite", oreItem = "nickelore", weight = 6, description = "A deposit of pentlandite."},
	{id = "recipe_build_ore_rutile", name = "Ore: Rutile", oreItem = "titaniumore", weight = 4, description = "A dark deposit of rutile."},
	{id = "recipe_build_ore_scheelite", name = "Ore: Scheelite", oreItem = "tungstenore", weight = 2, description = "A deposit of scheelite."},
}

function ix.ore.GetOreDefByRecipeID(recipeID)
	if (!isstring(recipeID) or recipeID == "") then
		return nil
	end

	for _, def in ipairs(ix.ore.DEFS or {}) do
		if (def.id == recipeID) then
			return def
		end
	end

	return nil
end

function ix.ore.GetOreShortName(def)
	if (!istable(def)) then
		return "Ore"
	end

	local name = tostring(def.name or "Ore")

	if (string.sub(name, 1, 5) == "Ore: ") then
		return string.sub(name, 6)
	end

	return name
end

function ix.ore.GetVeinLaserPoints(shots)
	shots = math.max(1, math.floor(tonumber(shots) or 1))

	return shots * (ix.ore.LASER_HIT_POINTS or 1440)
end

function ix.ore.IsVeinRecipe(recipe)
	return istable(recipe) and istable(recipe.build) and recipe.build.isVein == true
end

function ix.ore.IsVeinRecipeID(recipeID)
	if (!isstring(recipeID) or recipeID == "") then
		return false
	end

	if (string.sub(recipeID, 1, 18) == "recipe_build_vein_") then
		return true
	end

	local recipe = ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(recipeID)

	return ix.ore.IsVeinRecipe(recipe)
end

function ix.ore.IsVeinEntity(ent)
	if (!IsValid(ent) or ent:GetClass() != "ix_buildable") then
		return false
	end

	if (ent.ixIsVein == true) then
		return true
	end

	if (ent.GetNW2Bool and ent:GetNW2Bool("ixIsVein", false)) then
		return true
	end

	return ix.ore.IsVeinRecipeID(ent.GetRecipeID and ent:GetRecipeID() or "")
end

function ix.ore.IsMineableRecipeID(recipeID)
	return ix.ore.IsOreRecipeID(recipeID) or ix.ore.IsVeinRecipeID(recipeID)
end

function ix.ore.GetOreDefFromVeinDisplayName(displayName)
	if (!isstring(displayName) or string.sub(displayName, 1, 6) != "Vein: ") then
		return nil
	end

	local shortName = string.Trim(string.sub(displayName, 7))

	for _, def in ipairs(ix.ore.DEFS or {}) do
		if (ix.ore.GetOreShortName(def) == shortName) then
			return def
		end
	end
end

function ix.ore.GetVeinDescriptionForOreDef(oreDef)
	if (!istable(oreDef)) then
		return nil
	end

	return string.format("A dense vein of %s. Break with a mining laser.", string.lower(ix.ore.GetOreShortName(oreDef)))
end

function ix.ore.GetEntityTooltipTitle(ent, recipe)
	if (ix.ore.IsVeinEntity(ent)) then
		local oreRecipeID = ix.ore.GetVeinOreRecipeID(recipe, ent)
		local oreDef = oreRecipeID and ix.ore.GetOreDefByRecipeID(oreRecipeID) or nil

		if (!oreDef and ent.GetDisplayName) then
			oreDef = ix.ore.GetOreDefFromVeinDisplayName(ent:GetDisplayName())
		end

		if (oreDef) then
			return string.format("Vein: %s", ix.ore.GetOreShortName(oreDef))
		end
	end

	return (ent.GetDisplayName and ent:GetDisplayName())
		or (recipe and recipe.name)
		or "Ore Deposit"
end

function ix.ore.GetEntityTooltipDescription(ent, recipe)
	if (ix.ore.IsVeinEntity(ent)) then
		local oreRecipeID = ix.ore.GetVeinOreRecipeID(recipe, ent)
		local oreDef = oreRecipeID and ix.ore.GetOreDefByRecipeID(oreRecipeID) or nil

		if (!oreDef and ent.GetDisplayName) then
			oreDef = ix.ore.GetOreDefFromVeinDisplayName(ent:GetDisplayName())
		end

		if (oreDef) then
			return ix.ore.GetVeinDescriptionForOreDef(oreDef)
		end
	end

	if (istable(recipe) and isstring(recipe.description)) then
		return recipe.description
	end

	return ""
end

function ix.ore.GetVeinOreRecipeID(recipe, ent)
	if (IsValid(ent) and ent.GetNW2String) then
		local nw = ent:GetNW2String("ixVeinOreRecipe", "")

		if (isstring(nw) and nw != "") then
			return nw
		end
	end

	if (IsValid(ent) and isstring(ent.ixVeinOreRecipe) and ent.ixVeinOreRecipe != "") then
		return ent.ixVeinOreRecipe
	end

	if (istable(recipe) and istable(recipe.build) and isstring(recipe.build.veinOreRecipe) and recipe.build.veinOreRecipe != "") then
		return recipe.build.veinOreRecipe
	end

	return nil
end

function ix.ore.GetVeinShots(recipe, ent)
	if (IsValid(ent) and ent.ixVeinShots != nil) then
		return math.max(1, math.floor(tonumber(ent.ixVeinShots) or 1))
	end

	if (istable(recipe) and istable(recipe.build) and recipe.build.veinShots != nil) then
		return math.max(1, math.floor(tonumber(recipe.build.veinShots) or 1))
	end

	local required = IsValid(ent) and tonumber(ent:GetDeconstructRequired()) or nil

	if (required and required > 0) then
		return math.max(1, math.Round(required / (ix.ore.LASER_HIT_POINTS or 1440)))
	end

	return ix.ore.VEIN_SHOT_BASELINE or 5
end

function ix.ore.RollWeightedOreRecipe()
	local total = 0

	for _, def in ipairs(ix.ore.DEFS or {}) do
		if (isstring(def.id) and def.id != "" and isstring(def.oreItem) and def.oreItem != "") then
			total = total + math.max(tonumber(def.weight) or 1, 0)
		end
	end

	if (total <= 0) then
		return nil
	end

	local roll = math.Rand(0, total)

	for _, def in ipairs(ix.ore.DEFS or {}) do
		local weight = math.max(tonumber(def.weight) or 1, 0)

		if (weight <= 0 or !isstring(def.id) or def.id == "" or !isstring(def.oreItem) or def.oreItem == "") then
			continue
		end

		roll = roll - weight

		if (roll <= 0) then
			return def.id
		end
	end

	return ix.ore.DEFS[1] and ix.ore.DEFS[1].id or nil
end

function ix.ore.IsOreRecipe(recipe)
	return istable(recipe) and istable(recipe.build) and recipe.build.isOre == true
end

function ix.ore.IsOreRecipeID(recipeID)
	if (!isstring(recipeID) or recipeID == "") then
		return false
	end

	if (string.sub(recipeID, 1, 17) == "recipe_build_ore_") then
		return true
	end

	local recipe = ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(recipeID)

	return ix.ore.IsOreRecipe(recipe)
end

function ix.ore.IsOreEntity(ent)
	if (!IsValid(ent) or ent:GetClass() != "ix_buildable") then
		return false
	end

	if (ent.ixIsOre == true) then
		return true
	end

	if (ent.GetNW2Bool and ent:GetNW2Bool("ixIsOre", false)) then
		return true
	end

	return ix.ore.IsOreRecipeID(ent.GetRecipeID and ent:GetRecipeID() or "")
		or (ix.ore.IsVeinRecipeID and ix.ore.IsVeinRecipeID(ent.GetRecipeID and ent:GetRecipeID() or ""))
end

function ix.ore.GetSubskill(character, skillID)
	if (!character or !skillID) then
		return 0
	end

	if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetSubskillDisplayTotal) then
		return math.max(0, math.floor(tonumber(ix.haven.rpg.GetSubskillDisplayTotal(character, skillID)) or 0))
	end

	if (character.GetSubskill) then
		return math.max(0, math.floor(tonumber(character:GetSubskill(skillID, 0)) or 0))
	end

	return 0
end

function ix.ore.GetMiningSkill(character)
	return ix.ore.GetSubskill(character, ix.ore.MINING_SKILL_ID or "mining")
end

function ix.ore.CanDetectOre(character)
	return ix.ore.GetMiningSkill(character) >= (ix.ore.DETECTION_SKILL or 10)
end

function ix.ore.CanIdentifyOre(character)
	if (!character) then
		return false
	end

	for _, entry in ipairs(ix.ore.INFO_SKILLS or {}) do
		if (ix.ore.GetSubskill(character, entry.id) >= (tonumber(entry.level) or 0)) then
			return true
		end
	end

	return false
end

function ix.ore.IsWearingRahmentypS4(client)
	if (!IsValid(client)) then
		return false
	end

	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	if (character.GetData and character:GetData("isWearingMNHRSuit", false) == true) then
		return true
	end

	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("mnhrsuitrack")

	if (plugin and plugin.IsWearingSuit) then
		return plugin:IsWearingSuit(client) == true
	end

	return false
end

function ix.ore.IsMnhrCharacter(character)
	local classData = ix.buildmode and ix.buildmode.GetCharacterClassData and ix.buildmode.GetCharacterClassData(character)

	if (!istable(classData)) then
		return false
	end

	if (CLASS_REPLIKA_MNHR != nil and classData.index == CLASS_REPLIKA_MNHR) then
		return true
	end

	if (isstring(classData.uniqueID) and string.lower(classData.uniqueID) == "replika_mnhr") then
		return true
	end

	return isstring(classData.shortName) and string.upper(classData.shortName) == "MNHR"
end

-- Points per mining hit. Soft-cap 38 -> 12. Skill 0 still mines at 1 pt.
-- Rahmentyp S4 doubles effective points (not drop chance / tick rate).
function ix.ore.GetMiningHitPoints(character, client)
	local skill = ix.ore.GetMiningSkill(character)
	local softCap = ix.ore.MINING_SKILL_SOFTCAP or 38
	local maxPts = ix.ore.MINING_HIT_POINTS_AT_SOFTCAP or 12
	local points

	if (skill <= 0) then
		points = 1
	elseif (skill >= softCap) then
		points = maxPts
	else
		points = 1 + (skill - 1) * (maxPts - 1) / (softCap - 1)
		points = math.max(1, math.floor(points + 0.5))
	end

	if (IsValid(client) and ix.ore.IsWearingRahmentypS4(client)) then
		points = points * 2
	end

	return points
end

function ix.ore.GetClassMineTickSpeed(character)
	if (!character) then
		return 1
	end

	local speeds = ix.ore.CLASS_MINE_TICK_SPEED or {}

	if (ix.ore.IsMnhrCharacter(character)) then
		return math.max(0.01, tonumber(speeds.MNHR) or 1.5)
	end

	if (ix.buildmode and ix.buildmode.IsWrnrCharacter and ix.buildmode.IsWrnrCharacter(character)) then
		return math.max(0.01, tonumber(speeds.WRNR) or 2.5)
	end

	return 1
end

function ix.ore.GetMineHitCooldown(client)
	local base = (ix.buildmode and ix.buildmode.CONSTRUCTION_HIT_COOLDOWN) or 0.5
	local character = IsValid(client) and client:GetCharacter() or nil

	return base / ix.ore.GetClassMineTickSpeed(character)
end

-- Drop amount from final-hit miner. Mining 0 always gives 1.
-- Levels 1-38: exclusive 2x/3x/4x chances grow by 0.81%/0.54%/0.27% per level.
function ix.ore.GetMiningDropChances(character, options)
	options = options or {}

	local skill = ix.ore.GetMiningSkill(character)

	if (skill <= 0) then
		return {
			[1] = 100,
			[2] = 0,
			[3] = 0,
			[4] = 0,
		}
	end

	skill = math.min(skill, ix.ore.MINING_SKILL_SOFTCAP or 38)

	local p4 = skill * 0.27
	local p3 = skill * 0.54
	local p2 = skill * 0.81

	if (options.applyShotBonus) then
		local shotsRequired = tonumber(options.shotsRequired) or ix.ore.VEIN_SHOT_BASELINE or 5
		local bonus = (shotsRequired - (ix.ore.VEIN_SHOT_BASELINE or 5)) * (ix.ore.VEIN_SHOT_BONUS_PER or 3)

		p2 = p2 + bonus
		p3 = p3 + bonus
		p4 = p4 + bonus
	end

	return {
		[1] = math.max(0, 100 - p4 - p3 - p2),
		[2] = p2,
		[3] = p3,
		[4] = p4,
	}
end

function ix.ore.GetMiningDropChanceForAmount(character, amount, options)
	local chances = ix.ore.GetMiningDropChances(character, options)
	amount = math.Clamp(math.floor(tonumber(amount) or 1), 1, 4)

	return chances[amount] or chances[1] or 100
end

local function rollMiningDropAmount(character, options)
	local chances = ix.ore.GetMiningDropChances(character, options)
	local roll = math.Rand(0, 100)

	if (roll < chances[4]) then
		return 4
	end

	roll = roll - chances[4]

	if (roll < chances[3]) then
		return 3
	end

	roll = roll - chances[3]

	if (roll < chances[2]) then
		return 2
	end

	return 1
end

function ix.ore.RollOreAmount(character)
	return rollMiningDropAmount(character)
end

-- Vein break drops: same mining tiers as ore, plus shot-count bonus for MNHR miners.
function ix.ore.RollVeinOreAmount(character, shotsRequired, applyShotBonus)
	return rollMiningDropAmount(character, {
		shotsRequired = shotsRequired,
		applyShotBonus = applyShotBonus == true,
	})
end

function ix.ore.GetOreItemID(recipe, ent)
	if (ix.ore.IsVeinEntity(ent) or ix.ore.IsVeinRecipe(recipe)) then
		local oreRecipeID = ix.ore.GetVeinOreRecipeID(recipe, ent)
		local oreDef = oreRecipeID and ix.ore.GetOreDefByRecipeID(oreRecipeID) or nil

		if (oreDef and isstring(oreDef.oreItem) and oreDef.oreItem != "") then
			return oreDef.oreItem
		end
	end

	if (IsValid(ent) and isstring(ent.ixOreItem) and ent.ixOreItem != "") then
		return ent.ixOreItem
	end

	if (istable(recipe) and istable(recipe.build) and isstring(recipe.build.oreItem)) then
		return recipe.build.oreItem
	end

	local recipeID = ""

	if (istable(recipe) and isstring(recipe.uniqueID)) then
		recipeID = recipe.uniqueID
	elseif (IsValid(ent) and ent.GetRecipeID) then
		recipeID = ent:GetRecipeID() or ""
	end

	if (recipeID != "") then
		for _, def in ipairs(ix.ore.DEFS or {}) do
			if (def.id == recipeID and isstring(def.oreItem) and def.oreItem != "") then
				return def.oreItem
			end
		end
	end

	return nil
end

function ix.ore.RegisterRecipes()
	local PLUGIN = ix.plugin and ix.plugin.list and ix.plugin.list["ixcraft"]

	if (!PLUGIN or !PLUGIN.craft or !PLUGIN.meta or !PLUGIN.meta.recipe) then
		return
	end

	local defaultModel = ix.ore.MODEL
	local minePoints = ix.ore.DEFAULT_MINE_POINTS or 2880

	local function registerRecipe(def)
		local recipe = setmetatable({
			uniqueID = def.id
		}, PLUGIN.meta.recipe)

		recipe.name = def.name
		recipe.description = def.description or "A mineral deposit."
		recipe.model = def.model or defaultModel
		recipe.category = def.category or ix.ore.CATEGORY or "Admin"
		recipe.isBuild = true
		recipe.flag = "O"
		recipe.requirements = {}
		recipe.tools = {}
		recipe.results = {}
		recipe.craftingTime = def.craftingTime or 1440
		recipe.craftingActionText = def.craftingActionText or "Placing deposit..."
		recipe.build = def.build

		recipe:PreHook("OnCanSee", function(_, client)
			if (IsValid(client) and client:IsAdmin()) then
				return true
			end
		end)

		PLUGIN.craft.recipes[def.id] = recipe
	end

	for _, def in ipairs(ix.ore.DEFS or {}) do
		local model = def.model or defaultModel

		registerRecipe({
			id = def.id,
			name = def.name,
			description = def.description,
			model = model,
			category = ix.ore.CATEGORY or "Admin",
			craftingActionText = "Placing ore deposit...",
			build = {
				model = model,
				class = "ix_buildable",
				isOre = true,
				instantPlace = true,
				oreItem = def.oreItem,
				deconstructTool = "pickaxe",
				deconstructReturns = {},
				deconstructPoints = tonumber(def.deconstructPoints) or minePoints,
				constructionPoints = 1,
			},
		})
	end

	for modelIdx, veinModel in ipairs(ix.ore.VEIN_MODELS or {}) do
		local shots = math.max(1, math.floor(tonumber(veinModel.shots) or 1))
		local veinPoints = ix.ore.GetVeinLaserPoints(shots)
		local modelLabel = tostring(veinModel.label or ("Model " .. modelIdx))

		for _, oreDef in ipairs(ix.ore.DEFS or {}) do
			local suffix = string.gsub(oreDef.id, "recipe_build_ore_", "")
			local shortName = ix.ore.GetOreShortName(oreDef)

			registerRecipe({
				id = string.format("recipe_build_vein_%s_%d", suffix, modelIdx),
				name = string.format("Vein: %s", shortName),
				description = string.format("A dense vein of %s. Break with a mining laser.", string.lower(shortName)),
				model = veinModel.model,
				category = ix.ore.VEIN_CATEGORY or "Admin",
				craftingActionText = "Placing ore vein...",
				build = {
					model = veinModel.model,
					class = "ix_buildable",
					isOre = true,
					isVein = true,
					laserOnly = true,
					instantPlace = true,
					veinOreRecipe = oreDef.id,
					veinShots = shots,
					deconstructTool = false,
					deconstructReturns = {},
					deconstructPoints = veinPoints,
					constructionPoints = 1,
				},
			})
		end

		registerRecipe({
			id = string.format("recipe_build_vein_random_%d", modelIdx),
			name = "Vein: Random Ore",
			description = "A mineral vein. Break with a mining laser.",
			model = veinModel.model,
			category = ix.ore.VEIN_CATEGORY or "Admin",
			craftingActionText = "Placing random ore vein...",
			build = {
				model = veinModel.model,
				class = "ix_buildable",
				isOre = true,
				isVein = true,
				isRandomVein = true,
				laserOnly = true,
				instantPlace = true,
				veinShots = shots,
				deconstructTool = false,
				deconstructReturns = {},
				deconstructPoints = veinPoints,
				constructionPoints = 1,
			},
		})
	end
end
