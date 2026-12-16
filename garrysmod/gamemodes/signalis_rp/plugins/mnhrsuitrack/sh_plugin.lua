local PLUGIN = PLUGIN

PLUGIN.name = "MNHRSuitRack"
PLUGIN.author = "Haven"
PLUGIN.description = "Adds MNHR suit/rack entities with assisted don/doff interactions."

PLUGIN.rackClass = "ix_mnhr_rack"
PLUGIN.suitClass = "ix_mnhr_suit"
PLUGIN.cargoAttachmentClass = "ix_mnhr_cargo_attachment"
PLUGIN.ammoBearerClass = "ix_mnhr_ammo_bearer"
PLUGIN.rackModel = "models/mnhr_support/mnhr_support.mdl"
PLUGIN.suitModel = "models/mnhr suit/mnhr suit.mdl"
PLUGIN.playerSuitModel = "models/bbls_mnhr/mynah_pm.mdl"
PLUGIN.playerSuitModelVisorDown = "models/pacagma/signalis/mynah/mynah_npc.mdl"

-- Cargo attachment tuning (adjust these directly for fit/behavior tweaks).
PLUGIN.cargoAttachmentGroundModel = "models/misc/signalis_misc_ei_ckitbig/signalis_misc_ei_ckitbig.mdl"
PLUGIN.cargoAttachmentWornModel = "models/misc/signalis_misc_ei_ckitbig/signalis_misc_ei_ckitbig.mdl"
PLUGIN.cargoAttachmentModelScale = .6
PLUGIN.cargoAttachmentOffset = Vector(0, 20, -10)
PLUGIN.cargoAttachmentAngles = Angle(180, 90, 0)
PLUGIN.cargoAttachmentInventoryW = 12
PLUGIN.cargoAttachmentInventoryH = 6
PLUGIN.cargoAttachmentBaseWeight = 50
PLUGIN.cargoAttachmentAssistDuration = 120
PLUGIN.cargoAttachmentDoffTimeout = 30
PLUGIN.cargoAttachmentSoundPrimary = "foley/eli_fall_against_table.wav"
PLUGIN.cargoAttachmentSoundSecondary = "vehicles/crane/crane_magnet_switchon.wav"
PLUGIN.cargoAttachmentSoundDelay = 1
PLUGIN.suitCarryWeight = 150
PLUGIN.suitRadioDefaultFrequency = "122.5"
PLUGIN.suitRadioDefaultChannel = "1"
PLUGIN.cargoAttachmentDropDistance = 150

-- Ammo bearer / Servoshell Munitions Module (same back slot as cargo; cannot be worn together).
PLUGIN.ammoBearerGroundModel = "models/cod_reinforcedcrate.mdl"
PLUGIN.ammoBearerWornModel = "models/cod_reinforcedcrate.mdl"
PLUGIN.ammoBearerModelScale = 1.0
PLUGIN.ammoBearerOffset = Vector(0, 20, -10)
PLUGIN.ammoBearerAngles = Angle(180, 90, 0)
PLUGIN.ammoBearerCapacity = 25000
PLUGIN.ammoBearerEmptyWeight = 50
PLUGIN.ammoBearerAmmoWeightMult = 0.5
PLUGIN.ammoBearerAssistDuration = 120
PLUGIN.ammoBearerDoffTimeout = 30
PLUGIN.ammoBearerDropDistance = 150
PLUGIN.ammoBearerInteractDistance = 150

-- Tank attachment (same back slot; thermofluid storage including granules).
PLUGIN.tankAttachmentClass = "ix_mnhr_tank_attachment"
PLUGIN.tankAttachmentGroundModel = "models/water tank/water tank.mdl"
PLUGIN.tankAttachmentWornModel = "models/water tank/water tank.mdl"
PLUGIN.tankAttachmentModelScale = 0.35
PLUGIN.tankAttachmentOffset = Vector(0, 20, -10)
PLUGIN.tankAttachmentAngles = Angle(180, 90, 0)
PLUGIN.tankAttachmentCapacity = 500
PLUGIN.tankAttachmentEmptyWeight = 40
PLUGIN.tankAttachmentFluidWeightMult = 0.5
PLUGIN.tankAttachmentAssistDuration = 120
PLUGIN.tankAttachmentDoffTimeout = 30
PLUGIN.tankAttachmentDropDistance = 150
PLUGIN.tankAttachmentInteractDistance = 150

-- Stationary tank (world storage only; not wearable).
PLUGIN.stationaryTankClass = "ix_mnhr_stationary_tank"
PLUGIN.stationaryTankModel = "models/water tank/water tank.mdl"
PLUGIN.stationaryTankModelScale = 1.0
PLUGIN.stationaryTankCapacity = 5000
PLUGIN.stationaryTankEmptyWeight = 120
PLUGIN.stationaryTankInteractDistance = 150
PLUGIN.tankSinkFillRange = 200

do
	local cargoInvType = "mnhrCargoAttachment:" .. PLUGIN.cargoAttachmentInventoryW .. "x" .. PLUGIN.cargoAttachmentInventoryH

	if (ix and ix.inventory and ix.inventory.Register) then
		ix.inventory.Register(cargoInvType, PLUGIN.cargoAttachmentInventoryW, PLUGIN.cargoAttachmentInventoryH)
	end
end

function PLUGIN:GetAmmoBearerDef()
	return {
		base = "base_ammocan",
		ammoCapacity = tonumber(self.ammoBearerCapacity) or 25000,
		bulletWeightMultiplier = tonumber(self.ammoBearerAmmoWeightMult) or 0.5,
		keepempty = true,
		weight = tonumber(self.ammoBearerEmptyWeight) or 50
	}
end

function PLUGIN:GetAmmoBearerCapacityForType(ammoType)
	local def = self:GetAmmoBearerDef()
	local capacity = tonumber(self.ammoBearerCapacity) or 25000

	if (ix.itemforge and ix.itemforge.GetAmmoContainerEffectiveCapacity) then
		capacity = ix.itemforge.GetAmmoContainerEffectiveCapacity(def, (isstring(ammoType) and ammoType != "") and ammoType or nil) or capacity
	end

	return math.max(math.floor(tonumber(capacity) or 0), 0)
end

function PLUGIN:GetTankThermoPhases()
	return {"Liquid", "Gas", "Granule", "Volatile"}
end

function PLUGIN:IsMNHRTankEntity(entity)
	if (!IsValid(entity)) then
		return false
	end

	local class = entity:GetClass()

	return class == self.tankAttachmentClass or class == self.stationaryTankClass
end

function PLUGIN:GetTankCapacityForEntity(entity)
	if (IsValid(entity) and entity:GetClass() == self.stationaryTankClass) then
		return tonumber(self.stationaryTankCapacity) or 5000
	end

	return tonumber(self.tankAttachmentCapacity) or 500
end

function PLUGIN:GetTankEmptyWeightForEntity(entity)
	if (IsValid(entity) and entity:GetClass() == self.stationaryTankClass) then
		return tonumber(self.stationaryTankEmptyWeight) or 120
	end

	return tonumber(self.tankAttachmentEmptyWeight) or 40
end

function PLUGIN:GetTankThermoDef(capacity, emptyWeight)
	return {
		isThermoContainer = true,
		base = "base_thermo_container",
		fluidCapacity = tonumber(capacity) or 500,
		canStore = self:GetTankThermoPhases(),
		canPourOut = true,
		isPressurized = false,
		maxPressure = 1,
		weight = tonumber(emptyWeight) or 0
	}
end

ix.config.Add("mnhrAllowNonMNHRTodon", false, "Allow Non-MNHR to Don Suit?", nil, {
	category = "MNHRSuitRack"
})

ix.config.Add("mnhrAllowSAPRDoff", false, "Can SAPR Doff Suit?", nil, {
	category = "MNHRSuitRack"
})

function PLUGIN:GetCharacterClassData(character)
	if (!character) then
		return nil
	end
	local storedClass = character.vars and character.vars.class

	-- Helix persists class as uniqueID (e.g. "replika_sapr"), not a numeric index.
	if (isstring(storedClass) and storedClass != "" and storedClass != "Unknown") then
		local byUniqueID = ix.class.GetClass(storedClass)

		if (istable(byUniqueID)) then
			return byUniqueID
		end

		local asIndex = tonumber(storedClass)

		if (asIndex) then
			local byIndex = ix.class.Get(asIndex)

			if (istable(byIndex)) then
				return byIndex
			end
		end
	end

	if (isnumber(storedClass)) then
		return ix.class.Get(storedClass)
	end

	local resolvedClass = character:GetClass()

	if (isstring(resolvedClass) and resolvedClass != "" and resolvedClass != "0") then
		return ix.class.GetClass(resolvedClass)
	end

	if (isnumber(resolvedClass) and resolvedClass > 0) then
		return ix.class.Get(resolvedClass)
	end

	return nil
end

function PLUGIN:IsSAPRClass(character)
	local classData = self:GetCharacterClassData(character)

	if (!istable(classData)) then
		return false
	end

	if (CLASS_REPLIKA_SAPR != nil and classData.index == CLASS_REPLIKA_SAPR) then
		return true
	end

	return isstring(classData.shortName) and string.upper(classData.shortName) == "SAPR"
end

function PLUGIN:IsWearingAmmoBearer(client)
	if (!IsValid(client)) then
		return false
	end

	if (SERVER) then
		local character = client.GetCharacter and client:GetCharacter() or nil
		return character and character:GetData("mnhrAmmoBearerAttached", false) == true or false
	end

	return client:GetNetVar("mnhrWearingAmmoBearer", false) == true
end

function PLUGIN:IsWearingTankAttachment(client)
	if (!IsValid(client)) then
		return false
	end

	if (SERVER) then
		local character = client.GetCharacter and client:GetCharacter() or nil
		return character and character:GetData("mnhrTankAttached", false) == true or false
	end

	return client:GetNetVar("mnhrWearingTankAttachment", false) == true
end

function PLUGIN:IsBackAttachmentSlotTaken(client)
	if (!IsValid(client)) then
		return false
	end

	if (self:IsWearingAmmoBearer(client) or self:IsWearingTankAttachment(client)) then
		return true
	end

	if (SERVER and self.IsWearingCargoAttachment) then
		return self:IsWearingCargoAttachment(client)
	end

	return client:GetNetVar("mnhrWearingCargoAttachment", false) == true
		or client:GetNetVar("mnhrWearingAmmoBearer", false) == true
		or client:GetNetVar("mnhrWearingTankAttachment", false) == true
end

function PLUGIN:HasPendingBackAttachmentDoff(client)
	if (!IsValid(client)) then
		return false
	end

	return (tonumber(client:GetNetVar("mnhrPendingCargoDoff", 0)) or 0) > CurTime()
		or (tonumber(client:GetNetVar("mnhrPendingAmmoBearerDoff", 0)) or 0) > CurTime()
		or (tonumber(client:GetNetVar("mnhrPendingTankDoff", 0)) or 0) > CurTime()
end

function PLUGIN:CanClientDoffSuit(client, shouldNotify)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (!character) then
		return false
	end

	if (self:IsSAPRClass(character) and ix.config.Get("mnhrAllowSAPRDoff", false) != true) then
		if (shouldNotify == true and IsValid(client)) then
			client:Notify("SAPR units are permanently welded into their servoshell.")
		end

		return false
	end

	return true
end

function PLUGIN:ApplyWeightCapacityPatch()
	if (!ix.weight or !isfunction(ix.weight.BaseWeight)) then
		return
	end

	if (!ix.weight.mnhrOriginalBaseWeight) then
		ix.weight.mnhrOriginalBaseWeight = ix.weight.BaseWeight
	end

	ix.weight.BaseWeight = function(character)
		local base = ix.weight.mnhrOriginalBaseWeight(character)

		if (character and character.GetData and character:GetData("isWearingMNHRSuit", false) == true) then
			local plugin = ix.plugin.Get("mnhrsuitrack")
			base = base + ((plugin and plugin.suitCarryWeight) or 150)
		end

		return base
	end
end

function PLUGIN:InitializedPlugins()
	self:ApplyWeightCapacityPatch()
	self:PatchRadioExtended()

	if (SERVER) then
		util.PrecacheModel(self.rackModel)
		util.PrecacheModel(self.suitModel)
		util.PrecacheModel(self.playerSuitModel)
		util.PrecacheModel(self.playerSuitModelVisorDown)
		util.PrecacheModel(self.cargoAttachmentGroundModel)
		util.PrecacheModel(self.ammoBearerGroundModel)
		util.PrecacheModel(self.tankAttachmentGroundModel)
		util.PrecacheModel(self.stationaryTankModel or self.tankAttachmentGroundModel)
	end

	if (SERVER and self.ApplyCargoWeightPatch) then
		self:ApplyCargoWeightPatch()
	end

	if (SERVER and self.RepairPersistedWorldEntities) then
		self:RepairPersistedWorldEntities()
	end

	if (SERVER and self.MigrateLoadedAmmoBearers) then
		self:MigrateLoadedAmmoBearers()
	end
end

function PLUGIN:PatchRadioExtended()
	if (!ix.chat or !ix.chat.classes or !ix.chat.classes.radio) then
		return
	end

	local radioClass = ix.chat.classes.radio

	if (!radioClass.mnhrOriginalCanHear and isfunction(radioClass.CanHear)) then
		radioClass.mnhrOriginalCanHear = radioClass.CanHear
	end

	if (!radioClass.mnhrOriginalCanHear or radioClass.mnhrSuitPatched) then
		return
	end

	local function HasEnabledRadio(character)
		if (!character or !character.GetInventory) then
			return false
		end

		local inventory = character:GetInventory()
		if (!inventory) then
			return false
		end

		local radios = inventory:GetItemsByUniqueID("handheld_radio", true) or {}
		local radioTypes = {"walkietalkie", "longrange", "duplexradio", "duplexwalkie", "hybridradio", "hybridwalkie"}

		for _, typeID in ipairs(radioTypes) do
			local current = inventory:GetItemsByUniqueID(typeID, true)
			if (#current > 0) then
				for _, item in ipairs(current) do
					radios[#radios + 1] = item
				end
			end
		end

		for _, item in ipairs(radios) do
			if (item and item.GetData and item:GetData("enabled", false)) then
				return true
			end
		end

		return false
	end

	radioClass.CanHear = function(class, speaker, listener, data)
		if (IsValid(speaker) and IsValid(listener)) then
			local speakerChar = speaker.GetCharacter and speaker:GetCharacter() or nil
			local listenerChar = listener.GetCharacter and listener:GetCharacter() or nil
			local isSuitTransmission = istable(data) and data.mnhrSuitRadio == true

			-- Suit-origin transmissions should not be receivable after doff
			-- unless the listener has a real enabled radio item.
			if (isSuitTransmission and speakerChar and listenerChar and listenerChar:GetData("isWearingMNHRSuit", false) != true) then
				if (!HasEnabledRadio(listenerChar)) then
					return false
				end
			end

			if (speakerChar and listenerChar and listenerChar:GetData("isWearingMNHRSuit", false) == true) then
				if (listenerChar:GetData("mnhrSuitRadioPower", true) != true) then
					return class:mnhrOriginalCanHear(speaker, listener, data)
				end

				local speakerFreq = tostring((istable(data) and data.freq) or speakerChar:GetData("mnhrSuitFrequency", speakerChar:GetData("frequency", PLUGIN.suitRadioDefaultFrequency)))
				local speakerChan = tostring((istable(data) and data.chan) or speakerChar:GetData("mnhrSuitChannel", speakerChar:GetData("channel", PLUGIN.suitRadioDefaultChannel)))
				local listenerFreq = tostring(listenerChar:GetData("mnhrSuitFrequency", listenerChar:GetData("frequency", PLUGIN.suitRadioDefaultFrequency)))
				local listenerChan = tostring(listenerChar:GetData("mnhrSuitChannel", listenerChar:GetData("channel", PLUGIN.suitRadioDefaultChannel)))
				local listenerScanning = listenerChar:GetData("mnhrSuitRadioListen", false) == true
				local speakerBroadcasting = data and data.broadcast == true

				local baseRange = (ix.config.Get("chatRange", 280) * ix.config.Get("radioRangeMult", 100))
				local suitRange = baseRange * ix.config.Get("longrangeMult", 2)
				local inRange = listener:GetPos():Distance(speaker:GetPos()) <= suitRange

				local channelMatch = (speakerChan == listenerChan) or listenerScanning or speakerBroadcasting

				if (inRange and speakerFreq == listenerFreq and channelMatch) then
					return true
				end
			end
		end

		return class:mnhrOriginalCanHear(speaker, listener, data)
	end

	radioClass.mnhrSuitPatched = true
end

ix.util.Include("sv_plugin.lua")
ix.util.Include("sv_tank_fluid.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_tank_fluid.lua")
ix.util.Include("sh_commands.lua")
