--!strict
-- Roblox Services
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
-- Services
local HitboxService = require(ReplicatedStorage.Shared.Services.HitboxService)
local CooldownService = require(ReplicatedStorage.Shared.Services.CooldownService)
local EntityService = require(ServerScriptService.Services.Entity.EntityService)
local HitService = require(ServerScriptService.Services.Combat.HitService)
local MeleeComboService = require(ReplicatedStorage.Shared.Services.MeleeComboService)
local SlowService = require(ServerScriptService.Services.Combat.SlowService)
local Debug = require(ReplicatedStorage.Shared.Utils.Debug)
local StunService = require(ServerScriptService.Services.Combat.StunService)
local EffectsService = require(ServerScriptService.Services.EffectsService)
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

	local entity = EntityService.Get(char)
	if not entity then return end 

	local id = EntityService.GetId(char)
	if not id then return end 

	if not CooldownService.Wait("Attack" .. id, MeleeConfig.InputBuffer) then return end
	if StunService.IsActive(char) then return end 
	if SlowService.IsActive(char) then return end 

	local comboIndex = nextCombo(char)
	if not comboIndex then return end 

	if MeleeComboService.IsLast(comboIndex) then
		SlowService.Add(char, MeleeConfig.EndLag)
	end

	CooldownService.Add("Attack" .. id, MeleeConfig.Cooldown)
	
	task.wait(MeleeConfig.AttackDelay)
	
	-- Hitbox
	local player = Players:GetPlayerFromCharacter(char)

	local origin: CFrame? = if player then HitboxService.GetPredictedPlayerCFrame(player) else hrp.CFrame 
	if not origin then return end

	local hitboxCFrame = origin * MeleeConfig.HitboxOffset
	
	Debug.Box(hitboxCFrame, MeleeConfig.HitboxSize)
	EffectsService.PlayAll("Melee" .. comboIndex, char)

	local targets = HitboxService.Cast(hitboxCFrame, MeleeConfig.HitboxSize, {char})
	for _, target in ipairs(targets) do
		local hum = target:FindFirstChildOfClass("Humanoid") :: Humanoid
		if not hum then continue end
		
		local hrp = target:FindFirstChild("HumanoidRootPart") :: Part
		if not hrp then return end
		
		HitService.Apply(target, MeleeConfig.Damage, MeleeConfig.StunDuration)
	end	
end

return Melee