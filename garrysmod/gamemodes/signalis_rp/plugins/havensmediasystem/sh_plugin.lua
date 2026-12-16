PLUGIN.name = "Haven's Media System"
PLUGIN.author = "Haven"
PLUGIN.description = "Synced jukeboxes, global queue, cassette players, and cassette media items."

ix.havenMedia = ix.havenMedia or {}
-- Helix clears/replaces the global PLUGIN after each plugin loads. Libs that save
-- data from hooks must use this captured table (or ix.plugin.Get), never _G.PLUGIN.
ix.havenMedia.plugin = PLUGIN
ix.havenMedia.providers = ix.havenMedia.providers or {}
ix.havenMedia.permissions = ix.havenMedia.permissions or {}
ix.havenMedia.sessions = ix.havenMedia.sessions or {}
ix.havenMedia.stateVersion = ix.havenMedia.stateVersion or 0

ix.config.Add("havenmedia_canModeratorsPlayMusic", true, "Allow moderators to control global media.", nil, {
	category = "Haven Media"
})

ix.config.Add("havenmedia_canAdminsPlayMusic", true, "Allow admins to control global media.", nil, {
	category = "Haven Media"
})

ix.config.Add("havenmedia_syncInterval", 3, "Seconds between soft sync heartbeats.", nil, {
	data = {min = 1, max = 15},
	category = "Haven Media"
})

ix.config.Add("havenmedia_maxQueue", 100, "Maximum global queue size.", nil, {
	data = {min = 5, max = 500},
	category = "Haven Media"
})

ix.config.Add("havenmedia_defaultRange", 700, "Default jukebox hearing range.", nil, {
	data = {min = 128, max = 4000},
	category = "Haven Media"
})

ix.config.Add("havenmedia_defaultVolume", 0.7, "Default media volume multiplier.", nil, {
	data = {min = 0.05, max = 2},
	category = "Haven Media"
})

ix.config.Add("havenmedia_maxClientStreams", 2, "Max simultaneous nearby jukebox BASS streams per client.", nil, {
	data = {min = 1, max = 4},
	category = "Haven Media"
})

ix.config.Add("havenmedia_maxClientYoutube", 1, "Max simultaneous nearby YouTube HTML players per client.", nil, {
	data = {min = 0, max = 2},
	category = "Haven Media"
})

ix.config.Add("havenmedia_anyoneCanUseJukebox", true, "Allow non-staff to queue/play on unlocked jukeboxes.", nil, {
	category = "Haven Media"
})

ix.util.Include("libs/sh_validation.lua")
ix.util.Include("libs/sh_sources.lua")
ix.util.Include("libs/sh_permissions.lua")
ix.util.Include("libs/sh_playback.lua")

ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")
