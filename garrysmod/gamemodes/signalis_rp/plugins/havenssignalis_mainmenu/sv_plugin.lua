--[[
	Helix keeps create_time / last_join_time in ix_characters but marks them
	bNoNetworking, so the load UI cannot read them on the client.
	Mirror last join into networked character data for the Signalis load plate.
]]

local function SyncLastJoinStamp(character)
	if (!character) then
		return
	end

	local stamp = tonumber(character:GetLastJoinTime()) or tonumber(character:GetCreateTime()) or 0

	if (stamp <= 0) then
		return
	end

	-- Avoid redundant writes / net spam when unchanged.
	if (tonumber(character:GetData("lastJoinStamp", 0)) == stamp) then
		return
	end

	character:SetData("lastJoinStamp", stamp)
end

function PLUGIN:CharacterRestored(character)
	SyncLastJoinStamp(character)
end

function PLUGIN:Initialized()
	-- Hot-reload / late plugin load: stamp any characters already in memory.
	for _, character in pairs(ix.char.loaded or {}) do
		SyncLastJoinStamp(character)
	end
end

function PLUGIN:PlayerLoadedCharacter(client, character, lastChar)
	if (!character) then
		return
	end

	-- Helix updates last_join_time in SQL here; keep our client-facing stamp in sync.
	local stamp = math.floor(os.time())
	character:SetData("lastJoinStamp", stamp)

	-- Keep in-memory Helix var coherent for any server-side checks.
	if (character.vars) then
		character.vars.lastJoinTime = stamp
	end
end
