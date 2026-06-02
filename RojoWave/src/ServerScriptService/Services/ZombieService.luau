--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local MoneyService = require(script.Parent.MoneyService)
local LevelService = require(script.Parent.LevelService)

local ZombieService = {}

-- Adjust zombie settings here.
local ZOMBIE_TEMPLATE_NAME = "Zombie"
local ZOMBIE_SPAWN_FOLDER_NAME = "ZombieSpawn"
local ROOFTOP_FOLDER_NAME = "Rooftop"
local ZOMBIE_SPAWN_PART_NAMES = { "Spawn1", "Spawn2" }

local ZOMBIE_HEALTH = 100
local HEALTH_INCREASE_PER_WAVE = 8
local ZOMBIE_WALK_SPEED = 12
local DAMAGE_PER_HIT = 10
local DAMAGE_INCREASE_PER_WAVE = 1
local ATTACK_RANGE = 4
local ATTACK_COOLDOWN = 1
local CHASE_UPDATE_INTERVAL = 0.2

local STARTING_ZOMBIES = 3
local EXTRA_ZOMBIES_PER_WAVE = 2
local MAX_ZOMBIES_PER_WAVE = 35
local TIME_BETWEEN_WAVES = 5
local SKIP_UNLOCK_REMAINING_PERCENT = 0.1

local CREDIT_REWARD = 25
local XP_REWARD = 25

type ZombieData = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	damage: number,
	lastDamager: Player?,
	lastAttackTimes: { [Humanoid]: number },
}

local currentWave = 0
local aliveZombies = 0
local totalZombiesThisWave = 0
local waveInProgress = false
local waveIsSpawning = false
local isIntermission = false
local waveWasSkipped = false
local skipVotes: { [Player]: boolean } = {}
local autoSkipVotes: { [Player]: boolean } = {}
local activeZombies: { [Model]: boolean } = {}
local nextSpawnPartIndex = 1
local waveFinishedBindable = Instance.new("BindableEvent")
local waveRemote: RemoteEvent?

local function getRequiredVotes(): number
	return math.max(1, math.ceil(#Players:GetPlayers() / 2))
end

local function countVotes(votes: { [Player]: boolean }): number
	local count = 0
	for player, voted in votes do
		if voted and player.Parent == Players then
			count += 1
		end
	end

	return count
end

local function publishWaveState()
	local skipVoteCount = countVotes(skipVotes)
	local autoSkipVoteCount = countVotes(autoSkipVotes)
	local requiredVotes = getRequiredVotes()
	local skipUnlocked = waveInProgress
		and not waveIsSpawning
		and totalZombiesThisWave > 0
		and aliveZombies > 0
		and aliveZombies <= math.max(1, math.ceil(totalZombiesThisWave * SKIP_UNLOCK_REMAINING_PERCENT))

	Workspace:SetAttribute("CurrentWave", currentWave)
	Workspace:SetAttribute("ZombiesRemaining", aliveZombies)
	Workspace:SetAttribute("ZombiesTotal", totalZombiesThisWave)
	Workspace:SetAttribute("WaveIntermission", isIntermission)
	Workspace:SetAttribute("WaveSkipUnlocked", skipUnlocked)
	Workspace:SetAttribute("SkipVotes", skipVoteCount)
	Workspace:SetAttribute("SkipVotesRequired", requiredVotes)
	Workspace:SetAttribute("AutoSkipVotes", autoSkipVoteCount)
	Workspace:SetAttribute("AutoSkipEnabled", autoSkipVoteCount >= requiredVotes)

	if waveRemote then
		waveRemote:FireAllClients({
			currentWave = currentWave,
			zombiesRemaining = aliveZombies,
			zombiesTotal = totalZombiesThisWave,
			isIntermission = isIntermission,
			skipUnlocked = skipUnlocked,
			skipVotes = skipVoteCount,
			requiredVotes = requiredVotes,
			autoSkipVotes = autoSkipVoteCount,
			autoSkipEnabled = autoSkipVoteCount >= requiredVotes,
		})
	end
end

local function canSkipCurrentWave(): boolean
	return waveInProgress
		and not waveIsSpawning
		and totalZombiesThisWave > 0
		and aliveZombies > 0
		and aliveZombies <= math.max(1, math.ceil(totalZombiesThisWave * SKIP_UNLOCK_REMAINING_PERCENT))
end

local function clearSkipVotes()
	table.clear(skipVotes)
end

local function removePlayerVotes(player: Player)
	skipVotes[player] = nil
	autoSkipVotes[player] = nil
	publishWaveState()
end

local function skipCurrentWave()
	if not canSkipCurrentWave() then
		return
	end

	waveInProgress = false
	waveWasSkipped = true
	table.clear(activeZombies)
	aliveZombies = 0
	clearSkipVotes()
	publishWaveState()
	waveFinishedBindable:Fire()
end

local function getCharacterRoot(character: Model): BasePart?
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function getAliveHumanoid(character: Model): Humanoid?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end

	return nil
end

local function getNearestPlayer(root: BasePart): (Player?, Humanoid?, BasePart?)
	local nearestPlayer: Player? = nil
	local nearestHumanoid: Humanoid? = nil
	local nearestRoot: BasePart? = nil
	local nearestDistance = math.huge

	for _, player in Players:GetPlayers() do
		local character = player.Character
		if not character then
			continue
		end

		local humanoid = getAliveHumanoid(character)
		local characterRoot = getCharacterRoot(character)
		if not humanoid or not characterRoot then
			continue
		end

		local distance = (characterRoot.Position - root.Position).Magnitude
		if distance < nearestDistance then
			nearestPlayer = player
			nearestHumanoid = humanoid
			nearestRoot = characterRoot
			nearestDistance = distance
		end
	end

	return nearestPlayer, nearestHumanoid, nearestRoot
end

local function getPlayerFromCreatorTag(humanoid: Humanoid): Player?
	local creator = humanoid:FindFirstChild("creator")
	if creator and creator:IsA("ObjectValue") and creator.Value and creator.Value:IsA("Player") then
		return creator.Value
	end

	return nil
end

local function awardKill(zombie: ZombieData)
	local killer = getPlayerFromCreatorTag(zombie.humanoid) or zombie.lastDamager
	if not killer or not killer.Parent then
		return
	end

	MoneyService.AddCredits(killer, CREDIT_REWARD)
	LevelService.AddXP(killer, XP_REWARD)
end

local function damageTarget(zombie: ZombieData, targetHumanoid: Humanoid, targetPlayer: Player)
	local now = os.clock()
	local lastAttackTime = zombie.lastAttackTimes[targetHumanoid] or 0
	if now - lastAttackTime < ATTACK_COOLDOWN then
		return
	end

	zombie.lastAttackTimes[targetHumanoid] = now
	targetHumanoid:TakeDamage(zombie.damage)
end

local function runZombie(zombie: ZombieData)
	task.spawn(function()
		while zombie.model.Parent and zombie.humanoid.Health > 0 do
			local targetPlayer, targetHumanoid, targetRoot = getNearestPlayer(zombie.root)
			if targetPlayer and targetHumanoid and targetRoot then
				zombie.humanoid:MoveTo(targetRoot.Position)

				local distance = (targetRoot.Position - zombie.root.Position).Magnitude
				if distance <= ATTACK_RANGE then
					damageTarget(zombie, targetHumanoid, targetPlayer)
				end
			end

			task.wait(CHASE_UPDATE_INTERVAL)
		end
	end)
end

local function getWaveZombieCount(wave: number): number
	return math.min(STARTING_ZOMBIES + ((wave - 1) * EXTRA_ZOMBIES_PER_WAVE), MAX_ZOMBIES_PER_WAVE)
end

local function getWaveHealth(wave: number): number
	return ZOMBIE_HEALTH + ((wave - 1) * HEALTH_INCREASE_PER_WAVE)
end

local function getWaveDamage(wave: number): number
	return DAMAGE_PER_HIT + ((wave - 1) * DAMAGE_INCREASE_PER_WAVE)
end

local function setupZombie(model: Model, wave: number)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")

	if not humanoid or not root or not root:IsA("BasePart") then
		warn(`Zombie "{model.Name}" needs a Humanoid and HumanoidRootPart.`)
		return
	end

	model.PrimaryPart = root
	local health = getWaveHealth(wave)
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.WalkSpeed = ZOMBIE_WALK_SPEED
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	local zombie: ZombieData = {
		model = model,
		humanoid = humanoid,
		root = root,
		damage = getWaveDamage(wave),
		lastDamager = nil,
		lastAttackTimes = {},
	}

	local previousHealth = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < previousHealth then
			local nearestPlayer = getNearestPlayer(root)
			zombie.lastDamager = nearestPlayer
		end

		previousHealth = health
	end)

	humanoid.Died:Connect(function()
		awardKill(zombie)
		local countedForCurrentWave = activeZombies[model] == true
		activeZombies[model] = nil

		if not countedForCurrentWave then
			task.delay(5, function()
				if model.Parent then
					model:Destroy()
				end
			end)
			return
		end

		aliveZombies = math.max(aliveZombies - 1, 0)
		publishWaveState()

		if canSkipCurrentWave() and countVotes(autoSkipVotes) >= getRequiredVotes() then
			skipCurrentWave()
			return
		end

		if waveInProgress and not waveIsSpawning and aliveZombies <= 0 then
			waveInProgress = false
			waveFinishedBindable:Fire()
		end

		task.delay(5, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end)

	runZombie(zombie)
end

local function getSpawnParts(): { BasePart }
	local rooftop = Workspace:WaitForChild(ROOFTOP_FOLDER_NAME, 30)
	if not rooftop then
		return {}
	end

	local spawnFolder = rooftop:WaitForChild(ZOMBIE_SPAWN_FOLDER_NAME, 30)
	if not spawnFolder then
		return {}
	end

	local spawnParts = {}
	for _, spawnPartName in ZOMBIE_SPAWN_PART_NAMES do
		local spawnPart = spawnFolder:WaitForChild(spawnPartName, 30)
		if spawnPart and spawnPart:IsA("BasePart") then
			table.insert(spawnParts, spawnPart)
		end
	end

	return spawnParts
end

local function spawnZombie(template: Model, spawnParts: { BasePart }, wave: number)
	local spawnPart = spawnParts[nextSpawnPartIndex]
	nextSpawnPartIndex = (nextSpawnPartIndex % #spawnParts) + 1

	local zombie = template:Clone()
	zombie.Name = `{ZOMBIE_TEMPLATE_NAME}_Wave{wave}`
	zombie:PivotTo(spawnPart.CFrame)
	zombie.Parent = Workspace
	activeZombies[zombie] = true
	aliveZombies += 1
	setupZombie(zombie, wave)
end

local function startWave(template: Model, spawnParts: { BasePart }, wave: number)
	currentWave = wave
	aliveZombies = 0
	totalZombiesThisWave = getWaveZombieCount(wave)
	waveInProgress = true
	waveIsSpawning = true
	isIntermission = false
	waveWasSkipped = false
	clearSkipVotes()
	table.clear(activeZombies)
	nextSpawnPartIndex = 1

	publishWaveState()

	for _ = 1, totalZombiesThisWave do
		spawnZombie(template, spawnParts, wave)
		publishWaveState()
		task.wait(0.2)
	end

	waveIsSpawning = false
	publishWaveState()
	if canSkipCurrentWave() and countVotes(autoSkipVotes) >= getRequiredVotes() then
		skipCurrentWave()
		return
	end

	if aliveZombies <= 0 then
		waveInProgress = false
		waveFinishedBindable:Fire()
	end
end

local function runIntermission()
	isIntermission = true
	clearSkipVotes()
	publishWaveState()

	local endsAt = os.clock() + TIME_BETWEEN_WAVES
	Workspace:SetAttribute("NextWaveStartsAt", Workspace:GetServerTimeNow() + TIME_BETWEEN_WAVES)

	while os.clock() < endsAt do
		task.wait(0.1)
	end

	isIntermission = false
	clearSkipVotes()
	Workspace:SetAttribute("NextWaveStartsAt", nil)
	publishWaveState()
end

local function runWaves(template: Model, spawnParts: { BasePart })
	task.spawn(function()
		local nextWave = 1

		while template.Parent do
			startWave(template, spawnParts, nextWave)
			publishWaveState()

			waveFinishedBindable.Event:Wait()
			publishWaveState()

			nextWave += 1
			if not waveWasSkipped then
				runIntermission()
			end
		end
	end)
end

function ZombieService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	waveRemote = remotes:WaitForChild("Wave") :: RemoteEvent

	waveRemote.OnServerEvent:Connect(function(player, action: string, value: boolean?)
		if action == "VoteSkip" then
			if not canSkipCurrentWave() then
				return
			end

			skipVotes[player] = true
			if countVotes(skipVotes) >= getRequiredVotes() then
				skipCurrentWave()
				return
			end

			publishWaveState()
		elseif action == "SetAutoSkip" then
			autoSkipVotes[player] = value == true
			if canSkipCurrentWave() and countVotes(autoSkipVotes) >= getRequiredVotes() then
				skipCurrentWave()
				return
			end

			publishWaveState()
		end
	end)

	Players.PlayerRemoving:Connect(removePlayerVotes)
	Players.PlayerAdded:Connect(function()
		publishWaveState()
	end)

	local template = ServerStorage:FindFirstChild(ZOMBIE_TEMPLATE_NAME)
	if not template or not template:IsA("Model") then
		warn(`Could not find ServerStorage.{ZOMBIE_TEMPLATE_NAME}. ZombieService did not start.`)
		return
	end

	local spawnParts = getSpawnParts()
	if #spawnParts == 0 then
		warn(`Could not find Spawn1 or Spawn2 in Workspace.{ROOFTOP_FOLDER_NAME}.{ZOMBIE_SPAWN_FOLDER_NAME}. ZombieService did not start.`)
		return
	end

	runWaves(template, spawnParts)
end

return ZombieService
