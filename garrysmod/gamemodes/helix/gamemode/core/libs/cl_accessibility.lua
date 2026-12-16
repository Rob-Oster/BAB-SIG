--[[--
Client text accessibility: aesthetic / balanced / OpenDyslexic modes, plus helpers
used by LoadFonts and chat markup filtering.
]]

ix.accessibility = ix.accessibility or {}

ix.accessibility.MODE_AESTHETIC = 1
ix.accessibility.MODE_BALANCED = 2
ix.accessibility.MODE_ACCESSIBLE = 3

ix.accessibility.OPEN_DYSLEXIC = "OpenDyslexic"
ix.accessibility.OPEN_DYSLEXIC_MONO = "OpenDyslexicMono"

--- @realm client
-- @treturn number 1–3
function ix.accessibility.GetTextMode()
	if (!ix.option or !ix.option.Get) then
		return ix.accessibility.MODE_AESTHETIC
	end

	return math.Clamp(
		math.floor(tonumber(ix.option.Get("commonTextAccessibilityMode", 1)) or 1),
		1, 3
	)
end

--- Resolves title + body typefaces for the active accessibility mode.
-- @realm client
-- @string[opt] font Aesthetic title font fallback
-- @string[opt] genericFont Aesthetic body font fallback
-- @treturn string titleFace
-- @treturn string bodyFace
function ix.accessibility.ResolveFonts(font, genericFont)
	local mode = ix.accessibility.GetTextMode()

	if (mode == ix.accessibility.MODE_BALANCED) then
		return (ix.config and ix.config.Get("balancedFont", "Constantia")) or "Constantia",
			(ix.config and ix.config.Get("balancedGenericFont", "Helvetica")) or "Helvetica"
	end

	if (mode == ix.accessibility.MODE_ACCESSIBLE) then
		return ix.accessibility.OPEN_DYSLEXIC, ix.accessibility.OPEN_DYSLEXIC
	end

	font = font or (ix.config and ix.config.Get("font")) or "Roboto Th"
	genericFont = genericFont or (ix.config and ix.config.Get("genericFont")) or "Roboto"

	return font, genericFont
end

--- Face used for monospace Helix fonts under the active mode.
-- @realm client
-- @treturn string
function ix.accessibility.ResolveMonoFont()
	if (ix.accessibility.GetTextMode() == ix.accessibility.MODE_ACCESSIBLE) then
		return ix.accessibility.OPEN_DYSLEXIC_MONO
	end

	return "Consolas"
end

--- Face used for hardcoded menu / Roboto Th slots under the active mode.
-- @realm client
-- @string[opt] fallback
-- @treturn string
function ix.accessibility.ResolveMenuFont(fallback)
	if (ix.accessibility.GetTextMode() == ix.accessibility.MODE_ACCESSIBLE) then
		return ix.accessibility.OPEN_DYSLEXIC
	end

	return fallback or "Roboto Th"
end

--- Global UI/chat font scale (stacks with chatFontScale).
-- @realm client
-- @treturn number 0.5–3
function ix.accessibility.GetGlobalFontScale()
	if (!ix.option or !ix.option.Get) then
		return 1
	end

	return math.Clamp(tonumber(ix.option.Get("globalFontScale", 1)) or 1, 0.5, 3)
end

--- Scales a pixel font size by the global accessibility scale.
-- @realm client
-- @number size
-- @treturn number
function ix.accessibility.ScaleFontSize(size)
	size = tonumber(size) or 0

	return math.max(1, math.floor(size * ix.accessibility.GetGlobalFontScale() + 0.5))
end

--- Chat base size: ScreenScale floor × chatFontScale × globalFontScale.
-- @realm client
-- @treturn number
function ix.accessibility.GetChatFontPixelSize()
	local chatScale = 1

	if (ix.option and ix.option.Get) then
		chatScale = tonumber(ix.option.Get("chatFontScale", 1)) or 1
	end

	return ix.accessibility.ScaleFontSize(math.max(ScreenScale(7), 17) * chatScale)
end

--- Min/max chat markup size clamps (swapped if misconfigured).
-- @realm client
-- @treturn number min
-- @treturn number max
function ix.accessibility.GetChatSizeClamp()
	local minSize = 15
	local maxSize = 45

	if (ix.option and ix.option.Get) then
		minSize = math.floor(tonumber(ix.option.Get("chatTextSizeMin", 15)) or 15)
		maxSize = math.floor(tonumber(ix.option.Get("chatTextSizeMax", 45)) or 45)
	end

	minSize = math.Clamp(minSize, 8, 72)
	maxSize = math.Clamp(maxSize, 8, 72)

	if (minSize > maxSize) then
		minSize, maxSize = maxSize, minSize
	end

	return minSize, maxSize
end

local function faceKey(name)
	return tostring(name or ""):lower():gsub("%.[ot]tf$", ""):gsub("[^%w]", "")
end

--- Whether a markup font face is a Helix/CreateFont id (not a user typeface).
-- @realm client
-- @string face
-- @treturn boolean
function ix.accessibility.IsHelixMarkupFont(face)
	face = tostring(face or ""):Trim()

	if (face == "") then
		return false
	end

	if (face == "ixChatFont" or face == "ixChatFontItalics") then
		return true
	end

	if (face:find("^ixMarkup_")) then
		return true
	end

	-- Registered Helix fonts: ixRadioFont, ixSmallFont, …
	if (face:sub(1, 2) == "ix" and face:find("Font")) then
		return true
	end

	return false
end

--- Parsed set of blocked user font faces from the CSV option.
-- @realm client
-- @treturn table map faceKey → true
function ix.accessibility.GetBlockedFontSet()
	local raw = (ix.option and ix.option.Get("chatBlockedFonts", "")) or ""
	local set = {}

	for part in string.gmatch(tostring(raw), "([^,;]+)") do
		local key = faceKey(part:Trim())

		if (key != "") then
			set[key] = true
		end
	end

	return set
end

--- Runs LoadFonts with faces already resolved for the active accessibility mode.
-- Plugins receive the remapped faces (not raw aesthetic config).
-- @realm client
-- @string[opt] font
-- @string[opt] genericFont
function ix.accessibility.RunLoadFonts(font, genericFont)
	font, genericFont = ix.accessibility.ResolveFonts(font, genericFont)
	hook.Run("LoadFonts", font, genericFont)
end

--- Reloads Helix fonts for the current accessibility mode.
-- @realm client
function ix.accessibility.ReloadFonts()
	ix.accessibility.RunLoadFonts(
		(ix.config and ix.config.Get("font")) or "Roboto Th",
		(ix.config and ix.config.Get("genericFont")) or "Roboto"
	)
end
