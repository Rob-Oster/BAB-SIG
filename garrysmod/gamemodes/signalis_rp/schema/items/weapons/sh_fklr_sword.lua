
ITEM.name = "Golden Sword"
ITEM.model = Model("models/eternalis/items/weapons/fklr_sword.mdl")
ITEM.description = [[A golden sword, summoned and dismissed at-will by the incredible Bioresonant power of a Falke unit. Despite being capable of picking it up, the moment you try to deploy it as a weapon it feels far too heavy to ever use.]]
ITEM.skin = 0

ITEM.width = 4
ITEM.height = 1

ITEM.class = "kanade_tfa_signalis_fklr_sword"
ITEM.weaponCategory = "melee"

ITEM.weight = 0

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "sword"
ITEM.sfDamage = "1d8"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "parry", "deadly_d8" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

function ITEM:CanEquip(client)
	local character = client:GetCharacter()
	if character and (
		character.vars.class == "replika_fklr"
	) then
		return true
	end

	client:NotifyLocalized("weaponTooHeavy")

	return false
end
