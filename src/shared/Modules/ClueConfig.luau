-- ReplicatedStorage > Modules > ClueConfig
-- The story of Blackwood, told through the clues the team finds. Each night every clue is
-- put in one of its spots (named points in the map, tag "ClueSpot"), so they move around.
-- Found clues go into everyone's journal (J). The ritual needs GameConfig.ROUND.CLUES_FOR_RITUAL.
--
-- What happened (for whoever edits this): in the winter of 1979 the landlord, Harold Blackwood,
-- switched the boiler off at night to save money. Lily Ward (6), in flat 304, caught pneumonia
-- and died. Her mother Agnes stopped sleeping, talked to Lily "through" Lily's doll, and began
-- taking other people's children "so Lily won't be lonely" (Emily Hart, 7, from the house on
-- the corner). In 1981 Agnes died in a fire she set in the boiler room. Blackwood died alone in
-- his house a year later. Last week three urban explorers went into the building. Only their
-- camera came out.

local ClueConfig = {}

ClueConfig.INTRO = {
	title = "BLACKWOOD",
	lines = {
		"Three people went into Blackwood Apartments last week. None of them came out.",
		"Find out what happened here. Free anyone still alive. Then lay her to rest.",
	},
}

ClueConfig.CLUES = {
	{
		id = "Drawing",
		title = "A child's drawing",
		kind = "drawing",
		text = "Crayon on yellowed paper: a woman and a little girl holding hands, and a row of "
			.. "smaller stick children with X's for eyes. Underneath, in a child's letters: "
			.. "\"ME AND MOMMY. MOMMY SAYS I CAN HAVE NEW FRIENDS.\"",
		spots = { "Apt304_Bedroom", "Nursery_Bedroom", "Park_Gazebo" },
	},
	{
		id = "Notice",
		title = "Notice to all tenants",
		kind = "paper",
		text = "NOTICE TO ALL TENANTS. To reduce costs, the boiler will be switched OFF from 10 PM "
			.. "to 6 AM until further notice. Complaints will not be answered. - H. Blackwood, Owner. "
			.. "(Someone has scratched into the paper: \"MY BABY IS FREEZING\")",
		spots = { "Lobby_Desk", "Laundry_Table", "Landlord_Study" },
	},
	{
		id = "Diary1",
		title = "Agnes's diary, January",
		kind = "diary",
		text = "Jan 12, 1979. The radiator is ice again. Lily's cough is worse and her lips were blue "
			.. "this morning. I went down to Mr. Blackwood and begged him to turn the heat on. "
			.. "He laughed and shut the door in my face.",
		spots = { "Apt304_Kitchen", "Apt304_Living" },
	},
	{
		id = "Certificate",
		title = "Death certificate",
		kind = "paper",
		text = "CERTIFICATE OF DEATH. Name: Lily Margaret Ward. Age: 6. Date: February 2, 1979. "
			.. "Cause: pneumonia, aggravated by exposure to cold. Informant: Agnes Ward (mother).",
		spots = { "Church_Vestry", "Apt304_Bedroom", "Landlord_Study" },
	},
	{
		id = "Diary2",
		title = "Agnes's diary, spring",
		kind = "diary",
		text = "She talks to me through her doll now. At night I hear her laughing in it. "
			.. "She says it's cold where she is, and lonely. She says she wants friends to play with. "
			.. "I'll find her friends. I promised.",
		spots = { "Basement_Boiler", "Apt304_Living", "Apt207_Living" },
	},
	{
		id = "Missing",
		title = "Missing: Emily Hart",
		kind = "poster",
		text = "MISSING. Emily Hart, age 7. Last seen October 9, 1980, walking past Blackwood "
			.. "Apartments on her way home. Red coat, yellow boots. If you have seen her, call the "
			.. "Hart family. (On the back, in pencil: \"the lady from 304 gave her candy\")",
		spots = { "Hart_Kitchen", "Hart_Bedroom", "Store_Counter" },
	},
	{
		id = "Newspaper",
		title = "Newspaper clipping, 1981",
		kind = "newspaper",
		text = "FIRE IN BLACKWOOD BASEMENT. Tenant Agnes Ward, 34, was found dead in the boiler room "
			.. "after a fire early Sunday. Police say the fire was set from inside the room and the "
			.. "door was locked from inside. Neighbours say she had been \"singing to someone\" for weeks.",
		spots = { "Store_Office", "Ash_Living", "Lobby_Desk" },
	},
	{
		id = "Register",
		title = "Parish burial register",
		kind = "book",
		text = "St. Agatha's, burials, 1979. Feb 6: Lily Margaret Ward, aged 6. East yard, beside the "
			.. "angel. Mother would not let us bury the doll with her. Father Doyle's note in the "
			.. "margin: \"pray for Agnes\".",
		spots = { "Church_Vestry", "Church_Altar" },
	},
	{
		id = "Tape",
		title = "The explorers' camera",
		kind = "tape",
		text = "A cracked camcorder. The last clip: \"Day three. It's Mark. Dana's still tied up "
			.. "down in the basement, I can't get the ropes off. Theo went to find help in the "
			.. "houses and didn't come back. I can hear her humming. Whatever you do... don't touch "
			.. "the doll.\" The picture shakes, then goes black.",
		spots = { "Cellar_Table", "Basement_Cage", "Hart_Cellar" },
	},
	{
		id = "DiaryLast",
		title = "Agnes's diary, last page",
		kind = "diary",
		text = "If anyone takes her from me I will find them, wherever they go. She is only quiet "
			.. "when the doll is inside the circle, with the candles lit. In the circle she can sleep. "
			.. "And if she sleeps... so will I.",
		spots = { "Crypt_Coffin", "Cemetery_Grave" },
	},
	{
		id = "Letter",
		title = "Blackwood's last letter",
		kind = "letter",
		text = "To whoever finds this. I hear the boiler at night, though it has been cold for a year. "
			.. "I hear a child coughing in the walls. A woman stands under the street lamp and looks "
			.. "at my window. I only wanted to save a little money. God forgive me. - H.B.",
		spots = { "Landlord_Bedroom", "Landlord_Study", "Miller_Living" },
	},
}

-- The people tied up in the dark (tag "CaptiveSpot", attribute Captive = name).
ClueConfig.CAPTIVES = {
	{ name = "Dana", shirt = Color3.fromRGB(150, 60, 40), pants = Color3.fromRGB(40, 44, 60), skin = Color3.fromRGB(234, 192, 160),
		freed = "You came... she keeps us here for the little girl. Get the others out. Don't let her see you." },
	{ name = "Rosa", shirt = Color3.fromRGB(60, 90, 70), pants = Color3.fromRGB(50, 40, 34), skin = Color3.fromRGB(150, 100, 70),
		freed = "Oh God, thank you. Thank you. She hums when she's close. When the lights go wrong, run." },
	{ name = "Theo", shirt = Color3.fromRGB(60, 70, 110), pants = Color3.fromRGB(30, 30, 34), skin = Color3.fromRGB(200, 150, 110),
		freed = "The tall man brought me here. He doesn't have a face. Mark had the camera... I don't know where he is." },
}

-- The ritual: carry Lily's doll (tag "DollSpot") into the circle (tag "RitualCircle").
ClueConfig.RITUAL = {
	dollTitle = "Lily's doll",
	needMore = "You don't know enough yet. Find more clues.",
	started = "The candles light by themselves. She knows. SURVIVE.",
	won = "Lily is asleep. Agnes is quiet. The building is silent at last.",
	lost = "Blackwood keeps you all.",
}

function ClueConfig.get(id)
	for _, c in ipairs(ClueConfig.CLUES) do
		if c.id == id then
			return c
		end
	end
	return nil
end

return ClueConfig
