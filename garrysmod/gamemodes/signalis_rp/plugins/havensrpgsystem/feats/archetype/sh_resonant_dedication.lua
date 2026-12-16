FEAT.name = "Resonant Dedication"
FEAT.description = "You have opened yourself to the song of everything. Gain 1 Focus Point and the cantrip Song Pulse if you can cast; require bioresonance tier 1+."
FEAT.kind = "archetype"
FEAT.level = 2
FEAT.traits = {"archetype", "dedication", "resonant"}
FEAT.focusPointsBonus = 1
FEAT.grantsSpell = "song_pulse"
FEAT.requiresBioresonance = true
function FEAT:OnApply(character)
	local rpg = ix.haven and ix.haven.rpg
	if (!character or !rpg) then return end
	local mx = tonumber(character:GetData(rpg.DATA_FOCUS_MAX, 0)) or 0
	character:SetData(rpg.DATA_FOCUS_MAX, math.max(1, mx + 1))
	character:SetData("sf2e_grants_song_pulse", true)
end
