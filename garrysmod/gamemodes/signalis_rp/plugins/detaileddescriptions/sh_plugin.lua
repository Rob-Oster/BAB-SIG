local PLUGIN = PLUGIN

PLUGIN.name = "Detailed Descriptions"
PLUGIN.author = "Zoephix, forked by Haven"
PLUGIN.description = "Adds the ability for players to create detailed descriptions, which can be examined. It also adds a viewable list of people in your Help menu that your character recognizes, and faceclaim tooltip support when looking at someone."
PLUGIN.license = [[
Attribution-ShareAlike 4.0 International (CC BY-SA 4.0)

© Copyright 2020 by Zoephix

This plugin is licensed under the Creative Commons Attribution-ShareAlike 4.0 International License.
To view a copy of this license, visit http://creativecommons.org/licenses/by-sa/4.0/]]

PLUGIN.FLAG = "D"
PLUGIN.IMAGE_EXTENSIONS = {
	png = true, jpg = true, jpeg = true, webp = true, gif = true
}
PLUGIN.MAX_URL_LENGTH = 512
PLUGIN.ROSTER_CHUNK_SIZE = 8

ix.flag.Add(PLUGIN.FLAG, "Description images allowlist/blocklist flag (see server config).", function(client, bGiven)
	if (SERVER and IsValid(client) and client:GetCharacter() and PLUGIN.SyncDescriptionImageNetVar) then
		PLUGIN:SyncDescriptionImageNetVar(client:GetCharacter())
	end
end)

ix.config.Add("detDescImageAllowlist", false, "When false, flag D is a blocklist for description images. When true, only characters with flag D may use description images.", nil, {
	category = "Detailed Descriptions"
})

ix.config.Add("detDescExamineRecognition", true, "When enabled, examining someone stores recognition of their detailed description for your character (similar to F3 name recognition).", nil, {
	category = "Detailed Descriptions"
})

ix.config.Add("detDescRevealImagesBeforeExamine", false, "When examine recognition is enabled, allow description images in tooltips before you have examined that person. Does nothing if examine recognition is disabled.", nil, {
	category = "Detailed Descriptions"
})

ix.lang.AddTable("english", {
	detailedDescriptions = "Detailed Descriptions",
	cmdCharDetDesc = "Sets your detailed description.",
	cmdSelfExamine = "Examines your detailed description.",
	optDetDescShowImages = "Show Description Images in Tooltips?",
	optdDetDescShowImages = "When enabled, characters with a description image URL will show that image on their tooltip.",
	optDetDescImageMaxWidth = "Maximum Pixel Width",
	optdDetDescImageMaxWidth = "Images are never wider than this many pixels. Smaller images keep their natural size; height follows aspect ratio.",
	optDetDescImageStyle = "Description Image Style",
	optdDetDescImageStyle = "1 = beside the name row (top-aligned, 20px to the right). 2 = centered beneath the last tooltip row. Minimal HUD tooltips always use style 2.",
	detDescInvalidURL = "That is not a valid raw image URL. Use a direct link ending in .png, .jpg, .jpeg, .webp, or .gif.",
	detDescImageBlocked = "You are not allowed to set a description image.",
	detDescRoster = "Roster",
	detDescRosterBlurb = "People that %s recognizes.",
	detDescRosterSearch = "Search roster…",
	detDescViewDetailed = "View detailed description",
	detDescViewImage = "View description image",
	detDescNoDetailed = "No detailed description found.",
	detDescNoImage = "No description image found.",
	detDescSearchName = "Name",
	detDescSearchNick = "Nickname",
	detDescSearchDesc = "Description",
	detDescSearchDetDesc = "Detailed description",
	detDescLoading = "Loading roster…",
	detDescEmpty = "No recognized people yet.",
	detDescNoResults = "No matches.",
})

ix.lang.AddTable("dutch", {
	cmdCharDetDesc = "Stelt je gedetailleerde beschrijving in.",
	cmdSelfExamine = "Examineert je gedetailleerde beschrijving.",
})

--- Returns whether a character may use the description-image system (set/view their image).
-- @realm shared
-- @char character
-- @treturn bool
function PLUGIN:CharacterCanUseDescriptionImages(character)
	if (!character) then
		return false
	end

	local hasFlag = character.HasFlags and character:HasFlags(self.FLAG)
	local allowlist = ix.config.Get("detDescImageAllowlist", false)

	if (allowlist) then
		return hasFlag == true
	end

	return not hasFlag
end

--- Validates a raw image asset URL.
-- @realm shared
-- @string url
-- @treturn bool
-- @treturn string|nil normalized URL when valid
function PLUGIN:IsValidDescriptionImageURL(url)
	if (url == nil) then
		return false
	end

	url = string.Trim(tostring(url))

	if (url == "" or url == "Reference Image URL" or url == "No detailed description found.") then
		return false
	end

	if (#url > self.MAX_URL_LENGTH) then
		return false
	end

	local lower = string.lower(url)

	if (!string.StartWith(lower, "https://") and !string.StartWith(lower, "http://")) then
		return false
	end

	if (lower:find("javascript:", 1, true) or lower:find("data:", 1, true)) then
		return false
	end

	-- Strip query/fragment for extension check; keep original URL if valid.
	local path = url:match("^[^#?]+") or url
	local ext = path:match("%.([%w]+)$")

	if (!ext or !self.IMAGE_EXTENSIONS[string.lower(ext)]) then
		return false
	end

	return true, url
end

--- Whether a viewer should see a target's description image (tooltip / roster).
-- @realm shared
-- @char viewer
-- @number targetID
-- @treturn bool
function PLUGIN:CanViewerSeeDescriptionImage(viewer, targetID)
	if (!viewer or !targetID) then
		return false
	end

	if (!ix.config.Get("detDescExamineRecognition", true)) then
		return true
	end

	if (ix.config.Get("detDescRevealImagesBeforeExamine", false)) then
		return true
	end

	if (viewer.GetID and viewer:GetID() == targetID) then
		return true
	end

	local examined = viewer:GetData("rgn_exam", "")

	return examined != "" and examined:find("," .. targetID .. ",", 1, true) != nil
end

--- Whether a viewer may open a target's detailed description text.
-- @realm shared
-- @char viewer
-- @number targetID
-- @treturn bool
function PLUGIN:CanViewerSeeDetailedDescription(viewer, targetID)
	if (!viewer or !targetID) then
		return false
	end

	if (!ix.config.Get("detDescExamineRecognition", true)) then
		return true
	end

	if (viewer.GetID and viewer:GetID() == targetID) then
		return true
	end

	local examined = viewer:GetData("rgn_exam", "")

	return examined != "" and examined:find("," .. targetID .. ",", 1, true) != nil
end

--- Parses a comma-wrapped recognition list into a set of character IDs.
-- @realm shared
-- @string list
-- @tparam table outSet
function PLUGIN:CollectRecognizedIDs(list, outSet)
	outSet = outSet or {}

	if (!isstring(list) or list == "") then
		return outSet
	end

	for id in string.gmatch(list, ",(%d+),") do
		local n = tonumber(id)

		if (n) then
			outSet[n] = true
		end
	end

	return outSet
end

--- Server-authoritative set of character IDs this character has met (name, nick, or examine).
-- @realm shared
-- @char character
-- @treturn table set keyed by character ID
function PLUGIN:GetRosterKnownSet(character)
	local known = {}

	if (!character) then
		return known
	end

	self:CollectRecognizedIDs(character:GetData("rgn", ""), known)
	self:CollectRecognizedIDs(character:GetData("rgn_nick", ""), known)
	self:CollectRecognizedIDs(character:GetData("rgn_exam", ""), known)

	return known
end

function PLUGIN:HasRecognizedID(list, id)
	return isstring(list) and list != "" and list:find("," .. id .. ",", 1, true) != nil
end

--- Stable revision token for roster delta sync.
-- @realm shared
-- @tparam table entry
-- @treturn string
function PLUGIN:ComputeRosterRevision(entry)
	entry = entry or {}

	local blob = table.concat({
		tostring(entry.id or ""),
		tostring(entry.name or ""),
		tostring(entry.nick or ""),
		tostring(entry.description or ""),
		tostring(entry.model or ""),
		tostring(entry.skin or 0),
		tostring(entry.faction or 0),
		tostring(entry.detDesc or ""),
		tostring(entry.imageURL or ""),
		tostring(entry.emergentAction or ""),
		tostring(entry.persistentAction or ""),
		entry.hasName and "1" or "0",
		entry.hasNick and "1" or "0",
		entry.hasExam and "1" or "0",
		entry.canImage and "1" or "0",
		entry.canDetDesc and "1" or "0",
	}, "|")

	return tostring(util.CRC(blob))
end

if (CLIENT) then
	ix.option.Add("detDescShowImages", ix.type.bool, true, {
		category = "detailedDescriptions"
	})

	ix.option.Add("detDescImageMaxWidth", ix.type.number, 128, {
		category = "detailedDescriptions",
		min = 32,
		max = 1920,
		decimals = 0
	})

	ix.option.Add("detDescImageStyle", ix.type.number, 1, {
		category = "detailedDescriptions",
		min = 1,
		max = 2,
		decimals = 0
	})
end

ix.command.Add("SelfExamine", {
	description = "@cmdSelfExamine",
	adminOnly = true,
	OnRun = function(self, client, text, scale)
		local textEntryData = client:GetCharacter():GetData("textDetDescData", nil) or "No detailed description found."
		local textEntryDataURL = client:GetCharacter():GetData("textDetDescDataURL", nil) or "No detailed description found."

		net.Start("ixOpenDetailedDescriptions")
			net.WriteEntity(client)
			net.WriteString(textEntryData)
			net.WriteString(textEntryDataURL)
		net.Send(client)
	end
})

ix.command.Add("CharDetDesc", {
	description = "@cmdCharDetDesc",
	OnRun = function(self, client, text, scale)
		net.Start("ixSetDetailedDescriptions")
			net.WriteString(client:SteamName())
		net.Send(client)
	end
})

ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_roster.lua")
