-- Shared CENT helpers: anim slots, languages, preset organization, speak targeting.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.CENT_ANIM_SLOTS = {
	{id = "idle_unarmed", label = "Unarmed Idle"},
	{id = "idle_armed", label = "Armed Idle"},
	{id = "combat_idle_unarmed", label = "Combat Unarmed Idle"},
	{id = "combat_idle_armed", label = "Combat Armed Idle"}
}

rpg.CENT_DEFAULT_ALLEGIANCE = rpg.DEFAULT_ALLEGIANCE_CENT or "Hostiles"

function rpg.NormalizeCentLanguages(map)
	local out = {}

	if (!istable(map)) then
		return out
	end

	for uid, pct in pairs(map) do
		uid = tostring(uid or "")
		pct = math.Clamp(math.floor(tonumber(pct) or 0), 0, 100)

		if (uid != "" and pct > 0) then
			out[uid] = pct
		end
	end

	return out
end

function rpg.GetCentLanguages(entOrPreset)
	if (IsValid(entOrPreset) and entOrPreset.GetClass and entOrPreset:GetClass() == "ix_haven_cent") then
		return rpg.NormalizeCentLanguages(entOrPreset.Languages or (entOrPreset.ExtraData and entOrPreset.ExtraData.languages))
	end

	if (istable(entOrPreset)) then
		return rpg.NormalizeCentLanguages(entOrPreset.languages or (entOrPreset.extra and entOrPreset.extra.languages))
	end

	return {}
end

function rpg.GetCentDefaultLanguage(entOrPreset)
	local langs = rpg.GetCentLanguages(entOrPreset)
	local def

	if (IsValid(entOrPreset)) then
		def = entOrPreset.DefaultSpeakLanguage or (entOrPreset.ExtraData and entOrPreset.ExtraData.defaultSpeakLanguage)
	elseif (istable(entOrPreset)) then
		def = entOrPreset.defaultSpeakLanguage or (entOrPreset.extra and entOrPreset.extra.defaultSpeakLanguage)
	end

	def = isstring(def) and def or ""

	if (def != "" and langs[def]) then
		return def
	end

	local bestUid, bestPct = nil, -1

	for uid, pct in pairs(langs) do
		if (pct > bestPct) then
			bestUid, bestPct = uid, pct
		end
	end

	return bestUid
end

function rpg.GetCentAnimTable(entOrPreset)
	local raw

	if (IsValid(entOrPreset)) then
		raw = entOrPreset.Anims or (entOrPreset.ExtraData and entOrPreset.ExtraData.anims)
	elseif (istable(entOrPreset)) then
		raw = entOrPreset.anims or (entOrPreset.extra and entOrPreset.extra.anims)
	end

	raw = istable(raw) and raw or {}

	local out = {}

	for _, slot in ipairs(rpg.CENT_ANIM_SLOTS) do
		local value = raw[slot.id]

		if (isstring(value) and value != "") then
			out[slot.id] = value
		end
	end

	-- Legacy single sequence → unarmed idle.
	local legacy

	if (IsValid(entOrPreset)) then
		legacy = entOrPreset.SequenceName
	elseif (istable(entOrPreset)) then
		legacy = entOrPreset.sequence
	end

	if ((!out.idle_unarmed or out.idle_unarmed == "") and isstring(legacy) and legacy != "") then
		out.idle_unarmed = legacy
	end

	return out
end

function rpg.GetCentFaction(entOrPreset)
	if (IsValid(entOrPreset)) then
		local f = entOrPreset.CentFaction or (entOrPreset.ExtraData and entOrPreset.ExtraData.faction)

		if (isstring(f) and f != "") then
			return f
		end
	elseif (istable(entOrPreset)) then
		local f = entOrPreset.faction or (entOrPreset.extra and entOrPreset.extra.faction)

		if (isstring(f) and f != "") then
			return f
		end
	end

	return "Unsorted"
end

function rpg.GetCentWeaponClass(entOrPreset)
	if (IsValid(entOrPreset)) then
		return entOrPreset.WeaponClass or (entOrPreset.ExtraData and entOrPreset.ExtraData.weaponClass) or ""
	end

	if (istable(entOrPreset)) then
		return entOrPreset.weaponClass or (entOrPreset.extra and entOrPreset.extra.weaponClass) or ""
	end

	return ""
end

-- HL2 / stock Source worldmodels (GetStored sometimes lacks them on dedicated).
rpg.HL2_WEAPON_WORLDMODELS = {
	weapon_pistol = "models/weapons/w_pistol.mdl",
	weapon_357 = "models/weapons/w_357.mdl",
	weapon_smg1 = "models/weapons/w_smg1.mdl",
	weapon_ar2 = "models/weapons/w_irifle.mdl",
	weapon_shotgun = "models/weapons/w_shotgun.mdl",
	weapon_crossbow = "models/weapons/w_crossbow.mdl",
	weapon_rpg = "models/weapons/w_rocket_launcher.mdl",
	weapon_frag = "models/weapons/w_grenade.mdl",
	weapon_crowbar = "models/weapons/w_crowbar.mdl",
	weapon_stunstick = "models/weapons/w_stunbaton.mdl",
	weapon_physcannon = "models/weapons/w_physics.mdl",
	weapon_physgun = "models/weapons/w_physics.mdl",
	weapon_toolgun = "models/weapons/w_toolgun.mdl",
	gmod_tool = "models/weapons/w_toolgun.mdl",
	weapon_slam = "models/weapons/w_slam.mdl",
	weapon_bugbait = "models/weapons/w_bugbait.mdl"
}

local function pickWeaponModelPath(path)
	if (!isstring(path) or path == "" or path == "models/error.mdl") then
		return nil
	end

	util.PrecacheModel(path)

	return path
end

--- Resolve a SWEP class to a third-person worldmodel path (shared; client can fall back too).
function rpg.ResolveWeaponWorldModel(class)
	class = string.Trim(tostring(class or ""))

	if (class == "") then
		return nil
	end

	local lower = string.lower(class)
	local hl2 = rpg.HL2_WEAPON_WORLDMODELS[lower] or rpg.HL2_WEAPON_WORLDMODELS[class]

	if (hl2) then
		return pickWeaponModelPath(hl2)
	end

	local stored = weapons.GetStored(class) or weapons.GetStored(lower)

	if (istable(stored)) then
		-- ARC9 MirrorVMWM draws WorldModelMirror or ViewModel in third person (cl_model SetupModel).
		if (stored.MirrorVMWM) then
			local mirrored = pickWeaponModelPath(stored.WorldModelMirror)
				or pickWeaponModelPath(stored.ViewModel)

			if (mirrored) then
				return mirrored
			end
		end

		local fromStored = pickWeaponModelPath(stored.WorldModel)
			or pickWeaponModelPath(stored.WM)
			or pickWeaponModelPath(stored.WorldModelTranslated)
			or pickWeaponModelPath(stored.MirrorWorldModel)

		if (fromStored) then
			return fromStored
		end
	end

	if (SERVER) then
		local wep = ents.Create(class)

		if (IsValid(wep)) then
			local fromEnt = pickWeaponModelPath(wep.WorldModel) or pickWeaponModelPath(wep:GetModel())
			wep:Remove()

			if (fromEnt) then
				return fromEnt
			end
		end
	end

	return nil
end

--- Hold pose for manual (non-bonemerge) placement.
--- style:
---   "arc9"  — necoarctic/ARC-9 GetAttachmentPos WMBase (Y negated, RotateAroundAxis)
---   "local" — LocalToWorld(pos, ang, bonePos, boneAng) (ArcCW-ish)
---   "tfa"   — Forward/Right/Up components on bone axes
function rpg.GetWeaponHoldOffset(class)
	-- ARC9 defaults when WorldModelOffset.Ang is omitted (see SetupModel in cl_model.lua).
	local pos = Vector(0, 0, 0)
	local ang = Angle(-5, 0, 180)
	local scale = 1
	local preferManual = false
	local style = "arc9"

	class = string.Trim(tostring(class or ""))

	if (class == "") then
		return {pos = pos, ang = ang, scale = scale, preferManual = preferManual, style = style}
	end

	local stored = weapons.GetStored(class) or weapons.GetStored(string.lower(class))
	local offset = istable(stored) and stored.WorldModelOffset or nil

	if (istable(offset)) then
		preferManual = true

		-- ARC9 uses capitalized Pos/Ang; ArcCW uses lowercase pos/ang.
		local isArc9 = offset.Pos != nil or offset.Ang != nil or stored.ARC9 or stored.MirrorVMWM != nil
		style = isArc9 and "arc9" or "local"

		local oPos = offset.Pos or offset.pos
		local oAng = offset.Ang or offset.ang

		if (isvector(oPos)) then
			pos = Vector(oPos.x, oPos.y, oPos.z)
		elseif (istable(oPos)) then
			pos = Vector(tonumber(oPos.x) or tonumber(oPos.Forward) or 0,
				tonumber(oPos.y) or tonumber(oPos.Right) or 0,
				tonumber(oPos.z) or tonumber(oPos.Up) or 0)
		end

		if (isangle(oAng)) then
			ang = Angle(oAng.p, oAng.y, oAng.r)
		elseif (istable(oAng)) then
			ang = Angle(tonumber(oAng.p) or 0, tonumber(oAng.y) or 0, tonumber(oAng.r) or 0)
		elseif (style == "arc9") then
			ang = Angle(-5, 0, 180)
		end

		scale = tonumber(offset.Scale or offset.scale) or 1
	elseif (istable(stored) and istable(stored.Offset) and stored.Offset.Pos and stored.Offset.Ang) then
		preferManual = true
		style = "tfa"
		local p = stored.Offset.Pos
		local a = stored.Offset.Ang
		pos = Vector(tonumber(p.Forward) or 0, tonumber(p.Right) or 0, tonumber(p.Up) or 0)
		ang = Angle(tonumber(a.Forward) or 0, tonumber(a.Right) or 0, tonumber(a.Up) or 0)
		scale = tonumber(stored.Offset.Scale) or 1
	elseif (istable(stored) and (stored.ARC9 or stored.MirrorVMWM)) then
		-- ARC9 with no explicit offset still uses their WMBase defaults.
		preferManual = true
		style = "arc9"
		ang = Angle(-5, 0, 180)
	end

	return {pos = pos, ang = ang, scale = scale, preferManual = preferManual, style = style}
end

--- Apply a hold offset to a bone matrix. Matches ARC-9 WMBase math from cl_model.lua.
function rpg.ApplyWeaponHoldOffset(bonePos, boneAng, hold)
	hold = hold or {}
	local style = hold.style or "arc9"
	local oPos = hold.pos or vector_origin
	local oAng = hold.ang or angle_zero

	if (style == "tfa") then
		local pos = bonePos + boneAng:Forward() * oPos.x + boneAng:Right() * oPos.y + boneAng:Up() * oPos.z
		local ang = Angle(boneAng.p, boneAng.y, boneAng.r)
		ang:RotateAroundAxis(ang:Up(), oAng.y)
		ang:RotateAroundAxis(ang:Right(), oAng.p)
		ang:RotateAroundAxis(ang:Forward(), oAng.r)

		return pos, ang
	end

	if (style == "local") then
		return LocalToWorld(oPos, oAng, bonePos, boneAng)
	end

	-- ARC9 GetAttachmentPos (WMBase): negate Y, LocalToWorld pos with bone ang twice,
	-- then rotate bone ang by offset roll/pitch/yaw on the pre-rotation axes.
	local apos = LocalToWorld(Vector(oPos.x, -oPos.y, oPos.z), boneAng, bonePos, boneAng)
	local aang = Angle(boneAng.p, boneAng.y, boneAng.r)
	local forward, right, up = aang:Forward(), aang:Right(), aang:Up()
	aang:RotateAroundAxis(forward, oAng.r)
	aang:RotateAroundAxis(right, oAng.p)
	aang:RotateAroundAxis(up, oAng.y)

	return apos, aang
end

function rpg.CentHasWeapon(entOrPreset)
	local class = rpg.GetCentWeaponClass(entOrPreset)

	if (isstring(class) and class != "") then
		return true
	end

	if (IsValid(entOrPreset) and istable(entOrPreset.SheetWeapons) and #entOrPreset.SheetWeapons > 0) then
		return true
	end

	if (istable(entOrPreset) and istable(entOrPreset.weapons) and #entOrPreset.weapons > 0) then
		return true
	end

	return false
end

--- Raised stance (admin R while possessing, or auto-raised when combat starts).
-- Combat no longer forces raised: fighters may lower again after the auto-raise.
function rpg.IsCentWepRaised(ent)
	if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
		return false
	end

	return ent:GetNWBool("ixCentWepRaised", false) == true
end

function rpg.ResolveCentAnimSlot(ent)
	if (!IsValid(ent)) then
		return "idle_unarmed"
	end

	local armed = rpg.CentHasWeapon(ent)
	local raised = rpg.IsCentWepRaised(ent)

	if (raised and armed) then
		return "combat_idle_armed"
	elseif (raised) then
		return "combat_idle_unarmed"
	elseif (armed) then
		return "idle_armed"
	end

	return "idle_unarmed"
end

function rpg.ListModelSequences(model)
	local list = {}

	if (!isstring(model) or model == "" or !util.IsValidModel(model)) then
		return list
	end

	local ent

	if (CLIENT) then
		ent = ClientsideModel(model)

		if (IsValid(ent)) then
			ent:SetNoDraw(true)
		end
	else
		ent = ents.Create("prop_dynamic")

		if (IsValid(ent)) then
			ent:SetModel(model)
			ent:Spawn()
			ent:SetNoDraw(true)
		end
	end

	if (!IsValid(ent)) then
		return list
	end

	local count = ent:GetSequenceCount() or 0

	for i = 0, count - 1 do
		local name = ent:GetSequenceName(i)

		if (isstring(name) and name != "" and name != "Not Found!") then
			list[#list + 1] = name
		end
	end

	table.sort(list, function(a, b)
		return string.lower(a) < string.lower(b)
	end)

	if (CLIENT) then
		ent:Remove()
	else
		ent:Remove()
	end

	return list
end

--- Flat catalog rows. opts.includeArchived (default true), opts.archivedOnly, opts.folder.
function rpg.GetCentPresetCatalog(opts)
	opts = opts or {}
	local includeArchived = opts.includeArchived != false
	local archivedOnly = opts.archivedOnly == true
	local folderFilter = isstring(opts.folder) and string.Trim(opts.folder) or nil

	if (folderFilter == "") then
		folderFilter = nil
	end

	local rows = {}

	for id, preset in pairs(rpg.centPresets or {}) do
		local archived = istable(preset) and preset.archived == true
		local folder = istable(preset) and tostring(preset.folder or "") or ""

		if (archivedOnly and !archived) then
			continue
		end

		if (!includeArchived and archived) then
			continue
		end

		if (folderFilter and folder != folderFilter) then
			continue
		end

		rows[#rows + 1] = {
			id = id,
			faction = rpg.GetCentFaction(preset),
			name = (istable(preset) and preset.name) or id,
			allegiance = (istable(preset) and preset.allegiance) or rpg.CENT_DEFAULT_ALLEGIANCE,
			partyId = istable(preset) and tostring(preset.partyId or "") or "",
			archived = archived,
			folder = folder
		}
	end

	table.sort(rows, function(a, b)
		local foldA, foldB = string.lower(a.folder or ""), string.lower(b.folder or "")

		if (foldA != foldB) then
			return foldA < foldB
		end

		local fa, fb = string.lower(a.faction or ""), string.lower(b.faction or "")

		if (fa != fb) then
			return fa < fb
		end

		local na, nb = string.lower(a.name or ""), string.lower(b.name or "")

		if (na != nb) then
			return na < nb
		end

		return string.lower(a.id) < string.lower(b.id)
	end)

	return rows
end

--- Unique folder labels from the current preset map (includes "").
function rpg.GetCentPresetFolders(presetMap)
	local seen, list = {}, {}

	for _, preset in pairs(presetMap or rpg.centPresets or {}) do
		local folder = istable(preset) and string.Trim(tostring(preset.folder or "")) or ""

		if (!seen[folder]) then
			seen[folder] = true
			list[#list + 1] = folder
		end
	end

	table.sort(list, function(a, b)
		if (a == "") then
			return true
		end

		if (b == "") then
			return false
		end

		return string.lower(a) < string.lower(b)
	end)

	return list
end

function rpg.GetAimedCent(client)
	if (!IsValid(client)) then
		return nil
	end

	local ent = client:GetEyeTrace().Entity

	if (IsValid(ent) and ent:GetClass() == "ix_haven_cent") then
		return ent
	end
end

function rpg.GetSpeakCent(client)
	if (!IsValid(client)) then
		return nil
	end

	-- Possession always speaks as the body you are driving.
	if (rpg.GetPossessedCent) then
		local possessed = rpg.GetPossessedCent(client)

		if (IsValid(possessed)) then
			return possessed
		end
	end

	local aimed = rpg.GetAimedCent(client)

	if (IsValid(aimed)) then
		client.ixCentSpeakTarget = aimed
		return aimed
	end

	if (IsValid(client.ixCentSpeakTarget)) then
		return client.ixCentSpeakTarget
	end

	local idx = client:GetNWInt("ixCentSpeakEnt", 0)

	if (idx > 0) then
		local ent = Entity(idx)

		if (IsValid(ent) and ent:GetClass() == "ix_haven_cent") then
			return ent
		end
	end
end

function rpg.BindSpeakCent(client, ent)
	if (!IsValid(client)) then
		return
	end

	if (IsValid(ent) and ent:GetClass() == "ix_haven_cent") then
		client.ixCentSpeakTarget = ent
		client:SetNWInt("ixCentSpeakEnt", ent:EntIndex())
	else
		client.ixCentSpeakTarget = nil
		client:SetNWInt("ixCentSpeakEnt", 0)
	end
end

function rpg.BuildCentPresetFromState(state)
	state = istable(state) and table.Copy(state) or {}
	state.languages = rpg.NormalizeCentLanguages(state.languages)
	state.anims = rpg.GetCentAnimTable(state)
	state.faction = isstring(state.faction) and state.faction != "" and state.faction or "Unsorted"
	state.allegiance = isstring(state.allegiance) and state.allegiance != "" and state.allegiance or rpg.CENT_DEFAULT_ALLEGIANCE
	state.weaponClass = isstring(state.weaponClass) and state.weaponClass or ""
	state.defaultSpeakLanguage = isstring(state.defaultSpeakLanguage) and state.defaultSpeakLanguage or ""
	state.speed = math.max(0, math.floor(tonumber(state.speed) or 25))
	state.flyingSpeed = math.max(0, math.floor(tonumber(state.flyingSpeed) or 0))
	if (state.rotateWholeModelPitchWhenFlying == nil) then
		state.rotateWholeModelPitchWhenFlying = state.rotateWholeModelYawWhenFlying
	end

	state.rotateWholeModelPitchWhenFlying = state.rotateWholeModelPitchWhenFlying != false
	-- Keep legacy key in sync so older presets / tools still round-trip.
	state.rotateWholeModelYawWhenFlying = state.rotateWholeModelPitchWhenFlying

	if (state.defaultSpeakLanguage == "" or !state.languages[state.defaultSpeakLanguage]) then
		state.defaultSpeakLanguage = rpg.GetCentDefaultLanguage(state) or ""
	end

	-- Keep ExtraData mirror for older loaders.
	state.extra = istable(state.extra) and state.extra or {}
	state.extra.languages = state.languages
	state.extra.defaultSpeakLanguage = state.defaultSpeakLanguage
	state.extra.anims = state.anims
	state.extra.faction = state.faction
	state.extra.weaponClass = state.weaponClass
	state.extra.flyingSpeed = state.flyingSpeed
	state.extra.rotateWholeModelPitchWhenFlying = state.rotateWholeModelPitchWhenFlying
	state.extra.rotateWholeModelYawWhenFlying = state.rotateWholeModelPitchWhenFlying

	local partyId = state.partyId or state.extra.partyId or ""

	if (rpg.party and rpg.party.NormalizeId) then
		partyId = rpg.party.NormalizeId(partyId)
	elseif (isstring(partyId)) then
		partyId = string.lower(string.Trim(partyId))
	else
		partyId = ""
	end

	state.partyId = partyId
	state.extra.partyId = partyId

	-- Organization metadata for the toolgun / archive browser.
	state.archived = state.archived == true or state.extra.archived == true
	state.extra.archived = state.archived

	local folder = state.folder or state.extra.folder or ""

	if (!isstring(folder)) then
		folder = ""
	else
		folder = string.Trim(folder)
		folder = string.gsub(folder, "\\", "/")
		folder = string.gsub(folder, "/+", "/")
		folder = string.gsub(folder, "^/", "")
		folder = string.gsub(folder, "/$", "")

		if (#folder > 64) then
			folder = string.sub(folder, 1, 64)
		end
	end

	state.folder = folder
	state.extra.folder = folder

	if (state.anims.idle_unarmed) then
		state.sequence = state.anims.idle_unarmed
	end

	return state
end

--- Dead CENT corpse (prop_ragdoll) helpers — living entity is removed after KillCent.
function rpg.IsCentCorpse(ent)
	return IsValid(ent) and ent:GetNW2Bool("ixCentCorpse", false) == true
end

function rpg.CentCorpseAllowInspect(ent)
	return rpg.IsCentCorpse(ent) and ent:GetNW2Bool("ixCentAllowInspect", false) == true
end

function rpg.GetCentCorpseDisplayName(ent, client)
	if (!rpg.IsCentCorpse(ent)) then
		return "Unknown Figure"
	end

	local knownPublicly = ent:GetNW2Bool("ixCentKnownPublicly", false)
	local trueName = ent:GetNW2String("ixCentName", "CENT")
	local cover = ent:GetNW2String("ixCentUnrecognizedName", "Unknown Figure")

	if (knownPublicly) then
		return (trueName != "" and trueName) or "CENT"
	end

	if (IsValid(client) and client:IsAdmin()) then
		return (trueName != "" and trueName) or "CENT"
	end

	local persistId = ent:GetNW2String("ixCentPersistID", "")
	local character = IsValid(client) and client:GetCharacter() or nil

	if (character and isstring(persistId) and persistId != "" and rpg.CentIsRecognized) then
		if (rpg.CentIsRecognized(character, persistId)) then
			return (trueName != "" and trueName) or "CENT"
		end
	end

	return (cover != "" and cover) or "Unknown Figure"
end

function rpg.IsCentDead(ent)
	if (rpg.IsCentCorpse(ent)) then
		return true
	end

	if (!IsValid(ent) or ent:GetClass() != "ix_haven_cent") then
		return false
	end

	if (ent:GetNW2Bool("ixCentDead", false)) then
		return true
	end

	return ent:Health() <= 0
end
