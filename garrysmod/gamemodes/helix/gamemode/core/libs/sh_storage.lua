
--[[--
Player manipulation of inventories.

This library provides an easy way for players to manipulate other inventories. The only functions that you should need are
`ix.storage.Open` and `ix.storage.Close`. When opening an inventory as a storage item, it will display both the given inventory
and the player's inventory in the player's UI, which allows them to drag items to and from the given inventory.

Example usage:
	ix.storage.Open(client, inventory, {
		name = "Filing Cabinet",
		entity = ents.GetByIndex(3),
		bMultipleUsers = true,
		searchText = "Rummaging...",
		searchTime = 4
	})
]]
-- @module ix.storage

--- There are some parameters you can customize when opening an inventory as a storage object with `ix.storage.Open`.
-- @realm server
-- @table StorageInfoStructure
-- @field[type=entity] entity Entity to "attach" the inventory to. This is used to provide a location for the inventory for
-- things like making sure the player doesn't move too far away from the inventory, etc. This can also be a `player` object.
-- @field[type=number,opt=inventory id] id The ID of the nventory. This defaults to the inventory passed into `ix.Storage.Open`.
-- @field[type=string,opt="Storage"] name Title to display in the UI when the inventory is open.
-- @field[type=boolean,opt=false] bMultipleUsers Whether or not multiple players are allowed to view this inventory at the
-- same time.
-- @field[type=number,opt=0] searchTime How long the player has to wait before the inventory is opened.
-- @field[type=string,opt="@storageSearching"] text Text to display to the user while opening the inventory. If prefixed with
-- `"@"`, it will display a language phrase.
-- @field[type=function,opt] OnPlayerClose Called when a player who was accessing the inventory has closed it. The
-- argument passed to the callback is the player who closed it.
-- @field[type=table,opt={}] data Table of arbitrary data to send to the client when the inventory has been opened.

ix.storage = ix.storage or {}

if (SERVER) then
	util.AddNetworkString("ixStorageOpen")
	util.AddNetworkString("ixStorageClose")
	util.AddNetworkString("ixStorageExpired")
	util.AddNetworkString("ixStorageMoneyTake")
	util.AddNetworkString("ixStorageMoneyGive")
	util.AddNetworkString("ixStorageMoneyUpdate")

	-- Rummage pose while a world container / custom container is open. Held with
	-- ForceSequence(time 0) the same way dying holds its laying pose; released on
	-- search cancel or close. Player-search targets are excluded.
	local STORAGE_OPEN_POSE_NAMES = {
		"Roofidle1",
		"roofidle1",
		"RoofIdle1",
		"roof_idle_1",
		-- GMod player anim backup (m_anm / f_anm) when Roofidle1 is missing.
		"menu_gman",
		"Menu_Gman",
		"Menu Gman",
	}

	local function ResolveStorageOpenPose(client)
		if (!IsValid(client) or !client.LookupSequence) then
			return nil
		end

		for _, name in ipairs(STORAGE_OPEN_POSE_NAMES) do
			local id = client:LookupSequence(name)

			if (id and id > 0) then
				local real = client:GetSequenceName(id)

				if (isstring(real) and real != "") then
					return real
				end

				return name
			end
		end

		return nil
	end

	local STORAGE_OPEN_POSE_CLASSES = {
		ix_container = true,
		ix_contplus_container = true,
		ix_contplus_locker = true,
		ix_mnhr_cargo_attachment = true,
	}

	local function IsStorageOpenPoseEntity(entity)
		if (!IsValid(entity) or entity:IsPlayer()) then
			return false
		end

		local class = entity:GetClass()

		if (STORAGE_OPEN_POSE_CLASSES[class]) then
			return true
		end

		-- Persistent corpses only (not every ragdoll with an inventory pointer).
		if (class == "prop_ragdoll" and (entity.ixInventory or entity:GetNetVar("ixPersistentCorpse", false))) then
			return true
		end

		return false
	end

	local function ShouldUseStorageOpenPose(client, inventory)
		if (!IsValid(client) or !client:Alive()) then
			return false
		end

		if (client:GetNWBool("ixSf2eKnockedOut", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
			return false
		end

		if (client:GetNetVar("actEnterAngle")) then
			return false
		end

		if (client:GetMoveType() == MOVETYPE_NOCLIP or client:InVehicle()) then
			return false
		end

		local info = inventory and inventory.storageInfo

		return IsStorageOpenPoseEntity(info and info.entity)
	end

	function ix.storage.StartOpenPose(client, inventory)
		if (!ShouldUseStorageOpenPose(client, inventory) or !client.ForceSequence) then
			return
		end

		local sequence = ResolveStorageOpenPose(client)

		if (!sequence) then
			return
		end

		if (client.ixStoragePoseActive and client:GetNetVar("forcedSequence")) then
			return
		end

		timer.Remove("ixSeq" .. client:EntIndex())

		local previousMoveType = client:GetMoveType()

		-- time 0 = hold until LeaveSequence (same hold pattern as dying pose).
		local held = client:ForceSequence(sequence, nil, 0, false)

		if (held != false) then
			client.ixStoragePoseActive = true
			client.ixStoragePoseMoveType = previousMoveType
			client:SetNetVar("ixStorageOpenPose", true)
			client:SetCycle(0)
			client:SetPlaybackRate(1)
		end
	end

	function ix.storage.StopOpenPose(client)
		if (!IsValid(client) or !client.ixStoragePoseActive) then
			return
		end

		local previousMoveType = client.ixStoragePoseMoveType

		client.ixStoragePoseActive = nil
		client.ixStoragePoseMoveType = nil
		client:SetNetVar("ixStorageOpenPose", nil)

		if (client:GetNWBool("ixSf2eKnockedOut", false) or client:GetNWBool("ixSf2eDeathChoice", false)) then
			return
		end

		if (client:GetNetVar("actEnterAngle")) then
			return
		end

		if (client.LeaveSequence and client:GetNetVar("forcedSequence")) then
			client:LeaveSequence()

			if (previousMoveType == MOVETYPE_NOCLIP and client:GetMoveType() == MOVETYPE_WALK) then
				client:SetMoveType(MOVETYPE_NOCLIP)
			end
		else
			client:SetNetVar("forcedSequence", nil)
		end
	end

	--- Returns whether or not the given inventory has a storage context and is being looked at by other players.
	-- @realm server
	-- @inventory inventory Inventory to check
	-- @treturn bool Whether or not `inventory` is in use
	function ix.storage.InUse(inventory)
		if (inventory.storageInfo) then
			for _, v in pairs(inventory:GetReceivers()) do
				if (IsValid(v) and v:IsPlayer() and v != inventory.storageInfo.entity) then
					return true
				end
			end
		end

		return false
	end

	--- Returns whether or not an inventory is in use by a specific player.
	-- @realm server
	-- @inventory inventory Inventory to check
	-- @player client Player to check
	-- @treturn bool Whether or not the player is using the given `inventory`
	function ix.storage.InUseBy(inventory, client)
		if (inventory.storageInfo) then
			for _, v in pairs(inventory:GetReceivers()) do
				if (IsValid(v) and v:IsPlayer() and v == client) then
					return true
				end
			end
		end

		return false
	end

	--- Creates a storage context on the given inventory.
	-- @realm server
	-- @internal
	-- @inventory inventory Inventory to create a storage context for
	-- @tab info Information to store on the context
	function ix.storage.CreateContext(inventory, info)
		info = info or {}

		info.id = inventory:GetID()
		info.name = info.name or "Storage"
		info.entity = assert(IsValid(info.entity), "expected valid entity in info table") and info.entity
		info.bMultipleUsers = info.bMultipleUsers == nil and false or info.bMultipleUsers
		info.searchTime = tonumber(info.searchTime) or 0
		info.searchText = info.searchText or "@storageSearching"
		info.data = info.data or {}

		inventory.storageInfo = info

		-- remove context from any bags this inventory might have
		for _, v in pairs(inventory:GetItems()) do
			if (v.isBag and v.GetInventory and v:GetInventory()) then
				ix.storage.CreateContext(v:GetInventory(), table.Copy(info))
			end
		end
	end

	--- Removes a storage context from an inventory if it exists.
	-- @realm server
	-- @internal
	-- @inventory inventory Inventory to remove a storage context from
	function ix.storage.RemoveContext(inventory)
		inventory.storageInfo = nil

		-- remove context from any bags this inventory might have
		for _, v in pairs(inventory:GetItems()) do
			if (v.isBag and v.GetInventory and v:GetInventory()) then
				ix.storage.RemoveContext(v:GetInventory())
			end
		end
	end

	--- Synchronizes an inventory with a storage context to the given client.
	-- @realm server
	-- @internal
	-- @player client Player to sync storage for
	-- @inventory inventory Inventory to sync storage for
	function ix.storage.Sync(client, inventory)
		local info = inventory.storageInfo

		-- we'll retrieve the money value as we're syncing because it may have changed while
		-- we were waiting for the timer to finish
		if (info.entity.GetMoney) then
			info.data.money = info.entity:GetMoney()
		elseif (info.entity:IsPlayer() and info.entity:GetCharacter()) then
			info.data.money = info.entity:GetCharacter():GetMoney()
		end

		-- bags are automatically sync'd when the owning inventory is sync'd
		inventory:Sync(client)

		local token = 0

		if (client.ixStorageTokenByInv) then
			token = client.ixStorageTokenByInv[inventory:GetID()] or 0
		end

		net.Start("ixStorageOpen")
			net.WriteUInt(info.id, 32)
			net.WriteEntity(info.entity)
			net.WriteString(info.name)
			net.WriteTable(info.data)
			net.WriteUInt(token, 16)
		net.Send(client)
	end

	--- Adds a receiver to a given inventory with a storage context.
	-- @realm server
	-- @internal
	-- @player client Player to sync storage for
	-- @inventory inventory Inventory to sync storage for
	-- @bool bDontSync Whether or not to skip syncing the storage to the client. If this is `true`, the storage panel will not
	-- show up for the player
	function ix.storage.AddReceiver(client, inventory, bDontSync)
		local info = inventory.storageInfo

		if (info) then
			inventory:AddReceiver(client)
			client.ixOpenStorage = inventory

			-- Close messages name this token so a late close from the previous
			-- open cannot revoke a session the player just started.
			client.ixStorageToken = (client.ixStorageToken or 0) + 1

			if (client.ixStorageToken > 65535) then
				client.ixStorageToken = 1
			end

			client.ixStorageTokenByInv = client.ixStorageTokenByInv or {}
			client.ixStorageTokenByInv[inventory:GetID()] = client.ixStorageToken

			-- update receivers for any bags this inventory might have
			for _, v in pairs(inventory:GetItems()) do
				if (v.isBag and v.GetInventory and v:GetInventory()) then
					v:GetInventory():AddReceiver(client)
				end
			end

			if (isfunction(info.OnPlayerOpen)) then
				local ok, err = pcall(info.OnPlayerOpen, client)

				if (!ok) then
					ErrorNoHalt("[Helix] storage OnPlayerOpen failed: "..tostring(err).."\n")
				end
			end

			if (!bDontSync) then
				ix.storage.Sync(client, inventory)
			end

			return true
		end

		return false
	end

	--- Removes a storage receiver and removes the context if there are no more receivers.
	-- @realm server
	-- @internal
	-- @player client Player to remove from receivers
	-- @inventory inventory Inventory with storage context to remove receiver from
	-- @bool bDontRemove Whether or not to skip removing the storage context if there are no more receivers
	function ix.storage.RemoveReceiver(client, inventory, bDontRemove)
		if (!inventory or !IsValid(client)) then
			return false
		end

		local info = inventory.storageInfo
		local wasReceiver = inventory.receivers and inventory.receivers[client] == true

		-- Always drop the receiver, even when the storage context was already
		-- cleared. Leaving it in place makes the next Open recreate the context
		-- and immediately report "Someone else is using this!".
		if (inventory.receivers) then
			inventory:RemoveReceiver(client)
		end

		if (inventory.GetItems) then
			for _, v in pairs(inventory:GetItems()) do
				if (v.isBag and v.GetInventory and v:GetInventory()) then
					local bagInventory = v:GetInventory()

					if (bagInventory.receivers) then
						bagInventory:RemoveReceiver(client)
					end
				end
			end
		end

		if (info and wasReceiver and isfunction(info.OnPlayerClose)) then
			local ok, err = pcall(info.OnPlayerClose, client)

			if (!ok) then
				ErrorNoHalt("[Helix] storage OnPlayerClose failed: "..tostring(err).."\n")
			end
		end

		if (info and !bDontRemove and !ix.storage.InUse(inventory)) then
			ix.storage.RemoveContext(inventory)
		end

		if (client.ixOpenStorage == inventory) then
			client.ixOpenStorage = nil
			ix.storage.StopOpenPose(client)
		elseif (!client.ixOpenStorage) then
			ix.storage.StopOpenPose(client)
		end

		return true
	end

	--- Makes a player open an inventory that they can interact with. This can be called multiple times on the same inventory,
	-- if the info passed allows for multiple users.
	-- @realm server
	-- @player client Player to open the inventory for
	-- @inventory inventory Inventory to open
	-- @tab info `StorageInfoStructure` describing the storage properties
	function ix.storage.Open(client, inventory, info)
		assert(IsValid(client) and client:IsPlayer(), "expected valid player")
		assert(type(inventory) == "table" and inventory:IsInstanceOf(ix.meta.inventory), "expected valid inventory")

		-- Opening a second container (another drawer, bag, corpse, loot) used to
		-- leave the first inventory's receiver in place, because the client
		-- replaced the panel without a close and the server only tracked one pointer.
		local previous = client.ixOpenStorage

		if (previous and previous != inventory) then
			ix.storage.RemoveReceiver(client, previous)
		end

		-- create storage context if one isn't already created
		if (!inventory.storageInfo) then
			info = info or {}
			ix.storage.CreateContext(inventory, info)
		end

		local storageInfo = inventory.storageInfo
		local usedByOther = false

		for _, v in ipairs(inventory:GetReceivers()) do
			if (IsValid(v) and v:IsPlayer() and v != client and v != storageInfo.entity) then
				usedByOther = true
				break
			end
		end

		-- The same player must not lock themselves out. InUse() counts them.
		if (!storageInfo.bMultipleUsers and usedByOther) then
			client:NotifyLocalized("storageInUse")
			return
		end

		local already = ix.storage.InUseBy(inventory, client)

		if (!already) then
			ix.storage.AddReceiver(client, inventory, true)
		else
			client.ixOpenStorage = inventory
		end

		-- Pose begins on Use/Open (before the search delay finishes). Cancel and
		-- RemoveReceiver are what clear it if the delay fails or they close.
		ix.storage.StartOpenPose(client, inventory)

		-- A search still running for this same open should finish on its own.
		-- Starting another one replaces the stare timer. Syncing again is only
		-- for a session that already finished (or never had a search).
		if (already and (storageInfo.searchTime <= 0 or !client.ixStareOnCancel)) then
			ix.storage.Sync(client, inventory)
			return
		elseif (already) then
			return
		end

		if (storageInfo.searchTime > 0) then
			client:DoStaredAction(storageInfo.entity, function()
				if (IsValid(client) and IsValid(storageInfo.entity) and inventory.storageInfo and ix.storage.InUseBy(inventory, client)) then
					ix.storage.Sync(client, inventory)
				end
			end, storageInfo.searchTime, function()
				if (!IsValid(client)) then
					return
				end

				-- A newer stare (another container, a lock, untying) already took
				-- this player. Don't clear that action bar, and don't drop a
				-- container they've already moved on from unless it's still ours.
				if (client.ixStareReplacing) then
					if (client.ixOpenStorage == inventory) then
						ix.storage.RemoveReceiver(client, inventory)
					end

					return
				end

				if (client.ixOpenStorage == inventory) then
					ix.storage.RemoveReceiver(client, inventory)
					client:SetAction()
				end
			end)

			client:SetAction(storageInfo.searchText, storageInfo.searchTime)
		else
			ix.storage.Sync(client, inventory)
		end
	end

	--- Forcefully makes clients close this inventory if they have it open.
	-- @realm server
	-- @inventory inventory Inventory to close
	function ix.storage.Close(inventory)
		if (!inventory) then
			return
		end

		local info = inventory.storageInfo
		local receivers = inventory.GetReceivers and inventory:GetReceivers() or {}

		if (info and #receivers > 0) then
			net.Start("ixStorageExpired")
				net.WriteUInt(info.id or inventory:GetID(), 32)
			net.Send(receivers)
		end

		for _, ply in ipairs(receivers) do
			if (IsValid(ply) and ply:IsPlayer() and (!info or ply != info.entity)) then
				ix.storage.RemoveReceiver(ply, inventory, true)
			end
		end

		if (inventory.receivers) then
			for k, _ in pairs(inventory.receivers) do
				if (!IsValid(k) or !k:IsPlayer()) then
					inventory.receivers[k] = nil
				end
			end
		end

		ix.storage.RemoveContext(inventory)
	end

	local function StorageIsOpenBagOf(parent, inventory)
		if (!parent or parent == inventory or !parent.GetItems) then
			return false
		end

		for _, item in pairs(parent:GetItems()) do
			if (item.isBag and item.GetInventory and item:GetInventory() == inventory) then
				return true
			end
		end

		return false
	end

	-- Backup for a close that never arrived. A player who is not actually
	-- looking at this inventory (and isn't inside one of its bags) is released
	-- after a short grace so a hitch cannot leave the container locked.
	timer.Create("ixStorageClaimWatch", 1, 0, function()
		if (!ix.item or !ix.item.inventories) then
			return
		end

		local now = CurTime()

		for _, inv in pairs(ix.item.inventories) do
			if (!istable(inv) or !inv.storageInfo or !inv.GetReceivers or !inv.GetID) then
				continue
			end

			local entity = inv.storageInfo.entity
			local invID = inv:GetID()

			for _, ply in ipairs(inv:GetReceivers()) do
				if (!IsValid(ply) or !ply:IsPlayer() or ply == entity) then
					continue
				end

				local open = ply.ixOpenStorage

				if (open == inv or StorageIsOpenBagOf(open, inv)) then
					if (ply.ixStorageClaimGrace) then
						ply.ixStorageClaimGrace[invID] = nil
					end

					continue
				end

				-- Bag inventories inherit the container's OnPlayerClose. Releasing
				-- one while another storage session is open would run that close
				-- (lid, sound) against the container the player is still using.
				if (open and inv.vars and inv.vars.isBag) then
					if (ply.ixStorageClaimGrace) then
						ply.ixStorageClaimGrace[invID] = nil
					end

					continue
				end

				ply.ixStorageClaimGrace = ply.ixStorageClaimGrace or {}

				local since = ply.ixStorageClaimGrace[invID]

				if (!since) then
					ply.ixStorageClaimGrace[invID] = now
				elseif (now - since >= 1.5) then
					ply.ixStorageClaimGrace[invID] = nil
					ix.storage.RemoveReceiver(ply, inv)
				end
			end
		end
	end)

	hook.Add("PlayerDisconnected", "ixStorageReleaseOnDisconnect", function(client)
		if (!ix.item or !ix.item.inventories) then
			return
		end

		local open = client.ixOpenStorage

		if (open) then
			ix.storage.RemoveReceiver(client, open)
		end

		for _, inv in pairs(ix.item.inventories) do
			if (istable(inv) and inv.storageInfo and inv.receivers and inv.receivers[client]) then
				ix.storage.RemoveReceiver(client, inv)
			end
		end

		client.ixStorageClaimGrace = nil
	end)

	net.Receive("ixStorageClose", function(length, client)
		if (!IsValid(client)) then
			return
		end

		local id = 0
		local token = 0

		if (length >= 48) then
			id = net.ReadUInt(32)
			token = net.ReadUInt(16)
		elseif (length >= 32) then
			id = net.ReadUInt(32)
		end

		local inventory

		if (id > 0 and ix.item.inventories) then
			inventory = ix.item.inventories[id]
		end

		if (!inventory) then
			inventory = client.ixOpenStorage
		end

		if (!inventory) then
			return
		end

		local currentToken = client.ixStorageTokenByInv and client.ixStorageTokenByInv[inventory:GetID()]

		-- A repeated close from the panel that just shut is fine. A close from
		-- the previous open must not cancel the session they just started.
		if (token != 0 and currentToken and currentToken != token) then
			return
		end

		ix.storage.RemoveReceiver(client, inventory)
	end)

	net.Receive("ixStorageMoneyTake", function(length, client)
		if (CurTime() < (client.ixStorageMoneyTimer or 0)) then
			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local storageID = net.ReadUInt(32)
		local amount = net.ReadUInt(32)

		local inventory = client.ixOpenStorage

		if (!inventory or !inventory.storageInfo or storageID != inventory:GetID()) then
			return
		end

		local entity = inventory.storageInfo.entity

		if (!IsValid(entity) or
			(!entity:IsPlayer() and (!isfunction(entity.GetMoney) or !isfunction(entity.SetMoney))) or
			(entity:IsPlayer() and !entity:GetCharacter())) then
			return
		end

		entity = entity:IsPlayer() and entity:GetCharacter() or entity
		amount = math.Clamp(math.Round(tonumber(amount) or 0), 0, entity:GetMoney())

		if (amount == 0) then
			return
		end

		character:SetMoney(character:GetMoney() + amount)

		local total = entity:GetMoney() - amount
		entity:SetMoney(total)

		net.Start("ixStorageMoneyUpdate")
			net.WriteUInt(storageID, 32)
			net.WriteUInt(total, 32)
		net.Send(inventory:GetReceivers())

		ix.log.Add(client, "storageMoneyTake", entity, amount, total)

		client.ixStorageMoneyTimer = CurTime() + 0.5
	end)

	net.Receive("ixStorageMoneyGive", function(length, client)
		if (CurTime() < (client.ixStorageMoneyTimer or 0)) then
			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local storageID = net.ReadUInt(32)
		local amount = net.ReadUInt(32)

		local inventory = client.ixOpenStorage

		if (!inventory or !inventory.storageInfo or storageID != inventory:GetID()) then
			return
		end

		local entity = inventory.storageInfo.entity

		if (!IsValid(entity) or
			(!entity:IsPlayer() and (!isfunction(entity.GetMoney) or !isfunction(entity.SetMoney))) or
			(entity:IsPlayer() and !entity:GetCharacter())) then
			return
		end

		entity = entity:IsPlayer() and entity:GetCharacter() or entity
		amount = math.Clamp(math.Round(tonumber(amount) or 0), 0, character:GetMoney())

		if (amount == 0) then
			return
		end

		character:SetMoney(character:GetMoney() - amount)

		local total = entity:GetMoney() + amount
		entity:SetMoney(total)

		net.Start("ixStorageMoneyUpdate")
			net.WriteUInt(storageID, 32)
			net.WriteUInt(total, 32)
		net.Send(inventory:GetReceivers())

		ix.log.Add(client, "storageMoneyGive", entity, amount, total)

		client.ixStorageMoneyTimer = CurTime() + 0.5
	end)
else
	function ix.storage.NotifyClosed(storageID, token)
		storageID = tonumber(storageID) or 0
		token = tonumber(token) or 0

		if (storageID <= 0) then
			return
		end

		local function send()
			local panel = ix.gui.openedStorage

			if (IsValid(panel) and tonumber(panel:GetStorageID()) == storageID) then
				local openToken = tonumber(panel:GetStorageToken()) or 0

				if (panel._ixStorageClaimReleased and (token == 0 or openToken == 0 or openToken == token)) then
					-- This is the panel that is closing. Still tell the server.
				elseif (token == 0 or openToken == 0 or openToken == token) then
					return
				end
			end

			net.Start("ixStorageClose")
				net.WriteUInt(storageID, 32)
				net.WriteUInt(token, 16)
			net.SendToServer()
		end

		send()
		-- One close is enough when it names the inventory. The repeats cover a
		-- hitch that ate the first message, and they carry the session token so
		-- they cannot cancel a container the player has already reopened.
		timer.Simple(0.35, send)
		timer.Simple(0.75, send)
	end

	net.Receive("ixStorageOpen", function()
		local id = net.ReadUInt(32)
		local entity = net.ReadEntity()
		local name = net.ReadString()
		local data = net.ReadTable()
		local token = net.ReadUInt(16)

		local menu = ix.gui.menu

		-- The menu panel can still be valid while it is hidden or fading out.
		-- Refusing the open in that case never showed the container, and the
		-- old close message did not say which inventory to release.
		if (IsValid(menu) and menu:IsVisible() and !menu.bClosing) then
			ix.storage.NotifyClosed(id, token)
			return
		end

		local inventory = ix.item.inventories[id]

		if (IsValid(entity) and inventory and inventory.slots) then
			local localInventory = LocalPlayer():GetCharacter() and LocalPlayer():GetCharacter():GetInventory()
			local panel = vgui.Create("ixStorageView")

			if (localInventory) then
				panel:SetLocalInventory(localInventory)
			end

			panel:SetStorageID(id)
			panel:SetStorageToken(token)
			panel:SetStorageTitle(name)
			panel:SetStorageInventory(inventory)

			if (data.money) then
				if (localInventory) then
					panel:SetLocalMoney(LocalPlayer():GetCharacter():GetMoney())
				end

				panel:SetStorageMoney(data.money)
			end
		else
			ix.storage.NotifyClosed(id, token)
		end
	end)

	net.Receive("ixStorageExpired", function()
		if (IsValid(ix.gui.openedStorage)) then
			ix.gui.openedStorage:Remove()
		end

		local id = net.ReadUInt(32)

		if (id != 0) then
			ix.item.inventories[id] = nil
		end
	end)

	net.Receive("ixStorageMoneyUpdate", function()
		local storageID = net.ReadUInt(32)
		local amount = net.ReadUInt(32)

		local panel = ix.gui.openedStorage

		if (!IsValid(panel) or panel:GetStorageID() != storageID) then
			return
		end

		panel:SetStorageMoney(amount)
		panel:SetLocalMoney(LocalPlayer():GetCharacter():GetMoney())
	end)
end

-- Keep Roofidle1 looping for the whole open session. Some models stop at cycle 1
-- even while forcedSequence is held; wrap the cycle on both realms.
hook.Add("UpdateAnimation", "ixStorageOpenPoseLoop", function(client)
	if (!IsValid(client) or !client:GetNetVar("ixStorageOpenPose")) then
		return
	end

	local forced = client:GetNetVar("forcedSequence")

	if (!forced) then
		return
	end

	if (client:GetSequence() != forced) then
		client:SetCycle(0)
		return
	end

	if (client:GetCycle() >= 0.98) then
		client:SetCycle(0)
	end
end)
