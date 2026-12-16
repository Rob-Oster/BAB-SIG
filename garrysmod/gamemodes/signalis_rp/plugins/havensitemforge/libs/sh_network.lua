-- Item Forge net sizing. Per-message WriteTable max is ~64 KiB, but the reliable *channel* buffer
-- is ~256 KiB total — stacking many messages (forge + Helix inventory sync) causes disconnects.

ix.itemforge = ix.itemforge or {}

-- JSON size underestimates net.WriteTable; stay well under 64 KiB per message.
ix.itemforge.FORGE_NET_LEGACY_SAFE = 32000
ix.itemforge.FORGE_NET_MAX_PAYLOAD = 32000
ix.itemforge.FORGE_NET_HEADER_RESERVE = 4096

-- Hard cap on table keys per batch regardless of estimated size (descriptions bloat WriteTable).
ix.itemforge.FORGE_NET_MAX_KEYS_PER_BATCH = 6

function ix.itemforge.EstimateTableNetBytes(tbl)
    if tbl == nil then return 0 end
    local ok, j = pcall(util.TableToJSON, tbl)
    if ok and isstring(j) then return #j end
    return 0
end

function ix.itemforge.GetForgeNetPayloadBudget()
    if net and net.BytesLeft then
        local left = net.BytesLeft()
        if isnumber(left) and left > ix.itemforge.FORGE_NET_HEADER_RESERVE then
            return math.min(left - ix.itemforge.FORGE_NET_HEADER_RESERVE, ix.itemforge.FORGE_NET_MAX_PAYLOAD)
        end
    end
    return ix.itemforge.FORGE_NET_MAX_PAYLOAD
end

function ix.itemforge.SplitMapForNet(payload, maxSize, estimateFn, maxKeysPerBatch)
    payload = payload or {}
    maxSize = maxSize or ix.itemforge.GetForgeNetPayloadBudget()
    estimateFn = estimateFn or ix.itemforge.EstimateTableNetBytes
    maxKeysPerBatch = maxKeysPerBatch or ix.itemforge.FORGE_NET_MAX_KEYS_PER_BATCH

    if estimateFn(payload) <= maxSize and table.Count(payload) <= maxKeysPerBatch then
        return { payload }
    end

    local chunks = {}
    local batch = {}
    local batchSize = 2
    local batchKeys = 0

    local function flushBatch()
        if next(batch) then
            chunks[#chunks + 1] = batch
            batch = {}
            batchSize = 2
            batchKeys = 0
        end
    end

    for k, v in pairs(payload) do
        local piece = { [k] = v }
        local psz = estimateFn(piece)
        if psz > maxSize then
            flushBatch()
            chunks[#chunks + 1] = piece
        elseif batchKeys >= maxKeysPerBatch or (batchSize + psz > maxSize and next(batch) ~= nil) then
            flushBatch()
            batch[k] = v
            batchSize = 2 + psz
            batchKeys = 1
        else
            batch[k] = v
            batchSize = batchSize + psz
            batchKeys = batchKeys + 1
        end
    end

    flushBatch()
    if #chunks == 0 then chunks[1] = {} end
    return chunks
end

-- Minimum gap between reliable forge messages (channel buffer ~256 KiB shared with Helix sync).
function ix.itemforge.GetForgeStreamDelay(kind)
    if kind == "priority" then return 0.08 end
    if kind == "templates" then return 0.12 end
    if kind == "aux" then return 0.15 end
    return 0.2
end

function ix.itemforge.GetForgeInitialSendDelay()
    return 2.5
end

function ix.itemforge.GetForgePostCharacterLibraryDelay()
    return 1.5
end

if SERVER then
	--- False from PlayerInitialSpawn until after CharacterLoaded (see sv_plugin hooks).
	--- Prevents forge Broadcast() from filling the reliable channel during "Lua Started!" / char menu.
	function ix.itemforge.SetClientNetReady(client, ready)
		if (IsValid(client)) then
			client.ixForgeNetReady = ready == true
		end
	end

	function ix.itemforge.IsClientNetReady(client)
		return IsValid(client) and client.ixForgeNetReady == true
	end

	function ix.itemforge.SendToNetReadyClients(writeFn)
		for _, ply in ipairs(player.GetAll()) do
			if (ix.itemforge.IsClientNetReady(ply)) then
				writeFn(ply)
			end
		end
	end
end
