ITEM.name = "Trench Blade"
ITEM.description = "A long and beautiful curved blade designed for agility and deftness in battle. It is most commonly seen by National offiziers ceremonially, fencers, and is sometimes issued as a trench blade by both sides of the revolution."
ITEM.model = "models/bsigweapons/bsig_messerblade.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_national_trench_saber"

ITEM.weaponCategory = "melee"

ITEM.width = 3
ITEM.height = 1
ITEM.weight = 1.2

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "sword"
ITEM.sfDamage = "2d6"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "agile", "sweep", "deadly_d8", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(75.36, 54.6, 6.93),
	ang = Angle(-3.57, 215.82, -73.59),
	fov = 31.25
}

ITEM.bodygroup = {
	Blade = 2,
	Guard = 2,
	Grip = 2
}
