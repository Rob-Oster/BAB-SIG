FEAT.name = "Unarmed Proficiency"
FEAT.description = "Your proficiency with unarmed attacks improves by one tier."
FEAT.kind = "general"
FEAT.level = 1
FEAT.traits = {"general"}
FEAT.weaponProfImprove = "unarmed"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local weapons = character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	weapons.unarmed = math.min(rpg.RANK_LEGENDARY, (tonumber(weapons.unarmed) or 0) + 1)
	character:SetData(rpg.DATA_WEAPON_PROF, weapons)
end
