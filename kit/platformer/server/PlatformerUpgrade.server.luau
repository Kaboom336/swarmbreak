--!strict
-- Monetization + first 90 seconds upgrade, dropped into Roblox's official Platformer template.
-- Nothing in the template was changed: this script only reads the template's leaderstats Coins.
--
-- DemoMode (Workspace > Attributes, set before pressing Play):
--   "Before": the template plus a typical shop. Click something you can't afford and you get
--             "Not enough coins." and nothing else.
--   "After":  shop stands next to spawn, coin counter with "+", the smallest coin pack that covers
--             the gap pops up and the item buys itself once paid, starter pack offer, a 5 Robux
--             "Skip to the top" button, and a guided first minute (hint + beam to the first coin).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Kit = ServerScriptService:WaitForChild("Kit")
local Monetization = require(Kit.Monetization)
local Onboarding = require(Kit.Onboarding)
local Shop = require(Kit.Shop)
local Stands = require(script.Parent.Stands)

local MODE = if workspace:GetAttribute("DemoMode") == "Before" then "Before" else "After"
workspace:SetAttribute("DemoMode", MODE)
print("Demo mode:", MODE, "(change Workspace > Attributes > DemoMode, then press Play)")

--[[
	Data adapter. The template keeps coins only in leaderstats, so this store reads and writes
	leaderstats.Coins and keeps purchases in memory. This is the whole point of the module: it
	plugs into whatever a game already has. In a client's game, Update/Save call their own data
	module (ProfileStore, DataStore2, ...) instead, so purchases are saved.
]]
local extra: { [Player]: { [string]: any } } = {}
local store = {}
function store.Update(_, player: Player, fn: ({ [string]: any }) -> ()): boolean
	local leaderstats = player:FindFirstChild("leaderstats")
	local coins = leaderstats and leaderstats:FindFirstChild("Coins") :: IntValue?
	if not coins then
		return false
	end
	local data: { [string]: any } = extra[player]
		or { Owned = {}, Receipts = {}, OnboardingDone = false }
	extra[player] = data
	data.Coins = coins.Value
	fn(data)
	coins.Value = data.Coins
	return true
end
function store.Save(_, _player: Player): boolean
	return true -- demo place: no DataStore. A real game saves here.
end
Players.PlayerRemoving:Connect(function(player)
	extra[player] = nil
end)

-- Cosmetics ---------------------------------------------------------------------------------
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 70)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 200, 60)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 230, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(70, 160, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 90, 255)),
})

local function addTrail(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or char:FindFirstChild("RainbowTrail") then
		return
	end
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 0.9, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -0.9, 0)
	bottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "RainbowTrail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = RAINBOW
	trail.Lifetime = 0.7
	trail.LightEmission = 0.7
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = char
end

local function addAura(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or char:FindFirstChild("GoldenAura") then
		return
	end
	local aura = Instance.new("ParticleEmitter")
	aura.Name = "GoldenAura"
	aura.Color = ColorSequence.new(Color3.fromRGB(255, 210, 80))
	aura.LightEmission = 1
	aura.Size = NumberSequence.new(0.35, 0)
	aura.Lifetime = NumberRange.new(0.6, 1.2)
	aura.Rate = 30
	aura.Speed = NumberRange.new(1, 3)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Parent = root
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 210, 80)
	light.Range = 10
	light.Brightness = 1.5
	light.Parent = root
	local marker = Instance.new("BoolValue")
	marker.Name = "GoldenAura"
	marker.Parent = char
end

local function applyOwned(player: Player)
	local char = player.Character
	local data = extra[player]
	if not char or not data then
		return
	end
	if data.Owned.RainbowTrail then
		addTrail(char)
	end
	if data.Owned.GoldenAura then
		addAura(char)
	end
end

local coinItems: { [string]: any } = {
	RainbowTrail = {
		Price = 25,
		Currency = "Coins",
		OneTime = true,
		Display = "Rainbow Trail",
		Grant = function(player: Player)
			task.defer(applyOwned, player)
		end,
	},
	GoldenAura = {
		Price = 60,
		Currency = "Coins",
		OneTime = true,
		Display = "Golden Aura",
		Grant = function(player: Player)
			task.defer(applyOwned, player)
		end,
	},
}

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		applyOwned(player)
	end)
end)

-- The spot at the top of the tower (highest coin) for "Skip to the top".
local function topSpot(): Vector3
	local best = Vector3.new(0, 10, 0)
	for _, coin in CollectionService:GetTagged("Coin") do
		if coin:IsA("BasePart") and coin.Position.Y > best.Y then
			best = coin.Position
		end
	end
	return best + Vector3.new(0, 4, 0)
end

-- Before -------------------------------------------------------------------------------------
if MODE == "Before" then
	local shop = Shop.new({ Store = store, Items = coinItems })
	shop:Start()
	return
end

-- After --------------------------------------------------------------------------------------
-- Developer product ids: Creator Dashboard > your experience > Monetization > Developer Products.
-- Left at 0, Studio simulates the purchase (labelled "Simulated") so it can be tested right away.
local monetization = Monetization.new({
	Store = store,
	Currency = "Coins",
	Items = coinItems,
	CoinPacks = {
		Coins25 = { Id = 0, Amount = 25, Robux = 15, Display = "25 Coins" },
		Coins100 = { Id = 0, Amount = 100, Robux = 49, Display = "100 Coins" },
		Coins300 = { Id = 0, Amount = 300, Robux = 99, Display = "300 Coins" },
	},
	StarterPack = {
		Id = 0,
		Robux = 49,
		Display = "Starter Pack: Rainbow Trail + 100 Coins",
		OfferAfterSeconds = 45,
		Grant = function(player, data)
			data.Coins += 100
			data.Owned.RainbowTrail = true
			task.defer(applyOwned, player)
		end,
	},
	Impulse = {
		SkipToTop = {
			Id = 0,
			Robux = 5,
			Display = "Skip to the top",
			Grant = function(player)
				local char = player.Character
				if char then
					char:PivotTo(CFrame.new(topSpot()))
				end
			end,
		},
	},
	SimulateInStudio = true,
})
monetization:Start()

local events = ReplicatedStorage:WaitForChild("MonetizationEvents") :: RemoteEvent
local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation")
local origin = if spawn then spawn.Position else Vector3.zero
local trailPad, trailPrompt = Stands.build(
	"RainbowTrail",
	"Rainbow Trail",
	"25 coins",
	Color3.fromRGB(190, 90, 255),
	origin + Vector3.new(-12, -0.5, 10)
)
local _, auraPrompt = Stands.build(
	"GoldenAura",
	"Golden Aura",
	"60 coins",
	Color3.fromRGB(255, 196, 60),
	origin + Vector3.new(12, -0.5, 10)
)

local onboarding: any = nil
for itemName, prompt in { RainbowTrail = trailPrompt, GoldenAura = auraPrompt } do
	(prompt :: ProximityPrompt).Triggered:Connect(function(player)
		local r = monetization:Buy(player, itemName)
		events:FireClient(
			player,
			{ Type = "Result", Ok = r.Ok, Message = r.Message, Pack = r.Pack }
		)
		if onboarding then
			onboarding:Complete(player, "Shop")
		end
	end)
end

-- First 90 seconds: point at the nearest coin, then at the shop.
local function nearestCoin(): BasePart?
	local best, bestDist = nil, math.huge
	for _, coin in CollectionService:GetTagged("Coin") do
		if coin:IsA("BasePart") then
			local d = (coin.Position - origin).Magnitude
			if d < bestDist then
				best, bestDist = coin, d
			end
		end
	end
	return best
end

onboarding = Onboarding.new({
	Store = store,
	Steps = {
		{ Id = "Coin", Text = "Grab your first coin! Follow the glow", Target = nearestCoin() },
		{
			Id = "Shop",
			Text = "Spend coins: check out the Rainbow Trail",
			Target = trailPad,
			Radius = 7,
		},
	},
})
onboarding:Start()

-- Finish the coin step the moment their coin count goes up.
local function watchCoins(player: Player)
	local leaderstats = player:WaitForChild("leaderstats", 10)
	local coins = leaderstats and leaderstats:WaitForChild("Coins", 10) :: IntValue?
	if coins then
		local last = coins.Value
		coins.Changed:Connect(function(value)
			if value > last then
				onboarding:Complete(player, "Coin")
			end
			last = value
		end)
	end
end
Players.PlayerAdded:Connect(watchCoins)
for _, player in Players:GetPlayers() do
	task.spawn(watchCoins, player)
end
