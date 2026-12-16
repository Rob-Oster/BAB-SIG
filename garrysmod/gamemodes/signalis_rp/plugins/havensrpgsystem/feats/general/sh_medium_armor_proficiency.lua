FEAT.name = "Medium Armor Proficiency"
FEAT.description = "Your proficiency with medium armor improves by one tier. Requires at least Trained in light armor."
FEAT.kind = "general"
FEAT.level = 5
FEAT.traits = {"general"}
FEAT.requiredArmorProf = {category = "light", rank = 1}
FEAT.armorProfImprove = "medium"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local armor = character:GetData(rpg.DATA_ARMOR_PROF, {}) or {}
	armor.medium = math.min(rpg.RANK_LEGENDARY, (tonumber(armor.medium) or 0) + 1)
	character:SetData(rpg.DATA_ARMOR_PROF, armor)
end
