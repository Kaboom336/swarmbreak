--!strict
-- Wave Survival Starter Kit HUD: wave banner, daily reward strip, shop panel, toasts,
-- and blaster input. Plain code-built UI, so the kit needs no imported assets.
-- Restyle it by changing the colors below, or replace it with your own UI: everything it
-- shows comes from ReplicatedStorage (WaveState attributes, the DailyRewards and Shop remotes,
-- and the WaveKitShop catalog folder).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- Only one copy runs, even if the installer and StarterPlayerScripts both start one.
if player:GetAttribute("WaveKitHud") then
	return
end
player:SetAttribute("WaveKitHud", true)
local mouse = player:GetMouse()
local WaveState = ReplicatedStorage:WaitForChild("WaveState")
local DailyRemote = ReplicatedStorage:WaitForChild("DailyRewards") :: RemoteFunction
local ShopRemote = ReplicatedStorage:WaitForChild("Shop") :: RemoteFunction
local Fire = ReplicatedStorage:WaitForChild("WaveKitFire") :: RemoteEvent
local ShotFx = ReplicatedStorage:WaitForChild("WaveKitShotFx") :: RemoteEvent

local DARK = Color3.fromRGB(22, 24, 32)
local PANEL = Color3.fromRGB(34, 37, 48)
local ACCENT = Color3.fromRGB(150, 90, 255)
local GOLD = Color3.fromRGB(255, 196, 60)
local WHITE = Color3.new(1, 1, 1)

local gui = Instance.new("ScreenGui")
gui.Name = "WaveKitHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function make(className: string, props: { [string]: any }, children: { any }?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	for _, child in (children or {}) :: { any } do
		child.Parent = inst
	end
	return inst
end

local function corner(r: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, r) })
end

local function label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = WHITE,
		TextScaled = true,
	}
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base)
end

local function button(text: string, color: Color3, props: { [string]: any }): TextButton
	local base = {
		Text = text,
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBold,
		TextColor3 = WHITE,
		TextScaled = true,
		AutoButtonColor = true,
	}
	for k, v in props do
		base[k] = v
	end
	return make("TextButton", base, {
		corner(10),
		make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }),
	})
end

-- Toasts ------------------------------------------------------------------------------------
local toast = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0.92, 0),
	Size = UDim2.new(0.4, 0, 0, 34),
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	Parent = gui,
})
local toastId = 0
local function showToast(text: string, color: Color3?)
	toastId += 1
	local id = toastId
	toast.Text = text
	toast.TextColor3 = color or WHITE
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.5
	task.delay(2.5, function()
		if id == toastId then
			TweenService
				:Create(
					toast,
					TweenInfo.new(0.4),
					{ TextTransparency = 1, TextStrokeTransparency = 1 }
				)
				:Play()
		end
	end)
end

-- Wave banner --------------------------------------------------------------------------------
local banner = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.new(0, 360, 0, 64),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	Parent = gui,
}, { corner(14) })
local bannerTitle =
	label({ Position = UDim2.new(0, 0, 0, 6), Size = UDim2.new(1, 0, 0, 30), Parent = banner })
local bannerSub = label({
	Position = UDim2.new(0, 0, 0, 38),
	Size = UDim2.new(1, 0, 0, 18),
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(190, 195, 210),
	Parent = banner,
})

local lastWave = 0
local function refreshBanner()
	local phase = WaveState:GetAttribute("Phase")
	local wave = WaveState:GetAttribute("Wave") or 0
	local countdown = WaveState:GetAttribute("Countdown") or 0
	local left = WaveState:GetAttribute("EnemiesLeft") or 0
	local boss = WaveState:GetAttribute("BossName") or ""
	banner.BackgroundColor3 = DARK
	if phase == "Waiting" then
		bannerTitle.Text, bannerSub.Text = "Waiting for players", ""
	elseif phase == "Intermission" then
		bannerTitle.Text, bannerSub.Text =
			string.format("Starting in %d", countdown), "Grab your blaster"
	elseif phase == "Break" then
		bannerTitle.Text, bannerSub.Text =
			string.format("Wave %d cleared!", wave), string.format("Next wave in %d", countdown)
	elseif phase == "Wave" then
		bannerTitle.Text = if boss ~= ""
			then string.format("WAVE %d  -  BOSS: %s", wave, string.upper(boss))
			else string.format("WAVE %d", wave)
		bannerSub.Text = string.format("%d enemies alive", left)
		if boss ~= "" then
			banner.BackgroundColor3 = Color3.fromRGB(90, 20, 30)
		end
		if wave ~= lastWave then
			lastWave = wave
			banner.Size = UDim2.new(0, 420, 0, 76)
			TweenService:Create(
				banner,
				TweenInfo.new(0.35, Enum.EasingStyle.Back),
				{ Size = UDim2.new(0, 360, 0, 64) }
			):Play()
		end
	elseif phase == "GameOver" then
		bannerTitle.Text, bannerSub.Text = "GAME OVER", string.format("You reached wave %d", wave)
		banner.BackgroundColor3 = Color3.fromRGB(60, 20, 20)
		lastWave = 0
	end
end
WaveState.AttributeChanged:Connect(refreshBanner)
refreshBanner()

-- Panels ------------------------------------------------------------------------------------
local function panel(title: string, height: number): (Frame, Frame)
	local frame = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 520, 0, height),
		BackgroundColor3 = PANEL,
		Visible = false,
		Parent = gui,
	}, { corner(16), make("UIStroke", { Color = ACCENT, Thickness = 2 }) })
	label({
		Text = title,
		Position = UDim2.new(0, 0, 0, 12),
		Size = UDim2.new(1, 0, 0, 32),
		Parent = frame,
	})
	local close = button("X", Color3.fromRGB(200, 60, 70), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.new(0, 34, 0, 34),
		Parent = frame,
	})
	close.Activated:Connect(function()
		frame.Visible = false
	end)
	local body = make("Frame", {
		Position = UDim2.new(0, 16, 0, 56),
		Size = UDim2.new(1, -32, 1, -72),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	return frame, body
end

-- Daily rewards panel
local dailyFrame, dailyBody = panel("Daily Rewards", 250)
local boxes: { Frame } = {}
for i = 1, 7 do
	local box = make("Frame", {
		Position = UDim2.new((i - 1) / 7, 3, 0, 0),
		Size = UDim2.new(1 / 7, -6, 0, 100),
		BackgroundColor3 = DARK,
		Parent = dailyBody,
	}, { corner(10), make("UIStroke", { Color = DARK, Thickness = 2, Name = "Stroke" }) })
	label({
		Name = "Day",
		Text = "Day " .. i,
		Position = UDim2.new(0, 0, 0, 6),
		Size = UDim2.new(1, 0, 0, 18),
		Font = Enum.Font.Gotham,
		Parent = box,
	})
	label({
		Name = "Amount",
		Position = UDim2.new(0, 0, 0, 34),
		Size = UDim2.new(1, 0, 0, 30),
		TextColor3 = GOLD,
		Parent = box,
	})
	label({
		Name = "Check",
		Text = "",
		Position = UDim2.new(0, 0, 0, 70),
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = Color3.fromRGB(90, 230, 120),
		Parent = box,
	})
	boxes[i] = box
end
local dailyInfo = label({
	Position = UDim2.new(0, 0, 0, 110),
	Size = UDim2.new(1, 0, 0, 20),
	Font = Enum.Font.Gotham,
	Parent = dailyBody,
})
local claimButton = button(
	"Claim",
	ACCENT,
	{ Position = UDim2.new(0.3, 0, 0, 140), Size = UDim2.new(0.4, 0, 0, 40), Parent = dailyBody }
)

local function refreshDaily()
	local s = DailyRemote:InvokeServer("Status")
	if not s.Ok then
		dailyInfo.Text = s.Message
		return
	end
	local streakDone = if s.Claimable then (s.Day - 1) else s.Day
	for i, box in boxes do
		local reward = s.Rewards[i];
		(box :: any).Amount.Text = tostring(reward.Coins or 0);
		(box :: any).Check.Text = if i <= streakDone then "CLAIMED" else ""
		(box :: any).Stroke.Color = if i == s.Day and s.Claimable then GOLD else DARK
	end
	claimButton.Visible = s.Claimable
	dailyInfo.Text = if s.Claimable
		then string.format("Streak: %d day(s). Day %d is ready!", s.Streak, s.Day)
		else string.format(
			"Streak: %d. Next reward in %dh %dm",
			s.Streak,
			s.NextIn // 3600,
			(s.NextIn % 3600) // 60
		)
end

claimButton.Activated:Connect(function()
	local r = DailyRemote:InvokeServer("Claim")
	if r.Ok then
		showToast(string.format("Day %d claimed: +%d coins!", r.Day, r.Reward.Coins or 0), GOLD)
	else
		showToast(r.Message)
	end
	refreshDaily()
end)

-- Shop panel: rows come from ReplicatedStorage.WaveKitShop, which the server builds from Config.
local catalog = ReplicatedStorage:WaitForChild("WaveKitShop")
local shopRows = {}
for _, entry in catalog:GetChildren() do
	local color = entry:GetAttribute("Color")
	table.insert(shopRows, {
		Order = (entry:GetAttribute("Order") :: number?) or 99,
		Title = (entry:GetAttribute("Title") :: string?) or entry.Name,
		Sub = (entry:GetAttribute("Sub") :: string?) or "",
		Price = (entry:GetAttribute("Price") :: string?) or "",
		Action = (entry:GetAttribute("Action") :: string?) or "Buy",
		Name = entry.Name,
		Color = if typeof(color) == "Color3" then color else Color3.fromRGB(60, 170, 110),
	})
end
table.sort(shopRows, function(a, b)
	return a.Order < b.Order
end)
local shopFrame, shopBody = panel("Shop", 72 + math.max(#shopRows, 1) * 62)
for i, row in shopRows do
	local y = (i - 1) * 62
	local card = make("Frame", {
		Position = UDim2.new(0, 0, 0, y),
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundColor3 = DARK,
		Parent = shopBody,
	}, { corner(10) })
	label({
		Text = row.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.new(0, 14, 0, 6),
		Size = UDim2.new(0.5, 0, 0, 24),
		Parent = card,
	})
	label({
		Text = row.Sub,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(180, 185, 200),
		Position = UDim2.new(0, 14, 0, 30),
		Size = UDim2.new(0.5, 0, 0, 16),
		Parent = card,
	})
	local buy = button(row.Price, row.Color, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0, 130, 0, 38),
		Parent = card,
	})
	buy.Activated:Connect(function()
		local r = ShopRemote:InvokeServer(row.Action, row.Name)
		if r.Message ~= "" then
			showToast(
				r.Message,
				if r.Ok then Color3.fromRGB(90, 230, 120) else Color3.fromRGB(255, 120, 120)
			)
		end
	end)
end

-- Side buttons
local dailyButton = button(
	"Daily",
	ACCENT,
	{ Position = UDim2.new(0, 16, 0.42, 0), Size = UDim2.new(0, 110, 0, 44), Parent = gui }
)
local shopButton = button(
	"Shop",
	Color3.fromRGB(60, 170, 110),
	{ Position = UDim2.new(0, 16, 0.42, 54), Size = UDim2.new(0, 110, 0, 44), Parent = gui }
)
dailyButton.Activated:Connect(function()
	shopFrame.Visible = false
	dailyFrame.Visible = not dailyFrame.Visible
	if dailyFrame.Visible then
		refreshDaily()
	end
end)
shopButton.Activated:Connect(function()
	dailyFrame.Visible = false
	shopFrame.Visible = not shopFrame.Visible
end)

-- Blaster -----------------------------------------------------------------------------------
local function hookTool(tool: Instance)
	if tool:IsA("Tool") and tool.Name == "Blaster" then
		tool.Activated:Connect(function()
			Fire:FireServer(mouse.Hit.Position)
		end)
	end
end
player.CharacterAdded:Connect(function(char)
	char.ChildAdded:Connect(hookTool)
end)
if player.Character then
	player.Character.ChildAdded:Connect(hookTool)
end

-- Shot tracer for everyone's shots.
ShotFx.OnClientEvent:Connect(function(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(120, 220, 255)
	beam.Size = Vector3.new(0.15, 0.15, length)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2)
	beam.Parent = workspace
	TweenService
		:Create(
			beam,
			TweenInfo.new(0.15),
			{ Transparency = 1, Size = Vector3.new(0.02, 0.02, length) }
		)
		:Play()
	task.delay(0.2, function()
		beam:Destroy()
	end)
end)
