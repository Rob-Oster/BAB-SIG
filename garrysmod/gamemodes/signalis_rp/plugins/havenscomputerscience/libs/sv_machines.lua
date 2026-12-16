--[[
	Server machine shadow + session gate.

	shadow[machineId] = full state (only loaded machines)
	sessions[steamid] = { machineId, entity, openedAt }
	entityUsers[entIndex] = client

	Unused machines stay cold in the DB. Opening Use() loads or creates shadow,
	then sends a *session view* — not the whole FS / net graph.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.machines = ix.cs.machines or {}

-- Durable across lua_refresh of this file. A local `shadow = {}` was wiping
-- in-memory machines on every autorefresh, then Ensure could recreate blanks.
local shadow = ix.cs.machines._shadow or {}
local sessions = ix.cs.machines._sessions or {}
local entityUsers = ix.cs.machines._entityUsers or {}
-- Handheld PDAs: [itemID] = client currently unlocking the device
local itemUsers = ix.cs.machines._itemUsers or {}
-- machineId → itemID for service ticks / net position (never stores OS payloads on the item)
local handheldByMachine = ix.cs.machines._handheldByMachine or {}
local loadingMachines = ix.cs.machines._loadingMachines or {}

ix.cs.machines._shadow = shadow
ix.cs.machines._sessions = sessions
ix.cs.machines._entityUsers = entityUsers
ix.cs.machines._itemUsers = itemUsers
ix.cs.machines._handheldByMachine = handheldByMachine
ix.cs.machines._loadingMachines = loadingMachines

util.AddNetworkString("ixCSOpenDesktop")
util.AddNetworkString("ixCSCloseDesktop")
util.AddNetworkString("ixCSSessionSync")
util.AddNetworkString("ixCSAction")
util.AddNetworkString("ixCSFsList")
util.AddNetworkString("ixCSUACRequired")
util.AddNetworkString("ixCSDomainDirectory")
util.AddNetworkString("ixCSCmdReply")
util.AddNetworkString("ixCSPrismResult")
util.AddNetworkString("ixCSTerminalInput")

local USE_DISTANCE = 96
local SESSION_MAX_DIST = 128
-- Floppy bay letters (C: is reserved for the fixed disk).
local FLOPPY_LETTERS = {"A", "B", "D", "E", "F", "G", "H", "I"}

local actionBuckets = {} -- [steamid] = {windowStart, count}

local function SteamID(client)
	return IsValid(client) and client:SteamID64() or nil
end

local function ActionRateAllow(client)
	local sid = SteamID(client)

	if (!sid) then
		return false
	end

	local now = CurTime()
	local bucket = actionBuckets[sid]

	if (!bucket or (now - bucket.windowStart) > 1) then
		actionBuckets[sid] = {windowStart = now, count = 0}
		bucket = actionBuckets[sid]
	end

	bucket.count = bucket.count + 1

	-- Soft cap: prevents net spam / WriteTable floods from a single client.
	-- Allows ~5 Hz CRT ticks + clicks/UI without starving other actions.
	return bucket.count <= 72
end

local function DriveLetterForSlot(slotIndex)
	-- Slot 1 = A: (first floppy). Fixed disk is always "C:" virtually.
	return FLOPPY_LETTERS[slotIndex] or ("F" .. tostring(slotIndex))
end

local function SlotIndexForLetter(letter)
	letter = string.upper(tostring(letter or ""))

	if (letter == "C") then
		return nil -- fixed disk
	end

	for i, L in ipairs(FLOPPY_LETTERS) do
		if (L == letter) then
			return i
		end
	end
end

local function EnsureDrives(state, entity)
	state.drives = state.drives or {count = 1, slots = {}}
	state.drives.slots = state.drives.slots or {}

	-- Handheld terminals have no floppy bays (software arrives over the network).
	if (state.isHandheld or state.noFloppy) then
		state.drives.count = 0
		state.drives.slots = {}
		return
	end

	local count = tonumber(state.drives.count)

	if (!count or count < 1) then
		count = 1

		if (IsValid(entity) and entity:GetClass() == "ix_haven_server_rack") then
			count = 4
		end

		state.drives.count = count
	end

	-- Never allow more slots than count (sanitize corrupt saves).
	state.drives.count = math.Clamp(math.floor(count), 1, 8)

	for i = state.drives.count + 1, 16 do
		state.drives.slots[i] = nil
	end
end

local function FindIxItemEntity(itemID)
	itemID = tonumber(itemID)

	if (!itemID) then
		return nil
	end

	for _, ent in ipairs(ents.FindByClass("ix_item")) do
		if (IsValid(ent) and ent.ixItemID == itemID) then
			return ent
		end
	end
end

function ix.cs.machines.FindIxItemEntity(itemID)
	return FindIxItemEntity(itemID)
end

--- World / carrier position for a Helix item (floor, backpack, container, nested bag).
function ix.cs.machines.ResolveItemWorldPos(item, depth)
	depth = (depth or 0) + 1

	if (!istable(item) or depth > 12) then
		return nil
	end

	if (IsValid(item.entity)) then
		return item.entity:GetPos()
	end

	local ent = FindIxItemEntity(item:GetID())

	if (IsValid(ent)) then
		return ent:GetPos()
	end

	local invID = tonumber(item.invID)

	if (!invID or invID <= 0) then
		return nil
	end

	local inventory = ix.item.inventories[invID]

	if (!inventory) then
		return nil
	end

	local owner = inventory.GetOwner and inventory:GetOwner()

	if (IsValid(owner)) then
		return owner:GetPos()
	end

	if (inventory.storageInfo and IsValid(inventory.storageInfo.entity)) then
		return inventory.storageInfo.entity:GetPos()
	end

	if (inventory.vars and inventory.vars.isBag) then
		for _, bagItem in pairs(ix.item.instances) do
			if (bagItem.isBag and tonumber(bagItem:GetData("id")) == invID) then
				return ix.cs.machines.ResolveItemWorldPos(bagItem, depth)
			end
		end
	end

	return nil
end

function ix.cs.machines.CanAccessHandheld(client, item)
	if (!IsValid(client) or !istable(item)) then
		return false
	end

	if (IsValid(item.entity) and item.entity:GetPos():DistToSqr(client:GetPos()) <= (USE_DISTANCE * USE_DISTANCE)) then
		return true
	end

	local ent = FindIxItemEntity(item:GetID())

	if (IsValid(ent) and ent:GetPos():DistToSqr(client:GetPos()) <= (USE_DISTANCE * USE_DISTANCE)) then
		return true
	end

	if (IsValid(item.player) and item.player == client) then
		return true
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	-- onlyMain omitted → search nested bags too.
	if (inventory and inventory:GetItemByID(item:GetID())) then
		return true
	end

	return false
end

function ix.cs.machines.BindHandheldItem(item, machineId)
	if (!istable(item) or !isstring(machineId) or machineId == "") then
		return
	end

	handheldByMachine[machineId] = item:GetID()

	ix.cs.machines.Ensure(machineId, function(state)
		if (!state) then
			return
		end

		local dirty = state.isHandheld != true or state.noFloppy != true or state.itemID != item:GetID()

		state.isHandheld = true
		state.noFloppy = true
		state.itemID = item:GetID()
		EnsureDrives(state)

		if (dirty) then
			ix.cs.machines.Persist(machineId)
		end

		if (ix.cs.services and ix.cs.services.RefreshIndex) then
			ix.cs.services.RefreshIndex(state)
		end
	end)
end

function ix.cs.machines.GetHandheldItemID(machineId)
	return handheldByMachine[machineId]
end

function ix.cs.machines.RefreshHandheldLink(state)
	if (!istable(state) or !state.isHandheld) then
		return
	end

	local itemID = state.itemID or handheldByMachine[state.machineId]
	local item = itemID and ix.item.instances[itemID] or nil
	local pos = item and ix.cs.machines.ResolveItemWorldPos(item) or nil

	if (pos and ix.cs.net and ix.cs.net.RefreshMachineLink) then
		ix.cs.net.RefreshMachineLink(state, pos)
	elseif (ix.cs.net and ix.cs.net.RefreshMachineLink) then
		ix.cs.net.RefreshMachineLink(state, nil)
	end
end

local function GetDriveItem(state, slotIndex)
	EnsureDrives(state)
	local slot = state.drives.slots[slotIndex]

	if (!istable(slot) or !slot.itemID) then
		return nil
	end

	local item = ix.item.instances[slot.itemID]

	if (!item or !item.isCSDiskette) then
		-- Orphaned slot (item wiped) — clear it.
		state.drives.slots[slotIndex] = nil
		return nil
	end

	return item, slot
end

--- Parse Explorer / CMD paths into owner + FS path.
-- @return kind ("computer"|"machine"|"volume"), ownerId?, fsPath, letter?, err?
local function ResolveFsTarget(session, state, path)
	path = tostring(path or "/")
	path = string.gsub(path, "\\", "/")

	local trimmed = string.Trim(path)

	if (trimmed == "" or string.lower(trimmed) == "computer" or trimmed == "//") then
		return "computer", nil, "/"
	end

	local letter, rest = string.match(trimmed, "^([A-Za-z]):/*(.*)$")

	if (!letter) then
		letter, rest = string.match(trimmed, "^/([A-Za-z])/*(.*)$")
	end

	if (letter) then
		letter = string.upper(letter)
		local fsPath = ix.cs.fs.NormalizePath(rest or "/")

		if (letter == "C") then
			return "machine", session.machineId, fsPath, letter
		end

		local slotIndex = SlotIndexForLetter(letter)

		if (!slotIndex or slotIndex > (state.drives and state.drives.count or 1)) then
			return nil, nil, nil, nil, "Invalid drive."
		end

		local item, slot = GetDriveItem(state, slotIndex)

		if (!item) then
			return nil, nil, nil, nil, "No diskette in drive " .. letter .. ":"
		end

		local volumeId = slot.volumeId or item:GetData("csVolumeId")

		if (!isstring(volumeId) or volumeId == "") then
			return nil, nil, nil, nil, "Diskette volume not initialized."
		end

		return "volume", volumeId, fsPath, letter
	end

	-- Bare absolute paths default to the fixed disk (C:).
	return "machine", session.machineId, ix.cs.fs.NormalizePath(trimmed), "C"
end

local function BuildDriveSessionView(state)
	EnsureDrives(state)
	local out = {
		count = state.drives.count,
		slots = {}
	}

	for i = 1, state.drives.count do
		local item = GetDriveItem(state, i)
		local letter = DriveLetterForSlot(i)

		if (item) then
			out.slots[i] = {
				index = i,
				letter = letter,
				empty = false,
				label = (item.GetName and item:GetName()) or item.uniqueID,
				uniqueID = item.uniqueID,
				skin = item.GetSkin and item:GetSkin() or item.skin,
				capacity = item.GetCapacity and item:GetCapacity() or 0,
				freeBytes = item.GetFreeBytes and item:GetFreeBytes() or 0,
				packages = item.GetPackageUsedBytes and item:GetPackageUsedBytes() or 0
			}
		else
			out.slots[i] = {
				index = i,
				letter = letter,
				empty = true
			}
		end
	end

	return out
end

function ix.cs.machines.GetShadow(machineId)
	return shadow[machineId]
end

function ix.cs.machines.ForEachShadow(fn)
	if (!isfunction(fn)) then
		return
	end

	for machineId, state in pairs(shadow) do
		fn(machineId, state)
	end
end

function ix.cs.machines.FindByAddress(addr)
	addr = string.Trim(tostring(addr or ""))

	if (addr == "") then
		return nil
	end

	for machineId, state in pairs(shadow) do
		local iface = state.net and state.net.interfaces and state.net.interfaces[1]

		if (istable(iface)) then
			if (iface.localAddress == addr or iface.address == addr or iface.globalAddress == addr) then
				return machineId, state
			end
		end

		if (state.net and state.net.address == addr) then
			return machineId, state
		end
	end
end

function ix.cs.machines.FindByHostname(hostname)
	hostname = string.lower(string.Trim(tostring(hostname or "")))

	if (hostname == "") then
		return nil
	end

	for machineId, state in pairs(shadow) do
		if (string.lower(tostring(state.hostname or "")) == hostname) then
			return machineId, state
		end
	end
end

function ix.cs.machines.SetShadow(state)
	if (!istable(state) or !state.machineId) then
		return
	end

	shadow[state.machineId] = state
end

function ix.cs.machines.Persist(machineId, callback)
	local state = shadow[machineId]

	if (!state) then
		if (callback) then callback(false) end
		return
	end

	ix.cs.storage.SaveMachine(state, callback)
end

local function SeedMachineExtras(state)
	if (!istable(state.net) or !istable(state.net.interfaces) or #state.net.interfaces < 1) then
		local iface = ix.cs.net and ix.cs.net.DefaultInterface and ix.cs.net.DefaultInterface(state.machineId)
		state.net = state.net or {}
		state.net.interfaces = {iface}
		state.net.address = iface and iface.address or nil
	else
		-- Stable MAC from machine id (heals pre-MAC / random saves).
		local iface = state.net.interfaces[1]

		if (istable(iface) and ix.cs.net and ix.cs.net.DeriveMac) then
			iface.mac = ix.cs.net.DeriveMac(state.machineId)
		end
	end

	if (!istable(state.desktopIcons) or #state.desktopIcons < 1) then
		state.desktopIcons = {
			{
				id = "sys:computer",
				x = 16,
				y = 16,
				programId = "explorer",
				label = "Computer",
				glyph = "▣"
			}
		}
	else
		-- Migrate old Computer shortcut from network → explorer.
		for _, entry in ipairs(state.desktopIcons) do
			if (entry.id == "sys:computer" and entry.programId == "network") then
				entry.programId = "explorer"
			end
		end
	end

	if (ix.cs.NormalizeWallpaperId) then
		state.wallpaper = ix.cs.NormalizeWallpaperId(state.wallpaper)
	elseif (!isstring(state.wallpaper) or state.wallpaper == "") then
		state.wallpaper = "default"
	end

	if (ix.cs.audio and ix.cs.audio.EnsureState) then
		ix.cs.audio.EnsureState(state)
	elseif (!istable(state.audio)) then
		state.audio = {volume = 0.7, muted = false}
	end

	if (!istable(state.storage)) then
		state.storage = {
			capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
			used = 0
		}
	else
		state.storage.capacity = tonumber(state.storage.capacity) or (ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024))
		state.storage.used = tonumber(state.storage.used) or 0
	end

	if (!istable(state.setup)) then
		state.setup = {
			configured = false,
			mode = nil,
			domainId = nil,
			domainName = nil
		}
	end

	state.accounts = state.accounts or {}
	state.prismServices = state.prismServices or {}
	state.windowLayouts = state.windowLayouts or {}
	state.rememberedLogins = state.rememberedLogins or {}
	EnsureDrives(state)

	if (ix.cs.services and ix.cs.services.RefreshIndex) then
		ix.cs.services.RefreshIndex(state)
	end

	if (ix.cs.fs and ix.cs.fs.EnsureMachineRoot) then
		ix.cs.fs.EnsureMachineRoot(state.machineId, function()
			-- Heal FS entries for programs already marked installed (pre-FS machines).
			if (!ix.cs.fs.InstallProgramFiles) then
				return
			end

			for programId, entry in pairs(state.installed or {}) do
				if (istable(entry) and entry.prism) then
					ix.cs.fs.InstallPrismProgramFiles(state.machineId, programId, entry.name or programId, entry.size)
				else
					ix.cs.fs.InstallProgramFiles(state.machineId, programId)
				end
			end
		end)
	end
end

--- Ensure a machine record exists in shadow (+ DB). Creates a blank install set by default.
--- Optional `seed` merges durable fields when DB miss/blank (from world snapshot).
function ix.cs.machines.Ensure(machineId, callback, seed)
	if (!isstring(machineId) or machineId == "") then
		if (callback) then callback(nil) end
		return
	end

	if (shadow[machineId]) then
		if (istable(seed) and ix.cs.machines.ApplySeed) then
			ix.cs.machines.ApplySeed(shadow[machineId], seed)
		end

		SeedMachineExtras(shadow[machineId])
		if (callback) then callback(shadow[machineId]) end
		return
	end

	-- Coalesce concurrent Ensures (spawn + LoadWorld + OpenFor) so a late
	-- "not found" path cannot overwrite a successful load with a blank default.
	if (loadingMachines[machineId]) then
		loadingMachines[machineId][#loadingMachines[machineId] + 1] = callback
		-- Stash seed for the in-flight load.
		if (istable(seed)) then
			loadingMachines[machineId]._seed = seed
		end
		return
	end

	loadingMachines[machineId] = {callback}
	if (istable(seed)) then
		loadingMachines[machineId]._seed = seed
	end

	ix.cs.storage.LoadMachine(machineId, function(loaded)
		local entry = loadingMachines[machineId]
		local pendingSeed = entry and entry._seed or seed

		if (!shadow[machineId]) then
			if (loaded) then
				shadow[machineId] = loaded
			else
				-- Truly new machine only — SaveMachine refuses blank-over-configured.
				shadow[machineId] = ix.cs.DefaultMachineState(machineId)
			end

			if (istable(pendingSeed) and ix.cs.machines.ApplySeed) then
				ix.cs.machines.ApplySeed(shadow[machineId], pendingSeed)
			end

			SeedMachineExtras(shadow[machineId])
			ix.cs.storage.SaveMachine(shadow[machineId])
		else
			if (istable(pendingSeed) and ix.cs.machines.ApplySeed) then
				ix.cs.machines.ApplySeed(shadow[machineId], pendingSeed)
			end

			SeedMachineExtras(shadow[machineId])
		end

		local cbs = loadingMachines[machineId]
		loadingMachines[machineId] = nil

		for _, cb in ipairs(cbs or {}) do
			if (isfunction(cb)) then
				cb(shadow[machineId])
			end
		end
	end)
end

--- Merge a world-save snapshot into live machine state (never clears configured data).
function ix.cs.machines.ApplySeed(state, seed)
	if (!istable(state) or !istable(seed)) then
		return
	end

	if (isstring(seed.hostname) and seed.hostname != "") then
		state.hostname = seed.hostname
	end

	if (istable(seed.setup) and seed.setup.configured == true) then
		state.setup = seed.setup
	end

	if (istable(seed.accounts) and next(seed.accounts) != nil) then
		state.accounts = seed.accounts
	end

	if (istable(seed.installed) and next(seed.installed) != nil) then
		state.installed = seed.installed
	end

	if (istable(seed.desktopIcons)) then
		state.desktopIcons = seed.desktopIcons
	end

	if (istable(seed.drives)) then
		state.drives = seed.drives
	end

	if (istable(seed.services)) then
		state.services = seed.services
	end

	if (istable(seed.prismServices)) then
		state.prismServices = seed.prismServices
	end

	if (istable(seed.windowLayouts)) then
		state.windowLayouts = seed.windowLayouts
	end

	if (istable(seed.rememberedLogins)) then
		state.rememberedLogins = seed.rememberedLogins
	end

	if (istable(seed.net)) then
		state.net = seed.net
	end

	if (isstring(seed.wallpaper) and seed.wallpaper != "") then
		state.wallpaper = seed.wallpaper
	end

	if (istable(seed.storage)) then
		state.storage = seed.storage
	end

	if (istable(seed.audio)) then
		state.audio = seed.audio
	end
end

--- Compact durable snapshot for Helix world data (backup if DB miss).
function ix.cs.machines.BuildSnapshot(machineId)
	local state = shadow[machineId]

	if (!istable(state)) then
		return nil
	end

	return {
		hostname = state.hostname,
		wallpaper = state.wallpaper,
		installed = state.installed or {},
		setup = state.setup or {},
		accounts = state.accounts or {},
		desktopIcons = state.desktopIcons,
		drives = state.drives,
		services = state.services,
		prismServices = state.prismServices,
		windowLayouts = state.windowLayouts,
		audio = state.audio,
		rememberedLogins = state.rememberedLogins,
		net = state.net,
		storage = state.storage
	}
end

--- Flush every loaded machine to the DB (shutdown / world save).
function ix.cs.machines.PersistAll(callback)
	local pending = 0
	local done = false

	local function finish()
		if (done) then return end
		if (pending > 0) then return end
		done = true
		if (callback) then callback(true) end
	end

	for machineId in pairs(shadow) do
		pending = pending + 1
		ix.cs.machines.Persist(machineId, function()
			pending = pending - 1
			finish()
		end)
	end

	if (pending == 0) then
		finish()
	end
end

local function GetSession(client)
	local sid = SteamID(client)
	return sid and sessions[sid] or nil
end

--- Iterate active CS sessions: fn(client, session).
function ix.cs.machines.ForEachSession(fn)
	if (!isfunction(fn)) then
		return
	end

	for sid, session in pairs(sessions or {}) do
		if (!istable(session)) then
			continue
		end

		local client = player.GetBySteamID64(sid) or player.GetBySteamID(sid)

		if (!IsValid(client) and isstring(session.steamid)) then
			client = player.GetBySteamID64(session.steamid) or player.GetBySteamID(session.steamid)
		end

		fn(client, session)
	end
end

function ix.cs.machines.PeekSession(client)
	return GetSession(client)
end

function ix.cs.machines.PeekShadow(machineId)
	return isstring(machineId) and shadow[machineId] or nil
end

local function RequireLogin(client)
	local session = GetSession(client)

	if (!session or !session.loggedIn) then
		return nil, "Log in first."
	end

	return session
end

--- Collect installable programs from diskettes currently seated in the machine's drives.
-- When includeBytecode is false (session sync), never ship executable blobs to the client.
local function CollectMediaPackages(state, includeBytecode)
	local packages = {}
	local seen = {}

	if (!istable(state)) then
		return packages
	end

	EnsureDrives(state)

	for i = 1, state.drives.count do
		local item = GetDriveItem(state, i)

		if (!item) then
			continue
		end

		local entries = (item.GetPackageEntries and item:GetPackageEntries())
			or ix.cs.ExpandPackageEntries(item:GetData("csPackages", {}))
		local letter = DriveLetterForSlot(i)

		for _, entry in ipairs(entries) do
			if (seen[entry.id]) then
				continue
			end

			seen[entry.id] = true
			local prog = ix.cs.GetProgram(entry.id)
			local row = {
				id = entry.id,
				name = entry.name or (prog and prog.name) or entry.id,
				size = entry.installSize or ix.cs.GetProgramInstallSize(entry.id),
				prism = entry.prism == true,
				author = entry.author,
				itemName = (item.GetName and item:GetName()) or item.uniqueID,
				diskSkin = item.GetSkin and item:GetSkin() or item.skin,
				driveLetter = letter,
				driveIndex = i
			}

			-- Bytecode stays server-side except for install/exec paths.
			if (includeBytecode and entry.prism and isstring(entry.bytecode)) then
				row.bytecode = entry.bytecode
			end

			packages[#packages + 1] = row
		end
	end

	return packages
end

local function FindMediaPackage(state, programId)
	for _, pkg in ipairs(CollectMediaPackages(state, true)) do
		if (pkg.id == programId) then
			return pkg
		end
	end
end

local function GetDomainShareEntry(state, programId)
	if (!istable(state) or !state.setup or state.setup.mode != "domain") then
		return nil
	end

	local domainId = state.setup.domainId

	if (!domainId or !ix.cs.domains or !ix.cs.domains.GetSharedPrograms) then
		return nil
	end

	local shared = ix.cs.domains.GetSharedPrograms(domainId)
	local entry = shared and shared[programId]

	return istable(entry) and entry or nil
end

local function MachineHasProgram(state, programId)
	if (!istable(state) or !isstring(programId)) then
		return false
	end

	return state.installed and state.installed[programId] != nil
end

local function ResolveProgramDef(state, programId)
	local prog = ix.cs.GetProgram(programId)

	if (prog) then
		return prog
	end

	local installed = state and state.installed and state.installed[programId]

	if (istable(installed) and installed.prism and isstring(installed.bytecode)) then
		return {
			id = programId,
			name = installed.name or programId,
			windowClass = "ixCSPrismApp",
			prism = true,
			custom = true
		}
	end
end

local function BuildDomainCatalog(state)
	local catalog = {}

	if (!state or !state.setup or state.setup.mode != "domain" or !state.setup.domainId) then
		return catalog
	end

	if (!ix.cs.domains or !ix.cs.domains.GetSharedPrograms) then
		return catalog
	end

	for programId, share in pairs(ix.cs.domains.GetSharedPrograms(state.setup.domainId) or {}) do
		if (!istable(share)) then
			continue
		end

		local prog = ix.cs.GetProgram(programId)
		local localEntry = state.installed and state.installed[programId]
		local shareRev = tonumber(share.revision) or 1
		local localRev = istable(localEntry) and tonumber(localEntry.domainRevision) or 0
		local installed = istable(localEntry)

		catalog[#catalog + 1] = {
			id = programId,
			name = share.name or (prog and prog.name) or programId,
			size = tonumber(share.size) or 0,
			prism = share.prism == true,
			author = share.author,
			revision = shareRev,
			installed = installed,
			updateAvailable = installed and shareRev > localRev
		}
	end

	table.sort(catalog, function(a, b)
		return tostring(a.name) < tostring(b.name)
	end)

	return catalog
end

local function RequestUAC(client, state, programId, programName, purpose)
	net.Start("ixCSUACRequired")
		net.WriteString(programId or "")
		net.WriteString(programName or programId or "")
		net.WriteString((state.setup and state.setup.mode == "domain") and "domain" or "standalone")
		net.WriteString((state.setup and state.setup.domainName) or "")
		net.WriteString(purpose or "launch")
	net.Send(client)
end

local function BuildSessionView(state, client)
	-- Thin client payload. Expand carefully; never dump FS here.
	local installedMeta = {}
	local seen = {}

	for programId, entry in pairs(state.installed or {}) do
		seen[programId] = true
		local prog = ix.cs.GetProgram(programId)
		local svc = istable(state.prismServices) and state.prismServices[programId] or nil
		local share = GetDomainShareEntry(state, programId)
		local shareRev = istable(share) and tonumber(share.revision) or nil
		local localRev = tonumber(entry.domainRevision) or 0

		installedMeta[#installedMeta + 1] = {
			id = programId,
			name = (istable(entry) and entry.name) or (prog and prog.name) or programId,
			icon = prog and prog.icon,
			system = prog and prog.system or false,
			prism = istable(entry) and entry.prism == true or false,
			author = istable(entry) and entry.author or nil,
			localInstall = true,
			fromDomain = entry.fromDomain == true,
			domainRevision = localRev,
			updateAvailable = shareRev != nil and shareRev > localRev,
			serviceArmed = istable(svc) and svc.enabled == true or false,
			serviceInterval = istable(svc) and tonumber(svc.interval) or nil
		}
	end

	-- System utilities appear in Start even when not installed.
	for programId, prog in pairs(ix.cs.GetPrograms()) do
		if (prog.system and !seen[programId]) then
			installedMeta[#installedMeta + 1] = {
				id = prog.id,
				name = prog.name or prog.id,
				icon = prog.icon,
				system = true
			}
		end
	end

	local iface = state.net and state.net.interfaces and state.net.interfaces[1]
	local setup = state.setup or {configured = false}
	local session = IsValid(client) and GetSession(client) or nil
	local loggedIn = session and session.loggedIn or nil

	-- Until logged in, do not leak open windows / media / full install detail.
	local unlocked = loggedIn != nil
	local domainSettings = nil
	local canCreateProfile = false

	if (setup.configured == true and loggedIn == nil) then
		if (setup.mode == "standalone") then
			canCreateProfile = true
		elseif (setup.mode == "domain" and setup.domainId and ix.cs.domains and ix.cs.domains.GetSettings) then
			domainSettings = ix.cs.domains.GetSettings(setup.domainId)
			canCreateProfile = domainSettings.allowClientUserCreate == true
		end
	elseif (setup.mode == "domain" and setup.domainId and ix.cs.domains and ix.cs.domains.GetSettings) then
		domainSettings = ix.cs.domains.GetSettings(setup.domainId)
	end

	local wallpaperId = ix.cs.DEFAULT_WALLPAPER or "default"

	if (loggedIn) then
		local account = ix.cs.machines.GetSessionAccount(session, state)

		if (account and isstring(account.wallpaper) and account.wallpaper != "") then
			wallpaperId = account.wallpaper
		elseif (isstring(state.wallpaper) and state.wallpaper != "") then
			-- One-time migrate: older machines stored wallpaper on the host.
			wallpaperId = state.wallpaper
		end

		wallpaperId = ix.cs.ResolveWallpaperId(wallpaperId, loggedIn.isAdmin == true)
	else
		wallpaperId = ix.cs.NormalizeWallpaperId(ix.cs.DEFAULT_WALLPAPER or "default")
	end

	return {
		machineId = state.machineId,
		hostname = state.hostname,
		wallpaper = wallpaperId,
		installed = unlocked and installedMeta or {},
		domainCatalog = unlocked and BuildDomainCatalog(state) or {},
		windows = unlocked and (state.windows or {}) or {},
		desktopIcons = unlocked and (state.desktopIcons or {}) or {},
		mediaPackages = unlocked and CollectMediaPackages(state, false) or {},
		-- Drive bay is usable before login (insert/eject install media at the gate).
		drives = BuildDriveSessionView(state),
		noFloppy = state.isHandheld == true or state.noFloppy == true,
		handheld = state.isHandheld == true,
		audio = (function()
			local a = ix.cs.audio and ix.cs.audio.EnsureState(state) or (state.audio or {volume = 0.7, muted = false})
			return {volume = a.volume, muted = a.muted == true}
		end)(),
		storage = {
			capacity = state.storage and state.storage.capacity or nil,
			used = state.storage and state.storage.used or 0
		},
		setup = {
			configured = setup.configured == true,
			mode = setup.mode,
			domainName = setup.domainName,
			domainId = setup.domainId,
			isController = istable(state.services) and istable(state.services.domainController) or false,
			allowClientUserCreate = domainSettings and domainSettings.allowClientUserCreate == true or false
		},
		loggedIn = loggedIn and {
			username = loggedIn.username,
			mode = loggedIn.mode,
			domainName = loggedIn.domainName,
			roleId = loggedIn.roleId,
			roleName = loggedIn.roleName,
			isAdmin = loggedIn.isAdmin == true,
			permissions = loggedIn.permissions or {},
			elevated = session.elevated != nil,
			linkedUaid = (function()
				local acc = ix.cs.machines.GetSessionAccount and ix.cs.machines.GetSessionAccount(session, state)
				return acc and acc.linkedUaid or nil
			end)()
		} or nil,
		ua = (session and istable(session.ua) and session.ua.authenticated) and {
			uaid = session.ua.uaid,
			charId = session.ua.charId,
			clearance = session.ua.clearance,
			chessName = session.ua.chessName,
			elo = session.ua.elo,
			authenticated = true
		} or nil,
		needsSetup = setup.configured != true,
		needsLogin = setup.configured == true and loggedIn == nil,
		mustChangePassword = session and session.mustChangePassword == true or false,
		canCreateProfile = canCreateProfile,
		net = {
			address = state.net and state.net.address or nil,
			mac = iface and iface.mac or (ix.cs.net and ix.cs.net.DeriveMac and ix.cs.net.DeriveMac(state.machineId)) or nil,
			loopback = (iface and iface.loopback) or (ix.cs.net and ix.cs.net.LOOPBACK) or "127.0.0.1",
			localAddress = iface and iface.localAddress or nil,
			globalAddress = iface and iface.globalAddress or nil,
			gateway = iface and iface.gateway or nil,
			dns = iface and iface.dns or nil,
			dnsNation = iface and iface.dnsNation or nil,
			uplink = iface and iface.uplink or nil,
			ssid = iface and iface.ssid or nil,
			dhcp = iface and iface.dhcp or false,
			dhcpAuthority = iface and iface.dhcpAuthority or nil,
			signal = iface and iface.signal or 0,
			link = iface and iface.link or "disconnected"
		},
		services = unlocked and (state.services or {}) or {}
	}
end

local function EnsureDesktopShortcut(state, programId)
	local prog = ResolveProgramDef(state, programId)

	if (!prog or prog.system) then
		return
	end

	state.desktopIcons = state.desktopIcons or {}
	local id = "app:" .. programId

	for _, entry in ipairs(state.desktopIcons) do
		if (entry.id == id) then
			return
		end
	end

	local y = 16 + (#state.desktopIcons) * 120

	state.desktopIcons[#state.desktopIcons + 1] = {
		id = id,
		x = 16,
		y = y,
		programId = programId,
		label = prog.name or programId,
		glyph = (programId == "notepad" and "≡") or (prog.prism and "◆") or "■"
	}
end

local function RemoveDesktopShortcut(state, programId)
	if (!state.desktopIcons) then
		return
	end

	local id = "app:" .. programId
	local kept = {}

	for _, entry in ipairs(state.desktopIcons) do
		if (entry.id != id) then
			kept[#kept + 1] = entry
		end
	end

	state.desktopIcons = kept
end

local function EnableDomainControllerRole(state, domainId)
	domainId = domainId or (state.setup and state.setup.domainId)

	if (!domainId) then
		return false, "Promote this machine to a domain controller first (open Domain Controller)."
	end

	local size = ix.cs.GetProgramInstallSize("domain_controller")
	state.installed = state.installed or {}
	state.storage = state.storage or {
		capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
		used = 0
	}

	if (!state.installed["domain_controller"]) then
		local free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))

		if (size > free) then
			return false, "Not enough disk space for Domain Controller."
		end

		state.installed["domain_controller"] = {installedAt = os.time(), size = size}
		state.storage.used = (tonumber(state.storage.used) or 0) + size
		EnsureDesktopShortcut(state, "domain_controller")

		if (ix.cs.fs and ix.cs.fs.InstallProgramFiles) then
			ix.cs.fs.InstallProgramFiles(state.machineId, "domain_controller")
		end
	end

	state.services = state.services or {}
	state.services.domainController = {
		domainId = domainId,
		dhcp = true,
		dns = true
	}

	local networkId = state.net and state.net.networkId

	if (isstring(networkId) and networkId != "" and ix.cs.net and ix.cs.net.BindDomainDhcp) then
		ix.cs.net.BindDomainDhcp(networkId, state.machineId, domainId)
	end

	if (ix.cs.domains and ix.cs.domains.SetController) then
		ix.cs.domains.SetController(domainId, state.machineId, networkId)
	end

	return true
end

function ix.cs.machines.SaveDesktopLayout(client, layout)
	local session, err = RequireLogin(client)

	if (!session) then
		return false, err
	end

	local state = shadow[session.machineId]

	if (!state or !istable(layout)) then
		return false
	end

	-- Sanitize: only keep known fields / clamp positions.
	local clean = {}

	for _, entry in ipairs(layout) do
		if (istable(entry) and isstring(entry.id) and entry.id != "") then
			clean[#clean + 1] = {
				id = entry.id,
				x = math.Clamp(math.floor(tonumber(entry.x) or 16), 0, 2000),
				y = math.Clamp(math.floor(tonumber(entry.y) or 16), 0, 2000),
				programId = isstring(entry.programId) and entry.programId or "",
				label = isstring(entry.label) and string.sub(entry.label, 1, 48) or entry.id,
				glyph = isstring(entry.glyph) and string.sub(entry.glyph, 1, 4) or "■"
			}
		end
	end

	state.desktopIcons = clean
	ix.cs.machines.Persist(session.machineId)
	-- No full sync — client already has the positions; avoid icon snap flicker.

	return true
end

function ix.cs.machines.InstallProgram(client, programId, bSkipUacPrompt)
	local session, authErr = RequireLogin(client)

	if (!session) then
		return false, authErr
	end

	local state = shadow[session.machineId]

	if (!state) then
		return false, "Machine offline."
	end

	-- Machine-wide install: requires software.install (admins / power users), else UAC.
	do
		local identity = (session.elevated and session.elevated.identity) or session.loggedIn

		if (!ix.cs.SessionHasPermission(identity, "software.install")) then
			if (bSkipUacPrompt) then
				return false, "Administrator approval is required to install software."
			end

			local progHint = ix.cs.GetProgram(programId)
			RequestUAC(client, state, programId, (progHint and progHint.name) or programId, "install")
			return false, "UAC_REQUIRED"
		end
	end

	local prog = ix.cs.GetProgram(programId)
	local media = FindMediaPackage(state, programId)

	if (!media) then
		return false, "No install media for this program. Insert a diskette that carries it."
	end

	local isPrism = media.prism == true and isstring(media.bytecode)

	if (!prog and !isPrism) then
		return false, "Unknown program."
	end

	if (isPrism and #media.bytecode > 48000) then
		return false, "Install media corrupt (executable too large)."
	end

	if (prog and prog.system) then
		return false, "System tools do not need installing."
	end

	state.installed = state.installed or {}

	if (state.installed[programId]) then
		return false, "Already installed."
	end

	state.storage = state.storage or {
		capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
		used = 0
	}

	local size = tonumber(media.size) or (prog and ix.cs.GetProgramInstallSize(programId)) or 0
	local free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))

	if (size > free) then
		return false, string.format("Not enough disk space (%s needed, %s free).",
			ix.cs.FormatBytes(size), ix.cs.FormatBytes(free))
	end

	if (isPrism) then
		-- Store bytecode on the machine only — never retain author source.
		state.installed[programId] = {
			installedAt = os.time(),
			size = size,
			prism = true,
			name = media.name or programId,
			author = media.author,
			bytecode = media.bytecode
		}
	else
		state.installed[programId] = {installedAt = os.time(), size = size}
	end

	state.storage.used = (tonumber(state.storage.used) or 0) + size
	EnsureDesktopShortcut(state, programId)

	-- Domain Controller: install the package only. Promoting a standalone host
	-- (or enabling the role on an existing domain) happens in the DC app.
	if (programId == "domain_controller" and state.setup and state.setup.domainId) then
		local okRole, roleErr = EnableDomainControllerRole(state, state.setup.domainId)

		if (!okRole) then
			-- Keep the install; role can be enabled later from the app.
			client:Notify(roleErr or "Domain Controller installed. Open it to finish enabling the role.")
		end
	end

	if (programId == "email_server" and ix.cs.mail and ix.cs.mail.EnableServer) then
		local okMail, mailErr = ix.cs.mail.EnableServer(state, state.setup and state.setup.domainName)

		if (!okMail) then
			state.installed[programId] = nil
			state.storage.used = math.max(0, (tonumber(state.storage.used) or 0) - size)
			RemoveDesktopShortcut(state, programId)

			if (ix.cs.fs and ix.cs.fs.UninstallProgramFiles) then
				ix.cs.fs.UninstallProgramFiles(session.machineId, programId)
			end

			return false, mailErr or "Cannot enable Email Server."
		end
	end

	if (ix.cs.fs) then
		if (isPrism and ix.cs.fs.InstallPrismProgramFiles) then
			ix.cs.fs.InstallPrismProgramFiles(session.machineId, programId, media.name or programId, size)
		elseif (ix.cs.fs.InstallProgramFiles) then
			ix.cs.fs.InstallProgramFiles(session.machineId, programId)
		end
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

function ix.cs.machines.ArmPrismService(client, programId, intervalSeconds)
	local session, authErr = RequireLogin(client)

	if (!session) then
		return false, authErr
	end

	local state = shadow[session.machineId]

	if (!state) then
		return false, "Machine offline."
	end

	if (!ix.cs.services or !ix.cs.services.Arm) then
		return false, "Services unavailable."
	end

	local ok, errOrInterval = ix.cs.services.Arm(state, programId, intervalSeconds)

	if (!ok) then
		return false, errOrInterval
	end

	ix.cs.machines.SyncSession(client)

	return true, errOrInterval
end

function ix.cs.machines.DisarmPrismService(client, programId)
	local session, authErr = RequireLogin(client)

	if (!session) then
		return false, authErr
	end

	local state = shadow[session.machineId]

	if (!state) then
		return false, "Machine offline."
	end

	if (!ix.cs.services or !ix.cs.services.Disarm) then
		return false, "Services unavailable."
	end

	local ok, err = ix.cs.services.Disarm(state, programId)

	if (!ok) then
		return false, err
	end

	ix.cs.machines.SyncSession(client)

	return true
end

function ix.cs.machines.UninstallProgram(client, programId, bSkipUacPrompt)
	local session, authErr = RequireLogin(client)

	if (!session) then
		return false, authErr
	end

	local state = shadow[session.machineId]

	if (!state) then
		return false, "Machine offline."
	end

	do
		local identity = (session.elevated and session.elevated.identity) or session.loggedIn

		if (!ix.cs.SessionHasPermission(identity, "software.uninstall")) then
			if (bSkipUacPrompt) then
				return false, "Administrator approval is required to uninstall software."
			end

			local progHint = ix.cs.GetProgram(programId)
			local entry = state.installed and state.installed[programId]
			local name = (progHint and progHint.name) or (istable(entry) and entry.name) or programId
			RequestUAC(client, state, programId, name, "uninstall")
			return false, "UAC_REQUIRED"
		end
	end

	if (!state.installed or !state.installed[programId]) then
		return false, "Not installed."
	end

	local entry = state.installed[programId]
	local size = tonumber(entry.size) or ix.cs.GetProgramInstallSize(programId)
	local prismName = entry.prism and entry.name or nil

	if (state.storage) then
		state.storage.used = math.max(0, (tonumber(state.storage.used) or 0) - size)
	end

	state.installed[programId] = nil
	RemoveDesktopShortcut(state, programId)

	if (ix.cs.services and ix.cs.services.Disarm) then
		ix.cs.services.Disarm(state, programId)
	end

	if (ix.cs.fs and ix.cs.fs.UninstallProgramFiles) then
		ix.cs.fs.UninstallProgramFiles(session.machineId, programId)

		if (prismName and ix.cs.fs.ProgramFolderPathForName) then
			ix.cs.fs.DeleteByPrefix("machine", session.machineId, ix.cs.fs.ProgramFolderPathForName(prismName, programId))
		end
	end

	if (programId == "domain_controller" and state.services) then
		state.services.domainController = nil
	end

	if (programId == "email_server" and state.services) then
		state.services.emailServer = nil
	end

	-- Close any open windows for that program.
	local windows = state.windows or {}
	local kept = {}

	for _, win in ipairs(windows) do
		if (win.programId != programId) then
			kept[#kept + 1] = win
		end
	end

	state.windows = kept
	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

local function EffectiveIdentity(session)
	if (!session) then
		return nil
	end

	if (session.elevated and istable(session.elevated.identity)) then
		return session.elevated.identity
	end

	return session.loggedIn
end

local function SessionMay(session, permission)
	return ix.cs.SessionHasPermission(EffectiveIdentity(session), permission)
end

--- Verify administrator credentials for this machine's auth mode (UAC).
-- Domain-joined machines require a *domain* administrator.
-- Standalone machines require a local administrator.
function ix.cs.machines.VerifyAdministrator(session, state, username, password)
	if (!session or !state) then
		return false, "Machine offline."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	password = tostring(password or "")

	if (username == "" or password == "") then
		return false, "Enter an administrator username and password."
	end

	local setup = state.setup or {}

	if (setup.mode == "domain") then
		local ok, accountOrErr, domain = ix.cs.domains.Authenticate(setup.domainId, username, password)

		if (!ok) then
			return false, accountOrErr or "Domain authentication failed."
		end

		if (!ix.cs.AccountIsAdmin(accountOrErr)) then
			return false, "That account is not a domain administrator."
		end

		return true, ix.cs.BuildSessionIdentity(accountOrErr, "domain", domain and domain.name or setup.domainName)
	end

	local account = state.accounts and state.accounts[username]

	if (!account or !ix.cs.VerifyAccount(account, password)) then
		return false, "Incorrect administrator username or password."
	end

	if (!account.roleId and account.isAdmin != false) then
		account.roleId = "admin"
		account.isAdmin = true
	end

	if (!ix.cs.AccountIsAdmin(account)) then
		return false, "That account is not a local administrator."
	end

	return true, ix.cs.BuildSessionIdentity(account, "standalone", nil)
end

local function OpenProgramWindow(client, session, state, prog, elevated)
	state.windows = state.windows or {}
	state.windowLayouts = state.windowLayouts or {}

	if (ix.cs.apps and ix.cs.apps.AgentRecordAction) then
		ix.cs.apps.AgentRecordAction(state, "launch", prog.id or prog.name)
	end

	local windowId = ix.cs.NewID("w")
	local title = prog.name or prog.id

	if (elevated) then
		title = title .. " (Administrator)"
	end

	local layout = state.windowLayouts[prog.id]
	local entry = {
		id = windowId,
		programId = prog.id,
		title = title,
		windowClass = prog.windowClass,
		elevated = elevated == true
	}

	if (istable(layout)) then
		entry.x = tonumber(layout.x)
		entry.y = tonumber(layout.y)
		entry.w = tonumber(layout.w)
		entry.h = tonumber(layout.h)
		entry.maximized = layout.maximized == true
	end

	state.windows[#state.windows + 1] = entry

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true, windowId
end

--- Persist last known size/pos for a program on this machine (survives restart).
--- layout.programId is used when the window was already closed (close-flush race).
function ix.cs.machines.SetWindowLayout(client, windowId, layout)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state or !istable(layout)) then
		return false, "Machine offline."
	end

	local programId

	for _, win in ipairs(state.windows or {}) do
		if (win.id == windowId) then
			programId = win.programId
			win.x = tonumber(layout.x)
			win.y = tonumber(layout.y)
			win.w = tonumber(layout.w)
			win.h = tonumber(layout.h)
			win.maximized = layout.maximized == true
			break
		end
	end

	if (!isstring(programId) or programId == "") then
		programId = isstring(layout.programId) and layout.programId or nil
	end

	if (!isstring(programId) or programId == "") then
		return false, "Window not found."
	end

	state.windowLayouts = state.windowLayouts or {}
	state.windowLayouts[programId] = {
		x = tonumber(layout.x) or 48,
		y = tonumber(layout.y) or 36,
		w = math.max(240, tonumber(layout.w) or 440),
		h = math.max(180, tonumber(layout.h) or 320),
		maximized = layout.maximized == true
	}

	ix.cs.machines.Persist(session.machineId)
	return true
end

function ix.cs.machines.LaunchProgram(client, programId, bSkipUacPrompt)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]
	local prog = state and ResolveProgramDef(state, programId)

	if (!session) then
		return false, authErr
	end

	if (!prog or !state) then
		return false, "Cannot launch."
	end

	if (!prog.system and !MachineHasProgram(state, programId)) then
		return false, "Program is not installed."
	end

	local perm = prog.requirePermission
	local needsElev = prog.requireAdmin == true or isstring(perm)

	if (needsElev) then
		local allowed = false

		if (isstring(perm) and perm != "") then
			allowed = SessionMay(session, perm)
		else
			local identity = EffectiveIdentity(session)
			allowed = identity and identity.isAdmin == true
		end

		if (!allowed) then
			if (bSkipUacPrompt) then
				return false, "Administrator approval is required."
			end

			RequestUAC(client, state, programId, prog.name or programId, "launch")
			return false, "UAC_REQUIRED"
		end

		return OpenProgramWindow(client, session, state, prog, true)
	end

	return OpenProgramWindow(client, session, state, prog, false)
end

function ix.cs.machines.ElevateAndLaunch(client, programId, username, password)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]
	local prog = state and ResolveProgramDef(state, programId)

	if (!session) then
		return false, authErr
	end

	if (!prog or !state) then
		return false, "Cannot launch."
	end

	if (!prog.system and !MachineHasProgram(state, programId)) then
		return false, "Program is not installed."
	end

	local ok, identityOrErr = ix.cs.machines.VerifyAdministrator(session, state, username, password)

	if (!ok) then
		return false, identityOrErr
	end

	session.elevated = {
		identity = identityOrErr,
		at = CurTime(),
		forProgram = programId
	}

	return OpenProgramWindow(client, session, state, prog, true)
end

function ix.cs.machines.ElevateAndInstall(client, programId, username, password)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	local ok, identityOrErr = ix.cs.machines.VerifyAdministrator(session, state, username, password)

	if (!ok) then
		return false, identityOrErr
	end

	session.elevated = {
		identity = identityOrErr,
		at = CurTime(),
		forProgram = programId
	}

	return ix.cs.machines.InstallProgram(client, programId, true)
end

function ix.cs.machines.ElevateAndDomainInstall(client, programId, username, password)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	local ok, identityOrErr = ix.cs.machines.VerifyAdministrator(session, state, username, password)

	if (!ok) then
		return false, identityOrErr
	end

	session.elevated = {
		identity = identityOrErr,
		at = CurTime(),
		forProgram = programId
	}

	return ix.cs.machines.InstallFromDomain(client, programId, true)
end

function ix.cs.machines.ElevateAndUninstall(client, programId, username, password)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	local ok, identityOrErr = ix.cs.machines.VerifyAdministrator(session, state, username, password)

	if (!ok) then
		return false, identityOrErr
	end

	session.elevated = {
		identity = identityOrErr,
		at = CurTime(),
		forProgram = programId
	}

	return ix.cs.machines.UninstallProgram(client, programId, true)
end

--- Domain directory / user management — any domain-joined PC, if the user has domain.manage.
--- Publishing shares and the DHCP/DNS role still require the controller host.
local function RequireDomainManage(client)
	local session, err = RequireLogin(client)

	if (!session) then
		return nil, nil, err
	end

	local state = shadow[session.machineId]

	if (!state) then
		return nil, nil, "Machine offline."
	end

	if (!SessionMay(session, "domain.manage")) then
		return nil, nil, "Administrator elevation required."
	end

	local domainId = state.setup and state.setup.domainId

	if (!domainId or state.setup.mode != "domain") then
		return nil, nil, "This machine is not domain-joined."
	end

	return session, state, nil, domainId
end

function ix.cs.machines.SendDomainDirectory(client)
	local session, state, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local directory = ix.cs.domains.GetDirectory(domainId)

	if (!directory) then
		return false, "Domain unavailable."
	end

	directory.hostname = state.hostname
	directory.controller = state.services and state.services.domainController or nil
	directory.isController = istable(state.services) and istable(state.services.domainController) or false
	directory.hasControllerPackage = state.installed and state.installed.domain_controller != nil

	net.Start("ixCSDomainDirectory")
		net.WriteTable(directory)
	net.Send(client)

	return true
end

function ix.cs.machines.DomainUserCreate(client, username, password, roleId, mustChangePassword)
	local session, _, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local ok, result = ix.cs.domains.CreateUser(domainId, username, password, roleId, mustChangePassword)

	if (!ok) then
		return false, result
	end

	ix.cs.machines.SendDomainDirectory(client)

	return true
end

function ix.cs.machines.DomainUserSetPassword(client, username, password, mustChangePassword)
	local session, _, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local ok, result = ix.cs.domains.SetUserPassword(domainId, username, password, mustChangePassword)

	if (!ok) then
		return false, result
	end

	ix.cs.machines.SendDomainDirectory(client)

	return true
end

function ix.cs.machines.DomainSetSettings(client, settings)
	local session, _, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local ok, result = ix.cs.domains.SetSettings(domainId, settings)

	if (!ok) then
		return false, result
	end

	ix.cs.machines.SendDomainDirectory(client)
	ix.cs.machines.SyncSession(client)

	return true
end

--- Install or update a program from the domain software catalog (published on the DC).
function ix.cs.machines.InstallFromDomain(client, programId, bSkipUacPrompt)
	local session, authErr = RequireLogin(client)

	if (!session) then
		return false, authErr
	end

	local state = shadow[session.machineId]

	if (!state) then
		return false, "Machine offline."
	end

	do
		local identity = (session.elevated and session.elevated.identity) or session.loggedIn

		if (!ix.cs.SessionHasPermission(identity, "software.install")) then
			if (bSkipUacPrompt) then
				return false, "Administrator approval is required to install software."
			end

			local shareHint = GetDomainShareEntry(state, programId)
			RequestUAC(client, state, programId, (shareHint and shareHint.name) or programId, "domain_install")
			return false, "UAC_REQUIRED"
		end
	end

	local share = GetDomainShareEntry(state, programId)

	if (!istable(share)) then
		return false, "That program is not published on this domain."
	end

	local prog = ix.cs.GetProgram(programId)
	local size = tonumber(share.size) or (prog and ix.cs.GetProgramInstallSize(programId)) or 0
	local existing = state.installed and state.installed[programId]
	local shareRev = tonumber(share.revision) or 1
	local localRev = istable(existing) and tonumber(existing.domainRevision) or 0
	local isUpdate = istable(existing)

	if (isUpdate and shareRev <= localRev) then
		return false, "Already up to date."
	end

	state.storage = state.storage or {
		capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
		used = 0
	}

	if (!isUpdate) then
		local free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))

		if (size > free) then
			return false, string.format("Not enough disk space (%s needed, %s free).",
				ix.cs.FormatBytes(size), ix.cs.FormatBytes(free))
		end
	else
		local oldSize = tonumber(existing.size) or 0
		local delta = size - oldSize

		if (delta > 0) then
			local free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))

			if (delta > free) then
				return false, "Not enough disk space for update."
			end
		end

		state.storage.used = math.max(0, (tonumber(state.storage.used) or 0) - oldSize)
	end

	state.installed = state.installed or {}

	if (share.prism == true and isstring(share.bytecode)) then
		state.installed[programId] = {
			installedAt = os.time(),
			size = size,
			prism = true,
			name = share.name or programId,
			author = share.author,
			bytecode = share.bytecode,
			fromDomain = true,
			domainRevision = shareRev
		}
	else
		state.installed[programId] = {
			installedAt = os.time(),
			size = size,
			name = share.name or (prog and prog.name) or programId,
			fromDomain = true,
			domainRevision = shareRev
		}
	end

	state.storage.used = (tonumber(state.storage.used) or 0) + size
	EnsureDesktopShortcut(state, programId)

	if (programId == "domain_controller" and state.setup and state.setup.domainId) then
		EnableDomainControllerRole(state, state.setup.domainId)
	end

	if (ix.cs.fs and ix.cs.fs.InstallProgramFiles and !share.prism) then
		ix.cs.fs.InstallProgramFiles(session.machineId, programId)
	elseif (share.prism and ix.cs.fs and ix.cs.fs.InstallPrismProgramFiles) then
		ix.cs.fs.InstallPrismProgramFiles(session.machineId, programId, share.name or programId, size)
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true, isUpdate and "updated" or "installed"
end

function ix.cs.machines.DomainUserSetRole(client, username, roleId)
	local session, _, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local ok, result = ix.cs.domains.SetUserRole(domainId, username, roleId)

	if (!ok) then
		return false, result
	end

	ix.cs.machines.SendDomainDirectory(client)

	return true
end

function ix.cs.machines.DomainUserDelete(client, username)
	local session, _, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	local ok, result = ix.cs.domains.DeleteUser(domainId, username)

	if (!ok) then
		return false, result
	end

	ix.cs.machines.SendDomainDirectory(client)

	return true
end

function ix.cs.machines.CloseWindow(client, windowId)
	local session = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!state) then
		return false
	end

	local kept = {}

	for _, win in ipairs(state.windows or {}) do
		if (win.id != windowId) then
			kept[#kept + 1] = win
		end
	end

	state.windows = kept
	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

function ix.cs.machines.SetupStandalone(client, username, password)
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session or !state) then
		return false, "Machine offline."
	end

	if (state.isHandheld or state.noFloppy) then
		return false, "Handheld terminals must join a domain. Standalone setup is not available."
	end

	if (state.setup and state.setup.configured) then
		return false, "This computer is already configured."
	end

	local account, err = ix.cs.MakeAccount(username, password, {isAdmin = true, roleId = "admin"})

	if (!account) then
		return false, err
	end

	state.accounts = state.accounts or {}
	state.accounts[account.username] = account
	state.setup = {
		configured = true,
		mode = "standalone",
		domainId = nil,
		domainName = nil
	}

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

function ix.cs.machines.SetupDomain(client, domainName, username, password)
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session or !state) then
		return false, "Machine offline."
	end

	if (state.setup and state.setup.configured) then
		return false, "This computer is already configured."
	end

	local iface = state.net and state.net.interfaces and state.net.interfaces[1]
	local link = iface and iface.link or "disconnected"

	if (link == "disconnected" or link == "") then
		return false, "No network link. Connect this machine to a domain network first."
	end

	domainName = string.upper(string.Trim(tostring(domainName or "")))

	if (domainName == "") then
		return false, "Enter a domain name."
	end

	local domainId, domain = ix.cs.domains.FindByName(domainName)

	if (!domainId) then
		return false, "Domain not found on the reachable network."
	end

	local ok, accountOrErr = ix.cs.domains.Authenticate(domainId, username, password)

	if (!ok) then
		return false, accountOrErr or "Domain authentication failed."
	end

	state.setup = {
		configured = true,
		mode = "domain",
		domainId = domainId,
		domainName = domain.name
	}

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

local function ClearRememberedLogin(state, steamid)
	if (!istable(state) or !isstring(steamid)) then
		return
	end

	if (istable(state.rememberedLogins)) then
		state.rememberedLogins[steamid] = nil
	end
end

local function SetRememberedLogin(state, steamid, username)
	if (!istable(state) or !isstring(steamid) or !isstring(username) or username == "") then
		return
	end

	state.rememberedLogins = state.rememberedLogins or {}
	-- Permanent until Log Off (no wall-clock expiry).
	state.rememberedLogins[steamid] = {
		username = username
	}
end

--- Restore a keep-signed-in identity without password (account must still exist).
local function TryApplyRememberedLogin(session, state, client)
	if (!session or !state or session.loggedIn) then
		return false
	end

	if (!state.setup or !state.setup.configured) then
		return false
	end

	local sid = SteamID(client)

	if (!sid) then
		return false
	end

	local remembered = state.rememberedLogins and state.rememberedLogins[sid]

	if (!istable(remembered) or !isstring(remembered.username) or remembered.username == "") then
		return false
	end

	-- Legacy 24h tokens still honor expiry if present; new tokens omit expiresAt.
	local expiresAt = tonumber(remembered.expiresAt)

	if (expiresAt and expiresAt > 0 and expiresAt < os.time()) then
		ClearRememberedLogin(state, sid)
		ix.cs.machines.Persist(state.machineId)
		return false
	end

	local username = string.lower(string.Trim(remembered.username))

	if (state.setup.mode == "domain") then
		local domain = ix.cs.domains and ix.cs.domains.Get and ix.cs.domains.Get(state.setup.domainId)
		local account = domain and domain.accounts and domain.accounts[username]

		if (!istable(account) or account.mustChangePassword == true) then
			ClearRememberedLogin(state, sid)
			ix.cs.machines.Persist(state.machineId)
			return false
		end

		session.loggedIn = ix.cs.BuildSessionIdentity(account, "domain", domain.name or state.setup.domainName)
	else
		local account = state.accounts and state.accounts[username]

		if (!istable(account) or account.mustChangePassword == true) then
			ClearRememberedLogin(state, sid)
			ix.cs.machines.Persist(state.machineId)
			return false
		end

		session.loggedIn = ix.cs.BuildSessionIdentity(account, "standalone", nil)
	end

	session.elevated = nil
	session.mustChangePassword = false
	return true
end

function ix.cs.machines.Login(client, username, password, keepSignedIn)
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session or !state) then
		return false, "Machine offline."
	end

	if (!state.setup or !state.setup.configured) then
		return false, "Complete system setup first."
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local sid = SteamID(client)

	local mustChange = false

	if (state.setup.mode == "domain") then
		local ok, accountOrErr, domain = ix.cs.domains.Authenticate(state.setup.domainId, username, password)

		if (!ok) then
			return false, accountOrErr or "Login failed."
		end

		mustChange = accountOrErr.mustChangePassword == true
		session.loggedIn = ix.cs.BuildSessionIdentity(accountOrErr, "domain", domain and domain.name or state.setup.domainName)
	else
		local account = state.accounts and state.accounts[username]

		if (!account or !ix.cs.VerifyAccount(account, password)) then
			return false, "Incorrect username or password."
		end

		-- Heal legacy standalone accounts (first/setup users treated as admin).
		if (!account.roleId) then
			local onlyOne = true

			for otherName, _ in pairs(state.accounts or {}) do
				if (otherName != account.username) then
					onlyOne = false
					break
				end
			end

			account.roleId = (account.isAdmin or onlyOne) and "admin" or "user"
			account.isAdmin = account.roleId == "admin"
			ix.cs.machines.Persist(session.machineId)
		end

		mustChange = account.mustChangePassword == true
		session.loggedIn = ix.cs.BuildSessionIdentity(account, "standalone", nil)
	end

	session.elevated = nil
	session.mustChangePassword = mustChange

	if (sid) then
		if (keepSignedIn == true and !mustChange) then
			SetRememberedLogin(state, sid, username)
		else
			ClearRememberedLogin(state, sid)
		end

		ix.cs.machines.Persist(session.machineId)
	end

	if (ix.cs.apps and ix.cs.apps.AgentRecordAction) then
		ix.cs.apps.AgentRecordAction(state, "login", username)
	end

	ix.cs.machines.SyncSession(client)
	ix.cs.machines.TryRestoreUaRemember(client)
	return true
end

function ix.cs.machines.Logout(client)
	local session = GetSession(client)

	if (!session) then
		return false
	end

	session.loggedIn = nil
	session.elevated = nil
	session.mustChangePassword = nil
	session.ua = nil

	local state = shadow[session.machineId]
	local sid = SteamID(client)

	if (state) then
		state.windows = {}

		if (sid) then
			ClearRememberedLogin(state, sid)
		end

		ix.cs.machines.Persist(session.machineId)
	end

	ix.cs.machines.SyncSession(client)
	return true
end

--- Create a profile from the login screen (standalone always; domain when policy allows).
function ix.cs.machines.CreateLocalProfile(client, username, password)
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session or !state) then
		return false, "Machine offline."
	end

	if (!state.setup or !state.setup.configured) then
		return false, "Complete system setup first."
	end

	if (session.loggedIn) then
		return false, "Log off before creating a profile."
	end

	username = string.lower(string.Trim(tostring(username or "")))

	if (state.setup.mode == "domain") then
		local domainId = state.setup.domainId
		local settings = domainId and ix.cs.domains.GetSettings(domainId)

		if (!settings or settings.allowClientUserCreate != true) then
			return false, "This domain only allows administrators to create users."
		end

		local ok, result = ix.cs.domains.CreateUser(domainId, username, password, "user", false)

		if (!ok) then
			return false, result
		end

		ix.cs.machines.SyncSession(client)
		return true
	end

	if (state.setup.mode != "standalone") then
		return false, "Cannot create a profile on this machine."
	end

	if (state.accounts and state.accounts[username]) then
		return false, "That username already exists."
	end

	local account, err = ix.cs.MakeAccount(username, password, {roleId = "user"})

	if (!account) then
		return false, err
	end

	state.accounts = state.accounts or {}
	state.accounts[account.username] = account
	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

--- Forced password change after admin set a temporary password.
function ix.cs.machines.ChangeOwnPassword(client, oldPassword, newPassword)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state or !session.loggedIn) then
		return false, "Log in first."
	end

	local username = session.loggedIn.username
	local account

	if (state.setup and state.setup.mode == "domain") then
		local domain = ix.cs.domains.Get(state.setup.domainId)
		account = domain and domain.accounts and domain.accounts[username]
	else
		account = state.accounts and state.accounts[username]
	end

	if (!istable(account) or !ix.cs.VerifyAccount(account, oldPassword)) then
		return false, "Current password is incorrect."
	end

	local ok, err = ix.cs.SetAccountPassword(account, newPassword)

	if (!ok) then
		return false, err
	end

	account.mustChangePassword = false
	session.mustChangePassword = false

	if (state.setup and state.setup.mode == "domain" and ix.cs.domains) then
		-- MarkDirty via SetUserPassword path — touch settings dirty flag.
		local domain = ix.cs.domains.Get(state.setup.domainId)

		if (domain) then
			ix.cs.domains._dirty = true
		end
	else
		ix.cs.machines.Persist(session.machineId)
	end

	ix.cs.machines.SyncSession(client)
	return true
end

--- Promote a standalone host that has Domain Controller installed into a new domain.
function ix.cs.machines.PromoteDomainController(client, domainName)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	if (!(state.installed and state.installed.domain_controller)) then
		return false, "Install Domain Controller from media first."
	end

	if (!ix.cs.SessionHasPermission(
		(session.elevated and session.elevated.identity) or session.loggedIn,
		"domain.manage"
	)) then
		return false, "Administrator elevation required."
	end

	domainName = string.upper(string.Trim(tostring(domainName or "")))

	if (domainName == "") then
		return false, "Enter a domain name."
	end

	-- Already a domain controller for this domain — just (re)enable the role.
	if (state.setup and state.setup.mode == "domain" and state.setup.domainId) then
		local okRole, roleErr = EnableDomainControllerRole(state, state.setup.domainId)

		if (!okRole) then
			return false, roleErr or "Could not enable Domain Controller role."
		end

		if (session.entity and ix.cs.net and ix.cs.net.RefreshMachineLink) then
			ix.cs.net.RefreshMachineLink(state, session.entity)
		end

		ix.cs.machines.Persist(session.machineId)
		ix.cs.machines.SyncSession(client)
		ix.cs.machines.SendDomainDirectory(client)

		return true
	end

	if (state.setup and state.setup.mode == "domain") then
		return false, "This machine is already domain-joined."
	end

	if (ix.cs.domains.FindByName(domainName)) then
		return false, "That domain already exists. Join it from System Setup instead."
	end

	local domainId = ix.cs.domains.Ensure(domainName)

	-- Migrate every local account into the new domain directory.
	for _, account in pairs(state.accounts or {}) do
		if (istable(account) and isstring(account.username)) then
			ix.cs.domains.AddAccount(domainId, account)
		end
	end

	-- Guarantee at least one admin (current user).
	local me = session.loggedIn and session.loggedIn.username
	local domain = ix.cs.domains.Get(domainId)

	if (me and domain and domain.accounts[me]) then
		ix.cs.SetAccountRole(domain.accounts[me], "admin")
	elseif (me and state.accounts and state.accounts[me]) then
		local copy = table.Copy(state.accounts[me])
		copy.roleId = "admin"
		copy.isAdmin = true
		ix.cs.domains.AddAccount(domainId, copy)
	end

	state.setup = {
		configured = true,
		mode = "domain",
		domainId = domainId,
		domainName = domainName
	}

	-- Local accounts are superseded by domain directory auth.
	state.accounts = {}

	local okRole, roleErr = EnableDomainControllerRole(state, domainId)

	if (!okRole) then
		return false, roleErr or "Domain created but controller role failed."
	end

	-- Refresh logged-in identity as domain admin.
	if (me and domain and domain.accounts[me]) then
		session.loggedIn = ix.cs.BuildSessionIdentity(domain.accounts[me], "domain", domainName)
	end

	if (session.entity and ix.cs.net and ix.cs.net.RefreshMachineLink) then
		ix.cs.net.RefreshMachineLink(state, session.entity)
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)
	ix.cs.machines.SendDomainDirectory(client)

	return true
end

function ix.cs.machines.ShareDomainProgram(client, programId, bShare)
	local session, state, err, domainId = RequireDomainManage(client)

	if (!session) then
		return false, err
	end

	if (!(state.services and state.services.domainController)) then
		return false, "Only the Domain Controller host can publish shared programs."
	end

	programId = tostring(programId or "")

	if (programId == "") then
		return false, "That program cannot be shared."
	end

	if (bShare == false) then
		local ok, unErr = ix.cs.domains.UnshareProgram(domainId, programId)

		if (!ok) then
			return false, unErr
		end

		ix.cs.machines.Persist(session.machineId)
		ix.cs.machines.SendDomainDirectory(client)
		ix.cs.machines.SyncSession(client)

		return true
	end

	local entry = state.installed and state.installed[programId]
	local prog = ix.cs.GetProgram(programId)

	if (!istable(entry) and !prog) then
		return false, "Install the program on this controller before sharing it."
	end

	if (prog and prog.system) then
		return false, "System tools are already available everywhere."
	end

	local meta = {
		name = (istable(entry) and entry.name) or (prog and prog.name) or programId,
		prism = istable(entry) and entry.prism == true or false,
		author = istable(entry) and entry.author or nil,
		size = (istable(entry) and tonumber(entry.size)) or (prog and ix.cs.GetProgramInstallSize(programId)) or 0,
		bytecode = istable(entry) and entry.bytecode or nil
	}

	local ok, shareErr = ix.cs.domains.ShareProgram(domainId, programId, meta)

	if (!ok) then
		return false, shareErr
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SendDomainDirectory(client)
	ix.cs.machines.SyncSession(client)

	return true
end

--- Legacy setup path removed — domains are created by promoting an installed Domain Controller.
function ix.cs.machines.SetupCreateDomain(client, domainName, username, password)
	return false, "Create a standalone machine, install Domain Controller, then promote it from that app."
end

local function SendCmdReply(client, kind, payload)
	if (!IsValid(client)) then
		return
	end

	net.Start("ixCSCmdReply")
		net.WriteString(kind or "")
		net.WriteTable(payload or {})
	net.Send(client)
end

function ix.cs.machines.ListFs(client, path)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, err
	end

	if (!state) then
		return false, "Machine offline."
	end

	EnsureDrives(state)

	local kind, ownerId, fsPath, letter, resolveErr = ResolveFsTarget(session, state, path)

	if (resolveErr) then
		net.Start("ixCSFsList")
			net.WriteString(tostring(path or "/"))
			net.WriteTable({})
		net.Send(client)
		client:Notify(resolveErr)
		return false, resolveErr
	end

	if (kind == "computer") then
		local entries = {
			{
				path = "C:/",
				kind = "drive",
				name = "Local Disk (C:)",
				letter = "C",
				drive = true
			}
		}

		for i = 1, state.drives.count do
			local item = GetDriveItem(state, i)
			local L = DriveLetterForSlot(i)

			entries[#entries + 1] = {
				path = L .. ":/",
				kind = "drive",
				name = item and string.format("3½ Floppy (%s:) — %s", L, (item.GetName and item:GetName()) or "Diskette")
					or string.format("3½ Floppy (%s:) — empty", L),
				letter = L,
				drive = true,
				empty = item == nil
			}
		end

		net.Start("ixCSFsList")
			net.WriteString("Computer")
			net.WriteTable(entries)
		net.Send(client)

		return true
	end

	local requestPath = path

	if (letter and letter != "C") then
		requestPath = letter .. ":" .. (fsPath == "/" and "/" or fsPath)
	elseif (letter == "C") then
		requestPath = "C:" .. (fsPath == "/" and "/" or fsPath)
	else
		requestPath = fsPath
	end

	ix.cs.fs.ListChildren(kind, ownerId, fsPath, function(entries)
		if (!IsValid(client)) then
			return
		end

		-- Prefix child paths with drive letter for Explorer navigation.
		local out = {}

		for _, entry in ipairs(entries or {}) do
			local child = table.Copy(entry)

			if (letter) then
				local suffix = entry.path or "/"
				child.path = letter .. ":" .. suffix
			end

			out[#out + 1] = child
		end

		net.Start("ixCSFsList")
			net.WriteString(requestPath)
			net.WriteTable(out)
		net.Send(client)
	end)

	return true
end

function ix.cs.machines.InsertDiskette(client, itemID, slotIndex)
	-- Allowed at the login / setup gate — no OS session required.
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, "Machine offline."
	end

	if (!state) then
		return false, "Machine offline."
	end

	if (state.isHandheld or state.noFloppy or (tonumber(state.drives and state.drives.count) or 0) < 1) then
		return false, "This terminal has no diskette drive. Transfer software over the network."
	end

	EnsureDrives(state, session.entity)
	slotIndex = math.floor(tonumber(slotIndex) or 1)

	if (slotIndex < 1 or slotIndex > state.drives.count) then
		return false, "Invalid drive bay."
	end

	if (GetDriveItem(state, slotIndex)) then
		return false, "Drive " .. DriveLetterForSlot(slotIndex) .. ": already has a diskette. Eject it first."
	end

	itemID = tonumber(itemID)

	if (!itemID) then
		return false, "Invalid diskette."
	end

	local item = ix.item.instances[itemID]

	if (!item or !item.isCSDiskette) then
		return false, "That is not a diskette."
	end

	local char = client:GetCharacter()
	local inv = char and char:GetInventory()

	if (!inv or item.invID != inv:GetID()) then
		return false, "You must be carrying that diskette."
	end

	-- Park the exact Helix item instance in logical inventory 0 (no world entity).
	local ok, transferErr = item:Transfer(nil, nil, nil, client, false, true)

	if (!ok) then
		return false, isstring(transferErr) and transferErr or "Could not seat the diskette."
	end

	local function finish(volumeId)
		state.drives.slots[slotIndex] = {
			itemID = item:GetID(),
			uniqueID = item.uniqueID,
			label = (item.GetName and item:GetName()) or item.uniqueID,
			volumeId = volumeId,
			skin = item.GetSkin and item:GetSkin() or item.skin
		}

		ix.cs.machines.Persist(session.machineId)
		ix.cs.machines.SyncSession(client)

		if (IsValid(client)) then
			client:Notify(string.format("Inserted into drive %s:.", DriveLetterForSlot(slotIndex)))
		end
	end

	if (ix.cs.volumes and ix.cs.volumes.EnsureItemVolume) then
		ix.cs.volumes.EnsureItemVolume(item, function(volumeId)
			finish(volumeId)
		end)
	else
		finish(item:GetData("csVolumeId"))
	end

	return true
end

function ix.cs.machines.EjectDiskette(client, slotIndex)
	-- Allowed at the login / setup gate — no OS session required.
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, "Machine offline."
	end

	if (!state) then
		return false, "Machine offline."
	end

	if (state.isHandheld or state.noFloppy or (tonumber(state.drives and state.drives.count) or 0) < 1) then
		return false, "This terminal has no diskette drive."
	end

	EnsureDrives(state)
	slotIndex = math.floor(tonumber(slotIndex) or 1)

	if (slotIndex < 1 or slotIndex > state.drives.count) then
		return false, "Invalid drive bay."
	end

	local item, slot = GetDriveItem(state, slotIndex)

	if (!item) then
		return false, "Drive " .. DriveLetterForSlot(slotIndex) .. ": is empty."
	end

	local char = client:GetCharacter()
	local inv = char and char:GetInventory()

	if (!inv) then
		return false, "No inventory."
	end

	-- Return the exact same item instance (all SetData / packages / volume id intact).
	local ok, transferErr = item:Transfer(inv:GetID(), nil, nil, client)

	if (!ok) then
		-- Inventory full — leave it seated so we don't lose the instance.
		return false, isstring(transferErr) and transferErr or "No room in your inventory to eject."
	end

	state.drives.slots[slotIndex] = nil
	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)
	client:Notify(string.format("Ejected from drive %s:.", DriveLetterForSlot(slotIndex)))

	return true
end

function ix.cs.machines.CopyFs(client, fromPath, toPath)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, err
	end

	if (!state) then
		return false, "Machine offline."
	end

	local fromKind, fromOwner, fromFs, _, fromErr = ResolveFsTarget(session, state, fromPath)
	local toKind, toOwner, toFs, toLetter, toErr = ResolveFsTarget(session, state, toPath)

	if (fromErr) then
		return false, fromErr
	end

	if (toErr) then
		return false, toErr
	end

	if (fromKind == "computer" or toKind == "computer") then
		return false, "Cannot copy the Computer root."
	end

	if (fromKind == toKind and fromOwner == toOwner and fromFs == toFs) then
		return false, "Source and destination are the same."
	end

	ix.cs.fs.ReadText(fromKind, fromOwner, fromFs, function(ok, textOrErr, node)
		if (!IsValid(client)) then
			return
		end

		if (!ok) then
			client:Notify(tostring(textOrErr or "Read failed."))
			return
		end

		local data = node and node.data or {}

		if (data.executable or data.prism) then
			client:Notify("Cannot copy binary executables this way. Use install media / packages.")
			return
		end

		local text = tostring(textOrErr or "")

		if (#text > 16000) then
			client:Notify("File too large to copy.")
			return
		end

		local function writeDest()
			ix.cs.fs.WriteText(toKind, toOwner, toFs, text, function(wrote, writeErr)
				if (!IsValid(client)) then
					return
				end

				if (!wrote) then
					client:Notify(tostring(writeErr or "Copy failed."))
					return
				end

				client:Notify("Copied to " .. tostring(toPath))
				-- Refresh Explorer if open on destination parent.
				ix.cs.machines.ListFs(client, toPath)
			end)
		end

		-- Enforce diskette capacity when writing onto a volume.
		if (toKind == "volume") then
			local slotIndex = SlotIndexForLetter(toLetter)
			local item = slotIndex and GetDriveItem(state, slotIndex)

			if (!item) then
				client:Notify("Destination diskette missing.")
				return
			end

			ix.cs.fs.SumFileBytes("volume", toOwner, function(fileUsed)
				local packageUsed = item.GetPackageUsedBytes and item:GetPackageUsedBytes() or 0
				local capacity = item.GetCapacity and item:GetCapacity() or 0
				local free = math.max(0, capacity - packageUsed - (tonumber(fileUsed) or 0))

				if (#text > free) then
					client:Notify(string.format("Diskette full (%s free).", ix.cs.FormatBytes(free)))
					return
				end

				writeDest()
			end)
		else
			writeDest()
		end
	end, {noTruncate = true})

	return true
end

function ix.cs.machines.CmdMkdir(client, path)
	local session, err = RequireLogin(client)

	if (!session) then
		return false, err
	end

	path = ix.cs.fs.NormalizePath(path or "")

	if (path == "/" or path == "") then
		return false, "Invalid path."
	end

	ix.cs.fs.Mkdir("machine", session.machineId, path, function(ok, failReason)
		SendCmdReply(client, "mkdir", {
			ok = ok == true,
			path = path,
			error = failReason
		})
	end)

	return true
end

function ix.cs.machines.CmdDel(client, path)
	local session, err = RequireLogin(client)

	if (!session) then
		return false, err
	end

	path = ix.cs.fs.NormalizePath(path or "")

	ix.cs.fs.DeletePath("machine", session.machineId, path, function(ok, failReason)
		SendCmdReply(client, "del", {
			ok = ok == true,
			path = path,
			error = failReason
		})
	end)

	return true
end

function ix.cs.machines.CmdType(client, path)
	local session, err = RequireLogin(client)

	if (!session) then
		return false, err
	end

	path = ix.cs.fs.NormalizePath(path or "")

	ix.cs.fs.ReadText("machine", session.machineId, path, function(ok, textOrErr)
		SendCmdReply(client, "type", {
			ok = ok == true,
			path = path,
			text = ok and textOrErr or nil,
			error = (!ok) and textOrErr or nil
		})
	end)

	return true
end

function ix.cs.machines.CmdTree(client, path)
	local session, err = RequireLogin(client)

	if (!session) then
		return false, err
	end

	path = ix.cs.fs.NormalizePath(path or "/")
	local lines = {path}
	local pending = 1

	local function finish()
		SendCmdReply(client, "tree", {ok = true, path = path, lines = lines})
	end

	local function walk(at, depth, prefix)
		if (depth > 3) then
			pending = pending - 1
			if (pending <= 0) then finish() end
			return
		end

		ix.cs.fs.ListChildren("machine", session.machineId, at, function(entries)
			table.sort(entries or {}, function(a, b)
				if (a.kind != b.kind) then return a.kind == "dir" end
				return tostring(a.name) < tostring(b.name)
			end)

			for i, entry in ipairs(entries or {}) do
				local last = i == #entries
				local branch = last and "`-- " or "|-- "
				lines[#lines + 1] = prefix .. branch .. entry.name

				if (entry.kind == "dir") then
					pending = pending + 1
					walk(entry.path, depth + 1, prefix .. (last and "    " or "|   "))
				end
			end

			pending = pending - 1
			if (pending <= 0) then finish() end
		end)
	end

	walk(path, 0, "")

	return true
end

function ix.cs.machines.CmdPing(client, target)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, err
	end

	target = string.Trim(tostring(target or ""))

	if (target == "") then
		return false, "Usage: ping <address>"
	end

	local iface = state.net and state.net.interfaces and state.net.interfaces[1]
	local lower = string.lower(target)

	if (lower == "localhost" or lower == string.lower(state.hostname or "")) then
		target = "127.0.0.1"
	elseif (iface and (lower == "gateway" or lower == "gw") and iface.gateway) then
		target = iface.gateway
	end

	local ok, scope, reason = ix.cs.net.CanReach(state, target)
	local replies = {}

	if (ok) then
		local base = (scope == "loopback" and 1) or (scope == "local" and 4) or 28

		for i = 1, 4 do
			replies[#replies + 1] = {
				ok = true,
				bytes = 32,
				timeMs = base + math.random(0, 6) + (i - 1)
			}
		end
	end

	SendCmdReply(client, "ping", {
		ok = ok == true,
		target = target,
		scope = scope,
		error = reason,
		replies = replies
	})

	return true
end

function ix.cs.machines.CmdNetUser(client, username)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, err
	end

	username = string.lower(string.Trim(tostring(username or "")))
	local setup = state.setup or {}
	local users = {}

	if (setup.mode == "domain") then
		if (!SessionMay(session, "users.manage") and !SessionMay(session, "domain.manage")) then
			-- Still allow listing own account.
			local me = session.loggedIn

			SendCmdReply(client, "netuser", {
				ok = true,
				mode = "domain",
				domainName = setup.domainName,
				users = me and {{
					username = me.username,
					roleId = me.roleId,
					roleName = me.roleName,
					isAdmin = me.isAdmin
				}} or {},
				limited = true
			})

			return true
		end

		local directory = ix.cs.domains.GetDirectory(setup.domainId)

		if (!directory) then
			return false, "Domain unavailable."
		end

		for _, user in ipairs(directory.users or {}) do
			if (username == "" or user.username == username) then
				users[#users + 1] = user
			end
		end

		SendCmdReply(client, "netuser", {
			ok = true,
			mode = "domain",
			domainName = directory.name,
			users = users
		})
	else
		for name, account in pairs(state.accounts or {}) do
			if (username == "" or name == username) then
				local roleId = ix.cs.NormalizeRoleId(account.roleId or (account.isAdmin and "admin") or "user")
				local role = ix.cs.GetRole(roleId)

				users[#users + 1] = {
					username = name,
					roleId = roleId,
					roleName = role and role.name or roleId,
					isAdmin = ix.cs.AccountIsAdmin(account)
				}
			end
		end

		table.sort(users, function(a, b)
			return tostring(a.username) < tostring(b.username)
		end)

		SendCmdReply(client, "netuser", {
			ok = true,
			mode = "standalone",
			users = users
		})
	end

	return true
end

local function PrismFsSync(fn)
	local done, a, b = false, nil, nil

	fn(function(ok, errOrText)
		done = true
		a, b = ok, errOrText
	end)

	if (!done) then
		return false, "Filesystem is busy. Try again."
	end

	return a, b
end

local function MakePrismHost(session, state, opts)
	opts = opts or {}
	local programId = isstring(opts.programId) and opts.programId or nil

	-- Headless / background runs still need a machineId for FS resolution.
	session = session or {
		machineId = state.machineId,
		loggedIn = {
			username = "SYSTEM",
			isAdmin = true,
			permissions = {}
		}
	}

	if (!session.machineId) then
		session.machineId = state.machineId
	end

	local function CanPrismWrite(kind, fsPath)
		if (kind == "machine" and (ix.cs.fs.IsProtectedPath(fsPath) or string.StartWith(fsPath, "/System/"))) then
			return false
		end

		return true
	end

	local host = {
		_prismClient = IsValid(opts.client) and opts.client or nil,
		hostname = function()
			return state.hostname or "TERMINAL"
		end,
		clock = function()
			return (ix.date and ix.date.GetHeimatTimeString and ix.date.GetHeimatTimeString()) or "?"
		end,
		read = function(path)
			local kind, ownerId, fsPath, _, resolveErr = ResolveFsTarget(session, state, path)

			if (resolveErr or kind == "computer") then
				return false, resolveErr or "Invalid path."
			end

			return PrismFsSync(function(cb)
				ix.cs.fs.ReadText(kind, ownerId, fsPath, function(ok, textOrErr)
					-- Missing files are empty for PRISM (savegames / first-run load_or_new).
					if (!ok and textOrErr == "File not found.") then
						cb(true, "")
						return
					end

					cb(ok, textOrErr)
				end, {noTruncate = true})
			end)
		end,
		write = function(path, text)
			local kind, ownerId, fsPath, _, resolveErr = ResolveFsTarget(session, state, path)

			if (resolveErr or kind == "computer") then
				return false, resolveErr or "Invalid path."
			end

			if (!CanPrismWrite(kind, fsPath)) then
				return false, "Access denied."
			end

			text = tostring(text or "")
			local newSize = #text

			-- Machine disk budget (shadow counter). Junk writers hit this before the DB does.
			if (kind == "machine") then
				state.storage = state.storage or {
					capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
					used = 0
				}
				local capacity = tonumber(state.storage.capacity) or (ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024))
				local used = tonumber(state.storage.used) or 0
				local free = math.max(0, capacity - used)

				if (newSize > free) then
					return false, "Disk full."
				end
			end

			local ok, err = PrismFsSync(function(cb)
				ix.cs.fs.WriteText(kind, ownerId, fsPath, text, function(wrote, e)
					cb(wrote, e)
				end)
			end)

			if (ok and kind == "machine" and state.storage) then
				-- Conservative: count each write as additive (overwrites may over-count; safer than under-count).
				state.storage.used = math.min(
					tonumber(state.storage.capacity) or (ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024)),
					(tonumber(state.storage.used) or 0) + newSize
				)
			end

			return ok, err
		end,
		service_arm = function(intervalSeconds)
			if (!programId) then
				return false, "service_arm only works from an installed PRISM EXE."
			end

			if (!ix.cs.services or !ix.cs.services.Arm) then
				return false, "Services unavailable."
			end

			local ok, errOrInterval = ix.cs.services.Arm(state, programId, intervalSeconds)

			if (ok) then
				ix.cs.machines.SyncMachineSessions(state.machineId)
			end

			return ok, errOrInterval
		end,
		service_disarm = function()
			if (!programId) then
				return false, "service_disarm only works from an installed PRISM EXE."
			end

			if (!ix.cs.services or !ix.cs.services.Disarm) then
				return false, "Services unavailable."
			end

			local ok, err = ix.cs.services.Disarm(state, programId)

			if (ok) then
				ix.cs.machines.SyncMachineSessions(state.machineId)
			end

			return ok, err
		end,
		service_interval = function()
			if (!programId or !istable(state.prismServices)) then
				return 0
			end

			local job = state.prismServices[programId]

			if (istable(job) and job.enabled) then
				return tonumber(job.interval) or 0
			end

			return 0
		end
	}

	host._prismProgramId = programId

	if (istable(opts.crtEvent)) then
		host._crtEvent = {
			kind = tostring(opts.crtEvent.kind or ""),
			id = string.sub(tostring(opts.crtEvent.id or ""), 1, 32)
		}
	end

	if (ix.cs.apps and ix.cs.apps.ExtendPrismHost) then
		ix.cs.apps.ExtendPrismHost(host, session, state)
	end

	return host
end

--- Unattended EXE tick (no client). Skips per-player rate limit; job interval throttles.
function ix.cs.machines.RunPrismBackground(state, programId)
	if (!istable(state) or !isstring(programId)) then
		return false
	end

	local entry = state.installed and state.installed[programId]

	if (!istable(entry) or !entry.prism or !isstring(entry.bytecode)) then
		return false
	end

	local session = {
		machineId = state.machineId,
		loggedIn = {
			username = "SYSTEM",
			isAdmin = true,
			permissions = {}
		}
	}

	local host = MakePrismHost(session, state, {programId = programId})
	-- nil steamid => no interactive rate bucket (services use their own interval).
	local ok = ix.cs.prism.RunBytecode(entry.bytecode, host, nil)

	return ok == true
end

local function SendPrismClientError(client, err)
	if (!IsValid(client)) then
		return
	end

	net.Start("ixCSPrismResult")
		net.WriteBool(false)
		net.WriteTable({error = tostring(err or "Error."), output = {}})
	net.Send(client)
end

function ix.cs.machines.CompilePrism(client, source, appName, bInstallLocal, bPublishDiskette)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		SendPrismClientError(client, err)
		return false, err
	end

	if (!state or !(state.installed and state.installed.telescope)) then
		SendPrismClientError(client, "Telescope Studio is not installed.")
		return false, "Telescope Studio is not installed."
	end

	local char = client:GetCharacter()
	local author = (char and char:GetName()) or client:Name()
	local pkg, compileErr = ix.cs.prism.Compile(source, {name = appName, author = author})

	if (!pkg) then
		net.Start("ixCSPrismResult")
			net.WriteBool(false)
			net.WriteTable({error = compileErr or "Compile failed.", output = {}})
		net.Send(client)
		return false, compileErr
	end

	local exePath = "/Projects/" .. ix.cs.fs.SanitizeName(pkg.name, pkg.id) .. ".exe"
	-- Marker file for Explorer — bytecode is NOT written into FS payload (kept in package / install record).
	ix.cs.fs.WriteNode("machine", session.machineId, exePath, "file", {
		label = ix.cs.fs.SanitizeName(pkg.name, pkg.id) .. ".exe",
		programId = pkg.id,
		executable = true,
		prism = true,
		size = pkg.installSize,
		note = "PRISM executable (bytecode stored with package / install)."
	})

	local messages = {
		"Compiled " .. pkg.name,
		"id=" .. pkg.id,
		"Source was NOT embedded in the EXE."
	}

	if (bInstallLocal) then
		state.installed = state.installed or {}
		state.storage = state.storage or {
			capacity = ix.cs.DEFAULT_MACHINE_CAPACITY or (32 * 1024 * 1024),
			used = 0
		}

		local existing = state.installed[pkg.id]
		local free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))

		if (existing) then
			state.storage.used = math.max(0, (tonumber(state.storage.used) or 0) - (tonumber(existing.size) or 0))
			free = math.max(0, (tonumber(state.storage.capacity) or 0) - (tonumber(state.storage.used) or 0))
		end

		if (pkg.installSize > free) then
			messages[#messages + 1] = "Local install skipped: not enough disk space."
		else
			state.installed[pkg.id] = {
				installedAt = os.time(),
				size = pkg.installSize,
				prism = true,
				name = pkg.name,
				author = pkg.author,
				bytecode = pkg.bytecode
			}
			state.storage.used = (tonumber(state.storage.used) or 0) + pkg.installSize
			EnsureDesktopShortcut(state, pkg.id)
			ix.cs.fs.InstallPrismProgramFiles(session.machineId, pkg.id, pkg.name, pkg.installSize)
			messages[#messages + 1] = "Installed locally on this machine."
		end
	end

	if (bPublishDiskette) then
		local published = false

		EnsureDrives(state)

		for i = 1, state.drives.count do
			local item = GetDriveItem(state, i)

			if (!item) then
				continue
			end

			local entries = item:GetPackageEntries()
			local used = item:GetPackageUsedBytes()
			local cap = item:GetCapacity()

			if ((used + pkg.installSize) > cap) then
				continue
			end

			-- Replace same id if present; preserve rich PRISM entries.
			local nextEntries = {}

			for _, entry in ipairs(entries) do
				if (entry.id != pkg.id) then
					if (entry.prism and entry.bytecode) then
						nextEntries[#nextEntries + 1] = entry
					else
						nextEntries[#nextEntries + 1] = entry.id
					end
				end
			end

			nextEntries[#nextEntries + 1] = {
				id = pkg.id,
				name = pkg.name,
				author = pkg.author,
				prism = true,
				bytecode = pkg.bytecode,
				installSize = pkg.installSize
			}

			item:SetPackageEntries(nextEntries)
			messages[#messages + 1] = string.format("Published to drive %s: (%s)",
				DriveLetterForSlot(i), (item.GetName and item:GetName()) or "diskette")
			published = true
			break
		end

		if (!published) then
			messages[#messages + 1] = "Publish failed: insert a diskette with free space first."
		end
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	net.Start("ixCSPrismResult")
		net.WriteBool(true)
		net.WriteTable({
			output = messages,
			compiled = true,
			id = pkg.id,
			name = pkg.name,
			path = exePath
		})
	net.Send(client)

	return true
end

function ix.cs.machines.ExecPrismApp(client, programId, crtEvent)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, err
	end

	local entry = state and state.installed and state.installed[programId]

	if (!istable(entry) or !entry.prism or !isstring(entry.bytecode)) then
		return false, "Not a PRISM application."
	end

	crtEvent = istable(crtEvent) and crtEvent or nil
	local isTick = crtEvent and tostring(crtEvent.kind or "") == "tick"
	local sid = client:SteamID64() or client:SteamID()
	local ok, result = ix.cs.prism.RunBytecode(entry.bytecode, MakePrismHost(session, state, {
		programId = programId,
		crtEvent = crtEvent,
		client = client
	}), sid, {tick = isTick})

	-- Tick rejects (cooldown / global budget) stay silent — client keeps presenting.
	if (isTick and istable(result) and result.tickRejected) then
		return true
	end

	if (istable(result)) then
		result.programId = programId
	end

	net.Start("ixCSPrismResult")
		net.WriteBool(ok == true)
		net.WriteTable(result or {})
	net.Send(client)

	return true
end

function ix.cs.machines.RunPrism(client, source, savePath)
	local session, err = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		SendPrismClientError(client, err)
		return false, err
	end

	if (!state) then
		SendPrismClientError(client, "Machine offline.")
		return false, "Machine offline."
	end

	if (!(state.installed and state.installed.telescope)) then
		SendPrismClientError(client, "Telescope Studio is not installed.")
		return false, "Telescope Studio is not installed."
	end

	source = tostring(source or "")
	savePath = isstring(savePath) and savePath or nil

	if (savePath and savePath != "") then
		savePath = ix.cs.fs.NormalizePath(savePath)

		if (!string.find(string.lower(savePath), "%.prm$")) then
			-- allow saving without extension; force .prm
			if (!string.find(savePath, "%.[^/]+$")) then
				savePath = savePath .. ".prm"
			end
		end

		local okWrite, writeErr = PrismFsSync(function(cb)
			ix.cs.fs.WriteText("machine", session.machineId, savePath, source, function(ok, e)
				cb(ok, e)
			end)
		end)

		if (!okWrite) then
			net.Start("ixCSPrismResult")
				net.WriteBool(false)
				net.WriteTable({error = tostring(writeErr or "Could not save."), output = {}})
			net.Send(client)
			return false, writeErr
		end
	end

	local sid = client:SteamID64() or client:SteamID()
	local ok, result = ix.cs.prism.Run(source, MakePrismHost(session, state, {client = client}), sid)

	net.Start("ixCSPrismResult")
		net.WriteBool(ok == true)
		net.WriteTable(result or {})
	net.Send(client)

	return true
end

function ix.cs.machines.SetAudio(client, volume, muted)
	-- Allowed at the login gate — tray volume affects logon / PRISM regardless of sign-in.
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, "No open session."
	end

	if (!state) then
		return false, "Machine offline."
	end

	local audio = ix.cs.audio and ix.cs.audio.EnsureState(state) or {volume = 0.7, muted = false}
	state.audio = audio

	if (volume != nil) then
		audio.volume = math.Clamp(tonumber(volume) or audio.volume, 0, 1)
	end

	if (muted != nil) then
		audio.muted = muted == true
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

function ix.cs.machines.SetHostname(client, hostname)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	hostname = string.upper(string.Trim(tostring(hostname or "")))
	hostname = string.gsub(hostname, "%s+", "-")
	hostname = string.gsub(hostname, "[^%w%-_]", "")

	if (#hostname < 2 or #hostname > 15) then
		return false, "Computer name must be 2–15 letters, numbers, - or _."
	end

	state.hostname = hostname
	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

--- Resolve the logged-in account table (standalone local or domain directory).
local function ClearUaRememberOnAccount(account, uaid)
	if (!istable(account) or !istable(account.uaRemember)) then
		return false
	end

	if (tostring(account.uaRemember.uaid or "") != uaid) then
		return false
	end

	account.uaRemember = nil
	return true
end

--- Drop live UA sessions and persisted UA remember-me tokens for a UAID (password reset).
-- notifyMsg: optional client:Notify string (nil = silent sign-out).
function ix.cs.machines.InvalidateUaSessions(uaid, epoch, notifyMsg)
	uaid = tostring(uaid or "")

	for sid, session in pairs(sessions or {}) do
		if (istable(session.ua) and tostring(session.ua.uaid) == uaid) then
			session.ua = nil

			local client = player.GetBySteamID64(sid) or player.GetBySteamID(sid)

			if (!IsValid(client) and isstring(session.steamid)) then
				client = player.GetBySteamID64(session.steamid) or player.GetBySteamID(session.steamid)
			end

			if (IsValid(client)) then
				ix.cs.machines.SyncSession(client)

				if (isstring(notifyMsg) and notifyMsg != "") then
					client:Notify(notifyMsg)
				end
			end
		end
	end

	-- Wipe remember-me tokens on loaded standalone machines.
	for machineId, state in pairs(shadow) do
		local dirty = false

		for _, account in pairs(state.accounts or {}) do
			if (ClearUaRememberOnAccount(account, uaid)) then
				dirty = true
			end
		end

		if (dirty) then
			ix.cs.machines.Persist(machineId)
		end
	end

	-- Wipe remember-me tokens on domain accounts.
	if (ix.cs.domains and istable(ix.cs.domains.list)) then
		local dirtyDomain = false

		for _, domain in pairs(ix.cs.domains.list) do
			for _, account in pairs(domain.accounts or {}) do
				if (ClearUaRememberOnAccount(account, uaid)) then
					dirtyDomain = true
				end
			end
		end

		if (dirtyDomain and ix.cs.domains._dirty != nil) then
			ix.cs.domains._dirty = true
		end
	end
end

--- Restore UA session from OS-account remember-me if token_epoch still matches.
function ix.cs.machines.TryRestoreUaRemember(client)
	local session = GetSession(client)
	local state = session and shadow[session.machineId]

	if (!session or !state or !session.loggedIn or session.ua) then
		return
	end

	if (!ix.cs.ua or !ix.cs.ua.RestoreRemember) then
		return
	end

	local account = ix.cs.machines.GetSessionAccount(session, state)
	local rem = account and account.uaRemember

	if (!istable(rem) or !isstring(rem.uaid) or rem.uaid == "") then
		return
	end

	ix.cs.ua.RestoreRemember(rem.uaid, tonumber(rem.tokenEpoch) or 0, client, function(ok, propsOrErr)
		if (!IsValid(client)) then
			return
		end

		local sess = GetSession(client)

		if (!sess or sess != session) then
			return
		end

		if (!ok) then
			if (account) then
				account.uaRemember = nil

				if (session.loggedIn and session.loggedIn.mode == "domain") then
					ix.cs.domains._dirty = true
				else
					ix.cs.machines.Persist(session.machineId)
				end
			end

			return
		end

		session.ua = propsOrErr
		session.ua.authenticated = true
		session.ua.tokenEpoch = propsOrErr.tokenEpoch
		ix.cs.machines.SyncSession(client)
	end)
end

function ix.cs.machines.GetSessionAccount(session, state)
	if (!session or !session.loggedIn or !state) then
		return nil
	end

	local username = string.lower(tostring(session.loggedIn.username or ""))

	if (username == "") then
		return nil
	end

	if (session.loggedIn.mode == "domain" and state.setup and state.setup.domainId and ix.cs.domains and ix.cs.domains.Get) then
		local domain = ix.cs.domains.Get(state.setup.domainId)

		return domain and domain.accounts and domain.accounts[username] or nil
	end

	return state.accounts and state.accounts[username] or nil
end

function ix.cs.machines.SetWallpaper(client, wallpaperId)
	local session, authErr = RequireLogin(client)
	local state = session and shadow[session.machineId]

	if (!session) then
		return false, authErr
	end

	if (!state) then
		return false, "Machine offline."
	end

	wallpaperId = ix.cs.NormalizeWallpaperId(wallpaperId)
	local def = ix.cs.GetWallpaperDef(wallpaperId)

	if (!def) then
		return false, "Unknown wallpaper."
	end

	local isAdmin = session.loggedIn and session.loggedIn.isAdmin == true

	if (def.adminOnly and !isAdmin) then
		return false, "Wallpaper unavailable."
	end

	local account = ix.cs.machines.GetSessionAccount(session, state)

	if (!account) then
		return false, "Account unavailable."
	end

	account.wallpaper = wallpaperId

	-- Keep machine field in sync for older clients / login-gate fallbacks.
	state.wallpaper = wallpaperId

	if (session.loggedIn.mode == "domain" and ix.cs.domains) then
		ix.cs.domains._dirty = true
	end

	ix.cs.machines.Persist(session.machineId)
	ix.cs.machines.SyncSession(client)

	return true
end

net.Receive("ixCSAction", function(_, client)
	if (!IsValid(client)) then
		return
	end

	if (!ActionRateAllow(client)) then
		return
	end

	local action = net.ReadString()
	local programId = net.ReadString()

	-- Guard absurd string sizes (GMod caps exist; this is defense-in-depth).
	if (#action > 64 or #programId > 512) then
		return
	end

	if (action == "install") then
		local ok, err = ix.cs.machines.InstallProgram(client, programId)
		if (!ok and err and err != "UAC_REQUIRED") then client:Notify(err) end
	elseif (action == "uninstall") then
		local ok, err = ix.cs.machines.UninstallProgram(client, programId)
		if (!ok and err and err != "UAC_REQUIRED") then client:Notify(err) end
	elseif (action == "service_arm") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.ArmPrismService(client, programId, data.interval or 30)
		if (ok) then
			client:Notify("Background service armed (" .. tostring(err) .. "s).")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "service_disarm") then
		local ok, err = ix.cs.machines.DisarmPrismService(client, programId)
		if (ok) then
			client:Notify("Background service stopped.")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "launch") then
		local ok, err = ix.cs.machines.LaunchProgram(client, programId)
		if (!ok and err and err != "UAC_REQUIRED") then client:Notify(err) end
	elseif (action == "elevate_launch") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local purpose = data.purpose or "launch"
		local ok, err

		if (purpose == "install") then
			ok, err = ix.cs.machines.ElevateAndInstall(client, programId, data.username, data.password)
		elseif (purpose == "domain_install") then
			ok, err = ix.cs.machines.ElevateAndDomainInstall(client, programId, data.username, data.password)
		elseif (purpose == "uninstall") then
			ok, err = ix.cs.machines.ElevateAndUninstall(client, programId, data.username, data.password)
		else
			ok, err = ix.cs.machines.ElevateAndLaunch(client, programId, data.username, data.password)
		end

		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_install") then
		local ok, err = ix.cs.machines.InstallFromDomain(client, programId)
		if (ok) then
			client:Notify(err == "updated" and "Program updated from the domain." or "Program installed from the domain.")
		elseif (err and err != "UAC_REQUIRED") then
			client:Notify(err)
		end
	elseif (action == "create_profile") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.CreateLocalProfile(client, data.username, data.password)
		if (ok) then
			client:Notify("Profile created. You can sign in now.")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "change_password") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.ChangeOwnPassword(client, data.oldPassword, data.newPassword)
		if (ok) then
			client:Notify("Password changed.")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "domain_promote") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.PromoteDomainController(client, data.domain)
		if (ok) then
			client:Notify("Domain controller is online.")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "domain_share") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.ShareDomainProgram(client, data.programId or programId, data.share != false)
		if (ok) then
			client:Notify(data.share == false and "Program removed from the domain catalog." or "Program published to the domain catalog.")
		elseif (err) then
			client:Notify(err)
		end
	elseif (action == "domain_settings") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.DomainSetSettings(client, data)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "set_audio") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetAudio(client, data.volume, data.muted)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_directory") then
		local ok, err = ix.cs.machines.SendDomainDirectory(client)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_user_create") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.DomainUserCreate(client, data.username, data.password, data.roleId, data.mustChangePassword == true)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_user_password") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.DomainUserSetPassword(client, data.username, data.password, data.mustChangePassword)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_user_role") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.DomainUserSetRole(client, data.username, data.roleId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "domain_user_delete") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.DomainUserDelete(client, data.username)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "close_window") then
		ix.cs.machines.CloseWindow(client, programId) -- programId slot reused as windowId
	elseif (action == "window_layout") then
		local raw = net.ReadString()
		local layout = util.JSONToTable(raw or "") or {}
		ix.cs.machines.SetWindowLayout(client, programId, layout) -- programId slot = windowId
	elseif (action == "save_layout") then
		local raw = net.ReadString()
		local layout = util.JSONToTable(raw or "") or {}
		ix.cs.machines.SaveDesktopLayout(client, layout)
	elseif (action == "setup_standalone") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetupStandalone(client, data.username, data.password)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "setup_domain") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetupDomain(client, data.domain, data.username, data.password)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "setup_create_domain") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetupCreateDomain(client, data.domain, data.username, data.password)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "login") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.Login(client, data.username, data.password, data.keepSignedIn == true)

		if (!ok and err) then
			client:Notify(err)
			net.Start("ixCSCmdReply")
				net.WriteString("login_error")
				net.WriteTable({error = err})
			net.Send(client)
		end
	elseif (action == "logout") then
		ix.cs.machines.Logout(client)
	elseif (action == "list_fs") then
		local path = programId != "" and programId or "Computer"
		local ok, err = ix.cs.machines.ListFs(client, path)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "insert_diskette") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.InsertDiskette(client, data.itemID or tonumber(programId), data.slot or 1)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "eject_diskette") then
		local ok, err = ix.cs.machines.EjectDiskette(client, tonumber(programId) or 1)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "fs_copy") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.CopyFs(client, data.from or programId, data.to)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_mkdir") then
		local ok, err = ix.cs.machines.CmdMkdir(client, programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_del") then
		local ok, err = ix.cs.machines.CmdDel(client, programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_type") then
		local ok, err = ix.cs.machines.CmdType(client, programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_tree") then
		local ok, err = ix.cs.machines.CmdTree(client, programId != "" and programId or "/")
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_ping") then
		local ok, err = ix.cs.machines.CmdPing(client, programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "cmd_netuser") then
		local ok, err = ix.cs.machines.CmdNetUser(client, programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "set_hostname") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetHostname(client, data.hostname or programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "set_wallpaper") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.SetWallpaper(client, data.wallpaper or programId)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "prism_run") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.RunPrism(client, data.source, data.path)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "prism_compile") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local ok, err = ix.cs.machines.CompilePrism(client, data.source, data.name, data.install == true, data.publish == true)
		if (!ok and err) then client:Notify(err) end
	elseif (action == "prism_exec") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local crtEvent = nil

		if (isstring(data.eventKind) and data.eventKind != "") then
			crtEvent = {
				kind = string.sub(tostring(data.eventKind), 1, 16),
				id = string.sub(tostring(data.eventId or ""), 1, 32),
				key = string.sub(tostring(data.key or data.eventId or ""), 1, 32),
				dt = math.Clamp(tonumber(data.dt) or 0, 0, 1),
				mx = math.floor(tonumber(data.mx) or 0),
				my = math.floor(tonumber(data.my) or 0)
			}
		end

		local ok, err = ix.cs.machines.ExecPrismApp(client, programId, crtEvent)
		if (!ok and err and (!(crtEvent and crtEvent.kind == "tick"))) then
			client:Notify(err)
		end
	elseif (action == "prism_save") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local session = RequireLogin(client)
		local path = ix.cs.fs.NormalizePath(data.path or "/Projects/main.prm")
		local source = tostring(data.source or "")

		if (!session) then
			client:Notify("Log in first.")
			SendPrismClientError(client, "Log in first.")
		elseif (#source > ((ix.cs.prism.LIMITS and ix.cs.prism.LIMITS.maxSourceChars) or 12000)) then
			client:Notify("Source exceeds size limit.")
			SendPrismClientError(client, "Source exceeds size limit.")
		elseif (ix.cs.fs.IsProtectedPath(path) or string.StartWith(path, "/System/")) then
			client:Notify("Access denied.")
			SendPrismClientError(client, "Access denied.")
		else
			if (!string.find(path, "%.[^/]+$")) then
				path = path .. ".prm"
			end

			ix.cs.fs.WriteText("machine", session.machineId, path, source, function(ok)
				net.Start("ixCSPrismResult")
					net.WriteBool(ok == true)
					net.WriteTable({
						output = {ok and ("Saved " .. path) or "Save failed."},
						error = (!ok) and "Save failed." or nil,
						saved = ok == true
					})
				net.Send(client)
			end)
		end
	elseif (action == "prism_load") then
		local session = RequireLogin(client)
		local state = session and shadow[session.machineId]

		if (!session) then
			client:Notify("Log in first.")
			SendPrismClientError(client, "Log in first.")
		elseif (!state) then
			client:Notify("Machine offline.")
			SendPrismClientError(client, "Machine offline.")
		else
			local kind, ownerId, fsPath, _, resolveErr = ResolveFsTarget(session, state, programId != "" and programId or "C:/Projects/main.prm")

			if (resolveErr or kind == "computer") then
				local msg = resolveErr or "Invalid path."
				client:Notify(msg)
				SendPrismClientError(client, msg)
			else
				ix.cs.fs.ReadText(kind, ownerId, fsPath, function(ok, textOrErr)
					local source = ok and textOrErr or nil

					if (ok and isstring(source) and #source > ((ix.cs.prism.LIMITS and ix.cs.prism.LIMITS.maxSourceChars) or 12000)) then
						source = string.sub(source, 1, (ix.cs.prism.LIMITS and ix.cs.prism.LIMITS.maxSourceChars) or 12000)
					end

					net.Start("ixCSPrismResult")
						net.WriteBool(ok == true)
						net.WriteTable({
							load = true,
							path = programId,
							source = source,
							error = (!ok) and tostring(textOrErr) or nil,
							output = ok and {"Loaded " .. tostring(programId)} or {}
						})
					net.Send(client)
				end, {noTruncate = true})
			end
		end
	elseif (action == "app") then
		local raw = net.ReadString()
		local data = util.JSONToTable(raw or "") or {}
		local session, err = RequireLogin(client)
		local state = session and shadow[session.machineId]
		local appAction = tostring(data.action or programId or "")

		if (!session) then
			client:Notify(err or "Log in first.")
		elseif (!state) then
			client:Notify("Machine offline.")
		elseif (!ix.cs.apps or !ix.cs.apps.Handle) then
			-- Hot-reload / partial load can leave the apps table empty; try once more.
			local plug = ix.plugin.Get("havenscomputerscience")
			local base = plug and plug.folder

			if (SERVER and isstring(base) and base != "") then
				pcall(function()
					ix.util.Include(base .. "/libs/sv_apps.lua", "server")
				end)
			end

			if (!ix.cs.apps or !ix.cs.apps.Handle) then
				client:Notify("Apps unavailable — Haven CS sv_apps failed to load (check server console).")
			else
				local handled = ix.cs.apps.Handle(client, session, state, appAction, data)

				if (!handled) then
					client:Notify("Unknown app action: " .. tostring(appAction))
				end
			end
		else
			local handled = ix.cs.apps.Handle(client, session, state, appAction, data)

			if (!handled) then
				client:Notify("Unknown app action: " .. tostring(appAction))
			end
		end
	end
end)

local function CloseSession(client, bSilent)
	local sid = SteamID(client)

	if (!sid) then
		return
	end

	local session = sessions[sid]

	if (!session) then
		return
	end

	local ent = session.entity

	if (IsValid(ent) and entityUsers[ent:EntIndex()] == client) then
		entityUsers[ent:EntIndex()] = nil
	end

	if (session.itemID and itemUsers[session.itemID] == client) then
		itemUsers[session.itemID] = nil
	end

	sessions[sid] = nil

	if (session.machineId) then
		ix.cs.machines.Persist(session.machineId)
	end

	if (!bSilent and IsValid(client)) then
		net.Start("ixCSCloseDesktop")
		net.Send(client)
	end
end

function ix.cs.machines.OpenForHandheld(client, item)
	if (!IsValid(client) or !istable(item) or !item.isCSHandheld) then
		return false, "Invalid terminal."
	end

	if (!ix.cs.machines.CanAccessHandheld(client, item)) then
		return false, "You cannot reach that terminal."
	end

	local machineId = item.EnsureMachineId and item:EnsureMachineId() or item:GetData("csMachineId")

	if (!isstring(machineId) or machineId == "") then
		return false, "Terminal identity missing."
	end

	local busy = itemUsers[item:GetID()]

	if (IsValid(busy) and busy != client) then
		return false, "Someone is already using this terminal."
	end

	CloseSession(client, true)

	ix.cs.machines.BindHandheldItem(item, machineId)

	ix.cs.machines.Ensure(machineId, function(state)
		if (!IsValid(client) or !istable(item)) then
			return
		end

		state.isHandheld = true
		state.noFloppy = true
		state.itemID = item:GetID()
		EnsureDrives(state)
		ix.cs.machines.RefreshHandheldLink(state)

		local worldEnt = IsValid(item.entity) and item.entity or FindIxItemEntity(item:GetID())

		local session = {
			machineId = machineId,
			entity = worldEnt,
			itemID = item:GetID(),
			handheld = true,
			openedAt = CurTime()
		}
		sessions[SteamID(client)] = session
		itemUsers[item:GetID()] = client

		TryApplyRememberedLogin(session, state, client)
		ix.cs.machines.TryRestoreUaRemember(client)

		net.Start("ixCSOpenDesktop")
			net.WriteEntity(IsValid(worldEnt) and worldEnt or NULL)
			net.WriteTable(BuildSessionView(state, client))
		net.Send(client)
	end)

	return true
end

function ix.cs.machines.OpenFor(client, entity)
	if (!IsValid(client) or !IsValid(entity)) then
		return
	end

	local className = entity:GetClass()

	if (className != "ix_haven_desktop_computer" and className != "ix_haven_server_rack") then
		return
	end

	if (client:GetPos():DistToSqr(entity:GetPos()) > (USE_DISTANCE * USE_DISTANCE)) then
		return
	end

	if (ix.cs.infra and ix.cs.infra.RestoreSticky) then
		ix.cs.infra.RestoreSticky(entity)
	end

	local machineId = entity:GetMachineID()

	if (!isstring(machineId) or machineId == "") then
		machineId = ix.cs.NewID("m")
		entity:SetMachineID(machineId)
	end

	if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
		ix.cs.infra.CaptureSticky(entity)
	end

	-- One operator per machine for now (expand to multi-seat later).
	local busy = entityUsers[entity:EntIndex()]

	if (IsValid(busy) and busy != client) then
		client:Notify("Someone is already using this computer.")
		return
	end

	-- Drop any previous session this player held.
	CloseSession(client, true)

	ix.cs.machines.Ensure(machineId, function(state)
		if (!IsValid(client) or !IsValid(entity)) then
			return
		end

		if (ix.cs.net and ix.cs.net.RefreshMachineLink) then
			ix.cs.net.RefreshMachineLink(state, entity)
		end

		-- Desktop = 1 floppy bay; server racks keep a higher bay count if already set.
		EnsureDrives(state, entity)

		if (entity:GetClass() == "ix_haven_desktop_computer") then
			state.drives.count = 1
		elseif (entity:GetClass() == "ix_haven_server_rack" and (tonumber(state.drives.count) or 1) < 2) then
			state.drives.count = 4
		end

		local session = {
			machineId = machineId,
			entity = entity,
			openedAt = CurTime()
		}
		sessions[SteamID(client)] = session
		entityUsers[entity:EntIndex()] = client

		TryApplyRememberedLogin(session, state, client)
		ix.cs.machines.TryRestoreUaRemember(client)

		net.Start("ixCSOpenDesktop")
			net.WriteEntity(entity)
			net.WriteTable(BuildSessionView(state, client))
		net.Send(client)
	end)
end

function ix.cs.machines.SyncSession(client)
	local sid = SteamID(client)
	local session = sid and sessions[sid]

	if (!session) then
		return
	end

	local state = shadow[session.machineId]

	if (!state) then
		return
	end

	net.Start("ixCSSessionSync")
		net.WriteTable(BuildSessionView(state, client))
	net.Send(client)
end

function ix.cs.machines.SyncMachineSessions(machineId)
	if (!isstring(machineId)) then
		return
	end

	for sid, session in pairs(sessions) do
		if (session.machineId == machineId) then
			local client = player.GetBySteamID64(sid)

			if (IsValid(client)) then
				ix.cs.machines.SyncSession(client)
			end
		end
	end
end

net.Receive("ixCSCloseDesktop", function(_, client)
	CloseSession(client, true)
end)

-- Only tick active sessions (shadowing: idle PCs cost nothing).
hook.Add("Think", "ixCSSessionWatch", function()
	for sid, session in pairs(sessions) do
		local client = player.GetBySteamID64(sid)

		if (!IsValid(client)) then
			sessions[sid] = nil
			continue
		end

		if (session.handheld) then
			local item = session.itemID and ix.item.instances[session.itemID]

			if (!item or !ix.cs.machines.CanAccessHandheld(client, item)) then
				CloseSession(client)
				continue
			end

			-- Floor / world PDA: stay near the prop. Inventory PDA: no distance gate.
			local worldEnt = IsValid(item.entity) and item.entity or FindIxItemEntity(item:GetID())

			if (IsValid(worldEnt)) then
				session.entity = worldEnt

				if (client:GetPos():DistToSqr(worldEnt:GetPos()) > (SESSION_MAX_DIST * SESSION_MAX_DIST)) then
					CloseSession(client)
				end
			else
				session.entity = nil
			end

			continue
		end

		if (!IsValid(session.entity)) then
			CloseSession(client)
			continue
		end

		if (client:GetPos():DistToSqr(session.entity:GetPos()) > (SESSION_MAX_DIST * SESSION_MAX_DIST)) then
			CloseSession(client)
		end
	end
end)

hook.Add("PlayerDisconnected", "ixCSSessionCleanup", function(client)
	CloseSession(client, true)
end)

-- Terminal-UI keystrokes only (Drei-Sterne-OS desktop). Never real keyboard hooks.
net.Receive("ixCSTerminalInput", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local kind = net.ReadString()
	local payload = net.ReadString()

	if (#kind > 16 or #payload > 128) then
		return
	end

	local session = GetSession(client)

	if (!session or !session.machineId) then
		return
	end

	local state = shadow[session.machineId]

	if (!state or !ix.cs.apps) then
		return
	end

	if (kind == "key" and ix.cs.apps.AgentAppendKey) then
		ix.cs.apps.AgentAppendKey(state, payload)
	elseif (kind == "action" and ix.cs.apps.AgentRecordAction) then
		local actKind, detail = string.match(payload, "^([^|]+)|?(.*)$")
		ix.cs.apps.AgentRecordAction(state, actKind or "ui", detail or "")
	end
end)

function ix.cs.machines.SaveWorldEntities(plugin)
	local data = {}

	for _, ent in ipairs(ents.FindByClass("ix_haven_desktop_computer")) do
		local machineId = ent:GetMachineID()

		if (isstring(machineId) and machineId != "") then
			ix.cs.machines.Persist(machineId)
		end

		data[#data + 1] = {
			pos = ent:GetPos(),
			ang = ent:GetAngles(),
			machineId = machineId
		}
	end

	plugin:SetData(data)
end

function ix.cs.machines.LoadWorldEntities(plugin)
	local data = plugin:GetData()

	if (!istable(data)) then
		return
	end

	for _, row in ipairs(data) do
		local ent = ents.Create("ix_haven_desktop_computer")

		if (!IsValid(ent)) then
			continue
		end

		ent:SetPos(row.pos)
		ent:SetAngles(row.ang)
		ent:Spawn()
		ent:Activate()

		if (isstring(row.machineId) and row.machineId != "") then
			ent:SetMachineID(row.machineId)
			ix.cs.machines.Ensure(row.machineId)
		end
	end
end
