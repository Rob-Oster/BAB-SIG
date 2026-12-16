
ITEM.name = "Imperial STCR Armor (DEPRECATED)"
ITEM.description = "Bullet-Resistant Armor Plating."
ITEM.category = "DEPRECATED"
ITEM.model = "models/eternalis/items/equipment/stcr_armor.mdl"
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

ITEM.sfArmorCategory = "heavy"
ITEM.sfAcBonus = 5
ITEM.sfDexCap = 1
ITEM.sfCheckPenalty = 2
ITEM.sfSpeedPenalty = 10
ITEM.sfBulk = 3
ITEM.sfStrength = 3

function ITEM:CanEquipOutfit(client)
    local character = client:GetCharacter()
    if character and character.vars.class == "replika_stcr_imperial" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end
