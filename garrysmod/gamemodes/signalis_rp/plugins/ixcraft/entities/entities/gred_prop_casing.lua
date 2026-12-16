--- Lightweight casing prop used by gred_emp_base EjectShell.
--- Full Gredwitch Base version is not required for Signalis emplacements;
--- ix_emp_base also overrides EjectShell for cannons.

AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Emplacement Casing"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.Model = "models/gredwitch/bombs/75mm_shell.mdl"
ENT.BodyGroupA = 1
ENT.BodyGroupB = 2

if (SERVER) then
	function ENT:Initialize()
		self:SetModel(self.Model or "models/gredwitch/bombs/75mm_shell.mdl")
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)

		if (self.BodyGroupA) then
			self:SetBodygroup(0, self.BodyGroupA)
		end

		if (self.BodyGroupB) then
			self:SetBodygroup(1, self.BodyGroupB)
		end

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:SetMass(5)
		end

		local lifetime = (gred and gred.CVars and gred.CVars.gred_sv_shell_remove_time and gred.CVars.gred_sv_shell_remove_time:GetFloat()) or 10

		timer.Simple(lifetime, function()
			if (IsValid(self)) then
				self:Remove()
			end
		end)
	end
end
