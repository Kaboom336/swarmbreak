--!strict
--[[
	Minimal daily reward button (optional). Put it in StarterPlayer > StarterPlayerScripts.
	It shows today's reward and claims it. Swap it for your own UI any time: call
	ReplicatedStorage.DailyRewards:InvokeServer("Status") or ("Claim").
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remote = ReplicatedStorage:WaitForChild("DailyRewards") :: RemoteFunction

local gui = Instance.new("ScreenGui")
gui.Name = "DailyButton"
gui.ResetOnSpawn = false

local button = Instance.new("TextButton")
button.AnchorPoint = Vector2.new(0, 0.5)
button.Position = UDim2.new(0, 16, 0.5, 0)
button.Size = UDim2.new(0, 170, 0, 52)
button.BackgroundColor3 = Color3.fromRGB(150, 90, 255)
button.TextColor3 = Color3.new(1, 1, 1)
button.Font = Enum.Font.GothamBold
button.TextScaled = true
button.Text = "Daily"
button.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = button
local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 8)
padding.PaddingBottom = UDim.new(0, 8)
padding.Parent = button

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function describe(reward: any): string
	if typeof(reward) == "table" and reward.Coins then
		return string.format("%d coins", reward.Coins)
	end
	return "reward"
end

local function refresh()
	local s = remote:InvokeServer("Status")
	if typeof(s) ~= "table" or not s.Ok then
		button.Text = "Loading..."
		task.delay(2, refresh)
		return
	end
	if s.Claimable then
		button.Text = string.format("Claim day %d", s.Day)
	else
		button.Text = string.format("Streak: %d day%s", s.Streak, if s.Streak == 1 then "" else "s")
	end
end

local busy = false
button.Activated:Connect(function()
	if busy then
		return
	end
	busy = true
	local r = remote:InvokeServer("Claim")
	if typeof(r) == "table" and r.Ok then
		button.Text = "+" .. describe(r.Reward)
		task.wait(1.5)
	end
	refresh()
	busy = false
end)

refresh()
