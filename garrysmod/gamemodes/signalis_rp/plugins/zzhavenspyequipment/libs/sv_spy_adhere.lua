if (!SERVER) then
	return
end

ix.spy.ADHERE_PARENT_SEARCH_RADIUS = ix.spy.ADHERE_PARENT_SEARCH_RADIUS or 128
ix.spy.ADHERE_RESTORE_MAX_ATTEMPTS = ix.spy.ADHERE_RESTORE_MAX_ATTEMPTS or 40

local function snapshotVector(vec)
	return {
		x = math.Round(vec.x, 2),
		y = math.Round(vec.y, 2),
		z = math.Round(vec.z, 2),
	}
end

local function snapshotAngle(ang)
	return {
		p = math.Round(ang.p, 2),
		y = math.Round(ang.y, 2),
		r = math.Round(ang.r, 2),
	}
end

local function readVector(data)
	if (!istable(data)) then
		return Vector()
	end

	return Vector(tonumber(data.x) or 0, tonumber(data.y) or 0, tonumber(data.z) or 0)
end

local function readAngle(data)
	if (!istable(data)) then
		return Angle()
	end

	return Angle(tonumber(data.p) or 0, tonumber(data.y) or 0, tonumber(data.r) or 0)
end

local function getLockPlugin()
	return ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks")
end

local function getTeleDoorPlugin()
	return ix.plugin.Get("havensteledoors")
end

function ix.spy.GetAdhereMaxDistance()
	return math.max(32, ix.config.Get("spyAdhereMaxDistance", 300))
end

function ix.spy.GetAdherePlacementTrace(client)
	if (!IsValid(client)) then
		return nil, "Invalid player."
	end

	local trace = client:GetEyeTrace()

	if (!trace or !trace.Hit or trace.HitSky) then
		return nil, "Aim at a nearby surface or object."
	end

	local maxDist = ix.spy.GetAdhereMaxDistance()

	if (client:GetShootPos():Distance(trace.HitPos) > maxDist) then
		return nil, "That surface is too far away."
	end

	if (IsValid(trace.Entity) and trace.Entity:IsPlayer()) then
		return nil, "You cannot adhere a device to a person."
	elseif (!IsValid(trace.Entity) and !trace.HitWorld) then
		return nil, "Nothing to adhere to."
	end

	return trace
end

function ix.spy.GetAdhereAngles(normal)
	local ang = normal:Angle()
	ang:RotateAroundAxis(ang:Right(), -90)

	return ang
end

function ix.spy.FreezeAdheredEntity(entity)
	if (!IsValid(entity)) then
		return
	end

	entity:SetMoveType(MOVETYPE_NONE)

	local physObj = entity:GetPhysicsObject()

	if (IsValid(physObj)) then
		physObj:EnableMotion(false)
		physObj:Sleep()
	end
end

function ix.spy.CaptureAdhereParentRefs(parent)
	if (!IsValid(parent) or parent:IsWorld()) then
		return
	end

	local refs = {
		class = parent:GetClass(),
		model = parent:GetModel() or "",
		pos = snapshotVector(parent:GetPos()),
		ang = snapshotAngle(parent:GetAngles()),
	}

	local mapID = parent.MapCreationID and parent:MapCreationID() or 0

	if (mapID and mapID > 0) then
		refs.mapID = mapID
	end

	local permaPropsID = tonumber(parent.PermaProps_ID)

	if (permaPropsID and permaPropsID > 0) then
		refs.permaPropsID = permaPropsID
	end

	if (parent.ixTeleDoorID and parent.ixTeleDoorID != "") then
		refs.teleDoorID = tostring(parent.ixTeleDoorID)
	end

	local lockPlugin = getLockPlugin()

	if (lockPlugin and lockPlugin.GetLockTargetID) then
		local lockTargetID = lockPlugin:GetLockTargetID(parent)

		if (lockTargetID) then
			refs.lockTargetID = lockTargetID
		end
	end

	if (lockPlugin and lockPlugin.GetContainerInventoryID) then
		local containerInvID = lockPlugin:GetContainerInventoryID(parent)

		if (containerInvID and containerInvID > 0) then
			refs.containerInvID = containerInvID
		end
	end

	if (parent:GetClass() == "ix_item") then
		local itemID = tonumber(parent.ixItemID)

		if (itemID) then
			refs.ixItemID = itemID
		end
	end

	if (parent.GetNetVar) then
		local propDescId = parent:GetNetVar("propDescId")

		if (isstring(propDescId) and propDescId != "") then
			refs.propDescId = propDescId
		end
	end

	if (parent.GetPersistentID) then
		local persistentID = parent:GetPersistentID()

		if (persistentID and persistentID != "") then
			refs.persistentID = tostring(persistentID)
		end
	end

	local entityName = parent:GetName()

	if (entityName and entityName != "") then
		refs.entityName = entityName
	end

	return refs
end

function ix.spy.BuildAdhereParentSnapshot(parent)
	return ix.spy.CaptureAdhereParentRefs(parent)
end

function ix.spy.SaveAdhereParentData(item, entity, parent)
	if (!item or !item.SetData or !IsValid(entity)) then
		return
	end

	if (!IsValid(parent) or parent:IsWorld()) then
		item:SetData("adhereParent", nil)
		item:SetData("adhereLocalPos", nil)
		item:SetData("adhereLocalAng", nil)

		return
	end

	item:SetData("adhereParent", ix.spy.CaptureAdhereParentRefs(parent))
	item:SetData("adhereLocalPos", snapshotVector(entity:GetLocalPos()))
	item:SetData("adhereLocalAng", snapshotAngle(entity:GetLocalAngles()))
end

local function resolveAdhereParentByPermaPropsID(permaPropsID)
	permaPropsID = tonumber(permaPropsID)

	if (!permaPropsID) then
		return
	end

	for _, ent in ipairs(ents.GetAll()) do
		if (IsValid(ent) and tonumber(ent.PermaProps_ID) == permaPropsID) then
			return ent
		end
	end
end

local function resolveAdhereParentByMapID(mapID)
	mapID = tonumber(mapID)

	if (!mapID or mapID <= 0 or !ents.GetMapCreatedEntity) then
		return
	end

	local ent = ents.GetMapCreatedEntity(mapID)

	if (IsValid(ent)) then
		return ent
	end
end

local function resolveAdhereParentByTeleDoorID(teleDoorID)
	teleDoorID = tostring(teleDoorID or "")

	if (teleDoorID == "") then
		return
	end

	local telePlugin = getTeleDoorPlugin()

	if (telePlugin and telePlugin.FindByTeleId) then
		local ent = telePlugin:FindByTeleId(teleDoorID)

		if (IsValid(ent)) then
			return ent
		end
	end

	for _, ent in ipairs(ents.FindByClass("ix_teledoor")) do
		if (IsValid(ent) and tostring(ent.ixTeleDoorID or "") == teleDoorID) then
			return ent
		end
	end
end

local function resolveAdhereParentByLockTargetID(lockTargetID)
	lockTargetID = tonumber(lockTargetID)

	if (!lockTargetID) then
		return
	end

	local lockPlugin = getLockPlugin()

	if (lockPlugin and lockPlugin.GetDoorFromID) then
		local ent = lockPlugin:GetDoorFromID(lockTargetID)

		if (IsValid(ent)) then
			return ent
		end
	end
end

local function resolveAdhereParentByContainerInvID(containerInvID)
	containerInvID = tonumber(containerInvID)

	if (!containerInvID or containerInvID <= 0) then
		return
	end

	local lockPlugin = getLockPlugin()

	if (lockPlugin and lockPlugin.CONTAINER_CLASSES and lockPlugin.GetContainerInventoryID) then
		for cls in pairs(lockPlugin.CONTAINER_CLASSES) do
			for _, ent in ipairs(ents.FindByClass(cls)) do
				if (IsValid(ent) and lockPlugin:GetContainerInventoryID(ent) == containerInvID) then
					return ent
				end
			end
		end
	end
end

local function resolveAdhereParentByPropDescId(propDescId)
	if (!isstring(propDescId) or propDescId == "") then
		return
	end

	for _, class in ipairs({"prop_physics", "prop_dynamic"}) do
		for _, ent in ipairs(ents.FindByClass(class)) do
			if (IsValid(ent) and ent.GetNetVar and ent:GetNetVar("propDescId") == propDescId) then
				return ent
			end
		end
	end
end

local function resolveAdhereParentByPersistentID(persistentID)
	persistentID = tostring(persistentID or "")

	if (persistentID == "") then
		return
	end

	for _, ent in ipairs(ents.GetAll()) do
		if (IsValid(ent) and ent.GetPersistentID and tostring(ent:GetPersistentID() or "") == persistentID) then
			return ent
		end
	end
end

local function resolveAdhereParentByIxItemID(itemID)
	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	return ix.spy.FindItemEntity(itemID)
end

local function getAdhereSpatialSearchRadius(parentData)
	local class = string.lower(tostring(parentData.class or ""))

	if (class:find("vehicle", 1, true) or class:find("jeep", 1, true) or class:find("airboat", 1, true)) then
		return math.max(ix.spy.ADHERE_PARENT_SEARCH_RADIUS, 256)
	end

	return ix.spy.ADHERE_PARENT_SEARCH_RADIUS
end

local function resolveAdhereParentSpatial(parentData)
	local pos = parentData.pos

	if (!istable(pos)) then
		return
	end

	local target = Vector(tonumber(pos.x) or 0, tonumber(pos.y) or 0, tonumber(pos.z) or 0)
	local class = parentData.class
	local model = tostring(parentData.model or "")
	local entityName = parentData.entityName
	local radius = getAdhereSpatialSearchRadius(parentData)
	local bestEnt
	local bestDist = radius + 1

	for _, ent in ipairs(ents.GetAll()) do
		if (!IsValid(ent) or ent:IsWorld() or ent:IsPlayer()) then
			continue
		end

		if (class and ent:GetClass() != class) then
			continue
		end

		if (model != "" and (ent:GetModel() or "") != model) then
			continue
		end

		if (entityName and entityName != "" and ent:GetName() != entityName) then
			continue
		end

		local dist = ent:GetPos():Distance(target)

		if (dist <= radius and dist < bestDist) then
			bestEnt = ent
			bestDist = dist
		end
	end

	return bestEnt
end

function ix.spy.FindAdhereParentEntity(parentData)
	if (!istable(parentData)) then
		return
	end

	local resolvers = {
		function(data) return resolveAdhereParentByPermaPropsID(data.permaPropsID) end,
		function(data) return resolveAdhereParentByMapID(data.mapID) end,
		function(data) return resolveAdhereParentByTeleDoorID(data.teleDoorID) end,
		function(data) return resolveAdhereParentByLockTargetID(data.lockTargetID) end,
		function(data) return resolveAdhereParentByContainerInvID(data.containerInvID) end,
		function(data) return resolveAdhereParentByIxItemID(data.ixItemID) end,
		function(data) return resolveAdhereParentByPropDescId(data.propDescId) end,
		function(data) return resolveAdhereParentByPersistentID(data.persistentID) end,
		function(data) return resolveAdhereParentSpatial(data) end,
	}

	for _, resolve in ipairs(resolvers) do
		local ent = resolve(parentData)

		if (IsValid(ent)) then
			return ent
		end
	end
end

function ix.spy.RestoreAdheredEntityPlacement(entity, item)
	if (!IsValid(entity) or !item or !item.GetData) then
		return false
	end

	if (!item:GetData("adhered", false)) then
		return true
	end

	local parentData = item:GetData("adhereParent")

	if (!istable(parentData)) then
		ix.spy.FreezeAdheredEntity(entity)
		item.entity = entity

		return true
	end

	local parent = ix.spy.FindAdhereParentEntity(parentData)

	if (!IsValid(parent)) then
		ix.spy.FreezeAdheredEntity(entity)
		item.entity = entity

		return false
	end

	entity:SetParent(parent)
	entity:SetLocalPos(readVector(item:GetData("adhereLocalPos")))
	entity:SetLocalAngles(readAngle(item:GetData("adhereLocalAng")))
	ix.spy.FreezeAdheredEntity(entity)
	item.entity = entity

	return true
end

function ix.spy.ScheduleAdhereRestore(entity, item, attempt)
	attempt = attempt or 0

	if (!IsValid(entity) or !item) then
		return
	end

	if (ix.spy.RestoreAdheredEntityPlacement(entity, item)) then
		return
	end

	if (attempt >= ix.spy.ADHERE_RESTORE_MAX_ATTEMPTS) then
		return
	end

	timer.Simple(0.5, function()
		if (!IsValid(entity) or !item) then
			return
		end

		ix.spy.ScheduleAdhereRestore(entity, item, attempt + 1)
	end)
end

function ix.spy.RestoreAllAdheredItemEntities()
	for _, entity in ipairs(ents.FindByClass("ix_item")) do
		local itemID = entity.ixItemID
		local item = itemID and ix.item.instances[itemID]

		if (!item or !item.GetData or !item:GetData("adhered", false)) then
			continue
		end

		item.entity = entity
		ix.spy.ScheduleAdhereRestore(entity, item, 0)
	end
end

function ix.spy.ApplyAdheredEntityPlacement(entity, item, trace)
	if (!IsValid(entity) or !trace) then
		return false
	end

	local normal = trace.HitNormal
	local pos = trace.HitPos + normal * 0.35
	local ang = ix.spy.GetAdhereAngles(normal)
	local parent = IsValid(trace.Entity) and !trace.Entity:IsWorld() and trace.Entity or nil

	entity:SetPos(pos)
	entity:SetAngles(ang)

	if (IsValid(parent)) then
		entity:SetParent(parent)
	end

	ix.spy.FreezeAdheredEntity(entity)

	if (item) then
		item.entity = entity
		item:SetData("adhered", true)
		item:SetData("adhereMode", ix.spy.ADHERE_MODE_WORLD)
		ix.spy.SaveAdhereParentData(item, entity, parent)
	end

	return true
end

function ix.spy.AdherePlantedDevice(client, item)
	if (!ix.spy.CanAdherePlantedDevice(item, client)) then
		return false, "You cannot adhere that device right now."
	end

	local trace, err = ix.spy.GetAdherePlacementTrace(client)

	if (!trace) then
		return false, err or "Aim at a nearby surface or object."
	end

	if (IsValid(trace.Entity) and trace.Entity:GetClass() == "ix_item") then
		local hostID = tonumber(trace.Entity.ixItemID)
		local hostItem = hostID and ix.item.instances[hostID]

		if (hostItem) then
			return ix.spy.AdhereParasiteDevice(client, item, hostItem)
		end

		return false, "That item cannot conceal a device."
	end

	local bSuccess, transferErr = item:Transfer(nil, nil, nil, client, false, true)

	if (!bSuccess) then
		return false, isstring(transferErr) and transferErr or "Could not remove the device from your inventory."
	end

	local entity = item:Spawn(trace.HitPos, angle_zero)

	if (!IsValid(entity)) then
		return false, "Could not place the device."
	end

	ix.spy.ApplyAdheredEntityPlacement(entity, item, trace)

	if (item.postHooks and item.postHooks.drop) then
		item.postHooks.drop(item, true)
	else
		item:SetData("recording", false)
		ix.spy.SyncListenerState(item)
	end

	item.player = client

	ix.spy.LogSpy(client, "adhere_world", ix.spy.FormatSpyItemRef(item))

	return true
end

hook.Add("OnItemSpawned", "ixSpyAdheredDevice", function(entity)
	local itemID = entity.ixItemID
	local item = itemID and ix.item.instances[itemID]

	if (item and item:GetData("adhered", false) and item:GetData("adhereMode", ix.spy.ADHERE_MODE_WORLD) == ix.spy.ADHERE_MODE_WORLD) then
		ix.spy.ScheduleAdhereRestore(entity, item)
	end
end)

hook.Add("InitPostEntity", "ixSpyAdhereAfterWorldLoad", function()
	timer.Simple(6, ix.spy.RestoreAllAdheredItemEntities)
	timer.Simple(12, ix.spy.RestoreAllAdheredItemEntities)
end)

hook.Add("PostCleanupMap", "ixSpyAdhereAfterCleanup", function()
	timer.Simple(6, ix.spy.RestoreAllAdheredItemEntities)
end)
