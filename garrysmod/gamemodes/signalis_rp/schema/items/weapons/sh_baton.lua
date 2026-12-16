ITEM.name = "EIG-1 Stun Baton"
ITEM.description = [[An electrified baton, or 'Elektroimpulsgerät,' that utilizes specialized batteries to deliver a variable voltage to whomever is unlucky enough to be struck by it. It has become the primary weapon of the Protektoriate, and an icon of their authority. Use Switch Mode to power the cell on or off.]]

ITEM.model = "models/eternalis/items/weapons/star_baton.mdl"
ITEM.class = "kanade_tfa_signalis_baton"

ITEM.weaponCategory = "melee"

ITEM.width = 2
ITEM.height = 1

ITEM.weight = 1

ITEM.forceRender = false

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "club"
-- Default / powered-off profile (mode 1).
ITEM.sfDamage = "2d6"
ITEM.sfDamageType = "bludgeoning"
ITEM.sfTraits = { "modular", "nonlethal" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1
ITEM.sfModes = {
	{
		id = "off",
		name = "Powered Off",
		sfDamage = "2d6",
		sfDamageType = "bludgeoning",
		sfTraits = { "nonlethal" },
	},
	{
		id = "on",
		name = "Electrified",
		sfDamage = "2d6+1",
		sfDamageType = "electricity",
		-- Mode trait list replaces base (modular is re-injected). Burn 1 cell charge per Strike.
		sfTraits = { "nonlethal", "expend_1", "boost_d4" },
		sfExpend = 1,
	},
}
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(64.55, -112.74, 109.79),
	ang = Angle(41.04, 477, 38.44),
	fov = 8.75
}
