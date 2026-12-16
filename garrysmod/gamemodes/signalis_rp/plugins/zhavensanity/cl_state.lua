
if (!CLIENT) then return end

local function applyDiff(desired)
	for id, _ in pairs(ix.sanity._localActive) do
		if (!desired[id]) then
			local h = ix.sanity.GetClientHooks(id)
			if (h and h.OnDisabled) then
				h.OnDisabled()
			end
			ix.sanity._localActive[id] = nil
		end
	end

	for id, _ in pairs(desired) do
		if (!ix.sanity._localActive[id]) then
			local h = ix.sanity.GetClientHooks(id)
			if (h and h.OnEnabled) then
				h.OnEnabled()
			end
			ix.sanity._localActive[id] = true
		end
	end
end

local lastKey = ""

local function stateKey(char)
	if (!char) then
		return "@none"
	end
	local raw = char.GetHavenSanityEffects and char:GetHavenSanityEffects() or ""
	local cid = char.GetId and char:GetId() or 0
	return tostring(cid) .. "|" .. tostring(raw)
end

hook.Add("Think", "ixSanity.LocalEffects", function()
	local ply = LocalPlayer()
	if (!IsValid(ply)) then
		return
	end

	local char = ply:GetCharacter()
	local key = stateKey(char)
	if (key == lastKey) then
		return
	end
	lastKey = key

	if (!char) then
		applyDiff({})
		return
	end

	local raw = char.GetHavenSanityEffects and char:GetHavenSanityEffects() or ""
	applyDiff(ix.sanity.ParseEnabled(raw))
end)
