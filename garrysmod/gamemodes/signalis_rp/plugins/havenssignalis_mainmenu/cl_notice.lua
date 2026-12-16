--[[
	Signalis dialogue-box notices for the character menu.
	Painted into the backdrop / load RTs (under scanlines + barrel), not as Helix VGUI.
]]

ix.signalisMenuFX = ix.signalisMenuFX or {}

-- Signalis dialogue chrome: phosphor white on near-black charcoal (not pure #000).
local WHITE = Color(248, 248, 244)
local PANEL = Color(22, 22, 24)

local NOTICE_DURATION = 7.0
local FADE_IN = 0.2
local FADE_OUT = 0.75

local fontsReady = false
local fontSizeToken = 0

local function EnsureFonts()
	local token = ScrH()

	if (fontsReady and fontSizeToken == token) then
		return
	end

	fontsReady = true
	fontSizeToken = token

	-- Blocky terminal face; Signalis dialogue is a modified pixel mono.
	surface.CreateFont("ixSignalisNotice", {
		font = "Courier New",
		size = math.max(13, ScreenScale(6.5)),
		weight = 400,
		antialias = false,
		extended = true,
	})
end

local function TextToChars(text)
	local chars = {}
	text = tostring(text or "")

	if (utf8 and utf8.codes) then
		for _, code in utf8.codes(text) do
			chars[#chars + 1] = utf8.char(code)
		end
	else
		for i = 1, #text do
			chars[#chars + 1] = string.sub(text, i, i)
		end
	end

	return chars
end

local function WrapTextToLines(text, font, maxW, maxLines)
	surface.SetFont(font)
	text = tostring(text or "")
	maxLines = math.max(1, maxLines or 5)

	if (select(1, surface.GetTextSize(text)) <= maxW) then
		return {text}
	end

	local chars = TextToChars(text)
	local lines = {}
	local buf = {}

	local function bufText()
		return table.concat(buf)
	end

	local function flush()
		if (#buf == 0) then
			return
		end

		lines[#lines + 1] = bufText()
		buf = {}
	end

	local function isBreakChar(ch)
		return ch == " " or ch == "-" or ch == "/" or ch == "." or ch == ","
	end

	for i = 1, #chars do
		buf[#buf + 1] = chars[i]

		local candidate = bufText()
		local tw = select(1, surface.GetTextSize(candidate))

		if (tw > maxW) then
			buf[#buf] = nil

			if (#buf == 0) then
				lines[#lines + 1] = chars[i]
			else
				flush()
				buf[1] = chars[i]
			end

			if (#lines >= maxLines) then
				local last = lines[maxLines] or ""

				if (#last > 1) then
					lines[maxLines] = string.sub(last, 1, math.max(1, #last - 1)) .. "…"
				end

				return lines
			end
		elseif (isBreakChar(chars[i]) and i < #chars) then
			-- keep soft break opportunity in buffer
		end
	end

	flush()

	if (#lines == 0) then
		return {text}
	end

	if (#lines > maxLines) then
		local trimmed = {}

		for i = 1, maxLines do
			trimmed[i] = lines[i]
		end

		trimmed[maxLines] = trimmed[maxLines] .. "…"
		return trimmed
	end

	return lines
end

local function NoticeAlpha(notice)
	local elapsed = CurTime() - (notice.start or 0)
	local duration = notice.duration or NOTICE_DURATION

	if (elapsed < 0) then
		return 0
	end

	if (elapsed >= duration) then
		return 0
	end

	if (elapsed < FADE_IN) then
		return elapsed / FADE_IN
	end

	local remaining = duration - elapsed

	if (remaining < FADE_OUT) then
		return remaining / FADE_OUT
	end

	return 1
end

-- Signalis dialogue frame: white rails sit OUTSIDE the charcoal fill.
-- Top + bottom rails only, wrapping ~8% of box height down/up the outer sides.
-- Shared by menu notices + HUD tooltips.
function ix.signalisMenuFX.GetDialogueFrameThickness()
	return math.max(2, math.floor(ScreenScale(1.0)))
end

function ix.signalisMenuFX.DrawDialogueFrame(x, y, w, h, alpha)
	alpha = alpha or 255

	local thick = ix.signalisMenuFX.GetDialogueFrameThickness()
	local wrap = math.max(thick * 2, math.floor(h * 0.08))
	local ox, oy = x - thick, y - thick
	local ow, oh = w + thick * 2, h + thick * 2
	local leg = thick + wrap

	-- Single stroke — a soft under-pass reads as double thickness on CRT.
	surface.SetDrawColor(WHITE.r, WHITE.g, WHITE.b, math.floor(alpha * 0.95))
	surface.DrawRect(ox, oy, ow, thick)
	surface.DrawRect(ox, oy, thick, leg)
	surface.DrawRect(ox + ow - thick, oy, thick, leg)
	surface.DrawRect(ox, oy + oh - thick, ow, thick)
	surface.DrawRect(ox, oy + oh - leg, thick, leg)
	surface.DrawRect(ox + ow - thick, oy + oh - leg, thick, leg)

	return thick
end

function ix.signalisMenuFX.GetDialogueColors()
	return WHITE, PANEL
end

local function DrawSignalisFrame(x, y, w, h, alpha)
	ix.signalisMenuFX.DrawDialogueFrame(x, y, w, h, alpha)
end

--- Queue a Signalis dialogue notice (baked into menu RTs).
-- @realm client
function ix.signalisMenuFX.ShowNotice(noticeType, text, duration)
	text = tostring(text or "")

	if (text == "") then
		return
	end

	ix.signalisMenuFX.notice = {
		type = tonumber(noticeType) or 1,
		text = text,
		start = CurTime(),
		duration = math.max(3, tonumber(duration) or NOTICE_DURATION),
	}

	-- Soft CRT hiccup on errors so the box feels wired into the display.
	if ((tonumber(noticeType) or 1) >= 3) then
		ix.signalisMenuFX.glitchUntil = math.max(ix.signalisMenuFX.glitchUntil or 0, CurTime() + 0.22)
	end
end

--- Clear the active Signalis notice.
-- @realm client
function ix.signalisMenuFX.HideNotice()
	ix.signalisMenuFX.notice = nil
end

--- Draw the active notice into a menu RT (call before scanlines).
-- @realm client
function ix.signalisMenuFX.PaintNotice(width, height)
	local notice = ix.signalisMenuFX.notice

	if (!notice) then
		return
	end

	local fade = NoticeAlpha(notice)

	if (fade <= 0.01) then
		if ((CurTime() - (notice.start or 0)) >= (notice.duration or NOTICE_DURATION)) then
			ix.signalisMenuFX.notice = nil
		end

		return
	end

	EnsureFonts()

	local font = "ixSignalisNotice"
	-- Reference box is wide and short: text hugs top-left, air under it for the chevron.
	local padX = math.max(14, math.floor(ScreenScale(9)))
	local padTop = math.max(10, math.floor(ScreenScale(6)))
	local padBottom = math.max(18, math.floor(ScreenScale(11)))
	local boxW = math.floor(math.Clamp(width * 0.58, ScreenScale(220), width * 0.78))
	local maxTextW = boxW - padX * 2
	local lines = WrapTextToLines(notice.text, font, maxTextW, 4)

	surface.SetFont(font)

	local _, fontH = surface.GetTextSize("Ay")
	local lineH = fontH + math.max(1, math.floor(ScreenScale(0.8)))
	local chevronRoom = math.max(12, math.floor(ScreenScale(8)))
	local textH = (#lines) * lineH
	local boxH = padTop + textH + chevronRoom + padBottom
	local boxX = math.floor((width - boxW) * 0.5)
	local boxY = math.floor(height * 0.16)

	local alpha = math.floor(255 * fade)

	-- Fill (charcoal, not void black)
	surface.SetDrawColor(PANEL.r, PANEL.g, PANEL.b, alpha)
	surface.DrawRect(boxX, boxY, boxW, boxH)

	DrawSignalisFrame(boxX, boxY, boxW, boxH, alpha)

	-- Body text (top-left)
	local ty = boxY + padTop

	for i = 1, #lines do
		draw.SimpleText(lines[i], font, boxX + padX, ty, Color(WHITE.r, WHITE.g, WHITE.b, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ty = ty + lineH
	end

	-- Advance chevron — small filled caret, not a heavy unicode glyph.
	local pulse = 0.5 + 0.5 * math.abs(math.sin(CurTime() * 2.8))
	local chevronA = math.floor(alpha * pulse)
	local cx = boxX + math.floor(boxW * 0.5)
	local cy = boxY + boxH - math.floor(padBottom * 0.55)
	local arm = math.max(3, math.floor(ScreenScale(2.2)))

	surface.SetDrawColor(WHITE.r, WHITE.g, WHITE.b, chevronA)
	-- Simple "v" from two 1px strokes.
	for i = 0, arm do
		surface.DrawRect(cx - i, cy - arm + i, 1, 1)
		surface.DrawRect(cx + i, cy - arm + i, 1, 1)
	end
end

--- Replace Helix notice bar with Signalis RT notices.
-- @realm client
function ix.signalisMenuFX.InstallNotice(menu)
	if (!IsValid(menu)) then
		return
	end

	if (IsValid(menu.notice)) then
		menu.notice:SetVisible(false)
		menu.notice:SetMouseInputEnabled(false)
		menu.notice.Paint = function() end
		menu.notice.Show = function() end
		menu.notice.Slide = function() end
	end

	function menu:ShowNotice(noticeType, text)
		ix.signalisMenuFX.ShowNotice(noticeType, text, NOTICE_DURATION)
	end

	function menu:HideNotice()
		ix.signalisMenuFX.HideNotice()
	end

	-- Helix re-opens the load plate on failure; keep that, then stick our notice.
	local oldFailed = menu.OnCharacterLoadFailed

	function menu:OnCharacterLoadFailed(err)
		if (IsValid(self.signalisLoad)) then
			self.signalisLoad:Open()
			self.signalisLoad:SetMouseInputEnabled(true)
		elseif (isfunction(oldFailed)) then
			oldFailed(self, err)
			ix.signalisMenuFX.ShowNotice(3, err, NOTICE_DURATION)
			return
		end

		self:ShowNotice(3, err)
	end
end
