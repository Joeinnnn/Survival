--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MoneyConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"):WaitForChild("Money"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local creditsText: TextLabel | TextButton?

local function findCreditsText(): TextLabel | TextButton?
	local currencyGui = playerGui:WaitForChild("Currency", 15)
	if not currencyGui then
		warn("CurrencyCreditsController could not find PlayerGui.Currency.")
		return nil
	end

	local credits = currencyGui:FindFirstChild("Credits", true)
	if credits and (credits:IsA("TextLabel") or credits:IsA("TextButton")) then
		return credits
	end

	warn("CurrencyCreditsController could not find a TextLabel/TextButton named Credits inside PlayerGui.Currency.")
	return nil
end

local function formatCredits(amount: number): string
	local formatted = tostring(math.floor(amount))
	local left, num, right = formatted:match("^([^%d]*%d)(%d*)(.-)$")

	if not left then
		return "0"
	end

	return left .. num:reverse():gsub("(%d%d%d)", "%1,"):reverse() .. right
end

local function setBalance(balance: number)
	if not creditsText or not creditsText.Parent then
		creditsText = findCreditsText()
	end

	if not creditsText then
		return
	end

	creditsText.Text = formatCredits(balance)
end

task.spawn(function()
	local leaderstats = player:WaitForChild("leaderstats", 15)
	if not leaderstats then
		warn("CurrencyCreditsController could not find player.leaderstats.")
		return
	end

	local credits = leaderstats:WaitForChild(MoneyConfig.CURRENCY_NAME, 15)
	if not credits or not credits:IsA("IntValue") then
		warn(`CurrencyCreditsController could not find leaderstats.{MoneyConfig.CURRENCY_NAME} IntValue.`)
		return
	end

	setBalance(credits.Value)
	credits:GetPropertyChangedSignal("Value"):Connect(function()
		setBalance(credits.Value)
	end)
end)

local moneyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Money") :: RemoteEvent
moneyRemote.OnClientEvent:Connect(setBalance)
