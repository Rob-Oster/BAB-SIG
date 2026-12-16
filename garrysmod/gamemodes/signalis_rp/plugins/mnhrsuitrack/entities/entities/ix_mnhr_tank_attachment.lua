ENT.Type = "anim"
ENT.PrintName = "Tank Attachment"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.PopulateEntityInfo = true

local function GetPlugin()
	return ix.plugin.Get("mnhrsuitrack")
end

-- Itemforge-style world scale: never SetModelScale (desyncs prediction/collision).
local NW_SCALE = "ixMNHRTankScale"
local NW_MINS = "ixMNHRTankScaleMins"
local NW_MAXS = "ixMNHRTankScaleMaxs"
local NW_MESH = "ixMNHRTankScaleMesh"

local function GetTankScaleVector()
	local plugin = GetPlugin()
	local n = math.Clamp(tonumber(plugin and plugin.tankAttachmentModelScale) or 0.35, 0.1, 5)

	return Vector(n, n, n)
end

local function IsIdentityScale(scale)
	return scale and scale.x == 1 and scale.y == 1 and scale.z == 1
end

local function isValidPhysObj(physobj)
	return TypeID(physobj) == TYPE_PHYSOBJ and physobj:IsValid()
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

		local scale = GetTankScaleVector()

		self:PhysicsInit(SOLID_VPHYSICS)

		local mins, maxs = self:GetCollisionBounds()

		if (not mins or not maxs or mins:IsEqualTol(maxs, 0.01)) then
			local mMins, mMaxs = self:GetModelBounds()
			if (mMins and mMaxs) then
				mins, maxs = mMins, mMaxs
			end
		end

		self:SetNWVector(NW_MINS, mins)
		self:SetNWVector(NW_MAXS, maxs)
		self:SetNWVector(NW_SCALE, scale)

		local usedMesh = false

		if (IsIdentityScale(scale)) then
			self:SetNWBool(NW_MESH, false)
			self:EnableCustomCollisions(false)
			self:PhysicsInit(SOLID_VPHYSICS)
		elseif (resizePhysics(self, scale)) then
			self:SetCollisionBounds(mins * scale, maxs * scale)
			self:SetNWBool(NW_MESH, true)
			usedMesh = true
		else
			self:SetNWBool(NW_MESH, false)
			self:EnableCustomCollisions(false)

			local bMins, bMaxs = mins * scale, maxs * scale
			self:PhysicsInitBox(bMins, bMaxs)
			self:SetCollisionBounds(bMins, bMaxs)
		end

		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_NONE)

		local physObj = self:GetPhysicsObject()
		if (IsValid(physObj)) then
			physObj:SetMass(40)
			physObj:EnableGravity(true)
			physObj:EnableDrag(true)
			physObj:EnableMotion(!forceFrozen)
			if (forceFrozen) then
				physObj:Sleep()
			else
				physObj:Wake()
			end
		end

		net.Start("ixMNHRTankWorldScaleApply")
			net.WriteUInt(self:EntIndex(), 16)
			net.WriteVector(scale)
			net.WriteVector(mins or vector_origin)
			net.WriteVector(maxs or vector_origin)
			net.WriteBool(usedMesh)
		net.Broadcast()
	end

	function ENT:Initialize()
		local plugin = GetPlugin()

		self:SetModel((plugin and plugin.tankAttachmentGroundModel) or "models/water tank/water tank.mdl")
		self:SetUseType(SIMPLE_USE)
		self:ApplyScaledCollision()

		if (plugin and plugin.InitTankEntityFluid) then
			plugin:InitTankEntityFluid(self, nil, 0, 1)
		end
	end

	function ENT:SpawnFunction(client, trace)
		local plugin = GetPlugin()
		local angles = (trace.HitPos - client:GetPos()):Angle()
		angles.r = 0
		angles.p = 0

		local entity = ents.Create("ix_mnhr_tank_attachment")
		entity:SetPos(trace.HitPos + Vector(0, 0, 4))
		entity:SetAngles(Angle(0, angles.y, 0))
		entity:Spawn()

		local mins = entity:OBBMins()
		if (mins) then
			entity:SetPos(trace.HitPos + Vector(0, 0, math.abs(mins.z) + 2))
			local physObj = entity:GetPhysicsObject()
			if (IsValid(physObj)) then
				physObj:Wake()
			end
		end

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end

		return entity
	end

	function ENT:OnOptionSelected(client, option)
		local plugin = GetPlugin()

		if (!plugin) then
			return
		end

		if (option == "Fluid Container Access") then
			plugin:OpenTankFluidAccess(client, self)
		elseif (option == "Don Attachment to Exoskeleton") then
			plugin:BeginTankAssistDon(client, self)
		elseif (option == "Assist with Attachment Donning") then
			plugin:CompleteTankAssistDon(client, self)
		elseif (option == "Cancel") then
			plugin:CancelTankAssistDon(client, self)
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
		if (not IsValid(entity) or entity:GetClass() ~= "ix_mnhr_tank_attachment") then
			return
		end

		scale = scale or entity:GetNWVector(NW_SCALE, vector_origin)

		if (not scale or (scale.x == 0 and scale.y == 0 and scale.z == 0)) then
			scale = GetTankScaleVector()
		end

		if (IsIdentityScale(scale)) then
			entity:DisableMatrix("RenderMultiply")
			entity._ixMNHRTankClientScale = nil
			clientMeshItems[entity] = nil
			return
		end

		entity._ixMNHRTankClientScale = scale
		mins = mins or entity:GetNWVector(NW_MINS, vector_origin)
		maxs = maxs or entity:GetNWVector(NW_MAXS, vector_origin)

		if ((not mins or mins:IsZero()) and (not maxs or maxs:IsZero())) then
			mins, maxs = entity:GetModelBounds()
		end

		entity._ixMNHRTankClientMins = mins
		entity._ixMNHRTankClientMaxs = maxs

		if (wantMesh == nil) then
			wantMesh = entity:GetNWBool(NW_MESH, true)
		end

		applyWorldScaleVisual(entity, scale, mins, maxs)

		local scaleKey = tostring(scale)

		if (wantMesh) then
			if (entity._ixMNHRTankPhysScaleKey ~= scaleKey or not clientMeshItems[entity]) then
				if (resizePhysics(entity, scale)) then
					if (mins and maxs and not (mins:IsZero() and maxs:IsZero())) then
						entity:SetCollisionBounds(mins * scale, maxs * scale)
					end

					syncClientPhysObj(entity)
					clientMeshItems[entity] = true
					entity._ixMNHRTankPhysScaleKey = scaleKey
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

	net.Receive("ixMNHRTankWorldScaleApply", function()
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

	hook.Add("NetworkEntityCreated", "ixMNHRTankWorldScale", function(entity)
		if (IsValid(entity) and entity:GetClass() == "ix_mnhr_tank_attachment") then
			flushPending(entity)
			scheduleApply(entity)
		end
	end)

	hook.Add("NotifyShouldTransmit", "ixMNHRTankWorldScale", function(entity, shouldTransmit)
		if (shouldTransmit and IsValid(entity) and entity:GetClass() == "ix_mnhr_tank_attachment") then
			entity._ixMNHRTankPhysScaleKey = nil
			scheduleApply(entity)
		elseif (not shouldTransmit and IsValid(entity)) then
			clientMeshItems[entity] = nil
		end
	end)

	hook.Add("EntityRemoved", "ixMNHRTankWorldScale", function(entity)
		clientMeshItems[entity] = nil
		if (IsValid(entity)) then
			pendingByIndex[entity:EntIndex()] = nil
		end
	end)

	hook.Add("Think", "ixMNHRTankWorldScalePhys", function()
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
		local s = self._ixMNHRTankClientScale
		if (s and not IsIdentityScale(s)) then
			applyWorldScaleVisual(self, s, self._ixMNHRTankClientMins, self._ixMNHRTankClientMaxs)
		end

		self:DrawModel()
	end

	function ENT:DrawTranslucent()
		self:Draw()
	end

	function ENT:GetEntityMenu(client)
		local options = {}
		local pendingTarget = self:GetNetVar("mnhrTankPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrTankPendingDonUntil", 0)
		local isPending = IsValid(pendingTarget) and pendingUntil > CurTime()

		options["Fluid Container Access"] = function()
			net.Start("ixMNHRTankFluidRequest")
				net.WriteEntity(self)
			net.SendToServer()
			return false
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
		else
			options["Don Attachment to Exoskeleton"] = function()
				return true
			end
		end

		return options
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Servoshell Tank Module")
		name:SetBackgroundColor(ix.config.Get("color"))
		name:SizeToContents()

		local pendingTarget = self:GetNetVar("mnhrTankPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrTankPendingDonUntil", 0)
		local pending = IsValid(pendingTarget) and pendingUntil > CurTime()

		local status = tooltip:AddRow("status")
		status:SetText(pending and "SIGNAL: ASSIST REQUIRED" or "SIGNAL: READY")
		status:SetTextColor(pending and PENDING_COLOR or READY_COLOR)
		status:SizeToContents()

		local volume = tonumber(self:GetNetVar("mnhrTankVolume", 0)) or 0
		local capacity = tonumber(self:GetNetVar("mnhrTankCapacity", 500)) or 500
		local substance = self:GetNetVar("mnhrTankSubstance", "")
		local fluidLabel = "empty"

		if (volume > 1e-9 and isstring(substance) and substance != "") then
			local sub = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(substance)
			fluidLabel = (sub and sub.name) or substance
		end

		local amountText = (ix.thermo and ix.thermo.FormatVolume) and string.format("%s / %s", ix.thermo.FormatVolume(volume), ix.thermo.FormatVolume(capacity)) or string.format("%.2f / %.2f L", volume, capacity)
		local fluidRow = tooltip:AddRow("fluid")
		fluidRow:SetText(string.format("Contents: %s  %s", fluidLabel, amountText))
		fluidRow:SizeToContents()

		local description = tooltip:AddRow("description")
		description:SetText("A back-mounted fluid tank intended for MNHR servoshell frames.")
		description:SizeToContents()
	end
end
