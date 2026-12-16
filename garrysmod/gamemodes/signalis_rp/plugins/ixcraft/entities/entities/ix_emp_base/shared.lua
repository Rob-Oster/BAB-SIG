ENT.Type = "anim"
ENT.Base = "gred_emp_base"
ENT.PrintName = "[IX] Emplacement Base"
ENT.Author = "Signalis RP"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.AdminSpawnable = false
ENT.Category = "Signalis Emplacements"

ENT.IsIxEmplacement = true
ENT.IsEmplacement = true
ENT.bNoPersist = true
ENT.ShowPlayerInteraction = true
ENT.MagIn = false -- never start with a mag seated

ENT.ixDefKey = nil -- set on variants to index ix.emplacement.defs

function ENT:GetIxDef()
	if (self.ixDefKey and ix.emplacement and ix.emplacement.defs) then
		return ix.emplacement.defs[self.ixDefKey]
	end

	return ix.emplacement and ix.emplacement.GetDefByEntClass(self:GetClass()) or nil
end

function ENT:GetRecipeID()
	return tostring(self.ixRecipeID or "")
end

function ENT:GetDisplayName()
	local def = self:GetIxDef()

	if (def and isstring(def.name) and def.name != "") then
		return def.name
	end

	return self.PrintName or "Emplacement"
end

--- Keep MagIn readable on clients (gred MagIn is not a NetworkVar).
function ENT:SetIxMagIn(state)
	self.MagIn = state == true

	if (SERVER) then
		self:SetNW2Bool("ixEmpMagIn", self.MagIn)
	end
end

function ENT:GetIxMagIn()
	if (SERVER) then
		return self.MagIn == true
	end

	return self:GetNW2Bool("ixEmpMagIn", false)
end

--- Spent casing still in the breech after firing (needs R to eject).
function ENT:SetIxSpentCasing(state, ammoTypeIdx)
	self.ixSpentCasing = state == true
	self.ixSpentAmmoType = state and (ammoTypeIdx or self.ixSpentAmmoType or (self.GetAmmoType and self:GetAmmoType()) or 1) or nil

	if (SERVER) then
		self:SetNW2Bool("ixEmpSpentCasing", self.ixSpentCasing)
	end
end

function ENT:GetIxSpentCasing()
	if (SERVER) then
		return self.ixSpentCasing == true
	end

	return self:GetNW2Bool("ixEmpSpentCasing", false)
end

-- Do NOT override SetupDataTables and call self.BaseClass.SetupDataTables(self):
-- on scripted ents that resolves back to this same table and stack-overflows,
-- leaving GetHull/GetShooter NetworkVars unregistered.

--- MG shots are gated by our FIFO belt, not gred_sv_limitedammo (which can leave GetAmmo > 0 forever).
function ENT:CanShoot(ammo, ct, ply, IsReloading)
	if (self.EmplacementType == "MG" and istable(self.ixBeltRounds)) then
		return (#self.ixBeltRounds > 0) and (self.NextShot <= ct) and !IsReloading
	end

	return ix.emplacement.CallGred("CanShoot", self, ammo, ct, ply, IsReloading)
end

-- Deconstruct progress (NW2 so it works on hot-reload / save restores).
function ENT:SetDeconstructing(state)
	self:SetNW2Bool("ixEmpDeconstructing", state == true)
end

function ENT:GetDeconstructing()
	return self:GetNW2Bool("ixEmpDeconstructing", false)
end

function ENT:SetDeconstructProgress(progress)
	self:SetNW2Float("ixEmpDeconProgress", math.Clamp(tonumber(progress) or 0, 0, 1))
end

function ENT:GetDeconstructProgress()
	return self:GetNW2Float("ixEmpDeconProgress", 0)
end

function ENT:SetDeconstructPoints(points)
	self:SetNW2Float("ixEmpDeconPoints", math.max(0, tonumber(points) or 0))
end

function ENT:GetDeconstructPoints()
	return self:GetNW2Float("ixEmpDeconPoints", 0)
end

function ENT:SetDeconstructRequired(points)
	self:SetNW2Float("ixEmpDeconRequired", math.max(0, tonumber(points) or 0))
end

function ENT:GetDeconstructRequired()
	return self:GetNW2Float("ixEmpDeconRequired", 0)
end

--- Force empty chamber / empty belt. Safe to call after gred Initialize sets full ammo.
function ENT:EnsureUnloaded()
	self:SetIxMagIn(false)
	self.NewMagIn = false
	self.ixBeltRounds = {}
	self:SetIxSpentCasing(false)

	if (self.SetAmmo) then
		self:SetAmmo(0)
	end

	if (self.SetIsReloading) then
		self:SetIsReloading(false)
	end

	-- Do not leave cannons paused mid-reload (looks like an empty casing seated).
	-- gred Initialize calls PlayAnim() under manual reload; clear its staged timers too.
	if (self.EmplacementType == "Cannon") then
		self.AnimPlaying = false

		local str = tostring(self)
		timer.Remove(str .. "_stage_1")
		timer.Remove(str .. "_stage_2")
		timer.Remove(str .. "_stage_3")
		timer.Remove(str .. "_stage_4")

		if (self.sounds) then
			if (self.sounds.reload_finish) then
				self.sounds.reload_finish:Stop()
			end

			if (self.sounds.reload_start) then
				self.sounds.reload_start:Stop()
			end

			if (self.sounds.reload_shell) then
				self.sounds.reload_shell:Stop()
			end
		end

		local idle = self.LookupSequence and self:LookupSequence("idle") or -1

		if (idle and idle >= 0) then
			self:ResetSequence(idle)
			self:SetPlaybackRate(1)
			self:SetCycle(0)
		end
	end

	if (self.IxApplyEmptyVisuals) then
		self:IxApplyEmptyVisuals()
	end

	-- Open feed / breech so the gun accepts a mag or shell without an extra R tap.
	if (SERVER and self.EnsureReadyToLoad) then
		self:EnsureReadyToLoad()
	end
end

--- Put an empty gun into gred's "waiting for reload" state (same as after R with no mag/shell).
function ENT:EnsureReadyToLoad()
	if (CLIENT) then
		return
	end

	-- Loaded or spent-casing wait: leave alone.
	if (self.EmplacementType == "Cannon") then
		if ((self.GetAmmo and self:GetAmmo() or 0) > 0) then
			return
		end

		if (self.GetIxSpentCasing and self:GetIxSpentCasing()) then
			return
		end

		-- Open breech and pause for a shell (quiet path if sounds not ready yet).
		if (self.PlayAnim and self.sounds and self.sounds.reload_start) then
			self:PlayAnim(true)
		elseif (self.SetIsReloading) then
			self:SetIsReloading(true)
			self.AnimPlaying = true

			local reload = self.LookupSequence and self:LookupSequence("reload") or -1

			if (reload and reload >= 0) then
				self:ResetSequence(reload)
				self:SetCycle(0.6)
				self:SetPlaybackRate(0)
			end
		end

		return
	end

	-- MG: ManualReload only inserts while IsReloading.
	if (self.GetIxMagIn and self:GetIxMagIn()) then
		return
	end

	if (istable(self.ixBeltRounds) and #self.ixBeltRounds > 0) then
		return
	end

	if ((self.GetAmmo and self:GetAmmo() or 0) > 0) then
		return
	end

	self:SetIsReloading(true)

	if (self.IxApplyEmptyVisuals) then
		self:IxApplyEmptyVisuals()
	end

	local reload = self.LookupSequence and self:LookupSequence("reload") or -1

	if (reload and reload >= 0) then
		self:ResetSequence(reload)
		-- Freeze near the open-tray pose (matches post-R wait without playing the full eject).
		self:SetCycle(self.CycleRate or 0.85)
		self:SetPlaybackRate(0)
	end
end

--- True when a magazine/belt or live/spent cannon shell is present (blocks deconstruct).
function ENT:IxIsLoaded()
	if (self.EmplacementType == "Cannon") then
		if (self.GetIxSpentCasing and self:GetIxSpentCasing()) then
			return true
		end

		return (self.GetAmmo and self:GetAmmo() or 0) > 0
	end

	-- MG: seated mag only. Orphan GetAmmo without MagIn is treated as unloaded for decon.
	if (self:GetIxMagIn()) then
		return true
	end

	if (SERVER and istable(self.ixBeltRounds) and #self.ixBeltRounds > 0) then
		return true
	end

	return false
end
