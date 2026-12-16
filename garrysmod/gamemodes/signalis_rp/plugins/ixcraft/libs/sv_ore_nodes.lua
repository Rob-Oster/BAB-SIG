--[[
	Server ore mining: arm deposits, mining skill hits, laser finish, drops.
]]

if (!SERVER) then
	return
end

ix.ore = ix.ore or {}

local PLUGIN = PLUGIN

if (!ix.ore._miningLogReady and ix.log and ix.log.AddType) then
	ix.log.AddType("oreMining", function(client, entName, miningSkill, amount, rewardName, dropChance)
		local who = "SYS"

		if (IsValid(client)) then
			local char = client:GetCharacter()
			who = (char and char:GetName() or client:Name())
		end

		return string.format("%s broke %s with %d mining skill and got %d %s. Succeeded %.1f%% drop chance.",
			who,
			tostring(entName or "mineable"),
			math.floor(tonumber(miningSkill) or 0),
			math.max(0, math.floor(tonumber(amount) or 0)),
			tostring(rewardName or "loot"),
			tonumber(dropChance) or 100)
	end, FLAG_WARNING)

	ix.ore._miningLogReady = true
end

local function logMiningFinish(client, entName, character, spawnedAmount, rolledAmount, rewardName, dropOptions)
	if (!IsValid(client) or !ix.log or !ix.log.Add) then
		return
	end

	local miningSkill = ix.ore.GetMiningSkill(character)
	local dropChance = ix.ore.GetMiningDropChanceForAmount(character, rolledAmount, dropOptions)

	ix.log.Add(client, "oreMining", entName, miningSkill, spawnedAmount, rewardName, dropChance)
end

local function getItemLogName(uniqueID)
	local itemTable = ix.item and ix.item.list and ix.item.list[uniqueID]

	if (itemTable and itemTable.name) then
		return tostring(itemTable.name)
	end

	return tostring(uniqueID or "item")
end

local function playMineBreakSound(pos, isVein)
	if (!isvector(pos)) then
		return
	end

	local sounds = ix.ore.BREAK_SOUNDS

	if (!istable(sounds) or #sounds == 0) then
		return
	end

	local level = isVein and (ix.ore.VEIN_BREAK_SOUND_LEVEL or 105) or (ix.ore.BREAK_SOUND_LEVEL or 100)
	local pitch = math.random(92, 108)
	local primary = sounds[math.random(1, #sounds)]

	sound.Play(primary, pos, level, pitch, 1)

	timer.Simple(0.06, function()
		local secondary = sounds[math.random(1, #sounds)]

		if (secondary != primary) then
			sound.Play(secondary, pos, level - 4, math.random(88, 102), 0.9)
		end
	end)

	if (isVein) then
		util.ScreenShake(pos, 4, 5, 0.35, 420)
	end
end

local function dropOreOnGround(oreItem, amount, origin)
	if (!isstring(oreItem) or oreItem == "" or amount <= 0 or !isvector(origin)) then
		return false
	end

	if (!ix.item or !ix.item.list or !ix.item.list[oreItem]) then
		ErrorNoHalt("[ixcraft] Ore drop failed; missing item '" .. tostring(oreItem) .. "'\n")
		return false
	end

	local dropped = 0

	for _ = 1, amount do
		local pos = origin + Vector(math.Rand(-16, 16), math.Rand(-16, 16), math.Rand(8, 24))
		local ang = Angle(0, math.random(0, 360), 0)

		local ok = pcall(function()
			ix.item.Spawn(oreItem, pos, function(_, entity)
				if (!IsValid(entity)) then
					return
				end

				local phys = entity:GetPhysicsObject()

				if (IsValid(phys)) then
					phys:Wake()
					phys:SetVelocity(Vector(math.Rand(-40, 40), math.Rand(-40, 40), math.Rand(40, 90)))
				end
			end, ang)
		end)

		if (ok) then
			dropped = dropped + 1
		end
	end

	return dropped > 0
end

local function isOreBuildable(ent, recipe)
	if (!IsValid(ent)) then
		return false
	end

	if (ent.ixIsOre == true) then
		return true
	end

	if (ent.GetNW2Bool and ent:GetNW2Bool("ixIsOre", false)) then
		return true
	end

	if (ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(ent)) then
		return true
	end

	if (ix.ore.IsOreRecipe and ix.ore.IsOreRecipe(recipe)) then
		return true
	end

	if (ix.ore.IsVeinRecipe and ix.ore.IsVeinRecipe(recipe)) then
		return true
	end

	local rid = ent.GetRecipeID and ent:GetRecipeID() or ""

	return (ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(rid))
		or (ix.ore.IsOreRecipeID and ix.ore.IsOreRecipeID(rid))
end

function ix.ore.ApplyVeinMetadata(ent, recipe, options)
	if (!IsValid(ent) or !ix.ore.IsVeinRecipe(recipe)) then
		return
	end

	options = istable(options) and options or {}
	recipe = recipe or (ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(ent:GetRecipeID()))

	ent.ixIsVein = true

	if (ent.SetNW2Bool) then
		ent:SetNW2Bool("ixIsVein", true)
	end

	ent.ixVeinShots = tonumber(recipe.build.veinShots) or ent.ixVeinShots

	if (options.veinOreRecipe or ent.ixVeinOreRecipe) then
		ent.ixVeinOreRecipe = options.veinOreRecipe or ent.ixVeinOreRecipe
	elseif (recipe.build.isRandomVein) then
		ent.ixVeinOreRecipe = ix.ore.RollWeightedOreRecipe()
	elseif (isstring(recipe.build.veinOreRecipe) and recipe.build.veinOreRecipe != "") then
		ent.ixVeinOreRecipe = recipe.build.veinOreRecipe
	end

	local oreDef = ix.ore.GetOreDefByRecipeID(ent.ixVeinOreRecipe)

	if (oreDef) then
		ent.ixOreItem = oreDef.oreItem
		ent:SetDisplayName(string.format("Vein: %s", ix.ore.GetOreShortName(oreDef)))
	end

	if (isstring(ent.ixVeinOreRecipe) and ent.ixVeinOreRecipe != "" and ent.SetNW2String) then
		ent:SetNW2String("ixVeinOreRecipe", ent.ixVeinOreRecipe)
	end
end

function ix.ore.SpawnOreDeposit(oreRecipeID, pos, ang)
	if (!isstring(oreRecipeID) or oreRecipeID == "" or !isvector(pos)) then
		return nil
	end

	local recipe = ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(oreRecipeID)

	if (!istable(recipe) or !ix.ore.IsOreRecipe(recipe)) then
		return nil
	end

	local class = ix.buildmode.GetBuildClass(recipe) or "ix_buildable"
	local model = ix.buildmode.GetBuildModel(recipe)
	local skin = ix.buildmode.GetBuildSkin(recipe)
	local ent = ents.Create(class)

	if (!IsValid(ent)) then
		return nil
	end

	ent:SetPos(pos)
	ent:SetAngles(ang or angle_zero)

	if (model and model != "") then
		ent:SetModel(model)
		ent:SetSkin(skin)
	end

	ent:Spawn()
	ent:Activate()

	if (ent.SetupFromBuildRecipe) then
		ent:SetupFromBuildRecipe(recipe, nil, false)
	end

	ent.ixWantFreeze = false

	local bodygroup = ix.ore.RollBodyVariant and ix.ore.RollBodyVariant() or math.random(0, 2)
	ix.ore.ArmMineable(ent, recipe, bodygroup, {skipSave = true})

	return ent
end

function ix.ore.ArmMineable(ent, recipe, bodygroup, options)
	if (!IsValid(ent)) then
		return
	end

	options = istable(options) and options or {}
	recipe = recipe or (ix.buildable and ix.buildable.GetRecipe and ix.buildable.GetRecipe(ent:GetRecipeID()))

	if (!ix.ore.IsOreRecipe(recipe) and !ix.ore.IsVeinRecipe(recipe) and !(ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(ent:GetRecipeID()))) then
		return
	end

	ent.ixIsOre = true
	ent:SetNW2Bool("ixIsOre", true)
	ent.ixOreItem = (recipe and recipe.build and recipe.build.oreItem)
		or ent.ixOreItem
		or options.oreItem
	ent.ixDeconstructReturns = {}
	ent.ixDeconstructRequirements = {}

	local required = options.required
		or (recipe and ix.buildable.GetRequiredDeconstructPoints(recipe))
		or (ix.ore.DEFAULT_MINE_POINTS or 2880)

	required = math.max(1, math.floor(tonumber(required) or 60))

	local points = options.points
	local progress = options.progress

	if (points == nil) then
		points = 0
	end

	points = math.max(0, tonumber(points) or 0)

	if (progress == nil) then
		progress = required > 0 and math.Clamp(points / required, 0, 1) or 0
	end

	ent:SetDeconstructRequired(required)
	ent:SetDeconstructPoints(points)
	ent:SetDeconstructProgress(math.Clamp(tonumber(progress) or 0, 0, 1))
	-- Only stay in mining mode if already being worked, or explicitly forced (E > Survey).
	local mining = options.mining

	if (mining == nil) then
		mining = points > 0
	end

	ent:SetDeconstructing(mining == true)

	if (recipe) then
		if (!ix.ore.IsVeinRecipe(recipe)) then
			ent:SetDisplayName(tostring(recipe.name or "Ore Deposit"))
		end
	end

	if (ix.ore.IsVeinRecipe(recipe)) then
		ix.ore.ApplyVeinMetadata(ent, recipe, options)
	elseif (recipe and ent:GetDisplayName() == "") then
		ent:SetDisplayName(tostring(recipe.name or "Ore Deposit"))
	end

	local variant = bodygroup

	if (variant == nil) then
		variant = ent.ixOreBodygroup
	end

	if (variant == nil and ent.GetNW2Int) then
		local nw = ent:GetNW2Int("ixOreBodygroup", -1)

		if (nw >= 0) then
			variant = nw
		end
	end

	if (variant != nil and ix.ore.ApplyBodyVariant) then
		ix.ore.ApplyBodyVariant(ent, variant)
	elseif (ent:GetNumBodyGroups() > 0) then
		ent.ixOreBodygroup = ent:GetBodygroup(0)
	end

	if (!ent.ixLoadingFromSave and !options.skipSave and ix.buildable.QueueSave) then
		ix.buildable.QueueSave()
	end
end

--- Re-arm every loaded ore buildable (after recipes exist).
function ix.ore.ReArmAllFromWorld()
	for _, ent in ipairs(ents.FindByClass("ix_buildable")) do
		if (!IsValid(ent) or !(ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(ent:GetRecipeID()))) then
			continue
		end

		local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
		local bg = ent.ixOreBodygroup

		if (bg == nil and ent:GetNumBodyGroups() > 0) then
			bg = ent:GetBodygroup(0)
		end

		local points = ent:GetDeconstructPoints()
		local required = ent:GetDeconstructRequired()

		ix.ore.ArmMineable(ent, recipe, bg, {
			points = points,
			progress = ent:GetDeconstructProgress(),
			-- Idle deposits pick up the current recipe effort; in-progress keep theirs.
			required = ((tonumber(points) or 0) > 0 and (tonumber(required) or 0) > 0) and required or nil,
			mining = ent:GetDeconstructing() == true,
			skipSave = true,
		})
	end
end

function ix.ore.PlaceInstant(client, recipe, pos, ang, freeze, bodygroup)
	if (!istable(recipe) or !(ix.ore.IsOreRecipe(recipe) or ix.ore.IsVeinRecipe(recipe))) then
		return false
	end

	local class = ix.buildmode.GetBuildClass(recipe) or "ix_buildable"
	local model = ix.buildmode.GetBuildModel(recipe)
	local skin = ix.buildmode.GetBuildSkin(recipe)
	local ent = ents.Create(class)

	if (!IsValid(ent)) then
		if (IsValid(client)) then
			client:Notify("Failed to spawn ore deposit.")
		end

		return false
	end

	ent:SetPos(pos)
	ent:SetAngles(ang)

	if (model and model != "") then
		ent:SetModel(model)
		ent:SetSkin(skin)
	end

	ent:Spawn()
	ent:Activate()

	if (ent.SetupFromBuildRecipe) then
		ent:SetupFromBuildRecipe(recipe, client, freeze == true)
	end

	-- SetupFromBuildRecipe / SetModel wipe bodygroups; apply after setup and again next tick.
	local function armWithVariant()
		if (!IsValid(ent)) then
			return
		end

		ix.ore.ArmMineable(ent, recipe, bodygroup, {skipSave = true})
	end

	armWithVariant()
	timer.Simple(0, armWithVariant)
	timer.Simple(0.05, function()
		armWithVariant()

		if (IsValid(ent) and ix.buildable.QueueSave) then
			ix.buildable.QueueSave()
		end
	end)

	if (IsValid(client)) then
		client:Notify(ix.ore.IsVeinRecipe(recipe) and "Ore vein placed." or "Ore deposit placed.")

		if (ix.log and ix.log.Add) then
			ix.log.Add(client, "buildmode", string.format(
				"placed ore '%s' (bg=%d) at %.0f %.0f %.0f",
				tostring(recipe.name or recipe.uniqueID),
				math.Clamp(math.floor(tonumber(bodygroup) or 0), 0, 2),
				pos.x, pos.y, pos.z
			))
		end
	end

	hook.Run("ixBuildCompleted", client, ent, recipe)

	-- Hook runs Setup again; re-arm after that too.
	timer.Simple(0, armWithVariant)

	return true
end

function ix.ore.FinishVeinMining(client, ent, recipe)
	if (!IsValid(ent)) then
		return false
	end

	local recipeID = ent.GetRecipeID and ent:GetRecipeID() or ""
	recipe = recipe or (ix.buildable.GetRecipe and ix.buildable.GetRecipe(recipeID)) or nil
	local oreRecipeID = ix.ore.GetVeinOreRecipeID(recipe, ent)

	if (!oreRecipeID) then
		ErrorNoHalt("[ixcraft] Vein missing ore recipe for '" .. tostring(recipeID) .. "'\n")
		ent.ixBuildableNoPersist = true
		ent:Remove()

		if (IsValid(client)) then
			client:Notify("This vein had no ore type defined.")
		end

		return false
	end

	local character = IsValid(client) and client:GetCharacter() or nil
	local shots = ix.ore.GetVeinShots(recipe, ent)
	local applyShotBonus = character and ix.ore.IsMnhrCharacter(character) or false
	local amount = math.max(1, ix.ore.RollVeinOreAmount(character, shots, applyShotBonus))
	local name = (ent.GetDisplayName and ent:GetDisplayName()) or "vein"
	local pos = ent:GetPos()
	local ang = ent:GetAngles()
	local spawned = 0

	playMineBreakSound(pos, true)

	ent.ixBuildableNoPersist = true
	timer.Remove("ixBuildableDeconProgress_" .. ent:EntIndex())
	ent:Remove()

	for i = 1, amount do
		local offset = Vector(math.Rand(-28, 28), math.Rand(-28, 28), math.Rand(0, 12))
		local yaw = ang.y + math.Rand(-25, 25)

		if (ix.ore.SpawnOreDeposit(oreRecipeID, pos + offset, Angle(0, yaw, 0))) then
			spawned = spawned + 1
		end
	end

	if (IsValid(client)) then
		if (spawned > 0) then
			client:Notify(string.format("The vein broke apart into %d ore deposit%s.", spawned, spawned == 1 and "" or "s"))
		else
			client:Notify("The vein broke apart, but no ore deposits spawned.")
		end

		local oreDef = ix.ore.GetOreDefByRecipeID(oreRecipeID)
		local rewardName = (oreDef and oreDef.name) or oreRecipeID

		logMiningFinish(client, name, character, spawned, amount, rewardName, {
			shotsRequired = shots,
			applyShotBonus = applyShotBonus,
		})
	end

	if (ix.buildable.QueueSave) then
		ix.buildable.QueueSave()
	end

	return spawned > 0
end

function ix.ore.FinishMining(client, ent, recipe)
	if (!IsValid(ent)) then
		return false
	end

	local recipeID = ent.GetRecipeID and ent:GetRecipeID() or ""
	recipe = recipe or (ix.buildable.GetRecipe and ix.buildable.GetRecipe(recipeID)) or nil

	if (ix.ore.IsVeinEntity(ent) or ix.ore.IsVeinRecipe(recipe)) then
		return ix.ore.FinishVeinMining(client, ent, recipe)
	end

	-- Prefer explicit ore flags / recipe id; never hard-fail just because a wrap lost state.
	if (!isOreBuildable(ent, recipe) and !(ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(recipeID))) then
		return false
	end

	local oreItem = ix.ore.GetOreItemID(recipe, ent)

	if (!oreItem) then
		ErrorNoHalt("[ixcraft] Ore node missing oreItem for '" .. tostring(recipeID) .. "'\n")
		ent.ixBuildableNoPersist = true
		ent:Remove()

		if (IsValid(client)) then
			client:Notify("This deposit had no ore defined.")
		end

		return false
	end

	local character = IsValid(client) and client:GetCharacter() or nil
	local amount = math.max(1, ix.ore.RollOreAmount(character))
	local name = (ent.GetDisplayName and ent:GetDisplayName()) or "ore"
	local pos = ent:GetPos()

	playMineBreakSound(pos, false)

	ent.ixBuildableNoPersist = true
	timer.Remove("ixBuildableDeconProgress_" .. ent:EntIndex())
	ent:Remove()

	local dropped = dropOreOnGround(oreItem, amount, pos)

	if (IsValid(client)) then
		if (dropped) then
			client:Notify(string.format("%d ore mined.", amount))
		else
			client:Notify("Mined the deposit, but the ore failed to drop.")
		end

		logMiningFinish(client, name, character, amount, amount, getItemLogName(oreItem))
	end

	if (ix.buildable.QueueSave) then
		ix.buildable.QueueSave()
	end

	return true
end

--- Add mining progress. Starts survey/mining mode if needed. Finishes when full.
function ix.ore.ApplyMiningPoints(client, ent, hitPoints, recipe)
	if (!IsValid(ent) or (tonumber(hitPoints) or 0) <= 0) then
		return false
	end

	local recipeID = ent.GetRecipeID and ent:GetRecipeID() or ""
	recipe = recipe or (ix.buildable.GetRecipe and ix.buildable.GetRecipe(recipeID)) or nil

	if (!isOreBuildable(ent, recipe) and !(ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(recipeID))) then
		return false
	end

	if (!ent:GetDeconstructing()) then
		ent:SetDeconstructing(true)

		if (IsValid(client)) then
			net.Start("ixOreSurveyStarted")
				net.WriteEntity(ent)
			net.Send(client)
		end
	end

	local required = tonumber(ent:GetDeconstructRequired()) or 0

	if (required <= 0) then
		required = (recipe and ix.buildable.GetRequiredDeconstructPoints(recipe))
			or (ix.ore.DEFAULT_MINE_POINTS or 2880)
		ent:SetDeconstructRequired(math.max(1, required))
	end

	local points = (tonumber(ent:GetDeconstructPoints()) or 0) + math.floor(tonumber(hitPoints) or 0)
	ent:SetDeconstructPoints(points)
	ent:SetDeconstructProgress(math.Clamp(points / math.max(required, 1), 0, 1))

	if (points >= required) then
		ent:SetDeconstructProgress(1)
		ix.ore.FinishMining(client, ent, recipe)
		return true
	end

	if (ix.buildable.QueueSave) then
		ix.buildable.QueueSave()
	end

	return true
end

-- Laser first so a wrap error later cannot prevent mining with the laser.
local function isMiningLaser(ent)
	if (!IsValid(ent)) then
		return false
	end

	return ent:GetClass() == (ix.ore.LASER_WEAPON or "kanade_tfa_signalis_laser")
end

util.AddNetworkString("ixOreSurveyStarted")

hook.Add("EntityTakeDamage", "ixOreLaserMine", function(target, dmgInfo)
	if (!IsValid(target)) then
		return
	end

	if (!(ix.ore.IsOreEntity and ix.ore.IsOreEntity(target))
		and !(ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(target))
		and !(ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(target.GetRecipeID and target:GetRecipeID() or ""))) then
		return
	end

	local attacker = dmgInfo:GetAttacker()
	local inflictor = dmgInfo:GetInflictor()

	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return
	end

	local wep = attacker:GetActiveWeapon()

	if (!isMiningLaser(wep) and !isMiningLaser(inflictor)) then
		return
	end

	dmgInfo:SetDamage(0)
	dmgInfo:ScaleDamage(0)

	if ((target.ixOreLaserNext or 0) > CurTime()) then
		return
	end

	target.ixOreLaserNext = CurTime() + 0.35

	local hitPoints = ix.ore.LASER_HIT_POINTS or 1440
	local character = attacker:GetCharacter()

	if (ix.ore.IsVeinEntity(target) and character and !ix.ore.IsMnhrCharacter(character)) then
		hitPoints = hitPoints / (ix.ore.NON_MNHR_LASER_SHOT_MULT or 3)
	end

	ix.ore.ApplyMiningPoints(attacker, target, hitPoints)
end)

-- Re-arm ore nodes after map persistence load; persist ore fields + mining progress.
do
	local function wrapPersistence()
		if (!ix.buildable or ix.buildable._ixOrePersistWrapped) then
			return
		end

		ix.buildable._ixOrePersistWrapped = true

		local oldCollect = ix.buildable.CollectSaveData
		local oldLoad = ix.buildable.LoadSaveData

		if (isfunction(oldCollect)) then
			function ix.buildable.CollectSaveData()
				local rows = oldCollect()

				for _, row in ipairs(rows or {}) do
					if (!istable(row)) then
						continue
					end

					if (ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(row.recipeID)) then
						row.isOre = true

						local bestEnt, bestDist

						for _, ent in ipairs(ents.FindByClass("ix_buildable")) do
							if (!IsValid(ent) or ent:GetRecipeID() != row.recipeID) then
								continue
							end

							local dist = ent:GetPos():DistToSqr(row.pos or vector_origin)

							if (!bestDist or dist < bestDist) then
								bestDist = dist
								bestEnt = ent
							end
						end

						if (IsValid(bestEnt) and (bestDist or math.huge) <= 4) then
							row.oreItem = bestEnt.ixOreItem
							row.veinOreRecipe = bestEnt.ixVeinOreRecipe
							row.veinShots = bestEnt.ixVeinShots
							row.isVein = bestEnt.ixIsVein == true
							row.deconstructPoints = bestEnt:GetDeconstructPoints()
							row.deconstructProgress = bestEnt:GetDeconstructProgress()
							row.deconstructRequired = bestEnt:GetDeconstructRequired()
							row.deconstructing = bestEnt:GetDeconstructing() == true
						end

						if (row.oreItem == nil) then
							local recipe = ix.buildable.GetRecipe(row.recipeID)
							row.oreItem = recipe and recipe.build and recipe.build.oreItem or nil
						end

						if (row.deconstructing == nil) then
							row.deconstructing = (tonumber(row.deconstructPoints) or 0) > 0
						end
					end
				end

				return rows
			end
		end

		if (isfunction(oldLoad)) then
			function ix.buildable.LoadSaveData(rows)
				oldLoad(rows)

				if (!istable(rows)) then
					ix.ore.ReArmAllFromWorld()
					return
				end

				-- Match restored ents to save rows for progress / ore metadata.
				for _, info in ipairs(rows) do
					if (!istable(info) or (!info.isOre and !ix.ore.IsMineableRecipeID(info.recipeID))) then
						continue
					end

					for _, ent in ipairs(ents.FindByClass("ix_buildable")) do
						if (!IsValid(ent) or ent:GetRecipeID() != tostring(info.recipeID or "")) then
							continue
						end

						if (ent:GetPos():DistToSqr(info.pos or vector_origin) > 1) then
							continue
						end

						ent.ixLoadingFromSave = true

						local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
						local bg = 0

						if (istable(info.bodygroups)) then
							bg = tonumber(info.bodygroups["0"] or info.bodygroups[0]) or 0
						elseif (ent:GetNumBodyGroups() > 0) then
							bg = ent:GetBodygroup(0)
						end

						ix.ore.ArmMineable(ent, recipe, bg, {
							oreItem = info.oreItem,
							veinOreRecipe = info.veinOreRecipe,
							points = info.deconstructPoints,
							progress = info.deconstructProgress,
							required = info.deconstructRequired,
							mining = info.deconstructing == true or (tonumber(info.deconstructPoints) or 0) > 0,
							skipSave = true,
						})

						ent.ixLoadingFromSave = false
						break
					end
				end

				ix.ore.ReArmAllFromWorld()
			end
		end
	end

	wrapPersistence()
	hook.Add("InitializedPlugins", "ixOrePersistWrap", wrapPersistence)
end

-- Ensure recipes exist, then re-arm any world ores (covers LoadData-before-recipes).
hook.Add("InitializedPlugins", "ixOreRegisterRecipes", function()
	if (ix.ore.RegisterRecipes) then
		ix.ore.RegisterRecipes()
	end

	timer.Simple(0, function()
		if (ix.ore.ReArmAllFromWorld) then
			ix.ore.ReArmAllFromWorld()
		end
	end)
end)

timer.Simple(0, function()
	if (ix.ore.RegisterRecipes) then
		ix.ore.RegisterRecipes()
	end
end)

hook.Add("ixBuildCompleted", "ixOreArmMineable", function(client, ent, recipe)
	if (!IsValid(ent) or !(ix.ore.IsOreRecipe(recipe) or ix.ore.IsVeinRecipe(recipe))) then
		return
	end

	local bg = ent.ixOreBodygroup

	if (bg == nil and ent.GetNW2Int) then
		local nw = ent:GetNW2Int("ixOreBodygroup", -1)

		if (nw >= 0) then
			bg = nw
		end
	end

	if (bg == nil) then
		bg = ix.ore.RollBodyVariant and ix.ore.RollBodyVariant() or math.random(0, 2)
	end

	ix.ore.ArmMineable(ent, recipe, bg, {skipSave = true})
end)

-- Wrap deconstruct so ore uses Mining skill / FinishMining.
-- Identity is tracked by function reference so we re-capture bases after sv_buildable refresh.
local function wrapOreDeconstruct()
	if (!ix.buildable or !isfunction(ix.buildable.ContributeDeconstruct)) then
		return
	end

	-- Peel any leftover Complete wrap from older ore code (caused recursive FinishMining paths).
	if (isfunction(ix.buildable._ixOreBaseComplete)) then
		ix.buildable.CompleteDeconstruct = ix.buildable._ixOreBaseComplete
		ix.buildable._ixOreBaseComplete = nil
	end

	-- Capture fresh bases only when the live Contribute fn isn't the one we last installed.
	if (ix.buildable.ContributeDeconstruct != ix.buildable._ixOreContributeFn) then
		ix.buildable._ixOreBaseCanContribute = ix.buildable.CanContributeDeconstruct
		ix.buildable._ixOreBaseRegress = ix.buildable.RegressDeconstruct
		ix.buildable._ixOreBaseContribute = ix.buildable.ContributeDeconstruct
		ix.buildable._ixOreBaseCancel = ix.buildable.CancelDeconstructMode
		ix.buildable._ixOreBaseBegin = ix.buildable.BeginDeconstruct
	end

	local oldCan = ix.buildable._ixOreBaseCanContribute
	local oldRegress = ix.buildable._ixOreBaseRegress
	local oldContribute = ix.buildable._ixOreBaseContribute
	local oldCancel = ix.buildable._ixOreBaseCancel
	local oldBegin = ix.buildable._ixOreBaseBegin

	local function isOreTarget(ent, recipe)
		return isOreBuildable(ent, recipe)
			or (ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent))
			or (IsValid(ent) and ix.ore.IsOreRecipeID and ix.ore.IsOreRecipeID(ent:GetRecipeID()))
	end

	local function oreTools(recipe)
		if (istable(recipe) and istable(recipe.build)) then
			local tools = ix.buildable.GetDeconstructTools(recipe)

			if (istable(tools) and #tools > 0) then
				return tools
			end
		end

		return {"pickaxe"}
	end

	local function canContribute(client, ent)
		if (ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(ent)) then
			return false, "Veins can only be broken with a mining laser."
		end

		if (!isOreTarget(ent)) then
			if (isfunction(oldCan)) then
				return oldCan(client, ent)
			end

			return false
		end

		if (!IsValid(client) or !IsValid(ent)) then
			return false
		end

		local range = ix.buildable.DECONSTRUCT_RANGE or 256

		if (ent:GetPos():DistToSqr(client:GetPos()) > range * range) then
			return false
		end

		local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
		local character = client:GetCharacter()

		if (!character) then
			return false
		end

		local deconstructing = ent:GetDeconstructing()
		local canDetect = ix.ore.CanDetectOre and ix.ore.CanDetectOre(character)

		if (!deconstructing and !canDetect) then
			return false, "Press E and select Survey first."
		end

		local hitPoints = ix.ore.GetMiningHitPoints(character, client)

		if (hitPoints <= 0) then
			return false, "You need Mining skill."
		end

		if (!ix.buildable.PlayerHasTools(client, oreTools(recipe))) then
			return false, "You need a pickaxe."
		end

		return true, recipe, hitPoints
	end

	local function contribute(client, ent)
		if (!IsValid(ent) or !isOreTarget(ent)) then
			if (isfunction(oldContribute)) then
				return oldContribute(client, ent)
			end

			return false
		end

		if (!ent:GetDeconstructing()) then
			return false
		end

		local can, recipeOrReason, hitPoints = canContribute(client, ent)

		if (!can) then
			if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
				client:Notify(recipeOrReason)
			end

			return true
		end

		local recipe = recipeOrReason
		local required = tonumber(ent:GetDeconstructRequired()) or 0

		if (required <= 0) then
			required = (recipe and ix.buildable.GetRequiredDeconstructPoints(recipe))
				or (ix.ore.DEFAULT_MINE_POINTS or 2880)
			ent:SetDeconstructRequired(required)
		end

		ent:EmitSound("physics/concrete/concrete_impact_hard" .. math.random(1, 3) .. ".wav", ix.ore.MINE_HIT_SOUND_LEVEL or 65, math.random(95, 105))
		ix.ore.ApplyMiningPoints(client, ent, hitPoints, recipe)

		return true
	end

	ix.buildable.CanContributeDeconstruct = canContribute
	ix.buildable.ContributeDeconstruct = contribute
	ix.buildable._ixOreContributeFn = contribute

	ix.buildable.RegressDeconstruct = function(client, ent)
		if (isOreTarget(ent)) then
			if (IsValid(client)) then
				client:Notify("You can't repair an ore deposit.")
			end

			return true
		end

		if (isfunction(oldRegress)) then
			return oldRegress(client, ent)
		end

		return false
	end

	ix.buildable.CancelDeconstructMode = function(client, ent)
		if (isOreTarget(ent)) then
			if (!ent:GetDeconstructing()) then
				return
			end

			local points = tonumber(ent:GetDeconstructPoints()) or 0

			if (points > 0) then
				if (IsValid(client)) then
					client:Notify("Finish mining or leave the progress alone.")
				end

				return
			end

			ent:SetDeconstructing(false)

			if (IsValid(client)) then
				client:Notify("Stopped surveying this deposit.")
			end

			return
		end

		if (isfunction(oldCancel)) then
			return oldCancel(client, ent)
		end
	end

	function ix.ore.BeginMining(client, ent)
		if (!IsValid(client) or !IsValid(ent) or !isOreTarget(ent)) then
			return
		end

		local range = ix.buildable.DECONSTRUCT_RANGE or 256

		if (ent:GetPos():DistToSqr(client:GetPos()) > range * range) then
			return
		end

		if (ent:GetDeconstructing()) then
			client:Notify("Hold LMB with a pickaxe to mine.")
			return
		end

		local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
		local required = tonumber(ent:GetDeconstructRequired()) or 0

		if (required <= 0 or (tonumber(ent:GetDeconstructPoints()) or 0) <= 0) then
			required = (recipe and ix.buildable.GetRequiredDeconstructPoints(recipe))
				or (ix.ore.DEFAULT_MINE_POINTS or 2880)
			ent:SetDeconstructRequired(math.max(1, required))
		end

		ent:SetDeconstructing(true)
		client:Notify("Survey started. Hold LMB with a pickaxe to mine.")

		net.Start("ixOreSurveyStarted")
			net.WriteEntity(ent)
		net.Send(client)
	end

	ix.buildable.BeginDeconstruct = function(client, ent)
		if (isOreTarget(ent)) then
			ix.ore.BeginMining(client, ent)
			return
		end

		if (isfunction(oldBegin)) then
			return oldBegin(client, ent)
		end
	end
end

wrapOreDeconstruct()
hook.Add("InitializedPlugins", "ixOreDeconstructWrap", wrapOreDeconstruct)
timer.Simple(0, wrapOreDeconstruct)
timer.Simple(1, wrapOreDeconstruct)

-- Mining tick cooldown while aiming at ore.
do
	local oldCd = ix.buildmode and ix.buildmode.GetDeconstructHitCooldown

	if (ix.buildmode) then
		function ix.buildmode.GetDeconstructHitCooldown(client, recipe)
			if (IsValid(client) and ix.buildable and ix.buildable.GetAimedBuildable) then
				local ent = ix.buildable.GetAimedBuildable(client)

				if (ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent)) then
					return ix.ore.GetMineHitCooldown(client)
				end
			end

			if (isfunction(oldCd)) then
				return oldCd(client, recipe)
			end

			return (ix.buildmode.CONSTRUCTION_HIT_COOLDOWN or 0.5)
		end
	end
end

-- Ore mining with detection skill: allow LMB before E > Survey marks the deposit.
hook.Add("PlayerTick", "ixOreMineWork", function(client)
	if (!IsValid(client) or !client:Alive()) then
		return
	end

	if (!client:KeyDown(IN_ATTACK)) then
		return
	end

	local weapon = client:GetActiveWeapon()

	if (!IsValid(weapon) or weapon:GetClass() != "ix_hands") then
		return
	end

	if (weapon.IsHoldingObject and weapon:IsHoldingObject()) then
		return
	end

	if ((client.ixBuildConstructNext or 0) > CurTime()) then
		return
	end

	if (ix.buildmode and ix.buildmode.GetAimedBuildSite) then
		local site = ix.buildmode.GetAimedBuildSite(client)

		if (IsValid(site) and site.IsReadyToFinish and site:IsReadyToFinish()) then
			return
		end
	end

	local ent = ix.buildable.GetAimedBuildable and ix.buildable.GetAimedBuildable(client)

	if (!IsValid(ent)) then
		return
	end

	local isOre = (ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent))
		or (ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(ent))
		or (ix.ore.IsMineableRecipeID and ix.ore.IsMineableRecipeID(ent:GetRecipeID()))

	if (!isOre) then
		return
	end

	-- Already in mining mode: ixBuildableDeconstructWork handles it.
	if (ent:GetDeconstructing()) then
		return
	end

	if (ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(ent)) then
		return
	end

	local character = client:GetCharacter()

	if (!character or !ix.ore.CanDetectOre(character)) then
		return
	end

	local cooldown = (ix.buildmode and ix.buildmode.GetDeconstructHitCooldown)
		and ix.buildmode.GetDeconstructHitCooldown(client)
		or 0.5

	client.ixBuildConstructNext = CurTime() + cooldown
	ent:SetDeconstructing(true)
	ix.buildable.ContributeDeconstruct(client, ent)
end)

hook.Add("CanPlayerHoldObject", "ixOreBlockHold", function(_, entity)
	if (ix.ore.IsOreEntity and ix.ore.IsOreEntity(entity)) then
		return false
	end

	if (ix.ore.IsVeinEntity and ix.ore.IsVeinEntity(entity)) then
		return false
	end
end)
