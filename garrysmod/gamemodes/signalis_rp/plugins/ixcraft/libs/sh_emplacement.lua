ix.emplacement = ix.emplacement or {}
ix.emplacement._gred = ix.emplacement._gred or {}

--- Call a parent gred_emp_base method. Prefer functions stashed while that SENT loaded
--- (Helix/baseclass.Get often returns an empty placeholder without Initialize).
function ix.emplacement.CallGred(method, ent, ...)
	local fn = ix.emplacement._gred and ix.emplacement._gred[method]

	if (!isfunction(fn) and scripted_ents and scripted_ents.GetStored) then
		local stored = scripted_ents.GetStored("gred_emp_base")
		fn = stored and stored.t and stored.t[method]
	end

	if (!isfunction(fn)) then
		ErrorNoHalt(string.format("[ixcraft] gred_emp_base.%s missing — cannot forward from ix_emp_base\n", tostring(method)))
		return nil
	end

	return fn(ent, ...)
end

--- Catalog of Signalis emplacement definitions.
--- Classes inherit gredwitch behavior via ENT.Base = "ix_emp_base" → "gred_emp_base".
--- Models/sounds come from Haven's contentpack (models/gredwitch/..., sound/gred_emp/...).
--- Entity Lua is vendored in this plugin (gred_emp_base, gred_prop_emp) + libs/sh_gred_emp.lua.
ix.emplacement.defs = {
	match = {
		entClass = "ix_emp_match",
		gredClass = "gred_emp_mg15",
		gunItem = "gun_match",
		magItem = "mag_match",
		mountItem = "emplacement_mount",
		name = "Maschinengewehr-355 'Match' Emplacement",
		faction = "nation",
		kind = "MG",
		capacity = 75,
		casingItem = "bullet_casing_medium",
		allowedAmmo = {["762x51mm"] = true},
		hullModel = "models/gredwitch/mg81z/mg81z_tripod.mdl",
		turretModel = "models/gredwitch/mg15/mg15_gun.mdl",
		turretPos = Vector(0, 0, 0),
		magModel = "models/gredwitch/mg15/mg15_mag.mdl",
		spawnLift = 47,
	},
	match_bipod = {
		entClass = "ix_emp_match_bipod",
		gredClass = "gred_emp_mg15_alt",
		altGredClass = "gred_emp_mg15",
		gunItem = "gun_match",
		magItem = "mag_match",
		mountItem = "emplacement_bipod",
		name = "Maschinengewehr-355 'Match' Bipod Emplacement",
		faction = "nation",
		kind = "MG",
		capacity = 75,
		casingItem = "bullet_casing_medium",
		allowedAmmo = {["762x51mm"] = true},
		hullModel = "models/gredwitch/mg34/bipod.mdl",
		turretModel = "models/gredwitch/mg15/mg15_gun_bipod.mdl",
		turretPos = Vector(0, 0, 0),
		magModel = "models/gredwitch/mg15/mg15_mag.mdl",
		spawnLift = 8,
	},
	braun = {
		entClass = "ix_emp_braun",
		gredClass = "gred_emp_m2",
		gunItem = "gun_braun",
		magItem = "mag_braun",
		mountItem = "emplacement_mount",
		name = "Zwei-Funfzig 'Braun' Emplacement",
		faction = "nation",
		kind = "MG",
		capacity = 105,
		casingItem = "bullet_casing_large",
		allowedAmmo = {
			["16x80mm"] = true,
			["16x80mmapfsds"] = true,
			["16x80mmheiap"] = true,
			["16x80mmslug"] = true,
		},
		hullModel = "models/gredwitch/m2browning/m2_tripod.mdl",
		turretModel = "models/gredwitch/m2browning/m2_gun.mdl",
		turretPos = Vector(0, 0, 0),
		magModel = "models/gredwitch/m2browning/m2_mag.mdl",
		spawnLift = 60,
	},
	mace = {
		entClass = "ix_emp_mace",
		gredClass = "gred_emp_pak38",
		gunItem = "gun_mace",
		magItem = nil,
		mountItem = "emplacement_mount",
		name = "Keule-L60 'Mace' Field Cannon",
		faction = "nation",
		kind = "Cannon",
		capacity = -1,
		casingItem = "bullet_casing_cannon",
		hullModel = "models/gredwitch/pak38/pak38_carriage_open.mdl",
		yawModel = "models/gredwitch/pak38/pak38_shield.mdl",
		yawPos = Vector(12.1486, 0, 1),
		turretModel = "models/gredwitch/pak38/pak38_gun.mdl",
		turretPos = Vector(-5.41885, 0, 16.4508),
		spawnLift = 41,
	},
	wick = {
		entClass = "ix_emp_wick",
		gredClass = "gred_emp_vickers",
		gunItem = "gun_wick",
		magItem = "mag_wick",
		mountItem = "emplacement_mount",
		name = "Docht-33 'Wick' Emplacement",
		faction = "empire",
		kind = "MG",
		capacity = 385,
		casingItem = "bullet_casing_medium",
		allowedAmmo = {["762x51mm"] = true},
		hullModel = "models/gredwitch/vickers/vickers_tripod.mdl",
		turretModel = "models/gredwitch/vickers/vickers_gun.mdl",
		turretPos = Vector(0, 0, 0),
		magModel = "models/gredwitch/vickers/vickers_mag.mdl",
		spawnLift = 37,
	},
	darling = {
		entClass = "ix_emp_darling",
		gredClass = "gred_emp_dshk",
		gunItem = "gun_darling",
		magItem = "mag_darling",
		mountItem = "emplacement_mount",
		name = "Qinaide-108 'Darling' Emplacement",
		faction = "empire",
		kind = "MG",
		capacity = 50,
		casingItem = "bullet_casing_large",
		allowedAmmo = {
			["16x80mm"] = true,
			["16x80mmapfsds"] = true,
			["16x80mmheiap"] = true,
			["16x80mmslug"] = true,
		},
		hullModel = "models/gredwitch/dhsk/dhsk_tripod.mdl",
		yawModel = "models/gredwitch/dhsk/dhsk_yaw.mdl",
		yawPos = Vector(0, 0, 42.5),
		turretModel = "models/gredwitch/dhsk/dhsk_gun.mdl",
		turretPos = Vector(-4, 0, 5.5),
		magModel = "models/gredwitch/dhsk/dhsk_mag.mdl",
		spawnLift = 7,
	},
	lanza50 = {
		entClass = "ix_emp_lanza50",
		gredClass = "gred_emp_kwk",
		gunItem = "gun_lanza50",
		magItem = nil,
		mountItem = "emplacement_mount",
		name = "Lanza-50 Cannon",
		-- Full tooltip when built (overrides gun item + auto mount append).
		description = "The Lanza-50 Cannon is a medium anti-armour weapon designed to provide units with reliable direct-fire support. Its immense stopping power and simple construction have kept it in service wherever heavier artillery isn't appropriate, but a cannon is needed. This one is installed onto an armored pedestal mount.",
		faction = "empire",
		kind = "Cannon",
		capacity = -1,
		casingItem = "bullet_casing_cannon",
		hullModel = "models/gredwitch/kwk/kwk_base.mdl",
		yawModel = "models/gredwitch/kwk/kwk_shield.mdl",
		yawPos = Vector(0, 0, 0),
		turretModel = "models/gredwitch/kwk/kwk_gun.mdl",
		turretPos = Vector(0, 0, 49.8),
		spawnLift = 0,
	},
}

--- Emplacement def for a build recipe (via build.class → entClass).
function ix.emplacement.GetDefByRecipe(recipe)
	if (!istable(recipe) or !ix.buildmode or !ix.buildmode.GetBuildClass) then
		return nil
	end

	return ix.emplacement.GetDefByEntClass(ix.buildmode.GetBuildClass(recipe))
end


ix.emplacement.shellAmmoToType = {
	["shell_50mm_he"] = "HE",
	["shell_50mm_ap"] = "AP",
	["shell_50mm_apc"] = "APC",
	["shell_50mm_apcr"] = "APCR",
	["shell_50mm_smoke"] = "Smoke",
}

ix.emplacement.shellTypeToItem = {}

for itemID, shellType in pairs(ix.emplacement.shellAmmoToType) do
	ix.emplacement.shellTypeToItem[shellType] = itemID
end

--- Seconds per round when loading a magazine from loose ammo.
--- Level 0 = 0.5s; levels below 0 add 0.1s each; levels 0..38 lerp to 0.1s.
function ix.emplacement.GetMagLoadTimePerRound(character)
	local level = 0

	-- Prefer unclamped display total so negative reloading still slows loads.
	if (character and character.GetSubskill) then
		if (rpg and rpg.ComputeDisplayStatTotal and rpg.subskills and rpg.subskills.list) then
			local def = rpg.subskills.list["reloading"]

			if (def) then
				local _, total = rpg.ComputeDisplayStatTotal(character, "subskill", "reloading", def)
				level = tonumber(total) or 0
			else
				level = tonumber(character:GetSubskill("reloading", 0)) or 0
			end
		else
			level = tonumber(character:GetSubskill("reloading", 0)) or 0
		end
	end

	if (level < 0) then
		return 0.5 + (0.1 * math.abs(level))
	end

	level = math.min(level, 38)

	return 0.5 - (level / 38) * 0.4
end

--- Old class names → current (in-dev renames). Used by save load + def lookup.
ix.emplacement.classAliases = {
	ix_emp_mg15 = "ix_emp_match",
	ix_emp_mg15_bipod = "ix_emp_match_bipod",
	ix_emp_m2 = "ix_emp_braun",
	ix_emp_pak38 = "ix_emp_mace",
	ix_emp_vickers = "ix_emp_wick",
	ix_emp_dshk = "ix_emp_darling",
	ix_emp_kwk = "ix_emp_lanza50",
}

function ix.emplacement.ResolveClass(class)
	if (!isstring(class)) then
		return class
	end

	return ix.emplacement.classAliases[class] or class
end

function ix.emplacement.GetDefByEntClass(class)
	class = ix.emplacement.ResolveClass(class)

	if (!isstring(class)) then
		return nil
	end

	for _, def in pairs(ix.emplacement.defs) do
		if (def.entClass == class) then
			return def
		end
	end
end

function ix.emplacement.IsEmplacement(ent)
	return IsValid(ent) and ent.IsIxEmplacement == true
end

--- Resolve recipe for an emplacement (by stored id, then by build.class).
function ix.emplacement.GetRecipe(ent)
	if (!IsValid(ent)) then
		return nil
	end

	local recipeID = ent.ixRecipeID or (ent.GetRecipeID and ent:GetRecipeID()) or ""
	local craft = ix.plugin and ix.plugin.list and ix.plugin.list["ixcraft"]
	craft = craft and craft.craft

	if (recipeID != "" and ix.buildable and ix.buildable.GetRecipe) then
		local recipe = ix.buildable.GetRecipe(recipeID)

		if (istable(recipe)) then
			return recipe
		end
	end

	local class = ent:GetClass()

	if (craft and istable(craft.recipes)) then
		for _, recipe in pairs(craft.recipes) do
			if (istable(recipe) and istable(recipe.build) and recipe.build.class == class) then
				return recipe
			end
		end
	end

	return nil
end

--- Resolve a traced entity (gun, hull, or yaw prop) to the ix emplacement base.
function ix.emplacement.Resolve(ent)
	if (!IsValid(ent)) then
		return nil
	end

	if (ix.emplacement.IsEmplacement(ent)) then
		return ent
	end

	if (ent.GetGredEMPBaseENT) then
		local base = ent:GetGredEMPBaseENT()

		if (ix.emplacement.IsEmplacement(base)) then
			return base
		end
	end

	local parent = ent:GetParent()

	if (IsValid(parent) and ix.emplacement.IsEmplacement(parent)) then
		return parent
	end

	if (IsValid(parent) and parent.GetGredEMPBaseENT) then
		local base = parent:GetGredEMPBaseENT()

		if (ix.emplacement.IsEmplacement(base)) then
			return base
		end
	end

	return nil
end

--- Closest distance² to gun, hull, or yaw (players stand at the mount, not the barrel).
function ix.emplacement.GetInteractDistSqr(client, ent)
	if (!IsValid(client) or !IsValid(ent)) then
		return math.huge
	end

	local origin = client:GetPos()
	local best = ent:GetPos():DistToSqr(origin)
	local hull = ent.GetHull and ent:GetHull() or nil

	if (IsValid(hull)) then
		best = math.min(best, hull:GetPos():DistToSqr(origin))
	end

	local yaw = ent.GetYaw and ent:GetYaw() or nil

	if (IsValid(yaw)) then
		best = math.min(best, yaw:GetPos():DistToSqr(origin))
	end

	return best
end

function ix.emplacement.GetAimedEmplacement(client, range)
	if (!IsValid(client)) then
		return nil
	end

	range = tonumber(range) or (ix.buildable and ix.buildable.DECONSTRUCT_RANGE) or 256

	local data = {}
	data.start = client:GetShootPos()
	data.endpos = data.start + client:GetAimVector() * range
	data.filter = client

	local hit = util.TraceLine(data).Entity
	local ent = ix.emplacement.Resolve(hit)

	if (!IsValid(ent)) then
		return nil
	end

	local distSqr

	if (ix.emplacement.GetInteractDistSqr) then
		distSqr = ix.emplacement.GetInteractDistSqr(client, ent)
	else
		distSqr = ent:GetPos():DistToSqr(client:GetPos())
	end

	if (distSqr > range * range) then
		return nil
	end

	return ent
end

-- 50mm shells use the 75mm shell model scaled like gred (caliber/75).
-- Bodygroup 0 = casing (0 visible / 1 gone), 1 = warhead (0 AP / 1 HE / 2 Empty tip).
ix.emplacement.SHELL_MODEL = "models/gredwitch/bombs/75mm_shell.mdl"
ix.emplacement.SHELL_MODEL_SCALE = 50 / 75

ix.emplacement.shellWarheadBodygroup = {
	AP = 0,
	APC = 0,
	APCR = 0,
	HE = 1,
	Smoke = 1,
	Empty = 2,
}

function ix.emplacement.GetShellBodygroup(shellType)
	local warhead = ix.emplacement.shellWarheadBodygroup[shellType or "Empty"]

	if (warhead == nil) then
		warhead = 1
	end

	-- Casing must stay at 0 (visible). Value 1 hides the brass entirely.
	return {
		["75mm shell casing"] = 0,
		["75mm shell warhead"] = warhead,
		[0] = 0,
		[1] = warhead,
	}
end

function ix.emplacement.ApplyShellEntityVisuals(entity, item)
	if (!IsValid(entity) or !istable(item)) then
		return
	end

	local scale = (item.modelScale != nil) and tonumber(item.modelScale) or nil

	if (!scale and item.uniqueID and string.StartWith(tostring(item.uniqueID), "shell_50mm_")) then
		scale = ix.emplacement.SHELL_MODEL_SCALE
	end

	if (scale and scale > 0 and entity.SetModelScale) then
		entity:SetModelScale(scale, 0)
	end

	local warhead = nil

	if (item.shellType and ix.emplacement.shellWarheadBodygroup) then
		warhead = ix.emplacement.shellWarheadBodygroup[item.shellType]
	end

	if (warhead == nil and istable(item.bodygroup)) then
		warhead = item.bodygroup["75mm shell warhead"]

		if (warhead == nil) then
			warhead = item.bodygroup[1]
		end
	end

	-- Empty brass / unknown: tip off (2). Never default to HE (1).
	if (warhead == nil) then
		warhead = 2
	end

	-- Casing bodygroup: 0 = visible, 1 = gone. Always force brass on.
	local casingId = 0
	local warheadId = 1

	if (entity.FindBodygroupByName) then
		local namedCasing = entity:FindBodygroupByName("75mm shell casing")
		local namedWarhead = entity:FindBodygroupByName("75mm shell warhead")

		if (namedCasing and namedCasing >= 0) then
			casingId = namedCasing
		end

		if (namedWarhead and namedWarhead >= 0) then
			warheadId = namedWarhead
		end
	end

	entity:SetBodygroup(casingId, 0)
	entity:SetBodygroup(warheadId, warhead)

	-- Scale / bodygroups can invalidate phys; rebuild so hands can grab shells.
	local phys = entity:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:Wake()
	else
		entity:PhysicsInit(SOLID_VPHYSICS)
		phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:EnableMotion(true)
		end
	end

	ix.emplacement.EnsureItemGrabPhysics(entity, item)
end

--- Helix hands (ix_hands) need a movable phys object under maxHoldWeight.
--- Gred gun/mag meshes often init with huge mass or lose phys after SetBodyGroups;
--- physgun still works, but RMB grab does not.
function ix.emplacement.EnsureItemGrabPhysics(entity, item)
	if (!IsValid(entity)) then
		return false
	end

	local function tryInit()
		local phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			return phys
		end

		entity:PhysicsInit(SOLID_VPHYSICS)
		phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			return phys
		end

		local mins, maxs = entity:GetModelBounds()

		if (!mins or !maxs or mins:DistToSqr(maxs) < 1) then
			mins = Vector(-12, -8, -6)
			maxs = Vector(12, 8, 6)
		end

		entity:PhysicsInitBox(mins, maxs)
		entity:SetSolid(SOLID_VPHYSICS)
		entity:SetCollisionBounds(mins, maxs)
		entity:SetMoveType(MOVETYPE_VPHYSICS)

		return entity:GetPhysicsObject()
	end

	local phys = tryInit()

	if (!IsValid(phys)) then
		return false
	end

	local maxHold = tonumber(ix.config.Get("maxHoldWeight", 100)) or 100
	local mass = tonumber(item and item.weight) or tonumber(phys:GetMass()) or 10
	mass = math.Clamp(mass, 1, math.max(1, maxHold - 0.5))

	phys:SetMass(mass)
	phys:EnableMotion(true)
	phys:EnableGravity(true)
	phys:Wake()

	return true
end

if (SERVER) then
	local function isEmpWorldItem(item)
		if (!istable(item)) then
			return false
		end

		if (item.category == "Emplacement") then
			return true
		end

		local uid = item.uniqueID and tostring(item.uniqueID) or ""

		return string.StartWith(uid, "gun_")
			or string.StartWith(uid, "mag_")
			or string.StartWith(uid, "shell_50mm_")
			or uid == "bullet_casing_cannon"
			or uid == "emplacement_mount"
			or uid == "emplacement_bipod"
	end

	hook.Add("OnItemSpawned", "ixEmplacementShellVisuals", function(entity)
		if (!IsValid(entity) or !entity.GetItemTable) then
			return
		end

		local item = entity:GetItemTable()

		if (!item) then
			return
		end

		local uid = item.uniqueID and tostring(item.uniqueID) or ""

		if (item.shellType or string.StartWith(uid, "shell_50mm_") or uid == "bullet_casing_cannon") then
			-- After havensitemforge bodygroups; force casing visible (0) + correct warhead.
			local function apply()
				if (IsValid(entity)) then
					ix.emplacement.ApplyShellEntityVisuals(entity, item)
				end
			end

			timer.Simple(0, apply)
			timer.Simple(0.1, apply)
		end

		-- Emp gun packs: keep unloaded mag/belt look (digit string bodygroups).
		uid = item.uniqueID and tostring(item.uniqueID) or ""

		if (uid == "gun_match" or uid == "gun_braun" or uid == "gun_wick" or uid == "gun_darling") then
			timer.Simple(0, function()
				if (!IsValid(entity)) then
					return
				end

				local groups = item.GetBodygroups and item:GetBodygroups() or item.bodygroups

				if (isstring(groups) and groups != "") then
					entity:SetBodyGroups(groups)
				end

				ix.emplacement.EnsureItemGrabPhysics(entity, item)
			end)
		elseif (isEmpWorldItem(item)) then
			-- Magazines / mounts / other gun packs: rebuild grab phys after Helix spawn.
			timer.Simple(0, function()
				if (IsValid(entity)) then
					ix.emplacement.EnsureItemGrabPhysics(entity, item)
				end
			end)
		end
	end)
end
