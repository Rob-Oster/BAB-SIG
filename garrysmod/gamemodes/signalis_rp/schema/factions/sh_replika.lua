
FACTION.name = "Replika"
FACTION.description = "A biomechanical human made by AEON."
FACTION.color = Color(194, 54, 8, 255)
FACTION.isDefault = false
FACTION.availableByDefault = false

-- Haven RPG chargen: Replika point pools and per-stat movement from baseline.
FACTION.havenRpgCharGen = {
	attributePoints = 2,
	skillPoints = 12,
	subskillPoints = 20,
	maxReductiveAttribute = 1,
	maxAdditiveAttribute = 2,
	maxReductiveSkill = 2,
	maxAdditiveSkill = 3,
	maxReductiveSubskill = 5,
	maxAdditiveSubskill = 10,
}

function FACTION:OnCharacterCreated(client, character)
	local id = Schema:ZeroNumber(math.random(1, 99999), 5)
	local inventory = character:GetInventory()

	character:SetData("cid", id)
end

FACTION_REPLIKA = FACTION.index
