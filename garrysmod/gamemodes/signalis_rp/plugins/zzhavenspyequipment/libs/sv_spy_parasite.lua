if (!SERVER) then
	return
end

function ix.spy.RegisterLogicalInventoryItem(item)
	if (!item or !item.GetID) then
		return
	end

	if ((tonumber(item.invID) or 0) != 0) then
		return
	end

	ix.item.inventories[0] = ix.item.inventories[0] or {}
	ix.item.inventories[0][item:GetID()] = item
end

function ix.spy.CollectParasiteDeviceIDs(character)
	local deviceIDs = {}
	local seen = {}

	if (!character) then
		return deviceIDs
	end

	ix.spy.ForEachCharacterItem(character, function(item)
		local deviceID = ix.spy.GetParasiteDeviceID(item)

		if (deviceID and !seen[deviceID]) then
			seen[deviceID] = true
			deviceIDs[#deviceIDs + 1] = deviceID
		end
	end)

	return deviceIDs
end

function ix.spy.LoadStowedParasiteDevicesForCharacter(character, callback)
	callback = callback or function() end

	local deviceIDs = ix.spy.CollectParasiteDeviceIDs(character)
	local finished = false

	local function finish()
		if (finished) then
			return
		end

		finished = true
		callback()
	end

	if (#deviceIDs == 0) then
		finish()

		return
	end

	local pending = #deviceIDs

	local function done()
		pending = pending - 1

		if (pending <= 0) then
			finish()
		end
	end

	-- don't let join stall if a DB callback is lost
	timer.Simple(10, finish)

	for _, deviceID in ipairs(deviceIDs) do
		local existing = ix.item.instances[deviceID]

		if (existing) then
			ix.spy.RegisterLogicalInventoryItem(existing)
			done()
		elseif (ix.spy.LoadItemInstanceFromDB) then
			ix.spy.LoadItemInstanceFromDB(deviceID, function(item)
				if (item) then
					ix.spy.RegisterLogicalInventoryItem(item)
				end

				done()
			end)
		else
			done()
		end
	end
end

function ix.spy.ReconcileParasiteHostState(hostItem, callback)
	callback = callback or function() end

	if (!hostItem or !ix.spy.HostItemHasParasite(hostItem)) then
		callback()

		return
	end

	local deviceID = ix.spy.GetParasiteDeviceID(hostItem)

	if (!deviceID) then
		callback()

		return
	end

	local hostID = hostItem:GetID()

	local function continueWithDevice(device)
		if (!hostID or !ix.item.instances[hostID]) then
			callback()

			return
		end

		hostItem = ix.item.instances[hostID]

		if (!hostItem or !ix.spy.HostItemHasParasite(hostItem)) then
			callback()

			return
		end

		if (!device) then
			ix.spy.ClearParasiteHostData(hostItem)
			callback()

			return
		end

		if (ix.spy.GetParasiteDeviceID(hostItem) != device:GetID()) then
			callback()

			return
		end

		if (ix.spy.GetParasiteHostItemID(device) != hostID) then
			device:SetData("parasiteHostItemID", hostID)
		end

		if (device:GetData("adhereMode") != ix.spy.ADHERE_MODE_PARASITE) then
			device:SetData("adhereMode", ix.spy.ADHERE_MODE_PARASITE)
			device:SetData("adhered", true)
		end

		ix.spy.RegisterLogicalInventoryItem(device)

		if (ix.spy.SyncListenerState) then
			ix.spy.SyncListenerState(device)
		end

		callback()
	end

	local device = ix.item.instances[deviceID]

	if (device) then
		continueWithDevice(device)

		return
	end

	if (!ix.spy.LoadItemInstanceFromDB) then
		callback()

		return
	end

	ix.spy.LoadItemInstanceFromDB(deviceID, continueWithDevice)
end

function ix.spy.ReconcileAllParasiteHosts()
	if (!ix.spy.ReconcileParasiteHostState) then
		return
	end

	for _, item in pairs(ix.item.instances) do
		if (ix.spy.HostItemHasParasite(item)) then
			ix.spy.ReconcileParasiteHostState(item)
		end
	end
end

function ix.spy.GiveDetachedParasiteDevice(client, deviceItem)
	if (!IsValid(client) or !deviceItem) then
		return false, "Invalid player or device."
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (inventory) then
		local x, y = inventory:FindEmptySlot(deviceItem.width, deviceItem.height, nil, deviceItem)

		if (x and y) then
			local ok, err = deviceItem:Transfer(inventory:GetID(), x, y, client)

			if (ok) then
				return true
			end

			if (err == "noFit") then
				return false, "You need inventory space to detach the device."
			end
		else
			return false, "You need inventory space to detach the device."
		end
	end

	deviceItem:Spawn(client)

	return true
end

function ix.spy.ReleaseParasiteFromDeletedHost(hostItem)
	if (!hostItem) then
		return
	end

	local deviceID = ix.spy.GetParasiteDeviceID(hostItem)
	local device = deviceID and ix.item.instances[deviceID]
	local dropPos = ix.spy.ResolveItemWorldPosition(hostItem)

	ix.spy.ClearParasiteHostData(hostItem)

	if (!device) then
		return
	end

	ix.spy.ClearParasiteDeviceData(device)
	ix.spy.ClearAdhereData(device)

	if (dropPos) then
		device:Spawn(dropPos, angle_zero)
	else
		device:Spawn(Vector(0, 0, 0), angle_zero)
	end

	ix.spy.SyncListenerState(device)
end

function ix.spy.DetachParasiteDevice(client, hostItem)
	if (!IsValid(client) or !hostItem) then
		return false, "Invalid target."
	end

	if (!ix.spy.CanDetachParasiteDevice(hostItem, client)) then
		return false, "You do not have the tools or training to remove that device."
	end

	if (!ix.spy.PlayerCanAccessItem(client, hostItem)) then
		return false, "You cannot reach that item."
	end

	local device = ix.spy.GetParasiteDeviceItem(hostItem)

	if (!device) then
		ix.spy.ClearParasiteHostData(hostItem)

		return false, "The attached device is no longer there."
	end

	ix.spy.ClearParasiteHostData(hostItem)
	ix.spy.ClearParasiteDeviceData(device)
	ix.spy.ClearAdhereData(device)

	local ok, err = ix.spy.GiveDetachedParasiteDevice(client, device)

	if (!ok) then
		return false, err or "Could not detach the device."
	end

	ix.spy.SyncListenerState(device)
	client:Notify("You detached the concealed device.")
	ix.spy.LogSpy(client, "detach_parasite",
		"device", device.uniqueID,
		"deviceID", device:GetID(),
		"host", hostItem.uniqueID,
		"hostID", hostItem:GetID())

	return true
end

function ix.spy.AdhereParasiteDevice(client, deviceItem, hostItem)
	if (!IsValid(client) or !deviceItem or !hostItem) then
		return false, "Invalid target."
	end

	if (!ix.spy.CanAdherePlantedDevice(deviceItem, client)) then
		return false, "You cannot adhere that device right now."
	end

	if (!ix.spy.CanHostSpyParasite(hostItem, deviceItem)) then
		return false, "You cannot conceal the device on that item."
	end

	if (!ix.spy.PlayerCanAccessItem(client, hostItem)) then
		local ent = ix.spy.FindItemEntity(hostItem:GetID())

		if (!IsValid(ent) or ent:GetPos():Distance(client:GetPos()) > ix.spy.GetAdhereMaxDistance()) then
			return false, "You cannot reach that item."
		end
	end

	local character = client:GetCharacter()
	local ok, err = deviceItem:Transfer(nil, nil, nil, client, false, true)

	if (!ok) then
		return false, isstring(err) and err or "Could not remove the device from your inventory."
	end

	hostItem:SetData("spyParasiteDeviceID", deviceItem:GetID())
	hostItem:SetData("spyParasiteInstallerCharID", character and character:GetID() or nil)
	hostItem:SetData("spyParasiteInstallerPlayerID", client:SteamID64())

	deviceItem:SetData("parasiteHostItemID", hostItem:GetID())
	deviceItem:SetData("adhereMode", ix.spy.ADHERE_MODE_PARASITE)
	deviceItem:SetData("adhered", true)
	deviceItem:SetData("adhereParent", nil)
	deviceItem:SetData("adhereLocalPos", nil)
	deviceItem:SetData("adhereLocalAng", nil)

	ix.spy.SyncListenerState(deviceItem)
	client:Notify("The device was concealed on the item.")
	ix.spy.LogSpy(client, "adhere_parasite",
		"device", deviceItem.uniqueID,
		"deviceID", deviceItem:GetID(),
		"host", hostItem.uniqueID,
		"hostID", hostItem:GetID())

	return true
end

hook.Add("InventoryItemRemoved", "ixSpyParasiteHostDeleted", function(inventory, item)
	if (!item or !ix.spy.HostItemHasParasite(item)) then
		return
	end

	local hostID = item:GetID()
	local deviceID = ix.spy.GetParasiteDeviceID(item)
	local dropPos = ix.spy.ResolveItemWorldPosition(item)

	timer.Simple(0, function()
		if (ix.item.instances[hostID]) then
			return
		end

		local device = deviceID and ix.item.instances[deviceID]

		if (!device) then
			return
		end

		ix.spy.ClearParasiteDeviceData(device)
		ix.spy.ClearAdhereData(device)
		ix.spy.SyncListenerState(device)

		if (dropPos) then
			device:Spawn(dropPos, angle_zero)
		else
			device:Spawn(Vector(0, 0, 0), angle_zero)
		end
	end)
end)
