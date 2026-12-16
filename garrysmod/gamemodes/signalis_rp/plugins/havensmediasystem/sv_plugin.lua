if not SERVER then return end

AddCSLuaFile("cl_plugin.lua")
AddCSLuaFile("derma/cl_music_menu.lua")
AddCSLuaFile("derma/cl_jukebox_menu.lua")
AddCSLuaFile("derma/cl_cassette_editor.lua")
AddCSLuaFile("libs/cl_audio.lua")
AddCSLuaFile("libs/cl_youtube.lua")

ix.util.Include("libs/sv_sync.lua")
ix.util.Include("libs/sv_jukebox.lua")
ix.util.Include("libs/sv_cassettes.lua")

util.AddNetworkString("ixHavenMediaOpen")
util.AddNetworkString("ixHavenMediaState")
util.AddNetworkString("ixHavenMediaAction")
util.AddNetworkString("ixHavenMediaToast")
util.AddNetworkString("ixHavenMediaJukeboxOpen")
util.AddNetworkString("ixHavenMediaJukeboxState")
util.AddNetworkString("ixHavenMediaCassetteEditor")

local function bindPlugin(plugin)
	if (istable(plugin)) then
		ix.havenMedia.plugin = plugin
	end
end

ix.command.Add("havenmedia", {
	description = "Open Haven media console (global queue / playback).",
	OnRun = function(_, client)
		net.Start("ixHavenMediaOpen")
		net.Send(client)
	end
})

ix.command.Add("MediaMenu", {
	description = "Alias for /havenmedia.",
	OnRun = function(_, client)
		net.Start("ixHavenMediaOpen")
		net.Send(client)
	end
})

function PLUGIN:PlayerLoadedCharacter(client)
	timer.Simple(1, function()
		if not IsValid(client) then return end
		ix.havenMedia.SendFullState(client)

		for _, ent in ipairs(ents.FindByClass("ix_haven_jukebox")) do
			if IsValid(ent) and ent.BroadcastMediaState then
				ent:BroadcastMediaState(client)
			end
		end
	end)
end

function PLUGIN:InitializedPlugins()
	bindPlugin(self)
	ix.havenMedia.LoadPersistentState()
end

function PLUGIN:LoadData()
	bindPlugin(self)
	local plugin = self

	timer.Simple(1, function()
		bindPlugin(plugin)
		ix.havenMedia.LoadJukeboxes()
	end)
end

function PLUGIN:SaveData()
	bindPlugin(self)
	ix.havenMedia.SavePersistentState()
	ix.havenMedia.SaveJukeboxes()
end

function PLUGIN:PlayerDisconnected(client)
	if not IsValid(client) then return end
	ix.havenMedia.StopLocalPlayerSession(client)
end
