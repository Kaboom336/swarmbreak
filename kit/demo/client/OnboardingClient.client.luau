--!strict
-- Client half of the Onboarding module: a hint at the top of the screen and a glowing beam
-- from your character to the current target. Reusable in any game: drop it in
-- StarterPlayerScripts. It only reads what the server sets, so it can't skip steps.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "OnboardingHint"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0, 96)
hint.Size = UDim2.new(0, 520, 0, 46)
hint.BackgroundColor3 = Color3.fromRGB(255, 196, 60)
hint.Font = Enum.Font.GothamBlack
hint.TextColor3 = Color3.fromRGB(30, 30, 30)
hint.TextScaled = true
hint.Visible = false
hint.Parent = gui
local c = Instance.new("UICorner")
c.CornerRadius = UDim.new(0, 12)
c.Parent = hint
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 6)
pad.PaddingBottom = UDim.new(0, 6)
pad.Parent = hint

local function refreshHint()
	local t = player:GetAttribute("OnboardingText")
	hint.Visible = type(t) == "string" and t ~= ""
	if hint.Visible then
		hint.Text = t :: string
		hint.Size = UDim2.new(0, 580, 0, 52)
		TweenService:Create(
			hint,
			TweenInfo.new(0.3, Enum.EasingStyle.Back),
			{ Size = UDim2.new(0, 520, 0, 46) }
		):Play()
	end
end
player:GetAttributeChangedSignal("OnboardingText"):Connect(refreshHint)
refreshHint()

-- Beam from the character to the target.
local beam: Beam? = nil
local a0: Attachment? = nil
local a1: Attachment? = nil
local function clearBeam()
	for _, inst in { beam, a0, a1 } :: { Instance? } do
		if inst then
			inst:Destroy()
		end
	end
	beam, a0, a1 = nil, nil, nil
end

local function drawBeam()
	clearBeam()
	local value = player:FindFirstChild("OnboardingTarget") :: ObjectValue?
	local target = value and value.Value
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local targetPart = if target and target:IsA("BasePart")
		then target
		elseif target and target:IsA("Model") then target.PrimaryPart
			or target:FindFirstChildWhichIsA("BasePart")
		else nil
	if not root or not targetPart then
		return
	end
	local from = Instance.new("Attachment")
	from.Position = Vector3.new(0, -2, 0)
	from.Parent = root
	local to = Instance.new("Attachment")
	to.Parent = targetPart
	local b = Instance.new("Beam")
	b.Attachment0 = from
	b.Attachment1 = to
	b.Width0, b.Width1 = 1.2, 1.2
	b.FaceCamera = true
	b.LightEmission = 1
	b.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90))
	b.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	b.TextureSpeed = 2
	b.TextureLength = 4
	b.Parent = root
	beam, a0, a1 = b, from, to
end

task.spawn(function()
	local value = player:WaitForChild("OnboardingTarget", 30) :: ObjectValue?
	if value then
		value.Changed:Connect(drawBeam)
		drawBeam()
	end
end)
player.CharacterAdded:Connect(function()
	task.wait(0.5)
	drawBeam()
end)
