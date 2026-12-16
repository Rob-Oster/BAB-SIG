FEAT.name = "Mechanic Dedication"
FEAT.description = "You are a learned mechanic. Train in Crafting if untrained; gain Quick Repair's time reduction at half strength."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "mechanic"}
FEAT.repairTimeMult = 0.75
FEAT.trainSkills = {"crafting"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.crafting) or 0) < 1) then ranks.crafting = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
end
