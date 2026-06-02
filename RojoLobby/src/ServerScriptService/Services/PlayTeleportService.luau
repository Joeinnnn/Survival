--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlayTeleportService = {}

local TELEPORT_PART_PATH = { "Lobby", "PlayTeleport" }
local TELEPORT_COOLDOWN_SECONDS = 1

local lastTeleportTime: { [Player]: number } = {}

local function getPlayTeleportPart(): BasePart?
	local current: Instance = Workspace

	for _, childName in TELEPORT_PART_PATH do
		local child = current:FindFirstChild(childName)
		if not child then
			return nil
		end

		current = child
	end

	if current:IsA("BasePart") then
		return current
	end

	return nil
end

local function teleportPlayer(player: Player)
	local now = os.clock()
	if lastTeleportTime[player] and now - lastTeleportTime[player] < TELEPORT_COOLDOWN_SECONDS then
		return
	end
	lastTeleportTime[player] = now

	local teleportPart = getPlayTeleportPart()
	if not teleportPart then
		warn("PlayTeleportService could not find Workspace.Lobby.PlayTeleport.")
		return
	end

	local character = player.Character
	if not character then
		return
	end

	character:PivotTo(teleportPart.CFrame + Vector3.new(0, 3, 0))
end

function PlayTeleportService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local playTeleportRemote = remotes:WaitForChild("PlayTeleport") :: RemoteEvent

	playTeleportRemote.OnServerEvent:Connect(function(player)
		teleportPlayer(player)
	end)
end

return PlayTeleportService
