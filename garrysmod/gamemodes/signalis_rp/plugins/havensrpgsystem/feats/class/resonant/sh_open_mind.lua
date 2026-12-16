FEAT.name = "Open Mind"
FEAT.description = "Gain 1 additional Focus Point, and cantrips with the bioresonance trait gain a +1 status bonus to attack rolls and DCs."
FEAT.kind = "class"
FEAT.level = 1
FEAT.class = "resonant"
FEAT.traits = {"class", "resonant"}
FEAT.focusPointsBonus = 1
FEAT.cantripStatusBonus = 1
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local mx = tonumber(character:GetData(rpg.DATA_FOCUS_MAX, 1)) or 1
	character:SetData(rpg.DATA_FOCUS_MAX, mx + 1)
end
