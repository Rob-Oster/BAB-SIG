FEAT.name = "Martial Weapon Proficiency"
FEAT.description = "Your proficiency with martial weapons improves by one tier. Requires at least Trained in simple weapons."
FEAT.kind = "general"
FEAT.level = 5
FEAT.traits = {"general"}
FEAT.requiredWeaponProf = {category = "simple", rank = 1}
FEAT.weaponProfImprove = "martial"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local weapons = character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	weapons.martial = math.min(rpg.RANK_LEGENDARY, (tonumber(weapons.martial) or 0) + 1)
	character:SetData(rpg.DATA_WEAPON_PROF, weapons)
end
