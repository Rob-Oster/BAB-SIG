--[[--
Chat formatting helpers for the Helix chatbox.
Allows inline markup tags in messages and provides toolbar insert helpers.
]]

ix.chat = ix.chat or {}
ix.chat.format = ix.chat.format or {}

--- Default format toolbar buttons (id order = default order).
-- `open`/`close` are markup wrappers. Buttons with `prompt` ask for a value first.
ix.chat.format.buttons = {
	{id = "bold", label = "B", tip = "Bold", open = "<b>", close = "</b>"},
	{id = "italic", label = "I", tip = "Italic", open = "<i>", close = "</i>"},
	{id = "underline", label = "U", tip = "Underline", open = "<u>", close = "</u>"},
	{id = "strike", label = "S", tip = "Strikethrough", open = "<s>", close = "</s>"},
	{id = "color", label = "A", tip = "Color", open = "<color=%s>", close = "</color>", prompt = "color"},
	{id = "size", label = "Sz", tip = "Size", open = "<size=%s>", close = "", prompt = "size"},
	{id = "font", label = "F", tip = "Font", open = "<font=%s>", close = "</font>", prompt = "font"},
	{id = "link", label = "URL", tip = "Hyperlink", open = "<a=%s>", close = "</a>", prompt = "url"},
}

local ALLOWED_TAGS = {
	b = true, bold = true,
	i = true, italic = true,
	u = true, underline = true,
	s = true, strike = true, strikethrough = true,
	color = true, colour = true,
	font = true, face = true,
	size = true,
	a = true, url = true, link = true,
	img = true,
	nop = true,
}

--- Returns the player's preferred toolbar button list (enabled + order).
-- @realm client
-- @treturn table list of button defs
function ix.chat.format.GetToolbarButtons()
	local saved = util.JSONToTable(ix.option.Get("chatFormatButtons", "") or "")
	local byID = {}

	for _, def in ipairs(ix.chat.format.buttons) do
		byID[def.id] = def
	end

	local result = {}

	if (istable(saved) and #saved > 0) then
		for _, entry in ipairs(saved) do
			local id = istable(entry) and entry.id or entry
			local enabled = true

			if (istable(entry) and entry.enabled == false) then
				enabled = false
			end

			if (byID[id]) then
				if (enabled) then
					result[#result + 1] = byID[id]
				end

				byID[id] = nil
			end
		end
	end

	-- Append any new/unknown defaults that weren't in the saved list.
	for _, def in ipairs(ix.chat.format.buttons) do
		if (byID[def.id]) then
			result[#result + 1] = def
		end
	end

	return result
end

--- Serializes toolbar config for ix.option.
-- @realm client
-- @tparam table entries {{id=, enabled=}, ...}
function ix.chat.format.SaveToolbarButtons(entries)
	ix.option.Set("chatFormatButtons", util.TableToJSON(entries or {}))
end

local function EscapePlain(text)
	return tostring(text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
end

--- True when `tag` (including brackets) is real chat formatting, not a stray bracket.
-- @realm client
-- @string tag
-- @treturn bool
function ix.chat.format.IsValidTag(tag)
	if (ix.markup and ix.markup.IsValidTag) then
		return ix.markup.IsValidTag(tag)
	end

	local name = tostring(tag or ""):match("^</?([%a]+)")
	local bare = name and string.lower(name) or ""

	return ALLOWED_TAGS[bare] == true
end

--- Allows real formatting tags through. Every other < or > is escaped so
-- phrases like "Q > items > armor" are not parsed as markup.
-- @realm client
-- @string text
-- @treturn string
function ix.chat.format.Sanitize(text)
	text = tostring(text or "")

	local out = {}
	local i = 1
	local len = #text

	while (i <= len) do
		local special = text:find("[<>]", i)

		if (!special) then
			out[#out + 1] = text:sub(i)
			break
		end

		if (special > i) then
			out[#out + 1] = text:sub(i, special - 1)
		end

		local ch = text:sub(special, special)

		if (ch == ">") then
			out[#out + 1] = "&gt;"
			i = special + 1
		else
			local close = text:find(">", special + 1, true)

			if (close) then
				local tag = text:sub(special, close)

				if (ix.chat.format.IsValidTag(tag)) then
					out[#out + 1] = tag
					i = close + 1
				else
					out[#out + 1] = "&lt;"
					i = special + 1
				end
			else
				out[#out + 1] = "&lt;"
				i = special + 1
			end
		end
	end

	return table.concat(out)
end

local function faceKey(name)
	return tostring(name or ""):lower():gsub("%.[ot]tf$", ""):gsub("[^%w]", "")
end

--- Clientside filters for received chat: foreign fonts, blocklist, size clamps.
-- Call when building history lines (not compose live preview).
-- @realm client
-- @string text
-- @treturn string
function ix.chat.format.ApplyViewerAccessibility(text)
	text = tostring(text or "")

	local minSize, maxSize = 15, 45

	if (ix.accessibility and ix.accessibility.GetChatSizeClamp) then
		minSize, maxSize = ix.accessibility.GetChatSizeClamp()
	end

	text = text:gsub("<size=(%d+%.?%d*)>", function(n)
		local value = math.Clamp(math.floor(tonumber(n) or minSize), minSize, maxSize)

		return "<size=" .. value .. ">"
	end)

	local ignoreForeign = ix.option and ix.option.Get("chatIgnoreForeignFonts", false)
	local blocked = (ix.accessibility and ix.accessibility.GetBlockedFontSet)
		and ix.accessibility.GetBlockedFontSet() or {}

	local function rewriteFontFace(face)
		face = tostring(face or ""):Trim()
		face = face:gsub("^[\"']", ""):gsub("[\"']$", "")

		if (face == "") then
			return "ixChatFont"
		end

		if (ix.accessibility and ix.accessibility.IsHelixMarkupFont
		and ix.accessibility.IsHelixMarkupFont(face)) then
			return face
		end

		if (ignoreForeign) then
			return "ixChatFont"
		end

		if (blocked[faceKey(face)]) then
			return "ixChatFont"
		end

		return face
	end

	text = text:gsub("<font=([^>]+)>", function(face)
		return "<font=" .. rewriteFontFace(face) .. ">"
	end)

	text = text:gsub("<face=([^>]+)>", function(face)
		return "<font=" .. rewriteFontFace(face) .. ">"
	end)

	return text
end

local LIVE_TAG_COLOR = "<color=80,220,100>"

-- Fullwidth brackets look like <tag> but never re-enter the markup parser
-- (ASCII &lt; unescapes back into real tags during markup layout).
local function TagLabel(tag)
	return tostring(tag):gsub("<", "＜"):gsub(">", "＞")
end

-- Zero-width space used to locate a caret inside a full live-preview parse.
-- Use an explicit UTF-8 sequence — utf8.char is not always available in GMod.
ix.chat.format.CARET_MARK = (utf8 and utf8.char and utf8.char(0x200B)) or "\226\128\139"

--- Builds live-preview markup plus raw→live and raw→display caret maps.
-- rawToDisplay[n] = number of *visible* glyphs before raw caret n (for layout cache).
-- @realm client
-- @string text
-- @bool[opt] bShowTags
-- @treturn string live markup
-- @treturn table rawToLive
-- @treturn table rawToDisplay
function ix.chat.format.BuildLivePreviewEx(text, bShowTags)
	text = tostring(text or "")

	if (bShowTags == nil) then
		bShowTags = ix.option.Get("chatShowFormatting", false)
	end

	local out = {}
	local liveLen = 0
	local displayCount = 0
	local rawToLive = {[0] = 0}
	local rawToDisplay = {[0] = 0}
	local rawCaret = 0

	local function append(s)
		s = tostring(s or "")

		if (s == "") then
			return
		end

		out[#out + 1] = s
		liveLen = liveLen + #s
	end

	local function advanceRaw(livePos, displayPos)
		rawCaret = rawCaret + 1
		rawToLive[rawCaret] = livePos
		rawToDisplay[rawCaret] = displayPos
	end

	local function appendPlain(slice)
		slice = tostring(slice or "")
		local n = slice:utf8len()

		for i = 1, n do
			append(EscapePlain(slice:utf8sub(i, i)))
			displayCount = displayCount + 1
			advanceRaw(liveLen, displayCount)
		end
	end

	local function mapTagCarets(tagLen, livePos, displayPos)
		for _ = 1, tagLen do
			advanceRaw(livePos, displayPos)
		end
	end

	local pos = 1
	local len = #text

	while (pos <= len) do
		local open = text:find("<", pos, true)

		if (!open) then
			appendPlain(text:sub(pos))
			break
		end

		if (open > pos) then
			appendPlain(text:sub(pos, open - 1))
		end

		local close = text:find(">", open + 1, true)

		if (!close) then
			appendPlain(text:sub(open))
			break
		end

		local tag = text:sub(open, close)
		local tagLen = tag:utf8len()
		local bClosing = tag:sub(2, 2) == "/"

		if (ix.chat.format.IsValidTag(tag)) then
			if (bShowTags) then
				local label = TagLabel(tag)
				local labelLen = label:utf8len()
				local defaultSize = ix.chat.format.GetDefaultSize()
				local visible = "<size=" .. defaultSize .. ">"
					.. LIVE_TAG_COLOR
					.. EscapePlain(label)
					.. "</color></size>"

				local displayBefore = displayCount

				if (bClosing) then
					append(tag)
					append(visible)
				else
					append(visible)
					append(tag)
				end

				displayCount = displayCount + labelLen
				local displayAfter = displayCount

				-- Spread raw tag carets along the visible label so mid-bracket
				-- clicks / arrows show the caret between ＜…＞, not only at the ends.
				for i = 1, tagLen do
					local disp

					if (labelLen <= 0 or tagLen <= 0) then
						disp = displayBefore
					else
						disp = displayBefore + math.floor((i / tagLen) * labelLen + 0.5)
					end

					advanceRaw(liveLen, math.Clamp(disp, displayBefore, displayAfter))
				end
			else
				local before = liveLen
				append(tag)
				-- Hidden control tags have zero visual width.
				mapTagCarets(tagLen, before, displayCount)
			end
		else
			appendPlain(tag)
		end

		pos = close + 1
	end

	return table.concat(out), rawToLive, rawToDisplay
end

--- Returns utf8 caret ranges {start, end} for each complete allowed tag.
-- start = caret index before the tag, end = caret index after it.
-- @realm client
-- @string text
-- @treturn table
function ix.chat.format.GetTagCaretRanges(text)
	text = tostring(text or "")
	local ranges = {}
	local pos = 1
	local len = #text

	while (pos <= len) do
		local open = text:find("<", pos, true)

		if (!open) then
			break
		end

		local close = text:find(">", open + 1, true)

		if (!close) then
			break
		end

		local tag = text:sub(open, close)

		if (ix.chat.format.IsValidTag(tag)) then
			local tagStart = text:sub(1, open - 1):utf8len()
			local tagEnd = text:sub(1, close):utf8len()
			ranges[#ranges + 1] = {tagStart, tagEnd}
		end

		pos = close + 1
	end

	return ranges
end

--- If caret sits inside a raw tag, snap it to the nearer edge (or preferEnd).
-- @realm client
-- @string text
-- @number caret
-- @bool[opt] preferEnd
-- @treturn number
function ix.chat.format.SnapCaretOutOfTag(text, caret, preferEnd)
	caret = math.floor(caret or 0)

	for _, range in ipairs(ix.chat.format.GetTagCaretRanges(text)) do
		local tagStart, tagEnd = range[1], range[2]

		if (caret > tagStart and caret < tagEnd) then
			if (preferEnd == true) then
				return tagEnd
			elseif (preferEnd == false) then
				return tagStart
			end

			-- Nearer edge by raw index distance.
			if ((caret - tagStart) <= (tagEnd - caret)) then
				return tagStart
			end

			return tagEnd
		end
	end

	return caret
end

--- Builds markup for the live entry preview.
-- @realm client
-- @string text
-- @bool[opt] bShowTags override for ix.option chatShowFormatting
-- @treturn string
function ix.chat.format.BuildLivePreview(text, bShowTags)
	return (ix.chat.format.BuildLivePreviewEx(text, bShowTags))
end

--- Builds caret x/y/h from the *same* unmarked markup used to draw the entry.
-- Positions are anchored to each block's laid-out thisX (drawn width), not a fresh
-- GetTextSize pass that can disagree with the font state used during Parse.
-- @realm client
-- @tparam table markup from ix.markup.Parse of the live string
-- @tparam table rawToDisplay raw caret → visible glyph count
-- @tparam table carets
-- @treturn table map caretIndex → {x,y,ch,lineH}
function ix.chat.format.BuildLiveCaretCache(markup, rawToDisplay, carets)
	rawToDisplay = rawToDisplay or {[0] = 0}
	carets = carets or {0}

	-- displayPos[n] = metrics AFTER n visible glyphs (n = 0 is origin).
	local displayPos = {
		[0] = {x = 0, y = 0, ch = 16, lineH = 16}
	}
	local glyph = 0

	if (markup and markup.blocks) then
		for _, blk in ipairs(markup.blocks) do
			if (blk.text and blk.text != "") then
				surface.SetFont(blk.font or "ixChatFont")

				local text = blk.text
				local len = string.utf8len(text)
				local _, glyphH = surface.GetTextSize("H")
				local ch = math.max(glyphH or 0, blk.thisY or 0, 8)
				local lineH = math.max(blk.height or 0, ch)
				local cy = (blk.offset and blk.offset.y) or 0
				local baseX = (blk.offset and blk.offset.x) or 0
				local targetW = blk.thisX

				if (!targetW) then
					targetW = surface.GetTextSize(text)
				end

				-- Relative prefix weights scaled onto thisX so the caret always
				-- sits on the same edge the markup actually drew.
				local prefixW = {[0] = 0}
				local measured = 0

				for i = 1, len do
					measured = select(1, surface.GetTextSize(string.utf8sub(text, 1, i))) or 0
					prefixW[i] = measured
				end

				for i = 1, len do
					glyph = glyph + 1
					local frac = (measured > 0) and (prefixW[i] / measured) or (i / len)
					displayPos[glyph] = {
						x = baseX + targetW * frac,
						y = cy,
						ch = ch,
						lineH = lineH
					}
				end
			elseif (blk.texture) then
				-- Treat images as one advance so indexes stay aligned if used later.
				glyph = glyph + 1
				displayPos[glyph] = {
					x = ((blk.offset and blk.offset.x) or 0) + (blk.w or blk.thisX or 0),
					y = (blk.offset and blk.offset.y) or 0,
					ch = blk.h or 16,
					lineH = blk.h or 16
				}
			end
		end
	end

	local cache = {}

	for _, caret in ipairs(carets) do
		local d = rawToDisplay[caret]

		if (d == nil) then
			d = math.Clamp(caret or 0, 0, glyph)
		else
			d = math.Clamp(d, 0, glyph)
		end

		local pos = displayPos[d] or displayPos[0]
		cache[caret] = {
			x = pos.x,
			y = pos.y,
			ch = pos.ch,
			lineH = pos.lineH
		}
	end

	return cache
end

--- Pulls trailing quotes/punctuation outside hyperlink tags.
-- Fixes `says "<a=url>text"</a>` / `<a=url>text"</a>` capturing the closing `"`.
-- @realm client
-- @string text
-- @treturn string
function ix.chat.format.FixLinkPunctuation(text)
	text = tostring(text or "")

	-- Move leading/trailing quotes & punctuation out of the link so
	-- says "<a=url>text"</a> / <a=url>"text"</a> don't paint the " as a hyperlink.
	text = text:gsub("(<a[^>]*>)([\"'%.%,%!%?%;%:]+)(.-)(</a>)", "%2%1%3%4")
	text = text:gsub("(<a[^>]*>)(.-)([\"'%.%,%!%?%;%:]+)(</a>)", "%1%2%4%3")

	return text
end

--- Default chat pixel size (matches ixChatFont creation in cl_hooks).
-- @realm client
-- @treturn number
function ix.chat.format.GetDefaultSize()
	if (ix.accessibility and ix.accessibility.GetChatFontPixelSize) then
		return ix.accessibility.GetChatFontPixelSize()
	end

	local scale = ix.option.Get("chatFontScale", 1) or 1

	return math.max(1, math.floor(math.max(ScreenScale(7), 17) * scale + 0.5))
end

--- Hoists the first <size=N> to the start of the line (name + body).
-- Size is open-ended; no closing tag is required.
-- @realm client
-- @string text
-- @treturn string
function ix.chat.format.HoistMessageSize(text)
	text = tostring(text or "")
	local size

	text:gsub("<size=(%d+)>", function(n)
		if (!size) then
			size = n
		end
	end)

	if (!size) then
		return text
	end

	local minSize, maxSize = 15, 45

	if (ix.accessibility and ix.accessibility.GetChatSizeClamp) then
		minSize, maxSize = ix.accessibility.GetChatSizeClamp()
	end

	size = tostring(math.Clamp(math.floor(tonumber(size) or minSize), minSize, maxSize))

	text = text:gsub("</?size=?[^>]*>", "")

	return "<size=" .. size .. ">" .. text
end

-- Tag families that can be closed on a second button press (no selection).
local TOGGLE_CLOSE = {
	bold = {names = {b = true, bold = true}, closeTag = "</b>"},
	italic = {names = {i = true, italic = true}, closeTag = "</i>"},
	underline = {names = {u = true, underline = true}, closeTag = "</u>"},
	strike = {names = {s = true, strike = true, strikethrough = true}, closeTag = "</s>"},
	color = {names = {color = true, colour = true}, closeTag = "</color>"},
	font = {names = {font = true, face = true}, closeTag = "</font>"},
	link = {names = {a = true, url = true, link = true}, closeTag = "</a>"},
}

--- Captures caret + selection before focus moves to a toolbar button / picker.
-- @realm client
-- @tparam Panel entry
function ix.chat.format.CaptureSelection(entry)
	if (!IsValid(entry)) then
		return
	end

	-- Prefer the last focused caret; GetCaretPos after focus loss is often 0.
	entry._fmtCaret = entry._fmtCaret or entry:GetCaretPos() or 0

	if (entry:HasFocus()) then
		entry._fmtCaret = entry:GetCaretPos() or entry._fmtCaret
	end

	local startPos, endPos

	if (entry:HasFocus() and entry.GetSelectedTextRange) then
		startPos, endPos = entry:GetSelectedTextRange()
	elseif (entry._fmtSelStart and entry._fmtSelEnd and entry._fmtSelStart != entry._fmtSelEnd) then
		startPos, endPos = entry._fmtSelStart, entry._fmtSelEnd
	end

	if (startPos and endPos and startPos != endPos) then
		if (startPos > endPos) then
			startPos, endPos = endPos, startPos
		end

		-- Ignore "select everything" ghosts from focus loss — treat as caret insert.
		local textLen = (entry:GetText() or ""):utf8len()

		if (startPos <= 0 and endPos >= textLen and textLen > 0 and !entry:HasFocus()) then
			entry._fmtSelStart = nil
			entry._fmtSelEnd = nil
			return
		end

		entry._fmtSelStart = startPos
		entry._fmtSelEnd = endPos
		return
	end

	entry._fmtSelStart = nil
	entry._fmtSelEnd = nil
end

--- True when an open format tag before the caret still needs its closer.
-- @realm client
function ix.chat.format.HasUnclosedAtCaret(text, caret, defId)
	local info = TOGGLE_CLOSE[defId]

	if (!info) then
		return false
	end

	local before = tostring(text or ""):utf8sub(1, caret or 0)
	local opens, closes = 0, 0
	local pos = 1

	while (pos <= #before) do
		local open = before:find("<", pos, true)

		if (!open) then
			break
		end

		local close = before:find(">", open + 1, true)

		if (!close) then
			break
		end

		local tag = before:sub(open, close)

		if (ix.chat.format.IsValidTag(tag)) then
			local slash, name = tag:match("^<(/?)([%a]+)")

			if (name and info.names[string.lower(name)]) then
				if (slash == "/") then
					closes = closes + 1
				else
					opens = opens + 1
				end
			end
		end

		pos = close + 1
	end

	return opens > closes
end

local function CommitEntryText(entry, newText, caretPos)
	local maxLength = ix.config.Get("chatMax", 600)

	if (newText:utf8len() > maxLength) then
		surface.PlaySound("common/talk.wav")
		return false
	end

	entry:SetText(newText)
	entry:SetCaretPos(caretPos or newText:utf8len())
	entry._fmtSelStart = nil
	entry._fmtSelEnd = nil
	entry._fmtCaret = caretPos or newText:utf8len()

	if (entry.InvalidateLiveMarkup) then
		entry:InvalidateLiveMarkup()
	end

	entry:OnValueChange(newText)
	entry:RequestFocus()
	return true
end

--- Inserts a raw string at the captured caret (no wrap).
-- @realm client
function ix.chat.format.InsertAtCaret(entry, snippet)
	if (!IsValid(entry) or !isstring(snippet) or snippet == "") then
		return
	end

	ix.chat.format.CaptureSelection(entry)

	local text = entry:GetText() or ""
	local caret = entry._fmtCaret or entry:GetCaretPos() or 0
	local before = text:utf8sub(1, caret)
	local after = text:utf8sub(caret + 1)

	CommitEntryText(entry, before .. snippet .. after, (before .. snippet):utf8len())
end

--- Wraps a real highlight, or starts formatting at the caret (open tag only).
-- @realm client
-- @tparam Panel entry
-- @string openTag
-- @string closeTag
-- @string[opt] defId button id for toggle-close behaviour
function ix.chat.format.WrapSelection(entry, openTag, closeTag, defId)
	if (!IsValid(entry)) then
		return
	end

	ix.chat.format.CaptureSelection(entry)

	local text = entry:GetText() or ""
	local caret = entry._fmtCaret or entry:GetCaretPos() or 0
	local startPos, endPos = entry._fmtSelStart, entry._fmtSelEnd
	local hasSelection = startPos and endPos and startPos != endPos

	if (hasSelection and startPos > endPos) then
		startPos, endPos = endPos, startPos
	end

	-- Second press with no selection: close the active span at the caret.
	if (!hasSelection and defId and ix.chat.format.HasUnclosedAtCaret(text, caret, defId)) then
		local info = TOGGLE_CLOSE[defId]

		if (info) then
			ix.chat.format.InsertAtCaret(entry, info.closeTag)
			return
		end
	end

	if (hasSelection) then
		local before = text:utf8sub(1, startPos)
		local selected = text:utf8sub(startPos + 1, endPos)
		local after = text:utf8sub(endPos + 1)
		local newText = before .. openTag .. selected .. (closeTag or "") .. after

		CommitEntryText(entry, newText, (before .. openTag .. selected):utf8len())
		return
	end

	-- No selection: start formatting from the caret (open tag only — keep typing).
	ix.chat.format.InsertAtCaret(entry, openTag)
end

--- Applies a format button to an entry, prompting when needed.
-- @realm client
-- @tparam Panel entry
-- @tparam table def button definition
-- @tparam[opt] Panel parent parent for Derma_StringRequest
function ix.chat.format.ApplyButton(entry, def, parent)
	if (!def or !IsValid(entry)) then
		return
	end

	ix.chat.format.CaptureSelection(entry)

	local text = entry:GetText() or ""
	local caret = entry._fmtCaret or entry:GetCaretPos() or 0
	local hasSelection = entry._fmtSelStart and entry._fmtSelEnd and entry._fmtSelStart != entry._fmtSelEnd

	-- Second click closes an open span (URL, bold, font, …) without prompting.
	if (!hasSelection and TOGGLE_CLOSE[def.id] and ix.chat.format.HasUnclosedAtCaret(text, caret, def.id)) then
		ix.chat.format.InsertAtCaret(entry, TOGGLE_CLOSE[def.id].closeTag)
		return
	end

	local function finish(value)
		local open = def.open
		local close = def.close or ""

		if (def.prompt) then
			open = string.format(def.open, value)
		end

		ix.chat.format.WrapSelection(entry, open, close, def.id)
	end

	if (!def.prompt) then
		finish()
		return
	end

	if (def.prompt == "font") then
		if (IsValid(ix.gui.chatFontPicker)) then
			ix.gui.chatFontPicker:Remove()
		end

		-- Freeze caret/selection for when the picker returns.
		local frozenCaret = entry._fmtCaret
		local frozenStart, frozenEnd = entry._fmtSelStart, entry._fmtSelEnd

		local picker = vgui.Create("ixChatboxFontPicker")
		picker.OnFontSelected = function(_, face)
			if (!IsValid(entry) or !isstring(face) or face == "") then
				return
			end

			entry._fmtCaret = frozenCaret
			entry._fmtSelStart = frozenStart
			entry._fmtSelEnd = frozenEnd
			finish(face)
			entry:RequestFocus()
		end

		return
	end

	-- Size applies to the whole line; a bare <size=N> anywhere is enough.
	if (def.prompt == "size") then
		local defaultSize = tostring(ix.chat.format.GetDefaultSize())

		Derma_StringRequest(L("chatFormatSize") or "Message Size", "Pixel size for the entire line (name included):", defaultSize, function(value)
			local size = math.Clamp(math.floor(tonumber(value) or 0), 8, 72)

			if (size < 8 or !IsValid(entry)) then
				return
			end

			local cur = entry:GetText() or ""
			cur = cur:gsub("</?size=?[^>]*>", "")
			local newText = string.format("<size=%d>%s", size, cur)

			CommitEntryText(entry, newText, newText:utf8len())
		end)

		return
	end

	local title = def.tip or def.id
	local default = ""

	if (def.prompt == "color") then
		default = "#ff3333"
	elseif (def.prompt == "url") then
		default = "https://"
	end

	local frozenCaret = entry._fmtCaret
	local frozenStart, frozenEnd = entry._fmtSelStart, entry._fmtSelEnd

	Derma_StringRequest(title, "Enter " .. def.prompt .. ":", default, function(value)
		if (!isstring(value) or value:Trim() == "" or !IsValid(entry)) then
			return
		end

		entry._fmtCaret = frozenCaret
		entry._fmtSelStart = frozenStart
		entry._fmtSelEnd = frozenEnd
		finish(value:Trim())
	end)
end
