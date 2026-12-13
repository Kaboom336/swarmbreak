--!strict
-- After-mode HUD for the Monetization module: coin counter with a "+" button, a shop with a
-- starter-pack banner, coin items, coin packs, a 5 Robux impulse button, and the popups that
-- turn "not enough coins" into a sale. Plain code-built UI, no imported assets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

if workspace:GetAttribute("DemoMode") == "Before" then
	return
end

local player = Players.LocalPlayer
local Remote = ReplicatedStorage:WaitForChild("Monetization") :: RemoteFunction
local Events = ReplicatedStorage:WaitForChild("MonetizationEvents") :: RemoteEvent

local DARK = Color3.fromRGB(22, 24, 32)
local PANEL = Color3.fromRGB(34, 37, 48)
local GOLD = Color3.fromRGB(255, 196, 60)
local GREEN = Color3.fromRGB(60, 200, 120)
local ROBUX = Color3.fromRGB(0, 176, 111)
local PINK = Color3.fromRGB(255, 80, 140)
local WHITE = Color3.new(1, 1, 1)

local gui = Instance.new("ScreenGui")
gui.Name = "MonetizationHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
-- Sibling: children always draw over their parent, so raised panels keep their text visible.
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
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
local function corner(r: number)
	return make("UICorner", { CornerRadius = UDim.new(0, r) })
end
local function text(props: { [string]: any }): TextLabel
	local base: { [string]: any } = {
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
-- A quick "pop" so the eye goes where we want it. Uses a UIScale so layouts don't shift.
local function scaleOf(g: GuiObject): UIScale
	local found = g:FindFirstChildOfClass("UIScale")
	if found then
		return found
	end
	local sc = Instance.new("UIScale")
	sc.Parent = g
	return sc
end
local function pop(gui_: GuiObject, from: number?)
	local sc = scaleOf(gui_)
	sc.Scale = from or 1.15
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end
-- Panels grow in from small with a little overshoot.
local function openPanel(g: GuiObject)
	g.Visible = true
	pop(g, 0.6)
end

-- Sounds: built-in client sounds, no uploaded assets needed.
local function sfx(id: string, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.PlaybackSpeed = pitch
	SoundService:PlayLocalSound(s)
	task.delay(3, function()
		s:Destroy()
	end)
end
local function clickSfx()
	sfx("rbxasset://sounds/clickfast.wav", 0.5, 1.1)
end
local function coinSfx()
	sfx("rbxasset://sounds/electronicpingshort.wav", 0.35, 1.6)
end
local function unlockSfx()
	sfx("rbxasset://sounds/electronicpingshort.wav", 0.7, 1)
	task.delay(0.12, sfx, "rbxasset://sounds/electronicpingshort.wav", 0.7, 1.26)
	task.delay(0.24, sfx, "rbxasset://sounds/electronicpingshort.wav", 0.8, 1.5)
end

local function button(label: string, color: Color3, props: { [string]: any }): TextButton
	local base: { [string]: any } = {
		Text = label,
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextColor3 = WHITE,
		TextScaled = true,
	}
	for k, v in props do
		base[k] = v
	end
	local b = make("TextButton", base, {
		corner(10),
		make("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }),
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(WHITE, Color3.fromRGB(200, 200, 200)),
		}),
	})
	b.MouseButton1Down:Connect(function()
		TweenService:Create(scaleOf(b), TweenInfo.new(0.06), { Scale = 0.92 }):Play()
	end)
	b.MouseButton1Up:Connect(function()
		TweenService:Create(scaleOf(b), TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
	end)
	b.Activated:Connect(clickSfx)
	return b
end
-- Unlock burst: sparkles around the character, a quick FOV punch and a gold screen flash.
local flash: Frame
local function burst()
	unlockSfx()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local att = Instance.new("Attachment")
		att.Parent = root
		local p = Instance.new("ParticleEmitter")
		p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		p.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 120, 200))
		p.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		p.Lifetime = NumberRange.new(0.6, 1.1)
		p.Speed = NumberRange.new(14, 26)
		p.SpreadAngle = Vector2.new(180, 180)
		p.Drag = 4
		p.LightEmission = 1
		p.Rate = 0
		p.Parent = att
		p:Emit(80)
		task.delay(2, function()
			att:Destroy()
		end)
	end
	local cam = workspace.CurrentCamera
	if cam then
		local fov = cam.FieldOfView
		TweenService
			:Create(cam, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { FieldOfView = fov + 10 })
			:Play()
		task.delay(0.12, function()
			TweenService
				:Create(cam, TweenInfo.new(0.5, Enum.EasingStyle.Back), { FieldOfView = fov })
				:Play()
		end)
	end
	if flash then
		flash.BackgroundTransparency = 0.55
		TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end
end

flash = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 215, 100),
	BackgroundTransparency = 1,
	ZIndex = 30,
	Active = false,
	Parent = gui,
})

-- Toasts (center, big for good news) -------------------------------------------------------
local toast = text({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.3),
	Size = UDim2.new(0.5, 0, 0, 44),
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	ZIndex = 20,
	Parent = gui,
})
local toastId = 0
local function showToast(msg: string, color: Color3?)
	toastId += 1
	local id = toastId
	toast.Text = msg
	toast.TextColor3 = color or WHITE
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.4
	pop(toast)
	task.delay(2.8, function()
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

-- Coin counter with "+" (top left) -----------------------------------------------------------
local counter = make("Frame", {
	Position = UDim2.new(0, 16, 0, 72), -- below Roblox's top bar buttons
	Size = UDim2.new(0, 200, 0, 48),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.1,
	Parent = gui,
}, { corner(12) })
local coinsText = text({
	Position = UDim2.new(0, 12, 0, 8),
	Size = UDim2.new(1, -70, 1, -16),
	TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "0",
	Parent = counter,
})
local plus = button("+", ROBUX, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -6, 0.5, 0),
	Size = UDim2.new(0, 40, 0, 38),
	Parent = counter,
})
task.spawn(function()
	local stats = player:WaitForChild("leaderstats")
	local coins = stats:WaitForChild("Coins") :: NumberValue
	-- The number rolls up to the new value instead of jumping, with a floating "+N".
	local shown = Instance.new("NumberValue")
	shown.Value = coins.Value
	shown.Changed:Connect(function(v: number)
		coinsText.Text = string.format("%d coins", math.floor(v + 0.5))
	end)
	coinsText.Text = string.format("%d coins", coins.Value)
	local last = coins.Value
	coins.Changed:Connect(function()
		local delta = coins.Value - last
		last = coins.Value
		local t = math.clamp(math.abs(delta) / 60, 0.25, 0.9)
		TweenService:Create(shown, TweenInfo.new(t, Enum.EasingStyle.Quad), { Value = coins.Value })
			:Play()
		pop(counter, 1.12)
		if delta > 0 then
			coinSfx()
			local f = text({
				Text = "+" .. delta,
				TextColor3 = GOLD,
				TextStrokeTransparency = 0.3,
				Position = UDim2.new(0, 210, 0, 6),
				Size = UDim2.new(0, 90, 0, 36),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = counter,
			})
			TweenService:Create(f, TweenInfo.new(0.9, Enum.EasingStyle.Quad), {
				Position = UDim2.new(0, 210, 0, -30),
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
			task.delay(1, function()
				f:Destroy()
			end)
		end
	end)
end)

-- Shop panel ---------------------------------------------------------------------------------
local shop = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.new(0, 600, 0, 420),
	BackgroundColor3 = PANEL,
	Visible = false,
	ZIndex = 5,
	Parent = gui,
}, { corner(18), make("UIStroke", { Color = GOLD, Thickness = 2 }) })
text({
	Text = "SHOP",
	Position = UDim2.new(0, 0, 0, 10),
	Size = UDim2.new(1, 0, 0, 34),
	Parent = shop,
})
button("X", Color3.fromRGB(200, 60, 70), {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 10),
	Size = UDim2.new(0, 34, 0, 34),
	Parent = shop,
}).Activated:Connect(function()
	shop.Visible = false
end)
local body = make("Frame", {
	Position = UDim2.new(0, 16, 0, 54),
	Size = UDim2.new(1, -32, 1, -70),
	BackgroundTransparency = 1,
	Parent = shop,
})

local function feedback(r: any)
	if r and r.Message and r.Message ~= "" then
		local color = if r.Ok then GREEN else Color3.fromRGB(255, 140, 140)
		if not r.Ok and r.Pack then
			showToast(r.Message .. " Grab a coin pack and it's yours!", GOLD)
		else
			showToast(r.Message, color)
			if r.Ok and r.Message == "Purchased!" then
				burst()
			end
		end
	end
end

local function card(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	title: string,
	sub: string
)
	local c = make("Frame", {
		Position = UDim2.new(0, x, 0, y),
		Size = UDim2.new(0, w, 0, h),
		BackgroundColor3 = DARK,
		Parent = parent,
	}, { corner(12) })
	text({
		Text = title,
		Position = UDim2.new(0, 8, 0, 6),
		Size = UDim2.new(1, -16, 0, 22),
		Parent = c,
	})
	text({
		Text = sub,
		Font = Enum.Font.Gotham,
		TextColor3 = Color3.fromRGB(180, 185, 200),
		Position = UDim2.new(0, 8, 0, 30),
		Size = UDim2.new(1, -16, 0, 16),
		Parent = c,
	})
	return c
end

local function drawShop()
	for _, child in body:GetChildren() do
		child:Destroy()
	end
	local cat = Remote:InvokeServer("Catalog")
	local y = 0
	-- Starter pack banner on top, only while they don't own it.
	if cat.StarterPack and not cat.StarterPack.Owned then
		local banner =
			card(body, 0, 0, 568, 70, "BEST VALUE  -  ONE TIME ONLY", cat.StarterPack.Display)
		banner.BackgroundColor3 = Color3.fromRGB(70, 30, 110)
		make("UIStroke", { Color = PINK, Thickness = 2, Parent = banner })
		button(string.format("R$ %d", cat.StarterPack.Robux or 0), ROBUX, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0, 120, 0, 44),
			Parent = banner,
		}).Activated:Connect(function()
			feedback(Remote:InvokeServer("Prompt", "StarterPack"))
		end)
		y = 82
	end
	-- Coin items
	for i, item in cat.Items do
		local c =
			card(body, (i - 1) * 290, y, 278, 96, item.Display, if item.Owned then "Owned" else "")
		local b = button(
			if item.Owned then "OWNED" else string.format("%d coins", item.Price),
			if item.Owned then Color3.fromRGB(80, 80, 90) else GREEN,
			{ Position = UDim2.new(0, 8, 1, -44), Size = UDim2.new(1, -16, 0, 36), Parent = c }
		)
		b.Activated:Connect(function()
			if not item.Owned then
				feedback(Remote:InvokeServer("Buy", item.Name))
				task.delay(0.3, drawShop)
			end
		end)
	end
	y += 108
	-- Coin packs
	for i, pack in cat.Packs do
		local c = card(
			body,
			(i - 1) * 192,
			y,
			180,
			96,
			pack.Display,
			string.format("+%d coins", pack.Amount)
		)
		button(string.format("R$ %d", pack.Robux or 0), ROBUX, {
			Position = UDim2.new(0, 8, 1, -44),
			Size = UDim2.new(1, -16, 0, 36),
			Parent = c,
		}).Activated:Connect(function()
			feedback(Remote:InvokeServer("Prompt", pack.Name))
		end)
	end
end

local function openShop()
	openPanel(shop)
	drawShop()
end
plus.Activated:Connect(openShop)

local shopButton = button("SHOP", GREEN, {
	Position = UDim2.new(0, 16, 0.42, 54),
	Size = UDim2.new(0, 110, 0, 44),
	Parent = gui,
})
shopButton.Activated:Connect(function()
	if shop.Visible then
		shop.Visible = false
	else
		openShop()
	end
end)

-- Impulse button (bottom right): cheap, one tap, always in reach ---------------------------
task.spawn(function()
	local cat = Remote:InvokeServer("Catalog")
	for i, item in cat.Impulse do
		button(string.format("%s  R$ %d", item.Display, item.Robux or 0), PINK, {
			-- Right edge, above the middle: clear of mobile jump and action buttons.
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -16, 0.45, (i - 1) * 54),
			Size = UDim2.new(0, 220, 0, 46),
			Parent = gui,
		}).Activated:Connect(function()
			feedback(Remote:InvokeServer("Prompt", item.Name))
		end)
	end
end)

-- Starter pack offer popup -------------------------------------------------------------------
local offer = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(0, 420, 0, 230),
	BackgroundColor3 = Color3.fromRGB(50, 24, 84),
	Visible = false,
	ZIndex = 10,
	Parent = gui,
}, { corner(18), make("UIStroke", { Color = PINK, Thickness = 3 }) })
text({
	Text = "NEW PLAYER OFFER",
	Position = UDim2.new(0, 0, 0, 16),
	Size = UDim2.new(1, 0, 0, 34),
	Parent = offer,
})
local offerSub = text({
	Font = Enum.Font.Gotham,
	Position = UDim2.new(0, 20, 0, 60),
	Size = UDim2.new(1, -40, 0, 50),
	TextWrapped = true,
	Parent = offer,
})
local offerBuy = button("R$ 49", ROBUX, {
	Position = UDim2.new(0.08, 0, 1, -76),
	Size = UDim2.new(0.5, 0, 0, 52),
	Parent = offer,
})
button("Not now", Color3.fromRGB(70, 70, 85), {
	Position = UDim2.new(0.62, 0, 1, -76),
	Size = UDim2.new(0.3, 0, 0, 52),
	Parent = offer,
}).Activated:Connect(function()
	offer.Visible = false
end)
offerBuy.Activated:Connect(function()
	offer.Visible = false
	feedback(Remote:InvokeServer("Prompt", "StarterPack"))
end)

-- Studio test purchase panel (only when product ids are still 0). Real ids show Roblox's own dialog.
local sim = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.new(0, 380, 0, 190),
	BackgroundColor3 = Color3.fromRGB(28, 30, 38),
	Visible = false,
	ZIndex = 15,
	Parent = gui,
}, { corner(16), make("UIStroke", { Color = ROBUX, Thickness = 3 }) })
local simTitle =
	text({ Position = UDim2.new(0, 16, 0, 16), Size = UDim2.new(1, -32, 0, 34), Parent = sim })
local simPrice = text({
	Position = UDim2.new(0, 16, 0, 56),
	Size = UDim2.new(1, -32, 0, 30),
	TextColor3 = ROBUX,
	Parent = sim,
})
text({
	Text = "Studio test purchase - no Robux charged",
	Font = Enum.Font.Gotham,
	TextColor3 = Color3.fromRGB(150, 155, 170),
	Position = UDim2.new(0, 16, 1, -24),
	Size = UDim2.new(1, -32, 0, 16),
	Parent = sim,
})
local simName = ""
button("Buy", ROBUX, {
	Position = UDim2.new(0.06, 0, 1, -82),
	Size = UDim2.new(0.56, 0, 0, 48),
	Parent = sim,
}).Activated:Connect(function()
	sim.Visible = false
	Remote:InvokeServer("SimBuy", simName)
end)
button("Cancel", Color3.fromRGB(70, 70, 85), {
	Position = UDim2.new(0.66, 0, 1, -82),
	Size = UDim2.new(0.28, 0, 0, 48),
	Parent = sim,
}).Activated:Connect(function()
	sim.Visible = false
	Remote:InvokeServer("SimCancel")
end)

Events.OnClientEvent:Connect(function(e: any)
	if e.Type == "Offer" and e.Name == "StarterPack" then
		local cat = Remote:InvokeServer("Catalog")
		if cat.StarterPack and not cat.StarterPack.Owned then
			offerSub.Text = cat.StarterPack.Display
			offerBuy.Text = string.format("R$ %d", cat.StarterPack.Robux or 0)
			openPanel(offer)
			sfx("rbxasset://sounds/electronicpingshort.wav", 0.5, 0.8)
		end
	elseif e.Type == "SimPrompt" then
		simName = e.Name
		simTitle.Text = e.Display
		simPrice.Text = string.format("R$ %d", e.Robux or 0)
		offer.Visible = false
		openPanel(sim)
	elseif e.Type == "AutoBought" then
		showToast(string.upper(e.Display or e.Name) .. " UNLOCKED!", GOLD)
		burst()
		if shop.Visible then
			drawShop()
		end
	elseif e.Type == "Granted" then
		if e.Name == "StarterPack" then
			showToast("Starter Pack claimed!", GOLD)
			burst()
		elseif not e.Auto then
			showToast((e.Display or e.Name) .. "!", PINK)
		end
		if shop.Visible then
			drawShop()
		end
	elseif e.Type == "Result" then
		feedback(e)
	end
end)
