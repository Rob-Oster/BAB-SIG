ITEM.name = "Cassette Player"
ITEM.description = "A portable player that accepts cassettes and plays them locally for you."
ITEM.category = "Media"
ITEM.width = 2
ITEM.height = 1
ITEM.model = "models/props_lab/citizenradio.mdl"
ITEM.playerSlots = 1
ITEM.isCassettePlayer = true

local function getSlots(item)
	local slots = item:GetData("slots", {})
	if not istable(slots) then
		slots = {}
	end

	local max = tonumber(item.playerSlots) or 1
	while #slots > max do
		table.remove(slots)
	end

	return slots
end

function ITEM:GetDescription()
	local slots = getSlots(self)
	local base = self.description or "A cassette player."
	return string.format("%s\nSlots: %d/%d", base, #slots, tonumber(self.playerSlots) or 1)
end

ITEM.functions.LoadCassette = {
	name = "Load Cassette",
	tip = "Insert a cassette from your inventory",
	icon = "icon16/add.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		local char = client:GetCharacter()
		if not char then return false end

		local inv = char:GetInventory()
		if not inv then return false end

		-- Find first cassette in inventory
		local cassette
		for _, invItem in pairs(inv:GetItems()) do
			if invItem.isCassette then
				cassette = invItem
				break
			end
		end

		if not cassette then
			if SERVER then
				ix.havenMedia.Toast(client, "You have no cassette to load.")
			end
			return false
		end

		if SERVER then
			ix.havenMedia.HandleCassettePlayerAction(client, "cassettePlayerLoad", {
				playerItemID = item:GetID(),
				cassetteItemID = cassette:GetID()
			})
		end

		return false
	end
}

ITEM.functions.EjectCassette = {
	name = "Eject Cassette",
	tip = "Remove the loaded cassette",
	icon = "icon16/delete.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			ix.havenMedia.HandleCassettePlayerAction(client, "cassettePlayerEject", {
				playerItemID = item:GetID(),
				slotIndex = 1
			})
		end

		return false
	end,
	OnCanRun = function(item)
		return #getSlots(item) > 0
	end
}

ITEM.functions.Play = {
	name = "Play",
	tip = "Play the first track on the loaded cassette",
	icon = "icon16/control_play_blue.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			ix.havenMedia.HandleCassettePlayerAction(client, "cassettePlayerPlay", {
				playerItemID = item:GetID(),
				slotIndex = 1,
				trackIndex = 1
			})
		end

		return false
	end,
	OnCanRun = function(item)
		return #getSlots(item) > 0
	end
}

ITEM.functions.PlaySelected = {
	name = "Choose Track",
	tip = "Open a prompt for track number",
	icon = "icon16/music.png",
	OnClick = function(item)
		local slots = getSlots(item)
		local slot = slots[1]
		if not slot or not slot.tracks or #slot.tracks <= 0 then
			return false
		end

		Derma_StringRequest("Play Track", "Track number 1-" .. #slot.tracks, "1", function(val)
			ix.havenMedia.SendAction("cassettePlayerPlay", {
				playerItemID = item:GetID(),
				slotIndex = 1,
				trackIndex = tonumber(val) or 1
			})
		end)

		return false
	end,
	OnRun = function()
		return false
	end,
	OnCanRun = function(item)
		return #getSlots(item) > 0
	end
}

ITEM.functions.Stop = {
	name = "Stop",
	tip = "Stop local cassette playback",
	icon = "icon16/control_stop_blue.png",
	OnRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end

		if SERVER then
			ix.havenMedia.HandleCassettePlayerAction(client, "cassettePlayerStop", {
				playerItemID = item:GetID()
			})
		end

		return false
	end
}
