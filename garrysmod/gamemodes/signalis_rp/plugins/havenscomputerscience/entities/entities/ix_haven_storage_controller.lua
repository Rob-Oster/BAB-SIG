ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Storage Controller"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true
ENT.ixCSRole = "storage_controller"

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "ControllerID")
	self:NetworkVar("String", 1, "UnitTag")
	self:NetworkVar("Bool", 0, "Online")
	self:NetworkVar("Bool", 1, "PairingMode")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_haven_storage_controller")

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
		local model = (plugin and plugin.models and plugin.models.storage_controller)
			or (plugin and plugin.models and plugin.models.server_rack)
			or "models/props_se/propper/power_rec_set_1.mdl"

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

		self.ixCSMePasswords = self.ixCSMePasswords or {}
		self.ixCSMePairedMacs = self.ixCSMePairedMacs or {}
		self.ixCSMeAuthorized = self.ixCSMeAuthorized or {}

		if (!self._ixCSPendingLoad) then
			if (!isstring(self:GetControllerID()) or self:GetControllerID() == "") then
				self:SetControllerID(ix.cs.NewID("sc"))
			end

			if (!isstring(self:GetUnitTag()) or self:GetUnitTag() == "") then
				self:SetUnitTag("ME-CTRL")
			end

			if (!istable(self.ixCSSticky) or self.ixCSSticky.online == nil) then
				self:SetOnline(true)
			end

			self:SetPairingMode(false)
		end

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end
	end

	function ENT:ApplySavedRow(row)
		if (isstring(row.controllerId) and row.controllerId != "") then
			self:SetControllerID(row.controllerId)
		elseif (!isstring(self:GetControllerID()) or self:GetControllerID() == "") then
			self:SetControllerID(ix.cs.NewID("sc"))
		end

		if (isstring(row.unitTag) and row.unitTag != "") then
			self:SetUnitTag(row.unitTag)
		elseif (!isstring(self:GetUnitTag()) or self:GetUnitTag() == "") then
			self:SetUnitTag("ME-CTRL")
		end

		self:SetOnline(row.online != false)
		self:SetPairingMode(row.pairingMode == true)
		self.ixCSMePasswords = istable(row.mePasswords) and row.mePasswords or {}
		self.ixCSMePairedMacs = istable(row.mePairedMacs) and row.mePairedMacs or {}
		self.ixCSMeAuthorized = istable(row.meAuthorized) and row.meAuthorized or {}

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(self)
		end
	end

	function ENT:GetEntityMenu(client)
		local options = {}

		options[self:GetOnline() and "Power Off" or "Power On"] = true
		options["Pairing Mode"] = true
		options["Password Book"] = true
		options["Pair Monitor MAC"] = true
		options["Authorized Devices"] = true
		options["Cancel"] = false

		return options
	end

	function ENT:OnOptionSelected(client, option, data)
		if (!IsValid(client) or !client:IsPlayer()) then
			return
		end

		if ((client.ixCSNextUse or 0) > CurTime()) then
			return
		end

		client.ixCSNextUse = CurTime() + 0.35

		if (option == "Cancel") then
			return
		end

		if (option == "Power On" or option == "Power Off") then
			self:SetOnline(!self:GetOnline())

			if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
				ix.cs.infra.CaptureSticky(self)
			end

			if (ix.cs.infra and ix.cs.infra.QueueSave) then
				ix.cs.infra.QueueSave()
			end

			client:Notify(self:GetUnitTag() .. (self:GetOnline() and " ONLINE." or " OFFLINE."))
			return
		end

		if (ix.cs.me and ix.cs.me.OpenControllerPanel) then
			ix.cs.me.OpenControllerPanel(client, self, option)
		end
	end

	function ENT:Use(activator)
		-- Helix entity menu path handles interaction when GetEntityMenu exists.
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

	list.Set("SpawnableEntities", "ix_haven_storage_controller", {
		PrintName = "Storage Controller",
		ClassName = "ix_haven_storage_controller",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:GetEntityMenu(client)
		local options = {}

		options[self:GetOnline() and "Power Off" or "Power On"] = true
		options["Pairing Mode"] = true
		options["Password Book"] = true
		options["Pair Monitor MAC"] = true
		options["Authorized Devices"] = true
		options["Cancel"] = false

		return options
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText(tostring(self:GetUnitTag() != "" and self:GetUnitTag() or "Storage Controller"))
		name:SizeToContents()

		local role = tooltip:AddRowAfter("name", "role")
		role:SetText("Storage network controller")
		role:SizeToContents()

		local status = tooltip:AddRowAfter("role", "status")
		status:SetText(self:GetOnline() and "ONLINE" or "OFFLINE")
		status:SizeToContents()

		if (self:GetPairingMode()) then
			local pair = tooltip:AddRowAfter("status", "pairing")
			pair:SetText("Pairing mode ACTIVE")
			pair:SizeToContents()
		end
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
