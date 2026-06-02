--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashConfig = require(ReplicatedStorage.Shared.Constants.Dash)
local DashUtil = require(ReplicatedStorage.Shared.DashUtil)

local DashService = {}

local lastDashAt: { [Player]: number } = {}
local dashRemote: RemoteEvent

local function isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function tryDash(player: Player, requestedDirection: Vector3): boolean
	local character = player.Character
	if not character then
		return false
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local now = os.clock()
	local lastDash = lastDashAt[player]
	if lastDash and now - lastDash < DashConfig.COOLDOWN then
		return false
	end

	local direction = DashUtil.sanitizeDirection(requestedDirection)
	if not direction then
		direction = DashUtil.getDirection(character)
	end

	if not direction or direction.Magnitude < 0.1 then
		return false
	end

	lastDashAt[player] = now
	dashRemote:FireClient(player, direction.X, direction.Y, direction.Z, DashConfig.SPEED, DashConfig.DURATION)
	return true
end

function DashService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	dashRemote = remotes:WaitForChild("Dash") :: RemoteEvent

	dashRemote.OnServerEvent:Connect(function(player: Player, dirX: unknown, dirZ: unknown)
		if not isFiniteNumber(dirX) or not isFiniteNumber(dirZ) then
			return
		end

		tryDash(player, Vector3.new(dirX :: number, 0, dirZ :: number))
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastDashAt[player] = nil
	end)
end

return DashService
