ITEM.name = "GEST-Kabel"
ITEM.description = "Operational body-worn transmitter cable."
ITEM.model = Model("models/illusion/eftcontainers/chain.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.1
ITEM.price = 5
ITEM.category = "Tools"
ITEM.spyPlacement = ix.spy.PLACEMENT.WEARABLE

function ITEM:PaintOver(item, w, h)
	ix.spy.PaintRecordingIndicator(item, w, h)
end

function ITEM:GetDescription()
	return ix.spy.BuildRecordingItemDescription(
		self,
		"Designed to be concealed on your person while recording."
	)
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

		return !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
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
		return item:GetData("recording", false) and !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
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
		return !IsValid(item.entity) and ix.spy.CanManageDevice(item, item.player)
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

function ITEM:OnRemoved()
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
