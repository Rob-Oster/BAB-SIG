
ITEM.name = "Big Cleaver"
ITEM.model = Model("models/eternalis/items/weapons/kitchen/chopper_bigger.mdl")
ITEM.description = "A big, sharp kitchen chopper. Perfect for cutting vegetables and meat."
ITEM.skin = 0
ITEM.category = "Tools"

ITEM.width = 2
ITEM.height = 1

ITEM.class = "kanade_tfa_signalis_chopper_big"
ITEM.weaponCategory = "melee"

ITEM.weight = 0.3

ITEM.exRender = true
ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "knife"
ITEM.sfDamage = "1d6"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "forceful", "sweep", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

ITEM.canSlice = true

ITEM.iconCam = {
	pos = Vector(4.76, -1.03, 236.09),
	ang = Angle(89.9, -3.83, 72.94),
	fov = 5
}