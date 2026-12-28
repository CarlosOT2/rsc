--!strict
-- Roblox Services
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Services
local EntityService = require(ServerScriptService.Services.Entity.EntityService)
local StunService = require(ServerScriptService.Services.Combat.StunService)
local EffectsService = require(ServerScriptService.Services.EffectsService)
local Debug = require(ReplicatedStorage.Shared.Utils.Debug)

local HitService = {}

local function playHitAnimation(target: Model)
	local entity = EntityService.Get(target)
	if not entity then return end

	local hitIndex = entity.combat.hitIndex % 2 + 1
	EntityService.Set(target, { "combat", "hitIndex" }, hitIndex)
	EffectsService.PlayAll("Hit" .. hitIndex, target)
end

function HitService.Apply(target: Model, damage: number, stunDuration: number)
	local hum = target:FindFirstChildOfClass("Humanoid")
	if not hum then return end

	local hrp = target:FindFirstChild("HumanoidRootPart") :: Part
	if not hrp then return end 
	
	Debug.Box(hrp.CFrame, hrp.Size, Color3.new(0, 1, 0), 1)
	
	StunService.Add(target, stunDuration)
	playHitAnimation(target)
	hum:TakeDamage(damage)
end

return HitService