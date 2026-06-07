--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Constants.DailyReward)
local MoneyService = require(script.Parent.MoneyService)

type RewardProfile = {
	firstJoinUnix: number,
	day1Claimed: boolean,
	day1ClaimSessionId: string?,
}

type ClaimResult = {
	success: boolean,
	message: string,
	claimed: boolean,
	canClaimDay1: boolean,
	reward: number,
}

local DailyRewardService = {}

local rewardStore = DataStoreService:GetDataStore(DailyRewardConfig.DATASTORE_NAME)
local profiles: { [Player]: RewardProfile } = {}
local claimLocks: { [Player]: boolean } = {}
local dailyRewardRemote: RemoteFunction?

local function getKey(player: Player): string
	return `player_{player.UserId}`
end

local function normalizeProfile(value: any, now: number): RewardProfile
	if type(value) == "table" then
		local firstJoinUnix = value.firstJoinUnix
		local day1Claimed = value.day1Claimed

		if type(firstJoinUnix) == "number" then
			return {
				firstJoinUnix = firstJoinUnix,
				day1Claimed = day1Claimed == true,
				day1ClaimSessionId = if type(value.day1ClaimSessionId) == "string" then value.day1ClaimSessionId else nil,
			}
		end
	end

	return {
		firstJoinUnix = now,
		day1Claimed = false,
	}
end

local function isDayOne(profile: RewardProfile, now: number): boolean
	return now - profile.firstJoinUnix <= DailyRewardConfig.DAY_ONE_WINDOW_SECONDS
end

local function makeResult(profile: RewardProfile, message: string, success: boolean?): ClaimResult
	local canClaimDay1 = not profile.day1Claimed and isDayOne(profile, os.time())

	return {
		success = success == true,
		message = message,
		claimed = profile.day1Claimed,
		canClaimDay1 = canClaimDay1,
		reward = DailyRewardConfig.DAY_ONE_REWARD,
	}
end

local function saveProfile(player: Player, profile: RewardProfile)
	local success, err = pcall(function()
		rewardStore:SetAsync(getKey(player), profile)
	end)

	if not success then
		warn(`Failed to save daily rewards for {player.Name}: {err}`)
	end
end

local function loadProfile(player: Player): RewardProfile
	local now = os.time()
	local success, result = pcall(function()
		return rewardStore:GetAsync(getKey(player))
	end)

	if not success then
		warn(`Failed to load daily rewards for {player.Name}: {result}`)
	end

	local profile = normalizeProfile(if success then result else nil, now)
	if success and result == nil then
		saveProfile(player, profile)
	end

	return profile
end

local function getProfile(player: Player): RewardProfile
	local profile = profiles[player]
	if profile then
		return profile
	end

	profile = loadProfile(player)
	profiles[player] = profile
	return profile
end

local function claimDayOne(player: Player): ClaimResult
	if claimLocks[player] then
		return makeResult(getProfile(player), "Claim already in progress.")
	end

	claimLocks[player] = true

	local now = os.time()
	local updatedProfile: RewardProfile?
	local claimSessionId = `{game.JobId}_{player.UserId}_{now}_{math.random(1, 1000000)}`

	local success, result = pcall(function()
		return rewardStore:UpdateAsync(getKey(player), function(value)
			local profile = normalizeProfile(value, now)
			updatedProfile = profile

			if profile.day1Claimed or not isDayOne(profile, now) then
				return profile
			end

			profile.day1Claimed = true
			profile.day1ClaimSessionId = claimSessionId
			updatedProfile = profile
			return profile
		end)
	end)

	claimLocks[player] = nil

	if success then
		local profile = normalizeProfile(result, now)
		profiles[player] = profile

		if profile.day1ClaimSessionId == claimSessionId then
			MoneyService.AddCredits(player, DailyRewardConfig.DAY_ONE_REWARD)
			return makeResult(profile, "You have claimed 3,000 credits!", true)
		end

		if profile.day1Claimed then
			return makeResult(profile, "Day 1 reward already claimed.")
		end

		return makeResult(profile, "Day 1 reward is no longer available.")
	end

	warn(`Failed to claim daily reward for {player.Name}: {result}`)

	local profile = updatedProfile or getProfile(player)
	return makeResult(profile, "Could not claim reward. Please try again.")
end

local function onPlayerAdded(player: Player)
	profiles[player] = loadProfile(player)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile then
		saveProfile(player, profile)
	end

	profiles[player] = nil
	claimLocks[player] = nil
end

function DailyRewardService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	dailyRewardRemote = remotes:WaitForChild("DailyReward") :: RemoteFunction

	dailyRewardRemote.OnServerInvoke = function(player: Player, action: string?)
		if action == "ClaimDay1" then
			return claimDayOne(player)
		end

		return makeResult(getProfile(player), "")
	end

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			local profile = profiles[player]
			if profile then
				saveProfile(player, profile)
			end
		end
	end)
end

return DailyRewardService
