
local PLUGIN = PLUGIN

PLUGIN.name = "Persistent Corpses"
PLUGIN.author = "`impulse"
PLUGIN.description = "Makes player corpses stay on the map after the player has respawned."
PLUGIN.license = [[
Copyright 2018 - 2020 Igor Radovanovic

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
]]
PLUGIN.readme = [[
Makes player corpses stay on the map after the player has respawned. Items can also be set to drop into the ragdoll's inventory
upon death.

## Enabling drops
To allow items to be put into a corpse's inventory when a player dies, you must set the `dropItemsOnDeath` config to `true`,
and then add `ITEM.bDropOnDeath = true` to any item that you want to be placed into the inventory.
]]

PLUGIN.hardCorpseMax = 64

ix.lang.AddTable("english", {
	searchingCorpse = "Searching corpse...",
	takingCorpseAmmo = "Taking ammunition..."
})

local entityMeta = FindMetaTable("Entity")

if (CLIENT) then
	if (!entityMeta.GetEntityMenu) then
		function entityMeta:GetEntityMenu(client)
			-- Persistent corpses should add menu entries only for ragdolls.
			if (self:GetClass() == "prop_ragdoll" and self:GetNetVar("ixPersistentCorpse", false)) then
				local options = {}
				hook.Run("GetEntityMenu", self, options, client)
				return options
			end

			-- Fallback to the entity class menu when available (e.g. ix_item).
			local stored = scripted_ents.GetStored(self:GetClass())
			local classTable = stored and stored.t or nil

			if (classTable and isfunction(classTable.GetEntityMenu)) then
				return classTable.GetEntityMenu(self, client)
			end

			return {}
		end
	end
else
	-- Always reinstall: an older version only checked GetStored(child) and never walked Base,
	-- so base-init OnOptionSelected on shared-only SENTs (ix_emp_*) was a silent no-op.
	function entityMeta:OnOptionSelected(client, option, data)
		-- Handle persistent corpse options here; defer everything else to entity class.
		if (self:GetClass() == "prop_ragdoll" and self:GetNetVar("ixPersistentCorpse", false)) then
			hook.Run("OnEntityOptionSelected", self, client, option, data)
			return
		end

		-- Walk ENT.Base — GetStored(child) alone misses methods defined only on the base SENT.
		local className = self:GetClass()

		while (isstring(className) and className != "") do
			local stored = scripted_ents.GetStored(className)
			local classTable = stored and stored.t or nil

			if (istable(classTable) and isfunction(classTable.OnOptionSelected)) then
				return classTable.OnOptionSelected(self, client, option, data)
			end

			className = istable(classTable) and classTable.Base or nil
		end
	end
end

ix.config.Add("persistentCorpses", true, "Whether or not corpses remain on the map after a player dies and respawns.", nil, {
	category = "Persistent Corpses"
})

ix.config.Add("corpseMax", 8, "Maximum number of corpses that are allowed to be spawned.", nil, {
	data = {min = 0, max = PLUGIN.hardCorpseMax},
	category = "Persistent Corpses"
})

ix.config.Add("corpseDecayTime", 60, "How long it takes for a corpse to decay in seconds. Set to 0 to never decay.", nil, {
	data = {min = 0, max = 1800},
	category = "Persistent Corpses"
})

ix.config.Add("corpseSearchTime", 1, "How long it takes to search a corpse.", nil, {
	data = {min = 0, max = 60},
	category = "Persistent Corpses"
})

ix.config.Add("corpseTakeAmmoTime", 1, "How long it takes to take ammunition from a corpse.", nil, {
	data = {min = 0, max = 60},
	category = "Persistent Corpses"
})

ix.config.Add("dropItemsOnDeath", false, "Whether or not to drop specific items on death.", nil, {
	category = "Persistent Corpses"
})

ix.config.Add("allItemsDroppableOnDeath", false, "Whether or not all items should be dropped into corpse inventories on death.", nil, {
	category = "Persistent Corpses"
})

ix.config.Add("bleedoutEnabled", false, "Whether or not bleedout should be enabled for persistent corpses.", nil, {
	category = "Persistent Corpses"
})

ix.config.Add("wipeAmmoOnDeath", false, "Whether or not ammo is wiped on death. This overrides dropping ammo on death.", nil, {
	category = "Persistent Corpses"
})

ix.config.Add("dropAmmoOnDeath", true, "Whether or not ammo is placed onto persistent corpses on death.", nil, {
	category = "Persistent Corpses"
})

if (SERVER) then
	PLUGIN.corpses = {}

	local function collectAmmoData(client)
		local summary = {}
		local total = 0
		local seen = {}

		for ammoID = 1, 255 do
			local ammoType = game.GetAmmoName(ammoID)

			if (ammoType and ammoType != "" and !seen[ammoType]) then
				seen[ammoType] = true

				local count = client:GetAmmoCount(ammoType)

				if (count and count > 0) then
					summary[#summary + 1] = {
						ammoType = ammoType,
						count = count
					}

					total = total + count
				end
			end
		end

		return summary, total
	end

	local function ammoSummaryToMap(ammoData)
		local ammoTable = {}

		for _, entry in ipairs(istable(ammoData) and ammoData or {}) do
			local ammoType = tostring(entry.ammoType or "")
			local count = tonumber(entry.count) or 0

			if (ammoType != "" and count > 0) then
				ammoTable[ammoType] = count
			end
		end

		return ammoTable
	end

	local function clearAmmo(client)
		local cleared = 0
		local seen = {}

		for ammoID = 1, 255 do
			local ammoType = game.GetAmmoName(ammoID)

			if (ammoType and ammoType != "" and !seen[ammoType]) then
				seen[ammoType] = true

				local count = client:GetAmmoCount(ammoType)

				if (count and count > 0) then
					client:SetAmmo(0, ammoType)
					cleared = cleared + count
				end
			end
		end

		return cleared
	end

	local function addAmmoToPlayer(client, ammoData)
		local moved = 0

		for _, entry in ipairs(istable(ammoData) and ammoData or {}) do
			local ammoType = entry.ammoType
			local count = tonumber(entry.count) or 0

			if (ammoType and ammoType != "" and count > 0) then
				local reserve = client:GetAmmoCount(ammoType)
				client:SetAmmo(reserve + count, ammoType)
				moved = moved + count
			end
		end

		return moved
	end

	local function restoreCharacterAmmo(client)
		if (!IsValid(client)) then return end

		local character = client:GetCharacter()
		if (!character) then return end

		local ammoTable = character:GetData("ammo")
		if (!istable(ammoTable)) then return end

		for ammoType, count in pairs(ammoTable) do
			count = tonumber(count) or 0

			if (isstring(ammoType) and ammoType != "" and count > 0) then
				client:SetAmmo(count, ammoType)
			end
		end
	end

	local function updateCorpseAmmoState(entity)
		if (!IsValid(entity)) then return end

		local ammoData = entity.ixAmmoData
		local hasAmmo = istable(ammoData) and #ammoData > 0
		local totalAmmo = 0

		if (hasAmmo) then
			for _, entry in ipairs(ammoData) do
				totalAmmo = totalAmmo + (tonumber(entry.count) or 0)
			end
		end

		entity:SetNetVar("ixCorpseHasAmmo", hasAmmo)
		entity:SetNetVar("ixCorpseAmmoTotal", totalAmmo)
	end

	local function updateCorpseInventoryState(entity)
		if (!IsValid(entity)) then return end

		entity:SetNetVar("ixCorpseHasInventory", entity.ixInventory != nil)
	end

	-- disable the regular hl2 ragdolls
	function PLUGIN:ShouldSpawnClientRagdoll(client)
		return false
	end

	function PLUGIN:PlayerSpawn(client)
		client:SetLocalVar("ragdoll", nil)

		timer.Simple(0.25, function()
			restoreCharacterAmmo(client)
		end)
	end

	function PLUGIN:ShouldRemoveRagdollOnDeath(client)
		return false
	end

	function PLUGIN:PlayerInitialSpawn(client)
		self:CleanupCorpses()
	end

	function PLUGIN:CleanupCorpses(maxCorpses)
		maxCorpses = maxCorpses or ix.config.Get("corpseMax", 8)
		local toRemove = {}

		if (#self.corpses > maxCorpses) then
			for k, v in ipairs(self.corpses) do
				if (!IsValid(v)) then
					toRemove[#toRemove + 1] = k
				elseif (#self.corpses - #toRemove > maxCorpses) then
					v:Remove()
					toRemove[#toRemove + 1] = k
				end
			end
		end

		for k, _ in ipairs(toRemove) do
			table.remove(self.corpses, k)
		end
	end

	function PLUGIN:RemoveEquippableItem(client, item)
		if (item.Unequip) then
			item:Unequip(client)
		elseif (item.RemoveOutfit) then
			item:RemoveOutfit(client)
		elseif (item.RemovePart) then
			item:RemovePart(client)
		end
	end

	function PLUGIN:DoPlayerDeath(client, attacker, damageinfo)
		if (!ix.config.Get("persistentCorpses", true)) then
			return
		end

		-- SF2e dying track: no persistent corpse until the player chooses Respawn / Permadeath.
		if (IsValid(client) and client:GetCharacter() and !client.ixSf2eAllowHelixDeath) then
			return
		end

		if (hook.Run("ShouldSpawnPlayerCorpse", client) == false) then
			return
		end

		-- remove old corpse if we've hit the limit
		local maxCorpses = ix.config.Get("corpseMax", 8)

		if (maxCorpses == 0) then
			return
		end

		local entity = IsValid(client.ixRagdoll) and client.ixRagdoll or client:CreateServerRagdoll()
		local decayTime = ix.config.Get("corpseDecayTime", 60)
		local uniqueID = "ixCorpseDecay" .. entity:EntIndex()

		entity:RemoveCallOnRemove("fixer")
		entity:CallOnRemove("ixPersistentCorpse", function(ragdoll)
			if (ragdoll.ixInventory) then
				ix.storage.Close(ragdoll.ixInventory)
			end

			if (IsValid(client) and !client:Alive()) then
				client:SetLocalVar("ragdoll", nil)
			end

			local index

			for k, v in ipairs(PLUGIN.corpses) do
				if (v == ragdoll) then
					index = k
					break
				end
			end

			if (index) then
				table.remove(PLUGIN.corpses, index)
			end

			if (timer.Exists(uniqueID)) then
				timer.Remove(uniqueID)
			end
		end)

		-- start decay process only if we have a time set
		if (decayTime > 0) then
			timer.Create(uniqueID, decayTime, 1, function()
				if (IsValid(entity)) then
					entity:Remove()
				else
					timer.Remove(uniqueID)
				end
			end)
		end

		-- remove reference to ragdoll so it isn't removed on spawn when SetRagdolled is called
		client.ixRagdoll = nil
		-- remove reference to the player so no more damage can be dealt
		entity.ixPlayer = nil

		self.corpses[#self.corpses + 1] = entity

		-- clean up old corpses after we've added this one
		if (#self.corpses >= maxCorpses) then
			self:CleanupCorpses(maxCorpses)
		end

		hook.Run("OnPlayerCorpseCreated", client, entity)
	end

	function PLUGIN:OnPlayerCorpseCreated(client, entity)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		client:SetLocalVar("ragdoll", entity:EntIndex())

		local charInventory = character:GetInventory()
		local shouldDropItems = ix.config.Get("dropItemsOnDeath", false)
		local dropAllItems = shouldDropItems and ix.config.Get("allItemsDroppableOnDeath", false)
		local shouldWipeAmmo = ix.config.Get("wipeAmmoOnDeath", false)
		local shouldDropAmmo = ix.config.Get("dropAmmoOnDeath", true) and !shouldWipeAmmo
		local currentAmmoData = collectAmmoData(client)

		entity:SetNetVar("ixPersistentCorpse", true)

		if (shouldDropItems and charInventory) then
			local width, height = charInventory:GetSize()
			local inventory = ix.item.CreateInv(width, height, os.time())
			inventory.noSave = true

			for _, slot in pairs(charInventory.slots) do
				for _, item in pairs(slot) do
					if (dropAllItems or item.bDropOnDeath) then
						if (item:GetData("equip")) then
							self:RemoveEquippableItem(client, item)
						end

						item:Transfer(inventory:GetID(), item.gridX, item.gridY)
					end
				end
			end

			entity.ixInventory = inventory
			updateCorpseInventoryState(entity)
		end

		if (shouldWipeAmmo) then
			character:SetData("ammo", {})
			clearAmmo(client)
			entity.ixAmmoData = nil
		elseif (shouldDropAmmo) then
			if (#currentAmmoData > 0) then
				entity.ixAmmoData = currentAmmoData
				character:SetData("ammo", {})
				clearAmmo(client)
			else
				entity.ixAmmoData = nil
			end
		else
			character:SetData("ammo", ammoSummaryToMap(currentAmmoData))
			entity.ixAmmoData = nil
		end

		updateCorpseAmmoState(entity)
		updateCorpseInventoryState(entity)
	end

	function PLUGIN:OpenCorpseInventory(client, entity)
		if (IsValid(entity) and entity:GetClass() == "prop_ragdoll" and entity.ixInventory and !ix.storage.InUse(entity.ixInventory)) then
			ix.storage.Open(client, entity.ixInventory, {
				entity = entity,
				name = "Corpse",
				searchText = "@searchingCorpse",
				searchTime = ix.config.Get("corpseSearchTime", 1)
			})
		end
	end

	function PLUGIN:PlayerUse(client, entity)
		if (entity:GetClass() == "prop_ragdoll" and entity.ixInventory and !ix.storage.InUse(entity.ixInventory)) then
			return false
		end
	end

	function PLUGIN:OnEntityOptionSelected(entity, client, option, data)
		if (!IsValid(entity) or entity:GetClass() != "prop_ragdoll" or !entity:GetNetVar("ixPersistentCorpse", false)) then
			return
		end

		if (option == "Search Corpse") then
			self:OpenCorpseInventory(client, entity)
		elseif (option == "Take Ammunition") then
			if (!entity.ixAmmoData or #entity.ixAmmoData == 0) then
				client:Notify("This corpse has no ammunition.")
				updateCorpseAmmoState(entity)
				return
			end

			local takeAmmoTime = ix.config.Get("corpseTakeAmmoTime", 1)
			client:SetAction("@takingCorpseAmmo", takeAmmoTime)

			client:DoStaredAction(entity, function()
				if (!IsValid(entity) or entity:GetClass() != "prop_ragdoll") then
					return
				end

				if (!entity.ixAmmoData or #entity.ixAmmoData == 0) then
					client:Notify("This corpse has no ammunition.")
					updateCorpseAmmoState(entity)
					return
				end

				local moved = addAmmoToPlayer(client, entity.ixAmmoData)
				entity.ixAmmoData = nil
				updateCorpseAmmoState(entity)

				if (moved > 0) then
					client:Notify(string.format("You take %d rounds from the corpse.", moved))
				else
					client:Notify("This corpse has no ammunition.")
				end
			end, takeAmmoTime, function()
				if (IsValid(client)) then
					client:NotifyLocalized("interrupted")
				end
			end)
		end
	end
else
	function PLUGIN:GetEntityMenu(entity, options, client)
		if (!IsValid(entity) or entity:GetClass() != "prop_ragdoll" or !entity:GetNetVar("ixPersistentCorpse", false)) then
			return
		end

		if (entity:GetNetVar("ixCorpseHasInventory", false)) then
			options["Search Corpse"] = true
		end

		if (entity:GetNetVar("ixCorpseHasAmmo", false)) then
			options["Take Ammunition"] = true
		end
	end
end
