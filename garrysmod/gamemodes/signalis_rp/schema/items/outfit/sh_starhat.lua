ITEM.name = "Starling Ushanka"
ITEM.description = "Warm Winter Hat"
ITEM.category = "Clothing"
ITEM.model = "models/helmet/winter_hat.mdl"
ITEM.outfitCategory = "hat"

ITEM.weight = 1

ITEM.width = 2
ITEM.height = 1

ITEM.bodyGroups = {
	["Winter_hat"] = 1
}
ITEM.bodyGroupsUnequipped = {
	["Winter_hat"] = 0
}


function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "replika_star" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end