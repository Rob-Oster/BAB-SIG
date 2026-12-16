PLUGIN.name = "Haven's Area Edit"
PLUGIN.author = "Haven"
PLUGIN.description = "Modernized area editing for Helix (multi-volume areas, presets, snap)."

ix.areaEditEx = ix.areaEditEx or {}

local SNAP_VERTEX_DIST = 20 -- was 96; ~80% less so edges remain selectable
local SNAP_EDGE_DIST = 72
local ROOM_TRACE_DIST = 8192
local ROOM_INSET = 2
local PRESET_DATA_KEY = "signalisAreaPresets"

---------------------------------------------------------------------------
-- Shared helpers
---------------------------------------------------------------------------

local function SortVector(first, second)
	return Vector(math.min(first.x, second.x), math.min(first.y, second.y), math.min(first.z, second.z)),
		Vector(math.max(first.x, second.x), math.max(first.y, second.y), math.max(first.z, second.z))
end

--[[
	Helix saves areas with util.TableToJSON / util.JSONToTable (see GMod wiki
	"File Based Storage"). Modern GMod round-trips Vector userdata correctly
	(isvector is true after load). Older/odd payloads may be {x,y,z} tables.

	CRITICAL: never invent Vector(0,0,0) or delete volume entries on failure —
	a bad coerce + SaveData would permanently move/wipe map areas.
]]
local function ToVector(value)
	if (isvector(value)) then
		return value
	end

	if (istable(value)) then
		local x = tonumber(value.x != nil and value.x or value[1])
		local y = tonumber(value.y != nil and value.y or value[2])
		local z = tonumber(value.z != nil and value.z or value[3])

		if (x != nil and y != nil and z != nil) then
			return Vector(x, y, z)
		end
	end

	-- Unrecognized: do NOT substitute origin.
	return nil
end

local MAX_EXTRA_VOLUMES = 255

--- Non-destructive coerce of vector fields. Never removes areas or volume entries.
local function NormalizeArea(area)
	if (!istable(area)) then
		return area
	end

	local startPos = ToVector(area.startPosition)
	local endPos = ToVector(area.endPosition)

	-- Only rewrite primary bounds when BOTH corners convert cleanly.
	if (startPos and endPos) then
		area.startPosition, area.endPosition = SortVector(startPos, endPos)
	end

	if (!istable(area.volumes)) then
		-- Leave non-table volumes alone (do not nil them out).
		return area
	end

	for i, vol in ipairs(area.volumes) do
		if (!istable(vol)) then
			continue
		end

		local volStart = ToVector(vol.startPosition)
		local volEnd = ToVector(vol.endPosition)

		if (volStart and volEnd) then
			vol.startPosition, vol.endPosition = SortVector(volStart, volEnd)
			area.volumes[i] = vol
		end
		-- If a volume can't convert, leave the raw entry untouched.
	end

	return area
end

local function NormalizeAllAreas()
	if (!istable(ix.area.stored)) then
		return
	end

	for _, area in pairs(ix.area.stored) do
		NormalizeArea(area)
	end
end

--- Primary AABB plus any extra volumes (same logical area, multiple boxes).
local function GetAreaVolumes(area)
	local volumes = {}

	if (!istable(area)) then
		return volumes
	end

	-- Read-only coerce for queries; NormalizeArea only writes when conversion succeeds.
	NormalizeArea(area)

	local startPos = ToVector(area.startPosition) or (isvector(area.startPosition) and area.startPosition)
	local endPos = ToVector(area.endPosition) or (isvector(area.endPosition) and area.endPosition)

	-- Fall back to raw fields if they already behave like vectors (have .x/.y/.z).
	if (!startPos and istable(area.startPosition) and area.startPosition.x != nil) then
		startPos = area.startPosition
	end

	if (!endPos and istable(area.endPosition) and area.endPosition.x != nil) then
		endPos = area.endPosition
	end

	if (!startPos or !endPos) then
		return volumes
	end

	volumes[1] = {
		startPosition = startPos,
		endPosition = endPos,
	}

	if (istable(area.volumes)) then
		for _, vol in ipairs(area.volumes) do
			if (!istable(vol)) then
				continue
			end

			local volStart = ToVector(vol.startPosition)
			local volEnd = ToVector(vol.endPosition)

			if (!volStart or !volEnd) then
				-- Keep using raw table corners if present so we never "lose" a box at runtime.
				if (vol.startPosition and vol.endPosition) then
					volStart = vol.startPosition
					volEnd = vol.endPosition
				else
					continue
				end
			end

			volumes[#volumes + 1] = {
				startPosition = volStart,
				endPosition = volEnd,
			}
		end
	end

	return volumes
end

local function IsPositionInArea(pos, area)
	if (!pos or !area) then
		return false
	end

	for _, vol in ipairs(GetAreaVolumes(area)) do
		local minPos, maxPos = SortVector(vol.startPosition, vol.endPosition)

		if (pos:WithinAABox(minPos, maxPos)) then
			return true
		end
	end

	return false
end

--- World-unit volume of one AABB (for "smallest area is primary").
local function GetVolumeSize(vol)
	if (!vol or !vol.startPosition or !vol.endPosition) then
		return 0
	end

	local minPos, maxPos = SortVector(vol.startPosition, vol.endPosition)
	local size = maxPos - minPos

	return math.abs(size.x) * math.abs(size.y) * math.abs(size.z)
end

--- 1-based index into GetAreaVolumes. Prefers the smallest box containing pos; else nearest center.
local function FindVolumeIndexAtPos(area, pos)
	local volumes = GetAreaVolumes(area)

	if (#volumes == 0 or !pos) then
		return nil, 0
	end

	local bestInside, bestInsideSize
	local bestNear, bestNearDist

	for i, vol in ipairs(volumes) do
		local minPos, maxPos = SortVector(vol.startPosition, vol.endPosition)
		local center = LerpVector(0.5, minPos, maxPos)
		local size = GetVolumeSize(vol)
		local dist = pos:DistToSqr(center)

		if (pos:WithinAABox(minPos, maxPos)) then
			if (!bestInside or size < bestInsideSize) then
				bestInside = i
				bestInsideSize = size
			end
		elseif (!bestNear or dist < bestNearDist) then
			bestNear = i
			bestNearDist = dist
		end
	end

	return bestInside or bestNear, #volumes
end

local function GetAreaTotalSize(area)
	local total = 0

	for _, vol in ipairs(GetAreaVolumes(area)) do
		total = total + GetVolumeSize(vol)
	end

	return total
end

--- Sort overlapping area IDs so index 1 is the primary (smallest total size).
local function SortAreasBySize(areaIDs)
	table.sort(areaIDs, function(a, b)
		local areaA = ix.area.stored[a]
		local areaB = ix.area.stored[b]
		local sizeA = GetAreaTotalSize(areaA)
		local sizeB = GetAreaTotalSize(areaB)

		if (sizeA == sizeB) then
			return tostring(a) < tostring(b)
		end

		return sizeA < sizeB
	end)

	return areaIDs
end

local function AreasListEqual(a, b)
	if (#a != #b) then
		return false
	end

	for i = 1, #a do
		if (a[i] != b[i]) then
			return false
		end
	end

	return true
end

do
	local PLAYER = FindMetaTable("Player")

	-- All area IDs the player currently overlaps (smallest-first). Empty if none.
	function PLAYER:GetAreas()
		return self.ixAreas or {}
	end

	function PLAYER:IsInAreaID(areaID)
		if (!areaID or areaID == "") then
			return false
		end

		for _, id in ipairs(self:GetAreas()) do
			if (id == areaID) then
				return true
			end
		end

		return false
	end
end

--- Starts+fills SignalisAreaUpdate. Returns false without starting a message if bounds are unreadable.
local function StartAreaBoundsUpdate(name, area)
	NormalizeArea(area)

	local startPos = ToVector(area.startPosition)
	local endPos = ToVector(area.endPosition)

	if (!startPos or !endPos) then
		ErrorNoHalt("[HavenAreaEdit] Skipped bounds sync for '" .. tostring(name) .. "' (unreadable corners; left data untouched).\n")
		return false
	end

	net.Start("SignalisAreaUpdate")
		net.WriteString(name)
		net.WriteVector(startPos)
		net.WriteVector(endPos)

		local extras = istable(area.volumes) and area.volumes or {}
		local writable = {}

		for _, vol in ipairs(extras) do
			if (#writable >= MAX_EXTRA_VOLUMES) then
				break
			end

			if (!istable(vol)) then
				continue
			end

			local volStart = ToVector(vol.startPosition)
			local volEnd = ToVector(vol.endPosition)

			if (volStart and volEnd) then
				writable[#writable + 1] = { volStart, volEnd }
			end
		end

		net.WriteUInt(#writable, 8)

		for _, pair in ipairs(writable) do
			net.WriteVector(pair[1])
			net.WriteVector(pair[2])
		end

	return true
end

local function ReadAreaBoundsInto(area)
	local startPos = net.ReadVector()
	local endPos = net.ReadVector()
	local count = net.ReadUInt(8)
	local volumes = {}

	for i = 1, count do
		local minPos, maxPos = SortVector(net.ReadVector(), net.ReadVector())

		volumes[i] = {
			startPosition = minPos,
			endPosition = maxPos,
		}
	end

	if (!istable(area)) then
		return {
			startPosition = startPos,
			endPosition = endPos,
			volumes = (#volumes > 0) and volumes or nil,
		}
	end

	area.startPosition = startPos
	area.endPosition = endPos
	area.volumes = (#volumes > 0) and volumes or nil

	return NormalizeArea(area)
end

local function CopyColor(col)
	if (IsColor(col)) then
		return Color(col.r, col.g, col.b, col.a)
	end

	if (istable(col)) then
		return Color(col.r or 255, col.g or 255, col.b or 255, col.a or 255)
	end

	return Color(255, 255, 255)
end

local function SanitizeProperties(properties)
	local out = {}

	for k, v in pairs(properties or {}) do
		if (!isstring(k) or !ix.area.properties[k]) then
			continue
		end

		out[k] = ix.util.SanitizeType(ix.area.properties[k].type, v)
	end

	return out
end

local function CanEditAreas(client)
	return IsValid(client) and client:Alive() and CAMI.PlayerHasAccess(client, "Helix - AreaEdit", nil)
end

local function GetAreaPlugin()
	return ix.plugin.list["area"]
end

local function UpdateHelixHook(plugin, name, fn)
	if (!plugin or !isfunction(fn)) then
		return
	end

	plugin[name] = fn

	if (HOOKS_CACHE and HOOKS_CACHE[name]) then
		HOOKS_CACHE[name][plugin] = fn
	end
end

---------------------------------------------------------------------------
-- SERVER
---------------------------------------------------------------------------

if (SERVER) then
	util.AddNetworkString("SignalisAreaPresetSync")
	util.AddNetworkString("SignalisAreaPresetSave")
	util.AddNetworkString("SignalisAreaPresetDelete")
	util.AddNetworkString("SignalisAreaPresetLast")
	util.AddNetworkString("SignalisAreaExtend")
	util.AddNetworkString("SignalisAreaUpdate")
	util.AddNetworkString("SignalisAreaEditMeta")
	util.AddNetworkString("SignalisAreaMembership")
	util.AddNetworkString("SignalisAreaRemoveVolume")

	local function SyncAreaMembership(client, areaIDs, primary)
		net.Start("SignalisAreaMembership")
			net.WriteUInt(#areaIDs, 8)

			for i = 1, #areaIDs do
				net.WriteString(areaIDs[i])
			end

			net.WriteString(primary or "")
		net.Send(client)
	end

	local function LoadPresetStore()
		local data = ix.data.Get(PRESET_DATA_KEY, nil, true, true, true)

		if (!istable(data)) then
			data = {
				presets = {},
				lastUsed = {},
			}
		end

		data.presets = istable(data.presets) and data.presets or {}
		data.lastUsed = istable(data.lastUsed) and data.lastUsed or {}

		return data
	end

	local function SavePresetStore(data)
		ix.data.Set(PRESET_DATA_KEY, data, true, true)
	end

	local function SyncPresets(target)
		local data = LoadPresetStore()
		local steamID = IsValid(target) and target:SteamID64() or nil
		local lastName = (steamID and data.lastUsed[steamID]) or ""

		net.Start("SignalisAreaPresetSync")
			net.WriteTable(data.presets)
			net.WriteString(tostring(lastName or ""))
		if (IsValid(target)) then
			net.Send(target)
		else
			net.Broadcast()
		end
	end

	local function BroadcastAreaAdd(name, area)
		NormalizeArea(area)

		local startPos = ToVector(area.startPosition)
		local endPos = ToVector(area.endPosition)

		if (!startPos or !endPos) then
			ErrorNoHalt("[HavenAreaEdit] Refusing to broadcast area '" .. tostring(name) .. "' with unreadable corners.\n")
			return
		end

		net.Start("ixAreaAdd")
			net.WriteString(name)
			net.WriteString(area.type or "area")
			net.WriteVector(startPos)
			net.WriteVector(endPos)
			net.WriteTable(area.properties or {})
		net.Broadcast()

		-- Helix ixAreaAdd has no volumes field; follow up with our bounds sync.
		-- Clients may apply this even if it arrives before ixAreaAdd (pending buffer).
		if (StartAreaBoundsUpdate(name, area)) then
			net.Broadcast()
		end
	end

	local function SaveAreasNow()
		local areaPlugin = GetAreaPlugin()

		if (!areaPlugin or !areaPlugin.SaveData) then
			return
		end

		NormalizeAllAreas()
		areaPlugin:SaveData()
	end

	local function PatchAreaAPI()
		if (!ix.area or !isfunction(ix.area.Create) or !isfunction(ix.area.Remove)) then
			return false
		end

		-- Still our wrappers after a soft refresh.
		if (ix.areaEditEx._havenAreaCreate and ix.area.Create == ix.areaEditEx._havenAreaCreate) then
			return true
		end

		-- Capture current functions as stock (Helix original, or restored after helix refresh).
		ix.areaEditEx._stockAreaCreate = ix.area.Create
		ix.areaEditEx._stockAreaRemove = ix.area.Remove

		local oldCreate = ix.areaEditEx._stockAreaCreate
		local oldRemove = ix.areaEditEx._stockAreaRemove

		ix.areaEditEx._havenAreaCreate = function(name, type, startPosition, endPosition, bNoReplicate, properties)
			oldCreate(name, type, startPosition, endPosition, bNoReplicate, properties)

			local area = ix.area.stored[name]

			if (area) then
				NormalizeArea(area)
			end

			-- Stock Helix only flushed on map change; persist immediately so a crash
			-- after /areaedit create doesn't lose the new area.
			if (!bNoReplicate) then
				SaveAreasNow()
			end
		end

		ix.areaEditEx._havenAreaRemove = function(name, bNoReplicate)
			oldRemove(name, bNoReplicate)

			if (!bNoReplicate) then
				SaveAreasNow()
			end
		end

		ix.area.Create = ix.areaEditEx._havenAreaCreate
		ix.area.Remove = ix.areaEditEx._havenAreaRemove

		return true
	end

	local function PatchAreaPersistence()
		local areaPlugin = GetAreaPlugin()

		if (!areaPlugin) then
			return false
		end

		if (!areaPlugin._havenStockLoadData) then
			areaPlugin._havenStockLoadData = areaPlugin.LoadData
		end

		if (!areaPlugin._havenStockSaveData) then
			areaPlugin._havenStockSaveData = areaPlugin.SaveData
		end

		function areaPlugin:LoadData()
			areaPlugin._havenStockLoadData(self)
			NormalizeAllAreas()
		end

		function areaPlugin:SaveData()
			NormalizeAllAreas()
			areaPlugin._havenStockSaveData(self)
		end

		UpdateHelixHook(areaPlugin, "LoadData", areaPlugin.LoadData)
		UpdateHelixHook(areaPlugin, "SaveData", areaPlugin.SaveData)

		return true
	end

	local function PatchAreaThink()
		local areaPlugin = GetAreaPlugin()

		if (!areaPlugin) then
			return false
		end

		function areaPlugin:AreaThink()
			for _, client in player.Iterator() do
				local character = client:GetCharacter()

				if (!client:Alive() or !character) then
					continue
				end

				local overlapping = {}
				local position = client:GetPos() + client:OBBCenter()

				for id, info in pairs(ix.area.stored) do
					if (IsPositionInArea(position, info)) then
						overlapping[#overlapping + 1] = id
					end
				end

				SortAreasBySize(overlapping)

				local primary = overlapping[1]
				local oldPrimary = client.ixArea
				local oldList = client.ixAreas or {}
				local membershipChanged = !AreasListEqual(oldList, overlapping)

				client.ixAreas = overlapping

				if (primary) then
					if (oldPrimary != primary) then
						hook.Run("OnPlayerAreaChanged", client, oldPrimary or "", primary)
						client.ixArea = primary
					end

					client.ixInArea = true
				else
					client.ixInArea = false
				end

				if (membershipChanged or oldPrimary != primary) then
					SyncAreaMembership(client, overlapping, primary or "")
				end
			end
		end

		return true
	end

	hook.Add("InitializedPlugins", "HavenAreaEditServer", function()
		PatchAreaThink()
		PatchAreaPersistence()
		PatchAreaAPI()
		NormalizeAllAreas()
		timer.Simple(0, function()
			PatchAreaThink()
			PatchAreaPersistence()
			PatchAreaAPI()
			NormalizeAllAreas()
		end)
	end)

	hook.Add("PostLoadData", "HavenAreaNormalizeStored", function()
		NormalizeAllAreas()
	end)

	PatchAreaThink()
	PatchAreaPersistence()
	PatchAreaAPI()
	timer.Simple(0, function()
		PatchAreaThink()
		PatchAreaPersistence()
		PatchAreaAPI()
		NormalizeAllAreas()
	end)
	timer.Simple(1, function()
		PatchAreaThink()
		PatchAreaPersistence()
		PatchAreaAPI()
	end)

	function PLUGIN:PlayerLoadedCharacter(client)
		client.ixAreas = {}
	end

	function PLUGIN:PlayerSpawn(client)
		client.ixAreas = {}
	end

	function PLUGIN:PlayerInitialSpawn(client)
		local function push()
			timer.Simple(1.5, function()
				if (IsValid(client)) then
					SyncPresets(client)
				end
			end)
		end

		if (ix.joinGate and ix.joinGate.WhenReady) then
			ix.joinGate.WhenReady(client, push)
		else
			push()
		end
	end

	net.Receive("SignalisAreaPresetSave", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local name = string.Trim(net.ReadString() or "")
		local typeID = net.ReadString()
		local areaName = net.ReadString()
		local properties = SanitizeProperties(net.ReadTable())

		if (name == "") then
			client:Notify("Preset name cannot be empty.")
			return
		end

		if (!ix.area.types[typeID]) then
			client:NotifyLocalized("areaInvalidType")
			return
		end

		local data = LoadPresetStore()

		data.presets[name] = {
			type = typeID,
			areaName = areaName or "",
			properties = properties,
		}
		data.lastUsed[client:SteamID64()] = name

		SavePresetStore(data)
		SyncPresets()
		client:Notify("Saved area preset \"" .. name .. "\".")
	end)

	net.Receive("SignalisAreaPresetDelete", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local name = string.Trim(net.ReadString() or "")
		local data = LoadPresetStore()

		if (!data.presets[name]) then
			client:Notify("That preset does not exist.")
			return
		end

		data.presets[name] = nil

		for steamID, lastName in pairs(data.lastUsed) do
			if (lastName == name) then
				data.lastUsed[steamID] = nil
			end
		end

		SavePresetStore(data)
		SyncPresets()
		client:Notify("Deleted area preset \"" .. name .. "\".")
	end)

	net.Receive("SignalisAreaPresetLast", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local name = string.Trim(net.ReadString() or "")
		local data = LoadPresetStore()

		if (name != "" and !data.presets[name]) then
			return
		end

		if (name == "") then
			data.lastUsed[client:SteamID64()] = nil
		else
			data.lastUsed[client:SteamID64()] = name
		end

		SavePresetStore(data)
	end)

	net.Receive("SignalisAreaExtend", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local areaName = net.ReadString()
		local startPos = net.ReadVector()
		local endPos = net.ReadVector()
		local area = ix.area.stored[areaName]

		if (!area) then
			client:NotifyLocalized("areaDoesntExist")
			return
		end

		NormalizeArea(area)

		local minB, maxB = SortVector(startPos, endPos)
		local size = maxB - minB
		local volumeSize = math.abs(size.x) * math.abs(size.y) * math.abs(size.z)

		if (volumeSize <= 0) then
			client:Notify("That volume is empty. Place two different corners.")
			return
		end

		area.volumes = istable(area.volumes) and area.volumes or {}

		if (#area.volumes >= MAX_EXTRA_VOLUMES) then
			client:Notify("This area already has the maximum number of extra boxes.")
			return
		end

		area.volumes[#area.volumes + 1] = {
			startPosition = minB,
			endPosition = maxB,
		}

		if (StartAreaBoundsUpdate(areaName, area)) then
			net.Broadcast()
		end

		SaveAreasNow()

		client:Notify("Added volume to area \"" .. areaName .. "\" (" .. (1 + #area.volumes) .. " boxes).")
		ix.log.Add(client, "areaAdd", areaName .. " (volume +" .. #area.volumes .. ")")
	end)

	--- volumeIndex is 1-based across GetAreaVolumes order (1 = primary box).
	net.Receive("SignalisAreaRemoveVolume", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local areaName = net.ReadString()
		local volumeIndex = net.ReadUInt(8)
		local area = ix.area.stored[areaName]

		if (!area) then
			client:NotifyLocalized("areaDoesntExist")
			return
		end

		NormalizeArea(area)

		local volumes = GetAreaVolumes(area)

		if (#volumes < 2) then
			client:Notify("That area only has one box. Delete the whole area instead.")
			return
		end

		if (volumeIndex < 1 or volumeIndex > #volumes) then
			client:Notify("Invalid box to delete.")
			return
		end

		if (volumeIndex == 1) then
			-- Promote the first extra volume to primary; keep the rest.
			local promoted = area.volumes[1]

			if (!istable(promoted)) then
				client:Notify("Could not promote another box to primary.")
				return
			end

			area.startPosition = ToVector(promoted.startPosition) or promoted.startPosition
			area.endPosition = ToVector(promoted.endPosition) or promoted.endPosition

			local rest = {}

			for i = 2, #(area.volumes or {}) do
				rest[#rest + 1] = area.volumes[i]
			end

			area.volumes = (#rest > 0) and rest or nil
		else
			-- Extra box: volumes[volumeIndex - 1]
			local extraIndex = volumeIndex - 1

			if (!istable(area.volumes) or !area.volumes[extraIndex]) then
				client:Notify("That box no longer exists.")
				return
			end

			table.remove(area.volumes, extraIndex)

			if (#area.volumes == 0) then
				area.volumes = nil
			end
		end

		NormalizeArea(area)

		if (StartAreaBoundsUpdate(areaName, area)) then
			net.Broadcast()
		end

		SaveAreasNow()

		local remaining = #GetAreaVolumes(area)

		client:Notify("Removed one box from \"" .. areaName .. "\" (" .. remaining .. " remaining).")
		ix.log.Add(client, "areaRemove", areaName .. " (volume -1, " .. remaining .. " left)")
	end)

	net.Receive("SignalisAreaEditMeta", function(_, client)
		if (!CanEditAreas(client)) then
			return
		end

		local oldName = net.ReadString()
		local newName = string.Trim(net.ReadString() or "")
		local typeID = net.ReadString()
		local properties = SanitizeProperties(net.ReadTable())
		local area = ix.area.stored[oldName]

		if (!area) then
			client:NotifyLocalized("areaDoesntExist")
			return
		end

		if (newName == "") then
			client:Notify("Area name cannot be empty.")
			return
		end

		if (!ix.area.types[typeID]) then
			client:NotifyLocalized("areaInvalidType")
			return
		end

		if (newName != oldName and ix.area.stored[newName]) then
			client:NotifyLocalized("areaAlreadyExists")
			return
		end

		NormalizeArea(area)
		area.type = typeID
		area.properties = properties

		if (newName != oldName) then
			ix.area.stored[newName] = area
			ix.area.stored[oldName] = nil

			net.Start("ixAreaRemove")
				net.WriteString(oldName)
			net.Broadcast()

			BroadcastAreaAdd(newName, area)
		else
			BroadcastAreaAdd(oldName, area)
		end

		SaveAreasNow()

		client:Notify("Updated area \"" .. newName .. "\".")
		ix.log.Add(client, "areaAdd", newName .. " (edited)")
	end)
else
---------------------------------------------------------------------------
-- CLIENT
---------------------------------------------------------------------------

	ix.areaEditEx.presets = ix.areaEditEx.presets or {}
	ix.areaEditEx.lastPreset = ix.areaEditEx.lastPreset or ""
	ix.areaEditEx.pendingBounds = ix.areaEditEx.pendingBounds or {}

	local function GetDisplayLocation()
		local client = LocalPlayer()

		if (!IsValid(client) or !client.GetArea) then
			return "Unknown"
		end

		-- Helix GetArea keeps the last valid area when you leave; primary while inside.
		local areaID = client:GetArea()

		if (isstring(areaID) and areaID != "") then
			return areaID
		end

		return "Unknown"
	end

	local function UpdateLocationRow(panel)
		if (!IsValid(panel) or !IsValid(panel.location)) then
			return
		end

		panel.location:SetLabelText("Location")
		panel.location:SetText(GetDisplayLocation())
		panel.location:SizeToContents()

		if (IsValid(panel:GetParent()) and panel:GetParent().SizeToContents) then
			panel:GetParent():SizeToContents()
		elseif (panel.SizeToContents) then
			panel:SizeToContents()
		end
	end

	-- Beneath faction / class / money (CreateCharacterInfo runs after those rows exist).
	hook.Add("CreateCharacterInfo", "HavenAreaLocationRow", function(panel)
		if (!IsValid(panel) or IsValid(panel.location)) then
			return
		end

		panel.location = panel:Add("ixListRow")
		panel.location:SetList(panel.list)
		panel.location:Dock(TOP)
		ix.areaEditEx.characterInfoPanel = panel
	end)

	hook.Add("UpdateCharacterInfo", "HavenAreaLocationRow", function(panel, character)
		if (IsValid(panel)) then
			ix.areaEditEx.characterInfoPanel = panel
		end

		UpdateLocationRow(panel)
	end)

	hook.Add("OnAreaChanged", "HavenAreaLocationRow", function()
		UpdateLocationRow(ix.areaEditEx.characterInfoPanel)
	end)

	surface.CreateFont("HavenAreaLabel", {
		font = "Roboto",
		size = 20,
		weight = 700,
		antialias = true,
		extended = true,
	})

	surface.CreateFont("HavenAreaLabelSub", {
		font = "Roboto",
		size = 16,
		weight = 500,
		antialias = true,
		extended = true,
	})

	local function ApplyPendingBounds(name)
		local pending = ix.areaEditEx.pendingBounds[name]
		local area = ix.area.stored[name]

		if (!pending or !area) then
			return
		end

		area.startPosition = pending.startPosition
		area.endPosition = pending.endPosition
		area.volumes = pending.volumes
		NormalizeArea(area)
		ix.areaEditEx.pendingBounds[name] = nil
	end

	local function WrapHelixAreaNetReceivers()
		-- Helix ixAreaAdd replaces the whole client table and drops volumes.
		local receivers = net.Receivers

		if (!istable(receivers)) then
			return
		end

		local function wrapReceiver(name, flagKey, afterFn)
			local key = name
			local lower = string.lower(name)
			local existing = receivers[key] or receivers[lower]

			if (!isfunction(existing) or ix.areaEditEx[flagKey]) then
				return
			end

			local old = existing

			local wrapped = function(...)
				old(...)
				afterFn()
			end

			receivers[key] = wrapped
			receivers[lower] = wrapped
			ix.areaEditEx[flagKey] = true
		end

		wrapReceiver("ixAreaAdd", "_wrappedAreaAdd", function()
			for pendingName, _ in pairs(ix.areaEditEx.pendingBounds) do
				ApplyPendingBounds(pendingName)
			end

			NormalizeAllAreas()
		end)

		wrapReceiver("ixAreaSync", "_wrappedAreaSync", function()
			NormalizeAllAreas()
			ix.areaEditEx.pendingBounds = {}
		end)
	end

	net.Receive("SignalisAreaPresetSync", function()
		ix.areaEditEx.presets = net.ReadTable() or {}
		ix.areaEditEx.lastPreset = net.ReadString() or ""

		if (IsValid(ix.gui.areaEdit) and ix.gui.areaEdit.RefreshPresetCombo) then
			ix.gui.areaEdit:RefreshPresetCombo(ix.areaEditEx.lastPreset)
		end
	end)

	net.Receive("SignalisAreaUpdate", function()
		local name = net.ReadString()
		-- Always consume the payload first so a missing area can't desync the message.
		local bounds = ReadAreaBoundsInto(nil)
		local area = ix.area.stored[name]

		if (area) then
			area.startPosition = bounds.startPosition
			area.endPosition = bounds.endPosition
			area.volumes = bounds.volumes
			NormalizeArea(area)
			ix.areaEditEx.pendingBounds[name] = nil
		else
			-- ixAreaAdd may arrive after this packet; keep bounds until then.
			ix.areaEditEx.pendingBounds[name] = bounds
		end
	end)

	net.Receive("SignalisAreaMembership", function()
		local count = net.ReadUInt(8)
		local areas = {}

		for i = 1, count do
			areas[i] = net.ReadString()
		end

		local primary = net.ReadString()
		local client = LocalPlayer()

		if (!IsValid(client)) then
			return
		end

		client.ixAreas = areas
		client.ixInArea = #areas > 0

		-- Keep GetArea() as primary while inside something; leave last-valid alone when empty
		-- (same Helix behavior as stock leave).
		if (primary != "") then
			client.ixArea = primary
		end

		UpdateLocationRow(ix.areaEditEx.characterInfoPanel)
	end)

	local function RememberLastPreset(name)
		ix.areaEditEx.lastPreset = name or ""

		net.Start("SignalisAreaPresetLast")
			net.WriteString(name or "")
		net.SendToServer()
	end

	local function NotifyLocal(msg)
		local client = LocalPlayer()

		if (IsValid(client) and client.Notify) then
			client:Notify(msg)
		end
	end

	local function SelectType(combo, typeID)
		if (!IsValid(combo)) then
			return
		end

		for i, text in ipairs(combo.Choices or {}) do
			local data = combo.Data and combo.Data[i]

			if (data == typeID) then
				combo:ChooseOption(text, i)
				return
			end
		end
	end

	local function CapturePropertyPanels(editor)
		editor.propertyPanels = {}

		local unmatched = {}

		for _, child in ipairs(editor.canvas:GetCanvas():GetChildren()) do
			if (!IsValid(child) or !IsValid(child.text) or !isfunction(child.GetLabelWidth)) then
				continue
			end

			local right = child.text

			-- Skip Name / Type rows â€” only map real area properties.
			if (right == editor.nameEntry or right == editor.typeEntry) then
				continue
			end

			unmatched[#unmatched + 1] = right
		end

		-- Match by control type so we don't depend on localized label text.
		for propName, propDef in pairs(ix.area.properties or {}) do
			for i = #unmatched, 1, -1 do
				local right = unmatched[i]
				local matched = false

				if (propDef.type == ix.type.bool and isfunction(right.SetChecked) and isfunction(right.GetChecked)) then
					matched = true
				elseif (propDef.type == ix.type.color and (right.picker != nil or right._havenAreaColor == true)) then
					matched = true
				elseif ((propDef.type == ix.type.string or propDef.type == ix.type.number)
					and isfunction(right.SetText) and isfunction(right.GetValue)
					and !isfunction(right.SetChecked) and right.picker == nil and right._havenAreaColor != true) then
					matched = true
				end

				if (matched) then
					editor.propertyPanels[propName] = right
					table.remove(unmatched, i)
					break
				end
			end
		end

		return editor.propertyPanels
	end

	local function SerializeColor(value)
		if (IsColor(value) or (istable(value) and value.r != nil)) then
			return {
				r = tonumber(value.r) or 255,
				g = tonumber(value.g) or 255,
				b = tonumber(value.b) or 255,
				a = tonumber(value.a) or 255,
			}
		end

		return {r = 255, g = 255, b = 255, a = 255}
	end

	local function CollectEditorPreset(editor)
		local _, typeID = editor.typeEntry:GetSelected()
		local properties = {}

		for key, getter in pairs(editor.properties or {}) do
			local propDef = ix.area.properties[key]
			local value = isfunction(getter) and getter() or nil

			if (!propDef) then
				continue
			end

			if (propDef.type == ix.type.color) then
				properties[key] = SerializeColor(value)
			elseif (propDef.type == ix.type.bool) then
				properties[key] = tobool(value)
			else
				properties[key] = value
			end
		end

		return {
			type = typeID or "area",
			areaName = IsValid(editor.nameEntry) and editor.nameEntry:GetValue() or "",
			properties = properties,
		}
	end

	local function ApplyPropertyValue(rowPanel, propDef, value)
		if (!IsValid(rowPanel) or value == nil or !propDef) then
			return
		end

		if (propDef.type == ix.type.bool) then
			if (isfunction(rowPanel.SetChecked)) then
				rowPanel:SetChecked(tobool(value), true)
			end
		elseif (propDef.type == ix.type.color) then
			local col = CopyColor(value)
			rowPanel.value = col
			rowPanel.color = col

			if (IsValid(rowPanel.settingsPicker)) then
				rowPanel.settingsPicker:SetValue(col)
			elseif (IsValid(rowPanel.picker) and isfunction(rowPanel.picker.SetColor)) then
				rowPanel.picker:SetColor(col)
			end
		elseif (isfunction(rowPanel.SetText)) then
			rowPanel:SetText(tostring(value))
		end
	end

	--- Swap Helix's DColorCombo swatch for the same ixSettingsRowColorPicker used by config/settings.
	local function UpgradeAreaColorPanel(colorBtn)
		if (!IsValid(colorBtn) or colorBtn._havenAreaColor) then
			return
		end

		colorBtn._havenAreaColor = true
		colorBtn.value = CopyColor(colorBtn.value or color_white)
		colorBtn.color = colorBtn.value

		if (IsValid(colorBtn.picker)) then
			colorBtn.picker:Remove()
			colorBtn.picker = nil
		end

		colorBtn:SetText("")
		colorBtn:SetCursor("hand")

		colorBtn.Paint = function(this, width, height)
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawOutlinedRect(0, 0, width, height)

			surface.SetDrawColor(this.value or color_white)
			surface.DrawRect(4, 4, width - 8, height - 8)
		end

		colorBtn.OnValueChanged = function(this, newColor)
			this.value = CopyColor(newColor)
			this.color = this.value
		end

		colorBtn.GetValue = function(this)
			return this.value or color_white
		end

		colorBtn.DoClick = function(this)
			if (IsValid(this.settingsPicker)) then
				-- Closing without Submit discards mixer changes.
				this.settingsPicker:Remove()
				this.settingsPicker = nil
				return
			end

			local picker = vgui.Create("ixSettingsRowColorPicker")
			picker:Attach(this)
			picker:SetValue(this.value or color_white)
			this.settingsPicker = picker

			-- Do not push mixer drags into the swatch. Helix calls OnValueChanged on
			-- picker:Remove(); keep that a no-op so cancel doesn't commit.
			-- 1frameworkedits Submit uses attached:OnValueChanged via ApplyColorPickerValue.
			picker.OnValueUpdated = function() end
			picker.OnValueChanged = function() end

			local oldSubmit = picker.Submit

			picker.Submit = function(panel)
				if (isfunction(oldSubmit)) then
					oldSubmit(panel)
				elseif (IsValid(panel.attached)) then
					local newColor = panel:GetValue()
					panel.attached.color = newColor

					if (isfunction(panel.attached.OnValueChanged)) then
						panel.attached:OnValueChanged(newColor)
					end
				end

				if (IsValid(this.settingsPicker)) then
					this.settingsPicker = nil
				end

				panel:Remove()
			end
		end

		local oldOnRemove = colorBtn.OnRemove

		colorBtn.OnRemove = function(this)
			if (IsValid(this.settingsPicker)) then
				this.settingsPicker:Remove()
				this.settingsPicker = nil
			end

			-- Helix's original OnRemove indexes .picker (DColorCombo). We removed that.
			if (isfunction(oldOnRemove) and IsValid(this.picker)) then
				oldOnRemove(this)
			end
		end
	end

	local function ApplyPresetToPanel(panel, presetName)
		local preset = ix.areaEditEx.presets[presetName]

		if (!IsValid(panel) or !preset) then
			return false
		end

		if (!panel.propertyPanels or table.IsEmpty(panel.propertyPanels)) then
			CapturePropertyPanels(panel)
		end

		SelectType(panel.typeEntry, preset.type or "area")

		if (isstring(preset.areaName) and preset.areaName != "" and IsValid(panel.nameEntry) and !panel.editExisting) then
			panel.nameEntry:SetText(preset.areaName)
		end

		for key, propDef in pairs(ix.area.properties or {}) do
			local value = preset.properties and preset.properties[key]
			ApplyPropertyValue(panel.propertyPanels[key], propDef, value)
		end

		panel.selectedPreset = presetName

		if (IsValid(panel.presetCombo)) then
			panel.presetCombo:SetValue(presetName)
		end

		RememberLastPreset(presetName)

		return true
	end

	local function ApplyAreaMetaToPanel(panel, areaName)
		local area = ix.area.stored[areaName]

		if (!IsValid(panel) or !area) then
			return false
		end

		if (!panel.propertyPanels or table.IsEmpty(panel.propertyPanels)) then
			CapturePropertyPanels(panel)
		end

		panel.editExisting = areaName
		panel:SetTitle("Edit Area")

		if (IsValid(panel.nameEntry)) then
			panel.nameEntry:SetText(areaName)
		end

		SelectType(panel.typeEntry, area.type or "area")

		for key, propDef in pairs(ix.area.properties or {}) do
			local value = area.properties and area.properties[key]
			ApplyPropertyValue(panel.propertyPanels[key], propDef, value)
		end

		if (IsValid(panel.saveButton)) then
			panel.saveButton:SetText("Save Changes")
		end

		return true
	end

	---------------------------------------------------------------------------
	-- Snap / room helpers
	---------------------------------------------------------------------------

	local function ClosestPointOnSegment(point, a, b)
		local ab = b - a
		local lengthSqr = ab:LengthSqr()

		if (lengthSqr < 0.0001) then
			return a
		end

		local t = math.Clamp((point - a):Dot(ab) / lengthSqr, 0, 1)

		return a + ab * t
	end

	local function GetAABBCorners(minPos, maxPos)
		return {
			Vector(minPos.x, minPos.y, minPos.z),
			Vector(maxPos.x, minPos.y, minPos.z),
			Vector(minPos.x, maxPos.y, minPos.z),
			Vector(maxPos.x, maxPos.y, minPos.z),
			Vector(minPos.x, minPos.y, maxPos.z),
			Vector(maxPos.x, minPos.y, maxPos.z),
			Vector(minPos.x, maxPos.y, maxPos.z),
			Vector(maxPos.x, maxPos.y, maxPos.z),
		}
	end

	local function GetAABBEdges(minPos, maxPos)
		local c = GetAABBCorners(minPos, maxPos)

		return {
			{c[1], c[2]}, {c[1], c[3]}, {c[1], c[5]},
			{c[2], c[4]}, {c[2], c[6]},
			{c[3], c[4]}, {c[3], c[7]},
			{c[4], c[8]},
			{c[5], c[6]}, {c[5], c[7]},
			{c[6], c[8]},
			{c[7], c[8]},
		}
	end

	--- Perpendicular distance from a point to a ray (rayDir must be normalized).
	local function DistPointToRay(point, rayOrigin, rayDir)
		local toPoint = point - rayOrigin
		local along = toPoint:Dot(rayDir)

		if (along < 0) then
			return rayOrigin:Distance(point)
		end

		local closest = rayOrigin + rayDir * along

		return closest:Distance(point)
	end

	--- Closest point on segment to the look ray, plus perpendicular distance to that ray.
	local function ClosestOnSegmentToRay(segA, segB, rayOrigin, rayDir)
		local u = segB - segA
		local w = segA - rayOrigin
		local a = u:Dot(u)
		local b = u:Dot(rayDir)
		local c = rayDir:Dot(rayDir)
		local d = u:Dot(w)
		local e = rayDir:Dot(w)
		local denom = a * c - b * b
		local sc

		if (denom < 0.0000001 or a < 0.0001) then
			sc = 0
		else
			sc = math.Clamp((b * e - c * d) / denom, 0, 1)
		end

		local pointOnSeg = segA + u * sc

		return pointOnSeg, DistPointToRay(pointOnSeg, rayOrigin, rayDir)
	end

	local function GetLookRay()
		local client = LocalPlayer()
		local origin = client:GetShootPos()
		local dir = client:GetAimVector()

		return origin, dir
	end

	local PLACE_FIXED_DIST = 96

	--- false = Helix-style short placement (~96u ahead)
	--- true  = eye-trace / first surface your crosshair hits
	ix.areaEditEx.useTracePlacement = ix.areaEditEx.useTracePlacement == true

	local function GetPlacePos()
		local client = LocalPlayer()

		if (!IsValid(client)) then
			return vector_origin
		end

		if (ix.areaEditEx.useTracePlacement) then
			return client:GetEyeTraceNoCursor().HitPos
		end

		-- Fixed-distance placement (same reach as Helix GetPlayerAreaTrace).
		local tr = util.TraceLine({
			start = client:GetShootPos(),
			endpos = client:GetShootPos() + client:GetForward() * PLACE_FIXED_DIST,
			filter = client,
		})

		return tr.HitPos
	end

	local function GetEditAimPos()
		return GetPlacePos()
	end

	local function GetPlacementModeLabel()
		if (ix.areaEditEx.useTracePlacement) then
			return "Placement: Trace (look-hit + look-ray snap). End to switch"
		end

		return "Placement: Fixed (" .. PLACE_FIXED_DIST .. "u place/snap). End to switch"
	end

	local function FindSnapTarget()
		local best
		local bestDist = SNAP_VERTEX_DIST
		local useTrace = ix.areaEditEx.useTracePlacement == true
		local rayOrigin, rayDir
		local aimPos

		if (useTrace) then
			rayOrigin, rayDir = GetLookRay()
		else
			-- Fixed placement mode: snap around where LMB would place (~96u ahead).
			aimPos = GetPlacePos()
		end

		for areaName, area in pairs(ix.area.stored or {}) do
			for _, vol in ipairs(GetAreaVolumes(area)) do
				local minPos, maxPos = SortVector(vol.startPosition, vol.endPosition)

				for _, corner in ipairs(GetAABBCorners(minPos, maxPos)) do
					local dist

					if (useTrace) then
						dist = DistPointToRay(corner, rayOrigin, rayDir)
					else
						dist = corner:Distance(aimPos)
					end

					if (dist < bestDist) then
						bestDist = dist
						best = {
							pos = corner,
							area = areaName,
							kind = "vertex",
						}
					end
				end
			end
		end

		if (best) then
			return best
		end

		bestDist = SNAP_EDGE_DIST

		for areaName, area in pairs(ix.area.stored or {}) do
			for _, vol in ipairs(GetAreaVolumes(area)) do
				local minPos, maxPos = SortVector(vol.startPosition, vol.endPosition)

				for _, edge in ipairs(GetAABBEdges(minPos, maxPos)) do
					local closest, dist

					if (useTrace) then
						closest, dist = ClosestOnSegmentToRay(edge[1], edge[2], rayOrigin, rayDir)
					else
						closest = ClosestPointOnSegment(aimPos, edge[1], edge[2])
						dist = closest:Distance(aimPos)
					end

					if (dist < bestDist) then
						bestDist = dist
						best = {
							pos = closest,
							area = areaName,
							kind = "edge",
						}
					end
				end
			end
		end

		return best
	end

	--- Trace brushwork around the player to approximate the current map room AABB.
	local function DetectRoomBounds(origin)
		origin = origin or (LocalPlayer():GetPos() + Vector(0, 0, 36))

		local mins = Vector(origin)
		local maxs = Vector(origin)
		local hitCount = 0

		for ang = 0, 359, 10 do
			local dir = Angle(0, ang, 0):Forward()
			local tr = util.TraceLine({
				start = origin,
				endpos = origin + dir * ROOM_TRACE_DIST,
				mask = MASK_SOLID_BRUSHONLY,
				filter = LocalPlayer(),
			})

			if (tr.Hit) then
				hitCount = hitCount + 1
				mins.x = math.min(mins.x, tr.HitPos.x)
				mins.y = math.min(mins.y, tr.HitPos.y)
				maxs.x = math.max(maxs.x, tr.HitPos.x)
				maxs.y = math.max(maxs.y, tr.HitPos.y)
			end
		end

		local down = util.TraceLine({
			start = origin,
			endpos = origin - Vector(0, 0, ROOM_TRACE_DIST),
			mask = MASK_SOLID_BRUSHONLY,
			filter = LocalPlayer(),
		})
		local up = util.TraceLine({
			start = origin,
			endpos = origin + Vector(0, 0, ROOM_TRACE_DIST),
			mask = MASK_SOLID_BRUSHONLY,
			filter = LocalPlayer(),
		})

		mins.z = down.Hit and down.HitPos.z or (origin.z - 16)
		maxs.z = up.Hit and up.HitPos.z or (origin.z + 128)

		-- Inset so the area sits slightly inside walls/floor/ceiling.
		if (maxs.x - mins.x > ROOM_INSET * 4) then
			mins.x = mins.x + ROOM_INSET
			maxs.x = maxs.x - ROOM_INSET
		end

		if (maxs.y - mins.y > ROOM_INSET * 4) then
			mins.y = mins.y + ROOM_INSET
			maxs.y = maxs.y - ROOM_INSET
		end

		if (maxs.z - mins.z > ROOM_INSET * 4) then
			mins.z = mins.z + ROOM_INSET
			maxs.z = maxs.z - ROOM_INSET
		end

		local size = maxs - mins

		if (hitCount < 8 or size.x < 32 or size.y < 32 or size.z < 32) then
			return nil, "Could not detect a clear room here."
		end

		if (size.x > 6000 or size.y > 6000 or size.z > 2000) then
			return nil, "Detected space is too large â€” stand inside a smaller enclosed room."
		end

		return mins, maxs
	end

	local function DrawAreaLabel(text, subText, x, y, color)
		surface.SetFont("HavenAreaLabel")
		local tw, th = surface.GetTextSize(text)
		local sw, sh = 0, 0

		if (subText and subText != "") then
			surface.SetFont("HavenAreaLabelSub")
			sw, sh = surface.GetTextSize(subText)
		end

		local padX, padY = 8, 4
		local boxW = math.max(tw, sw) + padX * 2
		local boxH = th + (sh > 0 and (sh + 2) or 0) + padY * 2
		local bx, by = x - boxW * 0.5, y - boxH * 0.5

		surface.SetDrawColor(0, 0, 0, 160)
		surface.DrawRect(bx, by, boxW, boxH)

		surface.SetDrawColor(color.r, color.g, color.b, 220)
		surface.DrawOutlinedRect(bx, by, boxW, boxH, 2)

		draw.SimpleText(text, "HavenAreaLabel", x, by + padY, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

		if (subText and subText != "") then
			draw.SimpleText(subText, "HavenAreaLabelSub", x, by + padY + th + 1, Color(220, 220, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
	end

	---------------------------------------------------------------------------
	-- Patch ixAreaEdit panel
	---------------------------------------------------------------------------

	local function PatchAreaEditPanel()
		local PANEL = vgui.GetControlTable("ixAreaEdit")

		if (!PANEL) then
			return false
		end

		-- Keep a stable reference to Helix's original Init/Submit across lua refreshes.
		if (!PANEL._havenStockInit) then
			PANEL._havenStockInit = PANEL.Init
			PANEL._havenStockSubmit = PANEL.Submit
		end

		local stockInit = PANEL._havenStockInit
		local stockSubmit = PANEL._havenStockSubmit

		function PANEL:Init()
			stockInit(self)

			self.propertyPanels = {}
			self.editExisting = nil
			self.boundsOverride = nil

			CapturePropertyPanels(self)

			if (IsValid(self.propertyPanels.color)) then
				UpgradeAreaColorPanel(self.propertyPanels.color)
			end

			-- Enlarge Display checkbox row so YES/NO isn't clipped.
			local displayPanel = self.propertyPanels.display

			if (IsValid(displayPanel) and IsValid(displayPanel:GetParent())) then
				surface.SetFont(displayPanel.font or "ixMenuButtonFont")
				local _, textH = surface.GetTextSize(displayPanel.enabledText or "YES")
				local rowH = math.max(textH + 20, 40)
				local row = displayPanel:GetParent()

				displayPanel:SetTall(rowH)
				row:SetTall(rowH + 8)
			end

			-- Preset controls inside an ixListRow so it matches Name/Type/Display/Color.
			local controls = vgui.Create("Panel")
			controls:SetTall(36)
			controls.SizeToContents = function(this)
				this:SetTall(36)
			end

			local function makeBtn(text)
				local btn = controls:Add("DButton")
				btn:SetText(text)
				btn:SetFont("ixSmallFont")
				btn:Dock(RIGHT)
				btn:DockMargin(4, 2, 0, 2)
				btn:SetWide(110)
				return btn
			end

			self.deletePresetBtn = makeBtn("Delete")
			self.loadPresetBtn = makeBtn("Load")
			self.savePresetBtn = makeBtn("Save As")

			self.presetCombo = controls:Add("DComboBox")
			self.presetCombo:SetFont("ixMenuButtonFont")
			self.presetCombo:SetTextColor(color_white)
			self.presetCombo:Dock(FILL)
			self.presetCombo:DockMargin(0, 2, 4, 2)
			self.presetCombo:SetSortItems(true)
			self.presetCombo:SetValue("Select Preset")
			self._presetComboSilent = false

			local presetRow = self.canvas:Add("ixListRow")
			presetRow:SetList(self.list)
			presetRow:SetLabelText("Preset")
			presetRow:SetRightPanel(controls)
			presetRow:Dock(TOP)
			presetRow:SetTall(48)
			controls:Dock(FILL)
			controls:DockMargin(8, 4, 4, 4)
			controls:SetTall(36)

			local function RefreshPresetCombo(selectName)
				if (!IsValid(self.presetCombo)) then
					return
				end

				self._presetComboSilent = true
				self.presetCombo:Clear()
				self.presetCombo:SetValue("Select Preset")

				local names = {}

				for name in pairs(ix.areaEditEx.presets or {}) do
					names[#names + 1] = name
				end

				table.sort(names)

				for _, name in ipairs(names) do
					self.presetCombo:AddChoice(name, name, false)
				end

				if (selectName and ix.areaEditEx.presets[selectName]) then
					self.presetCombo:SetValue(selectName)
					self.selectedPreset = selectName
				end

				self._presetComboSilent = false
			end

			self.RefreshPresetCombo = RefreshPresetCombo
			RefreshPresetCombo(ix.areaEditEx.lastPreset)

			self.savePresetBtn.DoClick = function()
				Derma_StringRequest(
					"Save as Preset",
					"Preset name:",
					self.selectedPreset or ix.areaEditEx.lastPreset or "",
					function(text)
						text = string.Trim(text or "")

						if (text == "") then
							return
						end

						local payload = CollectEditorPreset(self)

						net.Start("SignalisAreaPresetSave")
							net.WriteString(text)
							net.WriteString(payload.type or "area")
							net.WriteString(payload.areaName or "")
							net.WriteTable(payload.properties or {})
						net.SendToServer()

						self.selectedPreset = text
						RememberLastPreset(text)
					end
				)
			end

			self.loadPresetBtn.DoClick = function()
				local _, data = self.presetCombo:GetSelected()
				local name = data or self.presetCombo:GetValue()

				if (!isstring(name) or name == "" or name == "Select Preset" or !ix.areaEditEx.presets[name]) then
					NotifyLocal("Select a preset first.")
					return
				end

				ApplyPresetToPanel(self, name)
				NotifyLocal("Loaded preset \"" .. name .. "\".")
			end

			self.deletePresetBtn.DoClick = function()
				local _, data = self.presetCombo:GetSelected()
				local name = data or self.presetCombo:GetValue()

				if (!isstring(name) or name == "" or name == "Select Preset" or !ix.areaEditEx.presets[name]) then
					NotifyLocal("Select a preset first.")
					return
				end

				Derma_Query(
					"Are you sure you wish to delete preset \"" .. name .. "\"? If you do, it will be deleted for other staff to use as well.",
					"Delete Preset",
					"Yes",
					function()
						net.Start("SignalisAreaPresetDelete")
							net.WriteString(name)
						net.SendToServer()
					end,
					"No",
					nil
				)
			end

			self.presetCombo.OnSelect = function(_, _, value, data)
				if (self._presetComboSilent) then
					return
				end

				local name = data or value
				self.selectedPreset = name

				if (isstring(name) and ix.areaEditEx.presets[name]) then
					ApplyPresetToPanel(self, name)
					NotifyLocal("Loaded preset \"" .. name .. "\".")
				end
			end

			-- Existing-area edit skips last-preset overwrite of current values.
			if (!self.editExisting) then
				if (ix.areaEditEx.lastPreset != "" and ix.areaEditEx.presets[ix.areaEditEx.lastPreset]) then
					ApplyPresetToPanel(self, ix.areaEditEx.lastPreset)
				end
			end

			self:SizeToContents()
		end

		function PANEL:SizeToContents()
			-- Helix's SizeToContents assumes every canvas child is an ixListRow.
			-- Our preset row is a DPanel, so reimplement safely.
			local width = 64
			local height = 37

			for _, v in ipairs(self.canvas:GetCanvas():GetChildren()) do
				if (isfunction(v.GetLabelWidth)) then
					width = math.max(width, v:GetLabelWidth())
				end

				height = height + v:GetTall()
			end

			local w = width + 200
			local h = height + (IsValid(self.saveButton) and self.saveButton:GetTall() or 24)

			self:SetWide(math.max(w * 5, ScreenScale(180), 520))
			self:SetTall(math.max(h * 3, ScreenScale(120), 360))
			self:CenterVertical()
		end

		function PANEL:Submit()
			if (isstring(self.selectedPreset) and self.selectedPreset != "" and self.selectedPreset != "Select Preset") then
				RememberLastPreset(self.selectedPreset)
			elseif (ix.areaEditEx.lastPreset != "") then
				RememberLastPreset(ix.areaEditEx.lastPreset)
			end

			local name = self.nameEntry:GetValue()
			local properties = {}

			for k, v in pairs(self.properties) do
				properties[k] = v()
			end

			local _, typeID = self.typeEntry:GetSelected()
			local areaPlugin = GetAreaPlugin()

			-- Edit name/type/properties of an existing area (Home key).
			if (self.editExisting) then
				if (name != self.editExisting and ix.area.stored[name]) then
					ix.util.NotifyLocalized("areaAlreadyExists")
					return
				end

				net.Start("SignalisAreaEditMeta")
					net.WriteString(self.editExisting)
					net.WriteString(name)
					net.WriteString(typeID or "area")
					net.WriteTable(properties)
				net.SendToServer()

				if (areaPlugin) then
					areaPlugin.editStart = nil
					areaPlugin.editProperties = nil
					areaPlugin.boundsOverride = nil
				end

				self:Remove()
				return
			end

			if (ix.area.stored[name]) then
				ix.util.NotifyLocalized("areaAlreadyExists")
				return
			end

			local startPos = areaPlugin and areaPlugin.editStart
			local endPos

			if (self.boundsOverride) then
				startPos = self.boundsOverride[1]
				endPos = self.boundsOverride[2]
			elseif (areaPlugin and areaPlugin.boundsOverride) then
				startPos = areaPlugin.boundsOverride[1]
				endPos = areaPlugin.boundsOverride[2]
			else
				endPos = areaPlugin and areaPlugin:GetPlayerAreaTrace().HitPos
			end

			if (!startPos or !endPos) then
				NotifyLocal("Missing area bounds.")
				return
			end

			net.Start("ixAreaAdd")
				net.WriteString(name)
				net.WriteString(typeID or "area")
				net.WriteVector(startPos)
				net.WriteVector(endPos)
				net.WriteTable(properties)
			net.SendToServer()

			if (areaPlugin) then
				areaPlugin.editStart = nil
				areaPlugin.editProperties = nil
				areaPlugin.boundsOverride = nil
			end

			self:Remove()
		end

		function PANEL:LoadExistingArea(areaName)
			ApplyAreaMetaToPanel(self, areaName)
		end

		function PANEL:SetBoundsOverride(mins, maxs)
			self.boundsOverride = {mins, maxs}
		end

		-- Helix only clears editProperties; Insert/Home left editStart/boundsOverride around
		-- so the next left-click looked like "placing point 2" from a stale first corner.
		function PANEL:OnRemove()
			local areaPlugin = GetAreaPlugin()

			if (areaPlugin) then
				areaPlugin.editProperties = nil
				areaPlugin.editStart = nil
				areaPlugin.editExtendFrom = nil
				areaPlugin.boundsOverride = nil
				areaPlugin.editSnap = nil
			end
		end

		return true
	end

	---------------------------------------------------------------------------
	-- Patch Helix area plugin edit mode
	---------------------------------------------------------------------------

	local function DrawTextBackground(x, y, text, font, backgroundColor, padding)
		font = font or "ixSubTitleFont"
		padding = padding or 8
		backgroundColor = backgroundColor or Color(88, 88, 88, 255)

		surface.SetFont(font)
		local textWidth, textHeight = surface.GetTextSize(text)
		local width, height = textWidth + padding * 2, textHeight + padding * 2

		ix.util.DrawBlurAt(x, y, width, height)
		surface.SetDrawColor(0, 0, 0, 40)
		surface.DrawRect(x, y, width, height)

		derma.SkinFunc("DrawImportantBackground", x, y, width, height, backgroundColor)

		surface.SetTextColor(color_white)
		surface.SetTextPos(x + padding, y + padding)
		surface.DrawText(text)

		return height
	end

	local function PatchAreaPlugin()
		local areaPlugin = GetAreaPlugin()

		if (!areaPlugin) then
			return false
		end

		-- Always re-apply: lua refresh restores Helix stock hooks in HOOKS_CACHE.

		function areaPlugin:StartEditing()
			ix.area.bEditing = true
			self.editStart = nil
			self.editProperties = nil
			self.editExtendFrom = nil
			self.editSnap = nil
			self.boundsOverride = nil
			self._mmbCooldown = 0
			self._keyCooldown = 0
		end

		function areaPlugin:StopEditing()
			ix.area.bEditing = false
			self.editExtendFrom = nil
			self.editSnap = nil
			self.boundsOverride = nil

			if (IsValid(ix.gui.areaEdit)) then
				ix.gui.areaEdit:Remove()
			end
		end

		function areaPlugin:UpdateSnapTarget()
			if (self.editStart) then
				self.editSnap = nil
				return
			end

			-- Snap uses the look ray (not fixed-distance place pos) so edges line up with aim.
			self.editSnap = FindSnapTarget()
		end

		function areaPlugin:GetPlayerAreaTrace()
			local client = LocalPlayer()
			local startPos = client:GetShootPos()
			local endPos

			if (ix.areaEditEx.useTracePlacement) then
				local eye = client:GetEyeTraceNoCursor()

				return {
					HitPos = eye.HitPos,
					Hit = eye.Hit,
					StartPos = startPos,
				}
			end

			endPos = startPos + client:GetForward() * PLACE_FIXED_DIST

			return util.TraceLine({
				start = startPos,
				endpos = endPos,
				filter = client,
			})
		end

		function areaPlugin:EditClick()
			if (!self.editStart) then
				-- Fresh draw — never inherit Insert/Home leftovers.
				self.editStart = GetPlacePos()
				self.editExtendFrom = nil
				self.boundsOverride = nil
				self.editProperties = nil
			elseif (self.editStart and !self.editProperties) then
				self.editExtendFrom = nil
				self.boundsOverride = nil -- LMB finish is always a freehand second corner
				self.editProperties = true

				local panel = vgui.Create("ixAreaEdit")
				panel:MakePopup()
			end
		end

		function areaPlugin:EditMiddleClick()
			if (!ix.area.bEditing) then
				return
			end

			if ((self._mmbCooldown or 0) > CurTime()) then
				return
			end

			self._mmbCooldown = CurTime() + 0.2

			if (!self.editStart) then
				self:UpdateSnapTarget()

				local snap = self.editSnap

				if (!snap) then
					NotifyLocal("Look near an area vertex or edge to start from its boundary.")
					return
				end

				self.editStart = Vector(snap.pos)
				self.editExtendFrom = snap.area
				self.editProperties = nil
				self.boundsOverride = nil
				return
			end

			if (self.editStart and !self.editProperties) then
				local source = self.editExtendFrom

				if (!source or !ix.area.stored[source]) then
					NotifyLocal("No source area to add a volume to. Left-click to create a new area instead.")
					return
				end

				net.Start("SignalisAreaExtend")
					net.WriteString(source)
					net.WriteVector(self.editStart)
					net.WriteVector(GetEditAimPos())
				net.SendToServer()

				self.editStart = nil
				self.editExtendFrom = nil
				self.editProperties = nil
				self.boundsOverride = nil
			end
		end

		function areaPlugin:EditRightClick()
			if (self.editStart) then
				self.editStart = nil
				self.editExtendFrom = nil
				self.boundsOverride = nil
			else
				self:StopEditing()
			end
		end

		function areaPlugin:EditReload()
			if (self.editStart) then
				return
			end

			local id = LocalPlayer():GetArea()
			local area = ix.area.stored[id]

			if (!area) then
				return
			end

			local pos = LocalPlayer():GetPos() + LocalPlayer():OBBCenter()
			local volumeIndex, volumeCount = FindVolumeIndexAtPos(area, pos)

			local function deleteEntireArea()
				net.Start("ixAreaRemove")
					net.WriteString(id)
				net.SendToServer()
			end

			if (volumeCount > 1 and volumeIndex) then
				Derma_Query(
					"Delete area \"" .. id .. "\"?\nThis area has " .. volumeCount .. " boxes. \"Delete Single Box\" removes the box you are in (or the nearest one).",
					L("areaDelete"),
					L("no"), nil,
					"Delete Single Box", function()
						net.Start("SignalisAreaRemoveVolume")
							net.WriteString(id)
							net.WriteUInt(volumeIndex, 8)
						net.SendToServer()
					end,
					"Delete Entire Area", deleteEntireArea
				)
			else
				Derma_Query(L("areaDeleteConfirm", id), L("areaDelete"),
					L("no"), nil,
					L("yes"), deleteEntireArea
				)
			end
		end

		function areaPlugin:EditCurrentAreaMeta()
			if (!ix.area.bEditing) then
				return
			end

			if (IsValid(ix.gui.areaEdit)) then
				NotifyLocal("Finish or close the current area editor first.")
				return
			end

			local id = LocalPlayer():GetArea()
			local area = id and ix.area.stored[id]

			if (!area) then
				NotifyLocal("You are not standing inside an area.")
				return
			end

			self.editStart = nil
			self.editProperties = true
			self.boundsOverride = nil
			self.editExtendFrom = nil

			local panel = vgui.Create("ixAreaEdit")
			panel:MakePopup()
			panel:LoadExistingArea(id)
		end

		function areaPlugin:DetectRoomAsArea()
			if (!ix.area.bEditing) then
				return
			end

			if (IsValid(ix.gui.areaEdit)) then
				NotifyLocal("Finish or close the current area editor first.")
				return
			end

			local mins, maxs = DetectRoomBounds()

			if (!mins) then
				NotifyLocal(maxs or "Room detection failed.")
				return
			end

			self.editStart = mins
			self.boundsOverride = {mins, maxs}
			self.editProperties = true
			self.editExtendFrom = nil

			local panel = vgui.Create("ixAreaEdit")
			panel:MakePopup()
			panel:SetBoundsOverride(mins, maxs)
			panel:SetTitle("New Area (Room Detect)")
		end

		local function HavenHUDPaint(self)
			if (!ix.area.bEditing) then
				return
			end

			-- Delete toggles chrome only; edit mode / wireframes stay active.
			if (ix.areaEditEx.hideEditHud) then
				return
			end

			local id = LocalPlayer():GetArea()
			local area = ix.area.stored[id]
			local height = ScrH()
			local y = 64

			y = y + DrawTextBackground(64, y, L("areaEditMode"), nil, ix.config.Get("color"))

			if (!self.editStart and !IsValid(ix.gui.areaEdit)) then
				y = y + DrawTextBackground(64, y, L("areaEditTip"), "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, L("areaRemoveTip"), "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, "Middle click near a boundary to add another box to that area.", "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, "Home: edit the area you are in (name/properties).", "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, "Insert: detect this map room and define it as an area.", "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, "Delete: hide/show this help UI.", "ixSmallTitleFont")
				DrawTextBackground(64, y, GetPlacementModeLabel(), "ixSmallTitleFont")
			elseif (self.editStart and !IsValid(ix.gui.areaEdit)) then
				y = y + DrawTextBackground(64, y, L("areaFinishTip"), "ixSmallTitleFont")
				y = y + DrawTextBackground(64, y, GetPlacementModeLabel(), "ixSmallTitleFont")

				if (self.editExtendFrom) then
					DrawTextBackground(64, y, "Middle click to add this box to \"" .. self.editExtendFrom .. "\". Left click for a new area.", "ixSmallTitleFont")
				end
			end

			if (area) then
				DrawTextBackground(64, height - 64 - ScreenScale(12), id, "ixSmallTitleFont", area.properties.color)
			end
		end

		local function HavenBindPress(self, client, bind, bPressed)
			if (!ix.area.bEditing) then
				return
			end

			if ((bind:find("invnext") or bind:find("invprev")) and bPressed) then
				return true
			elseif (bind:find("attack3") or bind:find("+attack3") or bind:find("mouse_middle") or bind:find("MOUSE_MIDDLE")) and bPressed then
				self:EditMiddleClick()
				return true
			elseif (bind:find("attack2") and bPressed) then
				self:EditRightClick()
				return true
			elseif (bind:find("attack") and bPressed) then
				self:EditClick()
				return true
			elseif (bind:find("reload") and bPressed) then
				self:EditReload()
				return true
			end
		end

		-- World-pass draw is subject to DOF/bloom/motion blur. Keep this hook
		-- installed (so Helix stock stays suppressed) but draw nothing here.
		local function HavenPostDraw(self, bDepth, bSkybox)
		end

		--- Area boxes + labels after post-processing so they stay sharp.
		local function DrawAreaEditOverlay(self)
			if (!ix.area.bEditing) then
				return
			end

			local labelQueue = {}

			cam.Start3D()
				render.SetColorMaterial()

				for k, v in pairs(ix.area.stored) do
					local color = ColorAlpha(v.properties.color or ix.config.Get("color"), 255)
					local volumes = GetAreaVolumes(v)

					for i, vol in ipairs(volumes) do
						local center, min, max = self:GetLocalAreaPosition(vol.startPosition, vol.endPosition)

						render.DrawWireframeBox(center, angle_zero, min, max, color)

						if (i == 1) then
							local sub = (v.type != "area") and ("(" .. L(v.type) .. ")") or nil

							if (#volumes > 1) then
								sub = (sub and (sub .. " ") or "") .. "[" .. #volumes .. " boxes]"
							end

							labelQueue[#labelQueue + 1] = {
								pos = center,
								text = k,
								sub = sub,
								color = color,
							}
						end
					end
				end

				if (self.editStart and !IsValid(ix.gui.areaEdit)) then
					local endPos = self.boundsOverride and self.boundsOverride[2] or GetEditAimPos()
					local center, min, max = self:GetLocalAreaPosition(self.editStart, endPos)
					local color = Color(255, 255, 255, 25 + (1 + math.sin(SysTime() * 6)) * 115)
					local label = self.editExtendFrom and ("+ " .. self.editExtendFrom) or L("areaNew")

					render.DrawWireframeBox(center, angle_zero, min, max, color)

					labelQueue[#labelQueue + 1] = {
						pos = center,
						text = label,
						sub = nil,
						color = color_white,
					}
				elseif (self.boundsOverride and IsValid(ix.gui.areaEdit)) then
					local center, min, max = self:GetLocalAreaPosition(self.boundsOverride[1], self.boundsOverride[2])
					local color = Color(120, 220, 255, 180)

					render.DrawWireframeBox(center, angle_zero, min, max, color)
				end

				if (!self.editStart and !IsValid(ix.gui.areaEdit)) then
					self:UpdateSnapTarget()

					local snap = self.editSnap

					if (snap) then
						local color = snap.kind == "vertex" and Color(0, 255, 180, 220) or Color(255, 200, 80, 200)

						render.DrawSphere(snap.pos, snap.kind == "vertex" and 3 or 2, 12, 12, color)

						labelQueue[#labelQueue + 1] = {
							pos = snap.pos,
							text = snap.kind == "vertex" and "Vertex" or "Edge",
							sub = snap.area,
							color = color,
							yOffset = -18,
						}
					end
				end
			cam.End3D()

			for _, entry in ipairs(labelQueue) do
				local screen = entry.pos:ToScreen()

				if (screen.visible != false) then
					DrawAreaLabel(entry.text, entry.sub, screen.x, screen.y + (entry.yOffset or 0), entry.color)
				end
			end
		end

		areaPlugin.HUDPaint = HavenHUDPaint
		areaPlugin.PlayerBindPress = HavenBindPress
		areaPlugin.PostDrawTranslucentRenderables = HavenPostDraw

		UpdateHelixHook(areaPlugin, "PlayerBindPress", HavenBindPress)
		UpdateHelixHook(areaPlugin, "HUDPaint", HavenHUDPaint)
		UpdateHelixHook(areaPlugin, "PostDrawTranslucentRenderables", HavenPostDraw)

		areaPlugin._havenPatchToken = ix.areaEditEx.patchToken

		-- After bloom/DOF/etc so editor gizmos stay crisp.
		hook.Add("PostDrawHUD", "HavenAreaEditOverlay", function()
			local plugin = GetAreaPlugin()

			if (plugin) then
				DrawAreaEditOverlay(plugin)
			end
		end)

		-- Middle mouse is often NOT bound to +attack3, so bind press alone fails.
		hook.Add("PlayerButtonDown", "HavenAreaEditKeys", function(client, button)
			if (client != LocalPlayer() or !ix.area.bEditing) then
				return
			end

			local plugin = GetAreaPlugin()

			if (!plugin) then
				return
			end

			if ((plugin._keyCooldown or 0) > CurTime()) then
				return
			end

			if (button == KEY_HOME) then
				plugin._keyCooldown = CurTime() + 0.25
				plugin:EditCurrentAreaMeta()
			elseif (button == KEY_INSERT) then
				plugin._keyCooldown = CurTime() + 0.25
				plugin:DetectRoomAsArea()
			elseif (button == KEY_DELETE) then
				plugin._keyCooldown = CurTime() + 0.25
				ix.areaEditEx.hideEditHud = !ix.areaEditEx.hideEditHud
				NotifyLocal(ix.areaEditEx.hideEditHud and "Area edit UI hidden. Delete again to show." or "Area edit UI shown.")
			elseif (button == KEY_END) then
				plugin._keyCooldown = CurTime() + 0.25
				ix.areaEditEx.useTracePlacement = !ix.areaEditEx.useTracePlacement
				NotifyLocal(GetPlacementModeLabel())
			elseif (button == MOUSE_MIDDLE) then
				plugin._keyCooldown = CurTime() + 0.2
				plugin:EditMiddleClick()
			end
		end)

		hook.Add("CreateMove", "HavenAreaEditMMB", function()
			if (!ix.area.bEditing) then
				return
			end

			if (!input.WasMousePressed(MOUSE_MIDDLE)) then
				return
			end

			local plugin = GetAreaPlugin()

			if (plugin) then
				plugin:EditMiddleClick()
			end
		end)

		return true
	end

	local function Install()
		ix.areaEditEx.patchToken = (ix.areaEditEx.patchToken or 0) + 1

		-- Receivers exist after Helix area client hooks load; re-wrap after refresh.
		ix.areaEditEx._wrappedAreaAdd = nil
		ix.areaEditEx._wrappedAreaSync = nil
		WrapHelixAreaNetReceivers()
		NormalizeAllAreas()

		PatchAreaEditPanel()
		PatchAreaPlugin()
	end

	local function NeedsRepatch()
		local areaPlugin = GetAreaPlugin()
		local PANEL = vgui.GetControlTable("ixAreaEdit")

		if (!areaPlugin or !PANEL) then
			return true
		end

		if (!isfunction(areaPlugin.EditMiddleClick)) then
			return true
		end

		if (HOOKS_CACHE and HOOKS_CACHE.HUDPaint and HOOKS_CACHE.HUDPaint[areaPlugin] != areaPlugin.HUDPaint) then
			return true
		end

		-- Derma refresh gives a fresh control table without our Init wrap.
		if (!PANEL._havenStockInit or PANEL.Init == PANEL._havenStockInit) then
			return true
		end

		return false
	end

	-- InitializedPlugins only fires once per boot. Also install on file load so
	-- lua refresh re-applies after Helix area code restores stock hooks.
	hook.Add("InitializedPlugins", "HavenAreaEdit", function()
		Install()
		timer.Simple(0, Install)
		timer.Simple(1, Install)
	end)

	Install()
	timer.Simple(0, Install)
	timer.Simple(0.5, Install)
	timer.Simple(1, Install)
	timer.Simple(2, Install)

	timer.Create("HavenAreaEditWatchdog", 2, 0, function()
		if (NeedsRepatch()) then
			Install()
		end
	end)

	hook.Add("Think", "HavenAreaEditEnsurePatched", function()
		if (!ix.area.bEditing) then
			return
		end

		if (NeedsRepatch()) then
			Install()
		end
	end)
end
