ENT.Type = "anim"
ENT.Base = "ix_emp_base"
ENT.PrintName = "Zwei-Funfzig 'Braun' Emplacement"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.AdminSpawnable = true
ENT.Category = "Signalis Emplacements"
ENT.ixDefKey = "braun"

ENT.MuzzleEffect = "muzzleflash_bar_3p"
ENT.AmmunitionType = "wac_base_12mm"
ENT.ShotInterval = 0.12
ENT.TracerColor = "Red"
ENT.Recoil = 1
ENT.RecoilRate = 0.3
ENT.ShootSound = "gred_emp/m2/shoot.wav"
ENT.StopShootSound = "gred_emp/m2/stop.wav"
ENT.ReloadSound = "gred_emp/m2/m2_reload.wav"
ENT.ReloadEndSound = "gred_emp/m2/m2_reloadend.wav"
ENT.EmplacementType = "MG"
ENT.HullModel = "models/gredwitch/m2browning/m2_tripod.mdl"
ENT.TurretModel = "models/gredwitch/m2browning/m2_gun.mdl"
ENT.Ammo = 105
ENT.ReloadTime = 1.5
ENT.CycleRate = 0.6
ENT.TurretPos = Vector(0, 0, 0)
ENT.SightPos = Vector(-40, 0.63, 5.5)
ENT.MaxViewModes = 1
ENT.HasIK = true
ENT.IKLeftHandPos = Vector(-28, 3, 1.5)
ENT.IKRightHandPos = Vector(-28, -2, 1.5)

function ENT:Reload(ply)
	local hadMag = self:GetIxMagIn()

	self:ResetSequence(self:LookupSequence("reload"))

	if (self.sounds and self.sounds.reload) then
		self.sounds.reload:Stop()
		self.sounds.reload:Play()
	end

	self:SetIsReloading(true)

	timer.Simple(0.6, function()
		if (!IsValid(self)) then
			return
		end

		self:SetBodygroup(1, 1)
		self:SetBodygroup(2, 1)

		if (hadMag) then
			self:IxEjectMagazineItem()
		end

		self:SetIxMagIn(false)
	end)

	timer.Simple(1.4, function()
		if (!IsValid(self)) then
			return
		end

		if (self.sounds and self.sounds.reload) then
			self.sounds.reload:Stop()
		end
	end)

	timer.Simple(1.7, function()
		if (!IsValid(self)) then
			return
		end

		self:SetPlaybackRate(0)
	end)
end

if (SERVER) then
	function ENT:IxApplyEmptyVisuals()
		self:SetBodygroup(1, 1)
		self:SetBodygroup(2, 1)
	end

	function ENT:OnTick()
		if (self.MagIn) then
			self:SetBodygroup(1, 0)

			if ((self:GetAmmo() < 1 and !self.NewMagIn) or !self.MagIn) then
				self:SetBodygroup(2, 1)
			else
				self:SetBodygroup(2, 0)
			end
		else
			self:SetBodygroup(1, 1)
			self:SetBodygroup(2, 1)
		end
	end
end

function ENT:ViewCalc(ply, pos, angles, fov)
	if (self:GetViewMode() == 1) then
		local view = {}
		view.origin = self:LocalToWorld(self.SightPos)
		view.angles = ply:EyeAngles()
		view.angles.p = view.angles.p - (self:GetRecoil()) * 0.2
		view.angles.r = self:GetAngles().r
		view.fov = 40
		view.drawviewer = false

		return view
	end
end
