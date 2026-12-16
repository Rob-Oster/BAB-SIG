--[[
	Portable volumes (diskettes, disks). Volume ID lives on the item and in DB
	so the same diskette can be brought to another server that shares the database.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.volumes = ix.cs.volumes or {}

local function adapter()
	return ix.db and ix.db.config and ix.db.config.adapter or "sqlite"
end

local function isSQLite()
	return adapter() == "sqlite"
end

local function encode(tbl)
	return util.TableToJSON(tbl or {}) or "{}"
end

local function decode(str)
	if (!isstring(str) or str == "") then
		return {}
	end

	return util.JSONToTable(str) or {}
end

function ix.cs.volumes.Create(label, kind, meta, callback)
	local volumeId = ix.cs.NewID("v")
	local now = os.time()
	label = label or "Removable Disk"
	kind = kind or "diskette"
	meta = meta or {}

	if (isSQLite()) then
		sql.Query(string.format([[
			INSERT OR REPLACE INTO `ix_cs_volumes`
			(`volume_id`,`label`,`kind`,`meta_json`,`updated_at`)
			VALUES (%s,%s,%s,%s,%d)
		]],
			sql.SQLStr(volumeId),
			sql.SQLStr(label),
			sql.SQLStr(kind),
			sql.SQLStr(encode(meta)),
			now
		))

		ix.cs.fs.WriteNode("volume", volumeId, "/", "dir", {label = label}, function()
			if (callback) then callback(volumeId) end
		end)

		return
	end

	local q = mysql:Insert("ix_cs_volumes")
		q:Insert("volume_id", volumeId)
		q:Insert("label", label)
		q:Insert("kind", kind)
		q:Insert("meta_json", encode(meta))
		q:Insert("updated_at", now)
		q:Callback(function()
			ix.cs.fs.WriteNode("volume", volumeId, "/", "dir", {label = label}, function()
				if (callback) then callback(volumeId) end
			end)
		end)
	q:Execute()
end

function ix.cs.volumes.Load(volumeId, callback)
	if (!isstring(volumeId) or volumeId == "") then
		if (callback) then callback(nil) end
		return
	end

	local function pack(row)
		if (!row) then
			return nil
		end

		return {
			volumeId = row.volume_id,
			label = row.label,
			kind = row.kind,
			meta = decode(row.meta_json)
		}
	end

	if (isSQLite()) then
		local rows = sql.Query("SELECT * FROM `ix_cs_volumes` WHERE `volume_id` = " .. sql.SQLStr(volumeId) .. " LIMIT 1")

		if (callback) then
			callback(istable(rows) and pack(rows[1]) or nil)
		end

		return
	end

	local q = mysql:Select("ix_cs_volumes")
		q:Where("volume_id", volumeId)
		q:Limit(1)
		q:Callback(function(result)
			if (callback) then
				callback(istable(result) and pack(result[1]) or nil)
			end
		end)
	q:Execute()
end

local function VolumeMetaFromItem(item)
	local skin = (item.GetSkin and item:GetSkin()) or item.skin or 2
	local capacity = (item.GetCapacity and item:GetCapacity()) or ix.cs.GetDisketteCapacity(skin)

	return {
		skin = skin,
		capacity = capacity,
		packages = (item.GetPackages and item:GetPackages()) or {}
	}
end

--- Ensure an inventory item has a volume_id (creates DB volume on first need).
function ix.cs.volumes.EnsureItemVolume(item, callback)
	if (!item) then
		if (callback) then callback(nil) end
		return
	end

	local existing = item:GetData("csVolumeId")
	local label = (item.GetName and item:GetName()) or "Diskette"
	local meta = VolumeMetaFromItem(item)

	if (isstring(existing) and existing != "") then
		ix.cs.volumes.Load(existing, function(vol)
			if (vol) then
				if (callback) then callback(existing, vol) end
			else
				-- Orphaned id — recreate.
				ix.cs.volumes.Create(label, "diskette", meta, function(id)
					item:SetData("csVolumeId", id)
					if (callback) then callback(id) end
				end)
			end
		end)

		return
	end

	ix.cs.volumes.Create(label, "diskette", meta, function(id)
		item:SetData("csVolumeId", id)
		if (callback) then callback(id) end
	end)
end
