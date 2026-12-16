ITEM.name = "Sturm Helmet"
ITEM.description = "Protective face shielding for riots."
ITEM.category = "Clothing"
ITEM.model = "models/helmet/sturmhelmet.mdl"
ITEM.outfitCategory = "hat"

ITEM.weight = 2

ITEM.width = 2
ITEM.height = 2

ITEM.bodyGroups = {
	["STURMHELMET"] = 1,
	["SHGLASS"] = 1
}
ITEM.bodyGroupsUnequipped = {
	["STURMHELMET"] = 0,
	["SHGLASS"] = 0
}

function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "replika_star" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end
