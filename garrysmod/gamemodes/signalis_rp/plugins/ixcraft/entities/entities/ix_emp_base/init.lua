AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Use(ply)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return
	end

	if (not self:CanUse(ply)) then
		return
	end

	local shooter = self:GetShooter()

	if (shooter == ply) then
		self:LeaveTurret(ply)
		return
	end

	if (IsValid(shooter)) then
		return
	end

	-- Hold-E menu: do NOT use Helix PerformInteraction — it requires the aim trace to hit
	-- this exact entity, but players look at the hull/yaw prop (gred_prop_emp).
	local holdTime = math.max(0.15, tonumber(ix.config.Get("itemPickupTime", 0.5)) or 0.5)
	local timerID = "ixEmpHoldMenu" .. ply:SteamID()

	-- Already holding this gun — don't restart the timer every Use spam tick.
	if (ply.ixEmpHoldTarget == self and timer.Exists(timerID)) then
		return
	end

	ply.ixEmpHoldTarget = self
	ply.ixEmpHoldOpenedMenu = nil
	ply.ixEmpHoldStart = CurTime()

	timer.Create(timerID, holdTime, 1, function()
		if (!IsValid(ply) or !IsValid(self)) then
			return
		end

		if (ply.ixEmpHoldTarget != self) then
			return
		end

		if (!ply:KeyDown(IN_USE)) then
			return
		end

		local aimed = ix.emplacement.GetAimedEmplacement(ply, 128)

		if (aimed != self) then
			return
		end

		ply.ixEmpHoldOpenedMenu = true
		ix.emplacement.OpenMenuFor(ply, self)
	end)
end

function ENT:PreFire(ammo, ct, ply)
	ix.emplacement.CallGred("PreFire", self, ammo, ct, ply)

	if (!SERVER) then
		return
	end

	self:OnIxShotFired(ply)
end

function ENT:OnIxShotFired(ply)
	local def = self:GetIxDef()

	if (!def) then
		return
	end

	-- Consume FIFO belt and force GetAmmo to match (gred_sv_limitedammo can subtract 0).
	if (self.EmplacementType == "MG") then
		self.ixBeltRounds = self.ixBeltRounds or {}
		local hadRound = #self.ixBeltRounds > 0

		if (hadRound) then
			table.remove(self.ixBeltRounds, 1)
		end

		local remaining = #self.ixBeltRounds

		if (self.SetAmmo) then
			self:SetAmmo(remaining)
		end

		if (hadRound and def.casingItem) then
			local origin = self:GetPos()

			if (IsValid(ply)) then
				origin = ply:GetPos()
			end

			ix.emplacement.DepositBrass(ply, def.casingItem, origin)
		end
	end

	-- Cannons: leave spent casing seated until R. Do not auto-eject into inventory/floor.
	if (self.EmplacementType == "Cannon") then
		self:SetIxSpentCasing(true, self:GetAmmoType())
	end

	ix.emplacement.QueueSave()
end

local casingOffset = Angle(0, 180)

--- gred FireCannon still calls EjectShell — we only mark spent brass; R ejects it.
function ENT:EjectShell(CurrentMuzzle, curShell)
	if (self.EmplacementType != "Cannon") then
		return
	end

	self:SetIxSpentCasing(true, curShell or self:GetAmmoType())
end

function ENT:IxGetShellEjectPose(CurrentMuzzle)
	local muzzle = CurrentMuzzle or (self.GetCurrentMuzzle and self:GetCurrentMuzzle()) or 1
	local shellEject = self.TurretEjects and self.TurretEjects[muzzle - 1]
	shellEject = shellEject or (self.TurretEjects and self.TurretEjects[1])

	local pos = self:GetPos() + Vector(0, 0, 20)
	local ang = self:GetAngles()

	if (shellEject) then
		pos = self:LocalToWorld(shellEject.Pos or vector_origin)
		ang = self:LocalToWorldAngles(shellEject.Ang or angle_zero)
		ang:Sub(casingOffset)
	else
		-- No shelleject attachment: throw out the breech roughly rearward.
		ang = self:LocalToWorldAngles(Angle(0, 180, 0))
		pos = self:LocalToWorld(Vector(-40, 0, 10))
	end

	return pos, ang
end

--- Spawn a Helix shell/casing out the breech with rearward velocity (gred-style floor eject).
function ENT:IxSpawnEjectedShellItem(itemID)
	if (!isstring(itemID) or !ix.item.list[itemID]) then
		return false
	end

	local pos, ang = self:IxGetShellEjectPose()
	local data = {
		stack = 1,
		_ixforgePreserveCount = true,
	}

	-- Shell clatter only — PlayAnim handles breech-open (reload_start). Use EmitSound so
	-- PlayAnim's CreateSound:Stop() cannot mute this cue.
	local at = self.ATReloadSound or "small"
	self:EmitSound("gred_emp/common/reload" .. at .. "_shell.wav", 80, 100, 1)

	ix.item.Spawn(itemID, pos, function(_, entity)
		if (!IsValid(entity)) then
			return
		end

		entity:SetPos(pos)
		entity:SetAngles(ang)

		timer.Simple(0, function()
			if (!IsValid(entity)) then
				return
			end

			local item = entity.GetItemTable and entity:GetItemTable()

			if (item and ix.emplacement.ApplyShellEntityVisuals) then
				ix.emplacement.ApplyShellEntityVisuals(entity, item)
			end

			local phys = entity:GetPhysicsObject()

			if (IsValid(phys)) then
				phys:Wake()
				phys:EnableMotion(true)
				-- Forward of gred eject pose points out the breech after the 180° offset.
				phys:SetVelocity(ang:Forward() * 160 + Vector(0, 0, 55))
				phys:AddAngleVelocity(VectorRand() * 280)
			end
		end)
	end, ang, data)

	return true
end

--- R: eject live chambered shell OR spent casing out the back. Never auto after a shot.
function ENT:IxEjectCannonChamber(ply)
	if (self.EmplacementType != "Cannon") then
		return false
	end

	local ammo = self:GetAmmo() or 0
	local hasLive = ammo > 0
	local hasSpent = self.ixSpentCasing == true

	if (!hasLive and !hasSpent) then
		return false
	end

	local itemID

	if (hasLive) then
		local ammoTypeIdx = self:GetAmmoType()
		local shellInfo = self.AmmunitionTypes and self.AmmunitionTypes[ammoTypeIdx]
		local shellType = shellInfo and shellInfo.ShellType
		itemID = shellType and ix.emplacement.shellTypeToItem and ix.emplacement.shellTypeToItem[shellType]
	else
		local def = self:GetIxDef()
		itemID = def and def.casingItem or "bullet_casing_cannon"
	end

	if (!itemID or !ix.item.list[itemID]) then
		return false
	end

	self:IxSpawnEjectedShellItem(itemID)
	self:SetAmmo(0)
	self:SetIxSpentCasing(false)

	-- Open / keep breech in reload wait for the next shell.
	if (hasLive) then
		if (self.PlayAnim) then
			self:PlayAnim()
		else
			self:SetIsReloading(true)
		end
	elseif (!self:GetIsReloading()) then
		if (self.PlayAnim) then
			self:PlayAnim(true)
		else
			self:SetIsReloading(true)
		end
	end

	if (IsValid(ply) and ply:IsPlayer()) then
		ply:Notify(hasLive and "Shell ejected." or "Casing ejected.")
	end

	ix.emplacement.QueueSave()

	return true
end

--- R key: cannons eject chamber contents; MGs unload seated mag or open for insert.
function ENT:IxOnReloadKey(ply, ammo)
	if (self.EmplacementType == "Cannon") then
		if (ammo > 0 or self.ixSpentCasing) then
			return self:IxEjectCannonChamber(ply)
		end

		return false
	end

	-- MG: only eject when a magazine is actually seated. Never invent one from an empty build.
	if (self:GetIxMagIn()) then
		self:Reload(ply)
		return true
	end

	-- Already open / waiting for a mag — don't restart the eject anim.
	if (self:GetIsReloading()) then
		return false
	end

	-- Empty gun: open feed / enter reload wait without ejecting a phantom mag.
	self:Reload(ply)
	return true
end

function ENT:CalcAmmoType(ammo, IsReloading, ct, ply)
	-- R ejects live or spent cannon shells even while PlayAnim has IsReloading set.
	local cannonEject = self.EmplacementType == "Cannon" and (ammo > 0 or self.ixSpentCasing)
	local canReloadKey = (not IsReloading) or cannonEject

	if (IsValid(ply) and ply:KeyDown(IN_RELOAD) and canReloadKey) then
		if ((self.ixNextEject or 0) <= ct) then
			if (self:IxOnReloadKey(ply, ammo)) then
				self.ixNextEject = ct + 0.45
			end
		end
	end

	if (self.AmmunitionTypes) then
		if (ply:KeyDown(IN_ATTACK2)) then
			if (self.NextSwitchAmmoType <= ct) then
				-- Only cycle shell types while empty / not manually chambered wait — keep gred behavior loose.
				if (self.EmplacementType == "MG") then
					self:SwitchAmmoType(ply, ct)
				elseif ((self:GetAmmo() or 0) <= 0 and !self.ixSpentCasing) then
					-- Switching type while a live shell or spent casing is seated needs R first.
					self:SwitchAmmoType(ply, ct)
				end

				self.NextSwitchAmmoType = ct + 0.3
			end
		end

		if (self.CanSwitchTimeFuse) then
			local cur = self.AmmunitionTypes[self:GetAmmoType()]

			if (cur and cur[1] == "Time-fused") then
				if (self.NextSwitchTimeFuse <= ct) then
					if (ply:KeyDown(IN_SPEED)) then
						self:SetNewFuseTime(ply)
					end

					if (ply:KeyDown(IN_WALK)) then
						self:SetNewFuseTime(ply, true)
					end

					self.NextSwitchTimeFuse = ct + 0.2
				end
			end
		end
	end
end

--- Override MG reload eject: Helix magazine with remaining FIFO rounds, not prop_physics.
function ENT:IxEjectMagazineItem()
	-- Fresh builds / empty guns have no seated mag — never spawn a phantom empty tray.
	if (!self:GetIxMagIn()) then
		return
	end

	local def = self:GetIxDef()

	if (!def or !def.magItem) then
		return
	end

	local remaining = istable(self.ixBeltRounds) and table.Copy(self.ixBeltRounds) or {}
	local pos = self:LocalToWorld(Vector(0, 15, 10))
	local ang = self:LocalToWorldAngles(Angle(0, 0, 0))
	local data = {
		roundsList = remaining,
		roundCount = #remaining,
		_ixforgePreserveCount = true,
	}

	local shooter = self:GetShooter()

	if (IsValid(shooter) and shooter:IsPlayer()) then
		local character = shooter:GetCharacter()
		local inventory = character and character:GetInventory()

		if (inventory and inventory:Add(def.magItem, 1, data) != false) then
			self.ixBeltRounds = {}
			self:SetIxMagIn(false)

			if (self.SetAmmo) then
				self:SetAmmo(0)
			end

			ix.emplacement.QueueSave()
			return
		end
	end

	ix.item.Spawn(def.magItem, pos, nil, ang, data)
	self.ixBeltRounds = {}
	self:SetIxMagIn(false)

	if (self.SetAmmo) then
		self:SetAmmo(0)
	end

	ix.emplacement.QueueSave()
end

function ENT:ManualReload(ammo)
	-- Always use Helix mag/shell loading for our emplacements (ignore gred cvars).
	if (ammo == 0 and self.EmplacementType != "MG") then
		self:IxTryLoadCannonShell()
		return
	end

	if (self.EmplacementType == "MG" and (ammo >= 0 and ammo < self.Ammo) and self:GetIsReloading()) then
		self:IxTryInsertMagazineFromWorld()
	end
end

function ENT:IxTryInsertMagazineFromWorld()
	local def = self:GetIxDef()

	if (!def or !def.magItem) then
		return false
	end

	if (!self.bboxMin) then
		self.bboxMin, self.bboxMax = self:GetModelBounds()
	end

	local pos = self:GetPos()
	local found

	for _, ent in ipairs(ents.FindInBox(self.bboxMin + pos, self.bboxMax + pos)) do
		if (!IsValid(ent)) then
			continue
		end

		-- Dropped Helix mag item.
		if (ent:GetClass() == "ix_item" and ent.ixItemID) then
			local item = ix.item.instances[ent.ixItemID]

			if (item and item.uniqueID == def.magItem) then
				found = {kind = "item", ent = ent, item = item}
				break
			end
		end

		-- Legacy gred mag props (still accept, treat as full belt of default ammo).
		if (ent.gredGunEntity and (ent.gredGunEntity == def.gredClass or ent.gredGunEntity == def.altGredClass or ent.gredGunEntity == self:GetClass())) then
			found = {kind = "prop", ent = ent}
			break
		end
	end

	if (!found) then
		return false
	end

	local roundsList = {}

	if (found.kind == "item") then
		roundsList = (found.item.GetRoundsList and found.item:GetRoundsList()) or found.item:GetData("roundsList", {})

		if (!istable(roundsList)) then
			roundsList = {}
		end

		found.item:Remove()
	else
		-- Full default belt of first allowed ammo.
		local ammoType = "762x51mm"

		for k in pairs(def.allowedAmmo or {}) do
			ammoType = k
			break
		end

		for i = 1, def.capacity do
			roundsList[i] = ammoType
		end

		found.ent:Remove()
	end

	self:SetPlaybackRate(1)

	if (self.CycleRate) then
		self:SetCycle(self.CycleRate)
	end

	if (self.sounds and self.sounds.reloadend) then
		self.sounds.reloadend:Stop()
		self.sounds.reloadend:Play()
	end

	self:SetIxMagIn(true)
	self.NewMagIn = true
	self.ixBeltRounds = roundsList

	timer.Simple(self.ReloadTime or 1, function()
		if (!IsValid(self)) then
			return
		end

		self:SetAmmo(#self.ixBeltRounds)
		self:SetIsReloading(false)
		self.NewMagIn = false
		ix.emplacement.QueueSave()
	end)

	return true
end

function ENT:IxTryLoadCannonShell()
	-- Spent casing still seated — must R-eject before chambering a live shell.
	if (self.ixSpentCasing) then
		return false
	end

	if (!self.bboxMin) then
		self.bboxMin, self.bboxMax = self:GetModelBounds()
	end

	local pos = self:GetPos()

	for _, ent in ipairs(ents.FindInBox(self.bboxMin + pos, self.bboxMax + pos)) do
		if (!IsValid(ent) or ent:GetClass() != "ix_item" or !ent.ixItemID) then
			continue
		end

		local item = ix.item.instances[ent.ixItemID]

		if (!item) then
			continue
		end

		local shellType = ix.emplacement.shellAmmoToType[item.uniqueID]

		if (!shellType or !self.CheckShellType or !self:CheckShellType(shellType)) then
			continue
		end

		if (self.EmplacementType == "Cannon") then
			self.AnimPlaying = true
			self:SetIxSpentCasing(false)
		end

		for k, v in pairs(self.AmmunitionTypes or {}) do
			if (v.ShellType == shellType) then
				self:SetAmmoType(k)
				break
			end
		end

		item:Remove()

		-- Match gred ManualReload shell-seat cue (EmitSound so it isn't muted by CreateSound stops).
		local at = self.ATReloadSound or "small"
		self:EmitSound("gred_emp/common/reload" .. at .. "_shell.wav", 80, 100, 1)

		timer.Simple(1.3, function()
			if (!IsValid(self)) then
				return
			end

			if (self.sounds and self.sounds.reload_start) then
				self.sounds.reload_start:Stop()
			end

			local finishSnd = "gred_emp/common/reload" .. at .. "_2.wav"
			self:EmitSound(finishSnd, 80, 100, 1)

			if (self.UseSingAnim) then
				self:SetCycle(0.8)
				self:SetPlaybackRate(1)
			else
				self:ResetSequence("reload_finish")
			end

			timer.Simple(SoundDuration(finishSnd), function()
				if (!IsValid(self)) then
					return
				end

				self.AnimPlaying = false
				self:SetAmmo(1)
				self:SetIsReloading(false)
				ix.emplacement.QueueSave()
			end)
		end)

		return true
	end

	return false
end

function ENT:IxInsertMagazineFromInventory(client)
	if (!IsValid(client) or self.EmplacementType != "MG") then
		return false
	end

	local def = self:GetIxDef()

	if (!def or !def.magItem) then
		return false
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return false
	end

	local magItem

	for _, item in pairs(inventory:GetItems()) do
		if (item.uniqueID == def.magItem) then
			local list = item.GetRoundsList and item:GetRoundsList() or {}

			if (#list > 0) then
				magItem = item
				break
			elseif (!magItem) then
				magItem = item
			end
		end
	end

	if (!magItem) then
		client:Notify("You have no compatible magazine.")
		return false
	end

	-- Begin reload anim if not already, eject current mag first.
	if (self:GetIxMagIn() and self:GetAmmo() >= 0) then
		self:IxEjectMagazineItem()
		self:SetIxMagIn(false)
	end

	local roundsList = magItem.GetRoundsList and magItem:GetRoundsList() or {}

	if (!istable(roundsList)) then
		roundsList = {}
	end

	magItem:Remove()

	self:SetIxMagIn(true)
	self.ixBeltRounds = roundsList
	self:SetAmmo(#roundsList)
	self:SetIsReloading(false)
	ix.emplacement.QueueSave()

	client:Notify(string.format("Magazine inserted (%d rounds).", #roundsList))

	return true
end

function ENT:OnOptionSelected(client, option, data)
	-- Prefer lib handler (also used by net receivers). Avoids depending on meta lookup.
	if (ix.emplacement and ix.emplacement.HandleMenuOption) then
		ix.emplacement.HandleMenuOption(client, self, option)
	end
end

function ENT:OnRemove()
	if (!self.ixLoadingFromSave and !self.ixEmpNoPersist and ix.emplacement and ix.emplacement.QueueSave) then
		ix.emplacement.QueueSave()
	end

	ix.emplacement.CallGred("OnRemove", self)
end

function ENT:SpawnFunction(ply, tr, className)
	if (!tr.Hit) then
		return
	end

	local ent = ents.Create(className or self.ClassName)

	if (!IsValid(ent)) then
		return
	end

	ent:SetPos(tr.HitPos + tr.HitNormal)
	ent:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
	ent.Owner = ply
	ent:Spawn()
	ent:Activate()

	timer.Simple(0, function()
		if (!IsValid(ent)) then
			return
		end

		if (ent.EnsureUnloaded) then
			ent:EnsureUnloaded()
		end

		if (ix.emplacement and ix.emplacement.SetHullFrozen) then
			ix.emplacement.SetHullFrozen(ent, true)
		end
	end)

	return ent
end

function ENT:Initialize()
	-- Ensure gred Init gets real models even if the derived SENT table was thin on this realm.
	local def = self.GetIxDef and self:GetIxDef() or nil

	if (istable(def)) then
		if (isstring(def.turretModel) and def.turretModel != "") then
			self.TurretModel = def.turretModel
		end

		if (isstring(def.hullModel) and def.hullModel != "") then
			self.HullModel = def.hullModel
		end

		if (isstring(def.yawModel) and def.yawModel != "") then
			self.YawModel = def.yawModel
		end

		if (def.yawPos != nil) then
			self.YawPos = def.yawPos
		end

		if (def.turretPos != nil) then
			self.TurretPos = def.turretPos
		end
	end

	ix.emplacement.CallGred("Initialize", self)

	self.bNoPersist = true
	self.ShowPlayerInteraction = true
	self:SetDeconstructing(false)
	self:SetDeconstructProgress(0)
	self:SetDeconstructPoints(0)
	self:SetDeconstructRequired(0)

	-- gred SetupDataTables/Initialize fills ammo; wipe after that settles unless restoring a save.
	if (!self.ixLoadingFromSave) then
		self:EnsureUnloaded()

		timer.Simple(0, function()
			if (IsValid(self) and !self.ixLoadingFromSave) then
				self:EnsureUnloaded()

				-- Hull is created in InitParts; freeze after it exists (admin spawn / build finish).
				if (self.ixWantHullFrozen != false and ix.emplacement and ix.emplacement.SetHullFrozen) then
					ix.emplacement.SetHullFrozen(self, true)
				end
			end
		end)

		timer.Simple(0.1, function()
			if (IsValid(self) and !self.ixLoadingFromSave and self.EnsureReadyToLoad) then
				self:EnsureReadyToLoad()
			end
		end)
	else
		self.ixBeltRounds = self.ixBeltRounds or {}
	end
end
