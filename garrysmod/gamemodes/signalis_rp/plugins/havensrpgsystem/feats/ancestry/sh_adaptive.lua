FEAT.name = "Adaptive"
FEAT.description = "You adapt under pressure. Gain a +1 circumstance bonus to one skill of your choice, chosen when you take this feat."
FEAT.kind = "ancestry"
FEAT.level = 1
FEAT.ancestry = "gestalt"
FEAT.traits = {"ancestry", "gestalt"}
FEAT.skillFlexBonus = 1
function FEAT:OnApply(character)
	if (character and character.SetData) then
		character:SetData("sf2e_adaptive", true)
	end
end
