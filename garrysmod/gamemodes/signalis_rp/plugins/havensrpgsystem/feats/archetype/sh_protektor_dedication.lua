FEAT.name = "Protektor Dedication"
FEAT.description = "You are learned in the ways of the Protektorate. Train in Intimidation and medium armor if untrained; gain Shield Block if you lack it."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "protektor"}
FEAT.grantsReaction = "shield_block"
FEAT.trainSkills = {"intimidation"}
FEAT.trainArmor = {"medium"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.intimidation) or 0) < 1) then ranks.intimidation = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
	local armor = character:GetData(rpg.DATA_ARMOR_PROF, {}) or {}
	if ((tonumber(armor.medium) or 0) < 1) then armor.medium = 1 end
	character:SetData(rpg.DATA_ARMOR_PROF, armor)
end
