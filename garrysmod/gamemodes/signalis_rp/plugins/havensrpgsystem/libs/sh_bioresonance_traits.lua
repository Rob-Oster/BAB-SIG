local rpg = ix.haven.rpg

local function addPowerTrait(id, powerName, tier, tierName, description)
	rpg.RegisterTrait(id, {
		name = string.format("%s T%d, %s", powerName, tier, tierName),
		description = description,
		cost = 0,
		adminOnly = true,
		category = "bioresonance",
		powerGroup = powerName,
		powerTier = tier
	})
end

local function registerPower(powerId, powerName, tiers)
	for tier, entry in ipairs(tiers) do
		addPowerTrait(
			string.format("bio_%s_t%d", powerId, tier),
			powerName,
			tier,
			entry[1],
			entry[2]
		)
	end
end

registerPower("telepathic_hearing", "Telepathic Hearing", {
	{"Muddled Reception", "You can feel and hear the songs of those around you, but the sound is heavily distorted, muddled, and difficult to comprehend."},
	{"Decipherable Reception", "Songs become clear and sound like proper music, allowing you to easily harmonize your own song with a single target."},
	{"Advanced Harmonization", "Your sensory range doubles, allowing you to seamlessly tune into, track, and harmonize with multiple songs simultaneously."},
	{"Mastery of Perception", "You can hear and decode every song in a massive radius simultaneously, separating overlapping minds into distinct, perfectly clear audio tracks without any mental clutter."},
})

registerPower("telepathic_broadcast", "Telepathic Broadcast", {
	{"Eavesdropping", "You can hear telepathic thoughts slipping through the cracks around you, but you cannot transmit thoughts, and attempting to do so causes immense physical pain."},
	{"Direct Speech", "You can telepathically speak directly to others and clearly receive their thoughts, experiencing only minor mental strain when transmitting."},
	{"Facility Broadcast", "Your telepathic voice carries effortlessly across massive distances, allowing you to communicate with anyone inside the perimeter of an entire facility."},
	{"Battlefield Broadcast", "Your transmission range expands to the size of a continent."},
	{"Planetary Beacon", "Your telepathic voice can bypass physical and geographical barriers entirely, allowing you to broadcast clear, unignorable thoughts across an entire planet."},
	{"Mastery of the Voice", "Your telepathic broadcast transcends all known range limitations, allowing you to transmit across the solar system without strain. It may even be possible to transmit across the galaxy with immense strain, but no one has ever had the need."},
})

registerPower("empathic_mental_control", "Empathic and Mental Control", {
	{"Telegraphed Manipulation", "You can cause slight emotional shifts in a target, but it requires highly visible physical movements and causes harsh mental strain."},
	{"Effortless Alteration", "You can freely manipulate emotions and thoughts with zero mental tax, though you must still use physical gestures to direct the power."},
	{"Boundless Control", "You can flawlessly manipulate emotions, feelings, and core mental stability instantly without any physical telegraphing or strain."},
	{"Mastery of the Psyche", "You can instantly strip away a target's core identity, emotional baseline, and sense of self, leaving them a hollow, completely programmable shell open to any command."},
})

registerPower("memory_alteration", "Memory Alteration", {
	{"Flawed Memory Peek", "You can view a target's memories with major mental strain, but you risk accidentally absorbing and planting false memories inside your own mind."},
	{"Immersive Viewing", "You can safely look through memories in real-time, experiencing the sights and feelings vividly as if you were physically present in the memory."},
	{"Skill Rewriting", "You can manipulate the brain to instantly learn or forget specific things, such as forcing a target to forget a basic daily task or implanting the muscle memory of a sport."},
	{"Flawless Restructuring", "You view minds with complete, safe disassociation like looking into a crystal ball, allowing you to easily rewrite, delete, and reconstruct a target's memories."},
	{"Mastery of Fabrication", "You can entirely replace a target's lifetime of memories with a completely fabricated past in a single second, making them genuinely believe an entirely different life story."},
})

registerPower("mental_projections", "Mental Projections", {
	{"Illusionism", "You can project minor hallucinations, false feelings, and fake memories that feel completely real to the victim."},
	{"Phantom Pain", "You can project the vivid physical sensation of intense pain directly into a target's nervous system without causing actual physical damage."},
	{"Sensory Deprivation", "You can completely sever a target's connection to their physical senses, plunging their mind into absolute, terrifying darkness where they can see, hear, and feel nothing."},
	{"Mastery of the Illusion", "You can project massive, hyper-realistic illusions into the minds of hundreds of people simultaneously, altering their shared perception of geography, threats, and reality."},
})

registerPower("bioresonant_feedback", "Bioresonant Feedback", {
	{"Feedback Headaches", "Receiving basic telepathic messages results in minor headaches, while consistent usage quickly escalates into debilitating migraines."},
	{"Feedback Pain", "Experiencing negative feedback emotions from nearby minds results in moderate to severe mental pain."},
	{"Empathic Alertness", "Negative feedback emotions no longer cause you physical pain, but instead forcefully trigger a state of heightened concern and alertness."},
	{"Psychic Buffer", "Emotions from viewed memories feel slightly distant, leaving you entirely unaffected by negative thoughts unless they are deeply traumatizing."},
	{"Mastery of the Self", "Your mind is completely insulated from external psychological stress, rendering you entirely immune to the emotional feedback, trauma, or madness of others."},
})

registerPower("protective_shielding", "Protective Shielding", {
	{"Minor Group Shielding", "You can manifest a basic psychic barrier with minor mental strain, shielding yourself and nearby allies from lower-tier bioresonant attacks."},
	{"Deflective Shielding", "Your barrier grows powerful enough to easily deflect direct mental manipulation, only fracturing under the simultaneous strain of multiple attackers."},
	{"Absolute Immunity", "Your shield is completely flawless, effortlessly deflecting incoming manipulation attempts from massive groups of bioresonants at the exact same time."},
	{"Mastery of the Shield", "Your psychic shield not only blocks all incoming bioresonant attacks but automatically mirrors the exact mental damage or manipulation back onto the attacker."},
})

registerPower("lifting_manipulation", "Lifting and Manipulation", {
	{"Close-Range TK", "You can grab and pull small objects like an apple up to a range of 10 meters, requiring clear physical gestures like reaching out your hand."},
	{"Mid-Range TK", "Your lifting capacity increases to heavy, large objects like a filled plastic crate or a loaded toolbox at a range of 40 meters."},
	{"Long-Range Heavy TK", "You can natively push, pull, and grab objects at 40 meters, and lift massive weights like an empty vending machine up to 60 meters using physical telegraphing."},
	{"Boundless TK", "Your telekinetic strength is nearly infinite and completely effortless, allowing you to lift any weight imaginable at massive distances without moving a muscle."},
	{"Mastery of Manipulation", "Your telekinetic grip can manipulate massive structures, allowing you to effortlessly lift, crush, or rearrange entire buildings, battleships, or geographical landscapes."},
})

registerPower("kinetic_force", "Kinetic Force", {
	{"Kinetic Shove", "You can bend the air to execute powerful telekinetic pushes, blasts, and concussive impacts at a close range of 10 meters."},
	{"Kinetic Expansion", "Your air-bending blasts expand in radius and force, allowing you to push, pull, and manipulate kinetic energy out to a distance of 40 meters."},
	{"Pressure Wave", "You can generate massive, localized kinetic shockwaves that can shatter concrete walls, deflect physical projectiles, and launch armored vehicles away from you."},
	{"Mastery of Force", "You can condense kinetic force into an invisible, localized point of pressure, instantly imploding objects or crushing structures into compressed junk."},
})

registerPower("spatial_creation", "Spatial Creation", {
	{"Weapon Conjuration", "You can materialize solid physical items directly out of thin air, specifically creating defensive weaponry like spears and shields or use raw bioresonance to form a field or bubble to provide cover or retain an atmosphere in a bubble. You cannot create permanent objects."},
	{"Spatial Transmutation", "You can transmute matter within your grasp to other forms, such as transmuting a pot of chocolate into a completed candy bar, or a bundle of grenades into a satchel charge. Permanent, but requires the right atoms to be near your touch."},
	{"Advanced Spatial Transmutation", "You can materialize permanent, complex physical structures out of present transmutational bioresonant energy, such as reinforced walls, bridges, or even guns, cannons, and biological transmutation such as turning mold into amoxicillin. Requires the right atoms to be near your touch, but you can create permanent objects much better."},
	{"Mastery of the Cosmic God-Song", "You can open localized and remote tears in the fabric of space, allowing you to instantly teleport items, redirect enemy attacks through spatial rifts, or teleport bits of matter to or from the edge of the universe. You can synthesize permanent objects from effectively nothing, as your transmutational grasp extends beyond the edges of the galaxy. You may use extreme energy and will to create complex creations from effectively nothing. A power fitting of a God or Empress."},
})
