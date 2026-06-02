--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MovementConfig = require(ReplicatedStorage.Shared.Constants.Movement)

local MovementService = {}

local function applyWalkSpeed(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.WalkSpeed = MovementConfig.WALK_SPEED
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(applyWalkSpeed)
	if player.Character then
		applyWalkSpeed(player.Character)
	end
end

function MovementService.init()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
end

return MovementService
