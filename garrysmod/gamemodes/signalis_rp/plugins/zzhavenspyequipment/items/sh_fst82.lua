ITEM.name = "FUNK-Gerät"
ITEM.description = "Funk-Spion-Transmitter (radio spying transmitter). Model FST-82."
ITEM.model = Model("models/eternalis/items/equipment/radio_module.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.35
ITEM.price = 1200
ITEM.category = "Tools"
ITEM.spyPlacement = ix.spy.PLACEMENT.FLEXIBLE

function ITEM:PaintOver(item, w, h)
	ix.spy.PaintRecordingIndicator(item, w, h)
end

function ITEM:GetDescription()
	local lines = {self.description}

	if (ix.spy.IsItemAdhered(self)) then
		lines[#lines + 1] = "Adhered in place."
	end

	return table.concat(lines, "\n")
end

ITEM.functions.StartRecording = {
	name = "Start Recording",
	icon = "icon16/bullet_red.png",
	OnRun = function(item)
		ix.spy.SetRecording(item, item.player, true)
		return false
	end,
	OnCanRun = function(item)
		if (item:GetData("recording", false)) then
			return false
		end

		return ix.spy.ItemPlacementMatches(item, item.spyPlacement) and ix.spy.CanManageDevice(item, item.player)
	end
}

ITEM.functions.StopRecording = {
	name = "Stop Recording",
	icon = "icon16/control_stop_blue.png",
	OnRun = function(item)
		ix.spy.SetRecording(item, item.player, false)
		return false
	end,
	OnCanRun = function(item)
		return item:GetData("recording", false) and ix.spy.CanManageDevice(item, item.player)
	end
}

ITEM.functions.SetFrequency = {
	name = "Set Frequency",
	icon = "icon16/wrench.png",
	OnClick = function(item)
		Derma_StringRequest(
			"FST-82 Frequency",
			"Enter the transmit frequency in MHz:",
			ix.spy.NormalizeFrequency(item:GetData("frequency", ix.config.Get("spyDefaultFrequency", "412.5"))),
			function(text)
				netstream.Start("ixSpySetFrequency", item:GetID(), text)
			end
		)

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.CanConfigureFst82Frequency(item, item.player) and !item:GetData("recording", false)
	end
}

ITEM.functions.SetLabel = {
	name = "Set Label",
	icon = "icon16/tag_blue.png",
	OnClick = function(item)
		Derma_StringRequest(
			"FST-82 Label",
			"Enter a label for this transmitter (shown on KRYP intercept receivers):",
			item:GetData("deviceName", string.format("FST-82 #%d", item:GetID())),
			function(text)
				netstream.Start("ixSpySetDeviceName", item:GetID(), text)
			end
		)

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.CanConfigureFst82Device(item, item.player)
	end
}

ITEM.functions.Adhere = ix.spy.ADHERE_ITEM_FUNCTION

ITEM.postHooks = ITEM.postHooks or {}

ITEM.postHooks.drop = function(item)
	ix.spy.SyncListenerState(item)
end

ITEM.postHooks.take = function(item)
	ix.spy.ClearAdhereData(item)
	ix.spy.SyncListenerState(item)
end

function ITEM:OnRemoved()
	if (SERVER) then
		if (ix.spy.IsParasiteDevice(self)) then
			local hostItem = ix.spy.GetParasiteHostItem(self)

			if (hostItem) then
				ix.spy.ClearParasiteHostData(hostItem)
			end
		elseif (ix.spy.HostItemHasParasite(self)) then
			ix.spy.ReleaseParasiteFromDeletedHost(self)
		end
	end

	ix.spy.UnregisterListener(self:GetID())
end

function ITEM:OnInstanced(invID, x, y)
	self:SetData("frequency", ix.spy.NormalizeFrequency(ix.config.Get("spyDefaultFrequency", "412.5")))
	self:SetData("deviceName", string.format("FST-82 #%d", self:GetID()))
end

function ITEM:OnLoadData()
	if (!self:GetData("frequency")) then
		self:SetData("frequency", ix.spy.NormalizeFrequency(ix.config.Get("spyDefaultFrequency", "412.5")))
	end

	if (!self:GetData("deviceName")) then
		self:SetData("deviceName", string.format("FST-82 #%d", self:GetID()))
	end
end

function ITEM:OnRestored()
	if (SERVER) then
		ix.spy.RestoreRecordingListener(self)
	end
end
