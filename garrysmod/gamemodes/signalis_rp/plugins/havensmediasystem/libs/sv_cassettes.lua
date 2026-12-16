if not SERVER then return end

ix.havenMedia = ix.havenMedia or {}

local function findInvItem(client, itemID)
	itemID = tonumber(itemID)
	if not itemID then return nil end

	local char = client:GetCharacter()
	if not char then return nil end

	local inv = char:GetInventory()
	if not inv then return nil end

	local item = inv:GetItemByID(itemID)
	if item then
		return item
	end

	-- Fallback: search item instances owned by this character
	local inst = ix.item.instances[itemID]
	if inst and inst.GetOwner and inst:GetOwner() == client then
		return inst
	end

	return nil
end

function ix.havenMedia.HandleCassetteEdit(client, payload)
	local item = findInvItem(client, payload.itemID)
	if not item or not item.isCassette then
		return false, "Cassette not found."
	end

	local entries = payload.entries
	if not istable(entries) then
		return false, "Invalid entries."
	end

	local cleaned = {}
	for _, entry in ipairs(entries) do
		if #cleaned >= 32 then break end

		local source = tostring(entry.url or entry.source or "")
		local title = tostring(entry.title or "Untitled")
		local track, err = ix.havenMedia.BuildTrack(source, title)
		if track then
			cleaned[#cleaned + 1] = track
		elseif err and #entries == 1 then
			return false, err
		end
	end

	item:SetData("mediaEntries", cleaned)
	return true, "Cassette saved (" .. #cleaned .. " tracks)."
end

function ix.havenMedia.HandleCassettePlayerAction(client, action, payload)
	local playerItem = findInvItem(client, payload.playerItemID)
	if not playerItem or not playerItem.isCassettePlayer then
		return false, "Cassette player not found."
	end

	local slots = playerItem:GetData("slots", {})
	if not istable(slots) then slots = {} end

	local maxSlots = tonumber(playerItem.playerSlots) or 1

	if action == "cassettePlayerLoad" then
		local cassette = findInvItem(client, payload.cassetteItemID)
		if not cassette or not cassette.isCassette then
			return false, "Cassette not found."
		end

		local entries = cassette:GetData("mediaEntries", {})
		if not istable(entries) or #entries <= 0 then
			return false, "That cassette is blank."
		end

		if #slots >= maxSlots then
			return false, "No empty slots."
		end

		-- Store a snapshot of cassette contents + identity
		slots[#slots + 1] = {
			cassetteUniqueID = cassette.uniqueID,
			cassetteItemID = cassette:GetID(),
			cassetteName = cassette:GetName(),
			tracks = table.Copy(entries)
		}

		playerItem:SetData("slots", slots)

		-- Consume / remove cassette from inventory
		if cassette.Remove then
			cassette:Remove()
		end

		return true, "Loaded cassette into slot " .. #slots
	end

	if action == "cassettePlayerEject" then
		local index = math.floor(tonumber(payload.slotIndex) or 1)
		if index < 1 or index > #slots then
			return false, "Invalid slot."
		end

		local slot = table.remove(slots, index)
		playerItem:SetData("slots", slots)

		local uniqueID = slot and slot.cassetteUniqueID or "cassette_blank"
		if not ix.item.list[uniqueID] then
			uniqueID = "cassette_blank"
		end

		local inv = client:GetCharacter() and client:GetCharacter():GetInventory()
		if not inv then
			return false, "No inventory."
		end

		local tracks = slot and slot.tracks or {}
		inv:Add(uniqueID, 1, {
			mediaEntries = tracks
		})

		ix.havenMedia.StopLocalPlayerSession(client)
		return true, "Ejected cassette."
	end

	if action == "cassettePlayerPlay" then
		local index = math.floor(tonumber(payload.slotIndex) or 1)
		local trackIndex = math.floor(tonumber(payload.trackIndex) or 1)
		local slot = slots[index]

		if not slot or not istable(slot.tracks) or not slot.tracks[trackIndex] then
			return false, "No track in that slot."
		end

		local track = table.Copy(slot.tracks[trackIndex])
		ix.havenMedia.SetLocalPlayerSession(client, track)
		return true, "Playing: " .. (track.title or "Untitled")
	end

	if action == "cassettePlayerStop" then
		ix.havenMedia.StopLocalPlayerSession(client)
		return true, "Stopped."
	end

	return false, "Unknown action."
end
