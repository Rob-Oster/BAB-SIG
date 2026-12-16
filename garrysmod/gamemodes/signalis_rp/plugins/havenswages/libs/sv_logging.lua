local PLUGIN = PLUGIN

if (not PLUGIN._wagesLogReady) then
	ix.log.AddType("havenswages", function(client, msg)
		local who = "SYS"

		if (IsValid(client)) then
			local character = client:GetCharacter()
			who = (character and character:GetName() or client:Name())
		end

		return string.format("[Haven's Wages] %s | %s", who, msg)
	end)

	PLUGIN._wagesLogReady = true
end

function PLUGIN:EscLog(value)
	return string.gsub(tostring(value or ""), '"', "'")
end

function PLUGIN:FormatTerminalTarget(terminal)
	if (!IsValid(terminal)) then
		return "?"
	end

	local pos = terminal:GetPos()

	return string.format("%s@%d@%.0f,%.0f,%.0f", terminal:GetClass(), terminal:EntIndex(), pos.x, pos.y, pos.z)
end

function PLUGIN:FormatCharacterRef(character)
	if (!character) then
		return "?"
	end

	return string.format("%s#%d", self:EscLog(character:GetName()), character:GetID())
end

function PLUGIN:BuildWagesLog(tag, terminal, ...)
	local parts = {tag}

	if (IsValid(terminal)) then
		parts[#parts + 1] = "tgt=" .. self:FormatTerminalTarget(terminal)
	end

	for i = 1, select("#", ...), 2 do
		local key = select(i, ...)
		local value = select(i + 1, ...)

		if (value != nil and value != false) then
			if (value == true) then
				parts[#parts + 1] = key .. "=1"
			elseif (isnumber(value)) then
				parts[#parts + 1] = key .. "=" .. tostring(value)
			else
				parts[#parts + 1] = key .. '="' .. self:EscLog(value) .. '"'
			end
		end
	end

	return table.concat(parts, " ")
end

function PLUGIN:LogWages(client, msg)
	if (IsValid(client) and client:IsPlayer()) then
		ix.log.Add(client, "havenswages", msg)
	else
		ix.log.AddRaw("[Haven's Wages] SYS | " .. msg)
	end
end

function PLUGIN:LogPaycheckDetails(client, tag, terminal, character, paycheck, extra)
	extra = extra or {}

	self:LogWages(client, self:BuildWagesLog(tag, terminal,
		"char", self:FormatCharacterRef(character),
		"payrate", character:GetData("wagePayRate") or 0,
		"payamount", character:GetData("wagePayAmount") or 0,
		"base", paycheck and paycheck.basePay or 0,
		"check", paycheck and paycheck.checkPay or 0,
		"natbonus_pct", paycheck and paycheck.bonusPercent or 0,
		"nextbonus", paycheck and paycheck.nextBonus or 0,
		"total", paycheck and paycheck.amount or 0,
		"lastpaid", character:GetData("wageLastPaid") or 0,
		"nextpay", character:GetData("wageNextPay") or 0,
		"reason", extra.reason,
		"cancollect", extra.canCollect == nil and nil or (extra.canCollect and 1 or 0),
		"listed", extra.listed
	))
end
