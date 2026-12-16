FEAT.name = "Simple Weapon Proficiency"
FEAT.description = "Your proficiency with simple weapons improves by one tier."
FEAT.kind = "general"
FEAT.level = 3
FEAT.traits = {"general"}
FEAT.weaponProfImprove = "simple"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local weapons = character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	weapons.simple = math.min(rpg.RANK_LEGENDARY, (tonumber(weapons.simple) or 0) + 1)
	character:SetData(rpg.DATA_WEAPON_PROF, weapons)
end
