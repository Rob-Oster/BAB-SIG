ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Personal Desktop"
ENT.Author = "Haven"
ENT.Category = "Haven Computers"
ENT.Spawnable = true
ENT.AdminOnly = false
ENT.AdminSpawnable = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "MachineID")
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		if (!trace.Hit) then
			return
		end

		local entity = ents.Create("ix_haven_desktop_computer")

		if (!IsValid(entity)) then
			return
		end

		entity:SetPos(trace.HitPos + trace.HitNormal * 2)
		entity:SetAngles(Angle(0, client:EyeAngles().y + 180, 0))
		entity:Spawn()
		entity:Activate()

		local plugin = ix.plugin.Get("havenscomputerscience")

		if (ix.cs.infra and ix.cs.infra.QueueSave) then
			ix.cs.infra.QueueSave()
		elseif (plugin and plugin.SaveData) then
			plugin:SaveData()
		end

		return entity
	end

	function ENT:Initialize()
		local plugin = ix.plugin.Get("havenscomputerscience")
		local models = plugin and plugin.models
		local model = (models and models.desktop) or "models/sig_computer/sig_computer.mdl"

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

		-- Restore sticky first — NetworkVars often clear on entity lua_refresh.
		if (ix.cs.infra and ix.cs.infra.RestoreSticky) then
			ix.cs.infra.RestoreSticky(self)
		end

		if (!self._ixCSPendingLoad) then
			if (!isstring(self:GetMachineID()) or self:GetMachineID() == "") then
				local id = (ix.cs and ix.cs.NewID and ix.cs.NewID("m")) or ("m_" .. tostring(os.time()) .. tostring(math.random(1000, 9999)))
				self:SetMachineID(id)

				if (ix.cs and ix.cs.machines and ix.cs.machines.Ensure) then
					ix.cs.machines.Ensure(id)
				end
			elseif (ix.cs and ix.cs.machines and ix.cs.machines.Ensure) then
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

			if (ix.cs.machines and ix.cs.machines.Ensure) then
				-- machineState is a Helix data-file backup if the SQL row was missing.
				ix.cs.machines.Ensure(row.machineId, nil, row.machineState)
			end
		elseif (!isstring(self:GetMachineID()) or self:GetMachineID() == "") then
			local id = ix.cs.NewID("m")
			self:SetMachineID(id)
			ix.cs.machines.Ensure(id)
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

		if (ix.cs and ix.cs.machines and ix.cs.machines.OpenFor) then
			ix.cs.machines.OpenFor(activator, self)
		end
	end

	function ENT:OnRemove()
		local id = self:GetMachineID()

		if (isstring(id) and id != "" and ix.cs and ix.cs.machines and ix.cs.machines.Persist) then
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

	list.Set("SpawnableEntities", "ix_haven_desktop_computer", {
		PrintName = ENT.PrintName,
		ClassName = "ix_haven_desktop_computer",
		Category = ENT.Category,
		AdminOnly = false
	})

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText(self.PrintName or "Personal Desktop")
		name:SizeToContents()

		local id = self:GetMachineID()

		if (isstring(id) and id != "") then
			local row = tooltip:AddRowAfter("name", "machine")
			row:SetText(id)
			row:SizeToContents()
		end
	end

	function ENT:Draw()
		self:DrawModel()
	end
end
