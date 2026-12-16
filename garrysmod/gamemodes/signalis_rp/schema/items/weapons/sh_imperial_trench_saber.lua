ITEM.name = "Trench Saber"
ITEM.description = "A long blade with an aggressive curve and a very protective guard. It is most commonly seen by Imperial offiziers for ceremonial reasons, fencers for practical ones, and are sometimes issued by both sides of the revolution as a trench blade."
ITEM.model = "models/bsigweapons/bsig_messerblade.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_imperial_trench_saber"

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
ITEM.sfTraits = { "parry", "deadly_d8", "analog" }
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
	Blade = 1,
	Guard = 2,
	Grip = 1
}
