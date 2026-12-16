FEAT.name = "Civilian Dedication"
FEAT.description = "You learned in the ways of the mundane. Train in Crafting or Society (your choice at apply); gain Specialty Crafting at basic for one specialty."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "civilian"}
FEAT.craftSpecialty = "choose"
FEAT.craftRank = 1
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	if ((tonumber(ranks.crafting) or 0) < 1) then ranks.crafting = 1 end
	character:SetData(rpg.DATA_SKILL_RANKS, ranks)
	character:SetData("sf2e_specialty_crafting", true)
end
