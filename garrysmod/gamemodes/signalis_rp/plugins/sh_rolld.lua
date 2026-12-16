local ix = ix

local PLUGIN = PLUGIN

PLUGIN.name = "Roll Dice"

PLUGIN.description = "Allows you to make a roll simulating real life dice."

PLUGIN.author = "shill"

if SERVER then
	ix.log.AddType("rolld", function(client, total, dmsg, dice, pips, msg)
		return string.format("%s rolled %s [%s] on %sd%s,", client:Name(), total, dmsg, dice, pips, msg)
	end)
end

ix.command.Add("rolld", {
	CanHear = ix.config.Get("chatRange", 280) * 5,
	argumentNames = { "dice", "pips", "bonus" },
	arguments = {
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, dice, pips, bonus)
		local dice = math.Clamp(tonumber(dice) or 1, 1, 100)
		local pips = math.Clamp(tonumber(pips) or 6, 1, 100)
		local bonus = tonumber(bonus) or nil

		if bonus then
			bonus = math.Clamp(bonus, -1000000, 1000000)
		end

		local total = 0
		local dmsg = ""

		for i = 1, dice do
			local roll = math.random(1, pips)
			total = total + roll

			if i > 1 then
				dmsg = dmsg .. ", "
			end

			dmsg = dmsg .. roll
		end

		local msg = ""

		if bonus then
			total = total + bonus
			msg = msg .. " + " .. bonus
		end

		local msg2 = "has rolled " .. total .. " [" .. dmsg .. "]" .. " on " .. dice .. "d" .. pips .. msg
		ix.chat.Send(client, "rolld", msg2)
		ix.log.Add(client, "rolld", total, dmsg, dice, pips, msg)
	end,
})
-- a
