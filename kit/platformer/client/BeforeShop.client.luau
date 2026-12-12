--!strict
-- Before mode only: the kind of shop most small games ship with. A plain button, a plain list,
-- and "Not enough coins." when you can't afford something. Nothing else happens.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if workspace:GetAttribute("DemoMode") ~= "Before" then
	return
end

local player = Players.LocalPlayer
local Remote = ReplicatedStorage:WaitForChild("Shop") :: RemoteFunction

local gui = Instance.new("ScreenGui")
gui.Name = "BeforeShop"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function button(text: string, pos: UDim2, size: UDim2, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.Text = text
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
	b.Font = Enum.Font.SourceSans
	b.TextSize = 22
	b.Parent = parent
	return b
end

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 300, 0, 170)
panel.Position = UDim2.new(0.5, -150, 0.5, -85)
panel.BackgroundColor3 = Color3.fromRGB(235, 235, 235)
panel.Visible = false
panel.Parent = gui

local title = Instance.new("TextLabel")
title.Text = "Shop"
title.Size = UDim2.new(1, 0, 0, 30)
title.BackgroundTransparency = 1
title.Font = Enum.Font.SourceSansBold
title.TextSize = 24
title.Parent = panel

local status = Instance.new("TextLabel")
status.Text = ""
status.Position = UDim2.new(0, 0, 1, -30)
status.Size = UDim2.new(1, 0, 0, 26)
status.BackgroundTransparency = 1
status.Font = Enum.Font.SourceSans
status.TextSize = 20
status.TextColor3 = Color3.fromRGB(200, 0, 0)
status.Parent = panel

for i, row in
	{ { "Rainbow Trail - 25 coins", "RainbowTrail" }, { "Golden Aura - 60 coins", "GoldenAura" } }
do
	button(row[1], UDim2.new(0, 10, 0, 36 + (i - 1) * 46), UDim2.new(1, -20, 0, 38), panel).Activated:Connect(
		function()
			local r = Remote:InvokeServer("Buy", row[2])
			status.Text = if r.Ok
				then "Purchased!"
				elseif string.find(r.Message, "need") then "Not enough coins."
				else r.Message
		end
	)
end

button("Shop", UDim2.new(0, 10, 0.5, 0), UDim2.new(0, 80, 0, 36), gui).Activated:Connect(function()
	panel.Visible = not panel.Visible
	status.Text = ""
end)
