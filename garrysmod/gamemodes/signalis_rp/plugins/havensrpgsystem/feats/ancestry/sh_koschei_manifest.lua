FEAT.name = "Koschei Manifest"
FEAT.description = "It takes a special kind of person to be competently intimidating. You are trained in Intimidation if untrained, or gain a +1 circumstance bonus to Intimidation if already trained."
FEAT.kind = "ancestry"
FEAT.level = 1
FEAT.traits = {"ancestry"}
FEAT.intimidationTrainOrBonus = 1

function FEAT:OnApply(character)
	if (!character) then return end
	local rpg = ix.haven and ix.haven.rpg
	if (!rpg) then return end
	local ranks = character:GetData(rpg.DATA_SKILL_RANKS, {}) or {}
	local cur = tonumber(ranks.intimidation) or 0
	if (cur < 1) then
		ranks.intimidation = 1
		character:SetData(rpg.DATA_SKILL_RANKS, ranks)
	else
		character:SetData("sf2e_koschei_intim_bonus", 1)
	end
end
