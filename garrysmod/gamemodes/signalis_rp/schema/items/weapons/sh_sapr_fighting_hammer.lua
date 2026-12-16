ITEM.name = "Panzerbrecher-Kriegshammer"
ITEM.description = "The name Panzerbrecher-Kriegshammer literally means Antipanzer Fighting Hammer, but it is sometimes called a SAPR Hammer or a Mauler; it is a massive hammer used most often by SAPR units that have been designated as their squad's wall of hate. Being struck by this hammer has a scarily high chance of instant death, as it was designed for a SAPR to use the hardened steel claw to peel off the armor of tanks and ships with ease. The most terrifying sight an Imperial infantryman will ever see is a Flycatcher entering their trench with a readied fighting hammer, and it'll often be their last. Rarely, it is also used by Mynah units to break rocks. This thing is far too heavy for anything outside of a servoshell to wield."
ITEM.model = "models/bsigweapons/bsig_maul.mdl"
ITEM.class = "kanade_tfa_signalis_bsig_sapr_fighting_hammer"

ITEM.weaponCategory = "melee"

ITEM.width = 5
ITEM.height = 3
ITEM.weight = 55
ITEM.scale = 2

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "club"
ITEM.sfDamage = "2d12"
ITEM.sfDamageType = "bludgeoning"
ITEM.sfTraits = { "shove", "forceful", "deadly_d8", "fatal_d12", "razing", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 2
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

ITEM.bodygroup = {
	Head = 2,
	Handle = 1
}
