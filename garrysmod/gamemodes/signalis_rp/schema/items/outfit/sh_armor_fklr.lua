
ITEM.name = "FKLR Armor (DEPRECATED)"
ITEM.description = "Bullet-Resistant Armor Plating."
ITEM.category = "DEPRECATED"
ITEM.model = "models/eternalis/items/equipment/fklr_armor.mdl"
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

ITEM.sfArmorCategory = "medium"
ITEM.sfAcBonus = 3
ITEM.sfDexCap = 2
ITEM.sfCheckPenalty = 1
ITEM.sfSpeedPenalty = 5
ITEM.sfBulk = 2
ITEM.sfStrength = 1

function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "replika_fklr" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end
