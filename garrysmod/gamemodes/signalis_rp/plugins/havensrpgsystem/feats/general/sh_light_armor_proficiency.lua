FEAT.name = "Light Armor Proficiency"
FEAT.description = "Your proficiency with light armor improves by one tier."
FEAT.kind = "general"
FEAT.level = 3
FEAT.traits = {"general"}
FEAT.armorProfImprove = "light"

function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end

	local armor = character:GetData(rpg.DATA_ARMOR_PROF, {}) or {}
	armor.light = math.min(rpg.RANK_LEGENDARY, (tonumber(armor.light) or 0) + 1)
	character:SetData(rpg.DATA_ARMOR_PROF, armor)
end
