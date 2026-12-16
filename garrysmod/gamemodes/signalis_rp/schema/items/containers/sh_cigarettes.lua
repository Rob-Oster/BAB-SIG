
ITEM.name = "Cigarette Pack"
ITEM.model = Model("models/eternalis/items/goods/cigarette_box.mdl")
ITEM.description = "A pack of cigarettes. Valuable in trying times."

ITEM.width = 1
ITEM.height = 1

ITEM.invWidth = 4
ITEM.invHeight = 5

ITEM.weight = 0.008

ITEM.AcceptableItems = {
    ["cigarette"] = true
}

function ITEM:OnInstanced(invID, x, y)
	local inventory = ix.item.inventories[invID]
	local prefill = math.max(math.floor(tonumber(self:GetData("prefillCigarettes")) or 0), 0)

	ix.inventory.New(inventory and inventory.owner or 0, self.uniqueID, function(inv)
		local client = inv:GetOwner()

		inv.vars.isBag = self.uniqueID
		self:SetData("id", inv:GetID())

		if (IsValid(client)) then
			inv:AddReceiver(client)
		end

		if (prefill > 0) then
			for _ = 1, prefill do
				if (inv:Add("cigarette") == false) then
					break
				end
			end

			self:SetData("prefillCigarettes", nil)
		end
	end)
end
