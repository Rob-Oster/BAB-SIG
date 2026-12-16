--[[
	Authoring a new sanity effect:
	1. Shared (any `effects/sh_*.lua` included after this library): call
	   ix.sanity.Register({ id = "unique_id", name = "Menu label", category = "Group", order = 50 })
	2. Client only: ix.sanity.HookLocalEffect("unique_id", { OnEnabled = fn, OnDisabled = fn })
	   Runs when the local player's character toggles the effect on or off.
	3. Drop `sh_yourfile.lua` into this plugin's `effects/` folder (loaded automatically by `sh_plugin.lua`).
	See `effects/sh_meat_vision.lua` (materials + ambience) and siblings like `sh_tunnel_vision.lua` / `sh_vision_blur.lua`.
]]

ix.sanity = ix.sanity or {}

ix.sanity._localActive = ix.sanity._localActive or {}

local effects = {}
local clientHooks = {}

function ix.sanity.IsLocalEffectActive(id)
	id = tostring(id or ""):lower():Trim()
	return id != "" and ix.sanity._localActive[id] == true
end

--- @class SanityEffectDef
--- @field id string unique id (letters, digits, underscore)
--- @field name string display name
--- @field category string optional grouping in the admin menu
--- @field order number sort within category (default 100)

--- Register a sanity effect (shared). Client visuals go through ix.sanity.HookLocalEffect.
--- @param def SanityEffectDef
function ix.sanity.Register(def)
	if (!istable(def) or !isstring(def.id) or def.id:Trim() == "") then
		return
	end
	def.id = def.id:Trim():lower()
	def.name = isstring(def.name) and def.name or def.id
	def.category = isstring(def.category) and def.category:Trim() or "General"
	def.order = tonumber(def.order) or 100
	effects[def.id] = def
end

function ix.sanity.Get(defId)
	return effects[tostring(defId or ""):lower()]
end

--- @return SanityEffectDef[]
function ix.sanity.GetSortedList()
	local list = {}
	for _, def in pairs(effects) do
		list[#list + 1] = def
	end
	table.sort(list, function(a, b)
		local ca = (a.category or ""):lower()
		local cb = (b.category or ""):lower()
		if (ca != cb) then
			return ca < cb
		end
		if (a.order != b.order) then
			return a.order < b.order
		end
		return (a.name or ""):lower() < (b.name or ""):lower()
	end)
	return list
end

--- @param hooks { OnEnabled?: fun(), OnDisabled?: fun() }
function ix.sanity.HookLocalEffect(id, hooks)
	if (!CLIENT) then return end
	id = tostring(id or ""):lower():Trim()
	if (id == "" or !istable(hooks)) then return end
	clientHooks[id] = hooks
end

function ix.sanity.GetClientHooks(id)
	return clientHooks[tostring(id or ""):lower()]
end

--- Comma-separated enabled ids; unknown tokens ignored at parse time.
function ix.sanity.SerializeEnabled(set)
	if (!istable(set)) then return "" end
	local ids = {}
	for id, on in pairs(set) do
		if (on and effects[tostring(id):lower()]) then
			ids[#ids + 1] = tostring(id):lower()
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

--- @return table<string, boolean>
function ix.sanity.ParseEnabled(raw)
	local out = {}
	raw = tostring(raw or ""):Trim()
	if (raw == "") then return out end
	for piece in string.gmatch(raw, "([^,]+)") do
		piece = string.Trim(piece):lower()
		if (piece != "" and effects[piece]) then
			out[piece] = true
		end
	end
	return out
end

if (CLIENT) then
	--- Velocity + jitter curve shared by vision effects (tunnel, motion blur).
	function ix.sanity.MovementStress()
		local ply = LocalPlayer()
		if (!IsValid(ply)) then
			return 0, 0
		end

		local spd = ply:GetVelocity():Length()
		local norm = math.Clamp((spd - 6) / 285, 0, 1)
		local t = CurTime()
		local wave = math.sin(t * (6.5 + norm * 17)) * 0.15 * norm
		local wave2 = math.sin(t * (21 - norm * 6)) * math.cos(t * (2.4 + norm * 11)) * 0.12 * norm
		local slot = math.floor(t * 17)
		local dart = util.SharedRandom(slot, -1, 1, "ixsanity_movestress_spurt") * 0.16 * norm
		local stress = math.Clamp(norm + wave + wave2 + dart, 0, 1)

		return norm, stress
	end
end
