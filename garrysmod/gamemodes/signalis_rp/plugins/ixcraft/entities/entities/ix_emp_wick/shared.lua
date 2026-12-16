ENT.Type = "anim"
ENT.Base = "ix_emp_base"
ENT.PrintName = "Docht-33 'Wick' Emplacement"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.AdminSpawnable = true
ENT.Category = "Signalis Emplacements"
ENT.ixDefKey = "wick"

ENT.MuzzleEffect = "muzzleflash_garand_3p"
ENT.ExtractAngle = Angle(0, 90, 0)
ENT.AmmunitionType = "wac_base_7mm"
ENT.ShotInterval = 0.12
ENT.TracerColor = "Red"
ENT.Recoil = 0.4
ENT.RecoilRate = 0.1
ENT.OnlyShootSound = true
ENT.ShootSound = "^gred_emp/vickers/shoot.wav"
ENT.ReloadSound = "gred_emp/vickers/vickers_reload.wav"
ENT.ReloadEndSound = "gred_emp/vickers/vickers_reloadend.wav"
ENT.EmplacementType = "MG"
ENT.HullModel = "models/gredwitch/vickers/vickers_tripod.mdl"
ENT.TurretModel = "models/gredwitch/vickers/vickers_gun.mdl"
ENT.Ammo = 385
ENT.ReloadTime = 1.77
ENT.TurretPos = Vector(0, 0, 0)
ENT.SightPos = Vector(-15, 0.4, 13.9)
ENT.MaxViewModes = 1

function ENT:Reload(ply)
	local hadMag = self:GetIxMagIn()

	self:ResetSequence(self:LookupSequence("reload"))

	if (self.sounds and self.sounds.reload) then
		self.sounds.reload:Stop()
		self.sounds.reload:Play()
	end

	self:SetIsReloading(true)

	timer.Simple(1, function()
		if (!IsValid(self)) then
			return
		end

		for i = 2, 4 do
			self:SetBodygroup(i, 1)
		end

		if (hadMag) then
			self:IxEjectMagazineItem()
		end

		self:SetIxMagIn(false)
		self:SetBodygroup(3, 1)
	end)

	timer.Simple(1.5, function()
		if (!IsValid(self)) then
			return
		end

		if (self.sounds and self.sounds.reload) then
			self.sounds.reload:Stop()
		end
	end)

	timer.Simple(2, function()
		if (!IsValid(self)) then
			return
		end

		self:SetPlaybackRate(0)
	end)
end

if (SERVER) then
	function ENT:IxApplyEmptyVisuals()
		self:SetBodygroup(2, 1)
		self:SetBodygroup(3, 1)
		self:SetBodygroup(4, 1)
	end

	function ENT:OnTick()
		if (self.MagIn) then
			self:SetBodygroup(2, 0)

			if (!self.NewMagIn or !self.MagIn) then
				local ammo = self:GetAmmo()

				if (ammo <= 7) then
					self:SetBodygroup(3, 1)

					if (ammo < 1) then
						self:SetBodygroup(4, 1)
					else
						self:SetBodygroup(4, 0)
					end
				else
					self:SetBodygroup(3, 0)
				end
			else
				self:SetBodygroup(2, 0)
			end
		else
			self:SetBodygroup(2, 1)
			self:SetBodygroup(3, 1)
			self:SetBodygroup(4, 1)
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
