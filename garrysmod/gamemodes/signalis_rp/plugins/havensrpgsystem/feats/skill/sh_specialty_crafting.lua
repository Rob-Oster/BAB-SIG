FEAT.name = "Specialty Crafting"
FEAT.description = "Choose a craft specialty and treat related Crafting checks as specialized."
FEAT.kind = "skill"
FEAT.level = 1
FEAT.prereqs = {{skill = "crafting", rank = 1}}
FEAT.traits = {"skill", "crafting"}
FEAT.craftSpecialty = "choose"
FEAT.craftRank = 1
function FEAT:OnApply(character)
	-- Specialty chosen at sheet build; mark character as specialty crafter.
	if (character and character.SetData) then
		character:SetData("sf2e_specialty_crafting", true)
	end
end
