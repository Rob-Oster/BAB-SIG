AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Haven Jukebox"
ENT.Category = "Haven Media"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = false
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("Float", 0, "PlayRange")
	self:NetworkVar("Float", 1, "PlayVolume")
	self:NetworkVar("Bool", 0, "Locked")
	self:NetworkVar("Bool", 1, "IsPlaying")
	self:NetworkVar("Bool", 2, "IsPaused")
	self:NetworkVar("String", 0, "TrackTitle")
end

if SERVER then
	function ENT:SpawnFunction(client, trace)
		if not trace.Hit then return end

		local entity = ents.Create("ix_haven_jukebox")
		entity:SetPos(trace.HitPos + trace.HitNormal * 8)
		entity:SetAngles(Angle(0, client:EyeAngles().y + 180, 0))
		entity:Spawn()
		entity:Activate()

		local phys = entity:GetPhysicsObject()
		if IsValid(phys) then
			phys:EnableMotion(false)
		end

		return entity
	end

	function ENT:Initialize()
		self:SetModel("models/props_lab/citizenradio.mdl")
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		self:SetPlayRange(ix.config.Get("havenmedia_defaultRange", 700))
		self:SetPlayVolume(ix.config.Get("havenmedia_defaultVolume", 0.7))
		self:SetLocked(false)
		self:SetIsPlaying(false)
		self:SetIsPaused(false)
		self:SetTrackTitle("")

		self.mediaQueue = {}
		self.mediaCurrent = nil
		self.mediaStartedAt = 0
		self.mediaStartedUnix = 0
		self.mediaOffset = 0
		self.mediaPausePos = 0
		self.mediaPaused = false
		self.havenMapID = "jb_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))

		local phys = self:GetPhysicsObject()
		if IsValid(phys) then
			phys:Wake()
			phys:EnableMotion(false)
		end
	end

	function ENT:BroadcastMediaState(target)
		local payload = ix.havenMedia.GetJukeboxSession(self)
		if not payload then return end

		net.Start("ixHavenMediaJukeboxState")
		net.WriteEntity(self)
		net.WriteTable(payload)

		if IsValid(target) then
			net.Send(target)
		else
			net.Broadcast()
		end
	end

	function ENT:StartTrack(track, offset)
		if not istable(track) then return end

		self.mediaCurrent = track
		self.mediaOffset = math.max(0, tonumber(offset) or 0)
		self.mediaPausePos = 0
		self.mediaPaused = false
		self.mediaStartedAt = CurTime()
		self.mediaStartedUnix = os.time()
		self:SetIsPlaying(true)
		self:SetIsPaused(false)
		self:SetTrackTitle(tostring(track.title or "Untitled"))
		self:BroadcastMediaState()
	end

	function ENT:StopMedia()
		self.mediaCurrent = nil
		self.mediaStartedAt = 0
		self.mediaStartedUnix = 0
		self.mediaOffset = 0
		self.mediaPausePos = 0
		self.mediaPaused = false
		self:SetIsPlaying(false)
		self:SetIsPaused(false)
		self:SetTrackTitle("")
		self:BroadcastMediaState()
	end

	function ENT:PlayNext()
		self.mediaQueue = self.mediaQueue or {}
		local nextTrack = table.remove(self.mediaQueue, 1)

		if not nextTrack then
			self:StopMedia()
			return
		end

		self:StartTrack(nextTrack, 0)
	end

	function ENT:SetPaused(paused)
		if not self:GetIsPlaying() or not self.mediaCurrent then
			return
		end

		if paused then
			if self.mediaPaused then return end
			self.mediaPausePos = ix.havenMedia.GetSessionOffset({
				startedAt = self.mediaStartedAt,
				offset = self.mediaOffset,
				paused = false
			})
			self.mediaPaused = true
			self:SetIsPaused(true)
		else
			if not self.mediaPaused then return end
			self.mediaOffset = tonumber(self.mediaPausePos) or 0
			self.mediaStartedAt = CurTime()
			self.mediaStartedUnix = os.time()
			self.mediaPaused = false
			self.mediaPausePos = 0
			self:SetIsPaused(false)
		end

		self:BroadcastMediaState()
	end

	function ENT:Think()
		if not self:GetIsPlaying() or self.mediaPaused or not self.mediaCurrent then
			self:NextThink(CurTime() + 1)
			return true
		end

		local duration = ix.havenMedia.GetTrackDuration(self.mediaCurrent)
		if duration > 0 then
			local offset = ix.havenMedia.GetSessionOffset({
				startedAt = self.mediaStartedAt,
				offset = self.mediaOffset,
				paused = false
			})

			if offset >= duration + 0.5 then
				self:PlayNext()
			end
		end

		-- Soft resync so late arrivals / drift stay aligned
		self._nextBroadcast = self._nextBroadcast or 0
		if CurTime() >= self._nextBroadcast then
			self._nextBroadcast = CurTime() + ix.config.Get("havenmedia_syncInterval", 3)
			self:BroadcastMediaState()
		end

		self:NextThink(CurTime() + 1)
		return true
	end

	function ENT:Use(client)
		if not IsValid(client) or not client:IsPlayer() then return end

		if self:GetLocked() and not ix.havenMedia.IsMusicStaff(client) then
			ix.havenMedia.Toast(client, "This jukebox is locked.")
			return
		end

		net.Start("ixHavenMediaJukeboxOpen")
		net.WriteEntity(self)
		net.WriteTable(ix.havenMedia.GetJukeboxSession(self) or {})
		net.Send(client)
	end

	function ENT:OnRemove()
		-- no-op; save system snapshots remaining jukeboxes
	end
end

if CLIENT then
	function ENT:Draw()
		self:DrawModel()
	end

	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local title = tooltip:AddRow("name")
		title:SetImportant()
		title:SetText("Jukebox")
		title:SizeToContents()

		local status = tooltip:AddRow("status")
		if self:GetIsPlaying() then
			local label = self:GetIsPaused() and "Paused" or "Playing"
			status:SetText(label .. ": " .. (self:GetTrackTitle() ~= "" and self:GetTrackTitle() or "Untitled"))
		else
			status:SetText("Idle")
		end
		status:SizeToContents()

		local meta = tooltip:AddRow("meta")
		meta:SetText(string.format("Vol %.0f%%  Range %d%s",
			(self:GetPlayVolume() or 0.7) * 100,
			math.floor(self:GetPlayRange() or 700),
			self:GetLocked() and "  LOCKED" or ""))
		meta:SizeToContents()
	end
end
