ITEM.name = "Trench Club"
ITEM.description = "A weapon used irrespective of National or Imperial belonging. Usually heavy and blunt, but always deadly; there's a reason this thing is so common in trenches all around the system."
ITEM.model = "models/bsigweapons/bsig_mace.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_trench_club"

ITEM.weaponCategory = "melee"

ITEM.width = 2
ITEM.height = 1
ITEM.weight = 1.5

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "simple"
ITEM.sfGroup = "club"
ITEM.sfDamage = "2d6"
ITEM.sfDamageType = "bludgeoning"
ITEM.sfTraits = { "shove", "backswing", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

ITEM.bodygroup = {
	Head = 1,
	Handle = 0
}

ITEM.iconCam = {
	pos = Vector(-87.05, 146.81, 52.9),
	ang = Angle(14.24, 300.72, -66.9),
	fov = 8.75
}