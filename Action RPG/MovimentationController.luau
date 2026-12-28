
-- Roblox Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInput = game:GetService("UserInputService")
local Players = game:GetService("Players")
-- Controllers
local CharacterLifeCycleController = require(ReplicatedStorage.Client.Controllers.CharacterLifeCycleController)
-- Modules
local Slide = require(script.Parent.Slide)
local Dash = require(script.Parent.Dash)
local SlideJump = require(script.Parent.SlideJump)
local Sprint = require(script.Parent.Sprint)
local Network = require(ReplicatedStorage.Shared.Network)
-- References
local LocalPlayer = Players.LocalPlayer

-- Settings
local Directions: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.W] = "Forward",
	[Enum.KeyCode.A] = "Left",
	[Enum.KeyCode.S] = "Back",
	[Enum.KeyCode.D] = "Right",
}

local DashKey = Enum.KeyCode.Q
local SlideKey = Enum.KeyCode.LeftControl
local SlideJumpKey = Enum.KeyCode.Space
local SprintKey = Enum.KeyCode.W

-- States
local pressedInputs: { Enum.KeyCode } = {}
local dashDirection = "Forward"

local MovimentationController = {}

local function addInput(input: Enum.KeyCode)
	for _, key in ipairs(pressedInputs) do
		if key == input then
			return
		end
	end

	table.insert(pressedInputs, input)
end
local function removeInput(input: Enum.KeyCode)
	for index, key in ipairs(pressedInputs) do
		if key == input then
			table.remove(pressedInputs, index)
			return
		end
	end
end

local function setupDash(char: Model, maid: CharacterLifeCycleController.Maid)
	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if Directions[input.KeyCode] then
			addInput(input.KeyCode)
			dashDirection = Directions[input.KeyCode]
		end
	end))

	maid:Add(UserInput.InputEnded:Connect(function(input)
		if Directions[input.KeyCode] then
			removeInput(input.KeyCode)

			local lastKeyPressed = pressedInputs[#pressedInputs]
			if lastKeyPressed then
				dashDirection = Directions[lastKeyPressed]
			end
		end
	end))

	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.KeyCode == DashKey then
			Dash.Start(char, dashDirection)
		end
	end))
end
local function setupSlide(char: Model, maid: CharacterLifeCycleController.Maid)
	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.KeyCode == SlideKey then
			Slide.Start(char)
		end
	end))
end
local function setupSlideJump(char: Model, maid: CharacterLifeCycleController.Maid)
	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.KeyCode ~= SlideJumpKey then return end

		SlideJump.Start(char)
	end))
end
local function setupSprint(char: Model, maid: CharacterLifeCycleController.Maid)
	local lastPress = -math.huge

	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.KeyCode == SprintKey then
			local now = os.clock()
			if now - lastPress <= 0.3 then
				Sprint.Start(char)
			end
			lastPress = now
		end
	end))
	maid:Add(UserInput.InputEnded:Connect(function(input)
		if input.KeyCode == SprintKey then
			Sprint.Stop(char)
		end
	end))
end
local function setupCharacter(char: Model, maid: CharacterLifeCycleController.Maid)
	table.clear(pressedInputs)
	dashDirection = "Forward"

	setupDash(char, maid)
	setupSlide(char, maid)
	setupSlideJump(char, maid)
	setupSprint(char, maid)
end

function MovimentationController.StopMovement(char: Model)
	Sprint.Stop(char)
	Slide.Stop(char)
	SlideJump.Start(char)
	Dash.Stop(char)
end
function MovimentationController:init()
end
function MovimentationController:start()
	CharacterLifeCycleController.onSpawn(setupCharacter)
end


return MovimentationController