if not CLIENT then
	return
end

ix.farm = ix.farm or {}

function ix.farm.FindClientZoneAndCell(worldPos)
	for _, zone in pairs(ix.farm.GetClientZones()) do
		local gx, gy, cell = ix.farm.WorldToCell(zone, worldPos)

		if gx then
			return zone, gx, gy, cell
		end
	end
end

local function sendPlantInteract(action, zoneId, gx, gy, plantId, itemId)
	net.Start(ix.farm.NET.PLANT_INTERACT)
		net.WriteString(action)
		net.WriteString(zoneId or "")
		net.WriteInt(gx or 0, 16)
		net.WriteInt(gy or 0, 16)
		net.WriteString(plantId or "")
		net.WriteUInt(itemId or 0, 32)
	net.SendToServer()
end

function ix.farm.BuildRegionInteractOptions(zone, gx, gy, plant)
	local options = {}
	local stage = plant and plant.stage

	if stage == ix.farm.STAGE.ROTTEN then
		options["Remove Rotten Plant"] = function()
			sendPlantInteract("remove_rotten", zone.id, gx, gy, plant and plant.id)

			return false
		end
	end

	if stage and ix.farm.IsHarvestable(stage) then
		options["Harvest"] = function()
			sendPlantInteract("harvest", zone.id, gx, gy, plant and plant.id)

			return false
		end
	end

	options["Water Plant"] = function()
		sendPlantInteract("water", zone.id, gx, gy, plant and plant.id)

		return false
	end

	if plant then
		options["View Growth Status"] = function()
			sendPlantInteract("status", zone.id, gx, gy, plant.id)

			return false
		end
	end

	return options
end

function ix.farm.OpenRegionInteractMenu(zone, gx, gy, plant)
	if not zone or not gx then
		return false
	end

	local options = ix.farm.BuildRegionInteractOptions(zone, gx, gy, plant)

	if table.IsEmpty(options) then
		return false
	end

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Growing Zone")
	frame:SetSize(math.min(360, ScrW() * 0.35), 160 + table.Count(options) * 30)
	frame:Center()
	frame:MakePopup()

	local y = 32

	for label, callback in pairs(options) do
		local btn = frame:Add("DButton")
		btn:SetText(label)
		btn:SetPos(12, y)
		btn:SetSize(frame:GetWide() - 24, 28)
		btn.DoClick = function()
			if isfunction(callback) then
				callback()
			end

			frame:Close()
		end

		y = y + 34
	end

	return true
end

local function contextMenuOpen()
	return g_ContextMenu and g_ContextMenu:IsVisible()
end

hook.Add("PlayerButtonDown", "ixFarmPlantAdminMenu", function(ply, button)
	if ply ~= LocalPlayer() or button ~= MOUSE_RIGHT or not contextMenuOpen() then
		return
	end

	if not ply:IsAdmin() then
		return
	end

	local tr = ply:GetEyeTrace()
	local ent = tr.Entity

	if not IsValid(ent) or ent:GetClass() ~= ix.farm.PLANT_CLASS or not isfunction(ent.GetAdminEntityMenu) then
		return
	end

	local options = ent:GetAdminEntityMenu(ply)

	if table.IsEmpty(options) then
		return
	end

	ix.menu.Open(options, ent)
end)

local function tryOpenRegionInteractMenu()
	if ix.menu.IsOpen() then
		return
	end

	local client = LocalPlayer()

	if not IsValid(client) or not client:GetCharacter() then
		return
	end

	local tr = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * 96,
		filter = client,
	})

	if IsValid(tr.Entity) and tr.Entity:GetClass() == ix.farm.PLANT_CLASS then
		return
	end

	local zone, gx, gy = ix.farm.FindClientZoneAndCell(tr.HitPos)

	if not zone then
		return
	end

	local plant = ix.farm.FindPlantInCell(zone, gx, gy)

	ix.farm.OpenRegionInteractMenu(zone, gx, gy, plant)
end

function PLUGIN:KeyRelease(client, key)
	if client ~= LocalPlayer() or key ~= IN_USE then
		return
	end

	timer.Simple(0, tryOpenRegionInteractMenu)
end

net.Receive(ix.farm.NET.OPEN_WATER_PICK, function()
	local zoneId = net.ReadString()
	local gx = net.ReadInt(16)
	local gy = net.ReadInt(16)
	local plantId = net.ReadString()
	local n = net.ReadUInt(16)
	local choices = {}

	for i = 1, n do
		choices[i] = {
			id = net.ReadUInt(32),
			label = net.ReadString(),
			isWateringCan = net.ReadBool(),
		}
	end

	if n <= 0 then
		LocalPlayer():Notify("You have no suitable containers.")

		return
	end

	if n == 1 then
		sendPlantInteract("water", zoneId, gx, gy, plantId, choices[1].id)

		return
	end

	local frameW = math.min(420, ScrW() * 0.4)
	local frame = vgui.Create("DFrame")
	frame:SetTitle("Water Plant")
	frame:SetSize(frameW, 140)
	frame:Center()
	frame:MakePopup()

	local combo = frame:Add("DComboBox")
	combo:SetPos(12, 36)
	combo:SetSize(frameW - 24, 24)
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

	local okBtn = frame:Add("DButton")
	okBtn:SetText("Water")
	okBtn:SetPos(12, 88)
	okBtn:SetSize(frameW - 24, 28)
	okBtn.DoClick = function()
		local _, data = combo:GetSelected()

		if not data then
			LocalPlayer():Notify("Choose a container.")

			return
		end

		sendPlantInteract("water", zoneId, gx, gy, plantId, data)
		frame:Close()
	end
end)
