ix.spy = ix.spy or {}

function ix.spy.ConfirmDestroyRecord(onConfirm)
	Derma_Query(
		ix.spy.DELETE_RECORD_CONFIRM or "Are you sure you want to delete this record?",
		"Delete Record",
		"Delete",
		function()
			if (isfunction(onConfirm)) then
				onConfirm()
			end
		end,
		"Cancel"
	)
end

function ix.spy.PaintRecordingIndicator(item, w, h)
	if (!item or !item.GetData) then
		return
	end

	if (item:GetData("recording")) then
		surface.SetDrawColor(220, 40, 40, 220)
		surface.DrawRect(w - 10, h - 10, 6, 6)
	elseif (item:GetData("enabled")) then
		surface.SetDrawColor(80, 200, 80, 220)
		surface.DrawRect(w - 10, h - 10, 6, 6)
	end
end

function ix.spy.OpenInsertTapeMenu(logger, client)
	if (!logger or logger.uniqueID != "kas_logger") then
		return
	end

	client = client or LocalPlayer()
	ix.spy.ResolveItemEntity(logger)

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	local options = {}

	for _, tape in pairs(inventory and inventory:GetItems() or {}) do
		if (tape.uniqueID == "kas_band" and select(1, ix.spy.CanInsertTapeIntoLogger(logger, tape, client))) then
			options[#options + 1] = {
				id = tape:GetID(),
				label = tape:GetName(),
			}
		end
	end

	local frameW = math.min(420, ScrW() * 0.4)
	local margin = 12
	local promptTop = 32
	local promptH = 52
	local gap = 14
	local comboH = 24
	local btnH = 28
	local btnGap = 8
	local comboY = promptTop + promptH + gap
	local btnY = comboY + comboH + 20
	local frameH = btnY + btnH + margin

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Insert Cassette")
	frame:SetSize(frameW, frameH)
	frame:Center()
	frame:MakePopup()

	local prompt = frame:Add("DLabel")
	prompt:SetPos(margin, promptTop)
	prompt:SetSize(frameW - margin * 2, promptH)
	prompt:SetFont("ixSmallFont")
	prompt:SetText("Select a KAS-Band cassette from your inventory to load into this recorder.")
	prompt:SetWrap(true)
	prompt:SetAutoStretchVertical(false)
	prompt:SetContentAlignment(4)

	local combo = frame:Add("DComboBox")
	combo:SetPos(margin, comboY)
	combo:SetSize(frameW - margin * 2, comboH)

	if (#options > 0) then
		combo:SetValue("Select a cassette…")

		for _, option in ipairs(options) do
			combo:AddChoice(option.label, option.id)
		end
	else
		combo:SetValue("No cassettes available")
		combo:SetEnabled(false)
	end

	local btnW = math.floor((frameW - margin * 2 - btnGap) / 2)

	local closeBtn = frame:Add("DButton")
	closeBtn:SetText("Close")
	closeBtn:SetFont("ixSmallFont")
	closeBtn:SetPos(margin, btnY)
	closeBtn:SetSize(btnW, btnH)
	closeBtn.DoClick = function()
		frame:Close()
	end

	local insertBtn = frame:Add("DButton")
	insertBtn:SetText("Insert")
	insertBtn:SetFont("ixSmallFont")
	insertBtn:SetPos(margin + btnW + btnGap, btnY)
	insertBtn:SetSize(btnW, btnH)
	insertBtn:SetEnabled(#options > 0)

	function insertBtn:DoClick()
		if (#options == 0) then
			client:Notify("You have no cassettes that can be inserted.")

			return
		end

		local _, tapeID = combo:GetSelected()

		if (!tapeID) then
			client:Notify("Choose a cassette from the list.")

			return
		end

		netstream.Start("ixSpyInsertTape", logger:GetID(), tapeID)
		frame:Close()
	end
end
