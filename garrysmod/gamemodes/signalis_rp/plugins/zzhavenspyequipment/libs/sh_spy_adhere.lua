ix.spy = ix.spy or {}

ix.spy.ADHERABLE_DEVICE_IDS = ix.spy.ADHERABLE_DEVICE_IDS or {
	fst82 = true,
	dkr12 = true,
}

function ix.spy.IsAdherablePlantedDevice(item)
	return istable(item)
		and ix.spy.ADHERABLE_DEVICE_IDS[item.uniqueID] == true
		and (item.spyPlacement == ix.spy.PLACEMENT.PLANTED or item.spyPlacement == ix.spy.PLACEMENT.FLEXIBLE)
end

function ix.spy.IsItemAdhered(item)
	if (!item or !item.GetData) then
		return false
	end

	if (ix.spy.IsParasiteDevice(item)) then
		return true
	end

	return item:GetData("adhered", false) == true
		and item:GetData("adhereMode", ix.spy.ADHERE_MODE_WORLD) != ix.spy.ADHERE_MODE_PARASITE
		and ix.spy.IsItemDropped(item)
end

function ix.spy.CanAdherePlantedDevice(item, client)
	if (!ix.spy.IsAdherablePlantedDevice(item) or !IsValid(client)) then
		return false
	end

	if (IsValid(item.entity) or ix.spy.IsItemDropped(item)) then
		return false
	end

	if (ix.spy.IsParasiteDevice and ix.spy.IsParasiteDevice(item)) then
		return false
	end

	if (item:GetData("adhered", false)) then
		return false
	end

	if (!ix.spy.CanManageDevice(item, client)) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory or !inventory:GetItemByID(item:GetID())) then
		return false
	end

	return true
end

function ix.spy.ClearAdhereData(item)
	if (!item or !item.SetData) then
		return
	end

	if (ix.spy.GetParasiteHostItem) then
		local hostItem = ix.spy.GetParasiteHostItem(item)

		if (hostItem) then
			ix.spy.ClearParasiteHostData(hostItem)
		end
	end

	if (ix.spy.GetParasiteDeviceItem) then
		local deviceItem = ix.spy.GetParasiteDeviceItem(item)

		if (deviceItem) then
			ix.spy.ClearParasiteDeviceData(deviceItem)
		end
	end

	item:SetData("adhered", false)
	item:SetData("adhereMode", nil)
	item:SetData("adhereParent", nil)
	item:SetData("adhereLocalPos", nil)
	item:SetData("adhereLocalAng", nil)
	item:SetData("parasiteHostItemID", nil)
end

ix.spy.ADHERE_ITEM_FUNCTION = {
	name = "Adhere",
	tip = "Mount this device onto the surface or object you are looking at.",
	icon = "icon16/attach.png",
	OnRun = function(item)
		if (SERVER and IsValid(item.player)) then
			local ok, err = ix.spy.AdherePlantedDevice(item.player, item)

			if (!ok) then
				item.player:Notify(err or "Could not adhere the device.")
			else
				item.player:EmitSound("npc/zombie/foot_slide" .. math.random(1, 3) .. ".wav", 75, math.random(90, 120), 1)
			end
		end

		return false
	end,
	OnCanRun = function(item)
		return ix.spy.CanAdherePlantedDevice(item, item.player)
	end,
}
