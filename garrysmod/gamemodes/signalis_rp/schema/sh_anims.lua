-- REPLIKA ANIMATIONS
ix.anim.replika = {
	normal = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_ANGRY},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
		
		[ACT_MP_WALK] = {"walkunarmed_all", "walkunarmed_all"},
		
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		--[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET}
	},
	pistol = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_PISTOL, ACT_IDLE_ANGRY_PISTOL},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_AIM_PISTOL},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_PISTOL},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_PISTOL,
		reload = ACT_RELOAD_PISTOL
	},
	smg = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_SMG1_RELAXED, ACT_IDLE_ANGRY_SMG1},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_SMG1,
		reload = ACT_GESTURE_RELOAD_SMG1
	},
	shotgun = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_SHOTGUN_RELAXED, ACT_IDLE_ANGRY_SMG1},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_SHOTGUN
	},
	grenade = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_MANNEDGUN},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		--[ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_AIM_PISTOL},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_PISTOL},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_RANGE_ATTACK_THROW
	},
	melee = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
		--[ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_MELEE_ATTACK_SWING
	},
	glide = ACT_GLIDE,
	vehicle = ix.anim.citizen_male.vehicle
}

ix.anim.adlr = ix.anim.replika
ix.anim.adlr.pistol = {
	[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_RANGE_ATTACK_PISTOL},
	[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
	--[ACT_MP_WALK] = {ACT_WALK_AIM_PISTOL, ACT_WALK_AIM_PISTOL},
	[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
	--[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_PISTOL},
	[ACT_LAND] = {ACT_RESET, ACT_RESET},
	attack = ACT_GESTURE_RANGE_ATTACK_PISTOL,
	reload = ACT_RELOAD_PISTOL
}
--ix.anim.adlr.pistol = nil

-- WRNR (Wren) — custom wren.mdl sequences; other holdtypes match replika.
ix.anim.wrnr = table.Copy(ix.anim.replika)
ix.anim.wrnr.normal = table.Copy(ix.anim.replika.normal)
ix.anim.wrnr.normal[ACT_MP_STAND_IDLE] = {"idle_all_01", ACT_IDLE_ANGRY}
ix.anim.wrnr.normal[ACT_MP_CROUCH_IDLE] = {"cidle_all", ACT_COVER_LOW}
ix.anim.wrnr.normal[ACT_MP_CROUCHWALK] = {"cwalk_all", ACT_WALK_CROUCH_AIM_RIFLE}
ix.anim.wrnr.normal[ACT_MP_JUMP] = {"jump_passive", "jump_passive"}
ix.anim.wrnr.normal[ACT_MP_SWIM] = {"swim_idle_all", "swim_idle_all"}
ix.anim.wrnr.glide = "swimming_passive"
ix.anim.wrnr.noclip = "swimming_passive"

ix.anim.gestalt = {
	normal = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_ANGRY},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
		
		[ACT_MP_WALK] = {"walkunarmed_all", "walkunarmed_all"},
		
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		--[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET}
	},
	pistol = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_PISTOL, ACT_IDLE_ANGRY_PISTOL},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_AIM_PISTOL},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_PISTOL},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_PISTOL,
		reload = ACT_RELOAD_PISTOL
	},
	smg = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_SMG1_RELAXED, ACT_IDLE_ANGRY_SMG1},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_SMG1,
		reload = ACT_GESTURE_RELOAD_SMG1
	},
	shotgun = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE_SHOTGUN_RELAXED, ACT_IDLE_ANGRY_SMG1},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_GESTURE_RANGE_ATTACK_SHOTGUN
	},
	grenade = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_MANNEDGUN},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
		[ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_AIM_PISTOL},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_PISTOL},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_RANGE_ATTACK_THROW
	},
	melee = {
		[ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_MANNEDGUN},
		[ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
		--[ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE},
		[ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH},
		[ACT_MP_RUN] = {ACT_RUN, ACT_RUN},
		[ACT_LAND] = {ACT_RESET, ACT_RESET},
		attack = ACT_MELEE_ATTACK_SWING
	},
	glide = ACT_GLIDE,
	vehicle = ix.anim.citizen_male.vehicle
}
ix.anim.player = {
    normal = {
        [ACT_MP_STAND_IDLE] = ACT_HL2MP_IDLE,
        [ACT_MP_CROUCH_IDLE] = ACT_HL2MP_IDLE_CROUCH,
        [ACT_MP_WALK] = ACT_HL2MP_WALK,
        [ACT_MP_RUN] = ACT_HL2MP_RUN,
        [ACT_LAND] = {ACT_RESET, ACT_RESET}
    }
}

-- Pacagma *_player.mdl meshes use HL2MP playermodel activities (ACT_HL2MP_*), NOT citizen ACT_IDLE / ACT_WALK.
-- citizen_male-style tables T-pose on these models; HL2MP tables work for idle / move (see arar_player).
local function havenRpgHl2mpHoldtypes()
	local land = {ACT_RESET, ACT_RESET}
	local jump = {ACT_HL2MP_JUMP_SLAM, ACT_HL2MP_JUMP_SLAM}
	local swim = {ACT_HL2MP_SWIM, ACT_HL2MP_SWIM}

	local function withAir(holdtype)
		holdtype[ACT_LAND] = land
		holdtype[ACT_MP_JUMP] = jump
		holdtype[ACT_MP_SWIM] = swim

		return holdtype
	end

	return {
		normal = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN},
		}),
		pistol = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE_PISTOL},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK_PISTOL},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN_PISTOL},
			attack = ACT_GESTURE_RANGE_ATTACK_PISTOL,
			reload = ACT_RELOAD_PISTOL,
		}),
		smg = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE_SMG1},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK_RIFLE},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH_RIFLE},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN_RIFLE},
			attack = ACT_GESTURE_RANGE_ATTACK_SMG1,
			reload = ACT_GESTURE_RELOAD_SMG1,
		}),
		shotgun = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE_SHOTGUN},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK_RIFLE},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH_RIFLE},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN_RIFLE},
			attack = ACT_GESTURE_RANGE_ATTACK_SHOTGUN,
		}),
		grenade = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN},
			attack = ACT_RANGE_ATTACK_THROW,
		}),
		melee = withAir({
			[ACT_MP_STAND_IDLE] = {ACT_HL2MP_IDLE, ACT_HL2MP_IDLE},
			[ACT_MP_CROUCH_IDLE] = {ACT_HL2MP_IDLE_CROUCH, ACT_HL2MP_IDLE_CROUCH},
			[ACT_MP_WALK] = {ACT_HL2MP_WALK, ACT_HL2MP_WALK},
			[ACT_MP_CROUCHWALK] = {ACT_HL2MP_WALK_CROUCH, ACT_HL2MP_WALK_CROUCH},
			[ACT_MP_RUN] = {ACT_HL2MP_RUN, ACT_HL2MP_RUN},
			attack = ACT_MELEE_ATTACK_SWING,
		}),
		-- In-air movement (incl. jump-while-moving) uses glide, not walk/run rows.
		glide = ACT_HL2MP_JUMP_SLAM,
		vehicle = ix.anim.citizen_male.vehicle,
	}
end

ix.anim.replika_pm = havenRpgHl2mpHoldtypes()
ix.anim.gestalt_pm = ix.anim.replika_pm
-- signalis_fg2 geshtalt ports use HL2MP female-player activities, not walkunarmed_all replika rig.
ix.anim.gestalt_fg2 = ix.anim.replika_pm

-- ix_keys must use the same *engine* holdtype as ix_hands ("normal").
-- HOLDTYPE_TRANSLATOR only selects Helix anim tables; when a locomotion row is missing (or the
-- model has no matching activity), the engine falls back to the SWEP's SetHoldType value.
-- "passive" walk/run is a weapon-hold set (pistol arm across the body on citizen/replika rigs).
HOLDTYPE_TRANSLATOR["passive"] = "normal"

local function havenForceKeysNormalHoldType(weapon)
	if (!IsValid(weapon) or weapon:GetClass() != "ix_keys") then
		return
	end

	weapon.HoldType = "normal"

	if (weapon:GetHoldType() != "normal") then
		weapon:SetHoldType("normal")
	end
end

local function havenPatchKeysHoldType()
	local keys = weapons.GetStored("ix_keys")

	if (!keys) then
		return
	end

	keys.HoldType = "normal"

	if (keys._havenNormalHoldTypePatched) then
		return
	end

	keys._havenNormalHoldTypePatched = true

	local initialize = keys.Initialize

	keys.Initialize = function(self, ...)
		self.HoldType = "normal"

		if (initialize) then
			return initialize(self, ...)
		end

		self:SetHoldType("normal")
	end
end

havenPatchKeysHoldType()
hook.Add("InitializedPlugins", "haven.KeysNormalHoldType", havenPatchKeysHoldType)

function Schema:PlayerWeaponChanged(client, weapon)
	havenForceKeysNormalHoldType(weapon)
end

-- Player model animation classes (see schema/classes and schema/factions).
-- Unregistered playermodels fall back to citizen_male and often T-pose on walk/run.
-- Last SetModelClass call for a given path wins; do not register the same path twice.

-- ADLR (Administrator) — custom pistol stance; Nation + Imperial ADLR classes
local adlrModels = {
	"models/bbls_adlr/adler_pm.mdl", -- replika_adlr (Nation)
	"models/citric/signalis_adlr/adler_pm.mdl", -- replika_adlr_imperial (Empire)
	"models/kohk_adlr/adler_pm.mdl", -- legacy / charset alternate
}

for _, mdl in ipairs(adlrModels) do
	ix.anim.SetModelClass(mdl, "adlr")
end

-- Replika faction (FACTION_REPLIKA) + Imperial replika classes (FACTION_EMPIRE)
local replikaModels = {
	-- Nation replika classes (schema/classes/sh_replika_*.lua)
	"models/bbls_star/star_pm.mdl", -- STAR
	"models/bbls_stcr/stcr_pm.mdl", -- STCR
	"models/bbls_flkr/falke_pm.mdl", -- FKLR
	"models/bbls_tblr/taube_pm.mdl", -- TUBR
	"models/bbls_eulr/eule_pm.mdl", -- EULR
	"models/bbls_arar/arar_pm.mdl", -- ARAR
	"models/bbls_klbr/kolibri_pm.mdl", -- KLBR
	"models/bbls_mnhr/mynah_pm.mdl", -- SAPR (+ mnhrsuitrack plugin)
	"models/bbls_kncr/kncr2.mdl", -- KNCR
	"models/replika/bbls_alkr/alkr_pm.mdl", -- ALKR
	"models/voxaid/signalis_mynah/mynah_no_armor.mdl", -- MNHR
	"models/psou_lstr/elster_pm.mdl", -- LSTR
	"models/babylon/habs/abtr/abtr.mdl", -- ABTR
	"models/atukanuva/sptr/sptr_pm.mdl", -- SPTR
	"models/babylon/habs/sglr/sglr.mdl", -- SGLR
	"models/babylon/habs/tubr/tubr.mdl", -- New TUBR
	"models/bbls_phbs/phobos_pm.mdl", -- PHBS (no default class; charset / events)
	-- LSTR legacy paths
	"models/citric/signalis_lstr/elster_pm.mdl",
	"models/replika/signalis_lstr/elster_pm.mdl",
	"models/player/elster_port.mdl",
	-- Imperial replika classes
	"models/kohk_stcr/stcr_pm.mdl", -- replika_stcr_imperial
	"models/voxaid/signalis_eule/eule_pm.mdl", -- replika_eulr_imperial
	-- Legacy / charset alternates (sh_configs height fixes, old saves)
	"models/citric/signalis_stcr/stcr_pm.mdl",
	"models/voxaid/signalis_mynah/mynah_pm.mdl",
	"models/voxaid/signalis_star/star_pm.mdl",
	"models/citric/signalis_fklr/falke_pm.mdl",
	"models/voxaid/arav2/arav2_pm.mdl", -- ARAR armor outfit check
}

for _, mdl in ipairs(replikaModels) do
	ix.anim.SetModelClass(mdl, "replika")
end

ix.anim.SetModelClass("models/babylon/habs/wren/wren.mdl", "wrnr")
ix.anim.SetModelClass("models/bbls_wrnr/wrnr_pm.mdl", "wrnr")

-- Workshop pacagma playermodels (HL2MP activity bindings — replika_pm, not citizen / replika rig)
local pacagmaWorkshopModels = {
	"models/pacagma/signalis/adler/adler_player.mdl",
	"models/pacagma/signalis/arar/arar_player.mdl",
	"models/pacagma/signalis/arar/arar_npc.mdl",
	"models/pacagma/signalis/eulr/eulr_player.mdl",
	"models/pacagma/signalis/fklr/fklr_player.mdl",
	"models/pacagma/signalis/klbr/klbr_player.mdl",
	"models/pacagma/signalis/kncr/kncr_player.mdl",
	"models/pacagma/signalis/lstr/lstr_player.mdl",
	"models/pacagma/signalis/mynah/mynah_player.mdl",
	"models/pacagma/signalis/star/star_player.mdl",
	"models/pacagma/signalis/stcr/stcr_player.mdl",
	"models/atukanuva/kncr/kncr_pm.mdl",
	"models/atukanuva/shortwave/shortwave_pm.mdl",
	"models/atukanuva/941/941_pm.mdl",
}

for _, mdl in ipairs(pacagmaWorkshopModels) do
	ix.anim.SetModelClass(mdl, "replika_pm")
end

-- Gestalt + Unsorted factions (FACTION_GESTALT, FACTION_UNSORTED) + Imperial gestalt
local gestaltModels = {
	"models/voxaid/isa/isa_pm.mdl", -- gestalt, unsortee, gestalt_imperial
	"models/voxaid/alina/alina_pm.mdl", -- gestalt_alina
	"models/citric/signalis_ariane/ariane_pm.mdl", -- gestalt, unsortee (Penrose skins)
	"models/fgestalt/fgestalt1_pm.mdl",
	"models/fgestalt/fgestalt2_pm.mdl",
	"models/citric/signalis_male/male_pm.mdl",
	"models/citric/signalis_male/trade_male_pm.mdl",
	"models/male/m_geshtalt.mdl",
	"models/female/f_geshtalt.mdl",
	"models/citric/signalis_male/trade_male_pm_fix.mdl",
}

for _, mdl in ipairs(gestaltModels) do
	ix.anim.SetModelClass(mdl, "gestalt")
end

-- signalis_fg2 geshtalt (f_anm / HL2MP-style ports — not gestalt walkunarmed_all rig)
local gestaltFg2Models = {
	"models/replika/signalis_fg2/f_geshtalt.mdl",
}

for _, mdl in ipairs(gestaltFg2Models) do
	ix.anim.SetModelClass(mdl, "gestalt_fg2")
end

-- Workshop gestalt playermodels (same HL2MP table as replika_pm)
local gestaltPmModels = {
	"models/pacagma/signalis/alina/alina_player.mdl",
	"models/pacagma/signalis/ariane/ariane_player.mdl",
	"models/pacagma/signalis/isa/isa_player.mdl",
}

for _, mdl in ipairs(gestaltPmModels) do
	ix.anim.SetModelClass(mdl, "replika_pm")
end

-- bbls_/voxaid *_pm.mdl → replika / gestalt / adlr (custom rig sequences).
-- pacagma *_player.mdl / *_npc.mdl → replika_pm (HL2MP ACT_HL2MP_* + jump glide).
-- signalis_fg2 *_geshtalt.mdl → gestalt_fg2 (HL2MP female-player rig, not walkunarmed_all).
-- Do not use ix.anim.player for Signalis models (broken weapon holdtypes in Helix).

--[[
	Idle remapping for model panels / char UI / spawn icons.
	Helix asks for "idle_unarmed" or ACT_IDLE; models like Wren only have idle_all_01
	(from wrnr ACT_MP_STAND_IDLE). Without this they T-pose.

	Uses raw meta fns + a re-entrancy guard so aliasing idle_unarmed cannot call back
	into GetIdleSequence (that overflowed when fallbacks re-queried idle_unarmed).
]]

-- Names we may alias — never look these up again inside GetIdleSequence.
local IDLE_ALIAS_NAMES = {
	idle_unarmed = true,
	idle = true
}

local IDLE_NAME_FALLBACKS = {
	"idle_all_01",
	"idle_all_02",
	"idle_all"
}

local entityMeta = FindMetaTable("Entity")
local rawLookupSequence = entityMeta.LookupSequence
local rawSelectWeightedSequence = entityMeta.SelectWeightedSequence
local resolvingIdle = false

local function RawLookup(entity, name)
	if (entity == nil or entity == NULL or !isstring(name) or name == "") then
		return -1
	end

	local sequence = rawLookupSequence(entity, name)

	if (sequence and sequence >= 0) then
		return sequence
	end

	return -1
end

local function GetAnimClassStandIdle(entity)
	if (entity == nil or entity == NULL) then
		return nil
	end

	local model = entity:GetModel()

	if (!isstring(model)) then
		return nil
	end

	local class = ix.anim.GetModelClass(model)
	local hold = class and ix.anim[class] and ix.anim[class].normal

	return hold and hold[ACT_MP_STAND_IDLE]
end

--- Standing idle for UI / clientside models (honors anim-class string names).
function ix.anim.GetIdleSequence(entity)
	if (entity == nil or entity == NULL) then
		return -1
	end

	local sequence = -1
	local stand = GetAnimClassStandIdle(entity)

	if (istable(stand) and isstring(stand[1])) then
		sequence = RawLookup(entity, stand[1])
	elseif (isstring(stand)) then
		sequence = RawLookup(entity, stand)
	elseif (istable(stand) and isnumber(stand[1])) then
		local actSeq = rawSelectWeightedSequence(entity, stand[1])

		if (actSeq and actSeq >= 0) then
			sequence = actSeq
		end
	elseif (isnumber(stand)) then
		local actSeq = rawSelectWeightedSequence(entity, stand)

		if (actSeq and actSeq >= 0) then
			sequence = actSeq
		end
	end

	if (sequence < 0) then
		for i = 1, #IDLE_NAME_FALLBACKS do
			sequence = RawLookup(entity, IDLE_NAME_FALLBACKS[i])

			if (sequence >= 0) then
				break
			end
		end
	end

	-- Only hit engine ACT_IDLE when we are not already resolving an idle alias.
	if (sequence < 0 and !resolvingIdle) then
		local actSeq = rawSelectWeightedSequence(entity, ACT_IDLE)

		if (actSeq and actSeq >= 0) then
			sequence = actSeq
		end
	end

	if (sequence < 0) then
		local list = entity.GetSequenceList and entity:GetSequenceList()

		if (istable(list)) then
			for _, name in ipairs(list) do
				local lower = string.lower(name)

				if (name != "idlenoise"
					and !IDLE_ALIAS_NAMES[lower]
					and (string.find(lower, "idle", 1, true) or string.find(lower, "fly", 1, true))) then
					sequence = RawLookup(entity, name)

					if (sequence >= 0) then
						break
					end
				end
			end
		end
	end

	return sequence
end

function ix.anim.ResetIdleSequence(entity, lastEntity)
	if (entity == nil or entity == NULL) then
		return -1
	end

	local sequence = ix.anim.GetIdleSequence(entity)

	if (sequence >= 0) then
		entity:ResetSequence(sequence)
	else
		entity:ResetSequence(4)
		sequence = 4
	end

	if (entity.SetIK) then
		entity:SetIK(false)
	end

	if (lastEntity != nil and lastEntity != NULL and lastEntity.GetCycle and entity.SetCycle) then
		entity:SetCycle(lastEntity:GetCycle())
	end

	return sequence
end

-- Transparent aliases so stock Helix UI (idle_unarmed / ACT_IDLE) picks the anim-class idle.
function entityMeta:LookupSequence(name)
	local sequence = rawLookupSequence(self, name)

	if (sequence and sequence >= 0) then
		return sequence
	end

	if (resolvingIdle) then
		return sequence or -1
	end

	if (isstring(name) and IDLE_ALIAS_NAMES[name]) then
		resolvingIdle = true
		local idle = ix.anim.GetIdleSequence(self)
		resolvingIdle = false

		if (idle >= 0) then
			return idle
		end
	end

	return sequence or -1
end

function entityMeta:SelectWeightedSequence(act)
	if (resolvingIdle) then
		return rawSelectWeightedSequence(self, act)
	end

	if (act == ACT_IDLE or act == ACT_MP_STAND_IDLE) then
		local stand = GetAnimClassStandIdle(self)

		if (istable(stand) and isstring(stand[1])) then
			local sequence = RawLookup(self, stand[1])

			if (sequence >= 0) then
				return sequence
			end
		elseif (isstring(stand)) then
			local sequence = RawLookup(self, stand)

			if (sequence >= 0) then
				return sequence
			end
		end
	end

	return rawSelectWeightedSequence(self, act)
end