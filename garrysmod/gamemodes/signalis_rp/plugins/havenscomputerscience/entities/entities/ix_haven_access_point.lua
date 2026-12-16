ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Wireless Access Point"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "access_point"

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

		local entity = ents.Create("ix_haven_access_point")

		if (!IsValid(entity)) then
			return
		end

		entity:SetPos(trace.HitPos + trace.HitNormal * 8)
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
		local model = (plugin and plugin.models and plugin.models.access_point) or "models/props_se/propper/power_rec_5b.mdl"
		local range = (plugin and plugin.radioRanges and plugin.radioRanges.access_point) or 1280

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
			if ((self:GetRadioRange() or 0) <= 0) then
				self:SetRadioRange(range)
			end

			-- Mesh onto nearest router/rack network (no cables) only if we have no saved net.
			timer.Simple(0, function()
				if (!IsValid(self)) then
					return
				end

				local hasNet = isstring(self:GetNetworkID()) and self:GetNetworkID() != ""

				if (!hasNet and ix.cs.net and ix.cs.net.AdoptNetworkFromNeighbors) then
					ix.cs.net.AdoptNetworkFromNeighbors(self, 3072)
				end

				if (!isstring(self:GetSSID()) or self:GetSSID() == "") then
					self:SetSSID("DREI-STERNE")
				end

				if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
					ix.cs.infra.CaptureSticky(self)
				end
			end)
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

		local nid = self:GetNetworkID()

		if (!isstring(nid) or nid == "") then
			ix.cs.net.AdoptNetworkFromNeighbors(self, 3072)
			nid = self:GetNetworkID()
		end

		if (!isstring(nid) or nid == "") then
			activator:Notify("Access point has no backhaul — place near a router or server rack.")
			return
		end

		activator:Notify(string.format("AP linked — SSID %s · range %.0f",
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

	list.Set("SpawnableEntities", "ix_haven_access_point", {
		PrintName = ENT.PrintName,
		ClassName = "ix_haven_access_point",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Wireless Access Point")
		name:SizeToContents()

		local nid = self:GetNetworkID()
		local row = tooltip:AddRowAfter("name", "net")
		row:SetText((isstring(nid) and nid != "") and ("SSID: " .. tostring(self:GetSSID())) or "No backhaul")
		row:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
