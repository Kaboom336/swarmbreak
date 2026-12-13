--!strict
--[[
	Monetization: the "can't afford it? buy it in one tap" layer for any Roblox game.

	What it adds
	  - Smart shortfall prompt: a player clicks an item they can't afford, and instead of
	    "Not enough coins" they get the Robux prompt for the SMALLEST coin pack that covers
	    the difference. When the pack is paid, the item is bought for them automatically.
	  - Starter pack: a one-time, high-value bundle offered to new players after a short
	    delay (or the first time they come up short), at most once per session.
	  - Impulse items: cheap (under 10 Robux) developer products such as a shield or a revive.
	  - Safe receipts: every Robux purchase is paid once (PurchaseIds remembered in saved
	    data), waits for data to load, and only reports "granted" after a save.
	  - Analytics: Robux coin purchases are logged as economy events, so the Creator
	    Dashboard shows where coins come from.

	Works with any data system. Store only needs two functions:
	  Store:Update(player, function(data) ... end) -> boolean  -- edit live data, false if not loaded
	  Store:Save(player) -> boolean                             -- optional; true when saved
	The kit's PlayerData module already fits. For ProfileStore, see the README.

	Setup (server Script):
		local shopping = Monetization.new({
			Store = store,
			Currency = "Coins",
			Items = {
				SpeedCoil = { Price = 250, OneTime = true, Grant = function(player, data) ... end },
			},
			CoinPacks = {
				Coins100 = { Id = 111, Amount = 100 },
				Coins500 = { Id = 222, Amount = 500 },
				Coins1500 = { Id = 333, Amount = 1500 },
			},
			StarterPack = { Id = 444, OfferAfterSeconds = 45, Grant = function(player, data) ... end },
			Impulse = {
				Shield = { Id = 555, Grant = function(player, data) ... end },
			},
		})
		shopping:Start() -- creates ReplicatedStorage.Monetization (RemoteFunction)
		                 --     and ReplicatedStorage.MonetizationEvents (RemoteEvent)

	Client:
		Monetization:InvokeServer("Catalog")            -- items, packs, starter pack, prices
		Monetization:InvokeServer("Buy", "SpeedCoil")   -- buys, or prompts the right coin pack
		Monetization:InvokeServer("Prompt", "Shield")   -- Robux prompt for a pack/impulse/starter
		MonetizationEvents.OnClientEvent: { Type = "Offer" | "AutoBought" | "Granted", Name = ... }

	Already have a ProcessReceipt? Set InstallReceiptHandler = false and call
	shopping:HandleReceipt(receipt) from yours. It returns nil for products it doesn't own.

	Your Template needs: Receipts = {}, Owned = {} (plus your currency field).
]]

local Monetization = {}
Monetization.__index = Monetization

Monetization.Granted = "PurchaseGranted"
Monetization.NotYet = "NotProcessedYet"
Monetization.ReceiptHistory = 50
Monetization.PendingSeconds = 120 -- how long a "buy this after the pack" stays queued

export type Item = {
	Price: number,
	Grant: (Player, { [string]: any }) -> (),
	OneTime: boolean?,
	Currency: string?, -- defaults to Options.Currency
	Display: string?,
}
export type Pack = { Id: number, Amount: number, Robux: number?, Display: string? }
export type Product = {
	Id: number,
	Grant: (Player, { [string]: any }) -> (),
	Robux: number?,
	Display: string?,
	OfferAfterSeconds: number?, -- starter pack only; nil = only offer on first shortfall
}

export type Options = {
	Store: any,
	Currency: string?,
	Items: { [string]: Item }?,
	CoinPacks: { [string]: Pack }?,
	StarterPack: Product?,
	Impulse: { [string]: Product }?,
	InstallReceiptHandler: boolean?, -- default true
	FallbackReceipt: ((receipt: any) -> any)?, -- called for products this module doesn't own
	SimulateInStudio: boolean?, -- Id = 0 in Studio: show a labelled test-purchase panel, for testing

	-- For tests only.
	FindPlayer: ((userId: number) -> Player?)?,
	PromptProduct: ((Player, number) -> ())?,
	Clock: (() -> number)?,
	Notify: ((Player, { [string]: any }) -> ())?,
}

type Pending = { Item: string, Pack: string, Expires: number }

function Monetization.new(options: Options)
	return setmetatable({
		_options = options,
		_pending = {} :: { [Player]: Pending },
		_offered = {} :: { [Player]: boolean },
		_prices = {} :: { [number]: number },
	}, Monetization)
end

-- The smallest pack that covers the shortfall, or the biggest pack if none does. Pure.
function Monetization.pickPack(packs: { [string]: Pack }, shortfall: number): string?
	local best, bestAmount = nil, math.huge
	local biggest, biggestAmount = nil, -1
	for name, pack in packs do
		if pack.Amount >= shortfall and pack.Amount < bestAmount then
			best, bestAmount = name, pack.Amount
		end
		if pack.Amount > biggestAmount then
			biggest, biggestAmount = name, pack.Amount
		end
	end
	return best or biggest
end

function Monetization._currency(self: any, item: Item): string
	return item.Currency or self._options.Currency or "Coins"
end

function Monetization._clock(self: any): number
	return if self._options.Clock then self._options.Clock() else os.clock()
end

function Monetization._notify(self: any, player: Player, event: { [string]: any })
	if self._options.Notify then
		self._options.Notify(player, event)
	elseif self._events then
		self._events:FireClient(player, event)
	end
end

-- Spend coins on an item inside an Update. Returns a result table. Pure on `data`.
function Monetization._spend(self: any, player: Player, data: any, name: string): any
	local item: Item = (self._options.Items or {})[name]
	data.Owned = data.Owned or {}
	if item.OneTime and data.Owned[name] then
		return { Ok = false, Message = "You already own this." }
	end
	local currency = self:_currency(item)
	local balance = data[currency] or 0
	if balance < item.Price then
		return { Ok = false, Shortfall = item.Price - balance, Currency = currency }
	end
	data[currency] = balance - item.Price
	if item.OneTime then
		data.Owned[name] = true
	end
	item.Grant(player, data)
	return { Ok = true, Message = "Purchased!" }
end

--[[
	Buy an item with coins. If the player is short, queue the item and show the Robux prompt
	for the smallest coin pack that covers it. Returns { Ok, Message, Shortfall?, Pack? }.
]]
function Monetization.Buy(self: any, player: Player, name: any): any
	local items = self._options.Items or {}
	if type(name) ~= "string" or not items[name] then
		return { Ok = false, Message = "That item doesn't exist." }
	end
	local result: any = { Ok = false, Message = "Loading..." }
	self._options.Store:Update(player, function(data)
		result = self:_spend(player, data, name)
	end)
	if result.Ok or not result.Shortfall then
		return result
	end

	local packName = Monetization.pickPack(self._options.CoinPacks or {}, result.Shortfall)
	result.Message = string.format("You need %d more %s.", result.Shortfall, result.Currency)
	if packName then
		result.Pack = packName
		self._pending[player] = {
			Item = name,
			Pack = packName,
			Expires = self:_clock() + Monetization.PendingSeconds,
		}
		self:_prompt(player, packName)
	end
	-- First time a new player comes up short is the best moment for the starter pack.
	local starter = self._options.StarterPack
	if starter and starter.OfferAfterSeconds == nil then
		self:OfferStarterPack(player)
	end
	return result
end

-- Find what a product id belongs to. Returns kind ("Pack" | "Starter" | "Impulse"), name.
function Monetization._find(self: any, productId: number): (string?, string?)
	local o = self._options
	for name, pack in o.CoinPacks or {} do
		if pack.Id == productId then
			return "Pack", name
		end
	end
	if o.StarterPack and o.StarterPack.Id == productId then
		return "Starter", "StarterPack"
	end
	for name, product in o.Impulse or {} do
		if product.Id == productId then
			return "Impulse", name
		end
	end
	return nil, nil
end

function Monetization._idFor(self: any, name: string): number?
	local o = self._options
	if (o.CoinPacks or {})[name] then
		return o.CoinPacks[name].Id
	elseif name == "StarterPack" and o.StarterPack then
		return o.StarterPack.Id
	elseif (o.Impulse or {})[name] then
		return o.Impulse[name].Id
	end
	return nil
end

-- Show the Robux prompt for a pack, impulse item or the starter pack.
function Monetization._prompt(self: any, player: Player, name: string)
	local id = self:_idFor(name)
	if id == nil then
		return { Ok = false, Message = "That isn't for sale." }
	end
	if name == "StarterPack" then
		local owned = false
		self._options.Store:Update(player, function(data)
			owned = data.Owned ~= nil and data.Owned.StarterPack == true
		end)
		if owned then
			return { Ok = false, Message = "You already own this." }
		end
	end
	if id == 0 then
		if self._options.SimulateInStudio and game:GetService("RunService"):IsStudio() then
			-- Test path: no real product yet. The client shows a "test purchase" panel in place
			-- of Roblox's dialog; confirming it calls SimulateBuy below.
			self:_notify(player, {
				Type = "SimPrompt",
				Name = name,
				Display = self:_display(name),
				Robux = self:_robux(name),
			})
			return { Ok = true, Message = "" }
		end
		return { Ok = false, Message = "Not for sale yet." }
	end
	if self._options.PromptProduct then
		self._options.PromptProduct(player, id)
	else
		game:GetService("MarketplaceService"):PromptProductPurchase(player, id)
	end
	return { Ok = true, Message = "" }
end

function Monetization._display(self: any, name: string): string
	local o = self._options
	local p = (o.CoinPacks or {})[name] or (o.Impulse or {})[name]
	if name == "StarterPack" then
		p = o.StarterPack
	end
	local item = (o.Items or {})[name]
	return (p and p.Display) or (item and item.Display) or name
end

function Monetization._robux(self: any, name: string): number?
	local o = self._options
	local p = (o.CoinPacks or {})[name] or (o.Impulse or {})[name]
	if name == "StarterPack" then
		p = o.StarterPack
	end
	return p and (self._prices[p.Id] or p.Robux)
end

-- Studio test purchases only: the player confirmed the test panel, so act as if Roblox sent a receipt.
function Monetization.SimulateBuy(self: any, player: Player, name: string)
	if not (self._options.SimulateInStudio and game:GetService("RunService"):IsStudio()) then
		return
	end
	if self:_idFor(name) ~= 0 then
		return
	end
	self:HandleReceipt({
		PlayerId = player.UserId,
		ProductId = 0,
		PurchaseId = "studio-sim-" .. name .. "-" .. tostring(os.clock()),
		SimulatedName = name,
	})
end

-- Offer the starter pack once per session, if the player doesn't own it.
function Monetization.OfferStarterPack(self: any, player: Player)
	if not self._options.StarterPack or self._offered[player] then
		return
	end
	local owned = true
	self._options.Store:Update(player, function(data)
		owned = data.Owned ~= nil and data.Owned.StarterPack == true
	end)
	if owned then
		return
	end
	self._offered[player] = true
	self:_notify(player, { Type = "Offer", Name = "StarterPack" })
end

--[[
	Handle a developer product receipt. Returns Granted / NotYet, or nil when the product
	isn't one of ours (so it can sit alongside an existing ProcessReceipt).
]]
function Monetization.HandleReceipt(self: any, receipt: any): string?
	local o = self._options
	local kind, name = self:_find(receipt.ProductId)
	if receipt.SimulatedName then
		kind, name = nil, receipt.SimulatedName
		if (o.CoinPacks or {})[name] then
			kind = "Pack"
		elseif name == "StarterPack" then
			kind = "Starter"
		elseif (o.Impulse or {})[name] then
			kind = "Impulse"
		end
	end
	if not kind or not name then
		return nil
	end

	local findPlayer = o.FindPlayer
		or function(userId: number): Player?
			return game:GetService("Players"):GetPlayerByUserId(userId)
		end
	local player = findPlayer(receipt.PlayerId)
	if not player then
		return Monetization.NotYet
	end

	local autoBought: string? = nil
	local endingBalance = 0
	local fresh = false
	local loaded = o.Store:Update(player, function(data)
		data.Receipts = data.Receipts or {}
		data.Owned = data.Owned or {}
		if table.find(data.Receipts, receipt.PurchaseId) then
			return -- already paid; just make sure it's saved
		end
		fresh = true
		table.insert(data.Receipts, receipt.PurchaseId)
		while #data.Receipts > Monetization.ReceiptHistory do
			table.remove(data.Receipts, 1)
		end

		if kind == "Pack" then
			local currency = o.Currency or "Coins"
			data[currency] = (data[currency] or 0) + o.CoinPacks[name].Amount
			endingBalance = data[currency]
			-- Finish the purchase they were trying to make.
			local pending = self._pending[player]
			if pending and pending.Pack == name and self:_clock() <= pending.Expires then
				local r = self:_spend(player, data, pending.Item)
				if r.Ok then
					autoBought = pending.Item
				end
			end
		elseif kind == "Starter" then
			data.Owned.StarterPack = true
			o.StarterPack.Grant(player, data)
		else
			o.Impulse[name].Grant(player, data)
		end
	end)
	if not loaded then
		return Monetization.NotYet
	end
	if o.Store.Save and not o.Store:Save(player) then
		return Monetization.NotYet -- reward is in memory; the retry sees the PurchaseId and saves
	end

	if fresh then
		if autoBought then
			self._pending[player] = nil
			self:_notify(
				player,
				{ Type = "AutoBought", Name = autoBought, Display = self:_display(autoBought) }
			)
		end
		self:_notify(player, {
			Type = "Granted",
			Name = name,
			Display = self:_display(name),
			Auto = autoBought ~= nil,
		})
		if kind == "Pack" then
			self:_logEconomy(player, name, o.CoinPacks[name].Amount, endingBalance)
		end
	end
	return Monetization.Granted
end

function Monetization._logEconomy(
	self: any,
	player: Player,
	sku: string,
	amount: number,
	ending: number
)
	if self._options.FindPlayer then
		return -- tests
	end
	pcall(function()
		game:GetService("AnalyticsService"):LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			self._options.Currency or "Coins",
			amount,
			ending,
			Enum.AnalyticsEconomyTransactionType.IAP.Name,
			sku
		)
	end)
end

-- Everything the client needs to draw the shop, with real Robux prices when available.
function Monetization.Catalog(self: any, player: Player)
	local o = self._options
	local owned: { [string]: boolean } = {}
	self._options.Store:Update(player, function(data)
		owned = table.clone(data.Owned or {})
	end)
	local function robux(p: any): number?
		return self._prices[p.Id] or p.Robux
	end
	local out = { Currency = o.Currency or "Coins", Items = {}, Packs = {}, Impulse = {} }
	for name, item in o.Items or {} do
		table.insert(out.Items, {
			Name = name,
			Display = item.Display or name,
			Price = item.Price,
			Owned = owned[name] == true,
		})
	end
	for name, pack in o.CoinPacks or {} do
		table.insert(out.Packs, {
			Name = name,
			Display = pack.Display or name,
			Amount = pack.Amount,
			Robux = robux(pack),
		})
	end
	for name, p in o.Impulse or {} do
		table.insert(out.Impulse, { Name = name, Display = p.Display or name, Robux = robux(p) })
	end
	table.sort(out.Items, function(a, b)
		return a.Price < b.Price
	end)
	table.sort(out.Packs, function(a, b)
		return a.Amount < b.Amount
	end)
	if o.StarterPack then
		out.StarterPack = {
			Display = o.StarterPack.Display or "Starter Pack",
			Robux = robux(o.StarterPack),
			Owned = owned.StarterPack == true,
		}
	end
	return out
end

-- Fetch real prices from Roblox once, so the shop never shows a stale number.
function Monetization._loadPrices(self: any)
	local MarketplaceService = game:GetService("MarketplaceService")
	local o = self._options
	local all: { any } = {}
	for _, p in o.CoinPacks or {} do
		table.insert(all, p)
	end
	for _, p in o.Impulse or {} do
		table.insert(all, p)
	end
	if o.StarterPack then
		table.insert(all, o.StarterPack)
	end
	for _, p in all do
		if p.Id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(
					MarketplaceService.GetProductInfo,
					MarketplaceService,
					p.Id,
					Enum.InfoType.Product
				)
				if ok and info and info.PriceInRobux then
					self._prices[p.Id] = info.PriceInRobux
				end
			end)
		end
	end
end

-- Wire up Roblox events and the remotes. Call once from a server Script.
function Monetization.Start(self: any)
	local Players = game:GetService("Players")
	local MarketplaceService = game:GetService("MarketplaceService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local o = self._options

	self:_loadPrices()

	local events = Instance.new("RemoteEvent")
	events.Name = "MonetizationEvents"
	events.Parent = ReplicatedStorage
	self._events = events

	local remote = Instance.new("RemoteFunction")
	remote.Name = "Monetization"
	remote.OnServerInvoke = function(player: Player, action: any, name: any)
		if action == "Catalog" then
			return self:Catalog(player)
		elseif action == "Buy" then
			return self:Buy(player, name)
		elseif action == "Prompt" and type(name) == "string" then
			return self:_prompt(player, name)
		elseif action == "SimBuy" and type(name) == "string" then
			self:SimulateBuy(player, name)
			return { Ok = true, Message = "" }
		elseif action == "SimCancel" then
			self._pending[player] = nil
			return { Ok = true, Message = "" }
		end
		return { Ok = false, Message = "Bad request." }
	end
	remote.Parent = ReplicatedStorage

	if o.InstallReceiptHandler ~= false then
		MarketplaceService.ProcessReceipt = function(receipt)
			local ok, decision = pcall(self.HandleReceipt, self, receipt)
			if ok and decision == nil and o.FallbackReceipt then
				return o.FallbackReceipt(receipt)
			end
			if ok and decision == Monetization.Granted then
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			if not ok then
				warn("Monetization: receipt error", decision)
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end

	-- Closing the prompt without buying drops the queued item.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, _, purchased)
		if purchased then
			return
		end
		local player = Players:GetPlayerByUserId(userId)
		if player then
			self._pending[player] = nil
		end
	end)

	local starter = o.StarterPack
	local function onJoin(player: Player)
		if starter and starter.OfferAfterSeconds then
			task.delay(starter.OfferAfterSeconds, function()
				if player.Parent then
					self:OfferStarterPack(player)
				end
			end)
		end
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		task.spawn(onJoin, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._pending[player] = nil
		self._offered[player] = nil
	end)
end

return Monetization
