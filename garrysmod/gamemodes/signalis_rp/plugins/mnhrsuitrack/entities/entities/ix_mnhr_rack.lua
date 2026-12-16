ENT.Type = "anim"
ENT.PrintName = "MNHR Suit Rack"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.PopulateEntityInfo = true
ENT.SuitOffset = Vector(0, 0, 10.5)
ENT.SuitAngles = Angle(0, 0, 0)

local function GetPlugin()
	return ix.plugin.Get("mnhrsuitrack")
end

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "ContainsSuit")
end

if (SERVER) then
	function ENT:CleanupLegacyMountedProps()
		local plugin = GetPlugin()
		local suitModel = ((plugin and plugin.suitModel) or "models/mnhr suit/mnhr suit.mdl"):lower()
		local mountPos = self:LocalToWorld(self.SuitOffset)

		for _, candidate in ipairs(ents.FindInSphere(mountPos, 18)) do
			if (candidate:GetClass() == "prop_physics" and candidate:GetModel():lower() == suitModel) then
				candidate:Remove()
			end
		end
	end

	function ENT:EnsurePhysics(forceFrozen)
		local plugin = GetPlugin()
		local model = self:GetModel()

		if (!isstring(model) or model == "" or string.lower(model) == "models/error.mdl") then
			self:SetModel((plugin and plugin.rackModel) or "models/mnhr_support/mnhr_support.mdl")
		end

		local wasFrozen = forceFrozen
		local oldPhys = self:GetPhysicsObject()

		if (wasFrozen == nil and IsValid(oldPhys)) then
			wasFrozen = !oldPhys:IsMoveable()
		end

		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self:SetCollisionGroup(COLLISION_GROUP_NONE)

		local phys = self:GetPhysicsObject()

		if (!IsValid(phys)) then
			local mins, maxs = self:GetModelBounds()

			if (mins and maxs and !mins:IsEqualTol(maxs, 1)) then
				self:PhysicsInitBox(mins, maxs)
				self:SetCollisionBounds(mins, maxs)
				self:EnableCustomCollisions(true)
				phys = self:GetPhysicsObject()
			end
		end

		if (IsValid(phys)) then
			phys:EnableMotion(wasFrozen != true)

			if (wasFrozen == true) then
				phys:Sleep()
			else
				phys:Wake()
			end
		end

		return IsValid(phys)
	end

	function ENT:Initialize()
		local plugin = GetPlugin()

		self:SetModel((plugin and plugin.rackModel) or "models/mnhr_support/mnhr_support.mdl")
		self:EnsurePhysics(false)

		timer.Simple(0, function()
			if (IsValid(self)) then
				self:CleanupLegacyMountedProps()
				self:EnsurePhysics()
			end
		end)
	end

	function ENT:SpawnFunction(client, trace)
		local plugin = GetPlugin()
		local angles = (trace.HitPos - client:GetPos()):Angle()
		angles.r = 0
		angles.p = 0

		local entity = ents.Create("ix_mnhr_rack")
		entity:SetPos(trace.HitPos + Vector(0, 0, 4))
		entity:SetAngles(Angle(0, angles.y + 180, 0))
		entity:Spawn()

		if (plugin) then
			plugin:SaveData()
		end

		return entity
	end

	function ENT:StartTouch(entity)
		local plugin = GetPlugin()

		if (!plugin) then
			return
		end

		if (plugin.TryRackConsumeSuit and plugin:TryRackConsumeSuit(self, entity)) then
			return
		end

		if (plugin.TryRackAssistBackAttachmentDon) then
			plugin:TryRackAssistBackAttachmentDon(self, entity)
		end
	end

	function ENT:Touch(entity)
		local plugin = GetPlugin()

		if (plugin and plugin.TryRackAssistBackAttachmentDon) then
			plugin:TryRackAssistBackAttachmentDon(self, entity)
		end
	end

	function ENT:OnOptionSelected(client, option)
		local plugin = GetPlugin()

		if (!plugin) then
			return
		end

		if (option == "Don Mynah Suit") then
			plugin:DonFromRack(client, self)
		elseif (option == "Doff Mynah Suit") then
			plugin:DoffToRack(client, self)
		elseif (option == "Remove Mynah Suit") then
			plugin:RemoveSuitFromRack(client, self)
		elseif (option == "Detach Back Attachment") then
			plugin:DetachHostBackAttachment(client, self)
		elseif (option == "Doff Back Attachment") then
			plugin:DoffBackAttachmentUsingRack(client, self)
		end
	end
else
	local OCCUPIED_COLOR = Color(214, 122, 122, 255)
	local EMPTY_COLOR = Color(148, 183, 153, 255)

	function ENT:Initialize()
		local plugin = GetPlugin()
		local model = self:GetModel()

		if (!isstring(model) or model == "" or string.lower(model) == "models/error.mdl") then
			self:SetModel((plugin and plugin.rackModel) or "models/mnhr_support/mnhr_support.mdl")
		end

		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
	end

	function ENT:GetEntityMenu(client)
		local plugin = GetPlugin()
		local options = {}
		local containsSuit = self:GetContainsSuit()
		local wearing = client:GetNetVar("mnhrWearingSuit", false)

		if (containsSuit) then
			if (wearing) then
				options["Remove Mynah Suit"] = function()
					return true
				end
			else
				options["Don Mynah Suit"] = function()
					return true
				end

				options["Remove Mynah Suit"] = function()
					return true
				end
			end
		else
			if (wearing and plugin and plugin.CanClientDoffSuit and plugin:CanClientDoffSuit(client, false)) then
				options["Doff Mynah Suit"] = function()
					return true
				end
			elseif (wearing) then
				options["Servoshell Welded"] = function()
					return false
				end
			else
				options["Rack Empty"] = function()
					return false
				end
			end
		end

		if (self:GetNetVar("mnhrBackAttachmentPresent", false) == true) then
			options["Detach Back Attachment"] = function()
				return true
			end
		end

		if (wearing and plugin and plugin.HasPendingBackAttachmentDoff and plugin:HasPendingBackAttachmentDoff(client)
			and plugin.IsBackAttachmentSlotTaken and plugin:IsBackAttachmentSlotTaken(client)) then
			options["Doff Back Attachment"] = function()
				return true
			end
		end

		options["Cancel"] = function()
			return false
		end

		return options
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Servoshell Support Rack")
		name:SetBackgroundColor(ix.config.Get("color"))
		name:SizeToContents()

		local status = tooltip:AddRow("status")
		status:SetText(self:GetContainsSuit() and "SIGNAL: OCCUPIED" or "SIGNAL: EMPTY")
		status:SetTextColor(self:GetContainsSuit() and OCCUPIED_COLOR or EMPTY_COLOR)
		status:SizeToContents()

		if (self:GetContainsSuit() and self:GetNetVar("mnhrBackAttachmentPresent", false) == true) then
			local attachment = tooltip:AddRow("backAttachment")
			attachment:SetText("BACK ATTACHMENT: PRESENT")
			attachment:SetTextColor(OCCUPIED_COLOR)
			attachment:SizeToContents()
		end

		local description = tooltip:AddRow("description")
		description:SetText("Purpose built heavy-duty support fixture for MNHR servoshell storage and handling, especially the Rahmentyp S4 Servoshell.")
		description:SizeToContents()
	end

	function ENT:EnsurePreviewModel()
		if (IsValid(self.mnhrSuitPreview)) then
			return
		end

		local plugin = GetPlugin()
		local preview = ClientsideModel((plugin and plugin.suitModel) or "models/mnhr suit/mnhr suit.mdl", RENDERGROUP_OPAQUE)

		if (!IsValid(preview)) then
			return
		end

		preview:SetNoDraw(true)
		self.mnhrSuitPreview = preview
	end

	function ENT:Draw()
		self:DrawModel()

		if (!self:GetContainsSuit()) then
			if (IsValid(self.mnhrSuitPreview)) then
				self.mnhrSuitPreview:Remove()
				self.mnhrSuitPreview = nil
			end

			return
		end

		self:EnsurePreviewModel()

		if (!IsValid(self.mnhrSuitPreview)) then
			return
		end

		local preview = self.mnhrSuitPreview
		preview:SetPos(self:LocalToWorld(self.SuitOffset))
		preview:SetAngles(self:LocalToWorldAngles(self.SuitAngles))

		local appearance = self:GetNetVar("mnhrSuitAppearance")
		if (istable(appearance)) then
			preview:SetSkin(tonumber(appearance.skin) or 0)
			preview:SetMaterial(isstring(appearance.material) and appearance.material or "")

			local colorData = appearance.color or {}
			local r = tonumber(colorData.r) or 255
			local g = tonumber(colorData.g) or 255
			local b = tonumber(colorData.b) or 255
			local a = tonumber(colorData.a) or 255
			preview:SetRenderMode(RENDERMODE_TRANSCOLOR)
			preview:SetColor(Color(r, g, b, a))

			for i = 0, (preview:GetNumBodyGroups() - 1) do
				local groups = appearance.bodygroups
				local groupValue = istable(groups) and (groups[i] or groups[tostring(i)]) or nil
				preview:SetBodygroup(i, tonumber(groupValue) or 0)
			end
		else
			preview:SetSkin(0)
			preview:SetMaterial("")
			preview:SetRenderMode(RENDERMODE_TRANSCOLOR)
			preview:SetColor(color_white)
			for i = 0, (preview:GetNumBodyGroups() - 1) do
				preview:SetBodygroup(i, 0)
			end
		end

		preview:DrawModel()
	end

	function ENT:OnRemove()
		if (IsValid(self.mnhrSuitPreview)) then
			self.mnhrSuitPreview:Remove()
			self.mnhrSuitPreview = nil
		end
	end
end
