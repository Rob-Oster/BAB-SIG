local PLUGIN = PLUGIN
PLUGIN.name = "Blind"
PLUGIN.author = "jb"
PLUGIN.description = "Open blind panel for players"
--COMMAND = {
--	description = "Blind a player.",
--	arguments = {
--		ix.type.player,
--		ix.type.number,
--		ix.type.number
--	},
--	adminOnly = true
--}
--
--function COMMAND:OnRun(client, target, speed, time)
--	target:ScreenFade(SCREENFADE.OUT, color_black, speed, time)
--end
--
--ix.command.Add("PlyBlind", COMMAND)
--
--COMMAND = {
--	description = "Unblind a player.",
--	arguments = {ix.type.player},
--	adminOnly = true
--}
--
--function COMMAND:OnRun(client, target)
--	target:ScreenFade(SCREENFADE.PURGE, color_black, 0, 0)
--end
--
--ix.command.Add("PlyUnBlind", COMMAND)
ix.command.Add("plyfadein", {
	description = "Fades a player in",
	adminOnly = true,
	arguments = {
		ix.type.player,
		ix.type.number,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, target, duration, r, g, b, a)
		r = r or 0
		g = g or 0
		b = b or 0
		a = a or 255
		target:ScreenFade(SCREENFADE.PURGE, Color(r, g, b, a), 0, 0)
		target:ScreenFade(SCREENFADE.IN, Color(r, g, b, a), duration, 0)
		ix.util.Notify(
			string.format(
				"%s faded in %s's screen [%i %i %i %f/%fs]",
				client:Name(),
				target:Name(),
				r,
				g,
				b,
				a,
				duration
			)
		)
	end,
})
ix.command.Add("plyfadeout", {
	description = "Fades a player out",
	adminOnly = true,
	arguments = {
		ix.type.player,
		ix.type.number,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, target, duration, r, g, b, a)
		r = r or 0
		g = g or 0
		b = b or 0
		a = a or 255
		target:ScreenFade(SCREENFADE.PURGE, Color(r, g, b, a), 0, 0)
		target:ScreenFade(SCREENFADE.OUT, Color(r, g, b, a), duration, 0)
		timer.Simple(duration, function()
			target:ScreenFade(SCREENFADE.STAYOUT, Color(r, g, b, a), 0, 0)
		end)
		ix.util.Notify(
			string.format(
				"%s faded out %s's screen [%i %i %i %f/%fs]",
				client:Name(),
				target:Name(),
				r,
				g,
				b,
				a,
				duration
			)
		)
	end,
})
ix.command.Add("fadein", {
	description = "Fades the server in",
	adminOnly = true,
	arguments = {
		ix.type.number,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, duration, r, g, b, a)
		r = r or 0
		g = g or 0
		b = b or 0
		a = a or 255
		for k, target in pairs(player.GetAll()) do
			target:ScreenFade(SCREENFADE.PURGE, Color(r, g, b, a), 0, 0)
			target:ScreenFade(SCREENFADE.IN, Color(r, g, b, a), duration, 0)
		end
		ix.util.Notify(
			string.format("%s faded in everyone's screen [%i %i %i %f/%fs]", client:Name(), r, g, b, a, duration)
		)
	end,
})
ix.command.Add("fadeout", {
	description = "Fades the server out",
	adminOnly = true,
	arguments = {
		ix.type.number,
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
		bit.bor(ix.type.number, ix.type.optional),
	},
	OnRun = function(self, client, duration, r, g, b, a)
		r = r or 0
		g = g or 0
		b = b or 0
		a = a or 255
		for k, target in pairs(player.GetAll()) do
			target:ScreenFade(SCREENFADE.PURGE, Color(r, g, b, a), 0, 0)
			target:ScreenFade(SCREENFADE.OUT, Color(r, g, b, a), duration, 0)
		end
		timer.Simple(duration, function()
			for k, target in pairs(player.GetAll()) do
				target:ScreenFade(SCREENFADE.STAYOUT, Color(r, g, b, a), 0, 0)
			end
		end)
		ix.util.Notify(
			string.format("%s faded out everyone's screen [%i %i %i %f/%fs]", client:Name(), r, g, b, a, duration)
		)
	end,
})
ix.command.Add("unfade", {
	description = "Removes any fade effects.",
	adminOnly = true,
	OnRun = function(self, client)
		client:ScreenFade(SCREENFADE.PURGE, color_black, 0, 0)
		ix.util.Notify(string.format("%s unfaded their screen", client:Name()))
	end,
})
