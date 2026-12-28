--!strict
-- Roblox Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Services
local CharacterAttributesService = require(ReplicatedStorage.Shared.Services.CharacterAttributesService)
local CooldownService = require(ReplicatedStorage.Shared.Services.CooldownService)
local MeleeComboService = require(ReplicatedStorage.Shared.Services.MeleeComboService)
-- Controllers
local EntityStateController = require(script.Parent.Parent.State.EntityStateController)
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local MovimentationController = require(script.Parent.Parent.Movimentation.MovimentationController)
-- Config
local MeleeConfig = require(ReplicatedStorage.Shared.Config.Melee)
-- Modules
local Network = require(ReplicatedStorage.Shared.Network)


local Melee = {}


local function nextCombo(char: Model): number?
	local comboIndex = CharacterAttributesService.get(char, "combat", "comboIndex")
	if not comboIndex then return nil end 
	
	local lastAttackTime = CharacterAttributesService.get(char, "combat", "lastAttackTime")
	if not lastAttackTime then return nil end 
	
	local newComboIndex = MeleeComboService.Next(comboIndex, lastAttackTime, workspace:GetServerTimeNow())
	
	return newComboIndex
end 
local function PlayAnimation(char: Model, comboIndex: number)
	local name = "Melee" .. comboIndex
	if AnimationController.IsPlaying(char, name) then return end
	AnimationController.Play({ char = char, name = name })
end

function Melee.M1(char: Model): boolean
	local MovimentationStates = EntityStateController.Get(char, { "movimentation" })
	if not MovimentationStates then return false end 
	
	local FallStates = EntityStateController.Get(char, { "fall" })
	if not FallStates then return false end 
	
	if FallStates.active then return false end
	if MovimentationStates.slide then return false end 
	if CooldownService.IsOnCooldown("Melee") then return false end 
	if CharacterAttributesService.get(char, "combat", "stunned_active") then return false end 
	if CharacterAttributesService.get(char, "combat", "slowed_active") then return false end 
	
	local comboIndex = nextCombo(char)
	if not comboIndex then return false end

	CooldownService.Add("Melee", MeleeConfig.Cooldown)
	MovimentationController.StopMovement(char)
	PlayAnimation(char, comboIndex)

	Network.Request.Attack:Fire()
	
	return true
end

return Melee