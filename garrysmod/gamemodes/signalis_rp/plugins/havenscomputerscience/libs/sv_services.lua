--[[
	Background PRISM services — installed EXEs can keep working with nobody seated.

	Design:
	- Jobs live on machine state (prismServices), persisted in meta_json.
	- Only machines with armed jobs are indexed (no full-DB scan every tick).
	- Global caps: few runs per tick, minimum interval per job, same VM wall-clock.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.services = ix.cs.services or {}

-- [machineId] = true
local serviceIndex = {}
local tickBusy = false

local function Limits()
	return (ix.cs.prism and ix.cs.prism.LIMITS) or {}
end

function ix.cs.services.IndexHas(machineId)
	return serviceIndex[machineId] == true
end

function ix.cs.services.RefreshIndex(state)
	if (!istable(state) or !isstring(state.machineId)) then
		return
	end

	local any = false
	local jobs = state.prismServices

	if (istable(jobs)) then
		for programId, job in pairs(jobs) do
			if (istable(job) and job.enabled == true) then
				local installed = state.installed and state.installed[programId]

				if (istable(installed) and installed.prism and isstring(installed.bytecode)) then
					any = true
					break
				end
			end
		end
	end

	if (any) then
		serviceIndex[state.machineId] = true
	else
		serviceIndex[state.machineId] = nil
	end
end

function ix.cs.services.Arm(state, programId, intervalSeconds)
	if (!istable(state) or !isstring(programId) or programId == "") then
		return false, "Invalid service target."
	end

	local installed = state.installed and state.installed[programId]

	if (!istable(installed) or !installed.prism or !isstring(installed.bytecode)) then
		return false, "Install a compiled PRISM EXE first, then arm it as a service."
	end

	local limits = Limits()
	local minInterval = tonumber(limits.bgMinInterval) or 5
	local interval = math.Clamp(math.floor(tonumber(intervalSeconds) or 30), minInterval, 3600)

	state.prismServices = state.prismServices or {}
	state.prismServices[programId] = {
		enabled = true,
		interval = interval,
		lastRun = tonumber(state.prismServices[programId] and state.prismServices[programId].lastRun) or 0,
		armedAt = os.time()
	}

	ix.cs.services.RefreshIndex(state)

	if (ix.cs.machines and ix.cs.machines.Persist) then
		ix.cs.machines.Persist(state.machineId)
	end

	return true, interval
end

function ix.cs.services.Disarm(state, programId)
	if (!istable(state) or !isstring(programId)) then
		return false, "Invalid service target."
	end

	if (istable(state.prismServices)) then
		state.prismServices[programId] = nil
	end

	ix.cs.services.RefreshIndex(state)

	if (ix.cs.machines and ix.cs.machines.Persist) then
		ix.cs.machines.Persist(state.machineId)
	end

	return true
end

function ix.cs.services.DisarmAllForProgram(state, programId)
	return ix.cs.services.Disarm(state, programId)
end

local function FindWorldEntity(machineId)
	for _, className in ipairs({"ix_haven_desktop_computer", "ix_haven_server_rack"}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (ent.GetMachineID and ent:GetMachineID() == machineId) then
				return ent
			end
		end
	end
end

local function RunJob(state, programId, job)
	local installed = state.installed and state.installed[programId]

	if (!istable(installed) or !isstring(installed.bytecode)) then
		ix.cs.services.Disarm(state, programId)
		return false
	end

	if (!ix.cs.machines or !ix.cs.machines.RunPrismBackground) then
		return false
	end

	-- Handheld PDAs: refresh wireless using current item / carrier position.
	if (state.isHandheld and ix.cs.machines.RefreshHandheldLink) then
		ix.cs.machines.RefreshHandheldLink(state)
	end

	local ok = ix.cs.machines.RunPrismBackground(state, programId)
	-- Wall-clock so intervals survive map/server restarts (CurTime resets).
	job.lastRun = os.time()

	return ok == true
end

local function CollectDueJobs()
	local due = {}
	local now = os.time()

	for machineId in pairs(serviceIndex) do
		local state = ix.cs.machines.GetShadow and ix.cs.machines.GetShadow(machineId)

		if (!state) then
			-- Cold machine with armed services — wake just enough to tick.
			if (ix.cs.machines.Ensure) then
				ix.cs.machines.Ensure(machineId, function(loaded)
					if (loaded) then
						ix.cs.services.RefreshIndex(loaded)
					end
				end)
			end

			continue
		end

		for programId, job in pairs(state.prismServices or {}) do
			if (!istable(job) or job.enabled != true) then
				continue
			end

			local interval = math.max(tonumber(job.interval) or 30, tonumber(Limits().bgMinInterval) or 5)
			local last = tonumber(job.lastRun) or 0

			if ((now - last) >= interval) then
				due[#due + 1] = {
					machineId = machineId,
					programId = programId,
					state = state,
					job = job,
					overdue = now - last
				}
			end
		end
	end

	table.sort(due, function(a, b)
		return a.overdue > b.overdue
	end)

	return due
end

function ix.cs.services.Tick()
	if (tickBusy) then
		return
	end

	tickBusy = true

	local maxPerTick = tonumber(Limits().bgMaxRunsPerTick) or 8
	local due = CollectDueJobs()
	local ran = 0
	local dirty = {}

	for _, item in ipairs(due) do
		if (ran >= maxPerTick) then
			break
		end

		if (RunJob(item.state, item.programId, item.job)) then
			ran = ran + 1
			dirty[item.machineId] = item.state
		end
	end

	for machineId in pairs(dirty) do
		if (ix.cs.machines and ix.cs.machines.Persist) then
			ix.cs.machines.Persist(machineId)
		end
	end

	tickBusy = false
end

function ix.cs.services.BootstrapHandhelds()
	for _, item in pairs(ix.item.instances or {}) do
		if (!istable(item) or !item.isCSHandheld) then
			continue
		end

		local machineId = item.GetData and item:GetData("csMachineId")

		if (!isstring(machineId) or machineId == "") then
			continue
		end

		if (ix.cs.machines and ix.cs.machines.BindHandheldItem) then
			ix.cs.machines.BindHandheldItem(item, machineId)
		end
	end
end

function ix.cs.services.BootstrapFromWorld()
	local classes = {"ix_haven_desktop_computer", "ix_haven_server_rack"}

	for _, className in ipairs(classes) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			local id = ent.GetMachineID and ent:GetMachineID()

			if (isstring(id) and id != "" and ix.cs.machines and ix.cs.machines.Ensure) then
				ix.cs.machines.Ensure(id, function(state)
					if (state) then
						ix.cs.services.RefreshIndex(state)
					end
				end)
			end
		end
	end

	ix.cs.services.BootstrapHandhelds()
end

timer.Create("ixCSPrismServices", 2, 0, function()
	if (ix.cs.services and ix.cs.services.Tick) then
		ix.cs.services.Tick()
	end
end)

hook.Add("InitPostEntity", "ixCSPrismServicesBoot", function()
	timer.Simple(3, function()
		if (ix.cs.services and ix.cs.services.BootstrapFromWorld) then
			ix.cs.services.BootstrapFromWorld()
		end
	end)
end)

hook.Add("InitializedPlugins", "ixCSPrismServicesHandheld", function()
	timer.Simple(5, function()
		if (ix.cs.services and ix.cs.services.BootstrapHandhelds) then
			ix.cs.services.BootstrapHandhelds()
		end
	end)
end)
