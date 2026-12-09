# 👻 Blackwood (Roblox Horror)

![Blackwood](assets/Blackwood_thumb1.jpg)

**Blackwood** is a co-op ghost-hunting horror game for Roblox, written in **Luau**. Your team arrives at the van outside **Blackwood Apartments**, a run-down three-storey block on a stormy night, and has to find out what happened there in the winter of 1979. You find clues, free the captives, restore the power and gather a seal ritual, all while the ghosts hunt you in the dark.

The whole game is code. Scripts build the apartments, the surrounding town, the lobby manor, every ghost body and all the UI when the server starts.

## Gameplay

- **Investigate:** find clues that move to new spots every night and fill in the team journal, free people tied up in the dark, carry fuses to the basement fuse box to bring the power back, and crack the safe's keypad code
- **Your gear:** a flashlight with three beams (white, **UV** that reveals hidden footprints, handprints and writing, and **Spirit** that staggers ghosts) and a revolver with **iron, salt and seal** bullets. The flashlight battery drains as you use it.
- **The ghosts:** each has its own personality and animation (the Mother, the Hollow Man and the Girl). They roam, watch, appear behind you, manifest and hunt.
- **Haunting events:** doors slam, lights die, bulbs burst, your name appears on the wall, dolls move when nobody is looking, TVs switch to static, and the building's power can cut out
- **Sanity:** it drains in the dark and near ghosts. The lower it gets, the bolder the ghosts become and the stranger your screen looks.
- **The ritual:** gather four seal ingredients by following UV footprint trails, then perform the ritual while every ghost hunts the team. Survive to win.
- **Lobby and matchmaking:** players gather in Blackwood Manor, step onto a departure pad, and the group is teleported to its own reserved server for the hunt
- **Atmosphere:** storm lighting and fog, lightning, rain, flickering lights, ambient sound and a first-person camera
- **Shop:** a Ghost Laser game pass and flashbang packs, with DataStore-backed stock and receipt handling

![Blackwood](assets/Blackwood_thumb2.jpg)

## How the code is organized

The game is **server-authoritative**: the client draws and animates, and the server decides. A client can only *ask* to shoot, pick something up or open a door. The server checks it and decides what happens.

```text
src/
├── server/                      → ServerScriptService.Server
│   ├── init.server.luau         # Creates the remotes, loads every service, runs init() then start()
│   ├── Net.luau                 # Remote helpers
│   ├── Services/                # 17 services
│   │   ├── RoundService         # One "night": investigate → ritual → won/lost
│   │   ├── GhostService         # Ghost AI states (roam/watch/hunt...) and hitboxes
│   │   ├── HauntService         # Doors, lights, writing on walls, moving dolls...
│   │   ├── ObjectiveService     # Fuses, seal ingredients, the safe
│   │   ├── ClueService, CaptiveService, SanityService
│   │   ├── ItemService, GunService, AbilityService   # flashlight, revolver, laser, flashbangs
│   │   ├── MatchService, PlayerService               # lobby pads, reserved servers, spawning
│   │   ├── ShopService          # Robux purchases with receipt de-duplication
│   │   └── MapService, HouseService, AmbienceService, DevService (Studio-only)
│   └── Map/                     # Procedural builders: apartments kit, Town, Lobby manor, Ambulance
├── client/                      → StarterPlayerScripts.Client
│   ├── init.client.luau         # The only LocalScript; loads every controller
│   └── Controllers/             # 13 controllers: Ghost, Horror (lights), Item (first-person hands),
│                                #   UV, HUD, Keypad, Lobby, Ability, Weather, Movement, ...
├── shared/Modules/              → ReplicatedStorage.Modules
│   └── GameConfig, GhostConfig, ClueConfig, WeatherConfig, SoundConfig, GhostRig, PropLibrary, ...
└── character/                   → StarterCharacterScripts
```

**Highlights:**
- **Split ghost simulation:** on the server a ghost is only an invisible root and a hitbox. Every client builds the ghost's body and animates it joint by joint. This keeps the server cheap and lets a ghost show herself to just **one** player.
- **Two-phase startup** for both the 17 server services and the 13 client controllers (`init()` for all, then `start()`)
- **Data-driven design:** ghosts, clues, sounds, weather and props all live in config modules
- **Safe purchases:** receipts are written to a DataStore and de-duplicated, so a purchase Roblox sends twice only counts once
- **Story-driven level design:** clues tell the story of what happened in flat 304 in 1979

About 21,000 lines of Luau across 50 scripts.

## Running it

```bash
rojo serve                 # connect from the Rojo plugin in Roblox Studio
# or
rojo build -o Blackwood.rbxlx
```
Open the place in Roblox Studio and press **Play**. In Studio, press **P** to open the developer test panel.

## What I learned

- Designing a large multiplayer game as separate services and controllers that start in a fixed order
- Splitting work between server and client: authoritative rules on the server, heavy visuals on each client
- Building AI behavior as a state machine (roam → watch → manifest → hunt)
- Making atmosphere with code: lighting, fog, sound design, flickering and screen effects
- Matchmaking with reserved servers and teleports, and handling Robux purchases safely

## Credits

Designed and directed by Malachi McKellar. I built it with an AI coding assistant (Claude): I came up with the game ideas, story and features, tested and iterated in Roblox Studio, and the code was written together with the assistant.
