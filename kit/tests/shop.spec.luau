local Shop = load("Shop")

-- Stand-in PlayerData store for one player. saveOk controls whether Save works.
local function fakeStore(data)
	local store = { saveOk = true, saves = 0 }
	function store:Update(_, fn)
		if not data then
			return false
		end
		fn(data)
		return true
	end
	function store:Save(_)
		self.saves += 1
		return self.saveOk
	end
	return store
end

local PLAYER = { UserId = 1 }

local function setup(data)
	local store = fakeStore(data)
	local shop = Shop.new({
		Store = store,
		Items = {
			Coil = {
				Price = 100,
				Currency = "Coins",
				OneTime = true,
				Grant = function(_, d)
					d.HasCoil = true
				end,
			},
		},
		GamePasses = { VIP = { Id = 11 } },
		Products = {
			Coins500 = {
				Id = 22,
				Grant = function(_, d)
					d.Coins += 500
				end,
			},
		},
		FindPlayer = function(userId)
			return if userId == 1 then PLAYER else nil
		end,
		OwnsPass = function(_, id)
			return id == 11
		end,
	})
	return shop, store
end

local function receipt(id)
	return { PlayerId = 1, ProductId = 22, PurchaseId = id }
end

test("buying with enough coins takes the price and grants the item", function()
	local data = { Coins = 150 }
	local shop = setup(data)
	eq(shop:Buy(PLAYER, "Coil").Ok, true, "bought")
	eq(data.Coins, 50, "charged")
	eq(data.HasCoil, true, "granted")
	eq(shop:Buy(PLAYER, "Coil").Ok, false, "one-time item")
end)

test("buying without enough coins changes nothing", function()
	local data = { Coins = 40 }
	local r = setup(data):Buy(PLAYER, "Coil")
	eq(r.Ok, false, "refused")
	eq(r.Message, "You need 60 more Coins.", "message")
	eq(data.Coins, 40, "not charged")
end)

test("unknown items are refused", function()
	eq(setup({ Coins = 999 }):Buy(PLAYER, "FreeStuff").Ok, false, "refused")
end)

test("a receipt pays once even if Roblox sends it twice", function()
	local data = { Coins = 0, Receipts = {} }
	local shop = setup(data)
	eq(shop:ProcessReceipt(receipt("a")), Shop.Granted, "first")
	eq(shop:ProcessReceipt(receipt("a")), Shop.Granted, "repeat")
	eq(data.Coins, 500, "paid once")
end)

test("a failed save returns NotYet, and the retry does not pay again", function()
	local data = { Coins = 0, Receipts = {} }
	local shop, store = setup(data)
	store.saveOk = false
	eq(shop:ProcessReceipt(receipt("b")), Shop.NotYet, "save failed")
	store.saveOk = true
	eq(shop:ProcessReceipt(receipt("b")), Shop.Granted, "retry saved")
	eq(data.Coins, 500, "paid once")
end)

test("a receipt waits while data is not loaded or the player is gone", function()
	eq(setup(nil):ProcessReceipt(receipt("c")), Shop.NotYet, "not loaded")
	local r =
		setup({ Coins = 0 }):ProcessReceipt({ PlayerId = 2, ProductId = 22, PurchaseId = "d" })
	eq(r, Shop.NotYet, "player gone")
end)

test("receipt history stays capped", function()
	local list = {}
	for i = 1, Shop.ReceiptHistory + 5 do
		Shop.rememberReceipt(list, tostring(i))
	end
	eq(#list, Shop.ReceiptHistory, "capped")
	eq(list[1], "6", "oldest dropped")
end)

test("owned gamepasses are found on join", function()
	local shop = setup({ Coins = 0 })
	shop:_checkPasses(PLAYER)
	eq(shop:HasPass(PLAYER, "VIP"), true, "owns VIP")
end)
