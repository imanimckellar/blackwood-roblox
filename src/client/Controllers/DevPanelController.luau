-- StarterPlayer > StarterPlayerScripts > Client > Controllers > DevPanelController
-- Test buttons, ONLY inside Roblox Studio (the server marks Workspace with DevTools = true and
-- creates the DevAction remote only there). P shows / hides the panel.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Remotes"))

local player = Players.LocalPlayer

local DevPanelController = {}

local ACTIONS = {
	{ "match", "Start a solo hunt now" }, { "lobby", "Back to the manor" },
	{ "hunt", "Mother hunts me" }, { "bind", "Seal a ghost by me" }, { "hollow", "Hollow Man watches" },
	{ "watch", "A ghost watches me" }, { "behind", "Ghost behind me" }, { "manifest", "Ghost manifests" },
	{ "girl", "The Girl appears" }, { "haunt", "Haunting event" },
	{ "fuses", "Give me 3 fuses" }, { "power", "Restore the power" }, { "seal", "Complete the seal" },
	{ "code", "Tell me the safe code" }, { "safe", "Open the safe" }, { "ammo", "Seal + salt ammo" },
	{ "clues", "Give 6 clues" }, { "captives", "Free all captives" },
	{ "doll", "Give me the doll" }, { "win", "Win the night" }, { "night", "Start a new night" },
	{ "sanity", "Sanity to 20" }, { "refill", "Refill everything" }, { "god", "God mode on/off" },
}
local PLACES = {
	"Van", "Lobby", "Flat 304", "Basement", "Coal cellar", "Roof", "Hart house", "Hart cellar",
	"Blackwood house", "Ash house", "Miller house", "Church", "Cemetery", "Crypt", "Store", "Park", "Woods",
}

local function button(parent, label, order, onClick)
	local b = Instance.new("TextButton")
	b.Name = label
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 24)
	b.BackgroundColor3 = Color3.fromRGB(34, 34, 38)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 13
	b.TextColor3 = Color3.fromRGB(230, 230, 230)
	b.Text = label
	b.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 3)
	c.Parent = b
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function column(parent, title, x)
	local f = Instance.new("ScrollingFrame")
	f.Name = title
	f.Position = UDim2.fromOffset(x, 34)
	f.Size = UDim2.new(0, 170, 1, -44)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ScrollBarThickness = 4
	f.CanvasSize = UDim2.new()
	f.AutomaticCanvasSize = Enum.AutomaticSize.Y
	f.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = f
	return f
end

function DevPanelController.init() end

function DevPanelController.start()
	if not RunService:IsStudio() then
		return
	end
	for _ = 1, 40 do
		if Workspace:GetAttribute("DevTools") then
			break
		end
		task.wait(0.25)
	end
	if not Workspace:GetAttribute("DevTools") then
		return
	end
	local remote = Remotes.getFolder():WaitForChild(Remotes.DEV_EVENT, 10)
	if not remote then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Enabled = false
	local back = Instance.new("TextButton")
	back.Name = "Panel"
	back.Text = ""
	back.AutoButtonColor = false
	back.Modal = true
	-- under the Roblox top bar, as tall as the screen allows (the columns scroll)
	back.Position = UDim2.fromOffset(16, 8)
	back.Size = UDim2.new(0, 380, 1, -16)
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(380, 520)
	cap.Parent = back
	back.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
	back.BackgroundTransparency = 0.1
	back.BorderSizePixel = 0
	back.Parent = gui
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(12, 6)
	title.Size = UDim2.new(1, -24, 0, 24)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextColor3 = Color3.fromRGB(255, 200, 120)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "DEV PANEL (Studio only)   P to close"
	title.Parent = back
	local left = column(back, "Actions", 12)
	local right = column(back, "Teleport", 198)
	for i, a in ipairs(ACTIONS) do
		button(left, a[2], i, function()
			remote:FireServer(a[1])
		end)
	end
	for i, place in ipairs(PLACES) do
		button(right, "Go to " .. place, i, function()
			remote:FireServer("tp", place)
		end)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.P and not processed then
			gui.Enabled = not gui.Enabled
		end
	end)
end

return DevPanelController
