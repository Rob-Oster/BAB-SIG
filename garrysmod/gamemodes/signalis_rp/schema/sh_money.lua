

local COIN_MODEL = ix.currency.coinModel or "models/eternalis/currency/coin_025.mdl"



ix.currency.RATIONMARK_BILLS = {

	{value = 100, mdl = "models/eternalis/currency/banknote_100.mdl", units = 10000},

	{value = 50, mdl = "models/eternalis/currency/banknote_50.mdl", units = 5000},

	{value = 20, mdl = "models/eternalis/currency/banknote_20.mdl", units = 2000},

	{value = 10, mdl = "models/eternalis/currency/banknote_10.mdl", units = 1000},

	{value = 5, mdl = "models/eternalis/currency/banknote_5.mdl", units = 500},

	{value = 2, mdl = "models/eternalis/currency/banknote_2.mdl", units = 200},

	{value = 1, mdl = "models/eternalis/currency/banknote_1.mdl", units = 100},

	{value = 0.5, mdl = COIN_MODEL, units = 50},

	{value = 0.25, mdl = COIN_MODEL, units = 25},

	{value = 0.1, mdl = COIN_MODEL, units = 10},

	{value = 0.05, mdl = COIN_MODEL, units = 5},

	{value = 0.01, mdl = COIN_MODEL, units = 1},

}



function ix.currency.NormalizeAmount(amount)

	if (!isnumber(amount)) then

		return 0

	end



	return ix.currency.FromUnits(ix.currency.ToUnits(amount))

end



function ix.currency.Format(amount)

	amount = ix.currency.NormalizeAmount(amount)



	local text = string.format("%.2f", ix.currency.FromUnits(ix.currency.ToUnits(amount)))



	if (text:find("%.")) then

		text = text:gsub("0+$", ""):gsub("%.$", "")

	end



	return text

end



function ix.currency.GetNeatBoxModel(amount)

	local tier = ix.currency.GetBundleTier(amount)



	if (tier) then

		return tier.mdl

	end

end



function ix.currency.MoneySortBills(amount)

	local remaining = ix.currency.ToUnits(ix.currency.NormalizeAmount(amount))

	local sortedMoney = {}



	for _, bill in ipairs(ix.currency.RATIONMARK_BILLS) do

		local count = math.floor(remaining / bill.units)



		if (count > 0) then

			for _ = 1, count do

				sortedMoney[#sortedMoney + 1] = bill

			end



			remaining = remaining - (count * bill.units)

		end

	end



	return sortedMoney

end



do

	local CHAR = ix.meta.character



	function CHAR:GetMoney()

		return ix.currency.FromUnits(self.vars.money or 0)

	end



	function CHAR:SetMoney(amount)

		amount = ix.currency.NormalizeAmount(amount)



		local units = ix.currency.ToUnits(amount)

		local oldVar = self.vars.money

		self.vars.money = units



		if (SERVER and IsValid(self.player)) then

			net.Start("ixCharacterVarChanged")

				net.WriteUInt(self:GetID(), 32)

				net.WriteString("money")

				net.WriteType(units)

			net.Send(self.player)



			hook.Run("CharacterVarChanged", self, "money", oldVar, units)

		end

	end



	function CHAR:HasMoney(amount)

		if (amount < 0) then

			print("Negative Money Check Received.")

		end



		return ix.currency.ToUnits(self:GetMoney()) >= ix.currency.ToUnits(amount)

	end



	function CHAR:GiveMoney(amount, bNoLog)

		amount = math.abs(ix.currency.NormalizeAmount(amount))



		if (!bNoLog) then

			ix.log.Add(self:GetPlayer(), "money", amount)

		end



		self:SetMoney(self:GetMoney() + amount)



		return true

	end



	function CHAR:TakeMoney(amount, bNoLog)

		amount = math.abs(ix.currency.NormalizeAmount(amount))



		if (!bNoLog) then

			ix.log.Add(self:GetPlayer(), "money", -amount)

		end



		self:SetMoney(self:GetMoney() - amount)



		return true

	end

end



if (SERVER) then
	local function SyncCharacterMoney(character)
		if (!IsValid(character:GetPlayer())) then
			return
		end

		net.Start("ixCharacterVarChanged")
			net.WriteUInt(character:GetID(), 32)
			net.WriteString("money")
			net.WriteType(character.vars.money)
		net.Send(character:GetPlayer())
	end

	-- One-time repair for characters who got moneyInUnits set while the DB still
	-- held quarter-counts (x4 storage). Those showed as ~1/25 of the real balance.
	local function RepairBrokenUnitMoney(character)
		if (!character:GetData("moneyInUnits") or character:GetData("moneyUnitsRepaired")) then
			return
		end

		local raw = character.vars.money or 0

		if (raw > 0 and character:GetData("moneyInQuarters")) then
			local rationmarks = raw / 4

			character.vars.money = ix.currency.ToUnits(rationmarks)
			character:SetData("moneyInQuarters", nil)
			SyncCharacterMoney(character)
			character:Save()
		end

		character:SetData("moneyUnitsRepaired", true)
	end

	local function MigrateCharacterMoney(character)
		if (!character) then
			return
		end

		RepairBrokenUnitMoney(character)

		if (character:GetData("moneyInUnits")) then
			return
		end

		local raw = character.vars.money or 0
		local rationmarks

		if (character:GetData("moneyInQuarters")) then
			rationmarks = raw / 4
		else
			rationmarks = raw
		end

		character.vars.money = ix.currency.ToUnits(rationmarks)
		character:SetData("moneyInUnits", true)
		character:SetData("moneyInQuarters", nil)
		character:SetData("moneyUnitsRepaired", true)

		SyncCharacterMoney(character)
		character:Save()
	end

	hook.Add("PrePlayerLoadedCharacter", "SignalisMoneyMigration", function(client, character)
		MigrateCharacterMoney(character)
	end, HOOK_HIGH)

	hook.Add("PlayerLoadedCharacter", "SignalisMoneyMigration", function(client, character)
		MigrateCharacterMoney(character)
	end)

	hook.Add("CharacterLoaded", "SignalisMoneyMigration", function(character)
		MigrateCharacterMoney(character)
	end)
end


