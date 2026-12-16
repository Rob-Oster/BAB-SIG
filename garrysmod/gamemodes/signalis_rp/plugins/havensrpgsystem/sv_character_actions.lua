if (!SERVER) then
	return
end

local rpg = ix.haven.rpg

util.AddNetworkString("ixHavenRpgActionToggle")
util.AddNetworkString("ixHavenRpgActionPrompt")

local function ensureDefaultActions()
	if (rpg.actions.list and rpg.actions.list.toggle_gait) then
		return
	end

	hook.Run("HavenRpgRegisterDefaultActions")
end

local function syncAppearance(character)
	if (character and character.HavenRpgSyncActionAppearance) then
		character:HavenRpgSyncActionAppearance()
	end
end

hook.Add("CharacterLoaded", "HavenRpgSyncActionAppearance", function(character)
	syncAppearance(character)
end)

hook.Add("PlayerLoadedCharacter", "HavenRpgSyncActionAppearance", function(_, character)
	syncAppearance(character)
end)

net.Receive("ixHavenRpgActionToggle", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	ensureDefaultActions()

	local actionId = net.ReadString()
	local enabled = net.ReadBool()
	local def = rpg.actions.list[actionId]

	if (!def or def.type != "toggle") then
		return
	end

	if (!character:HavenRpgSetActionToggle(actionId, enabled)) then
		if (actionId == "tune_out_song" and enabled) then
			client:NotifyLocalized("havenRpgActionTuneOutNeedShield")
		end

		return
	end

	if (rpg.RefreshMovementSpeeds) then
		rpg.RefreshMovementSpeeds(client, character)
	end

	if (character.Save) then
		character:Save()
	end
end)

net.Receive("ixHavenRpgActionPrompt", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	ensureDefaultActions()

	local actionId = net.ReadString()
	local text = net.ReadString()
	local def = rpg.actions.list[actionId]

	if (!def or def.type != "prompt" or !isstring(def.dataKey)) then
		return
	end

	if (!character:HavenRpgSetActionPrompt(def.dataKey, text)) then
		return
	end

	text = isstring(text) and text:gsub("^%s+", ""):gsub("%s+$", "") or ""

	if (text == "") then
		if (def.dataKey == rpg.DATA_EMERGENT_ACTION) then
			client:NotifyLocalized("havenRpgActionEmergentCleared")
		else
			client:NotifyLocalized("havenRpgActionPersistentCleared")
		end
	else
		if (def.dataKey == rpg.DATA_EMERGENT_ACTION) then
			client:NotifyLocalized("havenRpgActionEmergentSet")
		else
			client:NotifyLocalized("havenRpgActionPersistentSet")
		end
	end

	if (character.Save) then
		character:Save()
	end
end)
