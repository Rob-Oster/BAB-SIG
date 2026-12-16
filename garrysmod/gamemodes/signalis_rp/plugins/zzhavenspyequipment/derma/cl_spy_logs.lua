local PLUGIN = PLUGIN

local PANEL = {}

local COLOR_BG = Color(18, 20, 24, 255)
local COLOR_PANEL = Color(28, 31, 38, 255)
local COLOR_ROW = Color(36, 40, 48, 255)
local COLOR_ROW_HOVER = Color(44, 49, 58, 255)
local COLOR_BORDER = Color(72, 78, 90, 255)
local COLOR_META = Color(200, 70, 70, 255)
local COLOR_SPEAKER = Color(170, 170, 170, 255)
local COLOR_TEXT = Color(255, 255, 255, 255)
local COLOR_MUTED = Color(140, 140, 140, 255)
local COLOR_ACTIVE = Color(80, 200, 80, 255)
local COLOR_INACTIVE = Color(220, 40, 40, 255)
local COLOR_NVS = Color(120, 210, 165, 255)
local COLOR_NVS_DIM = Color(90, 150, 110, 255)

local FONT_LOG = "ixSmallFont"
local FONT_TITLE = "ixMediumFont"
local FONT_BUTTON = "ixSmallFont"

-- raise the 64k RichText cap, else big intercept files drop oldest lines
local LOG_RICHTEXT_CHAR_LIMIT = 67108864

local function sizeButton(button, minWidth, margin)
	button:SizeToContents()
	button:SetWide(math.max(minWidth or 0, button:GetWide() + (margin or 16)))
end

local function appendColored(richText, color, text)
	richText:InsertColorChange(color.r, color.g, color.b, color.a or 255)
	richText:AppendText(text)
end

local function getRichTextScrollBar(richText)
	if (!IsValid(richText)) then
		return
	end

	if (IsValid(richText.VBar)) then
		return richText.VBar
	end

	for _, child in ipairs(richText:GetChildren()) do
		if (IsValid(child) and child.GetClassName and child:GetClassName() == "DVScrollBar") then
			return child
		end
	end
end

local function captureRichTextScroll(richText)
	local vbar = getRichTextScrollBar(richText)

	if (!IsValid(vbar)) then
		return {
			atBottom = true,
		}
	end

	local canvas = vbar.CanvasSize or 0
	local barSize = vbar.BarSize or 0
	local scroll = vbar.Scroll or 0
	local atBottom = canvas <= barSize + 2 or scroll >= canvas - barSize - 2

	return {
		vbar = vbar,
		scroll = scroll,
		atBottom = atBottom,
	}
end

local function restoreRichTextScroll(richText, state)
	if (!IsValid(richText) or !istable(state)) then
		return
	end

	local vbar = state.vbar or getRichTextScrollBar(richText)

	if (!IsValid(vbar)) then
		return
	end

	if (state.atBottom) then
		vbar:SetScroll(vbar.CanvasSize or 0)
	else
		vbar:SetScroll(state.scroll or 0)
	end
end

local function appendLogEntryRichText(richText, entry, speakerNames, viewerChar, lineNumber)
	local stamp = entry.timeStamp or "??:??:??"
	local langTag = ix.spy.GetLogLanguageTag(entry, viewerChar)
	local typeLabel = ix.spy.GetLogTypeLabel(entry.chatType)
	local typeColor = ix.spy.GetLogTypeColor(entry.chatType, entry)
	local speaker = ix.spy.GetLogSpeakerDisplayName(entry, speakerNames)
	local text = ix.spy.GetLogDisplayText(entry, viewerChar)
	local delimiter = ix.spy.GetLogSpeakerDelimiter(entry.chatType)
	local lineTag = tonumber(lineNumber) and (" #%d"):format(lineNumber) or ""

	appendColored(richText, COLOR_MUTED, string.format("[%s%s] ", stamp, lineTag))

	if (langTag) then
		appendColored(richText, COLOR_MUTED, string.format("[%s] ", langTag))
	end

	appendColored(richText, ix.spy.GetLogTypeTagColor(entry.chatType, entry) or COLOR_MUTED, string.format("[%s] ", typeLabel))
	appendColored(richText, ix.spy.GetLogSpeakerColor(entry), speaker)
	appendColored(richText, COLOR_MUTED, delimiter)
	appendColored(richText, typeColor, text .. "\n")

	return ix.spy.FormatLogLine(entry, speakerNames, viewerChar, lineNumber)
end

function ix.spy.FillLogRichText(richText, logs, speakerNames, heading, viewerChar)
	richText:SetText("")

	logs = logs or {}
	speakerNames = speakerNames or {}

	if (heading and heading != "") then
		appendColored(richText, COLOR_META, "Cassette label: " .. heading .. "\n\n")
	end

	if (#logs == 0) then
		appendColored(richText, COLOR_MUTED, "No recordings stored.")

		return ""
	end

	local plain = {}

	if (heading and heading != "") then
		plain[#plain + 1] = "Cassette label: " .. heading
		plain[#plain + 1] = ""
	end

	for lineNumber, entry in ipairs(logs) do
		plain[#plain + 1] = appendLogEntryRichText(richText, entry, speakerNames, viewerChar, lineNumber)
	end

	return table.concat(plain, "\n")
end

function ix.spy.FillRadioInterceptRichText(richText, channels, speakerNames, heading, viewerChar, merged)
	richText:SetText("")

	channels = istable(channels) and channels or {}
	speakerNames = speakerNames or {}
	merged = merged == true
	local plain = {}
	local lineNumber = 0

	local function appendEntry(entry, channelKey, includeChannelTag)
		lineNumber = lineNumber + 1

		if (includeChannelTag and channelKey) then
			local channelTag = ix.spy.GetRadioChannelShortTag(channelKey)
			appendColored(richText, ix.spy.GetRadioChannelColor(channelKey), string.format("[%s] ", channelTag))
		end

		plain[#plain + 1] = appendLogEntryRichText(richText, entry, speakerNames, viewerChar, lineNumber)
	end

	if (heading and heading != "") then
		appendColored(richText, COLOR_META, "Cassette label: " .. heading .. "\n\n")
		plain[#plain + 1] = "Cassette label: " .. heading
		plain[#plain + 1] = ""
	end

	local totalEntries = 0

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(channels, channelKey)
		local logs = istable(channel) and channel.logs or {}
		totalEntries = totalEntries + #logs
	end

	if (totalEntries <= 0) then
		appendColored(richText, COLOR_MUTED, "No recordings stored.")

		return ""
	end

	if (merged) then
		local bucket = {
			isRadioIntercept = true,
			channels = channels,
		}

		for _, row in ipairs(ix.spy.FlattenRadioInterceptLogsWithChannels(bucket)) do
			appendEntry(row.entry, row.channelKey, true)
		end

		return table.concat(plain, "\n")
	end

	for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
		local channel = ix.spy.GetRadioInterceptChannel(channels, channelKey)
		local logs = istable(channel) and channel.logs or {}

		if (#logs == 0) then
			continue
		end

		local channelLabel = ix.spy.GetRadioChannelLabel(channelKey)
		local channelColor = ix.spy.GetRadioChannelColor(channelKey)
		local sectionTitle = string.format("--- %s ---", channelLabel)

		appendColored(richText, channelColor, sectionTitle .. "\n")
		plain[#plain + 1] = sectionTitle

		for _, entry in ipairs(logs) do
			appendEntry(entry, channelKey, false)
		end

		appendColored(richText, COLOR_MUTED, "\n")
		plain[#plain + 1] = ""
	end

	return table.concat(plain, "\n")
end

function PANEL:Init()
	if (IsValid(PLUGIN.logPanel)) then
		PLUGIN.logPanel:Remove()
	end

	PLUGIN.logPanel = self

	self:SetSize(ScrW() * 0.55, ScrH() * 0.7)
	self:Center()
	self:SetTitle("Recording Playback")
	self:MakePopup()
	self:ShowCloseButton(true)

	self.actionBar = self:Add("DPanel")
	self.actionBar:Dock(TOP)
	self.actionBar:SetTall(36)
	self.actionBar:DockMargin(8, 8, 8, 0)
	self.actionBar.Paint = function(panel, w, h)
		surface.SetDrawColor(COLOR_ROW)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	self.copyButton = self.actionBar:Add("DButton")
	self.copyButton:SetText("Copy All")
	self.copyButton:SetFont(FONT_BUTTON)
	self.copyButton:Dock(RIGHT)
	self.copyButton:DockMargin(4, 4, 4, 4)
	sizeButton(self.copyButton, 72)
	self.copyButton:SetVisible(false)
	self.copyButton.DoClick = function()
		if (self._logPlainText and self._logPlainText != "") then
			SetClipboardText(self._logPlainText)
			LocalPlayer():Notify("Recording copied to clipboard.")
		end
	end

	self.radioViewToggle = self.actionBar:Add("DButton")
	self.radioViewToggle:SetText("Show Combined")
	self.radioViewToggle:SetFont(FONT_BUTTON)
	self.radioViewToggle:Dock(RIGHT)
	self.radioViewToggle:DockMargin(0, 4, 4, 4)
	sizeButton(self.radioViewToggle, 120)
	self.radioViewToggle:SetVisible(false)

	self.translateButton = self.actionBar:Add("DButton")
	self.translateButton:SetText("Translate and Notate File")
	self.translateButton:SetFont(FONT_BUTTON)
	self.translateButton:Dock(RIGHT)
	self.translateButton:DockMargin(0, 4, 4, 4)
	sizeButton(self.translateButton, 190)
	self.translateButton:SetVisible(false)
	self.translateButton.DoClick = function()
		self:SendLogAction("ixSpyTranslateRecording")
	end

	self.identifyButton = self.actionBar:Add("DButton")
	self.identifyButton:SetText("Identify and Note Speakers")
	self.identifyButton:SetFont(FONT_BUTTON)
	self.identifyButton:Dock(RIGHT)
	self.identifyButton:DockMargin(0, 4, 4, 4)
	sizeButton(self.identifyButton, 190)
	self.identifyButton:SetVisible(false)
	self.identifyButton.DoClick = function()
		self:SendLogAction("ixSpyIdentifySpeakers")
	end

	self.transcribeButton = self.actionBar:Add("DButton")
	self.transcribeButton:SetText("Transcribe")
	self.transcribeButton:SetFont(FONT_BUTTON)
	self.transcribeButton:Dock(RIGHT)
	self.transcribeButton:DockMargin(0, 4, 4, 4)
	sizeButton(self.transcribeButton, 120)
	self.transcribeButton:SetVisible(false)
	self.transcribeButton.DoClick = function()
		if (!self.payload) then
			return
		end

		ix.spy.OpenTranscribeRecordingMenu(self.payload)
	end

	self.toolbar = self:Add("DPanel")
	self.toolbar:Dock(TOP)
	self.toolbar:SetTall(28)
	self.toolbar:DockMargin(8, 6, 8, 0)
	self.toolbar.Paint = function(panel, w, h)
		surface.SetDrawColor(COLOR_ROW)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	self.backButton = self.toolbar:Add("DButton")
	self.backButton:SetText("Back to Index")
	self.backButton:SetFont(FONT_BUTTON)
	self.backButton:Dock(LEFT)
	self.backButton:DockMargin(4, 2, 0, 2)
	sizeButton(self.backButton, 120)
	self.backButton:SetVisible(false)
	self.backButton.DoClick = function()
		self:NavigateToIndex()
	end

	self.subtitle = self.toolbar:Add("DLabel")
	self.subtitle:Dock(FILL)
	self.subtitle:DockMargin(12, 0, 8, 0)
	self.subtitle:SetFont(FONT_LOG)
	self.subtitle:SetTextColor(Color(180, 180, 180))
	self.subtitle:SetContentAlignment(4)

	self.logHost = self:Add("DPanel")
	self.logHost:Dock(FILL)
	self.logHost:DockMargin(8, 8, 8, 8)
	self.logHost.Paint = function(panel, w, h)
		surface.SetDrawColor(COLOR_PANEL)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end
end

function PANEL:UpdateChrome(mode)
	local isBrowser = mode == "receiver_browser" or mode == "nvs_browser"
	local isFile = mode == "receiver_file" or mode == "nvs_file"

	if (isBrowser) then
		self.actionBar:Dock(NODOCK)
		self.actionBar:SetVisible(false)

		self.toolbar:Dock(NODOCK)
		self.toolbar:SetVisible(false)
	elseif (isFile) then
		self.actionBar:Dock(TOP)
		self.actionBar:SetVisible(true)
		self.actionBar:SetTall(36)
		self.actionBar:DockMargin(8, 8, 8, 0)

		self.toolbar:Dock(TOP)
		self.toolbar:SetVisible(true)
		self.toolbar:SetTall(28)
		self.toolbar:DockMargin(8, 6, 8, 0)
	else
		self.actionBar:Dock(TOP)
		self.actionBar:SetVisible(true)
		self.actionBar:SetTall(36)
		self.actionBar:DockMargin(8, 8, 8, 0)

		self.toolbar:Dock(NODOCK)
		self.toolbar:SetVisible(false)
	end

	self.logHost:Dock(FILL)
	self:InvalidateLayout(true)
end

function PANEL:NavigateToIndex()
	if (self.indexPayload) then
		self:SetPayload(self.indexPayload)

		return
	end

	local payload = self.payload

	if (!payload) then
		return
	end

	if (payload.mode == "nvs_file" and payload.itemID) then
		netstream.Start("ixSpyOpenNvsBrowser", payload.itemID)
	elseif (payload.mode == "receiver_file" and payload.receiverID and payload.receiverID != "") then
		netstream.Start("ixSpyOpenReceiverBrowser", payload.receiverID)
	end
end

function PANEL:SendLogAction(netName)
	local payload = self.payload

	if (!payload) then
		return
	end

	local itemID = tonumber(payload.itemID) or 0
	local receiverID = tostring(payload.receiverID or "")
	local deviceKey = tostring(payload.deviceKey or "")

	if (itemID <= 0 and receiverID == "") then
		return
	end

	netstream.Start(netName, itemID, deviceKey, receiverID)
end

function PANEL:OpenReceiverDevice(receiverID, device)
	receiverID = tostring(receiverID or "")
	device = device or {}

	if (receiverID == "" or !device.key) then
		LocalPlayer():Notify("That intercept file is unavailable.")

		return
	end

	if (istable(device.logs) or istable(device.channels)) then
		local payload = {
			receiverID = receiverID,
			title = "Intercept File",
			mode = "receiver_file",
			deviceKey = tostring(device.key),
			displayName = device.displayName or ("Intercept #" .. tostring(device.key)),
			transmitterLabel = device.transmitterLabel or "",
			speakerNames = device.speakerNames or {},
		}

		if (device.isRadioIntercept) then
			payload.isRadioIntercept = true
			payload.channels = device.channels or {}
			payload.logs = ix.spy.FlattenRadioInterceptLogs({
				isRadioIntercept = true,
				channels = payload.channels,
			})
			payload.radioLogMerged = self.indexPayload and self.indexPayload.radioLogMerged
				or self.payload and self.payload.radioLogMerged
		else
			payload.logs = device.logs or {}
		end

		self:SetPayload(payload)

		return
	end

	netstream.Start("ixSpyOpenReceiverDevice", receiverID, tostring(device.key))
end

function PANEL:SetPayload(payload)
	payload = payload or {}
	self._isStreaming = false
	self._streamEntryCount = 0
	self._streamChannelHeaders = nil
	self.payload = payload

	if (payload.mode == "receiver_browser" or payload.mode == "nvs_browser") then
		self.indexPayload = table.Copy(payload)
	elseif (payload.mode != "receiver_file" and payload.mode != "nvs_file") then
		self.indexPayload = nil
	end

	self:UpdateChrome(payload.mode or "local")
	self:SetTitle(payload.title or "Recording Playback")
	self.subtitle:SetText("")
	self.backButton:SetVisible(false)
	self.identifyButton:SetVisible(false)
	self.translateButton:SetVisible(false)
	self.transcribeButton:SetVisible(false)
	self.copyButton:SetVisible(false)
	self._logPlainText = ""

	if (IsValid(self.logText)) then
		self.logText:Remove()
		self.logText = nil
	end

	if (IsValid(self.list)) then
		self.list:Remove()
		self.list = nil
	end

	if (payload.mode == "receiver_browser") then
		self:BuildReceiverBrowser(payload)
	elseif (payload.mode == "receiver_file") then
		self:BuildReceiverFile(payload)
	elseif (payload.mode == "nvs_browser") then
		self:BuildNvsBrowser(payload)
	elseif (payload.mode == "nvs_file") then
		self:BuildNvsFile(payload)
	else
		self:BuildLogView(payload)
	end
end

function PANEL:CreateLogRichText()
	if (IsValid(self.logText)) then
		return self.logText
	end

	self.logText = self.logHost:Add("RichText")
	self.logText:Dock(FILL)
	self.logText:DockMargin(4, 4, 4, 4)
	self.logText:SetVerticalScrollbarEnabled(true)
	self.logText.PerformLayout = function(panel, w, h)
		if (panel.SetFontInternal) then
			panel:SetFontInternal(FONT_LOG)
		end

		panel:SetFGColor(COLOR_TEXT)
	end
	self.logText.Paint = function(panel, w, h)
		surface.SetDrawColor(COLOR_BG)
		surface.DrawRect(0, 0, w, h)
	end

	if (self.logText.SetFontInternal) then
		self.logText:SetFontInternal(FONT_LOG)
	end

	if (self.logText.SetMaximumCharCount) then
		self.logText:SetMaximumCharCount(LOG_RICHTEXT_CHAR_LIMIT)
	end

	return self.logText
end

function PANEL:AppendPlainLogLine(line)
	if (line == nil or line == "") then
		return
	end

	if (self._logPlainText and self._logPlainText != "") then
		self._logPlainText = self._logPlainText .. "\n" .. line
	else
		self._logPlainText = line
	end
end

function PANEL:GetStreamEntryName(payload)
	payload = payload or self.payload or {}

	if (payload.displayName and payload.displayName != "") then
		return payload.displayName
	end

	if (payload.label and payload.label != "") then
		return payload.label
	end

	if (payload.title and payload.title != "") then
		return payload.title
	end

	return "Recording"
end

function PANEL:UpdateStreamStatus(count)
	if (!IsValid(self.subtitle)) then
		return
	end

	self.subtitle:SetText(string.format("Loading recording... %d entries received", count or 0))
end

function PANEL:SetStreamLoadCompleteSubtitle(payload)
	if (!IsValid(self.subtitle)) then
		return
	end

	self.subtitle:SetText(self:GetStreamEntryName(payload) .. " Load Complete")
end

function PANEL:ApplyLogViewChrome(payload)
	payload = payload or {}
	local logs = payload.logs or {}

	if (#logs == 0 and istable(payload.entries) and #payload.entries > 0) then
		logs = payload.entries
		payload.logs = logs
	end

	if (payload.isRadioIntercept) then
		logs = ix.spy.FlattenRadioInterceptLogs({
			isRadioIntercept = true,
			channels = payload.channels or {},
		})
		payload.logs = logs
	end

	local viewer = LocalPlayer():GetCharacter()

	self.identifyButton:SetVisible(ix.spy.LogsHaveIdentifiableSpeakers(logs, payload.speakerNames))
	self.translateButton:SetVisible(ix.spy.LogsViewerCanLanguageWork(logs, viewer))
	self.transcribeButton:SetVisible(#logs > 0)
	self.copyButton:SetVisible(true)
	self:UpdateRadioViewToggle(payload)
end

function PANEL:ApplyFileViewSubtitle(payload)
	payload = payload or {}

	if (payload.mode == "receiver_file") then
		local subtitle = payload.displayName or "Intercept File"

		if (payload.transmitterLabel and payload.transmitterLabel != "" and payload.transmitterLabel != payload.displayName) then
			subtitle = subtitle .. "  |  Transmitter: " .. payload.transmitterLabel
		end

		self.subtitle:SetText(subtitle)

		return
	end

	if (payload.mode == "nvs_file") then
		local subtitle = payload.displayName or "Archive"

		if (payload.sourceLabel and payload.sourceLabel != "" and payload.sourceLabel != payload.displayName) then
			subtitle = subtitle .. "  |  Source: " .. payload.sourceLabel
		end

		self.subtitle:SetText(subtitle)
	end
end

function PANEL:BeginLogStream(meta)
	meta = table.Copy(meta or {})

	self._isStreaming = true
	self._streamEntryCount = 0
	self._streamChannelHeaders = {}
	self.payload = meta
	self.payload.logs = self.payload.logs or {}
	self.payload.entries = self.payload.entries or {}
	self.payload.channels = self.payload.channels or {}
	self.payload.speakerNames = self.payload.speakerNames or {}
	self._logPlainText = ""

	if (IsValid(self.list)) then
		self.list:Remove()
		self.list = nil
	end

	self:UpdateChrome(meta.mode or "local")
	self:SetTitle(meta.title or "Recording Playback")
	self.backButton:SetVisible(meta.mode == "receiver_file" or meta.mode == "nvs_file")
	self.identifyButton:SetVisible(false)
	self.translateButton:SetVisible(false)
	self.transcribeButton:SetVisible(false)
	self.copyButton:SetVisible(false)
	self:UpdateRadioViewToggle(meta)

	if (meta.mode == "receiver_file") then
		self:SetTitle("Intercept File: " .. (meta.displayName or "Intercept File"))
	elseif (meta.mode == "nvs_file") then
		self:SetTitle("NVS Archive: " .. (meta.displayName or "Archive"))
	end

	local richText = self:CreateLogRichText()
	richText:SetText("")

	if (meta.label and meta.label != "") then
		appendColored(richText, COLOR_META, "Cassette label: " .. meta.label .. "\n\n")
		self:AppendPlainLogLine("Cassette label: " .. meta.label)
		self:AppendPlainLogLine("")
	end

	appendColored(richText, COLOR_MUTED, "Loading entries...\n")
	self:UpdateStreamStatus(0)
end

function PANEL:AppendStreamLogEntries(entries, opts)
	opts = opts or {}

	if (!self._isStreaming or !istable(entries) or #entries == 0) then
		return
	end

	local richText = self:CreateLogRichText()
	local scroll = captureRichTextScroll(richText)
	local viewer = LocalPlayer():GetCharacter()
	local speakerNames = self.payload.speakerNames or {}

	if (opts.sectionHeader and opts.sectionHeader != "") then
		local channelColor = opts.channelKey and ix.spy.GetRadioChannelColor(opts.channelKey) or COLOR_MUTED

		appendColored(richText, channelColor, opts.sectionHeader .. "\n")
		self:AppendPlainLogLine(opts.sectionHeader)
	end

	for _, entry in ipairs(entries) do
		if (opts.includeChannelTag and opts.channelKey) then
			local channelTag = ix.spy.GetRadioChannelShortTag(opts.channelKey)

			appendColored(richText, ix.spy.GetRadioChannelColor(opts.channelKey), string.format("[%s] ", channelTag))
		end

		self:AppendPlainLogLine(appendLogEntryRichText(richText, entry, speakerNames, viewer, self._streamEntryCount + 1))
		self._streamEntryCount = self._streamEntryCount + 1
	end

	timer.Simple(0, function()
		if (!IsValid(self) or !IsValid(richText)) then
			return
		end

		restoreRichTextScroll(richText, scroll)
		self:UpdateStreamStatus(self._streamEntryCount)
	end)
end

function PANEL:AppendStreamChannelPiece(piece)
	piece = piece or {}
	local channelKey = tostring(piece.channelKey or "")
	local logs = istable(piece.logs) and piece.logs or {}

	if (channelKey != "" and istable(piece.speakerNames)) then
		self.payload.speakerNames = table.Merge(self.payload.speakerNames or {}, piece.speakerNames)
	end

	if (#logs == 0) then
		return
	end

	if (self.payload.isRadioIntercept and self.payload.radioLogMerged == true) then
		self:AppendStreamLogEntries(logs, {
			channelKey = channelKey,
			includeChannelTag = true,
		})

		return
	end

	if (channelKey != "" and !self._streamChannelHeaders[channelKey]) then
		self._streamChannelHeaders[channelKey] = true

		self:AppendStreamLogEntries(logs, {
			channelKey = channelKey,
			sectionHeader = string.format("--- %s ---", ix.spy.GetRadioChannelLabel(channelKey)),
		})

		return
	end

	self:AppendStreamLogEntries(logs)
end

function PANEL:FinishLogStream(payload)
	payload = payload or {}

	self._isStreaming = false
	self.payload = payload

	local logs = payload.logs or {}

	if (#logs == 0 and istable(payload.entries) and #payload.entries > 0) then
		logs = payload.entries
		payload.logs = logs
	end

	local hasContent = false

	if (payload.isRadioIntercept) then
		for _, channelKey in ipairs(ix.spy.RADIO_CHANNEL_ORDER) do
			local channel = ix.spy.GetRadioInterceptChannel(payload.channels or {}, channelKey)
			local channelLogs = istable(channel) and channel.logs or {}

			if (#channelLogs > 0) then
				hasContent = true
				break
			end
		end
	else
		hasContent = #logs > 0
	end

	if (!hasContent) then
		local richText = self:CreateLogRichText()

		if (IsValid(richText)) then
			richText:SetText("")

			if (payload.label and payload.label != "") then
				appendColored(richText, COLOR_META, "Cassette label: " .. payload.label .. "\n\n")
			end

			appendColored(richText, COLOR_MUTED, "No recordings stored.")
		end

		self._logPlainText = ""
	else
		local viewer = LocalPlayer():GetCharacter()

		self:BuildLogText(logs, payload.speakerNames or {}, payload.label, viewer, payload)
	end

	self:ApplyLogViewChrome(payload)
	self:SetStreamLoadCompleteSubtitle(payload)
end

function PANEL:BuildLogText(logs, speakerNames, heading, viewer, payload)
	local richText = self:CreateLogRichText()

	payload = payload or {}

	if (payload.isRadioIntercept) then
		self._logPlainText = ix.spy.FillRadioInterceptRichText(
			richText,
			payload.channels or {},
			speakerNames,
			heading,
			viewer,
			payload.radioLogMerged
		)
	else
		self._logPlainText = ix.spy.FillLogRichText(richText, logs, speakerNames, heading, viewer)
	end
end

function PANEL:UpdateRadioViewToggle(payload)
	payload = payload or {}

	if (!payload.isRadioIntercept or payload.receiverID == nil or payload.receiverID == "") then
		if (IsValid(self.radioViewToggle)) then
			self.radioViewToggle:SetVisible(false)
		end

		return
	end

	if (!IsValid(self.radioViewToggle)) then
		return
	end

	local merged = payload.radioLogMerged == true

	self.radioViewToggle:SetVisible(true)
	self.radioViewToggle:SetText(merged and "Show By Channel" or "Show Combined")
	self.radioViewToggle.DoClick = function()
		netstream.Start("ixSpySetReceiverRadioLogMerged", payload.receiverID, merged and 0 or 1, tostring(payload.deviceKey or ""))
	end
end

function PANEL:BuildLogView(payload)
	local logs = payload.logs or {}
	local viewer = LocalPlayer():GetCharacter()

	self:ApplyLogViewChrome(payload)
	self:BuildLogText(logs, payload.speakerNames or {}, payload.label, viewer, payload)
end

function PANEL:AddDeviceActionButton(parent, text, width, onClick)
	local button = parent:Add("DButton")
	button:SetText(text)
	button:SetFont(FONT_BUTTON)
	button:Dock(RIGHT)
	button:DockMargin(4, 4, 0, 4)
	sizeButton(button, width or 72)
	button.DoClick = onClick

	return button
end

function PANEL:PromptRenameDevice(receiverID, deviceKey, currentName)
	Derma_StringRequest(
		"Rename Intercept File",
		"Enter a name for this intercept file:",
		currentName or "",
		function(text)
			netstream.Start("ixSpySetReceiverDeviceAlias", receiverID, deviceKey, text)
		end
	)
end

function PANEL:PromptRenameNvsArchive(itemID, archiveKey, currentName)
	Derma_StringRequest(
		"Rename Archive",
		"Enter a name for this NVS archive:",
		currentName or "",
		function(text)
			netstream.Start("ixSpySetNvsArchiveName", itemID, archiveKey, text)
		end
	)
end

function PANEL:BuildNvsBrowser(payload)
	self.list = self.logHost:Add("DScrollPanel")
	self.list:Dock(FILL)
	self.list:DockMargin(4, 4, 4, 4)

	local archives = payload.archives or {}

	if (#archives == 0) then
		local empty = self.list:Add("DLabel")
		empty:Dock(TOP)
		empty:DockMargin(8, 8, 8, 8)
		empty:SetText("No archives stored. Use Copy or Move Recording to Module from the item menu.")
		empty:SetFont(FONT_TITLE)
		empty:SetTextColor(COLOR_MUTED)
		empty:SetWrap(true)
		empty:SetAutoStretchVertical(true)

		return
	end

	local moduleID = payload.itemID

	for _, archive in ipairs(archives) do
		local row = self.list:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(72)
		row:DockMargin(0, 0, 0, 6)
		row.Paint = function(panel, w, h)
			surface.SetDrawColor(COLOR_ROW)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(COLOR_NVS_DIM)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		self:AddDeviceActionButton(row, "Delete", 64, function()
			ix.spy.ConfirmDestroyRecord(function()
				netstream.Start("ixSpyDeleteNvsArchive", moduleID, archive.key)
			end)
		end)

		self:AddDeviceActionButton(row, "Move", 56, function()
			ix.spy.OpenNvsExportMenu(moduleID, archive.key, archive.displayName, true)
		end)

		self:AddDeviceActionButton(row, "Copy", 56, function()
			ix.spy.OpenNvsExportMenu(moduleID, archive.key, archive.displayName, false)
		end)

		self:AddDeviceActionButton(row, "Rename", 64, function()
			self:PromptRenameNvsArchive(moduleID, archive.key, archive.displayName)
		end)

		self:AddDeviceActionButton(row, "Open", 56, function()
			netstream.Start("ixSpyOpenNvsArchive", moduleID, archive.key)
		end)

		local info = row:Add("DPanel")
		info:Dock(FILL)
		info:DockMargin(8, 6, 8, 6)
		info.Paint = function() end

		local title = info:Add("DLabel")
		title:Dock(TOP)
		title:SetFont(FONT_TITLE)
		title:SetTextColor(COLOR_NVS)
		title:SetText(archive.displayName or ("Archive #" .. archive.key))
		title:SizeToContents()

		local detail = info:Add("DLabel")
		detail:Dock(TOP)
		detail:DockMargin(0, 2, 0, 0)
		detail:SetFont(FONT_LOG)
		detail:SetTextColor(COLOR_MUTED)
		detail:SetWrap(true)
		detail:SetAutoStretchVertical(true)

		local detailText = string.format("%d entries", archive.count or 0)

		if (archive.sourceLabel and archive.sourceLabel != "" and archive.sourceLabel != archive.displayName) then
			detailText = detailText .. " | Source: " .. archive.sourceLabel
		end

		detail:SetText(detailText)
	end
end

function PANEL:BuildNvsFile(payload)
	self.backButton:SetVisible(true)

	local displayName = payload.displayName or "Archive"
	self:SetTitle("NVS Archive: " .. displayName)
	self:ApplyFileViewSubtitle(payload)
	self:BuildLogView(payload)
end

function PANEL:BuildReceiverBrowser(payload)
	self.list = self.logHost:Add("DScrollPanel")
	self.list:Dock(FILL)
	self.list:DockMargin(4, 4, 4, 4)

	local devices = payload.devices or {}

	if (#devices == 0) then
		local empty = self.list:Add("DLabel")
		empty:Dock(TOP)
		empty:DockMargin(8, 8, 8, 8)
		empty:SetText("No active transmitters or stored intercepts on this frequency.")
		empty:SetFont(FONT_TITLE)
		empty:SetTextColor(COLOR_MUTED)
		empty:SetWrap(true)
		empty:SetAutoStretchVertical(true)

		return
	end

	local receiverID = payload.receiverID

	for _, device in ipairs(devices) do
		local row = self.list:Add("DPanel")
		row:Dock(TOP)
		row:SetTall(72)
		row:DockMargin(0, 0, 0, 6)
		row.Paint = function(panel, w, h)
			surface.SetDrawColor(panel:IsHovered() and COLOR_ROW_HOVER or COLOR_ROW)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(device.active and COLOR_ACTIVE or COLOR_INACTIVE)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end

		if (device.deviceKind != "radio") then
			if (device.active) then
				self:AddDeviceActionButton(row, "Disable", 64, function()
					netstream.Start("ixSpySetTransmitterArmed", receiverID, device.sourceItemID or device.key, 0)
				end)
			else
				self:AddDeviceActionButton(row, "Enable", 64, function()
					netstream.Start("ixSpySetTransmitterArmed", receiverID, device.sourceItemID or device.key, 1)
				end)
			end
		end

		self:AddDeviceActionButton(row, "Clear", 56, function()
			if ((device.count or 0) <= 0) then
				LocalPlayer():Notify("There are no stored entries to clear.")

				return
			end

			ix.spy.ConfirmDestroyRecord(function()
				netstream.Start("ixSpyClearReceiverDeviceLogs", receiverID, device.key)
			end)
		end)

		self:AddDeviceActionButton(row, "Rename", 64, function()
			self:PromptRenameDevice(receiverID, device.key, device.displayName)
		end)

		self:AddDeviceActionButton(row, "Open", 56, function()
			if ((device.count or 0) <= 0) then
				LocalPlayer():Notify("No stored entries for this transmitter yet.")

				return
			end

			self:OpenReceiverDevice(receiverID, device)
		end)

		local info = row:Add("DPanel")
		info:Dock(FILL)
		info:DockMargin(8, 6, 8, 6)
		info.Paint = function() end

		local title = info:Add("DLabel")
		title:Dock(TOP)
		title:SetFont(FONT_TITLE)
		title:SetTextColor(device.active and COLOR_ACTIVE or COLOR_INACTIVE)
		title:SetText(device.displayName or ("Intercept #" .. device.key))
		title:SizeToContents()

		local detail = info:Add("DLabel")
		detail:Dock(TOP)
		detail:DockMargin(0, 2, 0, 0)
		detail:SetFont(FONT_LOG)
		detail:SetTextColor(COLOR_MUTED)
		detail:SetWrap(true)
		detail:SetAutoStretchVertical(true)

		local transmitter = device.transmitterLabel or ""
		local statusText

		if (device.deviceKind == "radio") then
			statusText = device.active and "Frequency in use" or "Frequency idle"
		else
			statusText = device.active and "Transmitting" or "Inactive"
		end

		local detailText = string.format("%s | %d entries", statusText, device.count or 0)

		if (transmitter != "" and transmitter != device.displayName) then
			detailText = detailText .. " | Transmitter: " .. transmitter
		end

		detail:SetText(detailText)
	end
end

function PANEL:BuildReceiverFile(payload)
	self.backButton:SetVisible(true)

	local displayName = payload.displayName or "Intercept File"
	self:SetTitle("Intercept File: " .. displayName)
	self:ApplyFileViewSubtitle(payload)
	self:BuildLogView(payload)
end

vgui.Register("ixSpyLogViewer", PANEL, "DFrame")

function ix.spy.OnViewLogsStreamMeta(meta)
	if (!istable(meta)) then
		return
	end

	local client = LocalPlayer()

	if (IsValid(client)) then
		client:Notify("Loading recording...")
	end

	local panel = IsValid(PLUGIN.logPanel) and PLUGIN.logPanel or vgui.Create("ixSpyLogViewer")

	panel:BeginLogStream(meta)
	PLUGIN.logPanel = panel
end

function ix.spy.OnViewLogsStreamLogs(entries)
	local panel = PLUGIN.logPanel

	if (!IsValid(panel) or !panel._isStreaming or !istable(entries)) then
		return
	end

	panel:AppendStreamLogEntries(entries)
end

function ix.spy.OnViewLogsStreamChannel(piece)
	local panel = PLUGIN.logPanel

	if (!IsValid(panel) or !panel._isStreaming) then
		return
	end

	panel:AppendStreamChannelPiece(piece)
end

function ix.spy.OnViewLogsStreamDone(payload)
	if (!istable(payload)) then
		return
	end

	local panel = PLUGIN.logPanel
	local streamed = IsValid(panel) and panel._isStreaming

	if (streamed) then
		panel:FinishLogStream(payload)
	else
		panel = IsValid(panel) and panel or vgui.Create("ixSpyLogViewer")
		panel:SetPayload(payload)
		PLUGIN.logPanel = panel
	end

	local client = LocalPlayer()

	if (IsValid(client)) then
		client:Notify("Recording loaded.")
	end
end

netstream.Hook("ixSpyViewLogs", function(payload)
	if (!istable(payload)) then
		return
	end

	local panel = IsValid(PLUGIN.logPanel) and PLUGIN.logPanel or vgui.Create("ixSpyLogViewer")
	panel:SetPayload(payload)
end)
