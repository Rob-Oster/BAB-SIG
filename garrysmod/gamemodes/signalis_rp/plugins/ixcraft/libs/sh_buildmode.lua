local PLUGIN = PLUGIN

ix.buildmode = ix.buildmode or {}

-- Cyan Helix admin logs (inventory gain/loss uses FLAG_WARNING yellow).
-- Must stay within net.WriteUInt(..., 4) range used by ix.log.Send (0–15).
FLAG_BUILD = 6

if (ix.log and ix.log.color) then
	ix.log.color[FLAG_BUILD] = Color(0, 220, 255)
end

ix.buildmode.ROTATION_SNAPS = {0, 5, 10, 15, 30, 45, 90} -- 0 = no snap
ix.buildmode.DEFAULT_SNAP_INDEX = 1 -- no snap
ix.buildmode.DEFAULT_OBJECT_SNAP = true
ix.buildmode.DEFAULT_FREEZE = true
ix.buildmode.PLACE_DISTANCE = 240
ix.buildmode.ENTITY_ACTION_RANGE = 256 -- match framework entity-menu interact range
ix.buildmode.CONSTRUCTION_HIT_COOLDOWN = 0.5
ix.buildmode.CONSTRUCTION_SKILL_ID = "construction"
ix.buildmode.CONSTRUCTION_SKILL_SOFTCAP = 38 -- display total soft-cap → max hit points
ix.buildmode.CONSTRUCTION_HIT_POINTS_AT_SOFTCAP = 12
ix.buildmode.CONSTRUCTION_POINTS_PER_CRAFT_SECOND = 100 -- effort from craftingTime (4× prior 25)
ix.buildmode.CONSTRUCTION_PROGRESS_NOTIFY_INTERVAL = 10
-- Class tick-rate multipliers (shorter cooldown = faster). 1.0 = baseline.
-- "X% faster" → multiplier 1 + X/100 (e.g. 150% faster → 2.5×).
ix.buildmode.CLASS_CONSTRUCT_TICK_SPEED = {
	WRNR = 1.35, -- 35% faster
	LSTR = 1.15, -- 15% faster
}
ix.buildmode.CLASS_DECONSTRUCT_TICK_SPEED = {
	WRNR = 2.5, -- 150% faster
	LSTR = 2.0, -- 100% faster
}
-- Emplacement builds/decons: LSTR 100% faster (2×); WRNR half that bonus (50% → 1.5×).
-- Generic CLASS_* tables do not apply on Emplacement recipes.
ix.buildmode.EMPLACEMENT_LSTR_TICK_SPEED = 2.0
ix.buildmode.EMPLACEMENT_WRNR_TICK_SPEED = 1.5
ix.buildmode.ADMIN_BUILD_TOOL_ID = "admin_build_tool"
ix.buildmode.ROTATION_STEP_FREE = 5 -- degrees when snap is off
ix.buildmode.BLUEPRINT_OVERLAY_SCALE = 1.01
ix.buildmode.AXIS_ARROW_LENGTH = 42

-- Source world axes (Angle(0,0,0) basis). Used for Shift+move nudges.
ix.buildmode.WORLD_FORWARD = Vector(1, 0, 0)
ix.buildmode.WORLD_RIGHT = Vector(0, -1, 0)
ix.buildmode.WORLD_UP = Vector(0, 0, 1)

ix.lang.AddTable("english", {
	buildMode = "Build Mode",
	optBuildmodeAxisArrows = "Show build mode axis arrows",
	optdBuildmodeAxisArrows = "Draw world forward (red), right (green), and up (blue) arrows on the build ghost.",
})

--- After spawning an `ix_container`, create its Helix inventory and persist (same as containers plugin prop convert).
function ix.buildmode.EnsureHelixContainerInventory(ent)
	if (!SERVER or !IsValid(ent) or ent:GetClass() != "ix_container") then
		return
	end

	timer.Simple(0, function()
		if (!IsValid(ent)) then
			return
		end

		local model = tostring(ent:GetModel() or ""):lower()

		if (model == "" or !ix.container or !ix.container.stored or !ix.container.stored[model]) then
			ErrorNoHalt("[ixcraft] Built container has no ix.container definition for model: " .. tostring(model) .. "\n")
			return
		end

		if ((tonumber(ent.GetID and ent:GetID()) or 0) > 0) then
			return
		end

		ix.inventory.New(0, "container:" .. model, function(inventory)
			inventory.vars.isBag = true
			inventory.vars.isContainer = true

			if (IsValid(ent)) then
				ent:SetInventory(inventory)

				local containersPlugin = ix.plugin.Get("containers")

				if (containersPlugin and containersPlugin.SaveContainer) then
					containersPlugin:SaveContainer()
				end
			end
		end)
	end)
end

--- Collision for placed blueprint sites: solid for E-menu traces, nocollide via ShouldCollide hook.
function ix.buildmode.ConfigureBlueprintEntity(ent)
	if (!IsValid(ent)) then
		return
	end

	ent:SetSolid(SOLID_VPHYSICS)
	ent:PhysicsInit(SOLID_VPHYSICS)
	ent:SetMoveType(MOVETYPE_NONE)
	ent:SetCollisionGroup(COLLISION_GROUP_WORLD)
	ent:SetUseType(SIMPLE_USE)
	ent:DrawShadow(false)

	local phys = ent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
		phys:Sleep()
	end
end

--- Wireframe look for a placed blueprint site.
function ix.buildmode.ApplyBlueprintAppearance(ent)
	if (!IsValid(ent)) then
		return
	end

	ent:SetMaterial("models/wireframe")
	ent:SetColor(Color(0, 200, 255, 200))
	ent:SetRenderMode(RENDERMODE_TRANSCOLOR)
end

--- Returns the craft recipe registry for this plugin.
function ix.buildmode.GetCraft()
	return PLUGIN.craft
end

--- Returns a build recipe table by uniqueID.
function ix.buildmode.GetRecipe(uniqueID)
	local craft = ix.buildmode.GetCraft()

	if (!craft or !uniqueID) then
		return nil
	end

	local recipe = craft.recipes[uniqueID]

	if (recipe and recipe.isBuild) then
		return recipe
	end

	return nil
end

--- Model used for ghost / build site / final prop.
function ix.buildmode.GetBuildModel(recipe)
	if (!recipe) then
		return "models/props_junk/wood_crate001a.mdl"
	end

	if (istable(recipe.build) and isstring(recipe.build.model) and recipe.build.model != "") then
		return recipe.build.model
	end

	return recipe.model or "models/props_junk/wood_crate001a.mdl"
end

function ix.buildmode.GetBuildSkin(recipe)
	if (istable(recipe.build) and recipe.build.skin != nil) then
		return tonumber(recipe.build.skin) or 0
	end

	return tonumber(recipe.skin) or 0
end

function ix.buildmode.GetBuildClass(recipe)
	if (istable(recipe.build) and isstring(recipe.build.class) and recipe.build.class != "") then
		return recipe.build.class
	end

	return "prop_physics"
end

--- Snap points defined on a recipe (relative to entity origin).
function ix.buildmode.GetRecipeSnapPoints(recipe)
	if (istable(recipe.build) and istable(recipe.build.snapPoints)) then
		return recipe.build.snapPoints
	end

	return nil
end

function ix.buildmode.IsBuildRecipe(recipe)
	return istable(recipe) and recipe.isBuild == true
end

--- Effort points required to finish a build site (recipe.constructionPoints or build.constructionPoints, else craftingTime*100).
function ix.buildmode.GetRequiredConstructionPoints(recipe)
	if (!istable(recipe)) then
		return 100
	end

	if (istable(recipe.build) and recipe.build.constructionPoints != nil) then
		return math.max(1, math.floor(tonumber(recipe.build.constructionPoints) or 1))
	end

	if (recipe.constructionPoints != nil) then
		return math.max(1, math.floor(tonumber(recipe.constructionPoints) or 1))
	end

	local craftTime = math.max(tonumber(recipe.craftingTime) or 5, 1)
	local perSecond = ix.buildmode.CONSTRUCTION_POINTS_PER_CRAFT_SECOND or 100

	return math.max(perSecond, math.floor(craftTime * perSecond))
end

--- Display-total Construction subskill (allocated + derived stacking).
function ix.buildmode.GetConstructionSkill(character)
	if (!character) then
		return 0
	end

	if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetSubskillDisplayTotal) then
		return math.max(0, math.floor(tonumber(ix.haven.rpg.GetSubskillDisplayTotal(character, ix.buildmode.CONSTRUCTION_SKILL_ID)) or 0))
	end

	if (character.GetSubskill) then
		return math.max(0, math.floor(tonumber(character:GetSubskill(ix.buildmode.CONSTRUCTION_SKILL_ID, 0)) or 0))
	end

	return 0
end

--- Points added per hands hit. Skill ≤0 → 0 (cannot build). Skill 1 → 1. Soft-cap 38 → 12. Linear in between.
function ix.buildmode.GetConstructionHitPoints(character)
	local skill = ix.buildmode.GetConstructionSkill(character)

	if (skill <= 0) then
		return 0
	end

	local softCap = ix.buildmode.CONSTRUCTION_SKILL_SOFTCAP or 38
	local maxPts = ix.buildmode.CONSTRUCTION_HIT_POINTS_AT_SOFTCAP or 12

	if (skill >= softCap) then
		return maxPts
	end

	-- Linear: skill 1 → 1, skill softCap → maxPts
	local points = 1 + (skill - 1) * (maxPts - 1) / (softCap - 1)

	return math.max(1, math.floor(points + 0.5))
end

--- Resolve Helix class table for a character (uniqueID or index).
function ix.buildmode.GetCharacterClassData(character)
	if (!character) then
		return nil
	end

	local storedClass = character.vars and character.vars.class

	if (isstring(storedClass) and storedClass != "" and storedClass != "Unknown") then
		local byUniqueID = ix.class.GetClass and ix.class.GetClass(storedClass)

		if (istable(byUniqueID)) then
			return byUniqueID
		end

		local asIndex = tonumber(storedClass)

		if (asIndex and ix.class.Get) then
			local byIndex = ix.class.Get(asIndex)

			if (istable(byIndex)) then
				return byIndex
			end
		end
	end

	if (isnumber(storedClass) and ix.class.Get) then
		return ix.class.Get(storedClass)
	end

	local resolvedClass = character.GetClass and character:GetClass() or nil

	if (isstring(resolvedClass) and resolvedClass != "" and resolvedClass != "0" and ix.class.GetClass) then
		return ix.class.GetClass(resolvedClass)
	end

	if (isnumber(resolvedClass) and resolvedClass > 0 and ix.class.Get) then
		return ix.class.Get(resolvedClass)
	end

	return nil
end

function ix.buildmode.IsWrnrCharacter(character)
	local classData = ix.buildmode.GetCharacterClassData(character)

	if (!istable(classData)) then
		return false
	end

	if (CLASS_REPLIKA_WRNR != nil and classData.index == CLASS_REPLIKA_WRNR) then
		return true
	end

	if (isstring(classData.uniqueID) and string.lower(classData.uniqueID) == "replika_wrnr") then
		return true
	end

	return isstring(classData.shortName) and string.upper(classData.shortName) == "WRNR"
end

function ix.buildmode.IsLstrCharacter(character)
	local classData = ix.buildmode.GetCharacterClassData(character)

	if (!istable(classData)) then
		return false
	end

	if (CLASS_REPLIKA_LSTR != nil and classData.index == CLASS_REPLIKA_LSTR) then
		return true
	end

	if (isstring(classData.uniqueID) and string.lower(classData.uniqueID) == "replika_lstr") then
		return true
	end

	return isstring(classData.shortName) and string.upper(classData.shortName) == "LSTR"
end

--- True for Emplacement-category build recipes (guns / mounts).
function ix.buildmode.IsEmplacementRecipe(recipe)
	return istable(recipe) and recipe.category == "Emplacement"
end

--- LSTR may assemble/tear down emplacements without tools.
function ix.buildmode.WaivesEmplacementTools(character, recipe)
	return ix.buildmode.IsEmplacementRecipe(recipe) and ix.buildmode.IsLstrCharacter(character)
end

--- True when the player is carrying the Admin Construction Rig.
function ix.buildmode.PlayerHasAdminBuildTool(client)
	if (!IsValid(client)) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	local toolID = ix.buildmode.ADMIN_BUILD_TOOL_ID or "admin_build_tool"
	local craft = ix.buildmode.GetCraft and ix.buildmode.GetCraft()

	if (craft and craft.GetItemRequirementCount) then
		return craft.GetItemRequirementCount(inventory, toolID) > 0
	end

	local item = inventory:HasItem(toolID)

	return item != nil and item != false
end

--- Construction tool checks (build recipe tools) waived for admin build tool carriers.
function ix.buildmode.WaivesConstructionTools(client, recipe)
	return ix.buildmode.PlayerHasAdminBuildTool(client)
end

--- Short class key used for construct/deconstruct tick speed tables (e.g. "WRNR").
function ix.buildmode.GetConstructSpeedClassKey(character)
	if (!character) then
		return nil
	end

	if (ix.buildmode.IsWrnrCharacter(character)) then
		return "WRNR"
	end

	if (ix.buildmode.IsLstrCharacter(character)) then
		return "LSTR"
	end

	local classData = ix.buildmode.GetCharacterClassData(character)

	if (istable(classData) and isstring(classData.shortName) and classData.shortName != "") then
		return string.upper(classData.shortName)
	end

	return nil
end

function ix.buildmode.GetClassConstructTickSpeed(character, recipe)
	-- Emplacements: LSTR 100% / WRNR 50%; no generic CLASS_* table bonuses.
	if (ix.buildmode.IsEmplacementRecipe(recipe)) then
		if (ix.buildmode.IsLstrCharacter(character)) then
			return math.max(0.01, tonumber(ix.buildmode.EMPLACEMENT_LSTR_TICK_SPEED) or 2)
		end

		if (ix.buildmode.IsWrnrCharacter(character)) then
			return math.max(0.01, tonumber(ix.buildmode.EMPLACEMENT_WRNR_TICK_SPEED) or 1.5)
		end

		return 1
	end

	local key = ix.buildmode.GetConstructSpeedClassKey(character)
	local speeds = ix.buildmode.CLASS_CONSTRUCT_TICK_SPEED

	if (!key or !istable(speeds)) then
		return 1
	end

	return math.max(0.01, tonumber(speeds[key]) or 1)
end

function ix.buildmode.GetClassDeconstructTickSpeed(character, recipe)
	-- Emplacements: LSTR 100% / WRNR 50%; no generic CLASS_* table bonuses.
	if (ix.buildmode.IsEmplacementRecipe(recipe)) then
		if (ix.buildmode.IsLstrCharacter(character)) then
			return math.max(0.01, tonumber(ix.buildmode.EMPLACEMENT_LSTR_TICK_SPEED) or 2)
		end

		if (ix.buildmode.IsWrnrCharacter(character)) then
			return math.max(0.01, tonumber(ix.buildmode.EMPLACEMENT_WRNR_TICK_SPEED) or 1.5)
		end

		return 1
	end

	local key = ix.buildmode.GetConstructSpeedClassKey(character)
	local speeds = ix.buildmode.CLASS_DECONSTRUCT_TICK_SPEED

	if (!key or !istable(speeds)) then
		return 1
	end

	return math.max(0.01, tonumber(speeds[key]) or 1)
end

--- Hands hit interval for construction (class speed shortens cooldown).
-- @param recipe optional; when Emplacement, uses emp-specific LSTR speed and ignores WRNR.
function ix.buildmode.GetConstructionHitCooldown(client, recipe)
	local base = ix.buildmode.CONSTRUCTION_HIT_COOLDOWN or 0.5
	local character = IsValid(client) and client:GetCharacter() or nil

	return base / ix.buildmode.GetClassConstructTickSpeed(character, recipe)
end

--- Hands hit interval for deconstruction (class speed shortens cooldown).
-- @param recipe optional; when Emplacement, uses emp-specific LSTR speed and ignores WRNR.
function ix.buildmode.GetDeconstructHitCooldown(client, recipe)
	local base = ix.buildmode.CONSTRUCTION_HIT_COOLDOWN or 0.5
	local character = IsValid(client) and client:GetCharacter() or nil

	return base / ix.buildmode.GetClassDeconstructTickSpeed(character, recipe)
end

--- Trace for a build site under the player's aim within interact range.
function ix.buildmode.GetAimedBuildSite(client, range)
	if (!IsValid(client)) then
		return nil
	end

	range = tonumber(range) or ix.buildmode.ENTITY_ACTION_RANGE or 256

	local data = {}
	data.start = client:GetShootPos()
	data.endpos = data.start + client:GetAimVector() * range
	data.filter = client

	local ent = util.TraceLine(data).Entity

	if (IsValid(ent) and ent:GetClass() == "ix_build_site") then
		local distSqr = ent:GetPos():DistToSqr(client:GetPos())

		if (distSqr <= range * range) then
			return ent
		end
	end

	return nil
end

--- True when the player is aiming at a material-ready build site (used to block punches).
function ix.buildmode.ShouldBlockPunchForConstruct(client)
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

	local site = ix.buildmode.GetAimedBuildSite(client)

	if (!IsValid(site)) then
		return false
	end

	if (site.IsReadyToFinish and site:IsReadyToFinish()) then
		return true
	end

	-- Admin rig can LMB unfinished sites (fills + finishes).
	return ix.buildmode.PlayerHasAdminBuildTool(client)
end

function ix.buildmode.GetCategories(client)
	local categories = {}
	local craft = ix.buildmode.GetCraft()

	if (!craft) then
		return categories
	end

	for k, v in pairs(craft.recipes) do
		if (!ix.buildmode.IsBuildRecipe(v)) then
			continue
		end

		if (v:OnCanSee(client) == false) then
			continue
		end

		local category = v.category or "Building"

		if (!categories[category]) then
			categories[category] = {}
		end

		table.insert(categories[category], k)
	end

	return categories
end

-- Block fist punches while aiming at a ready blueprint (no SWEP patch; autorefresh-safe).
hook.Add("CanPlayerThrowPunch", "ixBuildmodeConstructBlockPunch", function(client)
	if (ix.buildmode.ShouldBlockPunchForConstruct(client)) then
		return false
	end
end)

-- Block hands grab so RMB can regress construction instead of picking up the site.
hook.Add("CanPlayerHoldObject", "ixBuildmodeConstructBlockHold", function(client, entity)
	if (!IsValid(entity) or entity:GetClass() != "ix_build_site") then
		return
	end

	if (entity.IsReadyToFinish and entity:IsReadyToFinish()) then
		return false
	end
end)
