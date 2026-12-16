--- Minimal Gredwitch Emplacement runtime for Signalis.
--- Haven's contentpack supplies models/sounds only; these SENTs still need
--- gred_emp_base / gred_prop_emp Lua (vendored under entities/) plus the cvars,
--- net messages, and bullet/shell helpers that used to come from the Workshop pack.

gred = gred or {}
gred.CVars = gred.CVars or {}
gred.Lang = gred.Lang or {}
gred.Lang.fr = gred.Lang.fr or {}
gred.Lang.en = gred.Lang.en or {}
gred.EmplacementBinoculars = gred.EmplacementBinoculars or {}
gred.EmplacementBinoculars.FireMissionID = gred.EmplacementBinoculars.FireMissionID or 124
gred.AddonList = gred.AddonList or {}
gred.AllNPCs = gred.AllNPCs or {}
gred.Particles = gred.Particles or {}

local GRED_SVAR = {FCVAR_REPLICATED, FCVAR_ARCHIVE, FCVAR_NOTIFY}

local function EnsureCVar(key, name, default, flags)
	if (gred.CVars[key] != nil) then
		return
	end

	gred.CVars[key] = CreateConVar(name, tostring(default), flags or GRED_SVAR)
end

EnsureCVar("gred_sv_carriage_collision", "gred_sv_carriage_collision", "1")
EnsureCVar("gred_sv_shell_remove_time", "gred_sv_shell_remove_time", "10")
EnsureCVar("gred_sv_limitedammo", "gred_sv_limitedammo", "1")
EnsureCVar("gred_sv_cantakemgbase", "gred_sv_cantakemgbase", "0") -- keep mounts planted on RP
EnsureCVar("gred_sv_enable_seats", "gred_sv_enable_seats", "1")
EnsureCVar("gred_sv_enable_explosions", "gred_sv_enable_explosions", "1")
EnsureCVar("gred_sv_manual_reload", "gred_sv_manual_reload", "0")
EnsureCVar("gred_sv_manual_reload_mgs", "gred_sv_manual_reload_mgs", "0")
EnsureCVar("gred_sv_shell_arrival_time", "gred_sv_shell_arrival_time", "3")
EnsureCVar("gred_sv_canusemultipleemplacements", "gred_sv_canusemultipleemplacements", "1")
EnsureCVar("gred_sv_enable_recoil", "gred_sv_enable_recoil", "1")
EnsureCVar("gred_sv_progressiveturn", "gred_sv_progressiveturn", "1")
EnsureCVar("gred_sv_progressiveturn_mg", "gred_sv_progressiveturn_mg", "1")
EnsureCVar("gred_sv_progressiveturn_cannon", "gred_sv_progressiveturn_cannon", "1")
EnsureCVar("gred_sv_enable_cannon_artillery", "gred_sv_enable_cannon_artillery", "0")
EnsureCVar("gred_sv_emplacement_artillery_time", "gred_sv_emplacement_artillery_time", "60")
EnsureCVar("gred_sv_firemissiontype", "gred_sv_firemissiontype", "0")
-- From Gredwitch Base; emplacement shared.lua reads these.
EnsureCVar("gred_sv_tracers", "gred_sv_tracers", "5")
EnsureCVar("gred_sv_override_hab", "gred_sv_override_hab", "0")

if (CLIENT) then
	if (gred.CVars.gred_cl_shelleject == nil) then
		gred.CVars.gred_cl_shelleject = CreateClientConVar("gred_cl_shelleject", "1", true, false)
	end

	if (gred.CVars.gred_cl_emp_mouse_sensitivity == nil) then
		gred.CVars.gred_cl_emp_mouse_sensitivity = CreateClientConVar("gred_cl_emp_mouse_sensitivity", "0.6", true, false)
	end

	if (gred.CVars.gred_cl_emp_mouse_invert_x == nil) then
		gred.CVars.gred_cl_emp_mouse_invert_x = CreateClientConVar("gred_cl_emp_mouse_invert_x", "0", true, false)
	end

	if (gred.CVars.gred_cl_emp_mouse_invert_y == nil) then
		gred.CVars.gred_cl_emp_mouse_invert_y = CreateClientConVar("gred_cl_emp_mouse_invert_y", "0", true, false)
	end

	if (gred.CVars.gred_cl_lang == nil) then
		gred.CVars.gred_cl_lang = CreateConVar("gred_cl_lang", system.GetCountry() == "FR" and "fr" or "en", FCVAR_USERINFO, "'fr' or 'en'")
	end

	-- Prefer engine muzzle flash so we do not depend on Gredwitch Base PCF particles.
	if (gred.CVars.gred_cl_altmuzzleeffect == nil) then
		gred.CVars.gred_cl_altmuzzleeffect = CreateClientConVar("gred_cl_altmuzzleeffect", "0", true, false)
	end
end

if (SERVER) then
	util.AddNetworkString("gred_net_emp_reloadsounds")
	util.AddNetworkString("gred_net_emp_viewmode")
	util.AddNetworkString("gred_net_emp_onshoot")
	util.AddNetworkString("gred_net_emp_firemission")
	util.AddNetworkString("gred_net_sendeyetrace")
	util.AddNetworkString("gred_net_removeeyetrace")
	util.AddNetworkString("gred_net_mortar_cantshoot_00")
	util.AddNetworkString("gred_net_mortar_cantshoot_01")
	util.AddNetworkString("gred_net_mortar_cantshoot_02")

	net.Receive("gred_net_sendeyetrace", function(_, ply)
		local self = ply.Gred_Emp_Ent

		if (!IsValid(self)) then
			return
		end

		self.CustomEyeTrace = true
		self.CustomEyeTraceHitPos = net.ReadVector()
	end)

	net.Receive("gred_net_removeeyetrace", function(_, ply)
		local self = ply.Gred_Emp_Ent

		if (!IsValid(self)) then
			return
		end

		self.CustomEyeTrace = nil
		self.CustomEyeTraceHitPos = nil
	end)

	net.Receive("gred_net_emp_viewmode", function(_, ply)
		local self = ply.Gred_Emp_Ent
		local int = net.ReadUInt(7)

		if (!IsValid(self)) then
			return
		end

		local oldint = self:GetViewMode()
		self:SetViewMode(int)

		if (int > self.OldMaxViewModes and gred.CVars.gred_sv_firemissiontype:GetInt() == 0) then
			ply:SetEyeAngles(Angle(90))
		elseif (oldint > self.OldMaxViewModes and int == 0) then
			ply:SetEyeAngles(self:GetAngles())
		end
	end)
else
	net.Receive("gred_net_emp_reloadsounds", function()
		local ent = net.ReadEntity()
		local interval = net.ReadFloat()

		if (IsValid(ent)) then
			ent.ShotInterval = interval
		end
	end)

	net.Receive("gred_net_emp_onshoot", function()
		local self = net.ReadEntity()

		if (!IsValid(self) or !self.OnShoot) then
			return
		end

		self:OnShoot()
	end)

	net.Receive("gred_net_emp_firemission", function()
		local ent = net.ReadEntity()
		local tab = {
			net.ReadEntity(),
			net.ReadVector(),
			net.ReadUInt(8),
			net.ReadFloat(),
			net.ReadUInt(2),
		}

		if (!IsValid(ent)) then
			return
		end

		gred.EmplacementBinoculars = gred.EmplacementBinoculars or {}
		gred.EmplacementBinoculars.FireMissionID = tab[3]

		ent.FireMissions = ent.FireMissions or {}
		local id = table.insert(ent.FireMissions, tab)
		ent.MaxViewModes = #ent.FireMissions + (ent.OldMaxViewModes or 0)

		timer.Simple(gred.CVars.gred_sv_emplacement_artillery_time:GetFloat(), function()
			if (!IsValid(ent)) then
				return
			end

			ent.FireMissions[id] = nil
			ent.MaxViewModes = #ent.FireMissions + (ent.OldMaxViewModes or 0)
		end)
	end)

	net.Receive("gred_net_mortar_cantshoot_00", function()
		local ply = LocalPlayer()

		if (IsValid(ply.Gred_Emp_Ent)) then
			ply:PrintMessage(HUD_PRINTCENTER, "Nothing must block the mortar's muzzle!")
		end
	end)

	net.Receive("gred_net_mortar_cantshoot_01", function()
		local ply = LocalPlayer()

		if (IsValid(ply.Gred_Emp_Ent)) then
			ply:PrintMessage(HUD_PRINTCENTER, "Maximum traverse reached!")
		end
	end)

	net.Receive("gred_net_mortar_cantshoot_02", function()
		local ply = LocalPlayer()

		if (IsValid(ply.Gred_Emp_Ent)) then
			ply:PrintMessage(HUD_PRINTCENTER, "There is a roof blocking the way!")
		end
	end)
end

-- Fallback ballistics when Gredwitch Base is not mounted.
-- Real Workshop base overrides these if present.
local CAL_DAMAGE = {
	["wac_base_7mm"] = 40,
	["wac_base_12mm"] = 75,
	["wac_base_20mm"] = 120,
	["wac_base_30mm"] = 160,
	["wac_base_40mm"] = 200,
}

if (!gred.CreateBullet) then
	function gred.CreateBullet(ply, pos, ang, cal, filter, _fusetime, _isPhalanx, tracer)
		if (CLIENT) then
			return
		end

		local bullet = {
			Num = 1,
			Src = pos,
			Dir = ang:Forward(),
			Spread = vector_origin,
			Tracer = tracer and 1 or 0,
			TracerName = "Tracer",
			Force = 8,
			Damage = CAL_DAMAGE[cal] or 40,
			Attacker = IsValid(ply) and ply or game.GetWorld(),
		}

		if (istable(filter)) then
			for _, ent in pairs(filter) do
				if (IsValid(ent)) then
					bullet.IgnoreEntity = ent
					break
				end
			end
		end

		local shooter = bullet.IgnoreEntity

		if (!IsValid(shooter) and IsValid(ply)) then
			shooter = ply
		end

		if (IsValid(shooter)) then
			shooter:FireBullets(bullet)
		end
	end
end

if (!gred.CreateShell) then
	function gred.CreateShell(pos, ang, owner, filter, caliber, shellType, muzzleVelocity, mass, _tracerColor, customDamage)
		local shell = {}

		function shell:Launch()
			if (CLIENT or self._launched) then
				return self
			end

			self._launched = true

			local ent = ents.Create("prop_physics")

			if (!IsValid(ent)) then
				return self
			end

			caliber = tonumber(caliber) or 50
			muzzleVelocity = tonumber(muzzleVelocity) or 500
			mass = tonumber(mass) or 2

			ent:SetModel("models/gredwitch/bombs/75mm_shell.mdl")
			ent:SetPos(pos)
			ent:SetAngles(ang)
			ent:Spawn()
			ent:Activate()
			ent:SetModelScale(caliber / 75, 0)
			ent:SetOwner(IsValid(owner) and owner or NULL)
			ent:SetCollisionGroup(COLLISION_GROUP_PROJECTILE)

			if (istable(filter)) then
				for _, v in pairs(filter) do
					if (IsValid(v)) then
						constraint.NoCollide(ent, v, 0, 0)
					end
				end
			end

			local phys = ent:GetPhysicsObject()

			if (IsValid(phys)) then
				phys:SetMass(math.max(1, mass))
				phys:EnableGravity(true)
				phys:SetVelocityInstantaneous(ang:Forward() * muzzleVelocity * 10)
			end

			local dmg = tonumber(customDamage) or math.max(80, caliber * 3)
			local radius = math.max(96, caliber * 5)

			ent:AddCallback("PhysicsCollide", function(proj, data)
				if (!IsValid(proj) or proj.ixShellDetonated) then
					return
				end

				proj.ixShellDetonated = true

				local hitPos = (data and data.HitPos) or proj:GetPos()
				local boom = EffectData()
				boom:SetOrigin(hitPos)
				util.Effect("Explosion", boom, true, true)

				if (shellType != "Smoke") then
					util.BlastDamage(proj, IsValid(owner) and owner or proj, hitPos, radius, dmg)
				end

				timer.Simple(0, function()
					if (IsValid(proj)) then
						proj:Remove()
					end
				end)
			end)

			timer.Simple(12, function()
				if (IsValid(ent)) then
					ent:Remove()
				end
			end)

			return self
		end

		-- Mortar / delayed paths call Arm before Launch; no-op is fine for our guns.
		function shell:Arm()
			return self
		end

		function shell:SetNoDraw()
			return self
		end

		function shell:SetMoveType()
			return self
		end

		function shell:SetOwner(ply)
			self._owner = ply
			return self
		end

		return shell
	end
end
