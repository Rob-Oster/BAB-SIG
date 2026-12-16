ix.spy = ix.spy or {}
ix.spy.tapeCopyActive = ix.spy.tapeCopyActive or false
ix.spy.tapeCopyLoggerID = ix.spy.tapeCopyLoggerID or 0

netstream.Hook("ixSpyTapeCopyState", function(active, loggerID)
	ix.spy.tapeCopyActive = active == true
	ix.spy.tapeCopyLoggerID = tonumber(loggerID) or 0

	if (!ix.spy.tapeCopyActive) then
		hook.Remove("Think", "ixSpyTapeCopyInventoryClose")
	end
end)

function ix.spy.WatchTapeCopyInventoryClose()
	if (hook.GetTable().Think and hook.GetTable().Think["ixSpyTapeCopyInventoryClose"]) then
		return
	end

	local hadInventoryOpen = IsValid(ix.gui.inv1) or IsValid(ix.gui.menu)

	hook.Add("Think", "ixSpyTapeCopyInventoryClose", function()
		if (!ix.spy.tapeCopyActive) then
			hook.Remove("Think", "ixSpyTapeCopyInventoryClose")

			return
		end

		local inventoryOpen = IsValid(ix.gui.inv1) or IsValid(ix.gui.menu)

		if (hadInventoryOpen and !inventoryOpen) then
			netstream.Start("ixSpyCancelTapeCopy")
			ix.spy.tapeCopyActive = false
			ix.spy.tapeCopyLoggerID = 0
			hook.Remove("Think", "ixSpyTapeCopyInventoryClose")

			return
		end

		hadInventoryOpen = inventoryOpen
	end)
end

netstream.Hook("ixSpyTapeCopyStarted", function()
	ix.spy.WatchTapeCopyInventoryClose()
end)

function ix.spy.ClientCanFinishTapeCopy(item)
	if (!ix.spy.tapeCopyActive) then
		return false
	end

	if (!item or item.uniqueID != "kas_band") then
		return false
	end

	if (item:GetData("inLogger", false)) then
		return false
	end

	return ix.spy.GetItemStoredCount(item) == 0
end
