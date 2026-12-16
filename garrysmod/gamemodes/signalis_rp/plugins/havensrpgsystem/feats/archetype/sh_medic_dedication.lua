FEAT.name = "Medic Dedication"
FEAT.description = "You are learned in the ways of emergency care. Train in Medicine if untrained; gain Battle Medicine."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "medic"}
FEAT.battleMedicine = true
FEAT.grantsAction = "battle_medicine"
FEAT.trainSkills = {"medicine"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.medicine) or 0) < 1) then ranks.medicine = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
end
