ix.util.Include("sv_supply_restock.lua")

-- data saving
function Schema:SaveRationDispensers()
	local data = {}

	for _, v in ipairs(ents.FindByClass("ix_rationdispenser")) do
		data[#data + 1] = {v:GetPos(), v:GetAngles(), v:GetEnabled()}
	end

	ix.data.Set("rationDispensers", data)
end

function Schema:SaveVendingMachines()
	local data = {}

	for _, v in ipairs(ents.FindByClass("ix_vendingmachine")) do
		data[#data + 1] = {v:GetPos(), v:GetAngles(), v:GetAllStock()}
	end

	ix.data.Set("vendingMachines", data)
end

function Schema:SaveForceFields()
	local data = {}

	for _, v in ipairs(ents.FindByClass("ix_forcefield")) do
		data[#data + 1] = {v:GetPos(), v:GetAngles(), v:GetMode()}
	end

	ix.data.Set("forceFields", data)
end

-- data loading
function Schema:LoadRationDispensers()
	for _, v in ipairs(ix.data.Get("rationDispensers") or {}) do
		local dispenser = ents.Create("ix_rationdispenser")

		dispenser:SetPos(v[1])
		dispenser:SetAngles(v[2])
		dispenser:Spawn()
		dispenser:SetEnabled(v[3])
	end
end

function Schema:LoadVendingMachines()
	for _, v in ipairs(ix.data.Get("vendingMachines") or {}) do
		local vendor = ents.Create("ix_vendingmachine")

		vendor:SetPos(v[1])
		vendor:SetAngles(v[2])
		vendor:Spawn()
		vendor:SetStock(v[3])
	end
end

function Schema:LoadForceFields()
	for _, v in ipairs(ix.data.Get("forceFields") or {}) do
		local field = ents.Create("ix_forcefield")

		field:SetPos(v[1])
		field:SetAngles(v[2])
		field:Spawn()
		field:SetMode(v[3])
	end
end

function Schema:SearchPlayer(client, target)
	if (!target:GetCharacter() or !target:GetCharacter():GetInventory()) then
		return false
	end

	local name = hook.Run("GetDisplayedName", target) or target:Name()
	local inventory = target:GetCharacter():GetInventory()

	ix.storage.Open(client, inventory, {
		entity = target,
		name = name
	})

	return true
end

function Schema:ScalePlayerDamage(ply, hitgroup, dmginfo)
	if IsValid(ply) and ply:Team() != TEAM_SPECTATOR then
		local dmg_mul = 1

		if hitgroup == HITGROUP_HEAD then
			dmg_mul = dmg_mul * 1.5
			-- Headshot sound effects
			local bone = ply:LookupBone("ValveBiped.Bip01_Head1")
			if bone and SIGNALIS_HEADSHOT_SOUNDS then
				local headpos = ply:GetBonePosition(bone)
				if isvector(headpos) then
					local snd = table.Random(SIGNALIS_HEADSHOT_SOUNDS)
					if snd then
						EmitSound(snd, headpos, 0, CHAN_BODY, 1, 75)
						ply:SendPlaySound(snd)
					end
				end
			end
		end

		-- SF2e overhaul: CLASS.bullet_damage_taken removed from combat math.

		dmginfo:ScaleDamage(dmg_mul)
	end
end

--- Signalis death yell (and replika flatline). Used when entering the SF2e Dead phase.
--- Returns false so Helix will not also play a default death sound.
function Schema:PlayPlayerDeathSound(ply)
	if (!IsValid(ply)) then
		return false
	end

	local character = ply:GetCharacter()

	if (!character) then
		return false
	end

	local class = ix.class.GetClass(character.vars.class)

	if (!class or !class.death_sounds) then
		return false
	end

	local sndTable

	if (istable(class.death_sounds)) then
		sndTable = table.Random(class.death_sounds)
	elseif (isfunction(class.death_sounds)) then
		sndTable = class.death_sounds(ply)
	end

	if (!sndTable or !sndTable.snd) then
		return false
	end

	local pitch = sndTable.pitch or 100
	pitch = math.random(pitch - 5, pitch + 5)

	-- Yells/cries: audible out to ~1000 units with 3D falloff (quieter with distance).
	local range = 1000
	local rangeSqr = range * range
	local level = 90
	local volume = math.Clamp(tonumber(sndTable.volume) or 1, 0, 1)
	local origin = ply:WorldSpaceCenter()
	local filter = RecipientFilter()

	for _, listener in ipairs(player.GetAll()) do
		if (IsValid(listener) and listener:GetPos():DistToSqr(origin) <= rangeSqr) then
			filter:AddPlayer(listener)
		end
	end

	filter:AddPlayer(ply)

	-- Global EmitSound: arg 9 is dsp (number), arg 10 is the recipient filter.
	EmitSound(sndTable.snd, origin, ply:EntIndex(), CHAN_VOICE, volume, level, 0, pitch, 0, filter)

	if (ply.IsReplika and ply:IsReplika()) then
		ply:SendPlaySound("eternalis/player/death/flatline.wav")
	end

	ply.ixSf2eDeathScreamPlayed = true

	return false
end

--- Helix PlayerDeath calls this. SF2e plays the scream on Dead-phase entry instead,
--- so Helix respawn/Kill must stay silent.
function Schema:GetPlayerDeathSound(ply)
	if (IsValid(ply) and (ply.ixSf2eDeathScreamPlayed or ply.ixSf2eSkipDeathSound)) then
		ply.ixSf2eDeathScreamPlayed = nil
		ply.ixSf2eSkipDeathSound = nil

		return false
	end

	-- Do not scream on Helix death; EnterDeathChoice already handled it (or will).
	return false
end
