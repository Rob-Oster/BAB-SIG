
util.AddNetworkString("ixBodygroupView")
util.AddNetworkString("ixBodygroupTableSet")

local CUSTOMIZATION_CLASS = "bmrp_customization"

ix.log.AddType("bodygroupEditor", function(client, target)
	return string.format("%s has changed %s's bodygroups.", client:GetName(), target:GetName())
end)

local function applyCharacterAppearance(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	local groups = character:GetData("groups", {})

	for index, value in pairs(groups) do
		client:SetBodygroup(tonumber(index) or 0, tonumber(value) or 0)
	end

	client:SetSkin(tonumber(character:GetData("skin", 0)) or 0)
end

local function scheduleCharacterAppearance(client, character)
	local timerName = "ixBodygroupManagerAppearance" .. client:EntIndex()
	timer.Remove(timerName)

	local function apply()
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		applyCharacterAppearance(client, character)
	end

	apply()
	timer.Create(timerName, 0.15, 3, apply)
end

local function serializeCustomizationEntity(entity)
	local bodygroups = {}

	for _, group in ipairs(entity:GetBodyGroups() or {}) do
		bodygroups[group.id] = entity:GetBodygroup(group.id)
	end

	local phys = entity:GetPhysicsObject()

	return {
		pos = entity:GetPos(),
		ang = entity:GetAngles(),
		model = entity:GetModel(),
		skin = entity:GetSkin() or 0,
		bodygroups = bodygroups,
		isFrozen = IsValid(phys) and !phys:IsMoveable() or false
	}
end

local function applyCustomizationEntity(entity, data)
	if (!IsValid(entity) or !istable(data)) then
		return
	end

	if (isstring(data.model) and data.model != "") then
		entity:SetModel(data.model)
	end

	entity:SetSkin(tonumber(data.skin) or 0)

	local groups = istable(data.bodygroups) and data.bodygroups or {}

	for i = 0, (entity:GetNumBodyGroups() - 1) do
		entity:SetBodygroup(i, tonumber(groups[i]) or 0)
	end

	local phys = entity:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(data.isFrozen != true)

		if (data.isFrozen == true) then
			phys:Sleep()
		else
			phys:Wake()
		end
	end
end

local function shouldApplyCharacterAppearance(character)
	return character and character:GetData("isWearingMNHRSuit", false) != true
end

function PLUGIN:PlayerLoadedCharacter(client, character)
	if (!shouldApplyCharacterAppearance(character)) then
		return
	end

	scheduleCharacterAppearance(client, character)
end

function PLUGIN:PlayerSpawn(client)
	local character = client:GetCharacter()

	if (!shouldApplyCharacterAppearance(character)) then
		return
	end

	scheduleCharacterAppearance(client, character)
end

function PLUGIN:SaveData()
	local entities = {}

	for _, entity in ipairs(ents.FindByClass(CUSTOMIZATION_CLASS)) do
		if (IsValid(entity) and !entity.bNoPersist) then
			entities[#entities + 1] = serializeCustomizationEntity(entity)
		end
	end

	self:SetData({entities = entities})
end

function PLUGIN:LoadData()
	local data = self:GetData() or {}
	local entities = data.entities or {}

	for _, entity in ipairs(ents.FindByClass(CUSTOMIZATION_CLASS)) do
		if (IsValid(entity)) then
			entity:Remove()
		end
	end

	for _, info in ipairs(entities) do
		local entity = ents.Create(CUSTOMIZATION_CLASS)

		if (!IsValid(entity)) then
			continue
		end

		entity:SetPos(info.pos or vector_origin)
		entity:SetAngles(info.ang or angle_zero)

		if (isstring(info.model) and info.model != "") then
			entity:SetModel(info.model)
		end

		entity:Spawn()
		entity:Activate()
		applyCustomizationEntity(entity, info)
	end
end

net.Receive("ixBodygroupTableSet", function(length, client)
	local target = net.ReadEntity()

	if (!IsValid(target) or !target:IsPlayer() or !target:GetCharacter()) then
		return
	end

	if (!ix.command.HasAccess(client, "CharEditBodygroup")) then
		if (target == client) then
			local found = false

			for _, entity in pairs(ents.FindInSphere(client:GetPos(), 128)) do
				if (entity:GetClass() == CUSTOMIZATION_CLASS) then
					found = true
					break
				end
			end

			if (!found) then
				return
			end
		else
			return
		end
	end

	local bodygroups = net.ReadTable()
	local skin = net.ReadUInt(8)
	local character = target:GetCharacter()
	local groups = table.Copy(character:GetData("groups", {}))

	for index, value in pairs(bodygroups) do
		local bodygroupIndex = tonumber(index) or 0
		local bodygroupValue = tonumber(value) or 0

		target:SetBodygroup(bodygroupIndex, bodygroupValue)
		groups[bodygroupIndex] = bodygroupValue
	end

	target:SetSkin(skin)
	character:SetData("groups", groups)
	character:SetData("skin", skin)
	character:Save()

	ix.log.Add(client, "bodygroupEditor", target)
end)
