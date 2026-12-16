ITEM.name = "Eu-K508 S 'Einhorn' Revolver"
ITEM.description = [[A double-action 6-shot revolver that fires 12x41mmR, which is monstrously powerful for a handgun. High recoil, strong knockback, hard on the wrists. This is the kind of handgun you'd expect to see an AEON or NSD-affiliated Sturmkommando using while fighting Imperial machine servants as a backup plan.]]

ITEM.model = "models/eternalis/items/weapons/einhorn.mdl"
ITEM.class = "arc9_uplp_signalis_rhino"

ITEM.weaponCategory = "sidearm"

ITEM.width = 2
ITEM.height = 2

ITEM.weight = 1.9

ITEM.bodygroup = {
	Cylinder = 1,
}
ITEM.exRender = true
ITEM.bodygroups = "1"
ITEM.sfCombat = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "pistol"
ITEM.sfDamage = "2d8"
ITEM.sfDamageType = "piercing"
ITEM.sfTraits = { "kickback_4", "deadly_d8", "analog", "expend_1" }
ITEM.sfRange = 40
ITEM.sfReload = 1
ITEM.sfBulk = 1
ITEM.sfHands = 2
ITEM.iconCam = {
	pos = Vector(31.99, 23.75, 164.8),
	ang = Angle(76.54, 215.92, 0),
	fov = 3.75
}