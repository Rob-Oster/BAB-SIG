local PLUGIN = PLUGIN

util.AddNetworkString("ixMNHRSuitRackNotify")
util.AddNetworkString("ixMNHRForceThirdPersonRefresh")
util.AddNetworkString("ixMNHRCargoWorldScaleApply")
util.AddNetworkString("ixMNHRAmmoBearerWorldScaleApply")
util.AddNetworkString("ixMNHRTankWorldScaleApply")
util.AddNetworkString("ixMNHRAmmoBearerPromptUnpack")
util.AddNetworkString("ixMNHRAmmoBearerUnpack")
util.AddNetworkString("ixMNHRAmmoBearerConsolidate")
util.AddNetworkString("ixMNHRAmmoBearerMenu")
util.AddNetworkString("ixMNHRAmmoBearerWornUnpack")
util.AddNetworkString("ixMNHRAmmoBearerWornConsolidate")

PLUGIN.pendingDoffs = PLUGIN.pendingDoffs or {}
PLUGIN.pendingCargoDoffs = PLUGIN.pendingCargoDoffs or {}
PLUGIN.pendingAmmoBearerDoffs = PLUGIN.pendingAmmoBearerDoffs or {}
PLUGIN.pendingTankDoffs = PLUGIN.pendingTankDoffs or {}

local function Notify(client, message)
	if (IsValid(client)) then
		client:Notify(message)
	end
end

local function NotifyClientTimeout(client, message)
	if (!IsValid(client)) then
		return
	end

	Notify(client, message)

	net.Start("ixMNHRSuitRackNotify")
		net.WriteString(message)
	net.Send(client)
end

local function GetCharacter(client)
	return IsValid(client) and client:GetCharacter() or nil
end

local function ReleaseIfHeld(entity)
	if (!IsValid(entity) or !IsValid(entity.ixHeldOwner)) then
		return
	end

	local owner = entity.ixHeldOwner
	local weapon = IsValid(owner) and owner:GetWeapon("ix_hands") or nil

	if (IsValid(weapon) and isfunction(weapon.DropObject)) then
		weapon:DropObject()
	end
end

-- DropObject/StopMotionController cannot run inside StartTouch/Touch.
local function ConsumeWorldAttachment(entity)
	if (!IsValid(entity)) then
		return
	end

	timer.Simple(0, function()
		if (!IsValid(entity)) then
			return
		end

		ReleaseIfHeld(entity)

		if (IsValid(entity)) then
			entity:Remove()
		end
	end)
end

local function GetClientByCharacterID(charID)
	for _, client in ipairs(player.GetAll()) do
		local character = client:GetCharacter()

		if (character and character:GetID() == charID) then
			return client
		end
	end
end

local function SerializeVector(vec)
	if (!isvector(vec)) then
		return nil
	end

	return {
		x = vec.x,
		y = vec.y,
		z = vec.z
	}
end

local function DeserializeVector(data)
	if (isvector(data)) then
		return data
	end

	if (!istable(data)) then
		return nil
	end

	return Vector(tonumber(data.x) or 0, tonumber(data.y) or 0, tonumber(data.z) or 0)
end

local function PlaySuitActionSound(origin, soundPath)
	if (!isstring(soundPath) or soundPath == "") then
		return
	end

	if (IsValid(origin) and origin.EmitSound) then
		origin:EmitSound(soundPath, 75, 100, 1, CHAN_AUTO)
		return
	end

	if (isvector(origin)) then
		sound.Play(soundPath, origin, 75, 100, 1)
	end
end

local function PlayCargoActionSounds(origin, primary, secondary, delay)
	if (isstring(primary) and primary != "") then
		PlaySuitActionSound(origin, primary)
	end

	if (!isstring(secondary) or secondary == "") then
		return
	end

	timer.Simple(tonumber(delay) or 1, function()
		if (IsValid(origin) or isvector(origin)) then
			PlaySuitActionSound(origin, secondary)
		end
	end)
end

local function IsPersistedErrorModel(model)
	if (!isstring(model) or model == "") then
		return true
	end

	local lower = string.lower(model)

	return lower == "error.mdl" or lower == "models/error.mdl" or string.EndsWith(lower, "/error.mdl")
end

local function SanitizePersistedModel(model, fallback)
	if (IsPersistedErrorModel(model)) then
		return fallback
	end

	return model
end

local function RestorePersistedPhysics(entity, isFrozen)
	if (!IsValid(entity)) then
		return
	end

	if (entity.EnsurePhysics) then
		entity:EnsurePhysics(isFrozen)
		return
	end

	if (entity.ApplyScaledCollision) then
		entity:ApplyScaledCollision(isFrozen)
		return
	end

	entity:PhysicsInit(SOLID_VPHYSICS)
	entity:SetSolid(SOLID_VPHYSICS)
	entity:SetMoveType(MOVETYPE_VPHYSICS)

	local phys = entity:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(isFrozen != true)

		if (isFrozen == true) then
			phys:Sleep()
		else
			phys:Wake()
		end
	end
end

local function SerializeEntityVisualState(entity, fallbackModel)
	local bodygroups = {}
	for _, group in ipairs(entity:GetBodyGroups() or {}) do
		bodygroups[group.id] = entity:GetBodygroup(group.id)
	end

	local submaterials = {}
	local materials = entity:GetMaterials() or {}
	for i = 0, (#materials - 1) do
		local subMaterial = entity:GetSubMaterial(i)
		if (isstring(subMaterial) and subMaterial != "") then
			submaterials[i] = subMaterial
		end
	end

	local clr = entity:GetColor()
	local phys = entity:GetPhysicsObject()

	return {
		model = SanitizePersistedModel(entity:GetModel(), fallbackModel),
		skin = entity:GetSkin() or 0,
		color = {
			r = clr and clr.r or 255,
			g = clr and clr.g or 255,
			b = clr and clr.b or 255,
			a = clr and clr.a or 255
		},
		material = entity:GetMaterial() or "",
		bodygroups = bodygroups,
		submaterials = submaterials,
		isFrozen = IsValid(phys) and !phys:IsMoveable() or false
	}
end

local function ApplySubmaterials(entity, submaterials)
	local materials = entity:GetMaterials() or {}
	for i = 0, (#materials - 1) do
		entity:SetSubMaterial(i, "")
	end

	local data = istable(submaterials) and submaterials or {}
	for index, material in pairs(data) do
		local subIndex = tonumber(index)
		if (subIndex != nil and isstring(material) and material != "") then
			entity:SetSubMaterial(subIndex, material)
		end
	end
end

local function ApplyEntityAppearance(entity, data)
	entity:SetSkin(tonumber(data.skin) or 0)
	entity:SetMaterial(isstring(data.material) and data.material or "")
	entity:SetRenderMode(RENDERMODE_TRANSCOLOR)

	local clr = data.color or {}
	entity:SetColor(Color(
		tonumber(clr.r) or 255,
		tonumber(clr.g) or 255,
		tonumber(clr.b) or 255,
		tonumber(clr.a) or 255
	))

	local groups = istable(data.bodygroups) and data.bodygroups or {}
	for i = 0, (entity:GetNumBodyGroups() - 1) do
		local groupValue = groups[i]

		if (groupValue == nil) then
			groupValue = groups[tostring(i)]
		end

		entity:SetBodygroup(i, tonumber(groupValue) or 0)
	end

	ApplySubmaterials(entity, data.submaterials)
end

local function ApplyEntityVisualState(entity, data, fallbackModel)
	if (!IsValid(entity) or !istable(data)) then
		return
	end

	local model = SanitizePersistedModel(data.model, fallbackModel)

	if (isstring(model) and model != "") then
		entity:SetModel(model)
	end

	ApplyEntityAppearance(entity, data)
	RestorePersistedPhysics(entity, data.isFrozen)
end

local function CopyPersistedBackAttachment(payload)
	if (!istable(payload) or !isstring(payload.type) or payload.type == "") then
		return nil
	end

	local copy = table.Copy(payload)

	if (copy.type == "ammo_bearer") then
		local ammoType = copy.ammoType

		if ((!isstring(ammoType) or ammoType == "") and isstring(copy.storedAmmoType) and copy.storedAmmoType != "") then
			ammoType = copy.storedAmmoType
		end

		copy.rounds, copy.ammoType = PLUGIN:NormalizeAmmoBearerAmmo(copy.rounds, ammoType)
		copy.storedAmmoType = nil
	end

	return copy
end

local function GetPersistedRackContainsSuit(rack)
	if (!IsValid(rack)) then
		return false
	end

	if (isfunction(rack.GetContainsSuit)) then
		return rack:GetContainsSuit() == true
	end

	-- Script-dead racks from a failed entity refresh still keep DT bool 0 (ContainsSuit).
	if (isfunction(rack.GetDTBool)) then
		return rack:GetDTBool(0) == true
	end

	return false
end

local function ReplaceScriptDeadWorldEntity(plugin, entity, class, fallbackModel)
	if (!IsValid(entity) or !isstring(class) or class == "") then
		return nil
	end

	local pos = entity:GetPos()
	local ang = entity:GetAngles()
	local model = SanitizePersistedModel(entity:GetModel(), fallbackModel)
	local frozen = false
	local phys = entity:GetPhysicsObject()

	if (IsValid(phys)) then
		frozen = !phys:IsMoveable()
	end

	local containsSuit = GetPersistedRackContainsSuit(entity)
	local appearance = (entity.GetNetVar and entity:GetNetVar("mnhrSuitAppearance")) or nil
	local backAttachment = entity.mnhrBackAttachment

	entity:Remove()

	local replacement = ents.Create(class)

	if (!IsValid(replacement)) then
		return nil
	end

	replacement:SetPos(pos)
	replacement:SetAngles(ang)

	if (isstring(model) and model != "") then
		replacement:SetModel(model)
	end

	replacement:Spawn()

	if (class == plugin.rackClass) then
		if (isfunction(replacement.SetContainsSuit)) then
			replacement:SetContainsSuit(containsSuit)
		end

		if (istable(appearance)) then
			replacement:SetNetVar("mnhrSuitAppearance", table.Copy(appearance))
		end

		plugin:SetHostBackAttachment(replacement, backAttachment)
	end

	RestorePersistedPhysics(replacement, frozen)

	return replacement
end

local function BuildPersistedEntityRecord(entity, extra, fallbackModel)
	local visual = SerializeEntityVisualState(entity, fallbackModel)
	local record = {
		pos = entity:GetPos(),
		ang = entity:GetAngles(),
		model = visual.model,
		skin = visual.skin,
		color = visual.color,
		material = visual.material,
		bodygroups = visual.bodygroups,
		submaterials = visual.submaterials,
		isFrozen = visual.isFrozen
	}

	if (istable(extra)) then
		for key, value in pairs(extra) do
			record[key] = value
		end
	end

	return record
end

local function CopyAppearance(data)
	if (!istable(data)) then
		return {
			skin = 0,
			material = "",
			color = {r = 255, g = 255, b = 255, a = 255},
			bodygroups = {},
			submaterials = {}
		}
	end

	return {
		skin = tonumber(data.skin) or 0,
		material = isstring(data.material) and data.material or "",
		color = istable(data.color) and {
			r = tonumber(data.color.r) or 255,
			g = tonumber(data.color.g) or 255,
			b = tonumber(data.color.b) or 255,
			a = tonumber(data.color.a) or 255
		} or {r = 255, g = 255, b = 255, a = 255},
		bodygroups = istable(data.bodygroups) and table.Copy(data.bodygroups) or {},
		submaterials = istable(data.submaterials) and table.Copy(data.submaterials) or {}
	}
end

local SAPR_SUIT_SKIN = 5

local function ApplySuitSkinForClass(character, appearance)
	local style = CopyAppearance(appearance)

	if (PLUGIN:IsSAPRClass(character)) then
		style.skin = SAPR_SUIT_SKIN
	end

	return style
end

local function SerializeSuitAppearance(entity)
	local bodygroups = {}
	for _, group in ipairs(entity:GetBodyGroups() or {}) do
		bodygroups[group.id] = entity:GetBodygroup(group.id)
	end

	local clr = entity:GetColor()
	return {
		skin = entity:GetSkin() or 0,
		material = entity:GetMaterial() or "",
		color = {
			r = clr and clr.r or 255,
			g = clr and clr.g or 255,
			b = clr and clr.b or 255,
			a = clr and clr.a or 255
		},
		bodygroups = bodygroups
	}
end

local function ApplySuitAppearanceToEntity(entity, appearance)
	local style = CopyAppearance(appearance)
	entity:SetSkin(style.skin)
	entity:SetMaterial(style.material)
	entity:SetRenderMode(RENDERMODE_TRANSCOLOR)
	entity:SetColor(Color(style.color.r, style.color.g, style.color.b, style.color.a))

	for groupID, groupValue in pairs(style.bodygroups) do
		entity:SetBodygroup(tonumber(groupID) or 0, tonumber(groupValue) or 0)
	end
end

local function ApplySuitAppearanceToPlayer(client, appearance)
	local style = CopyAppearance(appearance)
	client:SetSkin(style.skin)

	for groupID, groupValue in pairs(style.bodygroups) do
		client:SetBodygroup(tonumber(groupID) or 0, tonumber(groupValue) or 0)
	end
end

local function GetInventoryInstance(inventoryID)
	if (inventoryID == nil) then
		return nil
	end

	local key = tonumber(inventoryID) or inventoryID

	if (ix.item and ix.item.inventories) then
		local inventory = ix.item.inventories[key] or ix.item.inventories[tostring(key)]
		if (inventory) then
			return inventory
		end
	end

	if (ix.inventory and ix.inventory.instances) then
		return ix.inventory.instances[key] or ix.inventory.instances[tostring(key)]
	end

	return nil
end

local function GetInventoryWeight(inventory)
	if (!inventory or !inventory.GetItems) then
		return 0
	end

	local total = 0
	for _, item in pairs(inventory:GetItems()) do
		if (item.GetWeight) then
			local weight = item:GetWeight()
			if (weight) then
				total = total + weight
			end
		end
	end

	return total
end

local function EnsureInventorySize(inventory, width, height)
	if (!inventory or !inventory.GetSize or !inventory.SetSize) then
		return
	end

	local curW, curH = inventory:GetSize()
	if (curW != width or curH != height) then
		inventory:SetSize(width, height)
	end
end

function PLUGIN:IsWearingSuit(client)
	local character = GetCharacter(client)

	return character and character:GetData("isWearingMNHRSuit", false) == true or false
end

function PLUGIN:IsWearingCargoAttachment(client)
	local character = GetCharacter(client)

	return character and character:GetData("mnhrCargoAttached", false) == true or false
end

function PLUGIN:GetCargoInventoryID(character)
	if (!character) then
		return nil
	end

	return character:GetData("mnhrCargoInventoryID")
end

function PLUGIN:GetCargoInventory(character)
	local inventoryID = self:GetCargoInventoryID(character)
	return GetInventoryInstance(inventoryID)
end

function PLUGIN:EnsureCargoInventory(character, callback, preferredInventoryID)
	if (!character) then
		if (callback) then
			callback(nil)
		end
		return
	end

	local function finish(inventory)
		if (inventory) then
			EnsureInventorySize(inventory, self.cargoAttachmentInventoryW, self.cargoAttachmentInventoryH)
			character:SetData("mnhrCargoInventoryID", inventory:GetID())
		end

		if (callback) then
			callback(inventory)
		end
	end

	local inventoryID = preferredInventoryID or character:GetData("mnhrCargoInventoryID")
	local inventory = GetInventoryInstance(inventoryID)
	if (inventory) then
		finish(inventory)
		return
	end

	if (inventoryID and ix.inventory and ix.inventory.Restore) then
		ix.inventory.Restore(inventoryID, self.cargoAttachmentInventoryW, self.cargoAttachmentInventoryH, function(restored)
			if (restored) then
				restored.vars.isBag = true
				restored.vars.isContainer = true
				finish(restored)
				return
			end

			ix.inventory.New(0, "mnhrCargoAttachment:" .. self.cargoAttachmentInventoryW .. "x" .. self.cargoAttachmentInventoryH, function(newInventory)
				newInventory.vars.isBag = true
				newInventory.vars.isContainer = true
				finish(newInventory)
			end)
		end)
		return
	end

	ix.inventory.New(0, "mnhrCargoAttachment:" .. self.cargoAttachmentInventoryW .. "x" .. self.cargoAttachmentInventoryH, function(newInventory)
		newInventory.vars.isBag = true
		newInventory.vars.isContainer = true
		finish(newInventory)
	end)
end

function PLUGIN:EnsureCargoEntityInventory(entity, preferredInventoryID, callback)
	if (!IsValid(entity) or entity:GetClass() != self.cargoAttachmentClass) then
		if (callback) then
			callback(nil)
		end
		return
	end

	local function setAndFinish(inventory)
		if (!inventory) then
			if (callback) then
				callback(nil)
			end
			return
		end

		EnsureInventorySize(inventory, self.cargoAttachmentInventoryW, self.cargoAttachmentInventoryH)
		entity:SetNetVar("mnhrCargoInventoryID", inventory:GetID())
		entity.mnhrCargoInventoryID = inventory:GetID()

		if (callback) then
			callback(inventory)
		end
	end

	local existingID = preferredInventoryID or entity:GetNetVar("mnhrCargoInventoryID")
	local existing = GetInventoryInstance(existingID)
	if (existing) then
		setAndFinish(existing)
		return
	end

	if (existingID and ix.inventory and ix.inventory.Restore) then
		ix.inventory.Restore(existingID, self.cargoAttachmentInventoryW, self.cargoAttachmentInventoryH, function(restored)
			if (restored) then
				restored.vars.isBag = true
				restored.vars.isContainer = true
				setAndFinish(restored)
				return
			end

			ix.inventory.New(0, "mnhrCargoAttachment:" .. self.cargoAttachmentInventoryW .. "x" .. self.cargoAttachmentInventoryH, function(newInventory)
				newInventory.vars.isBag = true
				newInventory.vars.isContainer = true
				setAndFinish(newInventory)
			end)
		end)
		return
	end

	ix.inventory.New(0, "mnhrCargoAttachment:" .. self.cargoAttachmentInventoryW .. "x" .. self.cargoAttachmentInventoryH, function(newInventory)
		newInventory.vars.isBag = true
		newInventory.vars.isContainer = true
		setAndFinish(newInventory)
	end)
end

function PLUGIN:FindCargoWearerByInventory(inventory)
	if (!inventory) then
		return nil, nil
	end

	local inventoryID = inventory.GetID and inventory:GetID() or inventory
	inventoryID = tonumber(inventoryID) or inventoryID

	for _, client in ipairs(player.GetAll()) do
		local character = client:GetCharacter()
		if (character and character:GetData("mnhrCargoAttached", false) == true) then
			local cargoInventoryID = character:GetData("mnhrCargoInventoryID")
			if ((tonumber(cargoInventoryID) or cargoInventoryID) == inventoryID) then
				return client, character
			end
		end
	end

	return nil, nil
end

function PLUGIN:RefreshCargoAttachmentVisual(client)
	if (!IsValid(client)) then
		return
	end

	if (IsValid(client.mnhrCargoVisual)) then
		client.mnhrCargoVisual:Remove()
		client.mnhrCargoVisual = nil
	end

	if (!self:IsWearingCargoAttachment(client)) then
		return
	end

	local visual = ents.Create("prop_dynamic")
	if (!IsValid(visual)) then
		return
	end

	visual:SetModel(self.cargoAttachmentWornModel or "models/props_junk/wood_crate001a.mdl")
	visual:SetModelScale(math.Clamp(tonumber(self.cargoAttachmentModelScale) or 1, 0.1, 5), 0)
	visual:SetSolid(SOLID_NONE)
	visual:SetMoveType(MOVETYPE_NONE)
	visual:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	visual:Spawn()
	visual:SetOwner(client)
	visual:SetTransmitWithParent(true)
	visual:AddEffects(EF_PARENT_ANIMATES)

	local pelvis = client:LookupBone("ValveBiped.Bip01_Pelvis")
	if (pelvis and pelvis > -1) then
		visual:FollowBone(client, pelvis)
	else
		visual:SetParent(client)
	end

	visual:SetLocalPos(self.cargoAttachmentOffset or vector_origin)
	visual:SetLocalAngles(self.cargoAttachmentAngles or angle_zero)
	visual:Activate()

	local character = client:GetCharacter()
	if (character) then
		local appearance = character:GetData("mnhrCargoAppearance")
		if (istable(appearance)) then
			ApplyEntityAppearance(visual, appearance)
		end
	end

	client.mnhrCargoVisual = visual
end

function PLUGIN:SetCargoAttachmentState(client, state, inventoryID, appearance)
	local character = GetCharacter(client)
	if (!character) then
		return false
	end

	state = state == true
	character:SetData("mnhrCargoAttached", state)
	client:SetNetVar("mnhrWearingCargoAttachment", state)

	if (state) then
		if (inventoryID) then
			character:SetData("mnhrCargoInventoryID", tonumber(inventoryID) or inventoryID)
		end

		if (istable(appearance)) then
			character:SetData("mnhrCargoAppearance", appearance)
		end
	else
		character:SetData("mnhrCargoAppearance", nil)
		character:SetData("mnhrCargoInventoryID", nil)
		client:SetNetVar("mnhrPendingCargoDoff", nil)
	end

	self:RefreshCargoAttachmentVisual(client)

	-- Re-assert patch right before updating carry in case another plugin
	-- replaced ix.weight.CalculateWeight after startup.
	if (self.ApplyCargoWeightPatch) then
		self:ApplyCargoWeightPatch()
	end

	if (ix.weight and ix.weight.Update) then
		ix.weight.Update(character)
	end

	return true
end

function PLUGIN:OpenCargoEntityInventory(client, entity)
	if (!IsValid(client) or !IsValid(entity) or entity:GetClass() != self.cargoAttachmentClass) then
		return false
	end

	self:EnsureCargoEntityInventory(entity, entity:GetNetVar("mnhrCargoInventoryID"), function(inventory)
		if (!inventory) then
			Notify(client, "The cargo inventory is unavailable.")
			return
		end

		ix.storage.Open(client, inventory, {
			name = "Cargo Attachment",
			entity = entity,
			searchTime = 0,
			bMultipleUsers = true
		})
	end)

	return true
end

function PLUGIN:OpenAttachedCargoInventory(client, target)
	if (!IsValid(client) or !IsValid(target) or !target:IsPlayer()) then
		return false
	end

	if (client == target) then
		Notify(client, "You cannot access your own cargo inventory directly.")
		return false
	end

	local targetChar = target:GetCharacter()
	if (!targetChar or targetChar:GetData("mnhrCargoAttached", false) != true) then
		Notify(client, "No cargo attachment is mounted.")
		return false
	end

	if (!target:Crouching()) then
		Notify(client, "They need to crouch before you can access the cargo inventory.")
		return false
	end

	local inventory = self:GetCargoInventory(targetChar)
	if (!inventory) then
		self:EnsureCargoInventory(targetChar, function(restored)
			if (!restored) then
				Notify(client, "Cargo inventory unavailable.")
				return
			end

			ix.storage.Open(client, restored, {
				name = target:Name() .. "'s Cargo Inventory",
				entity = target,
				searchTime = 0,
				bMultipleUsers = true
			})
		end, targetChar:GetData("mnhrCargoInventoryID"))
		return false
	end

	ix.storage.Open(client, inventory, {
		name = target:Name() .. "'s Cargo Inventory",
		entity = target,
		searchTime = 0,
		bMultipleUsers = true
	})

	return true
end

function PLUGIN:CancelCargoAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.cargoAttachmentClass) then
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrCargoPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrCargoPendingDonUntil", 0)
	if (!IsValid(pendingTarget) or pendingUntil <= CurTime()) then
		return false
	end

	attachment:SetNetVar("mnhrCargoPendingDonTarget", nil)
	attachment:SetNetVar("mnhrCargoPendingDonUntil", 0)

	if (pendingTarget == client) then
		ix.chat.Send(client, "me", "stops attempting to attach the cargo module.")
	else
		ix.chat.Send(client, "me", "prevents the cargo attachment process.")
		Notify(pendingTarget, "Your cargo attachment attempt was interrupted.")
	end

	return true
end

function PLUGIN:BeginCargoAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.cargoAttachmentClass) then
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You must be wearing the MNHR suit first.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(client)) then
		Notify(client, "You already have a back attachment mounted.")
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrCargoPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrCargoPendingDonUntil", 0)
	if (IsValid(pendingTarget) and pendingUntil > CurTime()) then
		Notify(client, "Someone is already being assisted with this module.")
		return false
	end

	attachment:SetNetVar("mnhrCargoPendingDonTarget", client)
	attachment:SetNetVar("mnhrCargoPendingDonUntil", CurTime() + (self.cargoAttachmentAssistDuration or 120))
	ix.chat.Send(client, "me", "begins the process of attaching a piece of equipment to their servoshell. This will be near impossible to do alone.")

	return true
end

function PLUGIN:CompleteCargoAssistDon(assistant, attachment, rackAssisted)
	if (!IsValid(assistant) or !IsValid(attachment) or attachment:GetClass() != self.cargoAttachmentClass) then
		return false
	end

	local target = attachment:GetNetVar("mnhrCargoPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrCargoPendingDonUntil", 0)
	if (!IsValid(target) or pendingUntil <= CurTime()) then
		if (rackAssisted != true) then
			Notify(assistant, "No one currently needs help with this module.")
		end

		return false
	end

	if (assistant == target and rackAssisted != true) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	if (!self:IsWearingSuit(target)) then
		Notify(assistant, "That person is not wearing the MNHR suit.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(target)) then
		Notify(assistant, "That person already has a back attachment mounted.")
		return false
	end

	local targetChar = target:GetCharacter()
	self:EnsureCargoEntityInventory(attachment, attachment:GetNetVar("mnhrCargoInventoryID"), function(inventory)
		if (!IsValid(target) or !targetChar) then
			return
		end

		local inventoryID = inventory and inventory:GetID() or attachment:GetNetVar("mnhrCargoInventoryID")
		local appearance = SerializeEntityVisualState(attachment, self.cargoAttachmentGroundModel)

		self:SetCargoAttachmentState(target, true, inventoryID, appearance)

		if (IsValid(attachment)) then
			attachment:SetNetVar("mnhrCargoPendingDonTarget", nil)
			attachment:SetNetVar("mnhrCargoPendingDonUntil", 0)
			ConsumeWorldAttachment(attachment)
		end

		PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)

		if (rackAssisted == true) then
			ix.chat.Send(target, "me", "braces the cargo module against the servoshell rack and locks it into place.")
		end

		self:SaveData()
	end)

	return true
end

function PLUGIN:BeginPendingCargoDoff(client)
	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the MNHR suit.")
		return false
	end

	if (!self:IsWearingCargoAttachment(client)) then
		Notify(client, "You do not have a cargo attachment mounted.")
		return false
	end

	local character = client:GetCharacter()
	local charID = character:GetID()

	if (self.pendingCargoDoffs[charID] and self.pendingCargoDoffs[charID] > CurTime()) then
		Notify(client, "You are already waiting for assistance.")
		return false
	end

	timer.Remove("ixMNHRCargoDoffTimeout" .. charID)

	local expireTime = CurTime() + (self.cargoAttachmentDoffTimeout or 30)
	self.pendingCargoDoffs[charID] = expireTime
	client:SetNetVar("mnhrPendingCargoDoff", expireTime)
	ix.chat.Send(client, "me", "begins the process of removing the attachment module from their servoshell. Without help, they won't manage this.")

	timer.Create("ixMNHRCargoDoffTimeout" .. charID, self.cargoAttachmentDoffTimeout or 30, 1, function()
		if (!self.pendingCargoDoffs[charID] or self.pendingCargoDoffs[charID] > CurTime()) then
			return
		end

		self.pendingCargoDoffs[charID] = nil
		local target = GetClientByCharacterID(charID)
		if (IsValid(target)) then
			target:SetNetVar("mnhrPendingCargoDoff", nil)
			NotifyClientTimeout(target, "Your assisted cargo-module doff attempt has timed out.")
		end
	end)

	return true
end

function PLUGIN:CompletePendingCargoDoff(assistant, target)
	if (!IsValid(assistant) or !IsValid(target)) then
		return false
	end

	if (assistant == target) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	local targetChar = target:GetCharacter()
	if (!targetChar) then
		return false
	end

	local charID = targetChar:GetID()
	local expires = self.pendingCargoDoffs[charID] or 0
	if (expires <= CurTime()) then
		Notify(assistant, "This module-removal request has expired.")
		target:SetNetVar("mnhrPendingCargoDoff", nil)
		self.pendingCargoDoffs[charID] = nil
		timer.Remove("ixMNHRCargoDoffTimeout" .. charID)
		return false
	end

	if (!self:IsWearingCargoAttachment(target)) then
		Notify(assistant, "That person has no cargo attachment mounted.")
		target:SetNetVar("mnhrPendingCargoDoff", nil)
		self.pendingCargoDoffs[charID] = nil
		timer.Remove("ixMNHRCargoDoffTimeout" .. charID)
		return false
	end

	self.pendingCargoDoffs[charID] = nil
	target:SetNetVar("mnhrPendingCargoDoff", nil)
	timer.Remove("ixMNHRCargoDoffTimeout" .. charID)

	ix.chat.Send(assistant, "me", "successfully assists in the process of removing the attachment module.")

	local inventoryID = targetChar:GetData("mnhrCargoInventoryID")
	local appearance = targetChar:GetData("mnhrCargoAppearance")
	self:SetCargoAttachmentState(target, false)

	local dropDistance = math.Clamp(tonumber(self.cargoAttachmentDropDistance) or 150, 24, 300)
	local eyePos = target:EyePos()
	local eyeAngles = target:EyeAngles()
	local trace = util.TraceLine({
		start = eyePos,
		endpos = eyePos + eyeAngles:Forward() * dropDistance,
		filter = target,
		mask = MASK_SOLID_BRUSHONLY
	})

	local dropPos = (trace.Hit and trace.HitPos + trace.HitNormal * 8) or trace.HitPos or (eyePos + eyeAngles:Forward() * dropDistance)
	local dropAng = Angle(0, eyeAngles.y, 0)
	local attachment = ents.Create(self.cargoAttachmentClass)
	if (IsValid(attachment)) then
		attachment:SetPos(dropPos)
		attachment:SetAngles(dropAng)
		attachment:Spawn()
		self:EnsureCargoEntityInventory(attachment, inventoryID)

		if (istable(appearance)) then
			ApplyEntityVisualState(attachment, appearance, self.cargoAttachmentGroundModel)
		end
	end

	PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)
	self:SaveData()

	return true
end

function PLUGIN:NormalizeAmmoBearerAmmo(rounds, ammoType)
	rounds = math.max(math.floor(tonumber(rounds) or 0), 0)
	ammoType = isstring(ammoType) and ammoType or ""

	if (rounds <= 0) then
		ammoType = ""
	elseif (ix.itemforge and ix.itemforge.NormalizeAmmoType) then
		ammoType = ix.itemforge.NormalizeAmmoType(ammoType) or ammoType
	end

	return rounds, ammoType
end

function PLUGIN:CreateAmmoBearerStore(rounds, ammoType, onChange)
	rounds, ammoType = self:NormalizeAmmoBearerAmmo(rounds, ammoType)

	local data = {
		rounds = rounds,
		storedAmmoType = ammoType != "" and ammoType or nil
	}

	local store = {}

	function store:GetData(key, default)
		local value = data[key]

		if (value == nil) then
			return default
		end

		return value
	end

	function store:SetData(key, value)
		data[key] = value

		if (onChange) then
			onChange(data.rounds, data.storedAmmoType)
		end
	end

	return store
end

function PLUGIN:GetAmmoBearerCarryWeight(rounds, ammoType)
	if (!ix.itemforge or !ix.itemforge.GetAmmoItemWeight) then
		return tonumber(self.ammoBearerEmptyWeight) or 50
	end

	local store = self:CreateAmmoBearerStore(rounds, ammoType)

	return ix.itemforge.GetAmmoItemWeight(store, self:GetAmmoBearerDef()) or 0
end

function PLUGIN:SetAmmoBearerEntityAmmo(entity, rounds, ammoType)
	if (!IsValid(entity) or entity:GetClass() != self.ammoBearerClass) then
		return
	end

	rounds, ammoType = self:NormalizeAmmoBearerAmmo(rounds, ammoType)
	entity:SetNetVar("mnhrAmmoBearerRounds", rounds)
	entity:SetNetVar("mnhrAmmoBearerType", ammoType)
	entity:SetNetVar("mnhrAmmoBearerCapacity", self:GetAmmoBearerCapacityForType(ammoType))
	entity.mnhrAmmoBearerRounds = rounds
	entity.mnhrAmmoBearerType = ammoType
end

function PLUGIN:GetAmmoBearerEntityAmmo(entity)
	if (!IsValid(entity)) then
		return 0, ""
	end

	local rounds = tonumber(entity:GetNetVar("mnhrAmmoBearerRounds", entity.mnhrAmmoBearerRounds or 0)) or 0
	local ammoType = entity:GetNetVar("mnhrAmmoBearerType", entity.mnhrAmmoBearerType or "")

	return self:NormalizeAmmoBearerAmmo(rounds, ammoType)
end

function PLUGIN:InitAmmoBearerEntityAmmo(entity, rounds, ammoType)
	self:SetAmmoBearerEntityAmmo(entity, rounds or 0, ammoType or "")
end

function PLUGIN:SetAmmoBearerCharacterAmmo(character, rounds, ammoType)
	if (!character) then
		return
	end

	rounds, ammoType = self:NormalizeAmmoBearerAmmo(rounds, ammoType)
	character:SetData("mnhrAmmoBearerRounds", rounds)
	character:SetData("mnhrAmmoBearerType", ammoType)
	character:SetData("mnhrAmmoBearerInventoryID", nil)

	local client = character.GetPlayer and character:GetPlayer() or nil

	if (IsValid(client)) then
		client:SetNetVar("mnhrAmmoBearerRounds", rounds)
		client:SetNetVar("mnhrAmmoBearerType", ammoType)
		client:SetNetVar("mnhrAmmoBearerCapacity", self:GetAmmoBearerCapacityForType(ammoType))
	end
end

function PLUGIN:GetAmmoBearerCharacterAmmo(character)
	if (!character) then
		return 0, ""
	end

	local rounds = tonumber(character:GetData("mnhrAmmoBearerRounds", 0)) or 0
	local ammoType = character:GetData("mnhrAmmoBearerType", "")

	return self:NormalizeAmmoBearerAmmo(rounds, ammoType)
end

function PLUGIN:ClearAmmoBearerCharacterAmmo(character)
	if (!character) then
		return
	end

	character:SetData("mnhrAmmoBearerRounds", nil)
	character:SetData("mnhrAmmoBearerType", nil)
	character:SetData("mnhrAmmoBearerInventoryID", nil)

	local client = character.GetPlayer and character:GetPlayer() or nil

	if (IsValid(client)) then
		client:SetNetVar("mnhrAmmoBearerRounds", nil)
		client:SetNetVar("mnhrAmmoBearerType", nil)
		client:SetNetVar("mnhrAmmoBearerCapacity", nil)
	end
end

-- One-shot restore from the old hidden Helix ammocan inventory.
function PLUGIN:MigrateAmmoBearerInventory(inventoryID, callback)
	local function finish(rounds, ammoType)
		if (callback) then
			callback(rounds or 0, ammoType or "")
		end
	end

	if (!inventoryID) then
		finish(0, "")
		return
	end

	local uniqueID = "mnhr_ammo_bearer"

	local function extract(inventory)
		if (!inventory or !inventory.GetItems) then
			finish(0, "")
			return
		end

		local can

		if (inventory.GetItemsByUniqueID) then
			local items = inventory:GetItemsByUniqueID(uniqueID, true)

			if (istable(items) and items[1]) then
				can = items[1]
			end
		end

		if (!can) then
			for _, item in pairs(inventory:GetItems() or {}) do
				if (item.uniqueID == uniqueID) then
					can = item
					break
				end
			end
		end

		if (!can) then
			finish(0, "")
			return
		end

		local rounds = 0
		local ammoType = ""

		if (can.GetData) then
			rounds = math.max(math.floor(tonumber(can:GetData("rounds", 0)) or 0), 0)
			ammoType = can:GetData("storedAmmoType", "") or ""
		elseif (ix.itemforge) then
			local def = self:GetAmmoBearerDef()
			rounds = ix.itemforge.GetItemRoundCount(can, def) or 0
			ammoType = ix.itemforge.GetStoredAmmoType(can, def) or ""
		end

		finish(rounds, ammoType)
	end

	local inventory = GetInventoryInstance(inventoryID)

	if (inventory) then
		extract(inventory)
		return
	end

	if (ix.inventory and ix.inventory.Restore) then
		ix.inventory.Restore(inventoryID, 4, 3, function(restored)
			extract(restored)
		end)

		return
	end

	finish(0, "")
end

function PLUGIN:MigrateLoadedAmmoBearers()
	timer.Simple(0, function()
		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or character:GetData("mnhrAmmoBearerAttached", false) != true) then
				continue
			end

			local existingRounds = character:GetData("mnhrAmmoBearerRounds")
			local inventoryID = character:GetData("mnhrAmmoBearerInventoryID")

			if (existingRounds == nil and inventoryID) then
				self:MigrateAmmoBearerInventory(inventoryID, function(rounds, ammoType)
					if (!IsValid(client) or client:GetCharacter() != character) then
						return
					end

					if (character:GetData("mnhrAmmoBearerAttached", false) == true) then
						self:SetAmmoBearerCharacterAmmo(character, rounds, ammoType)

						if (ix.weight and ix.weight.Update) then
							ix.weight.Update(character)
						end
					end
				end)
			else
				self:SetAmmoBearerCharacterAmmo(character, character:GetData("mnhrAmmoBearerRounds", 0), character:GetData("mnhrAmmoBearerType", ""))
			end
		end
	end)
end

function PLUGIN:CanAccessAmmoBearerEntity(client, entity)
	if (!IsValid(client) or !IsValid(entity) or entity:GetClass() != self.ammoBearerClass) then
		return false
	end

	local distance = tonumber(self.ammoBearerInteractDistance) or 150

	return client:GetPos():Distance(entity:GetPos()) <= distance
end

function PLUGIN:GetAmmoBearerStoreContext(client, entity)
	if (!self:CanAccessAmmoBearerEntity(client, entity)) then
		Notify(client, "You are too far away.")
		return nil
	end

	local rounds, ammoType = self:GetAmmoBearerEntityAmmo(entity)
	local store = self:CreateAmmoBearerStore(rounds, ammoType, function(nextRounds, nextType)
		self:SetAmmoBearerEntityAmmo(entity, nextRounds, nextType)
		self:SaveData()
	end)

	return store, rounds, ammoType
end

function PLUGIN:GetWornAmmoBearerStoreContext(client)
	if (!IsValid(client) or !self:IsWearingAmmoBearer(client)) then
		Notify(client, "No munitions module is mounted.")
		return nil
	end

	local character = client:GetCharacter()

	if (!character) then
		return nil
	end

	local rounds, ammoType = self:GetAmmoBearerCharacterAmmo(character)
	local store = self:CreateAmmoBearerStore(rounds, ammoType, function(nextRounds, nextType)
		self:SetAmmoBearerCharacterAmmo(character, nextRounds, nextType)

		if (ix.weight and ix.weight.Update) then
			ix.weight.Update(character)
		end
	end)

	return store, rounds, ammoType
end

function PLUGIN:PromptAmmoBearerUnpack(client, entity)
	local _, rounds = self:GetAmmoBearerStoreContext(client, entity)

	if (rounds == nil) then
		return false
	end

	if (rounds <= 0) then
		Notify(client, "The munitions module is empty.")
		return false
	end

	net.Start("ixMNHRAmmoBearerPromptUnpack")
		net.WriteEntity(entity)
		net.WriteUInt(rounds, 32)
	net.Send(client)

	return true
end

function PLUGIN:UnpackAmmoBearerAmount(client, entity, requestedAmount)
	if (!ix.itemforge or !ix.itemforge.UnpackAmmoContainerAmount) then
		Notify(client, "Ammo packaging is unavailable.")
		return false
	end

	local store = self:GetAmmoBearerStoreContext(client, entity)

	if (!store) then
		return false
	end

	local ok, result = ix.itemforge.UnpackAmmoContainerAmount(store, self:GetAmmoBearerDef(), client, requestedAmount)

	if (!ok) then
		if (result == "empty") then
			Notify(client, "The munitions module is empty.")
		elseif (result == "range") then
			Notify(client, "Invalid unpack amount.")
		elseif (result == "failed") then
			Notify(client, "Not enough inventory space.")
		elseif (result == "noinv") then
			Notify(client, "You have no inventory.")
		else
			Notify(client, "Could not unpack ammunition.")
		end

		return false
	end

	if (istable(result) and result.added and result.unpacked and result.added < result.unpacked) then
		Notify(client, "Only unpacked " .. tostring(result.added) .. " due to inventory space.")
	end

	return true
end

function PLUGIN:ConsolidateAmmoBearer(client, entity)
	if (!ix.itemforge or !ix.itemforge.ConsolidateAmmoContainer) then
		Notify(client, "Ammo packaging is unavailable.")
		return false
	end

	local store = self:GetAmmoBearerStoreContext(client, entity)

	if (!store) then
		return false
	end

	local ok, result = ix.itemforge.ConsolidateAmmoContainer(store, self:GetAmmoBearerDef(), client)

	if (!ok) then
		if (result == "full") then
			Notify(client, "That ammo container is already full.")
		elseif (result == "nomatch") then
			Notify(client, "You have no matching loose ammo to consolidate.")
		else
			Notify(client, "Could not consolidate ammo.")
		end

		return false
	end

	Notify(client, "Consolidated " .. tostring(result.moved or 0) .. " rounds into the munitions module.")

	return true
end

function PLUGIN:UnpackWornAmmoBearerAmount(client, requestedAmount)
	if (!ix.itemforge or !ix.itemforge.UnpackAmmoContainerAmount) then
		Notify(client, "Ammo packaging is unavailable.")
		return false
	end

	local store = self:GetWornAmmoBearerStoreContext(client)

	if (!store) then
		return false
	end

	local ok, result = ix.itemforge.UnpackAmmoContainerAmount(store, self:GetAmmoBearerDef(), client, requestedAmount)

	if (!ok) then
		if (result == "empty") then
			Notify(client, "The munitions module is empty.")
		elseif (result == "range") then
			Notify(client, "Invalid unpack amount.")
		elseif (result == "failed") then
			Notify(client, "Not enough inventory space.")
		elseif (result == "noinv") then
			Notify(client, "You have no inventory.")
		else
			Notify(client, "Could not unpack ammunition.")
		end

		return false
	end

	if (istable(result) and result.added and result.unpacked and result.added < result.unpacked) then
		Notify(client, "Only unpacked " .. tostring(result.added) .. " due to inventory space.")
	end

	return true
end

function PLUGIN:ConsolidateWornAmmoBearer(client)
	if (!ix.itemforge or !ix.itemforge.ConsolidateAmmoContainer) then
		Notify(client, "Ammo packaging is unavailable.")
		return false
	end

	local store = self:GetWornAmmoBearerStoreContext(client)

	if (!store) then
		return false
	end

	local ok, result = ix.itemforge.ConsolidateAmmoContainer(store, self:GetAmmoBearerDef(), client)

	if (!ok) then
		if (result == "full") then
			Notify(client, "That ammo container is already full.")
		elseif (result == "nomatch") then
			Notify(client, "You have no matching loose ammo to consolidate.")
		else
			Notify(client, "Could not consolidate ammo.")
		end

		return false
	end

	Notify(client, "Consolidated " .. tostring(result.moved or 0) .. " rounds into the munitions module.")

	return true
end

function PLUGIN:OpenWornAmmoBearerMenu(client)
	local _, rounds = self:GetWornAmmoBearerStoreContext(client)

	if (rounds == nil) then
		return false
	end

	net.Start("ixMNHRAmmoBearerMenu")
		net.WriteUInt(rounds, 32)
	net.Send(client)

	return true
end

net.Receive("ixMNHRAmmoBearerUnpack", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	local entity = net.ReadEntity()
	local amount = net.ReadUInt(32)

	plugin:UnpackAmmoBearerAmount(client, entity, amount)
end)

net.Receive("ixMNHRAmmoBearerConsolidate", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	local entity = net.ReadEntity()

	plugin:ConsolidateAmmoBearer(client, entity)
end)

net.Receive("ixMNHRAmmoBearerWornUnpack", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	plugin:UnpackWornAmmoBearerAmount(client, net.ReadUInt(32))
end)

net.Receive("ixMNHRAmmoBearerWornConsolidate", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local plugin = ix.plugin.Get("mnhrsuitrack")

	if (!plugin) then
		return
	end

	plugin:ConsolidateWornAmmoBearer(client)
end)

function PLUGIN:RefreshAmmoBearerVisual(client)
	if (!IsValid(client)) then
		return
	end

	if (IsValid(client.mnhrAmmoBearerVisual)) then
		client.mnhrAmmoBearerVisual:Remove()
		client.mnhrAmmoBearerVisual = nil
	end

	if (!self:IsWearingAmmoBearer(client)) then
		return
	end

	local visual = ents.Create("prop_dynamic")
	if (!IsValid(visual)) then
		return
	end

	visual:SetModel(self.ammoBearerWornModel or "models/cod_reinforcedcrate.mdl")
	visual:SetModelScale(math.Clamp(tonumber(self.ammoBearerModelScale) or 1, 0.1, 5), 0)
	visual:SetSolid(SOLID_NONE)
	visual:SetMoveType(MOVETYPE_NONE)
	visual:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	visual:Spawn()
	visual:SetOwner(client)
	visual:SetTransmitWithParent(true)
	visual:AddEffects(EF_PARENT_ANIMATES)

	local pelvis = client:LookupBone("ValveBiped.Bip01_Pelvis")
	if (pelvis and pelvis > -1) then
		visual:FollowBone(client, pelvis)
	else
		visual:SetParent(client)
	end

	visual:SetLocalPos(self.ammoBearerOffset or vector_origin)
	visual:SetLocalAngles(self.ammoBearerAngles or angle_zero)
	visual:Activate()

	local character = client:GetCharacter()
	if (character) then
		local appearance = character:GetData("mnhrAmmoBearerAppearance")
		if (istable(appearance)) then
			ApplyEntityAppearance(visual, appearance)
		end
	end

	client.mnhrAmmoBearerVisual = visual
end

function PLUGIN:SetAmmoBearerState(client, state, ammoData, appearance)
	local character = GetCharacter(client)
	if (!character) then
		return false
	end

	state = state == true
	character:SetData("mnhrAmmoBearerAttached", state)
	client:SetNetVar("mnhrWearingAmmoBearer", state)

	if (state) then
		self:SetAmmoBearerCharacterAmmo(character, ammoData and ammoData.rounds, ammoData and ammoData.ammoType)

		if (istable(appearance)) then
			character:SetData("mnhrAmmoBearerAppearance", appearance)
		end
	else
		character:SetData("mnhrAmmoBearerAppearance", nil)
		self:ClearAmmoBearerCharacterAmmo(character)
		client:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
	end

	self:RefreshAmmoBearerVisual(client)

	if (self.ApplyCargoWeightPatch) then
		self:ApplyCargoWeightPatch()
	end

	if (ix.weight and ix.weight.Update) then
		ix.weight.Update(character)
	end

	return true
end

function PLUGIN:CancelAmmoBearerAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.ammoBearerClass) then
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrAmmoBearerPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
	if (!IsValid(pendingTarget) or pendingUntil <= CurTime()) then
		return false
	end

	attachment:SetNetVar("mnhrAmmoBearerPendingDonTarget", nil)
	attachment:SetNetVar("mnhrAmmoBearerPendingDonUntil", 0)

	if (pendingTarget == client) then
		ix.chat.Send(client, "me", "stops attempting to attach the munitions module.")
	else
		ix.chat.Send(client, "me", "prevents the munitions module attachment process.")
		Notify(pendingTarget, "Your munitions module attachment attempt was interrupted.")
	end

	return true
end

function PLUGIN:BeginAmmoBearerAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.ammoBearerClass) then
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You must be wearing the MNHR suit first.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(client)) then
		Notify(client, "You already have a back attachment mounted.")
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrAmmoBearerPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
	if (IsValid(pendingTarget) and pendingUntil > CurTime()) then
		Notify(client, "Someone is already being assisted with this module.")
		return false
	end

	attachment:SetNetVar("mnhrAmmoBearerPendingDonTarget", client)
	attachment:SetNetVar("mnhrAmmoBearerPendingDonUntil", CurTime() + (self.ammoBearerAssistDuration or 120))
	ix.chat.Send(client, "me", "begins the process of attaching a piece of equipment to their servoshell. This will be near impossible to do alone.")

	return true
end

function PLUGIN:CompleteAmmoBearerAssistDon(assistant, attachment, rackAssisted)
	if (!IsValid(assistant) or !IsValid(attachment) or attachment:GetClass() != self.ammoBearerClass) then
		return false
	end

	local target = attachment:GetNetVar("mnhrAmmoBearerPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
	if (!IsValid(target) or pendingUntil <= CurTime()) then
		if (rackAssisted != true) then
			Notify(assistant, "No one currently needs help with this module.")
		end

		return false
	end

	if (assistant == target and rackAssisted != true) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	if (!self:IsWearingSuit(target)) then
		Notify(assistant, "That person is not wearing the MNHR suit.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(target)) then
		Notify(assistant, "That person already has a back attachment mounted.")
		return false
	end

	local targetChar = target:GetCharacter()
	if (!targetChar) then
		return false
	end

	local rounds, ammoType = self:GetAmmoBearerEntityAmmo(attachment)
	local appearance = SerializeEntityVisualState(attachment, self.ammoBearerGroundModel)

	self:SetAmmoBearerState(target, true, {
		rounds = rounds,
		ammoType = ammoType
	}, appearance)
	attachment:SetNetVar("mnhrAmmoBearerPendingDonTarget", nil)
	attachment:SetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
	PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)

	if (rackAssisted == true) then
		ix.chat.Send(target, "me", "braces the munitions module against the servoshell rack and locks it into place.")
	end

	ConsumeWorldAttachment(attachment)
	self:SaveData()

	return true
end

function PLUGIN:BeginPendingAmmoBearerDoff(client)
	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the MNHR suit.")
		return false
	end

	if (!self:IsWearingAmmoBearer(client)) then
		Notify(client, "You do not have a munitions module mounted.")
		return false
	end

	local character = client:GetCharacter()
	local charID = character:GetID()

	if (self.pendingAmmoBearerDoffs[charID] and self.pendingAmmoBearerDoffs[charID] > CurTime()) then
		Notify(client, "You are already waiting for assistance.")
		return false
	end

	timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)

	local expireTime = CurTime() + (self.ammoBearerDoffTimeout or 30)
	self.pendingAmmoBearerDoffs[charID] = expireTime
	client:SetNetVar("mnhrPendingAmmoBearerDoff", expireTime)
	ix.chat.Send(client, "me", "begins the process of removing the attachment module from their servoshell. Without help, they won't manage this.")

	timer.Create("ixMNHRAmmoBearerDoffTimeout" .. charID, self.ammoBearerDoffTimeout or 30, 1, function()
		if (!self.pendingAmmoBearerDoffs[charID] or self.pendingAmmoBearerDoffs[charID] > CurTime()) then
			return
		end

		self.pendingAmmoBearerDoffs[charID] = nil
		local target = GetClientByCharacterID(charID)
		if (IsValid(target)) then
			target:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
			NotifyClientTimeout(target, "Your assisted munitions-module doff attempt has timed out.")
		end
	end)

	return true
end

function PLUGIN:CompletePendingAmmoBearerDoff(assistant, target)
	if (!IsValid(assistant) or !IsValid(target)) then
		return false
	end

	if (assistant == target) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	local targetChar = target:GetCharacter()
	if (!targetChar) then
		return false
	end

	local charID = targetChar:GetID()
	local expires = self.pendingAmmoBearerDoffs[charID] or 0
	if (expires <= CurTime()) then
		Notify(assistant, "This module-removal request has expired.")
		target:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
		self.pendingAmmoBearerDoffs[charID] = nil
		timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)
		return false
	end

	if (!self:IsWearingAmmoBearer(target)) then
		Notify(assistant, "That person has no munitions module mounted.")
		target:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
		self.pendingAmmoBearerDoffs[charID] = nil
		timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)
		return false
	end

	self.pendingAmmoBearerDoffs[charID] = nil
	target:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
	timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)

	ix.chat.Send(assistant, "me", "successfully assists in the process of removing the attachment module.")

	local rounds, ammoType = self:GetAmmoBearerCharacterAmmo(targetChar)
	local appearance = targetChar:GetData("mnhrAmmoBearerAppearance")
	self:SetAmmoBearerState(target, false)

	local dropDistance = math.Clamp(tonumber(self.ammoBearerDropDistance) or 150, 24, 300)
	local eyePos = target:EyePos()
	local eyeAngles = target:EyeAngles()
	local trace = util.TraceLine({
		start = eyePos,
		endpos = eyePos + eyeAngles:Forward() * dropDistance,
		filter = target,
		mask = MASK_SOLID_BRUSHONLY
	})

	local dropPos = (trace.Hit and trace.HitPos + trace.HitNormal * 8) or trace.HitPos or (eyePos + eyeAngles:Forward() * dropDistance)
	local dropAng = Angle(0, eyeAngles.y, 0)
	local attachment = ents.Create(self.ammoBearerClass)
	if (IsValid(attachment)) then
		attachment:SetPos(dropPos)
		attachment:SetAngles(dropAng)
		attachment:Spawn()
		self:SetAmmoBearerEntityAmmo(attachment, rounds, ammoType)

		if (istable(appearance)) then
			ApplyEntityVisualState(attachment, appearance, self.ammoBearerGroundModel)
		end
	end

	PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)
	self:SaveData()

	return true
end

function PLUGIN:RefreshTankAttachmentVisual(client)
	if (!IsValid(client)) then
		return
	end

	if (IsValid(client.mnhrTankVisual)) then
		client.mnhrTankVisual:Remove()
		client.mnhrTankVisual = nil
	end

	if (!self:IsWearingTankAttachment(client)) then
		return
	end

	local visual = ents.Create("prop_dynamic")
	if (!IsValid(visual)) then
		return
	end

	visual:SetModel(self.tankAttachmentWornModel or "models/water tank/water tank.mdl")
	visual:SetModelScale(math.Clamp(tonumber(self.tankAttachmentModelScale) or 0.35, 0.1, 5), 0)
	visual:SetSolid(SOLID_NONE)
	visual:SetMoveType(MOVETYPE_NONE)
	visual:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	visual:Spawn()
	visual:SetOwner(client)
	visual:SetTransmitWithParent(true)
	visual:AddEffects(EF_PARENT_ANIMATES)

	local pelvis = client:LookupBone("ValveBiped.Bip01_Pelvis")
	if (pelvis and pelvis > -1) then
		visual:FollowBone(client, pelvis)
	else
		visual:SetParent(client)
	end

	visual:SetLocalPos(self.tankAttachmentOffset or vector_origin)
	visual:SetLocalAngles(self.tankAttachmentAngles or angle_zero)
	visual:Activate()

	local character = client:GetCharacter()
	if (character) then
		local appearance = character:GetData("mnhrTankAppearance")
		if (istable(appearance)) then
			ApplyEntityAppearance(visual, appearance)
		end
	end

	client.mnhrTankVisual = visual
end

function PLUGIN:SetTankAttachmentState(client, state, appearance, fluidData)
	local character = GetCharacter(client)
	if (!character) then
		return false
	end

	state = state == true
	character:SetData("mnhrTankAttached", state)
	client:SetNetVar("mnhrWearingTankAttachment", state)

	if (state) then
		if (istable(appearance)) then
			character:SetData("mnhrTankAppearance", appearance)
		end

		if (istable(fluidData)) then
			self:SetTankCharacterFluid(character, fluidData.substance, fluidData.volume, fluidData.pressure)
		else
			self:SetTankCharacterFluid(character, fluidData, nil, nil)
		end
	else
		character:SetData("mnhrTankAppearance", nil)
		self:ClearTankCharacterFluid(character)
		client:SetNetVar("mnhrPendingTankDoff", nil)
	end

	self:RefreshTankAttachmentVisual(client)

	if (self.ApplyCargoWeightPatch) then
		self:ApplyCargoWeightPatch()
	end

	if (ix.weight and ix.weight.Update) then
		ix.weight.Update(character)
	end

	return true
end

function PLUGIN:CancelTankAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.tankAttachmentClass) then
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrTankPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrTankPendingDonUntil", 0)
	if (!IsValid(pendingTarget) or pendingUntil <= CurTime()) then
		return false
	end

	attachment:SetNetVar("mnhrTankPendingDonTarget", nil)
	attachment:SetNetVar("mnhrTankPendingDonUntil", 0)

	if (pendingTarget == client) then
		ix.chat.Send(client, "me", "stops attempting to attach the tank module.")
	else
		ix.chat.Send(client, "me", "prevents the tank attachment process.")
		Notify(pendingTarget, "Your tank attachment attempt was interrupted.")
	end

	return true
end

function PLUGIN:BeginTankAssistDon(client, attachment)
	if (!IsValid(client) or !IsValid(attachment) or attachment:GetClass() != self.tankAttachmentClass) then
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You must be wearing the MNHR suit first.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(client)) then
		Notify(client, "You already have a back attachment mounted.")
		return false
	end

	local pendingTarget = attachment:GetNetVar("mnhrTankPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrTankPendingDonUntil", 0)
	if (IsValid(pendingTarget) and pendingUntil > CurTime()) then
		Notify(client, "Someone is already being assisted with this module.")
		return false
	end

	attachment:SetNetVar("mnhrTankPendingDonTarget", client)
	attachment:SetNetVar("mnhrTankPendingDonUntil", CurTime() + (self.tankAttachmentAssistDuration or 120))
	ix.chat.Send(client, "me", "begins the process of attaching a piece of equipment to their servoshell. This will be near impossible to do alone.")

	return true
end

function PLUGIN:CompleteTankAssistDon(assistant, attachment, rackAssisted)
	if (!IsValid(assistant) or !IsValid(attachment) or attachment:GetClass() != self.tankAttachmentClass) then
		return false
	end

	local target = attachment:GetNetVar("mnhrTankPendingDonTarget")
	local pendingUntil = attachment:GetNetVar("mnhrTankPendingDonUntil", 0)
	if (!IsValid(target) or pendingUntil <= CurTime()) then
		if (rackAssisted != true) then
			Notify(assistant, "No one currently needs help with this module.")
		end

		return false
	end

	if (assistant == target and rackAssisted != true) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	if (!self:IsWearingSuit(target)) then
		Notify(assistant, "That person is not wearing the MNHR suit.")
		return false
	end

	if (self:IsBackAttachmentSlotTaken(target)) then
		Notify(assistant, "That person already has a back attachment mounted.")
		return false
	end

	local appearance = SerializeEntityVisualState(attachment, self.tankAttachmentGroundModel)
	local substance, volume, pressure = self:GetTankEntityFluid(attachment)
	self:SetTankAttachmentState(target, true, appearance, {
		substance = substance,
		volume = volume,
		pressure = pressure
	})
	attachment:SetNetVar("mnhrTankPendingDonTarget", nil)
	attachment:SetNetVar("mnhrTankPendingDonUntil", 0)
	PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)

	if (rackAssisted == true) then
		ix.chat.Send(target, "me", "braces the tank module against the servoshell rack and locks it into place.")
	end

	ConsumeWorldAttachment(attachment)
	self:SaveData()

	return true
end

function PLUGIN:BeginPendingTankDoff(client)
	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the MNHR suit.")
		return false
	end

	if (!self:IsWearingTankAttachment(client)) then
		Notify(client, "You do not have a tank attachment mounted.")
		return false
	end

	local character = client:GetCharacter()
	local charID = character:GetID()

	if (self.pendingTankDoffs[charID] and self.pendingTankDoffs[charID] > CurTime()) then
		Notify(client, "You are already waiting for assistance.")
		return false
	end

	timer.Remove("ixMNHRTankDoffTimeout" .. charID)

	local expireTime = CurTime() + (self.tankAttachmentDoffTimeout or 30)
	self.pendingTankDoffs[charID] = expireTime
	client:SetNetVar("mnhrPendingTankDoff", expireTime)
	ix.chat.Send(client, "me", "begins the process of removing the attachment module from their servoshell. Without help, they won't manage this.")

	timer.Create("ixMNHRTankDoffTimeout" .. charID, self.tankAttachmentDoffTimeout or 30, 1, function()
		if (!self.pendingTankDoffs[charID] or self.pendingTankDoffs[charID] > CurTime()) then
			return
		end

		self.pendingTankDoffs[charID] = nil
		local target = GetClientByCharacterID(charID)
		if (IsValid(target)) then
			target:SetNetVar("mnhrPendingTankDoff", nil)
			NotifyClientTimeout(target, "Your assisted tank-module doff attempt has timed out.")
		end
	end)

	return true
end

function PLUGIN:CompletePendingTankDoff(assistant, target)
	if (!IsValid(assistant) or !IsValid(target)) then
		return false
	end

	if (assistant == target) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	local targetChar = target:GetCharacter()
	if (!targetChar) then
		return false
	end

	local charID = targetChar:GetID()
	local expires = self.pendingTankDoffs[charID] or 0
	if (expires <= CurTime()) then
		Notify(assistant, "This module-removal request has expired.")
		target:SetNetVar("mnhrPendingTankDoff", nil)
		self.pendingTankDoffs[charID] = nil
		timer.Remove("ixMNHRTankDoffTimeout" .. charID)
		return false
	end

	if (!self:IsWearingTankAttachment(target)) then
		Notify(assistant, "That person has no tank attachment mounted.")
		target:SetNetVar("mnhrPendingTankDoff", nil)
		self.pendingTankDoffs[charID] = nil
		timer.Remove("ixMNHRTankDoffTimeout" .. charID)
		return false
	end

	self.pendingTankDoffs[charID] = nil
	target:SetNetVar("mnhrPendingTankDoff", nil)
	timer.Remove("ixMNHRTankDoffTimeout" .. charID)

	ix.chat.Send(assistant, "me", "successfully assists in the process of removing the attachment module.")

	local appearance = targetChar:GetData("mnhrTankAppearance")
	local substance, volume, pressure = self:GetTankCharacterFluid(targetChar)
	self:SetTankAttachmentState(target, false)

	local dropDistance = math.Clamp(tonumber(self.tankAttachmentDropDistance) or 150, 24, 300)
	local eyePos = target:EyePos()
	local eyeAngles = target:EyeAngles()
	local trace = util.TraceLine({
		start = eyePos,
		endpos = eyePos + eyeAngles:Forward() * dropDistance,
		filter = target,
		mask = MASK_SOLID_BRUSHONLY
	})

	local dropPos = (trace.Hit and trace.HitPos + trace.HitNormal * 8) or trace.HitPos or (eyePos + eyeAngles:Forward() * dropDistance)
	local dropAng = Angle(0, eyeAngles.y, 0)
	local attachment = ents.Create(self.tankAttachmentClass)
	if (IsValid(attachment)) then
		attachment:SetPos(dropPos)
		attachment:SetAngles(dropAng)
		attachment:Spawn()
		self:SetTankEntityFluid(attachment, substance, volume, pressure)

		if (istable(appearance)) then
			ApplyEntityVisualState(attachment, appearance, self.tankAttachmentGroundModel)
		end
	end

	PlayCargoActionSounds(target, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)
	self:SaveData()

	return true
end

function PLUGIN:CanClientDonSuit(client, shouldNotify)
	local character = GetCharacter(client)
	if (!character) then
		return false
	end

	if (ix.config.Get("mnhrAllowNonMNHRTodon", false) == true) then
		return true
	end

	local classData = self:GetCharacterClassData(character)
	local isAllowedClass = false

	if (istable(classData)) then
		if (CLASS_REPLIKA_MNHR != nil and classData.index == CLASS_REPLIKA_MNHR) then
			isAllowedClass = true
		elseif (CLASS_REPLIKA_SAPR != nil and classData.index == CLASS_REPLIKA_SAPR) then
			isAllowedClass = true
		elseif (isstring(classData.shortName)) then
			local shortName = string.upper(classData.shortName)
			isAllowedClass = shortName == "MNHR" or shortName == "SAPR"
		end
	end

	local isReplikaFaction = true
	if (isnumber(FACTION_REPLIKA) and istable(classData)) then
		isReplikaFaction = classData.faction == FACTION_REPLIKA
	end

	local allowed = isAllowedClass and isReplikaFaction
	if (!allowed and shouldNotify == true) then
		Notify(client, "Only MNHR or SAPR Replika may don this suit.")
	end

	return allowed
end

function PLUGIN:ApplyWearModel(client)
	local character = GetCharacter(client)

	if (!character) then
		return false
	end

	local wearing = character:GetData("isWearingMNHRSuit", false) == true
	local oldModel = character:GetData("oldModelMNHRSuit")
	local visorDown = client:GetNetVar("mnhrSuitVisorDown", false) == true
	local desiredSuitModel = (visorDown and self.playerSuitModelVisorDown) or self.playerSuitModel

	if (wearing) then
		if (!isstring(oldModel) or oldModel == "") then
			character:SetData("oldModelMNHRSuit", character:GetModel() or client:GetModel())
		end

		if (character:GetModel() != desiredSuitModel) then
			character:SetModel(desiredSuitModel)
		end
		if (client:GetModel() != desiredSuitModel) then
			client:SetModel(desiredSuitModel)
		end

		local suitAppearance = ApplySuitSkinForClass(character, character:GetData("mnhrSuitAppearance", {}))
		character:SetData("mnhrSuitAppearance", suitAppearance)
		ApplySuitAppearanceToPlayer(client, suitAppearance)

		if (PLUGIN:IsSAPRClass(character)) then
			client:SetSkin(SAPR_SUIT_SKIN)
		end

		for i = 0, (client:GetNumBodyGroups() - 1) do
			if (suitAppearance.bodygroups and suitAppearance.bodygroups[i] == nil) then
				client:SetBodygroup(i, 0)
			end
		end
	else
		if (isstring(oldModel) and oldModel != "" and character:GetModel() != oldModel) then
			character:SetModel(oldModel)
		end
		if (isstring(oldModel) and oldModel != "" and client:GetModel() != oldModel) then
			client:SetModel(oldModel)
		end

		local oldSkin = character:GetData("oldSkinMNHRSuit")
		if (isnumber(oldSkin)) then
			client:SetSkin(oldSkin)
		else
			client:SetSkin(tonumber(character:GetData("skin", 0)) or 0)
		end

		local oldGroups = character:GetData("oldGroupsMNHRSuit")

		if (istable(oldGroups) and !table.IsEmpty(oldGroups)) then
			for i = 0, (client:GetNumBodyGroups() - 1) do
				client:SetBodygroup(i, tonumber(oldGroups[i]) or 0)
			end
		else
			local groups = character:GetData("groups", {})

			for index, value in pairs(groups) do
				client:SetBodygroup(tonumber(index) or 0, tonumber(value) or 0)
			end
		end

		local oldViewOffset = DeserializeVector(character:GetData("oldViewOffsetMNHRSuit"))
		local oldViewOffsetDucked = DeserializeVector(character:GetData("oldViewOffsetDuckedMNHRSuit"))
		local oldHullMins = DeserializeVector(character:GetData("oldHullMinsMNHRSuit"))
		local oldHullMaxs = DeserializeVector(character:GetData("oldHullMaxsMNHRSuit"))
		local oldHullDuckMins = DeserializeVector(character:GetData("oldHullDuckMinsMNHRSuit"))
		local oldHullDuckMaxs = DeserializeVector(character:GetData("oldHullDuckMaxsMNHRSuit"))

		if (oldViewOffset) then
			client:SetViewOffset(oldViewOffset)
		end

		if (oldViewOffsetDucked) then
			client:SetViewOffsetDucked(oldViewOffsetDucked)
		end

		if (oldHullMins and oldHullMaxs) then
			client:SetHull(oldHullMins, oldHullMaxs)
		end

		if (oldHullDuckMins and oldHullDuckMaxs) then
			client:SetHullDuck(oldHullDuckMins, oldHullDuckMaxs)
		end

		character:SetData("oldModelMNHRSuit", nil)
		character:SetData("oldSkinMNHRSuit", nil)
		character:SetData("oldGroupsMNHRSuit", nil)
		character:SetData("oldViewOffsetMNHRSuit", nil)
		character:SetData("oldViewOffsetDuckedMNHRSuit", nil)
		character:SetData("oldHullMinsMNHRSuit", nil)
		character:SetData("oldHullMaxsMNHRSuit", nil)
		character:SetData("oldHullDuckMinsMNHRSuit", nil)
		character:SetData("oldHullDuckMaxsMNHRSuit", nil)
	end

	client:SetNetVar("mnhrWearingSuit", wearing)
	client:SetupHands()

	return true
end

function PLUGIN:QueueWearModelRefresh(client)
	if (!IsValid(client)) then
		return
	end

	local refreshID = "ixMNHRWearRefresh" .. client:EntIndex()
	timer.Remove(refreshID)

	-- Immediate + short delayed passes smooth out model/camera replication hiccups.
	self:ApplyWearModel(client)
	net.Start("ixMNHRForceThirdPersonRefresh")
	net.Send(client)
	timer.Create(refreshID, 0.12, 3, function()
		if (!IsValid(client)) then
			timer.Remove(refreshID)
			return
		end

		self:ApplyWearModel(client)
	end)
end

function PLUGIN:ToggleSuitVisor(client)
	local character = GetCharacter(client)
	if (!character) then
		return false
	end

	if (character:GetData("isWearingMNHRSuit", false) != true) then
		Notify(client, "You must be wearing the MNHR suit to toggle the visor.")
		return false
	end

	local visorDown = !(client:GetNetVar("mnhrSuitVisorDown", false) == true)
	client:SetNetVar("mnhrSuitVisorDown", visorDown)
	self:QueueWearModelRefresh(client)
	Notify(client, visorDown and "MNHR suit visor lowered." or "MNHR suit visor raised.")

	return true
end

function PLUGIN:ApplySAPRChargenData(character)
	if (!character or !self:IsSAPRClass(character)) then
		return false
	end

	character:SetData("skin", SAPR_SUIT_SKIN)
	character:SetData("isWearingMNHRSuit", true)
	character:SetData("mnhrSuitAppearance", ApplySuitSkinForClass(character, {}))
	character:Save()

	return true
end

function PLUGIN:SetWearingSuit(client, state, suitAppearance)
	local character = GetCharacter(client)

	if (!character) then
		return false
	end

	state = state == true

	if (!state and !self:CanClientDoffSuit(client, true)) then
		return false
	end

	if (state and !character:GetData("isWearingMNHRSuit", false)) then
		client:SetNetVar("mnhrSuitVisorDown", false)
		character:SetData("oldModelMNHRSuit", character:GetModel() or client:GetModel())
		character:SetData("oldSkinMNHRSuit", client:GetSkin() or 0)
		local oldGroups = {}
		for i = 0, (client:GetNumBodyGroups() - 1) do
			oldGroups[i] = client:GetBodygroup(i)
		end
		character:SetData("oldGroupsMNHRSuit", oldGroups)
		character:SetData("oldViewOffsetMNHRSuit", SerializeVector(client:GetViewOffset()))
		character:SetData("oldViewOffsetDuckedMNHRSuit", SerializeVector(client:GetViewOffsetDucked()))

		local hullMins, hullMaxs = client:GetHull()
		local hullDuckMins, hullDuckMaxs = client:GetHullDuck()
		character:SetData("oldHullMinsMNHRSuit", SerializeVector(hullMins))
		character:SetData("oldHullMaxsMNHRSuit", SerializeVector(hullMaxs))
		character:SetData("oldHullDuckMinsMNHRSuit", SerializeVector(hullDuckMins))
		character:SetData("oldHullDuckMaxsMNHRSuit", SerializeVector(hullDuckMaxs))

		local fallbackFrequency = character:GetData("frequency", self.suitRadioDefaultFrequency or "100.0")
		local fallbackChannel = character:GetData("channel", self.suitRadioDefaultChannel or "1")

		if (!character:GetData("mnhrSuitFrequency")) then
			character:SetData("mnhrSuitFrequency", fallbackFrequency)
		end

		if (!character:GetData("mnhrSuitChannel")) then
			character:SetData("mnhrSuitChannel", fallbackChannel)
		end

		if (character:GetData("mnhrSuitRadioPower", nil) == nil) then
			character:SetData("mnhrSuitRadioPower", true)
		end
	end

	if (state) then
		character:SetData("mnhrSuitAppearance", ApplySuitSkinForClass(character, suitAppearance or character:GetData("mnhrSuitAppearance", {})))
	else
		client:SetNetVar("mnhrSuitVisorDown", false)
	end

	character:SetData("isWearingMNHRSuit", state)
	self:QueueWearModelRefresh(client)

	return true
end

function PLUGIN:CanUseSuitRadio(client)
	local character = GetCharacter(client)

	if (!character) then
		return false, "No active character."
	end

	if (character:GetData("isWearingMNHRSuit", false) != true) then
		return false, "You must be wearing the MNHR suit to use suit radio controls."
	end

	if (character:GetData("mnhrSuitRadioPower", true) != true) then
		return false, "Suit radio is powered off."
	end

	return true, character
end

function PLUGIN:ApplyCargoWeightPatch()
	if (!SERVER or !ix.weight or !isfunction(ix.weight.CalculateWeight)) then
		return
	end

	-- If our wrapper is currently active, no work needed.
	if (ix.weight.mnhrCargoCalculateWeight and ix.weight.CalculateWeight == ix.weight.mnhrCargoCalculateWeight) then
		return
	end

	-- Capture whichever CalculateWeight is currently active so we can safely
	-- layer cargo mass on top without breaking other plugin logic.
	ix.weight.mnhrOriginalCalculateWeight = ix.weight.CalculateWeight

	local wrapped = function(character)
		local weight = ix.weight.mnhrOriginalCalculateWeight(character)
		if (!character or !character.GetData) then
			return weight
		end

		local plugin = ix.plugin.Get("mnhrsuitrack")
		if (!plugin) then
			return weight
		end

		if (character:GetData("mnhrCargoAttached", false) == true) then
			weight = weight + (tonumber(plugin.cargoAttachmentBaseWeight) or 50)

			local inventory = plugin:GetCargoInventory(character)
			if (inventory) then
				weight = weight + GetInventoryWeight(inventory)
			end
		end

		if (character:GetData("mnhrAmmoBearerAttached", false) == true) then
			local rounds, ammoType = plugin:GetAmmoBearerCharacterAmmo(character)
			weight = weight + (plugin:GetAmmoBearerCarryWeight(rounds, ammoType) or 0)
		end

		if (character:GetData("mnhrTankAttached", false) == true) then
			weight = weight + (plugin:GetTankCarryWeight(character) or 0)
		end

		return weight
	end

	ix.weight.mnhrCargoCalculateWeight = wrapped
	ix.weight.CalculateWeight = wrapped
	ix.weight.mnhrCargoPatched = true
end

function PLUGIN:ToggleSuitRadioPower(client)
	local character = GetCharacter(client)

	if (!character) then
		return false
	end

	if (character:GetData("isWearingMNHRSuit", false) != true) then
		Notify(client, "You must be wearing the MNHR suit to control suit radio power.")
		return false
	end

	local newState = !character:GetData("mnhrSuitRadioPower", true)
	character:SetData("mnhrSuitRadioPower", newState)

	if (!newState) then
		character:SetData("mnhrSuitRadioListen", false)
		character:SetData("mnhrSuitRadioBroadcast", false)
	end

	Notify(client, newState and "Suit radio power ON." or "Suit radio power OFF.")
	return true
end

function PLUGIN:SetSuitRadioFrequency(client, frequency)
	local canUse, characterOrReason = self:CanUseSuitRadio(client)

	if (!canUse) then
		Notify(client, characterOrReason)
		return false
	end

	local character = characterOrReason
	local normalized = tostring(frequency or ""):gsub("%s+", "")

	if (normalized:find("^%d%d%d%.%d$") == nil) then
		Notify(client, "Invalid frequency format. Use ###.# (example: 123.4).")
		return false
	end

	character:SetData("mnhrSuitFrequency", normalized)
	Notify(client, string.format("Suit radio frequency set to %s MHz.", normalized))

	return true
end

function PLUGIN:SetSuitRadioChannel(client, channel)
	local canUse, characterOrReason = self:CanUseSuitRadio(client)

	if (!canUse) then
		Notify(client, characterOrReason)
		return false
	end

	local character = characterOrReason
	local channelString = tostring(channel or "")

	if (channelString != "1" and channelString != "2" and channelString != "3" and channelString != "4") then
		Notify(client, "Channel must be 1, 2, 3, or 4.")
		return false
	end

	character:SetData("mnhrSuitChannel", channelString)
	Notify(client, string.format("Suit radio channel set to %s.", channelString))

	return true
end

function PLUGIN:ToggleSuitRadioListen(client)
	local canUse, characterOrReason = self:CanUseSuitRadio(client)

	if (!canUse) then
		Notify(client, characterOrReason)
		return false
	end

	local character = characterOrReason
	local newState = !character:GetData("mnhrSuitRadioListen", false)
	character:SetData("mnhrSuitRadioListen", newState)

	if (newState) then
		Notify(client, "Suit radio listen mode enabled (all channels on this frequency).")
	else
		Notify(client, "Suit radio listen mode disabled.")
	end

	return true
end

function PLUGIN:ToggleSuitRadioBroadcast(client)
	local canUse, characterOrReason = self:CanUseSuitRadio(client)

	if (!canUse) then
		Notify(client, characterOrReason)
		return false
	end

	local character = characterOrReason
	local newState = !character:GetData("mnhrSuitRadioBroadcast", false)
	character:SetData("mnhrSuitRadioBroadcast", newState)

	if (newState) then
		Notify(client, "Suit radio broadcast mode enabled (all channels).")
	else
		Notify(client, "Suit radio broadcast mode disabled.")
	end

	return true
end

function PLUGIN:TransmitSuitRadio(client, chatClass, message)
	local canUse, characterOrReason = self:CanUseSuitRadio(client)

	if (!canUse) then
		Notify(client, characterOrReason)
		return false
	end

	if (!isstring(message) or message:find("%S") == nil) then
		return false
	end

	local character = characterOrReason
	local freq = character:GetData("mnhrSuitFrequency", character:GetData("frequency", self.suitRadioDefaultFrequency or "100.0"))
	local chan = character:GetData("mnhrSuitChannel", character:GetData("channel", self.suitRadioDefaultChannel or "1"))
	local callsign = character:GetData("callsign", client:Name())
	local broadcast = character:GetData("mnhrSuitRadioBroadcast", false) == true

	ix.chat.Send(client, chatClass, message, nil, nil, {
		repeater = false,
		broadcast = broadcast,
		callsign = callsign,
		mnhrSuitRadio = true,
		walkie = false,
		lrange = true,
		freq = freq,
		chan = chan
	})

	local eavesdropClass = "radio_eavesdrop"
	if (chatClass == "radio_yell") then
		eavesdropClass = "radio_eavesdrop_yell"
	elseif (chatClass == "radio_whisper") then
		eavesdropClass = "radio_eavesdrop_whisper"
	end

	ix.chat.Send(client, eavesdropClass, message, nil, nil, {
		quiet = false,
		walkie = false
	})

	return true
end

function PLUGIN:CancelSuitAssistDon(client, suit)
	if (!IsValid(client) or !IsValid(suit) or suit:GetClass() != self.suitClass) then
		return false
	end

	local pendingTarget = suit:GetNetVar("mnhrPendingDonTarget")
	local pendingUntil = suit:GetNetVar("mnhrPendingDonUntil", 0)

	if (!IsValid(pendingTarget) or pendingUntil <= CurTime()) then
		return false
	end

	suit:SetNetVar("mnhrPendingDonTarget", nil)
	suit:SetNetVar("mnhrPendingDonUntil", 0)

	if (pendingTarget == client) then
		ix.chat.Send(client, "me", "stops attempting to don the MNHR suit.")
	else
		ix.chat.Send(client, "me", "prevents the attempt to don the MNHR suit.")

		if (IsValid(pendingTarget)) then
			Notify(pendingTarget, "Your assisted don attempt was interrupted.")
		end
	end

	return true
end

function PLUGIN:SpawnSuitAt(position, angles, withImmunity)
	local entity = ents.Create(self.suitClass)

	if (!IsValid(entity)) then
		return nil
	end

	entity:SetPos(position)
	entity:SetAngles(angles or angle_zero)
	entity:Spawn()

	if (withImmunity) then
		entity:SetImmuneUntil(CurTime() + 5)
	end

	return entity
end

function PLUGIN:SetHostBackAttachment(entity, payload)
	if (!IsValid(entity)) then
		return false
	end

	if (istable(payload) and isstring(payload.type) and payload.type != "") then
		entity.mnhrBackAttachment = table.Copy(payload)
		entity:SetNetVar("mnhrBackAttachmentPresent", true)
	else
		entity.mnhrBackAttachment = nil
		entity:SetNetVar("mnhrBackAttachmentPresent", false)
	end

	return true
end

function PLUGIN:GetHostBackAttachment(entity)
	if (!IsValid(entity) or !istable(entity.mnhrBackAttachment)) then
		return nil
	end

	return table.Copy(entity.mnhrBackAttachment)
end

function PLUGIN:HasHostBackAttachment(entity)
	return IsValid(entity) and entity:GetNetVar("mnhrBackAttachmentPresent", false) == true and istable(entity.mnhrBackAttachment)
end

function PLUGIN:CaptureCharacterBackAttachment(client)
	local character = GetCharacter(client)

	if (!character) then
		return nil
	end

	if (self:IsWearingCargoAttachment(client)) then
		local appearance = character:GetData("mnhrCargoAppearance")

		return {
			type = "cargo",
			inventoryID = character:GetData("mnhrCargoInventoryID"),
			appearance = istable(appearance) and table.Copy(appearance) or nil
		}
	end

	if (self:IsWearingAmmoBearer(client)) then
		local rounds, ammoType = self:GetAmmoBearerCharacterAmmo(character)
		local appearance = character:GetData("mnhrAmmoBearerAppearance")

		return {
			type = "ammo_bearer",
			rounds = rounds,
			ammoType = ammoType,
			appearance = istable(appearance) and table.Copy(appearance) or nil
		}
	end

	if (self:IsWearingTankAttachment(client)) then
		local substance, volume, pressure = self:GetTankCharacterFluid(character)
		local appearance = character:GetData("mnhrTankAppearance")

		return {
			type = "tank",
			substance = substance,
			volume = volume,
			pressure = pressure,
			appearance = istable(appearance) and table.Copy(appearance) or nil
		}
	end
end

function PLUGIN:ClearPendingAttachmentDoffs(client)
	local character = GetCharacter(client)

	if (!character) then
		return
	end

	local charID = character:GetID()

	self.pendingCargoDoffs[charID] = nil
	self.pendingAmmoBearerDoffs[charID] = nil
	self.pendingTankDoffs[charID] = nil
	timer.Remove("ixMNHRCargoDoffTimeout" .. charID)
	timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)
	timer.Remove("ixMNHRTankDoffTimeout" .. charID)

	if (IsValid(client)) then
		client:SetNetVar("mnhrPendingCargoDoff", nil)
		client:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
		client:SetNetVar("mnhrPendingTankDoff", nil)
	end
end

function PLUGIN:ClearCharacterBackAttachment(client)
	if (self:IsWearingCargoAttachment(client)) then
		self:SetCargoAttachmentState(client, false)
	elseif (self:IsWearingAmmoBearer(client)) then
		self:SetAmmoBearerState(client, false)
	elseif (self:IsWearingTankAttachment(client)) then
		self:SetTankAttachmentState(client, false)
	end

	self:ClearPendingAttachmentDoffs(client)
end

function PLUGIN:ApplyStoredBackAttachmentToCharacter(client, payload)
	if (!IsValid(client) or !istable(payload) or !isstring(payload.type)) then
		return false
	end

	if (self:IsBackAttachmentSlotTaken(client)) then
		return false
	end

	if (payload.type == "cargo") then
		return self:SetCargoAttachmentState(client, true, payload.inventoryID, payload.appearance) == true
	end

	if (payload.type == "ammo_bearer") then
		return self:SetAmmoBearerState(client, true, {
			rounds = payload.rounds,
			ammoType = payload.ammoType
		}, payload.appearance) == true
	end

	if (payload.type == "tank") then
		return self:SetTankAttachmentState(client, true, payload.appearance, {
			substance = payload.substance,
			volume = payload.volume,
			pressure = payload.pressure
		}) == true
	end

	return false
end

function PLUGIN:SpawnBackAttachmentFromPayload(payload, position, angles)
	if (!istable(payload) or !isstring(payload.type)) then
		return nil
	end

	local class

	if (payload.type == "cargo") then
		class = self.cargoAttachmentClass
	elseif (payload.type == "ammo_bearer") then
		class = self.ammoBearerClass
	elseif (payload.type == "tank") then
		class = self.tankAttachmentClass
	end

	if (!class) then
		return nil
	end

	local attachment = ents.Create(class)

	if (!IsValid(attachment)) then
		return nil
	end

	attachment:SetPos(position or vector_origin)
	attachment:SetAngles(angles or angle_zero)
	attachment:Spawn()

	if (payload.type == "cargo") then
		self:EnsureCargoEntityInventory(attachment, payload.inventoryID)
	elseif (payload.type == "ammo_bearer") then
		self:SetAmmoBearerEntityAmmo(attachment, payload.rounds, payload.ammoType)
	elseif (payload.type == "tank") then
		self:SetTankEntityFluid(attachment, payload.substance, payload.volume, payload.pressure)
	end

	if (istable(payload.appearance)) then
		local fallbackModel

		if (payload.type == "cargo") then
			fallbackModel = self.cargoAttachmentGroundModel
		elseif (payload.type == "ammo_bearer") then
			fallbackModel = self.ammoBearerGroundModel
		elseif (payload.type == "tank") then
			fallbackModel = self.tankAttachmentGroundModel
		end

		ApplyEntityVisualState(attachment, payload.appearance, fallbackModel)
	end

	return attachment
end

function PLUGIN:TransferHostBackAttachment(fromEntity, toEntity)
	local payload = self:GetHostBackAttachment(fromEntity)

	self:SetHostBackAttachment(fromEntity, nil)
	self:SetHostBackAttachment(toEntity, payload)

	return payload
end

function PLUGIN:GiveStoredBackAttachmentOrDrop(client, payload, dropPos, dropAng)
	if (!istable(payload)) then
		return true
	end

	if (IsValid(client) and self:ApplyStoredBackAttachmentToCharacter(client, payload)) then
		return true
	end

	local attachment = self:SpawnBackAttachmentFromPayload(payload, dropPos, dropAng)

	return IsValid(attachment)
end

function PLUGIN:DetachHostBackAttachment(client, host)
	if (!IsValid(host)) then
		return false
	end

	local payload = self:GetHostBackAttachment(host)

	if (!payload) then
		Notify(client, "There is no back attachment on this servoshell.")
		return false
	end

	local spawnPos = host:LocalToWorld(Vector(28, 0, 10))
	local spawnAng = Angle(0, host:GetAngles().y, 0)
	local attachment = self:SpawnBackAttachmentFromPayload(payload, spawnPos, spawnAng)

	if (!IsValid(attachment)) then
		Notify(client, "Failed to detach the back attachment.")
		return false
	end

	self:SetHostBackAttachment(host, nil)
	PlayCargoActionSounds(host, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)
	self:SaveData()
	Notify(client, "Back attachment detached.")

	return true
end

function PLUGIN:GetBackAttachmentPendingDon(attachment)
	if (!IsValid(attachment)) then
		return nil
	end

	local class = attachment:GetClass()
	local target
	local pendingUntil = 0

	if (class == self.cargoAttachmentClass) then
		target = attachment:GetNetVar("mnhrCargoPendingDonTarget")
		pendingUntil = attachment:GetNetVar("mnhrCargoPendingDonUntil", 0)
	elseif (class == self.ammoBearerClass) then
		target = attachment:GetNetVar("mnhrAmmoBearerPendingDonTarget")
		pendingUntil = attachment:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
	elseif (class == self.tankAttachmentClass) then
		target = attachment:GetNetVar("mnhrTankPendingDonTarget")
		pendingUntil = attachment:GetNetVar("mnhrTankPendingDonUntil", 0)
	else
		return nil
	end

	if (!IsValid(target) or (tonumber(pendingUntil) or 0) <= CurTime()) then
		return nil
	end

	return target, class
end

function PLUGIN:TryRackAssistBackAttachmentDon(rack, attachment)
	if (!IsValid(rack) or rack:GetClass() != self.rackClass or !IsValid(attachment)) then
		return false
	end

	local target, class = self:GetBackAttachmentPendingDon(attachment)

	if (!IsValid(target)) then
		return false
	end

	if ((attachment.mnhrRackAssistTouch or 0) > CurTime()) then
		return false
	end

	attachment.mnhrRackAssistTouch = CurTime() + 1

	timer.Simple(0, function()
		if (!IsValid(attachment) or !IsValid(target)) then
			return
		end

		if (class == self.cargoAttachmentClass) then
			self:CompleteCargoAssistDon(target, attachment, true)
		elseif (class == self.ammoBearerClass) then
			self:CompleteAmmoBearerAssistDon(target, attachment, true)
		elseif (class == self.tankAttachmentClass) then
			self:CompleteTankAssistDon(target, attachment, true)
		end
	end)

	return true
end

function PLUGIN:DoffBackAttachmentUsingRack(client, rack)
	if (!IsValid(client) or !IsValid(rack) or rack:GetClass() != self.rackClass) then
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the MNHR suit.")
		return false
	end

	if (!self:HasPendingBackAttachmentDoff(client)) then
		Notify(client, "You need to begin removing the back attachment first.")
		return false
	end

	if (!self:IsBackAttachmentSlotTaken(client)) then
		Notify(client, "You do not have a back attachment mounted.")
		self:ClearPendingAttachmentDoffs(client)
		return false
	end

	local payload = self:CaptureCharacterBackAttachment(client)

	if (!istable(payload)) then
		Notify(client, "You do not have a back attachment mounted.")
		self:ClearPendingAttachmentDoffs(client)
		return false
	end

	self:ClearCharacterBackAttachment(client)

	local spawnPos = rack:LocalToWorld(Vector(28, 0, 10))
	local spawnAng = Angle(0, rack:GetAngles().y, 0)
	local attachment = self:SpawnBackAttachmentFromPayload(payload, spawnPos, spawnAng)

	if (!IsValid(attachment)) then
		self:ApplyStoredBackAttachmentToCharacter(client, payload)
		Notify(client, "Failed to remove the back attachment.")
		return false
	end

	ix.chat.Send(client, "me", "braces against the servoshell rack and unseats the back attachment.")
	PlayCargoActionSounds(rack, self.cargoAttachmentSoundPrimary, self.cargoAttachmentSoundSecondary, self.cargoAttachmentSoundDelay)
	self:SaveData()

	return true
end

function PLUGIN:TryRackConsumeSuit(rack, suit)
	if (!IsValid(rack) or !IsValid(suit) or suit:GetClass() != self.suitClass) then
		return false
	end

	if (rack:GetContainsSuit()) then
		return false
	end

	if (suit.GetImmuneUntil and suit:GetImmuneUntil() > CurTime()) then
		return false
	end

	rack:SetNetVar("mnhrSuitAppearance", SerializeSuitAppearance(suit))
	self:TransferHostBackAttachment(suit, rack)
	rack:SetContainsSuit(true)
	suit:Remove()
	self:SaveData()

	return true
end

function PLUGIN:DonFromRack(client, rack)
	if (!IsValid(rack) or rack:GetClass() != self.rackClass) then
		return false
	end

	if (!rack:GetContainsSuit()) then
		Notify(client, "The rack is empty.")
		return false
	end

	if (self:IsWearingSuit(client)) then
		Notify(client, "You are already wearing the Mynah suit.")
		return false
	end

	if (!self:CanClientDonSuit(client, true)) then
		return false
	end

	local appearance = rack:GetNetVar("mnhrSuitAppearance")
	local payload = self:GetHostBackAttachment(rack)

	self:SetWearingSuit(client, true, appearance)
	rack:SetContainsSuit(false)
	rack:SetNetVar("mnhrSuitAppearance", nil)
	self:SetHostBackAttachment(rack, nil)

	if (payload) then
		local dropPos = rack:LocalToWorld(Vector(28, 0, 10))
		local dropAng = Angle(0, rack:GetAngles().y, 0)

		if (!self:GiveStoredBackAttachmentOrDrop(client, payload, dropPos, dropAng)) then
			self:SetHostBackAttachment(rack, payload)
			Notify(client, "The back attachment could not be restored and remains parked on the rack.")
		end
	end

	PlaySuitActionSound(rack, "vehicles/tank_readyfire1.wav")
	self:SaveData()

	return true
end

function PLUGIN:DoffToRack(client, rack)
	if (!IsValid(rack) or rack:GetClass() != self.rackClass) then
		return false
	end

	if (!self:CanClientDoffSuit(client, true)) then
		return false
	end

	if (rack:GetContainsSuit()) then
		Notify(client, "The rack already contains a suit.")
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the Mynah suit.")
		return false
	end

	local appearance = CopyAppearance(client:GetCharacter():GetData("mnhrSuitAppearance", {}))
	local payload = self:CaptureCharacterBackAttachment(client)

	self:ClearCharacterBackAttachment(client)
	self:SetWearingSuit(client, false)
	rack:SetContainsSuit(true)
	rack:SetNetVar("mnhrSuitAppearance", appearance)
	self:SetHostBackAttachment(rack, payload)
	PlaySuitActionSound(rack, "vehicles/tank_readyfire1.wav")
	self:SaveData()

	return true
end

function PLUGIN:RemoveSuitFromRack(client, rack)
	if (!IsValid(rack) or rack:GetClass() != self.rackClass) then
		return false
	end

	if (!rack:GetContainsSuit()) then
		Notify(client, "There is no suit in this rack.")
		return false
	end

	local spawnPos = rack:LocalToWorld(Vector(20, 0, 10))
	local spawnAng = rack:GetAngles()
	local suit = self:SpawnSuitAt(spawnPos, spawnAng, true)

	if (!IsValid(suit)) then
		Notify(client, "Failed to remove the suit from the rack.")
		return false
	end

	ApplySuitAppearanceToEntity(suit, rack:GetNetVar("mnhrSuitAppearance"))
	self:TransferHostBackAttachment(rack, suit)
	rack:SetContainsSuit(false)
	rack:SetNetVar("mnhrSuitAppearance", nil)
	self:SaveData()

	return true
end

function PLUGIN:BeginSuitAssistDon(client, suit)
	if (!IsValid(suit) or suit:GetClass() != self.suitClass) then
		return false
	end

	if (self:IsWearingSuit(client)) then
		Notify(client, "You are already wearing the Mynah suit.")
		return false
	end

	if (!self:CanClientDonSuit(client, true)) then
		return false
	end

	local pendingTarget = suit:GetNetVar("mnhrPendingDonTarget")
	local pendingUntil = suit:GetNetVar("mnhrPendingDonUntil", 0)

	if (IsValid(pendingTarget) and pendingUntil > CurTime()) then
		Notify(client, "Someone is already being assisted with this suit.")
		return false
	end

	suit:SetNetVar("mnhrPendingDonTarget", client)
	suit:SetNetVar("mnhrPendingDonUntil", CurTime() + 120)
	ix.chat.Send(client, "me", "begins to don the MNHR suit. It looks like they'll have trouble doing this alone.")

	return true
end

function PLUGIN:CompleteSuitAssistDon(assistant, suit)
	if (!IsValid(suit) or suit:GetClass() != self.suitClass) then
		return false
	end

	local target = suit:GetNetVar("mnhrPendingDonTarget")
	local pendingUntil = suit:GetNetVar("mnhrPendingDonUntil", 0)

	if (!IsValid(target) or pendingUntil <= CurTime()) then
		Notify(assistant, "No one currently needs help with this suit.")
		return false
	end

	if (target == assistant) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	if (self:IsWearingSuit(target)) then
		Notify(assistant, "That person is already wearing the Mynah suit.")
		return false
	end

	if (!self:CanClientDonSuit(target, true)) then
		Notify(assistant, "That person is not allowed to don the MNHR suit.")
		return false
	end

	ix.chat.Send(assistant, "me", "successfully assists with donning the Mynah suit.")
	local payload = self:GetHostBackAttachment(suit)
	local dropPos = suit:GetPos() + suit:GetForward() * 24 + Vector(0, 0, 8)
	local dropAng = suit:GetAngles()
	self:SetWearingSuit(target, true, SerializeSuitAppearance(suit))
	PlaySuitActionSound(suit:GetPos(), "vehicles/tank_readyfire1.wav")

	if (payload) then
		self:GiveStoredBackAttachmentOrDrop(target, payload, dropPos, dropAng)
	end

	suit:SetNetVar("mnhrPendingDonTarget", nil)
	suit:SetNetVar("mnhrPendingDonUntil", 0)
	suit:Remove()
	self:SaveData()

	return true
end

function PLUGIN:BeginPendingDoff(client)
	if (!self:CanClientDoffSuit(client, true)) then
		return false
	end

	if (!self:IsWearingSuit(client)) then
		Notify(client, "You are not wearing the Mynah suit.")
		return false
	end

	local charID = client:GetCharacter():GetID()

	if (self.pendingDoffs[charID] and self.pendingDoffs[charID] > CurTime()) then
		Notify(client, "You are already waiting for assistance.")
		return false
	end

	timer.Remove("ixMNHRDoffTimeout" .. charID)

	local expireTime = CurTime() + 30
	self.pendingDoffs[charID] = expireTime
	client:SetNetVar("mnhrPendingDoff", expireTime)

	timer.Create("ixMNHRDoffTimeout" .. charID, 30, 1, function()
		if (!self.pendingDoffs[charID]) then
			return
		end

		if (self.pendingDoffs[charID] > CurTime()) then
			return
		end

		self.pendingDoffs[charID] = nil

		local target = GetClientByCharacterID(charID)
		if (IsValid(target)) then
			target:SetNetVar("mnhrPendingDoff", nil)
			NotifyClientTimeout(target, "Your assisted Mynah suit doff attempt has timed out.")
		end
	end)

	ix.chat.Send(client, "me", "begins the process of attempting to remove the Mynah suit. It looks like they'll have trouble doing this alone.")

	return true
end

function PLUGIN:CompletePendingDoff(assistant, target)
	if (!IsValid(assistant) or !IsValid(target)) then
		return false
	end

	if (assistant == target) then
		Notify(assistant, "You need another person to assist you.")
		return false
	end

	local targetChar = target:GetCharacter()

	if (!targetChar) then
		return false
	end

	local charID = targetChar:GetID()
	local expires = self.pendingDoffs[charID] or 0

	if (expires <= CurTime()) then
		Notify(assistant, "This doff request has expired.")
		target:SetNetVar("mnhrPendingDoff", nil)
		self.pendingDoffs[charID] = nil
		timer.Remove("ixMNHRDoffTimeout" .. charID)
		return false
	end

	if (!self:IsWearingSuit(target)) then
		Notify(assistant, "That person is not wearing the Mynah suit.")
		target:SetNetVar("mnhrPendingDoff", nil)
		self.pendingDoffs[charID] = nil
		timer.Remove("ixMNHRDoffTimeout" .. charID)
		return false
	end

	if (!self:CanClientDoffSuit(target, true)) then
		Notify(assistant, "That person's servoshell cannot be removed.")
		target:SetNetVar("mnhrPendingDoff", nil)
		self.pendingDoffs[charID] = nil
		timer.Remove("ixMNHRDoffTimeout" .. charID)
		return false
	end

	self.pendingDoffs[charID] = nil
	timer.Remove("ixMNHRDoffTimeout" .. charID)
	target:SetNetVar("mnhrPendingDoff", nil)

	local suitAppearance = CopyAppearance(targetChar:GetData("mnhrSuitAppearance", {}))
	local payload = self:CaptureCharacterBackAttachment(target)
	ix.chat.Send(assistant, "me", "successfully assists with removing the Mynah suit.")
	self:ClearCharacterBackAttachment(target)
	self:SetWearingSuit(target, false)
	PlaySuitActionSound(target:GetPos(), "vehicles/tank_readyfire1.wav")

	local dropPos = target:GetPos() + target:GetForward() * 24 + Vector(0, 0, 8)
	local dropAng = Angle(0, target:EyeAngles().y, 0)
	local droppedSuit = self:SpawnSuitAt(dropPos, dropAng, true)
	if (IsValid(droppedSuit)) then
		ApplySuitAppearanceToEntity(droppedSuit, suitAppearance)
		self:SetHostBackAttachment(droppedSuit, payload)
	elseif (payload) then
		self:SpawnBackAttachmentFromPayload(payload, dropPos, dropAng)
	end
	self:SaveData()

	return true
end

function PLUGIN:PlayerLoadedCharacter(client)
	timer.Simple(0, function()
		if (IsValid(client) and client:GetCharacter()) then
			local character = client:GetCharacter()
			self:QueueWearModelRefresh(client)
			local attached = character:GetData("mnhrCargoAttached", false) == true
			local ammoBearerAttached = character:GetData("mnhrAmmoBearerAttached", false) == true
			local tankAttached = character:GetData("mnhrTankAttached", false) == true
			client:SetNetVar("mnhrWearingCargoAttachment", attached)
			client:SetNetVar("mnhrPendingCargoDoff", nil)
			client:SetNetVar("mnhrWearingAmmoBearer", ammoBearerAttached)
			client:SetNetVar("mnhrPendingAmmoBearerDoff", nil)
			client:SetNetVar("mnhrWearingTankAttachment", tankAttached)
			client:SetNetVar("mnhrPendingTankDoff", nil)

			if (tankAttached) then
				self:SetTankCharacterFluid(
					character,
					character:GetData("mnhrTankSubstance", ""),
					character:GetData("mnhrTankVolume", 0),
					character:GetData("mnhrTankPressure", 1)
				)
			end

			if (attached) then
				self:EnsureCargoInventory(character, function()
					if (ix.weight and ix.weight.Update) then
						ix.weight.Update(character)
					end
				end, character:GetData("mnhrCargoInventoryID"))
			end

			if (ammoBearerAttached) then
				local existingRounds = character:GetData("mnhrAmmoBearerRounds")
				local inventoryID = character:GetData("mnhrAmmoBearerInventoryID")

				if (existingRounds == nil and inventoryID) then
					self:MigrateAmmoBearerInventory(inventoryID, function(rounds, ammoType)
						if (!IsValid(client) or client:GetCharacter() != character) then
							return
						end

						if (character:GetData("mnhrAmmoBearerAttached", false) == true) then
							self:SetAmmoBearerCharacterAmmo(character, rounds, ammoType)

							if (ix.weight and ix.weight.Update) then
								ix.weight.Update(character)
							end
						end
					end)
				else
					self:SetAmmoBearerCharacterAmmo(character, character:GetData("mnhrAmmoBearerRounds", 0), character:GetData("mnhrAmmoBearerType", ""))

					if (ix.weight and ix.weight.Update) then
						ix.weight.Update(character)
					end
				end
			end

			self:RefreshCargoAttachmentVisual(client)
			self:RefreshAmmoBearerVisual(client)
			self:RefreshTankAttachmentVisual(client)
		end
	end)
end

function PLUGIN:PlayerSpawn(client)
	timer.Simple(0, function()
		if (IsValid(client) and client:GetCharacter()) then
			self:QueueWearModelRefresh(client)
			self:RefreshCargoAttachmentVisual(client)
			self:RefreshAmmoBearerVisual(client)
			self:RefreshTankAttachmentVisual(client)
		end
	end)
end

function PLUGIN:PlayerDisconnected(client)
	local character = client:GetCharacter()

	if (character) then
		local charID = character:GetID()
		self.pendingDoffs[charID] = nil
		self.pendingCargoDoffs[charID] = nil
		self.pendingAmmoBearerDoffs[charID] = nil
		self.pendingTankDoffs[charID] = nil
		timer.Remove("ixMNHRDoffTimeout" .. charID)
		timer.Remove("ixMNHRCargoDoffTimeout" .. charID)
		timer.Remove("ixMNHRAmmoBearerDoffTimeout" .. charID)
		timer.Remove("ixMNHRTankDoffTimeout" .. charID)
	end

	if (IsValid(client.mnhrCargoVisual)) then
		client.mnhrCargoVisual:Remove()
		client.mnhrCargoVisual = nil
	end

	if (IsValid(client.mnhrAmmoBearerVisual)) then
		client.mnhrAmmoBearerVisual:Remove()
		client.mnhrAmmoBearerVisual = nil
	end

	if (IsValid(client.mnhrTankVisual)) then
		client.mnhrTankVisual:Remove()
		client.mnhrTankVisual = nil
	end
end

function PLUGIN:CanPlayerHoldObject(client, entity)
	if (IsValid(entity) and (entity:GetClass() == self.suitClass or entity:GetClass() == self.cargoAttachmentClass or entity:GetClass() == self.ammoBearerClass or entity:GetClass() == self.tankAttachmentClass or entity:GetClass() == self.stationaryTankClass)) then
		return true
	end
end

function PLUGIN:OnPlayerOptionSelected(target, callingClient, option)
	if (option == "Assist with Doff") then
		self:CompletePendingDoff(callingClient, target)
	elseif (option == "Assist with Module Removal") then
		if (self:IsWearingTankAttachment(target)) then
			self:CompletePendingTankDoff(callingClient, target)
		elseif (self:IsWearingAmmoBearer(target)) then
			self:CompletePendingAmmoBearerDoff(callingClient, target)
		else
			self:CompletePendingCargoDoff(callingClient, target)
		end
	elseif (option == "Open Cargo Inventory") then
		self:OpenAttachedCargoInventory(callingClient, target)
	end
end

function PLUGIN:CanTransferItem(item, old, inv)
	if (!inv or !item or !item.GetWeight or !ix.weight or !isfunction(ix.weight.BaseWeight)) then
		return
	end

	local _, wearerChar = self:FindCargoWearerByInventory(inv)
	if (!wearerChar) then
		return
	end

	local itemWeight = item:GetWeight() or 0
	if (itemWeight <= 0) then
		return
	end

	local wearerID = wearerChar:GetID()
	if (old and old.owner and old.owner == wearerID) then
		return
	end

	local maxCarry = ix.weight.BaseWeight(wearerChar) + ix.config.Get("maxOverWeight", 20)
	local projected = ix.weight.CalculateWeight(wearerChar) + itemWeight
	if (projected > maxCarry) then
		local wearerClient = wearerChar:GetPlayer()
		if (IsValid(wearerClient)) then
			Notify(wearerClient, "Cargo attachment is at weight capacity.")
		end

		if (IsValid(item.player)) then
			Notify(item.player, "The mounted cargo module cannot hold that much weight.")
		end

		return false
	end
end

function PLUGIN:OnItemTransferred(item, old, new)
	local function updateFor(inventory)
		if (!inventory) then
			return
		end

		local _, cargoChar = self:FindCargoWearerByInventory(inventory)
		if (cargoChar and ix.weight and ix.weight.Update) then
			ix.weight.Update(cargoChar)
		end
	end

	updateFor(old)
	updateFor(new)
end

function PLUGIN:SaveData()
	local data = {
		racks = {},
		suits = {},
		cargoAttachments = {},
		ammoBearers = {},
		tankAttachments = {},
		stationaryTanks = {}
	}

	for _, rack in ipairs(ents.FindByClass(self.rackClass)) do
		if (!IsValid(rack)) then
			continue
		end

		data.racks[#data.racks + 1] = BuildPersistedEntityRecord(rack, {
			suitAppearance = CopyAppearance(rack.GetNetVar and rack:GetNetVar("mnhrSuitAppearance") or nil),
			containsSuit = GetPersistedRackContainsSuit(rack),
			backAttachment = CopyPersistedBackAttachment(rack.mnhrBackAttachment)
		}, self.rackModel)
	end

	for _, suit in ipairs(ents.FindByClass(self.suitClass)) do
		local immuneUntil = suit.GetImmuneUntil and suit:GetImmuneUntil() or 0
		local pendingTarget = suit:GetNetVar("mnhrPendingDonTarget")
		local pendingTargetCharID

		if (IsValid(pendingTarget) and pendingTarget:GetCharacter()) then
			pendingTargetCharID = pendingTarget:GetCharacter():GetID()
		end

		data.suits[#data.suits + 1] = BuildPersistedEntityRecord(suit, {
			immuneUntil = immuneUntil,
			pendingDonTargetCharID = pendingTargetCharID,
			pendingDonUntil = suit:GetNetVar("mnhrPendingDonUntil", 0),
			backAttachment = CopyPersistedBackAttachment(suit.mnhrBackAttachment)
		}, self.suitModel)
	end

	for _, attachment in ipairs(ents.FindByClass(self.cargoAttachmentClass)) do
		local pendingTarget = attachment:GetNetVar("mnhrCargoPendingDonTarget")
		local pendingTargetCharID

		if (IsValid(pendingTarget) and pendingTarget:GetCharacter()) then
			pendingTargetCharID = pendingTarget:GetCharacter():GetID()
		end

		data.cargoAttachments[#data.cargoAttachments + 1] = BuildPersistedEntityRecord(attachment, {
			inventoryID = attachment:GetNetVar("mnhrCargoInventoryID"),
			pendingDonTargetCharID = pendingTargetCharID,
			pendingDonUntil = attachment:GetNetVar("mnhrCargoPendingDonUntil", 0)
		}, self.cargoAttachmentGroundModel)
	end

	for _, attachment in ipairs(ents.FindByClass(self.ammoBearerClass)) do
		local pendingTarget = attachment:GetNetVar("mnhrAmmoBearerPendingDonTarget")
		local pendingTargetCharID

		if (IsValid(pendingTarget) and pendingTarget:GetCharacter()) then
			pendingTargetCharID = pendingTarget:GetCharacter():GetID()
		end

		local rounds, ammoType = self:GetAmmoBearerEntityAmmo(attachment)

		data.ammoBearers[#data.ammoBearers + 1] = BuildPersistedEntityRecord(attachment, {
			rounds = rounds,
			ammoType = ammoType,
			pendingDonTargetCharID = pendingTargetCharID,
			pendingDonUntil = attachment:GetNetVar("mnhrAmmoBearerPendingDonUntil", 0)
		}, self.ammoBearerGroundModel)
	end

	for _, attachment in ipairs(ents.FindByClass(self.tankAttachmentClass)) do
		local pendingTarget = attachment:GetNetVar("mnhrTankPendingDonTarget")
		local pendingTargetCharID

		if (IsValid(pendingTarget) and pendingTarget:GetCharacter()) then
			pendingTargetCharID = pendingTarget:GetCharacter():GetID()
		end

		local substance, volume, pressure = self:GetTankEntityFluid(attachment)

		data.tankAttachments[#data.tankAttachments + 1] = BuildPersistedEntityRecord(attachment, {
			substance = substance,
			volume = volume,
			pressure = pressure,
			pendingDonTargetCharID = pendingTargetCharID,
			pendingDonUntil = attachment:GetNetVar("mnhrTankPendingDonUntil", 0)
		}, self.tankAttachmentGroundModel)
	end

	for _, tank in ipairs(ents.FindByClass(self.stationaryTankClass)) do
		local substance, volume, pressure = self:GetTankEntityFluid(tank)

		data.stationaryTanks[#data.stationaryTanks + 1] = BuildPersistedEntityRecord(tank, {
			substance = substance,
			volume = volume,
			pressure = pressure
		}, self.stationaryTankModel)
	end

	self:SetData(data)
end

function PLUGIN:LoadData()
	local data = self:GetData() or {}
	local racks = data.racks or {}
	local suits = data.suits or {}
	local cargoAttachments = data.cargoAttachments or {}
	local ammoBearers = data.ammoBearers or {}
	local tankAttachments = data.tankAttachments or {}
	local stationaryTanks = data.stationaryTanks or {}

	for _, info in ipairs(racks) do
		local rack = ents.Create(self.rackClass)

		if (!IsValid(rack)) then
			continue
		end

		rack:SetPos(info.pos)
		rack:SetAngles(info.ang)
		rack:Spawn()
		ApplyEntityVisualState(rack, info, self.rackModel)
		rack:SetContainsSuit(info.containsSuit == true)
		rack:SetNetVar("mnhrSuitAppearance", CopyAppearance(info.suitAppearance))
		self:SetHostBackAttachment(rack, CopyPersistedBackAttachment(info.backAttachment))
	end

	for _, info in ipairs(suits) do
		local suit = ents.Create(self.suitClass)

		if (!IsValid(suit)) then
			continue
		end

		suit:SetPos(info.pos)
		suit:SetAngles(info.ang)
		suit:Spawn()
		ApplyEntityVisualState(suit, info, self.suitModel)
		self:SetHostBackAttachment(suit, CopyPersistedBackAttachment(info.backAttachment))

		if (suit.SetImmuneUntil and isnumber(info.immuneUntil) and info.immuneUntil > CurTime()) then
			suit:SetImmuneUntil(info.immuneUntil)
		end

		if (isnumber(info.pendingDonUntil) and info.pendingDonUntil > CurTime() and isnumber(info.pendingDonTargetCharID)) then
			for _, client in ipairs(player.GetAll()) do
				local character = client:GetCharacter()

				if (character and character:GetID() == info.pendingDonTargetCharID) then
					suit:SetNetVar("mnhrPendingDonTarget", client)
					suit:SetNetVar("mnhrPendingDonUntil", info.pendingDonUntil)
					break
				end
			end
		end
	end

	for _, info in ipairs(cargoAttachments) do
		local attachment = ents.Create(self.cargoAttachmentClass)

		if (!IsValid(attachment)) then
			continue
		end

		attachment:SetPos(info.pos)
		attachment:SetAngles(info.ang)
		attachment:Spawn()
		ApplyEntityVisualState(attachment, info, self.cargoAttachmentGroundModel)
		self:EnsureCargoEntityInventory(attachment, info.inventoryID)

		if (isnumber(info.pendingDonUntil) and info.pendingDonUntil > CurTime() and isnumber(info.pendingDonTargetCharID)) then
			for _, client in ipairs(player.GetAll()) do
				local character = client:GetCharacter()

				if (character and character:GetID() == info.pendingDonTargetCharID) then
					attachment:SetNetVar("mnhrCargoPendingDonTarget", client)
					attachment:SetNetVar("mnhrCargoPendingDonUntil", info.pendingDonUntil)
					break
				end
			end
		end
	end

	for _, info in ipairs(ammoBearers) do
		local attachment = ents.Create(self.ammoBearerClass)

		if (!IsValid(attachment)) then
			continue
		end

		attachment:SetPos(info.pos)
		attachment:SetAngles(info.ang)
		attachment:Spawn()
		ApplyEntityVisualState(attachment, info, self.ammoBearerGroundModel)

		local ammoType = info.ammoType

		if ((!isstring(ammoType) or ammoType == "") and isstring(info.storedAmmoType) and info.storedAmmoType != "") then
			ammoType = info.storedAmmoType
		end

		if (info.rounds != nil) then
			self:SetAmmoBearerEntityAmmo(attachment, info.rounds, ammoType)
		elseif (info.inventoryID) then
			self:MigrateAmmoBearerInventory(info.inventoryID, function(rounds, ammoType)
				if (IsValid(attachment)) then
					self:SetAmmoBearerEntityAmmo(attachment, rounds, ammoType)
				end
			end)
		else
			self:SetAmmoBearerEntityAmmo(attachment, 0, "")
		end

		if (isnumber(info.pendingDonUntil) and info.pendingDonUntil > CurTime() and isnumber(info.pendingDonTargetCharID)) then
			for _, client in ipairs(player.GetAll()) do
				local character = client:GetCharacter()

				if (character and character:GetID() == info.pendingDonTargetCharID) then
					attachment:SetNetVar("mnhrAmmoBearerPendingDonTarget", client)
					attachment:SetNetVar("mnhrAmmoBearerPendingDonUntil", info.pendingDonUntil)
					break
				end
			end
		end
	end

	for _, info in ipairs(tankAttachments) do
		local attachment = ents.Create(self.tankAttachmentClass)

		if (!IsValid(attachment)) then
			continue
		end

		attachment:SetPos(info.pos)
		attachment:SetAngles(info.ang)
		attachment:Spawn()
		ApplyEntityVisualState(attachment, info, self.tankAttachmentGroundModel)
		self:SetTankEntityFluid(attachment, info.substance, info.volume, info.pressure)

		if (isnumber(info.pendingDonUntil) and info.pendingDonUntil > CurTime() and isnumber(info.pendingDonTargetCharID)) then
			for _, client in ipairs(player.GetAll()) do
				local character = client:GetCharacter()

				if (character and character:GetID() == info.pendingDonTargetCharID) then
					attachment:SetNetVar("mnhrTankPendingDonTarget", client)
					attachment:SetNetVar("mnhrTankPendingDonUntil", info.pendingDonUntil)
					break
				end
			end
		end
	end

	for _, info in ipairs(stationaryTanks) do
		local tank = ents.Create(self.stationaryTankClass)

		if (!IsValid(tank)) then
			continue
		end

		tank:SetPos(info.pos)
		tank:SetAngles(info.ang)
		tank:Spawn()
		ApplyEntityVisualState(tank, info, self.stationaryTankModel)
		self:SetTankEntityFluid(tank, info.substance, info.volume, info.pressure)
	end
end

function PLUGIN:RepairPersistedWorldEntities()
	local function runRepair()
		local savedDirty = false

		local function repair(class, fallbackModel)
			if (!isstring(class) or class == "") then
				return
			end

			for _, entity in ipairs(ents.FindByClass(class)) do
				if (!IsValid(entity)) then
					continue
				end

				if (class == self.rackClass and isfunction(entity.SetupDataTables) and !isfunction(entity.GetContainsSuit)) then
					entity:SetupDataTables()
				end

				local requiredMethod = (class == self.rackClass) and "GetContainsSuit"
					or (class == self.suitClass) and "GetImmuneUntil"
					or "ApplyScaledCollision"

				if (!isfunction(entity[requiredMethod]) and !isfunction(entity.EnsurePhysics)) then
					if (ReplaceScriptDeadWorldEntity(self, entity, class, fallbackModel)) then
						savedDirty = true
					end

					continue
				end

				if (IsPersistedErrorModel(entity:GetModel()) and isstring(fallbackModel) and fallbackModel != "") then
					entity:SetModel(fallbackModel)
					savedDirty = true
				end

				RestorePersistedPhysics(entity)
			end
		end

		repair(self.rackClass, self.rackModel)
		repair(self.suitClass, self.suitModel)
		repair(self.cargoAttachmentClass, self.cargoAttachmentGroundModel)
		repair(self.ammoBearerClass, self.ammoBearerGroundModel)
		repair(self.tankAttachmentClass, self.tankAttachmentGroundModel)
		repair(self.stationaryTankClass, self.stationaryTankModel)

		if (savedDirty) then
			self:SaveData()
		end
	end

	runRepair()
	timer.Simple(0, runRepair)
end
