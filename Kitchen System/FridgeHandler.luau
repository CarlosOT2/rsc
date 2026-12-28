--!strict
-- Roblox Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
-- Modules
local Network = require(ReplicatedStorage.Shared.Network)
-- References
local LocalPlayer = Players.LocalPlayer :: Player
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local UIFridge = ReplicatedStorage.UI:WaitForChild("Fridge")
local CategoryTitle = UIFridge:WaitForChild("CategoryTitle") :: GuiObject
local CategoryItem = UIFridge:WaitForChild("CategoryItem") :: GuiObject

local Fridge = {}

local FridgeFrame: Frame? = nil

local function setupCloseButton(fridgeFrame: Frame)
	local closeButton = fridgeFrame:WaitForChild("Title"):WaitForChild("CloseButton"):WaitForChild("ImageButton") :: ImageButton
	local normalColor = closeButton.ImageColor3
	local hoverColor = normalColor:Lerp(Color3.new(0, 0, 0), 0.25)
	local tweenInfo = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	closeButton.MouseEnter:Connect(function()
		TweenService:Create(closeButton, tweenInfo, { ImageColor3 = hoverColor }):Play()
	end)

	closeButton.MouseLeave:Connect(function()
		TweenService:Create(closeButton, tweenInfo, { ImageColor3 = normalColor }):Play()
	end)

	closeButton.Activated:Connect(function()
		fridgeFrame.Visible = false
	end)
end

local function buildList(fridgeFrame: Frame)
	local listFrame = fridgeFrame:WaitForChild("List") :: Frame
	local foodList = Network.Request.GetFoodList:Fire()

	local groups: { [string]: { string } } = {}
	local categories: { string } = {}
	for _, food in foodList do
		if not groups[food.category] then
			groups[food.category] = {}
			table.insert(categories, food.category)
		end
		table.insert(groups[food.category], food.name)
	end

	table.sort(categories)

	local order = 0
	for _, categoryName in categories do
		order += 1
		local title = CategoryTitle:Clone()
		local titleText = title:FindFirstChildOfClass("TextLabel") :: TextLabel
		title.Name = categoryName
		title.LayoutOrder = order
		titleText.Text = categoryName
		title.Parent = listFrame

		table.sort(groups[categoryName])

		for _, foodName in groups[categoryName] do
			order += 1
			local item = CategoryItem:Clone()
			item.Name = foodName
			item.LayoutOrder = order

			local itemButton = item:FindFirstChildOfClass("TextButton") :: TextButton
			itemButton.Text = foodName
			itemButton.Activated:Connect(function()
				Network.Request.Fridge:Fire(categoryName, foodName)
			end)

			local normalColor = item.BackgroundColor3
			local hoverColor = normalColor:Lerp(Color3.new(0, 0, 0), 0.25)
			local tweenInfo = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

			itemButton.MouseEnter:Connect(function()
				TweenService:Create(item, tweenInfo, { BackgroundColor3 = hoverColor }):Play()
			end)

			itemButton.MouseLeave:Connect(function()
				TweenService:Create(item, tweenInfo, { BackgroundColor3 = normalColor }):Play()
			end)

			item.Parent = listFrame
		end
	end
end

local function setupGui(screenGui: ScreenGui)
	local fridgeFrame = screenGui:WaitForChild("Fridge") :: Frame
	FridgeFrame = fridgeFrame
	setupCloseButton(fridgeFrame)
	buildList(fridgeFrame)
end

function Fridge.interact()
	if FridgeFrame and FridgeFrame.Parent then
		FridgeFrame.Visible = not FridgeFrame.Visible
	end
end

local function onScreenGuiAdded(child: Instance)
	if child:IsA("ScreenGui") and child.Name == "ScreenGui" then
		task.spawn(setupGui, child)
	end
end

local existing = PlayerGui:FindFirstChild("ScreenGui")
if existing then
	onScreenGuiAdded(existing)
end
PlayerGui.ChildAdded:Connect(onScreenGuiAdded)

return Fridge