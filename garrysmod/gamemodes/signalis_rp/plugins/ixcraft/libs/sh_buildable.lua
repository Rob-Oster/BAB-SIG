local PLUGIN = PLUGIN

ix.buildable = ix.buildable or {}

ix.buildable.CLASS = "ix_buildable"
ix.buildable.DECONSTRUCT_RANGE = (ix.frameworkEdits and ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE) or 256

--- Resolve recipe table for a buildable entity / recipe id.
function ix.buildable.GetRecipe(recipeID)
	if (!recipeID or recipeID == "") then
		return nil
	end

	local craft = PLUGIN.craft

	if (!craft or !craft.recipes) then
		return nil
	end

	return craft.recipes[recipeID]
end

--- All tools required to deconstruct. Empty table = no tool required.
function ix.buildable.GetDeconstructTools(recipe)
	if (!istable(recipe) or !istable(recipe.build)) then
		return {"clawhammer"}
	end

	local build = recipe.build

	if (build.deconstructTool == false or build.deconstructTools == false) then
		return {}
	end

	if (istable(build.deconstructTools)) then
		local out = {}

		for _, id in ipairs(build.deconstructTools) do
			if (isstring(id) and id != "") then
				out[#out + 1] = id
			end
		end

		return out
	end

	if (isstring(build.deconstructTool) and build.deconstructTool != "") then
		return {build.deconstructTool}
	end

	-- Explicit empty craft tools with no deconstruct override => no tool
	if (istable(recipe.tools) and #recipe.tools == 0) then
		return {}
	end

	if (istable(recipe.tools) and isstring(recipe.tools[1]) and recipe.tools[1] != "") then
		return {recipe.tools[1]}
	end

	return {"clawhammer"}
end

--- Skill levels required to mark / contribute to deconstruction (optional).
--- Uses build.deconstructSkillRequirements, else falls back to nothing (construction
--- hit points still gate hands work via GetConstructionHitPoints).
function ix.buildable.GetDeconstructSkillRequirements(recipe)
	if (!istable(recipe) or !istable(recipe.build)) then
		return {}
	end

	if (istable(recipe.build.deconstructSkillRequirements)) then
		return recipe.build.deconstructSkillRequirements
	end

	return {}
end

--- @return boolean ok, string|nil failMessage
function ix.buildable.PlayerMeetsSkillRequirements(client, requirements)
	if (!istable(requirements) or !next(requirements)) then
		return true
	end

	if (!IsValid(client)) then
		return false, "Invalid player."
	end

	local character = client:GetCharacter()

	if (!character) then
		return false, "You need a character."
	end

	for skillID, needLevel in pairs(requirements) do
		needLevel = math.max(math.floor(tonumber(needLevel) or 0), 0)

		if (needLevel <= 0) then
			continue
		end

		local haveLevel = 0

		if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetSubskillDisplayTotal) then
			haveLevel = math.floor(tonumber(ix.haven.rpg.GetSubskillDisplayTotal(character, skillID)) or 0)
		elseif (character.GetSubskill) then
			haveLevel = math.max(0, math.floor(tonumber(character:GetSubskill(skillID, 0)) or 0))
		end

		if (haveLevel < needLevel) then
			local skillName = skillID
			local def = ix.haven and ix.haven.rpg and ix.haven.rpg.subskills and ix.haven.rpg.subskills.list[skillID]

			if (istable(def) and def.name) then
				skillName = def.name
			end

			return false, string.format("You need %s level %s (you have %s).", skillName, needLevel, haveLevel)
		end
	end

	return true
end

--- First required deconstruct tool, or false when none are required.
function ix.buildable.GetDeconstructTool(recipe)
	local tools = ix.buildable.GetDeconstructTools(recipe)

	if (#tools == 0) then
		return false
	end

	return tools[1]
end

function ix.buildable.DescribeDeconstructTools(recipe)
	local tools = ix.buildable.GetDeconstructTools(recipe)

	if (#tools == 0) then
		return nil
	end

	local names = {}

	for _, id in ipairs(tools) do
		local itemTable = ix.item.Get(id)
		names[#names + 1] = itemTable and itemTable.name or id
	end

	return table.concat(names, " and ")
end

--- Items consumed to perform deconstruction (optional; tool is separate and not consumed).
function ix.buildable.GetDeconstructRequirements(recipe)
	if (!istable(recipe) or !istable(recipe.build)) then
		return {}
	end

	if (istable(recipe.build.deconstructRequirements)) then
		return recipe.build.deconstructRequirements
	end

	return {}
end

--- Items returned after a successful deconstruction.
--- If recipe.build.deconstructReturns is nil, returns a copy of recipe.requirements ("everything").
function ix.buildable.GetDeconstructReturns(recipe)
	if (!istable(recipe)) then
		return {}
	end

	if (istable(recipe.build) and recipe.build.deconstructReturns != nil) then
		if (istable(recipe.build.deconstructReturns)) then
			return table.Copy(recipe.build.deconstructReturns)
		end

		return {}
	end

	return table.Copy(recipe.requirements or {})
end

--- Effort points to fully deconstruct (2× build effort by default; override with build.deconstructPoints).
function ix.buildable.GetRequiredDeconstructPoints(recipe)
	if (istable(recipe) and istable(recipe.build) and recipe.build.deconstructPoints != nil) then
		return math.max(1, math.floor(tonumber(recipe.build.deconstructPoints) or 1))
	end

	if (istable(recipe) and recipe.deconstructPoints != nil) then
		return math.max(1, math.floor(tonumber(recipe.deconstructPoints) or 1))
	end

	local buildPoints = 100

	if (ix.buildmode and ix.buildmode.GetRequiredConstructionPoints) then
		buildPoints = ix.buildmode.GetRequiredConstructionPoints(recipe)
	end

	return math.max(1, math.floor(buildPoints * 2))
end

function ix.buildable.GetDeconstructTime(recipe)
	local buildTime = tonumber(recipe and recipe.craftingTime) or 0

	return math.max(buildTime * 2, 0)
end

function ix.buildable.PlayerHasTool(client, toolID)
	-- Explicit false = no tool required
	if (toolID == false) then
		return true
	end

	if (!IsValid(client) or !toolID or toolID == "") then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	if (PLUGIN.craft and PLUGIN.craft.GetItemRequirementCount) then
		return PLUGIN.craft.GetItemRequirementCount(inventory, toolID) > 0
	end

	local item = inventory:HasItem(toolID)

	return item != nil and item != false
end

--- toolList: false, nil/empty table = no tools required; otherwise all listed IDs required.
function ix.buildable.PlayerHasTools(client, toolList)
	if (toolList == false) then
		return true
	end

	if (!istable(toolList) or #toolList == 0) then
		return true
	end

	for _, toolID in ipairs(toolList) do
		if (!ix.buildable.PlayerHasTool(client, toolID)) then
			return false
		end
	end

	return true
end

function ix.buildable.PlayerHasRequirements(client, requirements)
	if (!istable(requirements) or !next(requirements)) then
		return true
	end

	if (!IsValid(client)) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory or !PLUGIN.craft or !PLUGIN.craft.GetItemRequirementCount) then
		return false
	end

	for uniqueID, need in pairs(requirements) do
		need = tonumber(need) or 0

		if (need > 0 and PLUGIN.craft.GetItemRequirementCount(inventory, uniqueID) < need) then
			return false
		end
	end

	return true
end

--- Trace for an ix_buildable under the player's aim within deconstruct range.
function ix.buildable.GetAimedBuildable(client, range)
	if (!IsValid(client)) then
		return nil
	end

	range = tonumber(range) or ix.buildable.DECONSTRUCT_RANGE or 256

	local data = {}
	data.start = client:GetShootPos()
	data.endpos = data.start + client:GetAimVector() * range
	data.filter = client

	local ent = util.TraceLine(data).Entity

	if (IsValid(ent) and ent:GetClass() == ix.buildable.CLASS) then
		if (ent:GetPos():DistToSqr(client:GetPos()) <= range * range) then
			return ent
		end
	end

	return nil
end

--- True when hands are aimed at a buildable in deconstruct mode (blocks punch so dismantle uses LMB).
function ix.buildable.ShouldBlockPunchForDeconstruct(client)
	if (!IsValid(client)) then
		return false
	end

	local weapon = client:GetActiveWeapon()

	if (!IsValid(weapon) or weapon:GetClass() != "ix_hands") then
		return false
	end

	if (weapon.IsHoldingObject and weapon:IsHoldingObject()) then
		return false
	end

	local ent = ix.buildable.GetAimedBuildable(client)

	return IsValid(ent) and ent.GetDeconstructing and ent:GetDeconstructing()
end

-- Block fist punches while aiming at a buildable in deconstruct mode (no SWEP patch; autorefresh-safe).
hook.Add("CanPlayerThrowPunch", "ixBuildableDeconstructBlockPunch", function(client)
	if (ix.buildable.ShouldBlockPunchForDeconstruct(client)) then
		return false
	end
end)

-- Block hands grab so RMB can rebuild instead of picking up the structure.
hook.Add("CanPlayerHoldObject", "ixBuildableDeconstructBlockHold", function(client, entity)
	if (!IsValid(entity) or entity:GetClass() != ix.buildable.CLASS) then
		return
	end

	if (entity.GetDeconstructing and entity:GetDeconstructing()) then
		return false
	end
end)
