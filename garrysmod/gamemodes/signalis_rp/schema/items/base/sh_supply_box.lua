ITEM.name = "Supply Box Base"
ITEM.description = "A container of supplies that can restock nearby vendors."
ITEM.model = Model("models/cardboardboxsmall/cardboardboxsmall.mdl")
ITEM.width = 2
ITEM.height = 2
ITEM.category = "Intermediates and Junk"

ITEM.maxValueRestock = 1
ITEM.supplyValue = 1

function ITEM:GetDescription()
	local desc = self.description or ""

	if (CLIENT and IsValid(self.entity)) then
		return desc
	end

	return desc .. string.format(
		"\nMax Value Restocked: %s\nSupply Value: %s",
		ix.supply.FormatSupplyTooltipValue(self.maxValueRestock),
		ix.supply.FormatSupplyTooltipValue(self.supplyValue)
	)
end

ITEM.functions.RestockNearby = {
	name = "Restock Nearby",
	icon = "icon16/package_add.png",
	tip = "Use this supply box to restock the nearest vendor.",
	OnCanRun = function(item)
		return ix.supply.CanShowRestockOption(item)
	end,
	OnClick = function(item)
		if (!CLIENT) then
			return false
		end

		netstream.Start("ixSupplyRestock", item:GetID())

		return false
	end,
	OnRun = function(item)
		if (SERVER) then
			ix.supply.RequestRestock(item.player, item:GetID())
		end

		return false
	end
}
