CLASSDEF.name = "Resonant"
CLASSDEF.description = "Those that have dedicated themselves to the song of the universe."
CLASSDEF.hpPerLevel = 8
CLASSDEF.keyAttribute = "wis"
CLASSDEF.saves = {fort = 1, ref = 1, will = 2}
CLASSDEF.perception = 1
CLASSDEF.skills = {"occultism", "diplomacy"}
CLASSDEF.skillCount = 3
CLASSDEF.weapons = {unarmed = 1, simple = 1, martial = 0, advanced = 0}
CLASSDEF.armor = {unarmored = 1, light = 1, medium = 0, heavy = 0}
CLASSDEF.requiresBioresonance = true
CLASSDEF.focusPoints = 1
CLASSDEF.sf2eId = "resonant"
CLASSDEF.subclasses = {
	{id = "song", name = "Song", keyAttribute = "wis", description = "The basic mastery of the cosmic song. Song as a subclass focuses on the mastery of the baseline— it does not scale well with natural aptitude, but it is consistent and reliable in ways that other specializations may not be."},
	{id = "influence", name = "Influence", keyAttribute = "cha", description = "One of the three main branches of bioresonance; the demesne of mind."},
	{id = "flesh", name = "Flesh", keyAttribute = "con", description = "One of the three main branches of bioresonance: the demesne of body."},
	{id = "machine", name = "Machine", keyAttribute = "int", description = "One of the three main branches of bioresonance: the demesne of all things."},
	{id = "empyrean", name = "Empyrean", keyAttribute = "wildcard", description = "Empyreans aspire to master all branches and disciplines of the cosmos and are incredibly reliant on natural aptitude. It is best to know your limits before you aspire to this path."}
}
CLASSDEF.features = {
	{level = 1, name = "Bioresonance Spells", description = "You cast bioresonance cantrips and ranked spells. Your spellcasting modifier is Wisdom. You have a focus pool of 1."},
	{level = 1, name = "Studious Specialization", description = "Pick a subclass."},
	{level = 3, name = "Refocus", description = "Three times per day, you may spend three actions to restore one focus point."},
	{level = 5, name = "Iron Will", description = "You become expert in Will saves. Treat a success against mental effects as a critical success once per encounter."},
	{level = 7, name = "Second Nature", description = "Your signature spell of 2nd rank or lower can be heightened to the highest rank you can cast without spending a higher slot, once per day."},
	{level = 9, name = "Beyond the Veil", description = "You automatically know if a creature within 30 feet is using or affected by bioresonance, and you gain a +1 status bonus to Perception against such creatures."},
	{level = 11, name = "Mind Fortress", description = "You become legendary in Occultism and Will."},
	{level = 13, name = "Keen", description = "Your focus pool increases by 1. This allows your focus pool to hit 4 if other focus-affecting feats were taken."},
	{level = 17, name = "Aetherion", description = "Once per day you can cast a 5th-rank bioresonance spell without spending a slot. You become stupefied 1 until you Refocus."},
	{level = 19, name = "Apotheosis", description = "You become legendary in perception. Creatures that fail a save against your bioresonance are frightened 1 in addition to the spell's other effects if you choose to do so."}
}