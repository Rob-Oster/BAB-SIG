
ITEM.name = "Chef's Knife"
ITEM.model = Model("models/eternalis/items/weapons/kitchen/longer_stronger_knife_01.mdl")
ITEM.description = "A chef's sharp kitchen knife. Perfect for cooking."
ITEM.skin = 0

ITEM.width = 2
ITEM.height = 1

ITEM.class = "kanade_tfa_signalis_knife_rectangular1"
ITEM.weaponCategory = "melee"

ITEM.weight = 0.3

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "simple"
ITEM.sfGroup = "knife"
ITEM.sfDamage = "1d4"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "agile", "finesse", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

ITEM.canSlice = true

ITEM.category = "Tools"
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(2.24, -0.26, 302.51),
	ang = Angle(89.9, -1, -111.66),
	fov = 3.75
}