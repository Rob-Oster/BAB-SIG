ITEM.name = "Fighting Knife"
ITEM.description = "A long dagger designed for fighting other people in close quarters, sometimes seen by soldaten in trenches who find themselves better off with a nimble fighting knife than a club."
ITEM.model = "models/bsigweapons/bsig_dagger.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_fighting_knife"

ITEM.weaponCategory = "melee"

ITEM.width = 2
ITEM.height = 1
ITEM.weight = 0.4

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "simple"
ITEM.sfGroup = "knife"
ITEM.sfDamage = "2d4"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "agile", "finesse", "backstabber", "deadly_d4", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(76.64, 55.7, -0.62),
	ang = Angle(-3.92, 215.82, -65.38),
	fov = 13.75
}
ITEM.bodygroup = {
	Blade = 0,
	Handle = 1
}
