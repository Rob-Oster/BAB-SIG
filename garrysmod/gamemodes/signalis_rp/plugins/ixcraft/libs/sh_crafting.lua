
local PLUGIN = PLUGIN

PLUGIN.craft = PLUGIN.craft or {}
PLUGIN.craft.recipes = PLUGIN.craft.recipes or {}
PLUGIN.craft.stations = PLUGIN.craft.stations or {}

function PLUGIN.craft.LoadFromDir(directory, pathType)
	for _, v in ipairs(file.Find(directory.."/sh_*.lua", "LUA")) do
		local niceName = v:sub(4, -5)

		if (pathType == "recipe") then
			RECIPE = setmetatable({
				uniqueID = niceName
			}, PLUGIN.meta.recipe)
				ix.util.Include(directory.."/"..v, "shared")

				if (ix.haven and ix.haven.rpg and ix.haven.rpg.ApplyLegacyCraftRecipeMigration) then
					ix.haven.rpg.ApplyLegacyCraftRecipeMigration(RECIPE)
				end

				PLUGIN.craft.recipes[niceName] = RECIPE
			RECIPE = nil
		elseif (pathType == "station") then
			STATION = setmetatable({
				uniqueID = niceName
			}, PLUGIN.meta.station)
				ix.util.Include(directory.."/"..v, "shared")

				if (!scripted_ents.Get("ix_station_"..niceName)) then
					local STATION_ENT = table.Copy(scripted_ents.Get("ix_station"))
					STATION_ENT.PrintName = STATION.name
					STATION_ENT.uniqueID = niceName
					STATION_ENT.Spawnable = true
					STATION_ENT.AdminOnly = true
					scripted_ents.Register(STATION_ENT, "ix_station_"..niceName)
				end

				PLUGIN.craft.stations[niceName] = STATION
			STATION = nil
		end
	end
end

function PLUGIN.craft.GetCategories(client)
	local categories = {}

	for k, v in pairs(PLUGIN.craft.recipes) do
		if (v.isBuild) then
			continue
		end

		local category = v.category or "Crafting"

		if (v:OnCanSee(client)) then
			if (!categories[category]) then
				categories[category] = {}
			end

			table.insert(categories[category], k)
		end
	end

	return categories
end

function PLUGIN.craft.FindByName(recipe)
	recipe = recipe:lower()
	local uniqueID

	for k, v in pairs(PLUGIN.craft.recipes) do
		if (recipe:find(v.name:lower())) then
			uniqueID = k

			break
		end
	end

	return uniqueID
end

--- Returns true if the client is near any station entity with the given station type (STATION.provides).
--- @param client Player
--- @param stationType string e.g. "heat_source"
--- @param rangeSqr number optional, default 100*100 (squared distance)
--- @return boolean
function PLUGIN.craft.IsNearStationType(client, stationType, rangeSqr)
	rangeSqr = rangeSqr or (100 * 100)
	for id, station in pairs(PLUGIN.craft.stations) do
		local provides = station.provides
		local providesType = istable(provides) and table.HasValue(provides, stationType) or (provides == stationType)
		if (providesType) then
			for _, ent in pairs(ents.FindByClass("ix_station_" .. id)) do
				if (IsValid(ent) and client:GetPos():DistToSqr(ent:GetPos()) <= rangeSqr) then
					return true
				end
			end
		end
	end
	return false
end

--- Like IsNearStationType, but checks an arbitrary world position (e.g. a build site).
function PLUGIN.craft.IsNearStationTypePos(pos, stationType, rangeSqr)
	if (!isvector(pos) or !isstring(stationType) or stationType == "") then
		return false
	end

	rangeSqr = rangeSqr or (100 * 100)

	for id, station in pairs(PLUGIN.craft.stations) do
		local provides = station.provides
		local providesType = istable(provides) and table.HasValue(provides, stationType) or (provides == stationType)

		if (providesType) then
			for _, ent in pairs(ents.FindByClass("ix_station_" .. id)) do
				if (IsValid(ent) and pos:DistToSqr(ent:GetPos()) <= rangeSqr) then
					return true
				end
			end
		end
	end

	return false
end

--- Returns true if the client is near a specific station entity (by station uniqueID).
--- @param client Player
--- @param stationID string e.g. "workbench"
--- @param rangeSqr number optional, default 100*100
--- @return boolean
function PLUGIN.craft.IsNearStation(client, stationID, rangeSqr)
	rangeSqr = rangeSqr or (100 * 100)
	for _, ent in pairs(ents.FindByClass("ix_station_" .. stationID)) do
		if (IsValid(ent) and client:GetPos():DistToSqr(ent:GetPos()) <= rangeSqr) then
			return true
		end
	end
	return false
end

if (SERVER) then
	util.AddNetworkString("ixCraftRecipe")
	util.AddNetworkString("ixCraftRefresh")

	function PLUGIN.craft.CraftRecipe(client, uniqueID)
		local recipeTable = PLUGIN.craft.recipes[uniqueID]

		if (!recipeTable) then
			return false
		end

		-- Build recipes enter placement mode instead of inventory crafting.
		if (recipeTable.isBuild) then
			if (ix.buildmode and ix.buildmode.StartBuildMode) then
				return ix.buildmode.StartBuildMode(client, recipeTable)
			end

			client:Notify("Building system is not available.")

			return false
		end

		if (recipeTable.UsesFluidProtocol and recipeTable:UsesFluidProtocol()) then
			local hasSession = PLUGIN.craft.IsFluidProtocolActive and PLUGIN.craft.IsFluidProtocolActive(client, recipeTable)

			if (!hasSession) then
				client:Notify("This recipe needs fluid routing. Click it in the crafting menu to choose source/fill containers.")
				return false
			end
		end

		local craftTime = tonumber(recipeTable.craftingTime) or 0
		local character = client:GetCharacter()

		if (character and ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftTimeMult) then
			craftTime = craftTime * ix.haven.rpg.GetCraftTimeMult(character)
		end

		if (craftTime > 0 and PLUGIN.craft.BeginTimedCraft) then
			return PLUGIN.craft.BeginTimedCraft(client, recipeTable, craftTime)
		end

		local bCanCraft, failString, c, d, e, f = recipeTable:OnCanCraft(client)

		if (!bCanCraft) then
			if (failString) then
				if (failString:sub(1, 1) == "@") then
					failString = L(failString:sub(2), client, c, d, e, f)
				end

				client:Notify(failString)
			end

			return false
		end

		local success, craftString, g, h, i, j = recipeTable:OnCraft(client)

		if (!success and recipeTable.UsesFluidProtocol and recipeTable:UsesFluidProtocol() and PLUGIN.craft.ClearFluidProtocolSession) then
			PLUGIN.craft.ClearFluidProtocolSession(client)
		end

		if (craftString) then
			if (craftString:sub(1, 1) == "@") then
				craftString = L(craftString:sub(2), client, g, h, i, j)
			end

			client:Notify(craftString)
		end

		if (PLUGIN.craft.SendCraftRefresh) then
			PLUGIN.craft.SendCraftRefresh(client)
		end

		return success
	end

	net.Receive("ixCraftRecipe", function(length, client)
		PLUGIN.craft.CraftRecipe(client, net.ReadString())
	end)
end

function PLUGIN.craft.GetItemRequirementCount(inventory, uniqueID)
	if (!inventory or !uniqueID) then
		return 0
	end

	if (ix.itemforge and ix.itemforge.GetInventoryStackSum) then
		return ix.itemforge.GetInventoryStackSum(inventory, uniqueID)
	end

	return inventory:GetItemCount(uniqueID)
end

function PLUGIN.craft.IsRequirementItemEmpty(item)
	if (ix.thermo and ix.thermo.IsContainerEmpty) then
		return ix.thermo.IsContainerEmpty(item)
	end

	return true
end

function PLUGIN.craft.GetEmptyItemRequirementCount(inventory, uniqueID)
	if (!inventory or !uniqueID) then
		return 0
	end

	local count = 0

	for _, item in pairs(inventory:GetItems()) do
		if (item.uniqueID == uniqueID and PLUGIN.craft.IsRequirementItemEmpty(item)) then
			if (ix.itemforge and ix.itemforge.GetItemStackCount) then
				count = count + math.max(ix.itemforge.GetItemStackCount(item), 1)
			else
				count = count + 1
			end
		end
	end

	return count
end

if (SERVER) then
	function PLUGIN.craft.RemoveItemUnitsFromInventory(inventory, uniqueID, need, client)
		if (!inventory or !uniqueID) then
			return false
		end

		need = tonumber(need) or 0

		if (need <= 0) then
			return true
		end

		local def = ix.item.list[uniqueID]

		local removed = 0

		-- Fixed greed across multiple slots: each pass takes from one stack (smallest first so 4x1 + 35x1 consumes 4 then 1 from 35).
		while (removed < need) do
			local cand = nil
			local candN = math.huge
			local candKey = "stack"

			for _, it in pairs(inventory:GetItems()) do
				if (it.uniqueID == uniqueID) then
					local n, stackKey = 1, "stack"

					if (ix.itemforge and ix.itemforge.GetItemStackCountAndKey) then
						n, stackKey = ix.itemforge.GetItemStackCountAndKey(it)
					elseif (ix.itemforge and ix.itemforge.GetItemStackCount) then
						n = ix.itemforge.GetItemStackCount(it)
						stackKey = (ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(def))
							or (ix.itemforge.STACK_DATA_KEY)
							or "stack"
					end

					if (n > 0 and n < candN) then
						candN = n
						cand = it
						candKey = stackKey
					end
				end
			end

			if (!cand) then
				return false
			end

			local n, stackKey = candN, candKey

			local stackDeduce = (def and ix.itemforge.ItemDefIsStackable and ix.itemforge.ItemDefIsStackable(def)) or n > 1

			if (stackDeduce and cand.SetData) then
				local needLeft = need - removed
				local take = math.min(n, needLeft)

				if (take <= 0) then
					return false
				end

				local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(cand)

				if (take >= n) then
					cand:Remove()
				else
					cand:SetData(stackKey, n - take, recv)
				end

				removed = removed + take
			else
				cand:Remove()
				removed = removed + 1
			end
		end

		return true
	end

	function PLUGIN.craft.RemoveEmptyItemUnitsFromInventory(inventory, uniqueID, need, client)
		if (!inventory or !uniqueID) then
			return false
		end

		need = tonumber(need) or 0

		if (need <= 0) then
			return true
		end

		local removed = 0

		while (removed < need) do
			local cand = nil

			for _, it in pairs(inventory:GetItems()) do
				if (it.uniqueID == uniqueID and PLUGIN.craft.IsRequirementItemEmpty(it)) then
					cand = it
					break
				end
			end

			if (!cand) then
				return false
			end

			cand:Remove()
			removed = removed + 1
		end

		return true
	end

	function PLUGIN.craft.RemoveUnitsFromAnyUniqueIDs(inventory, uniqueIDs, need, client)
		if (!inventory or !istable(uniqueIDs)) then
			return false
		end

		need = tonumber(need) or 0

		if (need <= 0) then
			return true
		end

		local rem = 0

		while (rem < need) do
			local picked = nil
			local bestCount = 0

			for _, uid in ipairs(uniqueIDs) do
				local c = PLUGIN.craft.GetItemRequirementCount(inventory, uid)

				if (c > bestCount) then
					bestCount = c
					picked = uid
				end
			end

			if (!picked or bestCount <= 0) then
				return false
			end

			local thisTake = math.min(need - rem, bestCount)

			if (!PLUGIN.craft.RemoveItemUnitsFromInventory(inventory, picked, thisTake, client)) then
				return false
			end

			rem = rem + thisTake
		end

		return true
	end
end

do
	local COMMAND = {}
	COMMAND.arguments = ix.type.string
	COMMAND.description = "@cmdCraftRecipe"

	function COMMAND:OnRun(client, recipe)
		PLUGIN.craft.CraftRecipe(client, PLUGIN.craft.FindByName(recipe))
	end

	ix.command.Add("CraftRecipe", COMMAND)
end

hook.Add("DoPluginIncludes", "ixCrafting", function(path, pluginTable)
	if (!PLUGIN.paths) then
		PLUGIN.paths = {}
	end

	table.insert(PLUGIN.paths, path)
end)
