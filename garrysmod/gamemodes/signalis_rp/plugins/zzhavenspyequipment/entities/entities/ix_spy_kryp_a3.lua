AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "KRYP A3 Receiver"
ENT.Category = "Haven's Recording Equipment"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "ReceiverID")
	self:NetworkVar("String", 1, "Frequency")
	self:NetworkVar("Bool", 0, "Enabled")
end

function ENT:OnEnabledChanged(name, oldValue, newValue)
	self:SetSkin(newValue and 1 or 0)
end

if (SERVER) then
	function ENT:SpawnFunction(client, trace)
		local ent = ents.Create("ix_spy_kryp_a3")
		ent:SetPos(trace.HitPos)
		ent:SetAngles(trace.HitNormal:Angle())
		ent:Spawn()
		ent:Activate()

		ix.spy.SaveReceiverSource(ent)

		return ent
	end

	function ENT:Initialize()
		self:SetModel("models/props_se/propper/power_rec_set_1.mdl")
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self:PhysWake()

		if (!isstring(self.ixSpyReceiverID) or self.ixSpyReceiverID == "") then
			self.ixSpyReceiverID = ix.spy.GenerateReceiverID()
		end

		self:SetReceiverID(self.ixSpyReceiverID)
		self.devices = ix.spy.NormalizeReceiverDevices(self.ixSpyDevices)
		self.ixSpyDevices = nil
		self.radioLogMerged = self.ixSpyRadioLogMerged == true
		self.ixSpyRadioLogMerged = nil

		if (self:GetFrequency() == "") then
			self:SetFrequency(ix.spy.NormalizeFrequency(ix.config.Get("spyDefaultFrequency", "412.5")))
		end

		ix.spy.ApplyReceiverAppearance(self)
		ix.spy.RegisterReceiverEntity(self)
	end

	function ENT:OnRemove()
		ix.spy.UnregisterReceiverEntity(self)

		if (!ix.shuttingDown) then
			ix.spy.SaveReceiverSource(self)
		end
	end

	function ENT:Use(activator)
		if (!IsValid(activator) or !activator:IsPlayer()) then
			return
		end

		if (!ix.spy.PlayerCanAccessReceiver(activator, self)) then
			activator:Notify("You are too far from the receiver.")

			return
		end

		ix.spy.LogSpy(activator, "use_a3_receiver", ix.spy.FormatSpyReceiverRef(self))
		netstream.Start(activator, "ixSpyOpenReceiverMenu", self:GetReceiverID(), "a3")
	end

	function ENT:GetDevices()
		return istable(self.devices) and self.devices or {}
	end

	function ENT:SetDevices(devices)
		self.devices = ix.spy.NormalizeReceiverDevices(devices)
	end
else
	local glowMaterial = ix.util.GetMaterial("sprites/glow04_noz")

	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("KRYP A3 Receiver")
		name:SizeToContents()

		local freq = tooltip:AddRow("frequency")
		freq:SetText("Frequency: " .. ix.spy.NormalizeFrequency(self:GetFrequency() ~= "" and self:GetFrequency() or ix.config.Get("spyDefaultFrequency", "412.5")) .. " MHz")
		freq:SizeToContents()

		local status = tooltip:AddRow("status")
		status:SetText(self:GetEnabled() and "Receiver: armed" or "Receiver: disabled")
		status:SizeToContents()

		local desc = tooltip:AddRowAfter("status", "description")
		desc:SetText("Stationary cryptographic intercept receiver. Older generation field hardware.")
		desc:SizeToContents()
	end

	function ENT:Draw()
		self:DrawModel()

		local color = self:GetEnabled() and Color(80, 200, 80, 220) or Color(220, 40, 40, 220)
		local position = self:GetPos() + self:GetUp() * 12

		render.SetMaterial(glowMaterial)
		render.DrawSprite(position, 8, 8, color)
	end
end
