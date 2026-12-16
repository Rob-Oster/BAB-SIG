ix.spy = ix.spy or {}

local function measureWrappedLabelHeight(text, width, font)
	font = font or "ixSmallFont"
	surface.SetFont(font)

	local _, lineH = surface.GetTextSize("Ay")
	local lines = ix.util.WrapText(text, width, font)

	return math.max(lineH + 2, #lines * lineH + 4)
end

function ix.spy.CollectTranscribeTargets(client, sourceItemID)
	client = client or LocalPlayer()
	sourceItemID = tonumber(sourceItemID) or 0
	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	local options = {}

	for _, item in pairs(inventory and inventory:GetItemsByBase("base_writing", false) or {}) do
		options[#options + 1] = {
			id = item:GetID(),
			label = ix.spy.GetTranscribeTargetDropdownLabel(item),
			targetType = "writing",
			hasContent = ix.spy.WritingItemHasContent(item),
			hasRange = false,
		}
	end

	for _, item in pairs(inventory and inventory:GetItems() or {}) do
		if (!item or !ix.spy.CanExportLogsToItem(item.uniqueID)) then
			continue
		end

		if (item:GetID() == sourceItemID) then
			continue
		end

		if (item.uniqueID == "kas_band" and item:GetData("inLogger", false)) then
			continue
		end

		if (item.uniqueID == "nvs_modul" and ix.spy.CountNvsArchives(item) >= ix.spy.GetNvsMaxArchives()) then
			continue
		end

		options[#options + 1] = {
			id = item:GetID(),
			label = ix.spy.GetTranscribeTargetDropdownLabel(item),
			targetType = "storage",
			hasContent = ix.spy.StorageItemHasRecordings(item),
			hasRange = true,
			maxLines = ix.spy.GetTranscribeTargetMaxLines(item.uniqueID),
		}
	end

	table.sort(options, function(a, b)
		if (a.targetType == b.targetType) then
			return a.label < b.label
		end

		return a.targetType < b.targetType
	end)

	return options
end

function ix.spy.GetTranscribeSourceLineCount(payload)
	payload = payload or {}
	local logs = payload.logs or {}

	if (#logs == 0 and istable(payload.entries)) then
		logs = payload.entries
	end

	if (payload.isRadioIntercept) then
		logs = ix.spy.FlattenRadioInterceptLogs({
			isRadioIntercept = true,
			channels = payload.channels or {},
		})
	end

	return #logs
end

function ix.spy.OpenTranscribeRecordingMenu(payload)
	payload = payload or {}

	local itemID = tonumber(payload.itemID) or 0
	local receiverID = tostring(payload.receiverID or "")
	local deviceKey = tostring(payload.deviceKey or "")
	local sourceLineCount = ix.spy.GetTranscribeSourceLineCount(payload)

	if ((itemID <= 0 and receiverID == "") or sourceLineCount <= 0) then
		return
	end

	local client = LocalPlayer()
	local options = ix.spy.CollectTranscribeTargets(client, itemID)

	if (#options == 0) then
		client:Notify("You have no valid items to transcribe onto.")

		return
	end

	local frameW = math.min(500, ScrW() * 0.45)
	local margin = 12
	local promptTop = 32
	local gap = 10
	local comboH = 24
	local entryH = 22
	local btnH = 28
	local btnGap = 8
	local promptText = "Select a destination from your inventory or bags. Writing items need a pen or pencil. Storage devices can receive selected line ranges."
	local contentW = frameW - margin * 2
	local promptH = measureWrappedLabelHeight(promptText, contentW, "ixSmallFont")
	local comboY = promptTop + promptH + gap
	local rangeY = comboY + comboH + gap
	local btnY = rangeY + entryH + gap + 18
	local frameH = btnY + btnH + margin

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Transcribe Recording")
	frame:SetSize(frameW, frameH)
	frame:Center()
	frame:MakePopup()

	local prompt = frame:Add("DLabel")
	prompt:SetPos(margin, promptTop)
	prompt:SetSize(contentW, promptH)
	prompt:SetFont("ixSmallFont")
	prompt:SetText(promptText)
	prompt:SetWrap(true)
	prompt:SetAutoStretchVertical(false)
	prompt:SetContentAlignment(7)

	local combo = frame:Add("DComboBox")
	combo:SetPos(margin, comboY)
	combo:SetSize(frameW - margin * 2, comboH)

	local optionByID = {}

	if (#options > 0) then
		combo:SetValue("Select a destination…")

		for _, option in ipairs(options) do
			combo:AddChoice(option.label, option.id)
			optionByID[option.id] = option
		end
	else
		combo:SetValue("No destinations available")
		combo:SetEnabled(false)
	end

	local rangeLabel = frame:Add("DLabel")
	rangeLabel:SetPos(margin, rangeY)
	rangeLabel:SetSize(contentW, entryH)
	rangeLabel:SetFont("ixSmallFont")
	rangeLabel:SetText(string.format("Line range (1-%d):", sourceLineCount))
	rangeLabel:SetVisible(false)

	local startEntry = frame:Add("DTextEntry")
	startEntry:SetPos(margin, rangeY + entryH + 2)
	startEntry:SetSize(math.floor((contentW - 8) / 2), entryH)
	startEntry:SetFont("ixSmallFont")
	startEntry:SetNumeric(true)
	startEntry:SetText("1")
	startEntry:SetVisible(false)

	local endEntry = frame:Add("DTextEntry")
	endEntry:SetPos(margin + math.floor((contentW - 8) / 2) + 8, rangeY + entryH + 2)
	endEntry:SetSize(math.floor((contentW - 8) / 2), entryH)
	endEntry:SetFont("ixSmallFont")
	endEntry:SetNumeric(true)
	endEntry:SetText(tostring(sourceLineCount))
	endEntry:SetVisible(false)

	local btnW = math.floor((frameW - margin * 2 - btnGap) / 2)

	local cancelBtn = frame:Add("DButton")
	cancelBtn:SetText("Cancel")
	cancelBtn:SetFont("ixSmallFont")
	cancelBtn:SetPos(margin, btnY)
	cancelBtn:SetSize(btnW, btnH)
	cancelBtn.DoClick = function()
		frame:Close()
	end

	local confirmBtn = frame:Add("DButton")
	confirmBtn:SetText("Confirm")
	confirmBtn:SetFont("ixSmallFont")
	confirmBtn:SetPos(margin + btnW + btnGap, btnY)
	confirmBtn:SetSize(btnW, btnH)
	confirmBtn:SetEnabled(#options > 0)

	local function updateRangeVisibility()
		local _, targetID = combo:GetSelected()
		local option = targetID and optionByID[targetID]
		local showRange = option and option.hasRange == true

		rangeLabel:SetVisible(showRange)
		startEntry:SetVisible(showRange)
		endEntry:SetVisible(showRange)

		local extra = showRange and (entryH + gap + 18) or 0
		btnY = rangeY + extra
		cancelBtn:SetPos(margin, btnY)
		confirmBtn:SetPos(margin + btnW + btnGap, btnY)
		frame:SetTall(btnY + btnH + margin)
	end

	combo.OnSelect = function()
		updateRangeVisibility()
	end

	local function sendTranscribe(targetItemID, startLine, endLine)
		netstream.Start("ixSpyTranscribeRecording", itemID, deviceKey, receiverID, targetItemID, startLine, endLine)
		frame:Close()
	end

	local function confirmTranscribe()
		if (#options == 0) then
			client:Notify("You have no valid items to transcribe onto.")

			return
		end

		local _, targetItemID = combo:GetSelected()

		if (!targetItemID) then
			client:Notify("Choose a destination from the list.")

			return
		end

		local option = optionByID[targetItemID]

		if (!option) then
			return
		end

		if (option.targetType == "writing" and !ix.spy.PlayerHasTranscribeWritingTool(client)) then
			client:Notify("You need a pen or pencil to transcribe onto paper.")

			return
		end

		local startLine = 1
		local endLine = sourceLineCount

		if (option.hasRange) then
			startLine = math.max(1, math.floor(tonumber(startEntry:GetText()) or 1))
			endLine = math.min(sourceLineCount, math.floor(tonumber(endEntry:GetText()) or sourceLineCount))

			if (startLine > endLine) then
				client:Notify("The line range is invalid.")

				return
			end
		end

		local function proceed()
			sendTranscribe(targetItemID, startLine, endLine)
		end

		if (option.targetType == "writing" and option.hasContent) then
			Derma_Query(
				"The contents of this item will be overwritten with this recording. Are you sure?",
				"Overwrite Writing Item",
				"Yes",
				proceed,
				"Cancel"
			)

			return
		end

		if (option.targetType == "storage" and option.hasContent) then
			Derma_Query(
				"Selected lines will be appended to the existing recordings on this device. Continue?",
				"Append To Storage Device",
				"Yes",
				proceed,
				"Cancel"
			)

			return
		end

		proceed()
	end

	function confirmBtn:DoClick()
		confirmTranscribe()
	end

	updateRangeVisibility()
end
