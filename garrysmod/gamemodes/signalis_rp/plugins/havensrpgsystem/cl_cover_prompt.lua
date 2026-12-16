if (!CLIENT) then return end

-- Foundry-style cover adjudication prompts for Take Cover and Strikes.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = UI and UI.colors or {}

local coverFrame

local GRADES_TAKE = {
	{id = "lesser", label = "Lesser (+1)"},
	{id = "standard", label = "Standard (+2)"},
	{id = "greater", label = "Greater (+4)"}
}

local GRADES_STRIKE = {
	{id = "none", label = "None"},
	{id = "lesser", label = "Lesser (+1)"},
	{id = "standard", label = "Standard (+2)"},
	{id = "greater", label = "Greater (+4)"}
}

local function closeCoverPrompt()
	if (IsValid(coverFrame)) then
		coverFrame:Remove()
	end

	coverFrame = nil
end

local function measureWrappedTextHeight(text, font, maxWidth)
	text = tostring(text or "")
	surface.SetFont(font or "ixSmallFont")

	local _, lineH = surface.GetTextSize("Ay")
	lineH = math.max(14, lineH + 2)

	if (text == "" or maxWidth <= 0) then
		return lineH
	end

	local lines = 0

	for paragraph in string.gmatch(text .. "\n", "(.-)\n") do
		if (paragraph == "") then
			lines = lines + 1
		else
			local words = string.Explode(" ", paragraph)
			local line = ""

			for _, word in ipairs(words) do
				local trial = (line == "") and word or (line .. " " .. word)
				local tw = surface.GetTextSize(trial)

				if (tw > maxWidth and line != "") then
					lines = lines + 1
					line = word
				else
					line = trial
				end
			end

			if (line != "") then
				lines = lines + 1
			end
		end
	end

	return math.max(lineH, lines * lineH)
end

--- Open a cover grade picker. onPick(gradeId) ; cancel closes without calling onPick.
function rpg.OpenCoverPrompt(opts)
	opts = opts or {}
	closeCoverPrompt()

	local grades = opts.strikeMode and GRADES_STRIKE or GRADES_TAKE
	local suggest = tostring(opts.suggested or "standard")
	local bodyText = opts.body or "What cover do you most likely have?"
	local font = "ixSmallFont"

	-- Wide enough for the Cover vs Target blurb on short/wide and tall/narrow layouts.
	local frameW = math.Clamp(math.floor(ScrW() * 0.46), 380, math.min(560, ScrW() - 24))
	local contentW = frameW - 28
	local titleReserve = 52
	local bodyH = measureWrappedTextHeight(bodyText, font, contentW)
	bodyH = math.Clamp(bodyH + 8, 56, math.floor(ScrH() * 0.35))

	local gradesH = (#grades * 38) + 8
	local cancelH = 38
	local frameH = titleReserve + 8 + bodyH + 8 + gradesH + cancelH + 24
	frameH = math.Clamp(frameH, 240, math.max(280, ScrH() - 48))

	coverFrame = vgui.Create("DFrame")

	if (UI and UI.SkinFrame) then
		UI.SkinFrame(coverFrame, opts.title or "Cover", opts.subtitle or "Select cover grade")
	else
		coverFrame:SetTitle(opts.title or "Cover")
	end

	coverFrame:SetSize(frameW, frameH)
	coverFrame:Center()
	coverFrame:MakePopup()
	coverFrame:SetKeyboardInputEnabled(false)

	local body = coverFrame:Add("DLabel")
	body:Dock(TOP)
	body:DockMargin(14, titleReserve, 14, 8)
	body:SetTall(bodyH)
	body:SetWrap(true)
	body:SetAutoStretchVertical(false)
	body:SetContentAlignment(7) -- top-left
	body:SetFont(font)
	body:SetTextColor(C.text or color_white)
	body:SetText(bodyText)

	local scroll = coverFrame:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(14, 0, 14, 8)

	for _, grade in ipairs(grades) do
		local btn = scroll:Add("DButton")
		btn:Dock(TOP)
		btn:DockMargin(0, 0, 0, 6)
		btn:SetTall(32)
		btn:SetText((grade.id == suggest and "▸ " or "") .. grade.label)
		btn.DoClick = function()
			closeCoverPrompt()

			if (isfunction(opts.onPick)) then
				opts.onPick(grade.id)
			end
		end
	end

	local cancel = coverFrame:Add("DButton")
	cancel:Dock(BOTTOM)
	cancel:DockMargin(14, 0, 14, 10)
	cancel:SetTall(28)
	cancel:SetText("Cancel")
	cancel.DoClick = closeCoverPrompt

	-- Re-measure after layout in case SkinFrame / DPI changed usable width.
	timer.Simple(0, function()
		if (!IsValid(coverFrame) or !IsValid(body)) then
			return
		end

		local usable = math.max(120, coverFrame:GetWide() - 28)
		local needed = measureWrappedTextHeight(bodyText, font, usable) + 8
		needed = math.Clamp(needed, 56, math.floor(ScrH() * 0.35))

		if (math.abs(needed - body:GetTall()) >= 4) then
			local delta = needed - body:GetTall()
			body:SetTall(needed)
			coverFrame:SetTall(math.Clamp(coverFrame:GetTall() + delta, 240, math.max(280, ScrH() - 48)))
			coverFrame:Center()
		end
	end)

	return coverFrame
end

function rpg.PromptTakeCover(sendFn)
	local suggest = "standard"
	local target = LocalPlayer():GetEyeTrace().Entity

	if (rpg.SuggestCoverGrade and IsValid(target)) then
		local assist = rpg.SuggestCoverGrade(LocalPlayer(), target)

		if (assist != "none") then
			suggest = assist
		end
	end

	rpg.OpenCoverPrompt({
		title = "Take Cover",
		subtitle = "Claim your most likely cover",
		body = string.format(
			"What cover do you most likely have? (Spending the action means you have some cover.) Trace assist suggests %s.",
			rpg.CoverLabel and rpg.CoverLabel(suggest) or suggest
		),
		suggested = suggest,
		strikeMode = false,
		onPick = function(grade)
			if (isfunction(sendFn)) then
				sendFn(grade)
			end
		end
	})
end

--- Land / Fly / Swim / Climb picker for Tumble Through. Grey out modes with no speed.
function rpg.PromptTumbleMode(onPick)
	local row = nil
	local payload = rpg._combatState

	if (istable(payload) and istable(payload.combatants)) then
		local me = LocalPlayer():EntIndex()
		row = payload.combatants[me] or payload.combatants[tostring(me)]
	end

	local land = math.max(0, math.floor(tonumber(row and row.speedFeet) or 25))
	local fly = math.max(0, math.floor(tonumber(row and (row.flyingSpeedFeet or row.flyingSpeed)) or 0))
	local swim = math.max(0, math.floor(tonumber(row and (row.swimSpeedFeet or row.swimSpeed)) or 0))
	local climb = math.max(0, math.floor(tonumber(row and (row.climbSpeedFeet or row.climbSpeed)) or 0))

	local grades = {
		{id = "land", label = string.format("Land (%d ft)", math.max(land, 25)), locked = false},
		{id = "fly", label = string.format("Fly (%d ft)", fly), locked = fly < 5},
		{id = "swim", label = string.format("Swim (%d ft)", swim), locked = swim < 5},
		{id = "climb", label = string.format("Climb (%d ft)", climb), locked = climb < 5},
	}

	-- OpenCoverPrompt only knows GRADES_*; build a dedicated frame when locked options exist.
	closeCoverPrompt()

	local frameW = math.Clamp(math.floor(ScrW() * 0.4), 360, math.min(480, ScrW() - 24))
	local frameH = 52 + 28 + (#grades * 40) + 52

	coverFrame = vgui.Create("DFrame")

	if (UI and UI.SkinFrame) then
		UI.SkinFrame(coverFrame, "Tumble Through", "Choose movement mode")
	else
		coverFrame:SetTitle("Tumble Through")
	end

	coverFrame:SetSize(frameW, frameH)
	coverFrame:Center()
	coverFrame:MakePopup()
	coverFrame:SetKeyboardInputEnabled(false)

	local body = coverFrame:Add("DLabel")
	body:Dock(TOP)
	body:DockMargin(14, 52, 14, 6)
	body:SetTall(28)
	body:SetFont("ixSf2eSmall")
	body:SetText("Move up to your Speed. Modes you lack a speed for are unavailable.")
	body:SetWrap(true)
	body:SetTextColor(C.text or color_white)

	for _, grade in ipairs(grades) do
		local locked = grade.locked == true
		local btn = coverFrame:Add("DButton")
		btn:Dock(TOP)
		btn:DockMargin(14, 0, 14, 6)
		btn:SetTall(34)
		btn:SetText("")
		btn:SetEnabled(!locked)

		if (UI and UI.Button) then
			-- Keep custom paint; only reuse sizing.
		end

		btn.Paint = function(me, w, h)
			local fill = locked and (C.panelDark or Color(8, 5, 6))
				or (me:IsHovered() and (C.panelLight or Color(28, 16, 18)) or (C.panel or Color(14, 10, 12)))
			local border = locked and (C.textFaint or Color(120, 120, 120))
				or (C.brass or Color(176, 36, 42))
			local text = locked and (C.textFaint or Color(120, 120, 120)) or (C.text or color_white)

			surface.SetDrawColor(fill)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(border)
			surface.DrawOutlinedRect(0, 0, w, h)
			draw.SimpleText(grade.label .. (locked and " - unavailable" or ""), "ixSf2eSmall",
				w * 0.5, h * 0.5, text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		btn.DoClick = function()
			if (locked) then
				return
			end

			closeCoverPrompt()

			if (isfunction(onPick)) then
				onPick(grade.id)
			end
		end
	end

	local cancel = coverFrame:Add("DButton")
	cancel:Dock(BOTTOM)
	cancel:DockMargin(14, 0, 14, 12)
	cancel:SetTall(34)
	cancel:SetText("")
	cancel.Paint = function(me, w, h)
		surface.SetDrawColor(C.panelDark or Color(8, 5, 6))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.textFaint or Color(120, 120, 120))
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText("Cancel", "ixSf2eSmall", w * 0.5, h * 0.5,
			C.textDim or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	cancel.DoClick = closeCoverPrompt

	return coverFrame
end

function rpg.PromptStrikeCover(targetRow, sendFn)
	local claimed = istable(targetRow) and tostring(targetRow.coverClaimed or "standard") or "standard"
	local claimLabel = rpg.CoverLabel and rpg.CoverLabel(claimed) or claimed
	local suggest = claimed
	local targetEnt = istable(targetRow) and Entity(targetRow.entIndex or 0) or nil

	if (rpg.SuggestCoverGrade and IsValid(targetEnt)) then
		local assist = rpg.SuggestCoverGrade(LocalPlayer(), targetEnt)

		-- Prefer attacker-assist when claimed is only a suggestion.
		if (assist and assist != "none") then
			suggest = assist
		end
	end

	rpg.OpenCoverPrompt({
		title = "Cover vs Target",
		subtitle = "Rule the applicable cover",
		body = string.format(
			"Your target has entered cover this combat. They selected their most likely cover as %s. Trace assist suggests %s. Select the cover you find most applicable; your choice is revealed when you roll.",
			claimLabel,
			rpg.CoverLabel and rpg.CoverLabel(suggest) or suggest
		),
		suggested = suggest,
		strikeMode = true,
		onPick = function(grade)
			if (isfunction(sendFn)) then
				sendFn(grade)
			end
		end
	})
end
