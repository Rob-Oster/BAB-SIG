CLASSDEF.name = "Civilian"
CLASSDEF.description = "The backbone of our society."
CLASSDEF.hpPerLevel = 6
CLASSDEF.keyAttribute = "int"
CLASSDEF.saves = {fort = 1, ref = 1, will = 2}
CLASSDEF.perception = 1
CLASSDEF.skills = {"crafting", "society"}
CLASSDEF.skillCount = 6
CLASSDEF.extraSkillFeats = true
CLASSDEF.weapons = {unarmed = 1, simple = 1, martial = 0, advanced = 0}
CLASSDEF.armor = {unarmored = 1, light = 0, medium = 0, heavy = 0}
CLASSDEF.requiresBioresonance = false
CLASSDEF.sf2eId = "civilian"
CLASSDEF.subclasses = {
	{id = "expert", name = "Expert", keyAttribute = "int", description = "Intellectuals, the lot of them. Engineers, doctors, scientists, tradespeople, artists..."},
	{id = "laborer", name = "Laborer", keyAttribute = "str", description = "Your strong arms and steady hands keep the fires of industry roaring. It isn't glamorous, but toil is what you know."},
	{id = "leader", name = "Leader", keyAttribute = "cha", description = "You are skilled at leading others through the day to day. You're no warrior, but your people would get nowhere without you."}
}
CLASSDEF.features = {
	{level = 1, name = "Trained Hands", description = "You start with more trained skills than combat classes, and you gain a skill feat at every level."},
	{level = 1, name = "Shift Specialty", description = "Your subclass is the shape of your work: Expert, Laborer, Leader."},
	{level = 3, name = "Strong Memory", description = "You gain a +1 circumstance bonus to Recall Knowledge and Crafting checks."},
	{level = 5, name = "Purge Stress", description = "Once per day during a period of downtime: you may prepare a familiar meal, enjoy a favorite pastime, or engage in another comforting routine. You and up to 5 willing creatures resting with you gain temporary Hit Points equal to your level plus your Charisma modifier."},
	{level = 7, name = "Narrow Expertise", description = "Pick Crafting, Society, or one Lore you already know and become expert in it."},
	{level = 9, name = "Comrade Companion", description = "Allies within 15 feet gain a +1 circumstance bonus to Crafting and Medicine checks, excluding yourself."},
	{level = 11, name = "Masterful", description = "You become master in one skill you are expert in."},
	{level = 13, name = "Soft Power", description = "Thrice per day you can choose reroll a Society check, a Diplomacy check, or a Crafting check. Keep the better roll."},
	{level = 17, name = "Burning Passion", description = "You become legendary in one skill that you are master in."},
	{level = 19, name = "Practice Makes Perfect", description = "Once per day, you may choose to critically succeed any one roll made outside of combat or confrontation, and explicitly cannot be used on contested rolls with another player."}
}
