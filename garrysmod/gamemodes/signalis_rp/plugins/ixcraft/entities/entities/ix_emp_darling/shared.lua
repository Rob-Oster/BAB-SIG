ENT.Type = "anim"
ENT.Base = "ix_emp_base"
ENT.PrintName = "Qinaide-108 'Darling' Emplacement"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.AdminSpawnable = true
ENT.Category = "Signalis Emplacements"
ENT.ixDefKey = "darling"

ENT.MuzzleEffect = "muzzleflash_bar_3p"
ENT.AmmunitionType = "wac_base_12mm"
ENT.ShotInterval = 0.1
ENT.TracerColor = "Green"
ENT.ShootSound = "gred_emp/dshk/shoot.wav"
ENT.StopShootSound = "gred_emp/dshk/stop.wav"
ENT.Recoil = 1.5
ENT.RecoilRate = 0.3
ENT.EmplacementType = "MG"
ENT.HullModel = "models/gredwitch/dhsk/dhsk_tripod.mdl"
ENT.TurretModel = "models/gredwitch/dhsk/dhsk_gun.mdl"
ENT.YawModel = "models/gredwitch/dhsk/dhsk_yaw.mdl"
ENT.ReloadSound = "gred_emp/dshk/dhsk_reload.wav"
ENT.ReloadEndSound = "gred_emp/dshk/dhsk_reloadend.wav"
ENT.Ammo = 50
ENT.ReloadTime = 1.03
ENT.YawPos = Vector(0, 0, 42.5)
ENT.TurretPos = Vector(-4, 0, 5.5)
ENT.SightPos = Vector(-33, 0, 10.4)
ENT.MaxViewModes = 1

function ENT:Reload(ply)
	local hadMag = self:GetIxMagIn()

	self:ResetSequence(self:LookupSequence("reload"))

	if (self.sounds and self.sounds.reload) then
		self.sounds.reload:Stop()
		self.sounds.reload:Play()
	end

	self:SetIsReloading(true)

	timer.Simple(0.7, function()
		if (!IsValid(self)) then
			return
		end

		if (hadMag) then
			self:IxEjectMagazineItem()
		end

		self:SetIxMagIn(false)
		self:SetBodygroup(2, 1)
		self:SetBodygroup(3, 1)
	end)

	timer.Simple(1.2, function()
		if (!IsValid(self)) then
			return
		end

		if (self.sounds and self.sounds.reload) then
			self.sounds.reload:Stop()
		end

		self:SetPlaybackRate(0)
	end)
end

if (SERVER) then
	function ENT:IxApplyEmptyVisuals()
		self:SetBodygroup(2, 1)
		self:SetBodygroup(3, 1)
	end

	function ENT:OnTick()
		if (self.MagIn) then
			self:SetBodygroup(2, 0)

			if ((self:GetAmmo() < 1 and !self.NewMagIn) or !self.MagIn) then
				self:SetBodygroup(3, 1)
			else
				self:SetBodygroup(3, 0)
			end
		else
			self:SetBodygroup(2, 1)
			self:SetBodygroup(3, 1)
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
