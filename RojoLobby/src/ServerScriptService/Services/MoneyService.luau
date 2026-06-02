--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoneyConfig = require(ReplicatedStorage.Shared.Constants.Money)

local MoneyService = {}

local moneyStore = DataStoreService:GetDataStore(MoneyConfig.DATASTORE_NAME)
local balances: { [Player]: number } = {}
local dirty: { [Player]: boolean } = {}
local moneyRemote: RemoteEvent?

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function clampBalance(amount: number): number
	return math.clamp(math.floor(amount), 0, MoneyConfig.MAX_BALANCE)
end

local function getKey(player: Player): string
	return `player_{player.UserId}`
end

local function getMoneyValue(player: Player): IntValue?
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return nil
	end

	local credits = leaderstats:FindFirstChild(MoneyConfig.CURRENCY_NAME)
	if credits and credits:IsA("IntValue") then
		return credits
	end

	return nil
end

local function ensureLeaderstats(player: Player): IntValue
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local money = leaderstats:FindFirstChild("Money")
	if money and money:IsA("IntValue") then
		money.Name = MoneyConfig.CURRENCY_NAME
		return money
	end

	local credits = leaderstats:FindFirstChild(MoneyConfig.CURRENCY_NAME)
	if credits and credits:IsA("IntValue") then
		return credits
	end

	local moneyValue = Instance.new("IntValue")
	moneyValue.Name = MoneyConfig.CURRENCY_NAME
	moneyValue.Parent = leaderstats
	return moneyValue
end

local function publishBalance(player: Player, balance: number)
	local moneyValue = getMoneyValue(player)
	if moneyValue then
		moneyValue.Value = balance
	end

	if moneyRemote then
		moneyRemote:FireClient(player, balance)
	end
end

local function loadBalance(player: Player): number
	local success, result = pcall(function()
		return moneyStore:GetAsync(getKey(player))
	end)

	if success and type(result) == "number" then
		return clampBalance(result)
	end

	if not success then
		warn(`Failed to load money for {player.Name}: {result}`)
	end

	return MoneyConfig.STARTING_BALANCE
end

local function saveBalance(player: Player): boolean
	local balance = balances[player]
	if balance == nil then
		return true
	end

	local success, err = pcall(function()
		moneyStore:SetAsync(getKey(player), balance)
	end)

	if not success then
		warn(`Failed to save money for {player.Name}: {err}`)
		return false
	end

	dirty[player] = nil
	return true
end

local function setBalance(player: Player, amount: number, shouldSave: boolean?): number
	local balance = clampBalance(amount)
	balances[player] = balance
	dirty[player] = true
	publishBalance(player, balance)

	if shouldSave then
		saveBalance(player)
	end

	return balance
end

local function onPlayerAdded(player: Player)
	ensureLeaderstats(player)
	setBalance(player, loadBalance(player), false)
end

local function onPlayerRemoving(player: Player)
	saveBalance(player)
	balances[player] = nil
	dirty[player] = nil
end

function MoneyService.GetBalance(player: Player): number
	return balances[player] or MoneyConfig.STARTING_BALANCE
end

function MoneyService.SetBalance(player: Player, amount: number): number
	if not isFiniteNumber(amount) then
		return MoneyService.GetBalance(player)
	end

	return setBalance(player, amount, true)
end

function MoneyService.AddMoney(player: Player, amount: number): number
	if not isFiniteNumber(amount) or amount <= 0 then
		return MoneyService.GetBalance(player)
	end

	return setBalance(player, MoneyService.GetBalance(player) + amount, true)
end

MoneyService.AddCredits = MoneyService.AddMoney

function MoneyService.RemoveMoney(player: Player, amount: number): boolean
	if not isFiniteNumber(amount) then
		return false
	end

	if amount <= 0 then
		return true
	end

	local balance = MoneyService.GetBalance(player)
	if balance < amount then
		return false
	end

	setBalance(player, balance - amount, true)
	return true
end

MoneyService.SpendMoney = MoneyService.RemoveMoney
MoneyService.SpendCredits = MoneyService.RemoveMoney

function MoneyService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	moneyRemote = remotes:WaitForChild("Money") :: RemoteEvent

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	task.spawn(function()
		while true do
			task.wait(MoneyConfig.AUTOSAVE_INTERVAL)
			for player in dirty do
				saveBalance(player)
			end
		end
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			saveBalance(player)
		end
	end)
end

return MoneyService
