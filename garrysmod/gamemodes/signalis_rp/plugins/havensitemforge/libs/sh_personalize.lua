-- Admin Personalization Tool: instance-only edits (keeps uniqueID + definition).

ix.itemforge = ix.itemforge or {}

ix.itemforge.PERSONALIZE_TOOL_UID = "admin_personalization_tool"

ix.itemforge.PERSONALIZE_SF_KEYS = {
	"sfDamage", "sfDamageType", "sfDamageBonus", "sfAttackBonus", "sfAttackMod", "sfToHitBonus",
	"sfAcBonus", "sfDexCap", "sfSpeedPenalty", "sfSpeedBonus", "sfBulk", "sfStrength",
	"sfArmorCategory", "sfCheckPenalty", "sfCategory", "sfGroup", "sfRange", "sfReload",
	"sfHands", "sfTraits", "sfMelee", "sfMagazine", "sfExpend", "sfAreaExpend", "sfGrenade", "sfHardness", "sfCombat",
	"sfBurstRadius", "sfReach", "sfBayonet", "sfBayonetDamage", "sfBayonetDamageType",
	"sfMeleeDamage", "sfMeleeDamageType", "sfRangedDamage", "sfRangedDamageType",
}

local NUMERIC_SF = {
	sfDamageBonus = true, sfAttackBonus = true, sfToHitBonus = true, sfAcBonus = true,
	sfDexCap = true, sfSpeedPenalty = true, sfSpeedBonus = true, sfBulk = true,
	sfStrength = true, sfCheckPenalty = true, sfRange = true, sfReload = true, sfHands = true,
	sfMagazine = true, sfExpend = true, sfAreaExpend = true, sfHardness = true, sfBurstRadius = true, sfReach = true,
}

local BOOL_SF = {
	sfMelee = true,
	sfGrenade = true,
	sfCombat = true,
	sfBayonet = true,
}

function ix.itemforge.PlayerHasPersonalizationTool(client)
	if not IsValid(client) then return false end
	local char = client.GetCharacter and client:GetCharacter()
	if not char then return false end
	local inv = char.GetInventory and char:GetInventory()
	if not inv then return false end

	-- onlyMain = true: tool must be in the character's main inventory, not a bag.
	local found = inv:GetItemsByUniqueID(ix.itemforge.PERSONALIZE_TOOL_UID, true)
	return istable(found) and next(found) ~= nil
end

function ix.itemforge.ParseKeyedMapText(text)
	local out = {}
	if not isstring(text) or text:Trim() == "" then
		return out
	end

	for line in string.gmatch(text, "[^\r\n]+") do
		line = line:Trim()
		if line == "" then continue end

		local key, val = string.match(line, "^%s*([^=:]+)%s*[=:]%s*(.-)%s*$")
		if not key then continue end

		key = tostring(key):Trim()
		val = tostring(val):Trim()
		local nKey = tonumber(key)
		local nVal = tonumber(val)
		out[nKey ~= nil and nKey or key] = nVal ~= nil and nVal or val
	end

	return out
end

function ix.itemforge.KeyedMapToText(tbl)
	if not istable(tbl) or table.IsEmpty(tbl) then
		return ""
	end

	local keys = {}
	for k in pairs(tbl) do
		keys[#keys + 1] = k
	end

	table.sort(keys, function(a, b)
		local na, nb = tonumber(a), tonumber(b)
		if na and nb then return na < nb end
		return tostring(a) < tostring(b)
	end)

	local lines = {}
	for _, k in ipairs(keys) do
		lines[#lines + 1] = tostring(k) .. "=" .. tostring(tbl[k])
	end

	return table.concat(lines, "\n")
end

function ix.itemforge.ItemDefinitionHasSfFields(item)
	if not istable(item) then return false end

	local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]

	-- Weapons / combat items should always expose the SF editor so broken 0d0 placeholders can be fixed.
	if item.isWeapon or item.class or item.weaponCategory
		or (def and (def.isWeapon or def.class or def.weaponCategory)) then
		return true
	end

	if rpg and rpg.ItemHasSfFields then
		if def and rpg.ItemHasSfFields(def) then
			return true
		end
		return rpg.ItemHasSfFields(item) == true
	end

	for _, key in ipairs(ix.itemforge.PERSONALIZE_SF_KEYS) do
		if item[key] ~= nil then
			return true
		end
		if item.GetData and item:GetData(key, nil) ~= nil then
			return true
		end
	end

	return false
end

function ix.itemforge.GetInstancePersonalizeSnapshot(item)
	if not istable(item) then return {} end

	local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]
	local function dataOr(key, fallback)
		local v = item.GetData and item:GetData(key, nil) or nil
		if v ~= nil and v ~= "" then return v end
		if istable(item.data) and item.data[key] ~= nil and item.data[key] ~= "" then
			return item.data[key]
		end
		return fallback
	end

	local rawEx = nil
	if istable(item.data) and item.data.exRender ~= nil then
		rawEx = item.data.exRender
	elseif item.GetData then
		-- GetData returns nil when unset; false is a real instance override.
		local v = item:GetData("exRender", nil)
		if v ~= nil then rawEx = v end
	end

	local rawCam = dataOr("iconCam", nil)
	if not istable(rawCam) then rawCam = nil end

	local snap = {
		customName = dataOr("customName", nil) or "",
		quality = dataOr("quality", nil) or "",
		model = dataOr("model", nil) or "",
		skin = dataOr("skin", nil),
		bodygroup = dataOr("bodygroup", nil),
		submaterial = dataOr("submaterial", nil),
		customDescription = dataOr("customDescription", nil) or "",
		notes = dataOr("notes", nil) or "",
		weight = dataOr("weight", nil),
		gridW = dataOr("gridW", nil) or "",
		gridH = dataOr("gridH", nil) or "",
		-- nil = inherit definition; true/false = instance override only
		exRender = rawEx,
		iconCam = rawCam,
		sf = {},
	}

	if snap.weight == nil and def and def.weight ~= nil then
		snap.weight = def.weight
	elseif snap.weight == nil and item.weight ~= nil then
		snap.weight = item.weight
	end

	if not istable(snap.bodygroup) then snap.bodygroup = {} end
	if not istable(snap.submaterial) then snap.submaterial = {} end

	if ix.itemforge.ItemDefinitionHasSfFields(item) or ix.itemforge.ItemDefinitionHasSfFields(def) then
		for _, key in ipairs(ix.itemforge.PERSONALIZE_SF_KEYS) do
			local v = dataOr(key, nil)
			if v == nil and def then
				v = def[key]
			end
			if v == nil then
				v = item[key]
			end
			snap.sf[key] = v
		end
	end

	return snap
end

local function setOrClearData(item, key, value)
	if value == nil then
		item:SetData(key, nil)
		return
	end

	if isstring(value) and value:Trim() == "" then
		item:SetData(key, nil)
		return
	end

	item:SetData(key, value)
end

--- Parse Icon Forge / Helix clipboard dumps into a serializable iconCam table.
--- Accepts full `ITEM.iconCam = { ... }` blocks or bare `{ pos = Vector(...), ... }`.
function ix.itemforge.ParseIconForgeClipboard(text)
	if not isstring(text) then
		return nil
	end

	text = text:Trim()
	if text == "" then
		return nil
	end

	local function num(s)
		return tonumber((tostring(s or ""):gsub("[^%d%-%+%.eE]", "")))
	end

	local function grabVec(blob, key)
		-- Vector(x, y, z) or {x, y, z} / {x=..,y=..,z=..} after key =
		local patt = key .. "%s*=%s*Vector%s*%(%s*([^%)]*)%)"
		local inside = blob:match(patt)
		if not inside then
			patt = key .. "%s*=%s*{%s*([%d%.,%s%-]+)}"
			inside = blob:match(patt)
		end
		if not inside then
			local x = blob:match(key .. "%s*=%s*{[^}]*x%s*=%s*([%d%.%-]+)")
			local y = blob:match(key .. "%s*=%s*{[^}]*y%s*=%s*([%d%.%-]+)")
			local z = blob:match(key .. "%s*=%s*{[^}]*z%s*=%s*([%d%.%-]+)")
			if x and y and z then
				return {x = num(x) or 0, y = num(y) or 0, z = num(z) or 0}
			end
			return nil
		end

		local parts = {}
		for part in string.gmatch(inside, "[^,]+") do
			parts[#parts + 1] = num(part) or 0
		end

		if #parts >= 3 then
			return {x = parts[1], y = parts[2], z = parts[3]}
		end

		return nil
	end

	local function grabAng(blob, key)
		local patt = key .. "%s*=%s*Angle%s*%(%s*([^%)]*)%)"
		local inside = blob:match(patt)
		if not inside then
			patt = key .. "%s*=%s*{%s*([%d%.,%s%-]+)}"
			inside = blob:match(patt)
		end
		if not inside then
			local p = blob:match(key .. "%s*=%s*{[^}]*p%s*=%s*([%d%.%-]+)")
			local y = blob:match(key .. "%s*=%s*{[^}]*y%s*=%s*([%d%.%-]+)")
			local r = blob:match(key .. "%s*=%s*{[^}]*r%s*=%s*([%d%.%-]+)")
			if p and y and r then
				return {p = num(p) or 0, y = num(y) or 0, r = num(r) or 0}
			end
			return nil
		end

		local parts = {}
		for part in string.gmatch(inside, "[^,]+") do
			parts[#parts + 1] = num(part) or 0
		end

		if #parts >= 3 then
			return {p = parts[1], y = parts[2], r = parts[3]}
		end

		return nil
	end

	local function grabFov(blob)
		local f = blob:match("fov%s*=%s*([%d%.%-]+)")
			or blob:match("cam_fov%s*=%s*([%d%.%-]+)")
		return f and num(f) or nil
	end

	-- Prefer an iconCam / IconCam assignment block when present.
	local block = text:match("[Ii]con[Cc]am%s*=%s*(%b{})")
		or text:match("ITEM%.[Ii]con[Cc]am%s*=%s*(%b{})")
		or text

	local pos = grabVec(block, "pos") or grabVec(block, "cam_pos")
	local ang = grabAng(block, "ang") or grabAng(block, "cam_ang")
	local fov = grabFov(block)

	if not pos and not ang and not (fov and fov > 0) then
		return nil
	end

	local out = {}
	if pos then out.pos = pos end
	if ang then out.ang = ang end
	if fov and fov > 0 then out.fov = fov end

	return out
end

--- Pretty-print an instance iconCam for the personalize paste box.
function ix.itemforge.FormatIconCamClipboard(iconCam)
	if not istable(iconCam) then
		return ""
	end

	local pos = iconCam.pos or iconCam.cam_pos
	local ang = iconCam.ang or iconCam.cam_ang
	local fov = iconCam.fov or iconCam.cam_fov
	local lines = {"ITEM.iconCam = {"}

	if istable(pos) or isvector(pos) then
		lines[#lines + 1] = string.format("\tpos = Vector(%.4f, %.4f, %.4f),",
			tonumber(pos.x or pos[1]) or 0,
			tonumber(pos.y or pos[2]) or 0,
			tonumber(pos.z or pos[3]) or 0)
	end

	if istable(ang) or isangle(ang) then
		lines[#lines + 1] = string.format("\tang = Angle(%.4f, %.4f, %.4f),",
			tonumber(ang.p or ang[1]) or 0,
			tonumber(ang.y or ang[2]) or 0,
			tonumber(ang.r or ang[3]) or 0)
	end

	if fov and tonumber(fov) and tonumber(fov) > 0 then
		lines[#lines + 1] = string.format("\tfov = %s,", tostring(tonumber(fov)))
	end

	lines[#lines + 1] = "}"
	return table.concat(lines, "\n")
end

--- Cache id for per-instance baked icons (never collides with definition uniqueID).
function ix.itemforge.GetInstanceIconCacheID(item)
	local id = istable(item) and (item.GetID and item:GetID() or item.id) or nil
	id = tonumber(id) or 0
	if id <= 0 then return nil end
	return "ixinst_" .. tostring(id)
end

function ix.itemforge.NormalizePersonalizePayload(payload)
	payload = istable(payload) and payload or {}
	local out = {}

	if payload.customName ~= nil then
		out.customName = isstring(payload.customName) and payload.customName:Trim() or tostring(payload.customName or "")
	end
	if payload.quality ~= nil then
		out.quality = isstring(payload.quality) and payload.quality:Trim() or tostring(payload.quality or "")
	end
	if payload.model ~= nil then
		out.model = isstring(payload.model) and payload.model:Trim() or tostring(payload.model or "")
	end
	if payload.skin ~= nil then
		-- Blank / invalid clears the override so the definition skin wins.
		local skinNumber = (payload.skin ~= "") and tonumber(payload.skin) or nil
		out.skin = (skinNumber and skinNumber >= 0) and math.floor(skinNumber) or ""
	end
	if payload.customDescription ~= nil then
		out.customDescription = isstring(payload.customDescription) and payload.customDescription or tostring(payload.customDescription or "")
	end
	if payload.notes ~= nil then
		out.notes = isstring(payload.notes) and payload.notes or tostring(payload.notes or "")
	end

	if payload.weight ~= nil then
		if payload.weight == "" or payload.weight == nil then
			out.weight = ""
		else
			local weightNumber = tonumber(payload.weight)
			-- Blank / invalid clears the override so the definition weight wins.
			out.weight = (weightNumber ~= nil and weightNumber >= 0) and weightNumber or ""
		end
	end

	local function gridNumber(value)
		if value == nil or value == "" then
			return ""
		end

		local number = tonumber(value)

		if not number or number < 1 then
			return ""
		end

		return math.floor(number)
	end

	if payload.gridW ~= nil then
		out.gridW = gridNumber(payload.gridW)
	end

	if payload.gridH ~= nil then
		out.gridH = gridNumber(payload.gridH)
	end

	if payload.bodygroup ~= nil then
		if isstring(payload.bodygroup) then
			out.bodygroup = ix.itemforge.ParseKeyedMapText(payload.bodygroup)
		elseif istable(payload.bodygroup) then
			out.bodygroup = payload.bodygroup
		else
			out.bodygroup = {}
		end
	end

	if payload.submaterial ~= nil then
		if isstring(payload.submaterial) then
			out.submaterial = ix.itemforge.ParseKeyedMapText(payload.submaterial)
		elseif istable(payload.submaterial) then
			out.submaterial = payload.submaterial
		else
			out.submaterial = {}
		end
	end

	local function parseBool(v)
		if v == nil then
			return nil
		end

		if isbool(v) then
			return v
		end

		if isnumber(v) then
			if v == 1 then return true end
			if v == 0 then return false end
			return nil
		end

		local s = string.lower(string.Trim(tostring(v)))

		if s == "" then
			return nil
		end

		-- Strict only — tobool("200d8") would be true and turn a gun into a grenade.
		if s == "1" or s == "true" or s == "yes" then
			return true
		end

		if s == "0" or s == "false" or s == "no" then
			return false
		end

		return nil
	end

	if istable(payload.sf) then
		out.sf = {}
		for _, key in ipairs(ix.itemforge.PERSONALIZE_SF_KEYS) do
			if payload.sf[key] ~= nil then
				local v = payload.sf[key]
				if BOOL_SF[key] then
					local b = parseBool(v)
					out.sf[key] = (b == nil) and "" or b
				elseif NUMERIC_SF[key] then
					if v == nil or v == "" then
						out.sf[key] = ""
					else
						local n = tonumber(v)
						-- Invalid numbers clear instead of writing nil-noise / wrong keys.
						out.sf[key] = (n != nil) and n or ""
					end
				elseif key == "sfTraits" then
					if istable(v) then
						out.sf[key] = v
					elseif isstring(v) then
						local traits = {}
						for part in string.gmatch(v, "[^,]+") do
							part = part:Trim()
							if part ~= "" then traits[#traits + 1] = part end
						end
						out.sf[key] = traits
					else
						out.sf[key] = {}
					end
				else
					out.sf[key] = v
				end
			end
		end
	end

	-- Tri-state instance exRender: blank = inherit definition, true/false = override.
	if payload.exRender ~= nil then
		if payload.exRender == "" or payload.exRender == "inherit" or payload.exRender == "default" then
			out.exRender = ""
		else
			local b = parseBool(payload.exRender)
			-- Unknown text → treat as inherit (do not stamp a bad bool).
			out.exRender = (b == nil) and "" or b
		end
	end

	-- iconCam: table, clipboard string, or blank to clear. Bad paste = leave unchanged.
	if payload.iconCam ~= nil then
		if isstring(payload.iconCam) then
			local trimmed = payload.iconCam:Trim()
			if trimmed == "" then
				out.iconCam = ""
			else
				local parsed = ix.itemforge.ParseIconForgeClipboard(trimmed)
				if parsed then
					out.iconCam = parsed
				end
			end
		elseif istable(payload.iconCam) then
			if table.IsEmpty(payload.iconCam) then
				out.iconCam = ""
			else
				out.iconCam = payload.iconCam
			end
		elseif payload.iconCam == false then
			out.iconCam = ""
		end
	elseif payload.iconCamRaw ~= nil then
		local trimmed = isstring(payload.iconCamRaw) and payload.iconCamRaw:Trim() or ""
		if trimmed == "" then
			out.iconCam = ""
		else
			local parsed = ix.itemforge.ParseIconForgeClipboard(trimmed)
			if parsed then
				out.iconCam = parsed
			end
		end
	end

	return out
end

function ix.itemforge.ApplyInstancePersonalization(item, payload)
	if not istable(item) or not item.SetData then return false, "invalid item" end
	payload = ix.itemforge.NormalizePersonalizePayload(payload)

	if payload.customName ~= nil then
		setOrClearData(item, "customName", payload.customName)
	end
	if payload.quality ~= nil then
		setOrClearData(item, "quality", payload.quality)
	end
	if payload.model ~= nil then
		setOrClearData(item, "model", payload.model)
	end
	if payload.skin ~= nil then
		setOrClearData(item, "skin", payload.skin)
	end
	if payload.customDescription ~= nil then
		setOrClearData(item, "customDescription", payload.customDescription)
	end
	if payload.notes ~= nil then
		setOrClearData(item, "notes", payload.notes)
	end

	if payload.exRender ~= nil then
		if payload.exRender == "" then
			item:SetData("exRender", nil)
		else
			item:SetData("exRender", payload.exRender and true or false)
		end
	end

	if payload.iconCam ~= nil then
		if payload.iconCam == "" or not istable(payload.iconCam) or table.IsEmpty(payload.iconCam) then
			item:SetData("iconCam", nil)
		else
			item:SetData("iconCam", payload.iconCam)
		end
	end

	if payload.weight ~= nil then
		setOrClearData(item, "weight", payload.weight)
	end

	local sizeChanged = payload.gridW ~= nil or payload.gridH ~= nil

	if sizeChanged then
		local previousW = item:GetData("gridW", nil)
		local previousH = item:GetData("gridH", nil)

		if payload.gridW ~= nil then
			setOrClearData(item, "gridW", payload.gridW)
		end

		if payload.gridH ~= nil then
			setOrClearData(item, "gridH", payload.gridH)
		end

		if item.TryRefitGrid and not item:TryRefitGrid() then
			setOrClearData(item, "gridW", previousW)
			setOrClearData(item, "gridH", previousH)

			if item.ApplyGridOrientation then
				item:ApplyGridOrientation()
			end

			return false, "Item doesn't fit at that size."
		end
	end

	if payload.bodygroup ~= nil then
		if istable(payload.bodygroup) and not table.IsEmpty(payload.bodygroup) then
			item:SetData("bodygroup", payload.bodygroup)
		else
			item:SetData("bodygroup", nil)
		end
	end

	if payload.submaterial ~= nil then
		if istable(payload.submaterial) and not table.IsEmpty(payload.submaterial) then
			item:SetData("submaterial", payload.submaterial)
		else
			item:SetData("submaterial", nil)
		end
	end

	if istable(payload.sf) then
		local def = item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID]
		local function sameValue(a, b)
			if istable(a) or istable(b) then
				return util.TableToJSON(a or {}) == util.TableToJSON(b or {})
			end
			if isbool(a) or isbool(b) then
				return tobool(a) == tobool(b)
			end
			local na, nb = tonumber(a), tonumber(b)
			if na ~= nil and nb ~= nil then
				return na == nb
			end
			return tostring(a or "") == tostring(b or "")
		end

		for key, value in pairs(payload.sf) do
			local defVal = def and def[key] or nil

			-- Blank / invalid → clear instance override so the definition wins.
			-- Do NOT write false for blank bools (that stamped sfGrenade/sfCombat false/true wrongly).
			if value == nil or value == "" or (istable(value) and table.IsEmpty(value)) then
				item:SetData(key, nil)
			elseif sameValue(value, defVal) then
				-- Matches definition: no need for an instance override.
				item:SetData(key, nil)
			else
				item:SetData(key, value)
			end
		end
	end

	if SERVER and ix.itemforge.ApplyPersonalizeWorldEntity then
		ix.itemforge.ApplyPersonalizeWorldEntity(item)
	end

	return true
end

--- Helix SetNetVar silently drops any table that contains a function (CheckBadType).
--- World tooltips read entity:GetNetVar("data"), so strip unsafe values before networking.
function ix.itemforge.SanitizeItemDataForNet(data)
	local out = {}
	if not istable(data) then
		return out
	end

	local function copyValue(value, depth)
		if depth > 4 then
			return nil
		end

		if isfunction(value) then
			return nil
		end

		if isnumber(value) or isstring(value) or isbool(value) then
			return value
		end

		if IsColor and IsColor(value) then
			return Color(value.r or 255, value.g or 255, value.b or 255, value.a or 255)
		end

		if istable(value) then
			local nested = {}

			for k, v in pairs(value) do
				if isfunction(k) or isfunction(v) then
					continue
				end

				if isnumber(k) or isstring(k) then
					local copied = copyValue(v, depth + 1)
					if copied ~= nil then
						nested[k] = copied
					end
				end
			end

			return nested
		end

		return nil
	end

	for key, value in pairs(data) do
		if isfunction(key) or isfunction(value) then
			continue
		end

		if not (isnumber(key) or isstring(key)) then
			continue
		end

		local copied = copyValue(value, 0)
		if copied ~= nil then
			out[key] = copied
		end
	end

	return out
end

function ix.itemforge.SyncItemDataToWorldEntity(item, entity)
	if not SERVER or not istable(item) then
		return false
	end

	entity = entity or (item.GetEntity and item:GetEntity()) or item.entity
	if not IsValid(entity) or not entity.SetNetVar then
		return false
	end

	local sanitized = ix.itemforge.SanitizeItemDataForNet(item.data or {})
	entity:SetNetVar("data", sanitized)

	-- Nested data tables can drop/omit long strings on some clients; mirror description
	-- as its own netvar so world tooltips match inventory instance text.
	local custDesc = sanitized.customDescription
	if isstring(custDesc) and custDesc:Trim() ~= "" then
		entity:SetNetVar("ixCustDesc", custDesc)
	else
		entity:SetNetVar("ixCustDesc", "")
	end

	return true
end

--- Resolve instance customDescription from item data and/or world entity netvars.
function ix.itemforge.ResolveCustomDescription(item)
	if not istable(item) then
		return nil
	end

	local custom = nil

	if item.GetData then
		custom = item:GetData("customDescription", nil)
	end

	if (custom == nil or custom == "") and istable(item.data) then
		custom = item.data.customDescription
	end

	local entity = item.entity
	if (custom == nil or custom == "") and IsValid(entity) and entity.GetNetVar then
		custom = entity:GetNetVar("ixCustDesc", nil)

		if (custom == nil or custom == "") then
			local netData = entity:GetNetVar("data", {})
			custom = istable(netData) and netData.customDescription or nil
		end
	end

	if isstring(custom) and custom:Trim() ~= "" then
		return custom
	end

	return nil
end

function ix.itemforge.ApplyPersonalizeWorldEntity(item)
	if not SERVER or not istable(item) then return end

	local entity = item.GetEntity and item:GetEntity() or item.entity
	if not IsValid(entity) then return end

	local mdl = item.GetModel and item:GetModel() or item.model
	if isstring(mdl) and mdl ~= "" and entity.SetModel then
		entity:SetModel(mdl)
	end

	if item.GetSkin and entity.SetSkin then
		entity:SetSkin(tonumber(item:GetSkin()) or 0)
	end

	local bg = item.GetData and item:GetData("bodygroup", nil) or nil
	if not istable(bg) or table.IsEmpty(bg) then
		local def = item.uniqueID and ix.item.list[item.uniqueID]
		bg = (def and istable(def.bodygroup) and def.bodygroup) or {}
	end

	if istable(bg) then
		for k, v in pairs(bg) do
			local idx = isnumber(k) and k or (entity.FindBodygroupByName and entity:FindBodygroupByName(tostring(k)))
			if idx ~= nil and idx >= 0 then
				entity:SetBodygroup(idx, tonumber(v) or 0)
			end
		end
	end

	local submat = item.GetData and item:GetData("submaterial", nil) or nil
	if not istable(submat) or table.IsEmpty(submat) then
		local def = item.uniqueID and ix.item.list[item.uniqueID]
		submat = def and istable(def.submaterial) and def.submaterial or nil
	end

	local mat = item.GetData and item:GetData("material", nil) or nil
	if not isstring(mat) or mat == "" then
		local def = item.uniqueID and ix.item.list[item.uniqueID]
		mat = def and def.material or item.material
	end

	local col = item.GetData and item:GetData("color", nil) or nil
	if not istable(col) then
		local def = item.uniqueID and ix.item.list[item.uniqueID]
		col = (def and istable(def.color) and def.color) or (istable(item.color) and item.color) or nil
	end

	if ix.itemforge.ApplyMaterialSubmaterialColor and (mat or (submat and not table.IsEmpty(submat)) or col) then
		ix.itemforge.ApplyMaterialSubmaterialColor(entity, mat, submat, col)
	end

	-- Always re-push sanitized instance data so notes / customDescription reach clients.
	ix.itemforge.SyncItemDataToWorldEntity(item, entity)
end

local PERSONALIZE_FUNC = {
	name = "Personalize",
	tip = "Edit this item instance without changing its definition.",
	icon = "icon16/pencil.png",
	OnCanRun = function(item)
		local client = item.player
		if not IsValid(client) then return false end
		if item.uniqueID == ix.itemforge.PERSONALIZE_TOOL_UID then return false end
		return ix.itemforge.PlayerHasPersonalizationTool(client)
	end,
	OnClick = function(item)
		if CLIENT and ix.itemforge.OpenPersonalizeEditor then
			ix.itemforge.OpenPersonalizeEditor(item)
		end
		return false
	end,
	OnRun = function()
		return false
	end,
}

function ix.itemforge.InjectPersonalizeFunction(itemTable)
	if not istable(itemTable) or not itemTable.uniqueID then return end
	if itemTable.uniqueID == ix.itemforge.PERSONALIZE_TOOL_UID then return end

	itemTable.functions = itemTable.functions or {}
	itemTable.functions.Personalize = PERSONALIZE_FUNC
end

-- Definition GetDescription (equipment, weapons, forge notes wrap, etc.) shadows META.
-- Wrap each definition so instance customDescription wins for inventory AND world tooltips.
function ix.itemforge.InjectPersonalizeDescription(itemTable)
	if not istable(itemTable) or not itemTable.uniqueID then return end
	if itemTable.uniqueID == ix.itemforge.PERSONALIZE_TOOL_UID then return end

	if itemTable._ixForgeCustDescWrapped and itemTable.GetDescription == itemTable._ixForgeCustDescFn then
		return
	end

	local base = itemTable.GetDescription
	itemTable._ixForgeCustDescBase = base

	local function wrapped(self, ...)
		local custom = ix.itemforge.ResolveCustomDescription and ix.itemforge.ResolveCustomDescription(self)

		if isstring(custom) and custom ~= "" then
			return custom
		end

		if isfunction(base) then
			return base(self, ...)
		end

		return self.description or ""
	end

	itemTable.GetDescription = wrapped
	itemTable._ixForgeCustDescFn = wrapped
	itemTable._ixForgeCustDescWrapped = true
end

function ix.itemforge.InjectPersonalizeIntoAllItems()
	if not ix.item or not ix.item.list then return end

	for _, itemTable in pairs(ix.item.list) do
		ix.itemforge.InjectPersonalizeFunction(itemTable)
		ix.itemforge.InjectPersonalizeDescription(itemTable)
	end
end

-- Instance data overrides for display (definition unchanged).
-- Refresh-safe: only capture a new base when Helix replaced our wrapper.
local function ixForgeInstallPersonalizeMeta()
	if not ix.meta or not ix.meta.item then
		return
	end

	local META = ix.meta.item

	local function forgeGetName(self)
		if self.GetData then
			local n = self:GetData("customName", nil)
			if isstring(n) and n ~= "" then
				return n
			end
		end

		local base = META._ixForgePersonalizeNameBase
		if isfunction(base) then
			return base(self)
		end

		return "Invalid"
	end

	local function forgeGetDescription(self)
		local d = ix.itemforge.ResolveCustomDescription and ix.itemforge.ResolveCustomDescription(self)
		if isstring(d) and d ~= "" then
			return d
		end

		local base = META._ixForgePersonalizeDescBase
		if isfunction(base) then
			return base(self)
		end
	end

	local function forgeGetModel(self)
		if self.GetData then
			local m = self:GetData("model", nil)
			if isstring(m) and m ~= "" then
				return m
			end
		end

		local base = META._ixForgePersonalizeModelBase
		if isfunction(base) then
			return base(self)
		end
	end

	-- Instance skin override (data.skin). Definitions that define their own GetSkin keep priority.
	local function forgeGetSkin(self)
		if self.GetData then
			local raw = self:GetData("skin", nil)
			if raw ~= nil and raw ~= "" then
				local n = tonumber(raw)
				if n then
					return math.max(0, math.floor(n))
				end
			end
		end

		local base = META._ixForgePersonalizeSkinBase
		if isfunction(base) then
			return base(self)
		end

		return self.skin or 0
	end

	if META.GetSkin ~= META._ixForgePersonalizeGetSkinFn then
		META._ixForgePersonalizeSkinBase = META.GetSkin
	end
	META.GetSkin = forgeGetSkin
	META._ixForgePersonalizeGetSkinFn = forgeGetSkin

	if META.GetName ~= META._ixForgePersonalizeGetNameFn then
		META._ixForgePersonalizeNameBase = META.GetName
	end
	META.GetName = forgeGetName
	META._ixForgePersonalizeGetNameFn = forgeGetName

	if META.GetDescription ~= META._ixForgePersonalizeGetDescFn then
		META._ixForgePersonalizeDescBase = META.GetDescription
	end
	META.GetDescription = forgeGetDescription
	META._ixForgePersonalizeGetDescFn = forgeGetDescription

	if META.GetModel ~= META._ixForgePersonalizeGetModelFn then
		META._ixForgePersonalizeModelBase = META.GetModel
	end
	META.GetModel = forgeGetModel
	META._ixForgePersonalizeGetModelFn = forgeGetModel

	-- Do NOT replace META.SetData.
	-- A prior "force stock Helix SetData" wipe destroyed writing/spy shadow saves:
	-- pages live in ixWritingWorldShadow after StripWorldItemData, then Helix
	-- util.TableToJSON(self.data) wrote SQL without pages → blank books/papers
	-- after restart. World tooltip customDescription is handled in
	-- ApplyPersonalizeWorldEntity / OnItemSpawned instead.
	META._ixForgePersonalizeSetDataBase = nil
	META._ixForgePersonalizeSetDataFn = nil
end

ixForgeInstallPersonalizeMeta()

-- Instance SF overrides are merged in rpg.ResolveItemSfSource (havensrpgsystem).

hook.Add("InitializedPlugins", "ixItemForgePersonalizeInject", function()
	ixForgeInstallPersonalizeMeta()
	ix.itemforge.InjectPersonalizeIntoAllItems()
end)

if SERVER and not ix.itemforge._personalizeWorldDataHooked then
	ix.itemforge._personalizeWorldDataHooked = true

	-- Helix ENT:SetItem copies raw item.data into the netvar; sanitize after spawn so
	-- customDescription / notes / weight survive CheckBadType.
	hook.Add("OnItemSpawned", "ixItemForgeSyncWorldData", function(entity)
		if not IsValid(entity) or entity:GetClass() ~= "ix_item" then
			return
		end

		local item = ix.item.instances and ix.item.instances[entity.ixItemID]
		if not item then
			return
		end

		ix.itemforge.ApplyPersonalizeWorldEntity(item)
	end)
end

if SERVER and not ix.itemforge._personalizeNetRegistered then
	ix.itemforge._personalizeNetRegistered = true
	util.AddNetworkString("ixItemForgePersonalizeApply")
	util.AddNetworkString("ixItemForgePersonalizeIconRefresh")

	net.Receive("ixItemForgePersonalizeApply", function(_, ply)
		if not IsValid(ply) then return end
		if not ix.itemforge.PlayerHasPersonalizationTool(ply) then
			ply:Notify("You need the Admin Personalization Tool in your main inventory.")
			return
		end

		local itemID = net.ReadUInt(32)
		local payload = net.ReadTable()
		local item = ix.item.instances and ix.item.instances[itemID]
		if not item then
			ply:Notify("Item not found.")
			return
		end

		if item.uniqueID == ix.itemforge.PERSONALIZE_TOOL_UID then
			ply:Notify("You cannot personalize the tool itself.")
			return
		end

		-- Must own the item (any inventory they own) or be near a world instance.
		local ownerOk = false
		local owner = item.GetOwner and item:GetOwner()
		if IsValid(owner) and owner == ply then
			ownerOk = true
		end

		if not ownerOk then
			local ent = item.GetEntity and item:GetEntity() or item.entity
			if IsValid(ent) and ply:GetPos():DistToSqr(ent:GetPos()) <= (256 * 256) then
				ownerOk = true
			end
		end

		if not ownerOk and not (ply:IsAdmin() or ply:IsSuperAdmin()) then
			ply:Notify("You can only personalize items you have or that are nearby.")
			return
		end

		local ok, err = ix.itemforge.ApplyInstancePersonalization(item, payload)
		if not ok then
			ply:Notify(tostring(err or "Personalize failed."))
			return
		end

		-- Instance weight changes should refresh carry immediately for the owner.
		if payload.weight ~= nil and IsValid(owner) and owner == ply then
			local character = ply:GetCharacter()
			if character and ix.weight and ix.weight.Update then
				ix.weight.Update(character)
			end
		end

		ply:Notify("Item instance updated.")

		-- Tell clients that paint this item to rebake / refresh the instance icon.
		local receivers = {}
		local seen = {}
		local function addRecv(client)
			if IsValid(client) and not seen[client] then
				seen[client] = true
				receivers[#receivers + 1] = client
			end
		end

		addRecv(ply)
		addRecv(item.GetOwner and item:GetOwner())

		if item.GetInventory then
			local inv = item:GetInventory()
			if inv and inv.GetReceivers then
				for _, client in pairs(inv:GetReceivers() or {}) do
					addRecv(client)
				end
			end
		end

		if #receivers > 0 then
			net.Start("ixItemForgePersonalizeIconRefresh")
				net.WriteUInt(item:GetID(), 32)
			net.Send(receivers)
		end
	end)
end
