--!strict
-- Roblox Services
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
-- Services
local HitboxService = require(ReplicatedStorage.Shared.Services.HitboxService)
local CooldownService = require(ReplicatedStorage.Shared.Services.CooldownService)
local EntityService = require(ServerScriptService.Services.Entity.EntityService)
local MeleeComboService = require(ReplicatedStorage.Shared.Services.MeleeComboService)
local SlowService = require(ServerScriptService.Services.Combat.SlowService)
local StunService = require(ServerScriptService.Services.Combat.StunService)
-- Config
local MeleeConfig = require(ReplicatedStorage.Shared.Config.Melee)
-- Modules
local Network = require(ReplicatedStorage.Shared.Network)

local Melee = {}

local function nextCombo(char: Model): number?
	local entity = EntityService.Get(char)
	if not entity then return nil end

	local now = workspace:GetServerTimeNow()
	local newComboindex = MeleeComboService.Next(entity.combat.comboIndex, entity.combat.lastAttackTime, now)

	EntityService.Set(char, { "combat", "comboIndex" }, newComboindex)
	EntityService.Set(char, { "combat", "lastAttackTime" }, now)

	return newComboindex
end

function Melee.M1(char: Model)
	local hrp = char:FindFirstChild("HumanoidRootPart") :: Part
	if not hrp then return end 

	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local entity = EntityService.Get(char)
	if not entity then return end 

	if CooldownService.IsOnCooldown("Attack" .. entity.id) then return end 
	if StunService.IsActive(char) then return end 
	if SlowService.IsActive(char) then return end 

	local comboIndex = nextCombo(char)
	if not comboIndex then return end 
	
	CooldownService.Add("Attack" .. entity.id, MeleeConfig.Cooldown)
	
	task.wait(MeleeConfig.AttackDelay)

	if not char.Parent or humanoid.Health <= 0 or StunService.IsActive(char) then return end

	if MeleeComboService.IsLast(comboIndex) then
		SlowService.Add(char, MeleeConfig.EndLag)
	end

	-- Hitbox
	local predictedHitbox: CFrame 
	local player = Players:GetPlayerFromCharacter(char)
	if player then
		predictedHitbox = HitboxService.GetPredictedPlayerCFrame(player)
	else
		predictedHitbox = hrp.CFrame
	end
	
	HitboxService.Debug(predictedHitbox * MeleeConfig.HitboxOffset, MeleeConfig.HitboxSize)
	Network.Event.Attack:Fire(char, comboIndex)

	local targets = HitboxService.Cast(predictedHitbox * MeleeConfig.HitboxOffset, MeleeConfig.HitboxSize, {char})
	for _, target in ipairs(targets) do
		local hum = target:FindFirstChildOfClass("Humanoid") :: Humanoid
		if not hum then continue end
		
		hum:TakeDamage(MeleeConfig.Damage)
	end	
end

return Melee