-- Roblox Services
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

-- Settings
local DETECTION_DISTANCE = 60 -- max distance the monster can see a player
local CLOSE_DETECTION_DISTANCE = 20 -- inside this range the player is detected without FOV, but walls still block the view
local FIELD_OF_VIEW = 90 -- total vision angle in degrees (half to each side of where the monster faces)
local HUNT_MEMORY = 20 -- seconds the monster keeps hunting after losing sight of the player

local ShowVision = true -- draw the FOV and sight lines in the world

local Monster = script.Parent
local MonsterHRP = Monster:WaitForChild("HumanoidRootPart")
-- WaitForChild so the script never runs before the ObjectValue exists, which would error on .Value.
-- The pathfinding script reads this same object to decide who to chase.
local Target = Monster:WaitForChild("TargetBasePart") :: ObjectValue

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = { Monster } -- the monster's own body must not block its sight

local LastSeenTime = 0 

--------------------------------------------------------
-- Local Functions
local function drawLine(from, to, color)
	if not ShowVision then return end

	local distance = (to - from).Magnitude
	if distance <= 0 then return end 

	local line = Instance.new("Part")
	line.Name = "MonsterDebugLine"
	line.Anchored = true
	line.CanCollide = false
	line.CanQuery = false
	line.CanTouch = false
	line.CastShadow = false
	line.Material = Enum.Material.Neon
	line.Color = color
	line.Size = Vector3.new(0.08, 0.08, distance)
	line.CFrame = CFrame.lookAt((from + to) / 2, to) 
	line.Parent = workspace
	Debris:AddItem(line, 0.2)
end
local function drawFieldOfView()
	if not ShowVision then return end

	local origin = MonsterHRP.Position
	local forward = MonsterHRP.CFrame.LookVector
	local halfAngle = math.rad(FIELD_OF_VIEW / 2) 

	for _, angle in {-halfAngle, halfAngle} do
		local direction = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(forward)
		drawLine(origin, origin + direction * DETECTION_DISTANCE, Color3.fromRGB(255, 220, 0))
	end
end
-- distance is passed in so it isn't calculated twice
local function canSeePlayer(char: Model, hrp: BasePart, distance: number): boolean
	local origin = MonsterHRP.Position
	local offset = hrp.Position - origin
	local close = distance <= CLOSE_DETECTION_DISTANCE

	-- Close players can be behind the monster, so only the FOV is skipped here, not the line of sight
	if not close and MonsterHRP.CFrame.LookVector:Dot(offset / distance) < math.cos(math.rad(FIELD_OF_VIEW / 2)) then 
		return false 
	end

	-- nil means nothing was in the way (e.g. the ray started inside the player's body), which counts as seen.
	-- Only a different part (a wall) hitting first blocks the view.
	local result = workspace:Raycast(origin, offset, rayParams)
	local canSee = result == nil or result.Instance:IsDescendantOf(char)

	drawLine(origin, hrp.Position, canSee and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 0, 0))

	return canSee
end
-- Returns the closest visible player, nil if nobody is seen
local function FindVisiblePlayer(): Player?
	local closest: Player? = nil
	local closestDistance = DETECTION_DISTANCE

	for _, player in Players:GetPlayers() do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then continue end

		local distance = (hrp.Position - MonsterHRP.Position).Magnitude
		-- Distance is checked first so the raycast only runs for players that could actually be the new closest
		if distance < closestDistance and canSeePlayer(char, hrp, distance) then
			closestDistance = distance
			closest = player
		end
	end

	return closest
end

--------------------------------------------------------
-- Main Loop
while task.wait(0.1) and MonsterHRP.Parent do
	drawFieldOfView()

	local player: Player? = FindVisiblePlayer()

	if player then
		LastSeenTime = os.clock() -- every sighting restarts the hunt memory, including when switching players
		
		-- Only changed when different: the pathfinding script repaths whenever the target changes
		if Target.Value ~= player then
			Target.Value = player
		end
	elseif Target.Value and os.clock() - LastSeenTime >= HUNT_MEMORY then
		Target.Value = nil
	end
end