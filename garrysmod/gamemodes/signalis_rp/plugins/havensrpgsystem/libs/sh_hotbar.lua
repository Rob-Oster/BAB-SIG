-- Per-character SF2e hotbar layout (travels with character data).

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.DATA_HOTBAR = "sf2e_hotbar"

rpg.HOTBAR_COMBAT_ONLY = {
	strike = true, stride = true, step = true, take_cover = true, reload = true,
	parry = true, raise_shield = true, hide = true, demoralize = true, seek = true, ready = true,
	delay = true, aim = true, area_fire = true, automatic_fire = true, spray = true, point_blank_shot = true,
	double_tap = true, power_strike = true, grapple = true, shove = true, trip = true, disarm = true, reposition = true,
	escape = true, feint = true, sneak = true, drop_prone = true, stand = true, crawl = true,
	tumble_through = true, climb = true, fly = true, swim = true,
	sustain = true, dismiss = true, mental_ward = true, advisor = true, direct = true,
	aid = true, stabilize = true, broken_chord = true
}

rpg.HOTBAR_OOC_ALLOWED = {
	cast_spell = true, battle_medicine = true, interact = true,
	stand = true, drop_prone = true,
	strike = true, stabilize = true, aid = true, seek = true, hide = true,
	parry = true, raise_shield = true
}

function rpg.DefaultHotbarLayout()
	return {
		version = 1,
		rows = {
			{
				{type = "action", id = "strike"},
				{type = "action", id = "stride"},
				{type = "action", id = "take_cover"},
				{type = "divider"},
				{type = "action", id = "parry"},
				{type = "action", id = "aim"},
			},
			{
				{type = "action", id = "hide"},
				{type = "action", id = "seek"},
				{type = "action", id = "aid"},
				{type = "action", id = "stabilize"},
				{type = "action", id = "battle_medicine"},
				{type = "divider"},
				{type = "action", id = "interact"},
				{type = "action", id = "cast_spell"},
				{type = "action", id = "ready"},
				{type = "action", id = "delay"},
			}
		}
	}
end

--- Combo = LMB primary / RMB folder. Folder-only = click opens the picker.
--- Children resolve from attack-trait combatActions (+ also) unless `include` is set.
rpg.ACTION_FOLDERS = {
	strike = {
		title = "Strike",
		subtitle = "Attack & combat skill actions",
		mode = "combo",
		primary = "strike",
		includeTraits = {"attack"},
		also = {"demoralize", "feint"},
		exclude = {strike = true},
	},
	stride = {
		title = "Stride",
		subtitle = "Movement",
		mode = "combo",
		primary = "stride",
		include = {"step", "tumble_through", "climb", "fly", "swim"},
		exclude = {stride = true},
	},
	parry = {
		title = "Parry",
		subtitle = "Defensive actions",
		mode = "combo",
		primary = "parry",
		include = {"raise_shield"},
		exclude = {parry = true},
	},
	feat = {
		title = "Feat",
		subtitle = "Feat & technique actions",
		mode = "folder",
		include = {
			"aim", "cast_spell", "sustain", "dismiss", "broken_chord",
			"mental_ward", "advisor", "direct",
		},
	},
}

local function registerInlineCombatAction(id, data)
	rpg.combatActions = rpg.combatActions or {list = {}}
	rpg.combatActions.list = rpg.combatActions.list or {}

	local existing = rpg.combatActions.list[id]

	if (istable(existing) and existing.name and existing._inline != true) then
		return
	end

	local def = existing or {}

	for key, value in pairs(data) do
		def[key] = value
	end

	def.uniqueID = id
	def._inline = true
	rpg.combatActions.list[id] = def
end

function rpg.RegisterInlineCombatActions()
	registerInlineCombatAction("disarm", {
		name = "Disarm",
		description = "Knock an item from a creature's grasp with Athletics.",
		cost = 1,
		traits = {"attack"},
		map = true,
		skill = "athletics",
	})
	registerInlineCombatAction("reposition", {
		name = "Reposition",
		description = "Move a grabbed or adjacent creature with Athletics into a space within your reach.",
		cost = 1,
		traits = {"attack"},
		map = true,
		skill = "athletics",
	})
	registerInlineCombatAction("tumble_through", {
		name = "Tumble Through",
		description = "Stride (or Climb/Fly/Swim) up to your Speed. Entering an unwilling creature's space requires an Acrobatics check; success treats their space as difficult terrain.",
		cost = 1,
		traits = {"move"},
		map = false,
		skill = "acrobatics",
	})
	registerInlineCombatAction("climb", {
		name = "Climb",
		description = "Move using your Climb Speed. Unavailable without one.",
		cost = 1,
		traits = {"move"},
		map = false,
	})
	registerInlineCombatAction("fly", {
		name = "Fly",
		description = "Move using your Flying Speed. Unavailable without one.",
		cost = 1,
		traits = {"move"},
		map = false,
	})
	registerInlineCombatAction("swim", {
		name = "Swim",
		description = "Move using your Swim Speed. Unavailable without one.",
		cost = 1,
		traits = {"move"},
		map = false,
	})
	registerInlineCombatAction("parry", {
		name = "Parry",
		description = "Position a Parry weapon or Inorganic fists defensively for +1 circumstance AC until your next turn.",
		cost = 1,
		traits = {},
		map = false,
	})
end

function rpg.ActionHasTrait(def, trait)
	if (!istable(def) or !isstring(trait)) then
		return false
	end

	for _, t in ipairs(def.traits or {}) do
		if (t == trait) then
			return true
		end
	end

	return false
end

--- Sorted unique child action ids for a folder (primary excluded).
function rpg.ResolveActionFolderIds(folderId)
	local folder = rpg.ACTION_FOLDERS and rpg.ACTION_FOLDERS[folderId]

	if (!istable(folder)) then
		return {}
	end

	local exclude = istable(folder.exclude) and folder.exclude or {}
	local seen = {}
	local ids = {}

	local function add(id)
		id = tostring(id or "")

		if (id == "" or exclude[id] or seen[id]) then
			return
		end

		seen[id] = true
		ids[#ids + 1] = id
	end

	if (istable(folder.include)) then
		for _, id in ipairs(folder.include) do
			add(id)
		end
	else
		for id, def in pairs((rpg.combatActions and rpg.combatActions.list) or {}) do
			if (!istable(def)) then
				continue
			end

			for _, trait in ipairs(folder.includeTraits or {}) do
				if (rpg.ActionHasTrait(def, trait)) then
					add(id)
					break
				end
			end
		end
	end

	for _, id in ipairs(folder.also or {}) do
		add(id)
	end

	table.sort(ids)

	return ids
end

hook.Add("HavenRpgRegisterDefaultActions", "HavenRpgInlineCombatActions", function()
	rpg.RegisterInlineCombatActions()
end)

-- lua_refresh / late include: register now if combatActions already bootstrapped.
if (rpg.combatActions and rpg.combatActions.list) then
	rpg.RegisterInlineCombatActions()
end

function rpg.ValidateHotbarLayout(layout)
	if (!istable(layout) or !istable(layout.rows)) then
		return rpg.DefaultHotbarLayout()
	end

	local out = {version = 1, rows = {}}

	for _, row in ipairs(layout.rows) do
		if (!istable(row)) then
			continue
		end

		local outRow = {}

		for _, slot in ipairs(row) do
			if (!istable(slot)) then
				continue
			end

			local typ = tostring(slot.type or "empty")

			if (typ == "divider") then
				outRow[#outRow + 1] = {type = "divider"}
			elseif (typ == "empty") then
				outRow[#outRow + 1] = {type = "empty"}
			elseif (typ == "action") then
				local id = tostring(slot.id or "")

				if (id != "" and (rpg.combatActions.list[id] or rpg.HOTBAR_OOC_ALLOWED[id] or rpg.HOTBAR_COMBAT_ONLY[id])) then
					outRow[#outRow + 1] = {type = "action", id = id}
				else
					outRow[#outRow + 1] = {type = "empty"}
				end
			end
		end

		if (#outRow > 0) then
			out.rows[#out.rows + 1] = outRow
		end
	end

	if (#out.rows == 0) then
		return rpg.DefaultHotbarLayout()
	end

	return out
end

function rpg.GetHotbarLayout(character)
	if (!character) then
		return rpg.DefaultHotbarLayout()
	end

	local data = character:GetData(rpg.DATA_HOTBAR, nil)

	return rpg.ValidateHotbarLayout(data)
end
