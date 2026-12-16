local PLUGIN = PLUGIN

local function PL()
	return ix.plugin.Get("havensteledoors")
end

local function notifyLocalized(client, phrase, fallback)
	if client.NotifyLocalized then
		client:NotifyLocalized(phrase)
	else
		client:Notify(fallback)
	end
end

util.AddNetworkString("ixTeleDoor_TravelOpen")
util.AddNetworkString("ixTeleDoor_TravelPick")
util.AddNetworkString("ixTeleDoor_PasswordOpen")
util.AddNetworkString("ixTeleDoor_PasswordSubmit")
util.AddNetworkString("ixTeleDoor_Fade")
util.AddNetworkString("ixTeleDoor_EditorRequest")
util.AddNetworkString("ixTeleDoor_EditorSync")
util.AddNetworkString("ixTeleDoor_EditorApply")
util.AddNetworkString("ixTeleDoor_CaptureExit")
local CLASS = TELEDOOR.CLASS
local USE_DIST = TELEDOOR.USE_DIST
local TRACE_DIST = TELEDOOR.TRACE_DIST
local EXIT_ARM_DURATION = 120

local function tdDefaultEntrance()
	return TELEDOOR.DEFAULT_ENTRANCE_SOUND or "doors/default_move.wav"
end

local function tdDefaultExit()
	return TELEDOOR.DEFAULT_EXIT_SOUND or "doors/door1_stop.wav"
end

local function tdLooksLikeGameSoundPath(s)
	if not isstring(s) then return false end
	s = string.Trim(s)
	if s == "" then return false end
	if string.find(s, "/", 1, true) then return true end
	local low = string.lower(s)
	if string.match(low, "%.wav$") or string.match(low, "%.mp3$") or string.match(low, "%.ogg$") then return true end
	return false
end

--- Strips mistaken values (door name, description, chat text) from sound fields.
local function tdSanitizeSoundPath(stored, doorName, doorDesc, defaultPath)
	if not isstring(stored) then return defaultPath end
	stored = string.Trim(stored)
	if stored == "" then return defaultPath end
	local dn = isstring(doorName) and string.Trim(doorName) or ""
	local dd = isstring(doorDesc) and string.Trim(doorDesc) or ""
	if dn ~= "" and stored == dn then return defaultPath end
	if dd ~= "" and stored == dd then return defaultPath end
	if not tdLooksLikeGameSoundPath(stored) then return defaultPath end
	return stored
end

local function tdGetEntranceSound(ent)
	if not IsValid(ent) then return tdDefaultEntrance() end
	local s = ent.TeleEntranceSound
	if isstring(s) and tdLooksLikeGameSoundPath(s) then return string.Trim(s) end
	return tdDefaultEntrance()
end

local function tdGetExitSound(ent)
	if not IsValid(ent) then return tdDefaultExit() end
	local s = ent.TeleExitSound
	if isstring(s) and tdLooksLikeGameSoundPath(s) then return string.Trim(s) end
	return tdDefaultExit()
end

local function SendTeleDoorEditorSync(client, ent)
	if not IsValid(client) or not IsValid(ent) or ent:GetClass() ~= CLASS then return end
	net.Start("ixTeleDoor_EditorSync")
		net.WriteEntity(ent)
		net.WriteString(ent.ixTeleDoorID or "")
		net.WriteString(ent:GetTDName())
		net.WriteString(ent:GetTDDesc())
		net.WriteString(ent:GetTDNetwork())
		net.WriteString(ent:GetTDNoun())
		net.WriteString(ent:TD_GetAccessMsg())
		net.WriteBool(ent:GetTDAccessible())
		net.WriteBool(ent:GetTDHidden())
		net.WriteString(ent.TelePassword or "")
		net.WriteString(tdGetEntranceSound(ent))
		net.WriteString(tdGetExitSound(ent))
		net.WriteFloat(ent:GetTDVolEntrance())
		net.WriteFloat(ent:GetTDVolExit())
		net.WriteFloat(ent:GetTDFadeOut())
		net.WriteFloat(ent:GetTDFadeHold())
		net.WriteFloat(ent:GetTDFadeIn())
		local ep, ea = ent.TeleExitPos, ent.TeleExitAng
		net.WriteBool(ep ~= nil)
		if ep then
			net.WriteVector(ep)
			net.WriteAngle(ea or angle_zero)
		end
		local plg = PL()
		net.WriteUInt((plg and plg.CountExitBackups and plg:CountExitBackups(ent)) or 0, 8)
	net.Send(client)
end

function PLUGIN:TeleDoorArmExitPlacement(client, ent)
	if not IsValid(client) or not IsValid(ent) then return false end
	self._teleExitArm = self._teleExitArm or {}
	self._teleExitArm[client:SteamID64()] = { ent = ent, expires = CurTime() + EXIT_ARM_DURATION }
	return true
end

--- Peek armed exit target without consuming (so primary + several backups can share one arm).
function PLUGIN:TeleDoorGetArmedExit(client)
	self._teleExitArm = self._teleExitArm or {}
	local t = self._teleExitArm[client:SteamID64()]
	if not t then return nil end
	if CurTime() > t.expires then
		self._teleExitArm[client:SteamID64()] = nil
		return nil
	end
	if not IsValid(t.ent) or t.ent:GetClass() ~= CLASS then return nil end
	return t.ent
end

--- Consumes one armed exit target for this player, if still valid.
function PLUGIN:TeleDoorTakeArmedExit(client)
	local ent = self:TeleDoorGetArmedExit(client)
	if IsValid(client) then
		self._teleExitArm = self._teleExitArm or {}
		self._teleExitArm[client:SteamID64()] = nil
	end
	return ent
end

local function serializeExitPose(pos, ang)
	if not pos then return nil end
	ang = ang or angle_zero
	return {
		pos = Vector(pos),
		ang = Angle(ang.p, ang.y, ang.r or 0)
	}
end

function PLUGIN:NormalizeExitBackups(list)
	local out = {}
	if not istable(list) then return out end

	for _, row in ipairs(list) do
		if not istable(row) then continue end

		local pos = row.pos
		if not pos and row.x ~= nil then
			pos = Vector(tonumber(row.x) or 0, tonumber(row.y) or 0, tonumber(row.z) or 0)
		end
		if not pos then continue end

		local ang = row.ang
		if not ang and (row.pitch ~= nil or row.yaw ~= nil) then
			ang = Angle(tonumber(row.pitch) or 0, tonumber(row.yaw) or 0, tonumber(row.roll) or 0)
		end

		out[#out + 1] = serializeExitPose(pos, ang or angle_zero)
	end

	return out
end

function PLUGIN:CountExitBackups(ent)
	if not IsValid(ent) or not istable(ent.TeleExitBackups) then return 0 end
	return #ent.TeleExitBackups
end

function PLUGIN:ClearExitBackups(ent)
	if not IsValid(ent) then return end
	ent.TeleExitBackups = {}
	ent.TeleExitList = ent.TeleExitBackups
end

function PLUGIN:AddExitBackup(ent, pos, ang)
	if not IsValid(ent) or not pos then return false end
	ent.TeleExitBackups = self:NormalizeExitBackups(ent.TeleExitBackups)
	ent.TeleExitBackups[#ent.TeleExitBackups + 1] = serializeExitPose(pos, ang)
	ent.TeleExitList = ent.TeleExitBackups
	return true, #ent.TeleExitBackups
end

--- Primary exit first, then backups (same order ISL / interserver clear-check uses).
function PLUGIN:GetExitCandidates(destEnt)
	local out = {}
	if not IsValid(destEnt) then return out end

	if destEnt.TeleExitPos then
		out[#out + 1] = {
			pos = Vector(destEnt.TeleExitPos),
			ang = Angle(destEnt.TeleExitAng or destEnt:GetAngles())
		}
	else
		out[#out + 1] = {
			pos = destEnt:GetPos(),
			ang = destEnt:GetAngles()
		}
	end

	for _, row in ipairs(self:NormalizeExitBackups(destEnt.TeleExitBackups or destEnt.TeleExitList)) do
		out[#out + 1] = row
	end

	return out
end

function PLUGIN:PickClearExitCandidate(ply, destEnt)
	local candidates = self:GetExitCandidates(destEnt)
	local first = candidates[1]

	for _, cand in ipairs(candidates) do
		if not self:IsExitPosBlocked(ply, cand.pos) then
			return cand, false
		end
	end

	return first, true
end

function PLUGIN:SaveTimerID()
	return "ixTeleDoor_Save_" .. tostring(self.uniqueID or "")
end

function PLUGIN:QueueSave(delay)
	delay = tonumber(delay) or 1
	local id = self:SaveTimerID()
	if timer.Exists(id) then return end
	timer.Create(id, math.max(0.05, delay), 1, function()
		local pl = ix and ix.plugin and ix.plugin.list and ix.plugin.list[self.uniqueID]
		if pl and pl.SaveData then pl:SaveData() end
	end)
end

function PLUGIN:BuildRecord(ent)
	if not IsValid(ent) then return nil end
	local col = ent:GetColor()
	local sub = {}
	for k, v in pairs(ent.TeleSubMaterials or {}) do
		if isnumber(k) then sub[tostring(k)] = v end
	end
	return {
		tdVer = 2,
		id = ent.ixTeleDoorID or "",
		pos = ent:GetPos(),
		ang = ent:GetAngles(),
		model = ent:GetModel(),
		frozen = ent.TeleFrozen and true or false,
		nocollide = ent.TeleNoCollide and true or false,
		color = { r = col.r, g = col.g, b = col.b, a = col.a },
		worldMat = ent.TeleWorldMaterial or "",
		submat = sub,
		exitPos = ent.TeleExitPos and Vector(ent.TeleExitPos) or nil,
		exitAng = ent.TeleExitAng and Angle(ent.TeleExitAng) or nil,
		exitBackups = self:NormalizeExitBackups(ent.TeleExitBackups or ent.TeleExitList),
		password = ent.TelePassword or "",
		name = ent:GetTDName(),
		desc = ent:GetTDDesc(),
		network = ent:GetTDNetwork(),
		noun = ent:GetTDNoun(),
		accessMsg = ent:TD_GetAccessMsg(),
		accessible = ent:GetTDAccessible(),
		-- Always 0/1 so serializers that drop false booleans don't lose "not hidden".
		hidden = ent:GetTDHidden() and 1 or 0,
		entranceSnd = tdSanitizeSoundPath(ent.TeleEntranceSound or "", ent:GetTDName(), ent:GetTDDesc(), tdDefaultEntrance()),
		exitSnd = tdSanitizeSoundPath(ent.TeleExitSound or "", ent:GetTDName(), ent:GetTDDesc(), tdDefaultExit()),
		volIn = ent:GetTDVolEntrance(),
		volOut = ent:GetTDVolExit(),
		fadeOut = ent:GetTDFadeOut(),
		fadeHold = ent:GetTDFadeHold(),
		fadeIn = ent:GetTDFadeIn()
	}
end

function PLUGIN:ApplyRecord(ent, data, bNoTransform)
	if not IsValid(ent) or not istable(data) then return end
	if data.id and data.id ~= "" then ent.ixTeleDoorID = data.id end
	if not bNoTransform then
		if data.pos then ent:SetPos(data.pos) end
		if data.ang then ent:SetAngles(data.ang) end
		if data.model and data.model ~= "" then ent:SetModel(data.model) end
	end
	ent.TelePassword = data.password or ""
	ent.TeleSessions = {}
	ent.TelePasswordAttempts = {}
	ent.TeleSubMaterials = {}
	if istable(data.submat) then
		for k, v in pairs(data.submat) do
			local idx = tonumber(k)
			if idx and isstring(v) then ent.TeleSubMaterials[idx] = v end
		end
	end
	ent.TeleWorldMaterial = data.worldMat or ""
	ent.TeleFrozen = data.frozen ~= false
	ent.TeleNoCollide = data.nocollide and true or false
	ent.TeleExitPos = data.exitPos and Vector(data.exitPos) or nil
	ent.TeleExitAng = data.exitAng and Angle(data.exitAng) or nil
	ent.TeleExitBackups = self:NormalizeExitBackups(data.exitBackups or data.TeleExitBackups or data.TeleExitList)
	ent.TeleExitList = ent.TeleExitBackups

	ent:SetTDName(data.name or "TeleDoor")
	ent:SetTDDesc(data.desc or "")
	ent:SetTDNetwork(data.network or "default")
	ent:SetTDNoun(data.noun or "door")
	ent:TD_SetAccessMsg(data.accessMsg or data.accessmsg or "")
	local function recordHiddenToBool(h)
		if h == nil then return nil end
		if h == true or h == 1 or tonumber(h) == 1 then return true end
		return false
	end
	local ver = tonumber(data.tdVer) or 0
	if ver >= 2 then
		local hid = false
		if data.hidden ~= nil then
			hid = recordHiddenToBool(data.hidden) or false
		end
		ent:SetTDHidden(hid)
		ent:SetTDAccessible(data.accessible ~= false)
	elseif data.hidden ~= nil then
		ent:SetTDHidden(recordHiddenToBool(data.hidden) or false)
		ent:SetTDAccessible(data.accessible ~= false)
	else
		-- Legacy saves: "accessible" controlled both listing and use.
		local legacyOn = data.accessible ~= false
		ent:SetTDHidden(not legacyOn)
		ent:SetTDAccessible(legacyOn)
	end
	ent:SetTDMaterial(ent.TeleWorldMaterial)
	local dn, dd = data.name or "", data.desc or ""
	local es = data.entranceSnd or data.entrance_sound or data.entranceSound
	local xs = data.exitSnd or data.exit_sound or data.exitSound
	if es == nil then
		ent.TeleEntranceSound = tdDefaultEntrance()
	else
		ent.TeleEntranceSound = tdSanitizeSoundPath(es, dn, dd, tdDefaultEntrance())
	end
	if xs == nil then
		ent.TeleExitSound = tdDefaultExit()
	else
		ent.TeleExitSound = tdSanitizeSoundPath(xs, dn, dd, tdDefaultExit())
	end
	ent:SetTDVolEntrance(tonumber(data.volIn) or 75)
	ent:SetTDVolExit(tonumber(data.volOut) or 75)
	ent:SetTDFadeOut(math.Clamp(tonumber(data.fadeOut) or 0.35, 0.05, 15))
	ent:SetTDFadeHold(math.Clamp(tonumber(data.fadeHold) or (TELEDOOR.DEFAULT_FADE_HOLD or 1), 0, 30))
	ent:SetTDFadeIn(math.Clamp(tonumber(data.fadeIn) or 0.45, 0.05, 15))

	if istable(data.color) then
		local r, g, b = tonumber(data.color.r) or 255, tonumber(data.color.g) or 255, tonumber(data.color.b) or 255
		local a = tonumber(data.color.a) or 255
		ent:SetTDColorVec(Vector(r / 255, g / 255, b / 255))
		ent:SetTDAlpha(a)
	else
		ent:SetTDColorVec(Vector(1, 1, 1))
		ent:SetTDAlpha(255)
	end

	ent:TD_UpdatePasswordNW()
	ent:SetCollisionGroup(ent.TeleNoCollide and COLLISION_GROUP_WORLD or COLLISION_GROUP_NONE)
	local p = ent:GetPhysicsObject()
	if IsValid(p) then
		p:EnableMotion(not ent.TeleFrozen)
		if ent.TeleFrozen then p:Sleep() else p:Wake() end
	end
	for i = 0, 31 do ent:SetSubMaterial(i, nil) end
	for idx, path in pairs(ent.TeleSubMaterials) do
		if path and path ~= "" then ent:SetSubMaterial(idx, path) end
	end
	ent:TD_ApplyVisuals()
end

function PLUGIN:CollectSave()
	local prev = self:GetData() or {}
	local nextID = tonumber(prev.nextID) or 1
	local out = { nextID = nextID, entities = {} }
	for _, ent in ipairs(ents.FindByClass(CLASS)) do
		if IsValid(ent) then
			if not ent.ixTeleDoorID or ent.ixTeleDoorID == "" then
				ent.ixTeleDoorID = tostring(out.nextID)
				out.nextID = out.nextID + 1
			end
			local rec = self:BuildRecord(ent)
			if rec then out.entities[#out.entities + 1] = rec end
		end
	end
	return out
end

function PLUGIN:SaveData()
	self:SetData(self:CollectSave())
end

function PLUGIN:LoadData()
	local data = self:GetData() or {}
	local entities = istable(data.entities) and data.entities or {}
	local nextID = tonumber(data.nextID) or 1

	if #entities == 0 then
		local changed = false
		for _, ent in ipairs(ents.FindByClass(CLASS)) do
			if IsValid(ent) and (not ent.ixTeleDoorID or ent.ixTeleDoorID == "") then
				ent.ixTeleDoorID = tostring(nextID)
				nextID = nextID + 1
				changed = true
			end
		end
		if changed then
			self:SetData({ nextID = nextID, entities = self:CollectSave().entities })
		end
		return
	end

	for _, ent in ipairs(ents.FindByClass(CLASS)) do
		if IsValid(ent) then ent:Remove() end
	end

	for _, info in ipairs(entities) do
		local ent = ents.Create(CLASS)
		if not IsValid(ent) then continue end
		ent.ixTeleDoorID = tostring(info.id or "")
		if ent.ixTeleDoorID == "" then
			ent.ixTeleDoorID = tostring(nextID)
			nextID = nextID + 1
		end
		ent:SetPos(info.pos or vector_origin)
		ent:SetAngles(info.ang or angle_zero)
		if info.model and info.model ~= "" then ent:SetModel(info.model) end
		ent:Spawn()
		ent:Activate()
		self:ApplyRecord(ent, info, false)
	end

	data.nextID = math.max(tonumber(data.nextID) or 1, nextID)
	self:SetData(data)
end

function PLUGIN:PostCleanupMap()
	timer.Simple(0, function()
		if ix and ix.plugin and ix.plugin.list and ix.plugin.list[self.uniqueID] then
			ix.plugin.list[self.uniqueID]:LoadData()
		end
	end)
end

function PLUGIN:FindByTeleId(tid)
	for _, e in ipairs(ents.FindByClass(CLASS)) do
		if IsValid(e) and e.ixTeleDoorID == tid then return e end
	end
end

function PLUGIN:InUseRange(ply, ent)
	if not IsValid(ply) or not IsValid(ent) then return false end
	return ply:GetPos():DistToSqr(ent:GetPos()) <= (USE_DIST * USE_DIST)
end

function PLUGIN:GetDestinations(fromEnt, ply)
	local list = {}
	local key = fromEnt:GetTDNetwork()
	for _, e in ipairs(ents.FindByClass(CLASS)) do
		if IsValid(e) and e ~= fromEnt and e:GetTDNetwork() == key and not e:GetTDHidden() then
			list[#list + 1] = e
		end
	end
	return list
end

function PLUGIN:SanitizeDestListForNet(fromEnt, dests)
	local out = {}
	for _, e in ipairs(dests) do
		if IsValid(e) then
			local msg = e:TD_GetAccessMsg() or ""
			if msg == "" and not e:GetTDAccessible() then
				msg = "This door is inaccessible."
			end
			out[#out + 1] = {
				id = e.ixTeleDoorID or "",
				name = e:GetTDName(),
				desc = e:GetTDDesc(),
				hasPassword = e:GetTDHasPassword(),
				accessible = e:GetTDAccessible(),
				accessMsg = msg
			}
		end
	end
	return out
end

function PLUGIN:SendFade(ply, mode, dur)
	net.Start("ixTeleDoor_Fade")
		net.WriteUInt(mode, 3)
		net.WriteFloat(dur or 0)
	net.Send(ply)
end

function PLUGIN:IsExitPosBlocked(ply, pos)
	if not pos then return nil end

	for _, o in player.Iterator() do
		if o ~= ply and IsValid(o) and o:Alive() and o:GetPos():Distance(pos) < 48 then
			return o
		end
	end

	return nil
end

--- True only when every exit candidate (primary + backups) is occupied.
function PLUGIN:IsExitBlocked(ply, destEnt)
	local _, allBlocked = self:PickClearExitCandidate(ply, destEnt)
	if not allBlocked then return nil end

	local first = self:GetExitCandidates(destEnt)[1]
	if not first then return nil end

	return self:IsExitPosBlocked(ply, first.pos)
end

function PLUGIN:CommitTeleport(ply, entrance, dest, exitPose)
	if not IsValid(ply) or not IsValid(entrance) or not IsValid(dest) then return end

	local pose = exitPose
	if not istable(pose) or not pose.pos then
		pose = select(1, self:PickClearExitCandidate(ply, dest))
	end

	local pos = (pose and pose.pos) or dest.TeleExitPos or dest:GetPos()
	local ang = (pose and pose.ang) or dest.TeleExitAng or dest:GetAngles()
	ply:SetPos(pos)
	ply:SetEyeAngles(Angle(ang.p, ang.y, ang.r or 0))

	local ein = tdGetEntranceSound(entrance)
	if ein ~= "" then
		local v = math.Clamp(entrance:GetTDVolEntrance(), 0, 100) / 100
		entrance:EmitSound(ein, 75, 100, v)
	end
	local ex = tdGetExitSound(dest)
	if ex ~= "" then
		local v = math.Clamp(dest:GetTDVolExit(), 0, 100) / 100
		ply:EmitSound(ex, 75, 100, v)
	end
end

function PLUGIN:RunTeleportFlow(ply, entrance, dest, attempt)
	attempt = tonumber(attempt) or 1
	if not IsValid(ply) or not IsValid(entrance) or not IsValid(dest) then
		self:SendFade(ply, 3, 0.3)
		return
	end

	if attempt > 4 then
		self:SendFade(ply, 2, entrance:GetTDFadeIn())
		timer.Simple(entrance:GetTDFadeIn(), function()
			if IsValid(ply) then ply:Notify("The pathway was blocked — someone was in the way.") end
		end)
		return
	end

	local fo = entrance:GetTDFadeOut()
	local fh = entrance:GetTDFadeHold()
	local fi = entrance:GetTDFadeIn()

	local function tryAfterFade(plg)
		if not plg then return end
		if not IsValid(ply) or not IsValid(entrance) or not IsValid(dest) then
			if IsValid(ply) then plg:SendFade(ply, 3, 0.3) end
			return
		end

		local pose, allBlocked = plg:PickClearExitCandidate(ply, dest)
		if allBlocked or not pose then
			local blocker = pose and plg:IsExitPosBlocked(ply, pose.pos) or nil
			if IsValid(blocker) then
				blocker:Notify("You are blocking someone's teleport.")
			end
			ply:Notify("Someone is in your way at the exit. Retrying…")
			timer.Simple(2.5, function()
				if not IsValid(ply) then return end
				plg:RunTeleportFlow(ply, entrance, dest, attempt + 1)
			end)
			return
		end

		plg:CommitTeleport(ply, entrance, dest, pose)
		plg:SendFade(ply, 1, fh)
		timer.Simple(fh, function()
			if not IsValid(ply) then return end
			plg:SendFade(ply, 2, fi)
		end)
	end

	if attempt == 1 then
		self:SendFade(ply, 0, fo)
		timer.Simple(fo, function()
			tryAfterFade(PL())
		end)
	else
		tryAfterFade(PL())
	end
end

function PLUGIN:StartTeleport(ply, entrance, dest)
	if not self:InUseRange(ply, entrance) then return end
	if IsValid(entrance) and not entrance:GetTDAccessible() then return end
	if IsValid(dest) and dest:GetTDHidden() then return end
	if IsValid(dest) and not dest:GetTDAccessible() then
		if IsValid(ply) then
			local msg = dest:TD_GetAccessMsg()
			if msg and msg ~= "" then
				ply:Notify(msg)
			else
				ply:Notify("That destination is not available.")
			end
		end
		return
	end
	self:RunTeleportFlow(ply, entrance, dest, 1)
end

function PLUGIN:DestNeedsExtraPassword(entrance, dest)
	local pa = entrance.TelePassword or ""
	local pb = dest.TelePassword or ""
	if pb == "" then return false end
	return pa ~= pb
end

function PLUGIN:InternalUseAfterUnlock(ply, ent)
	-- Overridden by sv_interserver.lua when ISL is available; local-only fallback below.
	local char = ply:GetCharacter()
	if not char then return end
	local dests = self:GetDestinations(ent, ply)
	if #dests == 0 then
		ply:Notify("No destinations on this network.")
		return
	end
	if #dests == 1 then
		local d = dests[1]
		if self:DestNeedsExtraPassword(ent, d) then
			net.Start("ixTeleDoor_PasswordOpen")
				net.WriteEntity(ent)
				net.WriteEntity(d)
				net.WriteBool(true)
				net.WriteString(d.ixTeleDoorID or "")
			net.Send(ply)
			return
		end
		self:StartTeleport(ply, ent, d)
		return
	end
	net.Start("ixTeleDoor_TravelOpen")
		net.WriteEntity(ent)
		net.WriteTable(self:SanitizeDestListForNet(ent, dests))
	net.Send(ply)
end

function PLUGIN:OnTeleDoorUse(ent, ply)
	local char = ply:GetCharacter()
	if not char then return end
	if not self:InUseRange(ply, ent) then return end
	if (ply.ixNextTeleDoorUse or 0) > CurTime() then return end
	ply.ixNextTeleDoorUse = CurTime() + 0.35

	if not ent:GetTDAccessible() then
		local msg = ent:TD_GetAccessMsg()
		if msg and msg ~= "" then
			ply:Notify(msg)
		else
			ply:Notify("This door is inaccessible.")
		end
		return
	end

	local cid = char:GetID()
	if ent.TelePassword and ent.TelePassword ~= "" and not (ent.TeleSessions and ent.TeleSessions[cid]) then
		net.Start("ixTeleDoor_PasswordOpen")
			net.WriteEntity(ent)
			net.WriteEntity(ent)
			net.WriteBool(false)
			net.WriteString("")
		net.Send(ply)
		return
	end

	self:InternalUseAfterUnlock(ply, ent)
end

net.Receive("ixTeleDoor_PasswordSubmit", function(_, client)
	if (client.ixNextTeleDoorNet or 0) > RealTime() then return end
	client.ixNextTeleDoorNet = RealTime() + 0.35

	local entrance = net.ReadEntity()
	local destEnt = net.ReadEntity()
	local bDestPwd = net.ReadBool()
	local destTeleId = string.sub(string.Trim(net.ReadString() or ""), 1, TELEDOOR.MAX_STR)
	local pwd = net.ReadString()
	pwd = string.sub(pwd or "", 1, TELEDOOR.MAX_PASSWORD_LEN)

	if not IsValid(entrance) or entrance:GetClass() ~= CLASS then return end
	local plg = PL()
	if not plg or not plg:InUseRange(client, entrance) then return end
	if not entrance:GetTDAccessible() then return end

	local char = client:GetCharacter()
	if not char then return end
	local cid = char:GetID()

	if not bDestPwd then
		if entrance.TelePassword == pwd then
			entrance.TeleSessions = entrance.TeleSessions or {}
			entrance.TeleSessions[cid] = true
			plg:InternalUseAfterUnlock(client, entrance)
		else
			entrance.TelePasswordAttempts = entrance.TelePasswordAttempts or {}
			local n = (entrance.TelePasswordAttempts[client:SteamID()] or 0) + 1
			entrance.TelePasswordAttempts[client:SteamID()] = n
			if n >= 10 then
				notifyLocalized(client, "passwordAttemptLimit", "Too many attempts.")
			else
				notifyLocalized(client, "wrongPassword", "Wrong password.")
			end
		end
		return
	end

	if not plg:InUseRange(client, entrance) then return end

	-- Inter-server dest: password is verified on the destination node during clear-check.
	if destTeleId ~= "" and string.StartWith(destTeleId, "remote:") then
		if not plg.StartRemoteTeleport then
			client:Notify("Inter-server travel is unavailable.")
			return
		end

		local parts = string.Explode(":", destTeleId)
		local tag = parts[2] or ""
		local doorID = table.concat(parts, ":", 3)
		local isl = ix.plugin.Get("havensinterserverlink")

		if not isl or not isl.BeginTeleDoorNetworkLookup then
			client:Notify("Inter-server travel is unavailable.")
			return
		end

		isl:BeginTeleDoorNetworkLookup(entrance:GetTDNetwork(), tostring(entrance.ixTeleDoorID or ""), function(result)
			if not IsValid(client) or not IsValid(entrance) then return end

			local found
			for _, row in ipairs(istable(result) and result.doors or {}) do
				if tostring(row.tag or "") == tag and tostring(row.id or "") == doorID then
					found = {
						id = "remote:" .. tag .. ":" .. doorID,
						remoteTag = tag,
						remoteDoorID = doorID,
						name = (row.name or "Remote Door") .. " [" .. tag .. "]",
						desc = row.desc or "",
						hasPassword = row.hasPassword == true,
						accessible = row.accessible ~= false,
						accessMsg = row.accessMsg or "",
						exits = istable(row.exits) and row.exits or {},
						map = row.map or "",
						connectHost = row.connectHost or "",
						connectPort = tonumber(row.connectPort) or 0,
						isRemote = true
					}
					break
				end
			end

			if not found then
				client:Notify("That remote destination is no longer available.")
				return
			end

			plg:StartRemoteTeleport(client, entrance, found, pwd)
		end)
		return
	end

	-- Prefer stable map id (same as TravelPick) so a bad client entity handle cannot substitute the entrance.
	local dest = nil
	if destTeleId ~= "" then
		dest = plg:FindByTeleId(destTeleId)
	end
	if not IsValid(dest) then
		dest = destEnt
	end
	if not IsValid(dest) or dest:GetClass() ~= CLASS then
		notifyLocalized(client, "wrongPassword", "Wrong password.")
		return
	end
	if dest:GetTDNetwork() ~= entrance:GetTDNetwork() or dest:GetTDHidden() or not dest:GetTDAccessible() then
		if IsValid(client) then client:Notify("That destination is not available.") end
		return
	end
	if dest.TelePassword ~= pwd then
		notifyLocalized(client, "wrongPassword", "Wrong password.")
		return
	end
	PL():StartTeleport(client, entrance, dest)
end)

net.Receive("ixTeleDoor_TravelPick", function(_, client)
	local entrance = net.ReadEntity()
	local destId = net.ReadString()
	local plg = PL()
	if not plg then return end

	if plg.HandleTravelPick then
		plg:HandleTravelPick(client, entrance, destId)
		return
	end

	if not IsValid(entrance) or entrance:GetClass() ~= CLASS then return end
	if not entrance:GetTDAccessible() then return end
	if not plg:InUseRange(client, entrance) then return end
	local char = client:GetCharacter()
	if not char or entrance.TelePassword and entrance.TelePassword ~= "" and not (entrance.TeleSessions and entrance.TeleSessions[char:GetID()]) then
		return
	end
	local dest = plg:FindByTeleId(destId)
	if not IsValid(dest) then return end
	if dest:GetTDNetwork() ~= entrance:GetTDNetwork() then return end
	if dest:GetTDHidden() then return end
	if not dest:GetTDAccessible() then
		local msg = dest:TD_GetAccessMsg()
		if msg and msg ~= "" then client:Notify(msg) else client:Notify("That destination is not available.") end
		return
	end
	if plg:DestNeedsExtraPassword(entrance, dest) then
		net.Start("ixTeleDoor_PasswordOpen")
			net.WriteEntity(entrance)
			net.WriteEntity(dest)
			net.WriteBool(true)
			net.WriteString(dest.ixTeleDoorID or "")
		net.Send(client)
		return
	end
	plg:StartTeleport(client, entrance, dest)
end)

net.Receive("ixTeleDoor_EditorRequest", function(_, client)
	local ent = net.ReadEntity()
	if not client:IsAdmin() then return end
	if not IsValid(ent) or ent:GetClass() ~= CLASS then return end
	local plg = PL()
	if not plg then return end
	if not plg:InUseRange(client, ent) and client:GetPos():DistToSqr(ent:GetPos()) > (TRACE_DIST * TRACE_DIST) then return end

	SendTeleDoorEditorSync(client, ent)
end)

net.Receive("ixTeleDoor_EditorApply", function(_, client)
	-- Read entire payload first so the client net buffer never desyncs (fixes "message already started" cascades).
	local ent = net.ReadEntity()
	local name = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local desc = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local network = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local noun = string.sub(net.ReadString(), 1, 64)
	local accessmsg = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local accessible = net.ReadBool()
	local hidden = net.ReadBool()
	local password = string.sub(net.ReadString(), 1, TELEDOOR.MAX_PASSWORD_LEN)
	local sndIn = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local sndOut = string.sub(net.ReadString(), 1, TELEDOOR.MAX_STR)
	local volIn = net.ReadFloat()
	local volOut = net.ReadFloat()
	local fadeOut = net.ReadFloat()
	local fadeHold = net.ReadFloat()
	local fadeIn = net.ReadFloat()

	if not client:IsAdmin() then return end
	if not IsValid(ent) or ent:GetClass() ~= CLASS then return end
	if client:GetPos():DistToSqr(ent:GetPos()) > (TRACE_DIST * TRACE_DIST) then
		client:Notify("Too far from that TeleDoor to save.")
		return
	end
	local plg = PL()
	if not plg then return end

	local ok, applyErr = pcall(function()
		ent:SetTDName(name)
		ent:SetTDDesc(desc)
		ent:SetTDNetwork(network)
		ent:SetTDNoun(noun)
		ent:TD_SetAccessMsg(accessmsg)
		ent:SetTDAccessible(accessible)
		ent:SetTDHidden(hidden)
		ent.TelePassword = password
		ent:TD_UpdatePasswordNW()
		ent.TeleEntranceSound = tdSanitizeSoundPath(sndIn, name, desc, tdDefaultEntrance())
		ent.TeleExitSound = tdSanitizeSoundPath(sndOut, name, desc, tdDefaultExit())
		ent:SetTDVolEntrance(math.Clamp(volIn, 0, 100))
		ent:SetTDVolExit(math.Clamp(volOut, 0, 100))
		ent:SetTDFadeOut(math.Clamp(fadeOut, 0.05, 15))
		ent:SetTDFadeHold(math.Clamp(fadeHold, 0, 30))
		ent:SetTDFadeIn(math.Clamp(fadeIn, 0.05, 15))
		ent.TeleSessions = {}
	end)

	if not ok then
		ErrorNoHalt("[havensteledoors] ixTeleDoor_EditorApply failed: " .. tostring(applyErr) .. "\n")
		client:Notify("TeleDoor save failed — see server console.")
		return
	end

	plg:QueueSave(0.2)
	SendTeleDoorEditorSync(client, ent)
	-- Success toast is shown on the client when EditorSync is received (see cl_teledoor_editor).
end)

net.Receive("ixTeleDoor_CaptureExit", function(_, client)
	local ent = net.ReadEntity()
	if not client:IsAdmin() then return end
	if not IsValid(ent) or ent:GetClass() ~= CLASS then return end
	if client:GetPos():DistToSqr(ent:GetPos()) > (TRACE_DIST * TRACE_DIST) then
		client:Notify("Too far from that TeleDoor.")
		return
	end
	local plg = PL()
	if not plg or not plg:TeleDoorArmExitPlacement(client, ent) then return end
	client:Notify("Armed this door for exit placement. Stand at the arrival spot and aim the view, then /teledoorsetexit (primary) and optional /teledoorbackupexit (extra spots). Arm stays active for backups.")
end)

function PLUGIN:SpawnTeleDoor(client, model, name, desc, pos, ang)
	local ent = ents.Create(CLASS)
	if not IsValid(ent) then return nil end
	local data = self:GetData() or {}
	local nextID = tonumber(data.nextID) or 1
	ent.ixTeleDoorID = tostring(nextID)
	data.nextID = nextID + 1
	self:SetData(data)

	ent:SetModel(model)
	ent:SetPos(pos)
	ent:SetAngles(ang)
	ent:Spawn()
	ent:Activate()
	ent:SetTDName(name or "TeleDoor")
	ent:SetTDDesc(desc or "")
	ent.TeleEntranceSound = tdDefaultEntrance()
	ent.TeleExitSound = tdDefaultExit()
	ent.TeleExitPos = ent:GetPos() + ent:GetForward() * 40
	ent.TeleExitAng = ent:GetAngles()
	ent.TeleExitBackups = {}
	ent.TeleExitList = ent.TeleExitBackups
	ent:TD_UpdatePasswordNW()
	ent:TD_ApplyVisuals()
	self:QueueSave(0.2)
	return ent
end

function PLUGIN:ClipboardFromEnt(ent)
	if not IsValid(ent) then return nil end
	local r = self:BuildRecord(ent)
	if r then r.id = nil end
	return r
end

function PLUGIN:ClipboardApplyToEnt(ent, data, bKeepTransform)
	if not IsValid(ent) or not istable(data) then return end
	local id = ent.ixTeleDoorID
	local pos, ang = ent:GetPos(), ent:GetAngles()
	local fr, nc = ent.TeleFrozen, ent.TeleNoCollide
	self:ApplyRecord(ent, data, bKeepTransform)
	if bKeepTransform then
		ent:SetPos(pos)
		ent:SetAngles(ang)
		ent.TeleFrozen = fr
		ent.TeleNoCollide = nc
		ent:SetCollisionGroup(ent.TeleNoCollide and COLLISION_GROUP_WORLD or COLLISION_GROUP_NONE)
		local p = ent:GetPhysicsObject()
		if IsValid(p) then
			p:EnableMotion(not ent.TeleFrozen)
			if ent.TeleFrozen then p:Sleep() else p:Wake() end
		end
	end
	ent.ixTeleDoorID = id
	ent:TD_UpdatePasswordNW()
	ent:TD_ApplyVisuals()
	self:QueueSave(0.2)
end

PLUGIN.TeleClipboard = PLUGIN.TeleClipboard or nil


