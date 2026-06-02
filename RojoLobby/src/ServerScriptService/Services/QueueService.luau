--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local QueueService = {}

local QUEUE_NAME = "Queue1"
local TOUCH_PART_NAMES = { "TeleportInside", "TeloportInside" }
local INSIDE_PART_NAME = "InsidePort"
local EXIT_PART_NAME = "exit"
local DISPLAY_PART_NAME = "DisplayPart"
local ROOM_NAME = "Room 1"
local COUNTDOWN_SECONDS = 15
local FULL_QUEUE_COUNTDOWN_WAIT = 1 / 3
local NORMAL_COUNTDOWN_WAIT = 1
local TELEPORT_EXIT_WAIT_SECONDS = 2
local MIN_PLAYERS = 1
local MAX_PLAYERS = 6

-- This must be the PlaceId for your Wave Arena place, not the experience/game/universe ID.
local WAVE_ARENA_PLACE_ID = 80580115731925
local TELEPORT_DEBUG_ENABLED = true

local queueRemote: RemoteEvent?
local queuedPlayers: { [Player]: Model } = {}
local teleportingPlayers: { [Player]: boolean } = {}
local touchDebounce: { [Player]: number } = {}
local queueOwner: Player?
local selectedMaxPlayers: number?
local countdownRemaining = COUNTDOWN_SECONDS
local countdownRunning = false
local countdownToken = 0

local function getQueueModel(): Model?
	local lobby = Workspace:FindFirstChild("Lobby")
	local queuesFolder = lobby and lobby:FindFirstChild("Queues")
	local queue = queuesFolder and queuesFolder:FindFirstChild(QUEUE_NAME)

	if queue and queue:IsA("Model") then
		return queue
	end

	return nil
end

local function getPart(queue: Model, partName: string): BasePart?
	local part = queue:FindFirstChild(partName, true)
	if part and part:IsA("BasePart") then
		return part
	end

	return nil
end

local function getTouchPart(queue: Model): BasePart?
	for _, partName in TOUCH_PART_NAMES do
		local part = getPart(queue, partName)
		if part then
			return part
		end
	end

	return nil
end

local function getDisplayLabel(queue: Model): TextLabel?
	local displayPart = getPart(queue, DISPLAY_PART_NAME)
	if not displayPart then
		return nil
	end

	local billboardGui = displayPart:FindFirstChildWhichIsA("BillboardGui", true)
	local label = displayPart:FindFirstChildWhichIsA("TextLabel", true)

	if billboardGui then
		billboardGui.Size = UDim2.fromOffset(220, 110)
		billboardGui.AlwaysOnTop = true
	end

	if label then
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromScale(0, 0)
		label.TextScaled = true
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
	end

	return label
end

local function getPlayerFromTouch(part: BasePart): Player?
	local character = part:FindFirstAncestorOfClass("Model")
	if not character then
		return nil
	end

	return Players:GetPlayerFromCharacter(character)
end

local function movePlayerToPart(player: Player, targetPart: BasePart)
	local character = player.Character
	if not character then
		return
	end

	character:PivotTo(targetPart.CFrame + Vector3.new(0, 3, 0))
end

local function getQueuedPlayerList(): { Player }
	local players: { Player } = {}

	for player in queuedPlayers do
		table.insert(players, player)
	end

	table.sort(players, function(a, b)
		return a.UserId < b.UserId
	end)

	return players
end

local function getQueueCount(): number
	local count = 0

	for _ in queuedPlayers do
		count += 1
	end

	return count
end

local function updateDisplay(queue: Model?)
	if not queue then
		queue = getQueueModel()
	end

	if not queue then
		return
	end

	local label = getDisplayLabel(queue)
	if not label then
		return
	end

	if selectedMaxPlayers then
		label.Text = `{ROOM_NAME}\n{getQueueCount()}/{selectedMaxPlayers}\n{countdownRemaining}s`
	elseif queueOwner then
		label.Text = `{ROOM_NAME}\nChoosing...`
	else
		label.Text = ROOM_NAME
	end
end

local function fireQueuePlayers(action: string, payload: any?)
	for _, player in getQueuedPlayerList() do
		if queueRemote then
			queueRemote:FireClient(player, action, payload)
		end
	end
end

local function getPlayerDebugList(players: { Player }): string
	local names = {}

	for _, player in players do
		table.insert(names, `{player.Name}({player.UserId})`)
	end

	return table.concat(names, ", ")
end

local function debugTeleport(message: string, players: { Player }?)
	if not TELEPORT_DEBUG_ENABLED then
		return
	end

	local formattedMessage = `[QueueTeleportDebug] {message}`
	warn(formattedMessage)

	if not queueRemote then
		return
	end

	if players then
		for _, player in players do
			queueRemote:FireClient(player, "TeleportDebug", formattedMessage)
		end
	else
		fireQueuePlayers("TeleportDebug", formattedMessage)
	end
end

local function hideQueueGuis(player: Player)
	if queueRemote then
		queueRemote:FireClient(player, "HideLeave")
		queueRemote:FireClient(player, "HidePlayerAmount")
	end
end

local function resetQueue(queue: Model?)
	countdownToken += 1
	countdownRunning = false
	countdownRemaining = COUNTDOWN_SECONDS
	selectedMaxPlayers = nil
	queueOwner = nil
	updateDisplay(queue)
end

local function appointQueueOwner()
	if queueOwner and queuedPlayers[queueOwner] then
		return
	end

	queueOwner = getQueuedPlayerList()[1]
	if queueOwner and not selectedMaxPlayers and queueRemote then
		queueRemote:FireClient(queueOwner, "ShowPlayerAmount")
	end
end

local function teleportQueuedPlayers(queue: Model)
	local playersToTeleport = getQueuedPlayerList()
	if #playersToTeleport == 0 then
		debugTeleport("Teleport cancelled: no players were queued.")
		resetQueue(queue)
		return
	end

	if WAVE_ARENA_PLACE_ID == 0 then
		debugTeleport("Teleport cancelled: WAVE_ARENA_PLACE_ID is still 0.", playersToTeleport)
		return
	end

	debugTeleport(
		`Starting teleport. CurrentPlaceId={game.PlaceId}, TargetPlaceId={WAVE_ARENA_PLACE_ID}, JobId={game.JobId}, Players={#playersToTeleport}, PlayerList={getPlayerDebugList(playersToTeleport)}`,
		playersToTeleport
	)

	if game.PlaceId == WAVE_ARENA_PLACE_ID then
		debugTeleport("Warning: TargetPlaceId is the same as the current lobby place id. This usually means the script is pointing at the lobby instead of Wave Arena.", playersToTeleport)
	end

	fireQueuePlayers("HideLeave", nil)
	fireQueuePlayers("HidePlayerAmount", nil)

	local exitPart = getPart(queue, EXIT_PART_NAME)
	if not exitPart then
		debugTeleport(`Could not find {QUEUE_NAME}.{EXIT_PART_NAME}. Players will teleport without being moved out first.`, playersToTeleport)
	end

	for _, player in playersToTeleport do
		teleportingPlayers[player] = true
		queuedPlayers[player] = nil

		if exitPart then
			movePlayerToPart(player, exitPart)
		end
	end

	debugTeleport(`Players removed from queue and moved to exit. Waiting {TELEPORT_EXIT_WAIT_SECONDS}s before teleport.`, playersToTeleport)
	resetQueue(queue)
	task.wait(TELEPORT_EXIT_WAIT_SECONDS)

	local success, err = pcall(function()
		local teleportOptions = Instance.new("TeleportOptions")
		teleportOptions.ShouldReserveServer = true

		debugTeleport("Calling TeleportService:TeleportAsync with ShouldReserveServer=true.", playersToTeleport)
		TeleportService:TeleportAsync(WAVE_ARENA_PLACE_ID, playersToTeleport, teleportOptions)
	end)

	if not success then
		debugTeleport(`TeleportAsync threw an error: {err}`, playersToTeleport)
		for _, player in playersToTeleport do
			teleportingPlayers[player] = nil
		end
	else
		debugTeleport("TeleportAsync call finished without throwing an immediate error.", playersToTeleport)
	end
end

local function startCountdown(queue: Model)
	if countdownRunning or not selectedMaxPlayers then
		return
	end

	countdownToken += 1
	local token = countdownToken
	countdownRunning = true
	countdownRemaining = COUNTDOWN_SECONDS

	task.spawn(function()
		while token == countdownToken and selectedMaxPlayers and getQueueCount() > 0 and countdownRemaining > 0 do
			updateDisplay(queue)
			local waitTime = if getQueueCount() >= selectedMaxPlayers then FULL_QUEUE_COUNTDOWN_WAIT else NORMAL_COUNTDOWN_WAIT
			task.wait(waitTime)

			if token ~= countdownToken or not selectedMaxPlayers or getQueueCount() <= 0 then
				break
			end

			countdownRemaining = math.max(0, countdownRemaining - 1)
			updateDisplay(queue)
		end

		if token ~= countdownToken then
			return
		end

		countdownRunning = false

		if selectedMaxPlayers and getQueueCount() > 0 then
			teleportQueuedPlayers(queue)
		else
			resetQueue(queue)
		end
	end)
end

local function enterQueue(player: Player, queue: Model)
	if queuedPlayers[player] or teleportingPlayers[player] then
		return
	end

	local now = os.clock()
	if touchDebounce[player] and now - touchDebounce[player] < 1 then
		return
	end
	touchDebounce[player] = now

	if selectedMaxPlayers and getQueueCount() >= selectedMaxPlayers then
		return
	end

	if queueOwner and not selectedMaxPlayers then
		return
	end

	local insidePart = getPart(queue, INSIDE_PART_NAME)
	if not insidePart then
		warn(`QueueService could not find {QUEUE_NAME}.{INSIDE_PART_NAME}.`)
		return
	end

	queuedPlayers[player] = queue
	movePlayerToPart(player, insidePart)
	appointQueueOwner()
	updateDisplay(queue)

	if queueRemote then
		queueRemote:FireClient(player, "ShowLeave")
		if player == queueOwner and not selectedMaxPlayers then
			queueRemote:FireClient(player, "ShowPlayerAmount")
		else
			queueRemote:FireClient(player, "HidePlayerAmount")
		end
	end
end

local function leaveQueue(player: Player)
	local queue = queuedPlayers[player]
	if not queue then
		return
	end

	local exitPart = getPart(queue, EXIT_PART_NAME)
	if not exitPart then
		warn(`QueueService could not find {QUEUE_NAME}.{EXIT_PART_NAME}.`)
		return
	end

	queuedPlayers[player] = nil
	movePlayerToPart(player, exitPart)

	hideQueueGuis(player)

	if getQueueCount() == 0 then
		resetQueue(queue)
		return
	end

	appointQueueOwner()
	updateDisplay(queue)
end

local function selectMaxPlayers(player: Player, amount: number)
	local queue = queuedPlayers[player]
	if not queue or player ~= queueOwner or selectedMaxPlayers then
		return
	end

	selectedMaxPlayers = math.clamp(math.floor(amount), MIN_PLAYERS, MAX_PLAYERS)
	countdownRemaining = COUNTDOWN_SECONDS

	if queueRemote then
		queueRemote:FireClient(player, "HidePlayerAmount")
	end

	updateDisplay(queue)
	startCountdown(queue)
end

function QueueService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	queueRemote = remotes:WaitForChild("Queue") :: RemoteEvent

	queueRemote.OnServerEvent:Connect(function(player, action: string, value: any?)
		if action == "LeaveQueue" then
			leaveQueue(player)
		elseif action == "SelectMaxPlayers" and typeof(value) == "number" then
			selectMaxPlayers(player, value)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local queue = queuedPlayers[player]
		queuedPlayers[player] = nil
		teleportingPlayers[player] = nil
		touchDebounce[player] = nil

		if queue then
			if getQueueCount() == 0 then
				resetQueue(queue)
			else
				appointQueueOwner()
				updateDisplay(queue)
			end
		end
	end)

	TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId)
		teleportingPlayers[player] = nil
		debugTeleport(
			`TeleportInitFailed for {player.Name}({player.UserId}). Result={teleportResult}, PlaceId={placeId}, Error={errorMessage}`,
			{ player }
		)
	end)

	local queue = getQueueModel()
	if not queue then
		warn("QueueService could not find Workspace.Lobby.Queues.Queue1.")
		return
	end

	updateDisplay(queue)

	local touchPart = getTouchPart(queue)
	if not touchPart then
		warn("QueueService could not find Queue1.TeleportInside or Queue1.TeloportInside.")
		return
	end

	touchPart.Touched:Connect(function(hit)
		local player = getPlayerFromTouch(hit)
		if player then
			enterQueue(player, queue)
		end
	end)
end

return QueueService
