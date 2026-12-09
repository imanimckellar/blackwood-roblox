-- ServerScriptService > Server > Net
-- Creates every RemoteEvent from the shared list. Nothing else may create remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("Modules")
local Remotes = require(Modules:WaitForChild("Remotes"))
local GameConfig = require(Modules:WaitForChild("GameConfig"))

local Net = {}

function Net.create()
	local old = ReplicatedStorage:FindFirstChild("Remotes")
	if old then
		old:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "Remotes"

	for _, name in ipairs(Remotes.EVENTS) do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in ipairs(Remotes.UNRELIABLE or {}) do
		local ok, remote = pcall(Instance.new, "UnreliableRemoteEvent")
		if not ok then
			remote = Instance.new("RemoteEvent")
		end
		remote.Name = name
		remote.Parent = folder
	end

	if RunService:IsStudio() and GameConfig.DEV_TOOLS_IN_STUDIO then
		local dev = Instance.new("RemoteEvent")
		dev.Name = Remotes.DEV_EVENT
		dev.Parent = folder
	end

	folder.Parent = ReplicatedStorage
end

function Net.get(name)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	return folder and folder:FindFirstChild(name)
end

return Net
