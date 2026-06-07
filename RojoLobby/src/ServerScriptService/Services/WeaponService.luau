--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local WeaponConfig = require(ReplicatedStorage.Shared.Constants.Weapon)

type WeaponState = {
	tool: Tool?,
	equipped: boolean,
	reloading: boolean,
	ammo: number,
	reserve: number,
	lastShot: number,
}

local WeaponService = {}

local weaponRemote: RemoteEvent?
local states: { [Player]: WeaponState } = {}
local connectedTools: { [Tool]: boolean } = {}
local connectTool: (Player, Tool) -> ()

local WEAPON_GRIP_NAME = "M4Grip"
local WEAPON_GRIP_OFFSET = CFrame.new(0, -0.9, -0.35) * CFrame.Angles(math.rad(-90), 0, math.rad(90))

local function getState(player: Player): WeaponState
	local state = states[player]
	if state then
		return state
	end

	state = {
		tool = nil,
		equipped = false,
		reloading = false,
		ammo = WeaponConfig.MAGAZINE_SIZE,
		reserve = WeaponConfig.RESERVE_AMMO,
		lastShot = 0,
	}
	states[player] = state
	return state
end

local function fireClient(player: Player, action: string, ...)
	if weaponRemote then
		weaponRemote:FireClient(player, action, ...)
	end
end

local function fireAllClients(action: string, ...)
	if weaponRemote then
		weaponRemote:FireAllClients(action, ...)
	end
end

local function isWeapon(tool: Instance): boolean
	return tool:IsA("Tool") and tool.Name == WeaponConfig.TOOL_NAME
end

local function preparePart(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
end

local function weldToHandle(handle: BasePart, part: BasePart)
	if part == handle then
		return
	end

	for _, child in part:GetChildren() do
		if child:IsA("WeldConstraint") and child.Name == "M4VisualWeld" then
			child:Destroy()
		end
	end

	local weld = Instance.new("WeldConstraint")
	weld.Name = "M4VisualWeld"
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local function findFirstVisualPart(tool: Tool): BasePart?
	local receiver = tool:FindFirstChild("Receiver")
	if receiver and receiver:IsA("BasePart") then
		return receiver
	end

	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name ~= "Handle" then
			return descendant
		end
	end

	return nil
end

local function ensureWeaponRig(tool: Tool)
	local handle = tool:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		local visualPart = findFirstVisualPart(tool)
		handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.new(0.24, 0.28, 1.05)
		handle.Transparency = 1
		if visualPart then
			handle.CFrame = visualPart.CFrame
		end
		handle.Parent = tool
	end

	for _, child in tool:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Handle" and child ~= handle then
			child:Destroy()
		end
	end

	for _, child in handle:GetChildren() do
		if child:IsA("WeldConstraint") and child.Name == "M4VisualWeld" then
			child:Destroy()
		end
	end

	tool.RequiresHandle = true
	tool.CanBeDropped = false
	preparePart(handle)

	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= handle then
			weldToHandle(handle, descendant)
			preparePart(descendant)
		end
	end

	if handle.Size == Vector3.new(0, 0, 0) then
		handle.Size = Vector3.new(0.35, 0.35, 0.35)
	end
end

local function findRightHand(character: Model): BasePart?
	local rightHand = character:FindFirstChild("RightHand")
	if rightHand and rightHand:IsA("BasePart") then
		return rightHand
	end

	local rightArm = character:FindFirstChild("Right Arm")
	if rightArm and rightArm:IsA("BasePart") then
		return rightArm
	end

	return nil
end

local function removeWeaponGrip(character: Model?)
	if not character then
		return
	end

	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and descendant.Name == WEAPON_GRIP_NAME then
			descendant:Destroy()
		end
	end
end

local function attachWeaponToCharacter(player: Player, tool: Tool)
	local character = player.Character
	if not character or tool.Parent ~= character then
		return
	end

	local hand = findRightHand(character)
	local handle = tool:FindFirstChild("Handle")
	if not (hand and handle and handle:IsA("BasePart")) then
		return
	end

	removeWeaponGrip(character)
	ensureWeaponRig(tool)

	local desiredHandleCFrame = hand.CFrame * WEAPON_GRIP_OFFSET
	handle.CFrame = desiredHandleCFrame

	local grip = Instance.new("Motor6D")
	grip.Name = WEAPON_GRIP_NAME
	grip.Part0 = hand
	grip.Part1 = handle
	grip.C0 = WEAPON_GRIP_OFFSET
	grip.C1 = CFrame.identity
	grip.Parent = hand

	print("WeaponService attached", tool:GetFullName(), "to", hand:GetFullName())
end

local function getWeaponTemplate(): Tool?
	local template = StarterPack:FindFirstChild(WeaponConfig.TOOL_NAME)
	if template and template:IsA("Tool") then
		ensureWeaponRig(template)
		return template
	end

	warn("WeaponService could not find a Tool named", WeaponConfig.TOOL_NAME, "inside StarterPack.")
	return nil
end

local function findPlayerWeapon(player: Player): Tool?
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		local backpackTool = backpack:FindFirstChild(WeaponConfig.TOOL_NAME)
		if backpackTool and backpackTool:IsA("Tool") then
			return backpackTool
		end
	end

	local character = player.Character
	if character then
		local characterTool = character:FindFirstChild(WeaponConfig.TOOL_NAME)
		if characterTool and characterTool:IsA("Tool") then
			return characterTool
		end
	end

	return nil
end

local function ensurePlayerWeapon(player: Player): Tool?
	local existingTool = findPlayerWeapon(player)
	if existingTool then
		ensureWeaponRig(existingTool)
		connectTool(player, existingTool)
		return existingTool
	end

	local template = getWeaponTemplate()
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not (template and backpack) then
		return nil
	end

	local tool = template:Clone()
	tool.Parent = backpack
	ensureWeaponRig(tool)
	connectTool(player, tool)
	print("WeaponService gave", tool:GetFullName(), "to", player.Name)
	return tool
end

local function getRayOrigin(player: Player, state: WeaponState): Vector3?
	local tool = state.tool
	if tool then
		local muzzle = tool:FindFirstChild("Muzzle")
		if muzzle and muzzle:IsA("BasePart") then
			return muzzle.Position
		end

		local handle = tool:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") then
			return handle.Position
		end
	end

	local character = player.Character
	if not character then
		return nil
	end

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end

	return nil
end

function connectTool(player: Player, tool: Tool)
	ensureWeaponRig(tool)

	if connectedTools[tool] then
		return
	end

	connectedTools[tool] = true

	tool.Equipped:Connect(function()
		local state = getState(player)
		state.tool = tool
		state.equipped = true
		state.reloading = false
		attachWeaponToCharacter(player, tool)
		fireClient(player, "Equipped", state.ammo, state.reserve)
	end)

	tool.AncestryChanged:Connect(function()
		if tool.Parent == player.Character then
			local state = getState(player)
			state.tool = tool
			state.equipped = true
			state.reloading = false
			attachWeaponToCharacter(player, tool)
			fireClient(player, "Equipped", state.ammo, state.reserve)
		end
	end)

	tool.Unequipped:Connect(function()
		local state = getState(player)
		state.equipped = false
		state.reloading = false
		removeWeaponGrip(player.Character)
		fireClient(player, "Unequipped", state.ammo, state.reserve)
	end)
end

local function scanContainer(player: Player, container: Instance?)
	if not container then
		return
	end

	for _, child in container:GetChildren() do
		if isWeapon(child) then
			connectTool(player, child :: Tool)
		end
	end
end

local function watchContainer(player: Player, container: Instance?)
	if not container then
		return
	end

	scanContainer(player, container)
	container.ChildAdded:Connect(function(child)
		if isWeapon(child) then
			connectTool(player, child :: Tool)
		end
	end)
end

local function finishReload(player: Player, state: WeaponState)
	local needed = WeaponConfig.MAGAZINE_SIZE - state.ammo
	local loaded = math.min(needed, state.reserve)

	if loaded <= 0 then
		state.reloading = false
		fireClient(player, "Ammo", state.ammo, state.reserve)
		return
	end

	state.ammo += loaded
	state.reserve -= loaded
	state.reloading = false
	fireClient(player, "Reloaded", state.ammo, state.reserve)
end

local function reload(player: Player)
	local state = getState(player)
	if not state.equipped or state.reloading or state.ammo >= WeaponConfig.MAGAZINE_SIZE or state.reserve <= 0 then
		return
	end

	state.reloading = true
	fireClient(player, "ReloadStarted", state.ammo, state.reserve)

	task.delay(WeaponConfig.RELOAD_TIME, function()
		if states[player] == state and state.equipped and state.reloading then
			finishReload(player, state)
		end
	end)
end

local function shoot(player: Player, targetPosition: Vector3)
	local state = getState(player)
	if not state.equipped or state.reloading then
		return
	end

	local now = os.clock()
	if now - state.lastShot < 1 / WeaponConfig.FIRE_RATE then
		return
	end

	if state.ammo <= 0 then
		reload(player)
		return
	end

	local origin = getRayOrigin(player, state)
	if not origin then
		return
	end

	local direction = targetPosition - origin
	if direction.Magnitude <= 0 then
		return
	end

	state.lastShot = now
	state.ammo -= 1

	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = if player.Character then { player.Character } else {}

	local result = workspace:Raycast(origin, direction.Unit * WeaponConfig.RANGE, raycastParams)
	local hitPosition = origin + direction.Unit * WeaponConfig.RANGE

	if result then
		hitPosition = result.Position

		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
		if humanoid and humanoid.Health > 0 then
			humanoid:TakeDamage(WeaponConfig.DAMAGE)
		end
	end

	fireClient(player, "Ammo", state.ammo, state.reserve)
	fireAllClients("Shot", player, origin, hitPosition, state.ammo, state.reserve)
end

local function onPlayerAdded(player: Player)
	getState(player)
	watchContainer(player, player:WaitForChild("Backpack"))
	ensurePlayerWeapon(player)

	player.CharacterAdded:Connect(function(character)
		local state = getState(player)
		state.tool = nil
		state.equipped = false
		state.reloading = false
		watchContainer(player, character)
		task.defer(function()
			ensurePlayerWeapon(player)
		end)
	end)

	if player.Character then
		watchContainer(player, player.Character)
		ensurePlayerWeapon(player)
	end

	task.spawn(function()
		while player.Parent == Players do
			task.wait(2)
			ensurePlayerWeapon(player)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	states[player] = nil
end

function WeaponService.init()
	print("WeaponService init")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	weaponRemote = remotes:WaitForChild("Weapon") :: RemoteEvent

	weaponRemote.OnServerEvent:Connect(function(player: Player, action: string, targetPosition: Vector3?)
		if action == "Shoot" and typeof(targetPosition) == "Vector3" then
			shoot(player, targetPosition)
		elseif action == "Reload" then
			reload(player)
		end
	end)

	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return WeaponService
