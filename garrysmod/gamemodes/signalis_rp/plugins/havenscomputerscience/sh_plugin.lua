local PLUGIN = PLUGIN

PLUGIN.name = "Haven's Computer Science"
PLUGIN.author = "Haven"
PLUGIN.description = "Simulated computers, installable programs, networking, and portable data volumes."

PLUGIN.spawnCategory = "Haven Computers"

PLUGIN.models = {
	-- Prebuilt stacked workstation (spawnable entity).
	desktop = "models/sig_computer/sig_computer.mdl",
	-- Component props / craft parts (items for now; build recipes later).
	monitor = "models/sig_monitor/sig_monitor.mdl",
	keyboard = "models/office/sig_keyboard/keyboard.mdl",
	personal_computer = "models/office/sig_diskette_reader/sig_diskette_reader.mdl",
	pda = "models/stalker2_item/sk_pda_tp.mdl",
	storage_monitor = "models/eternalis/items/equipment/radio_module.mdl",
	storage_controller = "models/props_se/propper/power_rec_set_1.mdl",
	-- Infrastructure
	server_rack = "models/props_se/propper/power_rec_set_1.mdl",
	router = "models/props_se/propper/power_rec_2.mdl",
	access_point = "models/props_se/propper/power_rec_5b.mdl",
	radio_repeater = "models/props_se/propper/power_rec_4.mdl",
	bncd = "models/props_se/propper/power_rec_set_3.mdl"
}

-- Radio ranges in Source units (wireless only — no cable ents).
PLUGIN.radioRanges = {
	server_rack = 2048,
	router = 1792,
	access_point = 1280,
	radio_repeater = 960,
	bncd = 4096
}

PLUGIN.desktopComputerClass = "ix_haven_desktop_computer"
PLUGIN.desktopComputerModel = PLUGIN.models.desktop

-- Helix already IncludeDir's libs/ + derma/ and LoadEntities(entities/).
ix.cs = ix.cs or {}
ix.cs.plugin = PLUGIN

-- Root sh_*.lua files are not auto-loaded; pull commands in shared for autocomplete.
ix.util.Include("sh_commands.lua")

ix.config.Add("csSoundPrefixRestrict", false, "When enabled, PRISM sound_play only allows paths under csSoundAllowedPrefixes.", nil, {
	category = "Computer Science"
})

ix.config.Add("csSoundAllowedPrefixes", "buttons/,ambient/,ui/,garrysmod/,hl1/,friends/,music/,npc/,player/,vehicles/,weapons/", "Comma-separated sound/ path prefixes allowed when csSoundPrefixRestrict is on.", nil, {
	category = "Computer Science"
})

if (SERVER) then
	function PLUGIN:SaveData()
		if (ix.cs.infra and ix.cs.infra.SaveWorld) then
			ix.cs.infra.SaveWorld(self)
		elseif (ix.cs.machines and ix.cs.machines.SaveWorldEntities) then
			ix.cs.machines.SaveWorldEntities(self)
		end
	end

	function PLUGIN:LoadData()
		if (ix.cs.infra and ix.cs.infra.LoadWorld) then
			ix.cs.infra.LoadWorld(self)
		elseif (ix.cs.machines and ix.cs.machines.LoadWorldEntities) then
			ix.cs.machines.LoadWorldEntities(self)
		end
	end
end

function PLUGIN:OnLoaded()
	ix.cs.plugin = self
end
