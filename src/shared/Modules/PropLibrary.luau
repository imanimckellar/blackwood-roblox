-- ReplicatedStorage > Modules > PropLibrary
-- Places the Blender furniture (PropConfig) in the world.
--   PropLibrary.place("Bed", cframe, parent [, options]) -> Model
-- cframe = the middle of the prop's footprint on the floor; the prop faces cframe.LookVector.
-- Meshes come from ReplicatedStorage > Assets > Props (the imported ApartmentProps.fbx).
-- Without them, each prop is a single block of the right size so the game still works.
-- options: { collide = false } (no collision at all), { anchored = false } (loose props)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PropConfig = require(script.Parent:WaitForChild("PropConfig"))

local PropLibrary = {}

local DETAIL = { Brass = true, Metal = true, Bulb = true, Stain = true, Eyes = true, Glass = true, Screen = true, Plastic = true }
local NO_COLLIDE_PROPS = { CeilingBulb = true, Doll = true, FloorLamp = true }

local byProp = {}
for _, mesh in ipairs(PropConfig.MESHES) do
	byProp[mesh.prop] = byProp[mesh.prop] or {}
	table.insert(byProp[mesh.prop], mesh)
end

local rot = PropConfig.MESH_ROTATION or Vector3.zero
local ROTATION = CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))

local sourceCache = {}
local function findSource(name)
	if sourceCache[name] ~= nil then
		return sourceCache[name] or nil
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Props")
	local found = folder and folder:FindFirstChild(name, true)
	if found and not found:IsA("BasePart") then
		found = found:FindFirstChildWhichIsA("BasePart", true)
	end
	sourceCache[name] = found or false
	return found
end

function PropLibrary.has(name)
	return byProp[name] ~= nil
end

function PropLibrary.size(name)
	local p = PropConfig.PROPS[name]
	return p and p.size or Vector3.one
end

function PropLibrary.meshesAvailable()
	local first = PropConfig.MESHES[1]
	return first ~= nil and findSource(first.name) ~= nil
end

local function style(part, materialName)
	local m = PropConfig.MATERIALS[materialName]
	if m then
		part.Material = m.material
		part.Color = m.color
		part.Transparency = m.transparency or 0
	end
	part.CastShadow = materialName ~= "Bulb" and materialName ~= "Glass"
end

function PropLibrary.place(name, cframe, parent, options)
	options = options or {}
	local meshes = byProp[name]
	if not meshes then
		warn("[PropLibrary] unknown prop " .. tostring(name))
		return nil
	end
	local model = Instance.new("Model")
	model.Name = name
	local anchored = options.anchored ~= false
	local collideAll = options.collide ~= false and not NO_COLLIDE_PROPS[name]

	if PropLibrary.meshesAvailable() then
		local biggest, biggestVolume = nil, -1
		for _, mesh in ipairs(meshes) do
			local source = findSource(mesh.name)
			if source then
				local part = source:Clone()
				for _, child in ipairs(part:GetChildren()) do
					if child:IsA("JointInstance") or child:IsA("Constraint") or child:IsA("SurfaceAppearance") then
						child:Destroy()
					end
				end
				if part:IsA("MeshPart") then
					part.TextureID = ""
				end
				part.Name = mesh.name
				part.Size = mesh.size
				part.CFrame = cframe * CFrame.new(mesh.center) * ROTATION
				part.Anchored = anchored
				style(part, mesh.material)
				local volume = mesh.size.X * mesh.size.Y * mesh.size.Z
				local solid = collideAll and not DETAIL[mesh.material] and math.min(mesh.size.X, mesh.size.Y, mesh.size.Z) > 0.3
				part.CanCollide = solid
				part.CanTouch = false
				part.CanQuery = solid
				if volume > biggestVolume and not DETAIL[mesh.material] then
					biggest, biggestVolume = part, volume
				end
				part.Parent = model
			end
		end
		model.PrimaryPart = biggest or model:FindFirstChildWhichIsA("BasePart")
		if not anchored and model.PrimaryPart then
			for _, part in ipairs(model:GetChildren()) do
				if part:IsA("BasePart") and part ~= model.PrimaryPart then
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = model.PrimaryPart
					weld.Part1 = part
					weld.Parent = part
				end
			end
		end
	else
		-- stand-in: one block with the prop's main colour
		local info = PropConfig.PROPS[name]
		local main = meshes[1]
		for _, mesh in ipairs(meshes) do
			if not DETAIL[mesh.material] then
				main = mesh
				break
			end
		end
		local block = Instance.new("Part")
		block.Name = name
		block.Size = info.size
		block.CFrame = cframe * CFrame.new(info.center)
		block.Anchored = anchored
		block.CanCollide = collideAll
		block.CanTouch = false
		block.TopSurface = Enum.SurfaceType.Smooth
		block.BottomSurface = Enum.SurfaceType.Smooth
		style(block, main.material)
		if main.material == "Bulb" then
			block.Material = Enum.Material.Neon
		end
		block.Parent = model
		model.PrimaryPart = block
	end
	model:SetAttribute("Prop", name)
	model.WorldPivot = cframe
	model.Parent = parent
	return model
end

-- The prop's mesh parts of one material (e.g. the glowing "Bulb" of a CeilingBulb).
function PropLibrary.partsOf(model, materialName)
	local list = {}
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") and (part.Name:sub(-#materialName - 1) == "_" .. materialName or (part.Name == model.Name and #model:GetChildren() == 1)) then
			table.insert(list, part)
		end
	end
	return list
end

return PropLibrary
