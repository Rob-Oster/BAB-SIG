FEAT.name = "My Thing"
FEAT.description = "Choose one craft specialty and treat your Crafting rank as 1 higher for it (max 3)."
FEAT.kind = "class"
FEAT.level = 8
FEAT.class = "civilian"
FEAT.traits = {"class", "civilian"}
FEAT.craftRankBonus = 1
function FEAT:OnApply(character)
	if (character and character.SetData) then
		character:SetData("sf2e_master_of_the_line", true)
	end
end
