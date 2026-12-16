SWEP.Base 			= "kanade_tfa_signalis_bsig_00_melee_base"
DEFINE_BASECLASS(SWEP.Base)

SWEP.PrintName 		= "National Trench Saber"
SWEP.Spawnable 		= true
SWEP.AdminSpawnable = true
SWEP.Category 		= "Kanade's TFA Signalis"
SWEP.Pickupable 	= true

SWEP.WorldModel 	= "models/bsigweapons/bsig_messerblade.mdl"

SWEP.BsigBodygroups = {
	Blade = 2,
	Guard = 2,
	Grip = 2
}

SWEP.WElements = {
	["knife"] = {
		type = "Model",
		model = "models/bsigweapons/bsig_messerblade.mdl",
		bone = "ValveBiped.Bip01_R_Hand",
		rel = "",
		pos = Vector(3.84, 0.53, -6.55),
		angle = Angle(180, 61.111, 3.332),
		size = Vector(1, 1, 1),
		color = Color(255, 255, 255, 255),
		surpresslightning = false,
		material = "",
		skin = 0,
		bodygroup = {}
	}
}

SWEP.VElements = {
	["knife"] = {
		type = "Model",
		model = "models/bsigweapons/bsig_messerblade.mdl",
		bone = "ValveBiped.Bip01_R_Hand",
		rel = "",
		pos = Vector(3.84, 0.53, -6.55),
		angle = Angle(180, 61.111, 3.332),
		size = Vector(1, 1, 1),
		color = Color(255, 255, 255, 255),
		surpresslightning = false,
		material = "",
		skin = 0,
		bodygroup = {}
	}
}
