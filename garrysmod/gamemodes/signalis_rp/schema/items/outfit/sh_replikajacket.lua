ITEM.name = "Nation Cold Jackets"
ITEM.description = "A stylish yet warm layered uniform for the coldfront."
ITEM.category = "Clothing"
ITEM.model = "models/coat/replikacoat.mdl"
ITEM.outfitCategory = "body"

ITEM.weight = 2

ITEM.width = 2
ITEM.height = 2
ITEM.bodyGroups = {
	["Body"] = 1
}
ITEM.bodyGroupsUnequipped = {
	["Body"] = 0
}

function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "replika_eulr, replika_arar" then
        return true

    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end
