local PLUGIN = PLUGIN

util.AddNetworkString("ixMNHRTankFluidOpen")
util.AddNetworkString("ixMNHRTankFluidTransfer")
util.AddNetworkString("ixMNHRTankFluidRequest")
util.AddNetworkString("ixMNHRStationaryTankWorldScaleApply")

local function Notify(client, message)
	if (IsValid(client)) then
		client:Notify(message)
	end
end

local function NormalizeSubstanceID(value)
	if (!isstring(value) or value == "") then
		return nil
	end

	value = string.lower(string.Trim(value))

	return (value != "") and value or nil
end

function PLUGIN:NormalizeTankFluid(substance, volume, pressure)
	volume = math.max(tonumber(volume) or 0, 0)
	pressure = tonumber(pressure)
	substance = NormalizeSubstanceID(substance)

	if (volume <= 1e-9 or !substance) then
		return nil, 0, 1
	end

	if (ix.thermo and ix.thermo.GetSubstance and !ix.thermo.GetSubstance(substance)) then
		return nil, 0, 1
	end

	if (pressure == nil or pressure < 0) then
		pressure = 1
	end

	return substance, volume, pressure
end

function PLUGIN:CreateTankThermoStore(def, data, onChange, storeID)
	data = data or {}
	def = def or self:GetTankThermoDef(500, 0)

	local store = {}

	for key, value in pairs(def) do
		store[key] = value
	end

	store.id = tonumber(storeID) or -1
	store.isThermoContainer = true
	store.base = "base_thermo_container"
	store._onChange = onChange

	function store:GetData(key, default)
		local value = data[key]

		if (value == nil) then
			return default
		end

		return value
	end

	function store:SetData(key, value)
		data[key] = value

		if (self._onChange) then
			self._onChange(data)
		end
	end

	return store, data
end

function PLUGIN:SetTankEntityFluid(entity, substance, volume, pressure)
	if (!self:IsMNHRTankEntity(entity)) then
		return
	end

	local capacity = self:GetTankCapacityForEntity(entity)
	substance, volume, pressure = self:NormalizeTankFluid(substance, volume, pressure)
	volume = math.min(volume, capacity)

	if (volume <= 1e-9) then
		substance = nil
		volume = 0
	end

	entity:SetNetVar("mnhrTankSubstance", substance or "")
	entity:SetNetVar("mnhrTankVolume", volume)
	entity:SetNetVar("mnhrTankPressure", pressure or 1)
	entity:SetNetVar("mnhrTankCapacity", capacity)
	entity.mnhrTankSubstance = substance or ""
	entity.mnhrTankVolume = volume
	entity.mnhrTankPressure = pressure or 1
end

function PLUGIN:GetTankEntityFluid(entity)
	if (!IsValid(entity)) then
		return nil, 0, 1
	end

	local substance = entity:GetNetVar("mnhrTankSubstance", entity.mnhrTankSubstance or "")
	local volume = entity:GetNetVar("mnhrTankVolume", entity.mnhrTankVolume or 0)
	local pressure = entity:GetNetVar("mnhrTankPressure", entity.mnhrTankPressure or 1)

	return self:NormalizeTankFluid(substance, volume, pressure)
end

function PLUGIN:InitTankEntityFluid(entity, substance, volume, pressure)
	self:SetTankEntityFluid(entity, substance, volume, pressure)
end

function PLUGIN:SetTankCharacterFluid(character, substance, volume, pressure)
	if (!character) then
		return
	end

	local capacity = tonumber(self.tankAttachmentCapacity) or 500
	substance, volume, pressure = self:NormalizeTankFluid(substance, volume, pressure)
	volume = math.min(volume, capacity)

	if (volume <= 1e-9) then
		substance = nil
		volume = 0
	end

	character:SetData("mnhrTankSubstance", substance)
	character:SetData("mnhrTankVolume", volume)
	character:SetData("mnhrTankPressure", pressure)

	local client = character.GetPlayer and character:GetPlayer() or nil

	if (IsValid(client)) then
		client:SetNetVar("mnhrTankSubstance", substance or "")
		client:SetNetVar("mnhrTankVolume", volume)
		client:SetNetVar("mnhrTankCapacity", capacity)
	end
end

function PLUGIN:GetTankCharacterFluid(character)
	if (!character) then
		return nil, 0, 1
	end

	return self:NormalizeTankFluid(
		character:GetData("mnhrTankSubstance", ""),
		character:GetData("mnhrTankVolume", 0),
		character:GetData("mnhrTankPressure", 1)
	)
end

function PLUGIN:ClearTankCharacterFluid(character)
	if (!character) then
		return
	end

	character:SetData("mnhrTankSubstance", nil)
	character:SetData("mnhrTankVolume", nil)
	character:SetData("mnhrTankPressure", nil)

	local client = character.GetPlayer and character:GetPlayer() or nil

	if (IsValid(client)) then
		client:SetNetVar("mnhrTankSubstance", nil)
		client:SetNetVar("mnhrTankVolume", nil)
		client:SetNetVar("mnhrTankCapacity", nil)
	end
end

function PLUGIN:GetTankCarryWeight(character)
	local empty = tonumber(self.tankAttachmentEmptyWeight) or 40
	local mult = tonumber(self.tankAttachmentFluidWeightMult) or 0.5
	local substance, volume, pressure = self:GetTankCharacterFluid(character)
	local def = self:GetTankThermoDef(self.tankAttachmentCapacity, empty)
	local store = self:CreateTankThermoStore(def, {
		currentlyStored = substance,
		currentVolume = volume,
		pressure = pressure
	})

	local fluidMass = 0

	if (ix.thermo and ix.thermo.GetFluidMassKg) then
		fluidMass = ix.thermo.GetFluidMassKg(store) or 0
	end

	return empty + (fluidMass * mult)
end

function PLUGIN:CanAccessTankEntity(client, entity)
	if (!IsValid(client) or !self:IsMNHRTankEntity(entity)) then
		return false
	end

	local distance = tonumber(self.tankAttachmentInteractDistance) or 150

	if (entity:GetClass() == self.stationaryTankClass) then
		distance = tonumber(self.stationaryTankInteractDistance) or distance
	end

	local origin = client:GetPos()
	local nearest = (entity.NearestPoint and entity:NearestPoint(origin)) or entity:GetPos()

	return origin:Distance(nearest) <= distance
end

function PLUGIN:GetTankEntityStore(entity, persist)
	local substance, volume, pressure = self:GetTankEntityFluid(entity)
	local def = self:GetTankThermoDef(self:GetTankCapacityForEntity(entity), self:GetTankEmptyWeightForEntity(entity))
	local storeID = -(1000000 + (IsValid(entity) and entity:EntIndex() or 0))

	return self:CreateTankThermoStore(def, {
		currentlyStored = substance,
		currentVolume = volume,
		pressure = pressure
	}, persist and function(data)
		if (IsValid(entity)) then
			self:SetTankEntityFluid(entity, data.currentlyStored, data.currentVolume, data.pressure)
		end
	end or nil, storeID)
end

local function CollectThermoItems(inventory, out, seen)
	if (!inventory or !inventory.GetItems) then
		return
	end

	seen = seen or {}
	local invID = inventory.GetID and inventory:GetID() or tostring(inventory)

	if (seen[invID]) then
		return
	end

	seen[invID] = true

	for _, item in pairs(inventory:GetItems() or {}) do
		if (ix.thermo and ix.thermo.IsThermoContainer and ix.thermo.IsThermoContainer(item)) then
			out[#out + 1] = item
		end

		if (item.GetInventory) then
			CollectThermoItems(item:GetInventory(), out, seen)
		end
	end
end

function PLUGIN:GetPlayerThermoContainers(client)
	local out = {}
	local character = IsValid(client) and client:GetCharacter() or nil
	local inventory = character and character.GetInventory and character:GetInventory() or nil

	CollectThermoItems(inventory, out, {})

	return out
end

function PLUGIN:IsClientNearEntity(client, entity, range)
	if (!IsValid(client) or !IsValid(entity)) then
		return false
	end

	range = tonumber(range) or 200
	local origin = client:GetPos()
	local nearest = (entity.NearestPoint and entity:NearestPoint(origin)) or entity:GetPos()

	return origin:Distance(nearest) <= range
end

function PLUGIN:GetWaterSourceCraftPlugin()
	local craft = ix.plugin.Get("ixcraft")

	if (!craft or !craft.IsWaterSourceStation or !craft.GetWaterSourceSubstanceId) then
		return nil
	end

	return craft
end

function PLUGIN:IsWaterSourceEntity(entity)
	if (!IsValid(entity) or !isstring(entity:GetClass()) or entity:GetClass():sub(1, 11) != "ix_station_") then
		return false
	end

	local craft = self:GetWaterSourceCraftPlugin()

	if (!craft) then
		return false
	end

	local meta = entity.GetStationTable and entity:GetStationTable() or nil

	return meta and craft:IsWaterSourceStation(meta) or false
end

function PLUGIN:GetNearbyWaterSourceStations(client, range)
	local out = {}

	if (!IsValid(client)) then
		return out
	end

	range = tonumber(range) or self.tankSinkFillRange or 200
	local craft = self:GetWaterSourceCraftPlugin()

	if (!craft) then
		return out
	end

	for _, entity in ipairs(ents.FindInSphere(client:GetPos(), range)) do
		if (self:IsWaterSourceEntity(entity) and self:IsClientNearEntity(client, entity, range)) then
			out[#out + 1] = entity
		end
	end

	return out
end

function PLUGIN:TankEligibleForWaterFill(entity, substanceID)
	if (!self:IsMNHRTankEntity(entity) or !ix.thermo or !ix.thermo.IsThermoContainer) then
		return false
	end

	local store = self:GetTankEntityStore(entity, false)

	if (!store) then
		return false
	end

	local craft = self:GetWaterSourceCraftPlugin()

	if (craft and craft.ItemEligibleForWaterFill) then
		return craft:ItemEligibleForWaterFill(store, substanceID)
	end

	if (!ix.thermo.ItemCanStoreSubstance(store, substanceID)) then
		return false
	end

	local cap = ix.thermo.GetCapacityLiters(store) or 0
	local cur = ix.thermo.GetCurrentVolume(store) or 0

	if (cap <= 0 or cur >= cap - 1e-6) then
		return false
	end

	local held = ix.thermo.GetStoredSubstanceID(store)

	return !held or held == "" or held == substanceID
end

function PLUGIN:GetNearbyFillableTankEntities(client, substanceID, range)
	local out = {}

	if (!IsValid(client)) then
		return out
	end

	range = tonumber(range) or self.tankSinkFillRange or 200

	for _, entity in ipairs(ents.FindInSphere(client:GetPos(), range)) do
		if (self:IsMNHRTankEntity(entity) and self:IsClientNearEntity(client, entity, range) and self:TankEligibleForWaterFill(entity, substanceID)) then
			out[#out + 1] = entity
		end
	end

	return out
end

function PLUGIN:FillTankFromWaterSource(client, tank, sink, liters, tankRange)
	if (!IsValid(client) or !self:IsMNHRTankEntity(tank)) then
		return false
	end

	local range = tonumber(self.tankSinkFillRange) or 200

	if (!self:IsWaterSourceEntity(sink) or !self:IsClientNearEntity(client, sink, range)) then
		Notify(client, "You are too far from this water source.")
		return false
	end

	tankRange = tonumber(tankRange) or range

	if (!self:IsClientNearEntity(client, tank, tankRange)) then
		Notify(client, "You are too far away.")
		return false
	end

	local craft = self:GetWaterSourceCraftPlugin()

	if (!craft or !ix.thermo) then
		Notify(client, "Fluid storage is unavailable.")
		return false
	end

	local substanceID = craft:GetWaterSourceSubstanceId()

	if (!self:TankEligibleForWaterFill(tank, substanceID)) then
		Notify(client, "This tank cannot take water from that source.")
		return false
	end

	local _, volume, pressure = self:GetTankEntityFluid(tank)
	local capacity = self:GetTankCapacityForEntity(tank)
	local free = math.max(capacity - volume, 0)

	if (free <= 1e-9) then
		Notify(client, "The tank is already full.")
		return false
	end

	if (!liters or liters <= 0) then
		liters = free
	end

	liters = math.min(tonumber(liters) or 0, free)

	if (liters <= 1e-9) then
		Notify(client, "Enter a transfer amount.")
		return false
	end

	self:SetTankEntityFluid(tank, substanceID, volume + liters, pressure)
	self:SaveData()

	return true, liters, substanceID
end

local function FormatSubstanceName(substanceID)
	if (!substanceID or substanceID == "") then
		return "Empty"
	end

	local sub = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(substanceID)
	return (sub and sub.name) or substanceID
end

function PLUGIN:OpenTankFluidAccess(client, entity)
	if (!IsValid(client) or !self:CanAccessTankEntity(client, entity)) then
		Notify(client, "You are too far away.")
		return false
	end

	if (!ix.thermo) then
		Notify(client, "Fluid storage is unavailable.")
		return false
	end

	local substance, volume = self:GetTankEntityFluid(entity)
	local capacity = self:GetTankCapacityForEntity(entity)
	local tankStore = self:GetTankEntityStore(entity, false)
	local fromList = {}
	local toList = {}
	local SOURCE_ITEM = 0
	local SOURCE_SINK = 1

	for _, item in ipairs(self:GetPlayerThermoContainers(client)) do
		if (ix.thermo.PlayerCanOperateItem and !ix.thermo.PlayerCanOperateItem(client, item)) then
			continue
		end

		local itemSub = ix.thermo.GetStoredSubstanceID(item)
		local snapshot = {
			kind = SOURCE_ITEM,
			id = item.id,
			name = item.GetName and item:GetName() or (item.name or item.uniqueID or "Container"),
			volume = ix.thermo.GetCurrentVolume(item) or 0,
			capacity = ix.thermo.GetCapacityLiters(item) or 0,
			substance = itemSub or "",
			substanceName = FormatSubstanceName(itemSub)
		}

		local fromMax = ix.thermo.GetPourTransferLimits(item, tankStore)
		if (fromMax) then
			snapshot.maxLiters = fromMax
			fromList[#fromList + 1] = snapshot
		end

		local toMax = ix.thermo.GetPourTransferLimits(tankStore, item)
		if (toMax) then
			local toSnap = table.Copy(snapshot)
			toSnap.maxLiters = toMax
			toList[#toList + 1] = toSnap
		end
	end

	local craft = self:GetWaterSourceCraftPlugin()
	local sinkRange = tonumber(self.tankSinkFillRange) or 200

	if (craft) then
		local sinkSubstance = craft:GetWaterSourceSubstanceId()

		if (self:TankEligibleForWaterFill(entity, sinkSubstance)) then
			local _, tankVolume = self:GetTankEntityFluid(entity)
			local tankCapacity = self:GetTankCapacityForEntity(entity)
			local free = math.max(tankCapacity - tankVolume, 0)

			if (free > 1e-9) then
				for _, sink in ipairs(self:GetNearbyWaterSourceStations(client, sinkRange)) do
					local meta = sink.GetStationTable and sink:GetStationTable() or nil
					local sinkName = (meta and meta.name) or "Sink"

					fromList[#fromList + 1] = {
						kind = SOURCE_SINK,
						id = sink:EntIndex(),
						name = sinkName,
						volume = free,
						capacity = tankCapacity,
						substance = sinkSubstance,
						substanceName = FormatSubstanceName(sinkSubstance),
						maxLiters = free
					}
				end
			end
		end
	end

	local function writeList(list)
		net.WriteUInt(#list, 16)

		for _, info in ipairs(list) do
			net.WriteUInt(info.kind or SOURCE_ITEM, 8)
			net.WriteUInt(info.id, 32)
			net.WriteString(info.name)
			net.WriteFloat(info.volume)
			net.WriteFloat(info.capacity)
			net.WriteString(info.substance)
			net.WriteString(info.substanceName)
			net.WriteFloat(info.maxLiters or 0)
		end
	end

	net.Start("ixMNHRTankFluidOpen")
		net.WriteEntity(entity)
		net.WriteString(substance or "")
		net.WriteFloat(volume or 0)
		net.WriteFloat(capacity)
		writeList(fromList)
		writeList(toList)
	net.Send(client)

	return true
end

function PLUGIN:TransferTankFluid(client, entity, fromInventory, itemID, liters, kind)
	if (!IsValid(client) or !self:CanAccessTankEntity(client, entity)) then
		Notify(client, "You are too far away.")
		return false
	end

	kind = tonumber(kind) or 0
	itemID = tonumber(itemID)
	liters = tonumber(liters)

	if (kind == 1) then
		if (!fromInventory) then
			Notify(client, "You cannot pour into a water source.")
			return false
		end

		local sink = Entity(itemID)

		if (!IsValid(sink)) then
			Notify(client, "That water source is not available.")
			return false
		end

		local tankRange = tonumber(self.tankAttachmentInteractDistance) or 150

		if (entity:GetClass() == self.stationaryTankClass) then
			tankRange = tonumber(self.stationaryTankInteractDistance) or tankRange
		end

		local ok, moved, substanceID = self:FillTankFromWaterSource(client, entity, sink, liters, tankRange)

		if (!ok) then
			return false
		end

		local sub = substanceID and ix.thermo.GetSubstance(substanceID)
		local name = (sub and sub.name) or "fluid"
		local amountText = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(moved) or string.format("%.2f L", moved)

		Notify(client, string.format("Transferred %s of %s into the tank.", amountText, name))

		return true
	end

	if (!ix.thermo or !ix.thermo.PourThermoIntoTarget) then
		Notify(client, "Fluid storage is unavailable.")
		return false
	end

	if (!itemID) then
		Notify(client, "Choose a fluid container.")
		return false
	end

	local item

	for _, candidate in ipairs(self:GetPlayerThermoContainers(client)) do
		if (candidate.id == itemID) then
			item = candidate
			break
		end
	end

	if (!item) then
		Notify(client, "That container is not available.")
		return false
	end

	if (ix.thermo.PlayerCanOperateItem and !ix.thermo.PlayerCanOperateItem(client, item)) then
		Notify(client, "You cannot use that container.")
		return false
	end

	local tankStore = self:GetTankEntityStore(entity, true)
	local fromItem = fromInventory and item or tankStore
	local toItem = fromInventory and tankStore or item
	local maxLiters = ix.thermo.GetPourTransferLimits(fromItem, toItem)

	if (!maxLiters) then
		Notify(client, "Those containers are not compatible.")
		return false
	end

	if (!liters or liters <= 0) then
		liters = maxLiters
	end

	liters = math.min(liters, maxLiters)

	local ok, moved = ix.thermo.PourThermoIntoTarget(fromItem, toItem, {maxLiters = liters})

	if (!ok or !moved or moved <= 0) then
		Notify(client, "Could not transfer fluid.")
		return false
	end

	local sid = ix.thermo.GetStoredSubstanceID(toItem) or ix.thermo.GetStoredSubstanceID(fromItem)
	local sub = sid and ix.thermo.GetSubstance(sid)
	local name = (sub and sub.name) or "fluid"
	local amountText = ix.thermo.FormatVolume and ix.thermo.FormatVolume(moved) or string.format("%.2f L", moved)
	local direction = fromInventory and "into the tank" or "into your container"

	Notify(client, string.format("Transferred %s of %s %s.", amountText, name, direction))
	self:SaveData()

	if (ix.weight and ix.weight.Update) then
		local character = client:GetCharacter()

		if (character) then
			ix.weight.Update(character)
		end
	end

	return true
end

local function CanRateLimitTankFluid(client)
	if (!IsValid(client)) then
		return false
	end

	if ((client.ixMNHRTankFluidNext or 0) > CurTime()) then
		return false
	end

	client.ixMNHRTankFluidNext = CurTime() + 0.25

	return true
end

net.Receive("ixMNHRTankFluidTransfer", function(_, client)
	if (!CanRateLimitTankFluid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	local entity = net.ReadEntity()
	local fromInventory = net.ReadBool()
	local kind = net.ReadUInt(8)
	local itemID = net.ReadUInt(32)
	local liters = net.ReadFloat()

	plugin:TransferTankFluid(client, entity, fromInventory, itemID, liters, kind)
end)

net.Receive("ixMNHRTankFluidRequest", function(_, client)
	if (!CanRateLimitTankFluid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	plugin:OpenTankFluidAccess(client, net.ReadEntity())
end)
