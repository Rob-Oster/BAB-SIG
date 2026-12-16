FEAT.name = "Envoy Dedication"
FEAT.description = "You are learned in the way of the Envoy. Train in Diplomacy if untrained; once per day you can use Advisor."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "envoy"}
FEAT.grantsAction = "advisor"
FEAT.trainSkills = {"diplomacy"}
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.diplomacy) or 0) < 1) then ranks.diplomacy = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
end
