local PLUGIN = PLUGIN

local function ResolveItemBodyGroups(item, client, key)
	key = key or "bodyGroups"

	local bodyGroups = item[key]

	if (!bodyGroups) then
		return
	end

	if (isfunction(bodyGroups)) then
		bodyGroups = bodyGroups(item, client)
	end

	if (istable(bodyGroups)) then
		return bodyGroups
	end
end

local function ApplyBodyGroupsTable(client, bodyGroups)
	if (!istable(bodyGroups)) then
		return
	end

	local character = client:GetCharacter()

	for name, value in pairs(bodyGroups) do
		local index = client:FindBodygroupByName(name)

		if (index > -1) then
			if (character) then
				local groups = character:GetData("groups", {})

				groups[index] = value
				character:SetData("groups", groups)
			end

			client:SetBodygroup(index, value)
		end
	end
end

local function ApplyItemBodyGroups(client, item, key)
	local bodyGroups = ResolveItemBodyGroups(item, client, key)

	if (bodyGroups) then
		ApplyBodyGroupsTable(client, bodyGroups)
	end
end

function PLUGIN:CharacterLoaded(character)
	if (ix.haven.bagUI and ix.haven.bagUI.ValidateState) then
		character:SetData(ix.haven.bagUI.DATA_KEY, ix.haven.bagUI.ValidateState(character, ix.haven.bagUI.GetState(character)))
	end
end

-- Travel auto-load skips the character menu; re-push the char panel once the client is settled.
function PLUGIN:OnCharacterAutoLoaded(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	timer.Simple(0.5, function()
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		local plugin = ix.plugin.Get("havensequipmentpane")

		if (plugin and plugin.LoadCharPanelForCharacter) then
			character.ixCharPanelLoading = false
			character.ixCharPanelLoadingStarted = nil
			plugin:LoadCharPanelForCharacter(client, character)
		end
	end)
end

function PLUGIN:HavenRpgRespecSynced(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	local charPanel = character:GetCharPanel()

	if (!charPanel or !charPanel.Sync) then
		return
	end

	hook.Run("PreCharPanelClientSync", client, character, charPanel)
	charPanel:Sync(client, true, function()
		hook.Run("CharPanelLoaded", character)
	end)
end

function PLUGIN:PostPlayerLoadout(client)
	local character = client:GetCharacter()
	local charPanel = character and character:GetCharPanel()

	if (!charPanel) then
		return
	end

	for _, v in pairs(charPanel:GetItems()) do
		if (v.OnLoadout) then
			v:Call("OnLoadout", client)
		end
	end
end

function PLUGIN:CharacterPreSave(character)
	local client = character:GetPlayer()
	local charPanel = character:GetCharPanel()

	if (!charPanel) then
		return
	end

	for _, v in pairs(charPanel:GetItems()) do
		if (v.OnSave) then
			v:Call("OnSave", client)
		end
	end
end

function PLUGIN:CharPanelLoaded(character)
	local client = character:GetPlayer()
	local charPanel = character:GetCharPanel()

	if (!IsValid(client) or !charPanel) then
		return
	end

	for _, v in pairs(charPanel:GetItems()) do
		if (v.pacData and client.AddPart) then
			client:AddPart(v.uniqueID, v)
		end

		ApplyItemBodyGroups(client, v)
	end
end

function PLUGIN:CharPanelItemEquipped(client, item)
	if (!item.outfitCategory) then
		return
	end

	if (item.OnEquipped) then
		item:Call("OnEquipped", client)
	end

	if (item.bodyGroups) then
		ApplyItemBodyGroups(client, item)
	elseif (item.pacData and IsValid(client) and client.AddPart) then
		client:AddPart(item.uniqueID, item)
	end
end

function PLUGIN:CharPanelItemUnequipped(client, item)
	if (!item.outfitCategory) then
		return
	end

	if (item.OnUnequipped) then
		item:Call("OnUnequipped", client)
	end

	if (item.bodyGroups or item.bodyGroupsUnequipped) then
		local unequipped = ResolveItemBodyGroups(item, client, "bodyGroupsUnequipped")

		if (unequipped) then
			ApplyBodyGroupsTable(client, unequipped)
		else
			PLUGIN:UpdateBodygroup(client, item.outfitCategory, 0)
		end
	elseif (item.pacData and IsValid(client) and client.RemovePart) then
		client:RemovePart(item.uniqueID)
	end
end

function PLUGIN:CanPlayerEquipItem(client, item)
	if (!item.outfitCategory) then
		return
	end

	local character = client:GetCharacter()
	local charPanel = character and character:GetCharPanel()

	if (charPanel and charPanel:HasEquipped()) then
		client:Notify("You cannot equip a full outfit while wearing other equipment.")
		return false
	end
end

function PLUGIN:UpdateBodygroup(client, outfitCategory, bodygroup)
	local character = client:GetCharacter()
	if (!character) then
		return
	end

	local index = client:FindBodygroupByName(outfitCategory)
	if (index < 0) then
		return
	end

	local groups = character:GetData("groups", {})
	groups[index] = bodygroup

	character:SetData("groups", groups)
	client:SetBodygroup(index, bodygroup)
end
