
FACTION.name = "Unsorted"
FACTION.description = "A listless soul. The role for pending participants."
FACTION.color = Color(127, 0, 255, 255)
FACTION.isDefault = true
FACTION.availableByDefault = true
FACTION.isGloballyRecognized = true

function FACTION:OnCharacterCreated(client, character)
	local id = Schema:ZeroNumber(math.random(1, 99999), 5)
	local inventory = character:GetInventory()

	character:SetData("cid", id)
end

FACTION_UNSORTED = FACTION.index
