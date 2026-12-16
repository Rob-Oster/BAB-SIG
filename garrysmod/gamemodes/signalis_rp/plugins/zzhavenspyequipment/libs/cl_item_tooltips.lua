local PLUGIN = PLUGIN

local GATED_ROW_BG = Color(50, 150, 100, 255)

local function appendGatedRows(tooltip, anchor, prefix, lines)
	for index, text in ipairs(lines) do
		local rowID = prefix .. index
		local row = tooltip:AddRowAfter(anchor, rowID)

		row:SetText(text)
		row:SetBackgroundColor(GATED_ROW_BG)
		row:SizeToContents()

		anchor = rowID
	end

	return anchor
end

local function collectGatedLines(item, character)
	local uid = item.uniqueID
	local lines = {}

	if (uid == "fst82") then
		for _, line in ipairs(ix.spy.GetFst82TechnicalTooltipLines(item, character)) do
			lines[#lines + 1] = line
		end

		for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, 0, {showStorage = false}, character)) do
			lines[#lines + 1] = line
		end
	elseif (uid == "dkr12") then
		for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, ix.spy.GetItemStoredCount(item), nil, character)) do
			lines[#lines + 1] = line
		end
	elseif (uid == "gest_kabel") then
		for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, ix.spy.GetItemStoredCount(item), nil, character)) do
			lines[#lines + 1] = line
		end
	elseif (uid == "kas_logger") then
		for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, ix.spy.GetLoggerStoredCount(item), nil, character)) do
			lines[#lines + 1] = line
		end
	elseif (uid == "kas_band") then
		for _, line in ipairs(ix.spy.GetRecordingGatedTooltipLines(item, ix.spy.GetItemStoredCount(item), {showStatus = false}, character)) do
			lines[#lines + 1] = line
		end
	elseif (uid == "nvs_modul") then
		for _, line in ipairs(ix.spy.GetNvsGatedTooltipLines(item, character)) do
			lines[#lines + 1] = line
		end
	end

	return lines
end

function PLUGIN:PopulateItemTooltip(tooltip, item)
	if (!item or !item.uniqueID) then
		return
	end

	local character = ix.spy.GetTooltipViewerCharacter(item)
	local lines = collectGatedLines(item, character)

	if (ix.spy.CanDetectParasiteDevice(item, LocalPlayer())) then
		lines[#lines + 1] = ix.spy.PARASITE_TOOLTIP_LINE
	end

	if (#lines == 0) then
		return
	end

	local rowPrefix = "spyGated_" .. item.uniqueID .. "_"
	appendGatedRows(tooltip, "name", rowPrefix, lines)

	if (tooltip.SizeToContents) then
		tooltip:SizeToContents()
	end
end
