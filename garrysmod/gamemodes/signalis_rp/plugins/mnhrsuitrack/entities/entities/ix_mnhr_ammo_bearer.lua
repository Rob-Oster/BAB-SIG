ENT.Type = "anim"
ENT.PrintName = "Servoshell Munitions Module"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.PopulateEntityInfo = true

local function GetPlugin()
	return ix.plugin.Get("mnhrsuitrack")
end

-- Itemforge-style world scale: never SetModelScale (desyncs prediction/collision).
local NW_SCALE = "ixMNHRAmmoBearerScale"
local NW_MINS = "ixMNHRAmmoBearerScaleMins"
local NW_MAXS = "ixMNHRAmmoBearerScaleMaxs"
local NW_MESH = "ixMNHRAmmoBearerScaleMesh"

local function GetAmmoBearerScaleVector()
	local plugin = GetPlugin()
	local n = math.Clamp(tonumber(plugin and plugin.ammoBearerModelScale) or 1, 0.1, 5)

	return Vector(n, n, n)
end

local function IsIdentityScale(scale)
	return scale and scale.x == 1 and scale.y == 1 and scale.z == 1
end

local function isValidPhysObj(physobj)
	return TypeID(physobj) == TYPE_PHYSOBJ and physobj:IsValid()
end

local FALLBACK_MINS = Vector(-18, -18, -12)
local FALLBACK_MAXS = Vector(18, 18, 24)

local function IsUsableBound(vec)
	return isvector(vec) and not vec:IsZero()
end

-- This crate model often has no usable VPhysics mesh. Helix tooltips use a hull
-- trace, so both realms need a real AABB or look-at / +use never hit the entity.
local function ResolveCollisionBounds(entity)
	local mins, maxs

	if (IsValid(entity)) then
		mins, maxs = entity:GetModelBounds()

		if (not IsUsableBound(mins) or not IsUsableBound(maxs) or mins:IsEqualTol(maxs, 1)) then
			local cMins, cMaxs = entity:GetCollisionBounds()

			if (IsUsableBound(cMins) and IsUsableBound(cMaxs) and not cMins:IsEqualTol(cMaxs, 1)) then
				mins, maxs = cMins, cMaxs
			end
		end
	end

	if (not IsUsableBound(mins) or not IsUsableBound(maxs) or mins:IsEqualTol(maxs, 1)) then
		mins, maxs = Vector(FALLBACK_MINS), Vector(FALLBACK_MAXS)
	end

	return mins, maxs
end

local function ApplyBoxCollision(entity, mins, maxs)
	if (not IsUsableBound(mins) or not IsUsableBound(maxs) or mins:IsEqualTol(maxs, 1)) then
		mins, maxs = ResolveCollisionBounds(entity)
	end

	-- Identity-scale crates can have a mesh; prefer it on the server so the
	-- visual sits on the floor. Clients still need a box for Helix look-at traces
	-- when the mesh is missing. EnableCustomCollisions on the server makes the
	-- physobj hover or miss the world.
	if (SERVER) then
		entity:PhysicsInit(SOLID_VPHYSICS)
		entity:SetSolid(SOLID_VPHYSICS)
		entity:SetMoveType(MOVETYPE_VPHYSICS)
		entity:EnableCustomCollisions(false)

		local phys = entity:GetPhysicsObject()

		if (isValidPhysObj(phys)) then
			local mesh = phys:GetMeshConvexes()

			if (istable(mesh) and #mesh >= 1) then
				entity:Activate()
				return true
			end
		end
	end

	entity:PhysicsInitBox(mins, maxs)
	entity:SetCollisionBounds(mins, maxs)
	-- Custom collisions must be on for the SERVER too in this box fallback. The model has no
	-- vcollide, so without it engine ray traces (hands right-click, physgun, util.TraceLine)
	-- pass straight through the crate even though +use (bounds based) still finds it.
	entity:EnableCustomCollisions(true)
	entity:SetSolid(SOLID_VPHYSICS)
	entity:SetMoveType(MOVETYPE_VPHYSICS)
	entity:Activate()

	return isValidPhysObj(entity:GetPhysicsObject())
end

local function resizePhysics(ent, scale)
	ent:PhysicsInit(SOLID_VPHYSICS)

	local physobj = ent:GetPhysicsObject()

	if (not isValidPhysObj(physobj)) then
		return false
	end

	local physmesh = physobj:GetMeshConvexes()

	if (not istable(physmesh) or #physmesh < 1) then
		return false
	end

	for _, convex in pairs(physmesh) do
		for poskey, postab in pairs(convex) do
			convex[poskey] = postab.pos * scale
		end
	end

	ent:PhysicsInitMultiConvex(physmesh)
	ent:EnableCustomCollisions(true)

	return isValidPhysObj(ent:GetPhysicsObject())
end

if (SERVER) then
	function ENT:ApplyScaledCollision(forceFrozen)
		local wasFrozen = false
		local oldPhys = self:GetPhysicsObject()
		if (IsValid(oldPhys)) then
			wasFrozen = !oldPhys:IsMoveable()
		end

		if (forceFrozen == nil) then
			forceFrozen = wasFrozen
		else
			forceFrozen = forceFrozen == true
		end

		if (self:GetModelScale() ~= 1) then
			self:SetModelScale(1, 0)
		end

		local scale = GetAmmoBearerScaleVector()

		local mins, maxs = ResolveCollisionBounds(self)

		self:SetNWVector(NW_MINS, mins)
		self:SetNWVector(NW_MAXS, maxs)
		self:SetNWVector(NW_SCALE, scale)

		local usedMesh = false

		if (IsIdentityScale(scale)) then
			self:SetNWBool(NW_MESH, false)
			ApplyBoxCollision(self, mins, maxs)
		elseif (resizePhysics(self, scale)) then
			self:SetCollisionBounds(mins * scale, maxs * scale)
			self:SetNWBool(NW_MESH, true)
			usedMesh = true
		else
			self:SetNWBool(NW_MESH, false)

			local bMins, bMaxs = mins * scale, maxs * scale
			self:PhysicsInitBox(bMins, bMaxs)
			self:SetCollisionBounds(bMins, bMaxs)
			self:EnableCustomCollisions(true)
		end

		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_NONE)

		local physObj = self:GetPhysicsObject()
		if (IsValid(physObj)) then
			physObj:SetMass(80)
			physObj:EnableGravity(true)
			physObj:EnableDrag(true)
			physObj:EnableMotion(!forceFrozen)
			if (forceFrozen) then
				physObj:Sleep()
			else
				physObj:Wake()
			end
		end

		net.Start("ixMNHRAmmoBearerWorldScaleApply")
			net.WriteUInt(self:EntIndex(), 16)
			net.WriteVector(scale)
			net.WriteVector(mins or vector_origin)
			net.WriteVector(maxs or vector_origin)
			net.WriteBool(usedMesh)
		net.Broadcast()
	end

	function ENT:Initialize()
		local plugin = GetPlugin()

		self:SetModel((plugin and plugin.ammoBearerGroundModel) or "models/cod_reinforcedcrate.mdl")
		self:SetUseType(SIMPLE_USE)
		self:ApplyScaledCollision()

		timer.Simple(0, function()
			if (IsValid(self)) then
				self:ApplyScaledCollision()
			end
		end)

		if (plugin) then
			plugin:InitAmmoBearerEntityAmmo(self, 0, "")
		end
	end

	function ENT:SpawnFunction(client, trace)
		local plugin = GetPlugin()
		local angles = (trace.HitPos - client:GetPos()):Angle()
		angles.r = 0
		angles.p = 0

		local entity = ents.Create("ix_mnhr_ammo_bearer")
		entity:SetPos(trace.HitPos + Vector(0, 0, 1))
		entity:SetAngles(Angle(0, angles.y, 0))
		entity:Spawn()

		local mins = entity:OBBMins()

		if (mins) then
			entity:SetPos(trace.HitPos - Vector(0, 0, mins.z))
		end

		local physObj = entity:GetPhysicsObject()

		if (IsValid(physObj)) then
			physObj:Wake()
		end

		if (plugin) then
			plugin:InitAmmoBearerEntityAmmo(entity, 0, "")
			plugin:SaveData()
		end

		timer.Simple(0, function()
			if (!IsValid(entity)) then
				return
			end

			if (entity.ApplyScaledCollision) then
				entity:ApplyScaledCollision()
			end

			local physObj = entity:GetPhysicsObject()

			if (IsValid(physObj) and physObj:IsMoveable()) then
				entity:DropToFloor()
				physObj:Wake()
			end
		end)

		return entity
	end

	function ENT:OnOptionSelected(client, option)
		local plugin = GetPlugin()

		if (!plugin) then
			return
		end

		if (option == "Unpack") then
			plugin:PromptAmmoBearerUnpack(client, self)
		elseif (option == "Consolidate") then
			plugin:ConsolidateAmmoBearer(client, self)
		elseif (option == "Don Attachment to Exoskeleton") then
			plugin:BeginAmmoBearerAssistDon(client, self)
		elseif (option == "Assist with Attachment Donning") then
			plugin:CompleteAmmoBearerAssistDon(client, self)
		elseif (option == "Cancel") then
			plugin:CancelAmmoBearerAssistDon(client, self)
		end
	end
else
	local READY_COLOR = Color(148, 183, 153, 255)
	local PENDING_COLOR = Color(214, 197, 122, 255)
	local clientMeshItems = {}
	local pendingByIndex = {}

	local function applyWorldScaleVisual(entity, scale, mins, maxs)
		if (entity:GetModelScale() ~= 1) then
			entity:SetModelScale(1, 0)
		end

		if (IsIdentityScale(scale)) then
			entity:DisableMatrix("RenderMultiply")
			return
		end

		local m = Matrix()
		m:Scale(scale)
		entity:EnableMatrix("RenderMultiply", m)

		mins = mins or entity:GetNWVector(NW_MINS, vector_origin)
		maxs = maxs or entity:GetNWVector(NW_MAXS, vector_origin)

		if ((not mins or mins:IsZero()) and (not maxs or maxs:IsZero())) then
			mins, maxs = entity:GetModelBounds()
		end

		if (mins and maxs) then
			entity:SetRenderBounds(mins * scale, maxs * scale)
		end

		entity:DestroyShadow()

		if (math.max(scale.x, scale.y, scale.z) >= 2) then
			entity:SetLOD(0)
		else
			entity:SetLOD(-1)
		end
	end

	local function syncClientPhysObj(entity)
		local physobj = entity:GetPhysicsObject()

		if (not isValidPhysObj(physobj)) then
			return
		end

		physobj:SetPos(entity:GetPos())
		physobj:SetAngles(entity:GetAngles())
		physobj:EnableMotion(false)
		physobj:Sleep()
	end

	local function applyWorldScaleClient(entity, scale, mins, maxs, wantMesh)
		if (not IsValid(entity) or entity:GetClass() ~= "ix_mnhr_ammo_bearer") then
			return
		end

		scale = scale or entity:GetNWVector(NW_SCALE, vector_origin)

		if (not scale or (scale.x == 0 and scale.y == 0 and scale.z == 0)) then
			scale = GetAmmoBearerScaleVector()
		end

		if (IsIdentityScale(scale)) then
			entity:DisableMatrix("RenderMultiply")
			entity._ixMNHRAmmoBearerClientScale = nil

			mins = mins or entity:GetNWVector(NW_MINS)
			maxs = maxs or entity:GetNWVector(NW_MAXS)

			if (not IsUsableBound(mins) or not IsUsableBound(maxs) or mins:IsEqualTol(maxs, 1)) then
				mins, maxs = ResolveCollisionBounds(entity)
			end

			ApplyBoxCollision(entity, mins, maxs)
			entity:SetRenderBounds(mins, maxs)
			syncClientPhysObj(entity)
			clientMeshItems[entity] = true
			return
		end

		entity._ixMNHRAmmoBearerClientScale = scale
		mins = mins or entity:GetNWVector(NW_MINS, vector_origin)
		maxs = maxs or entity:GetNWVector(NW_MAXS, vector_origin)

		if ((not mins or mins:IsZero()) and (not maxs or maxs:IsZero())) then
			mins, maxs = entity:GetModelBounds()
		end

		entity._ixMNHRAmmoBearerClientMins = mins
		entity._ixMNHRAmmoBearerClientMaxs = maxs

		if (wantMesh == nil) then
			wantMesh = entity:GetNWBool(NW_MESH, true)
		end

		applyWorldScaleVisual(entity, scale, mins, maxs)

		local scaleKey = tostring(scale)

		if (wantMesh) then
			if (entity._ixMNHRAmmoBearerPhysScaleKey ~= scaleKey or not clientMeshItems[entity]) then
				if (resizePhysics(entity, scale)) then
					if (mins and maxs and not (mins:IsZero() and maxs:IsZero())) then
						entity:SetCollisionBounds(mins * scale, maxs * scale)
					end

					syncClientPhysObj(entity)
					clientMeshItems[entity] = true
					entity._ixMNHRAmmoBearerPhysScaleKey = scaleKey
				end
			else
				syncClientPhysObj(entity)
			end
		else
			clientMeshItems[entity] = nil
		end
	end

	local function flushPending(entity)
		if (not IsValid(entity)) then
			return
		end

		local data = pendingByIndex[entity:EntIndex()]
		if (not data) then
			return
		end

		pendingByIndex[entity:EntIndex()] = nil
		applyWorldScaleClient(entity, data.scale, data.mins, data.maxs, data.mesh)
	end

	local function scheduleApply(entity)
		if (not IsValid(entity)) then
			return
		end

		flushPending(entity)
		applyWorldScaleClient(entity)

		for _, delay in ipairs({0, 0.05, 0.2}) do
			timer.Simple(delay, function()
				if (IsValid(entity)) then
					flushPending(entity)
					applyWorldScaleClient(entity)
				end
			end)
		end
	end

	net.Receive("ixMNHRAmmoBearerWorldScaleApply", function()
		local index = net.ReadUInt(16)
		local scale = net.ReadVector()
		local mins = net.ReadVector()
		local maxs = net.ReadVector()
		local mesh = net.ReadBool()
		local entity = Entity(index)

		if (IsValid(entity)) then
			applyWorldScaleClient(entity, scale, mins, maxs, mesh)
		else
			pendingByIndex[index] = {
				scale = scale,
				mins = mins,
				maxs = maxs,
				mesh = mesh,
			}
		end
	end)

	hook.Add("NetworkEntityCreated", "ixMNHRAmmoBearerWorldScale", function(entity)
		if (IsValid(entity) and entity:GetClass() == "ix_mnhr_ammo_bearer") then
			flushPending(entity)
			scheduleApply(entity)
		end
	end)

	hook.Add("NotifyShouldTransmit", "ixMNHRAmmoBearerWorldScale", function(entity, shouldTransmit)
		if (shouldTransmit and IsValid(entity) and entity:GetClass() == "ix_mnhr_ammo_bearer") then
			entity._ixMNHRAmmoBearerPhysScaleKey = nil
			scheduleApply(entity)
		elseif (not shouldTransmit and IsValid(entity)) then
			clientMeshItems[entity] = nil
		end
	end)

	hook.Add("EntityRemoved", "ixMNHRAmmoBearerWorldScale", function(entity)
		clientMeshItems[entity] = nil
		if (IsValid(entity)) then
			pendingByIndex[entity:EntIndex()] = nil
		end
	end)

	hook.Add("Think", "ixMNHRAmmoBearerWorldScalePhys", function()
		for entity in pairs(clientMeshItems) do
			if (not IsValid(entity)) then
				clientMeshItems[entity] = nil
			else
				syncClientPhysObj(entity)
			end
		end
	end)

	function ENT:Initialize()
		scheduleApply(self)
	end

	function ENT:Draw()
		local s = self._ixMNHRAmmoBearerClientScale
		if (s and not IsIdentityScale(s)) then
			applyWorldScaleVisual(self, s, self._ixMNHRAmmoBearerClientMins, self._ixMNHRAmmoBearerClientMaxs)
		else
			local mins, maxs = ResolveCollisionBounds(self)
			self:SetRenderBounds(mins, maxs)
		end

		self:DrawModel()
	end

	function ENT:DrawTranslucent()
		self:Draw()
	end

	function ENT:GetEntityMenu(client)
		local options = {}
		local pendingTarget = self:GetNetVar("mnhrAmmoBearerPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
		local isPending = IsValid(pendingTarget) and pendingUntil > CurTime()
		local wearingSuit = client:GetNetVar("mnhrWearingSuit", false)
		local slotTaken = client:GetNetVar("mnhrWearingCargoAttachment", false)
			or client:GetNetVar("mnhrWearingAmmoBearer", false)
			or client:GetNetVar("mnhrWearingTankAttachment", false)

		options["Unpack"] = function()
			return true
		end

		options["Consolidate"] = function()
			return true
		end

		if (isPending) then
			if (pendingTarget != client) then
				options["Assist with Attachment Donning"] = function()
					return true
				end
			else
				options["Awaiting Assistance"] = function()
					return false
				end
			end

			options["Cancel"] = function()
				return true
			end
		elseif (wearingSuit and !slotTaken) then
			options["Don Attachment to Exoskeleton"] = function()
				return true
			end
		end

		return options
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Servoshell Munitions Module")
		name:SetBackgroundColor(ix.config.Get("color"))
		name:SizeToContents()

		local pendingTarget = self:GetNetVar("mnhrAmmoBearerPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
		local pending = IsValid(pendingTarget) and pendingUntil > CurTime()

		local status = tooltip:AddRow("status")
		status:SetText(pending and "SIGNAL: ASSIST REQUIRED" or "SIGNAL: READY")
		status:SetTextColor(pending and PENDING_COLOR or READY_COLOR)
		status:SizeToContents()

		local rounds = tonumber(self:GetNetVar("mnhrAmmoBearerRounds", 0)) or 0
		local capacity = tonumber(self:GetNetVar("mnhrAmmoBearerCapacity", 25000)) or 25000
		local ammoType = self:GetNetVar("mnhrAmmoBearerType", "")
		local ammoLabel = "unassigned"

		if (isstring(ammoType) and ammoType != "" and ix.itemforge and ix.itemforge.GetAmmoTypeDisplayLabel) then
			ammoLabel = ix.itemforge.GetAmmoTypeDisplayLabel(ammoType)
		end

		local ammoRow = tooltip:AddRow("ammo")
		ammoRow:SetText(string.format("Magazine: %s  %s/%s", ammoLabel, rounds, capacity))
		ammoRow:SizeToContents()

		local description = tooltip:AddRow("description")
		description:SetText("A mechanized back-mounted munitions magazine. Stores a single ammunition type for the wearer.")
		description:SizeToContents()
	end
end
