-- Starfinder 2e core loader (replaces Haven point-buy loader).
-- Helix loads libs alphabetically; this file must stay sh_00_* so it runs first.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

-- Legacy data keys (wiped on major patch)
rpg.DATA_ATTRIBUTES = "haven_rpg_attributes"
rpg.DATA_SKILLS = "haven_rpg_skills"
rpg.DATA_SUBSKILLS = "haven_rpg_subskills"
rpg.DATA_POINTS_ATTRIBUTE = "haven_rpg_points_attribute"
rpg.DATA_POINTS_SKILL = "haven_rpg_points_skill"
rpg.DATA_POINTS_SUBSKILL = "haven_rpg_points_subskill"
rpg.DATA_TRAITS = "haven_rpg_traits"
rpg.DATA_PROFICIENCIES = "haven_rpg_proficiencies"
rpg.DATA_LANGUAGES = "haven_rpg_languages"
--- Per-language admin fluency floors (uid -> 0-100). Free for pool cost; only staff can lower.
rpg.DATA_LANGUAGE_ADMIN_FLOORS = "haven_rpg_language_admin_floors"
--- True once an admin explicitly sets a floor via /langmenu. Distinguishes
--- staff-granted floors from the retired blanket migration.
rpg.DATA_LANGUAGE_FLOORS_EXPLICIT = "haven_rpg_language_floors_explicit"
--- Legacy watermark (migrated into per-language floors, then cleared).
rpg.DATA_LANGUAGE_POOL_GRANT = "haven_rpg_language_pool_grant"

-- SF2e sheet data keys
rpg.DATA_LEVEL = "sf2e_level"
rpg.DATA_XP = "sf2e_xp"
rpg.DATA_PENDING_LEVELS = "sf2e_pending_levels"
rpg.DATA_ANCESTRY = "sf2e_ancestry"
rpg.DATA_HERITAGE = "sf2e_heritage"
rpg.DATA_BACKGROUND = "sf2e_background"
rpg.DATA_CUSTOM_BACKGROUND = "sf2e_custom_background"
rpg.DATA_CUSTOM_LORE = "sf2e_custom_lore"
rpg.DATA_ADMIN_LORES = "sf2e_admin_lores" -- staff-granted lore ranks; separate from chargen budget
-- Staff Force Awards: feats / ranks / flat bonuses that survive respec and do not cost build budget.
rpg.DATA_ADMIN_AWARDS = "sf2e_admin_awards"
rpg.CUSTOM_LORE_ID = "custom_lore"
rpg.DATA_CLASS = "sf2e_class"
rpg.DATA_SUBCLASS = "sf2e_subclass"
rpg.DATA_FEATS = "sf2e_feats"
rpg.DATA_SKILL_RANKS = "sf2e_skill_ranks"
rpg.DATA_LORE = "sf2e_lore"
rpg.DATA_PERCEPTION_RANK = "sf2e_perception_rank"
rpg.DATA_SAVE_FORT = "sf2e_save_fort"
rpg.DATA_SAVE_REF = "sf2e_save_ref"
rpg.DATA_SAVE_WILL = "sf2e_save_will"
rpg.DATA_WEAPON_PROF = "sf2e_weapon_prof"
rpg.DATA_ARMOR_PROF = "sf2e_armor_prof"
rpg.DATA_SPELL_SLOTS = "sf2e_spell_slots"
rpg.DATA_FOCUS_POINTS = "sf2e_focus_points"
rpg.DATA_FOCUS_MAX = "sf2e_focus_max"
rpg.DATA_HERO_POINTS = "sf2e_hero_points"
rpg.DATA_CONDITIONS = "sf2e_conditions"
rpg.DATA_CONDITION_ROUNDS = "sf2e_condition_rounds"
rpg.DATA_DYING = "sf2e_dying"
rpg.DATA_WOUNDED = "sf2e_wounded"
rpg.DATA_DOOMED = "sf2e_doomed"
-- Seconds remaining until a nonlethal knockout wakes at 1 HP (OOC: wall clock; combat: per turn).
rpg.DATA_UNCONSCIOUS_REMAIN = "sf2e_unconscious_remain"
rpg.DATA_TEMP_HP = "sf2e_temp_hp"
rpg.DATA_ALLEGIANCE = "sf2e_allegiance"
rpg.DATA_SHEET_COMPLETE = "sf2e_sheet_complete"
rpg.DATA_HERITAGE_UNLOCK = "sf2e_heritage_unlock"
rpg.DATA_ATTRIBUTE_BOOSTS = "sf2e_attribute_boosts"
rpg.DATA_BUILD = "sf2e_build"
-- Party Combat preference: when true, later systems treat this character as party-combat willing.
rpg.DATA_PARTY_COMBAT = "sf2e_party_combat"
rpg.DATA_PARTY_ID = "sf2e_party_id"
rpg.DATA_PARTY_CODE = "sf2e_party_code"
rpg.DATA_PARTY_CODES = "sf2e_party_codes"
rpg.DATA_ACTIVE_PARTY = "sf2e_active_party"
rpg.DATA_VITALS_SNAPSHOT = "sf2e_vitals_snapshot"
rpg.DATA_HEALTH = "sf2e_health"

rpg.TIER_ATTRIBUTE = 1
rpg.TIER_SKILL = 2
rpg.TIER_SUBSKILL = 3
rpg.TIER_TRAIT = 4
rpg.TIER_POINTS_ATTRIBUTE = 5
rpg.TIER_POINTS_SKILL = 6
rpg.TIER_POINTS_SUBSKILL = 7
rpg.TIER_PROFICIENCY = 8

rpg.RANK_UNTRAINED = 0
rpg.RANK_TRAINED = 1
rpg.RANK_EXPERT = 2
rpg.RANK_MASTER = 3
rpg.RANK_LEGENDARY = 4

rpg.RANK_BONUS = {[0] = 0, [1] = 2, [2] = 4, [3] = 6, [4] = 8}
rpg.RANK_NAMES = {[0] = "Untrained", [1] = "Trained", [2] = "Expert", [3] = "Master", [4] = "Legendary"}
rpg.ATTR_KEYS = {"str", "dex", "con", "int", "wis", "cha"}
rpg.DEFAULT_ALLEGIANCE_PLAYER = "L85 Crew"
rpg.DEFAULT_ALLEGIANCE_CENT = "Hostiles"
rpg.UNITS_PER_FOOT = 16
rpg.SECONDS_PER_ROUND = 6
rpg.UNCONSCIOUS_DURATION = 300 -- 5 minutes baseline wake timer (seconds)
rpg.UNCONSCIOUS_MAX_DURATION = 600 -- Hard cap from repeated nonlethal hits while unconscious

rpg.XP_RANKS = {
	trivial = {label = "Trivial", xp = 10},
	low = {label = "Low", xp = 20},
	moderate = {label = "Moderate", xp = 30},
	severe = {label = "Severe", xp = 40},
	extreme = {label = "Extreme", xp = 60},
	legendary = {label = "Legendary", xp = 80}
}

rpg.skills = rpg.skills or {list = {}}
rpg.skills.list = rpg.skills.list or {}
rpg.subskills = rpg.subskills or {list = {}}
rpg.subskills.list = rpg.subskills.list or {}
rpg.traits = rpg.traits or {list = {}}
rpg.traits.list = rpg.traits.list or {}
rpg.proficiencies = rpg.proficiencies or {list = {}}
rpg.proficiencies.list = rpg.proficiencies.list or {}
rpg.languages = rpg.languages or {list = {}}
rpg.languages.list = rpg.languages.list or {}
rpg.ancestries = rpg.ancestries or {list = {}}
rpg.ancestries.list = rpg.ancestries.list or {}
rpg.heritages = rpg.heritages or {list = {}}
rpg.heritages.list = rpg.heritages.list or {}
rpg.backgrounds = rpg.backgrounds or {list = {}}
rpg.backgrounds.list = rpg.backgrounds.list or {}
rpg.classes = rpg.classes or {list = {}}
rpg.classes.list = rpg.classes.list or {}
rpg.archetypes = rpg.archetypes or {list = {}}
rpg.archetypes.list = rpg.archetypes.list or {}
rpg.feats = rpg.feats or {list = {}}
rpg.feats.list = rpg.feats.list or {}
rpg.actions = rpg.actions or {list = {}}
rpg.actions.list = rpg.actions.list or {}
-- Combat ACTION defs live here so LoadRpgDefinitionFiles never wipes
-- roleplay toggles (Persistent/Emergent Action, Gait, etc.) registered on rpg.actions.
rpg.combatActions = rpg.combatActions or {list = {}}
rpg.combatActions.list = rpg.combatActions.list or {}
rpg.conditions = rpg.conditions or {list = {}}
rpg.conditions.list = rpg.conditions.list or {}
rpg.spells = rpg.spells or {list = {}}
rpg.spells.list = rpg.spells.list or {}
rpg.lores = rpg.lores or {list = {}}
rpg.lores.list = rpg.lores.list or {}

rpg.LORE_CATEGORY_LABELS = {
	engineering = "Engineering",
	military = "Military",
	academic = "Academic",
	civil = "Civil",
	occult = "Occult",
	regional = "Regional",
	trade = "Trade",
	["Common Lores"] = "Common Lores",
	["Scholastic Lores"] = "Scholastic Lores",
	["Forbidden Lores"] = "Forbidden Lores",
	common = "Common Lores",
	scholastic = "Scholastic Lores",
	forbidden = "Forbidden Lores"
}

rpg.BIO_TIER_IDS = {
	"gedampft", "hoerer", "aufmerksam", "lautsprecher", "saenger",
	"musiker", "pianist", "influencer", "conduktor", "goett"
}

-- Old "Bioresonant" class rename → "Resonant". Keep aliases so existing sheets still resolve.
rpg.CLASS_ID_ALIASES = {
	bioresonant = "resonant"
}

rpg.SUBCLASS_ID_ALIASES = {
	artisan = "tradesman",
	clerk = "expert"
}

rpg.BACKGROUND_ID_ALIASES = {
	bioresonant_touched = "resonant_touched",
	warped_experiment = "abscheulichkeit"
}

rpg.HERITAGE_ID_ALIASES = {
	aeon = "national" -- old file id; National Gestalt → National
}

rpg.FEAT_ID_ALIASES = {
	bioresonant_dedication = "resonant_dedication",
	bioresonant_apotheosis = "resonant_ascension",
	bioresonant_lorekeeper = "lorekeeper",
	resonant_lorekeeper = "lorekeeper",
	-- Ancestry renames (old file id → new)
	adaptive_gestalt = "adaptive",
	block_assignment = "cornerwise",
	both_kinds_of_blood = "cooperative_personhood",
	cadre_imprint = "comrade_protektor",
	calibration_cycle = "autorepair",
	corridor_child = "fleet_footed",
	emigrant_papers = "trained_to_talk",
	factory_hardy = "built_to_last",
	flesh_that_remembers = "survivor",
	freeze_the_panic = "reassuring_empath",
	immortal_serial = "titanium_willpower",
	last_human_standing = "unstoppable",
	memory_quarantine = "trained_psyche",
	name_that_survives = "selfless_embrace",
	nation_memory = "national_savant",
	night_shift_eyes = "cat_eyes",
	originals_ghost = "resurfaced",
	persona_stabilization = "uncanny_focus",
	polyethylene_skin = "kratzfest",
	protektor_training = "koschei_manifest",
	quiet_heartbeat = "mortal_resolve",
	ration_queue_hands = "rotfront_trash",
	replica_duty = "duty_bound",
	resonant_sensitivity = "sixth_sense",
	unbroken_serial = "stalwart",
	unlogged_birth = "forgettable_face",
	shell_overclock = "overclocked",
	signal_scar = "aberrant",
	songless_will = "resilient_rebuke",
	unit_persona_lock = "by_design",
	-- Archetype renames (old file id → new). No covering_fire alias: class soldier still owns that id.
	song_cantrip = "earworm",
	silent_kill = "suffocating_strike",
	vital_mark = "backscratcher",
	ghost_step = "fleet",
	cadre_veteran = "bulkhead",
	shock_drill = "first_blood",
	miracle_stitch = "not_on_my_watch",
	miracle_machine = "emergency_repairs",
	field_armorer = "quick_fix",
	spare_parts = "make_do",
	indispensable_hands = "mentor",
	station_knowhow = "a_thing_or_two",
	riot_command = "national_titanium",
	choir_link = "mindguard",
	harmonic_focus = "attuned",
	cadre_broadcast = "tactical_maneuver",
	mission_voice = "air_of_authority",
	rally_cry = "inspire",
	-- General renames. No fleet→fast alias: archetype Fleet already owns `fleet`.
	undying_cadre = "tough_as_nails",
	fearless_frame = "fearless",
	unbreakable_resolve = "resolute_bastion",
	tireless_march = "route_marcher",
	low_metabolism = "slow_metabolism",
	polyglot_conditioning = "hobby_linguist",
	bunker_born = "bunkerborn",
	signal_linguist = "professional_linguist",
	swift_stride = "sprinter",
	ration_discipline = "hardcore_rationing",
	scavengers_stomach = "vulture_of_necessity",
	braced_footing = "braced_for_impact",
	armor_drill = "light_armor_proficiency",
	weapon_drill = "simple_weapon_proficiency",
	iron_nerve = "nerves_of_steel",
	corridor_reflexes = "hypervigilant",
	incredible_initiative = "vigilant",
	power_attack_style = "savage_attacker",
	-- Skill renames
	ward_medic = "medical_multitasker",
	unshakable_watch = "night_watch",
	titan_grappler = "sapr_wrestler",
	student_of_the_canon = "student_of_the_cosmos",
	scavengers_eye = "careful_scavenger",
	quiet_allies = "kommando_tactics",
	lock_savant = "jailbreaker",
	intimidate_demoralize = "intimidating_glare",
	hollow_fauna_handler = "intimidating_song",
	hefty_hauler = "hauler",
	forged_authorization = "infamous_forgery",
	arcane_sense = "extrasensory_perception",
	blight_reader = "natural_savant",
	cat_fall = "ukemi",
	-- Class feat renames (old file id -> new). harmonic_focus stays -> attuned (archetype);
	-- class Harmonic Focus is now happy_hour (no alias from harmonic_focus).
	adamant_frame = "walk_it_off",
	armor_breaker = "stiletto_strike",
	battle_tempo = "squad_leader",
	bayonet_rush = "rush",
	breach_charge = "doorkicker",
	broadcast_dread = "phobia_lacrimosa",
	bulwark_advance = "shield_forward",
	cadre_overwatch = "got_your_back",
	cadre_synchrony = "phalanx_commander",
	choir_of_two = "focus_bond",
	cold_read = "like_a_book",
	command_presence = "respect_of_office",
	conductor_surge = "synaptic_overcharge",
	confession_protocol = "by_the_short_hairs",
	contingency_plan = "reassuring_leadership",
	corridor_discipline = "chokepoint",
	crew_served_discipline = "crew_served",
	dead_eye_shot = "opening_shot",
	deep_archive_access = "erudite",
	demoralizing_bulletin = "baleful_presence",
	dirge_of_the_corridor = "discordant_pulse",
	doorway_executioner = "interdictor",
	dossier_leverage = "deepest_and_darkest",
	dossier_shot = "bullseye",
	dread_whisper = "unease",
	empyrean_gaze = "extrasensory_sight",
	field_marshal = "frontline_leadership",
	field_repair_drill = "under_pressure",
	flanking_orders = "coordination",
	flesh_attune = "flesh_whisperer",
	flesh_rewrite = "flesh_weaver",
	frame_conscription = "borrowed_frame",
	get_them_moving = "faster",
	ghost_exit = "slip_away",
	ghost_stride = "deft_dash",
	grinder_barrage = "hailstorm",
	heavy_frame_drill = "ironclad",
	hollow_the_mind = "empty_shell",
	improvised_ordnance = "freedom_bomb",
	keeper_of_the_station = "station_keys",
	last_stand_protocol = "recalcitrance",
	machine_link = "circuits_listen",
	mark_target = "paint_them",
	master_of_the_line = "my_thing",
	mind_hook = "overwhelm",
	mission_brief = "advisor",
	overclock_repair = "extended_service_life",
	perfect_briefing = "mission_planner",
	perfect_infiltration = "clean_infil",
	plate_anchor = "immovable_object",
	precision_exploit = "weakspot",
	puppet_frequency = "synthetic_symphony",
	rally_the_cadre = "stand_with_me",
	ration_efficiency = "meal_stretcher",
	red_eye_revelation = "baleful_glare",
	requisition_authority = "the_stamp",
	resonant_apotheosis = "resonant_ascension",
	resonant_bulwark = "mental_bulwark",
	second_shift_stamina = "students_constitution",
	sensor_blind = "spoof",
	shadow_cache = "ace_up_your_sleeve",
	shift_endurance = "double_shift",
	signal_scrub = "log_disruption",
	silent_entry = "quiet_hands",
	song_channel = "open_mind",
	strategic_override = "know_no_fear",
	suppression_lockdown = "overwhelming_fire",
	suppressive_discipline = "reactive_bursts",
	talk_down = "stand_down",
	terminal_stroke = "executioner",
	total_war_doctrine = "hegemon",
	unbinding_ward = "aegis_of_the_archon",
	unbroken_line = "blood_of_martyrs",
	unlogged_presence = "trickster",
	vanish_protocol = "into_nothing",
	voice_of_the_nation = "doctrine_speaks",
	workshop_focus = "benchmade",
	-- Operative touchup renames
	between_cones = "deft_dash",
	blackout_entry = "careful_entry",
	clean_logs = "log_disruption",
	close_the_file = "bullseye",
	closed_file = "executioner",
	cut_what_holds = "arterial_strike",
	no_such_person = "infamous_kommando",
	one_round_one_dossier = "death_knell",
	quiet_round = "opening_shot",
	slip_out = "slip_away",
	soft_spot = "weakspot",
	two_places_at_once = "false_visage",
	unlogged = "trickster",
	vent_runner = "spiderlike",
	vent_stash = "ace_up_your_sleeve",
	-- Resonant touchup renames
	behind_the_eyes = "overwhelm",
	empyrean_conductor = "synaptic_singularity",
	frame_listens = "synthetic_symphony",
	hardened_ward = "mental_bulwark",
	open_channel = "open_mind",
	overload_the_slot = "synaptic_overcharge",
	quiet_hour = "happy_hour",
	red_eye = "baleful_glare",
	red_sight = "extrasensory_sight",
	severance = "aegis_of_the_archon",
	shared_focus = "focus_bond",
	signal_ward = "mental_ward",
	soft_tissue = "flesh_whisperer",
	tell_it_to_heal = "flesh_weaver",
	the_song_answers = "cosmic_call",
	the_song_lives_here = "resonant_ascension",
	wrong_note = "discordant_pulse",
	-- Soldier touchup renames
	below_half = "recalcitrance",
	boots_planted = "immovable_object",
	cadre_holds = "blood_of_martyrs",
	close_the_gap = "rush",
	grinder = "hailstorm",
	hatch_breaker = "doorkicker",
	iron_cadre = "earned_fame",
	nation_steel = "walk_it_off",
	nothing_crosses = "interdictor",
	pattern_fire = "reactive_bursts",
	protektor_ascendant = "earned_infamy",
	sealed_lane = "overwhelming_fire",
	second_skin = "ironclad",
	shield_wall = "sentinel",
	the_wall_that_holds = "paragon_of_ataraxia",
	watching_your_six = "got_your_back",
	where_plates_flex = "stiletto_strike",
	-- Civilian touchup renames
	archive_memory = "great_memory",
	bench_hours = "benchmade",
	bunker_logistics = "expert_logistician",
	cleaning_solvent = "freedom_bomb",
	deep_archive = "erudite",
	load_bearing_habit = "blue_collar",
	own_your_lane = "my_thing",
	paperwork_trail = "paper_trail",
	past_spec = "extended_service_life",
	rebuild_from_scrap = "rebuild_from_scratch",
	second_shift = "students_constitution",
	stretch_the_pack = "meal_stretcher",
	the_line_never_stops = "true_survivor",
	triage_hands = "spare_the_dying",
	under_sirens = "under_pressure",
	-- Envoy touchup renames
	absolute_doctrine = "hegemon",
	casualty_figures = "baleful_presence",
	every_speaker = "phobia_lacrimosa",
	full_brief = "mission_planner",
	get_moving = "faster",
	hold_it_together = "know_no_fear",
	i_planned_for_that = "reassuring_leadership",
	move_as_one = "phalanx_commander",
	none_of_you_die_here = "ananke_kairos",
	on_my_count = "squad_leader",
	on_your_feet = "stand_with_me",
	put_them_there = "coordination",
	quick_brief = "advisor",
	rank_and_ribbon = "respect_of_office",
	read_the_room = "like_a_book",
	running_the_map = "frontline_leadership",
	say_it_back = "by_the_short_hairs",
	whats_in_the_file = "deepest_and_darkest"
}

rpg.ARCHETYPE_ID_ALIASES = {
	bioresonant_dedication = "resonant_dedication"
}

rpg.SKILL_ID_ALIASES = {
	arcana = "occultism",
	religion = "occultism"
}

function rpg.NormalizeClassId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.CLASS_ID_ALIASES[id] or id
end

function rpg.NormalizeSubclassId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.SUBCLASS_ID_ALIASES[id] or id
end

function rpg.NormalizeBackgroundId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.BACKGROUND_ID_ALIASES[id] or id
end

function rpg.NormalizeHeritageId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.HERITAGE_ID_ALIASES[id] or id
end

function rpg.NormalizeFeatId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.FEAT_ID_ALIASES[id] or id
end

function rpg.NormalizeSkillId(id)
	if (!isstring(id) or id == "") then
		return id
	end

	return rpg.SKILL_ID_ALIASES[id] or id
end

--- Merge legacy skill rank keys (e.g. arcana, religion) into their replacements.
function rpg.NormalizeSkillRankMap(ranks)
	local out = {}

	if (!istable(ranks)) then
		return out
	end

	for skillId, rank in pairs(ranks) do
		skillId = rpg.NormalizeSkillId(skillId)
		rank = math.Clamp(math.floor(tonumber(rank) or 0), 0, rpg.RANK_LEGENDARY or 4)

		if (isstring(skillId) and skillId != "" and rank > 0) then
			out[skillId] = math.max(out[skillId] or 0, rank)
		end
	end

	return out
end

--- After definition folders load, legacy IDs resolve through Normalize* helpers.
--- Do NOT inject alias keys into the definition lists: UI iteration would show
--- duplicates (e.g. Resonant twice via bioresonant + resonant).
function rpg.RegisterLegacySf2eAliases()
end

--- Resolve a class def by id, honoring rename aliases.
function rpg.ResolveClassDef(id)
	id = rpg.NormalizeClassId(id)

	return (isstring(id) and id != "") and rpg.classes.list[id] or nil
end

function rpg.SanitizeCustomBackground(raw)
	local out = {
		name = "",
		description = "",
		boosts = {},
		skills = {}
	}

	if (!istable(raw)) then
		return out
	end

	if (isstring(raw.name)) then
		out.name = string.sub(raw.name:Trim(), 1, 64)
	end

	if (isstring(raw.description)) then
		out.description = string.sub(raw.description:Trim(), 1, 512)
	end

	local boostSet = {}

	for _, key in ipairs(istable(raw.boosts) and raw.boosts or {}) do
		key = isstring(key) and string.lower(key:Trim()) or nil

		if (key and !boostSet[key]) then
			for _, attr in ipairs(rpg.ATTR_KEYS) do
				if (attr == key) then
					boostSet[key] = true
					out.boosts[#out.boosts + 1] = key
					break
				end
			end
		end

		if (#out.boosts >= 2) then
			break
		end
	end

	local skillSet = {}

	for _, skillId in ipairs(istable(raw.skills) and raw.skills or {}) do
		skillId = rpg.NormalizeSkillId(skillId)

		if (skillId and rpg.skills.list[skillId] and !skillSet[skillId]) then
			skillSet[skillId] = true
			out.skills[#out.skills + 1] = skillId
		end

		if (#out.skills >= 2) then
			break
		end
	end

	return out
end

function rpg.ResolveBackgroundDef(id, customData)
	id = rpg.NormalizeBackgroundId(id)

	local def = (isstring(id) and id != "") and rpg.backgrounds.list[id] or nil

	if (!def) then
		return nil
	end

	if (!def.isCustom) then
		return def
	end

	customData = rpg.SanitizeCustomBackground(customData)

	return {
		name = (customData.name != "" and customData.name) or def.name,
		description = (customData.description != "" and customData.description) or def.description,
		boosts = customData.boosts,
		skills = customData.skills,
		isCustom = true,
		uniqueID = id
	}
end

--- Category ids that appear on at least one non-admin lore definition.
function rpg.GetLoreCategoryIds()
	local seen = {}
	local out = {}

	for _, def in pairs(rpg.lores.list or {}) do
		if (istable(def) and !def.adminOnly and !def.isCustom) then
			local category = isstring(def.category) and def.category or "trade"

			if (!seen[category]) then
				seen[category] = true
				out[#out + 1] = category
			end
		end
	end

	table.sort(out)

	return out
end

function rpg.SanitizeCustomLore(raw)
	local out = {
		name = "",
		description = "",
		category = ""
	}

	if (!istable(raw)) then
		return out
	end

	if (isstring(raw.name)) then
		out.name = string.sub(raw.name:Trim(), 1, 64)
	end

	if (isstring(raw.description)) then
		out.description = string.sub(raw.description:Trim(), 1, 512)
	end

	local category = isstring(raw.category) and raw.category:Trim() or ""
	local allowed = {}

	for _, id in ipairs(rpg.GetLoreCategoryIds()) do
		allowed[id] = true
	end

	if (allowed[category]) then
		out.category = category
	end

	return out
end

function rpg.SanitizeAdminLoreMap(raw)
	local out = {}

	if (!istable(raw)) then
		return out
	end

	for loreId, rank in pairs(raw) do
		if (isstring(loreId) and loreId != "" and rpg.lores.list[loreId]) then
			rank = math.Clamp(math.floor(tonumber(rank) or 0), 0, rpg.RANK_LEGENDARY)

			if (rank > 0) then
				out[loreId] = rank
			end
		end
	end

	return out
end

function rpg.ResolveLoreDef(id, customData)
	local def = (isstring(id) and id != "") and rpg.lores.list[id] or nil

	if (!def) then
		return nil
	end

	if (!def.isCustom) then
		return def
	end

	customData = rpg.SanitizeCustomLore(customData)

	return {
		name = (customData.name != "" and customData.name) or def.name,
		description = (customData.description != "" and customData.description) or def.description,
		category = (customData.category != "" and customData.category) or (def.category or "trade"),
		isCustom = true,
		adminOnly = true,
		uniqueID = id
	}
end

function rpg.IsPlayerSelectableLore(loreId)
	local def = isstring(loreId) and rpg.lores.list[loreId] or nil

	if (!def) then
		return false
	end

	return !def.adminOnly and !def.isCustom
end

function rpg.ResolveFeatDef(id)
	id = rpg.NormalizeFeatId(id)

	return (isstring(id) and id != "") and rpg.feats.list[id] or nil
end

function rpg.ResolveArchetypeDef(id)
	id = (rpg.ARCHETYPE_ID_ALIASES and rpg.ARCHETYPE_ID_ALIASES[id]) or id

	return (isstring(id) and id != "") and rpg.archetypes.list[id] or nil
end

function rpg.CoerceTable(value, fallback)
	if (istable(value)) then return value end
	return istable(fallback) and fallback or {}
end

function rpg.CopyTable(value, fallback)
	return table.Copy(rpg.CoerceTable(value, fallback))
end

function rpg.ProficiencyBonus(level, rank)
	level = math.max(1, math.floor(tonumber(level) or 1))
	rank = math.floor(tonumber(rank) or 0)
	if (rank <= rpg.RANK_UNTRAINED) then return 0 end
	return level + (rpg.RANK_BONUS[rank] or 0)
end

function rpg.FeetToUnits(feet) return (tonumber(feet) or 0) * rpg.UNITS_PER_FOOT end
function rpg.UnitsToFeet(units) return (tonumber(units) or 0) / rpg.UNITS_PER_FOOT end

function rpg.DegreeOfSuccess(roll, total, dc)
	dc = tonumber(dc) or 10
	roll = tonumber(roll) or 1
	total = tonumber(total) or roll
	local success = total >= dc
	local degree
	if (total >= dc + 10) then degree = 3
	elseif (success) then degree = 2
	elseif (total <= dc - 10) then degree = 0
	else degree = 1 end
	if (roll == 20) then degree = math.min(3, degree + 1)
	elseif (roll == 1) then degree = math.max(0, degree - 1) end
	return degree, success
end

rpg.DEGREE_NAMES = {[0] = "Critical Failure", [1] = "Failure", [2] = "Success", [3] = "Critical Success"}

--- Aid check outcome -> bonus. Crit fail -1, fail 0, success +1, and crit
--- success scales +2..+4 with the margin over the crit threshold (dc + 10).
function rpg.AidDegreeBonus(degree, total, dc)
	degree = tonumber(degree) or 1
	total = tonumber(total) or 0
	dc = tonumber(dc) or 15

	if (degree <= 0) then return -1 end
	if (degree == 1) then return 0 end
	if (degree == 2) then return 1 end

	return math.min(4, 2 + math.floor(math.max(0, total - (dc + 10)) / 5))
end

function rpg.LoadFromDir(directory, listTable, globalName)
	_G[globalName] = nil
	for _, v in ipairs(file.Find(directory .. "/*.lua", "LUA")) do
		local niceName = v:sub(4, -5)
		_G[globalName] = listTable[niceName] or {}
		local T = _G[globalName]
		if (PLUGIN) then T.plugin = PLUGIN.uniqueID end
		ix.util.Include(directory .. "/" .. v)
		T.name = T.name or "Unknown"
		T.description = T.description or "No description available."
		T.uniqueID = niceName
		if (globalName == "TRAIT") then
			T.cost = tonumber(T.cost) or 0
			T.adminOnly = T.adminOnly and true or false
		end
		if (globalName == "ITEMTRAIT") then
			T.kind = T.kind or "any"
		end
		if (globalName == "FEAT") then
			T.level = math.max(1, math.floor(tonumber(T.level) or 1))
			T.kind = T.kind or "general"
		end
		if (globalName == "CLASSDEF") then
			T.hpPerLevel = math.max(1, math.floor(tonumber(T.hpPerLevel) or 8))
		end
		listTable[niceName] = T
		_G[globalName] = nil
	end
end

function rpg.LoadFeatsFromDir(directory)
	local files, dirs = file.Find(directory .. "/*", "LUA")
	for _, v in ipairs(files or {}) do
		if (string.EndsWith(v, ".lua") and string.StartWith(v, "sh_")) then
			local niceName = v:sub(4, -5)
			_G.FEAT = rpg.feats.list[niceName] or {}
			local T = _G.FEAT
			if (PLUGIN) then T.plugin = PLUGIN.uniqueID end
			ix.util.Include(directory .. "/" .. v)
			T.name = T.name or "Unknown"
			T.description = T.description or "No description available."
			T.uniqueID = niceName
			T.level = math.max(1, math.floor(tonumber(T.level) or 1))
			T.kind = T.kind or "general"
			rpg.feats.list[niceName] = T
			_G.FEAT = nil
		end
	end
	for _, d in ipairs(dirs or {}) do
		rpg.LoadFeatsFromDir(directory .. "/" .. d)
	end
end

function rpg.XpToNextLevel(level)
	level = math.max(1, math.floor(tonumber(level) or 1))
	if (level >= 20) then return 0 end
	return 1000 * level
end

function rpg.IsReplikaHelixClass(classId)
	return isstring(classId) and string.StartWith(classId, "replika_")
end

function rpg.IsGestaltHelixClass(classId)
	return isstring(classId) and (string.StartWith(classId, "gestalt") or classId == "unsortee")
end

--- Helix's character:GetClass() often fails when vars.class stores a uniqueID string
--- while ix.class.list is numeric-indexed. Prefer the stored uniqueID.
function rpg.GetHelixClassId(character)
	if (!character) then
		return nil
	end

	local stored = character.vars and character.vars.class

	if (isstring(stored) and stored != "" and stored != "Unknown") then
		return stored
	end

	if (isnumber(stored) and stored > 0 and ix.class.list[stored]) then
		return ix.class.list[stored].uniqueID
	end

	local got = character.GetClass and character:GetClass() or nil

	if (isstring(got) and got != "" and got != "Unknown" and got != "0") then
		return got
	end

	if (isnumber(got) and got > 0 and ix.class.list[got]) then
		return ix.class.list[got].uniqueID
	end
end

function rpg.HeritageIdForHelixClass(classId)
	local map = {
		replika_stcr = "stcr", replika_stcr_imperial = "stcr",
		replika_eulr = "eulr", replika_eulr_imperial = "eulr",
		replika_arar = "arar", replika_lstr = "lstr", replika_star = "star",
		replika_adlr = "adlr", replika_adlr_imperial = "adlr",
		replika_klbr = "klbr", replika_kncr = "kncr", replika_fklr = "fklr",
		replika_mnhr = "mnhr", replika_alkr = "alkr", replika_sglr = "sglr",
		replika_tubr = "tubr", replika_sptr = "sptr", replika_sapr = "sapr",
		replika_abtr = "abtr", replika_wrnr = "wrnr", replika_nsbr = "nsbr",
		gestalt = "national", gestalt_imperial = "imperial", gestalt_alina = "national", unsortee = "national"
	}
	return map[classId]
end

function rpg.AncestryIdForHelixClass(classId)
	if (rpg.IsReplikaHelixClass(classId)) then return "replika" end
	if (rpg.IsGestaltHelixClass(classId)) then return "gestalt" end
	-- Unknown / missing Helix class: do not default to Gestalt (that forced EULRs wrong).
	return nil
end

function rpg.StartingLevelForCharacter(character)
	-- Everyone builds at level 1. Replikas get post-gen pending level-ups instead.
	return 1
end

--- Extra Level Up clicks granted after a Replika finishes their first sheet build.
-- @realm shared
function rpg.PostGenBonusLevelsForCharacter(character)
	if (!character) then
		return 0
	end

	local classId = rpg.GetHelixClassId(character)

	if (rpg.IsReplikaHelixClass(classId)) then
		return 2
	end

	return 0
end

function rpg.PackChargenIntoData(payload, target)
	payload = istable(payload) and payload or {}
	target = istable(target) and target or payload
	target.data = rpg.CopyTable(target.data, rpg.CopyTable(payload.data, {}))
	return target.data
end

function rpg.OverlevelMaximum() return 1 end
function rpg.EffectiveMax(baseMax) return math.max(tonumber(baseMax) or 1, 1) end
function rpg.DisplayBarMaximums() return 7, 7 end
function rpg.ComputeDisplayStatTotal() return 0, 0 end
function rpg.ComputeDisplayStatTotalFromPayload() return 0, 0 end

function rpg.RefreshLanguageListFromHavensLanguages()
	if (!ix.plugin.Get("1havenslanguages") or !ix.languages or !ix.languages.GetAll) then
		return false
	end
	local all = ix.languages:GetAll()
	if (!istable(all) or next(all) == nil) then return false end
	for k in pairs(rpg.languages.list) do rpg.languages.list[k] = nil end
	for uid, lang in pairs(all) do
		if (isstring(uid) and uid != "" and istable(lang)) then
			local trueName = (isstring(lang.helpListName) and lang.helpListName:Trim() != "") and lang.helpListName:Trim()
				or ((isstring(lang.name) and lang.name:Trim() != "") and lang.name:Trim() or uid)
			local displayName = (isstring(lang.helpDisplayName) and lang.helpDisplayName:Trim() != "") and lang.helpDisplayName:Trim() or trueName
			local description = (isstring(lang.helpDescription) and lang.helpDescription:Trim() != "") and lang.helpDescription:Trim()
				or ((isstring(lang.description) and lang.description:Trim() != "") and lang.description:Trim() or "No description available.")
			rpg.languages.list[uid] = {
				name = displayName, trueName = trueName, description = description,
				category = isstring(lang.category) and lang.category or "",
				isHidden = lang.isHidden and true or false, plugin = "1havenslanguages"
			}
		end
	end
	return true
end

rpg.RESPEC_DATA_KEYS = {
	rpg.DATA_ATTRIBUTES, rpg.DATA_SKILLS, rpg.DATA_SUBSKILLS, rpg.DATA_LANGUAGES,
	rpg.DATA_TRAITS, rpg.DATA_PROFICIENCIES, rpg.DATA_POINTS_ATTRIBUTE,
	rpg.DATA_POINTS_SKILL, rpg.DATA_POINTS_SUBSKILL,
	rpg.DATA_LEVEL, rpg.DATA_XP, rpg.DATA_ANCESTRY, rpg.DATA_HERITAGE,
	rpg.DATA_BACKGROUND, rpg.DATA_CUSTOM_BACKGROUND, rpg.DATA_CUSTOM_LORE, rpg.DATA_ADMIN_LORES,
	rpg.DATA_CLASS, rpg.DATA_SUBCLASS, rpg.DATA_FEATS,
	rpg.DATA_SKILL_RANKS, rpg.DATA_LORE, rpg.DATA_PERCEPTION_RANK,
	rpg.DATA_SAVE_FORT, rpg.DATA_SAVE_REF, rpg.DATA_SAVE_WILL,
	rpg.DATA_WEAPON_PROF, rpg.DATA_ARMOR_PROF, rpg.DATA_SPELL_SLOTS,
	rpg.DATA_FOCUS_POINTS, rpg.DATA_FOCUS_MAX, rpg.DATA_HERO_POINTS,
	rpg.DATA_CONDITIONS, rpg.DATA_DYING, rpg.DATA_WOUNDED, rpg.DATA_DOOMED,
	rpg.DATA_SHEET_COMPLETE, rpg.DATA_ATTRIBUTE_BOOSTS, rpg.DATA_BUILD
}

function rpg.IsRespecDataKey(key)
	if (!isstring(key)) then return false end
	for _, allowed in ipairs(rpg.RESPEC_DATA_KEYS) do
		if (allowed == key) then return true end
	end
	return false
end

function rpg.SanitizeLanguageAllocMap(raw)
	local out = {}
	if (!istable(raw)) then return out end
	rpg.RefreshLanguageListFromHavensLanguages()
	local known = ix.languages and ix.languages.GetAll and ix.languages:GetAll() or {}
	for uid, val in pairs(raw) do
		if (isstring(uid) and uid != "" and known[uid]) then
			local pct = tonumber(val)
			if (pct != nil) then out[uid] = math.Clamp(math.floor(pct), 0, 100) end
		end
	end
	return out
end

function rpg.RollSides(def, tier) return 20 end
function rpg.TraitRollSides(def, tier) return 20 end
function rpg.BaselineForTier() return 0 end
function rpg.ModifierFromStat(value) return math.floor(tonumber(value) or 0) end

function rpg.RegisterTrait(id, def)
	if (!isstring(id) or id == "") then return end
	def = istable(def) and def or {}
	def.name = def.name or "Unknown"
	def.description = def.description or "No description available."
	def.cost = tonumber(def.cost) or 0
	def.adminOnly = def.adminOnly and true or false
	if (PLUGIN) then def.plugin = PLUGIN.uniqueID end
	rpg.traits.list[id] = def
end

--- Keys wiped on forced SF2e patch (languages + bioresonance tiers preserved).
rpg.WIPE_ON_FORCE_RESPEC = {
	rpg.DATA_ATTRIBUTES, rpg.DATA_SKILLS, rpg.DATA_SUBSKILLS,
	rpg.DATA_POINTS_ATTRIBUTE, rpg.DATA_POINTS_SKILL, rpg.DATA_POINTS_SUBSKILL,
	rpg.DATA_TRAITS,
	rpg.DATA_LEVEL, rpg.DATA_XP, rpg.DATA_PENDING_LEVELS, rpg.DATA_ANCESTRY, rpg.DATA_HERITAGE,
	rpg.DATA_BACKGROUND, rpg.DATA_CUSTOM_BACKGROUND, rpg.DATA_CUSTOM_LORE, rpg.DATA_ADMIN_LORES,
	rpg.DATA_CLASS, rpg.DATA_SUBCLASS, rpg.DATA_FEATS,
	rpg.DATA_SKILL_RANKS, rpg.DATA_LORE, rpg.DATA_PERCEPTION_RANK,
	rpg.DATA_SAVE_FORT, rpg.DATA_SAVE_REF, rpg.DATA_SAVE_WILL,
	rpg.DATA_WEAPON_PROF, rpg.DATA_ARMOR_PROF, rpg.DATA_SPELL_SLOTS,
	rpg.DATA_FOCUS_POINTS, rpg.DATA_FOCUS_MAX, rpg.DATA_HERO_POINTS,
	rpg.DATA_CONDITIONS, rpg.DATA_DYING, rpg.DATA_WOUNDED, rpg.DATA_DOOMED,
	rpg.DATA_SHEET_COMPLETE, rpg.DATA_ATTRIBUTE_BOOSTS, rpg.DATA_BUILD
}

function rpg.IsBioresonanceProficiency(id)
	if (!isstring(id)) then return false end
	for _, bioId in ipairs(rpg.BIO_TIER_IDS) do
		if (bioId == id) then return true end
	end
	return false
end

--- Wipe RPG sheet data but keep languages and bioresonance tier proficiencies.
function rpg.WipeRpgSheetKeepLangAndBio(character)
	if (!character) then return end
	for _, key in ipairs(rpg.WIPE_ON_FORCE_RESPEC) do
		character:SetData(key, nil)
	end
	-- Strip non-bio proficiencies from old weapon/armor/vehicle lists.
	-- Force Awards live in DATA_ADMIN_AWARDS and are intentionally preserved.
	local kept = {}
	local source = rpg.GetStoredProficiencyList and rpg.GetStoredProficiencyList(character) or {}

	for _, id in ipairs(source) do
		if (rpg.IsBioresonanceProficiency(id)) then
			kept[#kept + 1] = id
		end
	end

	character:SetData(rpg.DATA_PROFICIENCIES, kept)
	character:SetData(rpg.DATA_SHEET_COMPLETE, false)
	-- Zero Helix attributes
	if (character.SetAttrib) then
		for _, key in ipairs(rpg.ATTR_KEYS) do
			character:SetAttrib(key, 0)
		end
	end
end
