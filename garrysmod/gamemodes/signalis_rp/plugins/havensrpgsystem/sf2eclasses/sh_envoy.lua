CLASSDEF.name = "Envoy"
CLASSDEF.description = "The leaders of our time. Military strategists, politicians, diplomats, and the well connected individuals that lead in tension."
CLASSDEF.hpPerLevel = 8
CLASSDEF.keyAttribute = "cha"
CLASSDEF.saves = {fort = 1, ref = 1, will = 2}
CLASSDEF.perception = 1
CLASSDEF.skills = {"diplomacy", "deception", "society"}
CLASSDEF.skillCount = 4
CLASSDEF.weapons = {unarmed = 1, simple = 1, martial = 1, advanced = 0}
CLASSDEF.armor = {unarmored = 1, light = 1, medium = 1, heavy = 0}
CLASSDEF.requiresBioresonance = false
CLASSDEF.sf2eId = "envoy"
CLASSDEF.subclasses = {
	{id = "officer", name = "Officer", keyAttribute = "wis", description = "When the going is tense, all eyes are on you. A trusted leader sources unbreakable morale."},
	{id = "diplomat", name = "Diplomat", keyAttribute = "cha", description = "The negotiator. You're a fast talker. As versatile as they come."},
	{id = "strategist", name = "Strategist", keyAttribute = "int", description = "The grand planner. Even officers look to you for your insight."}
}
CLASSDEF.features = {
	{level = 1, name = "Directive", description = "Spend 1 action to Direct an ally within 30 feet: they gain a +1 status bonus to their next attack roll or skill check this round."},
	{level = 1, name = "Leadership Style", description = "Your subclass is how you lead: Officer, Diplomat, Strategist."},
	{level = 3, name = "Get 'Em", description = "When you Direct an ally to Strike, that Strike deals extra 1d6 precision if it hits."},
	{level = 5, name = "Inspiring Presence", description = "Allies within 15 feet gain a +1 status bonus to Will saves against fear."},
	{level = 7, name = "Expert Voice", description = "At this level, choose Diplomacy, Deception, or Intimidation and become expert in it."},
	{level = 9, name = "Perfect Timing", description = "Once per round, an ally you Directed can Step as a free action after their Strike."},
	{level = 11, name = "Greater Get 'Em", description = "Extra precision from Get 'Em becomes 2d6."},
	{level = 13, name = "Skilled Leader", description = "You become master in your chosen social skill, and Direct can target two allies."},
	{level = 17, name = "Follow Me Unto Death", description = "Allies who can hear you (scream distance) treat frightened 1 as frightened 0, or otherwise as 1 level lower than intended. Extra precision becomes 3d6."},
	{level = 19, name = "Stand And Fight!", description = "Once per day, when an ally within 30 feet would die or gain any level of dying, you can use a reaction to prevent that effect. They instead do not gain the dying condition (or lose it if they already had it), return to consciousness, and regain 1 HP."}
}
