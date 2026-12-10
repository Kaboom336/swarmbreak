local Monetization = load("Monetization")

local PLAYER = { UserId = 1, Parent = true }

local function setup(data)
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
	local prompts, events = {}, {}
	local now = 0
	local m = Monetization.new({
		Store = store,
		Currency = "Coins",
		Items = {
			Coil = {
				Price = 250,
				OneTime = true,
				Grant = function(_, d)
					d.HasCoil = true
				end,
			},
		},
		CoinPacks = {
			Small = { Id = 1, Amount = 100 },
			Medium = { Id = 2, Amount = 500 },
			Big = { Id = 3, Amount = 1500 },
		},
		StarterPack = {
			Id = 4,
			Grant = function(_, d)
				d.Coins += 1000
			end,
		},
		Impulse = {
			Shield = {
				Id = 5,
				Grant = function(_, d)
					d.Shields = (d.Shields or 0) + 1
				end,
			},
		},
		FindPlayer = function(id)
			return if id == 1 then PLAYER else nil
		end,
		PromptProduct = function(_, id)
			table.insert(prompts, id)
		end,
		Notify = function(_, e)
			table.insert(events, e)
		end,
		Clock = function()
			return now
		end,
	})
	return m, store, prompts, events, function(t)
		now = t
	end
end

local function receipt(productId, purchaseId)
	return { PlayerId = 1, ProductId = productId, PurchaseId = purchaseId }
end

test("pickPack picks the smallest pack that covers the shortfall", function()
	local packs = { A = { Amount = 100 }, B = { Amount = 500 }, C = { Amount = 1500 } }
	eq(Monetization.pickPack(packs, 60), "A", "60")
	eq(Monetization.pickPack(packs, 100), "A", "exact")
	eq(Monetization.pickPack(packs, 101), "B", "101")
	eq(Monetization.pickPack(packs, 9999), "C", "too much: biggest")
	eq(Monetization.pickPack({}, 5), nil, "no packs")
end)

test("buying with enough coins charges and grants", function()
	local data = { Coins = 300 }
	local m, _, prompts = setup(data)
	eq(m:Buy(PLAYER, "Coil").Ok, true, "bought")
	eq(data.Coins, 50, "charged")
	eq(data.HasCoil, true, "granted")
	eq(#prompts, 0, "no prompt")
	eq(m:Buy(PLAYER, "Coil").Message, "You already own this.", "one-time")
end)

test("coming up short prompts the smallest covering pack and offers the starter pack", function()
	local data = { Coins = 190 }
	local m, _, prompts, events = setup(data)
	local r = m:Buy(PLAYER, "Coil")
	eq(r.Ok, false, "not bought yet")
	eq(r.Message, "You need 60 more Coins.", "message")
	eq(r.Pack, "Small", "pack")
	eq(prompts[1], 1, "prompted Small")
	eq(data.Coins, 190, "not charged")
	eq(events[1] and events[1].Type, "Offer", "starter offered on first shortfall")
	m:Buy(PLAYER, "Coil")
	eq(#events, 1, "starter offered only once")
end)

test("paying for the pack auto-buys the item they wanted", function()
	local data = { Coins = 190, Receipts = {} }
	local m, _, _, events = setup(data)
	m:Buy(PLAYER, "Coil")
	eq(m:HandleReceipt(receipt(1, "p1")), Monetization.Granted, "granted")
	eq(data.HasCoil, true, "auto-bought")
	eq(data.Coins, 40, "190 + 100 - 250")
	local sawAuto = false
	for _, e in events do
		if e.Type == "AutoBought" and e.Name == "Coil" then
			sawAuto = true
		end
	end
	eq(sawAuto, true, "client told")
end)

test("a queued item expires and is not auto-bought later", function()
	local data = { Coins = 190, Receipts = {} }
	local m, _, _, _, setNow = setup(data)
	m:Buy(PLAYER, "Coil")
	setNow(Monetization.PendingSeconds + 1)
	m:HandleReceipt(receipt(1, "p1"))
	eq(data.HasCoil, nil, "not bought")
	eq(data.Coins, 290, "coins kept")
end)

test("a receipt pays once even if Roblox sends it twice, and waits for a save", function()
	local data = { Coins = 0, Receipts = {} }
	local m, store = setup(data)
	store.saveOk = false
	eq(m:HandleReceipt(receipt(2, "x")), Monetization.NotYet, "save failed")
	store.saveOk = true
	eq(m:HandleReceipt(receipt(2, "x")), Monetization.Granted, "retry")
	eq(m:HandleReceipt(receipt(2, "x")), Monetization.Granted, "repeat")
	eq(data.Coins, 500, "paid once")
end)

test("starter pack is one-time and impulse items grant", function()
	local data = { Coins = 0, Receipts = {} }
	local m, _, prompts = setup(data)
	m:HandleReceipt(receipt(4, "s1"))
	eq(data.Owned.StarterPack, true, "owned")
	eq(data.Coins, 1000, "granted")
	eq(m:_prompt(PLAYER, "StarterPack").Ok, false, "can't prompt again")
	eq(#prompts, 0, "no prompt shown")
	m:HandleReceipt(receipt(5, "i1"))
	eq(data.Shields, 1, "impulse granted")
end)

test("unknown products are left to the game's own handler; missing data waits", function()
	local m = setup({ Coins = 0 })
	eq(m:HandleReceipt(receipt(999, "u")), nil, "not ours")
	eq(setup(nil):HandleReceipt(receipt(2, "v")), Monetization.NotYet, "not loaded")
	eq(
		m:HandleReceipt({ PlayerId = 2, ProductId = 2, PurchaseId = "w" }),
		Monetization.NotYet,
		"left"
	)
end)

test("catalog lists items and packs in price order with ownership", function()
	local m = setup({ Coins = 0, Owned = { Coil = true } })
	local c = m:Catalog(PLAYER)
	eq(c.Packs[1].Name, "Small", "packs sorted")
	eq(c.Items[1].Owned, true, "owned flag")
	eq(c.StarterPack.Owned, false, "starter not owned")
end)
