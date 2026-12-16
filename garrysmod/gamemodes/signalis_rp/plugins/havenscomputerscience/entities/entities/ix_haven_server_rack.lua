ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Server Rack"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "server_rack"

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "MachineID")
	self:NetworkVar("String", 1, "NetworkID")
	self:NetworkVar("String", 2, "SSID")
	self:NetworkVar("Float", 0, "RadioRange")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_haven_server_rack")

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
		local model = (plugin and plugin.models and plugin.models.server_rack) or "models/props_se/propper/power_rec_set_1.mdl"
		local range = (plugin and plugin.radioRanges and plugin.radioRanges.server_rack) or 2048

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
			if (!isstring(self:GetMachineID()) or self:GetMachineID() == "") then
				self:SetMachineID(ix.cs.NewID("m"))
			end

			if (!isstring(self:GetNetworkID()) or self:GetNetworkID() == "") then
				self:SetNetworkID(ix.cs.NewID("n"))
			end

			if (!isstring(self:GetSSID()) or self:GetSSID() == "") then
				self:SetSSID("DREI-STERNE")
			end

			if ((self:GetRadioRange() or 0) <= 0) then
				self:SetRadioRange(range)
			end

			if (ix.cs.machines and ix.cs.machines.Ensure) then
				ix.cs.machines.Ensure(self:GetMachineID())
			end
		end

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end
	end

	function ENT:ApplySavedRow(row)
		if (isstring(row.machineId) and row.machineId != "") then
			self:SetMachineID(row.machineId)
			ix.cs.machines.Ensure(row.machineId, nil, row.machineState)
		end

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

		local plugin = ix.plugin.Get("havenscomputerscience")
		local fallback = (plugin and plugin.radioRanges and plugin.radioRanges.server_rack) or 2048
		self:SetRadioRange(tonumber(row.radioRange) or fallback)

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

		if (ix.cs and ix.cs.machines and ix.cs.machines.OpenFor) then
			ix.cs.machines.OpenFor(activator, self)
		end
	end

	function ENT:OnRemove()
		local id = self:GetMachineID()

		if (isstring(id) and id != "" and ix.cs.machines and ix.cs.machines.Persist) then
			ix.cs.machines.Persist(id)
		end

		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData and !ix.shuttingDown) then
			plugin:SaveData()
		end
	end
end

if (CLIENT) then
	ENT.PopulateEntityInfo = true

	list.Set("SpawnableEntities", "ix_haven_server_rack", {
		PrintName = ENT.PrintName,
		ClassName = "ix_haven_server_rack",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Server Rack")
		name:SizeToContents()

		local ssid = self:GetSSID()
		local row = tooltip:AddRowAfter("name", "ssid")
		row:SetText("SSID: " .. tostring(ssid != "" and ssid or "—"))
		row:SizeToContents()

		local mid = self:GetMachineID()

		if (isstring(mid) and mid != "") then
			local mrow = tooltip:AddRowAfter("ssid", "machine")
			mrow:SetText(mid)
			mrow:SizeToContents()
		end
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
