-- ServerScriptService > Server > Services > ClueService
-- Puts the clues (ClueConfig) into the world each night, one per clue, each in one of its
-- possible spots (tag "ClueSpot", attribute Spot = the spot's name), and handles picking them up.
-- A faint glint gives them away to a careful flashlight.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local ClueConfig = require(Modules:WaitForChild("ClueConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))

local ClueService = {}

local services = nil
local folder = nil
local placed = {}   -- id -> model
local rng = Random.new()

local PAPER = Color3.fromRGB(214, 206, 182)
local INK = Color3.fromRGB(40, 32, 28)

local function piece(model, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = true
	p.CastShadow = false
	p.Parent = model
	return p
end

local function writing(part, face, text, font, color, rotation)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -8, 1, -8)
	label.Position = UDim2.fromOffset(4, 4)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.TextWrapped = true
	label.Font = font or Enum.Font.SpecialElite
	label.TextColor3 = color or INK
	label.Rotation = rotation or 0
	label.Parent = gui
	gui.Parent = part
end

local builders = {}

function builders.paper(model, cf, def)
	local sheet = piece(model, "Sheet", Vector3.new(1.1, 0.02, 1.45), cf * CFrame.new(0, 0.01, 0) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0), PAPER, Enum.Material.SmoothPlastic)
	writing(sheet, Enum.NormalId.Top, def.title:upper() .. "\n\n" .. def.text:sub(1, 90) .. "...", Enum.Font.SpecialElite, INK, 180)
	return sheet
end

function builders.diary(model, cf)
	local base = cf * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0)
	local book = piece(model, "Diary", Vector3.new(0.85, 0.22, 1.15), base * CFrame.new(0, 0.11, 0), Color3.fromRGB(86, 28, 26), Enum.Material.Fabric)
	piece(model, "Pages", Vector3.new(0.8, 0.16, 1.08), base * CFrame.new(0.03, 0.11, 0), Color3.fromRGB(220, 210, 180), Enum.Material.SmoothPlastic)
	piece(model, "Strap", Vector3.new(0.88, 0.24, 0.12), base * CFrame.new(0, 0.11, -0.3), Color3.fromRGB(50, 20, 16), Enum.Material.Fabric)
	local loose = piece(model, "LoosePage", Vector3.new(0.75, 0.02, 1.0), base * CFrame.new(0.55, 0.02, 0.4) * CFrame.Angles(0, 0.7, 0), PAPER)
	writing(loose, Enum.NormalId.Top, "she talks to me through the doll", Enum.Font.IndieFlower, Color3.fromRGB(30, 30, 60), 180)
	return book
end

function builders.drawing(model, cf)
	local sheet = piece(model, "Drawing", Vector3.new(1.5, 0.02, 1.1), cf * CFrame.new(0, 0.01, 0) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0), Color3.fromRGB(226, 214, 160))
	writing(sheet, Enum.NormalId.Top, "ME AND MOMMY\n♥   x x   x x   x x", Enum.Font.IndieFlower, Color3.fromRGB(170, 30, 30), 180)
	return sheet
end

function builders.newspaper(model, cf)
	local base = cf * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
	local paper = piece(model, "Newspaper", Vector3.new(1.6, 0.05, 1.15), base * CFrame.new(0, 0.025, 0), Color3.fromRGB(176, 172, 160))
	writing(paper, Enum.NormalId.Top, "THE BLACKWOOD GAZETTE\nFIRE IN BLACKWOOD BASEMENT\nTenant found dead", Enum.Font.Garamond, Color3.fromRGB(20, 20, 20), 180)
	return paper
end

function builders.poster(model, cf)
	local sheet = piece(model, "Poster", Vector3.new(1.2, 0.02, 1.6), cf * CFrame.new(0, 0.01, 0) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), Color3.fromRGB(230, 226, 210))
	writing(sheet, Enum.NormalId.Top, "MISSING\n\nEMILY HART\nAGE 7", Enum.Font.GothamBlack, Color3.fromRGB(150, 20, 20), 180)
	return sheet
end

function builders.tape(model, cf)
	local base = cf * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	local body = piece(model, "Camcorder", Vector3.new(0.55, 0.55, 1.1), base * CFrame.new(0, 0.28, 0), Color3.fromRGB(28, 28, 30), Enum.Material.SmoothPlastic)
	piece(model, "Lens", Vector3.new(0.35, 0.42, 0.42), base * CFrame.new(0, 0.3, -0.65) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(14, 14, 16), Enum.Material.Glass, Enum.PartType.Cylinder)
	piece(model, "Screen", Vector3.new(0.05, 0.35, 0.5), base * CFrame.new(0.3, 0.32, 0.05), Color3.fromRGB(40, 60, 70), Enum.Material.Glass)
	piece(model, "RecLight", Vector3.new(0.06, 0.06, 0.06), base * CFrame.new(0.15, 0.58, -0.3), Color3.fromRGB(255, 30, 30), Enum.Material.Neon, Enum.PartType.Ball)
	piece(model, "Crack", Vector3.new(0.02, 0.3, 0.02), base * CFrame.new(0.33, 0.32, 0.05) * CFrame.Angles(0.6, 0, 0), Color3.fromRGB(200, 200, 200))
	return body
end

function builders.book(model, cf)
	local base = cf * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0)
	local book = piece(model, "Register", Vector3.new(1.3, 0.3, 1.7), base * CFrame.new(0, 0.15, 0), Color3.fromRGB(58, 36, 22), Enum.Material.Fabric)
	local page = piece(model, "OpenPage", Vector3.new(1.2, 0.02, 1.6), base * CFrame.new(0, 0.31, 0), Color3.fromRGB(214, 200, 166))
	writing(page, Enum.NormalId.Top, "BURIALS 1979\nFeb 6 - Lily Margaret Ward, aged 6", Enum.Font.Garamond, Color3.fromRGB(40, 30, 20), 180)
	return book
end

function builders.letter(model, cf)
	local base = cf * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
	piece(model, "Envelope", Vector3.new(1.0, 0.03, 0.62), base * CFrame.new(-0.2, 0.015, 0.3), Color3.fromRGB(200, 186, 150))
	local sheet = piece(model, "Letter", Vector3.new(1.0, 0.02, 1.3), base * CFrame.new(0.2, 0.03, -0.1) * CFrame.Angles(0, 0.2, 0), PAPER)
	writing(sheet, Enum.NormalId.Top, "To whoever finds this...\n\n- H.B.", Enum.Font.Garamond, INK, 180)
	return sheet
end

local function build(def, spot)
	local model = Instance.new("Model")
	model.Name = "Clue_" .. def.id
	local builder = builders[def.kind] or builders.paper
	local main = builder(model, spot.CFrame, def)
	model.PrimaryPart = main
	local glint = Instance.new("ParticleEmitter")
	glint.Rate = 1.4
	glint.Lifetime = NumberRange.new(0.4, 0.8)
	glint.Speed = NumberRange.new(0)
	glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0) })
	glint.Transparency = NumberSequence.new(0.35)
	glint.LightEmission = 1
	glint.LightInfluence = 0
	glint.Color = ColorSequence.new(Color3.fromRGB(255, 240, 200))
	glint.SpreadAngle = Vector2.new(180, 180)
	glint.Parent = main
	CollectionService:AddTag(main, "UVGlow") -- the UV light makes it glow
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = def.title
	prompt.ActionText = (def.kind == "tape") and "Watch" or "Read"
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 6.5
	prompt.RequiresLineOfSight = false
	prompt.Parent = main
	prompt.Triggered:Connect(function(player)
		if not model.Parent then
			return
		end
		SoundConfig.play("Pickup", main)
		local position = main.Position
		model:Destroy()
		placed[def.id] = nil
		services.RoundService.addClue(def.id, player)
		-- she doesn't like you reading her things
		if rng:NextNumber() < 0.4 then
			for _, g in ipairs(services.GhostService.getGhosts()) do
				if g.state == "roam" and (g.pos - position).Magnitude < 70 then
					g.nextAction = 0
					g.nextAppear = math.min(g.nextAppear, os.clock() + 6)
				end
			end
		end
	end)
	model.Parent = folder
	-- a few UV footprints walking up to it
	local objectives = services.ObjectiveService
	if objectives and objectives.printsAround then
		pcall(objectives.printsAround, main.Position, 3)
	end
	return model
end

function ClueService.reset()
	folder:ClearAllChildren()
	placed = {}
	local spots = {}
	for _, spot in ipairs(CollectionService:GetTagged("ClueSpot")) do
		local name = spot:GetAttribute("Spot")
		if name and not spot:GetAttribute("Reserved") then
			spots[name] = spots[name] or {}
			table.insert(spots[name], spot)
		end
	end
	local used = {}
	for _, def in ipairs(ClueConfig.CLUES) do
		local options = {}
		for _, name in ipairs(def.spots) do
			if spots[name] and not used[name] then
				table.insert(options, name)
			end
		end
		if #options == 0 then
			warn("[Blackwood] no free spot for clue " .. def.id)
		else
			local name = options[rng:NextInteger(1, #options)]
			used[name] = true
			local list = spots[name]
			placed[def.id] = build(def, list[rng:NextInteger(1, #list)])
		end
	end
end

-- Dev: remove clues that were handed out by the dev panel.
function ClueService.removeFound()
	local state = services.RoundService.getState()
	local found = state and state:FindFirstChild("Clues")
	for id, model in pairs(placed) do
		if found and found:FindFirstChild(id) then
			model:Destroy()
			placed[id] = nil
		end
	end
end

function ClueService.where()
	local list = {}
	for id, model in pairs(placed) do
		if model.PrimaryPart then
			list[id] = model.PrimaryPart.Position
		end
	end
	return list
end

function ClueService.init(allServices)
	services = allServices
	folder = Workspace:FindFirstChild("Clues")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Clues"
		folder.Parent = Workspace
	end
end

return ClueService
