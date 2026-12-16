ITEM.name = "Ceremonial Claymore"
ITEM.description = "A ceremonial sword often seen in the hands of Imperial Officers and NCOs. It supposedly represents duty, domination, and determination."
ITEM.model = "models/bsigweapons/bsig_claymore.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_ceremonial_claymore"

ITEM.weaponCategory = "melee"

ITEM.width = 4
ITEM.height = 1
ITEM.weight = 3.5

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "sword"
ITEM.sfDamage = "1d12"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "sweep", "deadly_d12", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 2
ITEM.sfHands = 2
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(354.15, -256.3, 218.55),
	ang = Angle(24.54, 144.07, -82.77),
	fov = 7.5
}
ITEM.bodygroup = {
	Grip = 2,
	Guard = 2,
	Blade = 2
}
