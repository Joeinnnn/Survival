--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local WeaponConfig = require(ReplicatedStorage.Shared.Constants.Weapon)

local WeaponController = {}

local ACTION_RELOAD = "SurvivalRNG_ReloadRifle"
local player = Players.LocalPlayer
local mouse = player:GetMouse()

local weaponRemote: RemoteEvent
local equipped = false
local reloading = false
local firing = false
local ammo = WeaponConfig.MAGAZINE_SIZE
local reserve = WeaponConfig.RESERVE_AMMO
local holdTrack: AnimationTrack?

local function getHumanoid(): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end

	return character:FindFirstChildOfClass("Humanoid")
end

local function loadAnimation(animationId: string, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	if animationId == "" then
		return nil
	end

	local humanoid = getHumanoid()
	if not humanoid then
		return nil
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = animationId

	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = looped
	return track
end

local function stopHoldAnimation()
	if holdTrack then
		holdTrack:Stop(0.15)
		holdTrack:Destroy()
		holdTrack = nil
	end
end

local function playHoldAnimation()
	stopHoldAnimation()
	holdTrack = loadAnimation(WeaponConfig.ANIMATION_IDS.Hold, Enum.AnimationPriority.Action, true)
	if holdTrack then
		holdTrack:Play(0.15)
	end
end

local function playOneShotAnimation(animationId: string)
	local track = loadAnimation(animationId, Enum.AnimationPriority.Action2, false)
	if not track then
		return
	end

	track:Play(0.05)
	track.Ended:Once(function()
		track:Destroy()
	end)
end

local function requestReload()
	if equipped and not reloading and ammo < WeaponConfig.MAGAZINE_SIZE and reserve > 0 then
		weaponRemote:FireServer("Reload")
	end
end

local function requestShot()
	if not equipped or reloading or ammo <= 0 then
		if equipped and ammo <= 0 then
			requestReload()
		end
		return
	end

	weaponRemote:FireServer("Shoot", mouse.Hit.Position)
	playOneShotAnimation(WeaponConfig.ANIMATION_IDS.Fire)
end

local function fireLoop()
	while firing do
		requestShot()
		task.wait(1 / WeaponConfig.FIRE_RATE)
	end
end

local function onReloadAction(_actionName: string, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end

	requestReload()
	return Enum.ContextActionResult.Sink
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	if firing then
		return
	end

	firing = true
	task.spawn(fireLoop)
end

local function onInputEnded(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		firing = false
	end
end

local function drawTracer(origin: Vector3, hitPosition: Vector3)
	local distance = (hitPosition - origin).Magnitude
	if distance <= 0 then
		return
	end

	local tracer = Instance.new("Part")
	tracer.Name = "BulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 226, 120)
	tracer.Size = Vector3.new(0.05, 0.05, distance)
	tracer.CFrame = CFrame.lookAt(origin, hitPosition) * CFrame.new(0, 0, -distance / 2)
	tracer.Parent = workspace

	task.delay(0.05, function()
		tracer:Destroy()
	end)
end

local function onServerEvent(action: string, ...)
	if action == "Equipped" then
		ammo, reserve = ...
		equipped = true
		reloading = false
		playHoldAnimation()
	elseif action == "Unequipped" then
		ammo, reserve = ...
		equipped = false
		reloading = false
		firing = false
		stopHoldAnimation()
	elseif action == "ReloadStarted" then
		ammo, reserve = ...
		reloading = true
		playOneShotAnimation(WeaponConfig.ANIMATION_IDS.Reload)
	elseif action == "Reloaded" then
		ammo, reserve = ...
		reloading = false
	elseif action == "Ammo" then
		ammo, reserve = ...
	elseif action == "Shot" then
		local shooter: Player, origin: Vector3, hitPosition: Vector3, shotAmmo: number, shotReserve: number = ...
		if shooter == player then
			ammo = shotAmmo
			reserve = shotReserve
		end
		drawTracer(origin, hitPosition)
	end
end

function WeaponController.init()
	weaponRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Weapon") :: RemoteEvent

	ContextActionService:BindAction(ACTION_RELOAD, onReloadAction, false, WeaponConfig.RELOAD_KEY_CODE)

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	weaponRemote.OnClientEvent:Connect(onServerEvent)

	player.CharacterAdded:Connect(function()
		equipped = false
		reloading = false
		firing = false
		stopHoldAnimation()
	end)
end

return WeaponController
