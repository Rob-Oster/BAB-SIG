AddCSLuaFile()

ENT = {}
ENT.Type = "anim"
ENT.PrintName = "Rot-Schreiber Type 4"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.Base = "base_gmodentity"
ENT.bNoPersist = true

ENT.PhysgunDisable = true

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		local ent = ents.Create("ix_writing_photocopier")
		ent:SetPos(trace.HitPos + trace.HitNormal * 2)
		ent:SetAngles(Angle(0, client:EyeAngles().y - 180, 0))
		ent:Spawn()
		ent:Activate()

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end

		return ent
	end

	function ENT:Initialize()
		local plugin = ix.plugin.Get("writing")

		self:SetModel(plugin and plugin.PHOTOCOPIER_MODEL or "models/signalis/furniture/sig_photocopier.mdl")
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(false)
			phys:Sleep()
		end
	end

	function ENT:Use(activator)
		if (!IsValid(activator) or !activator:IsPlayer()) then
			return
		end

		local plugin = ix.plugin.Get("writing")

		if (!plugin or !plugin.OpenPhotocopierMenu) then
			return
		end

		if ((activator.ixNextPhotocopierUse or 0) > CurTime()) then
			return
		end

		activator.ixNextPhotocopierUse = CurTime() + 0.75

		plugin:OpenPhotocopierMenu(activator, self)
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Rot-Schreiber Type 4")
		name:SizeToContents()

		local desc = tooltip:AddRowAfter("name", "description")
		desc:SetText("The largest and fastest copier of the Rot-Schreiber series. Trusted by AEON, administrators, and clerks alike.")
		desc:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
