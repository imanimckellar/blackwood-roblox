-- StarterPlayer > StarterPlayerScripts > Client > Controllers > PreloadController
-- Downloads the Blender meshes (ghosts, the revolver and flashlight, the props), every sound and the
-- captives' animations while you walk around the manor, so nothing pops in, plays silent or
-- stands frozen the first time it shows up in the hunt. A small line in the corner shows progress.

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local GameConfig = require(Modules:WaitForChild("GameConfig"))
local SoundConfig = require(Modules:WaitForChild("SoundConfig"))

local player = Players.LocalPlayer

local PreloadController = {}

local done = false
local progress = 0

local CONTENT_CLASSES = { "MeshPart", "SpecialMesh", "Decal", "Texture", "SurfaceAppearance", "Sound", "Animation" }

local function isContent(inst)
	for _, class in ipairs(CONTENT_CLASSES) do
		if inst:IsA(class) then
			return true
		end
	end
	return false
end

local function gather()
	local list = {}
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if assets then
		for _, d in ipairs(assets:GetDescendants()) do
			if isContent(d) then
				table.insert(list, d)
			end
		end
	end
	-- every sound id (made here, never played)
	local seen = {}
	for _, def in pairs(SoundConfig.SOUNDS) do
		for _, id in ipairs(def.ids) do
			if id ~= "" and not seen[id] then
				seen[id] = true
				local s = Instance.new("Sound")
				s.SoundId = id
				table.insert(list, s)
			end
		end
	end
	-- the captives' animations
	for _, rig in pairs(GameConfig.CAPTIVE_ANIMS) do
		for _, id in pairs(rig) do
			if not seen[id] then
				seen[id] = true
				local a = Instance.new("Animation")
				a.AnimationId = id
				table.insert(list, a)
			end
		end
	end
	return list
end

function PreloadController.isDone()
	return done
end

function PreloadController.progress()
	return progress
end

function PreloadController.init() end

function PreloadController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BlackwoodPreload"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 3
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.new(0, 24, 1, -16)
	label.Size = UDim2.fromOffset(360, 18)
	label.Font = Enum.Font.Oswald
	label.TextSize = 14
	label.TextColor3 = Color3.fromRGB(190, 176, 150)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = "Preparing the night..."
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	local list = gather()
	local total = math.max(1, #list)
	local finished = 0
	local failed = 0
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(list, function(_, status)
			finished = finished + 1
			if status ~= Enum.AssetFetchStatus.Success then
				failed = failed + 1
			end
			progress = finished / total
			label.Text = string.format("Preparing the night... %d%%", math.floor(progress * 100 + 0.5))
		end)
	end)
	if not ok then
		warn("[Blackwood] preload: " .. tostring(err))
	elseif failed > 0 then
		warn(string.format("[Blackwood] preload: %d of %d assets didn't load (check Output for their ids)", failed, total))
	end
	done = true
	progress = 1
	label.Text = "Ready."
	task.wait(1.5)
	local tw = TweenService:Create(label, TweenInfo.new(1), { TextTransparency = 1 })
	tw:Play()
	tw.Completed:Wait()
	gui:Destroy()
end

return PreloadController
