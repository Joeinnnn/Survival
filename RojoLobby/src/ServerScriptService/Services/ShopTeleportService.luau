--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShopTeleportService = {}

local TELEPORT_PART_PATH = { "Lobby", "Alley", "Booth", "Ring", "ShopTeleport" }
local RING_FOLDER_PATH = { "Lobby", "Alley", "Booth", "Ring" }
local TELEPORT_COOLDOWN_SECONDS = 1
local RING_CHECK_INTERVAL_SECONDS = 0.25
local RING_HEIGHT_TOLERANCE = 10

local shopTeleportRemote: RemoteEvent?
local lastTeleportTime: { [Player]: number } = {}
local playersInRing: { [Player]: boolean } = {}

local function getShopTeleportPart(): BasePart?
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

local function getRingFolder(): Instance?
	local current: Instance = Workspace

	for _, childName in RING_FOLDER_PATH do
		local child = current:FindFirstChild(childName)
		if not child then
			return nil
		end

		current = child
	end

	return current
end

local function getRingCenterAndRadius(): (Vector3?, number)
	local ringFolder = getRingFolder()
	if not ringFolder then
		return nil, 0
	end

	local ringParts: { BasePart } = {}
	for _, descendant in ringFolder:GetChildren() do
		if descendant:IsA("BasePart") and descendant.Name == "Ring" then
			table.insert(ringParts, descendant)
		end
	end

	if #ringParts == 0 then
		return nil, 0
	end

	local center = Vector3.zero
	for _, part in ringParts do
		center += part.Position
	end
	center /= #ringParts

	local radius = 0
	for _, part in ringParts do
		local horizontalDistance = (Vector3.new(part.Position.X, 0, part.Position.Z) - Vector3.new(center.X, 0, center.Z)).Magnitude
		local partRadius = math.max(part.Size.X, part.Size.Z) * 0.5
		radius = math.max(radius, horizontalDistance + partRadius)
	end

	return center, radius
end

local function isPlayerInsideRing(player: Player): boolean
	local center, radius = getRingCenterAndRadius()
	if not center or radius <= 0 then
		return false
	end

	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return false
	end

	if math.abs(rootPart.Position.Y - center.Y) > RING_HEIGHT_TOLERANCE then
		return false
	end

	local horizontalDistance = (
		Vector3.new(rootPart.Position.X, 0, rootPart.Position.Z) - Vector3.new(center.X, 0, center.Z)
	).Magnitude

	return horizontalDistance <= radius
end

local function teleportPlayer(player: Player)
	local now = os.clock()
	if lastTeleportTime[player] and now - lastTeleportTime[player] < TELEPORT_COOLDOWN_SECONDS then
		return
	end
	lastTeleportTime[player] = now

	local teleportPart = getShopTeleportPart()
	if not teleportPart then
		warn("ShopTeleportService could not find Workspace.Lobby.Alley.Booth.Ring.ShopTeleport.")
		return
	end

	local character = player.Character
	if not character then
		return
	end

	character:PivotTo(teleportPart.CFrame + Vector3.new(0, 3, 0))
end

local function updatePlayerRingState(player: Player)
	local isInside = isPlayerInsideRing(player)
	local wasInside = playersInRing[player] == true

	if isInside == wasInside then
		return
	end

	playersInRing[player] = if isInside then true else nil

	if not shopTeleportRemote then
		return
	end

	if isInside then
		shopTeleportRemote:FireClient(player, "ShowShopPopup")
	else
		shopTeleportRemote:FireClient(player, "HideShopPopup")
	end
end

local function startRingMonitor()
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				updatePlayerRingState(player)
			end

			task.wait(RING_CHECK_INTERVAL_SECONDS)
		end
	end)
end

function ShopTeleportService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	shopTeleportRemote = remotes:WaitForChild("ShopTeleport") :: RemoteEvent

	shopTeleportRemote.OnServerEvent:Connect(function(player, action: string?)
		if action == nil or action == "TeleportToShop" then
			teleportPlayer(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		playersInRing[player] = nil
		lastTeleportTime[player] = nil
	end)

	RunService.Heartbeat:Wait()
	startRingMonitor()
end

return ShopTeleportService
