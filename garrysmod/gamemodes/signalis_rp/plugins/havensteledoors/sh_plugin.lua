local PLUGIN = PLUGIN

PLUGIN.name = "Haven's Map Doors"
PLUGIN.author = "Haven"
PLUGIN.description = "Persistent teleporter doors with networks, passwords, and Helix-styled UI."

TELEDOOR = TELEDOOR or {}
TELEDOOR.CLASS = "ix_teledoor"
TELEDOOR.USE_DIST = 96
TELEDOOR.TRACE_DIST = 2048
TELEDOOR.MAX_PASSWORD_LEN = 128
TELEDOOR.MAX_STR = 512
TELEDOOR.DEFAULT_ENTRANCE_SOUND = "doors/default_move.wav"
TELEDOOR.DEFAULT_EXIT_SOUND = "doors/door1_stop.wav"
TELEDOOR.DEFAULT_FADE_HOLD = 1

local folder = (PLUGIN.folder:gsub("\\", "/")) .. "/"

if SERVER then
	AddCSLuaFile(folder .. "cl_plugin.lua")
	AddCSLuaFile(folder .. "derma/cl_teledoor_ui.lua")
	AddCSLuaFile(folder .. "derma/cl_teledoor_editor.lua")
	AddCSLuaFile(folder .. "derma/cl_teledoor_travel.lua")
	AddCSLuaFile(folder .. "derma/cl_teledoor_password.lua")
	ix.util.Include(folder .. "sv_plugin.lua", "server")
	ix.util.Include(folder .. "sv_interserver.lua", "server")
end

if CLIENT then
	ix.util.Include(folder .. "cl_plugin.lua", "client")
end

local function adminTrace(client)
	local dist = tonumber(TELEDOOR and TELEDOOR.TRACE_DIST) or 2048
	local tr = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * dist,
		filter = client
	})
	if tr.Hit then
		return tr
	end
	local pos = client:GetPos() + client:GetForward() * 72 + Vector(0, 0, 48)
	local tr2 = util.TraceLine({
		start = pos + Vector(0, 0, 32),
		endpos = pos - Vector(0, 0, 256),
		filter = client
	})
	if tr2.Hit then
		tr2.HitPos = tr2.HitPos + tr2.HitNormal * 2
		return tr2
	end
	local fake = {
		Hit = true,
		HitPos = pos,
		HitNormal = Vector(0, 0, 1)
	}
	return fake
end

function PLUGIN:InitializedPlugins()
	local pl = self
	local cls = TELEDOOR.CLASS

	if SERVER then
		hook.Add("OnEntityCreated", "ixTeleDoor_Created_" .. self.uniqueID, function(ent)
			if IsValid(ent) and ent:GetClass() == cls then
				pl:QueueSave(2)
			end
		end)
		hook.Add("EntityRemoved", "ixTeleDoor_Removed_" .. self.uniqueID, function(ent)
			if IsValid(ent) and ent:GetClass() == cls then
				pl:QueueSave(1)
			end
		end)
	end

	ix.command.Add("ArmDebugDoorTest", {
		description = "Arm a one-shot ISL self-loop test. Next TeleDoor you unlock/use runs full clear-check + handoff + connect back to this same node/door.",
		adminOnly = true,
		OnRun = function(_, client)
			if (not SERVER) then return end
			if (not IsValid(client)) then return end

			local ok, seconds = pl:ArmDebugDoorTest(client, 60)
			if (not ok) then
				return "Could not arm debug door test."
			end

			return "Debug door test armed for " .. tostring(seconds) .. "s. Use (E) a TeleDoor — that door becomes the ISL target on this node."
		end
	})

	ix.command.Add("DisarmDebugDoorTest", {
		description = "Cancel a pending /ArmDebugDoorTest without using a door.",
		adminOnly = true,
		OnRun = function(_, client)
			if (not SERVER) then return end
			if (not IsValid(client)) then return end

			if (not pl:IsDebugDoorTestArmed(client)) then
				return "No debug door test is armed."
			end

			pl:DisarmDebugDoorTest(client)
			return "Debug door test disarmed."
		end
	})

	ix.command.Add("teledoorcreate", {
		description = "Spawn a teleporter door at your aim position (or in front of you if aim hits nothing).",
		adminOnly = true,
		arguments = {
			ix.type.string,
			ix.type.string,
			bit.bor(ix.type.text, ix.type.optional)
		},
		OnRun = function(_, client, model, name, desc)
			if not SERVER then return end
			if not IsValid(client) then return end
			local tr = adminTrace(client)
			if not tr or not tr.Hit then
				client:Notify("Could not find a place to spawn the TeleDoor.")
				return
			end
			local ang = tr.HitNormal:Angle()
			pl:SpawnTeleDoor(client, model, name, desc or "", tr.HitPos, ang)
			client:Notify("TeleDoor created.")
		end
	})

	local function resolveArmedOrLookedTeleDoor(client)
		local e = pl.TeleDoorGetArmedExit and pl:TeleDoorGetArmedExit(client) or nil
		if IsValid(e) then
			return e
		end

		e = client:GetEyeTrace().Entity
		if IsValid(e) and e:GetClass() == cls then
			return e
		end

		return nil
	end

	ix.command.Add("teledoorsetexit", {
		description = "Set TeleDoor primary exit to your position and view. Clears backup exits (re-add with /teledoorbackupexit). Arm exit in the editor first, or look at the door.",
		adminOnly = true,
		OnRun = function(_, client)
			if not SERVER then return end
			if not IsValid(client) then return end

			local e = resolveArmedOrLookedTeleDoor(client)
			if not IsValid(e) then
				client:Notify("Look at a TeleDoor, or arm one in the editor then run this command at the exit.")
				return
			end

			e.TeleExitPos = client:GetPos()
			e.TeleExitAng = client:EyeAngles()
			if pl.ClearExitBackups then
				pl:ClearExitBackups(e)
			else
				e.TeleExitBackups = {}
				e.TeleExitList = e.TeleExitBackups
			end
			pl:QueueSave(0.2)
			client:Notify("Primary exit set. Backup exits cleared — add new ones with /teledoorbackupexit.")
		end
	})

	ix.command.Add("teledoorbackupexit", {
		description = "Add a backup exit pose for the armed/looked-at TeleDoor. Used when the primary exit is occupied (local + inter-server). Cleared if you run /teledoorsetexit again.",
		adminOnly = true,
		OnRun = function(_, client)
			if not SERVER then return end
			if not IsValid(client) then return end

			local e = resolveArmedOrLookedTeleDoor(client)
			if not IsValid(e) then
				client:Notify("Look at a TeleDoor, or arm one in the editor then stand at the backup exit.")
				return
			end

			if not e.TeleExitPos then
				client:Notify("Set a primary exit with /teledoorsetexit before adding backups.")
				return
			end

			local ok, count = pl:AddExitBackup(e, client:GetPos(), client:EyeAngles())
			if not ok then
				client:Notify("Could not add backup exit.")
				return
			end

			pl:QueueSave(0.2)
			client:Notify("Backup exit #" .. tostring(count) .. " added (tied to current primary).")
		end
	})

	ix.command.Add("teledoorcopy", {
		description = "Copy TeleDoor config you are looking at.",
		adminOnly = true,
		OnRun = function(_, client)
			if not SERVER then return end
			if not IsValid(client) then return end
			local e = client:GetEyeTrace().Entity
			if not IsValid(e) or e:GetClass() ~= cls then
				client:Notify("Look at a TeleDoor.")
				return
			end
			pl.TeleClipboard = pl:ClipboardFromEnt(e)
			client:Notify("TeleDoor copied to clipboard.")
		end
	})

	ix.command.Add("teledoorpaste", {
		description = "Paste onto TeleDoor you look at, or spawn new if not aiming at one.",
		adminOnly = true,
		OnRun = function(_, client)
			if not SERVER then return end
			if not IsValid(client) then return end
			if not pl.TeleClipboard then
				client:Notify("Clipboard empty.")
				return
			end
			local e = client:GetEyeTrace().Entity
			if IsValid(e) and e:GetClass() == cls then
				pl:ClipboardApplyToEnt(e, pl.TeleClipboard, true)
				client:Notify("TeleDoor data pasted (transform preserved).")
				return
			end
			local tr = adminTrace(client)
			if not tr or not tr.Hit then
				client:Notify("Invalid spawn position.")
				return
			end
			local d = table.Copy(pl.TeleClipboard)
			d.pos = tr.HitPos
			d.ang = tr.HitNormal:Angle()
			d.model = d.model or "models/props_interiors/door01.mdl"
			local ent = ents.Create(cls)
			if not IsValid(ent) then
				client:Notify("Failed to create TeleDoor entity (class not registered?).")
				return
			end
			local data = pl:GetData() or {}
			local nextID = tonumber(data.nextID) or 1
			ent.ixTeleDoorID = tostring(nextID)
			data.nextID = nextID + 1
			pl:SetData(data)
			ent:SetModel(d.model)
			ent:SetPos(d.pos)
			ent:SetAngles(d.ang)
			ent:Spawn()
			ent:Activate()
			pl:ApplyRecord(ent, d, false)
			pl:QueueSave(0.2)
			client:Notify("TeleDoor spawned from clipboard.")
		end
	})
end
