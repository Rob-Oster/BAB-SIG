if (!SERVER) then return end

util.AddNetworkString("ixSf2eCentEditorOpen")
util.AddNetworkString("ixSf2eCentEditorRequest")
util.AddNetworkString("ixSf2eCentEditorSave")
util.AddNetworkString("ixSf2eCentEditorApply")
util.AddNetworkString("ixSf2eCentPresetCatalog")
util.AddNetworkString("ixSf2eCentCacheReport")
util.AddNetworkString("ixSf2eCentPresetChunk")
util.AddNetworkString("ixSf2eCentSpawnDrag")
util.AddNetworkString("ixSf2eCentSequences")
util.AddNetworkString("ixSf2eCentMoverToggleBudget")
util.AddNetworkString("ixSf2eCentMoverMove")

local rpg = ix.haven.rpg

local function catalogPayload(includeBodies)
	local payload = {
		catalog = rpg.GetCentPresetCatalog and rpg.GetCentPresetCatalog({includeArchived = true}) or {},
		folders = rpg.GetCentPresetFolders and rpg.GetCentPresetFolders(rpg.centPresets) or {},
		hashes = rpg.BuildCentPresetHashMap and rpg.BuildCentPresetHashMap(rpg.centPresets) or {},
		folderHashes = rpg.BuildCentFolderHashMap and rpg.BuildCentFolderHashMap(rpg.centPresets) or {},
		root = ""
	}

	payload.root = rpg.BuildCentPresetRootHash and rpg.BuildCentPresetRootHash(payload.hashes) or ""

	if (includeBodies) then
		payload.presets = rpg.centPresets or {}
	else
		payload.presets = {}
	end

	return payload
end

local function sendPresetChunks(client, idList)
	if (!IsValid(client) or !istable(idList) or #idList <= 0) then
		return
	end

	local chunkSize = rpg.CENT_CACHE_CHUNK or 8
	local total = #idList

	for start = 1, total, chunkSize do
		local batch = {}

		for i = start, math.min(start + chunkSize - 1, total) do
			local id = idList[i]
			local preset = rpg.centPresets and rpg.centPresets[id]

			if (istable(preset)) then
				batch[id] = preset
			end
		end

		local done = (start + chunkSize - 1) >= total

		timer.Simple((start - 1) / chunkSize * 0.05, function()
			if (!IsValid(client)) then
				return
			end

			net.Start("ixSf2eCentPresetChunk")
				net.WriteBool(done)
				net.WriteTable(batch)
			net.Send(client)
		end)
	end
end

--- Hash-aware catalog sync. Client reports local hashes; server replies with rows + missing bodies.
function rpg.SendCentPresetCatalog(client, clientHashes, clientRoot)
	if (!IsValid(client)) then
		return
	end

	if (rpg.LoadCentPresets) then
		rpg.LoadCentPresets()
	end

	local meta = catalogPayload(false)
	clientHashes = istable(clientHashes) and clientHashes or {}

	net.Start("ixSf2eCentPresetCatalog")
		net.WriteTable(meta)
	net.Send(client)

	-- Root match: client already has every body.
	if (isstring(clientRoot) and clientRoot != "" and clientRoot == meta.root) then
		net.Start("ixSf2eCentPresetChunk")
			net.WriteBool(true)
			net.WriteTable({})
		net.Send(client)

		return
	end

	local missing = {}

	for id, hash in pairs(meta.hashes or {}) do
		if (tostring(clientHashes[id] or "") != tostring(hash)) then
			missing[#missing + 1] = id
		end
	end

	table.sort(missing)

	if (#missing <= 0) then
		net.Start("ixSf2eCentPresetChunk")
			net.WriteBool(true)
			net.WriteTable({})
		net.Send(client)

		return
	end

	sendPresetChunks(client, missing)
end

-- Legacy open-editor still needs bodies for the load combo.
local function catalogPayloadFull()
	local payload = catalogPayload(true)

	return payload
end

function rpg.OpenCentEditor(client, ent)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	if (rpg.LoadCentPresets) then
		rpg.LoadCentPresets()
	end

	local draft

	if (IsValid(ent) and ent:GetClass() == "ix_haven_cent" and ent.SerializeState) then
		draft = ent:SerializeState()
		draft.persistId = nil
		draft.pos = nil
		draft.angles = nil
		draft._editEntIndex = ent:EntIndex()
	else
		draft = rpg.BuildCentPresetFromState({
			name = "New CENT",
			unrecognizedName = "Unknown Figure",
			description = "",
			model = "models/player/police.mdl",
			allegiance = rpg.CENT_DEFAULT_ALLEGIANCE or "Hostiles",
			faction = "Unsorted",
			level = 1,
			ac = 15,
			maxHp = 20,
			speed = 25,
			flyingSpeed = 0,
			rotateWholeModelPitchWhenFlying = true,
			rotateWholeModelYawWhenFlying = true,
			perception = 4,
			attackMod = 5,
			languages = {},
			anims = {},
			weaponClass = "",
			allowInspect = false,
			knownPublicly = false
		})
	end

	net.Start("ixSf2eCentEditorOpen")
		net.WriteTable({
			draft = draft,
			catalog = catalogPayloadFull(),
			factions = {
				"Unsorted",
				"Gestalt",
				"Replika",
				"Eusan Empire",
				"Eusan Nation"
			}
		})
	net.Send(client)
end

net.Receive("ixSf2eCentEditorRequest", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local ent = Entity(net.ReadUInt(16))

	if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
		ent = rpg.GetAimedCent(client)
	end

	rpg.OpenCentEditor(client, ent)
end)

net.Receive("ixSf2eCentEditorSave", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local presetId = string.gsub(string.lower(string.Trim(net.ReadString() or "")), "%s+", "_")
	local draft = net.ReadTable() or {}

	if (presetId == "") then
		client:Notify("Preset id required.")
		return
	end

	draft = rpg.BuildCentPresetFromState(draft)
	draft.persistId = nil
	draft.pos = nil
	draft.angles = nil
	draft.hp = draft.maxHp
	draft._editEntIndex = nil

	rpg.SaveCentPreset(presetId, draft)
	rpg.SendCentPresetCatalog(client)
	client:Notify("Saved CENT preset " .. presetId)
end)

net.Receive("ixSf2eCentEditorApply", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local mode = net.ReadString() -- "aimed" | "spawn"
	local draft = rpg.BuildCentPresetFromState(net.ReadTable() or {})
	local editIndex = tonumber(draft._editEntIndex) or 0

	draft._editEntIndex = nil

	if (mode == "aimed") then
		local ent = Entity(editIndex)

		if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
			ent = rpg.GetAimedCent(client)
		end

		if (!IsValid(ent)) then
			client:Notify("No CENT to apply to.")
			return
		end

		local keepId = ent:GetPersistID()
		local keepPos, keepAng = ent:GetPos(), ent:GetAngles()
		local keepHp = ent:Health()

		draft.persistId = keepId
		ent:ApplyPreset(draft)
		ent:SetPos(keepPos)
		ent:SetAngles(keepAng)

		if (draft.hp) then
			local newHp = math.Clamp(tonumber(draft.hp) or keepHp, 0, ent:GetMaxHealth())
			ent:SetHealth(newHp)

			if (newHp <= 0 and ent.KillCent) then
				ent:KillCent("editor")
				client:Notify("Applied draft; CENT died and ragdolled.")
				return
			end
		end

		client:Notify("Applied draft to " .. (ent:GetCentName() or "CENT"))
		return
	end

	local tr = client:GetEyeTrace()
	local ent = ents.Create("ix_haven_cent")

	if (!IsValid(ent)) then
		client:Notify("Spawn failed.")
		return
	end

	ent:SetPos(tr.HitPos)
	ent:SetAngles(Angle(0, client:EyeAngles().y, 0))
	ent:Spawn()
	draft.persistId = nil
	ent:ApplyPreset(draft)

	if (ent.SnapToGround) then
		ent:SnapToGround(0)
	elseif (rpg.SnapCentGroundPos) then
		ent:SetPos(rpg.SnapCentGroundPos(ent:GetPos(), ent, 0))
	end

	undo.Create("CENT")
	undo.AddEntity(ent)
	undo.SetPlayer(client)
	undo.Finish()

	client:Notify("Spawned CENT from editor draft.")
end)

net.Receive("ixSf2eCentSequences", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local model = net.ReadString()
	local list = rpg.ListModelSequences(model)

	net.Start("ixSf2eCentSequences")
		net.WriteString(model or "")
		net.WriteUInt(#list, 16)

		for _, name in ipairs(list) do
			net.WriteString(name)
		end
	net.Send(client)
end)

net.Receive("ixSf2eCentSpawnDrag", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local presetId = net.ReadString()
	local pos = net.ReadVector()
	local yaw = net.ReadFloat()

	if (rpg.LoadCentPresets) then
		rpg.LoadCentPresets()
	end

	local spawnPos = (rpg.SnapCentGroundPos and rpg.SnapCentGroundPos(pos, nil, 0)) or pos
	local ent = rpg.SpawnCentFromPreset(presetId, spawnPos, Angle(0, yaw, 0))

	if (!IsValid(ent)) then
		client:Notify("Unknown preset: " .. tostring(presetId))
		return
	end

	undo.Create("CENT")
	undo.AddEntity(ent)
	undo.SetPlayer(client)
	undo.Finish()

	client:Notify("Spawned " .. (ent:GetCentName() or presetId))
end)

-- Legacy mover nets are handled in sv_cent_control.lua (CENT Controller).

--- Client begins sync by reporting its local hash index (empty = full pull).
net.Receive("ixSf2eCentCacheReport", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	local root = net.ReadString() or ""
	local hashes = net.ReadTable() or {}

	rpg.SendCentPresetCatalog(client, hashes, root)
end)

-- Back-compat: bare catalog request still works (treated as empty cache).
net.Receive("ixSf2eCentPresetCatalog", function(_, client)
	if (!IsValid(client) or !client:IsAdmin()) then
		return
	end

	rpg.SendCentPresetCatalog(client, {}, "")
end)

hook.Add("PlayerInitialSpawn", "ixSf2eCentCatalog", function(client)
	local function push()
		timer.Simple(3, function()
			if (IsValid(client) and client:IsAdmin()) then
				-- Client will answer with CacheReport once UI loads; still push a probe.
				rpg.SendCentPresetCatalog(client, {}, "")
			end
		end)
	end

	-- An empty hash list means every preset body is sent; never do that while still loading.
	if (ix.joinGate and ix.joinGate.WhenReady) then
		ix.joinGate.WhenReady(client, push)
	else
		push()
	end
end)
