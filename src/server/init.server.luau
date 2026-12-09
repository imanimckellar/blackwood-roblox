-- ServerScriptService > Server  (the ONLY server Script)
-- Creates the remotes, loads every service, then starts them in two phases:
--   init()  - runs for every service first (wiring, building the map)
--   start() - runs after ALL inits are done (loops, event connections)

local Net = require(script:WaitForChild("Net"))
Net.create()

local services = {}
for _, module in ipairs(script:WaitForChild("Services"):GetChildren()) do
	if module:IsA("ModuleScript") then
		services[module.Name] = require(module)
	end
end

for name, service in pairs(services) do
	if type(service.init) == "function" then
		local ok, err = pcall(service.init, services)
		if not ok then
			warn("[Blackwood] " .. name .. ".init failed: " .. tostring(err))
		end
	end
end

for _, service in pairs(services) do
	if type(service.start) == "function" then
		task.spawn(service.start)
	end
end

print("[Blackwood] Server started")
