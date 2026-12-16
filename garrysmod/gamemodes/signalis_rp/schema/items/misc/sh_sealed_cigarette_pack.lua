
ITEM.name = "Sealed Cigarette Pack"
ITEM.model = Model("models/eternalis/items/goods/cigarette_box.mdl")
ITEM.description = "A factory-sealed pack of cigarettes. Break the seal to open it."
ITEM.category = "Goods"

ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.008

ITEM.cigarettePackID = "cigarettes"
ITEM.prefillCount = 20

ITEM.functions.BreakSeal = {
	name = "Break Seal",
	icon = "icon16/package_go.png",
	OnRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local character = client:GetCharacter()

		if (!character) then
			return false
		end

		local inventory = character:GetInventory()

		if (!inventory) then
			return false
		end

		local x = inventory:Add(item.cigarettePackID, 1, {
			prefillCigarettes = item.prefillCount
		})

		if (x == false) then
			client:Notify("You don't have enough inventory space for a cigarette pack.")
			return false
		end

		client:Notify("You break the seal and open a fresh pack of cigarettes.")
		return true
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity)
	end
}
