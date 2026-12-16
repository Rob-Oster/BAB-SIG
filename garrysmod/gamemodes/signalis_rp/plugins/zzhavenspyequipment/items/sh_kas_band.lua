ITEM.name = "KAS-Band"
ITEM.description = "Kassettenband magnetic cassette tape for KAS-Loggers."
ITEM.model = Model("models/eternalis/items/technical/vcr_cassette.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.price = 25
ITEM.category = "Tools"

function ITEM:GetSkin()
	local label = string.Trim(tostring(self:GetData("label", "")))

	if (label != "") then
		return 0
	end

	return 1
end

function ITEM:GetName()
	local label = self:GetData("label", "")

	if (label != "") then
		return "KAS-Band (" .. label .. ")"
	end

	return self.name
end

function ITEM:GetDescription()
	local label = self:GetData("label", "")
	local lines = {
		self.description,
		"Label: " .. (label != "" and label or "none"),
	}

	if (self:GetData("inLogger", false)) then
		lines[#lines + 1] = "Inserted in a KAS-Logger."
	end

	return table.concat(lines, "\n")
end

function ITEM:CanTransfer(oldInventory, newInventory)
	if (self:GetData("inLogger", false)) then
		return false
	end
end

ITEM.functions.combine = {
	OnCanRun = function(tape, data)
		local logger = data and data[1] and ix.item.instances[data[1]]
		local client = tape.player or (CLIENT and LocalPlayer() or nil)

		if (!logger) then
			return false
		end

		return select(1, ix.spy.CanInsertTapeIntoLogger(logger, tape, client))
	end,
	OnRun = function(tape, data)
		local logger = data and data[1] and ix.item.instances[data[1]]

		ix.spy.InsertTapeIntoLogger(tape.player, logger, tape)

		return false
	end,
}

ITEM.functions.LabelTape = {
	name = "Label Tape",
	icon = "icon16/tag_blue.png",
	OnClick = function(item)
		Derma_StringRequest(
			"KAS-Band Label",
			"Enter a label for this cassette:",
			item:GetData("label", ""),
			function(text)
				netstream.Start("ixSpySetTapeLabel", item:GetID(), text)
			end
		)

		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and !item:GetData("inLogger", false)
	end
}

ITEM.functions.EraseTape = {
	name = "Erase Tape",
	icon = "icon16/delete.png",
	OnClick = function(item)
		ix.spy.ConfirmDestroyRecord(function()
			netstream.Start("ixSpyEraseTape", item:GetID())
		end)

		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and !item:GetData("inLogger", false)
	end
}

ITEM.functions.FinishCopyTape = {
	name = "Finish Copying Tape",
	icon = "icon16/page_copy.png",
	OnRun = function(item)
		if (SERVER) then
			ix.spy.FinishTapeCopy(item.player, item:GetID())
		end

		return false
	end,
	OnCanRun = function(item)
		if (CLIENT) then
			return ix.spy.ClientCanFinishTapeCopy(item)
		end

		return select(1, ix.spy.CanFinishTapeCopy(item.player, item))
	end,
}

function ITEM:OnInstanced(invID, x, y)
	self:SetData("entries", {})
	self:SetData("label", "")
	self:SetData("speakerNames", {})
end

function ITEM:OnRestored()
	if (!istable(self:GetData("entries"))) then
		self:SetData("entries", {})
	end
	
	if (SERVER) then
		ix.spy.FreezeItemLogStore(self, "entries")
	end
end
