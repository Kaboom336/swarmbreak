--!strict
--[[
	Shop: coin shop + gamepasses + developer products (Robux), all server-checked.

	What it handles
	  - Coin shop: prices live on the server, so a client can't buy something for free.
	  - Gamepasses: checks ownership on join and right after purchase; HasPass(player, "VIP").
	  - Developer products: ProcessReceipt that
	      * never pays twice for the same purchase (remembers PurchaseIds in saved data),
	      * waits for the player's data to load before paying,
	      * saves right after paying, and only tells Roblox "granted" once the save worked,
	        so a crash can't take the Robux and lose the reward.

	Setup (server Script), using the PlayerData module:
		local shop = Shop.new({
			Store = store,
			Items = {
				SpeedCoil = { Price = 250, Currency = "Coins", Grant = function(player, data)
					data.Inventory.SpeedCoil = true
				end },
			},
			GamePasses = {
				VIP = { Id = 123456, OnOwned = function(player) player:SetAttribute("VIP", true) end },
			},
			Products = {
				Coins500 = { Id = 654321, Grant = function(player, data) data.Coins += 500 end },
			},
		})
		shop:Start() -- creates ReplicatedStorage.Shop (RemoteFunction)

	Client:
		ReplicatedStorage.Shop:InvokeServer("Buy", "SpeedCoil")   -- coin purchase
		ReplicatedStorage.Shop:InvokeServer("Prompt", "VIP")      -- gamepass or product prompt

	Your Template needs: Receipts = {} (plus your currency fields).
]]

local Shop = {}
Shop.__index = Shop

-- How many recent PurchaseIds to remember per player. Roblox retries a receipt only for
-- recent purchases, so a short history is enough and keeps the save small.
Shop.ReceiptHistory = 50

export type Item = {
	Price: number,
	Currency: string, -- a number field in the player's data, e.g. "Coins"
	Grant: (Player, { [string]: any }) -> (),
	OneTime: boolean?, -- true: can only be bought once (tracked in data.Owned)
}
export type GamePass = { Id: number, OnOwned: ((Player) -> ())? }
export type Product = { Id: number, Grant: (Player, { [string]: any }) -> () }

export type Options = {
	Store: any, -- PlayerData store
	Items: { [string]: Item }?,
	GamePasses: { [string]: GamePass }?,
	Products: { [string]: Product }?,

	-- For tests only.
	FindPlayer: ((userId: number) -> Player?)?,
	OwnsPass: ((Player, number) -> boolean)?,
}

-- Roblox's answers for ProcessReceipt, kept as strings so tests run without Enum.
Shop.Granted = "PurchaseGranted"
Shop.NotYet = "NotProcessedYet"

function Shop.new(options: Options)
	return setmetatable(
		{ _options = options, _passes = {} :: { [Player]: { [string]: boolean } } },
		Shop
	)
end

-- Remember a PurchaseId, dropping the oldest once the list is full. Pure.
function Shop.rememberReceipt(receipts: { string }, purchaseId: string)
	table.insert(receipts, purchaseId)
	while #receipts > Shop.ReceiptHistory do
		table.remove(receipts, 1)
	end
end

-- Buy a coin-shop item. Returns { Ok, Message }.
function Shop.Buy(self: any, player: Player, itemName: any)
	local item = (self._options.Items or {})[itemName]
	if type(itemName) ~= "string" or not item then
		return { Ok = false, Message = "That item doesn't exist." }
	end
	local result = { Ok = false, Message = "Loading..." }
	self._options.Store:Update(player, function(data)
		data.Owned = data.Owned or {}
		if item.OneTime and data.Owned[itemName] then
			result = { Ok = false, Message = "You already own this." }
			return
		end
		local balance = data[item.Currency] or 0
		if balance < item.Price then
			result = {
				Ok = false,
				Message = string.format(
					"You need %d more %s.",
					item.Price - balance,
					item.Currency
				),
			}
			return
		end
		data[item.Currency] = balance - item.Price
		if item.OneTime then
			data.Owned[itemName] = true
		end
		item.Grant(player, data)
		result = { Ok = true, Message = "Purchased!" }
	end)
	return result
end

-- True when the player owns the gamepass (checked on join and after purchase).
function Shop.HasPass(self: any, player: Player, passName: string): boolean
	local owned = self._passes[player]
	return owned ~= nil and owned[passName] == true
end

function Shop._setPass(self: any, player: Player, passName: string)
	self._passes[player] = self._passes[player] or {}
	if self._passes[player][passName] then
		return
	end
	self._passes[player][passName] = true
	local pass = (self._options.GamePasses or {})[passName]
	if pass and pass.OnOwned then
		task.spawn(pass.OnOwned, player)
	end
end

function Shop._checkPasses(self: any, player: Player)
	local owns = self._options.OwnsPass
		or function(plr: Player, id: number): boolean
			local MarketplaceService = game:GetService("MarketplaceService")
			local ok, result =
				pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, plr.UserId, id)
			return ok and result == true
		end
	for name, pass in self._options.GamePasses or {} do
		if owns(player, pass.Id) then
			self:_setPass(player, name)
		end
	end
end

--[[
	Handle a developer product receipt. Returns Shop.Granted or Shop.NotYet.
	Roblox keeps retrying NotYet receipts (next join or a few minutes later), so returning
	NotYet whenever we aren't sure is always safe; returning Granted without saving is not.
]]
function Shop.ProcessReceipt(
	self: any,
	receipt: { PlayerId: number, ProductId: number, PurchaseId: string }
)
	local o = self._options
	local findPlayer = o.FindPlayer
		or function(userId: number): Player?
			return game:GetService("Players"):GetPlayerByUserId(userId)
		end
	local player = findPlayer(receipt.PlayerId)
	if not player then
		return Shop.NotYet -- they left; Roblox will retry next time they join
	end

	local product: Product? = nil
	for _, p in o.Products or {} do
		if p.Id == receipt.ProductId then
			product = p
		end
	end
	if not product then
		warn("Shop: no product set up for id", receipt.ProductId)
		return Shop.NotYet
	end

	local loaded = o.Store:Update(player, function(data)
		data.Receipts = data.Receipts or {}
		if table.find(data.Receipts, receipt.PurchaseId) then
			return -- already paid for this purchase; just make sure it's saved below
		end
		Shop.rememberReceipt(data.Receipts, receipt.PurchaseId);
		(product :: Product).Grant(player, data)
	end)
	if not loaded then
		return Shop.NotYet -- data not loaded yet; try again later
	end

	if not o.Store:Save(player) then
		return Shop.NotYet -- reward is in memory; the retry sees the PurchaseId and only saves
	end
	return Shop.Granted
end

-- Show a Robux prompt for a gamepass or product by name. The server picks the id.
function Shop.Prompt(self: any, player: Player, name: any)
	local MarketplaceService = game:GetService("MarketplaceService")
	local pass = (self._options.GamePasses or {})[name]
	local product = (self._options.Products or {})[name]
	local id = if pass then pass.Id elseif product then product.Id else nil
	if id == 0 then
		return { Ok = false, Message = "Not for sale yet." } -- placeholder id, set the real one
	end
	if pass then
		if self:HasPass(player, name) then
			return { Ok = false, Message = "You already own this." }
		end
		MarketplaceService:PromptGamePassPurchase(player, pass.Id)
	elseif product then
		MarketplaceService:PromptProductPurchase(player, product.Id)
	else
		return { Ok = false, Message = "That isn't for sale." }
	end
	return { Ok = true, Message = "" }
end

-- Wire up Roblox events and the client RemoteFunction. Call once from a server Script.
function Shop.Start(self: any)
	local Players = game:GetService("Players")
	local MarketplaceService = game:GetService("MarketplaceService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	Players.PlayerAdded:Connect(function(player)
		self:_checkPasses(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(self._checkPasses, self, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._passes[player] = nil
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		for name, pass in self._options.GamePasses or {} do
			if pass.Id == passId then
				self:_setPass(player, name)
			end
		end
	end)

	MarketplaceService.ProcessReceipt = function(receipt)
		local ok, decision = pcall(self.ProcessReceipt, self, receipt)
		if ok and decision == Shop.Granted then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = "Shop"
	remote.OnServerInvoke = function(player: Player, action: any, name: any)
		if action == "Buy" then
			return self:Buy(player, name)
		elseif action == "Prompt" then
			return self:Prompt(player, name)
		end
		return { Ok = false, Message = "Bad request." }
	end
	remote.Parent = ReplicatedStorage
end

return Shop
