ITEM.name = "EIG-2 Disposable Stun Prod"
ITEM.description = [[A disposable variant of the Protektoriate Stun Baton, intended for usage through thicker equipment and clothing, as well as when being in close proximity could be considered dangerous, due to its much higher voltage. Extremely dangerous to use on anybody not in what could be considered 'good physical condition.']]

ITEM.model = "models/eternalis/items/weapons/eig2.mdl"
ITEM.class = "kanade_tfa_signalis_stunprod"

ITEM.weaponCategory = "melee"

ITEM.width = 2
ITEM.height = 1

ITEM.weight = 0.9

ITEM.forceRender = false

ITEM.sfCombat = true
ITEM.sfMelee = true
ITEM.sfCategory = "simple"
ITEM.sfGroup = "special"
ITEM.sfDamage = "1d4"
ITEM.sfDamageType = "electricity"
ITEM.sfTraits = { "nonlethal" }
ITEM.sfRange = 5
ITEM.sfReload = 0
ITEM.sfBulk = 1
ITEM.sfHands = 1

function ITEM:GetName()
    if self:GetData("usedup", false) then
        return "Used up stun prod"
    end

	return (CLIENT and L(self.name) or self.name)
end

function ITEM:GetDescription()
	return self:GetData("usedup", false)
		and self.description
		or "A disposable stun prod that has been used up. It's no longer functional."
end

ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(63.01, -27.84, 176.56),
	ang = Angle(68.65, 515.88, 0),
	fov = 7.5
}