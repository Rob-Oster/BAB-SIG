
ITEM.name = "ARAR Armor (DEPRECATED)"
ITEM.description = "Bullet-Resistant Armor Plating."
ITEM.category = "DEPRECATED"
ITEM.model = "models/armor/arar_armor.mdl"
ITEM.outfitCategory = "body"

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
    if client:GetModel() == "models/voxaid/araV2/araV2_pm.mdl" then
        return true
    end

    client:NotifyLocalized("cannotEquipOutfit")
	return false
end
