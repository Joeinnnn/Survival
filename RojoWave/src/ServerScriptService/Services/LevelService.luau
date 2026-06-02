--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LevelConfig = require(ReplicatedStorage.Shared.Constants.Level)

local LevelService = {}

local levelStore = DataStoreService:GetDataStore(LevelConfig.DATASTORE_NAME)
local levels: { [Player]: number } = {}
local xpByPlayer: { [Player]: number } = {}
local dirty: { [Player]: boolean } = {}
local levelRemote: RemoteEvent?

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function clampLevel(level: number): number
	return math.clamp(math.floor(level), LevelConfig.STARTING_LEVEL, LevelConfig.MAX_LEVEL)
end

local function clampXP(xp: number): number
	return math.max(math.floor(xp), 0)
end

local function getXPRequired(level: number): number
	return LevelConfig.XP_BASE_REQUIREMENT + ((level - LevelConfig.STARTING_LEVEL) * LevelConfig.XP_REQUIREMENT_GROWTH)
end

local function getKey(player: Player): string
	return `player_{player.UserId}`
end

local function ensureLeaderstats(player: Player): IntValue
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local level = leaderstats:FindFirstChild(LevelConfig.STAT_NAME)
	if level and level:IsA("IntValue") then
		return level
	end

	local levelValue = Instance.new("IntValue")
	levelValue.Name = LevelConfig.STAT_NAME
	levelValue.Parent = leaderstats
	return levelValue
end

local function getLevelValue(player: Player): IntValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return nil
	end

	local level = leaderstats:FindFirstChild(LevelConfig.STAT_NAME)
	if level and level:IsA("IntValue") then
		return level
	end

	return nil
end

local function publishLevel(player: Player, level: number)
	local xp = xpByPlayer[player] or LevelConfig.STARTING_XP
	local xpRequired = getXPRequired(level)

	local levelValue = getLevelValue(player)
	if levelValue then
		levelValue.Value = level
	end

	player:SetAttribute("LevelXP", xp)
	player:SetAttribute("LevelXPRequired", xpRequired)

	if levelRemote then
		levelRemote:FireClient(player, {
			level = level,
			xp = xp,
			xpRequired = xpRequired,
		})
	end
end

local function loadProgress(player: Player): (number, number)
	local success, result = pcall(function()
		return levelStore:GetAsync(getKey(player))
	end)

	if success and type(result) == "number" then
		return clampLevel(result), LevelConfig.STARTING_XP
	end

	if success and type(result) == "table" then
		local level = result.level
		local xp = result.xp
		if type(level) == "number" and type(xp) == "number" then
			return clampLevel(level), clampXP(xp)
		end
	end

	if not success then
		warn(`Failed to load level for {player.Name}: {result}`)
	end

	return LevelConfig.STARTING_LEVEL, LevelConfig.STARTING_XP
end

local function saveLevel(player: Player): boolean
	local level = levels[player]
	if level == nil then
		return true
	end

	local xp = xpByPlayer[player] or LevelConfig.STARTING_XP

	local success, err = pcall(function()
		levelStore:SetAsync(getKey(player), {
			level = level,
			xp = xp,
		})
	end)

	if not success then
		warn(`Failed to save level for {player.Name}: {err}`)
		return false
	end

	dirty[player] = nil
	return true
end

local function setLevel(player: Player, level: number, shouldSave: boolean?): number
	local nextLevel = clampLevel(level)
	levels[player] = nextLevel
	xpByPlayer[player] = xpByPlayer[player] or LevelConfig.STARTING_XP
	dirty[player] = true
	publishLevel(player, nextLevel)

	if shouldSave then
		saveLevel(player)
	end

	return nextLevel
end

local function onPlayerAdded(player: Player)
	ensureLeaderstats(player)
	local level, xp = loadProgress(player)
	levels[player] = level
	xpByPlayer[player] = xp
	dirty[player] = true
	publishLevel(player, level)
end

local function onPlayerRemoving(player: Player)
	saveLevel(player)
	levels[player] = nil
	xpByPlayer[player] = nil
	dirty[player] = nil
end

function LevelService.GetLevel(player: Player): number
	return levels[player] or LevelConfig.STARTING_LEVEL
end

function LevelService.GetXP(player: Player): number
	return xpByPlayer[player] or LevelConfig.STARTING_XP
end

function LevelService.GetXPRequired(player: Player): number
	return getXPRequired(LevelService.GetLevel(player))
end

function LevelService.SetLevel(player: Player, level: number): number
	if not isFiniteNumber(level) then
		return LevelService.GetLevel(player)
	end

	return setLevel(player, level, true)
end

function LevelService.AddLevels(player: Player, amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return LevelService.GetLevel(player)
	end

	xpByPlayer[player] = LevelConfig.STARTING_XP
	return setLevel(player, LevelService.GetLevel(player) + amount, true)
end

function LevelService.AddXP(player: Player, amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return LevelService.GetXP(player)
	end

	local level = LevelService.GetLevel(player)
	local xp = LevelService.GetXP(player) + math.floor(amount)

	while level < LevelConfig.MAX_LEVEL do
		local xpRequired = getXPRequired(level)
		if xp < xpRequired then
			break
		end

		xp -= xpRequired
		level += 1
	end

	if level >= LevelConfig.MAX_LEVEL then
		level = LevelConfig.MAX_LEVEL
		xp = 0
	end

	levels[player] = level
	xpByPlayer[player] = clampXP(xp)
	dirty[player] = true
	publishLevel(player, level)
	saveLevel(player)

	return xpByPlayer[player]
end

function LevelService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	levelRemote = remotes:WaitForChild("Level") :: RemoteEvent

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	task.spawn(function()
		while true do
			task.wait(LevelConfig.AUTOSAVE_INTERVAL)
			for player in dirty do
				saveLevel(player)
			end
		end
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			saveLevel(player)
		end
	end)
end

return LevelService
