
ITEM.name = "Machete"
ITEM.model = Model("models/eternalis/items/weapons/machete.mdl")
ITEM.description = [[A common brand of machete, employed as standard equipment on various fronts across Vineta within both the Empire and Nation's ranks.]]
ITEM.skin = 0

ITEM.width = 2
ITEM.height = 1

ITEM.class = "kanade_tfa_signalis_machete"
ITEM.weaponCategory = "melee"

ITEM.weight = 0.3

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "martial"
ITEM.sfGroup = "sword"
ITEM.sfDamage = "1d8"
ITEM.sfDamageType = "slashing"
ITEM.sfTraits = { "sweep", "analog" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

ITEM.canSlice = true

ITEM.functions.Suicide = {
    icon = "icon16/cross.png",
	OnClick = function(item)
		PromptSuicide(item)
		return false
	end,
	--OnRun = SuicideItemFunction,
	OnCanRun = CanSuicide
}
