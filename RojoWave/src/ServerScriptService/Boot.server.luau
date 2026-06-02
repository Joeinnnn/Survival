local Services = script.Parent.Services

local INIT_ORDER = {
	"MoneyService",
	"LevelService",
	"ZombieService",
}

local serviceModules: { [string]: ModuleScript } = {}
for _, child in Services:GetChildren() do
	if child:IsA("ModuleScript") then
		serviceModules[child.Name] = child
	end
end

for _, serviceName in INIT_ORDER do
	local module = serviceModules[serviceName]
	if module then
		local service = require(module)
		if type(service.init) == "function" then
			service.init()
		end
	end
end

print("Wave arena server started!")
