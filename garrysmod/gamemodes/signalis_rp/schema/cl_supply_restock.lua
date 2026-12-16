netstream.Hook("ixSupplyRestockConfirm", function(itemID, capacityValue, totalValue, supplyValue)
	itemID = tonumber(itemID)

	if (!itemID) then
		return
	end

	Derma_Query(
		string.format(
			"This vendor can only absorb %s of supplies right now, less than this box's %s supply value. Only %s will be used. Are you sure?",
			ix.supply.FormatSupplyTooltipValue(capacityValue),
			ix.supply.FormatSupplyTooltipValue(supplyValue),
			ix.supply.FormatSupplyTooltipValue(totalValue)
		),
		"Partial Restock",
		"Yes", function()
			netstream.Start("ixSupplyRestock", itemID, true)
		end,
		"No"
	)
end)
