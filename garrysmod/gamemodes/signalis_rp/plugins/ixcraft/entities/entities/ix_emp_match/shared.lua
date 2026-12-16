ENT.Type = "anim"
ENT.Base = "ix_emp_base"
ENT.PrintName = "Maschinengewehr-355 'Match' Emplacement"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.AdminSpawnable = true
ENT.Category = "Signalis Emplacements"
ENT.ixDefKey = "match"

ENT.MuzzleEffect = "muzzleflash_mg42_3p"
ENT.AmmunitionType = "wac_base_7mm"
ENT.ShotInterval = 0.057
ENT.TracerColor = "Green"
ENT.RecoilRate = 0.15
ENT.ShootSound = "gred_emp/mg15/shoot.wav"
ENT.StopShootSound = "gred_emp/mg15/stop.wav"
ENT.ReloadSound = "gred_emp/mg15/mg15_reload.wav"
ENT.ReloadEndSound = "gred_emp/mg15/mg15_reloadend.wav"
ENT.EmplacementType = "MG"
ENT.HullModel = "models/gredwitch/mg81z/mg81z_tripod.mdl"
ENT.TurretModel = "models/gredwitch/mg15/mg15_gun.mdl"
ENT.Ammo = 75
ENT.ReloadTime = 1.6
ENT.TurretPos = Vector(0, 0, 0)
ENT.ExtractAngle = Angle(0, 0, 0)
ENT.SightPos = Vector(-25, 0.17, 3.8)
ENT.MaxViewModes = 1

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

		if (hadMag) then
			self:IxEjectMagazineItem()
		end

		self:SetIxMagIn(false)
		self:SetBodygroup(2, 1)
	end)

	timer.Simple(1, function()
		if (!IsValid(self)) then
			return
		end

		if (self.sounds and self.sounds.reload) then
			self.sounds.reload:Stop()
		end
	end)

	timer.Simple(1.5, function()
		if (!IsValid(self)) then
			return
		end

		self:SetPlaybackRate(0)
	end)
end

if (SERVER) then
	function ENT:IxApplyEmptyVisuals()
		self:SetBodygroup(2, 1)
	end

	function ENT:OnTick()
		-- Only show the saddle drum when a magazine is actually seated.
		if (self.MagIn) then
			self:SetBodygroup(2, 0)
		else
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
