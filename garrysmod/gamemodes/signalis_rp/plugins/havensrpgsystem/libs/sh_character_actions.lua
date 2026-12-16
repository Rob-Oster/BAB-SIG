ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.actions = rpg.actions or {}
rpg.actions.categories = rpg.actions.categories or {}
rpg.actions.list = rpg.actions.list or {}

rpg.DATA_ACTION_TOGGLES = "haven_rpg_action_toggles"
rpg.DATA_PERSISTENT_ACTION = "haven_rpg_static_action"
rpg.DATA_STATIC_ACTION = rpg.DATA_PERSISTENT_ACTION -- legacy alias
rpg.DATA_EMERGENT_ACTION = "haven_rpg_emergent_action"
rpg.ACTION_PROMPT_MAX = 512
rpg.TOGGLE_KEY_TUNE_OUT = "tune_out_song"
rpg.TOGGLE_KEY_WORKER = "worker_mode"
rpg.TOGGLE_KEY_KEEN_WORKER = "keen_worker"

--- @realm shared
function rpg.IsSkillEffectEnabled(character, effectKey)
	if (!character or !isstring(effectKey) or effectKey == "") then
		return true
	end

	local toggles = character:GetData(rpg.DATA_ACTION_TOGGLES, {})

	if (istable(toggles) and toggles[effectKey] == false) then
		return false
	end

	return true
end

--- Stored toggle with an explicit default (nil means default).
-- @realm shared
function rpg.GetNamedActionToggle(character, key, defaultOn)
	if (!character or !isstring(key) or key == "") then
		return defaultOn and true or false
	end

	local toggles = character:GetData(rpg.DATA_ACTION_TOGGLES, {})

	if (!istable(toggles) or toggles[key] == nil) then
		return defaultOn and true or false
	end

	return toggles[key] and true or false
end

--- @realm shared
function rpg.IsWorkerModeEnabled(character)
	return rpg.GetNamedActionToggle(character, rpg.TOGGLE_KEY_WORKER, true)
end

--- @realm shared
function rpg.IsKeenWorkerModeEnabled(character)
	return rpg.GetNamedActionToggle(character, rpg.TOGGLE_KEY_KEEN_WORKER, false)
end

--- Stored Tune Out flag only. Actual think-mute also needs Protective Shielding T3+.
-- @realm shared
function rpg.IsTuneOutToggleOn(character)
	return rpg.GetNamedActionToggle(character, rpg.TOGGLE_KEY_TUNE_OUT, false)
end

--- @realm shared
function rpg.CanEnableTuneOut(character)
	return rpg.CharacterHasPowerTraitAtLeast and rpg.CharacterHasPowerTraitAtLeast(character, "protective_shielding", 3)
end

--- Listener is blocking /think with Tune Out (toggle on + T3 shielding).
-- @realm shared
function rpg.CharacterTunesOutThink(character)
	return rpg.IsTuneOutToggleOn(character) and rpg.CanEnableTuneOut(character)
end

--- @realm shared
function rpg.CanSeeTuneOutToggle(character)
	if (!character) then
		return false
	end

	-- Hörer+ (tier 2).
	if (rpg.GetCharacterBioresonanceTier and rpg.GetCharacterBioresonanceTier(character) >= 2) then
		return true
	end

	return rpg.CharacterHasPowerTraitAtLeast and rpg.CharacterHasPowerTraitAtLeast(character, "telepathic_hearing", 1)
end

--- @realm shared
function rpg.GetActionPromptText(character, dataKey)
	if (!character or !isstring(dataKey)) then
		return ""
	end

	local text = character:GetData(dataKey, "")

	return isstring(text) and text or ""
end

--- Resolve action UI strings without a player context (server `L()` needs a valid player).
local function havenRpgActionLang(key)
	local languages = ix.lang.stored

	if (istable(languages)) then
		local info = languages.english

		if (info and info[key]) then
			return info[key]
		end
	end

	if (CLIENT and isfunction(L)) then
		return L(key)
	end

	return key
end

local function ensureCategory(id, name)
	if (!rpg.actions.categories[id]) then
		rpg.actions.categories[id] = {
			id = id,
			name = name or id,
			order = 0,
			defaultExpanded = true,
			actions = {},
		}
	end

	return rpg.actions.categories[id]
end

--- @realm shared
function rpg.RegisterActionCategory(id, data)
	if (!isstring(id) or id == "") then
		return
	end

	data = istable(data) and data or {}
	local cat = ensureCategory(id, data.name or id)

	cat.name = data.name or cat.name
	cat.order = tonumber(data.order) or cat.order or 0

	if (data.defaultExpanded != nil) then
		cat.defaultExpanded = data.defaultExpanded and true or false
	end
end

--- @realm shared
function rpg.RegisterAction(id, data)
	if (!isstring(id) or id == "") then
		return
	end

	data = istable(data) and data or {}
	data.id = id
	data.category = isstring(data.category) and data.category != "" and data.category or "general"
	data.order = tonumber(data.order) or 0
	data.keywords = istable(data.keywords) and data.keywords or {}

	ensureCategory(data.category, data.category)
	rpg.actions.list[id] = data

	local cat = rpg.actions.categories[data.category]
	local found

	for _, aid in ipairs(cat.actions) do
		if (aid == id) then
			found = true
			break
		end
	end

	if (!found) then
		cat.actions[#cat.actions + 1] = id
	end
end

--- Toggle actions tied to movement subskill effects (gait / sprinting).
-- @realm shared
function rpg.RegisterToggleAction(id, data)
	data = istable(data) and data or {}
	data.type = "toggle"

	if (!isfunction(data.getEnabled)) then
		data.getEnabled = function(character)
			return rpg.IsSkillEffectEnabled(character, data.effectKey)
		end
	end

	if (!isfunction(data.setEnabled)) then
		local effectKey = data.effectKey

		data.setEnabled = function(character, enabled)
			if (SERVER and isstring(effectKey) and effectKey != "" and character.SetHavenRpgActionEffect) then
				character:SetHavenRpgActionEffect(effectKey, enabled)
			end
		end
	end

	rpg.RegisterAction(id, data)
end

--- Sorted categories with action id lists for UI / search.
-- @realm shared
function rpg.GetActionCatalog()
	local cats = {}

	for id, cat in pairs(rpg.actions.categories) do
		cats[#cats + 1] = cat
	end

	table.sort(cats, function(a, b)
		if (a.order != b.order) then
			return a.order < b.order
		end

		return string.lower(a.name or "") < string.lower(b.name or "")
	end)

	for _, cat in ipairs(cats) do
		table.sort(cat.actions, function(a, b)
			local defA = rpg.actions.list[a]
			local defB = rpg.actions.list[b]

			local oa = defA and defA.order or 0
			local ob = defB and defB.order or 0

			if (oa != ob) then
				return oa < ob
			end

			return string.lower(defA and defA.title or a) < string.lower(defB and defB.title or b)
		end)
	end

	return cats
end

local function registerDefaultActions()
	rpg.RegisterActionCategory("skillEffects", {
		name = havenRpgActionLang("havenRpgActionCategorySkillEffects"),
		order = 1,
		defaultExpanded = true,
	})

	local walkKey = (rpg.MOVEMENT_SUBSKILLS and rpg.MOVEMENT_SUBSKILLS.walk) or "gait"
	local runKey = (rpg.MOVEMENT_SUBSKILLS and rpg.MOVEMENT_SUBSKILLS.run) or "sprinting"

	rpg.RegisterToggleAction("toggle_gait", {
		category = "skillEffects",
		title = havenRpgActionLang("havenRpgActionToggleGait"),
		description = havenRpgActionLang("havenRpgActionToggleGaitDesc"),
		effectKey = walkKey,
		order = 1,
		keywords = {"gait", "walk", "walking", "speed"},
	})

	rpg.RegisterToggleAction("toggle_sprinting", {
		category = "skillEffects",
		title = havenRpgActionLang("havenRpgActionToggleSprinting"),
		description = havenRpgActionLang("havenRpgActionToggleSprintingDesc"),
		effectKey = runKey,
		order = 2,
		keywords = {"sprint", "sprinting", "run", "running", "speed"},
	})

	rpg.RegisterToggleAction("tune_out_song", {
		category = "skillEffects",
		title = havenRpgActionLang("havenRpgActionTuneOut"),
		description = havenRpgActionLang("havenRpgActionTuneOutDesc"),
		order = 3,
		keywords = {"tune", "bioresonance", "think", "song", "shielding"},
		shouldShow = function(character)
			return rpg.CanSeeTuneOutToggle(character)
		end,
		getEnabled = function(character)
			return rpg.IsTuneOutToggleOn(character)
		end,
		canEnable = function(character, enabled)
			if (!enabled) then
				return true
			end

			return rpg.CanEnableTuneOut(character)
		end,
		setEnabled = function(character, enabled)
			if (SERVER and character.SetHavenRpgActionEffect) then
				if (enabled and !rpg.CanEnableTuneOut(character)) then
					return false
				end

				character:SetHavenRpgActionEffect(rpg.TOGGLE_KEY_TUNE_OUT, enabled)
			end
		end,
	})

	rpg.RegisterActionCategory("static", {
		name = havenRpgActionLang("havenRpgActionCategoryStatic"),
		order = 2,
		defaultExpanded = true,
	})

	rpg.RegisterToggleAction("worker_mode", {
		category = "static",
		title = havenRpgActionLang("havenRpgActionWorkerMode"),
		description = havenRpgActionLang("havenRpgActionWorkerModeDesc"),
		order = 1,
		keywords = {"worker", "blueprint", "deconstruct", "survey", "mine"},
		getEnabled = function(character)
			return rpg.IsWorkerModeEnabled(character)
		end,
		setEnabled = function(character, enabled)
			if (SERVER and character.SetHavenRpgActionEffect) then
				character:SetHavenRpgActionEffect(rpg.TOGGLE_KEY_WORKER, enabled)

				if (!enabled) then
					character:SetHavenRpgActionEffect(rpg.TOGGLE_KEY_KEEN_WORKER, false)
				end
			end
		end,
	})

	rpg.RegisterToggleAction("keen_worker", {
		category = "static",
		title = havenRpgActionLang("havenRpgActionKeenWorker"),
		description = havenRpgActionLang("havenRpgActionKeenWorkerDesc"),
		order = 2,
		keywords = {"keen", "worker", "tooltip", "hack", "deconstruct"},
		getEnabled = function(character)
			return rpg.IsKeenWorkerModeEnabled(character)
		end,
		setEnabled = function(character, enabled)
			if (SERVER and character.SetHavenRpgActionEffect) then
				character:SetHavenRpgActionEffect(rpg.TOGGLE_KEY_KEEN_WORKER, enabled)

				if (enabled) then
					character:SetHavenRpgActionEffect(rpg.TOGGLE_KEY_WORKER, true)
				end
			end
		end,
	})

	rpg.RegisterActionCategory("roleplay", {
		name = havenRpgActionLang("havenRpgActionCategoryRoleplay"),
		order = 3,
		defaultExpanded = true,
	})

	rpg.RegisterAction("set_persistent_action", {
		category = "roleplay",
		type = "prompt",
		title = havenRpgActionLang("havenRpgActionPersistent"),
		description = havenRpgActionLang("havenRpgActionPersistentDesc"),
		order = 1,
		keywords = {"persistent", "action", "description", "it", "uniform"},
		dataKey = rpg.DATA_PERSISTENT_ACTION,
		promptTitle = "havenRpgActionPersistentTitle",
		promptBody = "havenRpgActionPersistentPrompt",
		getEnabled = function(character)
			return rpg.GetActionPromptText(character, rpg.DATA_PERSISTENT_ACTION) != ""
		end,
	})

	rpg.RegisterAction("set_emergent_action", {
		category = "roleplay",
		type = "prompt",
		title = havenRpgActionLang("havenRpgActionEmergent"),
		description = havenRpgActionLang("havenRpgActionEmergentDesc"),
		order = 2,
		keywords = {"emergent", "action", "suit", "injury", "offizier"},
		dataKey = rpg.DATA_EMERGENT_ACTION,
		promptTitle = "havenRpgActionEmergentTitle",
		promptBody = "havenRpgActionEmergentPrompt",
		getEnabled = function(character)
			return rpg.GetActionPromptText(character, rpg.DATA_EMERGENT_ACTION) != ""
		end,
	})

	rpg.RegisterAction("set_detailed_description", {
		category = "roleplay",
		type = "click",
		title = havenRpgActionLang("havenRpgActionDetailedDesc"),
		description = havenRpgActionLang("havenRpgActionDetailedDescDesc"),
		order = 3,
		keywords = {"detailed", "description", "detdesc", "reference", "image", "url"},
		getEnabled = function(character)
			local det = ix.plugin and ix.plugin.Get("detaileddescriptions")

			return det and det.CharacterHasDetailedDescriptionSet and det:CharacterHasDetailedDescriptionSet(character)
		end,
		onClick = function(character)
			if (CLIENT) then
				local det = ix.plugin and ix.plugin.Get("detaileddescriptions")

				if (det and det.OpenEditDetailedDescription) then
					det:OpenEditDetailedDescription()
				elseif (IsValid(LocalPlayer())) then
					ix.command.Send("CharDetDesc")
				end
			end
		end,
	})
end

-- GMod's `Initialize` hook often fires before Helix loads plugins; register after plugins + RPG defs load.
hook.Add("InitializedPlugins", "HavenRpgRegisterDefaultActions", function()
	registerDefaultActions()
end)
hook.Add("HavenRpgRegisterDefaultActions", "HavenRpgRegisterDefaultActions", registerDefaultActions)

if (SERVER) then
	local charMeta = ix.meta.character

	function charMeta:SetHavenRpgActionEffect(effectKey, enabled)
		if (!isstring(effectKey) or effectKey == "") then
			return
		end

		local toggles = rpg.CopyTable(self:GetData(rpg.DATA_ACTION_TOGGLES, {}))

		toggles[effectKey] = enabled and true or false
		self:SetData(rpg.DATA_ACTION_TOGGLES, toggles)

		local client = self:GetPlayer()

		if (IsValid(client) and rpg.RefreshMovementSpeeds) then
			rpg.RefreshMovementSpeeds(client, self)
		end
	end

	function charMeta:HavenRpgSyncActionAppearance()
		local client = self:GetPlayer()

		if (!IsValid(client)) then
			return
		end

		local persistentText = rpg.GetActionPromptText(self, rpg.DATA_PERSISTENT_ACTION)
		local emergentText = rpg.GetActionPromptText(self, rpg.DATA_EMERGENT_ACTION)

		client:SetNetVar("havenPersistentAction", persistentText != "" and persistentText or nil)
		client:SetNetVar("havenEmergentAction", emergentText != "" and emergentText or nil)
	end

	function charMeta:HavenRpgSetActionPrompt(dataKey, text)
		if (dataKey != rpg.DATA_PERSISTENT_ACTION and dataKey != rpg.DATA_EMERGENT_ACTION) then
			return false
		end

		text = isstring(text) and text:gsub("#", "#​") or ""
		text = text:gsub("^%s+", ""):gsub("%s+$", "")

		if (text:utf8len() > rpg.ACTION_PROMPT_MAX) then
			text = text:utf8sub(1, rpg.ACTION_PROMPT_MAX)
		end

		self:SetData(dataKey, text)
		self:HavenRpgSyncActionAppearance()

		return true
	end

	function charMeta:HavenRpgSetActionToggle(actionId, enabled)
		local def = rpg.actions.list[actionId]

		if (!def) then
			return false
		end

		enabled = enabled and true or false

		if (isfunction(def.canEnable) and !def.canEnable(self, enabled)) then
			return false
		end

		if (isfunction(def.setEnabled)) then
			local ok = def.setEnabled(self, enabled)

			if (ok == false) then
				return false
			end

			return true
		end

		return false
	end
end
