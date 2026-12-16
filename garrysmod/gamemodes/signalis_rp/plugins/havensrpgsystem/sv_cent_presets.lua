--[[
	CENT preset library.

	Stored in `ix_haven_cent_presets` via Helix's `mysql` wrapper (sqlite / sv.db OR
	mysqloo when helix.yml uses adapter: mysqloo). In-memory cache: rpg.centPresets.

	Legacy JSON under data/haven_rpg/cent_presets/*.json is imported once into the
	database (ids already in the DB are left alone). JSON files are not deleted.
]]

if (!SERVER) then return end

local rpg = ix.haven.rpg

rpg.centPresets = rpg.centPresets or {}

local TABLE_NAME = "ix_haven_cent_presets"
local PRESET_DIR = "haven_rpg/cent_presets"
local LEGACY_MARKER = "haven_rpg/cent_presets/_migrated_to_db"

local function sanitizePresetId(id)
	id = string.gsub(string.lower(string.Trim(tostring(id or ""))), "%s+", "_")
	id = string.gsub(id, "[^%w_%-]", "")

	return id
end

function rpg.EnsureCentPresetTable(done)
	local finish = done or function() end

	if (!mysql) then
		finish(false)
		return
	end

	if (rpg._centPresetTableReady == true) then
		finish(true)
		return
	end

	-- CREATE TABLE is async: queue callers and only release them once the
	-- server confirms the table exists, otherwise the follow-up SELECT/INSERT
	-- races the CREATE on mysqloo and errors with "table doesn't exist".
	rpg._centPresetTableCbs = rpg._centPresetTableCbs or {}
	table.insert(rpg._centPresetTableCbs, finish)

	if (rpg._centPresetTablePending) then
		return
	end

	rpg._centPresetTablePending = true

	local q = mysql:Create(TABLE_NAME)
		q:Create("preset_id", "VARCHAR(64) NOT NULL")
		q:Create("data_json", "MEDIUMTEXT NOT NULL")
		q:Create("updated_at", "INT(11) UNSIGNED NOT NULL")
		q:PrimaryKey("preset_id")
		q:Callback(function()
			rpg._centPresetTablePending = false
			rpg._centPresetTableReady = true

			local cbs = rpg._centPresetTableCbs
			rpg._centPresetTableCbs = nil

			for _, cb in ipairs(cbs or {}) do
				cb(true)
			end
		end)
		q:Execute()
end

function rpg.WithCentPresetTable(callback)
	rpg.EnsureCentPresetTable(function(ok)
		if (callback) then
			callback(ok != false and mysql != nil)
		end
	end)
end

local function decodePreset(raw)
	if (!isstring(raw) or raw == "") then
		return nil
	end

	local data = util.JSONToTable(raw)

	return istable(data) and data or nil
end

local function encodePreset(preset)
	return util.TableToJSON(preset or {}) or "{}"
end

--- Upsert one preset row. Cache should already hold `preset`.
local function persistPresetRow(id, preset, callback)
	if (!isstring(id) or id == "" or !istable(preset) or !mysql) then
		if (callback) then callback(false) end
		return
	end

	local payload = encodePreset(preset)
	local now = os.time()

	local function doInsert(done)
		local q = mysql:Insert(TABLE_NAME)
			q:Insert("preset_id", id)
			q:Insert("data_json", payload)
			q:Insert("updated_at", now)
			q:Callback(function()
				if (done) then done(true) end
			end)
		q:Execute()
	end

	local function doUpdate(done)
		local upd = mysql:Update(TABLE_NAME)
			upd:Update("data_json", payload)
			upd:Update("updated_at", now)
			upd:Where("preset_id", id)
			upd:Callback(function()
				if (done) then done(true) end
			end)
		upd:Execute()
	end

	local check = mysql:Select(TABLE_NAME)
		check:Select("preset_id")
		check:Where("preset_id", id)
		check:Limit(1)
		check:Callback(function(result)
			if (istable(result) and result[1]) then
				doUpdate(callback)
			else
				doInsert(callback)
			end
		end)
	check:Execute()
end

--- Import leftover DATA/*.json presets that are not already in the DB.
local function migrateLegacyJson(existingIds, callback)
	file.CreateDir(PRESET_DIR)

	local files = file.Find(PRESET_DIR .. "/*.json", "DATA") or {}
	local pending = 0
	local imported = 0

	local function finishOne()
		pending = pending - 1

		if (pending <= 0) then
			if (imported > 0 or !file.Exists(LEGACY_MARKER, "DATA")) then
				file.Write(LEGACY_MARKER, tostring(os.time()))
			end

			if (callback) then
				callback(imported)
			end
		end
	end

	for _, fname in ipairs(files) do
		local id = sanitizePresetId(string.StripExtension(fname))

		if (id != "" and !existingIds[id]) then
			local raw = file.Read(PRESET_DIR .. "/" .. fname, "DATA")
			local data = decodePreset(raw)

			if (istable(data)) then
				pending = pending + 1
				rpg.centPresets[id] = data
				persistPresetRow(id, data, function(ok)
					if (ok) then
						imported = imported + 1
						existingIds[id] = true
					end

					finishOne()
				end)
			end
		end
	end

	if (pending <= 0) then
		if (callback) then
			callback(0)
		end
	end
end

function rpg.SaveCentPreset(id, preset, callback)
	id = sanitizePresetId(id)

	if (id == "" or !istable(preset)) then
		if (callback) then callback(false) end
		return false
	end

	-- Templates should not pin a PersistID onto every spawn.
	preset = table.Copy(preset)
	preset.persistId = nil

	rpg.centPresets[id] = preset

	rpg.WithCentPresetTable(function(ok)
		if (!ok) then
			ErrorNoHalt("[Haven RPG] Failed to save CENT preset '" .. id .. "' — database unavailable.\n")
			if (callback) then callback(false) end
			return
		end

		persistPresetRow(id, preset, callback)
	end)

	return true
end

function rpg.DeleteCentPreset(id, callback)
	id = sanitizePresetId(id)

	if (id == "") then
		if (callback) then callback(false) end
		return false
	end

	rpg.centPresets[id] = nil

	rpg.WithCentPresetTable(function(ok)
		if (!ok) then
			if (callback) then callback(false) end
			return
		end

		local q = mysql:Delete(TABLE_NAME)
			q:Where("preset_id", id)
			q:Callback(function()
				if (callback) then callback(true) end
			end)
		q:Execute()
	end)

	return true
end

--- Reload the in-memory cache from the database (and migrate legacy JSON if needed).
function rpg.LoadCentPresets(callback)
	rpg.WithCentPresetTable(function(ok)
		if (!ok) then
			ErrorNoHalt("[Haven RPG] LoadCentPresets aborted — database unavailable.\n")
			if (callback) then callback(false) end
			return
		end

		local q = mysql:Select(TABLE_NAME)
			q:Select("preset_id")
			q:Select("data_json")
			q:Callback(function(result)
				local loaded = {}
				local existingIds = {}

				if (istable(result)) then
					for _, row in ipairs(result) do
						local id = sanitizePresetId(row.preset_id)
						local data = decodePreset(row.data_json)

						if (id != "" and istable(data)) then
							loaded[id] = data
							existingIds[id] = true
						end
					end
				end

				rpg.centPresets = loaded

				migrateLegacyJson(existingIds, function(imported)
					if (imported > 0) then
						MsgN("[Haven RPG] Migrated " .. imported .. " CENT preset(s) from JSON into " .. TABLE_NAME .. ".")
					end

					if (callback) then
						callback(true)
					end
				end)
			end)
		q:Execute()
	end)
end

function rpg.SpawnCentFromPreset(id, pos, ang)
	id = sanitizePresetId(id)
	local preset = rpg.centPresets[id]

	if (!preset) then
		return nil
	end

	local ent = ents.Create("ix_haven_cent")

	if (!IsValid(ent)) then
		return nil
	end

	ent:SetPos(pos or vector_origin)
	ent:SetAngles(ang or angle_zero)
	ent:Spawn()

	-- Fresh map spawn gets a new PersistID; presets should not stamp the same id onto every copy.
	local apply = table.Copy(preset)
	apply.persistId = nil
	ent:ApplyPreset(apply)

	-- Snap after ApplyPreset so foot offset uses the final model bounds.
	if (ent.SnapToGround) then
		ent:SnapToGround(0)
	elseif (rpg.SnapCentGroundPos) then
		ent:SetPos(rpg.SnapCentGroundPos(ent:GetPos(), ent, 0))
	end

	return ent
end

function rpg.SerializeMapCents()
	local data = {}

	for _, ent in ipairs(ents.FindByClass("ix_haven_cent")) do
		if (IsValid(ent) and ent.SerializeState) then
			data[#data + 1] = ent:SerializeState()
		end
	end

	return data
end

function rpg.LoadMapCents(list)
	for _, ent in ipairs(ents.FindByClass("ix_haven_cent")) do
		if (IsValid(ent)) then
			ent:Remove()
		end
	end

	for _, saved in ipairs(list or {}) do
		if (!istable(saved)) then
			continue
		end

		local ent = ents.Create("ix_haven_cent")

		if (!IsValid(ent)) then
			continue
		end

		ent:SetPos(saved.pos or vector_origin)
		ent:SetAngles(saved.angles or angle_zero)
		ent:Spawn()
		ent:ApplyPreset(saved)

		if (ent.SnapToGround) then
			ent:SnapToGround(0)
		elseif (rpg.SnapCentGroundPos) then
			ent:SetPos(rpg.SnapCentGroundPos(ent:GetPos(), ent, 0))
		end

		if (saved.collisionGroup != nil) then
			ent:SetCollisionGroup(tonumber(saved.collisionGroup) or COLLISION_GROUP_NONE)
		end

		local phys = ent:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(false)
			phys:Sleep()
		end
	end
end

local function seedDefaultPresets()
	if (!rpg.centPresets["protektor_grunt"]) then
		rpg.SaveCentPreset("protektor_grunt", {
			name = "Protektor Grunt",
			unrecognizedName = "Armed Protektor",
			description = "Standard AEON security unit.",
			model = "models/player/police.mdl",
			allegiance = "Hostiles",
			faction = "Replika",
			level = 3,
			ac = 16,
			maxHp = 35,
			speed = 25,
			perception = 5,
			attackMod = 6,
			allowInspect = false,
			knownPublicly = false,
			weaponClass = "",
			languages = {
				language_sig_eusan = 100
			},
			defaultSpeakLanguage = "language_sig_eusan",
			anims = {
				idle_unarmed = "idle_all",
				idle_armed = "idle_all",
				combat_idle_unarmed = "idle_all",
				combat_idle_armed = "idle_all"
			},
			sequence = "idle_all"
		})
	end

	if (!rpg.centPresets["corrupt_replika"]) then
		rpg.SaveCentPreset("corrupt_replika", {
			name = "Corrupted Replika",
			unrecognizedName = "Twisted Figure",
			description = "A gestalt-infected unit.",
			model = "models/player/zombie_classic.mdl",
			allegiance = "Hostiles",
			faction = "Replika",
			level = 5,
			ac = 18,
			maxHp = 55,
			speed = 20,
			perception = 4,
			attackMod = 8,
			allowInspect = false,
			knownPublicly = false,
			languages = {
				language_sig_corruption = 80,
				language_sig_eusan = 40
			},
			defaultSpeakLanguage = "language_sig_corruption",
			anims = {
				idle_unarmed = "idle_all",
				idle_armed = "idle_all",
				combat_idle_unarmed = "idle_all",
				combat_idle_armed = "idle_all"
			}
		})
	end
end

local function bootPresets()
	rpg.LoadCentPresets(function(ok)
		if (ok) then
			seedDefaultPresets()
		end
	end)
end

hook.Add("DatabaseConnected", "ixSf2eCentPresetsDb", function()
	rpg.EnsureCentPresetTable(function()
		bootPresets()
	end)
end)

-- DatabaseConnected can fire before this plugin's hooks exist (or after lua_refresh).
hook.Add("InitializedPlugins", "ixSf2eDefaultCentPresets", function()
	bootPresets()
end)

hook.Add("InitPostEntity", "ixSf2eLoadCentPresets", function()
	bootPresets()
end)
