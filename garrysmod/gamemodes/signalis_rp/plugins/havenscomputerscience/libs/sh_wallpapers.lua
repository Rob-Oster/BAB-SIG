--[[
	Drei-Sterne-OS desktop wallpapers (havens_contentpack materials/signalis_os/).
]]

ix.cs = ix.cs or {}

ix.cs.DEFAULT_WALLPAPER = "default"
ix.cs.LOADSCREEN_PATH = "signalis_os/dsloadscreen.png"
-- Full-screen cover shown on Log Off (not a selectable wallpaper).
ix.cs.SAFE_TO_CLOSE_PATH = "signalis_os/safetoclose.png"

-- id → display name / path. adminOnly entries are omitted from the picker for non-admins
-- (no special label — they just appear for admins).
ix.cs.WALLPAPERS = {
	{
		id = "default",
		name = "Default",
		path = "signalis_os/defaultdswallpaper.png"
	},
	{
		id = "heimat",
		name = "Heimat",
		path = "signalis_os/heimatdswallpaper.png"
	},
	{
		id = "snowy",
		name = "Snowy",
		path = "signalis_os/snowydswallpaper.png"
	},
	{
		id = "stars",
		name = "Stars",
		path = "signalis_os/starsdswallpaper.png"
	},
	{
		id = "vineta",
		name = "Vineta",
		path = "signalis_os/vinetadswallpaper.png"
	},
	{
		id = "dark_aeon",
		name = "Dark Aeon",
		path = "signalis_os/darkaeonwallpaper.png",
		adminOnly = true
	},
	{
		id = "dark_ds",
		name = "Dark Terminal",
		path = "signalis_os/darkdswallpaper.png",
		adminOnly = true
	}
}

local byId = {}

for _, entry in ipairs(ix.cs.WALLPAPERS) do
	byId[entry.id] = entry
end

-- Legacy machine wallpaper ids → current catalog.
local LEGACY = {
	bliss = "default",
	drei_sterne = "default",
	defaultdswallpaper = "default",
	heimatdswallpaper = "heimat",
	snowydswallpaper = "snowy",
	starsdswallpaper = "stars",
	vinetadswallpaper = "vineta",
	darkaeonwallpaper = "dark_aeon",
	darkdswallpaper = "dark_ds"
}

function ix.cs.NormalizeWallpaperId(id)
	id = string.lower(string.Trim(tostring(id or "")))

	if (id == "") then
		return ix.cs.DEFAULT_WALLPAPER
	end

	if (LEGACY[id]) then
		id = LEGACY[id]
	end

	if (!byId[id]) then
		return ix.cs.DEFAULT_WALLPAPER
	end

	return id
end

function ix.cs.GetWallpaperDef(id)
	return byId[ix.cs.NormalizeWallpaperId(id)]
end

function ix.cs.GetWallpaperPath(id)
	local def = ix.cs.GetWallpaperDef(id)

	return def and def.path or byId[ix.cs.DEFAULT_WALLPAPER].path
end

--- Resolve a wallpaper id the viewer is allowed to use (admins keep dark themes).
function ix.cs.ResolveWallpaperId(id, isAdmin)
	id = ix.cs.NormalizeWallpaperId(id)
	local def = byId[id]

	if (def and def.adminOnly and !isAdmin) then
		return ix.cs.DEFAULT_WALLPAPER
	end

	return id
end

--- Entries visible in the Control Panel picker for this user.
function ix.cs.GetWallpaperChoices(isAdmin)
	local out = {}

	for _, entry in ipairs(ix.cs.WALLPAPERS) do
		if (!entry.adminOnly or isAdmin) then
			out[#out + 1] = entry
		end
	end

	return out
end
