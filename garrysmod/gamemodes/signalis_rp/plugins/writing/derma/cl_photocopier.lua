local PLUGIN = PLUGIN

local function measureWrappedLabelHeight(text, width, font, extraPadding)
	font = font or "ixSmallFont"
	text = text or ""
	surface.SetFont(font)

	local _, lineH = surface.GetTextSize("Ay")
	local measureWidth = math.max(32, width - 10)
	local lineCount = 0

	for paragraph in string.gmatch(text .. "\n", "(.-)\n") do
		if (paragraph == "") then
			lineCount = lineCount + 1
		else
			lineCount = lineCount + #ix.util.WrapText(paragraph, measureWidth, font)
		end
	end

	return lineCount * lineH + (extraPadding or 4)
end

function PLUGIN:OpenPhotocopierMenu(copier)
	copier = copier or Entity(0)

	if (!IsValid(copier)) then
		return
	end

	local client = LocalPlayer()
	local options = self:CollectAccessibleWritingItems(client)
	local sourceOptions = {}
	local targetOptions = {}

	for _, option in ipairs(options) do
		targetOptions[#targetOptions + 1] = option

		if (option.hasContent) then
			sourceOptions[#sourceOptions + 1] = option
		end
	end

	if (#sourceOptions == 0) then
		client:Notify("You have no written documents to copy.")

		return
	end

	if (#targetOptions == 0) then
		client:Notify("You have no documents to copy onto.")

		return
	end

	local frameW = math.min(560, ScrW() * 0.48)
	local margin = 14
	local gap = 10
	local labelH = 18
	local comboH = 26
	local entryH = 24
	local btnH = 30
	local btnGap = 8
	local contentW = frameW - margin * 2
	local promptTop = 32
	local promptText = "Select a source and destination. Optionally choose a page range to copy (e.g. 335-355).\nA range is required when the source has more pages than the destination can hold."

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Rot-Schreiber Type 4")
	frame:MakePopup()

	local prompt = frame:Add("DLabel")
	prompt:SetFont("ixSmallFont")
	prompt:SetText(promptText)
	prompt:SetWrap(true)
	prompt:SetAutoStretchVertical(false)
	prompt:SetContentAlignment(7)

	local sourceLabel = frame:Add("DLabel")
	sourceLabel:SetFont("ixSmallFont")
	sourceLabel:SetText("Source document")

	local sourceCombo = frame:Add("DComboBox")
	sourceCombo:SetTall(comboH)
	sourceCombo:SetValue("Select source…")

	local targetLabel = frame:Add("DLabel")
	targetLabel:SetFont("ixSmallFont")
	targetLabel:SetText("Destination document")

	local targetCombo = frame:Add("DComboBox")
	targetCombo:SetTall(comboH)
	targetCombo:SetValue("Select destination…")

	local rangeLabel = frame:Add("DLabel")
	rangeLabel:SetFont("ixSmallFont")
	rangeLabel:SetText("Page range (optional)")

	local rangeEntry = frame:Add("DTextEntry")
	rangeEntry:SetTall(entryH)
	rangeEntry:SetFont("ixSmallFont")
	rangeEntry:SetPlaceholderText("e.g. 1-20")

	local status = frame:Add("DLabel")
	status:SetFont("ixSmallFont")
	status:SetText("")
	status:SetWrap(true)
	status:SetAutoStretchVertical(false)
	status:SetContentAlignment(7)

	local cancelBtn = frame:Add("DButton")
	cancelBtn:SetText("Cancel")
	cancelBtn:SetFont("ixSmallFont")
	cancelBtn:SetTall(btnH)
	cancelBtn.DoClick = function()
		frame:Close()
	end

	local confirmBtn = frame:Add("DButton")
	confirmBtn:SetText("Confirm")
	confirmBtn:SetFont("ixSmallFont")
	confirmBtn:SetTall(btnH)

	local sourceByID = {}
	local targetByID = {}

	for _, option in ipairs(sourceOptions) do
		sourceCombo:AddChoice(option.label, option.id)
		sourceByID[option.id] = option
	end

	for _, option in ipairs(targetOptions) do
		targetCombo:AddChoice(option.label, option.id)
		targetByID[option.id] = option
	end

	local btnW = math.floor((contentW - btnGap) / 2)

	local function relayout()
		local y = promptTop
		local promptH = measureWrappedLabelHeight(promptText, contentW)

		prompt:SetPos(margin, y)
		prompt:SetSize(contentW, promptH)
		y = y + promptH + math.floor(gap / 2)

		sourceLabel:SetPos(margin, y)
		sourceLabel:SetSize(contentW, labelH)
		y = y + labelH + 4

		sourceCombo:SetPos(margin, y)
		sourceCombo:SetSize(contentW, comboH)
		y = y + comboH + gap

		targetLabel:SetPos(margin, y)
		targetLabel:SetSize(contentW, labelH)
		y = y + labelH + 4

		targetCombo:SetPos(margin, y)
		targetCombo:SetSize(contentW, comboH)
		y = y + comboH + gap

		rangeLabel:SetPos(margin, y)
		rangeLabel:SetSize(contentW, labelH)
		y = y + labelH + 4

		rangeEntry:SetPos(margin, y)
		rangeEntry:SetSize(contentW, entryH)
		y = y + entryH + gap

		local statusText = status:GetText() or ""
		local statusH = statusText != "" and measureWrappedLabelHeight(statusText, contentW, "ixSmallFont", 8) or labelH

		status:SetPos(margin, y)
		status:SetSize(contentW, statusH)
		y = y + statusH + gap

		cancelBtn:SetPos(margin, y)
		cancelBtn:SetSize(btnW, btnH)

		confirmBtn:SetPos(margin + btnW + btnGap, y)
		confirmBtn:SetSize(btnW, btnH)

		frame:SetSize(frameW, y + btnH + margin)
		frame:Center()
	end

	local function needsPageRange(sourceOption, targetOption)
		if (!sourceOption or !targetOption) then
			return false
		end

		return sourceOption.pageCount > targetOption.maxPages
	end

	local function updateStatus()
		local _, sourceID = sourceCombo:GetSelected()
		local _, targetID = targetCombo:GetSelected()
		local sourceOption = sourceID and sourceByID[sourceID]
		local targetOption = targetID and targetByID[targetID]

		if (!sourceOption or !targetOption) then
			rangeLabel:SetText("Page range (optional)")
			status:SetText("")
			relayout()

			return
		end

		if (sourceID == targetID) then
			rangeLabel:SetText("Page range (optional)")
			status:SetText("Source and destination must be different documents.")
			relayout()

			return
		end

		local rangeRequired = needsPageRange(sourceOption, targetOption)

		rangeLabel:SetText(rangeRequired and "Page range (required)" or "Page range (optional)")

		local rangeText = rangeEntry:GetText() or ""
		local startPage, endPage, ok, rangeError = PLUGIN:ParsePhotocopyPageRange(rangeText, sourceOption.pageCount)

		if (!ok) then
			status:SetText(rangeError)
			relayout()

			return
		end

		if (startPage and endPage) then
			local rangeCount = endPage - startPage + 1

			if (rangeCount > targetOption.maxPages) then
				status:SetText(string.format(
					"That range is %d pages but the destination only holds %d.",
					rangeCount,
					targetOption.maxPages
				))
				relayout()

				return
			end

			status:SetText(string.format(
				"Source: %d pages. Destination capacity: %d pages. Will copy pages %d-%d (%d page%s).",
				sourceOption.pageCount,
				targetOption.maxPages,
				startPage,
				endPage,
				rangeCount,
				rangeCount == 1 and "" or "s"
			))
			relayout()

			return
		end

		if (rangeRequired) then
			status:SetText(string.format(
				"Source: %d pages. Destination capacity: %d pages. Specify which pages to copy.",
				sourceOption.pageCount,
				targetOption.maxPages
			))
			relayout()

			return
		end

		status:SetText(string.format(
			"Source: %d pages. Destination capacity: %d pages. All pages will be copied.",
			sourceOption.pageCount,
			targetOption.maxPages
		))
		relayout()
	end

	sourceCombo.OnSelect = function()
		rangeEntry:SetText("")
		updateStatus()
	end

	targetCombo.OnSelect = updateStatus
	rangeEntry.OnChange = updateStatus

	local function sendCopy(startPage, endPage)
		local _, sourceID = sourceCombo:GetSelected()
		local _, targetID = targetCombo:GetSelected()

		netstream.Start("ixWritingPhotocopy", copier:EntIndex(), sourceID, targetID, startPage or 0, endPage or 0)
		frame:Close()
	end

	local function sendCopyFromSelection()
		local _, sourceID = sourceCombo:GetSelected()
		local _, targetID = targetCombo:GetSelected()

		if (!sourceID or !targetID) then
			client:Notify("Choose both a source and a destination.")

			return
		end

		if (sourceID == targetID) then
			client:Notify("Source and destination must be different documents.")

			return
		end

		local sourceOption = sourceByID[sourceID]
		local targetOption = targetByID[targetID]
		local startPage, endPage, ok, rangeError = PLUGIN:ParsePhotocopyPageRange(rangeEntry:GetText(), sourceOption.pageCount)

		if (!ok) then
			client:Notify(rangeError)

			return
		end

		if (needsPageRange(sourceOption, targetOption) and (!startPage or !endPage)) then
			client:Notify("The destination does not have enough room. Specify which pages to copy.")

			return
		end

		if (startPage and endPage) then
			local rangeCount = endPage - startPage + 1

			if (rangeCount > targetOption.maxPages) then
				client:Notify(string.format(
					"That range is %d pages but the destination only holds %d.",
					rangeCount,
					targetOption.maxPages
				))

				return
			end
		end

		local function proceed()
			sendCopy(startPage, endPage)
		end

		if (targetOption.hasContent) then
			Derma_Query(
				"The destination document will be overwritten with a copy. Continue?",
				"Overwrite Document",
				"Yes",
				proceed,
				"Cancel"
			)

			return
		end

		proceed()
	end

	function confirmBtn:DoClick()
		sendCopyFromSelection()
	end

	relayout()
end
