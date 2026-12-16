SWEP.Base 			= "kanade_tfa_signalis_bsig_00_melee_base"
DEFINE_BASECLASS(SWEP.Base)

SWEP.PrintName 		= "SAPR Fighting Hammer"
SWEP.Spawnable 		= true
SWEP.AdminSpawnable = true
SWEP.Category 		= "Kanade's TFA Signalis"
SWEP.Pickupable 	= true

SWEP.WorldModel 	= "models/bsigweapons/bsig_maul.mdl"

SWEP.BsigBodygroups = {
	Head = 2,
	Handle = 1
}

SWEP.WElements = {
	["knife"] = {
		type = "Model",
		model = "models/bsigweapons/bsig_maul.mdl",
		bone = "ValveBiped.Bip01_R_Hand",
		rel = "",
		pos = Vector(4.27, 0.30, -14.83),
		angle = Angle(180, 61.111, 3.332),
		size = Vector(2, 2, 2),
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
		model = "models/bsigweapons/bsig_maul.mdl",
		bone = "ValveBiped.Bip01_R_Hand",
		rel = "",
		pos = Vector(4.27, 0.30, -14.83),
		angle = Angle(180, 61.111, 3.332),
		size = Vector(2, 2, 2),
		color = Color(255, 255, 255, 255),
		surpresslightning = false,
		material = "",
		skin = 0,
		bodygroup = {}
	}
}
