ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Wireless Router"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "router"

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "NetworkID")
	self:NetworkVar("String", 1, "SSID")
	self:NetworkVar("Float", 0, "RadioRange")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_haven_wireless_router")

		if (!IsValid(entity)) then
			return
		end

		entity:SetPos(trace.HitPos + trace.HitNormal * 2)
		entity:SetAngles(Angle(0, client:EyeAngles().y + 180, 0))
		entity:Spawn()
		entity:Activate()

		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end

		return entity
	end

	function ENT:Initialize()
		local plugin = ix.plugin.Get("havenscomputerscience")
		local model = (plugin and plugin.models and plugin.models.router) or "models/props_se/propper/power_rec_2.mdl"
		local range = (plugin and plugin.radioRanges and plugin.radioRanges.router) or 1792

		self:SetModel(model)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(false)
			phys:Sleep()
		end

		if (ix.cs.infra and ix.cs.infra.RestoreSticky) then
			ix.cs.infra.RestoreSticky(self)
		end

		if (!self._ixCSPendingLoad) then
			if (!isstring(self:GetNetworkID()) or self:GetNetworkID() == "") then
				self:SetNetworkID(ix.cs.NewID("n"))
			end

			if (!isstring(self:GetSSID()) or self:GetSSID() == "") then
				self:SetSSID("DREI-STERNE")
			end

			if ((self:GetRadioRange() or 0) <= 0) then
				self:SetRadioRange(range)
			end
		end

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end
	end

	function ENT:Use(activator)
		if (!IsValid(activator) or !activator:IsPlayer()) then
			return
		end

		if ((activator.ixCSNextUse or 0) > CurTime()) then
			return
		end

		activator.ixCSNextUse = CurTime() + 0.5

		activator:Notify(string.format("Router online — SSID %s · gateway 10.0.0.1 · range %.0f",
			tostring(self:GetSSID()), self:GetRadioRange() or 0))
	end

	function ENT:OnRemove()
		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData and !ix.shuttingDown) then
			plugin:SaveData()
		end
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	list.Set("SpawnableEntities", "ix_haven_wireless_router", {
		PrintName = ENT.PrintName,
		ClassName = "ix_haven_wireless_router",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Wireless Router")
		name:SizeToContents()

		local row = tooltip:AddRowAfter("name", "ssid")
		row:SetText("SSID: " .. tostring(self:GetSSID()))
		row:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
