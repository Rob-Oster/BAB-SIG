FEAT.name = "Unarmored Proficiency"
FEAT.description = "Your proficiency with unarmored defense improves by one tier."
FEAT.kind = "general"
FEAT.level = 1
FEAT.traits = {"general"}
FEAT.armorProfImprove = "unarmored"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local armor = character:GetData(rpg.DATA_ARMOR_PROF, {}) or {}
	armor.unarmored = math.min(rpg.RANK_LEGENDARY, (tonumber(armor.unarmored) or 0) + 1)
	character:SetData(rpg.DATA_ARMOR_PROF, armor)
end
