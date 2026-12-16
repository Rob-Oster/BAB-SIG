
ITEM.name = "Paring Knife"
ITEM.model = Model("models/eternalis/items/weapons/kitchen/small_sharp_knife.mdl")
ITEM.description = "A small, sharp kitchen knife. Perfect for small detail work in the kitchen."
ITEM.skin = 0

ITEM.width = 2
ITEM.height = 1

ITEM.class = "kanade_tfa_signalis_knife"
ITEM.weaponCategory = "melee"

ITEM.weight = 0.2

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "simple"
ITEM.sfGroup = "knife"
ITEM.sfDamage = "1d4"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "agile", "finesse", "backstabber", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

ITEM.canSlice = true

ITEM.category = "Tools"
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(5.13, 0.01, 236.1),
	ang = Angle(89.9, -3.83, -111.66),
	fov = 3.75
}
