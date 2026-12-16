
-- luacheck: ignore
ix.markup = ix.markup or {}

-- Temporary information used when building text frames.
local colour_stack = { {r=255,g=255,b=255,a=255} }
local font_stack = { "DermaDefault" }
local bold_stack = { false }
local italic_stack = { false }
local underline_stack = { false }
local strike_stack = { false }
local size_stack = { false }
-- Use false (not nil) as the base sentinel — `{ nil }` is an empty table in Lua,
-- so SafePop / "while # > 1" would never clear a single pushed href.
local href_stack = { false }
local curtag = nil
local blocks = {}
local createdFonts = {}

local colourmap = {
-- it's all black and white
	["black"] =		{	r=0,	g=0,	b=0,	a=255	},
	["white"] =		{	r=255,	g=255,	b=255,	a=255	},
-- it's greys
	["dkgrey"] =	{	r=64,	g=64,	b=64,	a=255	},
	["grey"] =		{	r=128,	g=128,	b=128,	a=255	},
	["ltgrey"] =	{	r=192,	g=192,	b=192,	a=255	},
-- account for speeling mistakes
	["dkgray"] =	{	r=64,	g=64,	b=64,	a=255	},
	["gray"] =		{	r=128,	g=128,	b=128,	a=255	},
	["ltgray"] =	{	r=192,	g=192,	b=192,	a=255	},
-- normal colours
	["red"] =		{	r=255,	g=0,	b=0,	a=255	},
	["green"] =		{	r=0,	g=255,	b=0,	a=255	},
	["blue"] =		{	r=0,	g=0,	b=255,	a=255	},
	["yellow"] =	{	r=255,	g=255,	b=0,	a=255	},
	["purple"] =	{	r=255,	g=0,	b=255,	a=255	},
	["cyan"] =		{	r=0,	g=255,	b=255,	a=255	},
	["turq"] =		{	r=0,	g=255,	b=255,	a=255	},
-- dark variations
	["dkred"] =		{	r=128,	g=0,	b=0,	a=255	},
	["dkgreen"] =	{	r=0,	g=128,	b=0,	a=255	},
	["dkblue"] =	{	r=0,	g=0,	b=128,	a=255	},
	["dkyellow"] =	{	r=128,	g=128,	b=0,	a=255	},
	["dkpurple"] =	{	r=128,	g=0,	b=128,	a=255	},
	["dkcyan"] =	{	r=0,	g=128,	b=128,	a=255	},
	["dkturq"] =	{	r=0,	g=128,	b=128,	a=255	},
-- light variations
	["ltred"] =		{	r=255,	g=128,	b=128,	a=255	},
	["ltgreen"] =	{	r=128,	g=255,	b=128,	a=255	},
	["ltblue"] =	{	r=128,	g=128,	b=255,	a=255	},
	["ltyellow"] =	{	r=255,	g=255,	b=128,	a=255	},
	["ltpurple"] =	{	r=255,	g=128,	b=255,	a=255	},
	["ltcyan"] =	{	r=128,	g=255,	b=255,	a=255	},
	["ltturq"] =	{	r=128,	g=255,	b=255,	a=255	},
}

--[[
    Name: colourMatch(c)
    Desc: Match a colour name or #hex to an rgb value.
   Usage: ** INTERNAL ** Do not use!
]]
local function colourMatch(c)
	c = string.Trim(tostring(c or ""))

	local hex = c:match("^#?(%x%x%x%x%x%x)$")
	if (hex) then
		return {
			r = tonumber(hex:sub(1, 2), 16),
			g = tonumber(hex:sub(3, 4), 16),
			b = tonumber(hex:sub(5, 6), 16),
			a = 255
		}
	end

	return colourmap[string.lower(c)]
end

local BARE_OPEN_TAGS = {
	b = true, bold = true,
	i = true, italic = true,
	u = true, underline = true,
	s = true, strike = true, strikethrough = true,
	nop = true,
}

local CLOSE_TAGS = {
	b = true, bold = true,
	i = true, italic = true,
	u = true, underline = true,
	s = true, strike = true, strikethrough = true,
	color = true, colour = true,
	font = true, face = true,
	size = true,
	a = true, url = true, link = true,
}

--- True only for a complete formatting tag. Stray < or > and lookalikes stay plain text.
-- @realm client
-- @string tag including the angle brackets
-- @treturn bool
function ix.markup.IsValidTag(tag)
	tag = tostring(tag or "")

	local inner = tag:match("^<([^<>]+)>$")

	if (!inner or inner == "") then
		return false
	end

	local slash, name, eq, rest = inner:match("^(/?)([%a][%w]*)(=?)(.*)$")

	if (!name) then
		return false
	end

	name = string.lower(name)
	rest = rest or ""

	if (slash == "/") then
		return eq == "" and rest == "" and CLOSE_TAGS[name] == true
	end

	if (eq == "") then
		return rest == "" and BARE_OPEN_TAGS[name] == true
	end

	if (eq != "=" or rest == "" or rest:find("[<>\r\n]")) then
		return false
	end

	if (name == "size") then
		return rest:match("^%d+%.?%d*$") != nil
	end

	if (name == "color" or name == "colour") then
		if (colourMatch(rest)) then
			return true
		end

		return rest:find("%d") != nil and rest:match("^[%d%s,]+$") != nil
	end

	if (name == "img") then
		return rest:match("^[%w%./_\\%-]+$") != nil
			or rest:match("^[%w%./_\\%-]+,%s*%d+%s*[xX]%s*%d+$") != nil
	end

	if (name == "font" or name == "face" or name == "a" or name == "url" or name == "link") then
		return true
	end

	return false
end

local function SafePop(stack)
	if (#stack > 1) then
		table.remove(stack)
	end
end

-- Names that are already valid surface.CreateFont / engine font handles.
-- Never probe surface.SetFont with OS family names like "Roboto" — GMod errors those.
local KNOWN_FONTS = {
	DermaDefault = true,
	Default = true,
	ixChatFont = true,
	ixChatFontItalics = true,
}

-- Custom chat fonts (intercom, radio, …) registered by plugins.
-- family/size/weight may be values or zero-arg functions.
ix.markup.namedFonts = ix.markup.namedFonts or {}

--- Registers a CreateFont-backed markup face that can still take <size>/<b>/<i>.
-- @realm client
-- @string name CreateFont id (e.g. "ixIntercomFont")
-- @tparam table data family, size, weight[, ensure]
function ix.markup.RegisterNamedFont(name, data)
	if (!isstring(name) or name == "" or !istable(data)) then
		return
	end

	ix.markup.namedFonts[name] = data
	KNOWN_FONTS[name] = true
end

local function ResolveNamedValue(value, fallback)
	if (isfunction(value)) then
		value = value()
	end

	if (value == nil or value == "") then
		return fallback
	end

	return value
end

local function IsRegisteredFontName(name)
	if (!isstring(name) or name == "") then
		return false
	end

	if (KNOWN_FONTS[name] or createdFonts[name] or ix.markup.namedFonts[name]) then
		return true
	end

	-- Helix / our markup fonts are always registered via CreateFont.
	if (name:find("^ixMarkup_") or (name:sub(1, 2) == "ix" and name:find("Font"))) then
		return true
	end

	return false
end

local function GetChatBaseSize()
	if (ix.accessibility and ix.accessibility.GetChatFontPixelSize) then
		return ix.accessibility.GetChatFontPixelSize()
	end

	local scale = 1

	if (ix.option and ix.option.Get) then
		scale = ix.option.Get("chatFontScale", 1) or 1
	end

	return math.max(ScreenScale(7), 17) * scale
end

-- ixChatFont is built from body text face (accessibility-aware), not the title `font` config.
local function GetChatFontFamily()
	if (ix.accessibility and ix.accessibility.ResolveFonts) then
		local _, body = ix.accessibility.ResolveFonts(
			ix.config and ix.config.Get("font"),
			ix.config and ix.config.Get("genericFont")
		)

		return body or "Roboto"
	end

	if (ix.config and ix.config.Get) then
		return ix.config.Get("genericFont") or "Roboto"
	end

	return "Roboto"
end

--- Resolves a markup font with optional size / bold / italic into a CreateFont name.
-- OS typeface families (Roboto, Arial, …) are never passed to SetFont directly.
-- Size/bold/italic on chat text keep the genericFont face unless <font=…> overrides it.
-- @realm client
function ix.markup.ResolveFont(baseFont, size, bBold, bItalic)
	baseFont = tostring(baseFont or "ixChatFont")
	bBold = tobool(bBold)
	bItalic = tobool(bItalic)
	size = tonumber(size)

	-- Fast path: stock chat italics.
	if (!size and !bBold and bItalic and baseFont == "ixChatFont") then
		return "ixChatFontItalics"
	end

	local named = ix.markup.namedFonts[baseFont]
	local namedWeight

	if (named) then
		if (isfunction(named.ensure)) then
			named.ensure()
		end

		-- No size/bold/italic: use the plugin's CreateFont as-is.
		if (!size and !bBold and !bItalic) then
			return baseFont
		end
	end

	-- Already a registered chat/markup font and no style overrides.
	if (!size and !bBold and !bItalic and IsRegisteredFontName(baseFont)) then
		return baseFont
	end

	local family = baseFont
	local baseSize = GetChatBaseSize()
	local bChatFace = baseFont == "ixChatFont" or baseFont == "ixChatFontItalics"
		or baseFont:find("^ixMarkup_") != nil

	if (named) then
		-- Restyle intercom/radio/etc from their own family — never genericFont.
		family = ResolveNamedValue(named.family, GetChatFontFamily())
		baseSize = tonumber(ResolveNamedValue(named.size, baseSize)) or baseSize
		namedWeight = tonumber(ResolveNamedValue(named.weight, 500)) or 500
	elseif (bChatFace) then
		-- Chat markup fonts use genericFont (same face as ixChatFont), never title font.
		family = GetChatFontFamily()
	elseif (baseFont == "DermaDefault" or baseFont == "Default") then
		family = "Tahoma"
		baseSize = 13
	end
	-- else: baseFont is an OS typeface family name from <font=…> (Roboto, Arial, …)

	local finalSize = size or baseSize
	local minSize, maxSize = 8, 72

	if (ix.accessibility and ix.accessibility.GetChatSizeClamp) then
		minSize, maxSize = ix.accessibility.GetChatSizeClamp()
	end

	finalSize = math.Clamp(math.floor(finalSize + 0.5), minSize, maxSize)

	-- Accessible mode: every chat face becomes OpenDyslexic (ignore user <font=…> art faces).
	if (ix.accessibility and ix.accessibility.GetTextMode
	and ix.accessibility.GetTextMode() == ix.accessibility.MODE_ACCESSIBLE) then
		family = ix.accessibility.OPEN_DYSLEXIC
	end

	-- Prefer an explicit "Family Bold" face when bolding; weight alone is often ignored.
	local resolveFamily = family
	local weight = bBold and 1000 or (namedWeight or 500)

	if (bBold) then
		local boldFace = family .. " Bold"

		if (#boldFace <= 31) then
			resolveFamily = boldFace
		end
	end

	-- Include weight so intercom (700) does not collide with a chat face at the same size.
	local key = string.format(
		"ixMarkup_%s_%d_w%d_%d",
		tostring(family):gsub("[^%w]", "_"),
		finalSize,
		weight,
		bItalic and 1 or 0
	)

	if (!createdFonts[key]) then
		surface.CreateFont(key, {
			font = resolveFamily,
			size = finalSize,
			extended = true,
			weight = weight,
			antialias = true,
			italic = bItalic
		})

		createdFonts[key] = true
	end

	return key
end

local function ParseHref(value)
	value = tostring(value or "")
	value = value:match("href%s*=%s*[\"']?([^\"'%s>]+)") or value
	value = value:gsub("^[\"']", ""):gsub("[\"']$", "")

	if (value:find("^https?://") or value:find("^www%.")) then
		return value
	end
end

--[[
    Name: ExtractParams(p1,p2,p3)
    Desc: This function is used to extract the tag information.
   Usage: ** INTERNAL ** Do not use!
]]
local function ExtractParams(p1,p2,p3)
	p1 = string.lower(p1 or "")

	if (string.utf8sub(p1, 1, 1) == "/") then
		local tag = string.utf8sub(p1, 2)

		if (tag == "color" or tag == "colour") then
			SafePop(colour_stack)
		elseif (tag == "font" or tag == "face") then
			SafePop(font_stack)
		elseif (tag == "size") then
			SafePop(size_stack)
		elseif (tag == "b" or tag == "bold") then
			SafePop(bold_stack)
		elseif (tag == "i" or tag == "italic") then
			SafePop(italic_stack)
		elseif (tag == "u" or tag == "underline") then
			SafePop(underline_stack)
		elseif (tag == "s" or tag == "strike" or tag == "strikethrough") then
			SafePop(strike_stack)
		elseif (tag == "a" or tag == "url" or tag == "link") then
			-- Anchors don't nest; wipe back to the base sentinel.
			while (#href_stack > 1) do
				table.remove(href_stack)
			end

			href_stack[1] = false
		end

		return
	end

	if (p1 == "color" or p1 == "colour") then
		local rgba = colourMatch(p2)

		if (rgba == nil) then
			rgba = { r = 255, g = 255, b = 255, a = 255 }
			local x = { "r", "g", "b", "a" }
			local n = 1

			for k in string.gmatch(p2 or "", "(%d+),?") do
				rgba[x[n]] = tonumber(k)
				n = n + 1

				if (n > 4) then
					break
				end
			end
		end

		table.insert(colour_stack, rgba)

	elseif (p1 == "font" or p1 == "face") then
		local face = tostring(p2 or ""):Trim()
		face = face:gsub("^[\"']", ""):gsub("[\"']$", "")
		table.insert(font_stack, face != "" and face or "ixChatFont")

	elseif (p1 == "size") then
		local sz = tonumber(tostring(p2 or ""):match("[%d%.]+"))
		table.insert(size_stack, sz)

	elseif (p1 == "b" or p1 == "bold") then
		table.insert(bold_stack, true)

	elseif (p1 == "i" or p1 == "italic") then
		table.insert(italic_stack, true)

	elseif (p1 == "u" or p1 == "underline") then
		table.insert(underline_stack, true)

	elseif (p1 == "s" or p1 == "strike" or p1 == "strikethrough") then
		table.insert(strike_stack, true)

	elseif (p1 == "a" or p1 == "url" or p1 == "link") then
		local href = ParseHref(p2)

		-- Only push valid targets; a nil push would still deepen the stack.
		if (href) then
			table.insert(href_stack, href)
		end

	elseif (p1 == "img" and p2) then
		local exploded = string.Explode(",", p2)
		local material = exploded[1] or p2
		local sizeArg = exploded[2]

		local found = file.Find("materials/" .. material .. ".*", "GAME")

		if (found[1] and found[1]:find("%.png")) then
			material = material .. ".png"
		end

		local texture = Material(material)
		local sizeData = string.Explode("x", sizeArg or "16x16")
		local w = tonumber(sizeData[1]) or 16
		local h = tonumber(sizeData[2]) or 16

		if (texture) then
			table.insert(blocks, {
				texture = texture,
				w = w,
				h = h
			})
		end
	end
end

--[[
    Name: CheckTextOrTag(p)
    Desc: This function places data in the "blocks" table
          depending of if p is a tag, or some text
   Usage: ** INTERNAL ** Do not use!
]]
local function CheckTextOrTag(p)
	if (p == "") then return end
	if (p == nil) then return end

	if (string.utf8sub(p, 1, 1) == "<") then
		string.gsub(p, "<([/%a]*)=?([^>]*)", ExtractParams)
	else
		local text_block = {}
		text_block.text = p
		text_block.colour = colour_stack[#colour_stack]
		text_block.font = ix.markup.ResolveFont(
			font_stack[#font_stack],
			size_stack[#size_stack],
			bold_stack[#bold_stack],
			italic_stack[#italic_stack]
		)
		text_block.underline = underline_stack[#underline_stack] or false
		text_block.strike = strike_stack[#strike_stack] or false

		local href = href_stack[#href_stack]
		if (href == false or !isstring(href) or href == "") then
			href = nil
		end

		-- Bare punctuation / quotes after a link should not stay clickable or blue.
		if (href and isstring(p) and p:match("^[\"'%.%,%!%?%;%:]+$")) then
			href = nil
			text_block.underline = false
		end

		text_block.href = href
		table.insert(blocks, text_block)
	end
end

--[[
    Name: ProcessMatches(p1,p2,p3)
    Desc: CheckTextOrTag for 3 parameters. Called by string.gsub
   Usage: ** INTERNAL ** Do not use!
]]
local function ProcessMatches(p1,p2,p3)
	if (p1) then CheckTextOrTag(p1) end
	if (p2) then CheckTextOrTag(p2) end
	if (p3) then CheckTextOrTag(p3) end
end

local MarkupObject = {}

--[[
    Name: MarkupObject:Create()
    Desc: Called by Parse. Creates a new table, and setups the
          metatable.
   Usage: ** INTERNAL ** Do not use!
]]
function MarkupObject:create()
	local o = {}
	setmetatable(o, self)
	self.__index = self

	return o
end

--[[
    Name: MarkupObject:GetWidth()
    Desc: Returns the width of a markup block
   Usage: ml:GetWidth()
]]
function MarkupObject:GetWidth()
	return self.totalWidth
end

--[[
    Name: MarkupObject:GetHeight()
    Desc: Returns the height of a markup block
   Usage: ml:GetHeight()
]]
function MarkupObject:GetHeight()
	return self.totalHeight
end

function MarkupObject:size()
	return self.totalWidth, self.totalHeight
end

--[[
    Name: MarkupObject:Draw(xOffset, yOffset, halign, valign, alphaoverride)
    Desc: Draw the markup text to the screen as position
          xOffset, yOffset. Halign and Valign can be used
          to align the text. Alphaoverride can be used to override
          the alpha value of the text-colour.
   Usage: MarkupObject:Draw(100, 100)
]]
function MarkupObject:draw(xOffset, yOffset, halign, valign, alphaoverride)
	for i = 1, #self.blocks do
		local blk = self.blocks[i]

		if (blk.texture) then
			local y = yOffset + blk.offset.y
			local x = xOffset + blk.offset.x

			if (halign == TEXT_ALIGN_CENTER) then
				x = x - (self.totalWidth * 0.5)
			elseif (halign == TEXT_ALIGN_RIGHT) then
				x = x - (self.totalWidth)
			end

			surface.SetDrawColor(blk.colour.r, blk.colour.g, blk.colour.b, alphaoverride or blk.colour.a or 255)
			surface.SetMaterial(blk.texture)
			surface.DrawTexturedRect(x, y, blk.w, blk.h)
		else
			local y = yOffset + (blk.height - blk.thisY) + blk.offset.y
			local x = xOffset

			if (halign == TEXT_ALIGN_CENTER) then		x = x - (self.totalWidth / 2)
			elseif (halign == TEXT_ALIGN_RIGHT) then	x = x - (self.totalWidth)
			end

			x = x + blk.offset.x

			if (self.onDrawText) then
				self.onDrawText(blk.text, blk.font, x, y, blk.colour, halign, valign, alphaoverride, blk)
			else
				if (valign == TEXT_ALIGN_CENTER) then		y = y - (self.totalHeight / 2)
				elseif (valign == TEXT_ALIGN_BOTTOM) then	y = y - (self.totalHeight)
				end

				local alpha = blk.colour.a
				if (alphaoverride) then alpha = alphaoverride end

				surface.SetFont( blk.font )
				surface.SetTextColor( blk.colour.r, blk.colour.g, blk.colour.b, alpha )
				surface.SetTextPos( x, y )
				surface.DrawText( blk.text )
			end
		end
	end
end

--[[
    Name: Parse(ml, maxwidth)
    Desc: Parses the pseudo-html markup language, and creates a
          MarkupObject, which can be used to the draw the
          text to the screen. Valid tags are: font and colour.
          \n and \t are also available to move to the next line,
          or insert a tab character.
          Maxwidth can be used to make the text wrap to a specific
          width.
   Usage: markup.Parse("<font=Default>changed font</font>\n<colour=255,0,255,255>changed colour</colour>")
]]
function ix.markup.Parse(ml, maxwidth)

	ml = utf8.force(ml)

	colour_stack = { {r=255,g=255,b=255,a=255} }
	font_stack = { "DermaDefault" }
	bold_stack = { false }
	italic_stack = { false }
	underline_stack = { false }
	strike_stack = { false }
	size_stack = { false }
	href_stack = { false }
	blocks = {}

	if (not string.find(ml, "<", 1, true)) then
		ml = ml .. "<nop>"
	end

	-- Walk tags explicitly. The old gsub dropped any text that contained a raw ">"
	-- unless that text sat directly beside a tag, so "Q > items" vanished.
	local i = 1
	local len = #ml

	while (i <= len) do
		local lt = string.find(ml, "<", i, true)

		if (!lt) then
			CheckTextOrTag(string.sub(ml, i))
			break
		end

		if (lt > i) then
			CheckTextOrTag(string.sub(ml, i, lt - 1))
		end

		local gt = string.find(ml, ">", lt + 1, true)

		if (!gt) then
			CheckTextOrTag(string.gsub(string.sub(ml, lt), "<", "&lt;"))
			break
		end

		local tag = string.sub(ml, lt, gt)

		if (ix.markup.IsValidTag(tag)) then
			CheckTextOrTag(tag)
			i = gt + 1
		else
			-- Keep the bracket as text and rescan, so "Q > items" is not a tag.
			CheckTextOrTag("&lt;")
			i = lt + 1
		end
	end

	local xOffset = 0
	local yOffset = 0
	local xSize = 0
	local xMax = 0
	local thisMaxY = 0
	local new_block_list = {}
	local ymaxes = {}
	local texOffset = 0

	local lineHeight = 0
	for i = 1, #blocks do
		local block = blocks[i]

		if (block.text) then
			-- Final safety: never SetFont an OS family name.
			if (!IsRegisteredFontName(block.font)) then
				block.font = ix.markup.ResolveFont(block.font, nil, false, false)
			end

			surface.SetFont(block.font)

			local thisY = 0
			local curString = ""
			block.text = string.gsub(block.text, "&gt;", ">")
			block.text = string.gsub(block.text, "&lt;", "<")
			block.text = string.gsub(block.text, "&amp;", "&")

			for j=1,string.utf8len(block.text) do
				local ch = string.utf8sub(block.text,j,j)

				if (ch == "\n") then
					if (thisY == 0) then
						thisY = lineHeight + texOffset;
						thisMaxY = lineHeight + texOffset;
					else
						lineHeight = thisY + texOffset
					end

					if (string.utf8len(curString) > 0) then
						local x1,y1 = surface.GetTextSize(curString)

						local new_block = {}
						new_block.text = curString
						new_block.font = block.font
						new_block.colour = block.colour
						new_block.underline = block.underline
						new_block.strike = block.strike
						new_block.href = block.href
						new_block.thisY = thisY
						new_block.thisX = x1
						new_block.offset = {}
						new_block.offset.x = xOffset
						new_block.offset.y = yOffset
						table.insert(new_block_list, new_block)
						if (xOffset + x1 > xMax) then
							xMax = xOffset + x1
						end
					end

					xOffset = 0
					xSize = 0
					yOffset = yOffset + thisMaxY;
					thisY = 0
					curString = ""
					thisMaxY = 0
				elseif (ch == "\t") then

					if (string.utf8len(curString) > 0) then
						local x1,y1 = surface.GetTextSize(curString)

						local new_block = {}
						new_block.text = curString
						new_block.font = block.font
						new_block.colour = block.colour
						new_block.underline = block.underline
						new_block.strike = block.strike
						new_block.href = block.href
						new_block.thisY = thisY
						new_block.thisX = x1
						new_block.offset = {}
						new_block.offset.x = xOffset
						new_block.offset.y = yOffset
						table.insert(new_block_list, new_block)
						if (xOffset + x1 > xMax) then
							xMax = xOffset + x1
						end
					end

					local xOldSize = xSize
					xSize = 0
					curString = ""
					local xOldOffset = xOffset
					xOffset = math.ceil( (xOffset + xOldSize) / 50 ) * 50

					if (xOffset == xOldOffset) then
						xOffset = xOffset + 50
					end
				else
					local x,y = surface.GetTextSize(ch)

					if (x == nil) then return end

					if (maxwidth and maxwidth > x) then
						if (xOffset + xSize + x >= maxwidth) then

							-- need to: find the previous space in the curString
							--          if we can't find one, take off the last character
							--          and add a -. add the character to ch
							--          and insert as a new block, incrementing the y etc

							local lastSpacePos = string.utf8len(curString)
							for k=1,string.utf8len(curString) do
								local chspace = string.utf8sub(curString,k,k)
								if (chspace == " ") then
									lastSpacePos = k
								end
							end

							if (lastSpacePos == string.utf8len(curString)) then
								ch = string.utf8sub(curString,lastSpacePos,lastSpacePos) .. ch
								j = lastSpacePos
								curString = string.utf8sub(curString, 1, lastSpacePos-1)
							else
								ch = string.utf8sub(curString,lastSpacePos+1) .. ch
								j = lastSpacePos+1
								curString = string.utf8sub(curString, 1, lastSpacePos)
							end

							local m = 1
							while string.utf8sub(ch, m, m) == " " and m <= string.utf8len(ch) do
								m = m + 1
							end
							ch = string.utf8sub(ch, m)

							local x1,y1 = surface.GetTextSize(curString)

							if (y1 > thisMaxY) then thisMaxY = y1; ymaxes[yOffset] = thisMaxY; lineHeight = y1; end

							local new_block = {}
							new_block.text = curString
							new_block.font = block.font
							new_block.colour = block.colour
							new_block.underline = block.underline
							new_block.strike = block.strike
							new_block.href = block.href
							new_block.thisY = thisY
							new_block.thisX = x1
							new_block.offset = {}
							new_block.offset.x = xOffset
							new_block.offset.y = yOffset
							table.insert(new_block_list, new_block)

							if (xOffset + x1 > xMax) then
								xMax = xOffset + x1
							end

							xOffset = 0
							xSize = 0
							x,y = surface.GetTextSize(ch)
							yOffset = yOffset + thisMaxY;
							thisY = 0
							curString = ""
							thisMaxY = 0
						end
					end

					curString = curString .. ch

					thisY = y
					xSize = xSize + x

					if (y > thisMaxY) then thisMaxY = y; ymaxes[yOffset] = thisMaxY; lineHeight = y; end
				end
			end

			if (string.utf8len(curString) > 0) then

				local x1,y1 = surface.GetTextSize(curString)

				local new_block = {}
				new_block.text = curString
				new_block.font = block.font
				new_block.colour = block.colour
				new_block.underline = block.underline
				new_block.strike = block.strike
				new_block.href = block.href
				new_block.thisY = thisY
				new_block.thisX = x1
				new_block.offset = {}
				new_block.offset.x = xOffset
				new_block.offset.y = yOffset
				table.insert(new_block_list, new_block)

				lineHeight = thisY

				if (xOffset + x1 > xMax) then
					xMax = xOffset + x1
				end
				xOffset = xOffset + x1
			end
			xSize = 0
		elseif (block.texture) then
			local newBlock = table.Copy(block)
				newBlock.colour = block.colour or {r = 255, g = 255, b = 255, a = 255}
				newBlock.thisX = block.w
				newBlock.thisY = block.h
				newBlock.offset = {
					x = xOffset,
					y = 0
				}

			table.insert(new_block_list, newBlock)
			xOffset = xOffset + block.w + 1
			texOffset = block.h / 2
		end
	end

	local totalHeight = 0
	for i = 1, #new_block_list do
		local block = new_block_list[i]
		block.height = ymaxes[block.offset.y]

		if (block.texture) then
			block.offset.y = ymaxes[0] * 0.5 - block.h * 0.5
		end

		if (block.height and block.offset.y + block.height > totalHeight) then
			totalHeight = block.offset.y + block.height
		end
	end

	local newObject = MarkupObject:create()
	newObject.totalHeight = totalHeight
	newObject.totalWidth = xMax
	newObject.blocks = new_block_list
	return newObject
end
