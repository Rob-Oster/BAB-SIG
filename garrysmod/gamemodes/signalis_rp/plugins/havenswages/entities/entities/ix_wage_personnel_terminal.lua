ENT.Type = "anim"
ENT.PrintName = "Payroll Management Terminal"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.Base = "base_gmodentity"

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Locked")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		local ent = ents.Create("ix_wage_personnel_terminal")
		ent:SetPos(trace.HitPos + trace.HitNormal * 2)
		ent:SetAngles(trace.HitNormal:Angle())
		ent:Spawn()
		ent:Activate()

		return ent
	end

	function ENT:Initialize()
		local plugin = ix.plugin.Get("havenswages")
		self:SetModel(plugin and plugin.PERSONNEL_TERMINAL_MODEL or "models/pult/sig_bigpult.mdl")
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self.Sessions = {}
		self.PasswordAttempts = {}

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

		if (plugin and plugin.UsePersonnelTerminal) then
			plugin:UsePersonnelTerminal(activator, self)
		end
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Payroll Management Terminal")
		name:SizeToContents()

		if (self:GetLocked()) then
			local locked = tooltip:AddRowAfter("name", "locked")
			locked:SetText("Password Protected")
			locked:SetBackgroundColor(Color(255, 0, 0, 255))
			locked:SizeToContents()
		end

		local desc = tooltip:AddRowAfter(self:GetLocked() and "locked" or "name", "description")
		desc:SetText("Configure payroll for nearby personnel who have surrendered their IDs.")
		desc:SizeToContents()
	end
end
