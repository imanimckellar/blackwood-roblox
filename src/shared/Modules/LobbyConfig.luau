-- ReplicatedStorage > Modules > LobbyConfig
-- Blackwood Manor, the lobby every player arrives in: what's on display, the teleporter pads and the
-- game modes they lead to. The manor is built by ServerScriptService > Server > Map > Lobby, far away
-- from the town, and MatchService runs the pads.

local LobbyConfig = {}

-- Where the manor stands (its front door faces -Z). Far enough that nothing in town can be seen or heard.
LobbyConfig.ORIGIN = CFrame.new(0, 0, 1500)

-- Game modes. Only "open" ones can be started; the others show "Coming soon" on their pad.
LobbyConfig.MODES = {
	Blackwood = {
		name = "Blackwood Apartments",
		blurb = "Find the clues, free the captives, gather the seal and lay Lily to rest.",
		open = true,
		color = Color3.fromRGB(255, 196, 120),
	},
	Ghost = {
		name = "Play as the Ghost",
		blurb = "Haunt the hunters until the clock runs out. Coming soon.",
		open = false,
		color = Color3.fromRGB(150, 110, 255),
	},
	Prison = {
		name = "Ashgrove Prison",
		blurb = "Security guards against what crawls in the fog. Coming soon.",
		open = false,
		color = Color3.fromRGB(120, 200, 150),
	},
}

-- The pads in the departure hall, left to right. size = how many players it takes.
LobbyConfig.PADS = {
	{ id = "Solo", mode = "Blackwood", size = 1, label = "SOLO" },
	{ id = "Duo", mode = "Blackwood", size = 2, label = "DUO" },
	{ id = "Squad", mode = "Blackwood", size = 4, label = "SQUAD" },
	{ id = "Ghost", mode = "Ghost", size = 4, label = "GHOST" },
	{ id = "Prison", mode = "Prison", size = 4, label = "PRISON" },
}

-- The armory: the hunter's tools, on pedestals. item = ItemModels builder name, scale = display size.
LobbyConfig.ARMORY = {
	{ id = "Revolver", item = "Revolver", scale = 2.2, title = "The revolver",
		text = "Six chambers, iron sights. Press 2 to draw it, R to reload and Q to change bullets. Shooting a ghost makes her vanish; during a hunt it stuns her." },
	{ id = "Flashlight", item = "Flashlight", scale = 2.2, title = "The flashlight",
		text = "F turns it on, T changes the beam: WHITE to see, UV to reveal hidden prints, writing and clues, SPIRIT (blue) to stagger a ghost you hold in the beam." },
	{ id = "AmmoIron", item = "AmmoIron", scale = 1.8, title = "Iron rounds",
		text = "Cold iron. The most damage, a short stun during a hunt. Found in olive tins all over town and in the van's crate." },
	{ id = "AmmoSalt", item = "AmmoSalt", scale = 1.8, title = "Salt shells",
		text = "Packed with rock salt. Weak, but a hunting ghost hit by one is stunned for a long time and thrown back." },
	{ id = "AmmoSeal", item = "AmmoSeal", scale = 1.8, title = "Seal rounds",
		text = "Silver with a blessed blue tip. One hit binds a violent ghost in place for a few seconds, and a bound ghost takes extra damage. Rare: look in the old safe." },
	{ id = "Fuse", item = "Fuse", scale = 2.4, title = "Fuse",
		text = "The building's power is out. Fit three fuses in the basement fuse box to light the rooms again. Ghosts hunt less in lit rooms." },
}

-- The shop counter in the armory (Robux; GameConfig.SHOP has the ids). kind = "pass" (buy once) or
-- "product" (buy again and again). laser = show the revolver with the Ghost Laser fitted.
LobbyConfig.SHOP = {
	{ id = "Laser", kind = "pass", item = "Revolver", laser = true, scale = 1.7, title = "Ghost Laser",
		text = "A spirit lamp clamped under your revolver's barrel. Hold V to fire a red beam: a ghost caught in it freezes where she stands and burns, and if you keep it on her for a moment she's pinned in place like a seal round. A few seconds of beam, then it recharges. Yours to keep, in every hunt." },
	{ id = "Flashbang", kind = "product", item = "Flashbang", scale = 2.4, title = "Flashbangs (pack of 3)",
		text = "Press G to throw one. A second and a half later it goes off with a blinding flash: a hunting ghost caught in it is stunned for 6 seconds, one watching you vanishes, and one lurking nearby won't hunt for a while. Don't look at it yourself. Flashbangs you don't use are saved for your next game." },
}

-- The seal: what the ritual needs, laid out around a copy of the circle in the ghost gallery.
LobbyConfig.RELICS = {
	{ id = "Salt", item = "Salt", scale = 1.8, title = "Salt",
		text = "One of the four parts of the seal. Usually in somebody's kitchen. Follow the UV prints." },
	{ id = "HolyWater", item = "HolyWater", scale = 1.8, title = "Holy water",
		text = "One of the four parts of the seal. The church keeps it. Follow the UV prints." },
	{ id = "Candles", item = "Candles", scale = 1.8, title = "Church candles",
		text = "One of the four parts of the seal. Look in the houses and the church." },
	{ id = "Sage", item = "Sage", scale = 1.8, title = "White sage",
		text = "One of the four parts of the seal. Somebody in town burns it to keep things out." },
	{ id = "Doll", item = "Doll", scale = 2.0, title = "Lily's doll",
		text = "When you know enough (6 clues) and have the whole seal, carry it to the circle in the basement and survive until the ritual ends." },
}

-- The ghost gallery. id = GhostConfig id, kind + look = GhostRig kind and look. The first four stand
-- along the east wall, the rest along the west wall.
LobbyConfig.GALLERY = {
	{ id = "Mother", kind = "woman", title = "The Mother (Agnes Ward)",
		text = "A tall woman in a burnt nightgown who haunts Blackwood Apartments. When the lights stutter she is hunting. Salt shells stop her in her tracks, a seal round binds her in place, and the blue Spirit light makes her reel back. Only the ritual lays her to rest." },
	{ id = "Hollow", kind = "shade", title = "The Hollow Man (Harold Blackwood)",
		text = "A faceless shape in a long coat and hat. He lives in the Blackwood house at 16 Elm Street and watches from its upstairs windows. He is slower to anger, and keeping the rooms lit makes him hunt less. Get out of his house and he can't follow." },
	{ id = "Girl", kind = "child", title = "The Girl (Lily Ward)",
		text = "A little girl in a white nightdress. She never hurts anyone: she plays on the swings in the park, with the TV and the piano, and hides where you aren't looking. She wants her doll back in the circle so she can finally sleep." },
	{ id = "Widow", kind = "woman", look = "widow", title = "The Widow (Ruth Miller)",
		text = "Black mourning clothes and a lace veil. She haunts the abandoned Miller house at 9 Elm Street, still waiting for her husband. She hates light and noise. Like every house ghost, she never leaves her house." },
	{ id = "Burnt", kind = "shade", look = "burnt", title = "The Burnt Man (Thomas Ash)",
		text = "Charred black with embers still glowing in his chest. The Ash house at 11 Elm Street burned with him inside. He hunts fast but not for long. Run for the front door." },
	{ id = "Drowned", kind = "woman", look = "drowned", title = "The Drowned Woman (Edith Hart)",
		text = "Grey-blue and soaking wet, she comes up from the cellar of the Hart house at 14 Elm Street. Water drips where she stood. She is slow, but her hunts last." },
	{ id = "Annie", kind = "child", look = "drowned", title = "The Cellar Child (Annie Hart)",
		text = "Edith Hart's daughter. She follows her mother through the Hart house and giggles on the cellar stairs. She never hurts anyone." },
}

return LobbyConfig
