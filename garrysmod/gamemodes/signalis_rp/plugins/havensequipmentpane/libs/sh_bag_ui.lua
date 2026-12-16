ix.haven = ix.haven or {}
ix.haven.bagUI = ix.haven.bagUI or {}

local BAGUI = ix.haven.bagUI

BAGUI.DATA_KEY = "havenBagUI"

function BAGUI.NormalizeState(raw)
	raw = istable(raw) and raw or {}

	local open = {}
	local seen = {}

	if (istable(raw.open)) then
		for _, invID in ipairs(raw.open) do
			invID = tonumber(invID)

			if (invID and !seen[invID]) then
				seen[invID] = true
				open[#open + 1] = invID
			end
		end
	end

	local pos = {}

	if (istable(raw.pos)) then
		for key, value in pairs(raw.pos) do
			if (istable(value) and isnumber(value.x) and isnumber(value.y) and (value.x > 1 or value.y > 1)) then
				pos[tostring(key)] = {
					x = math.Round(value.x),
					y = math.Round(value.y),
				}
			end
		end
	end

	return {
		saved = raw.saved == true,
		open = open,
		pos = pos,
	}
end

function BAGUI.GetState(character)
	if (!character) then
		return BAGUI.NormalizeState()
	end

	return BAGUI.NormalizeState(character:GetData(BAGUI.DATA_KEY))
end

function BAGUI.HasSavedState(character)
	local state = BAGUI.GetState(character)

	return state.saved
end

if (SERVER) then
	util.AddNetworkString("ixHavenBagUISet")

	function BAGUI.CharacterOwnsBagInventory(character, invID)
		invID = tonumber(invID)

		if (!character or !invID) then
			return false
		end

		local function ownsItem(item)
			return item and item.isBag and tonumber(item:GetData("id")) == invID
		end

		local inventory = character:GetInventory()

		if (inventory) then
			for _, item in pairs(inventory:GetItems()) do
				if (ownsItem(item)) then
					return true
				end
			end
		end

		local charPanel = character.GetCharPanel and character:GetCharPanel()

		if (charPanel) then
			for _, item in pairs(charPanel:GetItems()) do
				if (ownsItem(item)) then
					return true
				end
			end
		end

		return false
	end

	function BAGUI.ValidateState(character, state)
		state = BAGUI.NormalizeState(state)

		local open = {}
		local pos = {}

		for _, invID in ipairs(state.open) do
			if (BAGUI.CharacterOwnsBagInventory(character, invID)) then
				open[#open + 1] = invID

				local savedPos = state.pos[tostring(invID)]

				if (savedPos) then
					pos[tostring(invID)] = savedPos
				end
			end
		end

		for key, savedPos in pairs(state.pos) do
			local invID = tonumber(key)

			if (invID and BAGUI.CharacterOwnsBagInventory(character, invID) and !pos[key]) then
				pos[key] = savedPos
			end
		end

		state.open = open
		state.pos = pos
		state.saved = true

		return state
	end

	net.Receive("ixHavenBagUISet", function(_, client)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local state = BAGUI.ValidateState(character, net.ReadTable())

		character:SetData(BAGUI.DATA_KEY, state)
	end)
end
