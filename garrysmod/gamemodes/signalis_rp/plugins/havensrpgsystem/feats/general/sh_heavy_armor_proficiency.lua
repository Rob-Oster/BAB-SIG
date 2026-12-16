FEAT.name = "Heavy Armor Proficiency"
FEAT.description = "Your proficiency with heavy armor improves by one tier. Requires at least Trained in medium armor."
FEAT.kind = "general"
FEAT.level = 7
FEAT.traits = {"general"}
FEAT.requiredArmorProf = {category = "medium", rank = 1}
FEAT.armorProfImprove = "heavy"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local armor = character:GetData(rpg.DATA_ARMOR_PROF, {}) or {}
	armor.heavy = math.min(rpg.RANK_LEGENDARY, (tonumber(armor.heavy) or 0) + 1)
	character:SetData(rpg.DATA_ARMOR_PROF, armor)
end
