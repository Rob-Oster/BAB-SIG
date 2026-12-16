ITEM.name = "DKR-Gerät"
ITEM.description = "Daten-Kapsel-Recorder (data capsule recorder). Model DKR-12."
ITEM.model = Model("models/eternalis/items/equipment/radio_module.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.6
ITEM.price = 50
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
		return item:GetData("recording", false) and ix.spy.ItemPlacementMatches(item, item.spyPlacement) and ix.spy.CanManageDevice(item, item.player)
	end
}

ITEM.functions.ViewRecordings = {
	name = "View Recordings",
	icon = "icon16/book_open.png",
	OnRun = function(item)
		ix.spy.OpenLogsForClient(item.player, item)
		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end
}

ITEM.functions.ClearLogs = {
	name = "Clear Logs",
	icon = "icon16/delete.png",
	OnClick = function(item)
		ix.spy.ConfirmDestroyRecord(function()
			netstream.Start("ixSpyClearItemLogs", item:GetID())
		end)

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.CanManageDevice(item, item.player) and !item:GetData("recording", false)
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
	self:SetData("logs", {})
	self:SetData("speakerNames", {})
end

function ITEM:OnRestored()
	if (!istable(self:GetData("logs"))) then
		self:SetData("logs", {})
	end

	if (SERVER) then
		ix.spy.CompactItemLogStore(self, "logs")
		ix.spy.RestoreRecordingListener(self)
	end
end
