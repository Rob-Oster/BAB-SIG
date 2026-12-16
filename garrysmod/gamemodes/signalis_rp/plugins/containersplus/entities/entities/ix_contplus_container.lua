
ENT.Type = "anim"
ENT.PrintName = "Contplus Container"
ENT.Category = "Helix"
ENT.Spawnable = false
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "ID")
	self:NetworkVar("Bool", 0, "Locked")
	self:NetworkVar("String", 0, "DisplayName")
end

if (SERVER) then
	function ENT:Initialize()
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self.receivers = {}

		local def = self.ixContplusDef
		if (def) then
			if (def.name) then
				self:SetDisplayName(def.name)
			end
			self:SetNWString("ixContplusDesc", def.description or "")
		end

		local physObj = self:GetPhysicsObject()
		if (IsValid(physObj)) then
			physObj:EnableMotion(true)
			physObj:Wake()
		end
	end

	function ENT:SetInventory(inventory)
		if (inventory) then
			self:SetID(inventory:GetID())
		end
	end

	function ENT:SetMoney(amount)
		self.money = math.max(0, math.Round(tonumber(amount) or 0))
	end

	function ENT:GetMoney()
		return self.money or 0
	end

	function ENT:OnRemove()
		local index = tonumber(self:GetID())
		-- inventory_id 0 is the world/equip bucket; never mass-delete it.
		if (!ix.shuttingDown and !self.ixIsSafe and ix.entityDataLoaded and index and index > 0) then
			local inventory = ix.item.inventories[index]
			if (inventory) then
				ix.item.inventories[index] = nil

				local query = mysql:Delete("ix_items")
					query:Where("inventory_id", index)
				query:Execute()

				query = mysql:Delete("ix_inventories")
					query:Where("inventory_id", index)
				query:Execute()

				hook.Run("ContainerRemoved", self, inventory)
			end
		end
	end

	function ENT:OpenInventory(activator)
		local inventory = self:GetInventory()
		if (inventory) then
			local name = self:GetDisplayName()
			local def = self.ixContplusDef or {}

			ix.storage.Open(activator, inventory, {
				name = name,
				entity = self,
				searchTime = ix.config.Get("containerOpenTime", 0.7),
				data = {money = self:GetMoney()},
				OnPlayerOpen = function()
					if (def.OnOpen) then
						def.OnOpen(self, activator)
					end
				end,
				OnPlayerClose = function()
					if (def.OnClose) then
						def.OnClose(self, activator)
					end
					ix.log.Add(activator, "closeContainer", name, inventory:GetID())
				end
			})

			if (self:GetLocked()) then
				self.Sessions = self.Sessions or {}
				self.Sessions[activator:GetCharacter():GetID()] = true
			end

			ix.log.Add(activator, "openContainer", name, inventory:GetID())
		end
	end

	function ENT:Use(activator)
		local inventory = self:GetInventory()
		if (inventory and (activator.ixNextOpen or 0) < CurTime()) then
			local character = activator:GetCharacter()
			if (character) then
				local def = self.ixContplusDef or {}
				if (self:GetLocked() and !(self.Sessions and self.Sessions[character:GetID()])) then
					self:EmitSound(def.locksound or "doors/default_locked.wav")
					if (!self.keypad) then
						net.Start("ixContainerPassword")
							net.WriteEntity(self)
						net.Send(activator)
					end
				else
					self:OpenInventory(activator)
				end
			end
			activator.ixNextOpen = CurTime() + 1
		end
	end
else
	ENT.PopulateEntityInfo = true

	local COLOR_LOCKED = Color(200, 38, 19, 200)
	local COLOR_UNLOCKED = Color(135, 211, 124, 200)

	function ENT:OnPopulateEntityInfo(tooltip)
		local desc = self:GetNWString("ixContplusDesc", "")
		local bLocked = self:GetLocked()

		surface.SetFont("ixIconsSmall")
		local iconText = bLocked and "P" or "Q"
		local iconWidth, iconHeight = surface.GetTextSize(iconText)

		if (tooltip:IsMinimal()) then
			local icon = tooltip:AddRow("icon")
			icon:SetFont("ixIconsSmall")
			icon:SetTextColor(bLocked and COLOR_LOCKED or COLOR_UNLOCKED)
			icon:SetText(iconText)
			icon:SizeToContents()
		end

		local title = tooltip:AddRow("name")
		title:SetImportant()
		title:SetText(self:GetDisplayName())
		title:SetBackgroundColor(ix.config.Get("color"))

		-- Helix ixTooltipRow:SizeToContents() resets inset to 4 when the title wraps (long names).
		local textInset = iconWidth + 8
		title:SetTextInset(textInset, 0)
		title:SizeToContents()
		title:SetTextInset(textInset, 0)

		if (!tooltip:IsMinimal()) then
			title.Paint = function(panel, width, height)
				panel:PaintBackground(width, height)
				surface.SetFont("ixIconsSmall")
				surface.SetTextColor(bLocked and COLOR_LOCKED or COLOR_UNLOCKED)
				surface.SetTextPos(4, height * 0.5 - iconHeight * 0.5)
				surface.DrawText(iconText)
			end
		end

		if (desc ~= "") then
			local description = tooltip:AddRow("description")
			description:SetText(desc)
			description:SizeToContents()
		end
	end
end

function ENT:GetInventory()
	return ix.item.inventories[self:GetID()]
end
