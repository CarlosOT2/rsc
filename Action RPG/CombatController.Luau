--!strict
-- Roblox Services
local UserInput = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Services
local CharacterAttributesService = require(ReplicatedStorage.Shared.Services.CharacterAttributesService)
-- Controllers
local CharacterLifeCycleController = require(ReplicatedStorage.Client.Controllers.CharacterLifeCycleController)
local MovimentationController = require(ReplicatedStorage.Client.Controllers.Movimentation.MovimentationController)
-- Modules
local Melee = require(script.Parent.Melee)
local Network = require(ReplicatedStorage.Shared.Network)
-- Settings
local MeleeKey = Enum.UserInputType.MouseButton1

local CombatController = {}

local function setupInputs(char: Model, maid: CharacterLifeCycleController.Maid)
	maid:Add(UserInput.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= MeleeKey then return end

		Melee.M1(char)
	end))
end
local function setupCombatStates(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then return end

	local function update()
		local stunned = CharacterAttributesService.get(char, "combat", "stunned_active") == true
		local slowed = CharacterAttributesService.get(char, "combat", "slowed_active") == true

		if stunned or slowed then
			MovimentationController.StopMovement(char)
			hum.WalkSpeed = if stunned then 3 else 6.5
			hum.JumpPower = 0
			hum.JumpHeight = 0
		else
			hum.WalkSpeed = 13
			hum.JumpPower = 42
			hum.JumpHeight = 7.2
		end
	end

	CharacterAttributesService.onChanged(char, "combat", "stunned_active", update)
	CharacterAttributesService.onChanged(char, "combat", "slowed_active", update)
	update()
end

local function setupCharacter(char: Model, maid: CharacterLifeCycleController.Maid)
	setupInputs(char, maid)
	setupCombatStates(char)
end

function CombatController:init()
end

function CombatController:start()
	CharacterLifeCycleController.onSpawn(setupCharacter)
end

return CombatController