local PLUGIN = PLUGIN

ix.util.Include("libs/sv_logging.lua")

util.PrecacheSound(PLUGIN.COLLECT_SOUND)
util.PrecacheSound(PLUGIN.ERROR_SOUND)

function PLUGIN:PlayClientUISound(client, soundPath)
	if (!IsValid(client) or !isstring(soundPath) or soundPath == "") then
		return
	end

	client:EmitSound(soundPath, self.UI_SOUND_LEVEL or 75, 100, 1)
end

util.AddNetworkString("ixWagesOpenCollect")
util.AddNetworkString("ixWagesRequestCollect")
util.AddNetworkString("ixWagesOpenPersonnel")
util.AddNetworkString("ixWagesSetPay")
util.AddNetworkString("ixWagesTerminalPassword")

local function FindSizeHandler(ent)
	if (!IsValid(ent)) then
		return nil
	end

	for _, handler in ipairs(ents.FindByClass("sizehandler")) do
		if (IsValid(handler) and handler:GetParent() == ent) then
			return handler
		end
	end

	return nil
end

local function SerializePos(pos)
	return {pos.x, pos.y, pos.z}
end

local function SerializeAng(ang)
	return {ang.p, ang.y, ang.r}
end

local function DeserializePos(data)
	return Vector(data[1], data[2], data[3])
end

local function DeserializeAng(data)
	return Angle(data[1], data[2], data[3])
end

function PLUGIN:SerializeTerminal(ent)
	if (!IsValid(ent)) then
		return nil
	end

	local entry = {
		class = ent:GetClass(),
		pos = SerializePos(ent:GetPos()),
		ang = SerializeAng(ent:GetAngles()),
		model = ent:GetModel() or self.TERMINAL_MODEL
	}

	local phys = ent:GetPhysicsObject()
	local frozen = false

	if (IsValid(phys) and phys.IsMotionEnabled and !phys:IsMotionEnabled()) then
		frozen = true
	end

	entry.frozen = frozen

	local color = ent:GetColor()
	local alpha = color.a or 255

	if (color.r != 255 or color.g != 255 or color.b != 255 or alpha != 255) then
		entry.color = {r = color.r, g = color.g, b = color.b, a = alpha}
	end

	local material = ent:GetMaterial()

	if (material and material != "") then
		entry.material = material
	end

	local materials = ent:GetMaterials()

	if (istable(materials)) then
		local submaterial = {}

		for index in pairs(materials) do
			local sub = ent:GetSubMaterial(index - 1)

			if (sub and sub != "") then
				submaterial[index] = sub
			end
		end

		if (next(submaterial)) then
			entry.submaterial = submaterial
		end
	end

	if (isfunction(ent.GetModelScale)) then
		local scale = ent:GetModelScale()

		if (scale and scale != 1) then
			entry.modelScale = scale
		end
	end

	local handler = FindSizeHandler(ent)

	if (IsValid(handler) and isfunction(handler.GetActualPhysicsScale) and isfunction(handler.GetVisualScale)) then
		local physicsScale = handler:GetActualPhysicsScale()
		local visualScale = handler:GetVisualScale()

		if (physicsScale and physicsScale != "" and visualScale and visualScale != "") then
			local okPhysics, physicsVector = pcall(Vector, physicsScale)
			local okVisual, visualVector = pcall(Vector, visualScale)

			if (okPhysics and physicsVector and okVisual and visualVector) then
				entry.resizer = {
					physicsVector.x, physicsVector.y, physicsVector.z,
					visualVector.x, visualVector.y, visualVector.z,
					false
				}
			end
		end
	end

	if (ent:GetClass() == "ix_wage_personnel_terminal" and ent.password and ent.password != "") then
		entry.password = ent.password
	end

	return entry
end

function PLUGIN:ApplyTerminalData(ent, entry)
	if (!IsValid(ent) or !istable(entry)) then
		return
	end

	if (entry.model and entry.model != "") then
		ent:SetModel(entry.model)
	end

	ent:SetPos(DeserializePos(entry.pos))
	ent:SetAngles(DeserializeAng(entry.ang))
	ent:Spawn()
	ent:Activate()

	if (entry.color) then
		local colorData = entry.color
		local color = Color(
			tonumber(colorData.r) or 255,
			tonumber(colorData.g) or 255,
			tonumber(colorData.b) or 255,
			tonumber(colorData.a) or 255
		)

		ent:SetColor(color)

		if (color.a < 255) then
			ent:SetRenderMode(RENDERMODE_TRANSALPHA)
		end
	end

	if (entry.material and entry.material != "") then
		ent:SetMaterial(entry.material)
	end

	if (istable(entry.submaterial)) then
		for index, material in pairs(entry.submaterial) do
			if (isnumber(index) and isstring(material)) then
				ent:SetSubMaterial(index - 1, material)
			end
		end
	end

	if (entry.modelScale and isfunction(ent.SetModelScale)) then
		ent:SetModelScale(entry.modelScale, 0)
	end

	if (istable(entry.resizer) and duplicator and duplicator.StoreEntityModifier and duplicator.ApplyEntityModifiers) then
		local resizer = entry.resizer
		local advr = {
			tonumber(resizer[1]) or 1,
			tonumber(resizer[2]) or 1,
			tonumber(resizer[3]) or 1,
			tonumber(resizer[4]) or 1,
			tonumber(resizer[5]) or 1,
			tonumber(resizer[6]) or 1,
			(resizer[7] == true or resizer[7] == 1)
		}

		duplicator.StoreEntityModifier(ent, "advr", advr)

		local ply = player.GetAll()[1]

		if (IsValid(ply)) then
			duplicator.ApplyEntityModifiers(ply, ent)
		end
	end

	ent:PhysicsInit(SOLID_VPHYSICS)

	local phys = ent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
		phys:Sleep()
	end

	if (entry.frozen == false and IsValid(phys)) then
		phys:EnableMotion(true)
	end

	if (entry.password and entry.password != "" and ent:GetClass() == "ix_wage_personnel_terminal") then
		ent.password = entry.password
		ent:SetLocked(true)
		ent.Sessions = {}
		ent.PasswordAttempts = {}
	end
end

function PLUGIN:CollectContainerRestoreEntries(character)
	local entries = {}
	local seen = {}

	self:VisitHeldContainerInventories(character, function(inventory)
		for _, item in pairs(inventory:GetItems(true)) do
			local subInvID = self:GetContainerInventoryID(item)

			if (!subInvID or seen[subInvID]) then
				continue
			end

			seen[subInvID] = true

			if (!ix.item.inventories[subInvID]) then
				entries[#entries + 1] = {
					id = subInvID,
					item = item
				}
			end
		end
	end, {})

	return entries
end

function PLUGIN:EnsureCharacterContainersLoaded(character, callback)
	if (!character) then
		callback()
		return
	end

	local restoreEntries = self:CollectContainerRestoreEntries(character)

	if (#restoreEntries == 0) then
		callback()
		return
	end

	local remaining = #restoreEntries

	local function finish()
		remaining = remaining - 1

		if (remaining <= 0) then
			self:EnsureCharacterContainersLoaded(character, callback)
		end
	end

	for _, entry in ipairs(restoreEntries) do
		local item = entry.item
		local itemTable = item and item.uniqueID and ix.item.list[item.uniqueID]
		local width = (item and item.invWidth) or (itemTable and itemTable.invWidth) or 4
		local height = (item and item.invHeight) or (itemTable and itemTable.invHeight) or 4

		ix.inventory.Restore(entry.id, width, height, function(inventory)
			if (inventory and item and item.uniqueID) then
				inventory.vars.isBag = item.uniqueID
			end

			finish()
		end)
	end
end

function PLUGIN:GetNearbyUnbadgedCharacters(terminal, radius, callback)
	if (!IsValid(terminal)) then
		if (callback) then
			callback({})
		end

		return {}
	end

	local candidates = {}

	for _, client in ipairs(ents.FindInSphere(terminal:GetPos(), radius or self.PERSONNEL_RADIUS)) do
		if (!IsValid(client) or !client:IsPlayer()) then
			continue
		end

		local character = client:GetCharacter()

		if (!character) then
			continue
		end

		candidates[#candidates + 1] = {
			client = client,
			character = character,
			charID = character:GetID(),
			name = character:GetName()
		}
	end

	if (!callback) then
		local results = {}

		for _, entry in ipairs(candidates) do
			if (!self:CharacterHasIDCard(entry.character)) then
				results[#results + 1] = entry
			end
		end

		table.sort(results, function(a, b)
			return a.name < b.name
		end)

		return results
	end

	if (#candidates == 0) then
		callback({})
		return
	end

	local results = {}
	local remaining = #candidates

	local function checkDone()
		remaining = remaining - 1

		if (remaining <= 0) then
			table.sort(results, function(a, b)
				return a.name < b.name
			end)

			callback(results)
		end
	end

	for _, entry in ipairs(candidates) do
		self:EnsureCharacterContainersLoaded(entry.character, function()
			if (!self:CharacterHasIDCard(entry.character)) then
				results[#results + 1] = entry
			end

			checkDone()
		end)
	end
end

function PLUGIN:IsEligibleForPayrollSetup(character)
	if (!character) then
		return false
	end

	return !self:CharacterHasIDCard(character)
end

function PLUGIN:RunPayrollEligibilityTest(client, targetCharacter)
	if (!IsValid(client)) then
		return
	end

	local origin = client:GetPos()
	local radius = self.PERSONNEL_RADIUS

	local function reportLine(line)
		client:ChatPrint("[Test Payroll] " .. line)
	end

	local function evaluateCharacter(character, playerEntity)
		local name = character:GetName()
		local inRange = IsValid(playerEntity) and origin:Distance(playerEntity:GetPos()) <= radius

		self:EnsureCharacterContainersLoaded(character, function()
			if (!IsValid(client)) then
				return
			end

			local hasID = self:CharacterHasIDCard(character)
			local wouldAppear = inRange and !hasID

			if (wouldAppear) then
				reportLine(name .. ": WOULD appear")
			elseif (!inRange) then
				local dist = IsValid(playerEntity) and math.Round(origin:Distance(playerEntity:GetPos())) or "?"

				reportLine(name .. ": would NOT appear (out of range, " .. dist .. "/" .. radius .. " units)")
			else
				local item = self:FindCharacterIDCard(character)
				local detail = item and (item.uniqueID .. " inv#" .. item.invID) or "ID card"

				reportLine(name .. ": would NOT appear (has " .. detail .. ")")
			end
		end)
	end

	if (targetCharacter) then
		evaluateCharacter(targetCharacter, targetCharacter:GetPlayer())
		return
	end

	local candidates = {}

	for _, player in ipairs(ents.FindInSphere(origin, radius)) do
		if (!IsValid(player) or !player:IsPlayer()) then
			continue
		end

		local character = player:GetCharacter()

		if (!character) then
			continue
		end

		candidates[#candidates + 1] = {
			character = character,
			client = player
		}
	end

	if (#candidates == 0) then
		reportLine("No characters within " .. radius .. " units.")
		return
	end

	reportLine("Checking " .. #candidates .. " character(s) within " .. radius .. " units...")

	for _, entry in ipairs(candidates) do
		evaluateCharacter(entry.character, entry.client)
	end
end

function PLUGIN:UseCollectTerminal(client, terminal)
	if (!IsValid(client) or !IsValid(terminal)) then
		return
	end

	if ((client.ixNextWageCollectUse or 0) >= CurTime()) then
		return
	end

	client.ixNextWageCollectUse = CurTime() + 1

	local character = client:GetCharacter()

	if (!character) then
		client:Notify("You need a character to collect wages.")
		return
	end

	if (!self:HasPayrollSetup(character)) then
		self:PlayClientUISound(client, self.ERROR_SOUND)
		client:Notify("You are not enrolled in payroll. See the Secretary of Payroll.")
		self:LogPaycheckDetails(client, "NOT_ENROLLED", terminal, character, nil)
		return
	end

	self:OpenCollectTerminal(client, terminal)
end

function PLUGIN:UsePersonnelTerminal(client, terminal)
	if (!IsValid(client) or !IsValid(terminal)) then
		return
	end

	if ((client.ixNextWageTerminalUse or 0) >= CurTime()) then
		return
	end

	client.ixNextWageTerminalUse = CurTime() + 1

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	terminal.Sessions = terminal.Sessions or {}
	terminal.PasswordAttempts = terminal.PasswordAttempts or {}

	if (terminal:GetLocked() and !terminal.Sessions[character:GetID()]) then
		self:PlayClientUISound(client, self.ERROR_SOUND)
		self:LogWages(client, self:BuildWagesLog("PWD_PROMPT", terminal))

		net.Start("ixWagesTerminalPassword")
			net.WriteEntity(terminal)
		net.Send(client)

		return
	end

	self:PlayClientUISound(client, self.COLLECT_SOUND)
	self:OpenPersonnelTerminal(client, terminal)
end

function PLUGIN:OpenCollectTerminal(client, terminal)
	if (!IsValid(client) or !IsValid(terminal)) then
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		client:Notify("You need a character to collect wages.")
		return
	end

	if (!self:HasPayrollSetup(character)) then
		client:Notify("You are not enrolled in payroll. See the Secretary of Payroll.")
		return
	end

	local canCollect, reason, nextPay = self:CanCollectPaycheck(character)
	local paycheck = self:CalculatePaycheck(character)

	self:LogPaycheckDetails(client, "OPEN_COLLECT", terminal, character, paycheck, {
		canCollect = canCollect,
		reason = reason or ""
	})

	net.Start("ixWagesOpenCollect")
		net.WriteEntity(terminal)
		net.WriteBool(canCollect)
		net.WriteString(reason or "")
		net.WriteUInt(paycheck and paycheck.amount and ix.currency.ToUnits(paycheck.amount) or 0, 32)
		net.WriteFloat(paycheck and paycheck.basePay or 0)
		net.WriteFloat(paycheck and paycheck.bonusPercent or 0)
		net.WriteFloat(character:GetData("wagePayRate") or 0)
		net.WriteFloat(character:GetData("wagePayAmount") or 0)
		net.WriteFloat(self:GetNextPaycheckBonus(character))
		net.WriteUInt(character:GetData("wageLastPaid") or 0, 32)
		net.WriteUInt(nextPay or character:GetData("wageNextPay") or 0, 32)
	net.Send(client)
end

function PLUGIN:CollectPaycheck(client, terminal)
	if (!IsValid(client) or !IsValid(terminal) or terminal:GetClass() != "ix_wage_terminal") then
		return
	end

	if (client:GetPos():Distance(terminal:GetPos()) > 128) then
		client:Notify("You are too far from the payment terminal.")
		return
	end

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	local canCollect, reason, nextPay = self:CanCollectPaycheck(character)

	if (!canCollect) then
		if (reason == "not_setup") then
			client:Notify("You are not enrolled in payroll.")
		elseif (reason == "cooldown") then
			client:Notify("Your next paycheck is available " .. self:FormatTimestamp(nextPay) .. ".")
		end

		self:LogPaycheckDetails(client, "COLLECT_DENIED", terminal, character, self:CalculatePaycheck(character), {
			canCollect = false,
			reason = reason or ""
		})

		return
	end

	local paycheck = self:CalculatePaycheck(character)

	if (!paycheck or (paycheck.amount <= 0 and paycheck.nextBonus <= 0)) then
		client:Notify("Your paycheck could not be calculated.")
		return
	end

	local now = os.time()
	local payRate = character:GetData("wagePayRate")
	local nextPayAt = now + self:DaysToSeconds(payRate)

	character:GiveMoney(paycheck.amount)
	character:SetData("wageLastPaid", now)
	character:SetData("wageNextPay", nextPayAt)
	character:SetData("wageNextBonus", nil)
	character:Save()

	if (IsValid(terminal)) then
		self:PlayClientUISound(client, self.COLLECT_SOUND)
	end

	self:LogWages(client, self:BuildWagesLog("COLLECT", terminal,
		"char", self:FormatCharacterRef(character),
		"payrate", payRate,
		"payamount", character:GetData("wagePayAmount") or 0,
		"base", paycheck.basePay,
		"check", paycheck.checkPay,
		"natbonus_pct", paycheck.bonusPercent,
		"nextbonus", paycheck.nextBonus,
		"total", paycheck.amount,
		"lastpaid", now,
		"nextpay", nextPayAt
	))

	local notifyText = "You collected " .. self:FormatRationmarks(paycheck.amount) .. "."

	if (paycheck.nextBonus > 0) then
		notifyText = notifyText .. " This included a one-time bonus of " .. self:FormatRationmarks(paycheck.nextBonus) .. "."
	end

	client:Notify(notifyText .. " Next paycheck: " .. self:FormatTimestamp(nextPayAt) .. ".")
end

function PLUGIN:PlayPayrollTerminalSound(terminal)
	if (!IsValid(terminal)) then
		return
	end

	local idPrinter = ix.plugin.Get("id_printer")
	local sound = idPrinter and idPrinter.PRINT_SOUND or "ambient/machines/keyboard7_clicks_enter.wav"
	local radius = idPrinter and idPrinter.PRINT_RADIUS or 256

	for _, entity in ipairs(ents.FindInSphere(terminal:GetPos(), radius)) do
		if (IsValid(entity) and entity:IsPlayer()) then
			entity:EmitSound(sound, PLUGIN.UI_SOUND_LEVEL or 75, 100, 1)
		end
	end
end

function PLUGIN:OpenPersonnelTerminal(client, terminal)
	if (!IsValid(client) or !IsValid(terminal)) then
		return
	end

	self:GetNearbyUnbadgedCharacters(terminal, self.PERSONNEL_RADIUS, function(nearby)
		if (!IsValid(client) or !IsValid(terminal)) then
			return
		end

		self:LogWages(client, self:BuildWagesLog("OPEN_MGMT", terminal, "listed", #nearby))

		net.Start("ixWagesOpenPersonnel")
			net.WriteEntity(terminal)
			net.WriteUInt(#nearby, 8)

			for _, entry in ipairs(nearby) do
				local character = entry.character

				net.WriteUInt(entry.charID, 32)
				net.WriteString(entry.name)
				net.WriteFloat(character:GetData("wagePayRate") or 0)
				net.WriteFloat(character:GetData("wagePayAmount") or 0)
				net.WriteFloat(self:GetNextPaycheckBonus(character))
				net.WriteUInt(character:GetData("wageLastPaid") or 0, 32)
				net.WriteUInt(character:GetData("wageNextPay") or 0, 32)
			end
		net.Send(client)
	end)
end

function PLUGIN:SetCharacterPay(client, terminal, charID, payRate, payAmount, nextBonus)
	if (!IsValid(client) or !IsValid(terminal) or terminal:GetClass() != "ix_wage_personnel_terminal") then
		return
	end

	if (client:GetPos():Distance(terminal:GetPos()) > 128) then
		client:Notify("You are too far from the personnel terminal.")
		return
	end

	charID = tonumber(charID)
	payRate = tonumber(payRate)
	payAmount = tonumber(payAmount)
	nextBonus = tonumber(nextBonus) or 0

	if (!charID or !payRate or !payAmount) then
		client:Notify("Invalid payroll values.")
		return
	end

	if (payRate <= 0 or payAmount <= 0) then
		client:Notify("Pay rate and pay amount must be greater than zero.")
		return
	end

	if (nextBonus < 0) then
		client:Notify("Next paycheck bonus cannot be negative.")
		return
	end

	if (nextBonus > 0 and ix.currency.IsValidAmount and !ix.currency.IsValidAmount(nextBonus)) then
		client:Notify("Next paycheck bonus uses too many decimal places for rationmarks.")
		return
	end

	payRate = math.Round(payRate, 4)
	payAmount = ix.currency.NormalizeAmount(payAmount)
	nextBonus = ix.currency.NormalizeAmount(nextBonus)

	if (payAmount <= 0) then
		client:Notify("Pay amount must be greater than zero.")
		return
	end

	local targetCharacter = ix.char.loaded[charID]

	if (!targetCharacter) then
		client:Notify("That character could not be found.")
		return
	end

	local targetClient = targetCharacter:GetPlayer()

	if (!IsValid(targetClient) or targetClient:GetPos():Distance(terminal:GetPos()) > self.PERSONNEL_RADIUS) then
		client:Notify("That character is not available at this terminal.")
		return
	end

	self:EnsureCharacterContainersLoaded(targetCharacter, function()
		if (!IsValid(client) or !IsValid(terminal)) then
			return
		end

		if (!self:IsEligibleForPayrollSetup(targetCharacter)) then
			client:Notify("That character still has an ID card on them.")
			self:LogWages(client, self:BuildWagesLog("PAYROLL_DENIED", terminal,
				"target", self:FormatCharacterRef(targetCharacter),
				"reason", "id_card"
			))
			return
		end

		local oldPayRate = targetCharacter:GetData("wagePayRate") or 0
		local oldPayAmount = targetCharacter:GetData("wagePayAmount") or 0
		local oldNextBonus = self:GetNextPaycheckBonus(targetCharacter)

		targetCharacter:SetData("wagePayRate", payRate)
		targetCharacter:SetData("wagePayAmount", payAmount)

		if (nextBonus > 0) then
			targetCharacter:SetData("wageNextBonus", nextBonus)
		else
			targetCharacter:SetData("wageNextBonus", nil)
		end

		targetCharacter:Save()
		hook.Run("WagePayrollUpdated", targetCharacter, payRate, payAmount)

		self:PlayPayrollTerminalSound(terminal)

		self:LogWages(client, self:BuildWagesLog("PAYROLL_SET", terminal,
			"target", self:FormatCharacterRef(targetCharacter),
			"payrate", payRate,
			"was_payrate", oldPayRate,
			"payamount", payAmount,
			"was_payamount", oldPayAmount,
			"nextbonus", nextBonus,
			"was_nextbonus", oldNextBonus
		))

		client:Notify("Updated payroll for " .. targetCharacter:GetName() .. ".")
	end)
end

net.Receive("ixWagesTerminalPassword", function(_, client)
	if ((client.ixNextWageTerminalPassword or 0) > RealTime()) then
		return
	end

	local terminal = net.ReadEntity()

	if (!IsValid(terminal) or terminal:GetClass() != "ix_wage_personnel_terminal") then
		return
	end

	local password = net.ReadString()
	local dist = terminal:GetPos():DistToSqr(client:GetPos())

	if (dist >= 16384 or !password) then
		return
	end

	local steamID = client:SteamID()
	terminal.PasswordAttempts = terminal.PasswordAttempts or {}
	local attempts = terminal.PasswordAttempts[steamID]

	if (attempts and attempts >= 10) then
		client:NotifyLocalized("passwordAttemptLimit")
		PLUGIN:LogWages(client, PLUGIN:BuildWagesLog("PWD_FAIL_LIMIT", terminal, "attempts", attempts))
		client.ixNextWageTerminalPassword = RealTime() + 1
		return
	end

	if (terminal.password and terminal.password == password) then
		local character = client:GetCharacter()

		if (character) then
			terminal.Sessions = terminal.Sessions or {}
			terminal.Sessions[character:GetID()] = true
		end

		PLUGIN:PlayClientUISound(client, PLUGIN.COLLECT_SOUND)
		PLUGIN:LogWages(client, PLUGIN:BuildWagesLog("PWD_OK", terminal))
		PLUGIN:OpenPersonnelTerminal(client, terminal)
	else
		terminal.PasswordAttempts[steamID] = attempts and attempts + 1 or 1
		PLUGIN:PlayClientUISound(client, PLUGIN.ERROR_SOUND)
		client:NotifyLocalized("wrongPassword")
		PLUGIN:LogWages(client, PLUGIN:BuildWagesLog("PWD_FAIL", terminal, "attempts", terminal.PasswordAttempts[steamID]))
	end

	client.ixNextWageTerminalPassword = RealTime() + 1
end)

net.Receive("ixWagesRequestCollect", function(_, client)
	local terminal = net.ReadEntity()
	PLUGIN:CollectPaycheck(client, terminal)
end)

net.Receive("ixWagesSetPay", function(_, client)
	local terminal = net.ReadEntity()
	local charID = net.ReadUInt(32)
	local payRate = net.ReadFloat()
	local payAmount = net.ReadFloat()
	local nextBonus = net.ReadFloat()

	PLUGIN:SetCharacterPay(client, terminal, charID, payRate, payAmount, nextBonus)
end)

function PLUGIN:SaveData()
	local data = {}

	for _, class in ipairs(self.TERMINAL_CLASSES) do
		for _, ent in ipairs(ents.FindByClass(class)) do
			if (IsValid(ent)) then
				local entry = self:SerializeTerminal(ent)

				if (entry) then
					data[#data + 1] = entry
				end
			end
		end
	end

	ix.data.Set("havensWageTerminals", data)
end

function PLUGIN:LoadData()
	for _, entry in ipairs(ix.data.Get("havensWageTerminals", {})) do
		if (!istable(entry) or !entry.class) then
			continue
		end

		local ent = ents.Create(entry.class)

		if (IsValid(ent)) then
			self:ApplyTerminalData(ent, entry)
		end
	end
end
