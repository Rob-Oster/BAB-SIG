ENT.Type = "anim"
ENT.PrintName = "MNHR Suit"
ENT.Category = "Helix"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.bNoPersist = true
ENT.PopulateEntityInfo = true

local function GetPlugin()
	return ix.plugin.Get("mnhrsuitrack")
end

function ENT:SetupDataTables()
	self:NetworkVar("Float", 0, "ImmuneUntil")
end

if (SERVER) then
	function ENT:Initialize()
		local plugin = GetPlugin()

		self:SetModel((plugin and plugin.suitModel) or "models/mnhr suit/mnhr suit.mdl")
		self:EnsurePhysics(false)
		self:SetImmuneUntil(0)
	end

	function ENT:EnsurePhysics(forceFrozen)
		local plugin = GetPlugin()
		local model = self:GetModel()

		if (!isstring(model) or model == "" or string.lower(model) == "models/error.mdl") then
			self:SetModel((plugin and plugin.suitModel) or "models/mnhr suit/mnhr suit.mdl")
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

	function ENT:SpawnFunction(client, trace)
		local plugin = GetPlugin()
		local angles = (trace.HitPos - client:GetPos()):Angle()
		angles.r = 0
		angles.p = 0

		local entity = ents.Create("ix_mnhr_suit")
		entity:SetPos(trace.HitPos + Vector(0, 0, 4))
		entity:SetAngles(Angle(0, angles.y, 0))
		entity:Spawn()

		if (plugin) then
			plugin:SaveData()
		end

		return entity
	end

	function ENT:OnOptionSelected(client, option, data)
		local plugin = GetPlugin()

		if (!plugin) then
			return
		end

		if (option == "Don Mynah Suit Without Rack") then
			if (data == true) then
				plugin:BeginSuitAssistDon(client, self)
			end
		elseif (option == "Assist with Donning Mynah Suit") then
			plugin:CompleteSuitAssistDon(client, self)
		elseif (option == "Detach Back Attachment") then
			plugin:DetachHostBackAttachment(client, self)
		elseif (option == "Cancel") then
			plugin:CancelSuitAssistDon(client, self)
		end
	end
else
	local READY_COLOR = Color(148, 183, 153, 255)
	local PENDING_COLOR = Color(214, 197, 122, 255)

	function ENT:GetEntityMenu(client)
		local options = {}
		local pendingTarget = self:GetNetVar("mnhrPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrPendingDonUntil", 0)
		local isPending = IsValid(pendingTarget) and pendingUntil > CurTime()
		local wearing = client:GetNetVar("mnhrWearingSuit", false)
		local entity = self

		if (isPending) then
			if (pendingTarget != client) then
				options["Assist with Donning Mynah Suit"] = function()
					return true
				end
			else
				options["Awaiting Assistance"] = function()
					return false
				end
			end
		elseif (!wearing) then
			options["Don Mynah Suit Without Rack"] = function()
				Derma_Query(
					"Don Mynah Suit without rack?",
					"What would you like to do?",
					"Yes",
					function()
						ix.menu.NetworkChoice(entity, "Don Mynah Suit Without Rack", true)
					end,
					"No",
					function()
					end
				)

				return false
			end
		else
			options["Already Wearing Suit"] = function()
				return false
			end
		end

		if (!isPending and self:GetNetVar("mnhrBackAttachmentPresent", false) == true) then
			options["Detach Back Attachment"] = function()
				return true
			end
		end

		options["Cancel"] = function()
			-- If an assisted don is pending, let cancel notify server.
			if (isPending) then
				return true
			end

			return false
		end

		return options
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local name = tooltip:AddRow("name")
		name:SetImportant()
		name:SetText("Rahmentyp S4 Servoshell")
		name:SetBackgroundColor(ix.config.Get("color"))
		name:SizeToContents()

		local pendingTarget = self:GetNetVar("mnhrPendingDonTarget")
		local pendingUntil = self:GetNetVar("mnhrPendingDonUntil", 0)
		local pending = IsValid(pendingTarget) and pendingUntil > CurTime()

		local status = tooltip:AddRow("status")
		status:SetText(pending and "SIGNAL: ASSIST REQUIRED" or "SIGNAL: READY")
		status:SetTextColor(pending and PENDING_COLOR or READY_COLOR)
		status:SizeToContents()

		if (self:GetNetVar("mnhrBackAttachmentPresent", false) == true) then
			local attachment = tooltip:AddRow("backAttachment")
			attachment:SetText("BACK ATTACHMENT: PRESENT")
			attachment:SetTextColor(PENDING_COLOR)
			attachment:SizeToContents()
		end

		local description = tooltip:AddRow("description")
		description:SetText("Non-Kombatant MNHR frame. Servo-controlled Special modules: NUK, LSS, HYD, FKS, NAV. Donning and doffing typically require assistance without a rack to support you.")
		description:SizeToContents()
	end
end
