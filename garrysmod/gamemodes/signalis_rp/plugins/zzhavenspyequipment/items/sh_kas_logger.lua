ITEM.name = "KAS-Logger"
ITEM.description = "Kassetten-Audio-System magnetic tape recorder."
ITEM.model = Model("models/props_se/power_player_proton401_empty.mdl")
ITEM.width = 1
ITEM.height = 2
ITEM.weight = 0.9
ITEM.price = 10
ITEM.category = "Tools"
ITEM.spyPlacement = ix.spy.PLACEMENT.FLEXIBLE

local MODEL_EMPTY = "models/props_se/power_player_proton401_empty.mdl"
local MODEL_LOADED = "models/props_se/power_player_proton401.mdl"

function ITEM:GetModel()
	if (ix.spy.LoggerTapeSlotFilled(self)) then
		return MODEL_LOADED
	end

	return MODEL_EMPTY
end

function ITEM:PaintOver(item, w, h)
	ix.spy.PaintRecordingIndicator(item, w, h)
end

function ITEM:GetDescription()
	local tape = ix.spy.GetLoggerTape(self)
	local tapeID = tape and tape:GetID() or ix.spy.NormalizeItemID(self:GetData("tapeID"))
	local tapeLabel = tape and tape:GetData("label", "") or self:GetData("tapeLabel", "")
	local lines = {
		self.description,
		"Works while carried or deployed.",
		"Cassette: " .. (tapeID and (tapeLabel != "" and tapeLabel or ("KAS-Band #" .. tapeID)) or "none inserted"),
	}

	return table.concat(lines, "\n")
end

ITEM.functions.combine = {
	OnCanRun = function(logger, data)
		local tape = data and data[1] and ix.item.instances[data[1]]
		local client = logger.player or (CLIENT and LocalPlayer() or nil)

		if (!tape) then
			return false
		end

		return select(1, ix.spy.CanInsertTapeIntoLogger(logger, tape, client))
	end,
	OnRun = function(logger, data)
		local tape = data and data[1] and ix.item.instances[data[1]]

		ix.spy.InsertTapeIntoLogger(logger.player, logger, tape)

		return false
	end,
}

ITEM.functions.InsertTape = {
	name = "Insert Cassette",
	icon = "icon16/disk.png",
	OnClick = function(item)
		ix.spy.ResolveItemEntity(item)
		ix.spy.OpenInsertTapeMenu(item, item.player or LocalPlayer())

		return false
	end,
	OnCanRun = function(item)
		if (ix.spy.LoggerTapeSlotFilled(item) or item:GetData("recording", false)) then
			return false
		end

		return ix.spy.LoggerAllowsCassetteAccess(item) and ix.spy.CanManageDevice(item, item.player)
	end,
}

ITEM.functions.EjectTape = {
	name = "Eject Cassette",
	icon = "icon16/disk.png",
	OnRun = function(item)
		ix.spy.EjectTapeFromLogger(item.player, item)

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.LoggerAllowsCassetteAccess(item) and ix.spy.CanManageDevice(item, item.player) and ix.spy.LoggerTapeSlotFilled(item) and !item:GetData("recording", false)
	end,
}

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

		if (!ix.spy.LoggerTapeSlotFilled(item)) then
			return false
		end

		return ix.spy.ItemPlacementMatches(item, ix.spy.PLACEMENT.FLEXIBLE) and ix.spy.CanManageDevice(item, item.player)
	end,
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
	end,
}

ITEM.functions.ViewTape = {
	name = "Play Cassette",
	icon = "icon16/sound.png",
	OnRun = function(item)
		local tape = ix.spy.GetLoggerTape(item)

		if (tape) then
			ix.spy.OpenLogsForClient(item.player, tape)
		elseif (IsValid(item.player)) then
			item.player:Notify("No cassette inserted.")
		end

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.CanManageDevice(item, item.player) and ix.spy.LoggerTapeSlotFilled(item)
	end,
}

ITEM.functions.CopyTape = {
	name = "Copy Tape",
	icon = "icon16/page_copy.png",
	OnRun = function(item)
		if (SERVER) then
			ix.spy.BeginTapeCopy(item.player, item)
		end

		return false
	end,
	OnCanRun = function(item)
		local client = item.player or (CLIENT and LocalPlayer() or nil)

		if (!client or !ix.spy.CanManageDevice(item, client)) then
			return false
		end

		if (!ix.spy.LoggerAllowsCassetteAccess(item)) then
			return false
		end

		if (item:GetData("recording", false)) then
			return false
		end

		return ix.spy.GetLoggerStoredCount(item) > 0
	end,
}

ITEM.postHooks = ITEM.postHooks or {}

ITEM.postHooks.drop = function(item)
	ix.spy.SyncListenerState(item)

	if (SERVER and ix.spy.CancelTapeCopyForLogger) then
		ix.spy.CancelTapeCopyForLogger(item, "Tape copy cancelled because the recorder was dropped.")
	end
end

function ITEM:OnRemoved()
	ix.spy.UnregisterListener(self:GetID())

	if (SERVER and ix.spy.LoggerTapeSlotFilled(self)) then
		ix.spy.ReleaseTapeFromLogger(nil, self)
	end
end

function ITEM:OnInstanced(invID, x, y)
	self:SetData("tapeID", nil)
end

function ITEM:OnRestored()
	if (SERVER) then
		ix.spy.RestoreRecordingListener(self)
	end
end
