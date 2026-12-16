ENT.Type = "anim"
ENT.PrintName = "Payroll Terminal"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.Base = "base_gmodentity"

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		local ent = ents.Create("ix_wage_terminal")
		ent:SetPos(trace.HitPos + trace.HitNormal * 2)
		ent:SetAngles(trace.HitNormal:Angle())
		ent:Spawn()
		ent:Activate()

		return ent
	end

	function ENT:Initialize()
		local plugin = ix.plugin.Get("havenswages")
		self:SetModel(plugin and plugin.TERMINAL_MODEL or "models/pult/sig_pult.mdl")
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

		local plugin = ix.plugin.Get("havenswages")

		if (plugin and plugin.UseCollectTerminal) then
			plugin:UseCollectTerminal(activator, self)
		end
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Payroll Terminal")
		name:SizeToContents()

		local desc = tooltip:AddRowAfter("name", "description")
		desc:SetText("Collect rationmark paychecks from enrolled payroll.")
		desc:SizeToContents()
	end
end
