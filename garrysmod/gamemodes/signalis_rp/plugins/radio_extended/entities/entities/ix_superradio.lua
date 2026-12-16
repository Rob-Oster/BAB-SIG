AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Super Radio Station"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.superRadio = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "Frequency")
	self:NetworkVar("String", 1, "Channel")
	self:NetworkVar("Bool", 0, "Enabled")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_superradio")
		entity:SetPos(trace.HitPos + trace.HitNormal * 8)
		entity:SetAngles(Angle(0, client:EyeAngles().y + 180, 0))
		entity:Spawn()
		entity:Activate()

		return entity
	end

	function ENT:Initialize()
		self:SetModel("models/props_lab/reciever01b.mdl")
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self:SetFrequency("100.0")
		self:SetChannel("1")
		self:SetEnabled(true)

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:EnableMotion(false)
		end
	end

	function ENT:Use(client)
		if (!IsValid(client)) then
			return
		end

		client:Notify(string.format("Super radio station %s — %s MHz CH%s. Mics chatRange, speaks received radio. Admins: /SuperRadioConfigure /SuperRadioToggle",
			self:GetEnabled() and "ON" or "OFF",
			self:GetFrequency(),
			self:GetChannel()))
	end
end

if (CLIENT) then
	function ENT:Draw()
		self:DrawModel()
	end

	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local title = tooltip:AddRow("name")
		title:SetImportant()
		title:SetText("Super Radio Station")
		title:SizeToContents()

		local status = tooltip:AddRow("status")
		status:SetText(string.format("%s  %s MHz  CH%s",
			self:GetEnabled() and "ON" or "OFF",
			self:GetFrequency() or "100.0",
			self:GetChannel() or "1"))
		status:SizeToContents()
	end
end
