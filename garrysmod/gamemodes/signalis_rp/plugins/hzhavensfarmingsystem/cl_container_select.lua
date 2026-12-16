net.Receive(ix.farm.NET.OPEN_WATER, function()
	local zoneId = net.ReadString()
	local n = net.ReadUInt(16)
	local choices = {}

	for i = 1, n do
		choices[i] = {
			id = net.ReadUInt(32),
			label = net.ReadString(),
			isWateringCan = net.ReadBool(),
		}
	end

	local frameW = math.min(520, ScrW() * 0.45)
	local frameH = 188

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Growing Zone — Watering")
	frame:SetSize(frameW, frameH)
	frame:Center()
	frame:MakePopup()

	local prompt = frame:Add("DLabel")
	prompt:SetPos(12, 32)
	prompt:SetWide(frameW - 24)
	prompt:SetText("Select a container to use for watering crops. Right-click soil or a plant with hands to open this menu.")
	prompt:SetWrap(true)
	prompt:SetAutoStretchVertical(true)

	local combo = frame:Add("DComboBox")
	combo:SetPos(12, 72)
	combo:SetSize(frameW - 24, 24)

	if n > 0 then
		combo:SetValue("Select a container…")

		for _, row in ipairs(choices) do
			combo:AddChoice(row.label, row.id)
		end

		for idx, row in ipairs(choices) do
			if row.isWateringCan then
				combo:ChooseOptionID(idx)

				break
			end
		end
	else
		combo:SetValue("No containers with water")
		combo:SetEnabled(false)
	end

	local btnY = frameH - 44
	local margin = 12
	local btnGap = 8
	local btnW = math.floor((frameW - margin * 2 - btnGap) / 2)

	local cancelBtn = frame:Add("DButton")
	cancelBtn:SetText("Cancel")
	cancelBtn:SetPos(margin, btnY)
	cancelBtn:SetSize(btnW, 28)
	cancelBtn.DoClick = function()
		frame:Close()
	end

	local okBtn = frame:Add("DButton")
	okBtn:SetText("Start watering")
	okBtn:SetPos(margin + btnW + btnGap, btnY)
	okBtn:SetSize(btnW, 28)
	okBtn:SetEnabled(n > 0)

	function okBtn:DoClick()
		if n <= 0 then
			LocalPlayer():Notify("You have no suitable containers.")

			return
		end

		local _, data = combo:GetSelected()

		if not data then
			LocalPlayer():Notify("Choose a container from the list.")

			return
		end

		net.Start(ix.farm.NET.WATER_CONFIRM)
			net.WriteString(zoneId)
			net.WriteUInt(data, 32)
		net.SendToServer()

		frame:Close()
	end
end)
