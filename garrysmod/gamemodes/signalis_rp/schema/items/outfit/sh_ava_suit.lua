ITEM.name = "AVA Suit (DEPRECATED)"
ITEM.description = "Environmental suit used for protection from the harsh environments."
ITEM.category = "DEPRECATED"
ITEM.model = "models/eternalis/items/equipment/ava_suit.mdl"
ITEM.outfitCategory = "body"

ITEM.weight = 8
ITEM.width = 2
ITEM.height = 4

ITEM.iconCam = {
	pos = Vector(-50, 0, 31),
	ang = Angle(0, 0, 0),
	fov = 36
}

function ITEM:CanEquipOutfit(client)
	local character = client:GetCharacter()

	if (character and character.vars.class == "replika_lstr") then
		return true
	end

	client:NotifyLocalized("cannotEquipOutfit")
	return false
end
