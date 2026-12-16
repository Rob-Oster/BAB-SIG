ITEM.name = "Gestalt Armor (DEPRECATED)"
ITEM.description = "Bullet-Resistant Armor Plating."
ITEM.category = "DEPRECATED"
ITEM.model = "models/armor/gscc_armor.mdl"
ITEM.outfitCategory = "body"

ITEM.bodyGroups = {
	["armor"] = 1
}
ITEM.bodyGroupsUnequipped = {
	["armor"] = 0
}

ITEM.weight = 4

ITEM.width = 2
ITEM.height = 2

ITEM.invWidth = 4
ITEM.invHeight = 4

ITEM.sfArmorCategory = "light"
ITEM.sfAcBonus = 2
ITEM.sfDexCap = 4
ITEM.sfCheckPenalty = 0
ITEM.sfSpeedPenalty = 0
ITEM.sfBulk = 1
ITEM.sfStrength = 0

-- Called when the item is created
function ITEM:OnInstanced(invID, x, y)
    if not self:GetData("inventory") then
        ix.inventory.New(0, "backpack", function(inventory)
            inventory:SetSize(self.invWidth, self.invHeight)
            inventory:SetOwner(self:GetOwner() and self:GetOwner():GetCharacter():GetID() or 0)
            self:SetData("inventory", inventory:GetID())
        end)
    end
end

-- Ensure inventory loads properly
function ITEM:GetInventory()
    local inventoryID = self:GetData("inventory")
    return inventoryID and ix.item.inventories[inventoryID] or nil
end

-- Called when the item is removed from a player
function ITEM:OnRemoved()
    local inventory = self:GetInventory()
    if inventory then
        ix.inventory.Restore(inventory:GetID(), 0, function(inv)
            inv:Remove() -- Clears the inventory when the item is permanently removed
        end)
    end
end

-- Opens the armor inventory when used
function ITEM:OnUse(client)
    local inventory = self:GetInventory()
    if inventory then
        client:OpenInventory(inventory) -- Opens the backpack inventory
        return false
    end
end

-- Prevents equipping unless the character is "gestalt" class
function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "gestalt" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
    return false
end