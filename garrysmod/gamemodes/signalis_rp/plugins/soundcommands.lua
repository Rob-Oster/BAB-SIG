local PLUGIN = PLUGIN
PLUGIN.name = "Sound Commands"
PLUGIN.author = ""
PLUGIN.description = ""

-----------------------------------------------------------------------------------------------------------------------------------------
if SERVER then
	util.AddNetworkString("ixPlayMusic")
	util.AddNetworkString("ixFadeMusic")
	-- util.AddNetworkString("ixEmitSound")
end

if CLIENT then
	local theMusic = nil

	function ixPlayMusic(snd)
		if theMusic then
			theMusic:Stop()
		end

		theMusic = CreateSound(LocalPlayer(), snd)
		theMusic:Play()
	end

	-- function ixEmitSound(snd)
	--     if (theMusic) then
	--         theMusic:Stop()
	--     end
	--     theMusic = CreateSound(LocalPlayer(), snd)
	--     theMusic:Play()
	-- end
	function ixFadeMusic()
		if theMusic then
			theMusic:FadeOut(3)
		end
	end

	net.Receive("ixPlayMusic", function(len)
		ixPlayMusic(net.ReadString())
	end)

	net.Receive("ixFadeMusic", function(len)
		ixFadeMusic(net.ReadString())
	end)
	-- net.Receive("ixEmitSound", function(len)
	--     ixEmitSound(net.ReadString())
	-- end)
end

ix.command.Add("MusicPlay", {
	alias = { "PlayMusic" },
	description = "Plays music on a music dedicated channel for everyone. Supports both local files and URLs.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.bool, ix.type.optional),
	},
	argumentNames = { "music", "volume", "rate", "loop" },
	OnRun = function(self, client, music, volume, rate, loop)
		if SERVER then
			net.Start("ixMusic")
			net.WriteInt(1, 8)
			net.WriteString(music)
			net.WriteFloat(volume or 100)
			net.WriteFloat(rate or 100)
			net.WriteBool(true)
			net.WriteBool(loop)
			net.Broadcast()
		end
	end,
})

ix.command.Add("MusicPlayTarget", {
	alias = { "PlayMusicTarg" },
	description = "Plays music on a music dedicated channel for a single target. Supports both local files and URLs.",
	adminOnly = true,
	arguments = {
		ix.type.player,
		ix.type.string,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.bool, ix.type.optional),
	},
	argumentNames = { "target", "music", "volume", "rate", "loop" },
	OnRun = function(self, client, target, music, volume, rate, loop)
		if SERVER then
			net.Start("ixMusic")
			net.WriteInt(1, 8)
			net.WriteString(music)
			net.WriteFloat(volume or 100)
			net.WriteFloat(rate or 100)
			net.WriteBool(true)
			net.WriteBool(loop)
			net.Send(target)
		end
	end,
})

ix.command.Add("MusicPlayArea", {
	alias = { "PlayMusicArea" },
	description = "Plays music on a music dedicated channel in a radius. Supports both local files and URLs.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		ix.type.number,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.bool, ix.type.optional),
	},
	argumentNames = { "music", "radius", "volume", "rate", "loop" },
	OnRun = function(self, client, music, radius, volume, rate, loop)
		local targets = {}
		local pos = client:GetPos()

		for k, v in ipairs(player.GetAll()) do
			if v:GetPos():Distance(pos) < radius then
				targets[#targets + 1] = v
			end
		end

		if #targets > 0 then
			local pls = {}

			for k, v in ipairs(targets) do
				pls[#pls + 1] = v:Nick()
				-- v:StopMusic(false, "zone")
				-- v:StopMusic(false, "music")
				-- timer.Simple(1, function()
				net.Start("ixMusic")
				net.WriteInt(1, 8)
				net.WriteString(music)
				net.WriteFloat(volume or 100)
				net.WriteFloat(rate or 100)
				net.WriteBool(true)
				net.WriteBool(loop)
				net.Send(v)
				-- end)
			end

			client:NotifyLocalized("Started playing music for " .. table.concat(pls, ", ") .. ".")
		end
	end,
})

ix.command.Add("MusicStopArea", {
	alias = { "StopMusicArea" },
	adminOnly = true,
	arguments = ix.type.number,
	OnRun = function(self, client, radius)
		local targets = {}
		local pos = client:GetPos()

		for k, v in ipairs(player.GetAll()) do
			if v:GetPos():Distance(pos) < radius then
				targets[#targets + 1] = v
			end
		end

		if #targets > 0 then
			local pls = {}

			for k, v in ipairs(targets) do
				pls[#pls + 1] = v:Nick()
				v:StopMusic(false, "music")
				v:StopMusic(false, "zone")
			end

			client:NotifyLocalized("Stopped playing music for " .. table.concat(pls, ", ") .. ".")
		end
	end,
})

ix.command.Add("MusicStop", {
	alias = { "StopMusic" },
	-- description = "Plays music on a music dedicated channel. Supports both local files and URLs.",
	adminOnly = true,
	arguments = bit.bor(ix.type.bool, ix.type.optional),
	argumentNames = { "Don't Fade" },
	OnRun = function(self, client, nofade)
		if SERVER then
			for k, v in ipairs(player.GetAll()) do
				v:StopMusic(nofade or false, "music")
				v:StopMusic(nofade or false, "zone")
			end

			client:NotifyLocalized("Stopped playing music for everyone.")
		end
	end,
})

ix.command.Add("PlayLocalFile", {
	alias = { "PlayLocalMusic" },
	description = "Plays a local file for everyone.",
	adminOnly = true,
	arguments = { ix.type.string },
	-- { -- ix.type.string, -- ix.type.string, -- ix.type.number, -- ix.type.number, -- },
	OnRun = function(self, client, music)
		if music ~= "" then
			net.Start("ixPlayMusic")
			net.WriteString(music)
			net.Broadcast()
		else
			net.Start("ixFadeMusic")
			net.Broadcast()
		end
	end,
})

ix.command.Add("StopLocalFile", {
	alias = { "StopLocalMusic" },
	description = "Fades out and stops the current local file playing.",
	adminOnly = true,
	OnRun = function(self, client, music)
		if SERVER then
			net.Start("ixFadeMusic")
			net.Broadcast()
		end
	end,
})

ix.command.Add("SaveURL", {
	alias = { "SaveSong" },
	description = "Saves an URL to the WMCP (F8) Menu.",
	adminOnly = true,
	arguments = { ix.type.string, bit.bor(ix.type.string, ix.type.optional) },
	OnRun = function(self, client, url, title)
		if SERVER then
			local t = nettable.get("WMCPMedia.Main")
			local service = wmcp.medialib.load("media").guessService(url)

			if not service then
				client:Notify("Invalid URL provided: No service found!")

				return
			end

			if not url or url == "" then
				client:Notify("Invalid URL!")

				return
			end

			service:query(url, function(err, data)
				if err then
					client:Notify("Invalid URL provided: " .. err)

					return
				end

				table.insert(t, {
					title = title or data.title,
					url = url,
					a_nick = client:SteamName(),
					a_sid = client:SteamID(),
				})

				nettable.commit(t)
				wmcp.Persist()
			end)
		end
	end,
})

ix.command.Add("WMCPlay", {
	alias = { "PlayURL" },
	description = "Plays a sound from an URL for everyone on the server.",
	adminOnly = true,
	arguments = { ix.type.string },
	OnRun = function(self, client, url, title)
		if SERVER then
			RunConsoleCommand("wmcp_gplay", url, "Untitled")
		end
	end,
})

ix.command.Add("WMCPlayRadius", {
	alias = { "PlayURLArea" },
	description = "Plays a sound from an URL in a specified radius.",
	adminOnly = true,
	arguments = { ix.type.string, ix.type.number },
	OnRun = function(self, client, url, radius)
		if SERVER then
			local targets = {}
			local pos = client:GetPos()

			for k, v in ipairs(player.GetAll()) do
				if v:GetPos():Distance(pos) < radius then
					targets[#targets + 1] = v
				end
			end

			if #targets > 0 then
				local pls = {}

				for k, v in ipairs(targets) do
					pls[#pls + 1] = v:Nick()

					wmcp.PlayFor(v, url, {
						meta = {
							title = "Untitled",
						},
						onError = function(err)
							client:Notify(err)
						end,
					})
				end

				client:NotifyLocalized("Started playing an URL for " .. table.concat(pls, " , ") .. ".")
			end
		end
	end,
})

ix.command.Add("WMCPTarget", {
	alias = { "PlayURLTarget" },
	description = "Plays a sound from an URL to a specific target.",
	adminOnly = true,
	arguments = { ix.type.player, ix.type.string },
	OnRun = function(self, client, target, url)
		if SERVER then
			wmcp.PlayFor(target, url, {
				meta = {
					title = "Untitled",
				},
				onError = function(err)
					client:Notify(err)
				end,
			})

			client:NotifyLocalized("Started playing an URL for " .. target:Name() .. ".")
		end
	end,
})

ix.command.Add("WMCPStop", {
	alias = { "StopURL" },
	description = "Stops the currently playing URL for everoyne on the server.",
	adminOnly = true,
	OnRun = function(self, client)
		if SERVER then
			wmcp.StopFor(nil)
		end
	end,
})

-- ix.command.Add("StopURLSelf", {
--     description = "Stops the currently playing URL for yourself only.",
--     -- adminOnly = true, -- arguments = ix.type.player,
--     OnRun = function(self, client)
--         wmcp.StopFor(client)
--     end
-- })
ix.command.Add("PlaySoundGlobal", {
	alias = { "PlaySoundAll" },
	description = "Plays a local file for everyone on the server.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(self, client, sound)
		if SERVER then
			net.Start("rb655_playsound")
			net.WriteString(sound)
			net.Broadcast()
		end
	end,
})

ix.command.Add("PlaySoundRadius", {
	alias = { "PlaySoundArea" },
	description = "Plays a local file inside a specified radius (In Source units).",
	adminOnly = true,
	arguments = { ix.type.string, ix.type.number },
	OnRun = function(self, client, sound, radius)
		if SERVER then
			local area = ents.FindInSphere(client:GetPos(), radius)

			for k, v in ipairs(area) do
				if v:IsPlayer() then
					net.Start("rb655_playsound")
					net.WriteString(sound)
					net.Send(v)
				end
			end
		end
	end,
})

ix.command.Add("PlaySoundTarget", {
	alias = { "PlaySoundTarg" },
	description = "Plays a local sound for a specific target.",
	adminOnly = true,
	arguments = { ix.type.player, ix.type.string },
	OnRun = function(self, client, target, sound)
		net.Start("rb655_playsound")
		net.WriteString(sound)
		net.Send(target)
	end,
})

ix.command.Add("StopSounds", {
	alias = { "StopSoundAll" },
	description = "Runs 'stopsound' console command for everyone on the server.",
	adminOnly = true,
	OnRun = function(self, client, target, sound)
		for k, v in ipairs(player.GetAll()) do
			v:SendLua("LocalPlayer():ConCommand('stopsound')")
		end
	end,
})

ix.command.Add("EmitSound", {
	alias = { "EmitSnd", "PlaySound" },
	description = "Plays a local sound from your position.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, sound, level, pitch, dsp, stopafter)
		client:EmitSound(sound, level or 75, pitch or 100, 1, CHAN_STATIC, 0, dsp or 1)

		if stopafter then
			timer.Simple(stopafter, function()
				client:StopSound(sound)
			end)
		end
	end,
})

ix.command.Add("PlaceSound", {
	alias = { "PlaceSnd", "PlaySoundPos" },
	description = "Emits a local sound from the position you're aiming at.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, sound, level, pitch, dsp, stopafter)
		if SERVER then
			local trace = client:GetEyeTraceNoCursor()
			local hitpos = trace.HitPos
			local entity = ents.Create("ix_soundent")
			entity:SetPos(hitpos)
			entity:Spawn()
			entity:EmitSound(sound, level or 75, pitch or 100, 1, CHAN_STATIC, 0, dsp or 1)

			entity:CallOnRemove("StopSounds", function(ent)
				ent:StopSound(sound)
			end)

			local ext = sound:GetExtensionFromFilename()

			if stopafter and stopafter > 0 then
				timer.Simple(stopafter, function()
					if IsValid(entity) then
						entity:Remove()
					end
				end)
			elseif ext == "wav" or ext == "mp3" then
				local soundDur = SoundDuration(sound) -- fix for mp3 files

				timer.Simple(soundDur, function()
					if IsValid(entity) then
						entity:Remove()
					end
				end)
			elseif ext == "ogg" then
				timer.Simple(120, function()
					if IsValid(entity) then
						entity:Remove()
					end
				end)
			end
		end
	end,
})

local LoadedSounds

if CLIENT then
	LoadedSounds = {} -- this table caches existing CSoundPatches
end

function ReadSound(FileName)
	local sound
	local filter

	if SERVER then
		filter = RecipientFilter()
		filter:AddAllPlayers()
	end

	if SERVER or not LoadedSounds[FileName] then
		-- The sound is always re-created serverside because of the RecipientFilter.
		sound = CreateSound(game.GetWorld(), FileName, filter) -- create the new sound, parented to the worldspawn (which always exists)

		if sound then
			sound:SetSoundLevel(0) -- play everywhere

			if CLIENT then
				-- cache the CSoundPatch
				LoadedSounds[FileName] = { sound, filter }
			end
		end
	else
		sound = LoadedSounds[FileName][1]
		filter = LoadedSounds[FileName][2]
	end

	if sound then
		if CLIENT then
			sound:Stop() -- it won't play again otherwise
		end

		sound:Play()
	end
	-- useful if you want to stop the sound yourself

	return sound
end
-- PLUGIN.AmbGeneric = PLUGIN.AmbGeneric or {}
-- if (SERVER) then
--     function PLUGIN:SaveData()
--         local data = {}
--         for k, v in pairs(ents.FindByClass("ambient_generic")) do
--             local name = v:GetName()
--             if (name ~= "") then
--                 local keyValues = v:GetKeyValues() --table.LowerKeyNames(v:GetKeyValues())
--                 data[#data + 1] = {
--                     spawnFlags = keyValues["spawnflags"],
--                     message = keyValues["message"],
--                     radius = keyValues["radius"],
--                     source = keyValues["SourceEntityName"],
--                     position = v:GetPos(),
--                     name = name
--                 }
--             end
--         end
--         self:SetData(data)
--     end
--     function PLUGIN:LoadData()
--         local data = self:GetData({})
--         if (not data) then return end
--         for k, v in pairs(data) do
--             local entity = ents.Create("ambient_generic")
--             if (IsValid(entity)) then
--                 entity:SetPos(v.position)
--                 entity:SetName(v.name)
--                 entity:SetKeyValue("spawnflags", v.spawnFlags or 48)
--                 entity:SetKeyValue("message", v.message)
--                 entity:SetKeyValue("radius", v.radius)
--                 entity:SetKeyValue("SourceEntityName", v.source or "")
--                 entity:Spawn()
--                 entity:Activate()
--             end
--         end
--     end
-- end
-- function PLUGIN:CreateAmbientGeneric(name, pos, message, radius, source, flags)
--     local ent = ents.Create("ambient_generic")
--     ent:SetPos(pos)
--     ent:SetName(name)
--     ent:SetKeyValue("spawnflags", flags or 48)
--     ent:SetKeyValue("message", tostring(message))
--     ent:SetKeyValue("radius", radius or 1250)
--     ent:SetKeyValue("SourceEntityName", source or "")
--     ent:Spawn()
--     ent:Activate()
--     return ent
-- end
-- ix.command.Add("CreateAmbientGeneric", {
--     description = "Creates an ambient generic entity.",
--     adminOnly = true,
--     arguments = {ix.type.string, ix.type.string},
--     OnRun = function(self, client, name, snd)
--         local trace = client:GetEyeTraceNoCursor()
--         local hitpos = trace.HitPos + trace.HitNormal * 5
--         PLUGIN:CreateAmbientGeneric(name, hitpos, snd, 1250, "", 48)
--     end
-- })
