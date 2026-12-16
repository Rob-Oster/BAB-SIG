ITEM.name = "Mining Laser"
ITEM.description = [[A mining laser, intended to be used to destabilize rock and prime it for destruction. It is extremely heavy, and attempting to deploy it without being in a servoshell is liable to result in nothing being hit. While it employs a secondary battery power source to ensure the weapon is always ready to fire, the majority of power is sourced from the servoshell's frame. Any Replika who attempted to interface-with and fire the weapon would instantly knock themselves out for a while at best, and potentially die if already in a fragile state.]]

ITEM.model = "models/eternalis/items/weapons/laserminer.mdl"
ITEM.class = "kanade_tfa_signalis_laser"

ITEM.weaponCategory = "primary"

ITEM.width = 5
ITEM.height = 2

ITEM.weight = 45


ITEM.exRender = true
ITEM.sfCombat = true
ITEM.sfCategory = "advanced"
ITEM.sfGroup = "energy"
ITEM.sfDamage = "2d8"
ITEM.sfDamageType = "fire"
ITEM.sfTraits = { "boost_d8", "expend_1", "tech" }
ITEM.sfRange = 30
ITEM.sfReload = 2
ITEM.sfBulk = 2
ITEM.sfHands = 2

function ITEM:CanEquip(client)
	local character = client:GetCharacter()
	if character and (
		character.vars.class == "replika_mnhr"
		or character.vars.class == "replika_sapr"
		or character.vars.class == "replika_fklr"
		or character.vars.class == "replika_star"
		or character.vars.class == "replika_stcr"
		or character.vars.class == "replika_kncr"
	) then
		return true
	end

	client:NotifyLocalized("weaponTooHeavy")

	return false
end

ITEM.iconCam = {
	pos = Vector(-6.71, 38.56, -37.54),
	ang = Angle(-38.68, 645, -28.81),
	fov = 65
}