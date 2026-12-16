FEAT.name = "Operative Dedication"
FEAT.description = "You are learned in the ways of the Operative. Train in Stealth if untrained; gain a +1 circumstance bonus to initiative while hidden."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "operative"}
FEAT.hiddenInitiativeBonus = 1
FEAT.trainSkills = {"stealth"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.stealth) or 0) < 1) then ranks.stealth = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
end
