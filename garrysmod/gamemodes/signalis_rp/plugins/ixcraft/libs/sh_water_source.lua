
local PLUGIN = PLUGIN

PLUGIN.waterSourceRange = 200
PLUGIN.waterSourceRangeSqr = 200 * 200
PLUGIN.waterSourceSipLiters = PLUGIN.waterSourceSipLiters or 0.125

local NET_OPEN = "ixCraftWaterFillOpen"
local NET_CONFIRM = "ixCraftWaterFillConfirm"
local NET_SIP = "ixCraftWaterSip"

if SERVER then
	util.AddNetworkString(NET_OPEN)
	util.AddNetworkString(NET_CONFIRM)
	util.AddNetworkString(NET_SIP)
end

local function normalizeSubstanceId(s)
	if not s then
		return nil
	end

	s = string.lower(string.Trim(tostring(s)))

	if s == "" then
		return nil
	end

	return s
end

--- Substance ixcraft water_source stations dispense (ix.config "Water Source Provides").
function PLUGIN:GetWaterSourceSubstanceId()
	local cfg = ix.config.Get("waterSourceProvides", "dirty_water")
	local sid = normalizeSubstanceId(cfg)

	if not sid or not ix.thermo or not ix.thermo.GetSubstance(sid) then
		sid = "dirty_water"
	end

	return sid
end

function PLUGIN:IsWaterSourceStation(meta)
	if not meta or not meta.provides then
		return false
	end

	local p = meta.provides

	return istable(p) and table.HasValue(p, "water_source") or p == "water_source"
end

--- Empty liquid container compatible with substance, or same substance with free volume.
function PLUGIN:ItemEligibleForWaterFill(item, substanceId)
	if not (ix.thermo and ix.thermo.IsThermoContainer and ix.thermo.IsThermoContainer(item)) then
		return false
	end

	if not substanceId or not ix.thermo.ItemCanStoreSubstance(item, substanceId) then
		return false
	end

	local cap = ix.thermo.GetCapacityLiters(item)

	if cap <= 0 then
		return false
	end

	local cur = ix.thermo.GetCurrentVolume(item)

	if cur >= cap - 1e-6 then
		return false
	end

	local held = ix.thermo.GetStoredSubstanceID(item)

	if not held or held == "" then
		return true
	end

	return held == substanceId
end

local function validateWaterSourceUse(client, ent)
	if not (IsValid(client) and client:IsPlayer() and IsValid(ent)) then
		return false
	end

	if not (ent:GetClass():sub(1, 11) == "ix_station_") then
		return false
	end

	local meta = ent.GetStationTable and ent:GetStationTable() or nil

	if not (meta and PLUGIN:IsWaterSourceStation(meta)) then
		return false
	end

	if client:GetPos():DistToSqr(ent:GetPos()) > PLUGIN.waterSourceRangeSqr then
		client:Notify("You are too far from this water source.")

		return false
	end

	return true
end

if SERVER then
	function PLUGIN:OpenWaterFillMenu(client, stationEnt)
		if not (IsValid(client) and client:IsPlayer() and IsValid(stationEnt)) then
			return
		end

		local meta = (stationEnt.GetStationTable and stationEnt:GetStationTable()) or nil

		if not (meta and self:IsWaterSourceStation(meta)) then
			return
		end

		if client:GetPos():DistToSqr(stationEnt:GetPos()) > self.waterSourceRangeSqr then
			client:Notify("You are too far from this water source.")

			return
		end

		local char = client:GetCharacter()

		if not char then
			return
		end

		local inv = char:GetInventory()

		if not inv or not inv.GetItems then
			return
		end

		local substanceId = self:GetWaterSourceSubstanceId()
		local subs = ix.thermo.GetSubstance(substanceId)
		local subName = subs and subs.name or substanceId
		local rows = {}
		local KIND_ITEM = 0
		local KIND_TANK = 1

		for _, item in pairs(inv:GetItems()) do
			if self:ItemEligibleForWaterFill(item, substanceId) and item.id then
				local cap = ix.thermo.GetCapacityLiters(item)
				local cur = ix.thermo.GetCurrentVolume(item)
				local free = math.max(cap - cur, 0)
				local itemLabel = item.GetName and item:GetName() or item.name or item.uniqueID
				local volFmt = (ix.thermo.FormatVolume and ix.thermo.FormatVolume(free)) or string.format("%.3f L", free)
				rows[#rows + 1] = {
					kind = KIND_ITEM,
					id = item.id,
					label = string.format("%s (%s free)", itemLabel, volFmt),
				}
			end
		end

		-- World tanks only. A tank mounted on the caller's back is character data, not a fill target.
		local mnhr = ix.plugin.Get("mnhrsuitrack")
		local tankRange = (mnhr and tonumber(mnhr.tankSinkFillRange)) or self.waterSourceRange or 200

		if mnhr and mnhr.GetNearbyFillableTankEntities then
			for _, tank in ipairs(mnhr:GetNearbyFillableTankEntities(client, substanceId, tankRange)) do
				local store = mnhr.GetTankEntityStore and mnhr:GetTankEntityStore(tank, false)
				local cap = (store and ix.thermo.GetCapacityLiters(store)) or (mnhr.GetTankCapacityForEntity and mnhr:GetTankCapacityForEntity(tank)) or 0
				local cur = (store and ix.thermo.GetCurrentVolume(store)) or 0
				local free = math.max(cap - cur, 0)
				local tankLabel = (isstring(tank.PrintName) and tank.PrintName != "" and tank.PrintName) or "Tank"
				local volFmt = (ix.thermo.FormatVolume and ix.thermo.FormatVolume(free)) or string.format("%.3f L", free)
				rows[#rows + 1] = {
					kind = KIND_TANK,
					id = tank:EntIndex(),
					label = string.format("%s (%s free)", tankLabel, volFmt),
				}
			end
		end

		net.Start(NET_OPEN)
			net.WriteEntity(stationEnt)
			net.WriteString(substanceId)
			net.WriteString(subName)
			net.WriteUInt(#rows, 16)

			for _, row in ipairs(rows) do
				net.WriteUInt(row.kind or KIND_ITEM, 8)
				net.WriteUInt(row.id, 32)
				net.WriteString(row.label)
			end
		net.Send(client)
	end

	net.Receive(NET_SIP, function(_, client)
		if not (IsValid(client) and client:IsPlayer()) then
			return
		end

		local ent = net.ReadEntity()

		if not validateWaterSourceUse(client, ent) then
			return
		end

		local substanceId = PLUGIN:GetWaterSourceSubstanceId()
		local substance = ix.thermo.GetSubstance and ix.thermo.GetSubstance(substanceId) or nil
		local meta = ent.GetStationTable and ent:GetStationTable() or nil

		if not substance then
			client:Notify("This water source is not dispensing a valid liquid.")

			return
		end

		local liters = PLUGIN.waterSourceSipLiters

		if ix.thermo.ApplySubstanceConsumeNeeds then
			ix.thermo.ApplySubstanceConsumeNeeds(client, substance, liters)
		end

		if ix.thermo.EmitDrinkSound then
			ix.thermo.EmitDrinkSound(client, {
				substance = substance,
				waterSource = meta,
				fallbackSound = ix.thermo.DEFAULT_WATER_SOURCE_CONSUME_SOUND,
			})
		else
			client:EmitSound("uh/eat/slurp.wav", 75, 100, 0.65, CHAN_BODY)
		end

		local subName = substance.name or substanceId
		client:Notify(string.format("You sip a mouthful of %s.", subName))
	end)

	net.Receive(NET_CONFIRM, function(_, client)
		if not (IsValid(client) and client:IsPlayer()) then
			return
		end

		local ent = net.ReadEntity()
		local kind = net.ReadUInt(8)
		local itemId = net.ReadUInt(32)

		if not validateWaterSourceUse(client, ent) then
			return
		end

		local substanceId = PLUGIN:GetWaterSourceSubstanceId()

		if kind == 1 then
			local mnhr = ix.plugin.Get("mnhrsuitrack")
			local tank = Entity(itemId)

			if not (mnhr and mnhr.FillTankFromWaterSource) then
				client:Notify("That tank cannot be filled here.")

				return
			end

			local tankRange = tonumber(mnhr.tankSinkFillRange) or PLUGIN.waterSourceRange or 200
			local ok, moved, filledId = mnhr:FillTankFromWaterSource(client, tank, ent, nil, tankRange)

			if not ok then
				return
			end

			local subs = ix.thermo.GetSubstance(filledId or substanceId)
			local subName = subs and subs.name or substanceId
			local amountText = (ix.thermo.FormatVolume and ix.thermo.FormatVolume(moved)) or string.format("%.2f L", moved)

			client:Notify(string.format("You filled the tank with %s (%s).", subName, amountText))
			client:EmitSound("ambient/water/water_splash1.wav", 60)

			return
		end

		local char = client:GetCharacter()

		if not char then
			return
		end

		local inv = char:GetInventory()

		if not inv or not inv.GetItems then
			return
		end

		local item = nil

		for _, it in pairs(inv:GetItems()) do
			if it.id == itemId then
				item = it
				break
			end
		end

		if not item then
			client:Notify("That item is not in your inventory.")

			return
		end

		if not PLUGIN:ItemEligibleForWaterFill(item, substanceId) then
			client:Notify("That container cannot be filled here.")

			return
		end

		local cap = ix.thermo.GetCapacityLiters(item)
		local recv = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item) or nil

		local ok = ix.thermo.ApplyFluidState(item, {
			currentlyStored = substanceId,
			currentVolume = cap,
		}, recv and { receivers = recv } or nil)

		if not ok then
			client:Notify("Could not fill that container.")

			return
		end

		local subs = ix.thermo.GetSubstance(substanceId)
		local subName = subs and subs.name or substanceId

		client:Notify(string.format("You filled the container with %s.", subName))
		client:EmitSound("ambient/water/water_splash1.wav", 60)
	end)
end

if CLIENT then
	net.Receive(NET_OPEN, function()
		local ent = net.ReadEntity()
		local substanceId = net.ReadString()
		local subName = net.ReadString()
		local n = net.ReadUInt(16)
		local choices = {}

		for i = 1, n do
			choices[i] = {
				kind = net.ReadUInt(8),
				id = net.ReadUInt(32),
				label = net.ReadString(),
			}
		end

		if not IsValid(ent) then
			return
		end

		local frameW = math.min(520, ScrW() * 0.45)
		local frameH = 188

		local frame = vgui.Create("DFrame")
		frame:SetTitle("Water Source")
		frame:SetSize(frameW, frameH)
		frame:Center()
		frame:MakePopup()

		local prompt = vgui.Create("DLabel", frame)
		prompt:SetPos(12, 32)
		prompt:SetWide(frameW - 24)
		prompt:SetText("Available: " .. subName .. ". Sip from the tap, or fill a container or nearby tank below.")
		prompt:SetWrap(true)
		prompt:SetAutoStretchVertical(true)

		local combo = vgui.Create("DComboBox", frame)
		combo:SetPos(12, 72)
		combo:SetSize(frameW - 24, 24)

		if n > 0 then
			combo:SetValue("Select a container…")

			for _, row in ipairs(choices) do
				combo:AddChoice(row.label, row)
			end
		else
			combo:SetValue("No compatible containers")
			combo:SetEnabled(false)
		end

		local btnY = frameH - 44
		local margin = 12
		local btnGap = 8
		local btnW = math.floor((frameW - margin * 2 - btnGap) / 2)

		local sipBtn = vgui.Create("DButton", frame)
		sipBtn:SetText("Sip " .. subName)
		sipBtn:SetPos(margin, btnY)
		sipBtn:SetSize(btnW, 28)

		function sipBtn:DoClick()
			net.Start(NET_SIP)
				net.WriteEntity(ent)
			net.SendToServer()
			frame:Close()
		end

		local fillBtn = vgui.Create("DButton", frame)
		fillBtn:SetText("Fill container")
		fillBtn:SetPos(margin + btnW + btnGap, btnY)
		fillBtn:SetSize(btnW, 28)
		fillBtn:SetEnabled(n > 0)

		function fillBtn:DoClick()
			if n <= 0 then
				LocalPlayer():Notify("You have no suitable containers.")

				return
			end

			local _, data = combo:GetSelected()

			if not istable(data) or not data.id then
				LocalPlayer():Notify("Choose a container from the list.")

				return
			end

			net.Start(NET_CONFIRM)
				net.WriteEntity(ent)
				net.WriteUInt(tonumber(data.kind) or 0, 8)
				net.WriteUInt(data.id, 32)
			net.SendToServer()
			frame:Close()
		end
	end)
end
