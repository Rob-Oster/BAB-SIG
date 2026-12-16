--[[
	World persistence for Haven CS entities (desktops + wireless infra).
	Pattern mirrors mnhrsuitrack: full visual state, frozen physics, IDs,
	debounced saves on spawn/remove/freeze/shutdown.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.infra = ix.cs.infra or {}

local SAVE_CLASSES = {
	"ix_haven_desktop_computer",
	"ix_haven_server_rack",
	"ix_haven_wireless_router",
	"ix_haven_access_point",
	"ix_haven_radio_repeater",
	"ix_haven_bncd",
	"ix_haven_storage_controller"
}

local saveQueued = false

local function QueueSave()
	if (saveQueued or ix.shuttingDown) then
		return
	end

	saveQueued = true

	timer.Create("ixCSInfraSaveDebounce", 0.75, 1, function()
		saveQueued = false
		local plugin = ix.plugin.Get("havenscomputerscience")

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end
	end)
end

function ix.cs.infra.QueueSave()
	QueueSave()
end

--- Lua-side sticky state survives entity script lua_refresh (NetworkVars often reset).
function ix.cs.infra.CaptureSticky(ent)
	if (!IsValid(ent)) then
		return
	end

	local s = ent.ixCSSticky or {}
	ent.ixCSSticky = s

	if (ent.GetMachineID) then
		local id = ent:GetMachineID()
		if (isstring(id) and id != "") then
			s.machineId = id
		end
	end

	if (ent.GetNetworkID) then
		local id = ent:GetNetworkID()
		if (isstring(id) and id != "") then
			s.networkId = id
		end
	end

	if (ent.GetSSID) then
		local ssid = ent:GetSSID()
		if (isstring(ssid) and ssid != "") then
			s.ssid = ssid
		end
	end

	if (ent.GetUnitTag) then
		local tag = ent:GetUnitTag()
		if (isstring(tag) and tag != "") then
			s.unitTag = tag
		end
	end

	if (ent.GetRadioRange) then
		local range = tonumber(ent:GetRadioRange()) or 0
		if (range > 0) then
			s.radioRange = range
		end
	end

	if (ent.GetOnline) then
		s.online = ent:GetOnline() == true
	end

	if (ent.GetControllerID) then
		local id = ent:GetControllerID()
		if (isstring(id) and id != "") then
			s.controllerId = id
		end
	end

	if (ent.GetPairingMode) then
		s.pairingMode = ent:GetPairingMode() == true
	end

	if (istable(ent.ixCSMePasswords)) then
		s.mePasswords = ent.ixCSMePasswords
	end

	if (istable(ent.ixCSMePairedMacs)) then
		s.mePairedMacs = ent.ixCSMePairedMacs
	end

	if (istable(ent.ixCSMeAuthorized)) then
		s.meAuthorized = ent.ixCSMeAuthorized
	end
end

--- Restore sticky fields onto NetworkVars. Returns true if any sticky data existed.
function ix.cs.infra.RestoreSticky(ent)
	if (!IsValid(ent) or !istable(ent.ixCSSticky)) then
		return false
	end

	local s = ent.ixCSSticky
	local restored = false

	if (isstring(s.machineId) and s.machineId != "" and ent.SetMachineID) then
		ent:SetMachineID(s.machineId)
		restored = true
	end

	if (isstring(s.networkId) and s.networkId != "" and ent.SetNetworkID) then
		ent:SetNetworkID(s.networkId)
		restored = true
	end

	if (isstring(s.ssid) and s.ssid != "" and ent.SetSSID) then
		ent:SetSSID(s.ssid)
		restored = true
	end

	if (isstring(s.unitTag) and s.unitTag != "" and ent.SetUnitTag) then
		ent:SetUnitTag(s.unitTag)
		restored = true
	end

	if (tonumber(s.radioRange) and tonumber(s.radioRange) > 0 and ent.SetRadioRange) then
		ent:SetRadioRange(tonumber(s.radioRange))
		restored = true
	end

	if (s.online != nil and ent.SetOnline) then
		ent:SetOnline(s.online == true)
		restored = true
	end

	if (isstring(s.controllerId) and s.controllerId != "" and ent.SetControllerID) then
		ent:SetControllerID(s.controllerId)
		restored = true
	end

	if (s.pairingMode != nil and ent.SetPairingMode) then
		ent:SetPairingMode(s.pairingMode == true)
		restored = true
	end

	if (istable(s.mePasswords)) then
		ent.ixCSMePasswords = s.mePasswords
		restored = true
	end

	if (istable(s.mePairedMacs)) then
		ent.ixCSMePairedMacs = s.mePairedMacs
		restored = true
	end

	if (istable(s.meAuthorized)) then
		ent.ixCSMeAuthorized = s.meAuthorized
		restored = true
	end

	return restored
end

local function SerializeVisual(ent)
	local bodygroups = {}

	for _, group in ipairs(ent:GetBodyGroups() or {}) do
		bodygroups[tostring(group.id)] = ent:GetBodygroup(group.id)
	end

	local clr = ent:GetColor()
	local phys = ent:GetPhysicsObject()

	return {
		model = ent:GetModel(),
		skin = ent:GetSkin() or 0,
		color = {
			r = clr and clr.r or 255,
			g = clr and clr.g or 255,
			b = clr and clr.b or 255,
			a = clr and clr.a or 255
		},
		material = ent:GetMaterial() or "",
		bodygroups = bodygroups,
		isFrozen = IsValid(phys) and !phys:IsMoveable() or false
	}
end

local function ApplyVisual(ent, row)
	if (!IsValid(ent) or !istable(row)) then
		return
	end

	if (isstring(row.model) and row.model != "" and row.model != ent:GetModel()) then
		ent:SetModel(row.model)
		ent:PhysicsInit(SOLID_VPHYSICS)
		ent:SetSolid(SOLID_VPHYSICS)
		ent:SetMoveType(MOVETYPE_VPHYSICS)
	end

	ent:SetSkin(tonumber(row.skin) or 0)
	ent:SetMaterial(isstring(row.material) and row.material or "")

	local clr = row.color or {}
	ent:SetColor(Color(
		tonumber(clr.r) or 255,
		tonumber(clr.g) or 255,
		tonumber(clr.b) or 255,
		tonumber(clr.a) or 255
	))

	local groups = istable(row.bodygroups) and row.bodygroups or {}

	for i = 0, (ent:GetNumBodyGroups() or 1) - 1 do
		local value = groups[tostring(i)]

		if (value == nil) then
			value = groups[i]
		end

		ent:SetBodygroup(i, tonumber(value) or 0)
	end

	local phys = ent:GetPhysicsObject()

	if (IsValid(phys)) then
		local frozen = row.isFrozen != false
		phys:EnableMotion(!frozen)

		if (frozen) then
			phys:Sleep()
		else
			phys:Wake()
		end
	end
end

function ix.cs.infra.SerializeEntity(ent)
	if (!IsValid(ent)) then
		return nil
	end

	local visual = SerializeVisual(ent)
	local row = {
		class = ent:GetClass(),
		pos = {x = ent:GetPos().x, y = ent:GetPos().y, z = ent:GetPos().z},
		ang = {p = ent:GetAngles().p, y = ent:GetAngles().y, r = ent:GetAngles().r},
		model = visual.model,
		skin = visual.skin,
		color = visual.color,
		material = visual.material,
		bodygroups = visual.bodygroups,
		isFrozen = visual.isFrozen,
		map = game.GetMap()
	}

	-- Prefer live NetworkVars; fall back to sticky (lua_refresh can clear NW strings).
	local sticky = istable(ent.ixCSSticky) and ent.ixCSSticky or {}

	if (ent.GetMachineID) then
		row.machineId = ent:GetMachineID()
		if (!isstring(row.machineId) or row.machineId == "") then
			row.machineId = sticky.machineId
		end

		-- Helix data-file backup of durable OS state (survives DB table misses).
		-- SaveWorld refreshes this after Ensure so cold machines get a full snapshot.
		if (isstring(row.machineId) and row.machineId != "" and ix.cs.machines and ix.cs.machines.BuildSnapshot) then
			row.machineState = ix.cs.machines.BuildSnapshot(row.machineId)
		end
	end

	if (ent.GetNetworkID) then
		row.networkId = ent:GetNetworkID()
		if (!isstring(row.networkId) or row.networkId == "") then
			row.networkId = sticky.networkId
		end
	end

	if (ent.GetSSID) then
		row.ssid = ent:GetSSID()
		if (!isstring(row.ssid) or row.ssid == "") then
			row.ssid = sticky.ssid
		end
	end

	if (ent.GetRadioRange) then
		row.radioRange = ent:GetRadioRange()
		if ((tonumber(row.radioRange) or 0) <= 0 and tonumber(sticky.radioRange)) then
			row.radioRange = sticky.radioRange
		end
	end

	if (ent.GetUnitTag) then
		row.unitTag = ent:GetUnitTag()
		if (!isstring(row.unitTag) or row.unitTag == "") then
			row.unitTag = sticky.unitTag
		end
	end

	if (ent.GetOnline) then
		-- Sticky wins: Bool NetworkVars often reset to false/true defaults on lua_refresh.
		if (sticky.online != nil) then
			row.online = sticky.online == true
		else
			row.online = ent:GetOnline() == true
		end
	end

	if (ent.GetControllerID) then
		row.controllerId = ent:GetControllerID()
		if (!isstring(row.controllerId) or row.controllerId == "") then
			row.controllerId = sticky.controllerId
		end
	end

	if (ent.GetPairingMode) then
		if (sticky.pairingMode != nil) then
			row.pairingMode = sticky.pairingMode == true
		else
			row.pairingMode = ent:GetPairingMode() == true
		end
	end

	if (ent:GetClass() == "ix_haven_storage_controller") then
		row.mePasswords = istable(ent.ixCSMePasswords) and ent.ixCSMePasswords or (sticky.mePasswords or {})
		row.mePairedMacs = istable(ent.ixCSMePairedMacs) and ent.ixCSMePairedMacs or (sticky.mePairedMacs or {})
		row.meAuthorized = istable(ent.ixCSMeAuthorized) and ent.ixCSMeAuthorized or (sticky.meAuthorized or {})
	end

	ix.cs.infra.CaptureSticky(ent)

	return row
end

local function PosFromRow(row)
	if (istable(row.pos) and row.pos.x) then
		return Vector(tonumber(row.pos.x) or 0, tonumber(row.pos.y) or 0, tonumber(row.pos.z) or 0)
	end

	if (isvector(row.pos)) then
		return row.pos
	end

	return vector_origin
end

local function AngFromRow(row)
	if (istable(row.ang) and row.ang.p != nil) then
		return Angle(tonumber(row.ang.p) or 0, tonumber(row.ang.y) or 0, tonumber(row.ang.r) or 0)
	end

	if (isangle(row.ang)) then
		return row.ang
	end

	return angle_zero
end

function ix.cs.infra.SaveWorld(plugin)
	local data = {
		version = 3,
		map = game.GetMap(),
		entities = {},
		domains = (ix.cs.domains and ix.cs.domains.Export and ix.cs.domains.Export()) or {}
	}

	local function finishSave()
		for _, className in ipairs(SAVE_CLASSES) do
			for _, ent in ipairs(ents.FindByClass(className)) do
				local row = ix.cs.infra.SerializeEntity(ent)

				if (row) then
					-- Skip broken rows that would mint a new machine on next LoadData.
					if (ent.GetMachineID and (!isstring(row.machineId) or row.machineId == "")) then
						continue
					end

					if (row.machineId and row.machineId != "" and ix.cs.machines and ix.cs.machines.Persist) then
						ix.cs.machines.Persist(row.machineId)
						-- Refresh snapshot after Ensure/Persist so Helix data file has OS state.
						if (ix.cs.machines.BuildSnapshot) then
							row.machineState = ix.cs.machines.BuildSnapshot(row.machineId)
						end
					end

					data.entities[#data.entities + 1] = row
				end
			end
		end

		data.domains = (ix.cs.domains and ix.cs.domains.Export and ix.cs.domains.Export()) or {}
		data.meMonitors = (ix.cs.me and ix.cs.me.ExportMonitors and ix.cs.me.ExportMonitors()) or {}
		plugin:SetData(data)
	end

	-- Make sure DB tables exist, load cold machines into shadow, then flush + snapshot.
	local function afterTables()
		local pending = 0
		local machineIds = {}

		for _, className in ipairs({"ix_haven_desktop_computer", "ix_haven_server_rack"}) do
			for _, ent in ipairs(ents.FindByClass(className)) do
				local id = ent.GetMachineID and ent:GetMachineID() or ""

				if ((!isstring(id) or id == "") and istable(ent.ixCSSticky)) then
					id = ent.ixCSSticky.machineId or ""
				end

				if (isstring(id) and id != "" and !machineIds[id]) then
					machineIds[id] = true
					pending = pending + 1
				end
			end
		end

		if (pending == 0) then
			if (ix.cs.machines and ix.cs.machines.PersistAll) then
				ix.cs.machines.PersistAll()
			end

			finishSave()
			return
		end

		for machineId in pairs(machineIds) do
			ix.cs.machines.Ensure(machineId, function()
				pending = pending - 1

				if (pending <= 0) then
					if (ix.cs.machines and ix.cs.machines.PersistAll) then
						ix.cs.machines.PersistAll()
					end

					finishSave()
				end
			end)
		end
	end

	if (ix.cs.storage and ix.cs.storage.WithTables) then
		ix.cs.storage.WithTables(function()
			afterTables()
		end)
	else
		afterTables()
	end
end

function ix.cs.infra.LoadWorld(plugin)
	local raw = plugin:GetData()

	if (!istable(raw)) then
		return
	end

	-- Support legacy flat array and v2/v3 {entities=...}.
	local list = raw.entities or raw

	if (!istable(list)) then
		return
	end

	if (isstring(raw.map) and raw.map != "" and raw.map != game.GetMap()) then
		-- Wrong map snapshot — ignore rather than litter the wrong level.
		return
	end

	if (istable(raw.domains) and ix.cs.domains and ix.cs.domains.Import) then
		ix.cs.domains.Import(raw.domains)
	end

	local pendingMonitors = istable(raw.meMonitors) and raw.meMonitors or {}

	local function spawnAll()
		-- Dedupe: skip saved rows that duplicate a live entity (map-placed or
		-- previously loaded) so repeated LoadWorld calls stay idempotent.
		local existing = {}

		for _, className in ipairs(SAVE_CLASSES) do
			existing[className] = {}

			for _, ent in ipairs(ents.FindByClass(className)) do
				if (IsValid(ent)) then
					existing[className][#existing[className] + 1] = ent:GetPos()
				end
			end
		end

		local function isDuplicate(className, pos)
			for _, p in ipairs(existing[className] or {}) do
				if (p:DistToSqr(pos) < 256) then
					return true
				end
			end

			return false
		end

		for _, row in ipairs(list) do
			if (!isstring(row.class) or row.class == "") then
				continue
			end

			local pos = PosFromRow(row)

			if (!isvector(pos) or isDuplicate(row.class, pos)) then
				continue
			end

			local ent = ents.Create(row.class)

			if (!IsValid(ent)) then
				continue
			end

			existing[row.class] = existing[row.class] or {}
			existing[row.class][#existing[row.class] + 1] = pos

			ent:SetPos(pos)
			ent:SetAngles(AngFromRow(row))
			ent._ixCSPendingLoad = row
			ent:Spawn()
			ent:Activate()
			ent._ixCSPendingLoad = nil

			ApplyVisual(ent, row)

			if (ent.ApplySavedRow) then
				ent:ApplySavedRow(row)
			else
				if (isstring(row.machineId) and row.machineId != "" and ent.SetMachineID) then
					ent:SetMachineID(row.machineId)

					if (ix.cs.machines and ix.cs.machines.Ensure) then
						ix.cs.machines.Ensure(row.machineId, nil, row.machineState)
					end
				end

				if (isstring(row.networkId) and row.networkId != "" and ent.SetNetworkID) then
					ent:SetNetworkID(row.networkId)
				end

				if (isstring(row.ssid) and row.ssid != "" and ent.SetSSID) then
					ent:SetSSID(row.ssid)
				end

				if (tonumber(row.radioRange) and ent.SetRadioRange) then
					ent:SetRadioRange(tonumber(row.radioRange))
				end

				if (row.online != nil and ent.SetOnline) then
					ent:SetOnline(row.online != false)
				end
			end

			if (ix.cs.infra.CaptureSticky) then
				ix.cs.infra.CaptureSticky(ent)
			end
		end

		-- Containers load from containersplus — reapply monitors after a short delay.
		timer.Simple(2, function()
			if (ix.cs.me and ix.cs.me.ImportMonitors) then
				ix.cs.me.ImportMonitors(pendingMonitors)
			end
		end)
	end

	if (ix.cs.storage and ix.cs.storage.WithTables) then
		ix.cs.storage.WithTables(function()
			spawnAll()
		end)
	else
		spawnAll()
	end
end

hook.Add("ShutDown", "ixCSInfraSave", function()
	local plugin = ix.plugin.Get("havenscomputerscience")

	if (plugin and plugin.SaveData) then
		plugin:SaveData()
	end
end)

hook.Add("OnPhysgunFreeze", "ixCSInfraSaveFreeze", function(_, _, ent, _)
	if (!IsValid(ent)) then
		return
	end

	for _, className in ipairs(SAVE_CLASSES) do
		if (ent:GetClass() == className) then
			QueueSave()
			return
		end
	end
end)

hook.Add("PhysgunDrop", "ixCSInfraSaveDrop", function(_, ent)
	if (!IsValid(ent)) then
		return
	end

	for _, className in ipairs(SAVE_CLASSES) do
		if (ent:GetClass() == className) then
			QueueSave()
			return
		end
	end
end)

----------------------------------------------------------------
-- Storage network (ME) — server logic lives here to avoid new libs
----------------------------------------------------------------

util.AddNetworkString("ixCSMeController")
util.AddNetworkString("ixCSMeAttached")

ix.cs.me = ix.cs.me or {}

local function MeQueueSave()
	QueueSave()
end

local function SyncMonitorNW(ent)
	if (!IsValid(ent)) then
		return
	end

	local list = ent.ixCSMeMonitors or {}
	ent:SetNWBool("ixCSMeHasMonitor", #list > 0)
end

function ix.cs.me.ExportMonitors()
	local out = {}

	for className in pairs(ix.cs.me.CONTAINER_CLASSES or {}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (!IsValid(ent) or !istable(ent.ixCSMeMonitors) or #ent.ixCSMeMonitors == 0) then
				continue
			end

			local inv = ent.GetInventory and ent:GetInventory()
			local invID = inv and inv.GetID and inv:GetID()

			if (!invID) then
				continue
			end

			out[tostring(invID)] = table.Copy(ent.ixCSMeMonitors)
		end
	end

	return out
end

function ix.cs.me.ImportMonitors(blob)
	if (!istable(blob)) then
		return
	end

	for className in pairs(ix.cs.me.CONTAINER_CLASSES or {}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (!IsValid(ent)) then
				continue
			end

			local inv = ent.GetInventory and ent:GetInventory()
			local invID = inv and inv.GetID and inv:GetID()
			local key = invID and tostring(invID)

			if (key and istable(blob[key])) then
				ent.ixCSMeMonitors = table.Copy(blob[key])
				SyncMonitorNW(ent)
			end
		end
	end
end

function ix.cs.me.FindMonitorByMac(mac)
	mac = ix.cs.me.NormalizeMac(mac)

	if (mac == "") then
		return nil
	end

	for className in pairs(ix.cs.me.CONTAINER_CLASSES or {}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (!IsValid(ent) or !istable(ent.ixCSMeMonitors)) then
				continue
			end

			for _, mon in ipairs(ent.ixCSMeMonitors) do
				if (ix.cs.me.NormalizeMac(mon.mac) == mac) then
					return ent, mon
				end
			end
		end
	end
end

function ix.cs.me.FindController(controllerId)
	controllerId = tostring(controllerId or "")

	for _, ent in ipairs(ents.FindByClass("ix_haven_storage_controller")) do
		if (IsValid(ent) and ent:GetControllerID() == controllerId) then
			return ent
		end
	end
end

function ix.cs.me.TryAdhereMonitor(client, item)
	if (!IsValid(client) or !item) then
		return false, "Invalid."
	end

	local tr = client:GetEyeTrace()
	local ent = IsValid(tr.Entity) and tr.Entity or nil

	if (!ix.cs.me.IsStorageContainer(ent)) then
		return false, "Aim at a world storage container."
	end

	if (client:GetPos():DistToSqr(ent:GetPos()) > (96 * 96)) then
		return false, "Too far away."
	end

	ent.ixCSMeMonitors = ent.ixCSMeMonitors or {}

	local mac = item.GetMonitorMac and item:GetMonitorMac() or ix.cs.me.DeriveMonitorMac(item:GetID())
	mac = ix.cs.me.NormalizeMac(mac)

	for _, mon in ipairs(ent.ixCSMeMonitors) do
		if (ix.cs.me.NormalizeMac(mon.mac) == mac) then
			return false, "That monitor is already attached here."
		end
	end

	ent.ixCSMeMonitors[#ent.ixCSMeMonitors + 1] = {
		mac = mac,
		name = "Storage Monitor",
		controllerId = nil,
		attachedAt = os.time()
	}

	SyncMonitorNW(ent)
	MeQueueSave()
	client:Notify("Storage Monitor adhered (" .. mac .. ").")

	return true
end

function ix.cs.me.DetachMonitor(client, ent, mac)
	if (!IsValid(client) or !ix.cs.me.IsStorageContainer(ent)) then
		return false, "Invalid container."
	end

	mac = ix.cs.me.NormalizeMac(mac)
	ent.ixCSMeMonitors = ent.ixCSMeMonitors or {}

	local removed

	for i = #ent.ixCSMeMonitors, 1, -1 do
		if (ix.cs.me.NormalizeMac(ent.ixCSMeMonitors[i].mac) == mac) then
			removed = table.remove(ent.ixCSMeMonitors, i)
			break
		end
	end

	if (!removed) then
		return false, "Device not found."
	end

	-- Unpair from any controller that listed this MAC.
	for _, ctrl in ipairs(ents.FindByClass("ix_haven_storage_controller")) do
		if (IsValid(ctrl) and istable(ctrl.ixCSMePairedMacs)) then
			ctrl.ixCSMePairedMacs[mac] = nil
		end
	end

	SyncMonitorNW(ent)

	local character = client:GetCharacter()
	local inv = character and character:GetInventory()

	if (inv) then
		inv:Add("storage_monitor", 1, {meMac = mac})
	end

	MeQueueSave()
	return true
end

local function ControllerCanSeeMonitor(ctrl, container)
	if (!IsValid(ctrl) or !IsValid(container) or !ctrl:GetOnline()) then
		return false
	end

	return ix.cs.me.InRadioRange(ctrl:GetPos(), container:GetPos())
end

function ix.cs.me.PairMonitorMac(ctrl, mac)
	if (!IsValid(ctrl)) then
		return false, "Invalid controller."
	end

	mac = ix.cs.me.NormalizeMac(mac)

	if (mac == "") then
		return false, "Enter a monitor MAC/serial."
	end

	local container, mon = ix.cs.me.FindMonitorByMac(mac)

	if (!IsValid(container) or !mon) then
		return false, "No adhered monitor with that MAC."
	end

	if (!ControllerCanSeeMonitor(ctrl, container)) then
		return false, "Monitor out of radio range."
	end

	ctrl.ixCSMePairedMacs = ctrl.ixCSMePairedMacs or {}
	ctrl.ixCSMePairedMacs[mac] = true
	mon.controllerId = ctrl:GetControllerID()

	if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
		ix.cs.infra.CaptureSticky(ctrl)
	end

	MeQueueSave()
	return true
end

function ix.cs.me.UnpairMonitorMac(ctrl, mac)
	if (!IsValid(ctrl)) then
		return false, "Invalid controller."
	end

	mac = ix.cs.me.NormalizeMac(mac)
	ctrl.ixCSMePairedMacs = ctrl.ixCSMePairedMacs or {}
	ctrl.ixCSMePairedMacs[mac] = nil

	local container, mon = ix.cs.me.FindMonitorByMac(mac)

	if (mon and mon.controllerId == ctrl:GetControllerID()) then
		mon.controllerId = nil
	end

	MeQueueSave()
	return true
end

local function PasswordBookPublic(ctrl)
	local rows = {}

	for _, entry in ipairs(ctrl.ixCSMePasswords or {}) do
		rows[#rows + 1] = {
			id = entry.id,
			label = entry.label or "Unlabeled"
		}
	end

	return rows
end

local function AuthorizedPublic(ctrl)
	local rows = {}

	for machineId, info in pairs(ctrl.ixCSMeAuthorized or {}) do
		rows[#rows + 1] = {
			machineId = machineId,
			hostname = istable(info) and info.hostname or machineId,
			pairedAt = istable(info) and info.pairedAt or 0
		}
	end

	table.sort(rows, function(a, b)
		return tostring(a.hostname) < tostring(b.hostname)
	end)

	return rows
end

local function PairedMacPublic(ctrl)
	local rows = {}

	for mac in pairs(ctrl.ixCSMePairedMacs or {}) do
		local container = select(1, ix.cs.me.FindMonitorByMac(mac))
		local name = "Unknown container"

		if (IsValid(container)) then
			name = (container.GetDisplayName and container:GetDisplayName()) or container:GetClass()
		end

		rows[#rows + 1] = {
			mac = mac,
			container = name,
			inRange = IsValid(container) and ControllerCanSeeMonitor(ctrl, container)
		}
	end

	table.sort(rows, function(a, b)
		return tostring(a.mac) < tostring(b.mac)
	end)

	return rows
end

function ix.cs.me.OpenControllerPanel(client, ctrl, section)
	if (!IsValid(client) or !IsValid(ctrl)) then
		return
	end

	section = tostring(section or "")

	if (section == "Pairing Mode") then
		ctrl:SetPairingMode(!ctrl:GetPairingMode())

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(ctrl)
		end

		MeQueueSave()
		client:Notify("Pairing mode " .. (ctrl:GetPairingMode() and "ENABLED." or "disabled."))
		return
	end

	net.Start("ixCSMeController")
		net.WriteEntity(ctrl)
		net.WriteString(section)
		net.WriteTable({
			online = ctrl:GetOnline() == true,
			pairing = ctrl:GetPairingMode() == true,
			unitTag = ctrl:GetUnitTag(),
			controllerId = ctrl:GetControllerID(),
			passwords = PasswordBookPublic(ctrl),
			authorized = AuthorizedPublic(ctrl),
			paired = PairedMacPublic(ctrl)
		})
	net.Send(client)
end

net.Receive("ixCSMeController", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local ctrl = net.ReadEntity()
	local action = net.ReadString()
	local data = net.ReadTable() or {}

	if (!IsValid(ctrl) or ctrl:GetClass() != "ix_haven_storage_controller") then
		return
	end

	if (ctrl:GetPos():DistToSqr(client:GetPos()) > (128 * 128)) then
		return
	end

	if (action == "pair_mac") then
		local ok, err = ix.cs.me.PairMonitorMac(ctrl, data.mac)
		client:Notify(ok and ("Paired " .. ix.cs.me.NormalizeMac(data.mac) .. ".") or (err or "Failed."))
		ix.cs.me.OpenControllerPanel(client, ctrl, "Pair Monitor MAC")
		return
	end

	if (action == "unpair_mac") then
		ix.cs.me.UnpairMonitorMac(ctrl, data.mac)
		ix.cs.me.OpenControllerPanel(client, ctrl, "Pair Monitor MAC")
		return
	end

	if (action == "password_add") then
		local label = string.sub(string.Trim(tostring(data.label or "")), 1, 48)
		local password = tostring(data.password or "")

		if (label == "" or password == "") then
			client:Notify("Label and password required.")
			return
		end

		ctrl.ixCSMePasswords = ctrl.ixCSMePasswords or {}
		ctrl.ixCSMePasswords[#ctrl.ixCSMePasswords + 1] = {
			id = ix.cs.NewID("pw"),
			label = label,
			password = password
		}

		if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
			ix.cs.infra.CaptureSticky(ctrl)
		end

		MeQueueSave()
		ix.cs.me.OpenControllerPanel(client, ctrl, "Password Book")
		return
	end

	if (action == "password_set") then
		local id = tostring(data.id or "")
		local password = tostring(data.password or "")

		for _, entry in ipairs(ctrl.ixCSMePasswords or {}) do
			if (entry.id == id) then
				if (password != "") then
					entry.password = password
				end

				if (isstring(data.label) and data.label != "") then
					entry.label = string.sub(string.Trim(data.label), 1, 48)
				end

				break
			end
		end

		MeQueueSave()
		ix.cs.me.OpenControllerPanel(client, ctrl, "Password Book")
		return
	end

	if (action == "password_remove") then
		local id = tostring(data.id or "")

		for i = #(ctrl.ixCSMePasswords or {}), 1, -1 do
			if (ctrl.ixCSMePasswords[i].id == id) then
				table.remove(ctrl.ixCSMePasswords, i)
				break
			end
		end

		MeQueueSave()
		ix.cs.me.OpenControllerPanel(client, ctrl, "Password Book")
		return
	end

	if (action == "auth_remove") then
		local machineId = tostring(data.machineId or "")
		ctrl.ixCSMeAuthorized = ctrl.ixCSMeAuthorized or {}
		ctrl.ixCSMeAuthorized[machineId] = nil
		MeQueueSave()
		ix.cs.me.OpenControllerPanel(client, ctrl, "Authorized Devices")
		return
	end
end)

function ix.cs.me.OpenAttachedDevices(client, ent)
	if (!IsValid(client) or !ix.cs.me.IsStorageContainer(ent)) then
		return
	end

	local devices = {}

	for _, mon in ipairs(ent.ixCSMeMonitors or {}) do
		devices[#devices + 1] = {
			mac = mon.mac,
			name = mon.name or "Storage Monitor",
			controllerId = mon.controllerId
		}
	end

	net.Start("ixCSMeAttached")
		net.WriteEntity(ent)
		net.WriteTable(devices)
	net.Send(client)
end

net.Receive("ixCSMeAttached", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local ent = net.ReadEntity()
	local action = net.ReadString()
	local data = net.ReadTable() or {}

	if (!IsValid(ent) or !ix.cs.me.IsStorageContainer(ent)) then
		return
	end

	if (ent:GetPos():DistToSqr(client:GetPos()) > (128 * 128)) then
		return
	end

	if (action == "remove") then
		local ok, err = ix.cs.me.DetachMonitor(client, ent, data.mac)
		client:Notify(ok and "Device removed." or (err or "Failed."))

		if (#(ent.ixCSMeMonitors or {}) > 0) then
			ix.cs.me.OpenAttachedDevices(client, ent)
		end
	end
end)

--- Unlock helper: try password book against containersplus plaintext password.
function ix.cs.me.ControllerCanReadContainer(ctrl, container)
	if (!IsValid(ctrl) or !IsValid(container)) then
		return false, false
	end

	local locked = container.GetLocked and container:GetLocked() == true
	local password = container.password

	if (!locked or !isstring(password) or password == "") then
		return true, locked == true
	end

	for _, entry in ipairs(ctrl.ixCSMePasswords or {}) do
		if (tostring(entry.password or "") == password) then
			return true, true
		end
	end

	return false, true
end

local function CollectInventoryItems(inv)
	local items = {}

	if (!inv or !inv.GetItems) then
		return items
	end

	for _, item in pairs(inv:GetItems() or {}) do
		if (!item) then
			continue
		end

		local name = (item.GetName and item:GetName()) or item.name or item.uniqueID or "Item"
		local cat = item.category or "Misc"
		local qty = tonumber(item:GetData("quantity") or item.quantity or 1) or 1

		items[#items + 1] = {
			name = name,
			uniqueID = item.uniqueID,
			category = cat,
			quantity = qty
		}
	end

	return items
end

function ix.cs.me.ScanControllers(fromPos)
	local rows = {}

	for _, ent in ipairs(ents.FindByClass("ix_haven_storage_controller")) do
		if (!IsValid(ent) or !ent:GetOnline()) then
			continue
		end

		if (!ix.cs.me.InRadioRange(fromPos, ent:GetPos())) then
			continue
		end

		local paired = 0

		for _ in pairs(ent.ixCSMePairedMacs or {}) do
			paired = paired + 1
		end

		rows[#rows + 1] = {
			controllerId = ent:GetControllerID(),
			unitTag = ent:GetUnitTag(),
			pairing = ent:GetPairingMode() == true,
			pairedMonitors = paired,
			entIndex = ent:EntIndex()
		}
	end

	table.sort(rows, function(a, b)
		return tostring(a.unitTag) < tostring(b.unitTag)
	end)

	return rows
end

function ix.cs.me.IsMachineAuthorized(ctrl, machineId)
	if (!IsValid(ctrl) or !isstring(machineId) or machineId == "") then
		return false
	end

	return istable(ctrl.ixCSMeAuthorized) and ctrl.ixCSMeAuthorized[machineId] != nil
end

function ix.cs.me.AuthorizeMachine(ctrl, machineId, hostname)
	if (!IsValid(ctrl) or !isstring(machineId) or machineId == "") then
		return false
	end

	ctrl.ixCSMeAuthorized = ctrl.ixCSMeAuthorized or {}
	ctrl.ixCSMeAuthorized[machineId] = {
		hostname = hostname or machineId,
		pairedAt = os.time()
	}

	if (ix.cs.infra and ix.cs.infra.CaptureSticky) then
		ix.cs.infra.CaptureSticky(ctrl)
	end

	MeQueueSave()
	return true
end

function ix.cs.me.BuildCatalogueInventory(ctrl)
	local stacks = {}
	local containers = {}

	if (!IsValid(ctrl) or !ctrl:GetOnline()) then
		return stacks, containers
	end

	for mac in pairs(ctrl.ixCSMePairedMacs or {}) do
		local container, mon = ix.cs.me.FindMonitorByMac(mac)

		if (!IsValid(container) or !ControllerCanSeeMonitor(ctrl, container)) then
			continue
		end

		local cname = (container.GetDisplayName and container:GetDisplayName()) or container:GetClass()
		local canRead, wasLocked = ix.cs.me.ControllerCanReadContainer(ctrl, container)
		local inv = container.GetInventory and container:GetInventory()
		local items = {}

		if (canRead) then
			items = CollectInventoryItems(inv)

			-- Locker drawers (if present).
			if (istable(container.ixDrawerInvIDs)) then
				for _, drawerID in pairs(container.ixDrawerInvIDs) do
					local drawerInv = ix.item.inventories[tonumber(drawerID) or 0]
					for _, row in ipairs(CollectInventoryItems(drawerInv)) do
						items[#items + 1] = row
					end
				end
			end
		end

		containers[#containers + 1] = {
			mac = mac,
			name = cname,
			locked = wasLocked == true,
			readable = canRead == true,
			itemCount = #items
		}

		if (!canRead) then
			continue
		end

		for _, row in ipairs(items) do
			local key = string.lower(tostring(row.uniqueID or row.name))
			local stack = stacks[key]

			if (!stack) then
				stack = {
					name = row.name,
					uniqueID = row.uniqueID,
					category = row.category,
					quantity = 0,
					containers = {},
					lockedContainers = 0
				}
				stacks[key] = stack
			end

			stack.quantity = stack.quantity + (tonumber(row.quantity) or 1)
			stack.containers[cname] = (stack.containers[cname] or 0) + (tonumber(row.quantity) or 1)

			if (wasLocked) then
				stack.lockedContainers = stack.lockedContainers + 1
			end
		end
	end

	local list = {}

	for _, stack in pairs(stacks) do
		local containerNames = {}

		for name in pairs(stack.containers) do
			containerNames[#containerNames + 1] = name
		end

		table.sort(containerNames)
		stack.containerNames = containerNames
		stack.containers = nil
		list[#list + 1] = stack
	end

	table.sort(list, function(a, b)
		if (a.quantity == b.quantity) then
			return tostring(a.name) < tostring(b.name)
		end

		return a.quantity > b.quantity
	end)

	return list, containers
end

hook.Add("PlayerUse", "ixCSMeContainerUseGate", function(client, entity)
	if (!IsValid(entity) or !ix.cs.me.IsStorageContainer(entity)) then
		return
	end

	if (!isfunction(entity.GetEntityMenu)) then
		return
	end

	if (entity:GetNWBool("ixCSMeHasMonitor", false)) then
		return false
	end

	return true
end)

hook.Add("InitializedPlugins", "ixCSMeContainerServerHooks", function()
	for className in pairs(ix.cs.me.CONTAINER_CLASSES or {}) do
		local stored = scripted_ents.GetStored(className)
		local ENT = stored and stored.t

		if (!ENT or ENT._ixCSMeServerPatched) then
			continue
		end

		ENT._ixCSMeServerPatched = true

		function ENT:OnOptionSelected(client, option, data)
			if (option == "Open") then
				if (self.Use) then
					self:Use(client)
				end
			elseif (option == "Attached Devices") then
				ix.cs.me.OpenAttachedDevices(client, self)
			end
		end
	end
end)
