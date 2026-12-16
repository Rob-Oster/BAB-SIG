if (!CLIENT) then
	return
end

-- Helix's ixCharacterInfo receiver replaces ix.char.loaded[id] with a fresh
-- character object. Inventory + CharPanel are bNoNetworking, so a mid-session
-- character:Sync() (RPG respec, languages, etc.) wipes character.vars.inv and
-- character.vars.charPanel on the client while ix.gui.inv1 can still show the
-- old inventory object it already holds.
--
-- GMod stores receivers under name:lower(), so lookups MUST use lowercase.
-- Functions cannot be indexed in Lua — track wrap state on net.* fields only.

local NET_NAME = "ixCharacterInfo"
local NET_KEY = NET_NAME:lower()

local function GetShell()
	return ix.haven and ix.haven.invShell
end

local function RecoverCharPanel(character)
	if (!character) then
		return nil
	end

	if (character.vars.charPanel) then
		return character.vars.charPanel
	end

	local charID = character:GetID()

	if (!ix.charPanels or !charID) then
		return nil
	end

	for _, candidate in pairs(ix.charPanels) do
		if (istable(candidate) and candidate.owner == charID) then
			character.vars.charPanel = candidate

			return candidate
		end
	end

	return nil
end

local function RestoreLocalCharacterRefs(character, preservedInv, preservedCharPanel)
	if (!character) then
		return
	end

	local shell = GetShell()

	if (preservedInv) then
		character.vars.inv = preservedInv
	elseif (shell and shell.EnsureCharacterInventoryRef) then
		shell.EnsureCharacterInventoryRef(character)
	end

	-- EnsureCharacterInventoryRef can also fill inv if preserve was empty/nil.
	if (!character.vars.inv and shell and shell.EnsureCharacterInventoryRef) then
		shell.EnsureCharacterInventoryRef(character)
	end

	if (preservedCharPanel) then
		character.vars.charPanel = preservedCharPanel
	else
		RecoverCharPanel(character)
	end
end

local function WrapCharacterInfoReceive()
	local current = net.Receivers and net.Receivers[NET_KEY]

	if (!isfunction(current)) then
		return false
	end

	-- Already installed and still the active receiver.
	if (net._havenCharacterInfoWrappedFn and current == net._havenCharacterInfoWrappedFn) then
		net._havenCharacterInfoWrapped = true

		return true
	end

	local original = current

	local wrapped = function(len)
		local localCharID = IsValid(LocalPlayer()) and LocalPlayer():GetNetVar("char")
		local oldCharacter = localCharID and ix.char.loaded[localCharID]
		local preservedInv = oldCharacter and oldCharacter.vars and oldCharacter.vars.inv
		local preservedCharPanel = oldCharacter and oldCharacter.vars and oldCharacter.vars.charPanel

		original(len)

		if (!localCharID) then
			return
		end

		local character = ix.char.loaded[localCharID]

		if (!character) then
			return
		end

		RestoreLocalCharacterRefs(character, preservedInv, preservedCharPanel)

		timer.Simple(0, function()
			local shell = GetShell()
			local refreshed = ix.char.loaded[localCharID]

			if (!refreshed) then
				return
			end

			-- Second pass in case inventory/charpanel net arrived in the same tick.
			RestoreLocalCharacterRefs(refreshed, refreshed.vars.inv, refreshed.vars.charPanel)

			if (shell and shell.RefreshAfterCharacterResync) then
				shell.RefreshAfterCharacterResync(refreshed)
			end
		end)
	end

	net._havenCharacterInfoOriginal = original
	net._havenCharacterInfoWrappedFn = wrapped
	net.Receivers[NET_KEY] = wrapped
	net._havenCharacterInfoWrapped = true

	return true
end

ix.haven = ix.haven or {}
ix.haven.RecoverCharPanel = RecoverCharPanel

hook.Add("InitializedPlugins", "HavenEquipPaneCharacterSyncWrap", function()
	WrapCharacterInfoReceive()
end)

hook.Add("InitPostEntity", "HavenEquipPaneCharacterSyncWrap", function()
	WrapCharacterInfoReceive()
end)

-- Helix may register late relative to plugin init; keep trying briefly.
timer.Create("HavenEquipPaneCharacterSyncWrap", 1, 15, function()
	if (WrapCharacterInfoReceive()) then
		timer.Remove("HavenEquipPaneCharacterSyncWrap")
	end
end)
