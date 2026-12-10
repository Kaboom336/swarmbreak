local Onboarding = load("Onboarding")

local PLAYER = {}

local function setup(data)
	local shown = {}
	local store = {}
	function store:Update(_, fn)
		if not data then
			return false
		end
		fn(data)
		return true
	end
	local finished = false
	local o = Onboarding.new({
		Store = store,
		Steps = {
			{ Id = "Kill", Text = "Shoot an enemy!" },
			{ Id = "Daily", Text = "Claim your reward" },
			{ Id = "Shop", Text = "Check out the shop" },
		},
		Apply = function(_, step)
			table.insert(shown, if step then step.Id else "none")
		end,
		OnFinished = function()
			finished = true
		end,
	})
	return o, shown, function()
		return finished
	end
end

test("steps run in order and finishing saves OnboardingDone", function()
	local data = { OnboardingDone = false }
	local o, shown, finished = setup(data)
	o:Begin(PLAYER)
	eq(o:Current(PLAYER).Id, "Kill", "first step")
	o:Complete(PLAYER, "Daily") -- skipping ahead is allowed
	eq(o:Current(PLAYER).Id, "Shop", "skipped ahead")
	o:Complete(PLAYER, "Kill") -- going back does nothing
	eq(o:Current(PLAYER).Id, "Shop", "no going back")
	o:Complete(PLAYER, "Shop")
	eq(o:Current(PLAYER), nil, "done")
	eq(data.OnboardingDone, true, "saved")
	eq(finished(), true, "callback")
	eq(shown[#shown], "none", "hint cleared")
end)

test("returning players and unloaded data skip onboarding", function()
	local o = setup({ OnboardingDone = true })
	o:Begin(PLAYER)
	eq(o:Current(PLAYER), nil, "returning player")
	local o2 = setup(nil)
	o2:Begin(PLAYER)
	eq(o2:Current(PLAYER), nil, "not loaded")
end)
