-- Shared dying / Dead-phase pose + camera helpers.
-- Server ForceSequence alone is not enough: Helix anim + loadout can drop it, and
-- thirdperson orbits eye height on a standing hull (camera-in-mouth).

local rpg = ix.haven.rpg
local PLUGIN = PLUGIN

-- Preferred floor-lay names first. Backups only after these miss.
local LAYING_SEQUENCES = {
	"laying down",
	"Laying Down",
	"laying_down",
	"Laying_Down",
	"layingdown",
	"LayingDown",
	"Lying Down",
	"lying down",
	"lying_down",
	"Lying_Down",
	"lyingdown",
	"LyingDown",
}

-- Used only when the model has no laying/lying-down sequence.
local BACKUP_SEQUENCES = {
	"pose_dying",
	"dying",
	"death_idle",
	"lidle_disabled",
	"sit_ground",
	"sitground",
	"d1_town05_Wounded_Idle_1",
	"ransacked_closet_idle_01",
	"roofidle1",
}

local FALLBACK_ACTS = {
	ACT_HL2MP_ZOMBIE_SLUMP_IDLE,
	ACT_HL2MP_IDLE_CROUCH,
}

local DYING_VIEW_OFFSET = Vector(0, 0, 12)

local function normalizeSeqName(name)
	return string.lower(name or ""):gsub("[%s%-]+", "_")
end

local function lookupRealName(ply, name)
	local id = ply:LookupSequence(name)

	if (!id or id <= 0) then
		return nil
	end

	local real = ply:GetSequenceName(id)

	if (isstring(real) and real != "") then
		return real
	end

	return name
end

--- True for preferred laying/lying-down names (not "layer", "play", "dying", etc.).
function rpg.IsLyingSequenceName(name)
	if (!isstring(name) or name == "") then
		return false
	end

	local lower = normalizeSeqName(name)

	if (lower == "laying_down" or lower == "lying_down" or lower == "layingdown" or lower == "lyingdown") then
		return true
	end

	if (string.find(lower, "laying", 1, true) and string.find(lower, "down", 1, true)) then
		return true
	end

	if (string.find(lower, "lying", 1, true) and string.find(lower, "down", 1, true)) then
		return true
	end

	return false
end

function rpg.FindLyingSequence(ply)
	if (!IsValid(ply)) then
		return nil
	end

	-- 1) Preferred laying / lying names.
	for _, name in ipairs(LAYING_SEQUENCES) do
		local real = lookupRealName(ply, name)

		if (real and rpg.IsLyingSequenceName(real)) then
			return real
		end
	end

	local count = ply.GetSequenceCount and ply:GetSequenceCount() or 0
	local lyingFallback = nil

	for i = 0, count - 1 do
		local name = ply:GetSequenceName(i)

		if (!isstring(name) or name == "") then
			continue
		end

		local lower = normalizeSeqName(name)

		if (lower == "laying_down" or lower == "layingdown") then
			return name
		end

		if (lower == "lying_down" or lower == "lyingdown") then
			lyingFallback = lyingFallback or name
		end
	end

	if (lyingFallback) then
		return lyingFallback
	end

	for i = 0, count - 1 do
		local name = ply:GetSequenceName(i)

		if (rpg.IsLyingSequenceName(name)) then
			return name
		end
	end

	-- 2) Explicit backups for models that lack laying_down.
	for _, name in ipairs(BACKUP_SEQUENCES) do
		local real = lookupRealName(ply, name)

		if (real) then
			return real
		end
	end

	for _, act in ipairs(FALLBACK_ACTS) do
		if (act and act >= 0) then
			local id = ply:SelectWeightedSequence(act)

			if (id and id > 0) then
				local name = ply:GetSequenceName(id)

				if (isstring(name) and name != "") then
					return name
				end
			end
		end
	end

	return nil
end

function rpg.ResolveDyingSequenceId(ply)
	if (!IsValid(ply)) then
		return -1, nil
	end

	-- Always prefer a fresh laying find over a stale cached backup.
	local preferred = rpg.FindLyingSequence(ply)

	if (preferred) then
		local seqId = ply:LookupSequence(preferred)

		if (seqId and seqId > 0) then
			return seqId, preferred
		end
	end

	local seqName = ply:GetNWString("ixSf2eDyingSeq", "")

	if (seqName != "") then
		local seqId = ply:LookupSequence(seqName)

		if (seqId and seqId > 0) then
			return seqId, seqName
		end
	end

	return -1, nil
end

function rpg.ApplyDyingViewOffset(ply)
	if (!IsValid(ply) or !SERVER) then
		return
	end

	if (!ply.ixSf2eSavedViewOffset) then
		ply.ixSf2eSavedViewOffset = ply:GetViewOffset()
		ply.ixSf2eSavedViewOffsetDucked = ply:GetViewOffsetDucked()
	end

	-- Helix thirdperson starts at GetPos()+GetViewOffset(). Keep that near the floor
	-- so a laying body is framed instead of a standing mouth/eye.
	ply:SetViewOffset(DYING_VIEW_OFFSET)
	ply:SetViewOffsetDucked(DYING_VIEW_OFFSET)
end

function rpg.ClearDyingViewOffset(ply)
	if (!IsValid(ply) or !SERVER) then
		return
	end

	if (ply.ixSf2eSavedViewOffset) then
		ply:SetViewOffset(ply.ixSf2eSavedViewOffset)
		ply.ixSf2eSavedViewOffset = nil
	end

	if (ply.ixSf2eSavedViewOffsetDucked) then
		ply:SetViewOffsetDucked(ply.ixSf2eSavedViewOffsetDucked)
		ply.ixSf2eSavedViewOffsetDucked = nil
	end
end

--- Runs before Helix GM:CalcMainActivity. Forces the laying sequence every frame while downed.
function PLUGIN:CalcMainActivity(client, velocity)
	if (!IsValid(client)) then
		return
	end

	if (client:GetNWBool("ixSf2eGmDyingMove", false)) then
		return
	end

	-- Prone reuses the same floor pose as unconscious/dying.
	local posed = client:GetNWBool("ixSf2eKnockedOut", false)
		or client:GetNWBool("ixSf2eDeathChoice", false)
		or client:GetNWBool("ixSf2eProne", false)

	if (!posed) then
		return
	end

	local seqId, seqName = rpg.ResolveDyingSequenceId(client)

	if (seqId <= 0) then
		return
	end

	if (SERVER and seqName and seqName != "" and client:GetNWString("ixSf2eDyingSeq", "") != seqName) then
		client:SetNWString("ixSf2eDyingSeq", seqName)
	end

	if (client:GetSequence() != seqId) then
		client:SetCycle(0)
	end

	return -1, seqId
end

if (CLIENT) then
	-- Body-centered third person while downed (Helix TP aims at view offset; we lowered it,
	-- but still force drawviewer and a stable orbit around the torso).
	hook.Add("CalcView", "ixSf2eDyingThirdPerson", function(client, origin, angles, fov)
		if (!IsValid(client) or client != LocalPlayer()) then
			return
		end

		if (!client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)) then
			return
		end

		if (client:GetNWBool("ixSf2eGmDyingMove", false)) then
			return
		end

		if (!ix.config.Get("thirdperson", true) or !ix.option.Get("thirdpersonEnabled", false)) then
			return
		end

		if (IsValid(client:GetVehicle()) or client:GetViewEntity() != client) then
			return
		end

		local camAng = client.camAng or angles
		local body = client:GetPos() + Vector(0, 0, 16)
		local dist = math.Clamp(ix.option.Get("thirdpersonDistance", 50) or 50, 20, 120)
		local vertical = ix.option.Get("thirdpersonVertical", 10) or 10
		local horizontal = ix.option.Get("thirdpersonHorizontal", 0) or 0

		local startPos = body + camAng:Up() * vertical + camAng:Right() * horizontal
		local endPos = startPos - camAng:Forward() * dist
		local tr = util.TraceHull({
			start = startPos,
			endpos = endPos,
			filter = client,
			mins = Vector(-8, -8, -8),
			maxs = Vector(8, 8, 8),
			mask = MASK_SOLID_BRUSHONLY
		})

		return {
			origin = tr.HitPos,
			angles = camAng + client:GetViewPunchAngles(),
			fov = fov,
			drawviewer = true
		}
	end)

	hook.Add("ShouldDrawLocalPlayer", "ixSf2eDyingDrawSelf", function(client)
		if (!IsValid(client) or client != LocalPlayer()) then
			return
		end

		if (!client:GetNWBool("ixSf2eKnockedOut", false) and !client:GetNWBool("ixSf2eDeathChoice", false)) then
			return
		end

		if (client:GetNWBool("ixSf2eGmDyingMove", false)) then
			return
		end

		if (ix.option.Get("thirdpersonEnabled", false) and ix.config.Get("thirdperson", true)) then
			return true
		end
	end)
end
