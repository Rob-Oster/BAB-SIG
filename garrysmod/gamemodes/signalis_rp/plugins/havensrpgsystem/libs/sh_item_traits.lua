-- SF2e item trait catalog (weapon / armor / shield / gear).
-- Descriptions taken from Starfinder Player Core (via Archives of Nethys).
-- Optional overrides: item_traits/sh_*.lua

local rpg = ix.haven.rpg

rpg.itemTraits = rpg.itemTraits or {list = {}}
rpg.itemTraits.list = rpg.itemTraits.list or {}

local function register(id, def)
	def = def or {}
	def.uniqueID = id
	def.name = def.name or id
	def.description = def.description or ""
	def.kind = def.kind or "any"
	rpg.itemTraits.list[id] = def
end

----------------------------------------------------------------
-- Weapon & unarmed traits
----------------------------------------------------------------

register("aeon", {
	name = "Aeon",
	kind = "weapon",
	description = "You can fit one aeon stone or spell gem into this weapon with a single Interact action. While you possess the weapon with an aeon stone in its indentation, you gain all the benefits of the aeon stone as if it were orbiting your head. While the weapon has a spell gem attached, you gain a number of bonus battery charges equal to the spell gem's item level × 5. These charges regenerate during your daily preparations. In addition, you can use the spell gem while wielding the weapon, though using the gem in this manner still destroys it."
})

register("agile", {
	name = "Agile",
	kind = "weapon",
	description = "The multiple attack penalty you take with this weapon on the second attack on your turn is –4 instead of –5, and –8 instead of –10 on the third and subsequent attacks in the turn."
})

register("analog", {
	name = "Analog",
	kind = "any",
	description = "Armor with the analog trait eschews advanced electronics, computers systems, and electric power sources, it was manufactured and calibrated using the latest advanced technology and modern materials. This armor is immune to abilities that target technology. Armor runes don't function on this armor unless this armor also has the archaic trait. Analog armor usually has the exposed trait. A shield with the analog trait eschews advanced electronics, computers systems, and electric power sources, but was manufactured and calibrated using advanced technology. This shield is immune to abilities that target technology. Shield runes don't function on this shield unless this shield also has the archaic trait. A weapon with the analog trait eschews advanced electronics, computers systems, and electric power sources but was manufactured and calibrated using advanced technology. This weapon is immune to abilities that target technology. Weapon runes don't function on this weapon unless this weapon also has the archaic trait."
})

register("arc", {
	name = "Arc",
	kind = "weapon",
	description = "The attack arcs to the closest enemy creature within 10 feet of the initial target. If the secondary target's AC is lower than your attack roll result, you deal electricity damage to that creature equal to 1 per weapon damage die."
})

register("archaic", {
	name = "Archaic",
	kind = "any",
	description = "Armor with the archaic is crafted using traditional methods and materials. All armors from Pathfinder have the archaic trait. Armor runes function normally with archaic armor. A shield with the archaic is crafted using traditional methods and materials but isn't suitable for withstanding attacks from modern weapons. All shields from Pathfinder have the archaic trait. Shield runes function normally with archaic shields. A weapon with the archaic is crafted using traditional methods and materials. All weapons from the Pathfinder Roleplaying Game have the archaic trait. Weapon runes function normally with archaic weapons, but these weapons have no upgrade slots."
})

register("area", {
	name = "Area",
	kind = "weapon",
	description = "Weapons with this trait can only fire using the Area Fire action. Prefer a shaped form such as Area (Cone), Area (Burst), or Area (Line)."
})

register("area_cone", {
	name = "Area (Cone)",
	kind = "weapon",
	description = "Weapons with this trait can only fire using the Area Fire action, as a cone with a length equal to the weapon's range increment. Shotguns and similar scatterguns use this trait."
})

register("area_burst", {
	name = "Area (Burst)",
	kind = "weapon",
	description = "Weapons with this trait can only fire using the Area Fire action, as a burst. Place the center within the weapon's first range increment."
})

register("area_line", {
	name = "Area (Line)",
	kind = "weapon",
	description = "Weapons with this trait can only fire using the Area Fire action, as a line with a length equal to the weapon's range increment."
})

register("automatic", {
	name = "Automatic",
	kind = "weapon",
	description = "In addition to a normal Strike, you can fire this weapon using the Auto-Fire action (expends 2× Expend per creature in the area). Mutually exclusive with the assault trait: a weapon should not have both."
})

register("assault", {
	name = "Assault",
	kind = "weapon",
	description = "In addition to a normal Strike, you can fire this weapon using the Spray action (1 action, cone to 1/3 range, class DC −2 with MAP, 4× Expend per target, no area critical effects). Mutually exclusive with the automatic trait: a weapon should not have both."
})

register("backstabber", {
	name = "Backstabber",
	kind = "weapon",
	description = "When you hit an off-guard creature, this weapon deals 1 precision damage in addition to its normal damage. The precision damage increases to 2 for a +3 tracking weapon."
})

register("backswing", {
	name = "Backswing",
	kind = "weapon",
	description = "You can use the momentum from a missed attack with this weapon to lead into your next attack. After missing with this weapon on your turn, you gain a +1 circumstance bonus to your next attack with this weapon before the end of your turn."
})

register("blast", {
	name = "Blast",
	kind = "weapon",
	description = "This weapon fires in a blast; resolve the attack with the Area Fire action as a burst centered on a corner of a square within range."
})

register("boost", {
	name = "Boost",
	kind = "weapon",
	valued = true,
	description = "You can boost this weapon with an Interact action to add an additional damage die of the listed size to the next damaging attack you make with the weapon until the end of your next turn. The damage from this trait increases to 2 dice for advanced-grade and superior-grade weapons, 3 dice for elite-grade and ultimate-grade (Legendary) weapons, and 4 dice for paragon-grade (Artifact) weapons. On a critical hit, roll these after doubling the weapon's damage. Multiple boosts have no effect. Define as boost_d8, boost_d12, etc."
})

register("breakdown", {
	name = "Breakdown",
	kind = "weapon",
	description = "This weapon can be taken apart into multiple small pieces. While broken down, the weapon is treated as a small object with light Bulk. Breaking down or reassembling a breakdown weapon is a 3-action activity, which has the manipulate trait and requires two hands."
})

register("caster", {
	name = "Caster",
	kind = "weapon",
	description = "This weapon can be modified by Casting a Spell (including a cantrip) with 2 or more actions. If you do, resolve the spell normally. Once the spell is cast, if it had the acid, cold, fire, electricity, sonic, spirit, vitality, or void trait, the weapon deals damage of that type instead of its usual damage until the end of your next turn. If the weapon has the aeon trait and a spell gem installed, this lasts 1 minute. If the spell deals more than one type of damage, choose one when you fire the weapon."
})

register("compact", {
	name = "Compact",
	kind = "shield",
	description = "You can Raise a Shield with your compact shield as long as you have that hand free or are holding, but not wielding, a light object in that hand."
})

register("installed", {
	name = "Installed",
	kind = "shield",
	description = "Some shields aren't held but are installed as armor or weapon upgrades. You can Raise a Shield installed as an armor upgrade as normal. Shields can be installed only into weapons with the parry trait. When you use a parry weapon with a shield upgrade to get a bonus to your AC, the shield upgrade emits an inertial dampening barrier, and you automatically Raise a Shield. You can't Raise a Shield installed as a weapon upgrade any other way. If you use the weapon for any other purpose, the shield is no longer raised, and you no longer receive a bonus to your AC."
})

register("concealable", {
	name = "Concealable",
	kind = "weapon",
	description = "This weapon is designed to be inconspicuous or easily concealed. You gain a +2 circumstance bonus to Stealth checks and DCs to hide or conceal a weapon with this trait."
})

register("concussive", {
	name = "Concussive",
	kind = "weapon",
	description = "These weapons smash as much as puncture. When determining a creature's resistance or immunity to damage from this weapon, use the weaker of the target's resistance or immunity to piercing or to bludgeoning. For instance, if the creature were immune to piercing and had no resistance or immunity to bludgeoning damage, it would take full damage from a concussive weapon. Resistance or immunity to all physical damage, or all damage, applies as normal."
})

register("critical", {
	name = "Critical",
	kind = "weapon",
	valued = true,
	description = "This weapon uses the critical weapon specialization of the listed weapon type rather than its own."
})

register("deadly", {
	name = "Deadly",
	kind = "weapon",
	valued = true,
	description = "On a critical hit, the weapon adds a weapon damage die of the listed size. Roll this after doubling the weapon's damage. This increases to two dice for elite grade weapons and three dice for Legendary and Artifact weapons. An ability that changes the size of the weapon's normal damage dice doesn't change the size of its deadly die. Define as deadly_d8, deadly_d12, etc."
})

register("disarm", {
	name = "Disarm",
	kind = "weapon",
	description = "You can use this weapon to Disarm with the Athletics skill even if you don't have a free hand. This uses the weapon's reach (if different from your own) and adds the weapon's item bonus to attack rolls (if any) as an item bonus to the Athletics check. If you critically fail a check to Disarm using the weapon, you can drop the weapon to take the effects of a failure instead of a critical failure. On a critical success, you still need a free hand if you want to take the item."
})

register("fatal", {
	name = "Fatal",
	kind = "weapon",
	valued = true,
	description = "The fatal trait includes a die size. On a critical hit, the weapon's damage die increases to that die size instead of the normal die size, and the weapon adds one additional damage die of the listed size. Those dice are part of the hit and are doubled with the critical. Define as fatal_d10, fatal_d12, etc."
})

register("finesse", {
	name = "Finesse",
	kind = "weapon",
	description = "You can use your Dexterity modifier instead of your Strength modifier on attack rolls using this melee weapon. You still calculate damage using Strength."
})

register("forceful", {
	name = "Forceful",
	kind = "weapon",
	description = "This weapon becomes more dangerous as you build momentum. When you attack with it more than once on your turn, the second attack gains a circumstance bonus to damage equal to the number of weapon damage dice, and each later attack gains a circumstance bonus to damage equal to double the number of damage dice."
})

register("free_hand", {
	name = "Free-Hand",
	kind = "weapon",
	description = "This weapon doesn't take up your hand, usually because it's built into your armor. A free-hand weapon can't be Disarmed. You can use the hand covered by your free-hand weapon to wield other items, perform manipulate actions, and so on. You can't attack with a free-hand weapon if you're wielding anything in that hand or otherwise using that hand. When you're not wielding anything and not otherwise using the hand, you can use abilities that require you to have a hand free as well as those that require you to be wielding a weapon in that hand. Each of your hands can have only one free-hand weapon on it."
})

register("grapple", {
	name = "Grapple",
	kind = "weapon",
	description = "You can use this weapon to Grapple with the Athletics skill even if you don't have a free hand. This uses the weapon's reach (if different from your own) and adds the weapon's item bonus to attack rolls as an item bonus to the Athletics check. If you critically fail a check to Grapple using the weapon, you can drop the weapon to take the effects of a failure instead of a critical failure."
})

register("grenade", {
	name = "Grenade",
	kind = "weapon",
	description = "Weapons with this trait can be thrown as a single action using the Area Fire action as though it had the area (burst) trait."
})

register("injection", {
	name = "Injection",
	kind = "weapon",
	valued = true,
	description = "This weapon can be filled with a liquid (thermofluid), usually an injury poison, serum, or spell amp. The listed value is milliliters of fluid capacity per magazine round (injection_25 = 25 ml × magazine). Filling less than capacity splits the loaded volume evenly across remaining shots. Each shot consumes that share until empty. Substance effects by injected volume can be applied later. Immediately after a successful attack, you can inject the target with a single Interact action (willing targets take 1 Interact total). Refilling requires 3 Interact actions and two hands."
})

register("hefty", {
	name = "Hefty",
	kind = "shield",
	valued = true,
	description = "This shield is so heavy that raising it takes more effort. Raising a Shield with the hefty trait is a 2-action activity unless your Strength modifier equals or exceeds the number with the trait. A hefty shield grants its wielder standard cover."
})

-- Convenience aliases for valued Hefty entries on items.
register("hefty_1", {
	name = "Hefty 1",
	kind = "shield",
	heftyValue = 1,
	description = "This shield is so heavy that raising it takes more effort. Raising a Shield with the hefty trait is a 2-action activity unless your Strength modifier equals or exceeds the number with the trait. A hefty shield grants its wielder standard cover."
})

register("hefty_2", {
	name = "Hefty 2",
	kind = "shield",
	heftyValue = 2,
	description = "This shield is so heavy that raising it takes more effort. Raising a Shield with the hefty trait is a 2-action activity unless your Strength modifier equals or exceeds the number with the trait. A hefty shield grants its wielder standard cover."
})

register("hefty_3", {
	name = "Hefty 3",
	kind = "shield",
	heftyValue = 3,
	description = "This shield is so heavy that raising it takes more effort. Raising a Shield with the hefty trait is a 2-action activity unless your Strength modifier equals or exceeds the number with the trait. A hefty shield grants its wielder standard cover."
})

register("kickback", {
	name = "Kickback",
	kind = "weapon",
	valued = true,
	description = "A kickback weapon is extra powerful and difficult to use. Write kickback_N (e.g. kickback_4). The weapon deals N additional damage with all attacks. Firing it imposes a –N circumstance penalty to the attack roll unless your Strength modifier is at least +N. Bare kickback (no number) uses the classic values: +1 damage, –2 penalty, ignored with Strength +2 or greater. Attaching a bipod can lower or negate the penalty."
})

register("modular", {
	name = "Modular",
	kind = "weapon",
	valued = true,
	description = "The weapon has multiple configurations that you can switch between using an Interact action (Switch Mode on the item). Simple forms list alternate damage types (modular B, P, or S). Complex weapons define ITEM.sfModes = { {id, name, sfDamage, sfDamageType, sfTraits, sfExpend, sfMagazine, sfRange, sfBurstRadius, ...}, ... } so each mode can change ammo cost, traits, area profile, and more."
})

register("nonlethal", {
	name = "Nonlethal",
	kind = "weapon",
	description = "Attacks with this weapon are nonlethal: reducing a creature to 0 Hit Point knocks them unconscious instead of dying. You can use a nonlethal weapon to make a lethal attack with a –2 circumstance penalty. Making a nonlethal attack with a lethal weapon likewise takes a –2 circumstance penalty."
})

register("parry", {
	name = "Parry",
	kind = "weapon",
	description = "This weapon can be used defensively to block attacks. While wielding this weapon, if your proficiency with it is trained or better, you can spend a single action to position your weapon defensively, gaining a +1 circumstance bonus to AC until the start of your next turn."
})

register("powered", {
	name = "Powered",
	kind = "weapon",
	description = "This melee weapon uses a battery. You can activate or deactivate a powered weapon with an Interact action or as part of drawing or stowing it. This weapon comes with a commercial battery installed and uses 1 charge per day (rather than 1 charge per attack). If you try to attack with a powered weapon that's out of charges or deactivated, it functions as an improvised weapon. A modular (powered) weapon activates or deactivates when it switches between its modular configurations."
})

register("professional", {
	name = "Professional",
	kind = "weapon",
	valued = true,
	description = "A weapon with this trait can be used as a toolkit for the listed skill. Add the weapon's item bonus to attack rolls as an item bonus to skill checks using the listed skill. For purposes of proficiency, you treat this martial weapon as a simple weapon or this advanced weapon as a martial weapon, up to your proficiency with the listed skill (if higher than your normal proficiency for this weapon)."
})

register("ranged_shove", {
	name = "Ranged Shove",
	kind = "weapon",
	description = "This weapon can be used to Shove with the Athletics skill within the weapon's first range increment. The skill check takes a –2 circumstance penalty. You can add the weapon's item bonus to attack rolls as a bonus to the check. A ranged shove weapon doesn't deal any damage when used to Shove."
})

register("ranged_trip", {
	name = "Ranged Trip",
	kind = "weapon",
	description = "The weapon can be used to Trip with the Athletics skill within the weapon's first range increment. The skill check takes a –2 circumstance penalty. You can add the weapon's item bonus to attack rolls as a bonus to the check. A ranged trip weapon doesn't deal any damage when used to Trip."
})

register("razing", {
	name = "Razing",
	kind = "weapon",
	description = "This weapon is particularly good at damaging objects, structures, and vehicles. Whenever you deal damage to an object (including shields and animated objects), structure, or vehicle with a razing weapon, the object takes an amount of additional damage equal to double the number of weapon damage dice."
})

register("reach", {
	name = "Reach",
	kind = "weapon",
	description = "This weapon can be used to attack enemies up to 10 feet away instead of only adjacent enemies. For creatures with reach, the weapon increases their reach by 5 feet."
})

register("recovery", {
	name = "Recovery",
	kind = "weapon",
	description = "When you make an unsuccessful thrown Strike with this weapon, it flies back to your hand after the Strike is complete, allowing you to try again. If your hands are full when the weapon returns, it falls to the ground in your space."
})

register("reload", {
	name = "Reload",
	kind = "weapon",
	valued = true,
	description = "This weapon requires the listed number of Interact actions to reload before it can be fired again. Reloading a weapon with reload 0 is part of the Strike that fires it."
})

register("shove", {
	name = "Shove",
	kind = "weapon",
	description = "You can use this weapon to Shove with the Athletics skill even if you don't have a free hand. This uses the weapon's reach (if different from your own) and adds the weapon's item bonus to attack rolls as an item bonus to the Athletics check. If you critically fail a check to Shove using the weapon, you can drop the weapon to take the effects of a failure instead of a critical failure."
})

register("splash", {
	name = "Splash",
	kind = "weapon",
	valued = true,
	description = "Some weapons and effects have the splash trait. When you use a weapon or effect with the splash trait, you don't add your Strength modifier to the damage roll. A splash weapon or effect deals any listed splash damage to the target on a failure, success, or critical success, and to all other creatures within 5 feet of the target on a success or critical success. On a critical failure, the weapon or effect misses entirely, dealing no damage. Add splash damage together with the initial damage against the target before applying the target's weaknesses or resistances. You don't multiply splash damage on a critical hit."
})

register("sweep", {
	name = "Sweep",
	kind = "weapon",
	description = "This weapon makes wide swinging attacks. When you attack with this weapon, you gain a +1 circumstance bonus to your attack roll if you already attempted to attack a different target this turn using this weapon."
})

register("tech", {
	name = "Tech",
	kind = "any",
	description = "Equipment with the tech trait rely on electricity and may gain the glitching condition. Some creatures and hazards also have the tech trait, such as artificial intelligence, robots, and turrets. Armor with the tech trait incorporate electronics, computer systems, integrated power sources, and a comm unit. Shields with the tech trait incorporate electronics, computer systems, and integrated power sources. Weapons with the tech trait incorporate electronics, computer systems, and power sources. Usually the weapons rely on integrated power sources (such as melee weapons that don't have the powered trait), while others drain batteries with each attack. Cybernetic augmentations are technological, not magical, though they aren't subject to any effect or attack that targets technology unless it specifies that it affects cybernetics."
})

register("thrown", {
	name = "Thrown",
	kind = "weapon",
	valued = true,
	description = "You can throw this weapon as a ranged attack; it's a ranged weapon when thrown. You add your Strength modifier to damage as you would for a melee weapon. When this trait appears on a melee weapon, it also includes the range increment. Ranged weapons with this trait use the range increment in the weapon's Range entry."
})

register("tracking", {
	name = "Tracking",
	kind = "weapon",
	valued = true,
	description = "This weapon has been developed with several integrated targeting, stabilizing, and homing systems. Attack rolls with this weapon gain an item bonus equal to the listed value. Area attacks with this weapon gain an item bonus equal to the listed value to the class DCs of saves."
})

register("trip", {
	name = "Trip",
	kind = "weapon",
	description = "You can use this weapon to Trip with the Athletics skill even if you don't have a free hand. This uses the weapon's reach (if different from your own) and adds the weapon's item bonus to attack rolls as an item bonus to the Athletics check. If you critically fail a check to Trip using the weapon, you can drop the weapon to take the effects of a failure instead of a critical failure."
})

register("twin", {
	name = "Twin",
	kind = "weapon",
	description = "These weapons are used as a pair. When you attack with a twin weapon, you add a circumstance bonus to the damage roll equal to the weapon's number of damage dice if you have previously attacked with a different weapon of the same type this turn. The weapons must be of the same type to benefit from this trait, but they don't need to be the same grade."
})

register("two_hand", {
	name = "Two-Hand",
	kind = "weapon",
	valued = true,
	description = "This weapon can be wielded with two hands to change its weapon damage die to the indicated value. This change applies to all the weapon's damage dice."
})

register("unarmed", {
	name = "Unarmed",
	kind = "weapon",
	description = "An unarmed attack uses your body rather than a manufactured weapon. An unarmed attack isn't a weapon, though it has a weapon group and might have weapon traits. An unarmed attack can't be Disarmed. It also doesn't take up a hand, though a fist or other grasping appendage generally works like a free-hand weapon."
})

register("unwieldy", {
	name = "Unwieldy",
	kind = "weapon",
	description = "You can't use an unwieldy weapon more than once per round to Strike and can't use it to Strike as part of a reaction, such as Reactive Strike."
})

register("versatile", {
	name = "Versatile",
	kind = "weapon",
	valued = true,
	description = "A versatile weapon can be used to deal a different type of damage than its listed type. This trait indicates the alternate damage type. For instance, a piercing weapon with versatile S can deal piercing or slashing damage. You choose the damage type each time you attack."
})

register("volley", {
	name = "Volley",
	kind = "weapon",
	valued = true,
	description = "This ranged weapon is less effective at close distances. Your attacks against targets that are within the range listed take a –2 penalty."
})

----------------------------------------------------------------
-- Armor traits
----------------------------------------------------------------

register("bulwark", {
	name = "Bulwark",
	kind = "armor",
	description = "This armor covers you so completely that it provides benefits against some damaging effects. On Reflex saves to avoid a damaging effect, such as a commercial frag grenade or overheat, you add a +3 modifier instead of your Dexterity modifier."
})

register("comfort", {
	name = "Comfort",
	kind = "armor",
	description = "This armor is so comfortable that you can rest normally while wearing it."
})

register("expend", {
	name = "Expend",
	kind = "weapon",
	valued = true,
	description = "This indicates how much ammunition is consumed with each ranged Strike you make with the weapon. Anytime the weapon is fired, the ammunition in its magazine is lowered by the number indicated. Other abilities might cite the use of expend as the amount of ammo required to complete the action. Auto-Fire expends 2× this value per creature in the area; Spray expends 4× this value per creature."
})

register("exposed", {
	name = "Exposed",
	kind = "armor",
	description = "This armor doesn't come with environmental protections. All archaic armor has the exposed trait."
})

register("flexible", {
	name = "Flexible",
	kind = "armor",
	description = "The armor is flexible enough that it doesn't hinder most actions. You don't apply its check penalty to Acrobatics or Athletics checks."
})

register("noisy", {
	name = "Noisy",
	kind = "armor",
	description = "This armor is loud or awkward and likely to alert others to your presence. The armor's check penalty applies to Stealth checks even if you meet the required Strength modifier."
})

register("resilient", {
	name = "Resilient",
	kind = "armor",
	valued = true,
	description = "This armor has been developed with several integrated recalibration and defensive systems. While wearing this armor, you gain an item bonus to saving throws equal to the listed value."
})

----------------------------------------------------------------
-- Common item / equipment / augmentation traits
----------------------------------------------------------------

register("apex", {
	name = "Apex",
	kind = "any",
	description = "When you get an augmentation with the apex trait, it improves one of your attributes, either increasing the attribute's modifier by 1 or to a total of +4, whichever would give you a higher score. This gives you all the benefits of the new attribute modifier: increasing Intelligence lets you become trained in an additional skill and learn a new language, increasing Constitution gives you more Hit Points, and so on. You can only gain an attribute increase from one apex augmentation, though you do gain any other effects or abilities of other installed apex augmentations. If you have multiple apex augmentations, decide during your daily preparations which one provides an attribute increase that day, if any."
})

register("biotech", {
	name = "Biotech",
	kind = "any",
	description = "Biotech augmentations include modifications to your DNA combined with implants of biological origin that integrate into your physiology. Biotech augmentations aren't magical, though many originate from (or imitate) creatures that are magical in nature."
})

register("consumable", {
	name = "Consumable",
	kind = "any",
	description = "An item with this trait can be used only once. Unless stated otherwise, it's destroyed after activation. Consumable items include serums and magical consumables such as spell ampoules and spell gems. When a character creates consumable items, they can make them in batches of four."
})

register("invested", {
	name = "Invested",
	kind = "any",
	description = "Certain magic and hybrid items convey their benefits only when worn and invested using the Invest an Item activity, connecting them to a specific PC. A PC can benefit from no more than 10 invested magic items each day. A PC can still gain the mundane benefits of a magic item without investiture."
})

register("magical", {
	name = "Magical",
	kind = "any",
	description = "Something with the magical trait is imbued with magical energies not tied to a specific tradition of magic. Some items or effects are closely tied to a particular tradition of magic. In these cases, the item has the arcane, divine, occult, or primal trait instead of the magical trait. Any of these traits indicate that the item is magical. Vehicles with this trait are powered by spells, magic items, or an entirely magical engine."
})

register("magitech", {
	name = "Magitech",
	kind = "any",
	description = "Magitech augmentations are a combination of cybernetic and magical components, created with special-made elements like mystically charged crystals, starmetal alloys, and rune-engraved microchips. Magitech augmentations are magical, but they can't be dispelled unless the effect or attack specifies that it affects augmentations."
})

register("motorized", {
	name = "Motorized",
	kind = "any",
	description = "Motorized vehicles are the most common but are vulnerable to effects that target tech items and can gain the glitching condition."
})

register("serum", {
	name = "Serum",
	kind = "any",
	description = "These are pharmaceutical serums; they're technological, or hybrid in some cases, but can be crafted using a laboratory and don't incorporate significant magic. You can activate a serum with an Interact action as you drink it or feed it to another creature. You can feed a serum only to a creature that's within reach and willing or otherwise so helpless that it can't resist. You usually need only one appendage to activate a serum."
})

register("structure", {
	name = "Structure",
	kind = "any",
	description = "An item with the structure trait creates a magical building or other structure when activated. The item must be activated on a plot of land free of other structures. The structure adapts to the natural terrain, adopting the structural requirements for being built there. The structure adjusts around small features such as ponds or spires of rock, but it can't be created on water or other nonsolid surfaces. If activated on snow, sand dunes, or other soft surfaces with a solid surface underneath, the structure's foundation (if any) reaches the solid ground. If an item with this trait is activated on a solid but unstable surface, such as a swamp or an area plagued by tremors, roll a DC 3 flat check each day; on a failure, the structure begins to sink or collapse. The structure doesn't harm creatures within the area when it appears, and it can't be created within a crowd or in a densely populated area. Any creature inadvertently caught inside the structure when the item is activated ends up unharmed inside the complete structure and always has a clear path of escape. A creature inside the structure when the activation ends isn't harmed, and it lands harmlessly on the ground if it was on an upper level of the structure."
})

register("common", {
	name = "Common",
	kind = "any",
	description = "Anything that doesn't list another rarity trait (uncommon, rare, or unique) automatically has the common trait. This rarity indicates that an ability, item, or spell is available to all players who meet the prerequisites for it."
})

register("uncommon", {
	name = "Uncommon",
	kind = "any",
	description = "Something of uncommon rarity requires special training or comes from a particular culture or part of the world. Some character choices give access to uncommon options, and the GM can choose to allow access for anyone."
})

register("rare", {
	name = "Rare",
	kind = "any",
	description = "This rarity indicates that a rules element is very difficult to find in the game world. A rare feat, spell, item or the like is available to players only if the GM decides to include it in the game, typically through discovery during play."
})

register("unique", {
	name = "Unique",
	kind = "any",
	description = "A rules element with this trait is one-of-a-kind."
})

register("mindless", {
	name = "Mindless",
	kind = "any",
	description = "A mindless creature has either programmed or rudimentary mental attributes. Most, if not all, of their mental attribute modifiers are –5. They are immune to all mental effects."
})

register("radiation", {
	name = "Radiation",
	kind = "any",
	description = "Effects, hazards, and items with this trait involve harmful radiation."
})

--- Normalize trait tokens from items (volley_30, hefty1, Tracking +1, etc.).
function rpg.NormalizeItemTraitId(token)
	token = string.lower(tostring(token or ""))
	token = token:gsub("^%s+", ""):gsub("%s+$", "")
	token = token:gsub("%s+", "_")
	token = token:gsub("%+", "")
	token = token:gsub("__+", "_")

	token = token:gsub("^hefty(%d)$", "hefty_%1")
	token = token:gsub("^expend_(%d+)$", "expend")
	token = token:gsub("^injection_(%d+)$", "injection")
	token = token:gsub("^volley_(%d+)$", "volley")
	token = token:gsub("^thrown_(%d+)$", "thrown")
	token = token:gsub("^kickback_(%d+)$", "kickback")
	token = token:gsub("^fatal_d(%d+)$", "fatal")
	token = token:gsub("^deadly_d(%d+)$", "deadly")
	-- House shorthand: deadly_4 / fatal_10 → same families as deadly_d4 / fatal_d10.
	token = token:gsub("^deadly_(%d+)$", "deadly")
	token = token:gsub("^fatal_(%d+)$", "fatal")
	token = token:gsub("^boost_d(%d+)$", "boost")
	token = token:gsub("^modular[_%-].+$", "modular")
	token = token:gsub("^tracking_?(%d*)$", "tracking")
	token = token:gsub("^resilient_?(%d*)$", "resilient")
	token = token:gsub("^reload_?(%d*)$", "reload")
	token = token:gsub("^two%-hand", "two_hand")
	token = token:gsub("^twohand", "two_hand")
	token = token:gsub("^free%-hand", "free_hand")
	token = token:gsub("^freehand", "free_hand")
	token = token:gsub("^ranged%-shove", "ranged_shove")
	token = token:gsub("^rangedshove", "ranged_shove")
	token = token:gsub("^ranged%-trip", "ranged_trip")
	token = token:gsub("^rangedtrip", "ranged_trip")
	token = token:gsub("^versatile[_%-]?([bps])$", "versatile")

	-- SF2E Area (cone/burst/line). Legacy "scatter" on shotguns maps to Area (Cone).
	token = token:gsub("^area[%s_%-%(%)]*cone[%s_%-%(%)]*$", "area_cone")
	token = token:gsub("^area[%s_%-%(%)]*burst[%s_%-%(%)]*$", "area_burst")
	token = token:gsub("^area[%s_%-%(%)]*line[%s_%-%(%)]*$", "area_line")
	token = token:gsub("^areacone$", "area_cone")
	token = token:gsub("^areaburst$", "area_burst")
	token = token:gsub("^arealine$", "area_line")
	token = token:gsub("^scatter$", "area_cone")
	token = token:gsub("^scattergun$", "area_cone")

	return token
end

function rpg.GetItemTraitDef(token)
	local id = rpg.NormalizeItemTraitId(token)

	return rpg.itemTraits.list[id]
end

function rpg.FormatItemTraitLabel(token)
	local raw = tostring(token or "")
	local def = rpg.GetItemTraitDef(raw)

	if (def and def.name) then
		local lower = string.lower(raw)

		local expend = string.match(lower, "expend[_%s]*(%d+)")
		if (expend) then
			return string.format("%s %s", def.name, expend)
		end

		local injection = string.match(lower, "injection[_%s]*(%d+)")
		if (injection) then
			return string.format("%s %s ml", def.name, injection)
		end

		local volley = string.match(lower, "volley[_%s]*(%d+)")
		if (volley) then
			return string.format("%s %s ft", def.name, volley)
		end

		local thrown = string.match(lower, "thrown[_%s]*(%d+)")
		if (thrown) then
			return string.format("%s %s ft", def.name, thrown)
		end

		local kickback = string.match(lower, "kickback[_%s]*(%d+)")
		if (kickback) then
			return string.format("%s %s", def.name, kickback)
		end

		local fatal = string.match(lower, "fatal[_%s]*d?(%d+)")
		if (fatal) then
			return string.format("%s d%s", def.name, fatal)
		end

		local deadly = string.match(lower, "deadly[_%s]*d?(%d+)")
		if (deadly) then
			return string.format("%s d%s", def.name, deadly)
		end

		local boost = string.match(lower, "boost[_%s]*d?(%d+)")
		if (boost) then
			return string.format("%s d%s", def.name, boost)
		end

		local modularTypes = string.match(lower, "^modular[_%s]+(.+)$")
		if (modularTypes) then
			return string.format("%s %s", def.name, string.upper(modularTypes:gsub("[_%s]+", ", ")))
		end

		local tracking = string.match(lower, "tracking[_%s%+]*(%d+)")
		if (tracking) then
			return string.format("%s +%s", def.name, tracking)
		end

		local resilient = string.match(lower, "resilient[_%s%+]*(%d+)")
		if (resilient) then
			return string.format("%s +%s", def.name, resilient)
		end

		local hefty = string.match(lower, "hefty[_%s]*(%d+)")
		if (hefty) then
			return string.format("%s %s", "Hefty", hefty)
		end

		local reload = string.match(lower, "reload[_%s]*(%d+)")
		if (reload) then
			return string.format("%s %s", def.name, reload)
		end

		local twoHand = string.match(lower, "two[_%-]?hand[_%s]*d?(%d+)")
		if (twoHand) then
			return string.format("%s d%s", def.name, twoHand)
		end

		local versatile = string.match(lower, "versatile[_%s%-]*([bps]+)")
		if (versatile) then
			return string.format("%s %s", def.name, string.upper(versatile))
		end

		return def.name
	end

	return raw:gsub("_", " ")
end

function rpg.GetItemTraitBulkBonus(item)
	-- SF2e Hefty is a shield Strength requirement, not Bulk. Kept for house-rule tokens.
	local traits = item and item.sfTraits
	if (!istable(traits)) then return 0 end

	local bonus = 0

	for _, token in ipairs(traits) do
		local def = rpg.GetItemTraitDef(token)

		if (def and def.bulkBonus) then
			bonus = bonus + (tonumber(def.bulkBonus) or 0)
		end
	end

	return bonus
end
