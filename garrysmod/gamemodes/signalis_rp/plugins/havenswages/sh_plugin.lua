local PLUGIN = PLUGIN

PLUGIN.name = "Haven's Wages"
PLUGIN.author = "Haven"
PLUGIN.description = "Payroll terminals for rationmark wages with frequency-based bonuses."

PLUGIN.PERSONNEL_RADIUS = 1000
PLUGIN.TERMINAL_MODEL = "models/pult/sig_pult.mdl"
PLUGIN.PERSONNEL_TERMINAL_MODEL = "models/pult/sig_bigpult.mdl"
PLUGIN.COLLECT_SOUND = "havens/ui/digitalclick.wav"
PLUGIN.ERROR_SOUND = "havens/ui/errortech.wav"
PLUGIN.UI_SOUND_LEVEL = 75

PLUGIN.TERMINAL_CLASSES = {
	"ix_wage_terminal",
	"ix_wage_personnel_terminal"
}

ix.config.Add("wagePayTime", 1, "Pay amount covers this many days of work. A 1-day pay rate with 10 rationmarks and pay time 5 pays 2 rationmarks per check before bonus.", nil, {
	category = "Haven's Wages",
	data = {min = 0.01, max = 365, decimals = 2}
})

ix.config.Add("wageMaxBonusInterval", 12, "Collecting at or below this pay interval (in hours) grants the maximum paycheck bonus.", nil, {
	category = "Haven's Wages",
	data = {min = 0.1, max = 168, decimals = 1}
})

ix.config.Add("wageNoBonusInterval", 7, "Pay rates at or above this interval (in days) receive no collection bonus.", nil, {
	category = "Haven's Wages",
	data = {min = 0.01, max = 365, decimals = 2}
})

ix.config.Add("wageMaxBonusPercent", 20, "Maximum paycheck bonus percent when collecting at the shortest bonus interval.", nil, {
	category = "Haven's Wages",
	data = {min = 0, max = 100, decimals = 1}
})

ix.command.Add("wagecooldownreset", {
	description = "Reset a character's wage collection cooldown.",
	superAdminOnly = true,
	arguments = ix.type.character,
	OnRun = function(self, client, target)
		local wasNextPay = target:GetData("wageNextPay")

		target:SetData("wageNextPay", nil)
		target:Save()

		local plugin = ix.plugin.Get("havenswages")

		if (plugin and plugin.LogWages) then
			plugin:LogWages(client, plugin:BuildWagesLog("COOLDOWN_RESET", nil,
				"target", plugin:FormatCharacterRef(target),
				"was_nextpay", wasNextPay or 0
			))
		end

		client:Notify("Reset wage cooldown for " .. target:GetName() .. ".")

		local targetPlayer = target:GetPlayer()

		if (IsValid(targetPlayer)) then
			targetPlayer:Notify("Your wage collection cooldown was reset by an administrator.")
		end
	end
})

ix.command.Add("testpayroll", {
	description = "Test whether nearby characters would appear on a payroll management terminal.",
	adminOnly = true,
	arguments = bit.bor(ix.type.character, ix.type.optional),
	OnRun = function(self, client, target)
		local plugin = ix.plugin.Get("havenswages")

		if (plugin and plugin.RunPayrollEligibilityTest) then
			plugin:RunPayrollEligibilityTest(client, target)
		end
	end
})

ix.util.Include("libs/sh_wages.lua")


AddCSLuaFile("libs/sh_wages.lua")
AddCSLuaFile("derma/cl_wages_collect.lua")
AddCSLuaFile("derma/cl_wages_personnel.lua")

ix.util.Include("sv_plugin.lua")


ix.util.Include("derma/cl_wages_collect.lua")
ix.util.Include("derma/cl_wages_personnel.lua")

properties.Add("wage_terminal_setpassword", {
	MenuLabel = "Set Password",
	Order = 400,
	MenuIcon = "icon16/lock_edit.png",

	Filter = function(self, entity, client)
		if (entity:GetClass() != "ix_wage_personnel_terminal") then
			return false
		end

		if (!gamemode.Call("CanProperty", client, "wage_terminal_setpassword", entity)) then
			return false
		end

		return true
	end,

	Action = function(self, entity)
		Derma_StringRequest("Set Terminal Password", "Enter the terminal password.", "", function(text)
			self:MsgStart()
				net.WriteEntity(entity)
				net.WriteString(text)
			self:MsgEnd()
		end)
	end,

	Receive = function(self, length, client)
		local entity = net.ReadEntity()

		if (!IsValid(entity)) then
			return
		end

		if (!self:Filter(entity, client)) then
			return
		end

		local password = net.ReadString()
		local plugin = ix.plugin.Get("havenswages")

		entity.Sessions = {}
		entity.PasswordAttempts = {}

		if (password:len() != 0) then
			entity:SetLocked(true)
			entity.password = password

			client:Notify("You have set this terminal's password to " .. password .. ".")

			if (plugin and plugin.LogWages) then
				plugin:LogWages(client, plugin:BuildWagesLog("PWD_SET", entity, "action", "set"))
			end
		else
			entity:SetLocked(false)
			entity.password = nil

			client:Notify("You have removed this terminal's password.")

			if (plugin and plugin.LogWages) then
				plugin:LogWages(client, plugin:BuildWagesLog("PWD_SET", entity, "action", "remove"))
			end
		end

		if (plugin and plugin.SaveData) then
			plugin:SaveData()
		end
	end
})

