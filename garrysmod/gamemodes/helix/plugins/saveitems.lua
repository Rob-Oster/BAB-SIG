PLUGIN.name = "Save Items"
PLUGIN.author = "Chessnut"
PLUGIN.description = "Saves items that were dropped."

--[[
	function PLUGIN:OnSavedItemLoaded(items)
		for k, v in ipairs(items) do
			-- do something
		end
	end

	function PLUGIN:ShouldDeleteSavedItems()
		return true
	end
]]--

-- as title says.

local function SpawnSavedItems(info, result)
	local loadedItems = {}
	local bagInventories = {}
	local skipped = 0
	local failed = 0

	for _, v in ipairs(result) do
		local itemID = tonumber(v.item_id)
		local data = util.JSONToTable(v.data or "[]")
		local uniqueID = v.unique_id
		local itemTable = ix.item.list[uniqueID]
		local itemInfo = itemID and info[itemID] or nil

		if (!itemTable or !itemID or !itemInfo) then
			skipped = skipped + 1
			continue
		end

		-- Already in the world (e.g. retry / double LoadData) — do not duplicate.
		local existing
		for _, ent in ipairs(ents.FindByClass("ix_item")) do
			if (ent.ixItemID == itemID) then
				existing = ent
				break
			end
		end

		if (IsValid(existing)) then
			skipped = skipped + 1
			continue
		end

		local ok, err = pcall(function()
			local item = ix.item.New(uniqueID, itemID)
			item.data = data or {}

			local position, angles, bMovable = itemInfo[1], itemInfo[2], true

			if (isbool(itemInfo[3])) then
				bMovable = itemInfo[3]
			end

			local itemEntity = item:Spawn(position, angles)

			if (!IsValid(itemEntity)) then
				error("Spawn returned invalid entity")
			end

			itemEntity.ixItemID = itemID

			local physicsObject = itemEntity:GetPhysicsObject()

			if (IsValid(physicsObject)) then
				physicsObject:EnableMotion(bMovable)
			end

			item.invID = 0
			loadedItems[#loadedItems + 1] = item

			if (item.isBag and ix.item.inventoryTypes[uniqueID]) then
				local bagID = item:GetData("id")

				if (bagID) then
					local invType = ix.item.inventoryTypes[uniqueID]
					bagInventories[bagID] = {invType.w, invType.h}
				end
			end
		end)

		if (!ok) then
			failed = failed + 1
			ErrorNoHalt("[saveitems] Failed to spawn item_id " .. tostring(itemID)
				.. " (" .. tostring(uniqueID) .. "): " .. tostring(err) .. "\n")
		end
	end

	if (!table.IsEmpty(bagInventories)) then
		ix.inventory.Restore(bagInventories)
	end

	hook.Run("OnSavedItemLoaded", loadedItems)

	print(string.format("[saveitems] Restored %d world items (skipped %d, failed %d, db rows %d)",
		#loadedItems, skipped, failed, #result))
end

function PLUGIN:LoadData()
	-- Always re-read from disk so a prior empty SaveData cache cannot block restore.
	local items = ix.data.Get("saveitems", nil, false, false, true)

	if (!istable(items) or #items < 1) then
		return
	end

	local idRange = {}
	local info = {}

	for _, v in ipairs(items) do
		local itemID = tonumber(v[1])

		if (itemID) then
			idRange[#idRange + 1] = itemID
			info[itemID] = {v[2], v[3], v[4]}
		end
	end

	if (#idRange < 1) then
		return
	end

	if (hook.Run("ShouldDeleteSavedItems") == true) then
		local query = mysql:Delete("ix_items")
			query:WhereIn("item_id", idRange)
		query:Execute()

		print("Server Deleted Server Items (does not includes Logical Items)")
		return
	end

	local function runQuery()
		local query = mysql:Select("ix_items")
			query:Select("item_id")
			query:Select("unique_id")
			query:Select("data")
			query:WhereIn("item_id", idRange)
			query:Callback(function(result)
				if (istable(result)) then
					SpawnSavedItems(info, result)
				else
					ErrorNoHalt("[saveitems] MySQL returned no rows for " .. #idRange .. " saved item IDs\n")
				end
			end)
		query:Execute()
	end

	-- Boot can invoke LoadData before mysqloo is actually accepting queries.
	if (mysql.IsConnected and mysql:IsConnected()) then
		runQuery()
	else
		local tries = 0

		timer.Create("ixSaveItemsWaitMySQL", 0.25, 40, function()
			tries = tries + 1

			if (mysql.IsConnected and mysql:IsConnected()) then
				timer.Remove("ixSaveItemsWaitMySQL")
				runQuery()
			elseif (tries >= 40) then
				timer.Remove("ixSaveItemsWaitMySQL")
				ErrorNoHalt("[saveitems] MySQL not connected after wait — world items not restored\n")
			end
		end)
	end
end

-- Safety net: if boot LoadData raced and spawned nothing, retry once shortly after.
function PLUGIN:PostLoadData()
	timer.Simple(2, function()
		if (!IsValid(game.GetWorld())) then
			return
		end

		local worldCount = #ents.FindByClass("ix_item")

		if (worldCount > 0) then
			return
		end

		local items = ix.data.Get("saveitems", nil, false, false, true)

		if (istable(items) and #items > 0) then
			print("[saveitems] Boot left 0 ix_item ents but saveitems has "
				.. #items .. " entries — retrying LoadData")
			self:LoadData()
		end
	end)
end

function PLUGIN:SaveData()
	local items = {}

	for _, v in ipairs(ents.FindByClass("ix_item")) do
		if (v.ixItemID and !v.bTemporary) then
			local physicsObject = v:GetPhysicsObject()
			local bMovable = nil

			if (IsValid(physicsObject)) then
				bMovable = physicsObject:IsMoveable()
			end

			items[#items + 1] = {
				v.ixItemID, v:GetPos(), v:GetAngles(), bMovable
			}
		end
	end

	self:SetData(items)
end
