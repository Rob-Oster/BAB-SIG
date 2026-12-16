ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "BNCD-1"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "bncd"

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "NetworkID")
	self:NetworkVar("String", 1, "SSID")
	self:NetworkVar("String", 2, "UnitTag")
	self:NetworkVar("Float", 0, "RadioRange")
	self:NetworkVar("Bool", 0, "Online")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_haven_bncd")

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
		local model = (plugin and plugin.models and plugin.models.bncd) or "models/props_se/propper/power_rec_set_3.mdl"
		local range = (plugin and plugin.radioRanges and plugin.radioRanges.bncd) or 4096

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

		-- Restore sticky first — NetworkVars / online flag often clear on lua_refresh.
		if (ix.cs.infra and ix.cs.infra.RestoreSticky) then
			ix.cs.infra.RestoreSticky(self)
		end

		if (!self._ixCSPendingLoad) then
			if (!isstring(self:GetUnitTag()) or self:GetUnitTag() == "") then
				self:SetUnitTag("BNCD-1")
			end

			if ((self:GetRadioRange() or 0) <= 0) then
				self:SetRadioRange(range)
			end

			-- Only default ONLINE on a brand-new spawn (no saved sticky online flag).
			if (!istable(self.ixCSSticky) or self.ixCSSticky.online == nil) then
				self:SetOnline(true)
			end

			timer.Simple(0, function()
				if (!IsValid(self)) then
					return
				end

				-- Prefer meshing onto ship LAN; otherwise stand up its own wireless cell.
				-- Do not adopt a neighbor network if we already have a sticky/saved network id.
				local hasNet = isstring(self:GetNetworkID()) and self:GetNetworkID() != ""

				if (!hasNet and ix.cs.net and ix.cs.net.AdoptNetworkFromNeighbors) then
					ix.cs.net.AdoptNetworkFromNeighbors(self, 8192)
				end

				if (!isstring(self:GetNetworkID()) or self:GetNetworkID() == "") then
					self:SetNetworkID(ix.cs.NewID("n"))
				end

				if (!isstring(self:GetSSID()) or self:GetSSID() == "") then
					self:SetSSID("DREI-STERNE")
				end

				if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
					ix.cs.infra.CaptureSticky(self)
				end

				if (ix.cs.net and ix.cs.net.RegisterBncd) then
					ix.cs.net.RegisterBncd(self)
				end
			end)
		end

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end
	end

	function ENT:ApplySavedRow(row)
		if (isstring(row.networkId) and row.networkId != "") then
			self:SetNetworkID(row.networkId)
		elseif (!isstring(self:GetNetworkID()) or self:GetNetworkID() == "") then
			self:SetNetworkID(ix.cs.NewID("n"))
		end

		if (isstring(row.ssid) and row.ssid != "") then
			self:SetSSID(row.ssid)
		elseif (!isstring(self:GetSSID()) or self:GetSSID() == "") then
			self:SetSSID("DREI-STERNE")
		end

		if (isstring(row.unitTag) and row.unitTag != "") then
			self:SetUnitTag(row.unitTag)
		elseif (!isstring(self:GetUnitTag()) or self:GetUnitTag() == "") then
			self:SetUnitTag("BNCD-1")
		end

		local plugin = ix.plugin.Get("havenscomputerscience")
		local fallback = (plugin and plugin.radioRanges and plugin.radioRanges.bncd) or 4096
		self:SetRadioRange(tonumber(row.radioRange) or fallback)
		self:SetOnline(row.online != false)

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end

		if (ix.cs.net and ix.cs.net.RegisterBncd) then
			ix.cs.net.RegisterBncd(self)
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

		self:SetOnline(!self:GetOnline())

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end

		if (ix.cs.net and ix.cs.net.RegisterBncd) then
			ix.cs.net.RegisterBncd(self)
		end

		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end

		activator:Notify(self:GetUnitTag() .. (self:GetOnline() and " uplink ONLINE." or " uplink OFFLINE."))
	end

	function ENT:OnRemove()
		if (ix.cs.net and ix.cs.net.UnregisterBncd) then
			ix.cs.net.UnregisterBncd(self)
		end

		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData and !ix.shuttingDown) then
			plugin:SaveData()
		end
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	list.Set("SpawnableEntities", "ix_haven_bncd", {
		PrintName = "BNCD-1 (Blackbox Walkie Talkie)",
		ClassName = "ix_haven_bncd",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText(tostring(self:GetUnitTag() != "" and self:GetUnitTag() or "BNCD-1"))
		name:SizeToContents()

		local row = tooltip:AddRowAfter("name", "role")
		row:SetText("A large central hub device for a room-sized BNCD unit. It's not clear what exactly makes a BNCD tick, but those that have been trained to work on them (namely Kranich and Segler units) are generally explicitly told to go nowhere near the core in the hub. The training for repairs solely involves the devices that connect through the hub to the core, and doctrine states that it must only be repaired, never replaced. The room of a BNCD array effectively replaces the need for a massive planetary communications array.")
		row:SizeToContents()

		local status = tooltip:AddRowAfter("role", "status")
		status:SetText(self:GetOnline() and "Radio Uplink Online" or "Radio Uplink Offline")
		status:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
