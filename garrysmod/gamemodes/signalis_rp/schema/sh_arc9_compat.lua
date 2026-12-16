-- ARC9 compat patches (do not edit weapons/arc9_base).

--- KillTimer/SetTimer crash when ActiveTimers was never InitTimers'd (holster mid-init).
--- Also skip InitialDefaultClip free reserve for Helix-linked / already-suppressed guns.
local function patchArc9TimerGuards()
	local stored = weapons.GetStored("arc9_base")

	if (!istable(stored) or stored._havenTimerNilGuard) then
		return istable(stored) and stored._havenTimerNilGuard == true
	end

	local oldKillTimer = stored.KillTimer
	local oldSetTimer = stored.SetTimer
	local oldTimerExists = stored.TimerExists
	local oldInitialDefaultClip = stored.InitialDefaultClip

	stored.KillTimer = function(self, id)
		if (!IsValid(self)) then
			return
		end

		if (!self.ActiveTimers) then
			if (self.InitTimers) then
				self:InitTimers()
			else
				self.ActiveTimers = {}
			end

			return
		end

		if (isfunction(oldKillTimer)) then
			return oldKillTimer(self, id)
		end
	end

	stored.SetTimer = function(self, time, callback, id)
		if (!IsValid(self)) then
			return
		end

		if (!self.ActiveTimers) then
			if (self.InitTimers) then
				self:InitTimers()
			else
				self.ActiveTimers = {}
			end
		end

		if (isfunction(oldSetTimer)) then
			return oldSetTimer(self, time, callback, id)
		end
	end

	stored.TimerExists = function(self, id)
		if (!IsValid(self)) then
			return false
		end

		if (!self.ActiveTimers) then
			if (self.InitTimers) then
				self:InitTimers()
			else
				self.ActiveTimers = {}
			end

			return false
		end

		if (isfunction(oldTimerExists)) then
			return oldTimerExists(self, id)
		end

		return false
	end

	-- Helix owns reserve; never grant free default ammo for inventory guns.
	if (isfunction(oldInitialDefaultClip)) then
		stored.InitialDefaultClip = function(self)
			if (!IsValid(self)) then
				return
			end

			if (istable(self.ixItem) or self.AlreadyGaveAmmo or self.ForceDefaultAmmo == 0) then
				self.AlreadyGaveAmmo = true
				self.ForceDefaultAmmo = 0

				return
			end

			return oldInitialDefaultClip(self)
		end
	end

	stored._havenTimerNilGuard = true

	return true
end

hook.Add("InitPostEntity", "ixHavenARC9TimerGuard", function()
	if (patchArc9TimerGuards()) then
		return
	end

	timer.Create("ixHavenARC9TimerGuardRetry", 1, 20, function()
		if (patchArc9TimerGuards()) then
			timer.Remove("ixHavenARC9TimerGuardRetry")
		end
	end)
end)

-- Also catch late addon reloads.
hook.Add("OnReloaded", "ixHavenARC9TimerGuard", function()
	timer.Simple(0, function()
		local stored = weapons.GetStored("arc9_base")

		if (istable(stored)) then
			stored._havenTimerNilGuard = nil
		end

		patchArc9TimerGuards()
	end)
end)

-- Suppress ARC9 "BAD GMOD SETTINGS" tickrate overlay for everyone (admin and non-admin).
-- Stock ARC9 only gates tickrate behind IsAdmin(); we disable it entirely so nobody sees it.
if (CLIENT) then
	local function killTickrateCause()
		if (istable(ARC9.BadConfigStuff) and istable(ARC9.BadConfigStuff.tickrate)) then
			ARC9.BadConfigStuff.tickrate.cause = function()
				return false
			end

			return true
		end

		return false
	end

	local function isTickrateWarningEntry(entry)
		if (not istable(entry)) then
			return false
		end

		if (ARC9.BadConfigStuff and entry == ARC9.BadConfigStuff.tickrate) then
			return true
		end

		local title = entry.title

		if (isstring(title) and string.find(string.lower(title), "tickrate", 1, true)) then
			return true
		end

		return false
	end

	local function suppressArc9TickrateWarning()
		if (!ARC9) then
			return false
		end

		local killed = killTickrateCause()

		if (isfunction(ARC9.DoCompatibilityCheck) and not ARC9._havenTickrateWarnPatched) then
			local oldCheck = ARC9.DoCompatibilityCheck
			local oldMake = ARC9.MakeBadConfigWindow

			ARC9.DoCompatibilityCheck = function(...)
				killTickrateCause()

				return oldCheck(...)
			end

			-- Belt-and-suspenders: strip tickrate rows even if cause() races true for anyone.
			if (isfunction(oldMake)) then
				ARC9.MakeBadConfigWindow = function(tbl, openincompatafter, incompattable)
					if (istable(tbl)) then
						local filtered = {}

						for _, entry in pairs(tbl) do
							if (not isTickrateWarningEntry(entry)) then
								filtered[#filtered + 1] = entry
							end
						end

						if (table.IsEmpty(filtered)) then
							if (openincompatafter and istable(incompattable) and not table.IsEmpty(incompattable) and isfunction(ARC9.MakeIncompatibleWindow)) then
								ARC9.MakeIncompatibleWindow(incompattable)
							end

							return
						end

						tbl = filtered
					end

					return oldMake(tbl, openincompatafter, incompattable)
				end
			end

			ARC9._havenTickrateWarnPatched = true
		end

		return ARC9._havenTickrateWarnPatched == true or killed
	end

	hook.Add("InitPostEntity", "ixHavenARC9SuppressTickrateWarn", function()
		if (suppressArc9TickrateWarning()) then
			return
		end

		timer.Create("ixHavenARC9SuppressTickrateWarnRetry", 1, 30, function()
			if (suppressArc9TickrateWarning()) then
				timer.Remove("ixHavenARC9SuppressTickrateWarnRetry")
			end
		end)
	end)

	hook.Add("OnReloaded", "ixHavenARC9SuppressTickrateWarn", function()
		timer.Simple(0, function()
			if (ARC9) then
				ARC9._havenTickrateWarnPatched = nil
			end

			suppressArc9TickrateWarning()
		end)
	end)
end
