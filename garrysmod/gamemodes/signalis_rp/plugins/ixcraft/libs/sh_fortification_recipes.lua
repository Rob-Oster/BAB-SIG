local PLUGIN = PLUGIN

ix.buildable = ix.buildable or {}

-- Build / deconstruct tool sets for fortification kinds
local TOOLS_NONE = {}
local TOOLS_GABION = {"shovel"}
local TOOLS_WIRE = {"multi_purpose_toolkit"}
local TOOLS_CONCRETE = {"masonry_toolkit"}
local TOOLS_METAL = {"multi_purpose_toolkit"}

local DECON_NONE = false
local DECON_GABION = "shovel"
local DECON_WIRE = "multi_purpose_toolkit"
local DECON_CONCRETE = "sledgehammer"
local DECON_METAL = "multi_purpose_toolkit"

-- Explicit empty table: return nothing on deconstruct (nil = return all requirements).
local DECON_RETURNS_NONE = {}

local FORTIFICATIONS = {
	-- Bollards (concrete)
	{
		id = "recipe_build_bollard_light",
		name = "Bollard: Light",
		description = "Cast a light concrete bollard for light vehicle and crowd control.",
		model = "models/crysis/barriers/bollard/bollard.mdl",
		requirements = {["bag_of_concrete"] = 1},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_bollard_heavy",
		name = "Bollard: Heavy",
		description = "Pour and set a heavy concrete pillar bollard.",
		model = "models/crysis/barriers/pillar/pillar.mdl",
		requirements = {["bag_of_concrete"] = 2, ["concrete_block"] = 2},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 10,
	},
	{
		id = "recipe_build_bollard_dragons_tooth",
		name = "Bollard: Dragon's Tooth",
		description = "Erect a dragon's tooth anti-armor obstacle.",
		model = "models/crysis/barriers/pillar/pillar_b.mdl",
		requirements = {["bag_of_concrete"] = 2, ["concrete_block"] = 4},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 12,
	},

	-- Gabions (shovel)
	{
		id = "recipe_build_gabion_single",
		name = "Gabion: Single",
		description = "Stack a single gabion basket of sandbags.",
		model = "models/crysis/barriers/sandbags/sandbag_big.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 8,
	},
	{
		id = "recipe_build_gabion_long",
		name = "Gabion: Long",
		description = "Raise a long gabion sandbag structure.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_a.mdl",
		requirements = {["sandbag"] = 6},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 12,
	},
	{
		id = "recipe_build_gabion_small_tall",
		name = "Gabion: Small Tall",
		description = "Build a compact tall gabion fortification.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_b.mdl",
		requirements = {["sandbag"] = 4},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 10,
	},
	{
		id = "recipe_build_gabion_low_corner",
		name = "Gabion: Low Corner",
		description = "Place a low gabion corner section.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_c.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 8,
	},
	{
		id = "recipe_build_gabion_short",
		name = "Gabion: Short",
		description = "Set a short gabion sandbag wall.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_d.mdl",
		requirements = {["sandbag"] = 2},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 6,
	},
	{
		id = "recipe_build_gabion_high_wall",
		name = "Gabion: High Wall",
		description = "Construct a high gabion wall for cover.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_e.mdl",
		requirements = {["sandbag"] = 8},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 14,
	},
	{
		id = "recipe_build_gabion_corner_fortification",
		name = "Gabion: Corner Fortification",
		description = "Fortify a corner with a gabion emplacement.",
		model = "models/crysis/barriers/sandbags/sandbag_big_structure_f.mdl",
		requirements = {["sandbag"] = 6},
		tools = TOOLS_GABION,
		deconstructTool = DECON_GABION,
		craftingTime = 12,
	},

	-- Tank trap (metal kit)
	{
		id = "recipe_build_hedgehog_small",
		name = "Hedgehog: Small",
		description = "Assemble a small steel tank trap from a prepared kit.",
		model = "models/crysis/barriers/tank_trap/tank_trap.mdl",
		requirements = {["tank_trap_kit_small"] = 1},
		tools = TOOLS_METAL,
		deconstructTool = DECON_METAL,
		craftingTime = 8,
	},

	-- Sandbags (no tools)
	{
		id = "recipe_build_sandbag_big",
		name = "Sandbag: Big",
		description = "Lay a long run of large sandbags.",
		model = "models/crysis/barriers/sandbags/long_big.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_sandbag_big_end",
		name = "Sandbag: Big End",
		description = "Cap a large sandbag line with an end section.",
		model = "models/crysis/barriers/sandbags/end1_big.mdl",
		requirements = {["sandbag"] = 2},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 5,
	},
	{
		id = "recipe_build_sandbag_big_curve_to_small_1",
		name = "Sandbag: Big Curve to Small 1",
		description = "Transition large sandbags into a smaller run.",
		model = "models/crysis/barriers/sandbags/curve_big_to_small.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_sandbag_big_curve_to_small_2",
		name = "Sandbag: Big Curve to Small 2",
		description = "Alternate transition from large to small sandbags.",
		model = "models/crysis/barriers/sandbags/curve_big_to_small2.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_sandbag_big_curve",
		name = "Sandbag: Big Curve",
		description = "Curve a large sandbag wall.",
		model = "models/crysis/barriers/sandbags/curve_big.mdl",
		requirements = {["sandbag"] = 3},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_sandbag_big_support",
		name = "Sandbag: Big Support",
		description = "Brace a large sandbag wall with a support stack.",
		model = "models/crysis/barriers/sandbags/support_big.mdl",
		requirements = {["sandbag"] = 2},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 5,
	},
	{
		id = "recipe_build_sandbag_small",
		name = "Sandbag: Small",
		description = "Lay a short run of small sandbags.",
		model = "models/crysis/barriers/sandbags/long_small.mdl",
		requirements = {["sandbag"] = 2},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 4,
	},
	{
		id = "recipe_build_sandbag_small_end",
		name = "Sandbag: Small End",
		description = "Cap a small sandbag line.",
		model = "models/crysis/barriers/sandbags/end1_small.mdl",
		requirements = {["sandbag"] = 1},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 3,
	},
	{
		id = "recipe_build_sandbag_small_curve",
		name = "Sandbag: Small Curve",
		description = "Curve a small sandbag wall.",
		model = "models/crysis/barriers/sandbags/curve_small.mdl",
		requirements = {["sandbag"] = 2},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 4,
	},
	{
		id = "recipe_build_sandbag_small_support",
		name = "Sandbag: Small Support",
		description = "Brace a small sandbag wall.",
		model = "models/crysis/barriers/sandbags/support_small.mdl",
		requirements = {["sandbag"] = 1},
		tools = TOOLS_NONE,
		deconstructTool = DECON_NONE,
		craftingTime = 3,
	},

	-- Razorwire
	{
		id = "recipe_build_wire_tall_razor",
		name = "Wire: Tall Razor",
		description = "String a tall dual razorwire obstacle.",
		model = "models/crysis/barriers/razorwire/razorwire1_asian_dual_4x.mdl",
		requirements = {["reel_of_razorwire"] = 2},
		tools = TOOLS_WIRE,
		deconstructTool = DECON_WIRE,
		craftingTime = 10,
	},
	{
		id = "recipe_build_wire_short_razor",
		name = "Wire: Short Razor",
		description = "String a short razorwire obstacle.",
		model = "models/crysis/barriers/razorwire/razorwire1_asian_4x.mdl",
		requirements = {["reel_of_razorwire"] = 1},
		tools = TOOLS_WIRE,
		deconstructTool = DECON_WIRE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_wire_short_razor_corner",
		name = "Wire: Short Razor Corner",
		description = "Corner a short razorwire run.",
		model = "models/crysis/barriers/razorwire/razorwire1_asian_corner.mdl",
		requirements = {["reel_of_razorwire"] = 1},
		tools = TOOLS_WIRE,
		deconstructTool = DECON_WIRE,
		craftingTime = 6,
	},
	{
		id = "recipe_build_wire_tall_razor_corner",
		name = "Wire: Tall Razor Corner",
		description = "Corner a tall dual razorwire run.",
		model = "models/crysis/barriers/razorwire/razorwire1_asian_dual_corner.mdl",
		requirements = {["reel_of_razorwire"] = 2},
		tools = TOOLS_WIRE,
		deconstructTool = DECON_WIRE,
		craftingTime = 10,
	},

	-- Blastwalls (concrete)
	{
		id = "recipe_build_blastwall_emplacement_curved_firing_holes",
		name = "Blastwall: Emplacement Curved with Firing Holes",
		description = "Erect a curved blastwall emplacement with firing ports.",
		model = "models/barricades/barricade 1(1)/barricade 1 a.mdl",
		requirements = {["bag_of_concrete"] = 2, ["concrete_block"] = 4},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 14,
	},
	{
		id = "recipe_build_blastwall_emplacement_curved_hardened",
		name = "Blastwall: Emplacement Curved, Hardened",
		description = "Pour a hardened curved blastwall emplacement.",
		model = "models/barricades/barricade 1(2)/barricade 1 b.mdl",
		requirements = {["bag_of_concrete"] = 3, ["concrete_block"] = 6},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 16,
	},
	{
		id = "recipe_build_blastwall_low_curved",
		name = "Blastwall: Low Curved",
		description = "Set a low curved blastwall section.",
		model = "models/barricades/barricade 1(3)/barricade 1 c.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 2},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 8,
	},
	{
		id = "recipe_build_blastwall_single_high_firing_hole",
		name = "Blastwall: Single High with Firing Hole",
		description = "Raise a single high blastwall panel with a firing hole.",
		model = "models/barricades/barricade 2(1)/barricade 2 a.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 3},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 10,
	},
	{
		id = "recipe_build_blastwall_single_high",
		name = "Blastwall: Single High",
		description = "Raise a solid single high blastwall panel.",
		model = "models/barricades/barricade 2(2)/barricade 2 b.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 3},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 10,
	},
	{
		id = "recipe_build_blastwall_emplacement_firing_holes",
		name = "Blastwall: Emplacement with Firing Holes",
		description = "Build a blastwall emplacement with firing ports.",
		model = "models/barricades/barricade 3(1)/barricade 3 a.mdl",
		requirements = {["bag_of_concrete"] = 2, ["concrete_block"] = 4},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 14,
	},
	{
		id = "recipe_build_blastwall_low_center_blocking",
		name = "Blastwall: Low with Center Blocking",
		description = "Place a low blastwall with a center blocking section.",
		model = "models/barricades/barricade 3(2)/barricade 3 b.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 3},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 9,
	},
	{
		id = "recipe_build_blastwall_emplacement_hardened",
		name = "Blastwall: Emplacement, Hardened",
		description = "Pour a hardened blastwall emplacement.",
		model = "models/barricades/barricade 3(3)/barricade 3 c.mdl",
		requirements = {["bag_of_concrete"] = 3, ["concrete_block"] = 6},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 16,
	},
	{
		id = "recipe_build_blastwall_low",
		name = "Blastwall: Low",
		description = "Set a low blastwall run.",
		model = "models/barricades/barricade 3(4)/barricade 3 d.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 2},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 8,
	},
	{
		id = "recipe_build_blastwall_low_single",
		name = "Blastwall: Low Single",
		description = "Place a single low blastwall segment.",
		model = "models/barricades/barricade 3(5)/barricade 3 e.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 1},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 6,
	},

	-- Walls / bridge / platforms
	{
		id = "recipe_build_wall_concrete_step_barrier",
		name = "Wall: Concrete Step Barrier",
		description = "Place a concrete jersey-style step barrier.",
		model = "models/props_c17/concrete_barrier001a.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 2},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 8,
	},
	{
		id = "recipe_build_bridge_concrete_steel_wide",
		name = "Bridge: Concrete and Steel Wide",
		description = "Span a gap with a wide concrete and steel canal bridge.",
		model = "models/props_d47_canals/canal_bridge.mdl",
		requirements = {["bag_of_concrete"] = 8, ["concrete_block"] = 25, ["metal_beam"] = 8},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		-- Concrete is spent; only reclaim the structural steel.
		deconstructReturns = {["metal_beam"] = 8},
		craftingTime = 40,
	},
	{
		id = "recipe_build_platform_concrete_4x4",
		name = "Platform: Concrete 4x4",
		description = "Lay a 4x4 concrete floor platform.",
		model = "models/props_d47_canals/floor_concrete_128x128.mdl",
		requirements = {["bag_of_concrete"] = 1, ["concrete_block"] = 1},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 8,
	},
	{
		id = "recipe_build_platform_concrete_8x4",
		name = "Platform: Concrete 8x4",
		description = "Lay an 8x4 concrete floor platform.",
		model = "models/props_d47_canals/floor_concrete_256x128.mdl",
		requirements = {["bag_of_concrete"] = 2, ["concrete_block"] = 2},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 12,
	},
	{
		id = "recipe_build_platform_concrete_8x8",
		name = "Platform: Concrete 8x8",
		description = "Lay an 8x8 concrete floor platform.",
		model = "models/props_d47_canals/floor_concrete_256x256.mdl",
		requirements = {["bag_of_concrete"] = 3, ["concrete_block"] = 3},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 16,
	},
	{
		id = "recipe_build_platform_concrete_4x16",
		name = "Platform: Concrete 4x16",
		description = "Lay a long 4x16 concrete floor platform.",
		model = "models/props_d47_canals/floor_concrete_512x128.mdl",
		requirements = {["bag_of_concrete"] = 8, ["concrete_block"] = 25},
		tools = TOOLS_CONCRETE,
		deconstructTool = DECON_CONCRETE,
		deconstructReturns = DECON_RETURNS_NONE,
		craftingTime = 14,
	},
}

function ix.buildable.RegisterFortificationRecipes()
	if (!PLUGIN.craft or !PLUGIN.meta or !PLUGIN.meta.recipe) then
		return
	end

	for _, def in ipairs(FORTIFICATIONS) do
		local recipe = setmetatable({
			uniqueID = def.id
		}, PLUGIN.meta.recipe)

		recipe.name = def.name
		recipe.description = def.description
		recipe.model = def.model
		recipe.category = "Fortification"
		recipe.isBuild = true
		recipe.requirements = def.requirements or {}
		recipe.results = {}
		recipe.tools = istable(def.tools) and def.tools or {}
		recipe.craftingTime = def.craftingTime or 6
		recipe.craftingActionText = "Constructing " .. def.name .. "..."
		recipe.build = {
			model = def.model,
			class = "ix_buildable",
		}

		if (istable(def.deconstructTools)) then
			recipe.build.deconstructTools = def.deconstructTools
		elseif (def.deconstructTool != nil) then
			recipe.build.deconstructTool = def.deconstructTool
		elseif (#recipe.tools == 0) then
			recipe.build.deconstructTool = false
		else
			recipe.build.deconstructTool = recipe.tools[1]
		end

		-- nil = return all requirements; {} = return nothing; table = explicit salvage list
		if (def.deconstructReturns != nil) then
			recipe.build.deconstructReturns = istable(def.deconstructReturns) and def.deconstructReturns or {}
		end

		if (istable(def.deconstructRequirements)) then
			recipe.build.deconstructRequirements = def.deconstructRequirements
		end

		PLUGIN.craft.recipes[def.id] = recipe
	end
end
