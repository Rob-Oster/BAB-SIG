
ITEM.name = "EU-K720 \"Titan\""
ITEM.description = [[A servoshell-intended 7.62x51mm rotary machine gun, primarily intended for use with SAPR units, though capable of being wielded by anything with a S3 servoshell or greater in strength. Draws only from a worn munitions module and requires an active power source to operate. Can't be readily dropped without disconnecting the ammo belt.]]

ITEM.model = "models/weapons/arc9/w_uplp_minigun.mdl"
ITEM.class = "arc9_havens_mnhr_minigun"

ITEM.weaponCategory = "primary"

ITEM.width = 5
ITEM.height = 3

ITEM.weight = 50


ITEM.exRender = true
ITEM.sfCombat = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "machinegun"
ITEM.sfDamage = "2d10"
ITEM.sfDamageType = "piercing"
ITEM.sfTraits = { "volley_5", "automatic", "unwieldy", "expend_10", "tech" }
ITEM.sfRange = 120
ITEM.sfReload = 1
ITEM.sfBulk = 3
ITEM.sfHands = 2

function ITEM:CanEquip(client)
	local character = client:GetCharacter()
	if character and (
		character.vars.class == "replika_mnhr"
		or character.vars.class == "replika_sapr"
		or character.vars.class == "replika_fklr"
	) then
		return true
	end

	client:NotifyLocalized("weaponTooHeavy")

	return false
end

ITEM.iconCam = {
    pos = Vector(-144.06, 92.67, 100.99),
    ang = Angle(29.65, 328.89, 11.92),
    fov = 10
}