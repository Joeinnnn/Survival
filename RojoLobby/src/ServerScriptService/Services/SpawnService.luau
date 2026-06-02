--!strict

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SpawnService = {}

local WORLD_SPAWN_NAME = "Worldspawn"

local function teleportToWorldSpawn(character: Model)
	local spawnPart = Workspace:FindFirstChild(WORLD_SPAWN_NAME)
	if not spawnPart or not spawnPart:IsA("BasePart") then
		warn(`SpawnService could not find Workspace.{WORLD_SPAWN_NAME}.`)
		return
	end

	character:PivotTo(spawnPart.CFrame + Vector3.new(0, 3, 0))
end

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.wait()
		teleportToWorldSpawn(character)
	end)

	if player.Character then
		teleportToWorldSpawn(player.Character)
	end
end

function SpawnService.init()
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	Players.PlayerAdded:Connect(setupPlayer)
end

return SpawnService
