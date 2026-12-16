ITEM.name = "Queenslayer"
ITEM.description = "Some say that the Queenslayer got its nickname due to being the sort of weapon that ended the Empress herself. This is an executioner's blade that is normally seen in the hands of Offiziers or NCOs during National ceremonies, and it represents mockery to Imperial subjugation, or so they say."
ITEM.model = "models/bsigweapons/bsig_executionersblade.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_queenslayer"

ITEM.weaponCategory = "melee"

ITEM.width = 4
ITEM.height = 1
ITEM.weight = 3.8

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "sword"
ITEM.sfDamage = "2d10"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "deadly_d10", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 2
ITEM.sfHands = 2
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(-440.07, 156.85, -56.32),
	ang = Angle(-8.5, -19.75, -85.71),
	fov = 7.5
}
ITEM.bodygroup = {
	Blade = 1,
	Guard = 2,
	Grip = 1
}
