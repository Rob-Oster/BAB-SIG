ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Radio Repeater"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "radio_repeater"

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

		local entity = ents.Create("ix_haven_radio_repeater")

		if (!IsValid(entity)) then
			return
		end

		entity:SetPos(trace.HitPos + trace.HitNormal * 4)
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
		local model = (plugin and plugin.models and plugin.models.radio_repeater) or "models/props_se/propper/power_rec_4.mdl"
		local range = (plugin and plugin.radioRanges and plugin.radioRanges.radio_repeater) or 960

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

			timer.Simple(0, function()
				if (!IsValid(self)) then
					return
				end

				local hasNet = isstring(self:GetNetworkID()) and self:GetNetworkID() != ""

				if (!hasNet and ix.cs.net and ix.cs.net.AdoptNetworkFromNeighbors) then
					-- Repeaters can also chain off APs for mesh hops.
					ix.cs.net.AdoptNetworkFromNeighbors(self, 2048)
				end

				if ((!isstring(self:GetNetworkID()) or self:GetNetworkID() == "")) then
					for _, className in ipairs({"ix_haven_access_point", "ix_haven_radio_repeater"}) do
						for _, other in ipairs(ents.FindByClass(className)) do
							if (IsValid(other) and other != self) then
								local nid = other:GetNetworkID()

								if (isstring(nid) and nid != "" and other:GetPos():DistToSqr(self:GetPos()) <= (2048 * 2048)) then
									self:SetNetworkID(nid)
									self:SetSSID(other:GetSSID())
									break
								end
							end
						end

						if (isstring(self:GetNetworkID()) and self:GetNetworkID() != "") then
							break
						end
					end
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
			activator:Notify("Repeater has no mesh neighbor in range.")
			return
		end

		activator:Notify(string.format("Repeater mesh OK — SSID %s · range %.0f",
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

	list.Set("SpawnableEntities", "ix_haven_radio_repeater", {
		PrintName = ENT.PrintName,
		ClassName = "ix_haven_radio_repeater",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Radio Repeater")
		name:SizeToContents()

		local nid = self:GetNetworkID()
		local row = tooltip:AddRowAfter("name", "net")
		row:SetText((isstring(nid) and nid != "") and ("SSID: " .. tostring(self:GetSSID())) or "No mesh")
		row:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
