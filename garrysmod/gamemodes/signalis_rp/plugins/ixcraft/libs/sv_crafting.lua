
local PLUGIN = PLUGIN

--- Squared distance within which crafting SFX are sent (server-side, not UI-only).
PLUGIN.craft.soundRadius = PLUGIN.craft.soundRadius or 150
PLUGIN.craft.soundRadiusSqr = (PLUGIN.craft.soundRadius * PLUGIN.craft.soundRadius)

PLUGIN.craft.craftBusy = PLUGIN.craft.craftBusy or {}

local function pickRandomString(entry)
	if (!entry) then
		return nil
	end

	if (isstring(entry)) then
		return entry
	end

	if (istable(entry) and #entry > 0) then
		return entry[math.random(1, #entry)]
	end

	return nil
end

--- Returns a function that yields the next loop sound path, or nil if this recipe should not loop.
--- `craftingSoundLoop` is a string, table of paths, legacy `true` (reuse `craftingSoundStart`), or false/nil/empty (no loop).
local function getLoopSoundPicker(recipeTable)
	local loopField = recipeTable.craftingSoundLoop

	if (loopField == true) then
		local start = recipeTable.craftingSoundStart

		if ((isstring(start) and start != "") or (istable(start) and #start > 0)) then
			return function()
				return pickRandomString(start)
			end
		end

		return nil
	end

	if (isstring(loopField) and loopField != "") then
		return function()
			return loopField
		end
	end

	if (istable(loopField) and #loopField > 0) then
		return function()
			return pickRandomString(loopField)
		end
	end

	return nil
end

--- Builds a recipient filter for all players within `PLUGIN.craft.soundRadius` of `pos`.
--- @param pos Vector
--- @return CRecipientFilter
function PLUGIN.craft.GetCraftSoundRecipients(pos)
	local filter = RecipientFilter()

	for _, ply in ipairs(player.GetAll()) do
		if (IsValid(ply) and ply:GetPos():DistToSqr(pos) <= PLUGIN.craft.soundRadiusSqr) then
			filter:AddPlayer(ply)
		end
	end

	return filter
end

--- Plays a world sound at the emitter's position; only players within the craft sound radius hear it.
--- @param emitter Entity usually the crafting player
--- @param soundPath string
function PLUGIN.craft.PlayCraftingSoundRadius(emitter, soundPath)
	if (!IsValid(emitter) or !isstring(soundPath) or soundPath == "") then
		return
	end

	local filter = PLUGIN.craft.GetCraftSoundRecipients(emitter:GetPos())

	-- Entity:EmitSound( soundName, soundLevel, pitch, volume, channel, soundFlags, dsp, filter )
	emitter:EmitSound(soundPath, 75, 100, 1, CHAN_AUTO, 0, 0, filter)
end

function PLUGIN.craft.ClearCraftLoopTimer(steamID64)
	local name = "ixCraftLoop" .. steamID64

	if (timer.Exists(name)) then
		timer.Remove(name)
	end
end

function PLUGIN.craft.ClearCraftPollTimer(steamID64)
	local name = "ixCraftPoll" .. steamID64

	if (timer.Exists(name)) then
		timer.Remove(name)
	end
end

function PLUGIN.craft.ClearCraftSafetyTimer(steamID64)
	local name = "ixCraftSafe" .. steamID64

	if (timer.Exists(name)) then
		timer.Remove(name)
	end
end

--- Stops a single native `CreateSound` loop started for timed crafting (see `craftingSoundLoopNative`).
function PLUGIN.craft.StopCraftAmbientLoopSound(client)
	if (!IsValid(client)) then
		return
	end

	local s = client.ixCraftLoopSnd

	if (s) then
		if (s.Stop) then
			pcall(s.Stop, s)
		end

		client.ixCraftLoopSnd = nil
	end
end

--- Clears busy state and all craft timers (e.g. interrupted action bar or disconnect).
function PLUGIN.craft.AbortCraftSession(client)
	if (!IsValid(client)) then
		return
	end

	local steam = client:SteamID64()

	PLUGIN.craft.craftBusy[steam] = nil
	PLUGIN.craft.ClearCraftLoopTimer(steam)
	PLUGIN.craft.ClearCraftPollTimer(steam)
	PLUGIN.craft.ClearCraftSafetyTimer(steam)
	PLUGIN.craft.StopCraftAmbientLoopSound(client)
	if (PLUGIN.craft.ClearFluidProtocolSession) then
		PLUGIN.craft.ClearFluidProtocolSession(client)
	end
end

--- Stops Helix action bar, clears timers, notifies, refreshes crafting UI.
function PLUGIN.craft.CancelTimedCraft(client, reasonLocalized)
	if (!IsValid(client)) then
		return
	end

	local steam = client:SteamID64()

	PLUGIN.craft.craftBusy[steam] = nil
	PLUGIN.craft.ClearCraftLoopTimer(steam)
	PLUGIN.craft.ClearCraftPollTimer(steam)
	PLUGIN.craft.ClearCraftSafetyTimer(steam)
	PLUGIN.craft.StopCraftAmbientLoopSound(client)
	if (PLUGIN.craft.ClearFluidProtocolSession) then
		PLUGIN.craft.ClearFluidProtocolSession(client)
	end
	client:SetAction(false)

	if (reasonLocalized and reasonLocalized != "") then
		client:Notify(reasonLocalized)
	end

	PLUGIN.craft.SendCraftRefresh(client)
end

function PLUGIN.craft.SendCraftRefresh(client)
	timer.Simple(0.2, function()
		if (IsValid(client)) then
			net.Start("ixCraftRefresh")
			net.Send(client)
		end
	end)
end

--- Timed craft: progress bar via `SetAction`; `OnCraft` runs only after the wait. Sounds are server-only in a radius around the player.
--- @return boolean started (false if blocked or cannot craft)
function PLUGIN.craft.BeginTimedCraft(client, recipeTable, craftTime)
	if (!IsValid(client) or !recipeTable) then
		return false
	end

	local steam = client:SteamID64()

	if (PLUGIN.craft.craftBusy[steam]) then
		client:Notify(L("CraftBusy", client))

		return false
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

	local recipeUID = recipeTable.uniqueID

	PLUGIN.craft.craftBusy[steam] = recipeUID

	local startPick = pickRandomString(recipeTable.craftingSoundStart)
	local nativeLoop = recipeTable.craftingSoundLoopNative == true
	local loopPicker = (!nativeLoop) and getLoopSoundPicker(recipeTable) or nil
	local loopInterval = math.Clamp(tonumber(recipeTable.craftingSoundLoopInterval) or 0.75, 0.12, 6)

	if (startPick) then
		PLUGIN.craft.PlayCraftingSoundRadius(client, startPick)
	end

	if (nativeLoop) then
		local lp = pickRandomString(recipeTable.craftingSoundLoop)
			or (isstring(recipeTable.craftingSoundLoop) and recipeTable.craftingSoundLoop or nil)

		if (lp and IsValid(client)) then
			PLUGIN.craft.StopCraftAmbientLoopSound(client)

			local snd = CreateSound(client, lp)

			if (snd) then
				client.ixCraftLoopSnd = snd
				snd:SetSoundLevel(75)
				snd:Play()

				if (snd.ChangeVolume) then
					snd:ChangeVolume(0.92, 0.05)
				end
			end
		end
	elseif (loopPicker) then
		local loopName = "ixCraftLoop" .. steam

		timer.Create(loopName, loopInterval, 0, function()
			if (!IsValid(client) or !PLUGIN.craft.craftBusy[steam]) then
				PLUGIN.craft.ClearCraftLoopTimer(steam)

				return
			end

			local snd = loopPicker()

			if (snd) then
				PLUGIN.craft.PlayCraftingSoundRadius(client, snd)
			end
		end)
	end

	local actionText = recipeTable.craftingActionText
		or (recipeTable.GetName and recipeTable:GetName())
		or recipeTable.name
		or "…"

	PLUGIN.craft.ClearCraftSafetyTimer(steam)

	timer.Create("ixCraftSafe" .. steam, craftTime + 0.35, 1, function()
		if (IsValid(client) and PLUGIN.craft.craftBusy[steam]) then
			PLUGIN.craft.AbortCraftSession(client)
		end
	end)

	-- Every second: station range + full OnCanCraft (ingredients, tools, hooks).
	timer.Create("ixCraftPoll" .. steam, 1, 0, function()
		if (!IsValid(client)) then
			PLUGIN.craft.ClearCraftPollTimer(steam)

			return
		end

		if (PLUGIN.craft.craftBusy[steam] != recipeUID) then
			PLUGIN.craft.ClearCraftPollTimer(steam)

			return
		end

		local liveRecipe = PLUGIN.craft.recipes[recipeUID]

		if (!liveRecipe) then
			PLUGIN.craft.CancelTimedCraft(client, L("CraftCancelled", client))

			return
		end

		local stType = liveRecipe.craftingStationType

		if (isstring(stType) and stType != "" and PLUGIN.craft.IsNearStationType) then
			if (!PLUGIN.craft.IsNearStationType(client, stType)) then
				PLUGIN.craft.CancelTimedCraft(client, L("CraftCancelledProgress", client, L("CraftInterruptLeftStation", client)))

				return
			end
		end

		local stId = liveRecipe.craftingStationID

		if (isstring(stId) and stId != "" and PLUGIN.craft.IsNearStation) then
			if (!PLUGIN.craft.IsNearStation(client, stId)) then
				PLUGIN.craft.CancelTimedCraft(client, L("CraftCancelledProgress", client, L("CraftInterruptLeftStation", client)))

				return
			end
		end

		local ok, err, ec, ed, ee, ef = liveRecipe:OnCanCraft(client)

		if (!ok) then
			local detail = err

			if (detail and detail:sub(1, 1) == "@") then
				detail = L(detail:sub(2), client, ec, ed, ee, ef)
			end

			if (!detail or detail == "") then
				detail = L("CraftCancelled", client)
			end

			PLUGIN.craft.CancelTimedCraft(client, L("CraftCancelledProgress", client, detail))
		end
	end)

	client:SetAction(actionText, craftTime, function(ply)
		PLUGIN.craft.ClearCraftSafetyTimer(steam)
		PLUGIN.craft.ClearCraftLoopTimer(steam)
		PLUGIN.craft.ClearCraftPollTimer(steam)
		PLUGIN.craft.StopCraftAmbientLoopSound(ply)

		if (!IsValid(ply)) then
			PLUGIN.craft.craftBusy[steam] = nil

			return
		end

		PLUGIN.craft.craftBusy[steam] = nil

		local again, err, ec, ed, ee, ef = recipeTable:OnCanCraft(ply)

		if (!again) then
			if (err) then
				if (err:sub(1, 1) == "@") then
					err = L(err:sub(2), ply, ec, ed, ee, ef)
				end

				ply:Notify(err)
			else
				ply:Notify(L("CraftCancelled", ply))
			end

			PLUGIN.craft.SendCraftRefresh(ply)

			return
		end

		local success, craftString, g, h, i, j = recipeTable:OnCraft(ply)

		if (success) then
			local fin = pickRandomString(recipeTable.craftingSoundFinish)

			if (fin) then
				PLUGIN.craft.PlayCraftingSoundRadius(ply, fin)
			end
		end

		if (craftString) then
			if (craftString:sub(1, 1) == "@") then
				craftString = L(craftString:sub(2), ply, g, h, i, j)
			end

			ply:Notify(craftString)
		end

		PLUGIN.craft.SendCraftRefresh(ply)
	end)

	return true
end

hook.Add("PlayerDisconnected", "ixCraftTimedCleanup", function(client)
	PLUGIN.craft.AbortCraftSession(client)
end)

local STATION_CLASS_PREFIX = "ix_station_"

local function isCraftStation(ent)
	if (!IsValid(ent) or ent.bNoPersist) then
		return false
	end

	local class = ent:GetClass()

	return isstring(class) and class:sub(1, #STATION_CLASS_PREFIX) == STATION_CLASS_PREFIX
end

local function serializeStationVisualState(entity)
	local bodygroups = {}

	for _, group in ipairs(entity:GetBodyGroups() or {}) do
		bodygroups[group.id] = entity:GetBodygroup(group.id)
	end

	local submaterials = {}
	local materials = entity:GetMaterials() or {}

	for i = 0, (#materials - 1) do
		local subMaterial = entity:GetSubMaterial(i)

		if (isstring(subMaterial) and subMaterial != "") then
			submaterials[i] = subMaterial
		end
	end

	local clr = entity:GetColor()
	local phys = entity:GetPhysicsObject()

	return {
		model = entity:GetModel(),
		skin = entity:GetSkin() or 0,
		color = {
			r = clr and clr.r or 255,
			g = clr and clr.g or 255,
			b = clr and clr.b or 255,
			a = clr and clr.a or 255
		},
		material = entity:GetMaterial() or "",
		bodygroups = bodygroups,
		submaterials = submaterials,
		isFrozen = IsValid(phys) and !phys:IsMoveable() or false
	}
end

local function applyStationVisualState(entity, data)
	if (!IsValid(entity) or !istable(data)) then
		return
	end

	if (isstring(data.model) and data.model != "") then
		entity:SetModel(data.model)
	end

	entity:SetSkin(tonumber(data.skin) or 0)
	entity:SetMaterial(isstring(data.material) and data.material or "")
	entity:SetRenderMode(RENDERMODE_TRANSCOLOR)

	local clr = data.color or {}

	entity:SetColor(Color(
		tonumber(clr.r) or 255,
		tonumber(clr.g) or 255,
		tonumber(clr.b) or 255,
		tonumber(clr.a) or 255
	))

	local groups = istable(data.bodygroups) and data.bodygroups or {}

	for i = 0, (entity:GetNumBodyGroups() - 1) do
		entity:SetBodygroup(i, tonumber(groups[i]) or 0)
	end

	local submaterials = istable(data.submaterials) and data.submaterials or {}
	local materials = entity:GetMaterials() or {}

	for i = 0, (#materials - 1) do
		entity:SetSubMaterial(i, "")
	end

	for index, material in pairs(submaterials) do
		local subIndex = tonumber(index)

		if (subIndex != nil and isstring(material) and material != "") then
			entity:SetSubMaterial(subIndex, material)
		end
	end

	local phys = entity:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(data.isFrozen != true)

		if (data.isFrozen == true) then
			phys:Sleep()
		else
			phys:Wake()
		end
	end
end

function PLUGIN:SaveData()
	local stations = {}

	for _, ent in ipairs(ents.GetAll()) do
		if (!isCraftStation(ent)) then
			continue
		end

		local visual = serializeStationVisualState(ent)

		stations[#stations + 1] = {
			class = ent:GetClass(),
			stationID = ent:GetStationID(),
			pos = ent:GetPos(),
			ang = ent:GetAngles(),
			model = visual.model,
			skin = visual.skin,
			color = visual.color,
			material = visual.material,
			bodygroups = visual.bodygroups,
			submaterials = visual.submaterials,
			isFrozen = visual.isFrozen
		}
	end

	local buildables = (ix.buildable and ix.buildable.CollectSaveData) and ix.buildable.CollectSaveData() or {}
	local emplacements = (ix.emplacement and ix.emplacement.CollectSaveData) and ix.emplacement.CollectSaveData() or {}

	self:SetData({
		stations = stations,
		buildables = buildables,
		emplacements = emplacements,
	})
end

function PLUGIN:LoadData()
	local data = self:GetData() or {}
	local stations = data.stations or {}

	for _, ent in ipairs(ents.GetAll()) do
		if (isCraftStation(ent)) then
			ent:Remove()
		end
	end

	for _, info in ipairs(stations) do
		local class = info.class

		if (!isstring(class) or class:sub(1, #STATION_CLASS_PREFIX) != STATION_CLASS_PREFIX) then
			continue
		end

		local ent = ents.Create(class)

		if (!IsValid(ent)) then
			continue
		end

		ent:SetPos(info.pos or vector_origin)
		ent:SetAngles(info.ang or angle_zero)

		if (isstring(info.model) and info.model != "") then
			ent:SetModel(info.model)
		end

		ent:Spawn()
		ent:Activate()

		if (isstring(info.stationID) and info.stationID != "") then
			ent:SetStationID(info.stationID)
		end

		applyStationVisualState(ent, info)
	end

	if (ix.buildable and ix.buildable.LoadSaveData) then
		ix.buildable.LoadSaveData(data.buildables)
	end

	if (ix.emplacement and ix.emplacement.LoadSaveData) then
		ix.emplacement.LoadSaveData(data.emplacements)
	end
end
