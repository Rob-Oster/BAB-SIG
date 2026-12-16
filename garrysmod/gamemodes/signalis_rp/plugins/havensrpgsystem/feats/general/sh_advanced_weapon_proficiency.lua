FEAT.name = "Advanced Weapon Proficiency"
FEAT.description = "Your proficiency with advanced weapons improves by one tier. Requires at least Trained in martial weapons."
FEAT.kind = "general"
FEAT.level = 7
FEAT.traits = {"general"}
FEAT.requiredWeaponProf = {category = "martial", rank = 1}
FEAT.weaponProfImprove = "advanced"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local weapons = character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	weapons.advanced = math.min(rpg.RANK_LEGENDARY, (tonumber(weapons.advanced) or 0) + 1)
	character:SetData(rpg.DATA_WEAPON_PROF, weapons)
end
