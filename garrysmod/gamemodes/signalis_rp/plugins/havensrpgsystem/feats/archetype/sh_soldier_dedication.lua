FEAT.name = "Soldier Dedication"
FEAT.description = "You are learned in the ways of the Soldier. Train in Athletics if untrained; gain proficiency in martial weapons at trained if lower."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "soldier"}
FEAT.trainSkills = {"athletics"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.athletics) or 0) < 1) then ranks.athletics = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
	local weapons = character:GetData(rpg.DATA_WEAPON_PROF, {}) or {}
	if ((tonumber(weapons.martial) or 0) < 1) then weapons.martial = 1 end
	character:SetData(rpg.DATA_WEAPON_PROF, weapons)
end
