
function Schema:CanPlayerUseBusiness(client, uniqueID)
	if (client:Team() == FACTION_UNSORTED) then
		return false
	end

	if (client:Team() == FACTION_GESTALT or client:Team() == FACTION_REPLIKA) then
		local itemTable = ix.item.list[uniqueID]

		if (itemTable) then
			if (itemTable.permit) then
				local character = client:GetCharacter()

				if (!character) then
					return false
				end

				local inventory = character:GetInventory()

				if (!inventory) then
					return false
				end

				if (!inventory:HasItem("permit_"..itemTable.permit)) then
					return false
				end
			elseif (itemTable.base ~= "base_permit") then
				return false
			end
		end
	end
end

function Schema:CanDrive()
	return false
end

local function havenWrnrLookupSequence(client, sequenceName)
	if (!isstring(sequenceName) or sequenceName == "") then
		return
	end

	local sequence = client:LookupSequence(sequenceName)

	if (sequence and sequence > 0) then
		return sequence
	end
end

local GESTALT_FG2_WALK_SEQUENCES = {
	"walkunarmed_all",
	"walk_all",
	"menu_walk",
	"walk",
}

local GESTALT_FG2_RUN_SEQUENCES = {
	"run_all",
	"run_all_TC",
	"run",
}

local function havenLookupSequenceList(client, names)
	if (!istable(names)) then
		return
	end

	for _, name in ipairs(names) do
		local sequence = havenWrnrLookupSequence(client, name)

		if (sequence) then
			return sequence
		end
	end
end

local function havenIsGestaltFg2Model(model)
	model = string.lower(model or "")

	return string.find(model, "signalis_fg2", 1, true) != nil
end

local function havenTranslateGestaltFg2GroundActivity(client, act)
	local clientInfo = client:GetTable()
	local bRaised = client:IsWepRaised()
	local actEntry = client.ixAnimTable and client.ixAnimTable[act]

	if (act == ACT_MP_WALK or act == ACT_MP_RUN or act == ACT_MP_CROUCHWALK) then
		local sequence = havenLookupSequenceList(client, act == ACT_MP_RUN and GESTALT_FG2_RUN_SEQUENCES or GESTALT_FG2_WALK_SEQUENCES)

		if (sequence) then
			clientInfo.CalcSeqOverride = sequence

			return true
		end
	end

	if (istable(actEntry)) then
		local chosen = actEntry[bRaised and 2 or 1]

		if (isstring(chosen)) then
			local names = {chosen}

			if (act == ACT_MP_WALK or act == ACT_MP_CROUCHWALK) then
				for _, name in ipairs(GESTALT_FG2_WALK_SEQUENCES) do
					names[#names + 1] = name
				end
			elseif (act == ACT_MP_RUN) then
				for _, name in ipairs(GESTALT_FG2_RUN_SEQUENCES) do
					names[#names + 1] = name
				end
			end

			local sequence = havenLookupSequenceList(client, names)

			if (sequence) then
				clientInfo.CalcSeqOverride = sequence

				return true
			end
		elseif (chosen) then
			return chosen
		end
	end

	if (act == ACT_MP_WALK) then
		return bRaised and ACT_HL2MP_WALK_PISTOL or ACT_HL2MP_WALK
	elseif (act == ACT_MP_RUN) then
		return bRaised and ACT_HL2MP_RUN_PISTOL or ACT_HL2MP_RUN
	elseif (act == ACT_MP_CROUCHWALK) then
		return bRaised and ACT_HL2MP_WALK_CROUCH_RIFLE or ACT_HL2MP_WALK_CROUCH
	end
end

function Schema:HandlePlayerNoClipping(client, velocity)
	if (client.ixAnimModelClass == "wrnr" and client:GetMoveType() == MOVETYPE_NOCLIP and !client:InVehicle()) then
		local clientInfo = client:GetTable()

		clientInfo.m_bWasNoclipping = true

		return true
	end
end

function Schema:TranslateActivity(client, act)
	if ((client.ixAnimModelClass == "gestalt_fg2" or havenIsGestaltFg2Model(client:GetModel())) and client.ixAnimTable) then
		local clientInfo = client:GetTable()

		if (client:OnGround() and !client:InVehicle()) then
			local resolved = havenTranslateGestaltFg2GroundActivity(client, act)

			if (resolved == true) then
				return
			elseif (resolved) then
				return resolved
			end
		elseif (!client:OnGround() and !client:InVehicle()) then
			local actEntry = clientInfo.ixAnimTable[act]

			if (istable(actEntry)) then
				local bRaised = client:IsWepRaised()
				local chosen = actEntry[bRaised and 2 or 1]

				if (isstring(chosen)) then
					local sequence = havenWrnrLookupSequence(client, chosen)

					if (sequence) then
						clientInfo.CalcSeqOverride = sequence

						return
					end
				elseif (chosen) then
					return chosen
				end
			end

			local glide = client.ixAnimGlide

			if (isstring(glide)) then
				local sequence = havenWrnrLookupSequence(client, glide)

				if (sequence) then
					clientInfo.CalcSeqOverride = sequence

					return
				end
			elseif (glide) then
				return glide
			end
		end
	end

	if (client.ixAnimModelClass == "wrnr" and client.ixAnimTable) then
		local clientInfo = client:GetTable()
		local wrnrAnims = ix.anim.wrnr

		if (client:GetMoveType() == MOVETYPE_NOCLIP and !client:InVehicle()) then
			local sequence = havenWrnrLookupSequence(client, wrnrAnims.noclip or wrnrAnims.glide)

			if (sequence) then
				clientInfo.CalcSeqOverride = sequence

				return
			end
		elseif (!client:OnGround() and !client:InVehicle()) then
			local actEntry = clientInfo.ixAnimTable[act]

			if (istable(actEntry)) then
				local bRaised = client:IsWepRaised()
				local chosen = actEntry[bRaised and 2 or 1]

				if (isstring(chosen)) then
					local sequence = havenWrnrLookupSequence(client, chosen)

					if (sequence) then
						clientInfo.CalcSeqOverride = sequence

						return
					end
				elseif (chosen) then
					return chosen
				end
			end

			local sequence = havenWrnrLookupSequence(client, wrnrAnims.glide)

			if (sequence) then
				clientInfo.CalcSeqOverride = sequence

				return
			end
		end
	end
end

function Schema:OnItemTransferred(item, curInv, inventory)
	local bagInventory = item.GetInventory and item:GetInventory()

	if (!bagInventory) then
		return
	end

	if (inventory.storageInfo and isfunction(curInv.GetOwner)) then
		local owner = curInv:GetOwner()

		if (IsValid(owner)) then
			bagInventory:AddReceiver(owner)
		end
	end
end
