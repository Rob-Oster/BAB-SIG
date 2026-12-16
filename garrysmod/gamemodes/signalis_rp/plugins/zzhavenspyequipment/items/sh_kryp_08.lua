ITEM.name = "KRYP-08 Receiver"
ITEM.description = "Portable cryptographic intercept receiver. State-of-the-art successor to the KRYP A3 field unit."
ITEM.model = Model("models/mosi/fallout4/props/junk/distresspulser.mdl")
ITEM.width = 2
ITEM.height = 2
ITEM.weight = 0.45
ITEM.price = 2400
ITEM.category = "Tools"
ITEM.outfitCategory = "back"

function ITEM:GetSkin()
	return self:GetData("enabled", false) and 1 or 0
end

function ITEM:PaintOver(item, w, h)
	if (!item or !item.GetData) then
		return
	end

	if (item:GetData("enabled", false)) then
		surface.SetDrawColor(80, 200, 80, 220)
		surface.DrawRect(w - 10, h - 10, 6, 6)
	else
		surface.SetDrawColor(220, 40, 40, 220)
		surface.DrawRect(w - 10, h - 10, 6, 6)
	end
end

function ITEM:GetDescription()
	local freq = ix.spy.NormalizeFrequency(self:GetData("frequency", ix.config.Get("spyDefaultFrequency", "412.5")))
	local armed = self:GetData("enabled", false)
	local lines = {
		self.description,
		"Frequency: " .. freq .. " MHz",
		"Status: " .. (armed and "armed" or "disabled"),
		"Carry this unit to intercept matching FST-82 transmissions.",
	}

	return table.concat(lines, "\n")
end

function ITEM:GetReceiverID()
	return tostring(self:GetData("receiverID", ""))
end

function ITEM:GetFrequency()
	return ix.spy.NormalizeFrequency(self:GetData("frequency", ix.config.Get("spyDefaultFrequency", "412.5")))
end

function ITEM:GetEnabled()
	return self:GetData("enabled", false) == true
end

function ITEM:SetEnabled(state)
	if (SERVER) then
		-- noCheckEntity + explicit sync: keep the full item.data off a dropped receiver's netvar
		self:SetData("enabled", state == true, nil, nil, true)
		ix.spy.SyncItemWorldEntity(self)
	else
		self:SetData("enabled", state == true)
	end
end

function ITEM:GetDevices()
	-- devices live in the server shadow; GetData resolves them without networking
	return ix.spy.NormalizeReceiverDevices(self:GetData("devices"))
end

function ITEM:SetDevices(devices)
	if (SERVER) then
		-- intercepts land per line; noSave + queue so the row saves merged, not per line
		ix.spy.SetItemDataNoEntity(self, "devices", ix.spy.NormalizeReceiverDevices(devices), nil, true)
		ix.spy.QueueItemDataSave(self)

		if (IsValid(self.entity) and ix.spy.SyncItemWorldEntity) then
			ix.spy.SyncItemWorldEntity(self)
		end
	else
		self:SetData("devices", ix.spy.NormalizeReceiverDevices(devices))
	end
end

function ITEM:EnsureReceiverIdentity()
	if (self:GetReceiverID() == "") then
		self:SetData("receiverID", ix.spy.GenerateReceiverID())
	end

	if (!self:GetData("frequency")) then
		self:SetData("frequency", ix.spy.NormalizeFrequency(ix.config.Get("spyDefaultFrequency", "412.5")))
	end

	if (self:GetData("devices") == nil) then
		self:SetData("devices", {})
	end
end

local function GetReceiverItem(item)
	return ix.spy.ResolveReceiverItem(item)
end

local function CanUseReceiver(item)
	item = GetReceiverItem(item)

	return ix.spy.CanManageDevice(item, item.player) and item:GetReceiverID() != ""
end

ITEM.functions.BrowseIntercepts = {
	name = "Browse Intercepts",
	icon = "icon16/application_view_list.png",
	OnClick = function(item)
		item = GetReceiverItem(item)
		netstream.Start("ixSpyOpenReceiverBrowser", item:GetReceiverID())

		return false
	end,
	OnCanRun = CanUseReceiver
}

ITEM.functions.ArmReceiver = {
	name = "Arm Receiver",
	icon = "icon16/bullet_green.png",
	OnClick = function(item)
		item = GetReceiverItem(item)
		netstream.Start("ixSpySetReceiverArmed", item:GetReceiverID(), 1)

		return false
	end,
	OnCanRun = function(item)
		item = GetReceiverItem(item)

		return CanUseReceiver(item) and !item:GetEnabled()
	end
}

ITEM.functions.DisarmReceiver = {
	name = "Disarm Receiver",
	icon = "icon16/bullet_red.png",
	OnClick = function(item)
		item = GetReceiverItem(item)
		netstream.Start("ixSpySetReceiverArmed", item:GetReceiverID(), 0)

		return false
	end,
	OnCanRun = function(item)
		item = GetReceiverItem(item)

		return CanUseReceiver(item) and item:GetEnabled()
	end
}

ITEM.functions.SetFrequency = {
	name = "Set Frequency",
	icon = "icon16/wrench.png",
	OnClick = function(item)
		item = GetReceiverItem(item)

		Derma_StringRequest(
			"Receiver Frequency",
			"Enter the receive frequency in MHz:",
			item:GetFrequency(),
			function(text)
				netstream.Start("ixSpySetReceiverFrequency", item:GetReceiverID(), text)
			end
		)

		return false
	end,
	OnCanRun = function(item)
		item = GetReceiverItem(item)

		return CanUseReceiver(item) and !item:GetEnabled()
	end
}

ITEM.functions.ClearIntercepts = {
	name = "Clear All Intercepts",
	icon = "icon16/delete.png",
	OnClick = function(item)
		item = GetReceiverItem(item)

		ix.spy.ConfirmDestroyRecord(function()
			netstream.Start("ixSpyClearReceiverIntercepts", item:GetReceiverID())
		end)

		return false
	end,
	OnCanRun = function(item)
		item = GetReceiverItem(item)

		return CanUseReceiver(item) and !item:GetEnabled()
	end
}

function ITEM:OnEntityCreated(entity)
	if (SERVER) then
		self:EnsureReceiverIdentity()

		if (IsValid(entity)) then
			entity:SetSkin(self:GetSkin())
		end
	end
end

function ITEM:OnInstanced(invID, x, y)
	self:EnsureReceiverIdentity()
	self:SetData("enabled", false)
end

function ITEM:OnLoadData()
	self:EnsureReceiverIdentity()
end

function ITEM:OnRestored()
	if (SERVER) then
		self:EnsureReceiverIdentity()

		local devices = self:GetData("devices")

		if (istable(devices) and ix.spy.TrimReceiverDeviceLogs(devices)) then
			ix.spy.SetItemDataNoEntity(self, "devices", devices)
		end
	end
end
