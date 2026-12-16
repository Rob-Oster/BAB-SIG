--- Helix loads plugin effects as single files (folder init.lua is skipped when clientOnly).

function EFFECT:Init(data)
	local ent = data:GetEntity()

	if (!IsValid(ent)) then
		return
	end

	local shellEjectCvar = GetConVar("gred_cl_shelleject")
	local altMuzzleCvar = GetConVar("gred_cl_altmuzzleeffect")
	local wantShellEject = shellEjectCvar and shellEjectCvar:GetInt() == 1
	local wantAltMuzzle = altMuzzleCvar and altMuzzleCvar:GetInt() == 1
	local canExtractShell = ent.EmplacementType == "MG" and wantShellEject and istable(ent.TurretEjects) and table.Count(ent.TurretEjects) > 0

	local function PlayMuzzle(attPos, attAng)
		-- Cannons ask for Gredwitch Base particles; fall back to engine muzzle if missing.
		local useParticle = wantAltMuzzle or (ent.EmplacementType != "MG" and ent.EmplacementType != "Mortar")

		if (useParticle and isstring(ent.MuzzleEffect) and ent.MuzzleEffect != "") then
			ParticleEffect(ent.MuzzleEffect, attPos, attAng, nil)
		end

		local effectdata = EffectData()
		effectdata:SetOrigin(attPos)
		effectdata:SetAngles(attAng)
		effectdata:SetEntity(ent)
		effectdata:SetScale(1)
		util.Effect("MuzzleEffect", effectdata)
	end

	if (ent.Sequential) then
		local v = ent:GetMuzzle()
		local attPos = ent.CustomShootPos and ent:LocalToWorld(ent.CustomShootPos[v]) or ent:LocalToWorld(ent.TurretMuzzles[v].Pos)
		local attAng = ent.CustomShootAng and ent:LocalToWorldAngles(ent.CustomShootAng[v]) or ent:LocalToWorldAngles(ent.TurretMuzzles[v].Ang)

		PlayMuzzle(attPos, attAng)

		if (canExtractShell) then
			ent:CheckExtractor()

			local effectdata = EffectData()
			local curExtractor = ent:GetCurrentExtractor()
			local eject = ent.TurretEjects[ent:GetCurrentExtractor(curExtractor)]

			effectdata:SetOrigin(ent:LocalToWorld(eject.Pos))
			effectdata:SetAngles(ent:LocalToWorldAngles(eject.Ang + ent.ExtractAngle))

			if (ent.AmmunitionType == "wac_base_7mm") then
				util.Effect("ShellEject", effectdata)
			else
				util.Effect("RifleShellEject", effectdata)
			end

			ent:SetCurrentExtractor(curExtractor + 1)
		end
	else
		for k, v in pairs(ent.TurretMuzzles or {}) do
			local attPos = ent.CustomShootPos and ent:LocalToWorld(ent.CustomShootPos[k]) or ent:LocalToWorld(v.Pos)
			local attAng = ent.CustomShootAng and ent:LocalToWorldAngles(ent.CustomShootAng[k]) or ent:LocalToWorldAngles(v.Ang)

			PlayMuzzle(attPos, attAng)
		end

		if (canExtractShell) then
			if (ent.EFFECT_CUR_MUZZLE and ent.EFFECT_CUR_MUZZLE >= #ent.TurretEjects or !ent.EFFECT_CUR_MUZZLE) then
				for _, b in pairs(ent.TurretEjects) do
					local effectdata = EffectData()

					effectdata:SetOrigin(ent:LocalToWorld(b.Pos))
					effectdata:SetAngles(ent:LocalToWorldAngles(b.Ang + ent.ExtractAngle))

					if (ent.AmmunitionType == "wac_base_7mm") then
						util.Effect("ShellEject", effectdata)
					else
						util.Effect("RifleShellEject", effectdata)
					end
				end

				ent.EFFECT_CUR_MUZZLE = 1
			else
				ent.EFFECT_CUR_MUZZLE = ent.EFFECT_CUR_MUZZLE and ent.EFFECT_CUR_MUZZLE + 1 or 2
			end
		end
	end
end

function EFFECT:Think()
	return false
end

function EFFECT:Render()
end
