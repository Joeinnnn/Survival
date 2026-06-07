--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local QueueService = {}

local TOUCH_PART_NAMES = { "TeleportInside", "TeloportInside" }
local INSIDE_PART_NAME = "InsidePort"
local EXIT_PART_NAME = "exit"
local DISPLAY_PART_NAME = "DisplayPart"
local COUNTDOWN_SECONDS = 15
local FULL_QUEUE_COUNTDOWN_WAIT = 1 / 3
local NORMAL_COUNTDOWN_WAIT = 1
local TELEPORT_EXIT_WAIT_SECONDS = 2
local MIN_PLAYERS = 1
local MAX_PLAYERS = 6

-- This must be the PlaceId for your Wave Arena place, not the experience/game/universe ID.
local WAVE_ARENA_PLACE_ID = 80580115731925
local TELEPORT_DEBUG_ENABLED = true

type QueueState = {
	model: Model,
	displayName: string,
	queuedPlayers: { [Player]: boolean },
	queueOwner: Player?,
	selectedMaxPlayers: number?,
	countdownRemaining: number,
	countdownRunning: boolean,
	countdownToken: number,
	touchConnection: RBXScriptConnection?,
}

local queueRemote: RemoteEvent?
local queueStatesByModel: { [Model]: QueueState } = {}
local queuedStateByPlayer: { [Player]: QueueState } = {}
local teleportingPlayers: { [Player]: boolean } = {}
local touchDebounce: { [Player]: number } = {}

local function getQueuesFolder(): Instance?
	local lobby = Workspace:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("Queues")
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

local function getQueueNumber(queue: Model): number?
	local numberText = queue.Name:match("^Queue(%d+)$")
	return if numberText then tonumber(numberText) else nil
end

local function getDisplayName(queue: Model): string
	local queueNumber = getQueueNumber(queue)
	return if queueNumber then `Room {queueNumber}` else queue.Name
end

local function getQueuedPlayerList(state: QueueState): { Player }
	local players: { Player } = {}

	for player in state.queuedPlayers do
		table.insert(players, player)
	end

	table.sort(players, function(a, b)
		return a.UserId < b.UserId
	end)

	return players
end

local function getQueueCount(state: QueueState): number
	local count = 0

	for _ in state.queuedPlayers do
		count += 1
	end

	return count
end

local function updateDisplay(state: QueueState)
	local label = getDisplayLabel(state.model)
	if not label then
		return
	end

	if state.selectedMaxPlayers then
		label.Text = `{state.displayName}\n{getQueueCount(state)}/{state.selectedMaxPlayers}\n{state.countdownRemaining}s`
	elseif state.queueOwner then
		label.Text = `{state.displayName}\nChoosing...`
	else
		label.Text = state.displayName
	end
end

local function fireQueuePlayers(state: QueueState, action: string, payload: any?)
	for _, player in getQueuedPlayerList(state) do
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

local function debugTeleport(state: QueueState?, message: string, players: { Player }?)
	if not TELEPORT_DEBUG_ENABLED then
		return
	end

	local prefix = if state then `[QueueTeleportDebug:{state.model.Name}]` else "[QueueTeleportDebug]"
	local formattedMessage = `{prefix} {message}`
	warn(formattedMessage)

	if not queueRemote then
		return
	end

	if players then
		for _, player in players do
			queueRemote:FireClient(player, "TeleportDebug", formattedMessage)
		end
	elseif state then
		fireQueuePlayers(state, "TeleportDebug", formattedMessage)
	end
end

local function hideQueueGuis(player: Player)
	if queueRemote then
		queueRemote:FireClient(player, "HideLeave")
		queueRemote:FireClient(player, "HidePlayerAmount")
	end
end

local function resetQueue(state: QueueState)
	state.countdownToken += 1
	state.countdownRunning = false
	state.countdownRemaining = COUNTDOWN_SECONDS
	state.selectedMaxPlayers = nil
	state.queueOwner = nil
	updateDisplay(state)
end

local function appointQueueOwner(state: QueueState)
	if state.queueOwner and state.queuedPlayers[state.queueOwner] then
		return
	end

	state.queueOwner = getQueuedPlayerList(state)[1]
	if state.queueOwner and not state.selectedMaxPlayers and queueRemote then
		queueRemote:FireClient(state.queueOwner, "ShowPlayerAmount")
	end
end

local function teleportQueuedPlayers(state: QueueState)
	local playersToTeleport = getQueuedPlayerList(state)
	if #playersToTeleport == 0 then
		debugTeleport(state, "Teleport cancelled: no players were queued.")
		resetQueue(state)
		return
	end

	if WAVE_ARENA_PLACE_ID == 0 then
		debugTeleport(state, "Teleport cancelled: WAVE_ARENA_PLACE_ID is still 0.", playersToTeleport)
		return
	end

	debugTeleport(
		state,
		`Starting teleport. CurrentPlaceId={game.PlaceId}, TargetPlaceId={WAVE_ARENA_PLACE_ID}, JobId={game.JobId}, Players={#playersToTeleport}, PlayerList={getPlayerDebugList(playersToTeleport)}`,
		playersToTeleport
	)

	if game.PlaceId == WAVE_ARENA_PLACE_ID then
		debugTeleport(state, "Warning: TargetPlaceId is the same as the current lobby place id. This usually means the script is pointing at the lobby instead of Wave Arena.", playersToTeleport)
	end

	fireQueuePlayers(state, "HideLeave", nil)
	fireQueuePlayers(state, "HidePlayerAmount", nil)

	local exitPart = getPart(state.model, EXIT_PART_NAME)
	if not exitPart then
		debugTeleport(state, `Could not find {state.model.Name}.{EXIT_PART_NAME}. Players will teleport without being moved out first.`, playersToTeleport)
	end

	for _, player in playersToTeleport do
		teleportingPlayers[player] = true
		state.queuedPlayers[player] = nil
		queuedStateByPlayer[player] = nil

		if exitPart then
			movePlayerToPart(player, exitPart)
		end
	end

	debugTeleport(state, `Players removed from queue and moved to exit. Waiting {TELEPORT_EXIT_WAIT_SECONDS}s before teleport.`, playersToTeleport)
	resetQueue(state)
	task.wait(TELEPORT_EXIT_WAIT_SECONDS)

	local success, err = pcall(function()
		local teleportOptions = Instance.new("TeleportOptions")
		teleportOptions.ShouldReserveServer = true

		debugTeleport(state, "Calling TeleportService:TeleportAsync with ShouldReserveServer=true.", playersToTeleport)
		TeleportService:TeleportAsync(WAVE_ARENA_PLACE_ID, playersToTeleport, teleportOptions)
	end)

	if not success then
		debugTeleport(state, `TeleportAsync threw an error: {err}`, playersToTeleport)
		for _, player in playersToTeleport do
			teleportingPlayers[player] = nil
		end
	else
		debugTeleport(state, "TeleportAsync call finished without throwing an immediate error.", playersToTeleport)
	end
end

local function startCountdown(state: QueueState)
	if state.countdownRunning or not state.selectedMaxPlayers then
		return
	end

	state.countdownToken += 1
	local token = state.countdownToken
	state.countdownRunning = true
	state.countdownRemaining = COUNTDOWN_SECONDS

	task.spawn(function()
		while token == state.countdownToken and state.selectedMaxPlayers and getQueueCount(state) > 0 and state.countdownRemaining > 0 do
			updateDisplay(state)
			local waitTime = if getQueueCount(state) >= state.selectedMaxPlayers then FULL_QUEUE_COUNTDOWN_WAIT else NORMAL_COUNTDOWN_WAIT
			task.wait(waitTime)

			if token ~= state.countdownToken or not state.selectedMaxPlayers or getQueueCount(state) <= 0 then
				break
			end

			state.countdownRemaining = math.max(0, state.countdownRemaining - 1)
			updateDisplay(state)
		end

		if token ~= state.countdownToken then
			return
		end

		state.countdownRunning = false

		if state.selectedMaxPlayers and getQueueCount(state) > 0 then
			teleportQueuedPlayers(state)
		else
			resetQueue(state)
		end
	end)
end

local function enterQueue(player: Player, state: QueueState)
	if queuedStateByPlayer[player] or teleportingPlayers[player] then
		return
	end

	local now = os.clock()
	if touchDebounce[player] and now - touchDebounce[player] < 1 then
		return
	end
	touchDebounce[player] = now

	if state.selectedMaxPlayers and getQueueCount(state) >= state.selectedMaxPlayers then
		return
	end

	if state.queueOwner and not state.selectedMaxPlayers then
		return
	end

	local insidePart = getPart(state.model, INSIDE_PART_NAME)
	if not insidePart then
		warn(`QueueService could not find {state.model.Name}.{INSIDE_PART_NAME}.`)
		return
	end

	state.queuedPlayers[player] = true
	queuedStateByPlayer[player] = state
	movePlayerToPart(player, insidePart)
	appointQueueOwner(state)
	updateDisplay(state)

	if queueRemote then
		queueRemote:FireClient(player, "ShowLeave")
		if player == state.queueOwner and not state.selectedMaxPlayers then
			queueRemote:FireClient(player, "ShowPlayerAmount")
		else
			queueRemote:FireClient(player, "HidePlayerAmount")
		end
	end
end

local function leaveQueue(player: Player)
	local state = queuedStateByPlayer[player]
	if not state then
		return
	end

	local exitPart = getPart(state.model, EXIT_PART_NAME)
	if not exitPart then
		warn(`QueueService could not find {state.model.Name}.{EXIT_PART_NAME}.`)
		return
	end

	state.queuedPlayers[player] = nil
	queuedStateByPlayer[player] = nil
	movePlayerToPart(player, exitPart)

	hideQueueGuis(player)

	if getQueueCount(state) == 0 then
		resetQueue(state)
		return
	end

	appointQueueOwner(state)
	updateDisplay(state)
end

local function selectMaxPlayers(player: Player, amount: number)
	local state = queuedStateByPlayer[player]
	if not state or player ~= state.queueOwner or state.selectedMaxPlayers then
		return
	end

	state.selectedMaxPlayers = math.clamp(math.floor(amount), MIN_PLAYERS, MAX_PLAYERS)
	state.countdownRemaining = COUNTDOWN_SECONDS

	if queueRemote then
		queueRemote:FireClient(player, "HidePlayerAmount")
	end

	updateDisplay(state)
	startCountdown(state)
end

local function createRoom(player: Player, config: any)
	local maxPlayers = MIN_PLAYERS

	if typeof(config) == "table" and typeof(config.maxPlayers) == "number" then
		maxPlayers = config.maxPlayers
	elseif typeof(config) == "number" then
		maxPlayers = config
	end

	selectMaxPlayers(player, maxPlayers)
end

local function createQueueState(queue: Model): QueueState
	return {
		model = queue,
		displayName = getDisplayName(queue),
		queuedPlayers = {},
		queueOwner = nil,
		selectedMaxPlayers = nil,
		countdownRemaining = COUNTDOWN_SECONDS,
		countdownRunning = false,
		countdownToken = 0,
		touchConnection = nil,
	}
end

local function setupQueue(queue: Model)
	if queueStatesByModel[queue] then
		return
	end

	local state = createQueueState(queue)
	queueStatesByModel[queue] = state
	updateDisplay(state)

	local touchPart = getTouchPart(queue)
	if not touchPart then
		warn(`QueueService could not find {queue.Name}.TeleportInside or {queue.Name}.TeloportInside.`)
		return
	end

	state.touchConnection = touchPart.Touched:Connect(function(hit)
		local player = getPlayerFromTouch(hit)
		if player then
			enterQueue(player, state)
		end
	end)
end

local function setupExistingQueues()
	local queuesFolder = getQueuesFolder()
	if not queuesFolder then
		warn("QueueService could not find Workspace.Lobby.Queues.")
		return nil
	end

	local queues = {}
	for _, child in queuesFolder:GetChildren() do
		if child:IsA("Model") then
			table.insert(queues, child)
		end
	end

	table.sort(queues, function(a: Model, b: Model)
		local aNumber = getQueueNumber(a)
		local bNumber = getQueueNumber(b)

		if aNumber and bNumber then
			return aNumber < bNumber
		end

		return a.Name < b.Name
	end)

	for _, queue in queues do
		setupQueue(queue)
	end

	if #queues == 0 then
		warn("QueueService could not find any queue models inside Workspace.Lobby.Queues.")
	end

	return queuesFolder
end

function QueueService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	queueRemote = remotes:WaitForChild("Queue") :: RemoteEvent

	queueRemote.OnServerEvent:Connect(function(player, action: string, value: any?)
		if action == "LeaveQueue" then
			leaveQueue(player)
		elseif action == "SelectMaxPlayers" and typeof(value) == "number" then
			selectMaxPlayers(player, value)
		elseif action == "CreateRoom" then
			createRoom(player, value)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local state = queuedStateByPlayer[player]
		if state then
			state.queuedPlayers[player] = nil
			if getQueueCount(state) == 0 then
				resetQueue(state)
			else
				appointQueueOwner(state)
				updateDisplay(state)
			end
		end

		queuedStateByPlayer[player] = nil
		teleportingPlayers[player] = nil
		touchDebounce[player] = nil
	end)

	TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId)
		teleportingPlayers[player] = nil
		debugTeleport(
			nil,
			`TeleportInitFailed for {player.Name}({player.UserId}). Result={teleportResult}, PlaceId={placeId}, Error={errorMessage}`,
			{ player }
		)
	end)

	local queuesFolder = setupExistingQueues()
	if queuesFolder then
		queuesFolder.ChildAdded:Connect(function(child)
			if child:IsA("Model") then
				setupQueue(child)
			end
		end)
	end
end

return QueueService
