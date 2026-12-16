ix.supply.restockBusy = ix.supply.restockBusy or {}

function ix.supply.GetRestockMoveTimerName(client)
	if (!IsValid(client)) then
		return
	end

	return "ixSupplyRestockMove" .. client:UniqueID()
end

function ix.supply.IsRestockBusy(client)
	if (!IsValid(client)) then
		return false
	end

	return ix.supply.restockBusy[client:SteamID64()] == true
end

function ix.supply.CancelRestockAction(client, reason)
	if (!IsValid(client)) then
		return
	end

	local steamID = client:SteamID64()

	if (!ix.supply.restockBusy[steamID]) then
		timer.Remove(ix.supply.GetRestockMoveTimerName(client) or "")

		return
	end

	timer.Remove(ix.supply.GetRestockMoveTimerName(client))
	client:SetAction(false)
	ix.supply.restockBusy[steamID] = nil

	if (isstring(reason) and reason != "") then
		client:Notify(reason)
	end
end

function ix.supply.PlayerOwnsSupplyItem(client, item)
	if (!IsValid(client) or !item) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (inventory and inventory:GetItemByID(item:GetID(), false) == item) then
		return true
	end

	return false
end

function ix.supply.ApplyRestockPlan(vendor, plan)
	if (!IsValid(vendor) or !istable(plan)) then
		return false
	end

	for _, entry in ipairs(plan) do
		vendor:AddStock(entry.uniqueID, entry.quantity)
	end

	local vendorPlugin = ix.plugin.list["vendor"]

	if (vendorPlugin and vendorPlugin.SaveData) then
		vendorPlugin:SaveData()
	end

	return true
end

function ix.supply.ValidateRestockRequest(client, item)
	if (!IsValid(client) or !item or item.base != "base_supply_box") then
		return false, "That supply box is no longer available."
	end

	if (!ix.supply.PlayerOwnsSupplyItem(client, item)) then
		return false, "That supply box is no longer available."
	end

	if (ix.supply.IsRestockBusy(client)) then
		return false, "You are already restocking a vendor."
	end

	item.player = client

	local origin = ix.supply.GetRestockOrigin(item)
	local vendor = ix.supply.FindNearestVendor(origin)

	item.player = nil

	if (!IsValid(vendor)) then
		return false, "No vendor is close enough to restock."
	end

	local plan, totalValue, capacityValue = ix.supply.ComputeRestockPlan(vendor, item.maxValueRestock, item.supplyValue)

	if (totalValue <= 0 or #plan == 0) then
		return false, "This vendor has nothing to restock within this supply box's limits."
	end

	return true, vendor, plan, totalValue, origin, capacityValue
end

function ix.supply.RequestRestock(client, itemID, confirmed)
	if (!IsValid(client)) then
		return
	end

	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	local item = ix.item.instances[itemID]
	local ok, vendor, plan, totalValue, origin, capacityValue = ix.supply.ValidateRestockRequest(client, item)

	if (!ok) then
		if (isstring(vendor)) then
			client:Notify(vendor)
		end

		return
	end

	if (!confirmed and ix.currency.ToUnits(capacityValue) < ix.currency.ToUnits(item.supplyValue)) then
		netstream.Start(client, "ixSupplyRestockConfirm", itemID, capacityValue, totalValue, item.supplyValue)

		return
	end

	ix.supply.BeginRestockAction(client, itemID, vendor, plan, totalValue, origin)
end

function ix.supply.BeginRestockAction(client, itemID, vendor, plan, totalValue, origin)
	if (!IsValid(client)) then
		return
	end

	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	if (!vendor or !plan or !totalValue) then
		local item = ix.item.instances[itemID]
		local ok, errVendor, errPlan, errTotal, errOrigin = ix.supply.ValidateRestockRequest(client, item)

		if (!ok) then
			if (isstring(errVendor)) then
				client:Notify(errVendor)
			end

			return
		end

		vendor = errVendor
		plan = errPlan
		totalValue = errTotal
		origin = errOrigin
	end

	if (ix.supply.IsRestockBusy(client)) then
		client:Notify("You are already restocking a vendor.")

		return
	end

	local steamID = client:SteamID64()
	local duration = math.min(
		ix.supply.MAX_RESTOCK_DURATION,
		math.max(ix.supply.SECONDS_PER_RM, totalValue * ix.supply.SECONDS_PER_RM)
	)
	local startPos = client:GetPos()
	local moveTimer = ix.supply.GetRestockMoveTimerName(client)
	local vendorName = vendor.GetDisplayName and vendor:GetDisplayName() or "the vendor"

	ix.supply.restockBusy[steamID] = true

	timer.Create(moveTimer, 0.1, 0, function()
		if (!IsValid(client)) then
			timer.Remove(moveTimer)

			return
		end

		if (!ix.supply.restockBusy[steamID]) then
			timer.Remove(moveTimer)

			return
		end

		local trackedItem = ix.item.instances[itemID]

		if (!trackedItem or !ix.supply.PlayerOwnsSupplyItem(client, trackedItem)) then
			ix.supply.CancelRestockAction(client, "Restocking was cancelled because you no longer have the supply box.")

			return
		end

		if (client:GetPos():DistToSqr(startPos) > ix.supply.MOVE_CANCEL_DIST_SQR) then
			ix.supply.CancelRestockAction(client, "Restocking was cancelled because you moved.")
		end
	end)

	client:SetAction("Restocking nearby vendor...", duration, function(ply)
		timer.Remove(moveTimer)
		ix.supply.restockBusy[steamID] = nil

		if (!IsValid(ply)) then
			return
		end

		local freshItem = ix.item.instances[itemID]
		local valid, freshVendor, freshPlan, freshTotal, freshOrigin = ix.supply.ValidateRestockRequest(ply, freshItem)

		if (!valid) then
			if (isstring(freshVendor)) then
				ply:Notify(freshVendor)
			end

			return
		end

		if (freshOrigin:DistToSqr(freshVendor:GetPos()) > ix.supply.RESTOCK_RANGE_SQR) then
			ply:Notify("Restocking failed because the vendor is no longer nearby.")

			return
		end

		if (!freshItem or !freshItem:Remove()) then
			ply:Notify("Restocking failed because the supply box could not be consumed.")

			return
		end

		if (!ix.supply.ApplyRestockPlan(freshVendor, freshPlan)) then
			ply:Notify("Restocking failed.")

			return
		end

		ply:Notify(string.format(
			"You restocked %s with %s worth of supplies.",
			freshVendor.GetDisplayName and freshVendor:GetDisplayName() or vendorName,
			ix.supply.FormatSupplyTooltipValue(freshTotal)
		))
	end)
end

netstream.Hook("ixSupplyRestock", function(client, itemID, confirmed)
	ix.supply.RequestRestock(client, itemID, confirmed == true)
end)

hook.Add("DoPlayerDeath", "ixSupplyRestockCancelOnDeath", function(client)
	if (!IsValid(client) or !ix.supply.IsRestockBusy(client)) then
		return
	end

	ix.supply.CancelRestockAction(client, "Restocking was cancelled.")
end)
